using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text;
using System.Text.Json;

namespace Mx5.Sim.Road;

/// <summary>
/// A circuit drawn by the player (ADR-140): a handful of points become a road, the land under it and what stands beside it,
/// in the same files as the British circuits (tools/track/build_uk_circuits.py), so the game and the sim load both the same way.
/// ISO earth frame, metres. The same points always give the same track. Everything beside the road is made up (ASSUMED).
/// </summary>
public sealed class TrackPlan
{
    /// <param name="Dirt">The road from this point to the next one is dirt.</param>
    public readonly record struct Point(double X, double Y, double Z, double Width, bool Dirt);
    /// <summary>Why a track cannot be driven yet, and where.</summary>
    public readonly record struct Problem(string Text, double X, double Y);
    /// <summary>The road crosses itself: lap samples of the two stretches, where, the sine of the angle between them, and whether a car fits under (Over is then the higher one).</summary>
    public readonly record struct Crossing(int Over, int Under, double X, double Y, double Sine, bool Ok);
    /// <summary>Lap samples From .. To (may run past the end of the lap) lie on a deck, with open air under them.</summary>
    public readonly record struct Bridge(int From, int To, int Over, int Under);

    public const int Version = 2;                    // raise it when the same points give a different track: it is part of the cache's name
    public const double MinWidth = 7, MaxWidth = 18, MinLength = 400, MaxLength = 8000, MaxClimb = 0.18, MaxArea = 5e6;
    public const int MaxPoints = 80;
    public const double Step = 2, Sink = 0.45, Cell = 6, Pixel = 2, Margin = 200, FarCell = 80, FarReach = 2560, PerM = 127.0 / 8;
    private const double Blend = 30, Gap = 6;
    /// <summary>Road above road [m]: the least a crossing needs (the deck is 1.1 m thick, which leaves 4.4 m), and what <see cref="MakeBridge"/> gives it. ASSUMED.</summary>
    public const double Clear = 5.5, ClearMade = 6.5;
    private const double Loop = 200, StartBefore = 130, StartAfter = 60, Apart = 75;

    public Point[] Points { get; }
    public double RunOff { get; }
    public int Count { get; private set; }
    public double Length { get; private set; }
    public double StepM => Length / Count;
    public double[] X { get; private set; } = [];
    public double[] Y { get; private set; } = [];
    public double[] Z { get; private set; } = [];
    public double[] Half { get; private set; } = [];
    public bool[] Dirt { get; private set; } = [];
    /// <summary>Of the centre line, + = left [1/m].</summary>
    public double[] Curvature { get; private set; } = [];
    /// <summary>Lap sample beside each drawn point.</summary>
    public int[] At { get; private set; } = [];
    public List<Problem> Problems { get; } = [];
    public List<Crossing> Crossings { get; } = [];
    private List<Bridge>? _bridges;
    private bool[] _deck = [];
    public double TightestM { get; private set; } = double.PositiveInfinity;
    public double SteepestPct { get; private set; }
    public double HeightRange => Count == 0 ? 0 : Z.Max() - Z.Min();

    /// <param name="runOff">Metres from the road to the barrier where there is room.</param>
    public TrackPlan(IEnumerable<Point> points, double runOff)
    {
        static double Num(double v, double lo, double hi) => double.IsFinite(v) ? Math.Clamp(v, lo, hi) : lo;
        RunOff = Num(runOff, 3, 25);
        Points = [.. points.Take(MaxPoints).Select(p => new Point(Num(p.X, -1e4, 1e4), Num(p.Y, -1e4, 1e4), Num(p.Z, -200, 200), Num(p.Width, MinWidth, MaxWidth), p.Dirt))];
        if (Points.Length < 4) { Problems.Add(new("A track needs at least 4 points.", 0, 0)); return; }
        for (int i = 0; i < Points.Length; i++)
        {
            var (a, b) = (Points[i], Points[(i + 1) % Points.Length]);
            if (Dist(a.X, a.Y, b.X, b.Y) >= 3) continue;
            Problems.Add(new("Two points are on top of each other. Move or remove one.", a.X, a.Y));
            return;
        }
        Lay();
        Check();
    }

    private static double Dist(double ax, double ay, double bx, double by) => Math.Sqrt((ax - bx) * (ax - bx) + (ay - by) * (ay - by));
    private int Mod(int i) => ((i % Count) + Count) % Count;

    // ------------------------------------------------------------------ the road --

    /// <summary>A centripetal Catmull-Rom curve through the points, rounded over 5 m, in even steps of about 2 m.</summary>
    private void Lay()
    {
        int m = Points.Length;
        List<double> px = [], py = [], pu = [];         // fine line, and which drawn point it is at (2.5 = half way from 2 to 3)
        for (int i = 0; i < m; i++)
        {
            Point a = Points[(i + m - 1) % m], b = Points[i], c = Points[(i + 1) % m], d = Points[(i + 2) % m];
            double t1 = Math.Sqrt(Dist(a.X, a.Y, b.X, b.Y)), t2 = t1 + Math.Sqrt(Dist(b.X, b.Y, c.X, c.Y)), t3 = t2 + Math.Sqrt(Dist(c.X, c.Y, d.X, d.Y));
            int n = Math.Max(4, (int)Math.Ceiling(Dist(b.X, b.Y, c.X, c.Y)));
            for (int k = 0; k < n; k++)
            {
                double t = t1 + (t2 - t1) * k / n;
                double Bend(double p0, double p1, double p2, double p3)
                {
                    double q1 = (t1 - t) / t1 * p0 + t / t1 * p1, q2 = (t2 - t) / (t2 - t1) * p1 + (t - t1) / (t2 - t1) * p2, q3 = (t3 - t) / (t3 - t2) * p2 + (t - t2) / (t3 - t2) * p3;
                    double r1 = (t2 - t) / t2 * q1 + t / t2 * q2, r2 = (t3 - t) / (t3 - t1) * q2 + (t - t1) / (t3 - t1) * q3;
                    return (t2 - t) / (t2 - t1) * r1 + (t - t1) / (t2 - t1) * r2;
                }
                px.Add(Bend(a.X, b.X, c.X, d.X)); py.Add(Bend(a.Y, b.Y, c.Y, d.Y)); pu.Add(i + (double)k / n);
            }
        }
        var (x1, y1, u1, l1) = Even([.. px], [.. py], [.. pu], 1);
        double s1 = l1 / x1.Length;
        var (x2, y2, u2, l2) = Even(Soften(x1, 5 / s1), Soften(y1, 5 / s1), u1, Step);
        (X, Y, Length, Count) = (x2, y2, l2, x2.Length);

        At = new int[m];
        for (int i = 0, k = 0; i < m; i++) { while (k < Count - 1 && u2[k] < i - 1e-9) k++; At[i] = i == 0 ? 0 : k; }
        var z = Between([.. Points.Select(p => p.Z)], u2);
        var w = Between([.. Points.Select(p => p.Width / 2)], u2);
        Z = Soften(z, 9 / StepM); Half = Soften(w, 9 / StepM);
        Dirt = [.. u2.Select(u => Points[Math.Min((int)u, m - 1)].Dirt)];
        Curvature = new double[Count];
        for (int i = 0; i < Count; i++)
        {
            int a = Mod(i - 1), b = Mod(i + 1);
            double ux = X[i] - X[a], uy = Y[i] - Y[a], vx = X[b] - X[i], vy = Y[b] - Y[i];
            Curvature[i] = 2 * (ux * vy - uy * vx) / Math.Max(1e-9, Math.Sqrt((ux * ux + uy * uy) * (vx * vx + vy * vy)) * Dist(X[a], Y[a], X[b], Y[b]));
        }
    }

