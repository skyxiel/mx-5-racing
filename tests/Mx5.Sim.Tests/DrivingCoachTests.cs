using System;
using System.Collections.Generic;
using System.Linq;
using Mx5.Sim.Model;
using Mx5.Sim.Race;
using Mx5.Sim.Road;
using Xunit;
using Xunit.Abstractions;

namespace Mx5.Sim.Tests;

/// <summary>The driving line and the tips (ADR-180).</summary>
public class DrivingCoachTests(ITestOutputHelper log)
{
    private static Vehicle Car(string id, string preset = "cup_spec") =>
        new(CatalogueTests.G.Apply(CatalogueTests.G.Preset(preset).Selection).Spec, TestCar.Make().Settings, SimInfo.TickRateHz, 4) { AutoClutch = true, Ground = RoadSurface.Load(RaceTests.Csv(id)) };

    private static DrivingCoach Brands() => new(Car("brands_hatch"), RaceTests.LineOf("brands_hatch"));

    /// <summary>A lap the computer practised, driven through the real physics, is judged as a good one.</summary>
    [Theory]
    [InlineData("brands_hatch", "cup_spec")]
    [InlineData("cadwell", "road_stock")]
    [InlineData("knockhill", "seven_stock")]
    public void ThePlanFitsWhatTheCarCanDo(string id, string preset)
    {
        var line = RaceTests.LineOf(id);
        var f = FastLap.Find(Car(id, preset), line, 10);
        var c = new DrivingCoach(Car(id, preset), line);
        log.WriteLine($"{id} {preset}: plan {c.PlanLapS:F2} s, computer {f.LapS:F2} s, {c.Corners.Count} corners");
        Assert.InRange(c.PlanLapS, 0.93 * f.LapS, 1.03 * f.LapS);
        int hint = -1, faults = 0, judged = 0;
        foreach (var p in f.Points)
        {
            int i = line.Nearest(p.X, p.Y, ref hint);
            var r = c.Record(i, (p.X - line.X[i]) * line.Nx[i] + (p.Y - line.Y[i]) * line.Ny[i], p.T, p.Speed, p.Throttle, p.Brake);
            if (r == null) continue;
            judged++;
            if (r.Fault != CoachFault.None) faults++;
            log.WriteLine($"  corner {r.Corner + 1}: {r.TimeS:F2} s, lost {r.LostS:F2}, {r.Fault} {r.Amount:F1}, slowest {r.SlowestMs:F1} plan {r.PlanSlowestMs:F1}");
            Assert.True(Math.Abs(r.LostS) < 0.12 * r.TimeS);
        }
        Assert.InRange(judged, c.Corners.Count - 2, c.Corners.Count);
        Assert.True(faults <= c.Corners.Count / 2);
    }

    /// <summary>Every bend once, in order from the start line, and the pieces join up to the whole lap.</summary>
    [Fact]
    public void CornersCoverTheLap()
    {
        var c = Brands();
        double sum = c.Corners.Sum(k => c.PlanTime(k.From, k.To));
        Assert.InRange(c.Corners.Count, 7, 10);
        Assert.Equal(c.PlanLapS, sum, 1);
        Assert.Equal(-1, c.Corners[0].Side);                     // Paddock Hill, Druids: right; Graham Hill: left
        Assert.Equal(-1, c.Corners[1].Side);
        Assert.Equal(1, c.Corners[2].Side);
        Assert.All(c.Corners, k => Assert.InRange(k.Gear, 1, 6));
        Assert.Equal(1, c.NextCorner(c.Corners[0].Apex + 1));
        Assert.Equal(0, c.NextCorner(c.Corners[^1].Apex + 1));
    }

