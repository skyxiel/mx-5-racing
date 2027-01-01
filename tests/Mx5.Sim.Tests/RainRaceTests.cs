using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using Mx5.Sim.Garage;
using Mx5.Sim.Model;
using Mx5.Sim.Parameters;
using Mx5.Sim.Race;
using Mx5.Sim.Road;
using Mx5.Sim.Tyres;
using Xunit;
using Xunit.Abstractions;

namespace Mx5.Sim.Tests;

/// <summary>Racing in changing conditions: drying line, rain tyre, pit stops of the computer drivers (ADR-067).</summary>
public class RainRaceTests(ITestOutputHelper log)
{
    private const double Dt = 1.0 / SimInfo.TickRateHz;
    private static readonly TyreConditionData D = TyreConditionData.LoadDefault();
    internal static readonly TyreSet Slick = new("dry", "tyres.cup_slick_h", "tyres.cup_slick_h"), Rain = new("wet", "tyres.cup_wet_p2h", "tyres.cup_wet_p2h", 0.9, 0.9);
    private static string Json(string id) => Path.ChangeExtension(RaceTests.Csv(id), ".json");

    internal static RaceField Field(string id, int cars, int laps, double wet, TyreSet on, double wearRate = 0)
    {
        var line = RaceTests.LineOf(id);
        var road = RoadSurface.Load(RaceTests.Csv(id));
        var pits = PitPath.Load(line, Json(id));
        var f = new RaceField(line, laps, Dt, 5) { Pits = pits };
        for (int k = 0; k < cars; k++)
        {
            var c = new TyreConditions(D, Slick.Front, null, wetness: wet, thermal: false) { WearRate = wearRate, DryLine = line };
            c.Fit(on.Front, on.Rear, on.DryFront, on.DryRear);
            var v = new Vehicle(TestCar.Make().Spec, TestCar.Make().Settings, SimInfo.TickRateHz, 4) { AutoClutch = true, Ground = road, Conditions = c };
            var e = new RaceEntry { Name = $"{k}", Driver = new RaceDriver(v, line, 0.86 - 0.01 * k) { Path = pits }, Sets = [Slick, Rain], On = on };
            var (g, off) = RaceField.GripNow(e);
            e.Driver.SetGrip(g, off);
            f.Entries.Add(e);
        }
        f.ToGrid();
        return f;
    }

    [Fact]
    public void RainTyresWinInTheWet_SlicksInTheDry()
    {
        var c = new TyreConditions(D, Slick.Front, null, thermal: false);
        Assert.Same(Slick, PitStrategy.Best(c, [Slick, Rain], 0));
        Assert.Same(Rain, PitStrategy.Best(c, [Slick, Rain], 1));
        double cross = Enumerable.Range(0, 101).First(w => PitStrategy.Best(c, [Slick, Rain], w / 100.0) == Rain) / 100.0;
        log.WriteLine($"rain tyres are better from {cross:P0} wet; in full wet {PitStrategy.Grip(c, Rain, 0, 1):F2} against {PitStrategy.Grip(c, Slick, 0, 1):F2}");
        Assert.InRange(cross, 0.15, 0.6);
    }

    [Fact]
    public void ACarGripsMoreOnTheDryLine()
    {
        var line = RaceTests.LineOf("knockhill");
        var c = new TyreConditions(D, Slick.Front, null, thermal: false) { DryLine = line };
        c.SetWetness(0.8, 0.1);
        var v = new Vehicle(TestCar.Make().Spec, TestCar.Make().Settings) { Conditions = c };
        RaceTests.Place(v, line, 300, line.Offset[300]);
        v.Tick(default);
        Assert.All(c.WheelWetness, w => Assert.InRange(w, 0.09, 0.25));
        RaceTests.Place(v, line, 300, line.Offset[300] + (line.Offset[300] > 0 ? -5 : 5));
        v.Tick(default);
        Assert.All(c.WheelWetness, w => Assert.InRange(w, 0.75, 0.81));
        Assert.True(c.WetFactor(0, 30) < 0.8);
    }

    [Fact]
    public void WithoutADryLineNothingChanges()
    {
        var a = new TyreConditions(D, Slick.Front, null, wetness: 0.5);
        Assert.All(a.WheelWetness, w => Assert.Equal(0.5, w));
        a.SetWetness(0.7);
        Assert.Equal(0.7, a.LineWetness);
    }

