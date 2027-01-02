using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text.Json;
using Mx5.Sim.Model;
using Mx5.Sim.Parameters;
using Mx5.Sim.Tyres;
using Xunit;
using Xunit.Abstractions;

namespace Mx5.Sim.Tests;

// =====================================================================================================================
// Phase 2 WP-3 (P2 Part 7): the 60-0 mph braking discrepancy (RT-4 +33 %). Write-up: docs/phase2/ABS_and_Braking_Investigation.md.
// INVESTIGATION TESTS, REPORT ONLY: they read the sim and never change it. Spec copies (mu, sliding ratio, rear torque)
// are in-memory sensitivity cases, never parameter proposals (ADR-019). The reference distance 34.1 m (B1) is not changed.
//
// TEST-ONLY "IDEAL SLIP LIMITER" (labelled ABS emulation, NOT a sim feature and NOT a model of the Mazda ABS): the test
// builds its own CarSpec copy whose per-wheel brake-torque array it owns, and before every substep sets each wheel's
// torque limit from the true vehicle speed and that wheel's lagged slip kappa' so that the tyre runs near a target slip.
// It gives the best stop the tyre model allows (an upper performance bound), not ABS behaviour.
// =====================================================================================================================

public class BrakingInvestigationTests(ITestOutputHelper output)
{
    private const double V0 = 26.8224;   // 60 mph [m/s]
    private const double RefM = 34.1;    // B1, MotorTrend 2019 Club (RR-059), never changed

    internal sealed record LimiterCfg(double TargetSlip, double Gain, double MinSpeedMs);

    internal sealed record StopResult(string Label, double DistM, double TimeS, double MeanDecel, double PeakDecel,
        double[] LockFrac, double[] FirstLockS, double[] MeanBrakeNm, double[] MeanFxN, double[] MeanFnN, double[] MeanKappa, string Csv)
    {
        public double Ratio => DistM / RefM;
    }

    private static readonly string[] Wn = ["FL", "FR", "RL", "RR"];

    /// <summary>
    /// RT-4 procedure: V0 in 3rd, throttle 0, clutch down, pedal ramp to <paramref name="pedal"/> over <paramref name="rampS"/>
    /// (as RoadTest.cs: per tick, (t + tick)/ramp), held until V &lt; 0.1 m/s. Optional per-wheel ideal slip limiter.
    /// Distance from brake application.
    /// </summary>
    internal static (StopResult R, SubstepTrace Tr) Stop(string label, CarSpec spec, double pedal = 1.0, double rampS = 0.05,
        int substeps = 8, LimiterCfg? lim = null, string? csv = null)
    {
        var tq = (double[])spec.BrakeTorqueMaxNm.Clone();
        var tmax = (double[])spec.BrakeTorqueMaxNm.Clone();
        var car = new Vehicle(spec with { BrakeTorqueMaxNm = tq }, TestCar.Settings, SimInfo.TickRateHz, substeps);
        car.Reset(0, 0, 0, V0, 3);
        var tr = new SubstepTrace();
        double x0 = car.State.PositionE.X, peak = 0;
        var tyres = new[] { car.TyreAt(0), car.TyreAt(1), car.TyreAt(2), car.TyreAt(3) };
        for (long k = 0; k < 20 * SimInfo.TickRateHz; k++)
        {
            double t = k * car.TickDtS;
            var u = new DriverInputs { Clutch = 1, Brake = pedal * (rampS <= 0 ? 1 : Math.Clamp((t + car.TickDtS) / rampS, 0, 1)) };
            for (int n = 0; n < car.SubstepsPerTick; n++)
            {
                if (lim != null)
                {
                    var s = car.State;
                    double v = s.VelocityE.X;
                    for (int i = 0; i < 4; i++)
                    {
                        if (v < lim.MinSpeedMs) { tq[i] = tmax[i]; continue; }
                        double fn = Math.Max(car.Diag.NormalLoad[i], 0);
                        double fpk = tyres[i].PeakMuAt(fn).MuX * fn;
                        double re = spec.TyreAt(i).RollingRadiusM;
                        // Feedforward = torque at the force peak; feedback on lagged slip (kappa' < 0 when braking).
                        double cmd = re * fpk * (1 + lim.Gain * (s.SlipKappa[i] + lim.TargetSlip));
                        tq[i] = Math.Clamp(cmd, 0, tmax[i]);
                    }
                }
                car.StepSubstep(u, default, n == 0);
                tr.Add(car, u);
                peak = Math.Max(peak, -car.Diag.AccelerationE.X);
            }
            if (car.State.VelocityE.X < 0.1) break;
        }
        if (csv != null) tr.WriteCsv("braking", csv);
        double dist = car.State.PositionE.X - x0, time = car.SimTimeS;
        var lockF = new double[4]; var first = new double[4]; var mb = new double[4]; var mfx = new double[4]; var mfn = new double[4]; var mk = new double[4];
        int nMov = 0;
        for (int i = 0; i < 4; i++) first[i] = double.NaN;
        for (int k = 0; k < tr.Count; k++)
        {
            if (tr.Vx[k] < 1.0) continue; // locked = wheel surface speed < 10 % of V while V > 1 m/s
            nMov++;
            for (int i = 0; i < 4; i++)
            {
                bool locked = tr.WheelV[i][k] < 0.1 * tr.Vx[k];
                if (locked) { lockF[i]++; if (double.IsNaN(first[i])) first[i] = tr.T[k]; }
                mb[i] += Math.Abs(tr.BrakeTq[i][k]); mfx[i] += tr.Fx[i][k]; mfn[i] += tr.Fn[i][k]; mk[i] += tr.Kappa[i][k];
            }
        }
        for (int i = 0; i < 4; i++) { lockF[i] /= nMov; mb[i] /= nMov; mfx[i] /= nMov; mfn[i] /= nMov; mk[i] /= nMov; }
        return (new StopResult(label, dist, time, V0 * V0 / (2 * dist), peak, lockF, first, mb, mfx, mfn, mk, csv ?? ""), tr);
    }