    /// <summary>The colours follow the speed the car really has.</summary>
    [Fact]
    public void TheLineAnswersToTheSpeed()
    {
        var c = Brands();
        var k = c.Corners[1];
        int back = (int)(80 / c.Line.StepM), from = c.Line.Mod(k.From - back);
        double plan = c.PlannedMs(from);
        int Red(double speed)
        {
            var p = new float[160];
            c.Ahead(from, speed, p);
            Assert.All(p, x => Assert.InRange(x, -1, 1));
            return Array.FindIndex(p, x => x < -0.3);
        }
        int as_ = Red(plan), fast = Red(1.15 * plan), slow = Red(0.6 * plan);
        log.WriteLine($"red from {as_ * c.Line.StepM:F0} m at the plan's speed, {fast * c.Line.StepM:F0} m faster, {slow * c.Line.StepM:F0} m slower; plan brakes at {back * c.Line.StepM:F0} m");
        Assert.InRange(as_, back - 5, back + 5);
        Assert.True(fast >= 0 && fast < as_ - 3);
        Assert.True(slow > as_ + 3);
    }

    // A made-up way through corner 2 (Druids), from the plan with one thing changed.
    private static CoachResult Drive(DrivingCoach c, int corner, Func<int, double>? speed = null, Func<int, double>? off = null, Func<int, double>? gas = null, Func<int, double>? brake = null)
    {
        var k = c.Corners[corner];
        double t = 0;
        CoachResult? r = null;
        int n = c.Line.Mod(k.To - k.From);
        for (int d = -35; d <= n + 1 && r == null; d++)
        {
            int i = c.Line.Mod(k.From + d);
            double v = speed?.Invoke(d) ?? c.PlannedMs(i);
            bool slowing = c.PlannedMs(i + 1) < c.PlannedMs(i) - 0.02;
            r = c.Record(i, off?.Invoke(d) ?? c.Line.Offset[i], t, v, gas?.Invoke(d) ?? (slowing ? 0 : 1), brake?.Invoke(d) ?? (slowing ? 0.8 : 0));
            t += c.Line.StepM / v;
        }
        return Assert.IsType<CoachResult>(r);
    }

    [Fact]
    public void AGoodCornerHasNoFault()
    {
        var c = Brands();
        var r = Drive(c, 1);
        Assert.Equal(CoachFault.None, r.Fault);
        Assert.InRange(r.LostS, -0.1, 0.1);
    }

    [Fact]
    public void BrakingEarlyIsNamedWithItsDistance()
    {
        var c = Brands();
        var k = c.Corners[1];
        int early = (int)(40 / c.Line.StepM);
        double At(int d) => d >= c.Line.Mod(k.Apex - k.From) ? c.PlannedMs(k.From + d) : Math.Max(c.PlannedMs(k.From + Math.Min(d + early, c.Line.Mod(k.Apex - k.From))), k.ApexMs);
        var r = Drive(c, 1, speed: d => d < -early ? c.PlannedMs(k.From) : At(d), brake: d => d >= -early && d < 0 || c.PlannedMs(k.From + d + 1) < c.PlannedMs(k.From + d) - 0.02 ? 0.8 : 0);
        log.WriteLine(r.ToString());
        Assert.Equal(CoachFault.BrakedEarly, r.Fault);
        Assert.InRange(r.Amount, 30, 50);
        Assert.True(r.LostS > 0.1);
    }

    [Fact]
    public void BrakingLateAndMissingTheInsideIsNamed()
    {
        var c = Brands();
        var k = c.Corners[1];
        int late = (int)(16 / c.Line.StepM), a = c.Line.Mod(k.Apex - k.From);
        var r = Drive(c, 1, speed: d => d < 0 ? c.PlannedMs(k.From + d) : d <= late ? c.PlannedMs(k.From) : 0.97 * c.PlannedMs(k.From + d), off: d => c.Line.Offset[c.Line.Mod(k.From + d)] - 2 * k.Side * (Math.Abs(d - a) < 8 ? 1 : 0),
            brake: d => d >= late && d < a ? 1 : 0);
        log.WriteLine(r.ToString());
        Assert.Equal(CoachFault.BrakedLate, r.Fault);
        Assert.InRange(r.Amount, 12, 24);
    }

