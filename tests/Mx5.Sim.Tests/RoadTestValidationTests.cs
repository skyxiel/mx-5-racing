using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using Mx5.Sim.Headless;
using Mx5.Sim.Model;
using Mx5.Sim.Parameters;
using Xunit;
using Xunit.Abstractions;

namespace Mx5.Sim.Tests;

/// <summary>
/// PB Stage 1 road-test checks (docs/research/road_test_reference.md §5): CT-1, CT-2, RT-1, RT-2, RT-3, RT-4.
/// Every check prints measured vs reference, with and without the 1-ft rollout, and the launch-rpm sweep.
/// Pass/fail bounds exactly as the reference note §5 says; tyre-grip-dependent checks (RT-2, RT-4) are REPORT ONLY
/// because the tyres are uncalibrated placeholders (mu 1.0 ASSUMED). Results: docs/TEST_RESULTS.md, docs/research/road_test_results.md.
/// </summary>
public class RoadTestValidationTests(ITestOutputHelper output)
{
    public const double Mph = 0.44704;
    public const double V60 = 60 * Mph;              // 26.8224 m/s
    public const double V100kmh = 100 / 3.6;          // 27.7778 m/s
    public const double QuarterMile = 402.336;        // m
    public const double Rollout = 0.3048;             // m (1 ft)

    private static readonly Dictionary<string, CarSpec> Specs = new();
    public static CarSpec Spec(string baseId)
    {
        lock (Specs)
        {
            if (!Specs.TryGetValue(baseId, out var s)) Specs[baseId] = s = RoadTestSuite.SpecFor(baseId);
            return s;
        }
    }

    public static Scenario LoadScenario(string file) =>
        Scenario.Load(ParameterDatabase.FindRepoFile(Path.Combine("tools", "scenarios", file)));

    /// <summary>Hand calculation (M2) with the SAME inputs as the sim, taken from the CarSpec.</summary>
    public static PointMassLaunch HandCalc(CarSpec s, bool rotatingInertia = true, double cda = 0, double? crr = null) =>
        WithRho(PointMassLaunch.FromSpec(s, rotatingInertia, cda, crr), s.Aero.AirDensityKgM3);
    private static PointMassLaunch WithRho(PointMassLaunch h, double rho) { if (rho > 0) h.Rho = rho; return h; } // the car's rho (SimSettings)

    private void PrintRun(RoadTestRun r, RoadTestConfig rt)
    {
        var cols = new List<string> { $"{r.Label,-22}" };
        foreach (double v in rt.TimeToSpeedMs)
        {
            double t = r.TimeToSpeed(v);
            cols.Add($"0-{v / Mph:F0}mph {t,6:F3} s (rollout {r.TimeToSpeedWithRollout(v, rt.RolloutM),6:F3})");
        }
        foreach (double x in rt.TimeToDistanceM)
            cols.Add($"{x:F0} m {r.TimeToDistance(x),6:F3} s (rollout {r.TimeToDistanceWithRollout(x, rt.RolloutM),6:F3}) trap {r.TrapSpeed(x, rt.TrapWindowM) / Mph,6:F2} mph (inst {r.SpeedAtDistance(x) / Mph:F2})");
        double tEnd = rt.TimeToSpeedMs.Count > 0 ? r.TimeToSpeed(rt.TimeToSpeedMs.Max()) : r.FinalT;
        if (double.IsNaN(tEnd)) tEnd = r.FinalT;
        cols.Add($"shifts {r.ShiftsBefore(tEnd)} ({r.ShiftTimeBefore(tEnd):F3} s), clutch slip {r.ClutchSlipTimeBefore(tEnd):F3} s ({r.ClutchEnergyJ / 1000:F0} kJ), spin>0.15 {r.WheelspinTimeBefore(tEnd, 0.15):F3} s, limiter {r.LimiterTimeBefore(tEnd):F3} s{(r.Stalled ? ", STALLED" : "")}");
        output.WriteLine(string.Join(" | ", cols));
    }

