using System;
using Mx5.Sim.Model;
using Mx5.Sim.Parameters;
using Xunit;
using Xunit.Abstractions;

namespace Mx5.Sim.Tests;

/// <summary>
/// Aero drag (PHYSICS_MODEL §7.7, ADR-034 item 3, KL-046): F_D = -1/2 rho CdA |v_x| v_x along x_B, no lift, no wind.
/// Analytic checks use the body hovering clear of the ground (a test load cancels gravity) so only drag acts on x.
/// The full-car energy bookkeeping with drag on is T-NUM-6 (the Cup car has CdA 0.7); the on-ground terminal speed is CT-2.
/// The hovering car is one rigid body: wheels with their own mass would hang down, so that a push at the old centre of gravity turns the car.
/// </summary>
public class AeroDragTests(ITestOutputHelper output)
{
    private const double G = Units.StandardGravity;

    private static Vehicle Hover(double v0, SimSettings? settings = null)
    {
        var v = new Vehicle(TestCar.Spec, (settings ?? TestCar.Settings) with { WheelMassModel = false });
        v.HorizontalTyreForces = false;
        v.Reset(0, 0, 0, v0);
        v.GroundHeightM = -1000;
        return v;
    }

    private static double K(Vehicle v) => 0.5 * v.Settings.AirDensityKgM3 * v.Spec.Aero.DragAreaM2;

    /// <summary>AERO-1 coast-down: m dv/dt = -k v^2 gives v(t) = v0 / (1 + k v0 t / m), x(t) = (m/k) ln(1 + k v0 t / m).</summary>
    [Fact]
    public void Aero1_CoastDownMatchesAnalytic()
    {
        double v0 = 40, T = 20;
        var v = Hover(v0);
        double m = v.Spec.MassKg, k = K(v);
        Assert.True(k > 0, "the default (Cup) car has drag");
        var lift = new TestLoads { ForceE = new Vec3(0, 0, m * G) };
        double x0 = v.State.PositionE.X;
        for (int i = 0; i < 240 * T; i++) v.Tick(default, lift);
        double vA = v0 / (1 + k * v0 * T / m), xA = m / k * Math.Log(1 + k * v0 * T / m);
        double vS = v.State.VelocityE.X, xS = v.State.PositionE.X - x0;
        output.WriteLine($"k = {k:F4} kg/m (rho {v.Settings.AirDensityKgM3}, CdA {v.Spec.Aero.DragAreaM2}); v({T} s) sim {vS:F5} vs {vA:F5} m/s; x sim {xS:F3} vs {xA:F3} m");
        Assert.Equal(vA, vS, vA * 1e-4);
        Assert.Equal(xA, xS, xA * 1e-4);
        Assert.Equal(0, v.State.VelocityE.Z, 1e-6);
    }

    /// <summary>AERO-2 terminal speed: constant thrust F gives v_t = sqrt(F/k), v(t) = v_t tanh(t k v_t / m).</summary>
    [Fact]
    public void Aero2_TerminalSpeedIsPowerDragEquilibrium()
    {
        var v = Hover(0);
        double m = v.Spec.MassKg, k = K(v), F = 10000, vt = Math.Sqrt(F / k), T = 120;
        var load = new TestLoads { ForceE = new Vec3(F, 0, m * G) };
        double maxErr = 0;
        for (int i = 1; i <= 240 * T; i++)
        {
            v.Tick(default, load);
            double t = i / 240.0;
            maxErr = Math.Max(maxErr, Math.Abs(v.State.VelocityE.X - vt * Math.Tanh(t * k * vt / m)));
        }
        double vS = v.State.VelocityE.X;
        output.WriteLine($"F {F} N: v_t analytic {vt:F4} m/s, sim {vS:F4} m/s; max |v - v_t tanh| over the run {maxErr:E2} m/s; power F v_t = drag power {k * vt * vt * vt / 1000:F1} kW");
        Assert.Equal(vt, vS, vt * 1e-5);
        Assert.True(maxErr < vt * 1e-3);
        Assert.Equal(-F, v.Diag.AeroDragN, F * 1e-4);
    }