    /// <summary>The closed line again in even steps, starting at its first point.</summary>
    private static (double[] X, double[] Y, double[] U, double Length) Even(double[] x, double[] y, double[] u, double step)
    {
        int n = x.Length;
        var s = new double[n + 1];
        for (int i = 0; i < n; i++) s[i + 1] = s[i] + Dist(x[i], y[i], x[(i + 1) % n], y[(i + 1) % n]);
        int count = Math.Max(16, (int)Math.Round(s[n] / step));
        var (ox, oy, ou) = (new double[count], new double[count], new double[count]);
        double end = Math.Ceiling(u[^1] + 1e-9);
        for (int k = 0, i = 0; k < count; k++)
        {
            double at = s[n] * k / count;
            while (i < n - 1 && s[i + 1] <= at) i++;
            double f = (at - s[i]) / Math.Max(1e-12, s[i + 1] - s[i]);
            int j = (i + 1) % n;
            ox[k] = x[i] + f * (x[j] - x[i]); oy[k] = y[i] + f * (y[j] - y[i]); ou[k] = u[i] + f * ((j == 0 ? end : u[j]) - u[i]);
        }
        return (ox, oy, ou, s[n]);
    }

    /// <summary>Gaussian mean round the loop; sigma in samples.</summary>
    private static double[] Soften(double[] v, double sigma)
    {
        int n = v.Length, r = Math.Min((int)Math.Ceiling(3 * sigma), n / 2 - 1);
        var w = new double[r + 1];
        for (int k = 0; k <= r; k++) w[k] = Math.Exp(-0.5 * k * k / (sigma * sigma));
        double sum = w[0] + 2 * w.Skip(1).Sum();
        var o = new double[n];
        for (int i = 0; i < n; i++)
        {
            double t = w[0] * v[i];
            for (int k = 1; k <= r; k++) t += w[k] * (v[(i + k) % n] + v[(i - k + n) % n]);
            o[i] = t / sum;
        }
        return o;
    }

    /// <summary>Values between the drawn points that never go past them: a hill is as high as its point, with no dips beside it.</summary>
    private double[] Between(double[] v, double[] u)
    {
        int m = v.Length;
        var d = new double[m];                       // metres of road between points, for the slopes
        for (int i = 0; i < m; i++) d[i] = Math.Max(1, ((At[(i + 1) % m] - At[i] + u.Length) % u.Length) * StepM);
        var slope = new double[m];
        for (int i = 0; i < m; i++)
        {
            int p = (i + m - 1) % m, n = (i + 1) % m;
            double a = (v[i] - v[p]) / d[p], b = (v[n] - v[i]) / d[i];
            slope[i] = a * b <= 0 ? 0 : 3 * (d[p] + d[i]) / ((2 * d[i] + d[p]) / a + (d[i] + 2 * d[p]) / b);
        }
        return [.. u.Select(q =>
        {
            int i = Math.Min((int)q, m - 1), n = (i + 1) % m;
            double t = Math.Clamp(q - i, 0, 1), t2 = t * t, t3 = t2 * t;
            return (2 * t3 - 3 * t2 + 1) * v[i] + (t3 - 2 * t2 + t) * d[i] * slope[i] + (3 * t2 - 2 * t3) * v[n] + (t3 - t2) * d[i] * slope[n];
        })];
    }

    // ------------------------------------------------------------------- the rules --

    private void Check()
    {
        if (Length < MinLength) Problems.Add(new($"The lap is {Length:0} m. It has to be at least {MinLength:0} m.", X[0], Y[0]));
        if (Length > MaxLength) Problems.Add(new($"The lap is {Length / 1000:0.0} km. The longest one possible is {MaxLength / 1000:0} km.", X[0], Y[0]));
        if ((X.Max() - X.Min() + 100) * (Y.Max() - Y.Min() + 100) > MaxArea) Problems.Add(new("The track is spread over too much land. Bring it closer together.", X[0], Y[0]));
        int free = -1;                               // the first sample past the last place named, so that one corner is named once
        for (int i = 0; i < Count; i++)
        {
            double r = 1 / Math.Max(1e-9, Math.Abs(Curvature[i]));
            TightestM = Math.Min(TightestM, r);
            if (r >= Half[i] + 2.5 || i < free) continue;
            Problems.Add(new("This corner is too tight for the road's width.", X[i], Y[i]));
            free = i + 20;
        }
        FindCrossings();
        free = -1;
        for (int i = 0; i < Count; i++)
        {
            double g = (Z[Mod(i + 2)] - Z[Mod(i - 2)]) / (4 * StepM);
            SteepestPct = Math.Max(SteepestPct, Math.Abs(100 * g));
            if (Math.Abs(g) <= MaxClimb || i < free) continue;
            Problems.Add(new($"Too steep here: {Math.Abs(100 * g):0} %. The most is {100 * MaxClimb:0} %.", X[i], Y[i]));
            free = i + 40;
        }
        TooClose();
    }

    /// <summary>Metres along the road between two samples, the short way round.</summary>
    private double Along(int i, int j) { int d = Mod(i - j); return Math.Min(d, Count - d) * StepM; }

    /// <summary>The crossing that sample i of one stretch and j of the other belong to.</summary>
    private Crossing? CrossingOf(int i, int j)
    {
        foreach (var c in Crossings)
        {
            double reach = Math.Min(60 / c.Sine, 95);
            if ((Along(i, c.Over) <= reach && Along(j, c.Under) <= reach) || (Along(j, c.Over) <= reach && Along(i, c.Under) <= reach)) return c;
        }
        return null;
    }

