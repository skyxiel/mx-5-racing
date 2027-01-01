using System;
using System.Linq;
using Mx5.Sim.Model;
using Mx5.Sim.Parameters;
using Mx5.Sim.Surface;
using Mx5.Sim.Tyres;
using Mx5.Sim.Weather;
using Xunit;
using Xunit.Abstractions;

namespace Mx5.Sim.Tests;

/// <summary>Changing weather and tyre wear (PHYSICS_MODEL §7.17 and §10, ADR-065).</summary>
public class WeatherWearTests(ITestOutputHelper output)
{
    private static readonly TyreConditionData D = TyreConditionData.LoadDefault();
    private static readonly SurfaceTable Table = SurfaceTable.LoadDefault();
    private static CarSpec Cup => RoadTestValidationTests.Spec("cup_2026");

    private static Vehicle Car(TyreConditions c, double kmh)
    {
        var v = new Vehicle(Cup, TestCar.Settings) { Surfaces = SurfaceLayer.Uniform(Table, "asphalt"), Conditions = c };
        v.Reset(0, 0, 0, kmh / 3.6, 0);
        return v;
    }

    private static double StopM(TyreConditions c)
    {
        var v = Car(c, 100);
        for (int k = 0; k < 30 * 240 && v.State.VelocityE.X > 0.05; k++) v.Tick(new DriverInputs { Brake = 1 });
        return v.State.PositionE.X;
    }

    private static TyreConditions Slicks(double wear = 0, double rate = 0, double wet = 0)
    {
        var c = new TyreConditions(D, "tyres.cup_slick_h", null, wetness: wet, thermal: false) { WearRate = rate };
        Array.Fill(c.Wear, wear);
        return c;
    }

    private static TyreConditions Treaded(double wear)
    {
        var c = new TyreConditions(D, "tyres.oe_road_summer", null, wetness: 1, thermal: false);
        Array.Fill(c.Wear, wear);
        return c;
    }

    /// <summary>However short or long the race: the change comes before half distance, and there is time left to use it (ADR-160).</summary>
    [Theory]
    [InlineData(150)]
    [InlineData(600)]
    [InlineData(5400)]
    public void EveryRaceGetsItsChange(double raceS)
    {
        for (int seed = 0; seed < 40; seed++)
            foreach (bool wet in new[] { false, true })
            {
                var c = new WeatherCycle(seed, wet, raceS);
                double changed = -1, most = 0; int changes = 0; bool was = wet;
                for (double t = 0; t < raceS; t += 0.25)
                {
                    c.Step(0.25);
                    most = Math.Max(most, c.LineWetness);
                    if (c.Showering == was) continue;
                    was = c.Showering; changes++;
                    if (changed < 0) changed = t;
                }
                Assert.InRange(changed, 0.05 * raceS, 0.46 * raceS);
                Assert.InRange(changes, 1, 12);
                if (!wet) Assert.True(most > 0.35, $"seed {seed}: only {most:P0} wet");      // past where rain tyres win
                if (wet && raceS >= 600) { var d = new WeatherCycle(seed, true, raceS); double least = 1; for (double t = 0; t < raceS; t += 0.25) { d.Step(0.25); least = Math.Min(least, d.LineWetness); } Assert.True(least < 0.3, $"seed {seed}: never below {least:P0}"); }
            }
    }

    [Fact]
    public void WithoutARaceTheWeatherIsAsBefore()
    {
        var a = new WeatherCycle(7, false); var b = new WeatherCycle(7, false, 900); b.PlanFor(0);
        for (int k = 0; k < 4000; k++) { a.Step(0.25); b.Step(0.25); Assert.Equal(a.Wetness, b.Wetness); }
        b.Restart(); b.Hurry(10);
        Assert.InRange(b.LeftS, 9.99, 10);
    }

    /// <summary>Work the tyres do in racing laps, which is what the life in the data file is set from.</summary>
    [Theory]
    [InlineData("brands_hatch")]
    [InlineData("knockhill")]
    public void RacingLapsWearTheTyres(string circuit)
    {
        var line = RaceTests.LineOf(circuit);
        var v = Car(Slicks(rate: 1), 0);
        v.AutoClutch = true;
        v.Ground = Mx5.Sim.Road.RoadSurface.Load(RaceTests.Csv(circuit));
        RaceTests.Place(v, line, -10, 0);
        var d = new Mx5.Sim.Race.RaceDriver(v, line, 0.9);
        d.Placed();
        const double dt = 1.0 / SimInfo.TickRateHz;
        var all = new Mx5.Sim.Race.Rival[1];
        int was = d.Index; double went = 0;
        for (int k = 0; k < 200 * 240; k++)
        {
            all[0] = d.Seen(2.0, 0.9, dt);
            v.Tick(d.Drive(all, 1, 0, dt));
            d.Look();
            went += (d.Index - was + line.Count + line.Count / 2) % line.Count - line.Count / 2;
            was = d.Index;
        }
        double laps = went / line.Count; var wear = v.Conditions!.Wear;
        output.WriteLine($"{circuit}: {laps:F1} laps, wear per lap {string.Join(" ", wear.Select(w => (100 * w / laps).ToString("F2")))} %");
        Assert.All(wear, w => Assert.InRange(w / laps, 0.002, 0.08));
    }

