using System;
using System.Collections.Generic;
using System.Linq;
using Mx5.Sim;
using Mx5.Sim.Garage;
using Mx5.Sim.Model;
using Mx5.Sim.Parameters;
using Xunit;
using Xunit.Abstractions;

namespace Mx5.Sim.Tests;

/// <summary>
/// MB stage 3 handling models (ADR-034; PHYSICS_MODEL §7.4 toe, §7.5 steering geometry, §7.9 diff types, §7.13 handbrake).
/// Every test prints what it measures. Car values not in the DB are test values, named as such.
/// </summary>
public class HandlingTests(ITestOutputHelper output)
{
    private const string Cup = "cup_2026";
    private static readonly HashSet<string> All = new(SimCapabilities.Implemented) { "toe_v1" };
    private static GarageService? _garage;
    /// <summary>The garage with the stage-3 models treated as built, so these tests do not depend on the flags.</summary>
    private static GarageService G => _garage ??= GarageService.Load(GarageService.LoadDefault().GarageDirectory, SimSettings.LoadDefault(), All);
    private static CarSpec Stock => TestCar.Spec;
    private const double Deg = Math.PI / 180;

    internal static Vec3 BodyAccel(Vehicle v) => v.State.OrientationEB.ToMatrix().Transposed() * v.Diag.AccelerationE;
    internal static double Speed(Vehicle v) => v.State.VelocityE.Length;

    /// <summary>Speed hold by a P controller on the throttle (brake above the target).</summary>
    internal static DriverInputs Hold(Vehicle v, double target, double steer)
    {
        double e = target - Speed(v);
        return new DriverInputs { Throttle = Math.Clamp(0.25 + 0.6 * e, 0, 1), Brake = e < -1 ? Math.Min(0.3, -0.1 * e) : 0, SteerCmd = steer };
    }

    /// <summary>Steady yaw rate after a step steer at a held speed (mean over the last second of 6 s).</summary>
    internal static double StepSteerYaw(CarSpec spec, double steer, double speed = 20, int substeps = SimInfo.SubstepsPerTick)
    {
        var v = TestCar.Make(spec, substeps: substeps); v.AutoClutch = true; v.Reset(0, 0, 0, speed, 3);
        double sum = 0; int n = 0;
        for (int k = 0; k < 6 * 240; k++)
        {
            v.Tick(Hold(v, speed, k < 240 ? 0 : steer));
            if (k >= 5 * 240) { sum += v.State.AngularVelocityB.Z; n++; }
        }
        return sum / n;
    }

    internal static (double Residual, double Through) EnergyResidual(CarSpec spec, Func<double, DriverInputs> script, double speed = 15, int gear = 2, double seconds = 5)
    {
        var v = TestCar.Make(spec); v.Reset(0, 0, 0, speed, gear);
        double e0 = v.MechanicalEnergyJ(), work = 0, through = 0;
        for (int k = 0; k < seconds * 240; k++)
        {
            var u = script(k / 240.0);
            for (int n = 0; n < v.SubstepsPerTick; n++)
            {
                v.StepSubstep(u, default, n == 0);
                work += v.Diag.NonConservativePowerW * v.Dt;
                through += Math.Abs(v.Diag.NonConservativePowerW) * v.Dt;
            }
        }
        return (v.MechanicalEnergyJ() - e0 - work, through);
    }

    // ================================================================ §7.4 toe (toe_v1)

    [Fact]
    public void TToe1_StraightLineToeIn_EqualOppositeFy_NoYaw_DragIncrease()
    {
        double tau = 1.0 * Deg;
        var toe = Stock with { ToeRad = [tau, tau, 0, 0] };
        var a = Coast(Stock); var b = Coast(toe);
        double mEq = Stock.MassKg + Enumerable.Range(0, 4).Sum(i => Stock.TyreAt(i).WheelSpinInertiaKgM2 / Math.Pow(Stock.TyreAt(i).RollingRadiusM, 2));
        double hand = (Math.Abs(b.FyL) + Math.Abs(b.FyR)) * Math.Sin(tau) / mEq;
        output.WriteLine($"front toe-in 1 deg, neutral coast from 20 m/s, mean over 2-3 s: F_y FL {b.FyL:F1} N, FR {b.FyR:F1} N (sum {b.FyL + b.FyR:F3}); yaw rate {b.Yaw:E2} rad/s; speed {b.V:F3} vs {a.V:F3} m/s");
        output.WriteLine($"extra deceleration {a.Ax - b.Ax:F5} m/s^2; hand calc (|F_y,L| + |F_y,R|) sin tau / m_eq = {hand:F5} ({(a.Ax - b.Ax) / hand:P1})");
        Assert.True(b.FyL < 0 && b.FyR > 0, "toe-in: the left wheel points right, so its force pushes right (-y)");
        Assert.True(Math.Abs(b.FyL + b.FyR) < 0.01 * Math.Abs(b.FyL));
        Assert.True(Math.Abs(b.Yaw) < 1e-4);
        Assert.InRange((a.Ax - b.Ax) / hand, 0.85, 1.15);
    }

    private static (double Ax, double FyL, double FyR, double Yaw, double V) Coast(CarSpec spec)
    {
        var v = TestCar.Make(spec); v.Reset(0, 0, 0, 20, 0);
        double ax = 0, fl = 0, fr = 0; int n = 0;
        for (int k = 0; k < 3 * 240; k++)
        {
            v.Tick(default);
            if (k >= 2 * 240) { ax += BodyAccel(v).X; fl += v.Diag.Fy[0]; fr += v.Diag.Fy[1]; n++; }
        }
        return (ax / n, fl / n, fr / n, v.State.AngularVelocityB.Z, Speed(v));
    }

