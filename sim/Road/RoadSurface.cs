using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Text.Json;

namespace Mx5.Sim.Road;

/// <summary>
/// Periodic cubic interpolating spline y(s) on a closed loop of length L (C2: value, slope and curvature are
/// continuous everywhere, including across s = 0). With <c>closed: false</c> it is the natural spline of a road with two
/// ends (no curvature at the ends), which runs straight on beyond them; Period is then not used.
/// </summary>
public sealed class PeriodicSpline
{
    private readonly double[] _s, _y, _m; // knots, values, second derivatives
    public double Period { get; }

    public bool Closed { get; }

    public PeriodicSpline(double[] s, double[] y, double period, bool closed = true)
    {
        int n = s.Length;
        if (n < 4 || y.Length != n) throw new ArgumentException("need at least 4 knots");
        _s = s; _y = y; Period = period; Closed = closed;
        if (!closed) { _m = Natural(s, y); return; }
        var h = new double[n];
        for (int i = 0; i < n; i++)
        {
            h[i] = (i + 1 < n ? s[i + 1] : s[0] + period) - s[i];
            if (!(h[i] > 0)) throw new ArgumentException($"knots not strictly increasing at {i}");
        }
        // Cyclic tridiagonal system: h[i-1] M[i-1] + 2(h[i-1]+h[i]) M[i] + h[i] M[i+1] = rhs[i].
        var a = new double[n]; var b = new double[n]; var c = new double[n]; var r = new double[n];
        for (int i = 0; i < n; i++)
        {
            int ip = (i + 1) % n, im = (i - 1 + n) % n;
            a[i] = h[im]; b[i] = 2 * (h[im] + h[i]); c[i] = h[i];
            r[i] = 6 * ((y[ip] - y[i]) / h[i] - (y[i] - y[im]) / h[im]);
        }
        _m = SolveCyclic(a, b, c, r);
    }

    /// <summary>Second derivatives of the natural spline: zero at both ends.</summary>
    private static double[] Natural(double[] s, double[] y)
    {
        int n = s.Length;
        var a = new double[n]; var b = new double[n]; var c = new double[n]; var r = new double[n];
        b[0] = b[n - 1] = 1;
        for (int i = 0; i + 1 < n; i++)
            if (!(s[i + 1] > s[i])) throw new ArgumentException($"knots not strictly increasing at {i}");
        for (int i = 1; i + 1 < n; i++)
        {
            double h0 = s[i] - s[i - 1], h1 = s[i + 1] - s[i];
            a[i] = h0; b[i] = 2 * (h0 + h1); c[i] = h1;
            r[i] = 6 * ((y[i + 1] - y[i]) / h1 - (y[i] - y[i - 1]) / h0);
        }
        return Thomas(a, b, c, r);
    }

    /// <summary>Sherman–Morrison on the cyclic tridiagonal system (a: sub, b: diag, c: super; corners a[0], c[n−1]).</summary>
    private static double[] SolveCyclic(double[] a, double[] b, double[] c, double[] r)
    {
        int n = b.Length;
        double gamma = -b[0];
        var bb = (double[])b.Clone();
        bb[0] = b[0] - gamma;
        bb[n - 1] = b[n - 1] - a[0] * c[n - 1] / gamma;
        var x = Thomas(a, bb, c, r);
        var u = new double[n]; u[0] = gamma; u[n - 1] = c[n - 1];
        var z = Thomas(a, bb, c, u);
        double fact = (x[0] + a[0] * x[n - 1] / gamma) / (1 + z[0] + a[0] * z[n - 1] / gamma);
        for (int i = 0; i < n; i++) x[i] -= fact * z[i];
        return x;
    }

    private static double[] Thomas(double[] a, double[] b, double[] c, double[] r)
    {
        int n = b.Length;
        var cp = new double[n]; var dp = new double[n];
        cp[0] = c[0] / b[0]; dp[0] = r[0] / b[0];
        for (int i = 1; i < n; i++)
        {
            double m = b[i] - a[i] * cp[i - 1];
            cp[i] = c[i] / m; dp[i] = (r[i] - a[i] * dp[i - 1]) / m;
        }
        var x = new double[n];
        x[n - 1] = dp[n - 1];
        for (int i = n - 2; i >= 0; i--) x[i] = dp[i] - cp[i] * x[i + 1];
        return x;
    }

    public double Wrap(double s)
    {
        if (!Closed) return s;
        double w = s % Period;
        return w < 0 ? w + Period : w;
    }

