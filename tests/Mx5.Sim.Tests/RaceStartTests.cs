using System;
using System.Linq;
using Mx5.Sim.Model;
using Mx5.Sim.Race;
using Mx5.Sim.Road;
using Xunit;
using Xunit.Abstractions;

namespace Mx5.Sim.Tests;

/// <summary>The start and the first lap of the computer drivers (ADR-086).</summary>
public class RaceStartTests(ITestOutputHelper log)
{
    private static RaceField Grid(string id, int cars, Func<int, double> pace, int laps = 1)
    {
        var line = RaceTests.LineOf(id);
        var road = RoadSurface.Load(RaceTests.Csv(id));
        var f = new RaceField(line, laps, 1.0 / SimInfo.TickRateHz, 1);
        for (int k = 0; k < cars; k++)
        {
            var v = new Vehicle(TestCar.Make().Spec, TestCar.Make().Settings, SimInfo.TickRateHz, 4) { AutoClutch = true, Ground = road };
            f.Entries.Add(new RaceEntry { Name = $"{k}", Driver = new RaceDriver(v, line, pace(k)) });
        }
        f.ToGrid();
        return f;
    }

    /// <summary>Every car keeps to the side of the road it started on until the first corner, wherever the racing line runs.</summary>
    [Theory]
    [InlineData("silverstone")]
    [InlineData("knockhill")]
    [InlineData("snetterton")]
    [InlineData("thruxton")]
    [InlineData("brooklands")]
    public void OffTheGridTheyGoStraightAhead(string id)
    {
        var f = Grid(id, 8, _ => 0.88);
        var grid = f.Entries.Select(e => e.Driver.Off).ToArray();
        double worst = 0, lineAway = 0;
        while (f.TimeS < 7)
        {
            f.Step();
            for (int k = 0; k < grid.Length; k++)
            {
                var d = f.Entries[k].Driver;
                if (!d.Starting) continue;
                worst = Math.Max(worst, Math.Abs(d.Off - grid[k]));
                lineAway = Math.Max(lineAway, Math.Abs(f.Line.Offset[d.Index] - grid[k]));
            }
        }
        double left = f.Line.Mod(f.Entries[0].Driver.StartEnd - f.Line.Mod(-(int)(f.FirstM / f.Line.StepM))) * f.Line.StepM;
        log.WriteLine($"{id}: at most {worst:0.00} m sideways, racing line up to {lineAway:0.0} m away; first corner {left:0} m after pole");
        Assert.InRange(worst, 0, 0.5);
        Assert.True(lineAway > 1.5, "the racing line is somewhere else");
        Assert.InRange(left, 40, 2000);
    }

    /// <summary>With the revs up, the clutch let go can spin the wheels at the engine's limit while the car has hardly moved. Changing up
    /// then cost up to 0.7 s, and with some cars it hung on the size of the step whether it happened (ADR-323).</summary>
    [Theory]
    [InlineData("caterham_420r")]
    [InlineData("mini")]
    [InlineData("mustang")]
    public void NobodyChangesUpWhileTheWheelsOnlySpin(string id)
    {
        var line = RaceTests.LineOf("knockhill");
        var road = RoadSurface.Load(RaceTests.Csv("knockhill"));
        var shop = Garage.GarageService.LoadDefault();
        var spec = shop.Apply(shop.DefaultSelection(id, Garage.GarageMode.Open)).Spec;
        (double At60S, double FirstChangeMs, int Back) Start(int substeps)
        {
            var v = new Vehicle(spec, TestCar.Settings, SimInfo.TickRateHz, substeps) { AutoClutch = true, Ground = road };
            var f = new RaceField(line, 1, 1.0 / SimInfo.TickRateHz, 7);
            f.Entries.Add(new RaceEntry { Driver = new RaceDriver(v, line, 0.88) });
            f.ToGrid();
            double from = f.Entries[0].Distance, first = -1;
            int gear = 1, back = 0;
            while (f.Entries[0].Distance < from + 60 && f.TimeS < 20)
            {
                f.Step();
                int now = v.State.Gear;
                if (now > gear && first < 0) first = v.State.VelocityE.Length;
                if (now < gear) back++;
                gear = now;
            }
            return (f.TimeS, first, back);
        }
        var (game, fine) = (Start(4), Start(32));
        log.WriteLine($"{id}: 60 m in {game.At60S:F2} s, first change at {game.FirstChangeMs:F1} m/s; with steps 8 times finer {fine.At60S:F2} s, {fine.FirstChangeMs:F1} m/s");
        foreach (var s in new[] { game, fine })
        {
            Assert.InRange(s.FirstChangeMs, 8, 30);
            Assert.Equal(0, s.Back);
        }
        Assert.InRange(game.At60S, fine.At60S - 0.05, fine.At60S + 0.05);
    }

    [Fact]
    public void AfterTheFirstCornerTheyUseTheRacingLine()
    {
        var f = Grid("silverstone", 1, _ => 0.88);
        while (f.TimeS < 45) f.Step();
        var d = f.Entries[0].Driver;
        Assert.False(d.Starting);
        Assert.InRange(Math.Abs(d.Lane), 0, 0.1);
        Assert.InRange(Math.Abs(d.Off - f.Line.Offset[d.Index]), 0, 1.5);
    }

    /// <summary>Twelve cars through the first minute. Before ADR-086 this gave 5 to 17 contacts a race.</summary>
    [Theory]
    [InlineData("knockhill")]
    [InlineData("brands_hatch")]
    [InlineData("anglesey")]
    public void TheFirstCornersAreClean(string id)
    {
        var f = Grid(id, 12, k => 0.88 + 0.004 * (k % 5));
        while (f.TimeS < 60) f.Step();
        int contacts = f.Entries.Sum(e => e.Contacts) / 2;
        log.WriteLine($"{id}: {contacts} contacts, hardest {f.Entries.Max(e => e.HitMs):0.0} m/s");
        Assert.InRange(contacts, 0, 4);
        Assert.Equal(0, f.Reds + f.Restarts);
    }

    /// <summary>Keeping clear of each other must not mean nobody passes.</summary>
    [Fact]
    public void AFasterCarStillGetsPast()
    {
        var f = Grid("brands_hatch", 2, k => k == 0 ? 0.72 : 0.90, 4);
        while (f.TimeS < 300 && f.Entries[1].Distance < f.Entries[0].Distance + 10) f.Step();
        log.WriteLine($"past after {f.TimeS:0} s, {f.Entries[1].Contacts} contacts");
        Assert.True(f.Entries[1].Distance > f.Entries[0].Distance, "the faster car is in front");
    }
}
