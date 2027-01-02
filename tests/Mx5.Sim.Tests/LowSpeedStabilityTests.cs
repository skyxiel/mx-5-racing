using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text;
using System.Text.Json;
using Mx5.Sim.Headless;
using Mx5.Sim.Model;
using Mx5.Sim.Parameters;
using Xunit;
using Xunit.Abstractions;

namespace Mx5.Sim.Tests;

// =====================================================================================================================
// Phase 2 WP-2 (P2 Part 8, KL-047): low-speed driven-wheel stability investigation.
// Write-up: docs/phase2/KL-047_Investigation.md. Plots: docs/phase2/Low_Speed_Stability_Tests/.
// INVESTIGATION TESTS: they read the sim and never change it. Spec/settings changes below are in-memory test copies
// used to separate hypotheses (never parameter proposals, ADR-019). Most checks are REPORT ONLY (printed); the
// asserts are limited to facts that hold today (finite results, the identified mode matches its analytic oracle).
// Full-rate (1920 Hz) CSV traces are written only when the environment variable MX5_PHASE2_TELEMETRY=1 is set, to
// telemetry/phase2/<group>/ (plots: python -I docs/phase2/_generators/plot_phase2_investigations.py).
// =====================================================================================================================

/// <summary>Per-substep recorder (1920 Hz) of the channels P2 §8.2 asks for, plus stick/slip flags.</summary>
internal sealed class SubstepTrace
{
    public double Dt;
    public readonly List<double> T = [], Vx = [], Engine = [], EngineTq = [], ClutchTq = [], LsdTq = [], Carrier = [];
    public readonly List<double> Throttle = [], ClutchPedal = [], BrakePedal = [], Steer = [];
    public readonly List<int> Gear = [];
    public readonly List<bool> ClutchStuck = [], LsdStuck = [];
    public readonly List<double>[] Omega = New(), Kappa = New(), Fx = New(), Fn = New(), BrakeTq = New(), Drive = New(), WheelV = New();
    public readonly List<bool>[] BrakeStuck = [[], [], [], []];
    private static List<double>[] New() => [[], [], [], []];
    public int Count => T.Count;

    public void Add(Vehicle v, in DriverInputs u)
    {
        var s = v.State; var d = v.Diag;
        Dt = v.Dt;
        T.Add(v.SimTimeS);
        Vec3 hx = s.OrientationEB.ToMatrix() * Vec3.UnitX;
        Vx.Add(s.VelocityE.Dot(hx));
        Engine.Add(s.EngineSpeed); EngineTq.Add(d.EngineTorque); ClutchTq.Add(d.ClutchTorque); LsdTq.Add(d.LsdTorque);
        Carrier.Add(s.CarrierTorque); Throttle.Add(u.Throttle); ClutchPedal.Add(u.Clutch); BrakePedal.Add(u.Brake); Steer.Add(u.SteerCmd);
        Gear.Add(s.Gear); ClutchStuck.Add(s.ClutchStuck); LsdStuck.Add(s.LsdStuck);
        for (int i = 0; i < 4; i++)
        {
            Omega[i].Add(s.WheelSpin[i]); Kappa[i].Add(s.SlipKappa[i]); Fx[i].Add(d.Fx[i]); Fn[i].Add(d.NormalLoad[i]);
            BrakeTq[i].Add(d.BrakeTorque[i]); BrakeStuck[i].Add(s.BrakeStuck[i]);
            WheelV[i].Add(s.WheelSpin[i] * v.Spec.TyreAt(i).RollingRadiusM);
        }
        // Drive torque on each rear wheel: half the carrier torque -/+ the LSD constraint torque (Row RL -0.5, RR +0.5).
        Drive[0].Add(0); Drive[1].Add(0);
        Drive[2].Add(0.5 * s.CarrierTorque - 0.5 * d.LsdTorque);
        Drive[3].Add(0.5 * s.CarrierTorque + 0.5 * d.LsdTorque);
    }

    /// <summary>Counts of stick/slip state changes (H3 clutch, H5 LSD, brakes).</summary>
    public (int Clutch, int Lsd, int Brake) Transitions(int i0 = 0)
    {
        int c = 0, l = 0, b = 0;
        for (int k = Math.Max(1, i0); k < Count; k++)
        {
            if (ClutchStuck[k] != ClutchStuck[k - 1]) c++;
            if (LsdStuck[k] != LsdStuck[k - 1]) l++;
            for (int i = 0; i < 4; i++) if (BrakeStuck[i][k] != BrakeStuck[i][k - 1]) b++;
        }
        return (c, l, b);
    }

    public void WriteCsv(string group, string name)
    {
        if (Environment.GetEnvironmentVariable("MX5_PHASE2_TELEMETRY") != "1") return;
        string root = Path.GetDirectoryName(ParameterDatabase.FindRepoFile("project.godot"))!;
        string dir = Path.Combine(root, "telemetry", "phase2", group);
        Directory.CreateDirectory(dir);
        var ci = CultureInfo.InvariantCulture;
        string safe = new string(name.Select(ch => char.IsLetterOrDigit(ch) || ch == '_' || ch == '.' || ch == '-' ? ch : '_').ToArray());
        using var w = new StreamWriter(Path.Combine(dir, safe + ".csv"), false, new UTF8Encoding(false));
        w.WriteLine($"# Phase 2 investigation trace '{name}', every substep (dt {Dt.ToString("R", ci)} s). SI, ISO 8855. Drive torque = carrier/2 -/+ LSD.");
        var h = new StringBuilder("t_s,vx_ms,throttle,clutch_pedal,brake_pedal,steer_cmd,gear,engine_rads,engine_tq_nm,clutch_tq_nm,clutch_stuck,carrier_tq_nm,lsd_tq_nm,lsd_stuck");
        foreach (var n in new[] { "fl", "fr", "rl", "rr" })
            h.Append($",{n}_omega_rads,{n}_wheel_v_ms,{n}_kappa_lag,{n}_fx_n,{n}_fn_n,{n}_brake_tq_nm,{n}_brake_stuck,{n}_drive_tq_nm");
        w.WriteLine(h.ToString());
        for (int k = 0; k < Count; k++)
        {
            var sb = new StringBuilder();
            void A(double x) { sb.Append(x.ToString("G9", ci)); sb.Append(','); }
            A(T[k]); A(Vx[k]); A(Throttle[k]); A(ClutchPedal[k]); A(BrakePedal[k]); A(Steer[k]); A(Gear[k]); A(Engine[k]); A(EngineTq[k]);
            A(ClutchTq[k]); A(ClutchStuck[k] ? 1 : 0); A(Carrier[k]); A(LsdTq[k]); A(LsdStuck[k] ? 1 : 0);
            for (int i = 0; i < 4; i++) { A(Omega[i][k]); A(WheelV[i][k]); A(Kappa[i][k]); A(Fx[i][k]); A(Fn[i][k]); A(BrakeTq[i][k]); A(BrakeStuck[i][k] ? 1 : 0); A(Drive[i][k]); }
            sb.Length--;
            w.WriteLine(sb.ToString());
        }
    }
}