    /// <summary>The road changes during the race and a stop pays: everyone comes in once, for the right tyres, and all finish.</summary>
    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public void TheFieldChangesTyresWithTheWeather(bool dries)
    {
        var (from, to) = dries ? (Rain, Slick) : (Slick, Rain);
        var f = Field("knockhill", 6, dries ? 12 : 7, dries ? 1 : 0, from);
        f.TyreWorkS = 3;
        int n = 0;
        while (f.State != RaceField.Phase.Finished && f.TimeS < 1100)
        {
            f.Step();
            if (n++ % 240 != 0) continue;
            double road = dries ? Math.Clamp(1 - f.TimeS / 100, 0, 1) : Math.Clamp(f.TimeS / 60 - 0.5, 0, 1), line = dries ? Math.Clamp(1 - f.TimeS / 50, 0, 1) : road;
            foreach (var e in f.Entries)
            {
                e.Car.Conditions!.SetWetness(road, line);
                var (g, off) = RaceField.GripNow(e);
                e.Driver.SetGrip(g, off);
            }
        }
        foreach (var e in f.Entries) log.WriteLine($"{e.Name}: {e.Stops} stops, on {e.On!.Id}, best {e.BestLapS:F1}, finish {e.FinishS:F1}, touches {e.Contacts}, rescues {f.Restarts}");
        Assert.Equal(RaceField.Phase.Finished, f.State);
        Assert.All(f.Entries, e => { Assert.Equal(1, e.Stops); Assert.Same(to, e.On); });
        Assert.InRange(f.Restarts, 0, 1);
    }

    /// <summary>The advice for the player: none while the tyres suit the road, rain tyres once it is wet, none at the very end.</summary>
    [Fact]
    public void ThePlayerIsToldWhenAStopPays()
    {
        var f = Field("knockhill", 1, 12, 0, Slick);
        var e = f.Entries[0];
        Assert.Null(f.WorthAStop(e));                                // not racing yet
        while (f.State == RaceField.Phase.Lights) f.Step();
        Assert.Null(f.WorthAStop(e));
        e.Car.Conditions!.SetWetness(1, 1);
        Assert.Same(Rain, f.WorthAStop(e));
        e.Laps = 11;
        Assert.Null(f.WorthAStop(e));
    }

    [Fact]
    public void NobodyStopsWithoutAReason()
    {
        var f = Field("knockhill", 3, 3, 0, Slick, 1);
        while (f.State != RaceField.Phase.Finished && f.TimeS < 400) f.Step();
        Assert.All(f.Entries, e => Assert.Equal(0, e.Stops));
    }
}

/// <summary>The computer drivers' way through the pits. Own classes, so they run side by side.</summary>
public class PitLaneDriveTests(ITestOutputHelper log)
{
    public static TheoryData<string> Circuits => new(Directory.GetFiles(Path.GetDirectoryName(RaceTests.Csv("knockhill"))!, "uk_*.csv").Select(f => Path.GetFileNameWithoutExtension(f)[3..]).Order());