    /// <summary>AERO-3 energy: the body kinetic energy lost in a coast equals the drag work (test loads do no work).</summary>
    [Fact]
    public void Aero3_EnergyLostEqualsDragWork()
    {
        double v0 = 50;
        var v = Hover(v0);
        double m = v.Spec.MassKg, k = K(v);
        var lift = new TestLoads { ForceE = new Vec3(0, 0, m * G) };
        double w = 0, wDiag = 0, vPrev = v0, ke0 = 0.5 * m * v0 * v0;
        for (int i = 0; i < 240 * 10; i++)
        {
            v.Tick(default, lift);
            double vNow = v.State.VelocityE.X, dt = 1 / 240.0;
            w += -k * 0.5 * (vPrev * vPrev * vPrev + vNow * vNow * vNow) * dt; // trapezoid of F_D v
            wDiag += v.Diag.AeroDragN * vNow * dt;
            vPrev = vNow;
        }
        double dKe = 0.5 * m * vPrev * vPrev - ke0;
        output.WriteLine($"dKE {dKe / 1000:F3} kJ, drag work {w / 1000:F3} kJ (residual {(dKe - w) / Math.Abs(w):P4}); from Diag.AeroDragN {wDiag / 1000:F3} kJ");
        Assert.Equal(w, dKe, Math.Abs(w) * 1e-4);
        Assert.Equal(w, wDiag, Math.Abs(w) * 2e-3);
    }

    /// <summary>AERO-4: zero force at rest, sign opposes motion both ways, and rho comes from the sim settings.</summary>
    [Fact]
    public void Aero4_ZeroAtRest_OpposesMotion_UsesSettingsDensity()
    {
        Assert.Equal(0.0, Vehicle.DragForceN(0.7, 1.225, 0.0));
        Assert.True(Vehicle.DragForceN(0.7, 1.225, 10) < 0);
        Assert.Equal(-Vehicle.DragForceN(0.7, 1.225, 10), Vehicle.DragForceN(0.7, 1.225, -10));

        var car = TestCar.Make();
        car.Reset(0, 0, 0);
        for (int i = 0; i < 240 * 3; i++) car.Tick(default);
        output.WriteLine($"at rest after 3 s: |v| {car.State.VelocityE.Length:E2} m/s, drag {car.Diag.AeroDragN:E2} N");
        Assert.True(Math.Abs(car.Diag.AeroDragN) < 1e-6);

        var a = Hover(30);
        var b = Hover(30, TestCar.Settings with { AirDensityKgM3 = 1.0 });
        var lift = new TestLoads { ForceE = new Vec3(0, 0, a.Spec.MassKg * G) };
        a.Tick(default, lift); b.Tick(default, lift);
        output.WriteLine($"drag at 30 m/s: rho {a.Settings.AirDensityKgM3} {a.Diag.AeroDragN:F2} N, rho 1.0 {b.Diag.AeroDragN:F2} N");
        Assert.Equal(a.Diag.AeroDragN / a.Settings.AirDensityKgM3, b.Diag.AeroDragN / 1.0, 0.05); // one tick: speeds differ by ~1e-4 m/s
    }

    /// <summary>REPORT ONLY: road RT-1/RT-3 sensitivity to the ASSUMED road CdA over its range 0.58-0.85 (DB note). Not a fit.</summary>
    [Fact]
    public void Aero5_RoadCdASensitivity_ReportOnly()
    {
        var sc = RoadTestValidationTests.LoadScenario("rt1_rt3_road_quarter_mile.json");
        var rt = sc.RoadTest!;
        var road = RoadTestValidationTests.Spec(rt.Base);
        foreach (double cda in new[] { 0.0, 0.58, road.Aero.DragAreaM2, 0.85 })
        {
            var r = Mx5.Sim.Headless.RoadTestSuite.Run(sc, road with { Aero = road.Aero with { DragAreaM2 = cda } }, TestCar.Settings).Best;
            double x = RoadTestValidationTests.QuarterMile;
            output.WriteLine($"road CdA {cda:F2} m^2: RT-1 trap {r.TrapSpeed(x, rt.TrapWindowM) / RoadTestValidationTests.Mph:F2} mph, RT-3 ET {r.TimeToDistanceWithRollout(x, rt.RolloutM):F3} s (with rollout), 0-60 {r.TimeToSpeedWithRollout(RoadTestValidationTests.V60, rt.RolloutM):F3} s");
        }
    }
}