    /// <summary>
    /// Independent quasi-static oracle (point mass + steady load transfer, no pitch dynamics): deceleration a solves
    /// m a = sum_i F_i(F_N,i(a)) + rolling resistance, F_N axle = static +/- m a h / L, F_i from the same MX5-T1 pure curve
    /// at slip kappa (peak: max over kappa; locked: kappa = -1). Distance = V0^2/(2a) + V0 ramp/2.
    /// </summary>
    internal static (double A, double Dist, double FnF, double FnR) Oracle(CarSpec s, bool locked, double rampS)
    {
        double m = s.MassKg, g = Units.StandardGravity, h = s.CgHeightM, L = s.CgToFrontAxleM + s.CgToRearAxleM;
        double ff0 = s.Corners[0].StaticLoadN, fr0 = s.Corners[2].StaticLoadN;
        var tf = new Mx5T1(s.Tyre); var trr = new Mx5T1(s.TyreAt(2));
        double F(Mx5T1 t, double fn)
        {
            if (locked) return Math.Abs(t.PureForce(fn, -1.0, false));
            double best = 0;
            for (double k = 0.01; k <= 0.5; k += 0.0005) best = Math.Max(best, Math.Abs(t.PureForce(fn, -k, false)));
            return best;
        }
        double a = 8, fnF = ff0, fnR = fr0;
        for (int it = 0; it < 100; it++)
        {
            double dW = m * a * h / L / 2; // per wheel
            fnF = ff0 + dW; fnR = fr0 - dW;
            double fx = 2 * F(tf, fnF) + 2 * F(trr, fnR) + s.Tyre.RollingResistanceCoeff * m * g;
            a = 0.5 * a + 0.5 * fx / m;
        }
        return (a, V0 * V0 / (2 * a) + V0 * rampS / 2, fnF, fnR);
    }

