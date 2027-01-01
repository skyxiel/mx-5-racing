using System;
using System.IO;
using System.Linq;
using Mx5.Sim.Model;
using Mx5.Sim.Race;
using Mx5.Sim.Road;
using Xunit;
using P = Mx5.Sim.Road.TrackPlan.Point;

namespace Mx5.Sim.Tests;

/// <summary>Tracks drawn in the track builder (ADR-140).</summary>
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
        Assert.Contains("crosses itself", First([new(0, 0, 0, 10, false), new(300, 300, 0, 10, false), new(300, 0, 0, 10, false), new(0, 300, 0, 10, false)]));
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

    /// <summary>A figure of eight that crosses itself in the middle at a right angle, all level.</summary>
    private static P[] Eight() =>
        [.. Enumerable.Range(0, 14).Select(k => (k + 1.5) * Math.PI / 7).Select(a => new P(330 * Math.Sin(a), 190 * Math.Sin(2 * a), 0, 11, false))];

    [Fact]
    public void ABridgeMakesRoomWhereTheRoadCrossesItself()
    {
        var flat = new TrackPlan(Eight(), 11);
        var c = Assert.Single(flat.Crossings);
        Assert.False(c.Ok);
        Assert.Contains("Make a bridge", Assert.Single(flat.Problems).Text);
        foreach (var (over, under) in new[] { (c.Over, c.Under), (c.Under, c.Over) })
        {
            var t = new TrackPlan(flat.MakeBridge(over, under), 11);
            Assert.Empty(t.Problems);
            var b = Assert.Single(t.Bridges);
            var x = Assert.Single(t.Crossings);
            Assert.InRange(t.Z[x.Over] - t.Z[x.Under], 6.0, 7.5);
            Assert.InRange(Math.Abs(x.Over - over), 0, 12);                     // the stretch asked for is the one on top
            Assert.InRange((b.To - b.From) * t.StepM, 30, 80);
            Assert.InRange(t.SteepestPct, 3, 13);
            var back = new TrackPlan(t.MakeBridge(x.Under, x.Over), 11);         // and the other way round
            Assert.Empty(back.Problems);
            Assert.InRange(back.HeightRange, 5, 9);
            Assert.InRange(Math.Abs(back.Crossings[0].Over - x.Under), 0, 12);
        }
    }

    [Fact]
    public void CarsOnBothLevelsOfABridgeStayOnTheirOwnRoad()
    {
        string dir = Path.Combine(Path.GetTempPath(), "mx5_trackplan_" + Guid.NewGuid().ToString("N"));
        try
        {
            var flat = new TrackPlan(Eight(), 11);
            var t = new TrackPlan(flat.MakeBridge(flat.Crossings[0].Over, flat.Crossings[0].Under), 11);
            t.WriteRoad(dir, "b", "Bridge");
            t.WriteGround(dir, "b", (_, _, _, _) => { });
            var road = RoadSurface.Load(Path.Combine(dir, "b.csv"));
            var b = t.Bridges[0];
            int hint = -1;
            for (int i = 0; i < t.Count; i++)                                   // once round, both edges: never a jump to the other level
                foreach (int side in new[] { -1, 1 })
                {
                    int a = (i + t.Count - 1) % t.Count, n = (i + 1) % t.Count;
                    double tx = t.X[n] - t.X[a], ty = t.Y[n] - t.Y[a], l = Math.Sqrt(tx * tx + ty * ty), o = side * (t.Half[i] + 0.9);
                    var g = road.Sample(t.X[i] - ty / l * o - t.X[0], t.Y[i] + tx / l * o - t.Y[0], ref hint);
                    Assert.InRange(g.Height - (t.Z[i] - t.Z[0]), -0.4, 0.4);
                }
            using var doc = System.Text.Json.JsonDocument.Parse(File.ReadAllText(Path.Combine(dir, "b_ground.json")));
            var r = doc.RootElement;
            double x0 = r.GetProperty("x0_m").GetDouble(), y0 = r.GetProperty("y0_m").GetDouble();
            int nx = r.GetProperty("nx").GetInt32();
            var bytes = File.ReadAllBytes(Path.Combine(dir, "b_ground.f32"));
            for (int i = 0; i < t.Count; i++)                                   // the land is under the lower road, and carries the upper one up to the bridge
            {
                double x = t.X[i] - t.X[0], y = t.Y[i] - t.Y[0];
                int ix = (int)((x - x0) / 6), iy = (int)((y - y0) / 6);
                bool deck = ((i - b.From) % t.Count + t.Count) % t.Count <= b.To - b.From;
                foreach (int k in new[] { iy * nx + ix, iy * nx + ix + 1, (iy + 1) * nx + ix, (iy + 1) * nx + ix + 1 })
                {
                    double under = t.Z[i] - t.Z[0] - BitConverter.ToSingle(bytes, 4 * k);
                    Assert.True(under > 0.2, $"land on the road at {i}");
                    if (!deck) Assert.True(under < 3.5, $"road in the air at {i}: {under:0.0} m, bridge {b.From} to {b.To}");
                }
            }
            var m = t.Preview();
            Assert.Equal(m.Nx * m.Ny, m.Heights.Length);
            Assert.True(m.Trees.Count > 100 && m.Houses.Count > 3);
        }
        finally { if (Directory.Exists(dir)) Directory.Delete(dir, true); }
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

    [Fact]
    public void AFieldRacesOverAndUnderABridge()
    {
        string dir = Path.Combine(Path.GetTempPath(), "mx5_trackplan_" + Guid.NewGuid().ToString("N"));
        try
        {
            var flat = new TrackPlan(Eight(), 11);
            var t = new TrackPlan(flat.MakeBridge(flat.Crossings[0].Over, flat.Crossings[0].Under), 11);
            t.WriteRoad(dir, "b", "Bridge");
            var line = RaceTests.LineIn(Path.Combine(dir, "b.csv"));
            var road = RoadSurface.Load(Path.Combine(dir, "b.csv"));
            var f = new RaceField(line, 3, 1.0 / SimInfo.TickRateHz, 5);
            for (int k = 0; k < 8; k++)
            {
                var v = TestCar.Make();
                v.AutoClutch = true; v.Ground = road;
                f.Entries.Add(new RaceEntry { Name = $"{k}", Driver = new RaceDriver(v, line, 0.90 - 0.01 * k) });
            }
            var low = t.Crossings[0].Under;                                     // the floor of a car that stops under the bridge, having been elsewhere
            var car = f.Entries[0].Car;
            var floor = new BodyGroundContact([new Vec3(1, 0, -0.1), new Vec3(-1, 0, -0.1)]);
            foreach (int at in new[] { 0, low })
            {
                RaceField.Put(car, line, (int)((long)at * line.Count / t.Count), 0);
                Assert.Equal(0, floor.Resolve(car, 0.5));
            }
            f.ToGrid();
            double wrong = 0, past = 0;
            for (int k = 0; f.State != RaceField.Phase.Finished && f.TimeS < 300; k++)
            {
                f.Step();
                if (k % 12 != 0) continue;
                foreach (var e in f.Entries)                                    // where the driver thinks the car is, and where it is
                {
                    int i = (int)((long)e.Driver.Index * t.Count / line.Count) % t.Count;
                    wrong = Math.Max(wrong, Math.Abs(e.Car.State.PositionE.Z - (t.Z[i] - t.Z[0]) - 0.45));
                    past = Math.Max(past, Math.Max(e.Driver.Off - line.HalfL[e.Driver.Index], -e.Driver.Off - line.HalfR[e.Driver.Index]));
                }
            }
            Assert.Equal(RaceField.Phase.Finished, f.State);
            Assert.All(f.Entries, e => Assert.True(e.Finished));
            Assert.True(wrong < 1.5 && past < 3.0, $"{wrong:0.00} m from the height of its own road, {past:0.00} m past the edge");
        }
        finally { if (Directory.Exists(dir)) Directory.Delete(dir, true); }
    }
}
