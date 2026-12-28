using System;
using System.Linq;
using Mx5.Sim.Model;
using Mx5.Sim.Parameters;
using Mx5.Sim.Race;
using Mx5.Sim.Road;
using Xunit;
using Xunit.Abstractions;

namespace Mx5.Sim.Tests;

/// <summary>Curved bankings (bowl_m, ADR-085) and Brooklands.</summary>
public class BankingTests(ITestOutputHelper log)
{
    private const double Ft = 0.3048, Mph = 0.44704;

    /// <summary>A round track turning left, its right edge rising by this much over a width of 100 ft.</summary>
    private static (RaceLine Line, RoadSurface Road) Circle(double radius, double rise)
    {
        const int n = 1200;
        double len = 2 * Math.PI * radius, half = 50 * Ft;
        double[] A(Func<double, double> f) => [.. Enumerable.Range(0, n).Select(i => f(2 * Math.PI * i / n))];
        double[] x = A(t => radius * Math.Sin(t)), y = A(t => radius * (1 - Math.Cos(t))), z = A(_ => rise / 4), w = A(_ => half), b = A(_ => -rise), none = A(_ => 0);
        return (new RaceLine(x, y, z, w, w, b), RoadSurface.FromSamples("bowl", len, A(t => t * radius), x, y, z, none, w, w, bowlM: b));
    }

    /// <summary>The parabola with the published height and width gives the published angle; the inner edge is level; beyond the edges it carries on straight.</summary>
    [Fact]
    public void MembersBankingHasItsPublishedShape()
    {
        var (_, road) = Circle(1050 * Ft, (28 + 8 / 12.0) * Ft);
        int hint = -1;
        double half = 50 * Ft;
        var low = road.Sample(0, half, ref hint); var lip = road.Sample(0, -half + 1e-6, ref hint);
        var inside = road.Sample(0, half + 4, ref hint); var beyond = road.Sample(0, -half - 2, ref hint);
        double angle = Math.Acos(lip.Normal.Z) * 180 / Math.PI;
        log.WriteLine($"rise {lip.Height - low.Height:F3} m, top angle {angle:F1} deg");
        Assert.Equal(8.738, lip.Height - low.Height, 3);
        Assert.InRange(angle, 29, 31);
        Assert.Equal(1, low.Normal.Z, 6);
        Assert.Equal(low.Height, inside.Height, 6);
        Assert.Equal(lip.Height + 2 * 2 * 8.738 / (2 * half), beyond.Height, 3);
    }

    /// <summary>The normal is the gradient of the height everywhere on the real track, also where a banking begins.</summary>
    [Fact]
    public void NormalIsTheGradientOnBrooklands()
    {
        var road = RoadSurface.Load(RaceTests.Csv("brooklands"));
        double worst = 0;
        for (double s = 1; s < road.LengthM; s += 37.3)
            foreach (double e in new[] { -14.0, -7, 0, 6, 14 })
            {
                var (cx, cy, _) = road.CentreAt(s);
                double h = road.HeadingAt(s), x = cx - e * Math.Sin(h), y = cy + e * Math.Cos(h);
                int k = -1;
                double H(double px, double py) => road.Sample(px, py, ref k).Height;
                var g = road.Sample(x, y, ref k);
                const double d = 0.01;
                double gx = (H(x + d, y) - H(x - d, y)) / (2 * d), gy = (H(x, y + d) - H(x, y - d)) / (2 * d);
                worst = Math.Max(worst, Math.Max(Math.Abs(gx + g.Normal.X / g.Normal.Z), Math.Abs(gy + g.Normal.Y / g.Normal.Z)));
            }
        log.WriteLine($"worst slope error {worst:E2}");
        Assert.True(worst < 2e-4);
    }

    /// <summary>Speeds the designer's banking allows by friction, against the table in RR-270 (Note 104B).</summary>
    [Theory]
    [InlineData(1090, 30, 0.0, 97)]
    [InlineData(1090, 30, 0.2, 120)]
    [InlineData(1090, 30, 0.4, 144)]
    [InlineData(1590, 20, 0.0, 93)]
    [InlineData(1590, 20, 0.2, 120)]
    [InlineData(1590, 20, 0.4, 146)]
    public void CornerSpeedMatchesThePublishedTable(double radiusFt, double deg, double friction, double mph)
    {
        double rise = Math.Tan(deg * Math.PI / 180) * 100 * Ft / 2;      // this slope at the lip
        var (line, _) = Circle(radiusFt * Ft, rise);
        var car = new CarLimits(friction, friction, 100, 0, 0, 150);
        double v = line.CornerSpeed(0, 1 / (radiusFt * Ft), car, 1, -50 * Ft);
        log.WriteLine($"{v / Mph:F1} mph, published {mph}");
        Assert.InRange(v / Mph, mph - 1.5, mph + 1.5);
    }