    private RoadTestSuite.SweepResult RunAndPrint(string file, Func<Vehicle, TestLoads>? extra = null, CarSpec? spec = null)
    {
        var sc = LoadScenario(file);
        var rt = sc.RoadTest!;
        var res = RoadTestSuite.Run(sc, spec ?? Spec(rt.Base), TestCar.Settings, extra);
        output.WriteLine($"{rt.CheckId} '{sc.Name}' base {rt.Base}; shift at {rt.ShiftUpRpm:F0} rpm; rollout {rt.RolloutM} m");
        foreach (var r in res.Runs) PrintRun(r, rt);
        output.WriteLine($"BEST: {res.Best.Label}");
        foreach (var r in res.ShiftSensitivity) { output.WriteLine($"shift sensitivity {r.ShiftUpRpm:F0} rpm (at the best launch):"); PrintRun(r, rt); }
        return res;
    }

    // ------------------------------------------------------------------ CT-1

    [Fact]
    public void CT1_Cup0To60_WithinFivePercentOfHandCalc()
    {
        var res = RunAndPrint("ct1_cup_0_60.json");
        var spec = Spec("cup_2026");
        var hc = HandCalc(spec, cda: spec.Aero.DragAreaM2); // the sim has drag since ADR-034 item 3 (PM §7.7)
        var hcRef = HandCalc(spec, rotatingInertia: false, cda: 0.70, crr: 0.015); // the reference note's §4.3 variant
        var fails = new List<string>();
        output.WriteLine($"CT-1 theory check (NOT a road test): sim 0-60 mph (no rollout) vs M2 hand calc at the same launch rpm, same inputs (rotating inertia on, drag CdA {spec.Aero.DragAreaM2} m², DB C_rr)");
        foreach (var r in res.Runs.Where(r => r.LaunchRpm.HasValue))
        {
            double sim = r.TimeToSpeed(V60), m2 = hc.Run(r.LaunchRpm!.Value, 15).TimeToSpeed(V60);
            double m2ref = hcRef.Run(r.LaunchRpm.Value, 15).TimeToSpeed(V60);
            double err = (sim - m2) / m2;
            output.WriteLine($"  launch {r.LaunchRpm,5:F0} rpm: sim {sim:F3} s, M2 {m2:F3} s ({err * 100:+0.0;-0.0} %), note-§4.3 variant (no inertia, CdA 0.7, Crr 0.015) {m2ref:F3} s; 0-100 km/h sim {r.TimeToSpeed(V100kmh):F3} s, shifts before 100 km/h {r.ShiftsBefore(r.TimeToSpeed(V100kmh))}");
            if (!(Math.Abs(err) <= 0.05)) fails.Add($"{r.LaunchRpm:F0} rpm: {err * 100:F1} %");
        }
        var best = res.Best;
        output.WriteLine($"CT-1 best: {best.Label} 0-60 {best.TimeToSpeed(V60):F3} s (rollout {best.TimeToSpeedWithRollout(V60, Rollout):F3} s); 0-100 km/h {best.TimeToSpeed(V100kmh):F3} s; reference-note prediction 6.0-6.3 s (theory, no real data)");
        Assert.True(fails.Count == 0, "CT-1 outside ±5 % of the hand calc: " + string.Join("; ", fails));
    }

    // ------------------------------------------------------------------ CT-2

    [Fact]
    public void CT2_CupTopSpeed_BelowDaytonaBound_AndMatchesEquilibrium()
    {
        var res = RunAndPrint("ct2_cup_top_speed.json");
        var r = res.Best;
        double v = r.FinalSpeed;
        var spec = Spec("cup_2026");
        double cda = spec.Aero.DragAreaM2;
        var (vEq, limiterBound) = HandCalc(spec, cda: cda).TopSpeed();
        var (vEqNoDrag, _) = HandCalc(spec).TopSpeed();
        output.WriteLine($"CT-2: sim solo top speed {v:F2} m/s ({v / Mph:F1} mph) after {r.FinalT:F1} s in gear {r.Samples[^1].Gear}; bound <= 65.3 m/s (146 mph, drafted, RR-064)");
        output.WriteLine($"      M2 equilibrium, same inputs as the sim (drag CdA {cda} m² ASSUMED, rho {spec.Aero.AirDensityKgM3} kg/m³, PM §7.7 / ADR-034 item 3): {vEq:F2} m/s ({(limiterBound ? "rev-limiter bound" : "drag bound")}); without drag it would be {vEqNoDrag:F2} m/s");
        Assert.True(Math.Abs(v - vEq) / vEq <= 0.02, $"sim {v:F2} vs M2 {vEq:F2} m/s: outside ±2 %");
        Assert.True(v <= 65.3, $"CT-2 FAIL: solo top speed {v:F2} m/s > 65.3 m/s bound.");
    }

