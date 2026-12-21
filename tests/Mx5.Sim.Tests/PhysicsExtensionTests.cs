using System;
using System.Collections.Generic;
using System.Linq;
using Mx5.Sim;
using Mx5.Sim.Garage;
using Mx5.Sim.Model;
using Mx5.Sim.Parameters;
using Mx5.Sim.Surface;
using Mx5.Sim.Tyres;
using Xunit;
using Xunit.Abstractions;

namespace Mx5.Sim.Tests;

/// <summary>
/// PHYSICS_MODEL §7 extensions built in ADR-034 MB stage 3: per-axle tyres (§7.2). Toe, steering geometry, diff types,
/// handbrake and aero were stopped by the Phase 2 brief (director, 2026-12-21); their draft tests are parked outside the repo.
/// Every test prints what it measures.
/// </summary>
public class PhysicsExtensionTests(ITestOutputHelper output)
{
    private const string Cup = "cup_2026";
    private static readonly HashSet<string> All = new(SimCapabilities.Implemented)
        { "per_axle_tyres_v1" };
    private static GarageService? _garage;
    /// <summary>The garage with the stage-3 models treated as built, so these tests do not depend on the flags.</summary>
    private static GarageService G => _garage ??= GarageService.Load(GarageService.LoadDefault().GarageDirectory, SimSettings.LoadDefault(), All);
    private static CarSpec Stock => TestCar.Spec;
    private static Vec3 BodyAccel(Vehicle v) => v.State.OrientationEB.ToMatrix().Transposed() * v.Diag.AccelerationE;
    private static double Speed(Vehicle v) => v.State.VelocityE.Length;

    /// <summary>Speed hold by a P controller on the throttle (brake above the target), steering from <paramref name="steer"/>(t).</summary>
    private static DriverInputs Hold(Vehicle v, double target, double steer)
    {
        double e = target - Speed(v);
        return new DriverInputs { Throttle = Math.Clamp(0.25 + 0.6 * e, 0, 1), Brake = e < -1 ? Math.Min(0.3, -0.1 * e) : 0, SteerCmd = steer };
    }

    private static ulong DriveHash(CarSpec spec)
    {
        var v = TestCar.Make(spec); v.AutoClutch = true; v.Reset(0, 0, 0, 0, 1);
        for (int k = 0; k < 15 * 240; k++)
        {
            double t = k / 240.0;
            v.Tick(new DriverInputs { Throttle = t < 9 ? 0.8 : 0, Brake = t >= 11 ? 0.5 : 0, SteerCmd = 0.15 * Math.Sin(0.6 * t), GearUp = k % 720 == 600 });
        }
        return v.State.Hash();
    }

    // ================================================================ 7.2 per-axle tyres

    [Fact]
    public void TModTyre1_PerAxleTyre_TargetsOtherAxleUnchanged_SkidpadDirection()
    {
        // Stock identity: a rear tyre equal to the front gives today's car bitwise.
        ulong h0 = DriveHash(Stock), h1 = DriveHash(Stock with { TyreRear = Stock.Tyre with { } });
        output.WriteLine($"stock drive hash {h0:X16}; with TyreRear = copy of Tyre {h1:X16}");
        Assert.Equal(h0, h1);

        var baseB = G.ToBuild(G.DefaultSelection(Cup, GarageMode.Open));
        var front = G.Apply(baseB.WithComponent("tyre", "tyres.tw200")).Spec;    // tw200 on both axles
        var rear = G.Apply(baseB.WithComponent("tyre_rear", "tyres.tw200")).Spec; // tw200 on the rear only
        double fnF = Stock.Corners[0].StaticLoadN, fnR = Stock.Corners[2].StaticLoadN;
        var muRear = new Mx5T1(rear.TyreAt(2)).PeakMuAt(fnR);
        var muTarget = new Mx5T1(front.Tyre).PeakMuAt(fnR);
        var muFront = new Mx5T1(rear.TyreAt(0)).PeakMuAt(fnF);
        var muStockF = new Mx5T1(Stock.Tyre).PeakMuAt(fnF);
        output.WriteLine($"rear-only tw200: rear PeakMu {muRear} (tw200 target {muTarget}); front {muFront} (stock {muStockF})");
        Assert.Equal(muTarget, muRear);
        Assert.Equal(muStockF, muFront);
        Assert.Empty(ModificationTests.BitDiff(Stock.Tyre, rear.Tyre));
        // F_y(α) of the rear axle equals the tw200 curve.
        var tr = new Mx5T1(rear.TyreAt(2)); var tt = new Mx5T1(front.Tyre);
        foreach (double q in new[] { 0.02, 0.06, 0.12, 0.25 })
        {
            double a = tr.Evaluate(fnR, 0, q, 0, 20, -20 * q, 0, 20 / rear.TyreAt(2).RollingRadiusM, 300, TyreSurface.Reference).Fy;
            double b = tt.Evaluate(fnR, 0, q, 0, 20, -20 * q, 0, 20 / front.Tyre.RollingRadiusM, 300, TyreSurface.Reference).Fy;
            output.WriteLine($"  tan α {q}: rear F_y {a:F2} N, tw200 target {b:F2} N");
            Assert.Equal(b, a);
        }
        // Direction: less grip all round lowers the peak lateral acceleration.
        double ay0 = PeakLateral(Stock), ayR = PeakLateral(rear), ayAll = PeakLateral(front);
        double r0 = StepSteerYaw(Stock), rR = StepSteerYaw(rear);
        output.WriteLine($"skid-pad ramp peak a_y: stock {ay0:F3} g, rear-only tw200 {ayR:F3} g, tw200 all round {ayAll:F3} g");
        output.WriteLine($"step steer 0.05 at 20 m/s, steady yaw rate: stock {r0:F5}, rear-only tw200 {rR:F5} rad/s");
        Assert.True(ayAll < ay0);
        // Rear-only: no direction asserted. The tw200 component scales peak mu and peak slip only (stiffness not scaled, no
        // data), so the linear range barely moves, and the stock car is front-limited. A near-limit balance metric is an open
        // question for the director (KNOWN_LIMITATIONS KL-053).
    }

