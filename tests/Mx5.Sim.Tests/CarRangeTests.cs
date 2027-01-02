using System;
using System.Linq;
using Mx5.Sim.Garage;
using Mx5.Sim.Headless;
using Mx5.Sim.Model;
using Mx5.Sim.Parameters;
using Xunit;
using Xunit.Abstractions;

namespace Mx5.Sim.Tests;

/// <summary>The cars for the other series (ADR-150): the published figures reach them, and what they do on the road is in the range reported for such cars.</summary>
public class CarRangeTests(ITestOutputHelper output)
{
    private const double Mph = 0.44704, Rpm = Math.PI / 30;
    private static readonly GarageService G = GarageService.LoadDefault();
    private static readonly string[] Cars = ["mini", "gti", "escort", "evo", "s15", "mustang", "gt3", "single", "sr5", "dmax", "mx5_na", "mx5_nb", "mx5_nc",
        "road_nd1_2016", "road_nd3_2024", "mx5_na94", "mx5_nb01", "mx5_nc09", "mx5_nc13", "s13", "s14", "s14k"];

    private static CarSpec Preset(string id)
    {
        var p = G.Presets.Single(p => p.Id == id);
        Assert.Empty(G.Check(p.Selection));
        return G.Apply(p.Selection).Spec;
    }

    /// <summary>Full throttle from rest with the automatic clutch. s to 60 mph, s to 100 mph, speed after <paramref name="seconds"/> [mph], quarter mile [s].</summary>
    private static (double T60, double T100, double End, double Quarter) Run(CarSpec s, double seconds)
    {
        var v = new Vehicle(s, TestCar.Settings) { AutoClutch = true };
        v.Reset(0, 0, 0, 0, 1);
        double t60 = double.NaN, t100 = double.NaN, quarter = double.NaN, wait = 0;
        const double dt = 1.0 / SimInfo.TickRateHz;
        for (double t = 0; t < seconds; t += dt)
        {
            wait -= dt;
            bool up = wait <= 0 && t > 0.5 && v.State.Gear < s.Drivetrain.GearRatios.Length && v.State.EngineSpeed > s.Engine.RevLimitRadS - 150 * Rpm;
            // Let the wheels hook up rather than shifting on wheelspin alone.
            if (up && v.State.Gear > 0 && v.State.VelocityE.Length < 0.80 * s.Engine.RevLimitRadS / (s.Drivetrain.GearRatios[v.State.Gear - 1] * s.Drivetrain.FinalDriveRatio) * s.TyreAt(2).RollingRadiusM) up = false;
            if (up) wait = 0.6;
            // A driver who feels for the grip: off the throttle as the driven wheels spin up.
            double u = v.State.VelocityE.X, slip = v.DrivenSpeed * s.TyreAt(2).RollingRadiusM - u;
            v.Tick(new DriverInputs { Throttle = Math.Clamp(1.6 - slip / Math.Max(1.6, 0.12 * u), 0.15, 1), GearUp = up });
            if (double.IsNaN(t60) && u > 60 * Mph) t60 = t;
            if (double.IsNaN(t100) && u > 100 * Mph) t100 = t;
            if (double.IsNaN(quarter) && v.State.PositionE.X > 402.336) quarter = t;
        }
        return (t60, t100, v.State.VelocityE.X / Mph, quarter);
    }

    /// <summary>Left alone in first gear at idle with the automatic clutch, a car on the level stays where it is.</summary>
    [Theory]
    [InlineData("mini_road")] [InlineData("mini_club")] [InlineData("gti_road")] [InlineData("gti_club")] [InlineData("escort_tarmac")] [InlineData("evo_road")] [InlineData("evo_cross")] [InlineData("s15_road")] [InlineData("s15_drift")]
    [InlineData("mustang_road")] [InlineData("mustang_drag")] [InlineData("gt3_cup")] [InlineData("hill_single")] [InlineData("cup_spec")] [InlineData("kart_sr5")] [InlineData("kart_dmax")] [InlineData("mx5_na_road")]
    public void AtIdle_TheEngineKeepsRunning_AndTheCarStays(string id)
    {
        var v = new Vehicle(Preset(id), TestCar.Settings) { AutoClutch = true };
        v.Reset(0, 0, 0, 0, 1);
        double top = 0;
        for (int i = 0; i < 1200; i++)
        {
            v.Tick(new DriverInputs());
            top = Math.Max(top, Math.Abs(v.State.VelocityE.X));
        }
        output.WriteLine($"{id}: top {top:F3} m/s, idles at {v.State.EngineSpeed / Rpm:F0} rpm");
        Assert.True(v.State.EngineSpeed > 0.75 * v.Spec.Engine.IdleSpeedRadS, $"the engine dies away: {v.State.EngineSpeed / Rpm:F0} rpm");
        Assert.True(top < 0.15, $"rolls at {top:F2} m/s");
    }