    public static double CupCdA()
    {
        string db = ParameterDatabase.FindRepoFile(Path.Combine("config", "vehicle", "mx5_cup_2026.json"));
        return ParameterDatabase.Load(db).Scalar("aero.drag_area_CdA");
    }

    // ------------------------------------------------------------------ RT-1 / RT-3

    [Fact]
    public void RT1_RT3_RoadQuarterMile_TrapAndElapsedTime()
    {
        var res = RunAndPrint("rt1_rt3_road_quarter_mile.json");
        var b = res.Best;
        double trapMph = b.TrapSpeed(QuarterMile, 20.1) / Mph;
        double et = b.TimeToDistanceWithRollout(QuarterMile, Rollout), etNo = b.TimeToDistance(QuarterMile);
        var withDrag = RunAndPrint("rt1_rt3_road_quarter_mile.json", RoadTestRunner.DiagnosticDrag(CupCdA()));
        double trapDrag = withDrag.Best.TrapSpeed(QuarterMile, 20.1) / Mph;
        output.WriteLine($"RT-1 trap: sim {trapMph:F2} mph vs 94.1-97.0 (nominal 95.5, A1); ±10 % band [{94.1 * 0.9:F1}, {97.0 * 1.1:F1}], ±5 % band [{94.1 * 0.95:F1}, {97.0 * 1.05:F1}] -> stage 1a {(InBand(trapMph, 94.1, 97.0, 0.10) ? "PASS" : "FAIL")}, end-of-stage-1 {(InBand(trapMph, 94.1, 97.0, 0.05) ? "PASS" : "FAIL")}");
        output.WriteLine($"RT-3 ET: sim {et:F3} s with rollout ({etNo:F3} s without) vs 14.2-14.5 (nominal 14.4, A1) -> stage 1a {(InBand(et, 14.2, 14.5, 0.10) ? "PASS" : "FAIL")}, end-of-stage-1 {(InBand(et, 14.2, 14.5, 0.05) ? "PASS" : "FAIL")}");
        output.WriteLine($"DIAGNOSTIC ONLY (test-only drag load, CdA {CupCdA()} m² = Cup ASSUMED; road CdA UNKNOWN): trap {trapDrag:F2} mph, ET {withDrag.Best.TimeToDistanceWithRollout(QuarterMile, Rollout):F3} s");
        Assert.True(InBand(trapMph, 94.1, 97.0, 0.10), $"RT-1 FAIL: trap {trapMph:F2} mph outside the ±10 % band of 94.1-97.0 mph (sim has no aero drag)");
        Assert.True(InBand(et, 14.2, 14.5, 0.10), $"RT-3 FAIL: ET {et:F3} s outside the ±10 % band of 14.2-14.5 s");
    }

    /// <summary>Inside [lo, hi] widened by ±tol (fraction of the band edges).</summary>
    public static bool InBand(double x, double lo, double hi, double tol) => x >= lo * (1 - tol) && x <= hi * (1 + tol);

    // ------------------------------------------------------------------ RT-2 (report only)

    [Fact]
    public void RT2_Road0To60_ReportOnly()
    {
        var res = RunAndPrint("rt2_road_0_60.json");
        var b = res.Best;
        double t = b.TimeToSpeedWithRollout(V60, Rollout);
        var hc = HandCalc(Spec("road_nd2_club"));
        output.WriteLine($"RT-2 (REPORT ONLY; road tyre mu fitted to RR-059 skidpad/braking, ADR-037): best {b.Label}: 0-60 {t:F3} s with rollout ({b.TimeToSpeed(V60):F3} s without) vs 5.4-5.9 s (nominal 5.7, A1, with rollout ASSUMED); " +
            $"would be stage 1a {(InBand(t, 5.4, 5.9, 0.10) ? "inside" : "outside")} ±10 %; M2 same inputs at {b.LaunchRpm?.ToString("F0") ?? "-"} rpm: {(b.LaunchRpm.HasValue ? hc.Run(b.LaunchRpm.Value, 15).TimeToSpeed(V60).ToString("F3") : "n/a")} s (no rollout)");
        Assert.True(double.IsFinite(t), "RT-2: did not reach 60 mph");
    }

