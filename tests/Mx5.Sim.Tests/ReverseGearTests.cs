using System;
using System.Collections.Generic;
using System.Linq;
using Mx5.Sim.Garage;
using Mx5.Sim.Model;
using Mx5.Sim.Parameters;
using Xunit;
using Xunit.Abstractions;

namespace Mx5.Sim.Tests;

/// <summary>
/// Reverse gear (gear -1): selection rule, signs of the drivetrain with a negative ratio, braking, steering and energy
/// bookkeeping. The reverse ratio itself is ASSUMED (= 1st gear), so the speeds here check consistency, not the real car.
/// </summary>
public class ReverseGearTests(ITestOutputHelper output)
{
    private const int R = DrivetrainSpec.Reverse, Hz = SimInfo.TickRateHz;
    private static GarageService? _garage;
    private static GarageService G => _garage ??= GarageService.LoadDefault();
    private static CarSpec Road => G.Apply(new Build("road_nd2_club", GarageMode.Open)).Spec;

    private static CarSpec SpecOf(string car) => car == "road" ? Road : TestCar.Spec;

    /// <summary>Speed along body x. [m/s]</summary>
    private static double Forward(Vehicle v) => (v.State.OrientationEB.ToMatrix() * Vec3.UnitX).Dot(v.State.VelocityE);

    private static bool Finite(Vehicle v)
    {
        var s = v.State;
        return double.IsFinite(s.PositionE.Length) && double.IsFinite(s.VelocityE.Length) && double.IsFinite(s.AngularVelocityB.Length)
               && double.IsFinite(s.EngineSpeed) && s.WheelSpin.All(double.IsFinite) && s.SlipKappa.All(double.IsFinite) && s.SlipQ.All(double.IsFinite);
    }

    /// <summary>Car at rest in R, reached through the gear lever (1 - N - R), auto clutch on.</summary>
    private static Vehicle AtRestInReverse(CarSpec? spec = null)
    {
        var v = TestCar.Make(spec);
        v.AutoClutch = true;
        v.Reset(0, 0, 0, 0, 1);
        v.Tick(new DriverInputs { GearDown = true });
        v.Tick(new DriverInputs { GearDown = true });
        Assert.Equal(R, v.State.Gear);
        for (int k = 0; k < Hz / 2; k++) v.Tick(new DriverInputs { Brake = 0.3 });
        return v;
    }

    private static double LimiterSpeed(CarSpec s) => s.Engine.RevLimitRadS / Math.Abs(s.Drivetrain.OverallRatio(R)) * s.TyreAt(2).RollingRadiusM;

    // --------------------------------------------------------------- steering force (pneumatic trail)

    /// <summary>
    /// Oracle: a symmetric tyre rolling backwards is the same tyre turned half a turn about the vertical axis. All contact
    /// velocities and forces change sign and M_z does not. Exact above the 0.5 m/s blend.
    /// </summary>
    [Fact]
    public void AligningMoment_RollingBackwards_IsTheForwardTyreTurnedRound()
    {
        var tyre = new Mx5.Sim.Tyres.Mx5T1(TestCar.Spec.Tyre);
        double re = TestCar.Spec.Tyre.RollingRadiusM, fn = 2900, mc = 290;
        foreach (double v in new[] { 1.0, 8.0 })
            foreach (double q in new[] { -0.08, -0.02, 0.02, 0.05 })
                foreach (double kappa in new[] { 0.0, 0.03 })
                {
                    double vy = -q * v, w = v * (1 + kappa) / re, vsx = v - w * re;
                    var f = tyre.Evaluate(fn, kappa, q, 0, v, vy, vsx, w, mc);
                    var b = tyre.Evaluate(fn, -kappa, -q, 0, -v, -vy, -vsx, -w, mc);
                    if (kappa == 0) output.WriteLine($"{v} m/s, tan alpha {q}: forward F_y {f.Fy:F1} N, M_z {f.Mz:F3} N m; backwards F_y {b.Fy:F1} N, M_z {b.Mz:F3} N m");
                    Assert.Equal(-f.Fx, b.Fx, 9); Assert.Equal(-f.Fy, b.Fy, 9); Assert.Equal(f.Mz, b.Mz, 9);
                    Assert.True(f.Mz * f.Fy < 0 && b.Mz * b.Fy > 0);
                }
    }

