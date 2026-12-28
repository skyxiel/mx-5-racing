using System;
using System.Diagnostics;
using System.Linq;
using Mx5.Sim.Model;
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