    /// <summary>The older MX-5s (ADR-155) have their own published sizes and, until their physics is made, everything else of the ND road car.</summary>
    [Theory]
    [InlineData("mx5_na_road", 2.265, 1.410, 1.430, 0.2888)]
    [InlineData("mx5_nb_road", 2.265, 1.415, 1.440, 0.2880)]
    [InlineData("mx5_nc_road", 2.330, 1.490, 1.495, 0.3079)]
    public void OlderMx5_HasItsOwnSizes_AndTheNdsNumbers(string id, double wheelbase, double front, double rear, double radius)
    {
        var s = Preset(id); var nd = Preset("road_stock");
        Assert.Equal(wheelbase, s.WheelbaseM, 3); Assert.Equal(front, s.TrackFrontM, 3); Assert.Equal(rear, s.TrackRearM, 3); Assert.Equal(radius, s.TyreAt(0).UnloadedRadiusM, 4);
        Assert.Equal(nd.MassKg, s.MassKg, 6); Assert.Equal(nd.Drivetrain.GearRatios, s.Drivetrain.GearRatios); Assert.Equal(nd.Engine.WotTorqueNm, s.Engine.WotTorqueNm); Assert.Equal(nd.TyreAt(0).MuY0, s.TyreAt(0).MuY0, 6);
        var r = Run(s, 20);
        var k = TyreManoeuvres.Skidpad(s, TestCar.Settings);
        output.WriteLine($"{id}: 0-60 {r.T60:F2} s, skidpad {k.MaxSteadyLatAccelG:F3} g, understeer {k.UndersteerGradientRadPerG * 180 / Math.PI:F2} deg/g");
        Assert.InRange(r.T60, 4.8, 7.2); Assert.InRange(k.MaxSteadyLatAccelG, 0.85, 1.05);
    }

    // Further years and models (ADR-156): own published sizes (RR-318 to RR-325), everything else of the car they are like.
    [Theory]
    [InlineData("road_2016", "road_stock", 0, 0, 0, 0)]
    [InlineData("road_2024", "road_stock", 0, 0, 0, 0)]
    [InlineData("mx5_na94_road", "mx5_na_road", 2.265, 1.410, 1.430, 0.2888)]
    [InlineData("mx5_nb01_road", "mx5_nb_road", 2.265, 1.405, 1.430, 0.2955)]
    [InlineData("mx5_nc09_road", "mx5_nc_road", 2.330, 1.490, 1.495, 0.3079)]
    [InlineData("mx5_nc13_road", "mx5_nc_road", 2.330, 1.490, 1.495, 0.3079)]
    [InlineData("s13_road", "s15_road", 2.475, 1.465, 1.460, 0.3075)]
    [InlineData("s14_road", "s15_road", 2.525, 1.480, 1.470, 0.3160)]
    [InlineData("s14k_road", "s15_road", 2.525, 1.480, 1.470, 0.3160)]
    public void AnotherYear_HasItsOwnSizes_AndTheNumbersAndPartsOfTheCarItIsLike(string id, string like, double wheelbase, double front, double rear, double radius)
    {
        var s = Preset(id); var from = Preset(like);
        if (wheelbase == 0) (wheelbase, front, rear, radius) = (from.WheelbaseM, from.TrackFrontM, from.TrackRearM, from.TyreAt(0).UnloadedRadiusM);
        Assert.Equal(wheelbase, s.WheelbaseM, 3); Assert.Equal(front, s.TrackFrontM, 3); Assert.Equal(rear, s.TrackRearM, 3); Assert.Equal(radius, s.TyreAt(0).UnloadedRadiusM, 4);
        Assert.Equal(from.MassKg, s.MassKg, 6); Assert.Equal(from.Drivetrain.GearRatios, s.Drivetrain.GearRatios); Assert.Equal(from.Engine.WotTorqueNm, s.Engine.WotTorqueNm); Assert.Equal(from.TyreAt(0).MuY0, s.TyreAt(0).MuY0, 6);
        string own = G.Preset(id).Selection.BaseId, other = G.Preset(like).Selection.BaseId;
        string[] Offered(string b) => G.CategoriesFor(b, GarageMode.Open).SelectMany(c => c.Options.Select(o => $"{c.Id}={o.Id}{(o.IsDefaultOn(b) ? " standard" : "")}")).ToArray();
        Assert.Equal(Offered(other), Offered(own));
        Assert.True(Offered(own).Length > 50);
    }

