using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Linq;
using Mx5.Sim.Model;
using Xunit;
using Xunit.Abstractions;

namespace Mx5.Sim.Tests;

/// <summary>T-NUM-2, T-NUM-4, T-NUM-6, T-NUM-8, T-NUM-9, T-PERF-1 (PHYSICS_MODEL §5, numerical_simulation.md §9).</summary>
public class NumericsTests(ITestOutputHelper output)
{
    private static readonly double G = Units.StandardGravity;

    // ------------------------------------------------------------ T-NUM-2 --

    private sealed record Trace(List<double> Yaw, List<double> Speed, double FinalY, double FinalSpeed, double StopDistance);

    private static Trace RunStepSteer(int substeps)
    {
        var v = TestCar.Make(substeps: substeps);
        v.Reset(0, 0, 0, 25, 4);
        var yaw = new List<double>(); var spd = new List<double>();
        for (int k = 0; k < 5 * 240; k++)
        {
            double t = k / 240.0;
            v.Tick(new DriverInputs { Throttle = 0.25, SteerCmd = t >= 0.5 ? 2.0 * Units.DegToRad / v.Spec.RoadWheelLockRad : 0 });
            yaw.Add(v.State.AngularVelocityB.Z);
            spd.Add(v.State.VelocityE.Length);
        }
        return new Trace(yaw, spd, v.State.PositionE.Y, v.State.VelocityE.Length, 0);
    }

    private static Trace RunBraking(int substeps)
    {
        var v = TestCar.Make(substeps: substeps);
        v.Reset(0, 0, 0, 40, 0);
        double x0 = v.State.PositionE.X, dist = double.NaN, prevX = x0, prevV = 40;
        var spd = new List<double>();
        for (int k = 0; k < 10 * 240; k++)
        {
            v.Tick(new DriverInputs { Brake = 0.5 });
            double vx = v.State.VelocityE.X;
            spd.Add(vx);
            if (double.IsNaN(dist) && vx <= 10)
            {
                double f = (prevV - 10) / (prevV - vx); // interpolate to exactly 10 m/s
                dist = prevX + f * (v.State.PositionE.X - prevX) - x0;
                break;
            }
            prevX = v.State.PositionE.X; prevV = vx;
        }
        return new Trace([], spd, 0, 0, dist);
    }

    [Fact]
    public void TNum2_ConvergenceStepSteer()
    {
        var refr = RunStepSteer(64); // 1/15360 s
        double peak = refr.Yaw.Max(Math.Abs);
        var levels = new[] { 2, 4, 8, 16, 32 };
        var eYaw = new List<double>(); var eSpd = new List<double>(); var eY = new List<double>();
        foreach (int n in levels)
        {
            var r = RunStepSteer(n);
            double rms = Math.Sqrt(r.Yaw.Zip(refr.Yaw, (a, b) => (a - b) * (a - b)).Average());
            eYaw.Add(rms / peak);
            eSpd.Add(Math.Abs(r.FinalSpeed - refr.FinalSpeed) / refr.FinalSpeed);
            eY.Add(Math.Abs(r.FinalY - refr.FinalY));
            output.WriteLine($"dt = 1/{240 * n}: yaw-rate RMS error {rms / peak:P4} of peak, final speed error {eSpd[^1]:P5}, lateral position error {eY[^1] * 100:F3} cm");
        }
        // Observed order from successive differences (independent of the reference's own error).
        var ys = levels.Select(n => RunStepSteer(n).FinalY).ToList();
        var pList = new List<double>();
        for (int i = 0; i + 2 < ys.Count; i++)
        {
            pList.Add(Math.Log2(Math.Abs(ys[i] - ys[i + 1]) / Math.Abs(ys[i + 1] - ys[i + 2])));
            output.WriteLine($"observed order of final y from 1/{240 * levels[i]}, 1/{240 * levels[i + 1]}, 1/{240 * levels[i + 2]}: p = {pList[^1]:F3}");
        }
        // Proposed thresholds (numerical_simulation.md §9.1) at 1/960 s (index 1).
        int op = Array.IndexOf(levels, SimInfo.SubstepsPerTick); // operating dt, 1/1920 s (ADR-031)
        Assert.True(eYaw[op] <= 0.01, "yaw-rate RMS error <= 1 % of peak at the operating dt");
        Assert.True(eSpd[op] <= 0.001, "speed error <= 0.1 % at the operating dt");
        Assert.True(eY[op] <= 0.02, "lateral position error <= 2 cm after 5 s at the operating dt");
        Assert.All(pList, p => Assert.InRange(p, 0.8, 1.2));
    }

