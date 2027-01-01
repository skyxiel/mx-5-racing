using System;
using System.Linq;
using Mx5.Sim.Model;
using Mx5.Sim.Powertrain;
using Mx5.Sim.Race;
using Mx5.Sim.Road;
using Mx5.Sim.Tyres;
using Xunit;
using Xunit.Abstractions;

namespace Mx5.Sim.Tests;

/// <summary>Uneven tyre wear (ADR-070).</summary>
public class UnevenWearTests(ITestOutputHelper log)
{
    private static readonly TyreConditionData D = TyreConditionData.LoadDefault();

    /// <summary>A steady left turn; the right-hand tyres carry the car.</summary>
    private TyreConditions Turn(double camberDeg, double pressurePa = 0, double steer = 0.25)
    {
        var a = TestCar.Make();
        double c = camberDeg * Math.PI / 180;
        var v = new Vehicle(a.Spec with { StaticCamberRad = [c, c, c, c] }, a.Settings) { AutoClutch = true };
        v.Conditions = new TyreConditions(D, "tyres.cup_slick_h", null, pressurePa, pressurePa, thermal: false) { WearRate = 20 };
        v.Reset(0, 0, 0, 20, 3);
        for (int k = 0; k < 240 * 8; k++) v.Tick(new DriverInputs { SteerCmd = steer, Throttle = v.State.VelocityE.Length < 20 ? 0.5 : 0.1 });
        var w = v.Conditions;
        log.WriteLine($"camber {camberDeg}: " + string.Join(" | ", Enumerable.Range(0, 4).Select(i => $"{w.WearAt(i, 0):F3} {w.WearAt(i, 1):F3} {w.WearAt(i, 2):F3}")));
        return w;
    }

    [Fact]
    public void CorneringWearsTheOutsideTyresOuterEdge_CamberMovesItInwards()
    {
        var flat = Turn(0);
        Assert.True(flat.WearAt(1, 2) > 1.3 * flat.WearAt(1, 0));                 // front right, outer edge
        var race = Turn(-3);
        Assert.True(race.WearAt(1, 2) - race.WearAt(1, 0) < 0.5 * (flat.WearAt(1, 2) - flat.WearAt(1, 0)));
        var road = Turn(-6);
        Assert.True(road.WearAt(1, 0) > road.WearAt(1, 2));
    }

    [Fact]
    public void ARightTurnIsTheMirrorOfALeftOne()
    {
        TyreConditions l = Turn(-1), r = Turn(-1, steer: -0.25);
        for (int p = 0; p < 3; p++) Assert.Equal(l.WearAt(1, p), r.WearAt(0, p), 0.02 * l.Wear[1]);
    }

    [Fact]
    public void TooMuchPressureWearsTheMiddle_TooLittleTheEdges()
    {
        var hi = Turn(-2, 45000); var lo = Turn(-2, -45000);
        Assert.True(hi.WearAt(1, 1) > 1.2 * hi.Wear[1]);
        Assert.True(lo.WearAt(1, 1) < 0.9 * lo.Wear[1]);
    }

    [Fact]
    public void AnUnevenTyreIsWorseThanAnEvenOne_AndANewSetIsEven()
    {
        var w = Turn(0);
        Assert.True(w.Worn(1) > w.Wear[1]);
        Assert.True(w.WearGrip(1) < 1 - 0.12 * w.Wear[1] * w.Wear[1]);
        Assert.Equal(w.Wear[1], (w.WearAt(1, 0) + w.WearAt(1, 1) + w.WearAt(1, 2)) / 3, 1e-9);
        w.FitNew();
        Assert.Equal(0, w.Worn(1));
        Assert.Equal(1, w.WearGrip(1));
    }
}

