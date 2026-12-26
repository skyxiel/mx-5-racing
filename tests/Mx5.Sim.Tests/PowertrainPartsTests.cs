using System;
using System.Linq;
using Mx5.Sim.Garage;
using Mx5.Sim.Headless;
using Mx5.Sim.Model;
using Mx5.Sim.Parameters;
using Mx5.Sim.Powertrain;
using Xunit;
using Xunit.Abstractions;

namespace Mx5.Sim.Tests;

/// <summary>Engine curves (PHYSICS_MODEL §7.10), gear sets (§7.11), clutch and flywheel (§7.12). Every test prints what it measures.</summary>
public class PowertrainPartsTests(ITestOutputHelper output)
{
    private const string Cup = "cup_2026", Road = "road_nd2_club";
    private static readonly Lazy<GarageService> Service = new(() => GarageService.LoadDefault());
    private static GarageService G => Service.Value;
    private static CarSpec Stock => TestCar.Spec;
    private static GarageResult Fit(string baseId, params string[] components) =>
        G.Apply(components.Aggregate(G.ToBuild(G.DefaultSelection(baseId, GarageMode.Open)), (b, c) => b.WithComponent(G.Components.Single(k => k.Id == c).Slots[0], c)));
    private const double Rpm = Math.PI / 30;

    // ================================================================ 7.10 engine curves

    [Fact]
    public void TModEng1_RatioCurve_MultipliesTheTable_AtEveryKnot()
    {
        var s = Fit(Cup, "intake_exhaust.catback_tune_class").Spec.Engine;
        var (e0, e1) = (new EngineModel(Stock.Engine), new EngineModel(s));
        foreach (double w in s.WotSpeedRadS) Assert.Equal(1.048 * e0.Wot(w).T, e1.Wot(w).T, 9);
        output.WriteLine($"cat-back: peak {Stock.Engine.WotTorqueNm.Max():F2} -> {s.WotTorqueNm.Max():F2} N m, {s.WotSpeedRadS.Length} knots, x1.048 at every knot");

        // A shaped ratio curve with knots between the table's own: exact on the union of knots, untouched where the ratio is 1.
        var g = new EngineCurve("ratio", [3000 * Rpm, 4100 * Rpm, 5200 * Rpm], [1.0, 1.1, 1.0]);
        var c = PowertrainParts.Compose(Stock.Engine, g);
        var m = new EngineModel(c);
        Assert.Equal(e0.Wot(4100 * Rpm).T * 1.1, m.Wot(4100 * Rpm).T, 9);
        foreach (double r in new[] { 1000.0, 2500, 3000, 5200, 6000, 7500 }) Assert.Equal(e0.Wot(r * Rpm).T, m.Wot(r * Rpm).T, 9);
        output.WriteLine($"shaped curve: {Stock.Engine.WotSpeedRadS.Length} -> {c.WotSpeedRadS.Length} knots; 4100 rpm {e0.Wot(4100 * Rpm).T:F2} -> {m.Wot(4100 * Rpm).T:F2} N m");
    }

    [Fact]
    public void Turbo_MeetsBothPublishedPoints_AndExceedsNeither()
    {
        foreach (string b in new[] { Cup, Road })
        {
            var r = Fit(b, "engine.bbr_turbo_stage1_class");
            var e = new EngineModel(r.Spec.Engine);
            var sweep = Enumerable.Range(900, 6101).Select(n => (Rpm: (double)n, T: e.Wot(n * Rpm).T)).ToArray();
            var pt = sweep.MaxBy(x => x.T); var pp = sweep.MaxBy(x => x.T * x.Rpm);
            output.WriteLine($"{b}: peak torque {pt.T:F1} N m at {pt.Rpm} rpm (published 301 at 4900); peak power {pp.T * pp.Rpm * Rpm / 745.699872:F1} bhp at {pp.Rpm} rpm (published 254 at 7000)");
            Assert.Equal(222 * 1.3558179483, pt.T, 2); Assert.Equal(4900, pt.Rpm);
            Assert.InRange(pp.T * pp.Rpm * Rpm / 745.699872, 253.9, 254.1);
            Assert.Equal(7000, pp.Rpm);
            Assert.Equal(7000 * Rpm, r.Spec.Engine.RevLimitRadS, 9);
            // BBR: the standard clutch takes up to 240 lb-ft; 222 is inside that and inside our ASSUMED 307 N m.
            Assert.Empty(r.Warnings);
            Assert.Contains("clutch slips", PowertrainParts.ClutchShortfall(r.Spec with { Drivetrain = r.Spec.Drivetrain with { ClutchCapacityNm = 250 } }));
        }
        Assert.Empty(G.Apply(G.DefaultSelection(Cup, GarageMode.Cup)).Warnings);
    }