    private void Print(StopResult r) =>
        output.WriteLine($"  {r.Label,-46} {r.DistM,7:F2} m ({100 * (r.Ratio - 1),+6:F1} % vs 34.1) t {r.TimeS,5:F2} s, mean {r.MeanDecel,5:F2} m/s2 ({r.MeanDecel / Units.StandardGravity:F3} g), peak {r.PeakDecel,5:F2} | locked %: "
            + string.Join(" ", Enumerable.Range(0, 4).Select(i => $"{Wn[i]} {100 * r.LockFrac[i],3:F0}"))
            + " | first lock [s]: " + string.Join(" ", Enumerable.Range(0, 4).Select(i => double.IsNaN(r.FirstLockS[i]) ? "  -  " : $"{r.FirstLockS[i],5:F3}"))
            + $" | mean T_b F/R {r.MeanBrakeNm[0],5:F0}/{r.MeanBrakeNm[2],4:F0} N m, Fx F/R {r.MeanFxN[0],6:F0}/{r.MeanFxN[2],6:F0} N, F_N F/R {r.MeanFnN[0],5:F0}/{r.MeanFnN[2],5:F0} N, kappa' F/R {r.MeanKappa[0],6:F3}/{r.MeanKappa[2],6:F3}");

    private static JsonElement Matrix()
    {
        var doc = JsonDocument.Parse(File.ReadAllText(Phase2Run.Scen("brk_60_0_baseline.json")));
        return doc.RootElement.GetProperty("test_matrix").Clone();
    }

    private static double[] Arr(JsonElement m, string n) => m.GetProperty(n).EnumerateArray().Select(e => e.GetDouble()).ToArray();