    /// <summary>Every circuit: drive in, stop in the box, take new tyres, drive out and finish the lap, inside the lane and its limit.</summary>
    [Theory]
    [MemberData(nameof(Circuits))]
    public void ADriverStopsInItsBox(string id)
    {
        var f = RainRaceTests.Field(id, 1, 2, 0, RainRaceTests.Slick);
        var e = f.Entries[0]; var d = e.Driver; var p = f.Pits!;
        f.TyreWorkS = 3;
        e.Sets = [];                                             // no thinking: this test calls it in
        d.CallIn(p.Boxes / 2, 3);
        double worst = 0, wall = 99, worstAt = 0, fast = 0, stopAt = double.NaN, tMax = 700; bool worked = false, left = false;
        while (f.TimeS < tMax && !(e.Laps >= 1 && left))
        {
            f.Step();
            int k = p.At(d.Index);
            if (d.Pit == RaceDriver.PitPhase.Work) { worked = true; stopAt = Math.Abs(k - p.BoxAt(p.Boxes / 2)) * f.Line.StepM; }
            if (worked && d.Pit == RaceDriver.PitPhase.None) left = true;
            if (d.Pit is RaceDriver.PitPhase.Lane or RaceDriver.PitPhase.Leave && k >= p.WallA && k <= p.WallB)
            {
                double o = Math.Abs(d.Off - p.Offset(k, p.BoxAt(p.Boxes / 2)));
                if (o > worst) { worst = o; worstAt = (k - p.BoxAt(p.Boxes / 2)) * f.Line.StepM; }
                wall = Math.Min(wall, p.WallGap(k, d.Off) - e.HalfWid);
            }
            if (d.Pit is RaceDriver.PitPhase.Lane or RaceDriver.PitPhase.Leave && k >= p.WallA && k <= p.WallB) fast = Math.Max(fast, e.Car.State.VelocityE.Length);
        }
        log.WriteLine($"{id}: stopped {stopAt:F1} m from the box, at most {worst:F2} m off the path ({worstAt:F0} m from the box), {wall:F1} m from the pit wall, {fast * 3.6:F0} of {p.LimitMs * 3.6:F0} km/h, lap {e.LastLapS:F1} s, rescues {f.Restarts}");
        Assert.True(worked && left && e.Laps >= 1, $"phase {d.Pit}, k {p.At(d.Index)}, laps {e.Laps}");
        Assert.True(stopAt < 2.5);
        Assert.True(fast < p.LimitMs + 0.5);
        Assert.True(wall > 0.3);
        Assert.True(worst < 1.6 || Math.Abs(worstAt) < 30);        // swinging in and out of the box is not exact
        Assert.Equal(0, f.Restarts);
    }
}

public class PitTrafficTests(ITestOutputHelper log)
{
    /// <summary>Two cars called in on the opening lap out of a full grid, in the thick of the traffic.</summary>
    [Theory]
    [InlineData("knockhill")]
    [InlineData("brands_hatch")]
    [InlineData("goodwood")]
    [InlineData("silverstone")]
    public void CarsComeInOutOfTheTraffic(string id)
    {
        var f = RainRaceTests.Field(id, 8, 2, 0, RainRaceTests.Slick);
        foreach (int k in new[] { 1, 3, 4 }) { f.Entries[k].Sets = []; f.Entries[k].Driver.CallIn(k * f.Pits!.Boxes / 8, 12); }
        var been = new HashSet<int>(); int r = 0;
        while (f.State != RaceField.Phase.Finished && f.TimeS < 700)
        {
            f.Step();
            for (int k = 0; k < 8; k++) if (f.Entries[k].Driver.Pit == RaceDriver.PitPhase.Work) been.Add(k);
            if (f.Restarts != r) { r = f.Restarts; log.WriteLine($"t {f.TimeS:F0} rescue: " + string.Join(" | ", f.Entries.Select((e, k) => $"{k} {e.Driver.Pit} k{f.Pits!.At(e.Driver.Index)} off {e.Driver.Off:F1} v {e.Car.State.VelocityE.Length:F1}"))); }
        }
        log.WriteLine($"{id}: in the box {string.Join(",", been.Order())}, rescues {f.Restarts}, touches {string.Join(",", f.Entries.Select(e => e.Contacts))}, finish {string.Join(",", f.Entries.Select(e => e.FinishS.ToString("F0")))}");
        Assert.Equal([1, 3, 4], been.Order());
        Assert.Equal(0, f.Restarts);
    }

    /// <summary>Eight cars side by side for two laps mostly stay on the road: beside the racing line a driver plans for its own path
    /// (before that: 7 trips wide in the dry, 12 in the wet).</summary>
    [Theory]
    [InlineData(0, 2)]
    [InlineData(1, 6)]
    public void TrafficStaysOnTheRoad(double wet, int most)
    {
        var f = RainRaceTests.Field("knockhill", 8, 2, wet, wet > 0 ? RainRaceTests.Rain : RainRaceTests.Slick);
        f.Pits = null;
        int trips = 0; var on = new bool[8];
        while (f.State != RaceField.Phase.Finished && f.TimeS < 300)
        {
            f.Step();
            for (int k = 0; k < 8; k++)
            {
                var d = f.Entries[k].Driver;
                bool w = Math.Max(d.Off - f.Line.HalfL[d.Index], -d.Off - f.Line.HalfR[d.Index]) > 0.5;
                if (w && !on[k]) trips++;
                on[k] = w;
            }
        }
        log.WriteLine($"{trips} trips wide");
        Assert.InRange(trips, 0, most);
    }
}
