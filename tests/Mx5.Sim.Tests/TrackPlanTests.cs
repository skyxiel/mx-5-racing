using System;
using System.IO;
using System.Linq;
using Mx5.Sim.Road;
using Xunit;
using P = Mx5.Sim.Road.TrackPlan.Point;

namespace Mx5.Sim.Tests;

/// <summary>Tracks drawn in the track builder (ADR-120).</summary>
public class TrackPlanTests
{
    private static P[] Loop(double a = 260, double b = 150, double z = 0, double w = 10) =>
        [.. Enumerable.Range(0, 10).Select(k => new P(a * Math.Cos(k * Math.PI / 5), b * Math.Sin(k * Math.PI / 5), z * Math.Sin(k * Math.PI / 5), w, false))];

    [Fact]
    public void PassesThroughItsPointsInEvenSteps()
    {
        var pts = Loop(z: 6);
        var t = new TrackPlan(pts, 10);
        Assert.Empty(t.Problems);
        for (int k = 0; k < pts.Length; k++)
        {
            int i = t.At[k];
            Assert.InRange(Math.Sqrt(Math.Pow(t.X[i] - pts[k].X, 2) + Math.Pow(t.Y[i] - pts[k].Y, 2)), 0, 2.5);
            Assert.InRange(Math.Abs(t.Z[i] - pts[k].Z), 0, 0.6);
        }
        for (int i = 0; i < t.Count; i++)
        {
            int j = (i + 1) % t.Count;
            Assert.InRange(Math.Sqrt(Math.Pow(t.X[i] - t.X[j], 2) + Math.Pow(t.Y[i] - t.Y[j], 2)), 1.9, 2.1);
        }
    }

    [Fact]
    public void SaysWhatIsWrong()
    {
        string First(P[] p) => new TrackPlan(p, 10).Problems.Select(q => q.Text).FirstOrDefault() ?? "";
        Assert.Contains("at least 4", First(Loop()[..3]));
        Assert.Contains("at least 400", First(Loop(40, 40)));
        Assert.Contains("longest", First(Loop(2000, 1500)));
        Assert.Contains("into itself", First([new(0, 0, 0, 10, false), new(300, 300, 0, 10, false), new(300, 0, 0, 10, false), new(0, 300, 0, 10, false)]));
        var steep = Loop(); steep[3] = steep[3] with { Z = 60 };
        Assert.Contains("steep", First(steep));
        var bad = Loop(); bad[2] = bad[2] with { X = double.NaN, Width = 1e9 };        // a damaged file must not crash the game
        _ = new TrackPlan(bad, double.NaN);
        var twice = Loop(); twice[2] = twice[1];
        Assert.Contains("on top", First(twice));
    }

    [Fact]
    public void BarriersNeverStandOnTheRoad()
    {
        // A long hairpin: the two straights are 34 m apart, middle to middle.
        P[] pts = [new(0, 0, 0, 10, false), new(120, 0, 0, 10, false), new(260, 0, 0, 10, false), new(280, 17, 0, 10, false), new(260, 34, 0, 10, false), new(120, 34, 0, 10, false), new(30, 50, 0, 10, false), new(-50, 62, 0, 10, false), new(-100, 30, 0, 10, false), new(-60, 0, 0, 10, false)];
        var t = new TrackPlan(pts, 14);
        Assert.Empty(t.Problems);
        foreach (int side in new[] { 1, -1 })
        {
            var off = t.Barrier(side);
            for (int i = 0; i < t.Count; i++)
            {
                int a = (i + t.Count - 1) % t.Count, b = (i + 1) % t.Count;
                double tx = t.X[b] - t.X[a], ty = t.Y[b] - t.Y[a], l = Math.Sqrt(tx * tx + ty * ty), o = side * (t.Half[i] + off[i]);
                double x = t.X[i] - ty / l * o, y = t.Y[i] + tx / l * o;
                for (int j = 0; j < t.Count; j++) Assert.True(Math.Sqrt(Math.Pow(x - t.X[j], 2) + Math.Pow(y - t.Y[j], 2)) > t.Half[j] + 1, $"barrier on the road at {i}, {j}");
                Assert.True(Math.Abs(off[i] - off[b]) <= 0.51);
            }
        }
    }

    [Fact]
    public void TheSimDrivesOnTheFilesAndTheLandStaysUnderTheRoad()
    {
        string dir = Path.Combine(Path.GetTempPath(), "mx5_trackplan_" + Guid.NewGuid().ToString("N"));
        try
        {
            var pts = Loop(300, 170, 9);
            pts[4] = pts[4] with { Dirt = true };
            var t = new TrackPlan(pts, 10);
            t.WriteRoad(dir, "t", "Test \"track\"");
            byte[] cover = []; int cw = 0;
            t.WriteGround(dir, "t", (_, b, w, _) => { cover = b; cw = w; });
            var road = RoadSurface.Load(Path.Combine(dir, "t.csv"));
            Assert.Equal(t.Length, road.LengthM, 2);
            Assert.Equal("Test \"track\"", road.Name);
            using var doc = System.Text.Json.JsonDocument.Parse(File.ReadAllText(Path.Combine(dir, "t_ground.json")));
            var r = doc.RootElement;
            double x0 = r.GetProperty("x0_m").GetDouble(), y0 = r.GetProperty("y0_m").GetDouble();
            int nx = r.GetProperty("nx").GetInt32(), ny = r.GetProperty("ny").GetInt32();
            var bytes = File.ReadAllBytes(Path.Combine(dir, "t_ground.f32"));
            Assert.Equal(4 * nx * ny, bytes.Length);
            Assert.Equal(4 * cw * ((ny - 1) * 3), cover.Length);
            int hint = -1;
            for (int i = 0; i < t.Count; i++)
            {
                double x = t.X[i] - t.X[0], y = t.Y[i] - t.Y[0];
                var g = road.Sample(x, y, ref hint);
                Assert.InRange(g.Height - (t.Z[i] - t.Z[0]), -0.02, 0.02);
                int ix = (int)((x - x0) / 6), iy = (int)((y - y0) / 6);
                foreach (int k in new[] { iy * nx + ix, iy * nx + ix + 1, (iy + 1) * nx + ix, (iy + 1) * nx + ix + 1 })
                    Assert.True(BitConverter.ToSingle(bytes, 4 * k) < g.Height - 0.2);
            }
        }
        finally { if (Directory.Exists(dir)) Directory.Delete(dir, true); }
    }
}