/// <summary>Puddles and aquaplaning (ADR-070).</summary>
public class PuddleTests(ITestOutputHelper log)
{
    private static readonly TyreConditionData D = TyreConditionData.LoadDefault();
    private sealed class Flood(double depth, Func<double, bool>? where = null) : IStandingWater
    {
        public double DepthM(double x, double y, ref int hint) => where == null || where(y) ? depth : 0;
    }

    [Fact]
    public void FasterWornSofterAndDeeperIsWorse()
    {
        TyreConditions C(string t, double p = 0) => new(D, t, null, p, p, wetness: 1, thermal: false);
        var road = C("tyres.oe_road_summer"); var slick = C("tyres.cup_slick_h"); var rain = C("tyres.cup_wet_p2h");
        log.WriteLine(string.Join("\n", new[] { ("road", road), ("slick", slick), ("rain", rain) }.Select(c =>
            c.Item1 + ": " + string.Join(", ", new[] { 50, 70, 90, 110 }.Select(k => $"{k} km/h {c.Item2.Contact(0, 0.006, k / 3.6):F2}")))));
        Assert.Equal(1, road.Contact(0, 0, 40));
        Assert.True(road.Contact(0, 0.006, 30) < road.Contact(0, 0.006, 15));
        Assert.True(road.Contact(0, 0.008, 20) < road.Contact(0, 0.005, 20));
        Assert.True(slick.Contact(0, 0.006, 20) < road.Contact(0, 0.006, 20) && road.Contact(0, 0.006, 20) < rain.Contact(0, 0.006, 20));
        Assert.True(C("tyres.oe_road_summer", -50000).Contact(0, 0.006, 20) < road.Contact(0, 0.006, 20));
        double before = road.Contact(0, 0.006, 20);
        Array.Fill(road.Wear, 1);
        Assert.True(road.Contact(0, 0.006, 20) < before);
        var (floats, loss) = slick.Floats(0.006);
        Assert.Equal(1 - loss * 0.25, slick.Contact(0, 0.006, floats / 2), 1e-9);
    }

    [Fact]
    public void HornesSpeedAt30Psi()
    {
        var slick = new TyreConditions(D, "tyres.cup_slick_h", null, wetness: 1, thermal: false);
        Assert.InRange(slick.Floats(0.02).SpeedMs * 3.6, 88, 94);
    }

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public void WaterTakesTheGripOrPullsToItsSide(bool oneSide)
    {
        Vehicle Run(IStandingWater? water)
        {
            var a = TestCar.Make(TestCar.Plain);   // straight wheels: with toe-out the dry side steers the car
            var v = new Vehicle(a.Spec, a.Settings) { AutoClutch = true, Conditions = new TyreConditions(D, "tyres.oe_road_summer", null, wetness: 1, thermal: false) { Water = water } };
            v.Reset(0, 0, 0, 32, 5);
            for (int k = 0; k < 120; k++) v.Tick(new DriverInputs { SteerCmd = oneSide ? 0 : 0.1 });
            return v;
        }
        var wet = Run(null); var flood = Run(new Flood(0.008, oneSide ? y => y > 0 : null));
        double yaw = flood.State.AngularVelocityB.Z;
        log.WriteLine($"yaw rate {wet.State.AngularVelocityB.Z:F3} on the wet road, {yaw:F3} in the water, speed {wet.State.VelocityE.X:F2} / {flood.State.VelocityE.X:F2}");
        Assert.True(double.IsFinite(yaw));
        if (oneSide) Assert.True(yaw > 0.003);                    // water under the left wheels pulls left
        else Assert.True(Math.Abs(yaw) < 0.6 * Math.Abs(wet.State.AngularVelocityB.Z));
    }

