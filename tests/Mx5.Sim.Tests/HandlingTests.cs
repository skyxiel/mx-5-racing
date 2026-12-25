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
    private static readonly HashSet<string> All = new(SimCapabilities.Implemented) { "toe_v1", "steer_geometry_v1" };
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

    // ================================================================ §7.5 steering geometry (steer_geometry_v1)

    [Fact]
    public void TStg1_AckermannAnglesMatchTheGeometricOracle_AndStockIsUnchanged()
    {
        double L = Stock.WheelbaseM, tk = Stock.KingpinTrackM;
        foreach (double A in new[] { 0.0, 0.5, 0.54, 1.0, -0.5 })
            foreach (double dref in new[] { 0.02, 0.3, -0.3, 0.548 })
            {
                var (l, r) = SteeringGeometry.FrontAngles(dref, A, L, tk);
                // Oracle in cot form: 100 % Ackermann satisfies cot δ_out − cot δ_in = t_k / L about the reference radius.
                double cot = 1 / Math.Tan(Math.Abs(dref));
                double inn = Math.Atan(1 / (cot - tk / (2 * L))), outr = Math.Atan(1 / (cot + tk / (2 * L)));
                double eIn = Math.Abs(dref) + A * (inn - Math.Abs(dref)), eOut = Math.Abs(dref) + A * (outr - Math.Abs(dref));
                double eL = dref > 0 ? eIn : -eOut, eR = dref > 0 ? eOut : -eIn;
                output.WriteLine($"A {A,5}, delta_ref {dref,6}: FL {l / Deg,8:F4} FR {r / Deg,8:F4} deg (oracle {eL / Deg,8:F4} {eR / Deg,8:F4})");
                Assert.Equal(eL, l, 12); Assert.Equal(eR, r, 12);
                if (A == 1) Assert.Equal(tk / L, 1 / Math.Tan(Math.Abs(dref > 0 ? r : l)) - 1 / Math.Tan(Math.Abs(dref > 0 ? l : r)), 12);
                if (A == 0) { Assert.Equal(dref, l); Assert.Equal(dref, r); }
                var (ml, mr) = SteeringGeometry.FrontAngles(-dref, A, L, tk); // mirror symmetry
                Assert.Equal(-l, mr); Assert.Equal(-r, ml);
            }
        Assert.Equal((0.0, 0.0), SteeringGeometry.FrontAngles(0, 1, L, tk));
        Assert.Equal((1e-10, 1e-10), SteeringGeometry.FrontAngles(1e-10, 1, L, tk)); // on-centre branch: exactly δ_ref
        // Inner-wheel stop: the rack stops when the inner wheel reaches its lock.
        var w = Vehicle.WheelAngles(Stock with { AckermannFraction = 1, InnerWheelLockRad = 0.5 }, 0.6);
        output.WriteLine($"A = 1, inner lock 0.5 rad, delta_ref 0.6: FL {w[0]:F9} FR {w[1]:F9} rad");
        Assert.Equal(0.5, w[0], 9);
        Assert.True(w[1] < 0.5 && w[1] > 0);
        // Stock (A = 0 ASSUMED, inner lock 37.7 deg above the 31.4 deg mean lock): today's angles at every command.
        foreach (double c in new[] { -1.0, -0.3, 0, 0.01, 1.0 })
            Assert.Equal([c * Stock.RoadWheelLockRad, c * Stock.RoadWheelLockRad, 0, 0], Vehicle.WheelAngles(Stock, c * Stock.RoadWheelLockRad));
        // The proposed nominal-at-lock A = 0.54 (ESTIMATED, steering_geometry.md §2.3) at the DB inner lock 37.7 deg.
        var nom = Stock with { AckermannFraction = 0.54 };
        double dr = SteeringGeometry.LimitReference(Stock.RoadWheelLockRad, 0.54, L, tk, Stock.InnerWheelLockRad);
        var (nl0, nr0) = SteeringGeometry.FrontAngles(dr, 0.54, L, tk);
        output.WriteLine($"A = 0.54 at full command (mean lock {Stock.RoadWheelLockRad / Deg:F1} deg): inner {nl0 / Deg:F2}, outer {nr0 / Deg:F2} deg (manual 37.70 / 32.10 +-3, RR-072)");
    }

    [Fact]
    public void TStg2_FullLock_TurningCircle_And_SlowFullLockYaw_Report()
    {
        foreach (double A in new[] { 0.0, 0.54, 1.0 })
        {
            var spec = Stock with { AckermannFraction = A };
            var v = TestCar.Make(spec); v.AutoClutch = true; v.Reset(0, 0, 0, 1.0, 1);
            var r = new List<double>(); var spd = new List<double>(); var pts = new List<(double X, double Y)>();
            for (int k = 0; k < 8 * 240; k++)
            {
                double sp = Speed(v);
                v.Tick(new DriverInputs { SteerCmd = 1, Throttle = Math.Clamp(5 * (1 - sp), 0, 1) }); // the T-NUM-9 slow-full-lock drive
                if (k > 4 * 240)
                {
                    r.Add(v.State.AngularVelocityB.Z); spd.Add(Speed(v));
                    var p = v.State.PositionE + v.State.OrientationEB.ToMatrix() * spec.Corners[1].PositionB;
                    pts.Add((p.X, p.Y));
                }
            }
            double delta = spec.RoadWheelLockRad, L = spec.WheelbaseM, b = spec.CgToRearAxleM;
            double rRear = L / Math.Tan(delta), rKin = spd.Average() / Math.Sqrt(rRear * rRear + b * b), err = (r.Average() - rKin) / rKin;
            double dia = 2 * FitCircle(pts), kin = 2 * SteeringGeometry.OuterWheelTurningRadiusM(spec, delta);
            output.WriteLine($"A = {A,4}: slow full lock {spd.Average():F3} m/s, yaw rate {r.Average():F4} vs kinematic bicycle {rKin:F4} rad/s ({err:P2}; T-NUM-9 bound 5 %); outer-front circle {dia:F2} m (no-slip geometry {kin:F2} m; RR-071 kerb-to-kerb 9.39 m, RR-076 wall-to-wall 10.4 m)");
            Assert.True(double.IsFinite(err) && dia > 6 && dia < 16);
        }
        output.WriteLine("Report only (ADR-034/KL-022): stock A stays 0 (ASSUMED) until the director decides; A is not chosen to pass T-NUM-9.");
    }

    /// <summary>Kåsa least-squares circle fit; returns the radius.</summary>
    private static double FitCircle(List<(double X, double Y)> p)
    {
        double mx = p.Average(q => q.X), my = p.Average(q => q.Y);
        double suu = 0, svv = 0, suv = 0, suuu = 0, svvv = 0, suvv = 0, svuu = 0;
        foreach (var (x, y) in p)
        {
            double u = x - mx, w = y - my;
            suu += u * u; svv += w * w; suv += u * w; suuu += u * u * u; svvv += w * w * w; suvv += u * w * w; svuu += w * u * u;
        }
        double det = suu * svv - suv * suv;
        double uc = (0.5 * (suuu + suvv) * svv - 0.5 * (svvv + svuu) * suv) / det;
        double vc = (0.5 * (svvv + svuu) * suu - 0.5 * (suuu + suvv) * suv) / det;
        return Math.Sqrt(uc * uc + vc * vc + (suu + svv) / p.Count);
    }

    [Fact]
    public void TStg3_CamberWithSteer_OracleSigns()
    {
        double nu = Stock.CasterRad, sigma = Stock.KingpinInclinationRad, d = 20 * Deg;
        double outer = SteeringGeometry.CamberWithSteerRad(nu, sigma, d, +1), inner = SteeringGeometry.CamberWithSteerRad(nu, sigma, d, -1); // left turn: right wheel outer
        double hOut = -Math.Sin(nu) * Math.Sin(d) + Math.Sin(sigma) * (1 - Math.Cos(d)), hIn = Math.Sin(nu) * Math.Sin(d) + Math.Sin(sigma) * (1 - Math.Cos(d));
        output.WriteLine($"caster {nu / Deg:F2} deg, KPI {sigma / Deg:F2} deg, 20 deg left steer: outer (FR) dc {outer / Deg:F3} deg, inner (FL) {inner / Deg:F3} deg (hand {hOut / Deg:F3} / {hIn / Deg:F3}); not wired while camber_v1 is gated");
        Assert.Equal(hOut, outer, 15); Assert.Equal(hIn, inner, 15);
        Assert.True(outer < 0 && inner > 0, "caster: outer wheel negative, inner positive");
        Assert.Equal(0.0, SteeringGeometry.CamberWithSteerRad(nu, sigma, 0, 1));
    }

    [Fact]
    public void TStg4_TrailAndScrubFromGeometry_HandCalcs()
    {
        double rl = Stock.Tyre.RollingRadiusM, nu = Stock.CasterRad, sigma = Stock.KingpinInclinationRad;
        double tm = SteeringGeometry.MechanicalTrailM(nu, rl);
        double hand = rl * Math.Tan(nu);
        double dwc = 0.089; // spindle offset ESTIMATED (steering_geometry.md §3.4, derived from the scrub estimate)
        double rs = SteeringGeometry.ScrubRadiusM(dwc, sigma, 0.300);
        var (dRs, dT) = SteeringGeometry.WheelOffsetChange(0.045 - 0.040); // OEM ET45 vs Cup ET40
        output.WriteLine($"trail R_l tan(nu) = {rl:F4} x tan({nu / Deg:F2} deg) = {tm * 1000:F2} mm (hand {hand * 1000:F2}); DB mechanical_trail {Stock.MechanicalTrailM * 1000:F1} mm (ESTIMATED, band 39-46 mm)");
        output.WriteLine($"scrub d_wc - R_l tan(sigma) = 0.089 - 0.300 x tan({sigma / Deg:F2} deg) = {rs * 1000:F2} mm; DB scrub_radius {Stock.ScrubRadiusM * 1000:F1} mm; ET45 instead of ET40: scrub {dRs * 1000:+0.0;-0.0} mm, track {dT * 1000:+0.0;-0.0} mm");
        Assert.Equal(hand, tm, 15);
        Assert.InRange(tm, 0.039, 0.046); // the DB value is this geometry within its band
        Assert.InRange(rs, 0.014, 0.016);
        Assert.Equal(-0.005, dRs, 15); Assert.Equal(-0.010, dT, 15);
    }

    [Fact]
    public void TStg5_Ackermann_Symmetry_Energy_DtConvergence_AngleKitExtremes()
    {
        var spec = Stock with { AckermannFraction = 0.54 };
        double left = StepSteerYaw(spec, 0.2, 10), right = StepSteerYaw(spec, -0.2, 10);
        output.WriteLine($"A = 0.54, steer 0.2 at 10 m/s: yaw left {left:F6}, right {right:F6} rad/s (sum {left + right:E2})");
        Assert.True(Math.Abs(left + right) < 1e-6 * Math.Abs(left));
        var e = EnergyResidual(spec, t => new DriverInputs { Throttle = t < 3 ? 0.6 : 0, Brake = t > 4 ? 0.3 : 0, SteerCmd = 0.6 }, speed: 8, gear: 1);
        output.WriteLine($"A = 0.54, 0.6 lock at 8 m/s: energy residual {e.Residual:F2} J of {e.Through:F0} J ({e.Residual / e.Through:P4})");
        Assert.True(Math.Abs(e.Residual) / e.Through <= 0.005);
        double y8 = StepSteerYaw(spec, 0.2, 10, 8), y16 = StepSteerYaw(spec, 0.2, 10, 16);
        output.WriteLine($"dt convergence: {y8:F6} vs {y16:F6} rad/s ({(y8 - y16) / y16:P4})");
        Assert.True(Math.Abs(y8 - y16) < 1e-3 * Math.Abs(y16));
        // The drift angle kit (65 deg class, steer_geometry_v1): full lock at walking pace and a flick at 15 m/s stay finite.
        var kit = G.Apply(G.ToBuild(G.DefaultSelection(Cup, GarageMode.Open)).WithComponent("steering", "steering.angle_kit_65_analogue")).Spec;
        var v = TestCar.Make(kit); v.AutoClutch = true; v.Reset(0, 0, 0, 2, 1);
        double maxW = 0;
        for (int k = 0; k < 6 * 240; k++) { v.Tick(Hold(v, 2, 1)); maxW = Math.Max(maxW, v.State.AngularVelocityB.Length); }
        var f = TestCar.Make(kit); f.AutoClutch = true; f.Reset(0, 0, 0, 15, 2);
        double maxF = 0;
        for (int k = 0; k < 6 * 240; k++) { f.Tick(new DriverInputs { SteerCmd = k < 240 ? 0 : (k / 120 % 2 == 0 ? 1 : -1), Throttle = 0.3 }); maxF = Math.Max(maxF, f.State.AngularVelocityB.Length); }
        output.WriteLine($"angle kit: lock {kit.RoadWheelLockRad / Deg:F1} deg, inner stop {kit.InnerWheelLockRad / Deg:F1} deg, ratio {kit.SteeringRatio:F2}; full lock 2 m/s max |omega| {maxW:F3}; lock-to-lock flicks at 15 m/s max |omega| {maxF:F3} rad/s, finite {double.IsFinite(Speed(f))}");
        Assert.True(double.IsFinite(Speed(v)) && double.IsFinite(Speed(f)) && maxW < 5 && maxF < 20);
    }

    [Fact]
    public void TStg6_RimTorque_Report()
    {
        foreach (double A in new[] { 0.0, 0.54 })
        {
            var v = TestCar.Make(Stock with { AckermannFraction = A }); v.AutoClutch = true; v.Reset(0, 0, 0, 20, 3);
            double peak = 0;
            for (int k = 0; k < 8 * 240; k++)
            {
                v.Tick(Hold(v, 20, Math.Min(0.35, 0.05 * k / 240.0)));
                peak = Math.Max(peak, Math.Abs(v.Diag.SteeringWheelTorqueNm));
            }
            output.WriteLine($"A = {A}: steer ramp to 0.35 at 20 m/s held, peak |rim torque| {peak:F2} N m (FFB full scale 20 N m; config/ffb unchanged)");
            Assert.True(double.IsFinite(peak));
        }
    }
}
