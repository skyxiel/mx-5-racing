using System;

namespace Mx5.Sim.Race;

/// <summary>
/// Racing line and planned speed round a closed circuit (PHYSICS_MODEL §9, ADR-062). ISO earth frame, one row per centre-line sample.
/// The line is found by relaxation (Coulom's K1999): every point is moved sideways until its curvature is the mean of its
/// neighbours', first with far-apart points, then closer, inside the road less a margin. The speed plan belongs to a car (<see cref="Plan"/>).
/// </summary>
public sealed class RaceLine : Tyres.IDryLine
{
    public const double MarginM = 1.25;                      // car centre to the road edge at the least
    public int Count { get; }
    public double StepM { get; }
    public double LengthM { get; }
    public double[] X { get; }
    public double[] Y { get; }
    public double[] Z { get; }
    public double[] Nx { get; }                              // unit vector to the left
    public double[] Ny { get; }
    public double[] HalfL { get; }
    public double[] HalfR { get; }
    /// <summary>Metres left of the centre line.</summary>
    public double[] Offset { get; }
    /// <summary>Of the racing line, + = left [1/m], and of the centre line.</summary>
    public double[] Curvature { get; }
    public double[] CentreCurvature { get; }
    /// <summary>Vertical curvature, + = dip [1/m], and climb [rad].</summary>
    public double[] Dip { get; }
    public double[] Climb { get; }
    private readonly double[]? _bowl;                        // RoadSurface's curved banking: rise of the high edge, + = left [m]

    public RaceLine(double[] x, double[] y, double[] z, double[] halfLeft, double[] halfRight, double[]? bowl = null)
    {
        _bowl = bowl != null && Array.Exists(bowl, b => b != 0) ? bowl : null;
        int n = Count = x.Length;
        X = x; Y = y; Z = z; HalfL = halfLeft; HalfR = halfRight;
        Nx = new double[n]; Ny = new double[n]; Offset = new double[n];
        Curvature = new double[n]; CentreCurvature = new double[n]; Dip = new double[n]; Climb = new double[n];
        for (int i = 0; i < n; i++)
        {
            int a = (i + n - 1) % n, b = (i + 1) % n;
            LengthM += Math.Sqrt((x[b] - x[i]) * (x[b] - x[i]) + (y[b] - y[i]) * (y[b] - y[i]));
            double tx = x[b] - x[a], ty = y[b] - y[a], l = Math.Sqrt(tx * tx + ty * ty);
            Nx[i] = -ty / l; Ny[i] = tx / l;
        }
        StepM = LengthM / n;
        Relax();
        int w = Math.Max(1, (int)Math.Round(5 / StepM));
        for (int i = 0; i < n; i++)
        {
            int a = Mod(i - w), b = Mod(i + w), f = Mod(i + 3 * w), e = Mod(i - 3 * w);
            Curvature[i] = Bend(a, i, b);
            CentreCurvature[i] = Bend3(x[a], y[a], x[i], y[i], x[b], y[b]);
            double g = 3 * w * StepM;
            Dip[i] = (z[f] - 2 * z[i] + z[e]) / (g * g);
            Climb[i] = Math.Atan((z[b] - z[a]) / (2 * w * StepM));
        }
        Smooth(Curvature, w);
        Smooth(CentreCurvature, w);
    }

    /// <summary>1 within 1.3 m of the racing line, 0 from 2.8 m: the strip the cars dry. Widths ASSUMED.</summary>
    public double Share(double x, double y, ref int hint)
    {
        int best = Nearest(x, y, ref hint);
        double off = Math.Abs((x - X[best]) * Nx[best] + (y - Y[best]) * Ny[best] - Offset[best]), t = Math.Clamp((2.8 - off) / 1.5, 0, 1);
        return t * t * (3 - 2 * t);
    }

    /// <summary>Lap sample nearest a point; hint = the one last time, -1 = unknown.</summary>
    public int Nearest(double x, double y, ref int hint)
    {
        double D(int i) => (x - X[i]) * (x - X[i]) + (y - Y[i]) * (y - Y[i]);
        int best = hint;
        if (best < 0)
        {
            best = 0;
            for (int i = 1; i < Count; i++) if (D(i) < D(best)) best = i;
        }
        for (int n = 0; n < Count; n++)
        {
            int a = Mod(best + 1), b = Mod(best - 1);
            if (D(a) < D(best)) best = a; else if (D(b) < D(best)) best = b; else break;
        }
        return hint = best;
    }

    public int Mod(int i) => ((i % Count) + Count) % Count;

    public (double X, double Y) At(int i, double off) => (X[i] + Nx[i] * off, Y[i] + Ny[i] * off);

    /// <summary>Height of the road at sample i, off metres left of the centre line. [m]</summary>
    public double HeightAt(int i, double off) => Z[i] + (_bowl == null ? 0 : Math.Abs(_bowl[i]) * Road.RoadSurface.BowlAt(off, HalfL[i], HalfR[i], Math.Sign(_bowl[i])).Height);