    [Fact]
    public void Brk_60_0_Matrix_ReportOnly()
    {
        var mx = Matrix();
        var road = RoadTestValidationTests.Spec("road_nd2_club");
        var cup = TestCar.Spec;
        var runs = new List<StopResult>();
        var plot = new HashSet<string>();
        void Run(string label, CarSpec spec, double pedal = 1, double ramp = 0.05, int sub = 8, LimiterCfg? lim = null, bool csv = false)
        {
            string? name = csv ? "brk_" + new string(label.Select(c => char.IsLetterOrDigit(c) ? c : '_').ToArray()) : null;
            var (r, _) = Stop(label, spec, pedal, ramp, sub, lim, name);
            runs.Add(r);
            if (csv) plot.Add(label);
            Print(r);
            Assert.True(double.IsFinite(r.DistM) && r.DistM > 0, $"{label}: no stop");
        }
        var rp = road;
        output.WriteLine($"Road base: m {rp.MassKg:F1} kg, h {rp.CgHeightM:F3} m, L {rp.CgToFrontAxleM + rp.CgToRearAxleM:F3} m, static F_N F/R {rp.Corners[0].StaticLoadN:F0}/{rp.Corners[2].StaticLoadN:F0} N, R_e {rp.Tyre.RollingRadiusM} m, T_b,max F/R {rp.BrakeTorqueMaxNm[0]}/{rp.BrakeTorqueMaxNm[2]} N m, mu0 {rp.Tyre.MuX0}, sliding ratio {rp.Tyre.SlidingRatioX}, load sens {rp.Tyre.MuLoadSensX}, F_z0 {rp.Tyre.NominalLoadN} N");

        // Oracles and bias analysis.
        foreach (var (lab, sp) in new[] { ("road", road), ("cup", cup) })
        {
            var ideal = Oracle(sp, false, 0.05);
            var lk = Oracle(sp, true, 0.05);
            output.WriteLine($"Oracle {lab}: ideal-slip a {ideal.A:F3} m/s2 ({ideal.A / Units.StandardGravity:F3} g) -> {ideal.Dist:F2} m; all-locked a {lk.A:F3} m/s2 -> {lk.Dist:F2} m; F_N per wheel at ideal F/R {ideal.FnF:F0}/{ideal.FnR:F0} N");
            var tf = new Mx5T1(sp.Tyre); var trr = new Mx5T1(sp.TyreAt(2));
            double capF = sp.Tyre.RollingRadiusM * tf.PeakMuAt(ideal.FnF).MuX * ideal.FnF, capR = sp.TyreAt(2).RollingRadiusM * trr.PeakMuAt(ideal.FnR).MuX * ideal.FnR;
            output.WriteLine($"  bias at the ideal stop: tyre torque capacity F/R {capF:F0}/{capR:F0} N m per wheel (ideal rear share {capR / (capF + capR):F3}); fitted brakes F/R {sp.BrakeTorqueMaxNm[0]}/{sp.BrakeTorqueMaxNm[2]} (rear share {sp.BrakeTorqueMaxNm[2] / (sp.BrakeTorqueMaxNm[0] + sp.BrakeTorqueMaxNm[2]):F3}); pedal at which F/R reach capacity: {capF / sp.BrakeTorqueMaxNm[0]:F3} / {capR / sp.BrakeTorqueMaxNm[2]:F3}; with rear 1200: {capR / 1200:F3}");
        }

        output.WriteLine("Matrix (road base unless stated). Locked = wheel surface speed < 10 % of V, as a share of the stop above 1 m/s.");
        Run("A baseline = RT-4 (pedal 1, ramp 0.05 s)", road, csv: true);
        foreach (double r in Arr(mx, "brake_ramp_s").Where(x => x != 0.05)) Run($"B ramp {r:F2} s", road, ramp: r);
        foreach (double p in Arr(mx, "pedal").Where(x => x != 1.0)) Run($"C pedal {p:F2}", road, pedal: p, csv: p == 0.5);
        foreach (double p in new[] { 0.55, 0.45, 0.42 }) Run($"C pedal {p:F2}", road, pedal: p);
        foreach (int n in Arr(mx, "substeps").Select(x => (int)x).Where(x => x != 8)) Run($"D substeps {n} (dt 1/{240 * n} s)", road, sub: n);
        foreach (double sr in Arr(mx, "sliding_ratio").Where(x => x != 0.8)) Run($"E sliding ratio {sr:F2} (test copy)", road with { Tyre = road.Tyre with { SlidingRatioX = sr }, TyreRear = road.TyreRear is null ? null : road.TyreRear with { SlidingRatioX = sr } });
        foreach (double mu in new[] { 1.075, 1.10 }) Run($"F mu x{mu:F3}, pedal 1 (test copy)", road with { Tyre = road.Tyre with { MuX0 = mu * road.Tyre.MuX0 }, TyreRear = road.TyreRear is null ? null : road.TyreRear with { MuX0 = mu * road.TyreRear.MuX0 } });
        var rear1200 = road with { BrakeTorqueMaxNm = [road.BrakeTorqueMaxNm[0], road.BrakeTorqueMaxNm[1], 1200, 1200] };
        Run("G rear 1200 N m (hardware), pedal 1", rear1200);
        foreach (double p in new[] { 0.6, 0.5, 0.45 }) Run($"G rear 1200 N m, pedal {p:F2}", rear1200, pedal: p);
        foreach (double ts in Arr(mx, "ideal_slip_target")) Run($"H TEST-ONLY ideal slip limiter, target {ts:F2}", road, lim: new LimiterCfg(ts, 10, 1.0), csv: ts == 0.10);
        Run("H ideal slip 0.10, substeps 32", road, sub: 32, lim: new LimiterCfg(0.10, 10, 1.0));
        Run("I ideal slip 0.10 + mu x1.075 (test copy)", road with { Tyre = road.Tyre with { MuX0 = 1.075 } , TyreRear = road.TyreRear is null ? null : road.TyreRear with { MuX0 = 1.075 } }, lim: new LimiterCfg(0.10, 10, 1.0), csv: true);
        Run("J Cup baseline (pedal 1)", cup);
        Run("J Cup ideal slip 0.10", cup, lim: new LimiterCfg(0.10, 10, 1.0));

        if (Environment.GetEnvironmentVariable("MX5_PHASE2_TELEMETRY") == "1")
        {
            string root = Path.GetDirectoryName(ParameterDatabase.FindRepoFile("project.godot"))!;
            string dir = Path.Combine(root, "telemetry", "phase2", "braking");
            Directory.CreateDirectory(dir);
            var ci = CultureInfo.InvariantCulture;
            var json = "[\n" + string.Join(",\n", runs.Select(r =>
                $"  {{\"label\": {JsonSerializer.Serialize(r.Label)}, \"dist_m\": {r.DistM.ToString("R", ci)}, \"mean_decel\": {r.MeanDecel.ToString("R", ci)}, \"plot\": {(plot.Contains(r.Label) ? "true" : "false")}, \"csv\": {JsonSerializer.Serialize(r.Csv)}}}")) + "\n]\n";
            File.WriteAllText(Path.Combine(dir, "matrix.json"), json);
        }
        // Consistency with the recorded RT-4 baseline (Regression_Baseline §5): the matrix base case IS RT-4.
        // Re-pinned by ADR-036.1 (KL-047 carcass damping): RT-4 45.37 -> 44.80 m (TEST_RESULTS 2026-12-21, stage A);
        // by ADR-036.2 (EBD, rear hardware torque): 44.80 -> 45.78 m (stage B); road ABS (stage D): 45.78 -> 39.86 m;
        // ADR-037 P-4 (road mu_x0 fitted to 112 ft): 39.86 -> 34.14 m (TEST_RESULTS 2026-12-24).
        // Aero drag in the car (ADR-034 item 3, road CdA 0.7 ASSUMED): 34.14 -> 33.76 m (TEST_RESULTS 2026-12-24, aero).
        // ADR-038 refit with drag (road mu_x0 1.179): 33.76 -> 34.14 m (TEST_RESULTS 2026-12-24).
        // ADR-323, wheel mass and springy tyres, nothing refitted: 34.14 -> 34.05 m (TEST_RESULTS 2027-01-02).
        // ADR-324, road tyre fitted again: 34.05 -> 34.14 m.
        Assert.InRange(runs[0].DistM, 34.09, 34.19);
    }