    private void FindCrossings()
    {
        const double box = 8;
        var bins = new Dictionary<(int, int), List<int>>();
        for (int i = 0; i < Count; i++)
        {
            var key = ((int)Math.Floor(X[i] / box), (int)Math.Floor(Y[i] / box));
            if (!bins.TryGetValue(key, out var l)) bins[key] = l = [];
            l.Add(i);
        }
        for (int i = 0; i < Count; i++)
        {
            int bx = (int)Math.Floor(X[i] / box), by = (int)Math.Floor(Y[i] / box), i2 = Mod(i + 1);
            double ux = X[i2] - X[i], uy = Y[i2] - Y[i];
            for (int a = -1; a <= 1; a++)
                for (int b = -1; b <= 1; b++)
                {
                    if (!bins.TryGetValue((bx + a, by + b), out var l)) continue;
                    foreach (int j in l)
                    {
                        if (j <= i + 1 || Mod(j + 1) == i) continue;
                        int j2 = Mod(j + 1);
                        double vx = X[j2] - X[j], vy = Y[j2] - Y[j], den = ux * vy - uy * vx, wx = X[j] - X[i], wy = Y[j] - Y[i];
                        if (Math.Abs(den) < 1e-9) continue;
                        double t = (wx * vy - wy * vx) / den, q = (wx * uy - wy * ux) / den;
                        if (t < 0 || t >= 1 || q < 0 || q >= 1) continue;
                        bool up = Z[i] >= Z[j];
                        Crossings.Add(new(up ? i : j, up ? j : i, X[i] + t * ux, Y[i] + t * uy, Math.Max(0.05, Math.Abs(den) / (StepM * StepM)), Math.Abs(Z[i] - Z[j]) >= Clear));
                    }
                }
        }
        foreach (var c in Crossings)
        {
            double FromStart(int i) => i * StepM <= Length / 2 ? i * StepM : i * StepM - Length;
            string why = Along(c.Over, c.Under) < Loop ? $"The road crosses itself after less than {Loop:0} m. Make the loop longer for a bridge."
                : c.Sine < 0.5 ? "The road crosses itself at too flat an angle for a bridge. Make the two parts cross more squarely."
                : new[] { c.Over, c.Under }.Any(i => FromStart(i) is > -StartBefore and < StartAfter) ? "The bridge is too close to the start line, where the cars line up. Move one of them."
                : Crossings.Any(o => o != c && Dist(o.X, o.Y, c.X, c.Y) < Apart) ? "Two bridges are too close together here."
                : !c.Ok ? "The road crosses itself here. Make a bridge, or move the road." : "";
            if (why != "") Problems.Add(new(why, c.X, c.Y));
        }
    }

    /// <summary>The same points with the road lifted over the other one at a crossing. <paramref name="over"/>: a lap sample on the stretch that goes over,
    /// <paramref name="under"/>: one on the other. One point is added at the top if none is near; the points on the way up and down are lifted with it.
    /// Going over where it went under before also takes the old hill away.</summary>
    public Point[] MakeBridge(int over, int under)
    {
        var pts = Points.ToList();
        var z = At.Select(i => Z[i]).ToArray();
        double reach = Math.Min(140, 0.45 * Along(over, under));
        double Hill(int k, int top) { double d = Along(At[k], top); return d >= reach ? 0 : 0.5 * (1 + Math.Cos(Math.PI * d / reach)); }
        void Lift(double by, int top) { for (int k = 0; k < pts.Count; k++) pts[k] = pts[k] with { Z = pts[k].Z + by * Hill(k, top) }; }
        double high = Z[under] - Z[over];
        if (high > 0) { Lift(-high, under); high = 0; }
        double need = ClearMade + high;
        Lift(need, over);
        int near = Enumerable.Range(0, pts.Count).MinBy(k => Along(At[k], over));
        bool add = Along(At[near], over) > 12 && pts.Count < MaxPoints;
        if (add)
        {
            int after = 0;
            for (int k = 0; k < At.Length; k++) if (At[k] <= over) after = k;
            near = after + 1;
            pts.Insert(near, new(Math.Round(X[over], 1), Math.Round(Y[over], 1), Z[over] + need, Math.Round(4 * Half[over]) / 2, Points[after].Dirt));
        }
        for (int k = 0; k < pts.Count; k++) pts[k] = pts[k] with { Z = Math.Round(2 * pts[k].Z) / 2 };
        for (int t = 0; t < 4; t++)                          // the road is rounded over its top: lift the point until there is room
        {
            var now = new TrackPlan(pts, RunOff);
            var at = now.Crossings.OrderBy(c => Dist(c.X, c.Y, X[over], Y[over])).Cast<Crossing?>().FirstOrDefault();
            if (at is not { } c || (now.Along(c.Over, now.At[near]) < 40 && now.Z[c.Over] - now.Z[c.Under] >= ClearMade - 0.3)) break;
            double has = now.Along(c.Over, now.At[near]) < 40 ? now.Z[c.Over] - now.Z[c.Under] : now.Z[c.Under] - now.Z[c.Over];
            pts[near] = pts[near] with { Z = pts[near].Z + Math.Max(0.5, Math.Ceiling(2 * (ClearMade - has)) / 2) };
        }
        return [.. pts];
    }

    /// <summary>Two stretches of road that touch, cross, or run beside each other at very different heights.</summary>
    private void TooClose()
    {
        const double box = 40;
        var bins = new Dictionary<(int, int), List<int>>();
        for (int i = 0; i < Count; i += 2)
        {
            var key = ((int)Math.Floor(X[i] / box), (int)Math.Floor(Y[i] / box));
            if (!bins.TryGetValue(key, out var l)) bins[key] = l = [];
            l.Add(i);
        }
        int apart = (int)(40 / StepM), last = -1000;
        (double Bad, string Text, int I) worst = (0, "", 0);
        void Tell() { if (worst.Bad > 0) Problems.Add(new(worst.Text, X[worst.I], Y[worst.I])); worst = (0, "", 0); }
        for (int i = 0; i < Count; i += 2)
        {
            int bx = (int)Math.Floor(X[i] / box), by = (int)Math.Floor(Y[i] / box);
            for (int a = -1; a <= 1; a++)
                for (int b = -1; b <= 1; b++)
                {
                    if (!bins.TryGetValue((bx + a, by + b), out var l)) continue;
                    foreach (int j in l)
                    {
                        if (j <= i + apart || Count - j + i <= apart) continue;
                        var cross = CrossingOf(i, j);
                        if (cross is { Ok: false }) continue;               // named already
                        double gap = Dist(X[i], Y[i], X[j], Y[j]) - Half[i] - Half[j], drop = Math.Abs(Z[i] - Z[j]);
                        var (bad, why) = cross != null ? gap < Gap && drop < Clear - 0.4 ? (50 - gap, "Not enough room under the bridge here. Raise the upper road or lower the one below.") : (0, "")
                            : gap < 0 ? (100 - gap, "The road runs into itself here.")
                            : gap < Gap ? (50 - gap, "Two parts of the road are too close together here.")
                            : drop > 0.4 * gap ? (Math.Min(drop - 0.4 * gap, 40) + 1e-6, "Two parts of the road are close together but at very different heights here.") : (0, "");
                        if (bad <= 0) continue;
                        if (i - last > 20) Tell();                       // another place, not the same one a bit further on
                        last = i;
                        if (bad > worst.Bad) worst = (bad, why, i);
                    }
                }
        }
        Tell();
    }