    /// <summary>Banking in a bend, off metres left of the centre line: sine and cosine of the angle, + = the outside is higher.</summary>
    private (double Sin, double Cos) Lean(int i, double off, double bend)
    {
        if (_bowl == null || _bowl[i] == 0) return (0, 1);
        double t = -Math.Sign(bend) * Math.Abs(_bowl[i]) * Road.RoadSurface.BowlAt(off, HalfL[i], HalfR[i], Math.Sign(_bowl[i])).Slope, c = 1 / Math.Sqrt(1 + t * t);
        return (t * c, c);
    }

    /// <summary>Sideways pull of the banking towards the inside of the bend [m/s2].</summary>
    public double BankPull(int i, double off, double bend) => g * Lean(i, off, bend).Sin;

    private static double Bend3(double ax, double ay, double bx, double by, double cx, double cy)
    {
        double ux = bx - ax, uy = by - ay, vx = cx - bx, vy = cy - by, wx = cx - ax, wy = cy - ay;
        double d = Math.Sqrt((ux * ux + uy * uy) * (vx * vx + vy * vy) * (wx * wx + wy * wy));
        return d < 1e-9 ? 0 : 2 * (ux * vy - uy * vx) / d;
    }

    private double Bend(int a, int i, int b)
    {
        var (ax, ay) = At(a, Offset[a]); var (px, py) = At(i, Offset[i]); var (cx, cy) = At(b, Offset[b]);
        return Bend3(ax, ay, px, py, cx, cy);
    }

    private void Relax()
    {
        int n = Count;
        for (int step = 64; step > 0; step /= 2)
        {
            for (int k = 0; k < 100 * (int)Math.Sqrt(step); k++)
                for (int i = 0; i < n; i += step)
                {
                    int p = Prev(i, step), pp = Prev(p, step), q = Next(i, step), qq = Next(q, step);
                    double before = Bend(pp, p, i), after = Bend(i, q, qq);
                    double lp = Gap(p, i), ln = Gap(i, q);
                    double want = (ln * before + lp * after) / (lp + ln);
                    Move(p, i, q, want, (ln + lp) / 2);
                }
            if (step == 1) break;
            for (int i = 0; i < n; i += step)                       // points in between take the offset between their neighbours
            {
                int q = i + step < n ? i + step : n;
                for (int j = i + 1; j < q; j++)
                {
                    double t = (double)(j - i) / (q - i);
                    Offset[j] = Clamp(j, (1 - t) * Offset[i] + t * Offset[q % n]);
                }
            }
        }
    }

    private int Prev(int i, int step) => i - step >= 0 ? i - step : (Count - 1) / step * step;
    private int Next(int i, int step) => i + step < Count ? i + step : 0;
    private double Gap(int a, int b)
    {
        var (ax, ay) = At(a, Offset[a]); var (bx, by) = At(b, Offset[b]);
        return Math.Sqrt((ax - bx) * (ax - bx) + (ay - by) * (ay - by));
    }

    public double Clamp(int i, double off)
    {
        double hi = Math.Max(HalfL[i] - MarginM, 0), lo = -Math.Max(HalfR[i] - MarginM, 0);
        return Math.Clamp(off, lo, hi);
    }

    private void Move(int a, int i, int b, double want, double gap)
    {
        double old = Offset[i];
        // On the straight between the neighbours first, then sideways by what the wanted bend needs.
        var (ax, ay) = At(a, Offset[a]); var (bx, by) = At(b, Offset[b]);
        double dx = bx - ax, dy = by - ay, den = dx * Ny[i] - dy * Nx[i];
        if (Math.Abs(den) < 1e-9) return;
        double flat = (dy * (X[i] - ax) - dx * (Y[i] - ay)) / den;
        const double d = 0.01;
        Offset[i] = flat + d;
        double perM = Bend(a, i, b) / d;
        if (Math.Abs(perM) < 1e-9 || !double.IsFinite(flat)) { Offset[i] = old; return; }
        Offset[i] = Clamp(i, flat + want / perM);
        _ = gap;
    }

    private void Smooth(double[] v, int w)
    {
        int n = v.Length;
        var o = new double[n];
        for (int i = 0; i < n; i++)
        {
            double s = 0;
            for (int k = -w; k <= w; k++) s += v[Mod(i + k)];
            o[i] = s / (2 * w + 1);
        }
        Array.Copy(o, v, n);
    }

