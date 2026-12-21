using System;
using System.Collections.Generic;
using System.Linq;
using Mx5.Sim.Model;
using Mx5.Sim.Tyres;
using Xunit;
using Xunit.Abstractions;

namespace Mx5.Sim.Tests;

/// <summary>Steering-axis torque for force feedback (PHYSICS_MODEL §4.5, steering.md §3, §8 T-STR-4/5/7/8).</summary>
public class SteeringTorqueTests(ITestOutputHelper output)
{
    private static double Fn0 => TestCar.Spec.Tyre.NominalLoadN;

    /// <summary>T-STR-7 at tyre level: |M_z| peaks at a smaller slip angle than F_y and is already falling at the F_y peak.</summary>
    [Fact]
    public void TStr7_AligningMomentPeaksBeforeLateralForce()
    {
        var t = new Mx5T1(TestCar.Spec.Tyre);
        const double vcx = 25;
        double fyPeak = 0, aFy = 0, mzPeak = 0, aMz = 0;
        var rows = new List<string>();
        for (double deg = 0; deg <= 15.0001; deg += 0.05)
        {
            double a = deg * Math.PI / 180, q = Math.Tan(a);
            var f = t.Evaluate(Fn0, 0, q, 0, vcx, -q * vcx, 0, vcx / TestCar.Spec.Tyre.RollingRadiusM, 290);
            if (f.Fy > fyPeak) { fyPeak = f.Fy; aFy = deg; }
            if (-f.Mz > mzPeak) { mzPeak = -f.Mz; aMz = deg; }
            if (Math.Abs(deg % 1.0) < 1e-6 || Math.Abs(deg % 1.0 - 1) < 1e-6)
                rows.Add($"  alpha {deg,5:F1} deg  F_y {f.Fy,8:F0} N  M_z {f.Mz,7:F1} N m  trail {(f.Fy > 1 ? -f.Mz / f.Fy * 1000 : double.NaN),6:F1} mm");
        }
        double mzAtFyPeak = -t.Evaluate(Fn0, 0, Math.Tan(aFy * Math.PI / 180), 0, vcx, -Math.Tan(aFy * Math.PI / 180) * vcx, 0, vcx / 0.3, 290).Mz;
        output.WriteLine($"F_N = {Fn0:F0} N, v = {vcx} m/s (tyre MX5-T1, brush trail; NOT Michelin data, G-01)");
        rows.ForEach(output.WriteLine);
        output.WriteLine($"|M_z| peak {mzPeak:F1} N m at {aMz:F2} deg; F_y peak {fyPeak:F0} N at {aFy:F2} deg; |M_z| at the F_y peak = {mzAtFyPeak:F1} N m ({100 * mzAtFyPeak / mzPeak:F0} % of its peak)");
        Assert.True(aMz < aFy, "aligning moment must peak before the lateral force");
        Assert.True(mzAtFyPeak < 0.95 * mzPeak, "aligning moment must already be falling at the lateral-force peak");
    }

    /// <summary>T-STR-4: steady turn at speed, the rim torque pulls back toward centre, mirror-symmetric.</summary>
    [Fact]
    public void TStr4_RimTorqueRestoresInBothDirections()
    {
        double Run(double steer)
        {
            var v = TestCar.Make();
            v.Reset(0, 0, 0, 20, 4);
            for (int k = 0; k < 480; k++) v.Tick(new DriverInputs { SteerCmd = steer, Throttle = 0.25 });
            output.WriteLine($"steer_cmd {steer:+0.00;-0.00} (+ = left) at 20 m/s: FL M_z {v.Diag.Mz[0]:F1} N m, FR M_z {v.Diag.Mz[1]:F1} N m, M_k FL {v.Diag.KingpinMoment[0]:F1}, FR {v.Diag.KingpinMoment[1]:F1} N m, T_sw (tick mean) {v.SteeringWheelTorqueTickMeanNm:F3} N m");
            return v.SteeringWheelTorqueTickMeanNm;
        }
        double left = Run(0.05), right = Run(-0.05);
        Assert.True(left < 0, "left turn: rim pulled clockwise (back to centre)");
        Assert.True(right > 0, "right turn: rim pulled counter-clockwise (back to centre)");
        Assert.Equal(1.0, -left / right, 2);
    }

    /// <summary>Straight line on flat ground, no steering: no torque (the wheel must not shake on a straight).</summary>
    [Fact]
    public void StraightLineGivesNoTorque()
    {
        var v = TestCar.Make();
        v.Reset(0, 0, 0, 25, 4);
        double maxAbs = 0;
        for (int k = 0; k < 480; k++)
        {
            v.Tick(new DriverInputs { Throttle = 0.3 });
            maxAbs = Math.Max(maxAbs, Math.Abs(v.SteeringWheelTorqueTickMeanNm));
        }
        output.WriteLine($"straight at 25 m/s, 2 s: max |T_sw| = {maxAbs:E2} N m");
        Assert.True(maxAbs < 1e-6);
    }