    [Fact]
    public void TNum2_ConvergenceBraking()
    {
        double refD = RunBraking(64).StopDistance;
        var levels = new[] { 2, 4, 8, 16, 32 };
        var e = new List<double>();
        foreach (int n in levels)
        {
            double d = RunBraking(n).StopDistance;
            e.Add(Math.Abs(d - refD) / refD);
            output.WriteLine($"dt = 1/{240 * n}: 40 -> 10 m/s distance {d:F5} m (reference {refD:F5} m), error {e[^1]:P5}");
        }
        output.WriteLine("(apparent order against the 1/15360 s reference rises at fine dt because the reference itself carries a first-order error)");
        Assert.True(e[Array.IndexOf(levels, SimInfo.SubstepsPerTick)] <= 0.001, "stopping distance error <= 0.1 % at the operating dt");
    }

    // ------------------------------------------------------------ T-NUM-4 --

    private static DriverInputs Script(int tick)
    {
        double t = tick / 240.0;
        var u = new DriverInputs { Throttle = t < 8 ? 1 : 0, Brake = t >= 8 && t < 10 ? 0.6 : 0, SteerCmd = 0.25 * Math.Sin(0.7 * t) };
        // Gear events and control changes only on 120 Hz boundaries (even ticks) for the 60/120-style comparison.
        int even = tick - tick % 2;
        u.SteerCmd = 0.25 * Math.Sin(0.7 * even / 240.0);
        u.GearUp = tick == 600 || tick == 1200;
        return u;
    }

    [Fact]
    public void TNum4_Repeatability()
    {
        int ticks = 12 * 240;
        var a = TestCar.Make(); a.AutoClutch = true; a.Reset(0, 0, 0, 0, 1);
        var b = TestCar.Make(); b.AutoClutch = true; b.Reset(0, 0, 0, 0, 1);
        VehicleState? saved = null;
        var hashesA = new List<ulong>();
        int mismatches = 0;
        for (int k = 0; k < ticks; k++)
        {
            a.Tick(Script(k)); b.Tick(Script(k));
            hashesA.Add(a.State.Hash());
            if (a.State.Hash() != b.State.Hash()) mismatches++;
            if (k == 2000) saved = a.State.Clone();
        }
        // 4b: save/restore at tick 2000 and continue.
        var c = TestCar.Make(); c.AutoClutch = true; c.State = saved!;
        int restoreMismatch = 0;
        for (int k = 2001; k < ticks; k++) { c.Tick(Script(k)); if (c.State.Hash() != hashesA[k]) restoreMismatch++; }
        // 4e: 240 Hz x 4 vs 120 Hz x 8 (same dt), compared at common ticks.
        var d = new Vehicle(TestCar.Spec, TestCar.Settings, 120, 2 * SimInfo.SubstepsPerTick) { AutoClutch = true };
        d.Reset(0, 0, 0, 0, 1);
        int rateMismatch = 0;
        for (int k = 0; k < ticks; k += 2)
        {
            var u = Script(k);
            d.Tick(u);
            if (d.State.Hash() != hashesA[k + 1]) rateMismatch++;
        }
        output.WriteLine($"4a: {ticks} ticks ({a.State.StepCount} substeps) run twice: {mismatches} hash mismatches; final hash {a.State.Hash():X16}");
        output.WriteLine($"4b: restore at tick 2000 and continue: {restoreMismatch} mismatches");
        output.WriteLine($"4e: 120 Hz x 16 vs 240 Hz x 8 at common ticks: {rateMismatch} mismatches; final gear {a.State.Gear}, speed {a.State.VelocityE.Length:F2} m/s");
        Assert.Equal(0, mismatches);
        Assert.Equal(0, restoreMismatch);
        Assert.Equal(0, rateMismatch);
    }