    [Fact]
    public void AligningMoment_HasNoStepThroughStandstill()
    {
        var tyre = new Mx5.Sim.Tyres.Mx5T1(TestCar.Spec.Tyre);
        double dv = 0.001, last = double.NaN, worst = 0, full = 0;
        for (int k = 2000; k >= -2000; k--)
        {
            double v = k * dv, mz = tyre.Evaluate(2900, 0, 0.03, 0, v, 0, 0, v / TestCar.Spec.Tyre.RollingRadiusM, 290).Mz;
            if (!double.IsNaN(last)) worst = Math.Max(worst, Math.Abs(mz - last));
            last = mz; full = Math.Max(full, Math.Abs(mz));
        }
        output.WriteLine($"+2 to -2 m/s at tan alpha 0.03: |M_z| up to {full:F2} N m, largest change per 1 mm/s {worst:F4} N m");
        Assert.True(worst < 0.01 * full);
    }

    /// <summary>The backward-rolling branch must not reach forward driving: two different blends, same bits while rolling forward.</summary>
    [Fact]
    public void ForwardDriving_DoesNotDependOnTheReverseTrail()
    {
        var spec = TestCar.Spec;
        Vehicle a = TestCar.Make(spec), b = TestCar.Make(spec with { Tyre = spec.Tyre with { ReverseTrailBlendMs = 0 } });
        // From walking pace: in the first instant of a launch the lifting nose draws the front wheels back, by a thousandth of a millimetre a second (§7.20).
        foreach (var v in new[] { a, b }) { v.AutoClutch = true; v.Reset(0, 0, 0, 0.1, 1); }
        for (int k = 0; k < 8 * Hz; k++)
        {
            var u = new DriverInputs { Throttle = k < 6 * Hz ? 0.8 : 0, Brake = k < 6 * Hz ? 0 : 0.3, SteerCmd = 0.15 * Math.Sin(0.6 * k / Hz), GearUp = k % 720 == 600 };
            a.Tick(u); b.Tick(u);
            Assert.Equal(a.State.Hash(), b.State.Hash());
        }
        Assert.True(Forward(a) > 1);
    }

    [Theory]
    [InlineData(1)]
    [InlineData(-1)]
    public void FrontTyres_InASlowTurn_TrailTheDirectionOfTravel(int dir)
    {
        var v = TestCar.Make(); v.Reset(0, 0, 0, dir * 5.0, 0);
        for (int k = 0; k < 2 * Hz; k++) v.Tick(new DriverInputs { SteerCmd = 0.3 * Math.Min(1, k / 120.0) });
        output.WriteLine($"{Forward(v):F2} m/s, steer 0.3: front F_y {v.Diag.Fy[0]:F0}/{v.Diag.Fy[1]:F0} N, M_z {v.Diag.Mz[0]:F2}/{v.Diag.Mz[1]:F2} N m, rim torque {v.Diag.SteeringWheelTorqueNm:F2} N m");
        Assert.True(dir * Forward(v) > 2);
        for (int i = 0; i < 2; i++) Assert.True(dir * v.Diag.Mz[i] * v.Diag.Fy[i] < 0);
    }

    // --------------------------------------------------------------- selection

    [Fact]
    public void Sequence_OnePressPerStep_ThroughNeutral_BothWays()
    {
        var v = TestCar.Make(); v.AutoClutch = true; v.Reset(0, 0, 0, 0, 1);
        var seen = new List<int> { v.State.Gear };
        foreach (int dir in new[] { -1, -1, -1, +1, +1 })
        {
            v.Tick(new DriverInputs { GearDown = dir < 0, GearUp = dir > 0, Brake = 0.5 });
            seen.Add(v.State.Gear);
            for (int k = 0; k < Hz / 4; k++) v.Tick(new DriverInputs { Brake = 0.5 });
        }
        output.WriteLine($"1, down x3, up x2: {string.Join(" -> ", seen)}");
        Assert.Equal([1, 0, R, R, 0, 1], seen);
    }