    [Fact]
    public void TEng2_FourthGearPull_LogsTheComposedTable()
    {
        foreach (string part in new[] { "intake_exhaust.catback_tune_class", "engine.bbr_turbo_stage1_class" })
        {
            var s = Fit(Cup, part, "clutch.act_hd_race_class").Spec;
            var table = new EngineModel(s.Engine);
            double i = s.Drivetrain.OverallRatio(4);
            var v = TestCar.Make(s); v.Reset(0, 0, 0, 2500 * Rpm / i * s.Tyre.RollingRadiusM, 4);
            double worst = 0; int n = 0; double next = 3000;
            for (int k = 0; k < 40 * 240 && v.State.EngineSpeed < Math.Min(7300 * Rpm, s.Engine.RevLimitRadS - 100 * Rpm); k++)
            {
                double w0 = v.State.EngineSpeed;
                v.Tick(new DriverInputs { Throttle = 1 });
                if (k < 240) continue; // throttle lag
                double err = Math.Abs(v.Diag.EngineTorque - table.Wot(0.5 * (w0 + v.State.EngineSpeed)).T);
                worst = Math.Max(worst, err); n++;
                if (v.State.EngineSpeed / Rpm >= next) { output.WriteLine($"  {part} {v.State.EngineSpeed / Rpm:F0} rpm: logged {v.Diag.EngineTorque:F2}, table {table.Wot(v.State.EngineSpeed).T:F2} N m"); next += 1000; }
            }
            output.WriteLine($"{part}: {n} ticks, worst difference {worst:F3} N m, end {v.State.EngineSpeed / Rpm:F0} rpm");
            Assert.True(n > 200 && v.State.EngineSpeed >= Math.Min(7300 * Rpm, s.Engine.RevLimitRadS - 100 * Rpm));
            Assert.InRange(worst, 0, 0.5);
        }
    }

    // ================================================================ 7.11 gear sets

    [Fact]
    public void GearSets_CopyTheReferenceCarExactly_AndMustFall()
    {
        var road = G.Apply(G.DefaultSelection(Road, GarageMode.Open)).Spec.Drivetrain;
        var a = Fit(Cup, "gearbox.road_6mt", "gearbox.final_drive_2866").Spec.Drivetrain;
        var b = Fit(Road, "gearbox.sadev_6_sequential", "gearbox.final_drive_3455").Spec.Drivetrain;
        output.WriteLine($"Cup car with road box: [{string.Join(", ", a.GearRatios)}] x {a.FinalDriveRatio}, shift {a.ShiftTimeUpS} s; road car with SADEV: [{string.Join(", ", b.GearRatios)}] x {b.FinalDriveRatio}, shift {b.ShiftTimeUpS} s");
        Assert.Equal(road.GearRatios, a.GearRatios); Assert.Equal(road.FinalDriveRatio, a.FinalDriveRatio); Assert.Equal(road.ShiftTimeUpS, a.ShiftTimeUpS);
        Assert.Equal(Stock.Drivetrain.GearRatios, b.GearRatios); Assert.Equal(Stock.Drivetrain.FinalDriveRatio, b.FinalDriveRatio);
        Assert.Throws<FormatException>((Action)(() => (Stock with { Drivetrain = Stock.Drivetrain with { GearRatios = [2.0, 2.1, 1.5] } }).Validate()));
    }

    [Fact]
    public void TGear1_SpeedInGear_IsSetByTheRevLimit()
    {
        foreach (var (name, s) in new[] { ("stock Cup", Stock), ("road box", Fit(Cup, "gearbox.road_6mt").Spec), ("road box + 2.866", Fit(Cup, "gearbox.road_6mt", "gearbox.final_drive_2866").Spec) })
            foreach (int gear in new[] { 2, 3 })
            {
                double theory = s.Engine.RevLimitRadS * s.Tyre.RollingRadiusM / s.Drivetrain.OverallRatio(gear);
                var v = TestCar.Make(s); v.Reset(0, 0, 0, 0.7 * theory, gear);
                double max = 0;
                for (int k = 0; k < 14 * 240; k++) { v.Tick(new DriverInputs { Throttle = 1 }); max = Math.Max(max, v.State.VelocityE.Length); }
                output.WriteLine($"{name}, gear {gear}: {max:F2} m/s in the sim, {theory:F2} from the ratio ({100 * (max / theory - 1):F2} %)");
                Assert.InRange(max / theory, 0.96, 1.005); // driven-wheel slip keeps it just below
            }
    }