    /// <summary>T-STR-5 and the trail term, with this test's own geometry (independent of the car's ESTIMATED trail/scrub, ADR-032).</summary>
    [Fact]
    public void TStr5_DecompositionSignsWithOwnGeometry()
    {
        const double tm = 0.02, rs = 0.01, ratio = 15.5;
        // Left turn: F_y > 0 on both fronts, M_z < 0.
        double l = SteeringTorque.KingpinMoment(-30, 0, 3000, tm, rs, +1), r = SteeringTorque.KingpinMoment(-25, 0, 2500, tm, rs, -1);
        double t = SteeringTorque.RimTorque(l, r, ratio);
        output.WriteLine($"left turn, t_m = {tm} m: M_k FL {l:F1}, FR {r:F1} N m -> T_sw {t:F3} N m (caster trail adds {-tm * 5500 / ratio:F3} N m)");
        Assert.True(t < 0);
        Assert.Equal((-55 - tm * 5500) / ratio, t, 12);
        // Equal braking: scrub moments cancel. Left wheel only: pulled left (positive).
        double sym = SteeringTorque.RimTorque(SteeringTorque.KingpinMoment(0, -2000, 0, tm, rs, +1), SteeringTorque.KingpinMoment(0, -2000, 0, tm, rs, -1), ratio);
        double split = SteeringTorque.RimTorque(SteeringTorque.KingpinMoment(0, -2000, 0, tm, rs, +1), 0, ratio);
        output.WriteLine($"braking 2000 N each front, r_s = {rs} m: T_sw {sym:E2} N m; FL only: {split:F3} N m (+ = rim pulled left)");
        Assert.Equal(0, sym, 12);
        Assert.True(split > 0);
    }

    /// <summary>
    /// T-STR-7 at car level: steer ramp at about 20 m/s. The rim torque peaks and falls while the front axle's
    /// lateral force is still rising ("the wheel goes light before the fronts let go").
    /// </summary>
    [Fact]
    public void TStr7_RimTorquePeaksBeforeFrontAxleForce()
    {
        var v = TestCar.Make();
        v.Reset(0, 0, 0, 20, 3);
        var log = new List<(double t, double steer, double ay, double fyF, double tsw, double alphaF)>();
        double tEnd = 8.0;
        for (int k = 0; k < tEnd * 240; k++)
        {
            double time = k / 240.0;
            double steer = 0.30 * time / tEnd;  // 0 -> 0.30 command (about 9.4 deg road wheel)
            double speed = v.State.VelocityE.Length;
            double thr = Math.Clamp(0.3 + (20 - speed) * 0.5, 0, 1);
            v.Tick(new DriverInputs { SteerCmd = steer, Throttle = thr });
            var aB = v.State.OrientationEB.ToMatrix().Transposed() * v.Diag.AccelerationE;
            log.Add((time, steer, aB.Y, v.Diag.Fy[0] + v.Diag.Fy[1], v.SteeringWheelTorqueTickMeanNm, 0.5 * (v.Diag.SlipAngle[0] + v.Diag.SlipAngle[1])));
        }
        var tPk = log.OrderBy(r => r.tsw).First();      // most negative = strongest restoring torque
        var fPk = log.OrderByDescending(r => r.fyF).First();
        foreach (var r in log.Where((_, i) => i % 120 == 0))
            output.WriteLine($"  t {r.t,4:F1} s  steer {r.steer,5:F3}  a_y {r.ay,6:F2} m/s^2  front F_y {r.fyF,7:F0} N  alpha_F {r.alphaF * 180 / Math.PI,5:F2} deg  T_sw {r.tsw,7:F3} N m");
        output.WriteLine($"peak restoring T_sw {tPk.tsw:F3} N m at t {tPk.t:F2} s (a_y {tPk.ay:F2}, front F_y {tPk.fyF:F0} N); front F_y peak {fPk.fyF:F0} N at t {fPk.t:F2} s (a_y {fPk.ay:F2}); T_sw there {fPk.tsw:F3} N m");
        Assert.True(tPk.t < fPk.t, "rim torque must peak before the front axle force does");
        output.WriteLine($"rim torque drop at the front-force peak: {100 * (1 - fPk.tsw / tPk.tsw):F1} %");
        // ADR-036.4: the 3 % drop bound has no source (Physics_Test_Decisions §2.3), so it is REPORT ONLY until a measured
        // rim-torque drop for this car exists. Not tuned: the caster trail stays as ESTIMATED.
        bool drop3 = Math.Abs(fPk.tsw) < 0.97 * Math.Abs(tPk.tsw);
        output.WriteLine($"REPORT ONLY (ADR-036.4): rim torque already >= 3 % below its peak at the front-force peak: {(drop3 ? "yes" : "no")}");
    }

    /// <summary>T-STR-8: parking speeds, no NaN, torque bounded.</summary>
    [Fact]
    public void TStr8_LowSpeedFiniteAndBounded()
    {
        var v = TestCar.Make();
        v.Reset(0, 0, 0, 0, 1);
        double maxAbs = 0;
        for (int k = 0; k < 6 * 240; k++)
        {
            double time = k / 240.0;
            v.Tick(new DriverInputs { SteerCmd = Math.Sin(time * 2), Throttle = time < 3 ? 0.2 : 0, Brake = time >= 3 ? 0.5 : 0 });
            Assert.True(double.IsFinite(v.SteeringWheelTorqueTickMeanNm));
            maxAbs = Math.Max(maxAbs, Math.Abs(v.SteeringWheelTorqueTickMeanNm));
        }
        output.WriteLine($"0-~3 m/s with full-lock sweeps for 6 s: max |T_sw| = {maxAbs:F3} N m, final speed {v.State.VelocityE.Length:F2} m/s");
        Assert.True(maxAbs < 30);
    }
}