    // ------------------------------------------------------------ T-NUM-6 --

    private static (double Residual, double Throughput) EnergyRun(int substeps)
    {
        var v = TestCar.Make(substeps: substeps);
        v.Reset(0, 0, 0, 15, 2);
        double e0 = v.MechanicalEnergyJ(), work = 0, through = 0;
        for (int k = 0; k < 5 * 240; k++)
        {
            double t = k / 240.0;
            var u = t < 3 ? new DriverInputs { Throttle = 1, SteerCmd = 0.15 } : new DriverInputs { Brake = 0.4, SteerCmd = 0.05 };
            for (int n = 0; n < substeps; n++)
            {
                v.StepSubstep(u, default, n == 0);
                work += v.Diag.NonConservativePowerW * v.Dt;
                through += Math.Abs(v.Diag.NonConservativePowerW) * v.Dt;
            }
        }
        return (v.MechanicalEnergyJ() - e0 - work, through);
    }

    [Fact]
    public void TNum6_EnergyBookkeepingFullCar()
    {
        var res = new[] { 8, 16, 32 }.Select(n => (n, r: EnergyRun(n))).ToList();
        foreach (var (n, r) in res)
            output.WriteLine($"dt = 1/{240 * n}: residual dE - W_nc = {r.Residual:F2} J of throughput {r.Throughput:F0} J ({r.Residual / r.Throughput:P4})");
        double ratio1 = res[0].r.Residual / res[1].r.Residual, ratio2 = res[1].r.Residual / res[2].r.Residual;
        output.WriteLine($"residual ratio per halving: {ratio1:F2}, {ratio2:F2} (proportional to dt -> about 2)");
        Assert.True(Math.Abs(res[0].r.Residual) / res[0].r.Throughput <= 0.005, "residual <= 0.5 % of throughput at 1/1920 s");
        Assert.InRange(ratio2, 1.5, 2.5);
    }

    // ------------------------------------------------------------ T-NUM-8 --