    // ------------------------------------------------------------------ RT-4 (report only)

    [Fact]
    public void RT4_Road60To0_ReportOnly()
    {
        var sc = LoadScenario("rt4_road_60_0.json");
        var r = RoadTestRunner.Run(sc, sc.RoadTest!, TestCar.Make(Spec("road_nd2_club")), null);
        double dist = r.FinalX, ft = dist / 0.3048;
        output.WriteLine($"RT-4 (CALIBRATION CHECK, not validation: road mu_x0 fitted to this target with the idealised ABS, ADR-037; ABS ADR-036.2 stage D): 60-0 mph {dist:F2} m ({ft:F0} ft) in {r.FinalT:F2} s, final v {r.FinalSpeed:F3} m/s; reference 34.1 m (112 ft, B1); ratio {dist / 34.1:F3}");
        Assert.True(r.FinalSpeed < 0.1 && double.IsFinite(dist), "RT-4: did not stop");
    }
    // ------------------------------------------------------------------ standing-start diagnosis

    private sealed record Step(string Name, Func<CarSpec, CarSpec> Spec, Action<PointMassLaunch> Hc, double ShiftRpm = 7450);

    /// <summary>
    /// Time-loss breakdown of the standing start (PB Stage 1 "fix the slow standing start"). Losses are removed one at a time,
    /// cumulatively, from the T-GAR-12 smoke configuration; each step is also run through the M2 hand calc with the same toggles.
    /// The counterfactual specs are in-memory test copies, never parameter changes (ADR-019). Steps 3-7 are not proposals:
    /// they only measure how much time each mechanism costs.
    /// </summary>
    [Theory]
    [InlineData("road_nd2_club")]
    [InlineData("cup_2026")]
    public void StandingStart_TimeLossBreakdown(string baseId)
    {
        var sc = LoadScenario(baseId == "cup_2026" ? "ct1_cup_0_60.json" : "rt2_road_0_60.json");
        var rt = sc.RoadTest!;
        var spec0 = Spec(baseId);
        var sweep = rt.LaunchSweepRpm.Select(rpm => RoadTestRunner.Run(sc, rt, TestCar.Make(spec0), rpm, 7450)).ToList();
        double launch = sweep.OrderBy(r => r.TimeToSpeed(V60)).First().LaunchRpm!.Value;
        var steps = new List<Step>
        {
            new("0 T-GAR-12 smoke: auto-clutch, shift 7000", s => s, _ => { }, 7000),
            new($"1 test method: best launch of the sweep ({launch:F0} rpm), shift 7450", s => s, _ => { }),
            new("2 + shift on the limiter (7500)", s => s, _ => { }, 7500),
            new("3 + shift time ~0 (1 ms)", s => s with { Drivetrain = s.Drivetrain with { ShiftTimeUpS = 0.001 } }, h => h.ShiftTimeS = 0.001, 7500),
            new("4 + tyre mu x3 (no traction limit)", s => s with { Tyre = s.Tyre with { MuX0 = 3 * s.Tyre.MuX0 } }, h => h.Mu *= 3, 7500),
            new("5 + rotating inertia x0.2 (engine, wheels)", s => s with { Engine = s.Engine with { InertiaKgM2 = 0.2 * s.Engine.InertiaKgM2 }, Tyre = s.Tyre with { WheelSpinInertiaKgM2 = 0.2 * s.Tyre.WheelSpinInertiaKgM2 } },
                h => { h.EngineInertia *= 0.2; h.WheelInertiaEach *= 0.2; }, 7500),
            new("6 + driveline efficiency 1", s => s with { Drivetrain = s.Drivetrain with { Efficiency = 1 } }, h => h.Efficiency = 1, 7500),
            new("7 + rolling resistance 0", s => s with { Tyre = s.Tyre with { RollingResistanceCoeff = 0 } }, h => h.RollingResistanceCoeff = 0, 7500),
        };
        output.WriteLine($"Standing-start breakdown, base {baseId}: 0-60 mph, NO rollout (with rollout in brackets). Cumulative; Δ = time this step removes.");
        output.WriteLine("| step | sim 0-60 [s] | Δ sim [s] | M2 same toggles [s] | Δ M2 [s] | sim: shifts / shift-open time / rear slip>0.15 time / clutch-slip time [s] |");
        output.WriteLine("|---|---|---|---|---|---|");
        var spec = spec0;
        var hc = HandCalc(spec0);
        double prevSim = double.NaN, prevHc = double.NaN;
        foreach (var st in steps)
        {
            spec = st.Spec(spec);
            st.Hc(hc);
            var r = st.Name.StartsWith("0") ? RoadTestRunner.Run(sc, rt, TestCar.Make(spec), null, st.ShiftRpm)
                                            : RoadTestRunner.Run(sc, rt, TestCar.Make(spec), launch, st.ShiftRpm);
            double t = r.TimeToSpeed(V60);
            hc.ShiftRpm = Math.Min(st.ShiftRpm, hc.RevLimitRpm - 1);
            double th = hc.Run(r.LaunchRpm ?? launch, 15).TimeToSpeed(V60);
            output.WriteLine($"| {st.Name} | {t:F3} ({r.TimeToSpeedWithRollout(V60, Rollout):F3}) | {prevSim - t:F3} | {th:F3} | {prevHc - th:F3} | {r.ShiftsBefore(t)} / {r.ShiftTimeBefore(t):F3} / {r.WheelspinTimeBefore(t, 0.15):F3} / {r.ClutchSlipTimeBefore(t):F3} |");
            prevSim = t; prevHc = th;
            Assert.True(double.IsFinite(t), $"{st.Name}: did not reach 60 mph");
        }
        var drag = RoadTestRunner.Run(sc, rt, TestCar.Make(spec0), launch, 7450);
        var noDrag = RoadTestRunner.Run(sc, rt, TestCar.Make(spec0 with { Aero = new AeroSpec() }), launch, 7450);
        output.WriteLine($"Aero (PM §7.7, in the sim since ADR-034): drag CdA {spec0.Aero.DragAreaM2} m² (ASSUMED) adds {drag.TimeToSpeed(V60) - noDrag.TimeToSpeed(V60):F3} s to 0-60 ({launch:F0} rpm launch).");
        hc = HandCalc(spec0);
        output.WriteLine($"Hand calc M2 at {launch:F0} rpm: as the sim {hc.Run(launch, 15).TimeToSpeed(V60):F3} s; reference-note §4.3 variant (no rotating inertia, CdA 0.7, Crr 0.015) {HandCalc(spec0, false, 0.7, 0.015).Run(launch, 15).TimeToSpeed(V60):F3} s");
    }

