using System;
using System.IO;
using System.Linq;
using Mx5.Sim.Model;
using Mx5.Sim.Parameters;
using Mx5.Sim.Road;
using Mx5.Sim.Surface;
using Xunit;

namespace Mx5.Sim.Tests;

/// <summary>Roads with two ends: hill climbs and rally stages ("closed": false in the track file).</summary>
public class OpenRoadTests
{
    /// <summary>A quarter circle of 100 m radius, climbing 5 %, stations from −10 m.</summary>
    private static RoadSurface Quarter()
    {
        const double r = 100, first = -10, spacing = 2;
        int n = 80;
        var s = Enumerable.Range(0, n).Select(k => first + k * spacing).ToArray();
        double[] F(Func<double, double> f) => s.Select(f).ToArray();
        return RoadSurface.FromSamples("quarter", s[^1], s, F(v => r * Math.Sin(v / r)), F(v => r * (1 - Math.Cos(v / r))),
            F(v => 0.05 * v), F(_ => 0.0), F(_ => 2.5), F(_ => 2.5), closed: false);
    }

    [Fact]
    public void StationOffsetHeightAndSlopeAreRight()
    {
        var road = Quarter();
        foreach (double s in new[] { 0.0, 21.3, 75.0, 120.7 })
            foreach (double e in new[] { -2.0, 0.0, 1.5 })
            {
                double x = (100 - e) * Math.Sin(s / 100), y = 100 - (100 - e) * Math.Cos(s / 100);
                int hint = -1;
                var g = road.Sample(x, y, ref hint);
                Assert.InRange(g.StationM - s, -0.01, 0.01);
                Assert.InRange(g.LateralM - e, -0.01, 0.01);
                Assert.InRange(g.Height - 0.05 * s, -0.01, 0.01);
                Assert.Equal(SurfaceId.Road, g.Surface);
                double grade = -(g.Normal.X * Math.Cos(s / 100) + g.Normal.Y * Math.Sin(s / 100)) / g.Normal.Z;
                Assert.InRange(grade - 0.05 * 100 / (100 - e), -0.001, 0.001);
            }
    }

    [Fact]
    public void BeyondTheEndsTheRoadRunsStraightOnAndNeverWraps()
    {
        var road = Quarter();
        int hint = 0;
        var before = road.Sample(road.CentreAt(-30).X, road.CentreAt(-30).Y, ref hint);
        Assert.InRange(before.StationM, -30.01, -29.99);
        Assert.InRange(before.Height, -1.51, -1.49);
        var end = road.LengthM + 25;
        hint = -1;
        var after = road.Sample(road.CentreAt(end).X, road.CentreAt(end).Y, ref hint);
        Assert.InRange(after.StationM - end, -0.01, 0.01);
        Assert.InRange(after.Height - 0.05 * end, -0.01, 0.01);
        Assert.Equal((2.5, 2.5), road.HalfWidthsAt(end));
    }

    public static TheoryData<string> Stages()
    {
        var data = new TheoryData<string>();
        foreach (string f in Directory.GetFiles(Dir, "uks_*.csv").Order()) data.Add(Path.GetFileNameWithoutExtension(f));
        return data;
    }

    private static string Dir => Path.GetDirectoryName(ParameterDatabase.FindRepoFile(Path.Combine("track", "geometry", "uk_stages.json")))!;

    [Theory, MemberData(nameof(Stages))]
    public void StageFilesLoadAndFollowTheRoad(string id)
    {
        var road = RoadSurface.Load(Path.Combine(Dir, id + ".csv"));
        Assert.False(road.Closed);
        Assert.Equal(-10, road.FirstStationM, 3);
        int hint = -1;
        double last = -11;
        for (double s = -10; s <= road.LengthM; s += 1)          // driven from end to end, as a car would
        {
            var c = road.CentreAt(s);
            var g = road.Sample(c.X, c.Y, ref hint);
            Assert.True(Math.Abs(g.StationM - s) < 0.05 && Math.Abs(g.LateralM) < 0.01, $"{id}: s {s} found {g.StationM} e {g.LateralM}");
            Assert.True(g.StationM > last);
            last = g.StationM;
            Assert.True(Math.Abs(road.HeightAlong(s).DzDs) < 0.20, $"{id}: slope {road.HeightAlong(s).DzDs:P0} at {s}");
        }
    }
}