    // =================================================================================================================
    // WP-4 SUPPORT (P2 Part 9, docs/phase2/Physics_Test_Decisions.md): read-only probes that measure what T-NUM-9 "stop"
    // and T-STR-7 car actually see. They do not change or replace those tests and assert nothing about them.
    // =================================================================================================================

    private sealed record RollbackResult(string Label, double TStopCg, double TAllStuck, double RockBackMm, double RestMm,
        double RollBackMm, double RollBackFromStuckMm, double[] WheelRollMm, double[] MaxReFxOverCap, double[] SlipEvents, double DriftAfter8sMm, double FinalSpeed);

    /// <summary>T-NUM-9 stop procedure (15 m/s, neutral, brake step 0.5 held), dissected per wheel.</summary>
    private static RollbackResult Rollback(string label, CarSpec spec, double pedal = 0.5, int substeps = 8, double durS = 8.0, double extraS = 0)
    {
        var v = new Vehicle(spec, TestCar.Settings, SimInfo.TickRateHz, substeps);
        v.Reset(0, 0, 0, 15, 0);
        double a = spec.CgToFrontAxleM, b = spec.CgToRearAxleM, h = spec.CgHeightM;
        double Ground() => (v.State.PositionE + v.State.OrientationEB.ToMatrix() * new Vec3((a - b) / 2, 0, -h)).X;
        double tStop = double.NaN, tStuck = double.NaN, gStop = double.NaN, minAfter = double.PositiveInfinity;
        double[]? angStop = null, angStuck = null;
        var minDelta = new double[4]; var minDeltaStuck = new double[4]; var maxRatio = new double[4]; var slips = new double[4];
        var wasStuck = new bool[4];
        long ticks = (long)Math.Round((durS + extraS) * SimInfo.TickRateHz);
        double g8 = double.NaN;
        for (long k = 0; k < ticks; k++)
        {
            var u = new DriverInputs { Brake = pedal };
            for (int n = 0; n < substeps; n++)
            {
                v.StepSubstep(u, default, n == 0);
                var s = v.State;
                if (double.IsNaN(tStop) && s.VelocityE.X <= 0) { tStop = v.SimTimeS; gStop = Ground(); angStop = (double[])s.WheelAngle.Clone(); }
                bool all = s.BrakeStuck.All(x => x);
                if (!double.IsNaN(tStop) && double.IsNaN(tStuck) && all) { tStuck = v.SimTimeS; angStuck = (double[])s.WheelAngle.Clone(); }
                if (angStop != null)
                {
                    minAfter = Math.Min(minAfter, Ground());
                    for (int i = 0; i < 4; i++)
                    {
                        minDelta[i] = Math.Min(minDelta[i], s.WheelAngle[i] - angStop[i]);
                        double cap = pedal * spec.BrakeTorqueMaxNm[i];
                        maxRatio[i] = Math.Max(maxRatio[i], Math.Abs(spec.TyreAt(i).RollingRadiusM * v.Diag.Fx[i]) / cap);
                        if (wasStuck[i] && !s.BrakeStuck[i]) slips[i]++;
                    }
                }
                if (angStuck != null) for (int i = 0; i < 4; i++) minDeltaStuck[i] = Math.Min(minDeltaStuck[i], s.WheelAngle[i] - angStuck[i]);
                for (int i = 0; i < 4; i++) wasStuck[i] = s.BrakeStuck[i];
            }
            if (k == (long)Math.Round(durS * SimInfo.TickRateHz) - 1) g8 = Ground();
        }
        double re = spec.Tyre.RollingRadiusM;
        var roll = minDelta.Select(x => -x * re * 1000).ToArray();
        return new RollbackResult(label, tStop, tStuck, (gStop - minAfter) * 1000, (gStop - Ground()) * 1000, roll.Max(),
            minDeltaStuck.Select(x => -x * re * 1000).Max(), roll, maxRatio, slips, extraS > 0 ? (Ground() - g8) * 1000 : double.NaN, v.State.VelocityE.Length);
    }