    [Fact]
    public void ASlowMiddleIsNamed()
    {
        var c = Brands();
        var k = c.Corners[1];
        var r = Drive(c, 1, speed: d => Math.Min(c.PlannedMs(k.From + d), c.PlannedMs(k.From + d) < 1.15 * k.ApexMs ? 0.85 * k.ApexMs : 99));
        log.WriteLine(r.ToString());
        Assert.Equal(CoachFault.SlowMiddle, r.Fault);
        Assert.InRange(r.Amount, 2, 3.5);
    }

    [Fact]
    public void ALateThrottleIsNamed()
    {
        var c = Brands();
        var k = c.Corners[1];
        int a = c.Line.Mod(k.Apex - k.From), wait = (int)(50 / c.Line.StepM);
        var r = Drive(c, 1, speed: d => d <= a ? c.PlannedMs(k.From + d) : d < a + wait ? k.ApexMs : Math.Max(c.PlannedMs(k.From + d - wait), k.ApexMs), gas: d => d > a && d < a + wait ? 0.2 : d > a ? 1 : 0);
        log.WriteLine(r.ToString());
        Assert.Equal(CoachFault.LateThrottle, r.Fault);
        Assert.InRange(r.Amount, 15, 50);
    }

    [Fact]
    public void LeavingTheRoadComesFirst()
    {
        var c = Brands();
        var k = c.Corners[1];
        int a = c.Line.Mod(k.Apex - k.From);
        var r = Drive(c, 1, off: d => d > a + 10 && d < a + 25 ? c.Line.HalfL[c.Line.Mod(k.From + d)] + 1 : c.Line.Offset[c.Line.Mod(k.From + d)]);
        Assert.Equal(CoachFault.Wide, r.Fault);
        Assert.Equal(1, r.WideM, 1);
    }

    /// <summary>A bend that was not driven whole is not judged: after a reset, or a jump along the lap.</summary>
    [Fact]
    public void HalfACornerIsNotJudged()
    {
        var c = Brands();
        var k = c.Corners[1];
        double t = 0;
        for (int i = k.Apex; i <= k.To + 1; i++) Assert.Null(c.Record(i, 0, t += 0.1, 20, 1, 0));
        c.Clear();
        for (int i = k.From - 5; i < k.Apex; i++) Assert.Null(c.Record(i, 0, t += 0.1, 20, 1, 0));
        for (int i = k.Apex + 30; i <= k.To + 1; i++) Assert.Null(c.Record(i, 0, t += 0.1, 20, 1, 0));
    }

    /// <summary>A road from A to B: nothing is looked for on the way back that closes it.</summary>
    [Fact]
    public void AStageEndsAtItsFinish()
    {
        var road = StageRoad("uks_shelsley");
        double[] C(int k) => [.. road.Select(x => x[k])];
        var line = OpenRoad.Close(C(1), C(2), C(3), C(4), C(5));
        int last = Array.FindIndex(C(0), s => s >= 914);
        var c = new DrivingCoach(Car("brands_hatch"), line, last: last);
        Assert.NotEmpty(c.Corners);
        Assert.All(c.Corners, k => Assert.InRange(k.To, k.Apex, last));
        Assert.Equal(-1, c.NextCorner(last));
        Assert.InRange(c.PlanLapS, 20, 60);
    }

    private static List<double[]> StageRoad(string id) => [.. System.IO.File.ReadLines(Parameters.ParameterDatabase.FindRepoFile(System.IO.Path.Combine("track", "geometry", id + ".csv"))).Skip(1)
        .Select(l => l.Split(',').Take(6).Select(t => double.Parse(t, System.Globalization.CultureInfo.InvariantCulture)).ToArray())];

    /// <summary>A wet road: lower speeds, and the corners are found again.</summary>
    [Fact]
    public void LessGripMeansBrakingSooner()
    {
        var c = Brands();
        double dry = c.PlanLapS, apex = c.Corners[1].ApexMs;
        c.SetGrip(0.7);
        Assert.True(c.PlanLapS > 1.05 * dry && c.Corners[1].ApexMs < 0.9 * apex);
    }
}