/// <summary>Signal helpers: detrending, dominant frequency (Hann DFT), AR(2) modal fit, linear 2-state oracle.</summary>
internal static class Sig
{
    /// <summary>x minus its centred moving average over <paramref name="windowS"/>: removes the slow trend.</summary>
    public static double[] HighPass(IReadOnlyList<double> x, double dt, double windowS)
    {
        int n = x.Count, h = Math.Max(1, (int)Math.Round(0.5 * windowS / dt));
        var pre = new double[n + 1];
        for (int i = 0; i < n; i++) pre[i + 1] = pre[i] + x[i];
        var y = new double[n];
        for (int i = 0; i < n; i++)
        {
            int a = Math.Max(0, i - h), b = Math.Min(n, i + h + 1);
            y[i] = x[i] - (pre[b] - pre[a]) / (b - a);
        }
        return y;
    }

    public static double Rms(IReadOnlyList<double> x, int i0, int i1)
    {
        double s = 0; int n = 0;
        for (int i = Math.Max(0, i0); i < Math.Min(x.Count, i1); i++) { s += x[i] * x[i]; n++; }
        return n > 0 ? Math.Sqrt(s / n) : 0;
    }

    /// <summary>Peak of the Hann-windowed amplitude spectrum in [fMin, fMax] (0.25 Hz grid). Amplitude in signal units.</summary>
    public static (double F, double Amp) Dominant(IReadOnlyList<double> x, int i0, int i1, double dt, double fMin = 2, double fMax = 200)
    {
        i0 = Math.Max(0, i0); i1 = Math.Min(x.Count, i1);
        int n = i1 - i0;
        if (n < 16) return (double.NaN, 0);
        double mean = 0; for (int i = i0; i < i1; i++) mean += x[i]; mean /= n;
        var w = new double[n]; double ws = 0;
        for (int k = 0; k < n; k++) { w[k] = 0.5 - 0.5 * Math.Cos(2 * Math.PI * k / (n - 1)); ws += w[k]; }
        double bestF = double.NaN, bestA = 0;
        for (double f = fMin; f <= fMax; f += 0.25)
        {
            double re = 0, im = 0, om = 2 * Math.PI * f * dt;
            for (int k = 0; k < n; k++) { double v = (x[i0 + k] - mean) * w[k]; re += v * Math.Cos(om * k); im -= v * Math.Sin(om * k); }
            double a = 2 * Math.Sqrt(re * re + im * im) / ws;
            if (a > bestA) { bestA = a; bestF = f; }
        }
        return (bestF, bestA);
    }

    /// <summary>
    /// AR(2) + constant least-squares fit y[n] = a1 y[n-1] + a2 y[n-2] + c over [i0, i1); returns the equivalent
    /// continuous mode (natural frequency, damping ratio) of the discrete poles. NaN if a pole is not positive real/complex.
    /// </summary>
    public static (double Wn, double Zeta) Ar2(IReadOnlyList<double> y, int i0, int i1, double dt)
    {
        var m = new double[3, 3]; var r = new double[3];
        for (int k = i0 + 2; k < i1; k++)
        {
            double[] phi = [y[k - 1], y[k - 2], 1.0];
            for (int a = 0; a < 3; a++) { r[a] += phi[a] * y[k]; for (int b = 0; b < 3; b++) m[a, b] += phi[a] * phi[b]; }
        }
        var c = Dense.Solve(new Scratch(), m, r);
        return PolesToMode(c[0], c[1], dt);
    }

    /// <summary>Mode of the discrete characteristic z^2 - a1 z - a2 = 0 (sample time dt).</summary>
    public static (double Wn, double Zeta) PolesToMode(double a1, double a2, double dt)
    {
        double disc = a1 * a1 + 4 * a2;
        if (disc < 0)
        {
            double mag = Math.Sqrt(-a2), ang = Math.Atan2(Math.Sqrt(-disc) / 2, a1 / 2);
            double sr = Math.Log(mag) / dt, si = ang / dt, wn = Math.Sqrt(sr * sr + si * si);
            return (wn, -sr / wn);
        }
        double z1 = a1 / 2 + Math.Sqrt(disc) / 2, z2 = a1 / 2 - Math.Sqrt(disc) / 2;
        if (z1 <= 0 || z2 <= 0) return (double.NaN, double.NaN);
        double s1 = Math.Log(z1) / dt, s2 = Math.Log(z2) / dt;
        if (s1 * s2 <= 0) return (double.NaN, double.NaN);
        double w = Math.Sqrt(s1 * s2);
        return (w, -(s1 + s2) / (2 * w));
    }

    /// <summary>Mode of a real 2x2 continuous matrix A: (natural frequency, damping ratio).</summary>
    public static (double Wn, double Zeta) Mode(double a, double b, double c, double d)
    {
        double tr = a + d, det = a * d - b * c;
        if (det <= 0) return (double.NaN, double.NaN);
        double wn = Math.Sqrt(det);
        return (wn, -tr / (2 * wn));
    }

    /// <summary>Mode of the discrete 2x2 transition matrix M (eigenvalues mapped by s = ln(lambda)/dt).</summary>
    public static (double Wn, double Zeta) DiscreteMode(double m11, double m12, double m21, double m22, double dt) =>
        PolesToMode(m11 + m22, -(m11 * m22 - m12 * m21), dt);
}

/// <summary>Linear wheel + lagged-slip (tread) model of one wheel at speed V (KL-047 hypothesis H1 oracle).</summary>
internal static class WheelTreadOracle
{
    /// <summary>
    /// State (Omega, kappa'). I Omega' = -R_e(K_x kappa' + c_xd w (R_e Omega - V)) + dMy/dOmega Omega;
    /// sigma kappa'' = R_e Omega - V - |V| kappa'. Returns the continuous mode, the mode of the sim's discrete scheme
    /// (linearly implicit block with the tyre slopes, rolling-resistance slope explicit, tyres.md §4.7), and w.
    /// </summary>
    public static (double WnC, double ZetaC, double WnD, double ZetaD, double W, double Cxd) Predict(
        TyreSpec t, double fn, double v, double inertia, double dt, bool includeRollingSlope = true)
    {
        var tyre = new Mx5.Sim.Tyres.Mx5T1(t);
        double kx = tyre.SlipStiffnessX(fn), re = t.RollingRadiusM, sig = t.RelaxationLengthLongM;
        double tt = Math.Clamp(Math.Abs(v) / t.LowSpeedBlendSpeedMs, 0, 1);
        double w = 1 - tt * tt * (3 - 2 * tt);
        // c_xd is built from the wheel's own spin inertia (Mx5T1.cs), not the effective inertia of the mode.
        double wnx = re * Math.Sqrt(kx / (sig * t.WheelSpinInertiaKgM2));
        double cxd = 2 * t.CarcassDampingRatioLong * wnx * t.WheelSpinInertiaKgM2 / (re * re);
        double om0 = v / re;
        double sech = 1 / Math.Cosh(om0 * re / t.RollingResistanceSmoothingSpeedMs);
        double dMy = includeRollingSlope ? -t.RollingResistanceCoeff * fn * t.UnloadedRadiusM * re / t.RollingResistanceSmoothingSpeedMs * sech * sech : 0;
        // Continuous A. Since ADR-036.1 the longitudinal damping is c_xd sigma dkappa'/dt, not faded (w is still returned:
        // it is the lateral blend only): I Om' = -R (K k + c_xd (R Om - |V| k)) + dMy Om.
        double cxdK = cxd * Math.Abs(v);
        double a11 = (-re * re * cxd + dMy) / inertia, a12 = -re * (kx - cxdK) / inertia, a21 = re / sig, a22 = -Math.Abs(v) / sig;
        var (wc, zc) = Sig.Mode(a11, a12, a21, a22);
        // Discrete: x+ = x + dt (I - theta dt J)^-1 A x, J = A without the rolling-resistance slope (H6: explicit).
        double j11 = -re * re * cxd / inertia, j12 = a12, j21 = a21, j22 = a22, h = TestCar.Settings.WheelSolveTheta * dt;
        double p11 = 1 - h * j11, p12 = -h * j12, p21 = -h * j21, p22 = 1 - h * j22, det = p11 * p22 - p12 * p21;
        double i11 = p22 / det, i12 = -p12 / det, i21 = -p21 / det, i22 = p11 / det;
        double m11 = 1 + dt * (i11 * a11 + i12 * a21), m12 = dt * (i11 * a12 + i12 * a22);
        double m21 = dt * (i21 * a11 + i22 * a21), m22 = 1 + dt * (i21 * a12 + i22 * a22);
        var (wd, zd) = Sig.DiscreteMode(m11, m12, m21, m22, dt);
        return (wc, zc, wd, zd, w, cxd);
    }
}