    [Fact]
    public void EveryBuild_IsAllowed_AndIsOneOfTheCars()
    {
        foreach (var c in Cars) Assert.Contains(G.Presets, p => p.Selection.BaseId == c);
        foreach (var p in G.Presets.Where(p => Cars.Contains(p.Selection.BaseId))) Preset(p.Id);
    }

    // Reported: see docs/RESEARCH_REGISTER.md RR-300 to RR-308. The bands are wide because grip is an estimated class and the start is not a perfect one.
    [Theory]
    [InlineData("mini_road", 9.0, 12.5, 90, 102)]            // 10.5 to 11.2 s, 97 mph
    [InlineData("gti_road", 7.2, 9.2, 119, 133)]             // about 7.8 s, 128 mph
    [InlineData("escort_tarmac", 4.8, 7.2, 105, 135)]        // about 6.5 s
    [InlineData("evo_road", 4.3, 6.0, 140, 160)]             // 4.7 to 5.0 s, limited to 180 km/h on the road in Japan, about 150 mph without
    [InlineData("s15_road", 5.3, 7.2, 140, 165)]
    [InlineData("mustang_road", 4.0, 5.6, 155, 185)]         // 4.5 s; the real one is held at 155 mph
    [InlineData("gt3_cup", 2.9, 4.3, 160, 190)]
    [InlineData("hill_single", 2.0, 3.4, 150, 196)]          // 100 mph in under 4 s; 195 mph on the limiter
    public void Pace_IsInTheRangeReportedForTheCar(string id, double fast, double slow, double least, double most)
    {
        var s = Preset(id);
        var r = Run(s, 75);
        output.WriteLine($"{id}: {s.MassKg:F0} kg, front {100 * s.CgToRearAxleM / s.WheelbaseM:F0} %, 0-60 {r.T60:F2} s, 0-100 {r.T100:F2} s, quarter {r.Quarter:F2} s, {r.End:F0} mph");
        Assert.InRange(r.T60, fast, slow);
        Assert.InRange(r.End, least, most);
    }

    [Theory]
    [InlineData("mini_road", "mini_club")]
    [InlineData("gti_road", "gti_club")]
    [InlineData("evo_road", "evo_street")]
    [InlineData("evo_road", "evo_cross")]
    [InlineData("s15_road", "s15_street")]
    [InlineData("s15_street", "s15_drift")]
    [InlineData("mustang_road", "mustang_drag")]
    public void TunedBuild_IsQuickerThanTheCarItCameFrom(string slow, string fast)
    {
        var a = Run(Preset(slow), 30); var b = Run(Preset(fast), 30);
        output.WriteLine($"{slow} quarter {a.Quarter:F2} s, 0-60 {a.T60:F2}; {fast} {b.Quarter:F2} s, {b.T60:F2}, end {b.End:F0} mph");
        Assert.True(b.Quarter < a.Quarter);
    }

    [Theory]
    [InlineData("mini_road", 0.80, 1.12)]
    [InlineData("gti_road", 0.80, 1.12)]
    [InlineData("escort_tarmac", 0.90, 1.25)]
    [InlineData("evo_road", 0.85, 1.12)]
    [InlineData("s15_road", 0.85, 1.12)]
    [InlineData("mustang_road", 0.85, 1.15)]
    [InlineData("gt3_cup", 1.10, 1.50)]
    [InlineData("hill_single", 1.25, 2.0)]
    [InlineData("kart_sr5", 1.0, 1.5)]
    [InlineData("kart_dmax", 1.4, 2.2)]
    public void Cornering_IsSane_AndTheFrontGivesUpFirst(string id, double least, double most)
    {
        var s = Preset(id);
        var k = TyreManoeuvres.Skidpad(s, TestCar.Settings);
        var st = TyreManoeuvres.Stop(s, TestCar.Settings);
        output.WriteLine($"{id}: skidpad {k.MaxSteadyLatAccelG:F3} g, understeer {k.UndersteerGradientRadPerG * 180 / Math.PI:F2} deg/g; 60-0 mph {st.DistanceM:F1} m");
        Assert.InRange(k.MaxSteadyLatAccelG, least, most);
        Assert.True(k.UndersteerGradientRadPerG > -0.012);
        Assert.InRange(st.DistanceM, 18, id.StartsWith("kart") ? 70 : 48);        // karts brake with the rear wheels only
    }