    /// <summary>The car itself: at the speed where the slope does all the turning, the tyres carry next to no side force, and more load than on the level.</summary>
    [Fact]
    public void ACarNeedsNoGripAtTheBankingsOwnSpeed()
    {
        double radius = 1050 * Ft, rise = 8.738, off = -10;
        var (line, road) = Circle(radius, rise);
        double slope = rise * -RoadSurface.BowlAt(off, 50 * Ft, 50 * Ft, -1).Slope, r = radius - off, v0 = Math.Sqrt(9.80665 * r * slope);
        var v = TestCar.Make();
        v.AutoClutch = true; v.Ground = road;
        RaceTests.Place(v, line, 0, off, v0);
        var d = new RaceDriver(v, line, 0.9);
        d.Placed();
        var all = new Rival[1];
        double side = 0, load = 0; int n = 0;
        const double dt = 1.0 / SimInfo.TickRateHz;
        for (int k = 0; k < 240 * 12; k++)
        {
            all[0] = d.Seen(2, 0.9, dt);
            var u = d.Drive(all, 1, 0, dt);
            u.Throttle = Math.Clamp((v0 - all[0].Speed) * 0.4 + 0.3, 0, 1); u.Brake = 0;
            // Hold the lane: the driver's own steering aims for the racing line, so steer for a circle here.
            double e = d.Off - off;
            u.SteerCmd = Math.Clamp((v.Spec.WheelbaseM / r - 0.010 * e - 0.05 * all[0].OffRate) / v.Spec.RoadWheelLockRad, -1, 1);
            v.Tick(u);
            d.Look();
            if (k > 240 * 8) { side += v.Diag.Fy.Sum(); load += v.Diag.NormalLoad.Sum(); n++; }
        }
        double lat = side / n / (v.MassKg * 9.80665), up = load / n / (v.MassKg * 9.80665), wants = Math.Sqrt(1 + slope * slope);
        log.WriteLine($"{v0 / Mph:F0} mph at {Math.Atan(slope) * 180 / Math.PI:F1} deg: side force {lat:F3} of the weight, load {up:F3} (wants {wants:F3}), off {d.Off:F2} m");
        Assert.InRange(d.Off, off - 1.5, off + 1.5);
        Assert.True(Math.Abs(lat) < 0.05);
        Assert.InRange(up, wants - 0.03, wants + 0.05);
    }

    [Fact]
    public void AFieldRacesOnTheBankings()
    {
        var line = RaceTests.LineOf("brooklands");
        var road = RoadSurface.Load(RaceTests.Csv("brooklands"));
        var f = new RaceField(line, 2, 1.0 / SimInfo.TickRateHz, 5);
        for (int k = 0; k < 10; k++)
        {
            var v = TestCar.Make();
            v.AutoClutch = true; v.Ground = road;
            f.Entries.Add(new RaceEntry { Name = $"{k}", Driver = new RaceDriver(v, line, 0.92 - 0.004 * k) });
        }
        f.ToGrid();
        double furthest = 0, tilt = 1; int passes = 0; bool restarted = false;
        var was = f.Order().ToArray();
        for (int k = 0; f.State != RaceField.Phase.Finished && f.TimeS < 300; k++)
        {
            f.Step();
            if (k % 24 != 0) continue;
            foreach (var e in f.Entries)
            {
                int i = e.Driver.Index;
                furthest = Math.Max(furthest, Math.Max(e.Driver.Off - line.HalfL[i], -e.Driver.Off - line.HalfR[i]));
                tilt = Math.Min(tilt, e.Car.State.OrientationEB.ToMatrix().M22);
            }
            var now = f.Order().ToArray();
            passes += now.Zip(was).Count(p => p.First != p.Second);
            was = now;
        }
        log.WriteLine($"finished {f.State} at {f.TimeS:F1} s, {passes} changes of place, furthest past the edge {furthest:F2} m, most tilted {Math.Acos(tilt) * 180 / Math.PI:F0} deg, last hit {f.LastHitMs:F1} m/s, times {string.Join(" ", f.Entries.Select(e => e.FinishS.ToString("F1")))}");
        Assert.Equal(RaceField.Phase.Finished, f.State);
        Assert.All(f.Entries, e => Assert.True(e.Finished));
        Assert.True(furthest < 0.9, "nobody leaves the concrete");
        Assert.True(tilt > Math.Cos(35 * Math.PI / 180), "nobody rolls over");
    }

    /// <summary>After a spin or a rescue a car can be left standing on the steepest part: it must stay on its wheels and get going again.</summary>
    [Theory]
    [InlineData(3450.0, -13.0)]
    [InlineData(1300.0, -13.0)]
    public void ACarDrivesOffFromStandingOnTheBanking(double s, double off)
    {
        var line = RaceTests.LineOf("brooklands");
        var v = TestCar.Make();
        v.AutoClutch = true; v.Ground = RoadSurface.Load(RaceTests.Csv("brooklands"));
        RaceField.Put(v, line, (int)(s / line.StepM), off);
        var d = new RaceDriver(v, line, 0.9);
        d.Placed();
        var all = new Rival[1];
        const double dt = 1.0 / SimInfo.TickRateHz;
        double furthest = -99;
        for (int k = 0; k < 240 * 12; k++)
        {
            all[0] = d.Seen(2, 0.9, dt);
            v.Tick(d.Drive(all, 1, 0, dt));
            d.Look();
            furthest = Math.Max(furthest, Math.Max(d.Off - line.HalfL[d.Index], -d.Off - line.HalfR[d.Index]));
        }
        log.WriteLine($"{all[0].Speed:F1} m/s after 12 s, furthest past the edge {furthest:F2} m");
        Assert.True(all[0].Speed > 20 && furthest < 0.5);
    }
}