/// <summary>Shared scenario runner for the Phase 2 investigations: per-substep stepping with the game's tick ZOH.</summary>
internal static class Phase2Run
{
    public static string Scen(string file) => ParameterDatabase.FindRepoFile(Path.Combine("tools", "scenarios", file));

    /// <summary>Runs a scenario file (controls, gear events, loads as <see cref="ScenarioRunner"/>), recording every substep.</summary>
    public static SubstepTrace Run(Scenario sc, Vehicle v, Func<Vehicle, double, DriverInputs, DriverInputs>? driver = null)
    {
        v.AutoClutch = sc.AutoClutch;
        v.Reset(sc.X, sc.Y, sc.YawRad, sc.SpeedMs, sc.Gear, sc.HeightOffsetM);
        var tr = new SubstepTrace();
        long ticks = (long)Math.Round(sc.DurationS * sc.TickRateHz);
        for (long k = 0; k < ticks; k++)
        {
            double t = k * v.TickDtS;
            var u = sc.ControlsAt(t);
            int ev = sc.GearEventIn(t, v.TickDtS);
            u.GearUp = ev > 0; u.GearDown = ev < 0;
            if (driver != null) u = driver(v, t, u);
            var loads = sc.LoadsAt(t);
            for (int n = 0; n < v.SubstepsPerTick; n++)
            {
                v.StepSubstep(u, loads, n == 0);
                tr.Add(v, u);
            }
        }
        return tr;
    }
}

public class LowSpeedStabilityTests(ITestOutputHelper output)
{
    private static readonly string[] Wn = ["FL", "FR", "RL", "RR"];
    private const double HpWindowS = 0.05; // high-pass window: passes >= ~15 Hz, removes the trend

    private static CarSpec Cup => TestCar.Spec;
    private static CarSpec Road => RoadTestValidationTests.Spec("road_nd2_club");
    private static Vehicle Make(CarSpec spec, SimSettings? settings = null) => new(spec, settings ?? TestCar.Settings);

    // ------------------------------------------------------------------------------------------------------------
    // H1 quantified: free decay of the wheel + tread mode at constant speed, against the analytic and discrete oracle.
    // ------------------------------------------------------------------------------------------------------------

    private sealed record DecayResult(double V, double WnSim, double ZetaSim, double WnC, double ZetaC, double WnD, double ZetaD, double W);

    /// <summary>
    /// Free-decay test: car rolling straight at V in neutral (or gear 1, clutch locked), settled for 0.3 s, then the
    /// spin of the chosen wheel(s) is kicked by +1 rad/s (test-only state edit: an ideal torque impulse). The response
    /// of Omega over the next 0.3 s is fitted with an AR(2) model and compared with <see cref="WheelTreadOracle"/>.
    /// </summary>
    private DecayResult FreeDecay(CarSpec spec, double v, bool rear, bool clutchLocked, string? csv = null, int substeps = 8)
    {
        var car = new Vehicle(spec, TestCar.Settings, SimInfo.TickRateHz, substeps);
        car.Reset(0, 0, 0, v, clutchLocked ? 1 : 0);
        var u = new DriverInputs();
        if (clutchLocked) u.Throttle = 0; // idle controller only; clutch pedal up
        int settle = (int)(0.3 / car.Dt), n = (int)(0.3 / car.Dt);
        var tr = new SubstepTrace();
        for (int k = 0; k < settle; k++) { car.StepSubstep(u, default, k % substeps == 0); tr.Add(car, u); }
        int[] kicked = rear ? [2, 3] : [0];
        foreach (int i in kicked) car.State.WheelSpin[i] += 1.0;
        if (rear && clutchLocked) car.State.EngineSpeed += car.Spec.Drivetrain.OverallRatio(1) * 1.0;
        int i0 = tr.Count;
        for (int k = 0; k < n; k++) { car.StepSubstep(u, default, (settle + k) % substeps == 0); tr.Add(car, u); }
        if (csv != null) tr.WriteCsv("kl047_free_decay", csv);
        int w = kicked[0];
        var t = spec.TyreAt(w);
        double fn = tr.Fn[w][i0];
        double inertia = t.WheelSpinInertiaKgM2;
        if (rear && clutchLocked)
        {
            // Both rear wheels move together with the engine: per wheel I_w + N^2 I_e / 2 (efficiency ignored).
            double nr = spec.Drivetrain.OverallRatio(1);
            inertia += 0.5 * nr * nr * spec.Engine.InertiaKgM2;
        }
        var o = WheelTreadOracle.Predict(t, fn, tr.Vx[i0], inertia, car.Dt);
        // Fit window: at most 4 envelope time constants of the oracle mode (e^-4 = 1.8 % left), capped at 0.3 s. With the
        // ADR-036.1 carcass damping (zeta >= 0.5) the transient is gone in ~2 cycles, and a 0.3 s window lets the slow
        // speed trend (rolling resistance in neutral) dominate the AR(2) fit. Measurement change only; tolerances unchanged.
        int nFit = Math.Min(n, (int)Math.Ceiling(4.0 / (o.ZetaD * o.WnD) / car.Dt));
        var (wnS, zS) = Sig.Ar2(tr.Omega[w], i0 + 1, i0 + nFit, car.Dt);
        return new DecayResult(v, wnS, zS, o.WnC, o.ZetaC, o.WnD, o.ZetaD, o.W);
    }