    [Fact]
    public void TGear2_ZeroToHundred_MovesTheWayTheHandCalculationSays()
    {
        double Sim(CarSpec s)
        {
            var v = TestCar.Make(s); v.AutoClutch = true; v.Reset(0, 0, 0, 0, 1);
            double limit = s.Engine.RevLimitRadS - 60 * Rpm; int hold = 0;
            for (int k = 0; k < 20 * 240; k++)
            {
                bool up = hold == 0 && v.State.EngineSpeed > limit && v.State.VelocityE.Length > 0.9 * limit * s.Tyre.RollingRadiusM / s.Drivetrain.OverallRatio(Math.Max(1, v.State.Gear));
                hold = up ? 120 : Math.Max(0, hold - 1);
                v.Tick(new DriverInputs { Throttle = 1, GearUp = up });
                if (v.State.VelocityE.Length >= 100 / 3.6) return (k + 1) / 240.0;
            }
            return double.NaN;
        }
        double Hand(CarSpec s) => PointMassLaunch.FromSpec(s, true, s.Aero.DragAreaM2).Run(4000).TimeToSpeed(100 / 3.6);
        var tall = Fit(Cup, "gearbox.final_drive_2866").Spec;
        var turbo = Fit(Cup, "engine.bbr_turbo_stage1_class", "clutch.act_hd_race_class").Spec;
        double s0 = Sim(Stock), h0 = Hand(Stock);
        output.WriteLine($"0-100 km/h, stock: sim {s0:F2} s, hand {h0:F2} s");
        foreach (var (name, s, sign) in new[] { ("final drive 2.866", tall, +1), ("turbo", turbo, -1) })
        {
            double s1 = Sim(s), h1 = Hand(s);
            output.WriteLine($"  {name}: sim {s1:F2} s ({s1 - s0:+0.00;-0.00}), hand {h1:F2} s ({h1 - h0:+0.00;-0.00})");
            Assert.Equal(sign, Math.Sign(h1 - h0));
            Assert.Equal(sign, Math.Sign(s1 - s0));
        }
    }

    // ================================================================ 7.12 clutch and flywheel

    [Fact]
    public void TClu1_FreeRev_FollowsTorqueOverInertia()
    {
        // Same engine, 0.03 kg m² less flywheel inertia (a test value: no flywheel is offered, the stock mass is not published).
        foreach (double dI in new[] { 0.0, -0.03 })
        {
            var s = Stock with { Engine = Stock.Engine with { InertiaKgM2 = Stock.Engine.InertiaKgM2 + dI } };
            var v = TestCar.Make(s); v.Reset(0, 0, 0, 0, 0);
            for (int k = 0; k < 240; k++) v.Tick(new DriverInputs { Brake = 1 });
            double w0 = 0, t0 = 0, w1 = 0, t1 = 0, work = 0;
            for (int k = 0; k < 480 && w1 == 0; k++)
            {
                v.Tick(new DriverInputs { Brake = 1, Throttle = 1 });
                double w = v.State.EngineSpeed, t = (k + 1) / 240.0;
                if (w0 == 0) { if (w > 3500 * Rpm) (w0, t0) = (w, t); }
                else { work += v.Diag.EngineTorque / 240.0; if (w > 6500 * Rpm) (w1, t1) = (w, t); }
            }
            double rate = (w1 - w0) / (t1 - t0), theory = work / (t1 - t0) / s.Engine.InertiaKgM2;
            output.WriteLine($"I_e {s.Engine.InertiaKgM2:F3} kg m²: 3500-6500 rpm in {t1 - t0:F3} s, {rate:F0} rad/s², mean T/I {theory:F0}");
            Assert.InRange(rate / theory, 0.98, 1.02);
        }
    }

    [Fact]
    public void TClu2_UnderCapacity_Slips_AndAnUpratedClutchHolds()
    {
        (double Slip, double Tmax) Pull(CarSpec s)
        {
            double i = s.Drivetrain.OverallRatio(5);
            var v = TestCar.Make(s); v.Reset(0, 0, 0, 3000 * Rpm / i * s.Tyre.RollingRadiusM, 5);
            double slip = 0, tc = 0;
            for (int k = 0; k < 3 * 240; k++)
            {
                v.Tick(new DriverInputs { Throttle = 1 });
                double wheel = 0.5 * (v.State.WheelSpin[2] + v.State.WheelSpin[3]) * i;
                if (k > 120) { slip = Math.Max(slip, Math.Abs(v.State.EngineSpeed - wheel)); tc = Math.Max(tc, Math.Abs(v.Diag.ClutchTorque)); }
            }
            return (slip, tc);
        }
        const double WeakNm = 250; // test value below the turbo's 301 N m, not a part
        var turbo = Fit(Cup, "engine.bbr_turbo_stage1_class").Spec;
        var weak = Pull(turbo with { Drivetrain = turbo.Drivetrain with { ClutchCapacityNm = WeakNm } });
        var strong = Pull(Fit(Cup, "engine.bbr_turbo_stage1_class", "clutch.act_hd_street_class").Spec);
        output.WriteLine($"turbo, weak clutch: slip {weak.Slip / Rpm:F0} rpm, clutch torque {weak.Tmax:F1} N m (capacity {WeakNm:F0})");
        output.WriteLine($"turbo, uprated clutch: slip {strong.Slip / Rpm:F3} rpm, clutch torque {strong.Tmax:F1} N m");
        Assert.True(weak.Slip / Rpm > 20);
        Assert.InRange(weak.Tmax, 0, WeakNm + 1e-6);
        Assert.True(strong.Slip / Rpm < 0.1);
    }
}