    [Fact]
    public void Wp4_TNum9_RollbackDissection_ReportOnly()
    {
        var cup = TestCar.Spec;
        output.WriteLine("T-NUM-9 stop procedure, dissected (READ-ONLY probe; the test itself is unchanged). Brake capacity per wheel = pedal x T_b,max (static = kinetic).");
        var cases = new List<RollbackResult>
        {
            Rollback("as T-NUM-9: Cup, pedal 0.5, 8 sub, 8 s (+22 s drift check)", cup, extraS: 22),
            Rollback("substeps 32", cup, substeps: 32),
            Rollback("substeps 128", cup, substeps: 128),
            Rollback("pedal 1.0", cup, pedal: 1.0),
            Rollback("pedal 0.5, rear 1200 N m (hardware, test copy)", cup with { BrakeTorqueMaxNm = [cup.BrakeTorqueMaxNm[0], cup.BrakeTorqueMaxNm[1], 1200, 1200] }),
            Rollback("pedal 0.3", cup, pedal: 0.3),
        };
        foreach (var r in cases)
            output.WriteLine($"  {r.Label,-58} CG stop t {r.TStopCg:F3} s, all 4 brakes stuck t {r.TAllStuck:F3} s | rock-back {r.RockBackMm:F2} mm, rests {r.RestMm:F2} mm back | wheel roll-back max {r.RollBackMm:F3} mm (FL/FR/RL/RR "
                + string.Join("/", r.WheelRollMm.Select(x => x.ToString("F2", CultureInfo.InvariantCulture))) + $"), measured from all-stuck {r.RollBackFromStuckMm:F3} mm | max R_e|Fx|/capacity after stop F/R {r.MaxReFxOverCap[0]:F2}/{r.MaxReFxOverCap[2]:F2} | stuck->slip events F/R {r.SlipEvents[0]}/{r.SlipEvents[2]}"
                + (double.IsNaN(r.DriftAfter8sMm) ? "" : $" | drift 8 s -> 30 s {r.DriftAfter8sMm:E2} mm, final |v| {r.FinalSpeed:E1}"));
        // Spring-back torque oracle: at the stop the tread carries the deceleration force; at 0.5 pedal the decel is brake-limited.
        double m = cup.MassKg, g = Units.StandardGravity, hcg = cup.CgHeightM, L = cup.CgToFrontAxleM + cup.CgToRearAxleM;
        double tF = 0.5 * cup.BrakeTorqueMaxNm[0], tR = 0.5 * cup.BrakeTorqueMaxNm[2], re = cup.Tyre.RollingRadiusM;
        double ax = 2 * (tF + tR) / re / m;
        output.WriteLine($"Oracle (quasi-static, pedal 0.5): brake-limited decel {ax:F2} m/s2 ({ax / g:F3} g); per-wheel brake force F/R {tF / re:F0}/{tR / re:F0} N = tread force at the stop; "
            + $"load transfer {m * ax * hcg / L / 2:F0} N per wheel; pitch released at the stop. Spring-back reaction torque bound = R_e x stored tread force = F {tF:F0} / R {tR:F0} N m against holding capacity F {tF:F0} / R {tR:F0} N m: ratio 1.0 at the bound, so ANY dynamic overshoot of the release slips the brake.");
    }