    [Theory]
    [InlineData(0.9, true)]
    [InlineData(-0.9, true)]
    [InlineData(1.1, false)]
    [InlineData(-1.1, false)]
    [InlineData(20.0, false)]
    [InlineData(-8.0, false)]
    public void ReverseFromNeutral_OnlyNearStandstill(double speedMs, bool accepted)
    {
        var v = TestCar.Make(); v.Reset(0, 0, 0.7, speedMs, 0); // yawed: the test must use the body-axis speed
        v.Tick(new DriverInputs { GearDown = true });
        output.WriteLine($"N at {speedMs} m/s, limit {v.Spec.Drivetrain.ReverseSelectMaxSpeedMs} m/s: gear {v.State.Gear}");
        Assert.Equal(accepted ? R : 0, v.State.Gear);
        if (!accepted) Assert.Equal(0, v.State.ShiftTimer);
    }

    [Fact]
    public void RollingInFirst_RepeatedShiftDown_StopsAtNeutral()
    {
        var v = TestCar.Make(); v.AutoClutch = true; v.Reset(0, 0, 0, 8, 1);
        double speedAtReverse = double.NaN, prev = 8;
        for (int k = 0; k < 20 * Hz && v.State.Gear != R; k++)
        {
            prev = Forward(v);
            v.Tick(new DriverInputs { GearDown = true, Brake = 0.1 }); // lever held down every tick while braking
            if (k == 0) Assert.Equal(0, v.State.Gear);
            if (v.State.Gear == R) speedAtReverse = prev;
        }
        output.WriteLine($"1st at 8 m/s, shift-down every tick: N until {speedAtReverse:F3} m/s, then R");
        Assert.InRange(speedAtReverse, 0.8, v.Spec.Drivetrain.ReverseSelectMaxSpeedMs);
    }

    // ---------------------------------------------------------------- driving

    [Theory]
    [InlineData("cup")]
    [InlineData("road")]
    public void FullThrottle_DrivesBackwardsToTheLimiter(string car)
    {
        var spec = SpecOf(car);
        var v = AtRestInReverse(spec);
        double vLim = LimiterSpeed(spec), t90 = double.NaN, minSpeed = 0;
        for (int k = 0; k < 20 * Hz; k++)
        {
            v.Tick(new DriverInputs { Throttle = 1 });
            Assert.True(Finite(v), $"non-finite state at t {k / (double)Hz:F3} s");
            double x = Forward(v);
            minSpeed = Math.Min(minSpeed, x);
            if (double.IsNaN(t90) && x < -0.9 * vLim) t90 = k / (double)Hz;
            if (k == Hz)
            {
                output.WriteLine($"{car} at 1 s: v {x:F2} m/s, T_e {v.Diag.EngineTorque:F0}, T_cl {v.Diag.ClutchTorque:F0}, T_c {v.State.CarrierTorque:F0} N m, Fx rear {v.Diag.Fx[2]:F0}/{v.Diag.Fx[3]:F0} N");
                Assert.True(v.Diag.ClutchTorque > 0 && v.State.CarrierTorque < 0);
                Assert.True(v.Diag.Fx[2] < 0 && v.Diag.Fx[3] < 0);
            }
        }
        output.WriteLine($"{car}: overall ratio {spec.Drivetrain.OverallRatio(R):F4}; limiter speed {vLim:F2} m/s ({vLim * 3.6:F0} km/h); reached {Forward(v):F2}, peak {minSpeed:F2} m/s; 90 % after {t90:F2} s; engine {v.State.EngineSpeed * Units.RadSToRpm:F0} rpm; y {v.State.PositionE.Y:F4} m");
        Assert.InRange(Forward(v), -1.02 * vLim, -0.95 * vLim);
        Assert.InRange(minSpeed, -1.03 * vLim, 0);
        Assert.InRange(t90, 0.5, 8);
        Assert.True(v.State.ClutchStuck);
        Assert.InRange(Math.Abs(v.State.PositionE.Y), 0, 0.05);
    }