    /// <summary>
    /// The launch driver holds the launch rpm by clutch slip until the driveline catches up (Cup, 4000 rpm: not traction-limited),
    /// and the "shift on the limiter" option shifts once the limiter cuts.
    /// </summary>
    [Fact]
    public void LaunchDriver_HoldsLaunchRpm_AndShiftsOnLimiter()
    {
        var sc = LoadScenario("ct1_cup_0_60.json");
        var r = RoadTestRunner.Run(sc, sc.RoadTest!, TestCar.Make(Spec("cup_2026")), 4000, 7500);
        var slipPhase = r.Samples.Where(x => x.ClutchSlipping && x.T > 0.3 && x.Gear == 1 && !x.Shifting).ToList();
        double tLock = r.Samples.First(x => !x.ClutchSlipping && x.T > 0.1).T;
        double meanRpm = slipPhase.Where(x => x.T < tLock).Average(x => x.Rpm);
        var firstShift = r.Samples.Zip(r.Samples.Skip(1)).First(p => p.Second.Gear > p.First.Gear);
        output.WriteLine($"lock-up at {tLock:F3} s, mean engine speed while slipping {meanRpm:F0} rpm (target 4000); 1st->2nd at {firstShift.Second.T:F3} s, {firstShift.First.Rpm:F0} rpm, limiter time before {r.LimiterTimeBefore(firstShift.Second.T):F4} s");
        Assert.InRange(meanRpm, 3900, 4100);
        Assert.True(r.LimiterTimeBefore(firstShift.Second.T) > 0, "shift-on-limiter shifted before the limiter cut");
        Assert.True(firstShift.First.Rpm > 7400);
    }
}