    [Fact]
    public void Wp4_TStr7_WheelLoads_ReportOnly()
    {
        var sp = TestCar.Spec;
        var v = TestCar.Make();
        v.Reset(0, 0, 0, 20, 3);
        double tEnd = 8.0, fyPk = 0, tFy = 0, minFn = double.PositiveInfinity, tMin = 0, ayAtMin = 0;
        var atPk = new double[4]; double ayPk = 0;
        int lost = 0;
        for (int k = 0; k < tEnd * 240; k++)
        {
            double time = k / 240.0, steer = 0.30 * time / tEnd, speed = v.State.VelocityE.Length;
            v.Tick(new DriverInputs { SteerCmd = steer, Throttle = Math.Clamp(0.3 + (20 - speed) * 0.5, 0, 1) });
            var aB = v.State.OrientationEB.ToMatrix().Transposed() * v.Diag.AccelerationE;
            double fy = v.Diag.Fy[0] + v.Diag.Fy[1];
            if (fy > fyPk) { fyPk = fy; tFy = time; ayPk = aB.Y; for (int i = 0; i < 4; i++) atPk[i] = v.Diag.NormalLoad[i]; }
            for (int i = 0; i < 4; i++) { if (v.Diag.NormalLoad[i] < minFn) { minFn = v.Diag.NormalLoad[i]; tMin = time; ayAtMin = aB.Y; } if (!v.Diag.Contact[i]) lost++; }
        }
        // Oracle: steady roll moment m a_y h shared by roll stiffness K_phi = k_w t^2 / 2 + k_arb t^2 per axle (corner forces
        // act at the contact patch along the normal: no roll centres, no geometry, KL-014); no aero.
        double tf = sp.TrackFrontM, tr = sp.TrackRearM;
        double kf = sp.Corners[0].WheelRateNPerM, kr = sp.Corners[2].WheelRateNPerM;
        double kphiF = kf * tf * tf / 2 + sp.ArbFrontNPerM * tf * tf, kphiR = kr * tr * tr / 2 + sp.ArbRearNPerM * tr * tr;
        double mRoll = sp.MassKg * ayPk * sp.CgHeightM;
        double dF = mRoll * kphiF / (kphiF + kphiR) / tf, dR = mRoll * kphiR / (kphiF + kphiR) / tr;
        output.WriteLine($"T-STR-7 manoeuvre (20 m/s, steer 0 -> 0.30 over 8 s), READ-ONLY probe. Static F_N F/R {sp.Corners[0].StaticLoadN:F0}/{sp.Corners[2].StaticLoadN:F0} N; K_phi F/R {kphiF:F0}/{kphiR:F0} N m/rad (front share {kphiF / (kphiF + kphiR):F3}); h {sp.CgHeightM} m, t F/R {tf}/{tr} m");
        output.WriteLine($"  front F_y peak {fyPk:F0} N at t {tFy:F2} s, a_y {ayPk:F2} m/s2: F_N FL/FR/RL/RR {atPk[0]:F0}/{atPk[1]:F0}/{atPk[2]:F0}/{atPk[3]:F0} N");
        output.WriteLine($"  oracle at that a_y: lateral transfer F/R {dF:F0}/{dR:F0} N -> inside-front {sp.Corners[0].StaticLoadN - dF:F0} N, inside-rear {sp.Corners[2].StaticLoadN - dR:F0} N (sim inside F/R {Math.Min(atPk[0], atPk[1]):F0}/{Math.Min(atPk[2], atPk[3]):F0} N)");
        output.WriteLine($"  minimum F_N over the run {minFn:F0} N at t {tMin:F2} s (a_y {ayAtMin:F2}); wheel-ticks with contact lost: {lost}");
        Assert.True(double.IsFinite(minFn));
    }
}