    /// <summary>Slow enough to keep contact, the water itself holds the car back.</summary>
    [Fact]
    public void WaterSlowsTheCar()
    {
        double Run(double depth)
        {
            var a = TestCar.Make();
            var v = new Vehicle(a.Spec, a.Settings) { AutoClutch = true, Conditions = new TyreConditions(D, "tyres.oe_road_summer", null, wetness: 1, thermal: false) { Water = new Flood(depth) } };
            v.Reset(0, 0, 0, 16, 3);
            for (int k = 0; k < 120; k++) v.Tick(default);
            return v.State.VelocityE.X;
        }
        double wet = Run(0), pond = Run(0.006);
        log.WriteLine($"after half a second from 16 m/s: {wet:F2}, through 6 mm {pond:F2} m/s");
        Assert.InRange(wet - pond, 0.05, 1.0);
    }

    [Fact]
    public void NoPuddlesOnADampRoad_AndNoneWithoutWater()
    {
        var c = new TyreConditions(D, "tyres.oe_road_summer", null, wetness: 0.5, thermal: false) { Water = new Flood(0.01) };
        Assert.Equal(0, c.Fill);
        var a = TestCar.Make();
        var v = new Vehicle(a.Spec, a.Settings) { Conditions = c };
        v.Tick(default);
        Assert.All(c.WaterM, w => Assert.Equal(0, w));
        c.SetWetness(1);
        v.Tick(default);
        Assert.All(c.WaterM, w => Assert.Equal(0.01, w, 1e-9));
        c.SetWetness(0.2);
        v.Tick(default);
        Assert.All(c.WheelWetness, w => Assert.Equal(0.2, w));
    }

    [Theory]
    [MemberData(nameof(PitLaneDriveTests.Circuits), MemberType = typeof(PitLaneDriveTests))]
    public void EveryCircuitHasSomeAlwaysTheSame(string id)
    {
        var line = RaceTests.LineOf(id);
        var p = new Puddles(line);
        Assert.Equal(p.All, new Puddles(line).All);
        int onLine = p.All.Count(q => Math.Abs(line.Offset[line.Mod((int)(q.S / line.StepM))] - q.Off) < q.HalfWidthM + 0.8);
        log.WriteLine($"{id}: {p.All.Count} puddles on {line.LengthM:F0} m, {onLine} touch the racing line, deepest {p.All.Max(q => q.DepthM) * 1000:F1} mm; at {string.Join(" ", p.All.Select(q => $"{q.S:F0}@{q.Off:F1}"))}");
        Assert.InRange(p.All.Count, 4, 30);
        foreach (var q in p.All)
        {
            int hint = line.Mod((int)Math.Round(q.S / line.StepM));      // where two parts of a lap cross, a car knows which it is on
            var (x, y) = line.At(hint, q.Off);
            Assert.Equal(q.DepthM, p.DepthM(x, y, ref hint), 0.1 * q.DepthM);
        }
    }
}

/// <summary>Races through the puddles.</summary>
public class PuddleRaceTests(ITestOutputHelper log)
{
    [Theory]
    [InlineData("knockhill")]
    [InlineData("brands_hatch")]
    [InlineData("croft")]
    [InlineData("snetterton")]
    public void TheFieldGetsThroughThePuddles(string id)
    {
        (int Trips, int Rescues, double Best) Run(bool water)
        {
            var f = RainRaceTests.Field(id, 6, 2, 1, RainRaceTests.Rain);
            f.Pits = null;
            var p = new Puddles(f.Line);
            if (water) foreach (var e in f.Entries) e.Car.Conditions!.Water = p;
            int trips = 0; var on = new bool[6];
            while (f.State != RaceField.Phase.Finished && f.TimeS < 500)
            {
                f.Step();
                for (int k = 0; k < 6; k++)
                {
                    var d = f.Entries[k].Driver;
                    bool w = Math.Max(d.Off - f.Line.HalfL[d.Index], -d.Off - f.Line.HalfR[d.Index]) > 0.5;
                    if (w && !on[k]) trips++;
                    on[k] = w;
                }
            }
            Assert.Equal(RaceField.Phase.Finished, f.State);
            return (trips, f.Restarts, f.Entries.Min(e => e.BestLapS));
        }
        var dry = Run(false); var wet = Run(true);
        log.WriteLine($"{id}: without puddles {dry.Trips} trips wide, best {dry.Best:F1} s; with them {wet.Trips}, best {wet.Best:F1} s, rescues {wet.Rescues}");
        Assert.InRange(wet.Trips, 0, dry.Trips + 3);
        Assert.Equal(0, wet.Rescues);
        Assert.InRange(wet.Best, dry.Best * 0.99, dry.Best * 1.06);
    }
}

