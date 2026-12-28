using System;
using System.Linq;
using Mx5.Sim.Garage;
using Mx5.Sim.Headless;
using Mx5.Sim.Model;
using Mx5.Sim.Parameters;
using Xunit;
using Xunit.Abstractions;

namespace Mx5.Sim.Tests;

/// <summary>The Caterham Seven 420R as a second car (ADR-056): data as published, and what the model makes of it.</summary>
public class CaterhamTests(ITestOutputHelper output)
{
    private const string Seven = "caterham_420r";
    private const double Mph = 0.44704, Rpm = Math.PI / 30;
    private static CarSpec S => RoadTestValidationTests.Spec(Seven);

    [Fact]
    public void TSev1_MakersFigures_ReachTheCar()
    {
        var s = S;
        Assert.Equal(2.225, s.WheelbaseM, 9);
        Assert.Equal(1.336, s.TrackFrontM, 9);
        Assert.Equal([3.14, 1.89, 1.33, 1.00, 0.81], s.Drivetrain.GearRatios);
        Assert.Equal(3.37, s.Drivetrain.ReverseGearRatio);
        Assert.Equal(3.91, s.Drivetrain.FinalDriveRatio);
        Assert.Equal(7600 * Rpm, s.Engine.RevLimitRadS, 6);
        Assert.False(s.AbsEnabled);
        Assert.False(s.EbdEnabled);
        // The torque table goes through both published points and has its two peaks there.
        var w = s.Engine.WotSpeedRadS.Zip(s.Engine.WotTorqueNm).ToArray();
        var tq = w.MaxBy(k => k.Second);
        var pw = w.MaxBy(k => k.First * k.Second);
        Assert.Equal((6300.0, 203.4), (Math.Round(tq.First / Rpm), tq.Second));
        Assert.Equal(7600, pw.First / Rpm, 6);
        Assert.Equal(210, pw.First * pw.Second / 745.7, 0.5);
        output.WriteLine($"mass {s.MassKg:F1} kg, front {100 * s.CgToRearAxleM / s.WheelbaseM:F1} %, wheel rates {s.Corners[0].WheelRateNPerM:F0}/{s.Corners[2].WheelRateNPerM:F0} N/m, "
            + $"ride {Math.Sqrt(s.Corners[0].WheelRateNPerM * 9.81 / s.Corners[0].StaticLoadN) / 2 / Math.PI:F2}/{Math.Sqrt(s.Corners[2].WheelRateNPerM * 9.81 / s.Corners[2].StaticLoadN) / 2 / Math.PI:F2} Hz");
    }

    /// <summary>Claims: 0-60 mph 3.8 s, 0-100 mph 10.3 s. Not fitted to; the band is wide because the tyre is an estimated class.</summary>
    [Fact]
    public void TSev2_Acceleration_NearTheClaims()
    {
        var sc = RoadTestValidationTests.LoadScenario("seven_0_100.json");
        var r = RoadTestSuite.Run(sc, S, TestCar.Settings);
        foreach (var x in r.Runs)
            output.WriteLine($"{x.Label,-24} 0-60 {x.TimeToSpeed(60 * Mph):F2} s (rollout {x.TimeToSpeedWithRollout(60 * Mph, 0.3048):F2}), 0-100 {x.TimeToSpeed(100 * Mph):F2} s");
        Assert.InRange(r.Best.TimeToSpeed(60 * Mph), 3.3, 4.8);
        Assert.InRange(r.Best.TimeToSpeed(100 * Mph), 9.0, 12.0);
    }

    [Fact]
    public void TSev3_TopSpeed_MatchesTheFigureTheDragCameFrom()
    {
        var r = RoadTestSuite.Run(RoadTestValidationTests.LoadScenario("seven_top_speed.json"), S, TestCar.Settings).Best;
        output.WriteLine($"top speed {r.FinalSpeed / Mph:F1} mph after {r.FinalT:F0} s, gear {r.Samples[^1].Gear}, {r.Samples[^1].Rpm:F0} rpm");
        Assert.InRange(r.FinalSpeed / Mph, 134.5, 137.5);
        Assert.Equal(5, r.Samples[^1].Gear);
    }

