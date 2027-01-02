using System;
using System.Collections.Generic;
using System.Linq;
using Mx5.Sim.Model;
using Mx5.Sim.Powertrain;
using Mx5.Sim.Tyres;
using Xunit;
using Xunit.Abstractions;

namespace Mx5.Sim.Tests;

/// <summary>Tyre MX5-T1, engine, gearbox, brakes: unit tests, T-SIGN-1/2, T-NUM-11, T-NUM-12.</summary>
public class TyreDrivetrainTests(ITestOutputHelper output)
{
    private static Mx5T1 Tyre => new(TestCar.Spec.Tyre);
    private static double Fn0 => TestCar.Spec.Tyre.NominalLoadN;

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public void PureSlipPeakSitsAtTarget(bool lateral)
    {
        var t = Tyre;
        double sm = lateral ? Math.Tan(TestCar.Spec.Tyre.SlipAngleAtPeakRad) : TestCar.Spec.Tyre.SlipRatioAtPeak;
        double best = 0, bestS = 0;
        for (double s = 0; s <= 0.5; s += 1e-5)
        {
            double f = t.PureForce(Fn0, s, lateral);
            if (f > best) { best = f; bestS = s; }
        }
        double fInf = t.PureForce(Fn0, 1e4, lateral);
        // Peak = mu0 F_N0 (was written as F_N0 while mu0 was the 1.0 placeholder; ADR-037 P-5, TEST_RESULTS 2026-12-24).
        double d = (lateral ? TestCar.Spec.Tyre.MuY0 : TestCar.Spec.Tyre.MuX0) * Fn0;
        output.WriteLine($"{(lateral ? "lateral" : "longitudinal")} at F_N0 = {Fn0} N: peak {best:F2} N (target mu F_N = {d:F2}) at s = {bestS:F5} (target {sm:F5}); F(large slip)/D = {fInf / d:F4} (target r = 0.8)");
        Assert.Equal(sm, bestS, 3);
        Assert.Equal(d, best, 0);
        Assert.Equal(0.8, fInf / d, 2);
    }

    [Fact]
    public void AnalyticSlopeMatchesFiniteDifference()
    {
        var t = Tyre;
        double worst = 0;
        foreach (double k in new[] { -0.3, -0.08, -0.01, 0.005, 0.05, 0.12, 0.4 })
            foreach (double q in new[] { -0.2, 0.0, 0.03, 0.15 })
            {
                double h = 1e-7;
                var f = t.Evaluate(3000, k, q, 0, 30, 0, 0, 100, 290);
                double fdK = (t.Evaluate(3000, k + h, q, 0, 30, 0, 0, 100, 290).Fx - t.Evaluate(3000, k - h, q, 0, 30, 0, 0, 100, 290).Fx) / (2 * h);
                double fdQ = (t.Evaluate(3000, k, q + h, 0, 30, 0, 0, 100, 290).Fx - t.Evaluate(3000, k, q - h, 0, 30, 0, 0, 100, 290).Fx) / (2 * h);
                if (f.ScaledBack) continue;
                worst = Math.Max(worst, Math.Abs(f.DFxDKappa - fdK) / (Math.Abs(fdK) + 100));
                worst = Math.Max(worst, Math.Abs(f.DFxDQ - fdQ) / (Math.Abs(fdQ) + 100));
            }
        output.WriteLine($"worst relative mismatch of analytic dFx/dkappa', dFx/dq' vs central differences: {worst:E2}");
        Assert.True(worst < 1e-5);
    }

    [Fact]
    public void ForceNeverExceedsFrictionLimit()
    {
        var t = Tyre;
        double worst = 0;
        foreach (double fn in new[] { 500.0, 2752, 5000, 8000 })
            for (double k = -1; k <= 1; k += 0.02)
                for (double q = -1; q <= 1; q += 0.02)
                {
                    var f = t.Evaluate(fn, k, q, 0, 20, 0, 0, 60, 290);
                    var (mx, my) = t.PeakMuAt(fn);
                    double lim = Math.Max(mx, my) * Math.Min(fn, TestCar.Spec.Tyre.LoadClampN);
                    worst = Math.Max(worst, Math.Sqrt(f.Fx * f.Fx + f.Fy * f.Fy) / lim);
                }
        output.WriteLine($"T-TY-07: max |F| / (max(mu_x, mu_y) F_N) over the grid = {worst:F6}");
        Assert.True(worst <= 1 + 1e-12);
    }