    [Fact]
    public void H1_WheelTreadMode_DampingVersusSpeed()
    {
        double[] speeds = [0.25, 0.5, 1.0, 1.5, 2.0, 2.5, 2.75, 3.0, 3.5, 4.0, 5.0, 7.0, 10.0, 15.0, 20.0];
        foreach (var (label, rear, locked) in new[] { ("front wheel, free", false, false), ("rear pair, neutral (clutch decoupled)", true, false), ("rear pair, 1st gear clutch LOCKED", true, true) })
        {
            output.WriteLine($"H1 free decay, Cup, {label}. Columns: V [m/s] | blend w | sim AR(2) f_n [Hz], zeta | analytic continuous f_n, zeta | analytic discrete (sim scheme) f_n, zeta | sim vs discrete zeta error");
            var res = new List<DecayResult>();
            foreach (double v in speeds)
            {
                var r = FreeDecay(Cup, v, rear, locked, $"decay_{(rear ? (locked ? "rear_locked" : "rear_neutral") : "front")}_{v.ToString("0.00", CultureInfo.InvariantCulture)}");
                res.Add(r);
                double err = (r.ZetaSim - r.ZetaD) / r.ZetaD;
                output.WriteLine($"  {r.V,5:F2} | {r.W,5:F3} | {r.WnSim / (2 * Math.PI),6:F2} Hz {r.ZetaSim,7:F4} | {r.WnC / (2 * Math.PI),6:F2} Hz {r.ZetaC,7:F4} | {r.WnD / (2 * Math.PI),6:F2} Hz {r.ZetaD,7:F4} | {100 * err,7:F2} %");
            }
            if (!rear)
            {
                output.WriteLine("  timestep check (front wheel): substeps 8 / 32 / 128 -> sim zeta vs discrete oracle at that dt");
                foreach (double v in new[] { 3.0, 20.0 })
                    foreach (int ns in new[] { 8, 32, 128 })
                    {
                        var r = FreeDecay(Cup, v, false, false, null, ns);
                        output.WriteLine($"    V {v,4:F1} N {ns,3}: sim zeta {r.ZetaSim:F4}, discrete oracle {r.ZetaD:F4}, continuous {r.ZetaC:F4} (sim - discrete {100 * (r.ZetaSim - r.ZetaD) / r.ZetaD:F2} %)");
                    }
            }
            if (Environment.GetEnvironmentVariable("MX5_PHASE2_TELEMETRY") == "1")
            {
                string root = Path.GetDirectoryName(ParameterDatabase.FindRepoFile("project.godot"))!;
                string dir = Path.Combine(root, "telemetry", "phase2", "kl047_free_decay");
                Directory.CreateDirectory(dir);
                var ci = CultureInfo.InvariantCulture;
                File.WriteAllLines(Path.Combine(dir, $"summary_{(rear ? (locked ? "rear_locked" : "rear_neutral") : "front")}.csv"),
                    new[] { "v_ms,blend_w,fn_sim_hz,zeta_sim,fn_cont_hz,zeta_cont,fn_disc_hz,zeta_disc" }.Concat(res.Select(r => string.Join(",",
                        new[] { r.V, r.W, r.WnSim / (2 * Math.PI), r.ZetaSim, r.WnC / (2 * Math.PI), r.ZetaC, r.WnD / (2 * Math.PI), r.ZetaD }.Select(x => x.ToString("G6", ci))))));
            }
            var valley = res.Where(r => double.IsFinite(r.ZetaSim)).OrderBy(r => r.ZetaSim).First();
            output.WriteLine($"  -> minimum sim damping ratio {valley.ZetaSim:F4} at {valley.V:F2} m/s ({valley.WnSim / (2 * Math.PI):F1} Hz)");
            // Fact that holds today: every fitted mode is finite and damped (no open-loop instability of the linear mode).
            Assert.All(res.Where(r => r.V >= 0.5), r => Assert.True(double.IsFinite(r.ZetaSim) && r.ZetaSim > 0, $"{label} V {r.V}: zeta {r.ZetaSim}"));
            // The sim's free decay is the wheel+tread mode of the equations as written (oracle check, 2.5..20 m/s in neutral).
            if (!locked)
                Assert.All(res.Where(r => r.V >= 2.5), r => Assert.True(Math.Abs(r.ZetaSim - r.ZetaD) / r.ZetaD < 0.15, $"{label} V {r.V}: sim zeta {r.ZetaSim:F4} vs discrete oracle {r.ZetaD:F4}"));
        }
    }

    // ------------------------------------------------------------------------------------------------------------
    // P2 §8.2 open-loop scenarios (tools/scenarios/kl047_*.json), Cup and road base.
    // ------------------------------------------------------------------------------------------------------------

    internal sealed record OscMetrics(string Name, double MaxHpRad, double HpRms, double DomF, double DomAmp, int Reversals, (int C, int L, int B) Trans, long Guard, double VEnd);

    internal OscMetrics Measure(string name, SubstepTrace tr, Vehicle car, int i0 = 0)
    {
        double maxHp = 0, rms = 0, domF = double.NaN, domA = 0;
        int rev = 0;
        for (int i = 2; i < 4; i++)
        {
            var hp = Sig.HighPass(tr.Omega[i], tr.Dt, HpWindowS);
            for (int k = i0; k < tr.Count; k++) maxHp = Math.Max(maxHp, Math.Abs(hp[k]));
            rms = Math.Max(rms, Sig.Rms(hp, i0, tr.Count));
            var (f, a) = Sig.Dominant(tr.Omega[i], i0, tr.Count, tr.Dt, 5, 100);
            if (a > domA) { domA = a; domF = f; }
            // Backward wheel rotation while the car moves forward > 0.2 m/s: the KL-047 signature.
            for (int k = Math.Max(1, i0); k < tr.Count; k++)
                if (tr.Omega[i][k] < 0 && tr.Omega[i][k - 1] >= 0 && tr.Vx[k] > 0.2) rev++;
        }
        return new OscMetrics(name, maxHp, rms, domF, domA, rev, tr.Transitions(i0), car.State.PivotGuardCount, tr.Vx[^1]);
    }

    internal void Print(OscMetrics m) =>
        output.WriteLine($"  {m.Name,-44} driven-wheel HP max {m.MaxHpRad,7:F3} rad/s, HP rms {m.HpRms,7:F4} | dominant 5-100 Hz {m.DomF,6:F2} Hz amp {m.DomAmp,7:F4} rad/s | backward-spin events {m.Reversals,3} | transitions clutch {m.Trans.C,4} lsd {m.Trans.L,4} brake {m.Trans.B,4} | pivot guard {m.Guard} | v_end {m.VEnd:F2} m/s");

    public static readonly string[] OpenLoopScenarios =
    [
        "kl047_start_from_rest.json", "kl047_very_low_throttle.json", "kl047_gentle_acceleration.json", "kl047_coast_neutral.json",
        "kl047_coast_in_gear.json", "kl047_low_speed_braking.json", "kl047_gear_engagement.json", "kl047_diff_transfer.json",
        "kl047_near_zero_breakaway.json", "kl047_clutch_slip_constant.json",
    ];

    [Fact]
    public void OpenLoop_P2_8_2_Scenarios_ReportOnly()
    {
        output.WriteLine("P2 §8.2 open-loop scenarios (controls exactly as the JSON keyframes, 240 Hz ZOH, recorded at 1920 Hz). HP = Omega minus its 50 ms centred mean.");
        foreach (var (baseId, spec) in new[] { ("cup_2026", Cup), ("road_nd2_club", Road) })
        {
            output.WriteLine($"Base {baseId}:");
            foreach (var file in OpenLoopScenarios)
            {
                var sc = Scenario.Load(Phase2Run.Scen(file));
                var car = Make(spec);
                var tr = Phase2Run.Run(sc, car);
                tr.WriteCsv("kl047_open_loop", $"{baseId}_{Path.GetFileNameWithoutExtension(file)}");
                var m = Measure(Path.GetFileNameWithoutExtension(file), tr, car);
                Print(m);
                Assert.True(double.IsFinite(m.MaxHpRad) && double.IsFinite(m.VEnd), $"{file} on {baseId}: non-finite result");
            }
        }
    }

