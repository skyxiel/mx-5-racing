using System;
using System.Globalization;
using System.IO;
using System.Linq;
using Mx5.Sim.Road;
using Xunit;
using Xunit.Abstractions;

namespace Mx5.Sim.Tests;

/// <summary>Drive-surface heightfield (Vale Proving Ground): exactness on planes, C1 continuity, data file.</summary>
public class HeightfieldGroundTests(ITestOutputHelper output)
{
    private static HeightfieldGround Grid(Func<double, double, double> f, int n = 24, double cell = 1.5, double x0 = -10, double y0 = 5)
    {
        var h = new float[n * n];
        for (int j = 0; j < n; j++)
            for (int i = 0; i < n; i++)
                h[j * n + i] = (float)f(x0 + i * cell, y0 + j * cell);
        return new HeightfieldGround(x0, y0, cell, n, n, h);
    }

    [Fact]
    public void PlaneIsReproducedWithExactNormal()
    {
        // Catmull-Rom reproduces linear data exactly (away from the clamped outer ring of cells).
        var g = Grid((x, y) => 2.0 + 0.12 * x - 0.3 * y);
        var rnd = new Random(3);
        for (int k = 0; k < 200; k++)
        {
            double x = -10 + 1.5 * (1 + rnd.NextDouble() * 20), y = 5 + 1.5 * (1 + rnd.NextDouble() * 20);
            int hint = -1;
            var s = g.Sample(x, y, ref hint);
            Assert.Equal(2.0 + 0.12 * x - 0.3 * y, s.Height, 4);   // float storage
            double n = Math.Sqrt(0.12 * 0.12 + 0.3 * 0.3 + 1);
            Assert.Equal(-0.12 / n, s.Normal.X, 5);
            Assert.Equal(0.3 / n, s.Normal.Y, 5);
            Assert.Equal(1 / n, s.Normal.Z, 6);
        }
    }

    [Fact]
    public void HeightAndSlopeAreContinuousAcrossCellEdges()
    {
        var g = Grid((x, y) => 3 * Math.Sin(0.3 * x) * Math.Cos(0.2 * y) + 0.05 * x * y);
        double maxJumpH = 0, maxJumpG = 0, eps = 1e-9;
        for (int i = 2; i < 20; i++)
            for (double t = 0.1; t < 1; t += 0.2)
            {
                double xe = -10 + i * 1.5, y = 5 + (3 + t * 15);
                var a = g.Eval(xe - eps, y);
                var b = g.Eval(xe + eps, y);
                maxJumpH = Math.Max(maxJumpH, Math.Abs(a.H - b.H));
                maxJumpG = Math.Max(maxJumpG, Math.Max(Math.Abs(a.Dx - b.Dx), Math.Abs(a.Dy - b.Dy)));
                double ye = 5 + i * 1.5, x = -10 + (3 + t * 15);
                var c = g.Eval(x, ye - eps);
                var d = g.Eval(x, ye + eps);
                maxJumpH = Math.Max(maxJumpH, Math.Abs(c.H - d.H));
                maxJumpG = Math.Max(maxJumpG, Math.Max(Math.Abs(c.Dx - d.Dx), Math.Abs(c.Dy - d.Dy)));
            }
        output.WriteLine($"max jump: height {maxJumpH:E2} m, slope {maxJumpG:E2}");
        Assert.True(maxJumpH < 1e-6);
        Assert.True(maxJumpG < 1e-6, "slope must be continuous (C1): no triangle-edge kicks through the wheel");
    }

    [Fact]
    public void GradientMatchesFiniteDifference()
    {
        var g = Grid((x, y) => Math.Sin(0.4 * x) + 0.1 * y * y);
        for (double x = -6; x < 18; x += 0.77)
            for (double y = 9; y < 32; y += 0.91)
            {
                var e = g.Eval(x, y);
                double h = 1e-5;
                Assert.Equal((g.HeightAt(x + h, y) - g.HeightAt(x - h, y)) / (2 * h), e.Dx, 4);
                Assert.Equal((g.HeightAt(x, y + h) - g.HeightAt(x, y - h)) / (2 * h), e.Dy, 4);
            }
    }

    private static string RepoRoot()
    {
        string? env = Environment.GetEnvironmentVariable("MX5_REPO_ROOT");
        if (!string.IsNullOrEmpty(env)) return env;
        var d = new DirectoryInfo(AppContext.BaseDirectory);
        while (d != null && !File.Exists(Path.Combine(d.FullName, "project.godot"))) d = d.Parent;
        return d?.FullName ?? throw new DirectoryNotFoundException("project.godot not found above the test binaries");
    }

    /// <summary>The Vale file: on every road the surface equals the road data (except junction blends).</summary>
    [Fact]
    public void ValeSurfaceMatchesRoadDataOnRoadCentreLines()
    {
        string root = RepoRoot();
        var g = HeightfieldGround.Load(Path.Combine(root, "track/terrain/vale_pg_v1_ground.json"));
        var lines = File.ReadAllLines(Path.Combine(root, "track/geometry/vale_pg_v1_roads.csv")).Skip(1).Where(l => l.Length > 0).ToArray();
        var dev = new double[lines.Length];
        int offRoad = 0;
        for (int k = 0; k < lines.Length; k++)
        {
            var f = lines[k].Split(',');
            double x = double.Parse(f[2], CultureInfo.InvariantCulture), y = double.Parse(f[3], CultureInfo.InvariantCulture);
            double z = double.Parse(f[4], CultureInfo.InvariantCulture);
            dev[k] = Math.Abs(g.HeightAt(x, y) - z);
            if (g.RawSurfaceAt(x, y) == HeightfieldGround.GrassId) offRoad++;
        }
        Array.Sort(dev);
        double p90 = dev[(int)(0.90 * dev.Length)], p50 = dev[dev.Length / 2];
        output.WriteLine($"{lines.Length} centre-line samples: |surface - road data| median {p50:F4} m, p90 {p90:F4} m, max {dev[^1]:F3} m; on grass {offRoad}");
        Assert.True(p50 < 0.01, "median deviation");
        Assert.True(p90 < 0.10, "90% of centre-line samples within 0.1 m (rest: junction blends, course overlap)");
        Assert.True(offRoad < lines.Length / 200, "centre lines are on a road surface");
    }
}