    /// <summary>The karts of Daytona Milton Keynes (ADR-270): published top speeds 50 and 70 mph (RR-330, RR-331).</summary>
    [Theory]
    [InlineData("kart_sr5", 46, 54)]
    [InlineData("kart_dmax", 65, 75)]
    public void Kart_ReachesItsPublishedSpeed(string id, double least, double most)
    {
        var s = Preset(id);
        var v = new Vehicle(s, TestCar.Settings);          // no driver aid: the centrifugal clutch works by itself
        v.Reset(0, 0, 0, 0, 1);
        double t30 = double.NaN, t40 = double.NaN;
        for (int i = 0; i < 40 * SimInfo.TickRateHz; i++)
        {
            v.Tick(new DriverInputs { Throttle = 1 });
            double mph = v.State.VelocityE.X / Mph;
            if (double.IsNaN(t30) && mph > 30) t30 = (double)i / SimInfo.TickRateHz;
            if (double.IsNaN(t40) && mph > 40) t40 = (double)i / SimInfo.TickRateHz;
        }
        output.WriteLine($"{id}: {s.MassKg:F0} kg, 0-30 mph {t30:F2} s, 0-40 {t40:F2} s, {v.State.VelocityE.X / Mph:F1} mph at {v.State.EngineSpeed / Rpm:F0} rpm");
        Assert.InRange(v.State.VelocityE.X / Mph, least, most);
    }

    /// <summary>A kart has to turn on its solid axle: it does, by taking the load off the inner rear wheel.</summary>
    [Theory]
    [InlineData("kart_sr5")]
    [InlineData("kart_dmax")]
    public void Kart_TurnsOnItsSolidAxle(string id)
    {
        var s = Preset(id);
        Assert.Equal(DiffType.Spool, s.Drivetrain.DiffType);
        Assert.Equal(0, s.BrakeTorqueMaxNm[0]);
        foreach (double speed in new[] { 6.0, 10.0, 16.0 })
        {
            double best = 0;
            foreach (double steer in new[] { 0.15, 0.3, 0.5, 0.8 })
            {
                var v = new Vehicle(s, TestCar.Settings);
                v.Reset(0, 0, 0, speed, 1);
                double ay = 0; int n = 0;
                for (int i = 0; i < 3 * SimInfo.TickRateHz; i++)
                {
                    v.Tick(new DriverInputs { SteerCmd = Math.Min(steer, i / 60.0 * steer), Throttle = Math.Clamp(0.3 + 0.5 * (speed - v.State.VelocityE.Length), 0, 1) });
                    if (i > 2 * SimInfo.TickRateHz) { ay += Math.Abs(v.State.AngularVelocityB.Z) * v.State.VelocityE.Length / 9.80665; n++; }
                }
                output.WriteLine($"{id} {speed} m/s steer {steer}: {ay / n:F2} g at {v.State.VelocityE.Length:F1} m/s, rear loads {v.Diag.NormalLoad[2]:F0} {v.Diag.NormalLoad[3]:F0}");
                best = Math.Max(best, ay / n);
            }
            Assert.True(best > (speed < 8 ? 0.6 : 0.9), $"{id} at {speed} m/s reaches only {best:F2} g");
        }
    }