    // ------------------------------------------------------------- beside the road --

    /// <summary>Metres from the road's edge to the barrier at every sample: less where another stretch or the inside of a bend is near, more outside bends.</summary>
    public double[] Barrier(int side)
    {
        var off = new double[Count];
        for (int i = 0; i < Count; i++)
        {
            double want = RunOff;
            for (int back = 0; back < 40; back += 4) if (-Curvature[Mod(i - back)] * side > 1 / 170.0) { want = RunOff * 1.5; break; }
            var (nx, ny) = Left(i);
            for (; want > 2; want -= 1)
            {
                double qx = X[i] + side * nx * (Half[i] + want), qy = Y[i] + side * ny * (Half[i] + want);
                bool clear = true;
                for (int j = 0; j < Count && clear; j += 2)
                {
                    double d = Dist(qx, qy, X[j], Y[j]) - Half[j];
                    clear = d >= want - 0.5;
                    if (d > 80) j += (int)((d - 60) / StepM / 2) * 2;                       // nothing nearer for a while along the road
                }
                if (clear) break;
            }
            off[i] = Math.Max(want, 2);
        }
        foreach (var c in Crossings)                  // on a bridge the barrier stands at the road's edge, and under one close to it
        {
            double reach = Span(c);
            for (int i = 0; i < Count; i++)
                if (Along(i, c.Over) <= reach) off[i] = EdgeOver;
                else if (Along(i, c.Under) <= reach) off[i] = Math.Min(off[i], 3);
        }
        for (int pass = 0; pass < 2; pass++)          // no steps: a gap in the barrier would let a car through
        {
            for (int i = 0; i < 2 * Count; i++) off[i % Count] = Math.Min(off[i % Count], off[Mod(i - 1)] + 0.5);
            for (int i = 2 * Count; i > 0; i--) off[i % Count] = Math.Min(off[i % Count], off[Mod(i + 1)] + 0.5);
        }
        return off;
    }

    private const double EdgeOver = 1;
    private double Bank(Crossing c) => Math.Max(0.6, (Z[c.Over] - Z[c.Under]) / 25);      // slope of the earth beside the lower road
    /// <summary>At most how far a bridge reaches from the crossing, along the upper road [m].</summary>
    private double Span(Crossing c) => (Half[c.Under] + 6 + (Z[c.Over] - Z[c.Under]) / Bank(c) + Half[c.Over] + 2) / c.Sine + 6;

    /// <summary>The land near a bridge lies no higher than this: level beside the lower road, then a slope up to where the upper road stands on earth again.</summary>
    private double Cap(Crossing c, double x, double y)
    {
        double cap = double.PositiveInfinity, bank = Bank(c);
        for (int k = -(int)(90 / StepM); k <= 90 / StepM; k++)
        {
            int i = Mod(c.Under + k);
            double off = Math.Max(Off(1)[i], Off(-1)[i]);
            cap = Math.Min(cap, Z[i] - Sink + bank * Math.Max(0, Dist(x, y, X[i], Y[i]) - Half[i] - off - 3));
        }
        return cap;
    }

    /// <summary>The stretches that lie on a deck. A track with problems has none.</summary>
    public List<Bridge> Bridges
    {
        get
        {
            if (_bridges != null) return _bridges;
            _bridges = [];
            _deck = new bool[Count];
            if (Problems.Count > 0) return _bridges;
            foreach (var c in Crossings)
            {
                int reach = (int)(Span(c) / StepM), lo = 0, hi = 0;
                for (int k = -reach; k <= reach; k++)
                {
                    int i = Mod(c.Over + k);
                    var (lx, ly) = Left(i);
                    double e = Half[i] + EdgeOver + 1;
                    if (!new[] { -e, 0, e }.Any(o => Cap(c, X[i] + o * lx, Y[i] + o * ly) < Z[i] - Sink - 0.05)) continue;
                    lo = Math.Min(lo, k); hi = Math.Max(hi, k);
                }
                for (int k = lo; k <= hi; k++) _deck[Mod(c.Over + k)] = true;
                int from = Mod(c.Over + lo - 2);
                _bridges.Add(new(from, from + hi - lo + 4, c.Over, c.Under));
            }
            return _bridges;
        }
    }

    private (double X, double Y) Left(int i)
    {
        int a = Mod(i - 1), b = Mod(i + 1);
        double tx = X[b] - X[a], ty = Y[b] - Y[a], l = Math.Max(1e-9, Math.Sqrt(tx * tx + ty * ty));
        return (-ty / l, tx / l);
    }

    /// <summary>Bends that turn more than 25 degrees: the sample where each is tightest.</summary>
    public List<int> Corners()
    {
        var found = new List<int>();
        int from = 0;
        while (from < Count && Math.Abs(Curvature[from]) > 1 / 200.0) from++;
        if (from == Count) return found;
        for (int k = 0; k < Count;)
        {
            int i = Mod(from + k);
            int sign = Math.Sign(Curvature[i]);
            if (Math.Abs(Curvature[i]) <= 1 / 200.0) { k++; continue; }
            double turned = 0;
            int apex = i;
            for (; k < Count; k++)
            {
                i = Mod(from + k);
                if (Curvature[i] * sign <= 1 / 200.0) break;
                turned += Math.Abs(Curvature[i]) * StepM;
                if (Math.Abs(Curvature[i]) > Math.Abs(Curvature[apex])) apex = i;
            }
            if (turned > 25 * Math.PI / 180) found.Add(apex);
        }
        found.Sort();
        return found;
    }