    /// <summary>Interval index containing wrapped s.</summary>
    public int IntervalOf(double sw)
    {
        int n = _s.Length;
        if (!Closed)
        {
            int k = Math.Clamp((int)((sw - _s[0]) / (_s[n - 1] - _s[0]) * (n - 1)), 0, n - 2);
            while (k > 0 && _s[k] > sw) k--;
            while (k + 2 < n && _s[k + 1] <= sw) k++;
            return k;
        }
        int i = (int)(sw / Period * n);
        i = Math.Clamp(i, 0, n - 1);
        while (i > 0 && _s[i] > sw) i--;
        while (i + 1 < n && _s[i + 1] <= sw) i++;
        return i;
    }

    /// <summary>Value, first and second derivative at s (any real s; wrapped).</summary>
    public (double Y, double D1, double D2) Eval(double s)
    {
        if (!Closed && (s < _s[0] || s > _s[^1]))
        {
            double end = s < _s[0] ? _s[0] : _s[^1];
            var (ye, de, _) = Eval(end);
            return (ye + de * (s - end), de, 0);
        }
        double sw = Wrap(s);
        int n = _s.Length, i = IntervalOf(sw), ip = (i + 1) % n;
        double s1 = i + 1 < n ? _s[i + 1] : _s[0] + Period;
        double h = s1 - _s[i], A = (s1 - sw) / h, B = 1 - A;
        double y = A * _y[i] + B * _y[ip] + ((A * A * A - A) * _m[i] + (B * B * B - B) * _m[ip]) * h * h / 6;
        double d1 = (_y[ip] - _y[i]) / h - (3 * A * A - 1) / 6 * h * _m[i] + (3 * B * B - 1) / 6 * h * _m[ip];
        double d2 = A * _m[i] + B * _m[ip];
        return (y, d1, d2);
    }
}

/// <summary>
/// Road surface from a track data file (<c>track/geometry/*.csv</c> + <c>.json</c>, ISO earth frame, PHYSICS_MODEL §4.4).
/// The centre line x(s), y(s), height z(s) and bank β(s) are periodic cubic splines through the samples (C2 along s,
/// also across the start/finish wrap); a point-to-point road ("closed": false) has natural splines and runs straight on past its ends. A point (x, y) is projected onto the centre line in plan view (station s,
/// lateral offset e, + = left); the road height is h = z(s) + e·tan β(s) (bank + = left edge higher) and the normal is
/// the exact gradient of that surface. A curved banking (optional column <c>bowl_m</c>, ADR-085) adds a parabola across the road:
/// level at the low edge, the whole rise at the high one, + = left edge high; z(s) stays the height of the centre line. Beyond the road edge the same cross-section continues (a bowl carries on straight at its edge's slope; fallback, KL-025) and
/// the surface id is <see cref="SurfaceId.OffRoad"/>.
/// </summary>
public sealed class RoadSurface : IGround
{
    private readonly double[] _sk, _xk, _yk, _wl, _wr;
    private readonly PeriodicSpline _x, _y, _z, _tb;
    private readonly PeriodicSpline? _bowl;                 // null = no curved banking anywhere
    private const int Window = 12;

    public string Name { get; }
    public double LengthM { get; }
    /// <summary>False: a point-to-point road. Stations then run from <see cref="FirstStationM"/> to <see cref="LengthM"/> and do not wrap.</summary>
    public bool Closed { get; }
    /// <summary>The road crosses over itself ("bridges" in the track's json, ADR-185): a place on the map alone does not say which of the two roads is meant.</summary>
    public bool Layered { get; private init; }
    public int SampleAt(double s) => _x.IntervalOf(_x.Wrap(s));
    public double StationOf(int sample) => _sk[sample];
    public double FirstStationM => _sk[0];
    public int SampleCount => _sk.Length;
    public string SourcePath { get; }

    private RoadSurface(string name, string source, double length, double[] s, double[] x, double[] y, double[] z, double[] bank, double[] wl, double[] wr, bool closed = true, double[]? bowl = null)
    {
        Closed = closed;
        Name = name; SourcePath = source; LengthM = length;
        _sk = s; _xk = x; _yk = y; _wl = wl; _wr = wr;
        _x = new PeriodicSpline(s, x, length, closed);
        _y = new PeriodicSpline(s, y, length, closed);
        _z = new PeriodicSpline(s, z, length, closed);
        var tb = new double[bank.Length];
        for (int i = 0; i < tb.Length; i++) tb[i] = Math.Tan(bank[i]);
        _tb = new PeriodicSpline(s, tb, length, closed);
        if (bowl != null && Array.Exists(bowl, b => b != 0)) _bowl = new PeriodicSpline(s, bowl, length, closed);
    }

