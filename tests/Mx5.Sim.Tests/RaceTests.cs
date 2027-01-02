using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Linq;
using Mx5.Sim.Model;
using Mx5.Sim.Parameters;
using Mx5.Sim.Race;
using Mx5.Sim.Road;
using Xunit;
using Xunit.Abstractions;

namespace Mx5.Sim.Tests;

/// <summary>AI drivers on the real circuits (ADR-062).</summary>
public class RaceTests(ITestOutputHelper log)
{
    public static string Csv(string id) => ParameterDatabase.FindRepoFile(Path.Combine("track", "geometry", (id.StartsWith("kt_") ? "" : "uk_") + id + ".csv"));

    public static RaceLine LineOf(string id) => LineIn(Csv(id));

    public static RaceLine LineIn(string csv)
    {
        var rows = File.ReadLines(csv).Where(l => l.Length > 0 && (char.IsDigit(l[0]) || l[0] == '-'))
            .Select(l => l.Split(',').Select(t => double.Parse(t, CultureInfo.InvariantCulture)).ToArray()).ToArray();
        double[] C(int k) => rows.Select(r => r[k]).ToArray();
        return new RaceLine(C(1), C(2), C(3), C(4), C(5), File.ReadLines(csv).First().EndsWith(",bowl_m") ? C(7) : null);
    }

    private static Vehicle Car(RoadSurface road)
    {
        var v = TestCar.Make();
        v.AutoClutch = true;
        v.Ground = road;
        return v;
    }

    public static void Place(Vehicle v, RaceLine l, int i, double off, double speed = 0)
    {
        var (x, y) = l.At(l.Mod(i), off);
        int q = l.Mod(i);
        v.Reset(x, y, Math.Atan2(-l.Nx[q], l.Ny[q]), speed, speed > 25 ? 4 : 1);
    }

    [Theory]
    [InlineData("brands_hatch", 0.91)]
    [InlineData("cadwell", 0.88)]
    [InlineData("silverstone", 0.91)]
    [InlineData("knockhill", 0.70)]
    [InlineData("brooklands", 0.91)]
    public void ADriverLapsOnTheRoad(string id, double pace)
    {
        var line = LineOf(id);
        var v = Car(RoadSurface.Load(Csv(id)));
        Place(v, line, -10, 0);
        var d = new RaceDriver(v, line, pace);
        d.Placed();
        var all = new Rival[1];
        const double dt = 1.0 / SimInfo.TickRateHz;
        double t = 0, start = 0, worst = 0, top = 0;
        int lap = 0, was = d.Index, worstAt = 0, offTicks = 0;
        double under = 0; int n = 0;
        var clock = Stopwatch.StartNew();
        while (lap < 3 && t < 700)
        {
            all[0] = d.Seen(2.0, 0.9, dt);
            v.Tick(d.Drive(all, 1, 0, dt));
            d.Look();
            t += dt;
            top = Math.Max(top, all[0].Speed);
            double past = Math.Max(d.Off - line.HalfL[d.Index], -d.Off - line.HalfR[d.Index]);
            if (past > worst || t < dt * 2) { worst = past; worstAt = d.Index; }
            if (past > 0.9) offTicks++;
            under += d.PlannedSpeed(d.Index) - all[0].Speed; n++;
            if (was > line.Count - 40 && d.Index < 40) { lap++; if (lap == 2) start = t; }
            was = d.Index;
        }
        double plan = 0;
        for (int i = 0; i < line.Count; i++) plan += line.StepM / d.PlannedSpeed(i);
        log.WriteLine($"{id} pace {pace}: lap {t - start:0.00} s (plan {plan:0.00}), top {top * 3.6:0} km/h, furthest past the edge {worst:0.00} m at {worstAt * line.StepM:0} m, off {offTicks * dt:0.0} s, mean below plan {under / n:0.0} m/s, mu {d.Limits.MuLat:0.00}, {clock.Elapsed.TotalMicroseconds / n:0} us a tick");
        Assert.True(lap == 3, "three crossings of the line");
        Assert.Equal(0, offTicks);
        Assert.InRange((t - start) / plan, 0.95, 1.12);
    }