    /// <summary>Metres inside (+) a gravel trap along the road: outside the bends, from the tightest part on.</summary>
    private double[] Traps(int side, double[] off)
    {
        var on = new bool[Count];
        foreach (int c in Corners())
        {
            if (-Curvature[c] * side <= 0 || Math.Abs(Curvature[c]) > 1 / 14.0 || Dirt[c]) continue;
            for (int k = -(int)(12 / StepM); k < 46 / StepM; k++) on[Mod(c + k)] |= off[Mod(c + k)] > 8 && !Dirt[Mod(c + k)];
        }
        var o = new double[Count];
        for (int i = 0; i < Count; i++)
        {
            int k = 0;
            while (k < 5 && on[Mod(i + k)] == on[i] && on[Mod(i - k)] == on[i]) k++;
            o[i] = (on[i] ? 1 : -1) * k * StepM;
        }
        return o;
    }

    /// <summary>Which lap sample is nearest, on a grid of 2 m squares.</summary>
    private sealed class NearMap
    {
        public readonly double X0, Y0; public readonly int W, H;
        private readonly int[] _i; private readonly TrackPlan _t;
        public NearMap(TrackPlan t, double x0, double y0, int w, int h)
        {
            (_t, X0, Y0, W, H) = (t, x0, y0, w, h);
            _i = new int[w * h];
            Array.Fill(_i, -1);
            _ = t.Bridges;
            for (int k = 0; k < t.Count; k++) if (!t._deck[k]) _i[Index(t.X[k], t.Y[k])] = k;      // what is on a bridge has no land of its own
            for (int pass = 0; pass < 2; pass++)
            {
                for (int y = 0; y < h; y++)
                {
                    for (int x = 0; x < w; x++) { Try(x, y, x - 1, y); Try(x, y, x, y - 1); Try(x, y, x - 1, y - 1); Try(x, y, x + 1, y - 1); }
                    for (int x = w - 1; x >= 0; x--) Try(x, y, x + 1, y);
                }
                for (int y = h - 1; y >= 0; y--)
                {
                    for (int x = w - 1; x >= 0; x--) { Try(x, y, x + 1, y); Try(x, y, x, y + 1); Try(x, y, x + 1, y + 1); Try(x, y, x - 1, y + 1); }
                    for (int x = 0; x < w; x++) Try(x, y, x - 1, y);
                }
            }
        }
        private int Index(double x, double y) => Math.Clamp((int)((y - Y0) / Pixel), 0, H - 1) * W + Math.Clamp((int)((x - X0) / Pixel), 0, W - 1);
        private double Away(int x, int y, int k) { double dx = X0 + (x + 0.5) * Pixel - _t.X[k], dy = Y0 + (y + 0.5) * Pixel - _t.Y[k]; return dx * dx + dy * dy; }
        private void Try(int x, int y, int fx, int fy)
        {
            if (fx < 0 || fy < 0 || fx >= W || fy >= H) return;
            int k = _i[fy * W + fx], me = y * W + x;
            if (k >= 0 && (_i[me] < 0 || Away(x, y, k) < Away(x, y, _i[me]))) _i[me] = k;
        }
        public bool In(double x, double y) => x > X0 + 20 && y > Y0 + 20 && x < X0 + W * Pixel - 20 && y < Y0 + H * Pixel - 20;
        /// <summary>Nearest sample, metres to it, and the side of the road (+1 = left).</summary>
        public (int I, double D, int Side) At(double x, double y)
        {
            int best = _i[Index(x, y)];
            double bd = Dist(x, y, _t.X[best], _t.Y[best]);
            for (int k = -3, c = best; k <= 3; k++)
            {
                int j = _t.Mod(c + k);
                double d = Dist(x, y, _t.X[j], _t.Y[j]);
                if (d < bd && !_t._deck[j]) (bd, best) = (d, j);
            }
            var (nx, ny) = _t.Left(best);
            return (best, bd, (x - _t.X[best]) * nx + (y - _t.Y[best]) * ny >= 0 ? 1 : -1);
        }
    }

    // ------------------------------------------------------------------- the files --

    private static readonly JsonSerializerOptions Plain = new() { Encoder = System.Text.Encodings.Web.JavaScriptEncoder.UnsafeRelaxedJsonEscaping };
    private const string By = "Track made in the game's track builder.";
    private const string Frame = "ISO 8855 earth frame: x east, y north, z up; metres; origin on the start line";
    private static void Save(string path, object data) => File.WriteAllText(path, JsonSerializer.Serialize(data, Plain));

    private double[]? _left, _right;
    private double[] Off(int side) => side > 0 ? _left ??= Barrier(1) : _right ??= Barrier(-1);

    /// <summary>The road: what the physics, the menus' maps and the computer drivers read. Quick.</summary>
    public void WriteRoad(string dir, string id, string name, string look = "concrete")
    {
        if (Problems.Count > 0) throw new InvalidOperationException(Problems[0].Text);
        Directory.CreateDirectory(dir);
        var inv = CultureInfo.InvariantCulture;
        bool dirt = Dirt.Any(d => d);
        var csv = new StringBuilder("s_m,x_m,y_m,z_m,width_left_m,width_right_m,bank_rad" + (dirt ? ",surface\n" : "\n"));
        for (int i = 0; i < Count; i++)
            csv.Append(string.Format(inv, "{0:0.000},{1:0.000},{2:0.000},{3:0.000},{4:0.00},{4:0.00},0.0", i * StepM, X[i] - X[0], Y[i] - Y[0], Z[i] - Z[0], Half[i])).Append(dirt ? (Dirt[i] ? ",dirt\n" : ",asphalt\n") : "\n");
        File.WriteAllText(Path.Combine(dir, id + ".csv"), csv.ToString());
        var corners = Corners().Select((c, k) => new Dictionary<string, object> { ["name"] = $"Turn {k + 1}", ["s_m"] = Math.Round(c * StepM, 1), ["dir"] = Curvature[c] > 0 ? "left" : "right" }).ToArray();
        double[] Row(int side) => [.. Off(side).Where((_, i) => i % 2 == 0).Select(v => Math.Round(v, 1))];
        var (l, r) = (Row(1), Row(-1));
        Save(Path.Combine(dir, id + ".json"), new Dictionary<string, object>
        {
            ["schema_version"] = 1, ["name"] = name, ["layout"] = "Built in the game", ["attribution"] = By, ["frame"] = Frame, ["closed"] = true, ["length_m"] = Math.Round(Length, 3),
            ["sample_spacing_m"] = StepM, ["sector_start_s_m"] = new[] { 0, Math.Round(Length / 3, 3), Math.Round(2 * Length / 3, 3) }, ["min_radius_m"] = Math.Round(TightestM, 1),
            ["height_range_m"] = Math.Round(HeightRange, 1), ["corners"] = corners, ["themes"] = Seed % 3 == 0 ? new[] { "bales" } : Seed % 3 == 1 ? new[] { "sheep" } : new[] { "sheep", "bales" },
            ["bridges"] = Bridges.Select(b => new Dictionary<string, object> { ["from"] = b.From, ["to"] = b.To, ["over"] = b.Over, ["under"] = b.Under }).ToArray(), ["bridge_look"] = look,
            ["barrier_every"] = 2, ["barrier_left_m"] = l, ["barrier_right_m"] = r, ["verge_left_m"] = l, ["verge_right_m"] = r,
        });
    }