    /// <summary>
    /// Highest speed at every sample: cornering grip with the load a dip or crest adds or takes, then what acceleration and
    /// braking can reach, with the grip a corner leaves over (friction ellipse).
    /// </summary>
    /// <param name="ground">Grip of the ground under the line against tarmac, per sample; null = tarmac all round.</param>
    /// <param name="brakesOnly">Leave out what the engine can reach: the highest speed from which the corners ahead can still be made.</param>
    public double[] Plan(CarLimits car, double pace, double[]? ground = null, bool brakesOnly = false)
    {
        int n = Count;
        var v = new double[n];
        // On a banking the bend itself presses the car on the road, and the slope does part of the turning.
        var lean = new (double Sin, double Cos)[n];
        for (int i = 0; i < n; i++) lean[i] = Lean(i, Offset[i], Curvature[i]);
        double Load(int i, double speed) => (PerKg(i, speed, car, lean[i].Cos) + speed * speed * Math.Abs(Curvature[i]) * lean[i].Sin) * (ground?[i] ?? 1);
        double Side(int i, double speed) => Math.Abs(speed * speed * Math.Abs(Curvature[i]) * lean[i].Cos - g * lean[i].Sin);
        for (int i = 0; i < n; i++) v[i] = CornerSpeed(i, Math.Max(Math.Abs(Curvature[i]), 1e-5), car, pace * (ground?[i] ?? 1), lean[i]);
        for (int pass = 0; pass < 2; pass++)
        {
            for (int c = 0; c < n && !brakesOnly; c++)
            {
                int i = c, j = Mod(c + 1);
                double grip = pace * car.MuLong * Load(i, v[i]), lat = Side(i, v[i]) / (pace * car.MuLat * Load(i, v[i]));
                double a = Math.Min(grip * 0.6, car.PowerPerKg / Math.Max(v[i], 5)) * Math.Sqrt(Math.Max(1 - lat * lat, 0))
                    - car.DragPerKg * v[i] * v[i] - g * Math.Sin(Climb[i]);
                v[j] = Math.Min(v[j], Math.Sqrt(Math.Max(v[i] * v[i] + 2 * a * StepM, 9)));
            }
            for (int c = 2 * n - 1; c >= n; c--)
            {
                int i = Mod(c), j = Mod(c - 1);
                double grip = pace * car.MuLong * Load(j, v[i]), lat = Side(j, v[i]) / (pace * car.MuLat * Load(j, v[i]));
                double a = grip * 0.88 * Math.Max(1 - Math.Pow(Math.Min(lat, 1), 1.6), 0.03) + car.DragPerKg * v[i] * v[i] + g * Math.Sin(Climb[j]);
                v[j] = Math.Min(v[j], Math.Sqrt(v[i] * v[i] + 2 * Math.Max(a, 0.5) * StepM));
            }
        }
        return v;
    }

    private const double g = 9.80665;

    /// <summary>What presses each kilogram of the car on the road at sample i: slope, crests and dips, wings. [N/kg]</summary>
    private double PerKg(int i, double speed, in CarLimits car, double cosLean) => Math.Max(g * cosLean * Math.Cos(Climb[i]) + Dip[i] * speed * speed + car.LiftPerKg * speed * speed, 0.35 * g);

    /// <summary>Speed for a bend (+ = left) at sample i, off metres left of the centre line. [m/s]</summary>
    public double CornerSpeed(int i, double bend, in CarLimits car, double pace, double off) => CornerSpeed(i, Math.Abs(bend), car, pace, Lean(i, off, bend));

    private double CornerSpeed(int i, double curvature, in CarLimits car, double pace, (double Sin, double Cos) lean)
    {
        double s = 30, mu = pace * car.MuLat, hold = lean.Cos - mu * lean.Sin;
        if (hold <= 0) return car.TopMs;
        for (int t = 0; t < 12; t++) s = Math.Min(Math.Sqrt(Math.Max(mu * PerKg(i, s, car, lean.Cos) + g * lean.Sin, 0) / (curvature * hold)), car.TopMs);
        return s;
    }
}

/// <summary>What a car can do, for the speed plan. Everything comes from its <see cref="Parameters.CarSpec"/>.</summary>
public readonly record struct CarLimits(double MuLat, double MuLong, double PowerPerKg, double DragPerKg, double LiftPerKg, double TopMs)
{
    /// <param name="grip">Weather and surface scale on the tyres (1 = dry tarmac).</param>
    public static CarLimits Of(Model.Vehicle v, double grip = 1)
    {
        var sp = v.Spec;
        double load = sp.MassKg * 9.80665 / 4;
        // The loaded outside pair carries most of the car in a corner, at the grip that load leaves it.
        var (fx, fy) = v.Tyre.PeakMuAt(1.6 * load);
        var (rx, ry) = v.TyreRear.PeakMuAt(1.6 * load);
        double power = 0;
        for (int i = 0; i < sp.Engine.WotSpeedRadS.Length; i++) power = Math.Max(power, sp.Engine.WotSpeedRadS[i] * sp.Engine.WotTorqueNm[i]);
        double rho = sp.Aero.AirDensityKgM3, eta = sp.Drivetrain.Efficiency;
        double drag = 0.5 * rho * sp.Aero.DragAreaM2 / sp.MassKg;
        double gearTop = sp.Engine.RevLimitRadS / sp.Drivetrain.OverallRatio(sp.Drivetrain.GearCount) * sp.TyreAt(2).RollingRadiusM;
        return new CarLimits(grip * Math.Min(fy, ry), grip * Math.Min(fx, rx), 0.92 * eta * power / sp.MassKg, drag,
            -0.5 * rho * (sp.Aero.LiftAreaFrontM2 + sp.Aero.LiftAreaRearM2) / sp.MassKg, gearTop);
    }
}