    [Theory]
    [InlineData("cup", 1.0)]
    [InlineData("cup", 0.3)]
    [InlineData("road", 1.0)]
    public void Brakes_StopTheCarFromReverse_AndHoldIt(string car, double pedal)
    {
        var spec = SpecOf(car);
        (double T, double Rebound) Stop(int gear, double v0)
        {
            var v = TestCar.Make(spec); v.AutoClutch = true; v.Reset(0, 0, 0, v0, gear);
            double tStop = double.NaN, over = 0;
            for (int k = 0; k < 8 * Hz; k++)
            {
                v.Tick(new DriverInputs { Brake = pedal });
                Assert.True(Finite(v));
                double x = Forward(v);
                if (double.IsNaN(tStop) && Math.Abs(x) < 0.05) tStop = k / (double)Hz;
                over = Math.Max(over, x * -Math.Sign(v0));
            }
            output.WriteLine($"{car} pedal {pedal}: gear {gear}, {v0:F0} m/s -> stopped after {tStop:F3} s in {Math.Abs(v.State.PositionE.X):F2} m; rebound {over:F3} m/s; final {Forward(v):F5} m/s, stalled {v.State.Stalled}");
            Assert.InRange(Math.Abs(Forward(v)), 0, 0.02);
            return (tStop, over);
        }
        var fwd = Stop(1, 10);
        var rev = Stop(R, -10);
        Assert.False(double.IsNaN(rev.T));
        Assert.InRange(rev.T, 0.5 * fwd.T, 2.5 * fwd.T); // brake bias and load transfer favour forwards
        // The short rock-back as tyres and springs unload after a stop exists forwards too; reverse must not add to it.
        Assert.InRange(rev.Rebound, 0, 1.25 * fwd.Rebound);
    }

    [Fact]
    public void ClosedThrottle_EngineBrakesTheCarInReverse_AsInFirst()
    {
        double Decel(int gear, double v0)
        {
            var v = TestCar.Make(); v.Reset(0, 0, 0, v0, gear);
            for (int k = 0; k < Hz / 2; k++) v.Tick(default);
            Assert.True(v.State.ClutchStuck);
            Assert.True(v.Diag.ClutchTorque < 0);
            return (Math.Abs(v0) - Math.Abs(Forward(v))) / 0.5;
        }
        double r = Decel(R, -10), f = Decel(1, 10), n = Decel0(-10);
        output.WriteLine($"mean decel from 10 m/s over 0.5 s, closed throttle: R {r:F4}, 1st {f:F4}, N backwards {n:F4} m/s^2");
        Assert.InRange(r / f, 0.95, 1.05); // same ratio magnitude
        Assert.True(r > 3 * n);

        static double Decel0(double v0)
        {
            var v = TestCar.Make(); v.Reset(0, 0, 0, v0, 0);
            for (int k = 0; k < Hz / 2; k++) v.Tick(default);
            return (Math.Abs(v0) - Math.Abs(Forward(v))) / 0.5;
        }
    }

    [Fact]
    public void Stall_InReverse_LikeFirst_AndRestartInNeutral_AutoClutchPrevents()
    {
        foreach (int gear in new[] { 1, R })
        {
            var v = TestCar.Make(); v.Reset(0, 0, 0, gear * 5.0, gear);
            for (int k = 0; k < 3 * Hz; k++) v.Tick(new DriverInputs { Brake = 0.5 });
            bool stalled = v.State.Stalled;
            v.Tick(new DriverInputs { Brake = 0.5, GearUp = gear < 0, GearDown = gear > 0 });
            output.WriteLine($"gear {gear}, braked to rest, no clutch: stalled {stalled}; in gear {v.State.Gear} engine {v.State.EngineSpeed * Units.RadSToRpm:F0} rpm, stalled {v.State.Stalled}");
            Assert.True(stalled);
            Assert.False(v.State.Stalled);
        }
        var a = TestCar.Make(); a.AutoClutch = true; a.Reset(0, 0, 0, -5, R);
        for (int k = 0; k < 3 * Hz; k++) a.Tick(new DriverInputs { Brake = 0.5 });
        output.WriteLine($"R with auto clutch, braked to rest: engine {a.State.EngineSpeed * Units.RadSToRpm:F0} rpm, stalled {a.State.Stalled}");
        Assert.False(a.State.Stalled);
    }