/// <summary>Fuel in the computer drivers' races (ADR-070).</summary>
public class RaceFuelTests(ITestOutputHelper log)
{
    private static RaceField Field(int cars, int laps, double rate, double litres, double wearRate = 0)
    {
        var f = RainRaceTests.Field("knockhill", cars, laps, 0, RainRaceTests.Slick, wearRate);
        foreach (var e in f.Entries)
        {
            e.Car.Fuel = new FuelTank(FuelData.LoadDefault("cup"), 0) { Rate = rate };
            e.Car.Fuel.Set(litres);
        }
        return f;
    }

    private void Run(RaceField f, double most)
    {
        while (f.State != RaceField.Phase.Finished && f.TimeS < most) f.Step();
        foreach (var e in f.Entries) log.WriteLine($"{e.Name}: {e.Stops} stops, {e.FuelStops} for fuel, {e.Car.Fuel!.LevelL:F1} L left, {e.Car.Fuel.BurnedL:F1} used, finish {e.FinishS:F1}");
        Assert.Equal(RaceField.Phase.Finished, f.State);
        Assert.All(f.Entries, e => Assert.False(e.Car.Fuel!.Empty));
        Assert.Equal(0, f.Restarts);
    }

    [Fact]
    public void EnoughFuelMeansNoStop()
    {
        var f = Field(3, 3, 1, 22);
        Run(f, 300);
        Assert.All(f.Entries, e => Assert.Equal(0, e.Stops));
    }

    [Fact]
    public void TheyFillUpOnceForAThirstyRace()
    {
        var f = Field(5, 6, 10, 22);
        Run(f, 700);
        Assert.All(f.Entries, e => { Assert.Equal(1, e.FuelStops); Assert.InRange(e.Car.Fuel!.LevelL, 0.1, 8); });
    }

    [Fact]
    public void ADryCarGetsAFewLitresAndComesIn()
    {
        var f = Field(1, 3, 10, 1.5);
        while (f.State != RaceField.Phase.Finished && f.TimeS < 600) f.Step();
        var e = f.Entries[0];
        log.WriteLine($"rescues {f.Restarts}, stops {e.FuelStops}, finish {e.FinishS:F1}");
        Assert.Equal(RaceField.Phase.Finished, f.State);
        Assert.InRange(f.Restarts, 1, 2);
        Assert.True(e.FuelStops >= 1);
    }

    /// <summary>A race over time (ADR-090) ends at the leader's first crossing with the time up, and the count of laps was right for the fuel.</summary>
    [Fact]
    public void ATimedRaceEndsAtTheLineAfterTheTimeIsUp()
    {
        const double time = 330;
        var f = Field(4, 1, 10, 22, 4);
        f.TimedS = time;
        f.ToGrid();
        int first = f.LapCount;
        Run(f, 700);
        var w = f.Entries[f.Order()[0]];
        log.WriteLine($"guessed {first} laps, it was {f.LapCount}; winner {w.Laps} laps, {w.FinishS:F1} s, its last lap {w.LastLapS:F1} s");
        Assert.InRange(first, f.LapCount - 1, f.LapCount + 1);
        Assert.Equal(f.LapCount, w.Laps);
        Assert.InRange(w.FinishS, time, time + w.LastLapS);
        Assert.All(f.Entries, e => { Assert.InRange(e.FuelStops, 1, 2); Assert.True(e.FinishS >= w.FinishS || e.PenaltyS > 0); });
    }
}