    [Fact]
    public void TSign2_SlipAngleAndLateralForceSameSign()
    {
        var t = Tyre;
        // Contact velocity to the right of the heading: v_cy < 0 -> tan(alpha) = -v_cy/|v_cx| > 0.
        double vcx = 20, vcy = -1;
        double q = -vcy / Math.Abs(vcx);
        var f = t.Evaluate(Fn0, 0, q, 0, vcx, vcy, 0, vcx / 0.3, 290);
        output.WriteLine($"v_cy = {vcy} m/s (to the right): alpha = {Math.Atan(q):F4} rad, F_y = {f.Fy:F1} N, M_z = {f.Mz:F2} N m");
        Assert.True(q > 0 && f.Fy > 0 && f.Mz < 0);

        // Car level: steer left at speed gives positive yaw rate and lateral acceleration.
        var v = TestCar.Make();
        v.Reset(0, 0, 0, 20, 4);
        for (int k = 0; k < 240; k++) v.Tick(new DriverInputs { SteerCmd = 0.1, Throttle = 0.3 });
        var aB = v.State.OrientationEB.ToMatrix().Transposed() * v.Diag.AccelerationE;
        output.WriteLine($"steer_cmd +0.1 (left) at 20 m/s: yaw rate r = {v.State.AngularVelocityB.Z:F4} rad/s, a_y = {aB.Y:F3} m/s^2, FL alpha = {v.Diag.SlipAngle[0]:F4} rad, FL F_y = {v.Diag.Fy[0]:F1} N");
        Assert.True(v.State.AngularVelocityB.Z > 0 && aB.Y > 0);
    }

    [Fact]
    public void TSign1_SlipRatioSigns()
    {
        var v = TestCar.Make();
        v.AutoClutch = true;
        v.Reset(0, 0, 0, 0, 1);
        for (int k = 0; k < 2 * 240; k++) v.Tick(new DriverInputs { Throttle = 1 });
        double kDrive = v.Diag.SlipRatio[2];
        var v2 = TestCar.Make();
        v2.Reset(0, 0, 0, 30, 0);
        for (int k = 0; k < 24; k++) v2.Tick(new DriverInputs { Brake = 0.4 });
        double kBrake = v2.Diag.SlipRatio[0];
        for (int k = 0; k < 120; k++) v2.Tick(new DriverInputs { Brake = 1 });
        double kLock = v2.Diag.SlipRatio[0];
        output.WriteLine($"drive (RL, launch): kappa = {kDrive:F4} (> 0); braking (FL, 40 % pedal): kappa = {kBrake:F4} (< 0); full pedal, FL locked: kappa = {kLock:F6} (= -1), Omega = {v2.State.WheelSpin[0]}");
        Assert.True(kDrive > 0);
        Assert.True(kBrake < 0);
        Assert.Equal(-1.0, kLock, 9);
    }

    [Fact]
    public void EngineCurveAndPower()
    {
        var e = new EngineModel(TestCar.Spec.Engine);
        double t4000 = e.Wot(4000 * Units.RpmToRadS).T, t7000 = e.Wot(7000 * Units.RpmToRadS).T;
        double p7000 = t7000 * 7000 * Units.RpmToRadS / Units.HpToW;
        double tct = e.ClosedThrottle(7500 * Units.RpmToRadS).T;
        output.WriteLine($"T_WOT(4000 rpm) = {t4000} N m; T_WOT(7000 rpm) = {t7000} N m -> {p7000:F2} hp (published 181 hp); T_ct(7500 rpm) = {tct:F2} N m (engine.md: -38.6)");
        Assert.Equal(204.73, t4000, 6);
        Assert.True(Math.Abs(p7000 - 181) / 181 < 0.005);
        Assert.Equal(-38.6, tct, 1);
    }

    [Fact]
    public void RevLimiterHoldsInNeutral()
    {
        var v = TestCar.Make();
        v.Reset(0, 0, 0);
        double maxRpm = 0; int cuts = 0; bool prev = false;
        for (int k = 0; k < 3 * 240; k++)
        {
            v.Tick(new DriverInputs { Throttle = 1 });
            maxRpm = Math.Max(maxRpm, v.State.EngineSpeed * Units.RadSToRpm);
            if (v.State.LimiterCut && !prev) cuts++;
            prev = v.State.LimiterCut;
        }
        output.WriteLine($"free rev, full throttle, neutral, 3 s: max {maxRpm:F0} rpm (limit 7500), limiter cut events {cuts}");
        Assert.InRange(maxRpm, 7500, 7600);
        Assert.True(cuts > 1);
    }