    [Fact]
    public void TToe2_SignAtEachWheel_StockIdentity_AndGarageConversion()
    {
        double t = 0.01;
        var a = Vehicle.WheelAngles(Stock with { ToeRad = [t, t, t, t] }, 0);
        output.WriteLine($"toe-in {t} rad at all four, straight: delta FL {a[0]} FR {a[1]} RL {a[2]} RR {a[3]} rad (+ = left)");
        Assert.Equal([-t, t, -t, t], a);
        Assert.Equal([0.1, 0.1, 0.0, 0.0], Vehicle.WheelAngles(Stock, 0.1));
        // Garage: Cup guide toe (-1.5 mm F = toe-out, +1.0 mm R per tyre) at the 17 in rim (ASSUMED, KL-049).
        var stock = G.Apply(G.DefaultSelection(Cup, GarageMode.Cup));
        var r = G.Apply(G.ToBuild(G.DefaultSelection(Cup, GarageMode.Cup)).WithSetup("alignment_toe", "cup_baseline"));
        double d = 17 * Units.InToM;
        output.WriteLine($"Cup default: toe [{string.Join(", ", stock.Spec.ToeRad)}]; Cup guide baseline: tau F {r.Spec.ToeRad[0] / Deg:F4} deg, R {r.Spec.ToeRad[2] / Deg:F4} deg (asin(mm / D), D = {d} m; at the 0.61 m tyre OD it would be {Math.Asin(-0.0015 / 0.61) / Deg:F4} / {Math.Asin(0.001 / 0.61) / Deg:F4} deg); id {r.SetupId}; badge {r.Badge}; flag '{r.HudFlag}'");
        Assert.Equal([0.0, 0.0, 0.0, 0.0], stock.Spec.ToeRad);
        Assert.Equal(Math.Asin(-0.0015 / d), r.Spec.ToeRad[0], 15);
        Assert.Equal(Math.Asin(-0.0015 / d), r.Spec.ToeRad[1], 15);
        Assert.Equal(Math.Asin(0.0010 / d), r.Spec.ToeRad[2], 15);
        Assert.Equal(Math.Asin(0.0010 / d), r.Spec.ToeRad[3], 15);
        Assert.Empty(G.Check(r.Selection)); // Cup-legal
        Assert.Equal("MODIFIED · 1 estimate", r.HudFlag); // the angle rests on the ASSUMED measurement diameter (KL-049)
    }

    [Fact]
    public void TToe3_RearToeIn_IncreasesUndersteer_FrontToeOut_Decreases()
    {
        double r0 = StepSteerYaw(Stock, 0.03);
        double rRearIn = StepSteerYaw(Stock with { ToeRad = [0, 0, 0.5 * Deg, 0.5 * Deg] }, 0.03);
        double rRearOut = StepSteerYaw(Stock with { ToeRad = [0, 0, -0.5 * Deg, -0.5 * Deg] }, 0.03);
        output.WriteLine($"step steer 0.03 at 20 m/s held, steady yaw rate: no toe {r0:F5}, rear toe-in 0.5 deg {rRearIn:F5}, rear toe-out 0.5 deg {rRearOut:F5} rad/s");
        Assert.True(rRearIn < r0, "rear toe-in: more understeer");
        Assert.True(rRearOut > r0, "rear toe-out: less understeer");
    }

    [Fact]
    public void TToe4_Symmetry_Energy_DtConvergence_Extremes()
    {
        var spec = Stock with { ToeRad = [-0.2 * Deg, -0.2 * Deg, 0.13 * Deg, 0.13 * Deg] }; // ~ Cup guide baseline
        double left = StepSteerYaw(spec, 0.03), right = StepSteerYaw(spec, -0.03);
        output.WriteLine($"Cup-guide-like toe: yaw rate left {left:F6}, right {right:F6} rad/s (sum {left + right:E2})");
        Assert.True(Math.Abs(left + right) < 1e-6 * Math.Abs(left));
        var e = EnergyResidual(spec, t => t < 3 ? new DriverInputs { Throttle = 1, SteerCmd = 0.15 } : new DriverInputs { Brake = 0.4, SteerCmd = 0.05 });
        output.WriteLine($"energy residual {e.Residual:F2} J of throughput {e.Through:F0} J ({e.Residual / e.Through:P4}; T-NUM-6 bound 0.5 %)");
        Assert.True(Math.Abs(e.Residual) / e.Through <= 0.005);
        double y8 = StepSteerYaw(spec, 0.03, substeps: 8), y16 = StepSteerYaw(spec, 0.03, substeps: 16);
        output.WriteLine($"dt convergence: yaw rate 1/1920 s {y8:F6}, 1/3840 s {y16:F6} ({(y8 - y16) / y16:P4})");
        Assert.True(Math.Abs(y8 - y16) < 1e-3 * Math.Abs(y16));
        // Extreme: 3 deg toe-out front and toe-in rear at 45 m/s straight: stays finite, straight and stable.
        var x = TestCar.Make(Stock with { ToeRad = [-3 * Deg, -3 * Deg, 3 * Deg, 3 * Deg] }); x.Reset(0, 0, 0, 45, 0);
        double maxW = 0;
        for (int k = 0; k < 5 * 240; k++) { x.Tick(default); maxW = Math.Max(maxW, x.State.AngularVelocityB.Length); }
        output.WriteLine($"extreme toe 3 deg at 45 m/s, 5 s coast: speed {Speed(x):F2} m/s, max |omega| {maxW:E2} rad/s, y drift {x.State.PositionE.Y:E2} m");
        Assert.True(double.IsFinite(Speed(x)) && maxW < 0.05 && Math.Abs(x.State.PositionE.Y) < 0.05);
    }
}
