using System;
using System.Collections.Generic;
using System.IO;
using Mx5.Sim.Parameters;
using Mx5.Sim.Road;
using Mx5.Sim.Surface;
using Xunit;

namespace Mx5.Sim.Tests;

/// <summary>Ruts and patchy grip on dirt trails (ADR-054, RR-241) and the tarmac rectangle beside a road.</summary>
public class TrailWearTests
{
    private static readonly TrailWearParams P = TrailWearParams.LoadDefault();
    private static readonly SurfaceTable Table = SurfaceTable.LoadDefault();

    private static TrailWear Straight()
    {
        var l = new List<(double, double)>();
        for (int i = 0; i <= 100; i++) l.Add((2.0 * i, 0));
        return new TrailWear(P, [l]);
    }

    [Fact]
    public void RutsLieUnderTheWheelsAndFadeAtTheEnds()
    {
        var w = Straight();
        double deepest = 0;
        for (double x = 20; x < 180; x += 0.5)
        {
            double rut = w.At(x, P.RutOffsetM).HeightM;
            Assert.InRange(rut, -P.RutDepthM, -0.2 * P.RutDepthM);
            Assert.InRange(w.At(x, 0).HeightM, -1e-4, 0);
            Assert.True(w.At(x, P.RutOffsetM + 5 * P.RutSigmaM).HeightM == 0);
            deepest = Math.Min(deepest, rut);
        }
        Assert.True(deepest < -0.8 * P.RutDepthM);
        Assert.Equal(0, w.At(0, P.RutOffsetM).HeightM, 9);
        Assert.Equal(0, w.At(200, P.RutOffsetM).HeightM, 9);
    }

    [Fact]
    public void SlopesMatchTheHeight()
    {
        var w = Straight();
        const double e = 1e-5;
        for (double x = 15; x < 185; x += 7.3)
            for (double y = -1.3; y <= 1.3; y += 0.11)
            {
                var s = w.At(x, y);
                Assert.Equal((w.At(x + e, y).HeightM - w.At(x - e, y).HeightM) / (2 * e), s.Dx, 4);
                Assert.Equal((w.At(x, y + e).HeightM - w.At(x, y - e).HeightM) / (2 * e), s.Dy, 4);
            }
    }

    [Fact]
    public void GripChangesSmoothlyStaysInRangeAndAveragesNearPlainDirt()
    {
        var w = TrailWear.FromRoads(ParameterDatabase.FindRepoFile(Path.Combine("track", "geometry", "vale_pg_v1_roads.csv")), P);
        Assert.True(w.SegmentCount > 1000);
        var (lo, hi) = P.MuRange;
        double min = 9, max = 0, sum = 0; int n = 0;
        for (double x = -900; x < 900; x += 13.1)
            for (double y = -900; y < 900; y += 11.7)
            {
                var s = w.At(x, y);
                Assert.InRange(s.MuFactor, lo, hi);
                Assert.True(Math.Abs(w.At(x + 0.01, y).MuFactor - s.MuFactor) < 0.01);
                min = Math.Min(min, s.MuFactor); max = Math.Max(max, s.MuFactor); sum += s.MuFactor; n++;
            }
        Assert.True(max - min > P.GripVariation);
        Assert.InRange(sum / n, 0.94, 1.02);
    }

    [Fact]
    public void OnlyDirtIsWorn()
    {
        var wear = Straight();
        var tyre = RoadTestValidationTests.Spec("road_nd2_club").Tyre;
        var g = new GroundSample();
        foreach (string name in new[] { "asphalt", "concrete", "gravel", "grass", "mud" })
        {
            var prov = new UniformSurfaceProvider(Table.IndexOf(name));
            Assert.Equal(new SurfaceLayer(Table, prov).Query(50, 0.75, g, tyre), new SurfaceLayer(Table, prov) { Wear = wear }.Query(50, 0.75, g, tyre));
        }
        var dirt = new UniformSurfaceProvider(Table.IndexOf("dirt"));
        var plain = new SurfaceLayer(Table, dirt).Query(50, 0.75, g, tyre);
        var worn = new SurfaceLayer(Table, dirt) { Wear = wear }.Query(50, 0.75, g, tyre);
        Assert.True(worn.HeightOffsetM < plain.HeightOffsetM);
        Assert.NotEqual(plain.Tyre.MuScale, worn.Tyre.MuScale);
    }

    [Fact]
    public void RectangleIsTarmacInsideAndBlendsAtTheEdge()
    {
        int grass = Table.IndexOf("grass");
        var r = new RectangleSurfaceProvider(0, 0, 100, 50, 0, new UniformSurfaceProvider(grass), 0.3);
        var g = new GroundSample();
        Assert.Equal(SurfaceMix.Pure(0), r.Sample(50, 25, g));
        Assert.Equal(SurfaceMix.Pure(grass), r.Sample(50, 51, g));
        Assert.Equal(SurfaceMix.Pure(grass), r.Sample(-3, 25, g));
        Assert.Equal(0.75, Table.BlendTyre(r.Sample(100, 25, g)).MuScale, 6);   // half tarmac (1.0), half grass (0.5)
    }
}