    [Fact]
    public void TNum8_StabilitySweep()
    {
        double[] speeds = [0, 0.05, 0.1, 0.5, 1, 2, 5, 10, 20, 40, 57, 67];
        string[] events = ["coast", "throttle_1st", "brake_lock_release", "steer_5deg"];
        int failures = 0, runs = 0;
        var lines = new List<string>();
        foreach (int n in new[] { 4, 8, 16 })
            foreach (string ev in events)
            {
                var row = new List<string>();
                foreach (double sp in speeds)
                {
                    var v = TestCar.Make(substeps: n);
                    v.AutoClutch = true;
                    v.Reset(0, 0, 0, sp, ev == "throttle_1st" ? 1 : 0);
                    long guardBefore = 0;
                    bool bad = false;
                    int maxAlt = 0, alt = 0; double prevD = 0;
                    for (int k = 0; k < 3 * 240; k++)
                    {
                        double t = k / 240.0;
                        var u = ev switch
                        {
                            "throttle_1st" => new DriverInputs { Throttle = 1 },
                            "brake_lock_release" => new DriverInputs { Brake = t < 1.5 ? 1 : 0 },
                            "steer_5deg" => new DriverInputs { SteerCmd = t > 0.2 ? 5 * Units.DegToRad / v.Spec.RoadWheelLockRad : 0, Throttle = 0.2 },
                            _ => default,
                        };
                        if (ev == "coast" || ev == "steer_5deg") guardBefore = v.State.PivotGuardCount;
                        for (int s = 0; s < n; s++)
                        {
                            double om = v.State.WheelSpin[0];
                            v.StepSubstep(u, default, s == 0);
                            double dOm = v.State.WheelSpin[0] - om;
                            alt = Math.Sign(dOm) != 0 && Math.Sign(dOm) == -Math.Sign(prevD) ? alt + 1 : 0;
                            maxAlt = Math.Max(maxAlt, alt);
                            prevD = dOm;
                        }
                        var st = v.State;
                        if (!double.IsFinite(st.PositionE.X + st.VelocityE.Length + st.AngularVelocityB.Length + st.WheelSpin.Sum() + st.EngineSpeed + st.SlipKappa.Sum() + st.SlipQ.Sum())
                            || st.VelocityE.Length > 120 || st.AngularVelocityB.Length > 20) { bad = true; break; }
                    }
                    bool guardOk = ev is "brake_lock_release" or "throttle_1st" || v.State.PivotGuardCount == 0;
                    bool chatter = maxAlt > 20;
                    runs++;
                    if (bad || !guardOk || chatter) failures++;
                    row.Add(bad ? "NaN/unbounded" : !guardOk ? $"guard{v.State.PivotGuardCount}" : chatter ? $"alt{maxAlt}" : $"ok(g{v.State.PivotGuardCount},a{maxAlt})");
                }
                lines.Add($"dt 1/{240 * n} {ev,-19}: {string.Join(" ", row)}");
            }
        output.WriteLine($"speeds: {string.Join(", ", speeds)} m/s. Cell: ok(g = pivot-guard count, a = longest run of alternating FL wheel-speed increments)");
        foreach (var l in lines) output.WriteLine(l);
        output.WriteLine($"{runs} runs, {failures} failures. Spectral (>200 Hz energy) criterion of §9.3 not implemented; alternating-increment run > 20 used as the chatter check instead.");
        Assert.Equal(0, failures);
    }

    // ------------------------------------------------------------ T-NUM-9 --

    [Fact]
    public void TNum9_ParkedFlat()
    {
        var v = TestCar.Make();
        v.Reset(0, 0, 0);
        double maxV = 0, maxOm = 0;
        for (int k = 0; k < 60 * 240; k++)
        {
            v.Tick(default);
            if (k > 2 * 240) { maxV = Math.Max(maxV, v.State.VelocityE.Length); maxOm = Math.Max(maxOm, v.State.WheelSpin.Max(Math.Abs)); }
        }
        double drift = Math.Sqrt(v.State.PositionE.X * v.State.PositionE.X + v.State.PositionE.Y * v.State.PositionE.Y);
        output.WriteLine($"parked 60 s: horizontal drift {drift * 1000:F4} mm, max |v| after 2 s {maxV:E2} m/s, max |Omega| {maxOm:E2} rad/s");
        Assert.True(drift < 1e-3 && maxOm < 1e-3);
    }

    private static TestLoads Slope(Vehicle v, double grade)
    {
        // Flat-ground stage 1: a grade is emulated by rotating gravity (test-only external force, flagged).
        double th = Math.Atan(grade), mg = v.Spec.MassKg * G;
        return new TestLoads { ForceE = new Vec3(-mg * Math.Sin(th), 0, mg * (1 - Math.Cos(th))) };
    }