    [Fact]
    public void TSev4_CorneringAndStop_AreSane()
    {
        var k = TyreManoeuvres.Skidpad(S, TestCar.Settings);
        var st = TyreManoeuvres.Stop(S, TestCar.Settings);
        output.WriteLine($"skidpad {k.MaxSteadyLatAccelG:F3} g, understeer {k.UndersteerGradientRadPerG * 180 / Math.PI:F2} deg/g; 60-0 mph {st.DistanceM:F1} m, {st.MeanDecelG:F2} g, no ABS");
        Assert.InRange(k.MaxSteadyLatAccelG, 0.95, 1.35);
        Assert.True(k.UndersteerGradientRadPerG > -0.01);
        Assert.InRange(st.DistanceM, 25, 45);
    }

    /// <summary>No ABS and no electronic balance: at the pedal force that first locks a wheel, it must be a front one.</summary>
    [Fact]
    public void TSev5_FrontWheelsLockFirst()
    {
        for (double brake = 0.4; brake <= 1.0; brake += 0.02)
        {
            var v = new Vehicle(S, TestCar.Settings) { AutoClutch = false };
            v.Reset(0, 0, 0, 30, 4);
            for (int i = 0; i < 240; i++)
            {
                v.Tick(new DriverInputs { Brake = Math.Min(brake, i / 60.0), Clutch = 1 });
                double u = v.State.VelocityE.X;
                if (u < 5) break;
                double f = Math.Min(v.State.WheelSpin[0], v.State.WheelSpin[1]), r = Math.Min(v.State.WheelSpin[2], v.State.WheelSpin[3]);
                if (Math.Min(f, r) * S.Tyre.RollingRadiusM > 0.3 * u) continue;
                output.WriteLine($"first lock at {brake:F2} of the pedal: {(f < r ? "front" : "rear")}");
                Assert.True(f < r);
                return;
            }
        }
        Assert.Fail("full brake never locks a wheel");
    }

    [Fact]
    public void TSev6_NoMazdaPartFitsTheSeven()
    {
        var g = GarageService.LoadDefault();
        foreach (var o in g.Categories.SelectMany(c => c.Options).Where(o => o.Component != null && o.OfferedFor(Seven, GarageMode.Open)))
            Assert.Contains("seven", o.Component!.Id);
    }

    // ------------------------------------------------------------ parts (ADR-058)

    private static readonly GarageService G = GarageService.LoadDefault();
    private static GarageSelection Preset(string id) => G.Presets.Single(p => p.Selection.BaseId == Seven && p.Id == id).Selection;
    private static GarageSelection With(params (string Slot, string Part)[] p) =>
        p.Aggregate(G.DefaultSelection(Seven, GarageMode.Open), (s, x) => s.With(x.Slot, x.Part));
    private static CarSpec Spec(GarageSelection s)
    {
        Assert.Empty(G.Check(s));
        return G.Apply(s).Spec;
    }

    /// <summary>The Seven has something to choose on every kind of shelf the road MX-5 has, except cooling (no heat model) and springs that do not exist.</summary>
    [Fact]
    public void TSev7_EveryShelf_HasSevenParts()
    {
        var shelves = G.Components.Where(c => c.Bases.Contains(Seven)).GroupBy(c => c.Category).ToDictionary(k => k.Key, k => k.Count());
        output.WriteLine(string.Join(", ", shelves.OrderBy(k => k.Key).Select(k => $"{k.Key} {k.Value}")) + $": {shelves.Values.Sum()} parts");
        foreach (var c in new[] { "engine", "intake_exhaust", "clutch", "gearbox", "differential", "steering", "brakes", "suspension", "wheels", "tyres", "aerodynamics", "chassis", "weight_reduction" })
            Assert.True(shelves.ContainsKey(c), c);
        Assert.True(shelves.Values.Sum() >= 45);
    }

    [Theory]
    [InlineData("engine.seven_360", 180, 143, 7600)]
    [InlineData("engine.seven_480", 237, 152, 8500)]
    [InlineData("engine.seven_620", 310, 220, 7800)]
    public void TSev8_Engines_ReachTheMakersPeaks(string id, double hp, double lbft, double limit)
    {
        var e = Spec(With(("engine", id))).Engine;
        var w = e.WotSpeedRadS.Zip(e.WotTorqueNm).Where(k => k.First <= limit * Rpm + 1e-6).ToArray();
        Assert.Equal(hp, w.Max(k => k.First * k.Second) / 745.7, 1.0);
        Assert.Equal(lbft * 1.355818, w.Max(k => k.Second), 0.2);
        Assert.Equal(limit * Rpm, e.RevLimitRadS, 6);
        Assert.True(e.WotSpeedRadS[^1] > e.RevLimitRadS);
    }