    // ------------------------------------------------------------------------------------------------------------
    // H2: closed-loop slip-feedback driver (the KL-047 observation used a feathering driver).
    // ------------------------------------------------------------------------------------------------------------

    /// <summary>
    /// Test-only slip-limiting launch driver (scenario driver, not car physics): once per 240 Hz tick it reads the rear
    /// wheel slip velocity s = R_e Omega_rear,mean - V (a wheel-speed signal, as a real traction controller sees) and sets
    /// the clutch torque command T = T_ff - K (s - s*), held for the tick (ZOH, one tick delay). Throttle 1 keeps the
    /// engine above the gearbox so the clutch slips (the KL-047 condition). Clutch pedal = 1 - T/capacity.
    /// </summary>
    private static Func<Vehicle, double, DriverInputs, DriverInputs> SlipDriver(double gainNmPerMs, double targetMs, double ffNm, double startS = 0.0)
        => (car, t, u) =>
        {
            if (t < startS) return u;
            var s = car.State;
            double re = car.Spec.TyreAt(2).RollingRadiusM;
            Vec3 hx = s.OrientationEB.ToMatrix() * Vec3.UnitX;
            double vx = s.VelocityE.Dot(hx);
            double slip = re * 0.5 * (s.WheelSpin[2] + s.WheelSpin[3]) - vx;
            double tq = Math.Clamp(ffNm - gainNmPerMs * (slip - targetMs), 0, car.Spec.Drivetrain.ClutchCapacityNm);
            u.Throttle = 1;
            u.Clutch = 1 - tq / car.Spec.Drivetrain.ClutchCapacityNm;
            return u;
        };

    private static Scenario FeatherScenario(out double gain, out double target, out double ff, out double[] gains)
    {
        string path = Phase2Run.Scen("kl047_feather_driver.json");
        var sc = Scenario.Load(path);
        using var doc = JsonDocument.Parse(File.ReadAllText(path));
        var d = doc.RootElement.GetProperty("test_driver");
        gain = d.GetProperty("gain_nm_per_ms").GetDouble();
        target = d.GetProperty("target_slip_ms").GetDouble();
        ff = d.GetProperty("feedforward_clutch_nm").GetDouble();
        gains = d.GetProperty("gain_sweep_nm_per_ms").EnumerateArray().Select(e => e.GetDouble()).ToArray();
        return sc;
    }

    private OscMetrics RunFeather(string name, CarSpec spec, double gain, double target, double ff, SimSettings? settings = null, double startSpeed = double.NaN)
    {
        var sc = FeatherScenario(out _, out _, out _, out _);
        if (double.IsFinite(startSpeed)) sc = new Scenario { Name = sc.Name, DurationS = sc.DurationS, SpeedMs = startSpeed, Gear = sc.Gear };
        var car = Make(spec, settings);
        var tr = Phase2Run.Run(sc, car, SlipDriver(gain, target, ff));
        tr.WriteCsv("kl047_feather", name);
        int i0 = (int)(0.5 / tr.Dt);
        return Measure(name, tr, car, i0);
    }

    [Fact]
    public void H2_ClosedLoopSlipDriver_GainSweep_ReportOnly()
    {
        var sc = FeatherScenario(out double gain, out double target, out double ff, out double[] gains);
        output.WriteLine($"H2 closed-loop slip driver (test-only): start {sc.SpeedMs} m/s in gear {sc.Gear}, throttle 1, clutch torque = {ff} N m - K (s - {target} m/s), 240 Hz ZOH; metrics after 0.5 s.");
        foreach (var (baseId, spec) in new[] { ("cup_2026", Cup), ("road_nd2_club", Road) })
            foreach (double k in gains)
                Print(RunFeather($"{baseId} K={k:F0} N m s/m", spec, k, target, ff));
        output.WriteLine("Same driver started at 10 m/s (mode damping ~0.17):");
        foreach (double k in gains)
            Print(RunFeather($"cup_2026 at 10 m/s K={k:F0}", Cup, k, target, ff, startSpeed: 10));
    }

    // ------------------------------------------------------------------------------------------------------------
    // H2/H3 replication of the original observation: launch clutch law + throttle feathering on the slip signal.
    // ------------------------------------------------------------------------------------------------------------

    internal sealed record FeatherCfg(double PrelaunchS, double LaunchRpm, double TargetSlip, double Gain, double[] Gains);

    internal static (Scenario Sc, FeatherCfg Cfg) FeatherLaunchScenario()
    {
        string path = Phase2Run.Scen("kl047_throttle_feather_launch.json");
        var sc = Scenario.Load(path);
        using var doc = JsonDocument.Parse(File.ReadAllText(path));
        var d = doc.RootElement.GetProperty("test_driver");
        return (sc, new FeatherCfg(d.GetProperty("prelaunch_s").GetDouble(), d.GetProperty("launch_rpm").GetDouble(),
            d.GetProperty("target_slip").GetDouble(), d.GetProperty("gain_per_unit_slip").GetDouble(),
            d.GetProperty("gain_sweep_per_unit_slip").EnumerateArray().Select(e => e.GetDouble()).ToArray()));
    }

    /// <summary>
    /// TEST-ONLY driver (not car physics). Prelaunch: brake 1, clutch down, throttle P-control to the launch rpm (as
    /// RoadTest.cs). Launch: clutch torque = max(T_e, 0) + 3.0 (omega_e - omega_launch) until lock-up (RoadTest.cs law);
    /// throttle = clamp(1 - K (s - s*), 0, 1) with s = (R_e Omega_rear,mean - V)/max(V, 1). Both once per 240 Hz tick.
    /// </summary>
    internal static Func<Vehicle, double, DriverInputs, DriverInputs> FeatherLaunchDriver(FeatherCfg c, double gain, bool lagSlip = false)
    {
        bool launching = true;
        return (car, t, u) =>
        {
            var s = car.State; var sp = car.Spec;
            double hold = c.LaunchRpm * Units.RpmToRadS;
            u = new DriverInputs();
            if (t < c.PrelaunchS)
            {
                u.Throttle = Math.Clamp(0.3 + RoadTestRunner.PrelaunchThrottleGain * (hold - s.EngineSpeed), 0, 1);
                u.Clutch = 1; u.Brake = 1;
                return u;
            }
            double re = sp.TyreAt(2).RollingRadiusM;
            Vec3 hx = s.OrientationEB.ToMatrix() * Vec3.UnitX;
            double vx = s.VelocityE.Dot(hx);
            double slip = lagSlip ? 0.5 * (s.SlipKappa[2] + s.SlipKappa[3])
                                  : (re * 0.5 * (s.WheelSpin[2] + s.WheelSpin[3]) - vx) / Math.Max(Math.Abs(vx), 1.0);
            u.Throttle = Math.Clamp(1 - gain * (slip - c.TargetSlip), 0, 1);
            if (launching)
            {
                double input = sp.Drivetrain.OverallRatio(Math.Max(s.Gear, 1)) * 0.5 * (s.WheelSpin[2] + s.WheelSpin[3]);
                if (s.ClutchStuck || input >= hold - 1.0) launching = false;
                else
                {
                    double want = Math.Max(car.Diag.EngineTorque, 0) + RoadTestRunner.LaunchGainNmSPerRad * (s.EngineSpeed - hold);
                    u.Clutch = Math.Clamp(1 - want / sp.Drivetrain.ClutchCapacityNm, 0, 1);
                }
            }
            return u;
        };
    }