    [Theory]
    [InlineData(+1)]
    [InlineData(-1)]
    public void SteeringInReverse_YawsTheCorrectWay(int side)
    {
        // Backwards with the wheel to the left (+): the tail goes left, so the car yaws clockwise (r < 0) with r = v tan(delta)/L.
        var v = AtRestInReverse();
        double steer = 0.2 * side;
        for (int k = 0; k < 4 * Hz; k++)
            v.Tick(new DriverInputs { Throttle = Forward(v) > -3 ? 0.25 : 0, SteerCmd = steer });
        double x = Forward(v), r = v.State.AngularVelocityB.Z;
        double delta = 0.5 * (v.Diag.SteerAngle[0] + v.Diag.SteerAngle[1]);
        double kin = x * Math.Tan(delta) / v.Spec.WheelbaseM;
        double tailY = v.State.PositionE.Y;
        output.WriteLine($"steer {delta * Units.RadToDeg:F2} deg at {x:F2} m/s: yaw rate {r:F4} rad/s, kinematic {kin:F4}; lateral position {tailY:F2} m");
        Assert.True(Math.Sign(r) == -side);
        Assert.InRange(r / kin, 0.85, 1.15);
        Assert.True(Math.Sign(tailY) == side);
    }

    // --------------------------------------------------------------- numerics

    /// <summary>T-NUM-6 in reverse: energy change = work of non-conservative forces; the residual must shrink with dt.</summary>
    [Fact]
    public void EnergyBookkeeping_InReverse()
    {
        static (double Residual, double Through) Run(int substeps)
        {
            var v = TestCar.Make(substeps: substeps);
            v.Reset(0, 0, 0, -5, R);
            double e0 = v.MechanicalEnergyJ(), work = 0, through = 0;
            for (int k = 0; k < 4 * Hz; k++)
            {
                double t = k / (double)Hz;
                var u = t < 2 ? new DriverInputs { Throttle = 0.6, SteerCmd = 0.05 }
                    : t < 3 ? new DriverInputs { SteerCmd = 0.05 } : new DriverInputs { Brake = 0.2, SteerCmd = 0.02 };
                for (int n = 0; n < substeps; n++)
                {
                    v.StepSubstep(u, default, n == 0);
                    work += v.Diag.NonConservativePowerW * v.Dt;
                    through += Math.Abs(v.Diag.NonConservativePowerW) * v.Dt;
                }
            }
            return (v.MechanicalEnergyJ() - e0 - work, through);
        }
        var res = new[] { 8, 16, 32 }.Select(n => (n, r: Run(n))).ToList();
        foreach (var (n, r) in res)
            output.WriteLine($"N {n}: residual {r.Residual:F2} J of {r.Through:F0} J throughput ({Math.Abs(r.Residual) / r.Through:P3})");
        Assert.True(Math.Abs(res[0].r.Residual) / res[0].r.Through < 0.01);
        Assert.True(Math.Abs(res[2].r.Residual) < Math.Abs(res[0].r.Residual));
    }

    [Fact]
    public void Reset_RollingBackwardsInReverse_StartsWithoutATransient()
    {
        var v = TestCar.Make(); v.Reset(0, 0, 0, -8, R);
        double we = v.State.EngineSpeed, expected = 8 / v.Spec.TyreAt(2).RollingRadiusM * Math.Abs(v.Spec.Drivetrain.OverallRatio(R));
        v.Tick(default);
        output.WriteLine($"Reset at -8 m/s in R: engine {we * Units.RadSToRpm:F0} rpm (expected {expected * Units.RadSToRpm:F0}), clutch stuck {v.State.ClutchStuck}, after one tick {Forward(v):F4} m/s, {v.State.EngineSpeed * Units.RadSToRpm:F0} rpm");
        Assert.Equal(expected, we, 9);
        Assert.True(v.State.ClutchStuck);
        Assert.InRange(Forward(v), -8, -7.98);
    }