    [Fact]
    public void UpshiftOpensPathForShiftTimeThenEngages()
    {
        var v = TestCar.Make();
        v.Reset(0, 0, 0, 20, 2);
        v.Tick(new DriverInputs { Throttle = 1 });
        double before = v.State.EngineSpeed;
        v.Tick(new DriverInputs { Throttle = 1, GearUp = true });
        int ticksOpen = 0;
        while (v.State.ShiftTimer > 0) { v.Tick(new DriverInputs { Throttle = 1 }); ticksOpen++; }
        double n3 = v.Spec.Drivetrain.OverallRatio(3);
        double om = 0.5 * (v.State.WheelSpin[2] + v.State.WheelSpin[3]);
        output.WriteLine($"2->3 at {before * Units.RadSToRpm:F0} rpm: gear {v.State.Gear}, path open for about {ticksOpen + 1} ticks ({(ticksOpen + 1) / 240.0:F3} s, spec 0.060 s); after engagement w_e = {v.State.EngineSpeed * Units.RadSToRpm:F0} rpm, N3*Omega_m = {n3 * om * Units.RadSToRpm:F0} rpm, clutch stuck {v.State.ClutchStuck}");
        Assert.Equal(3, v.State.Gear);
        Assert.InRange((ticksOpen + 1) / 240.0, 0.055, 0.067);
        // The clutch must lock within 0.05 s (ASSUMED bound) of the path closing. With the chained Cup mu_x 1.359 (ADR-037 P-5) the
        // grippier tyre holds wheel speed and the engagement slips 7 ticks (0.029 s) before locking; at mu_x <= 1.2 it locked at
        // once. Expectation changed 2026-12-24 (TEST_RESULTS, ADR-037).
        int lockTicks = 0;
        while (!v.State.ClutchStuck && lockTicks < 12) { v.Tick(new DriverInputs { Throttle = 1 }); lockTicks++; }
        output.WriteLine($"clutch locked {lockTicks} ticks ({lockTicks / 240.0:F3} s) after the path closed");
        Assert.True(v.State.ClutchStuck);
        om = 0.5 * (v.State.WheelSpin[2] + v.State.WheelSpin[3]);
        Assert.Equal(n3 * om, v.State.EngineSpeed, 6);
    }

    [Fact]
    public void TNum12_StickSlipBrakeStop()
    {
        var v = TestCar.Make();
        v.Reset(0, 0, 0);
        v.GroundHeightM = -1000; // wheels in the air: brake against wheel inertia only
        v.State.WheelSpin[0] = 10;
        v.State.BrakeDir[0] = 1;
        double brake = 0.1, tb = brake * v.Spec.BrakeTorqueMaxNm[0], iw = v.Spec.Tyre.WheelSpinInertiaKgM2;
        double tStop = iw * 10 / tb;
        double tSeen = -1; int signFlips = 0; double prev = 10; bool nonzeroAfter = false;
        for (int k = 0; k < 2 * 240 * v.SubstepsPerTick; k++)
        {
            v.StepSubstep(new DriverInputs { Brake = brake }, default, k % v.SubstepsPerTick == 0);
            double w = v.State.WheelSpin[0];
            if (tSeen < 0 && w == 0) tSeen = v.SimTimeS;
            else if (tSeen >= 0 && w != 0) nonzeroAfter = true;
            if (Math.Sign(w) != Math.Sign(prev) && w != 0) signFlips++;
            prev = w;
        }
        output.WriteLine($"Omega0 = 10 rad/s, T_b = {tb} N m, I_w = {iw}: expected stop at {tStop:F6} s, simulated {tSeen:F6} s (|diff| {Math.Abs(tSeen - tStop):E2} s, dt {v.Dt:E3} s); afterwards nonzero: {nonzeroAfter}, sign flips {signFlips}, stuck {v.State.BrakeStuck[0]}");
        Assert.True(Math.Abs(tSeen - tStop) <= v.Dt + 1e-12);
        Assert.False(nonzeroAfter);
        Assert.Equal(0, signFlips);
        Assert.True(v.State.BrakeStuck[0]);
    }