    internal OscMetrics RunFeatherLaunch(string name, CarSpec spec, double gain, SimSettings? settings = null, bool lagSlip = false, string group = "kl047_feather_launch", int substeps = 8)
    {
        var (sc, cfg) = FeatherLaunchScenario();
        var car = new Vehicle(spec, settings ?? TestCar.Settings, SimInfo.TickRateHz, substeps);
        var tr = Phase2Run.Run(sc, car, FeatherLaunchDriver(cfg, gain, lagSlip));
        tr.WriteCsv(group, name);
        int i0 = (int)((cfg.PrelaunchS + 0.1) / tr.Dt);
        // Restrict to the low-speed part (V < 5 m/s) of the launch.
        int i1 = tr.Count;
        for (int k = i0; k < tr.Count; k++) if (tr.Vx[k] > 5.0) { i1 = k; break; }
        var sub = Measure(name, tr, car, i0);
        double maxHp = 0, rms = 0, domF = double.NaN, domA = 0;
        for (int i = 2; i < 4; i++)
        {
            var hp = Sig.HighPass(tr.Omega[i], tr.Dt, HpWindowS);
            for (int k = i0; k < i1; k++) maxHp = Math.Max(maxHp, Math.Abs(hp[k]));
            rms = Math.Max(rms, Sig.Rms(hp, i0, i1));
            var (f, a) = Sig.Dominant(tr.Omega[i], i0, i1, tr.Dt, 5, 100);
            if (a > domA) { domA = a; domF = f; }
        }
        return sub with { Name = $"{name} [V<5 m/s: {(i1 - i0) * tr.Dt:F2} s]", MaxHpRad = maxHp, HpRms = rms, DomF = domF, DomAmp = domA };
    }

    [Fact]
    public void H2H3_ThrottleFeatherLaunch_GainSweep_ReportOnly()
    {
        var (sc, cfg) = FeatherLaunchScenario();
        output.WriteLine($"Throttle-feathering launch (test-only driver): prelaunch {cfg.PrelaunchS} s at {cfg.LaunchRpm} rpm, launch clutch law, throttle = 1 - K (s - {cfg.TargetSlip}); metrics while V < 5 m/s.");
        foreach (var (baseId, spec) in new[] { ("road_nd2_club", Road), ("cup_2026", Cup) })
        {
            foreach (double k in cfg.Gains) Print(RunFeatherLaunch($"{baseId} K={k:F0} wheel-speed slip", spec, k));
            foreach (double k in cfg.Gains.Where(g => g > 0)) Print(RunFeatherLaunch($"{baseId} K={k:F0} lagged slip kappa'", spec, k, lagSlip: true));
        }
    }

    // ------------------------------------------------------------------------------------------------------------
    // Hypothesis toggles H1/H3/H4/H5/H6 on the closed-loop case that oscillates (test-only spec/settings copies).
    // ------------------------------------------------------------------------------------------------------------

    [Fact]
    public void Hypotheses_Toggles_ReportOnly()
    {
        var (_, cfg) = FeatherLaunchScenario();
        double gain = cfg.Gain;
        var road = Road;
        CarSpec Tyres(Func<TyreSpec, TyreSpec> f) => road with { Tyre = f(road.Tyre), TyreRear = road.TyreRear is null ? null : f(road.TyreRear) };
        output.WriteLine($"Toggles on the KL-047 replication (road base, throttle-feather launch, K = {gain}). Each line changes ONE thing (in-memory test copy, not a proposal).");
        var cases = new List<(string Name, CarSpec Spec, SimSettings? Set, int Sub)>
        {
            ("baseline", road, null, 8),
            ("NUM substeps 8 -> 32 (dt 1/7680 s)", road, null, 32),
            ("H1 carcass damping ratio (long) 0.5 -> 0 (none)", Tyres(t => t with { CarcassDampingRatioLong = 0 }), null, 8),
            ("H1 carcass damping ratio (long) 0.5 -> 1.0", Tyres(t => t with { CarcassDampingRatioLong = 1.0 }), null, 8),
            ("H1 blend speed 3 -> 6 m/s", Tyres(t => t with { LowSpeedBlendSpeedMs = 6 }), null, 8),
            ("H1 blend speed 3 -> 1e6 m/s (never fades)", Tyres(t => t with { LowSpeedBlendSpeedMs = 1e6 }), null, 8),
            ("H1 relaxation length 0.3 -> 0.15 m", Tyres(t => t with { RelaxationLengthLongM = 0.15 }), null, 8),
            ("H1 wheel inertia x2", Tyres(t => t with { WheelSpinInertiaKgM2 = 2 * t.WheelSpinInertiaKgM2 }), null, 8),
            ("H2 throttle lag x0.1", road with { Engine = road.Engine with { ThrottleTimeConstantS = 0.1 * road.Engine.ThrottleTimeConstantS } }, null, 8),
            ("H4 deflection clamp OFF (settings copy)", road, TestCar.Settings with { TyreLowSpeedDeflectionLimit = false }, 8),
            ("H5 LSD effectively locked (preload 1e5 N m)", road with { Drivetrain = road.Drivetrain with { LsdPreloadNm = 1e5 } }, null, 8),
            ("H5 open diff (preload 0, locking 0)", road with { Drivetrain = road.Drivetrain with { LsdPreloadNm = 0, LsdLockingAccel = 0, LsdLockingDecel = 0 } }, null, 8),
            ("H6 rolling resistance 0", Tyres(t => t with { RollingResistanceCoeff = 0 }), null, 8),
        };
        foreach (var c in cases)
            Print(RunFeatherLaunch("toggle " + c.Name, c.Spec, gain, c.Set, substeps: c.Sub, group: "kl047_toggles"));
        output.WriteLine("Damping needed: low-speed damping applied at ALL speeds (blend 1e6 m/s, a test stand-in for a non-fading carcass damper) vs its ratio and the driver gain. HP max [rad/s] while V < 5 m/s:");
        foreach (double z in new[] { 0.05, 0.1, 0.2, 0.3, 0.5 })
        {
            var sb = new StringBuilder($"  zeta {z,4:F2}:");
            foreach (double k in new[] { 5.0, 10.0, 20.0, 40.0 })
                sb.Append($"  K={k,2:F0} {RunFeatherLaunch($"sweep z{z} K{k}", Tyres(t => t with { CarcassDampingRatioLong = z }), k, group: "kl047_damping_sweep").MaxHpRad,6:F2}");
            output.WriteLine(sb.ToString());
        }
        output.WriteLine($"Throttle time constant (road base): {road.Engine.ThrottleTimeConstantS} s; wheel inertia {road.TyreAt(2).WheelSpinInertiaKgM2} kg m2; overall 1st {road.Drivetrain.OverallRatio(1):F3}; Cup overall 1st {Cup.Drivetrain.OverallRatio(1):F3}");
    }