    [Fact]
    public void WornTyresGripLess_MostOfAllInTheWet()
    {
        double fresh = StopM(Slicks()), half = StopM(Slicks(0.5)), worn = StopM(Slicks(1));
        double wet = StopM(Treaded(0)), wornWet = StopM(Treaded(1));   // a slick has no tread to lose
        output.WriteLine($"100-0 km/h: new {fresh:F1}, half {half:F1}, worn {worn:F1} m; tyre with tread in the wet: new {wet:F1}, worn {wornWet:F1} m");
        Assert.True(fresh < half && half < worn);
        Assert.InRange(worn / fresh, 1.05, 1.25);
        Assert.True(wornWet / wet > worn / fresh);
    }

    [Fact]
    public void WearStaysOnReset_AndGoesWithNewTyres()
    {
        var c = Slicks(rate: 5);
        var v = Car(c, 100);
        for (int k = 0; k < 240; k++) v.Tick(new DriverInputs { Brake = 0.8 });
        Assert.All(c.Wear, w => Assert.True(w > 0));
        v.Reset(0, 0, 0, 0, 0);
        Assert.All(c.Wear, w => Assert.True(w > 0));
        c.FitNew();
        Assert.All(c.Wear, w => Assert.Equal(0, w));
    }

    [Fact]
    public void HardStartsWearTheRearTyres()
    {
        var c = Slicks(rate: 1);
        var v = Car(c, 0);
        v.Reset(0, 0, 0, 0, 1);
        v.AutoClutch = true;
        for (int k = 0; k < 720; k++) v.Tick(new DriverInputs { Throttle = 1 });
        output.WriteLine($"front {c.Wear[0]:E1}, rear {c.Wear[2]:E1}, {v.State.VelocityE.X:F1} m/s");
        Assert.True(c.Wear[2] > 5 * c.Wear[0]);
    }

    [Theory]
    [InlineData(1)]
    [InlineData(2)]
    [InlineData(77)]
    public void Showers_WetTheRoad_AndItDriesAgain(int seed)
    {
        WeatherCycle a = new(seed, false), b = new(seed, false);
        Assert.Equal(0, a.Wetness);
        double most = 0, was = 0; int wetSpells = 0, drySpells = 0; bool wet = false;
        for (int k = 0; k < 4 * 3600; k++)
        {
            a.Step(0.25); b.Step(0.25);
            Assert.InRange(a.Wetness, 0, 1); Assert.InRange(a.Rain, 0, 1); Assert.InRange(a.Cloud, 0, 1);
            Assert.True(Math.Abs(a.Wetness - was) < 0.01);
            was = a.Wetness; most = Math.Max(most, was);
            if (!wet && was > 0.4) { wet = true; wetSpells++; }
            if (wet && was < 0.1) { wet = false; drySpells++; }
        }
        output.WriteLine($"seed {seed}: one hour, wettest {most:F2}, wet {wetSpells} times, dry again {drySpells} times");
        Assert.True(most > 0.45 && wetSpells >= 2 && drySpells >= 1);
        Assert.Equal(a.Wetness, b.Wetness);
        a.Restart();
        Assert.Equal(0, a.Wetness);
    }

    [Fact]
    public void ADryingRoadStartsWetAndGetsBetter()
    {
        var c = new WeatherCycle(3, true);
        Assert.Equal(1, c.Wetness);
        for (int k = 0; k < 4 * 200; k++) c.Step(0.25);
        Assert.InRange(c.Wetness, 0.05, 0.9);
    }

    /// <summary>The ground numbers change in steps while driving, so every step must suit the tyre.</summary>
    [Fact]
    public void EveryStepOfWetnessSuitsTheTyre()
    {
        for (int k = 0; k <= 10; k++) Table.Wet(k / 10.0, D.WetGravelMu).ValidateAgainst(Car(Slicks(), 0).Tyre);
    }

    [Fact]
    public void DriversSlowDownOnALessGrippyRoad()
    {
        var line = RaceTests.LineOf("brands_hatch");
        var d = new Mx5.Sim.Race.RaceDriver(Car(Slicks(), 0), line, 0.9);
        double dry = Enumerable.Range(0, line.Count).Min(d.PlannedSpeed);
        d.SetGrip(0.6);
        double wet = Enumerable.Range(0, line.Count).Min(d.PlannedSpeed);
        Assert.InRange(wet / dry, 0.7, 0.85);      // corner speed goes with the root of the grip
    }
}
