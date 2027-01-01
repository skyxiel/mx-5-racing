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

/// <summary>The computer's fastest lap in a given car (ADR-069).</summary>
public class FastLapTests(ITestOutputHelper log)
{
    internal static FastLap Find(string id, int laps, string preset = "cup_spec")
    {
        var v = new Vehicle(CatalogueTests.G.Apply(CatalogueTests.G.Preset(preset).Selection).Spec, TestCar.Make().Settings, SimInfo.TickRateHz, 4) { AutoClutch = true, Ground = RoadSurface.Load(RaceTests.Csv(id)) };
        return FastLap.Find(v, RaceTests.LineOf(id), laps);
    }

    [Theory]
    [InlineData("knockhill", "cup_spec")]
    [InlineData("cadwell", "cup_spec")]
    [InlineData("brands_hatch", "road_stock")]
    [InlineData("oulton", "seven_stock")]
    public void ItGetsFasterLapByLap(string id, string preset)
    {
        var w = Stopwatch.StartNew();
        var f = Find(id, 14, preset);
        log.WriteLine($"{id} {preset}: best {f.LapS:F2} s in {w.Elapsed.TotalSeconds:F1} s; laps {string.Join(" ", f.Laps.Select(l => l.ToString("F1")))}");
        Assert.True(f.LapS < f.Laps[0] - 0.5);
        Assert.InRange(f.Points[^1].T, f.LapS - 0.05, f.LapS);
    }

    /// <summary>The hire karts at Daytona Milton Keynes (RR-323): the SR5's real lap record there is 71.6 s, by a light driver; the computer must come near it, not beat it.</summary>
    [Theory]
    [InlineData("kart_sr5", 71.6, 80)]
    [InlineData("kart_dmax", 55, 68)]
    public void TheKartsLapTheirTrackInARealisticTime(string preset, double min, double max)
    {
        var f = Find("kt_daytona_mk", 14, preset);
        log.WriteLine($"kt_daytona_mk {preset}: best {f.LapS:F2} s; laps {string.Join(" ", f.Laps.Select(l => l.ToString("F1")))}");
        Assert.InRange(f.LapS, min, max);
    }
}

/// <summary>Every circuit gives a clean lap within five tries. Own class: it runs beside the others.</summary>
public class FastLapCircuitTests(ITestOutputHelper log)
{
    [Theory]
    [MemberData(nameof(PitLaneDriveTests.Circuits), MemberType = typeof(PitLaneDriveTests))]
    public void EveryCircuitHasOne(string id)
    {
        var f = FastLapTests.Find(id, 5);
        log.WriteLine($"{id}: {f.LapS:F2} s of {string.Join(" ", f.Laps.Select(l => l.ToString("F1")))}");
        Assert.True(double.IsFinite(f.LapS));
        Assert.All(f.Points, p => Assert.True(double.IsFinite(p.X + p.Y + p.Z)));
    }
}

/// <summary>Stages from A to B: the road is closed by an imaginary way back (ADR-094).</summary>
public class StageRunTests(ITestOutputHelper log)
{
    private static string Csv(string id) => ParameterDatabase.FindRepoFile(Path.Combine("track", "geometry", id + ".csv"));

    private static double[][] Road(string id) => [.. File.ReadLines(Csv(id)).Skip(1).Select(l => l.Split(',').Take(6).Select(t => double.Parse(t, System.Globalization.CultureInfo.InvariantCulture)).ToArray())];

    private static RaceLine Close(double[][] r)
    {
        double[] C(int k) => [.. r.Select(x => x[k])];
        return OpenRoad.Close(C(1), C(2), C(3), C(4), C(5));
    }

    [Theory]
    [InlineData("uks_shelsley")]
    [InlineData("uks_rest")]
    [InlineData("uks_kielder")]
    public void TheRoadKeepsItsSamplesAndTheWayBackIsSmooth(string id)
    {
        var road = Road(id);
        var line = Close(road);
        Assert.True(line.Count > road.Length + 50);
        for (int i = 0; i < road.Length; i++) { Assert.Equal(road[i][1], line.X[i]); Assert.Equal(road[i][2], line.Y[i]); }
        double step = (road[^1][0] - road[0][0]) / (road.Length - 1);
        Assert.InRange(line.StepM, step * 0.98, step * 1.02);
        for (int i = road.Length - 1; i < line.Count; i++)
        {
            int j = line.Mod(i + 1);
            Assert.InRange(Math.Sqrt(Math.Pow(line.X[j] - line.X[i], 2) + Math.Pow(line.Y[j] - line.Y[i], 2)), 0.9 * step, 1.1 * step);
        }
    }

    [Fact]
    public void TheComputerClimbsShelsleyAndStopsTheClockAtTheTop()
    {
        var road = Road("uks_shelsley");
        var line = Close(road);
        var v = new Vehicle(CatalogueTests.G.Apply(CatalogueTests.G.Preset("rally_tarmac").Selection).Spec, TestCar.Make().Settings, SimInfo.TickRateHz, 4) { AutoClutch = true, Ground = RoadSurface.Load(Csv("uks_shelsley")) };
        var f = FastLap.Find(v, line, 10, run: new FastLap.Run(-road[0][0], 914, 2.4, 2.5, 10));
        log.WriteLine($"{f.LapS:F2} s, put back {f.Rescues} times");
        Assert.Equal(0, f.Rescues);
        Assert.InRange(914 / f.LapS * 3.6, 65, 130);
    }
}

/// <summary>Sprint runs: from rest over part of a circuit, or more than a lap of it (ADR-090).</summary>
public class SprintRunTests(ITestOutputHelper log)
{
    [Theory]
    [InlineData("dunsfold", 0, 2000)]
    [InlineData("castle_combe", 400, 3400)]
    public void ItStartsFromRestAndStopsTheClockAtTheFinish(string id, double from, double length)
    {
        var v = new Vehicle(CatalogueTests.G.Apply(CatalogueTests.G.Preset("cup_spec").Selection).Spec, TestCar.Make().Settings, SimInfo.TickRateHz, 4) { AutoClutch = true, Ground = RoadSurface.Load(RaceTests.Csv(id)) };
        var line = RaceTests.LineOf(id);
        var f = FastLap.Find(v, line, 8, run: new FastLap.Run(from, length, 2.4));
        log.WriteLine($"{id}: {f.LapS:F2} s, average {length / f.LapS * 3.6:F0} km/h; {string.Join(" ", f.Laps.Select(l => l.ToString("F1")))}");
        Assert.True(double.IsFinite(f.LapS));
        Assert.InRange(f.Points[0].Speed, 0.3, 8);               // a couple of metres after pulling away
        Assert.InRange(f.Points[^1].S, length - 5, length + 1);
        var start = line.At(line.Mod((int)Math.Round(from / line.StepM)), 0);
        Assert.InRange(Math.Sqrt(Math.Pow(f.Points[0].X - start.X, 2) + Math.Pow(f.Points[0].Y - start.Y, 2)), 0, 8);
        Assert.InRange(length / f.LapS * 3.6, 80, 190);
    }
}