    // ------------------------------------------------------------------------------------------------------------
    // Proposed fix, linear check OUTSIDE the sim: damping ratio of the wheel+tread mode with the current faded
    // slip-velocity damping vs the proposed non-faded damping on the tread deflection rate (sigma kappa'_dot), same
    // discrete scheme. Evidence for the proposal only; the sim is not changed (WP-2 is read-only).
    // ------------------------------------------------------------------------------------------------------------

    [Fact]
    public void ProposedFix_Prototype_CarcassDamping_ReportOnly()
    {
        var t = Cup.TyreAt(2);
        double fn = Cup.Corners[2].StaticLoadN;
        output.WriteLine($"Wheel+tread mode, one rear wheel, F_N {fn:F0} N, zeta_c {t.CarcassDampingRatioLong} (DB, ASSUMED; ADR-036.1 implemented: the current column is now the sim model), dt 1/1920 s.");
        output.WriteLine("Linear mode (oracle): current form vs proposed form. Columns: V | zeta current (discrete) | zeta proposed (discrete)");
        foreach (double v in new[] { 0.5, 1.0, 2.0, 2.5, 3.0, 4.0, 5.0, 10.0, 20.0 })
        {
            var cur = WheelTreadOracle.Predict(t, fn, v, t.WheelSpinInertiaKgM2, 1.0 / 1920);
            double zp = ProposedZeta(t, fn, v);
            output.WriteLine($"  {v,5:F1} m/s | {cur.ZetaD,7:F4} | {zp,7:F4}");
        }
    }

    // ------------------------------------------------------------------------------------------------------------
    // ADR-036.1 regression tests for fix F-1 (KL-047_Investigation.md §7). Thresholds are the investigation's proposals.
    // ------------------------------------------------------------------------------------------------------------

    /// <summary>
    /// R-047-1 (ADR-038 item 3): the asserted run detects the defect. Fix F-1 off = test-only override carcass_damping_ratio_long 0.
    /// The open-loop launch (preferred) separated at road mu_x0 1.196 (off 1.789 / on 0.154 rad/s) but NOT after the ADR-038 refit
    /// at mu_x0 1.179 (off 0.054 / on 0.204): its sensitivity to the defect depends on mu_x, so it is report-only. Fallback per
    /// ADR-038: the raw wheel-speed driver, K = 10, which separates (off 3.351, 18 backward spins / on 0.211) and whose F-1-on value
    /// is flat in mu_x (0.20-0.22 over 1.0-1.3, 17c8aad). Both halves asserted every run; bound 0.25 rad/s unchanged.
    /// </summary>
    [Fact]
    public void R047_1_Replication_NoSustainedOscillation()
    {
        var road = Road;
        var f1Off = road with { Tyre = road.Tyre with { CarcassDampingRatioLong = 0 }, TyreRear = road.TyreRear is null ? null : road.TyreRear with { CarcassDampingRatioLong = 0 } };
        var on = RunFeatherLaunch("R-047-1 road K=10 raw wheel-speed slip, F-1 on", road, 10.0, group: "kl047_regression");
        var off = RunFeatherLaunch("R-047-1 road K=10 raw wheel-speed slip, F-1 OFF (test-only override)", f1Off, 10.0, group: "kl047_regression");
        Print(on); Print(off);
        Print(RunFeatherLaunch("R-047-1 road open loop (K=0, throttle 1), F-1 on (REPORT ONLY)", road, 0.0, group: "kl047_regression"));
        Print(RunFeatherLaunch("R-047-1 road open loop (K=0, throttle 1), F-1 OFF (REPORT ONLY)", f1Off, 0.0, group: "kl047_regression"));
        Print(RunFeatherLaunch("R-047-1 road K=10 lagged slip kappa', F-1 on (REPORT ONLY)", road, 10.0, lagSlip: true, group: "kl047_regression"));
        output.WriteLine("Criterion (ADR-038): raw-driver HP rms < 0.25 rad/s and 0 backward spins with F-1 on; >= 0.25 with F-1 off (the run detects the defect).");
        Assert.True(on.HpRms < 0.25, $"F-1 on: HP rms {on.HpRms:F4} rad/s");
        Assert.Equal(0, on.Reversals);
        Assert.True(off.HpRms >= 0.25, $"F-1 off: HP rms {off.HpRms:F4} rad/s: the asserted run no longer detects the defect");
    }

