using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using Mx5.Sim.Model;
using Mx5.Sim.Parameters;
using Mx5.Sim.Race;
using Mx5.Sim.Road;
using Mx5.Sim.Surface;
using Xunit;
using Xunit.Abstractions;

namespace Mx5.Sim.Tests;

/// <summary>Computer drivers on circuits that are part tarmac and part dirt (ADR-090).</summary>
public class RallycrossTests(ITestOutputHelper log)
{
    private const double Dt = 1.0 / SimInfo.TickRateHz;
    private static readonly SurfaceTable Table = SurfaceTable.LoadDefault(Path.GetDirectoryName(ParameterDatabase.FindRepoFile("project.godot"))!);

    private static (RaceLine Line, RoadSurface Road, List<(double, int)> Ground) Load(string id)
    {
        string csv = ParameterDatabase.FindRepoFile(Path.Combine("track", "geometry", $"rx_{id}.csv"));
        var rows = File.ReadLines(csv).Skip(1).Where(l => l.Length > 0).Select(l => l.Split(',')).ToArray();
        double[] C(int k) => [.. rows.Select(r => double.Parse(r[k], CultureInfo.InvariantCulture))];
        var ground = new List<(double, int)>();
        string was = "";
        foreach (var r in rows)
            if (r[7] != was) ground.Add((double.Parse(r[0], CultureInfo.InvariantCulture), Table.IndexOf(was = r[7])));
        return (new RaceLine(C(1), C(2), C(3), C(4), C(5)), RoadSurface.Load(csv), ground);
    }

    private static Vehicle Car(RoadSurface road, List<(double, int)>? ground)
    {
        var v = new Vehicle(TestCar.Make().Spec, TestCar.Make().Settings, SimInfo.TickRateHz, 4) { AutoClutch = true, Ground = road };
        if (ground != null) v.Surfaces = new SurfaceLayer(Table, new RoadSurfaceProvider(road, new UniformSurfaceProvider(Table.IndexOf("grass")), Table.TransitionWidthM, ground));
        return v;
    }

    [Theory]
    [InlineData("clay_pit")]
    [InlineData("beacon_hill")]
    public void DriversSlowDownForTheDirtAndStayOnTheRoad(string id)
    {
        var (line, road, ground) = Load(id);
        var sealed_ = new RaceDriver(Car(road, null), line, 0.88);
        var dirt = new RaceDriver(Car(road, ground), line, 0.88);
        double slower = Enumerable.Range(0, line.Count).Min(i => dirt.PlannedSpeed(i) / sealed_.PlannedSpeed(i));
        log.WriteLine($"plan {sealed_.LapTimeAt(1):F1} s on tarmac, {dirt.LapTimeAt(1):F1} s as it is; slowest share {slower:F2}");
        Assert.InRange(slower, 0.5, 0.93);
        Assert.True(dirt.LapTimeAt(1) > sealed_.LapTimeAt(1) + 1);

        var f = new RaceField(line, 4, Dt, 5);
        for (int k = 0; k < 6; k++)
            f.Entries.Add(new RaceEntry { Name = $"{k}", Driver = new RaceDriver(Car(road, ground), line, 0.90 - 0.015 * k) });
        f.ToGrid();
        int trips = 0;
        var wide = new bool[6];
        double slide = 0;
        while (f.State != RaceField.Phase.Finished && f.TimeS < 400)
        {
            f.Step();
            for (int k = 0; k < 6; k++)
            {
                var d = f.Entries[k].Driver;
                bool w = Math.Max(d.Off - line.HalfL[d.Index], -d.Off - line.HalfR[d.Index]) > 0.5;
                if (w && !wide[k]) trips++;
                wide[k] = w;
                var s = d.Car.State;
                if (s.VelocityE.Length > 8)
                {
                    var b = s.OrientationEB.ToMatrix().Transposed() * s.VelocityE;
                    slide = Math.Max(slide, Math.Abs(Math.Atan2(b.Y, b.X)) * 180 / Math.PI);
                }
            }
        }
        foreach (var e in f.Entries) log.WriteLine($"{e.Name}: finish {e.FinishS:F1}, best {e.BestLapS:F1}, plan {e.Driver.LapTimeAt(1):F1}, {e.Contacts} touches, {e.Cuts} cuts");
        log.WriteLine($"{trips} trips wide, {f.Restarts} put back, largest slide {slide:F0} degrees");
        Assert.Equal(RaceField.Phase.Finished, f.State);
        Assert.InRange(trips, 0, 12);
        Assert.InRange(f.Restarts, 0, 1);
    }

    [Fact]
    public void OnTarmacNothingChanges()
    {
        var line = RaceTests.LineOf("knockhill");
        var road = RoadSurface.Load(RaceTests.Csv("knockhill"));
        var a = new RaceDriver(Car(road, null), line, 0.9);
        var b = new RaceDriver(Car(road, [(0, 0)]), line, 0.9);
        Assert.All(Enumerable.Range(0, line.Count), i => Assert.Equal(a.PlannedSpeed(i), b.PlannedSpeed(i)));
    }
}