    /// <summary>
    /// Brake step on the wheels at 20 m/s in neutral; kappa' of the front-left wheel recorded every substep. The mode is fitted with AR(2)
    /// over <paramref name="fitWindowS"/> after the step (ADR-036.1: with the carcass damping the mode is heavily damped,
    /// zeta ~0.75, so zero-crossing / peak counting no longer works; the window is 4 envelope time constants of the oracle).
    /// <paramref name="held"/>: the body runs on at its speed and height, as on a drum rig. The oracle is for that case; a free car also
    /// slows, pitches and loads its front wheels while the slip builds up (ADR-323).
    /// </summary>
    private static (double Wd, double Zeta, double Fn, double Speed, double Final, double Dt) StepResponse(int substeps, double brake, double fitWindowS, bool held = true, double? theta = null)
    {
        var v = new Vehicle(TestCar.Spec, theta is { } th ? TestCar.Settings with { WheelSolveTheta = th } : TestCar.Settings, substepsPerTick: substeps);
        v.Reset(0, 0, 0, 20, 0);
        for (int k = 0; k < 240; k++) v.Tick(default); // settle at 20 m/s, neutral
        var kap = new List<double> { v.State.SlipKappa[0] };
        double fn = v.Diag.NormalLoad[0], speed = v.State.VelocityE.X;
        var (position, orientation, velocity) = (v.State.PositionE, v.State.OrientationEB, v.State.VelocityE);
        int n = (int)(0.4 / v.Dt);
        for (int k = 0; k < n; k++)
        {
            v.StepSubstep(new DriverInputs { Brake = brake }, default, k % substeps == 0);
            kap.Add(v.State.SlipKappa[0]);
            if (held) (v.State.PositionE, v.State.OrientationEB, v.State.VelocityE, v.State.AngularVelocityB) = (position, orientation, velocity, Vec3.Zero);
        }
        double final = kap.Skip(kap.Count - kap.Count / 8).Average();
        int nFit = Math.Min(kap.Count, (int)Math.Ceiling(fitWindowS / v.Dt));
        var (wnS, zS) = Sig.Ar2(kap, 1, nFit, v.Dt);
        return (wnS * Math.Sqrt(Math.Max(0, 1 - zS * zS)), zS, fn, speed, final, v.Dt);
    }

    /// <summary>T-NUM-11: the swing of wheel speed against lagged slip, within 1 % of the hand calculation at the operating step, and second order in the step (KL-020).</summary>
    [Fact]
    public void TNum11_WheelAndLaggedSlipStepResponse()
    {
        double brake = 0.02; // 40 N m front: linear range
        var sp = TestCar.Spec.Tyre;
        var probe = StepResponse(SimInfo.SubstepsPerTick, brake, 0.05);
        double K = new Mx5T1(sp).SlipStiffnessX(probe.Fn), R = sp.RollingRadiusM, I = sp.WheelSpinInertiaKgM2, sig = sp.RelaxationLengthLongM;
        // Oracle re-derived for ADR-036.1 (carcass damping c_xd sigma dkappa'/dt, c_xd = 2 zeta_c w_n I_w / R^2): the 2-state
        // mode keeps w_n^2 = R^2 K/(I sigma) and gains zeta_c: zeta = zeta_c + V/(2 sigma w_n). Was zeta = V/(2 sigma w_n).
        double wn = Math.Sqrt(R * R * K / (I * sig)), zeta = sp.CarcassDampingRatioLong + probe.Speed / sig / (2 * wn), wd = wn * Math.Sqrt(1 - zeta * zeta);
        double window = 4.0 / (zeta * wn);
        double steady = -(brake * TestCar.Spec.BrakeTorqueMaxNm[0] + sp.RollingResistanceCoeff * probe.Fn * sp.UnloadedRadiusM) / (R * K); // brake and rolling resistance
        output.WriteLine($"V = {probe.Speed:F2} m/s, F_N = {probe.Fn:F0} N, K_x = {K:F0} N: analytic w_n = {wn:F2} rad/s, zeta = {zeta:F4}, w_d = {wd:F2} rad/s; AR(2) fit window {1000 * window:F1} ms; steady kappa' {probe.Final:E3}, by hand {steady:E3}");
        Assert.InRange(probe.Final / steady, 0.99, 1.01);
        var swing = new List<double>();
        foreach (int n in new[] { 4, 8, 16 })
        {
            var m = StepResponse(n, brake, window);
            var euler = StepResponse(n, brake, window, theta: 1);
            var free = StepResponse(n, brake, window, held: false);
            swing.Add(m.Wd);
            output.WriteLine($"dt = 1/{1 / m.Dt:F0} s: w_d = {m.Wd:F2} rad/s ({m.Wd / wd - 1:P2}), zeta = {m.Zeta:F4} ({m.Zeta / zeta - 1:P2}); with implicit Euler (until physics version 2) {euler.Wd / wd - 1:P2} and {euler.Zeta / zeta - 1:P2}; free car {free.Wd:F2} rad/s, {free.Zeta:F4}");
            Assert.True(Math.Abs(m.Wd / wd - 1) < 0.01, "damped frequency within 1 %, at the step of the player's car (1/1920 s) and of race rivals (1/960 s)");
            Assert.True(Math.Abs(m.Zeta / zeta - 1) < 0.01, "damping ratio within 1 %");
            Assert.True(Math.Abs(m.Wd / wd - 1) < 0.1 * Math.Abs(euler.Wd / wd - 1));
        }
        double order = Math.Log2((swing[0] - swing[1]) / (swing[1] - swing[2]));
        output.WriteLine($"order of the step: {order:F2}");
        Assert.InRange(order, 1.7, 2.3);
    }
}
