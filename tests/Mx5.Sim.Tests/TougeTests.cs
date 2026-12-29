using System;
using System.Diagnostics;
using System.IO;
using System.Linq;
using Mx5.Sim.Model;
using Mx5.Sim.Parameters;
using Mx5.Sim.Race;
using Mx5.Sim.Road;
using Xunit;
using Xunit.Abstractions;

namespace Mx5.Sim.Tests;

/// <summary>Two cars on a mountain road from A to B (ADR-098).</summary>
public class TougeTests(ITestOutputHelper log)
{
    private static string Csv(string id) => ParameterDatabase.FindRepoFile(Path.Combine("track", "geometry", id + ".csv"));

    private static (RaceLine Line, double EndM) Road(string id)
    {
        var r = File.ReadLines(Csv(id)).Skip(1).Select(l => l.Split(',').Take(6).Select(t => double.Parse(t, System.Globalization.CultureInfo.InvariantCulture)).ToArray()).ToArray();
        double[] C(int k) => [.. r.Select(x => x[k])];
        return (OpenRoad.Close(C(1), C(2), C(3), C(4), C(5), Array.FindIndex(r, x => x[0] >= -0.5)), r[^1][0]);
    }

    private static Vehicle Car(string id, string preset) =>
        new(CatalogueTests.G.Apply(CatalogueTests.G.Preset(preset).Selection).Spec, TestCar.Make().Settings, SimInfo.TickRateHz, 4) { AutoClutch = true, Ground = RoadSurface.Load(Csv(id)) };

    [Theory]
    [InlineData("tg_rokko_up", 3900, "road_stock", 0.70)]
    [InlineData("tg_rokko_up", 3900, "road_stock", 0.86)]
    [InlineData("tg_rokko_down", 3760, "road_stock", 0.70)]
    [InlineData("tg_rokko_down", 3760, "road_stock", 0.86)]
    [InlineData("tg_rokko_down", 3760, "cup_spec", 0.88)]
    public void BothCarsReachTheFinishAndStopBeforeTheRoadEnds(string id, double finish, string preset, double pace)
    {
        var w = Stopwatch.StartNew();
        var (line, end) = Road(id);
        var f = new RaceField(line, 1, 1.0 / SimInfo.TickRateHz, 5) { FinishM = finish, StopM = end - 12 };
        double[] paces = [pace, pace - 0.03];
        for (int k = 0; k < 2; k++)
            f.Entries.Add(new RaceEntry { Name = $"{k}", Driver = new RaceDriver(Car(id, preset), line, paces[k]) { GapS = 0.35 }, Slot = 1 - k });    // the quicker one starts behind
        f.ToGrid();
        Assert.True(f.Entries[1].Distance > f.Entries[0].Distance && f.Entries[0].Distance > -30);
        double wide = 0, atWide = 0, slowest = 99;
        while ((f.State != RaceField.Phase.Finished || f.Entries.Any(e => e.Car.State.VelocityE.Length > 0.3)) && f.TimeS < 500)
        {
            f.Step();
            foreach (var e in f.Entries)
            {
                double o = Math.Abs(e.Driver.Off) - 3.5;
                if (o > wide && !e.Finished) { wide = o; atWide = e.Distance; }
                if (e.Distance > 60 && !e.Finished) slowest = Math.Min(slowest, e.Car.State.VelocityE.Length);
            }
        }
        log.WriteLine($"{id} {preset} {pace}: {f.Entries[0].FinishS:F1} and {f.Entries[1].FinishS:F1} s, {finish / f.Entries[0].FinishS * 3.6:F0} km/h, put back {f.Restarts}, widest {wide:F2} m past the edge at {atWide:F0} m, " +
            $"slowest {slowest * 3.6:F0} km/h, touches {f.Entries[0].Contacts}, stopped at {f.Entries[0].Distance:F0} and {f.Entries[1].Distance:F0} of {end:F0} m; {w.Elapsed.TotalSeconds:F0} s to work out");
        Assert.All(f.Entries, e => Assert.True(e.Finished));
        Assert.Equal(0, f.Restarts);
        Assert.All(f.Entries, e => Assert.InRange(e.Distance, finish, end));
        Assert.InRange(wide, -9, 1.2);                          // the guard rail stands 0.9 m from the edge; there is none here, and two cars that touch may roll a little further
    }
}