    /// <summary>A gamepad's full stick (the angle SimVehicleAdapter.PadSteerRange gives a kart) turns hard and does not spin it.</summary>
    [Theory]
    [InlineData("kart_sr5", 8)]
    [InlineData("kart_sr5", 12)]
    [InlineData("kart_sr5", 10)]
    [InlineData("kart_sr5", 15)]
    [InlineData("kart_dmax", 11)]
    [InlineData("kart_sr5", 18)]
    [InlineData("kart_dmax", 8)]
    [InlineData("kart_dmax", 14)]
    [InlineData("kart_dmax", 22)]
    public void Kart_TakesFullStick(string id, double speed)
    {
        var s = Preset(id);
        var v = new Vehicle(s, TestCar.Settings);
        v.Reset(0, 0, 0, speed, 1);
        double most = 0, slide = 0;
        for (int i = 0; i < 2 * SimInfo.TickRateHz; i++)
        {
            double u = Math.Max(v.State.VelocityE.Length, 3);
            double share = Math.Min((0.2 * v.TyreAt(0).Spec.SlipAngleAtPeakRad + 0.7 * Math.Atan(s.WheelbaseM * 9.81 * v.TyreAt(0).Spec.MuY0 / (u * u))) / s.RoadWheelLockRad, 1);
            v.Tick(new DriverInputs { SteerCmd = share * Math.Min(i / 36.0, 1), Throttle = Math.Clamp(0.3 + 0.5 * (speed - u), 0, 1) });
            var body = v.State.OrientationEB.ToMatrix().Transposed() * v.State.VelocityE;
            most = Math.Max(most, Math.Abs(v.State.AngularVelocityB.Z) * u / 9.80665);
            slide = Math.Max(slide, Math.Abs(Math.Atan2(body.Y, body.X)) * 180 / Math.PI);
        }
        output.WriteLine($"{id} {speed} m/s, full stick: up to {most:F2} g, slides {slide:F0} deg");
        Assert.InRange(slide, 0, 15);
        Assert.True(most > 0.8, $"only {most:F2} g");
    }

    [Fact]
    public void WithoutAbs_TheFrontWheelsLockFirst()
    {
        foreach (string id in new[] { "mini_road", "gti_road", "escort_tarmac", "gt3_cup", "hill_single" })
        {
            var s = Preset(id);
            string first = "none";
            for (double brake = 0.4; brake <= 1.0 && first == "none"; brake += 0.02)
            {
                var v = new Vehicle(s, TestCar.Settings) { AutoClutch = false };
                v.Reset(0, 0, 0, 25, 3);
                for (int i = 0; i < 240; i++)
                {
                    v.Tick(new DriverInputs { Brake = Math.Min(brake, i / 60.0), Clutch = 1 });
                    double u = v.State.VelocityE.X;
                    if (u < 5) break;
                    double f = Math.Min(v.State.WheelSpin[0], v.State.WheelSpin[1]) * s.TyreAt(0).RollingRadiusM, r = Math.Min(v.State.WheelSpin[2], v.State.WheelSpin[3]) * s.TyreAt(2).RollingRadiusM;
                    if (Math.Min(f, r) > 0.3 * u) continue;
                    first = f < r ? "front" : "rear";
                    output.WriteLine($"{id}: first lock at {brake:F2} of the pedal: {first}");
                    break;
                }
            }
            Assert.Equal("front", first);
        }
    }

    [Fact]
    public void DrivenWheels_AndRearTyreSizes_ReachTheCar()
    {
        Assert.Equal(DriveLayout.Front, Preset("mini_road").Drivetrain.Layout);
        Assert.Equal(DriveLayout.Front, Preset("gti_road").Drivetrain.Layout);
        Assert.Equal(DriveLayout.All, Preset("evo_road").Drivetrain.Layout);
        Assert.Equal(DriveLayout.Rear, Preset("s15_road").Drivetrain.Layout);
        var gt3 = Preset("gt3_cup");
        Assert.True(gt3.TyreAt(2).UnloadedRadiusM > gt3.TyreAt(0).UnloadedRadiusM);
        Assert.True(gt3.TyreAt(2).MuY0 > gt3.TyreAt(0).MuY0);   // wider: the same rubber loses less under load
        // Fitting another compound keeps the rear size.
        var drag = Preset("mustang_drag");
        Assert.Equal(Preset("mustang_road").TyreAt(2).UnloadedRadiusM, drag.TyreAt(2).UnloadedRadiusM);
        Assert.True(drag.TyreAt(2).MuX0 > Preset("mustang_road").TyreAt(2).MuX0);
        Assert.True(Preset("hill_single").Aero.LiftAreaRearM2 > 2);
    }
}