    /// <summary>Fixed by the drawing, so a track looks the same every time.</summary>
    private int Seed => (int)(Math.Abs(Length * 7 + X.Max() * 3 - Y.Min() * 5) % 100000);

    /// <summary>The land as it was worked out: heights on a grid, how high it goes on further out, and the look of any spot.</summary>
    private sealed class Made
    {
        public required double X0, Y0; public required int Nx, Ny, W, H; public required double[] Heights; public required double[] Phase;
        public required Func<double, double, double, double> Land; public required Dictionary<string, object> Scene;
        /// <summary>At x, y: metres inside a gravel trap, a wood, and the mown strip between the barriers.</summary>
        public required Func<double, double, (double Gravel, double Wood, double Mown)> Look;
    }

    private Made MakeLand()
    {
        if (Problems.Count > 0) throw new InvalidOperationException(Problems[0].Text);
        double x0 = Math.Floor((X.Min() - X[0] - Margin) / Cell) * Cell + X[0], y0 = Math.Floor((Y.Min() - Y[0] - Margin) / Cell) * Cell + Y[0];
        int nx = (int)Math.Ceiling((X.Max() + Margin - x0) / Cell) + 1, ny = (int)Math.Ceiling((Y.Max() + Margin - y0) / Cell) + 1;
        int cw = (int)((nx - 1) * Cell / Pixel), ch = (int)((ny - 1) * Cell / Pixel);
        var near = new NearMap(this, x0, y0, cw, ch);
        var (offL, offR) = (Off(1), Off(-1));
        var rng = new Random(Seed);
        double[] ph = [.. Enumerable.Range(0, 12).Select(_ => rng.NextDouble() * 2 * Math.PI)];
        double wave = 1.5 + 0.12 * HeightRange;
        double Hills(double x, double y) => wave * (Math.Sin(x / 61 + ph[0]) * Math.Cos(y / 74 + ph[1]) + 0.8 * Math.Sin((x + 2 * y) / 197 + ph[2]) + 0.6 * Math.Cos((2 * x - y) / 143 + ph[3]));
        int skip = Math.Max(1, Count / 250);         // the land follows the whole road, each part of it the nearest stretches most
        double Land(double x, double y, double d)
        {
            double sum = 0, w = 0;
            for (int i = 0; i < Count; i += skip)
            {
                if (_deck[i]) continue;
                double q = (x - X[i]) * (x - X[i]) + (y - Y[i]) * (y - Y[i]) + 25, v = 1 / (q * q);
                sum += v * Z[i]; w += v;
            }
            double t = Math.Clamp((d - 20) / 130, 0, 1);
            return sum / w + Hills(x, y) * t * t * (3 - 2 * t);
        }
        var h = new double[nx * ny];
        System.Threading.Tasks.Parallel.For(0, ny, iy =>
        {
            for (int ix = 0; ix < nx; ix++)
            {
                double x = x0 + ix * Cell, y = y0 + iy * Cell;
                var (i, d, side) = near.At(x, y);
                double t = Math.Clamp((d - Half[i] - (side > 0 ? offL : offR)[i] - 6) / Blend, 0, 1), m = t * t * (3 - 2 * t);
                h[iy * nx + ix] = (Z[i] - Sink) * (1 - m) + (m > 0 ? Land(x, y, d) * m : 0);
            }
        });
        // The squares are 6 m: where a hill or another stretch would show through the road or its verge, push the land down.
        for (int i = 0; i < Count; i++)
        {
            if (_deck[i]) continue;
            var (lx, ly) = Left(i);
            for (double o = -Half[i] - offR[i] - 1; o <= Half[i] + offL[i] + 1; o += 1.5)
            {
                int ix = Math.Clamp((int)((X[i] + lx * o - x0) / Cell), 0, nx - 2), iy = Math.Clamp((int)((Y[i] + ly * o - y0) / Cell), 0, ny - 2);
                foreach (int k in new[] { iy * nx + ix, iy * nx + ix + 1, (iy + 1) * nx + ix, (iy + 1) * nx + ix + 1 }) h[k] = Math.Min(h[k], Z[i] - Sink);
            }
        }
        foreach (var c in Crossings)                  // an open cutting under every bridge
            for (int iy = 0; iy < ny; iy++)
                for (int ix = 0; ix < nx; ix++)
                    if (Dist(x0 + ix * Cell, y0 + iy * Cell, c.X, c.Y) < 90) h[iy * nx + ix] = Math.Min(h[iy * nx + ix], Cap(c, x0 + ix * Cell, y0 + iy * Cell));

        var (trapL, trapR) = (Traps(1, offL), Traps(-1, offR));
        var clear = new List<(double X, double Y, double R)>();
        var decks = Enumerable.Range(0, Count).Where(i => _deck[i]).ToArray();
        foreach (int i in decks) clear.Add((X[i], Y[i], Half[i] + 8));
        var scene = Scene(near, rng, clear, offL, offR);
        double Patch(double x, double y)
        {
            double v = 0;
            for (int k = 0; k < 3; k++)
            {
                double a = ph[6 + k], size = new[] { 88.0, 53.0, 30.0 }[k], c = Math.Cos(a), s = Math.Sin(a);
                v += Math.Sin((x * c + y * s) / size * 2 + ph[9 + k]) * Math.Sin((y * c - x * s) / size * 2 + a);
            }
            return v / 2;
        }
        (double, double, double) Look(double x, double y)
        {
            var (i, d, side) = near.At(x, y);
            double edge = d - Half[i], off = (side > 0 ? offL : offR)[i];
            double gravel = Math.Min((side > 0 ? trapL : trapR)[i], Math.Min(edge - 3, off - 0.5 - edge));
            double open = edge - off - 12, mown = off + 4 - edge;
            foreach (var q in clear) open = Math.Min(open, Dist(x, y, q.X, q.Y) - q.R);
            foreach (int k in decks) mown = Math.Max(mown, Half[k] + 5 - Dist(x, y, X[k], Y[k]));           // nothing grows up through a bridge
            return (gravel, Math.Min(open, 14 * (Patch(x, y) + 0.2 * Math.Clamp(edge / 120, 0, 1) - 0.52)), mown);
        }
        return new Made { X0 = x0, Y0 = y0, Nx = nx, Ny = ny, W = cw, H = ch, Heights = h, Phase = ph, Land = Land, Scene = scene, Look = Look };
    }