    [Fact]
    public void TNum9_SlopeWithBrakesAndRelease()
    {
        var v = TestCar.Make();
        v.Reset(0, 0, 0);
        var slope = Slope(v, 0.10);
        for (int k = 0; k < 5 * 240; k++) v.Tick(new DriverInputs { Brake = 1 }, slope);
        double x0 = v.State.PositionE.X;
        for (int k = 0; k < 60 * 240; k++) v.Tick(new DriverInputs { Brake = 1 }, slope);
        double creep = Math.Abs(v.State.PositionE.X - x0);
        // Release: compare with m g (sin(th) - f_r (R_0/R_e) cos(th)) / (m + sum I_w / R_e^2). Rolling resistance became non-zero
        // with ADR-032; its moment f_r F_N R_0 (tanh saturated above 0.1 m/s) acts at the contact as f_r F_N R_0/R_e.
        var vx = new List<double>();
        for (int k = 0; k < 2 * 240; k++) { v.Tick(default, slope); vx.Add(v.State.VelocityE.X); }
        double aSim = (vx[^1] - vx[240]) / ((vx.Count - 1 - 240) / 240.0);
        double th = Math.Atan(0.10), m = v.Spec.MassKg, re = v.Spec.Tyre.RollingRadiusM;
        double fr = v.Spec.Tyre.RollingResistanceCoeff * v.Spec.Tyre.UnloadedRadiusM / re;
        double aOracle = -m * G * (Math.Sin(th) - fr * Math.Cos(th)) / (m + 4 * v.Spec.Tyre.WheelSpinInertiaKgM2 / (re * re));
        output.WriteLine($"10 % grade, brakes on: creep {creep * 1000:F4} mm in 60 s (limit 1 mm/min); test-load flag {v.Diag.TestLoadsActive}");
        output.WriteLine($"released: a = {aSim:F4} m/s^2, oracle (with wheel inertia) {aOracle:F4} m/s^2 ({(aSim - aOracle) / aOracle:P2}); g sin(th) alone {-G * Math.Sin(th):F4}");
        Assert.True(creep < 1e-3);
        Assert.True(Math.Abs(aSim - aOracle) / Math.Abs(aOracle) < 0.02);
    }

    [Fact]
    public void TNum9_StopWithoutRollingBack()
    {
        // Observables: the ground point midway between the axles (not the CG, which moves with pitch) and the
        // wheel rotation angles. Spring-back on the tyre's longitudinal compliance is reported separately from rolling.
        var v = TestCar.Make();
        v.Reset(0, 0, 0, 15, 0);
        double a = v.Spec.CgToFrontAxleM, b = v.Spec.CgToRearAxleM, h = v.Spec.CgHeightM;
        double Ground() => (v.State.PositionE + v.State.OrientationEB.ToMatrix() * new Vec3((a - b) / 2, 0, -h)).X;
        double gStop = double.NaN, minAfter = double.PositiveInfinity, maxSpeedLast = 0;
        double[]? angStop = null; double minAngDelta = 0;
        int ticks = 8 * 240;
        for (int k = 0; k < ticks; k++)
        {
            v.Tick(new DriverInputs { Brake = 0.5 });
            if (double.IsNaN(gStop) && v.State.VelocityE.X <= 0) { gStop = Ground(); angStop = (double[])v.State.WheelAngle.Clone(); }
            if (angStop is not null)
            {
                minAfter = Math.Min(minAfter, Ground());
                for (int i = 0; i < 4; i++) minAngDelta = Math.Min(minAngDelta, v.State.WheelAngle[i] - angStop[i]);
            }
            if (k >= ticks - 240) maxSpeedLast = Math.Max(maxSpeedLast, v.State.VelocityE.Length);
        }
        double rockBack = gStop - minAfter, rollBack = -minAngDelta * v.Spec.Tyre.RollingRadiusM, settled = gStop - Ground();
        output.WriteLine($"brake 50 % from 15 m/s, held: ground point moved back up to {rockBack * 1000:F2} mm after the stop and rests {settled * 1000:F2} mm behind the stop point (tyre longitudinal compliance spring-back; the CG moves more because of pitch)");
        output.WriteLine($"wheel rotation backwards after the stop: {rollBack * 1000:F3} mm at the rolling radius; max speed in the last second {maxSpeedLast:E2} m/s");
        Assert.True(rollBack < 1e-3, "wheels do not roll back (< 1 mm)");
        Assert.True(maxSpeedLast < 1e-3, "car at rest within 1 s");
        Assert.True(rockBack < 0.02, "compliance spring-back < 2 cm");
    }