    [Theory]
    [InlineData("cup", true)]
    [InlineData("cup", false)]
    [InlineData("road", true)]
    public void RandomDriving_WithReverse_StaysFinite(string car, bool autoClutch)
    {
        var rng = new Random(20261225);
        var v = TestCar.Make(SpecOf(car)); v.AutoClutch = autoClutch; v.Reset(0, 0, 0, 0, 1);
        var u = new DriverInputs();
        int reverseTicks = 0, selections = 0, bad = 0;
        double fastest = 0;
        for (int k = 0; k < 60 * Hz; k++)
        {
            if (k % 60 == 0)
            {
                u.Throttle = rng.NextDouble() < 0.6 ? rng.NextDouble() : 0;
                u.Brake = rng.NextDouble() < 0.4 ? rng.NextDouble() : 0;
                u.SteerCmd = rng.NextDouble() - 0.5;
                u.Clutch = rng.NextDouble() < 0.2 ? 1 : 0;
            }
            int before = v.State.Gear;
            double x = Forward(v);
            u.GearDown = k % 40 == 0 && rng.NextDouble() < 0.3;
            u.GearUp = !u.GearDown && k % 40 == 0 && rng.NextDouble() < 0.12;
            v.Tick(u);
            if (v.State.Gear == R && before != R)
            {
                selections++;
                if (before != 0 || Math.Abs(x) >= v.Spec.Drivetrain.ReverseSelectMaxSpeedMs) bad++;
            }
            if (v.State.Gear == R) { reverseTicks++; fastest = Math.Min(fastest, Forward(v)); }
            Assert.True(Finite(v), $"non-finite at tick {k}");
        }
        output.WriteLine($"{car}, auto clutch {autoClutch}: 60 s random inputs: {selections} selections of R ({bad} against the rule), {reverseTicks / (double)Hz:F1} s in R, fastest {fastest:F1} m/s; pivot guard {v.State.PivotGuardCount}");
        Assert.True(selections > 0);
        Assert.Equal(0, bad);
        Assert.True(fastest < -1);
    }

    // ------------------------------------------------------------------- data

    [Fact]
    public void Ratio_ComesFromTheMarkedTestValue_OrTheCarsOwnFirstGear()
    {
        var cup = TestCar.Spec.Drivetrain;
        var road = Road.Drivetrain;
        output.WriteLine($"cup: reverse {cup.ReverseGearRatio}, 1st {cup.GearRatios[0]}, overall {cup.OverallRatio(R):F4}; test values {string.Join(", ", TestCar.Spec.TestValuesUsed)}");
        output.WriteLine($"road: reverse {road.ReverseGearRatio}, 1st {road.GearRatios[0]}, overall {road.OverallRatio(R):F4} (no reverse entry: own 1st gear)");
        Assert.Contains("transmission.reverse_gear_ratio", TestCar.Spec.TestValuesUsed);
        Assert.Equal(cup.GearRatios[0], cup.ReverseGearRatio);
        Assert.Equal(-cup.OverallRatio(1), cup.OverallRatio(R));
        Assert.Equal(road.GearRatios[0], road.ReverseGearRatio);
        Assert.Throws<FormatException>(() => (TestCar.Spec with { Drivetrain = cup with { ReverseGearRatio = 0 } }).Validate());
    }

    [Fact]
    public void ForwardDriving_DoesNotDependOnTheReverseData()
    {
        ulong Run(CarSpec spec)
        {
            var v = TestCar.Make(spec); v.AutoClutch = true; v.Reset(0, 0, 0, 0, 1);
            for (int k = 0; k < 12 * Hz; k++)
            {
                double t = k / (double)Hz;
                v.Tick(new DriverInputs
                {
                    Throttle = t < 7 ? 1 : 0, Brake = t >= 7 ? 0.5 : 0, SteerCmd = 0.1 * Math.Sin(0.7 * t),
                    GearUp = k is 600 or 1100, GearDown = k is 1800 or 2000,
                });
            }
            return v.State.Hash();
        }
        var s = TestCar.Spec;
        ulong a = Run(s), b = Run(s with { Drivetrain = s.Drivetrain with { ReverseGearRatio = 4.2, ReverseSelectMaxSpeedMs = 0.1 } });
        output.WriteLine($"12 s forward run: hash {a:X16}; with other reverse data {b:X16}");
        Assert.Equal(a, b);
    }
}