    /// <summary>The land, the ground's colours and what stands on it, beside the road file. About a second.
    /// <paramref name="saveCover"/> writes the ground map: path, RGBA bytes, width, height.</summary>
    public void WriteGround(string dir, string id, Action<string, byte[], int, int> saveCover)
    {
        var g = MakeLand();
        var (x0, y0, nx, ny, cw, ch, ph) = (g.X0, g.Y0, g.Nx, g.Ny, g.W, g.H, g.Phase);
        Floats(Path.Combine(dir, id + "_ground.f32"), g.Heights.Select(v => v - Z[0]));

        double fx = x0 - FarReach, fy = y0 - FarReach;
        int fnx = (int)Math.Ceiling(((nx - 1) * Cell + 2 * FarReach) / FarCell) + 1, fny = (int)Math.Ceiling(((ny - 1) * Cell + 2 * FarReach) / FarCell) + 1;
        double mx = (X.Max() + X.Min()) / 2, my = (Y.Max() + Y.Min()) / 2, reach = Math.Max(X.Max() - X.Min(), Y.Max() - Y.Min()) / 2 + Margin;
        var far = new double[fnx * fny];
        System.Threading.Tasks.Parallel.For(0, fny, j =>
        {
            for (int i = 0; i < fnx; i++)
            {
                double x = fx + i * FarCell, y = fy + j * FarCell, away = Math.Clamp((Dist(x, y, mx, my) - 1.5 * reach) / 2000, 0, 1);
                far[j * fnx + i] = g.Land(x, y, 1000) - Z[0] + 60 * away * (1 + 0.6 * Math.Sin(x / 550 + ph[4]) * Math.Cos(y / 660 + ph[5]));
            }
        });
        Floats(Path.Combine(dir, id + "_far_ground.f32"), far);

        Save(Path.Combine(dir, id + "_scene.json"), g.Scene);
        var cover = new byte[cw * ch * 4];
        System.Threading.Tasks.Parallel.For(0, ch, r =>
        {
            for (int c = 0; c < cw; c++)
            {
                double x = x0 + (c + 0.5) * Pixel, y = y0 + (r + 0.5) * Pixel;
                var (gravel, wood, mown) = g.Look(x, y);
                int k = 4 * (r * cw + c);
                byte B(double m) => (byte)Math.Clamp(Math.Round(128 + m * PerM), 0, 255);
                cover[k] = B(-8); cover[k + 1] = B(gravel); cover[k + 2] = B(wood); cover[k + 3] = B(mown);
            }
        });
        saveCover(Path.Combine(dir, id + "_cover.bin"), cover, cw, ch);
        // Last, because the game takes this file as the sign that the rest is there.
        Save(Path.Combine(dir, id + "_ground.json"), new Dictionary<string, object>
        {
            ["schema_version"] = 1, ["attribution"] = By, ["frame"] = Frame, ["heights_file"] = id + "_ground.f32", ["x0_m"] = x0 - X[0], ["y0_m"] = y0 - Y[0], ["cell_m"] = Cell, ["nx"] = nx, ["ny"] = ny,
            ["far"] = new Dictionary<string, object> { ["file"] = id + "_far_ground.f32", ["x0_m"] = fx - X[0], ["y0_m"] = fy - Y[0], ["cell_m"] = FarCell, ["nx"] = fnx, ["ny"] = fny },
            ["cover"] = new Dictionary<string, object> { ["file"] = id + "_cover.bin", ["cell_m"] = Pixel, ["bands"] = new[] { "tarmac", "gravel", "wood", "mown" }, ["zero"] = 128, ["per_m"] = PerM },
        });
    }

    /// <summary>A light model to look at before the track is loaded. Heights and places as drawn, not moved to the start line.
    /// Land: a grid of Nx by Ny, each with its height and what it is (0 grass, 1 mown, 2 gravel, 3 wood floor). Trees: x, y, height of the ground, size.</summary>
    public sealed record Model(double X0, double Y0, double Cell, int Nx, int Ny, float[] Heights, byte[] Kinds, List<(double X, double Y, double Z, double Size)> Trees,
        List<(string Kind, double X, double Y, double Z, double Yaw, double Length, double Width)> Houses, double[] Left, double[] Right, List<Bridge> Bridges);

    public Model Preview()
    {
        if (Problems.Count > 0) throw new InvalidOperationException(Problems[0].Text);
        var g = MakeLand();
        int step = g.Nx * g.Ny > 45000 ? 2 : 1, nx = (g.Nx - 1) / step + 1, ny = (g.Ny - 1) / step + 1;
        double At(double x, double y) => g.Heights[Math.Clamp((int)Math.Round((y - g.Y0) / Cell), 0, g.Ny - 1) * g.Nx + Math.Clamp((int)Math.Round((x - g.X0) / Cell), 0, g.Nx - 1)];
        var h = new float[nx * ny]; var kind = new byte[nx * ny];
        System.Threading.Tasks.Parallel.For(0, ny, j =>
        {
            for (int i = 0; i < nx; i++)
            {
                double low = double.PositiveInfinity, x = g.X0 + i * step * Cell, y = g.Y0 + j * step * Cell;
                for (int a = 1 - step; a < step; a++)               // the lowest around, or a coarse grid would stick out of the road
                    for (int b = 1 - step; b < step; b++) low = Math.Min(low, g.Heights[Math.Clamp(j * step + a, 0, g.Ny - 1) * g.Nx + Math.Clamp(i * step + b, 0, g.Nx - 1)]);
                var (gravel, wood, mown) = g.Look(x, y);
                h[j * nx + i] = (float)low; kind[j * nx + i] = (byte)(gravel > 0 ? 2 : mown > 0 ? 1 : wood > 0 ? 3 : 0);
            }
        });
        var rng = new Random(Seed);
        var trees = new List<(double, double, double, double)>();
        double pitch = Math.Max(13, Math.Sqrt((g.Nx * Cell) * (g.Ny * Cell) / 9000));
        for (double y = g.Y0 + 8; y < g.Y0 + (g.Ny - 2) * Cell; y += pitch)
            for (double x = g.X0 + 8; x < g.X0 + (g.Nx - 2) * Cell; x += pitch)
            {
                double px = x + pitch * 0.7 * rng.NextDouble(), py = y + pitch * 0.7 * rng.NextDouble(), size = 0.8 + 0.6 * rng.NextDouble();
                if (g.Look(px, py).Wood > 0.5) trees.Add((px, py, At(px, py), size));
            }
        foreach (var t in (List<double[]>)g.Scene["trees"]) trees.Add((t[0] + X[0], t[1] + Y[0], At(t[0] + X[0], t[1] + Y[0]), 1.1));
        var houses = new List<(string, double, double, double, double, double, double)>();
        foreach (var b in (List<object>)g.Scene["buildings"])
        {
            var d = (Dictionary<string, object>)b; var q = (double[])d["r"];
            houses.Add(((string)d["k"], q[0] + X[0], q[1] + Y[0], At(q[0] + X[0], q[1] + Y[0]), q[2], q[3], q[4]));
        }
        return new(g.X0, g.Y0, step * Cell, nx, ny, h, kind, trees, houses, Off(1), Off(-1), Bridges);
    }