    /// <summary>Builds a road from samples (tests and tools). Arrays are per sample; <paramref name="lengthM"/> closes the loop, or is the last station of an open road.</summary>
    public static RoadSurface FromSamples(string name, double lengthM, double[] s, double[] x, double[] y, double[] z, double[] bankRad, double[] halfWidthLeft, double[] halfWidthRight, bool closed = true, double[]? bowlM = null) =>
        new(name, "(in memory)", lengthM, s, x, y, z, bankRad, halfWidthLeft, halfWidthRight, closed, bowlM);

    /// <summary>Loads <paramref name="csvPath"/> and the JSON beside it (same name, .json).</summary>
    public static RoadSurface Load(string csvPath)
    {
        string jsonPath = Path.ChangeExtension(csvPath, ".json");
        using var doc = JsonDocument.Parse(File.ReadAllText(jsonPath));
        var root = doc.RootElement;
        if (!root.TryGetProperty("closed", out var cl)) throw new InvalidDataException($"{jsonPath}: \"closed\" missing");
        bool closed = cl.GetBoolean();
        double length = root.GetProperty("length_m").GetDouble();
        string name = root.TryGetProperty("name", out var nm) ? nm.GetString() ?? "" : Path.GetFileNameWithoutExtension(csvPath);

        var lines = File.ReadAllLines(csvPath);
        var head = lines[0].Split(',');
        int Col(string c) => Array.IndexOf(head, c) is var i and >= 0 ? i : throw new InvalidDataException($"{csvPath}: column {c} missing");
        int cs = Col("s_m"), cx = Col("x_m"), cy = Col("y_m"), cz = Col("z_m"), cwl = Col("width_left_m"), cwr = Col("width_right_m");
        int cb = Array.IndexOf(head, "bank_rad"), co = Array.IndexOf(head, "bowl_m");
        var S = new List<double>(); var X = new List<double>(); var Y = new List<double>(); var Z = new List<double>();
        var B = new List<double>(); var WL = new List<double>(); var WR = new List<double>(); var O = new List<double>();
        for (int k = 1; k < lines.Length; k++)
        {
            if (string.IsNullOrWhiteSpace(lines[k])) continue;
            var f = lines[k].Split(',');
            double P(int c) => double.Parse(f[c], CultureInfo.InvariantCulture);
            S.Add(P(cs)); X.Add(P(cx)); Y.Add(P(cy)); Z.Add(P(cz)); WL.Add(P(cwl)); WR.Add(P(cwr)); B.Add(cb >= 0 ? P(cb) : 0); O.Add(co >= 0 ? P(co) : 0);
        }
        if (closed && S[^1] >= length) throw new InvalidDataException($"{csvPath}: last station {S[^1]} must be below length_m {length} on a closed track");
        return new RoadSurface(name, csvPath, length, [.. S], [.. X], [.. Y], [.. Z], [.. B], [.. WL], [.. WR], closed, [.. O]) { Layered = root.TryGetProperty("bridges", out var br) && br.ValueKind == JsonValueKind.Array && br.GetArrayLength() > 0 };
    }

    // ----------------------------------------------------------- centre line --

    public (double X, double Y, double Z) CentreAt(double s) => (_x.Eval(s).Y, _y.Eval(s).Y, _z.Eval(s).Y);
    public (double Z, double DzDs, double D2zDs2) HeightAlong(double s) => _z.Eval(s);
    /// <summary>Plan-view heading of the centre line at s [rad, ISO yaw].</summary>
    public double HeadingAt(double s) => Math.Atan2(_y.Eval(s).D1, _x.Eval(s).D1);
    public (double Left, double Right) HalfWidthsAt(double s)
    {
        if (!Closed) s = Math.Clamp(s, _sk[0], _sk[^1]);
        double sw = _x.Wrap(s);
        int i = _x.IntervalOf(sw), ip = (i + 1) % _sk.Length;
        double s1 = i + 1 < _sk.Length ? _sk[i + 1] : LengthM, t = (sw - _sk[i]) / (s1 - _sk[i]);
        return (_wl[i] + t * (_wl[ip] - _wl[i]), _wr[i] + t * (_wr[ip] - _wr[i]));
    }

    /// <summary>
    /// Curved banking e metres left of the centre line, per metre the high edge rises: height against the centre line, and its slope across.
    /// high = +1: the left edge is the high one, -1: the right one.
    /// </summary>
    public static (double Height, double Slope) BowlAt(double e, double halfLeft, double halfRight, int high)
    {
        double low = high > 0 ? halfRight : halfLeft, w = halfLeft + halfRight, u = (low + high * e) / w, mid = low / w;
        double h = u <= 0 ? 0 : u <= 1 ? u * u : 2 * u - 1, d = u <= 0 ? 0 : 2 * Math.Min(u, 1);
        return (h - mid * mid, high * d / w);
    }