    [Fact]
    public void TNum9_LaunchNoChatter()
    {
        var v = TestCar.Make();
        v.AutoClutch = true;
        v.Reset(0, 0, 0, 0, 1);
        int alt = 0, maxAlt = 0; double prev = 0;
        for (int k = 0; k < 2 * 240 * v.SubstepsPerTick; k++)
        {
            double om = v.State.WheelSpin[2];
            v.StepSubstep(new DriverInputs { Throttle = 1 }, default, k % v.SubstepsPerTick == 0);
            double d = v.State.WheelSpin[2] - om;
            alt = Math.Sign(d) != 0 && Math.Sign(d) == -Math.Sign(prev) ? alt + 1 : 0;
            maxAlt = Math.Max(maxAlt, alt);
            prev = d;
        }
        output.WriteLine($"launch in 1st (auto clutch), 2 s: longest run of alternating RL wheel-speed increments {maxAlt} (chatter would be long runs at the step frequency); speed {v.State.VelocityE.X:F2} m/s");
        Assert.True(maxAlt < 10);
    }

    [Fact]
    public void TNum9_SlowFullLock()
    {
        // About 1 m/s held with a proportional throttle in 1st (auto clutch), full left lock.
        var v = TestCar.Make();
        v.AutoClutch = true;
        v.Reset(0, 0, 0, 1.0, 1);
        var r = new List<double>(); var spd = new List<double>();
        for (int k = 0; k < 8 * 240; k++)
        {
            double s = v.State.VelocityE.Length;
            v.Tick(new DriverInputs { SteerCmd = 1, Throttle = Math.Clamp(5 * (1 - s), 0, 1) });
            if (k > 4 * 240) { r.Add(v.State.AngularVelocityB.Z); spd.Add(v.State.VelocityE.Length); }
        }
        double delta = v.Spec.RoadWheelLockRad, L = v.Spec.WheelbaseM, b = v.Spec.CgToRearAxleM;
        double rRear = L / Math.Tan(delta);                     // kinematic radius of the rear-axle centre
        double rKin = spd.Average() / Math.Sqrt(rRear * rRear + b * b); // CG speed over CG radius
        double err = (r.Average() - rKin) / rKin;
        output.WriteLine($"{spd.Average():F3} m/s, full left lock (delta = {delta * Units.RadToDeg:F1} deg, PARALLEL steer in stage 1): yaw rate {r.Average():F4} rad/s vs kinematic bicycle {rKin:F4} rad/s ({err:P2}); turning radius at CG {spd.Average() / r.Average():F2} m vs {Math.Sqrt(rRear * rRear + b * b):F2} m");
        output.WriteLine("Stage 1 steers both front wheels by the same angle (no Ackermann); at full lock the inner and outer fronts fight, which widens the circle.");
        Assert.True(Math.Abs(err) < 0.05, "yaw rate within 5 % of the kinematic bicycle");
    }

    // ------------------------------------------------------------ T-PERF-1 --

    [Fact]
    public void TPerf1_CostPerSubstep()
    {
        var v = TestCar.Make();
        v.AutoClutch = true;
        v.Reset(0, 0, 0, 20, 3);
        var u = new DriverInputs { Throttle = 0.6, SteerCmd = 0.15 };
        for (int k = 0; k < 2000; k++) v.Tick(u); // warm-up (JIT)
        int ticks = 50_000;
        var sw = Stopwatch.StartNew();
        for (int k = 0; k < ticks; k++) v.Tick(new DriverInputs { Throttle = 0.6, SteerCmd = 0.15 * Math.Sin(k / 240.0), Brake = 0 });
        sw.Stop();
        double us = sw.Elapsed.TotalMilliseconds * 1000 / (ticks * v.SubstepsPerTick);
        output.WriteLine($"{ticks * v.SubstepsPerTick} substeps: {us:F2} us per substep ({us / v.Dt / 1e4:F2} % of one core in real time at 1/{1 / v.Dt:F0} s; budget 250 us). Build: {(IsDebug() ? "Debug" : "Release")}, .NET {Environment.Version}, {Environment.ProcessorCount} logical CPUs");
        Assert.True(us <= 250);
    }

    private static bool IsDebug()
    {
#if DEBUG
        return true;
#else
        return false;
#endif
    }
}