    private static void Floats(string path, IEnumerable<double> v)
    {
        var f = v.Select(d => (float)d).ToArray();
        var b = new byte[4 * f.Length];
        Buffer.BlockCopy(f, 0, b, 0, b.Length);
        File.WriteAllBytes(path, b);
    }

    /// <summary>Stands at the start and the tightest bends, a race office with a car park, sheds, hedges and lone trees, wherever there is room.</summary>
    private Dictionary<string, object> Scene(NearMap near, Random rng, List<(double X, double Y, double R)> clear, double[] offL, double[] offR)
    {
        var buildings = new List<object>();
        var parked = new List<object>();
        double R1(double v) => Math.Round(v, 1);
        bool Free(double x, double y, double r)
        {
            var (i, d, side) = near.At(x, y);
            return d - Half[i] - (side > 0 ? offL : offR)[i] > r + 3 && clear.All(q => Dist(q.X, q.Y, x, y) > q.R + r);
        }
        bool Put(string kind, int i, int side, double len, double wid, double back)
        {
            i = Mod(i);
            var (lx, ly) = Left(i);
            double o = Half[i] + (side > 0 ? offL : offR)[i] + back + wid / 2, x = X[i] + side * lx * o, y = Y[i] + side * ly * o, yaw = Math.Atan2(-lx, ly);
            // The corners must be clear of the barriers, not a whole circle round the building: a stand is long.
            var (c, s) = (Math.Cos(yaw), Math.Sin(yaw));
            foreach (double a in new[] { -0.5, 0, 0.5 })
                foreach (double b in new[] { -0.5, 0.5 })
                    if (!Free(x + a * len * c - b * wid * s, y + a * len * s + b * wid * c, 0)) return false;
            clear.Add((x, y, len / 2 + 14));
            buildings.Add(new Dictionary<string, object> { ["k"] = kind, ["r"] = new[] { R1(x - X[0]), R1(y - Y[0]), Math.Round(yaw, 4), len, wid }, ["to"] = new[] { R1(X[i] - X[0]), R1(Y[i] - Y[0]) }, ["d"] = R1(o - Half[i]) });
            return true;
        }
        int m30 = (int)(30 / StepM);
        int home = 0;
        foreach (int side in new[] { 1, -1 })
            if (Put("stand", m30 / 3, side, 44, 10, 5)) { home = side; break; }
        foreach (int back in new[] { 10, 24 })
        {
            int side = home == 0 ? 1 : -home;
            if (!Put("office", -m30, side, 26, 11, back)) continue;
            // Cars, vans and lorries behind the office.
            var (lx, ly) = Left(Mod(-m30));
            for (int row = 0; row < 4; row++)
                for (int col = -5; col <= 5; col++)
                {
                    int i = Mod(-m30);
                    double o = Half[i] + (side > 0 ? offL : offR)[i] + back + 24 + 11 * row, a = 4.6 * col;
                    double x = X[i] + side * lx * o + ly * a, y = Y[i] + side * ly * o - lx * a;
                    if (rng.NextDouble() < 0.25 || !near.In(x, y) || near.At(x, y) is var (k, d, sd) && d - Half[k] < (sd > 0 ? offL : offR)[k] + 6) continue;
                    if (row == 3 && col % 4 != 0) continue;
                    parked.Add(new[] { R1(x - X[0]), R1(y - Y[0]), Math.Round(Math.Atan2(ly, lx) + (rng.NextDouble() < 0.5 ? Math.PI : 0) + 0.04 * (rng.NextDouble() - 0.5), 3), row == 3 ? 2 : rng.NextDouble() < 0.25 ? 1 : 0 });
                    clear.Add((x, y, 7));
                }
            break;
        }
        foreach (int c in Corners().OrderByDescending(c => Math.Abs(Curvature[c])).Take(4)) Put("stand", c, Curvature[c] > 0 ? -1 : 1, 30, 8, 5);
        for (int t = 0, n = 0; t < 24 && n < 5; t++)
            if (Put(rng.NextDouble() < 0.5 ? "shed" : "house", rng.Next(Count), rng.Next(2) * 2 - 1, 11 + rng.Next(12), 8 + rng.Next(4), 30 + rng.Next(60))) n++;

        var hedges = new List<object>();
        for (int side = -1; side <= 1; side += 2)
            for (int i = rng.Next(60); i < Count; i += 60 + rng.Next(90))
            {
                var line = new List<double[]>();
                double back = 34 + rng.Next(30);
                for (int k = i; k < Math.Min(i + 40 + rng.Next(60), Count); k += 2)
                {
                    var (lx, ly) = Left(k);
                    double o = Half[k] + (side > 0 ? offL : offR)[k] + back, x = X[k] + side * lx * o, y = Y[k] + side * ly * o;
                    if (line.Count > 0 && Dist(line[^1][0], line[^1][1], x - X[0], y - Y[0]) < 4.5) continue;
                    if (!near.In(x, y) || !Free(x, y, 6) || (line.Count > 0 && Dist(line[^1][0], line[^1][1], x - X[0], y - Y[0]) > 9)) break;
                    line.Add([R1(x - X[0]), R1(y - Y[0])]);
                }
                if (line.Count > 6) hedges.Add(line);
            }
        var trees = new List<double[]>();
        for (int t = 0; t < 160; t++)
        {
            int i = rng.Next(Count), side = rng.Next(2) * 2 - 1;
            var (lx, ly) = Left(i);
            double o = Half[i] + (side > 0 ? offL : offR)[i] + 9 + 60 * rng.NextDouble(), x = X[i] + side * lx * o, y = Y[i] + side * ly * o;
            if (near.In(x, y) && Free(x, y, 3)) trees.Add([R1(x - X[0]), R1(y - Y[0])]);
        }
        object[] none = [];
        return new() { ["attribution"] = By, ["buildings"] = buildings, ["hedge"] = hedges, ["fence"] = none, ["wall"] = none, ["trees"] = trees, ["lamps"] = none, ["water"] = none, ["bridges"] = none, ["parked"] = parked };
    }
}