    /// <summary>
    /// R-047-1 diagnosis (REPORT ONLY, director job 2026-12-24): is the residual the car, the K = 10 test controller or the
    /// metric? mu_x sweep, gain sweep (K = 0 is open loop, throttle 1), substeps, and the HP energy per 0.1 s bin with
    /// the clutch/LSD state, throttle activity and speed. Test copies only.
    /// </summary>
    [Fact]
    public void R047_1_Diagnosis_ReportOnly()
    {
        var road = Road;
        CarSpec Mu(double mu) => road with { Tyre = road.Tyre with { MuX0 = mu }, TyreRear = road.TyreRear is null ? null : road.TyreRear with { MuX0 = mu } };
        output.WriteLine($"stock road mu_x0 {road.Tyre.MuX0} (rear {road.TyreAt(2).MuX0})");
        foreach (double mu in new[] { 1.0, 1.1, road.Tyre.MuX0, 1.3 })
            foreach (bool lag in new[] { true, false })
                Print(RunFeatherLaunch($"mu {mu:F3} K=10 {(lag ? "kappa'" : "raw")}", Mu(mu), 10, lagSlip: lag, group: "kl047_diag"));
        foreach (double k in new[] { 0.0, 2, 5, 10, 20 })
            Print(RunFeatherLaunch($"K={k} kappa' (K=0: open loop, throttle 1)", road, k, lagSlip: true, group: "kl047_diag"));
        foreach (int ns in new[] { 16, 32 })
            Print(RunFeatherLaunch($"K=10 kappa' substeps {ns}", road, 10, lagSlip: true, substeps: ns, group: "kl047_diag"));
        // Time window of the HP energy, stock, K = 10 kappa' and raw.
        foreach (bool lag in new[] { true, false })
        {
            var (sc, cfg) = FeatherLaunchScenario();
            var car = new Vehicle(road, TestCar.Settings);
            var tr = Phase2Run.Run(sc, car, FeatherLaunchDriver(cfg, 10, lag));
            int i0 = (int)((cfg.PrelaunchS + 0.1) / tr.Dt), bin = (int)(0.1 / tr.Dt);
            var hpL = Sig.HighPass(tr.Omega[2], tr.Dt, HpWindowS);
            output.WriteLine($"{(lag ? "kappa'" : "raw")} K=10: t | V | HP rms RL | throttle mean/min/max | clutch stuck % | LSD stuck % | Omega_RL mean | engine rpm");
            for (int b = i0; b + bin <= tr.Count && tr.Vx[b] < 7; b += bin)
            {
                double th = 0, tmin = 1, tmax = 0, cs = 0, ls = 0, om = 0, rpm = 0;
                for (int q = b; q < b + bin; q++)
                {
                    th += tr.Throttle[q] / bin; tmin = Math.Min(tmin, tr.Throttle[q]); tmax = Math.Max(tmax, tr.Throttle[q]);
                    cs += tr.ClutchStuck[q] ? 100.0 / bin : 0; ls += tr.LsdStuck[q] ? 100.0 / bin : 0; om += tr.Omega[2][q] / bin; rpm += tr.Engine[q] / bin * 60 / (2 * Math.PI);
                }
                output.WriteLine($"  {tr.T[b],5:F2} | {tr.Vx[b],5:F2} | {Sig.Rms(hpL, b, b + bin),6:F3} | {th:F2}/{tmin:F2}/{tmax:F2} | {cs,5:F1} | {ls,5:F1} | {om,6:F2} | {rpm,5:F0}");
            }
        }
    }

    /// <summary>R-047-2: free decay of the wheel+tread mode, clutch decoupled: no damping valley, sim = discrete oracle.</summary>
    [Fact]
    public void R047_2_FreeDecay_NoValley_MatchesOracle()
    {
        output.WriteLine("R-047-2 free decay, Cup, rear pair in neutral. V | sim f_n, zeta | discrete oracle zeta | error. Criterion: zeta_sim >= 0.15 and within 15 % of the oracle.");
        foreach (double v in new[] { 0.25, 0.5, 1.0, 2.0, 2.5, 3.0, 4.0, 5.0, 7.0, 10.0, 15.0, 20.0 })
        {
            var r = FreeDecay(Cup, v, true, false);
            double err = (r.ZetaSim - r.ZetaD) / r.ZetaD;
            output.WriteLine($"  {v,5:F2} | {r.WnSim / (2 * Math.PI),6:F2} Hz {r.ZetaSim,7:F4} | {r.ZetaD,7:F4} | {100 * err,6:F2} %");
            Assert.True(r.ZetaSim >= 0.15, $"V {v}: zeta {r.ZetaSim:F4} < 0.15");
            Assert.True(Math.Abs(err) < 0.15, $"V {v}: sim {r.ZetaSim:F4} vs oracle {r.ZetaD:F4}");
        }
    }

    /// <summary>R-047-3: the carcass damping is zero in steady state (sigma dkappa'/dt = 0): Fx equals the undamped model.</summary>
    [Fact]
    public void R047_3_SteadyState_ForceUnchanged()
    {
        foreach (var t in new[] { Cup.TyreAt(0), Cup.TyreAt(2), Road.TyreAt(2) })
        {
            var damped = new Mx5.Sim.Tyres.Mx5T1(t);
            var none = new Mx5.Sim.Tyres.Mx5T1(t with { CarcassDampingRatioLong = 0 });
            double fn = 3000, re = t.RollingRadiusM, worst = 0;
            foreach (double v in new[] { 5.0, 15.0, 30.0 })
                for (double k = -0.3; k <= 0.3001; k += 0.01)
                {
                    // Steady state of sigma dkappa'/dt = Omega R_e - V - |V| kappa': Omega R_e = V (1 + kappa').
                    double om = v * (1 + k) / re, vsx = v - om * re;
                    double a = damped.Evaluate(fn, k, 0, 0, v, 0, vsx, om, 300).Fx;
                    double b = none.Evaluate(fn, k, 0, 0, v, 0, vsx, om, 300).Fx;
                    worst = Math.Max(worst, Math.Abs(a - b) / Math.Max(Math.Abs(b), 1.0));
                }
            output.WriteLine($"R-047-3 tyre zeta_c {t.CarcassDampingRatioLong}: worst relative Fx difference vs zeta_c 0 over V 5/15/30 m/s, kappa' -0.3..0.3: {worst:E2} (bound 1e-9)");
            Assert.True(worst < 1e-9);
        }
    }

    /// <summary>R-047-5: the P2 §8.2 open-loop set on both bases: no backward spin and HP max &lt; 1 rad/s, except runs that stall.</summary>
    [Fact]
    public void R047_5_OpenLoopSet_NoOscillation()
    {
        foreach (var (baseId, spec) in new[] { ("cup_2026", Cup), ("road_nd2_club", Road) })
            foreach (var file in OpenLoopScenarios)
            {
                var car = Make(spec);
                bool stalled = false; // sampled once per tick through the pass-through driver hook (controls unchanged)
                var tr = Phase2Run.Run(Scenario.Load(Phase2Run.Scen(file)), car, (c, _, u) => { stalled |= c.State.Stalled; return u; });
                stalled |= car.State.Stalled;
                var m = Measure($"{baseId} {Path.GetFileNameWithoutExtension(file)}", tr, car);
                Print(m);
                if (stalled) { output.WriteLine("    (engine stalled: stall spring-back exempt, investigation §3.2)"); continue; }
                Assert.Equal(0, m.Reversals);
                // Road start from rest: HP max is the 5 Hz launch-wheelspin trend leaking through the 50 ms high-pass, which the
                // investigation classified as not an oscillation BEFORE the fix (§3.2: 1.93 rad/s, 5.3 Hz). Reported, not asserted.
                if (baseId == "road_nd2_club" && file == "kl047_start_from_rest.json") { output.WriteLine($"    (launch trend, report only: HP max {m.MaxHpRad:F3} rad/s, was 1.93)"); continue; }
                Assert.True(m.MaxHpRad < 1.0, $"{m.Name}: HP max {m.MaxHpRad:F3}");
            }
    }

    /// <summary>Discrete-scheme damping of the proposed form F = K_x kappa' + c_xd sigma kappa'_dot (no fade).</summary>
    internal static double ProposedZeta(TyreSpec t, double fn, double v)
    {
        var tyre = new Mx5.Sim.Tyres.Mx5T1(t);
        double kx = tyre.SlipStiffnessX(fn), re = t.RollingRadiusM, sig = t.RelaxationLengthLongM, iw = t.WheelSpinInertiaKgM2, dt = 1.0 / 1920;
        double wnx = re * Math.Sqrt(kx / (sig * iw)), cxd = 2 * t.CarcassDampingRatioLong * wnx * iw / (re * re);
        // I Om' = -re (kx k + cxd (re Om - |v| k)); sig k' = re Om - |v| k  (deviations)
        double a11 = -re * re * cxd / iw, a12 = -re * (kx - cxd * Math.Abs(v)) / iw, a21 = re / sig, a22 = -Math.Abs(v) / sig;
        double h = TestCar.Settings.WheelSolveTheta * dt, g = dt - h;
        double p11 = 1 - h * a11, p12 = -h * a12, p21 = -h * a21, p22 = 1 - h * a22, det = p11 * p22 - p12 * p21;
        double b11 = 1 + g * a11, b12 = g * a12, b21 = g * a21, b22 = 1 + g * a22;
        // the sim's linear step: x+ = (I - theta dt A)^-1 (I + (1 - theta) dt A) x
        return Sig.DiscreteMode((p22 * b11 - p12 * b21) / det, (p22 * b12 - p12 * b22) / det, (p11 * b21 - p21 * b11) / det, (p11 * b22 - p21 * b12) / det, dt).Zeta;
    }
}