    private static double StepSteerYaw(CarSpec spec)
    {
        var v = TestCar.Make(spec); v.AutoClutch = true; v.Reset(0, 0, 0, 20, 3);
        double sum = 0; int n = 0;
        for (int k = 0; k < 6 * 240; k++)
        {
            v.Tick(Hold(v, 20, k < 240 ? 0 : 0.05));
            if (k >= 5 * 240) { sum += v.State.AngularVelocityB.Z; n++; }
        }
        return sum / n;
    }

    /// <summary>Peak 0.5 s-mean lateral acceleration [g] in a slow steer ramp at 18 m/s held, until the car spins.</summary>
    private static double PeakLateral(CarSpec spec)
    {
        var v = TestCar.Make(spec); v.AutoClutch = true; v.Reset(0, 0, 0, 18, 3);
        var win = new Queue<double>(); double sum = 0, best = 0;
        for (int k = 0; k < 16 * 240; k++)
        {
            double t = k / 240.0;
            v.Tick(Hold(v, 18, Math.Min(0.6, 0.04 * t)));
            var vb = v.State.OrientationEB.ToMatrix().Transposed() * v.State.VelocityE;
            if (Math.Abs(Math.Atan2(vb.Y, Math.Abs(vb.X))) > 0.25) break; // spun
            double ay = BodyAccel(v).Y / Units.StandardGravity;
            win.Enqueue(ay); sum += ay; if (win.Count > 120) sum -= win.Dequeue();
            if (win.Count == 120) best = Math.Max(best, Math.Abs(sum / 120));
        }
        return best;
    }

    [Fact]
    public void TModTyre2_PerAxleLoadSensitivity_AndRadiusAndInertia()
    {
        // No tyre component carries a load sensitivity (no data, MB §F); the per-axle path is checked with a test value.
        var spec = Stock with { TyreRear = Stock.Tyre with { MuLoadSensY = Stock.Tyre.MuLoadSensY * 2, RollingRadiusM = Stock.Tyre.RollingRadiusM * 1.03, WheelSpinInertiaKgM2 = Stock.Tyre.WheelSpinInertiaKgM2 * 1.5 } };
        var v = TestCar.Make(spec);
        double Slope(Mx5T1 t) => (t.PeakMuAt(3500).MuY - t.PeakMuAt(2500).MuY) / 1000;
        output.WriteLine($"dmu_y/dF_N front {Slope(v.TyreAt(0)):E4}, rear {Slope(v.TyreAt(2)):E4} 1/N (rear MuLoadSensY x2)");
        Assert.Equal(Slope(new Mx5T1(spec.TyreRear!)), Slope(v.TyreAt(2)));
        Assert.Equal(Slope(new Mx5T1(Stock.Tyre)), Slope(v.TyreAt(0)));
        Assert.NotEqual(Slope(v.TyreAt(0)), Slope(v.TyreAt(2)));
        // Different R_e: free-rolling wheel speeds differ by R_e,F / R_e,R; the engine follows the rear R_e.
        v.Reset(0, 0, 0, 20, 0);
        for (int k = 0; k < 2 * 240; k++) v.Tick(default);
        double ratio = v.State.WheelSpin[2] / v.State.WheelSpin[0], expect = spec.Tyre.RollingRadiusM / spec.TyreRear!.RollingRadiusM;
        output.WriteLine($"coasting: Omega_RL / Omega_FL = {ratio:F5}, R_e,F / R_e,R = {expect:F5}");
        Assert.Equal(expect, ratio, 3);
        var g = TestCar.Make(spec); g.Reset(0, 0, 0, 20, 3);
        double eng = spec.Drivetrain.OverallRatio(3) * 20 / spec.TyreRear.RollingRadiusM;
        output.WriteLine($"reset in 3rd at 20 m/s: engine {g.State.EngineSpeed:F4} rad/s, from the rear R_e {eng:F4}");
        Assert.Equal(eng, g.State.EngineSpeed, 12);
        // T-NUM-6 energy bookkeeping with different front and rear I_w (and R_e).
        var e = EnergyResidual(spec);
        output.WriteLine($"energy residual {e.Residual:F2} J of throughput {e.Through:F0} J ({e.Residual / e.Through:P4})");
        Assert.True(Math.Abs(e.Residual) / e.Through <= 0.005);
    }

    private static (double Residual, double Through) EnergyResidual(CarSpec spec)
    {
        var v = TestCar.Make(spec); v.Reset(0, 0, 0, 15, 2);
        double e0 = v.MechanicalEnergyJ(), work = 0, through = 0;
        for (int k = 0; k < 5 * 240; k++)
        {
            double t = k / 240.0;
            var u = t < 3 ? new DriverInputs { Throttle = 1, SteerCmd = 0.15 } : new DriverInputs { Brake = 0.4, SteerCmd = 0.05 };
            for (int n = 0; n < v.SubstepsPerTick; n++)
            {
                v.StepSubstep(u, default, n == 0);
                work += v.Diag.NonConservativePowerW * v.Dt;
                through += Math.Abs(v.Diag.NonConservativePowerW) * v.Dt;
            }
        }
        return (v.MechanicalEnergyJ() - e0 - work, through);
    }
}