    /// <summary>Tyres that only exist in one size are refused on the other wheels, and wide rears change only the rear axle.</summary>
    [Fact]
    public void TSev9_WheelSizes_BelongTogether()
    {
        Assert.NotEmpty(G.Check(With(("tyre", "tyres.seven_zzr"))));
        Assert.NotEmpty(G.Check(With(("tyre", "tyres.seven_zt5"), ("wheels", "wheels.seven_apollo_13"))));
        Assert.NotEmpty(G.Check(With(("tyre_rear", "tyres.seven_rear_zzr_215"))));
        Spec(With(("tyre", "tyres.seven_zt5"), ("wheels", "wheels.seven_classic_14")));
        var even = Spec(With(("tyre", "tyres.seven_zzr"), ("wheels", "wheels.seven_apollo_13")));
        var wide = Spec(With(("tyre", "tyres.seven_zzr"), ("wheels", "wheels.seven_apollo_13"), ("tyre_rear", "tyres.seven_rear_zzr_215")));
        Assert.Equal(0.2668, even.TyreAt(0).UnloadedRadiusM, 4);
        Assert.Equal(even.TyreAt(0).UnloadedRadiusM, wide.TyreAt(0).UnloadedRadiusM);
        Assert.Equal(0.2833, wide.TyreAt(2).UnloadedRadiusM, 4);
        Assert.Equal(even.TyreAt(0).MuY0, wide.TyreAt(2).MuY0);
        // The rear axle rises 16.5 mm and the front does not, so the centre of gravity rises by its share.
        Assert.Equal(0.0165 * wide.CgToFrontAxleM / wide.WheelbaseM, wide.CgHeightM - even.CgHeightM, 9);
        var a = TyreManoeuvres.Skidpad(even, TestCar.Settings);
        var b = TyreManoeuvres.Skidpad(wide, TestCar.Settings);
        output.WriteLine($"skidpad even {a.MaxSteadyLatAccelG:F3} g, {a.UndersteerGradientRadPerG * 180 / Math.PI:F2} deg/g; wide rears {b.MaxSteadyLatAccelG:F3} g, {b.UndersteerGradientRadPerG * 180 / Math.PI:F2} deg/g");
        Assert.True(b.UndersteerGradientRadPerG > a.UndersteerGradientRadPerG);
    }

    [Fact]
    public void TSev10_SetupPages_DoWhatTheySay()
    {
        var race = Preset("seven_race");
        double Bump(string n) => Spec(race.With("seven_dampers", n)).Corners[0].DampingBumpNsPerM;
        Assert.True(Bump("1") < Bump("5") && Bump("5") < Bump("10"));
        Assert.Equal(Spec(race).Corners[0].DampingBumpNsPerM, Bump("5"));
        Assert.Equal(-0.02 * (1 - 104.0 / Spec(race).MassKg), Spec(race.With("seven_ride_height", "down20")).CgHeightM - Spec(race).CgHeightM, 4);
        Assert.Equal(-14.9, Spec(race.With("seven_fuel", "minus20l")).MassKg - Spec(race).MassKg, 6);
        var valve = With(("brake_bias", "brakes.seven_bias_valve"));
        Assert.Equal(0.9 * S.BrakeTorqueMaxNm[2], Spec(valve).BrakeTorqueMaxNm[2], 3);
        Assert.Equal(0.6 * S.BrakeTorqueMaxNm[2], Spec(valve.With("seven_brake_bias", "60")).BrakeTorqueMaxNm[2], 2);
        Assert.Equal(S.BrakeTorqueMaxNm[0], Spec(valve).BrakeTorqueMaxNm[0]);
    }

    /// <summary>The 620 build against the maker's 0-60 mph in 2.79 s. Not fitted to: grip, weight on the driven wheels and the shift time are estimates.</summary>
    [Fact]
    public void TSev11_Preset620_IsMuchFasterThanThe420()
    {
        var sc = RoadTestValidationTests.LoadScenario("seven_0_100.json");
        var s = Spec(Preset("seven_620"));
        var r = RoadTestSuite.Run(sc, s, TestCar.Settings).Best;
        output.WriteLine($"620 style: {s.MassKg:F0} kg with driver, 0-60 {r.TimeToSpeed(60 * Mph):F2} s (maker 2.79), 0-100 {r.TimeToSpeed(100 * Mph):F2} s");
        Assert.InRange(r.TimeToSpeed(60 * Mph), 2.4, 3.6);
        Assert.InRange(r.TimeToSpeed(100 * Mph), 5.0, 8.5);
        foreach (var p in G.Presets.Where(p => p.Selection.BaseId == Seven)) Spec(p.Selection);
    }
}