    // ----------------------------------------------------------------- query --

    private int NearestSample(double x, double y, int hint)
    {
        int n = _sk.Length;
        double D(int k) { k = ((k % n) + n) % n; double dx = _xk[k] - x, dy = _yk[k] - y; return dx * dx + dy * dy; }
        if (!Closed) return NearestOpen(x, y, hint);
        if (hint < 0 || hint >= n)
        {
            int best = 0; double bd = double.PositiveInfinity;
            for (int k = 0; k < n; k++) { double d = D(k); if (d < bd) { bd = d; best = k; } }
            return best;
        }
        int c = hint;
        for (int guard = 0; guard < n / Window + 2; guard++)
        {
            int best = c; double bd = D(c);
            for (int o = -Window; o <= Window; o++) { double d = D(c + o); if (d < bd) { bd = d; best = c + o; } }
            best = ((best % n) + n) % n;
            if (best == c) return c;
            c = best; // minimum moved: re-centre the window (the car moved a long way, or a fresh hint)
        }
        return c;
    }

    /// <summary>The same search on a road with two ends: nothing wraps.</summary>
    private int NearestOpen(double x, double y, int hint)
    {
        int n = _sk.Length;
        double D(int k) { double dx = _xk[k] - x, dy = _yk[k] - y; return dx * dx + dy * dy; }
        int from = 0, to = n - 1, best = Math.Clamp(hint, 0, n - 1);
        while (true)
        {
            if (hint >= 0 && hint < n) { from = Math.Max(best - Window, 0); to = Math.Min(best + Window, n - 1); }
            int c = best; double bd = D(best);
            for (int k = from; k <= to; k++) { double d = D(k); if (d < bd) { bd = d; best = k; } }
            if (best == c || hint < 0 || hint >= n) return best;
        }
    }

    public GroundSample Sample(double x, double y, ref int hint)
    {
        int k = NearestSample(x, y, hint);
        hint = k;
        double s = _sk[k];
        // Newton on f(s) = |q − C(s)|²/2 in plan view.
        for (int it = 0; it < 20; it++)
        {
            var (X, X1, X2) = _x.Eval(s);
            var (Y, Y1, Y2) = _y.Eval(s);
            double rx = x - X, ry = y - Y, c2 = X1 * X1 + Y1 * Y1;
            double g = -(rx * X1 + ry * Y1);
            double gp = c2 - (rx * X2 + ry * Y2);
            if (gp < 0.1 * c2) gp = c2; // beyond the centre of curvature: gradient step instead
            double step = Math.Clamp(g / gp, -2.0, 2.0);
            s -= step;
            if (Math.Abs(step) < 1e-10) break;
        }
        s = _x.Wrap(s);
        var (xs, xd1, xd2) = _x.Eval(s);
        var (ys, yd1, yd2) = _y.Eval(s);
        var (z, zd1, _) = _z.Eval(s);
        var (tb, tbd1, _) = _tb.Eval(s);
        double cl = Math.Sqrt(xd1 * xd1 + yd1 * yd1);
        double nx = -yd1 / cl, ny = xd1 / cl;           // left unit normal in plan view
        double qx = x - xs, qy = y - ys;
        double e = qx * nx + qy * ny;
        double h = z + e * tb, bend = 0;
        var (wl, wr) = HalfWidthsAt(s);
        if (_bowl != null)
        {
            var (rise, r1, _) = _bowl.Eval(s);
            var (bh, bs) = BowlAt(e, wl, wr, Math.Sign(rise));
            h += Math.Abs(rise) * bh; tb += Math.Abs(rise) * bs; bend = Math.Sign(rise) * r1 * bh;     // the width is taken as constant along s
        }
        double gpTrue = cl * cl - (qx * xd2 + qy * yd2);
        if (gpTrue < 0.1 * cl * cl) gpTrue = 0.1 * cl * cl;
        double dsdx = xd1 / gpTrue, dsdy = yd1 / gpTrue; // ∂s/∂(x, y)
        double dhds = zd1 + e * tbd1 + bend;
        double gx = dhds * dsdx + tb * nx, gy = dhds * dsdy + tb * ny;
        double norm = Math.Sqrt(gx * gx + gy * gy + 1);
        int surf = e > wl || e < -wr ? SurfaceId.OffRoad : SurfaceId.Road;
        return new GroundSample(h, new Vec3(-gx / norm, -gy / norm, 1 / norm), surf, s, e);
    }
}