    private static RaceField Field(string id, int cars, int laps, double pace)
    {
        var line = LineOf(id);
        var road = RoadSurface.Load(Csv(id));
        var f = new RaceField(line, laps, 1.0 / SimInfo.TickRateHz, 5);
        for (int k = 0; k < cars; k++)
        {
            var v = new Vehicle(TestCar.Make().Spec, TestCar.Make().Settings, SimInfo.TickRateHz, 4) { AutoClutch = true, Ground = road };
            f.Entries.Add(new RaceEntry { Name = $"{k}", Driver = new RaceDriver(v, line, pace - 0.01 * k / cars) });
        }
        f.ToGrid();
        return f;
    }

    /// <summary>The kart grid is tighter than the cars' (the track's "grid" in its json): 14 karts still start clear of each other and on the road.</summary>
    [Fact]
    public void TheKartGridIsTightAndNobodyTouches()
    {
        var line = LineOf("kt_daytona_mk");
        using var doc = System.Text.Json.JsonDocument.Parse(File.ReadAllText(Path.ChangeExtension(Csv("kt_daytona_mk"), ".json")));
        var g = doc.RootElement.GetProperty("grid");
        double half = g.GetProperty("car_half_len_m").GetDouble(), wide = g.GetProperty("box_half_width_m").GetDouble();
        var f = new RaceField(line, 1, 1.0 / SimInfo.TickRateHz, 5) { FirstM = g.GetProperty("first_m").GetDouble() + half, GapM = g.GetProperty("gap_m").GetDouble() };
        var at = Enumerable.Range(0, 14).Select(f.GridPlace).Select(p => (P: line.At(p.Index, p.Off), p.Index, p.Off)).ToArray();
        for (int a = 0; a < at.Length; a++)
        {
            Assert.True(Math.Abs(at[a].Off) + wide <= Math.Min(line.HalfL[at[a].Index], line.HalfR[at[a].Index]), $"box {a + 1} is on the road");
            for (int b = a + 1; b < at.Length; b++)
            {
                int q = at[a].Index;
                double dx = at[b].P.X - at[a].P.X, dy = at[b].P.Y - at[a].P.Y;
                double along = Math.Abs(dx * line.Ny[q] - dy * line.Nx[q]), across = Math.Abs(dx * line.Nx[q] + dy * line.Ny[q]);
                Assert.True(along > 2 * half + 0.1 || across > 2 * wide + 0.1, $"karts {a + 1} and {b + 1}: {along:F2} m along, {across:F2} m across");
            }
        }
    }

    [Fact]
    public void ARaceRunsToTheFlagAndIsRepeatable()
    {
        double[] Run()
        {
            var f = Field("knockhill", 6, 1, 0.85);
            while (f.State != RaceField.Phase.Finished && f.TimeS < 200) f.Step();
            Assert.Equal(RaceField.Phase.Finished, f.State);
            Assert.All(f.Entries, e => Assert.True(e.Finished && e.Laps == 1));
            var order = f.Order().Select(k => f.Entries[k].FinishS).ToArray();
            Assert.Equal(order.OrderBy(t => t), order);
            return [.. f.Entries.Select(e => e.FinishS)];
        }
        Assert.Equal(Run(), Run());                              // cars are stepped in parallel: must not matter
    }

    [Fact]
    public void ContactKeepsMomentumAndPartsTheCars()
    {
        var line = LineOf("silverstone");
        var road = RoadSurface.Load(Csv("silverstone"));
        Vehicle a = Car(road), b = Car(road);
        Place(a, line, 100, 0, 30);
        Place(b, line, 100, 0, 26);
        double yaw = Math.Atan2(-line.Nx[100], line.Ny[100]);
        b.Reset(a.State.PositionE.X + 3.8 * Math.Cos(yaw), a.State.PositionE.Y + 3.8 * Math.Sin(yaw), yaw, 26, 4);
        var before = a.Spec.MassKg * a.State.VelocityE + b.Spec.MassKg * b.State.VelocityE;
        var da = new RaceDriver(a, line, 0.9); var db = new RaceDriver(b, line, 0.9);
        da.Placed(); db.Placed();
        const double dt = 1.0 / SimInfo.TickRateHz;
        Assert.True(CarContact.Resolve(a, b, da.Seen(1.96, 0.87, dt), db.Seen(1.96, 0.87, dt), 0.15, 0.35, out double closing));
        Assert.InRange(closing, 3.5, 4.5);
        var after = a.Spec.MassKg * a.State.VelocityE + b.Spec.MassKg * b.State.VelocityE;
        Assert.InRange((after - before).Length, 0, 1);           // of about 60 000 N s
        Assert.True(b.State.VelocityE.Length > a.State.VelocityE.Length, "the one in front pulls clear");
    }
}
