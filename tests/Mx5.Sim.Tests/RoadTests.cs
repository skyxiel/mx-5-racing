using System;
using System.Collections.Generic;
using System.Linq;
using Mx5.Sim.Model;
using Mx5.Sim.Parameters;
using Mx5.Sim.Road;
using Xunit;
using Xunit.Abstractions;

namespace Mx5.Sim.Tests;

/// <summary>Ground contact on slopes, banks, crests and the track data file (PHYSICS_MODEL §4.4).</summary>
public class RoadTests(ITestOutputHelper output)
{
    private static readonly double G = Units.StandardGravity;

    /// <summary>Inclined plane z = x·tanθ (test-only ground: checks the contact model independently of the road file).</summary>
    private sealed class PlaneGround(double grade) : IGround
    {
        public GroundSample Sample(double x, double y, ref int hint)
        {
            double n = Math.Sqrt(1 + grade * grade);
            return new GroundSample(x * grade, new Vec3(-grade / n, 0, 1 / n), SurfaceId.Road, x, -y);
        }
    }

    /// <summary>Closed circle of radius r starting at the origin heading +x (turning left), with height and bank functions of s.</summary>
    private static RoadSurface Circle(double r, Func<double, double> z, double bankRad, double spacing = 2.0)
    {
        double len = 2 * Math.PI * r;
        int n = (int)Math.Round(len / spacing);
        var s = new double[n]; var x = new double[n]; var y = new double[n]; var zz = new double[n];
        var b = new double[n]; var wl = new double[n]; var wr = new double[n];
        for (int k = 0; k < n; k++)
        {
            s[k] = k * len / n; x[k] = r * Math.Sin(s[k] / r); y[k] = r * (1 - Math.Cos(s[k] / r)); zz[k] = z(s[k]);
            b[k] = bankRad; wl[k] = 5; wr[k] = 5;
        }
        return RoadSurface.FromSamples("circle", len, s, x, y, zz, b, wl, wr);
    }

    private static (double[] Fn, double Fx, double Fy) Settle(Vehicle v, double seconds)
    {
        for (int k = 0; k < seconds * 240; k++) v.Tick(new DriverInputs { Brake = 1 });
        // Tyre forces in the earth frame, projected on the body axes (road plane).
        var R = v.State.OrientationEB.ToMatrix();
        var fx = 0.0; var fy = 0.0;
        for (int i = 0; i < 4; i++)
        {
            double st = v.Diag.SteerAngle[i];
            fx += v.Diag.Fx[i] * Math.Cos(st) - v.Diag.Fy[i] * Math.Sin(st);
            fy += v.Diag.Fx[i] * Math.Sin(st) + v.Diag.Fy[i] * Math.Cos(st);
        }
        return ((double[])v.Diag.NormalLoad.Clone(), fx, fy);
    }

    private void GradeCheck(Vehicle v, double theta, string what)
    {
        var (fn, fx, _) = Settle(v, 6);
        var sp = v.Spec;
        double m = sp.MassKg, a = sp.CgToFrontAxleM, b = sp.CgToRearAxleM, l = a + b, h = sp.CgHeightM;
        double sum = fn.Sum(), sumCalc = m * G * Math.Cos(theta);
        double front = fn[0] + fn[1], frontCalc = m * G * (b * Math.Cos(theta) - h * Math.Sin(theta)) / l;
        double rear = fn[2] + fn[3], rearCalc = m * G * (a * Math.Cos(theta) + h * Math.Sin(theta)) / l;
        double along = m * G * Math.Sin(theta);
        output.WriteLine($"{what}: grade {Math.Tan(theta):P1} (theta {theta * Units.RadToDeg:F2} deg), nose uphill, brakes on");
        output.WriteLine($"  sum F_N {sum:F1} N vs m g cos(theta) {sumCalc:F1} N ({(sum - sumCalc) / sumCalc:P3})");
        output.WriteLine($"  front axle {front:F1} N vs {frontCalc:F1} N ({(front - frontCalc) / frontCalc:P2}); rear axle {rear:F1} N vs {rearCalc:F1} N ({(rear - rearCalc) / rearCalc:P2}) (hand calc: rigid car, forces at the ground, h = {h:F3} m)");
        output.WriteLine($"  tyre force along the slope {fx:F1} N vs m g sin(theta) {along:F1} N ({(fx - along) / along:P3}); car speed {v.State.VelocityE.Length:E1} m/s");
        Assert.True(Math.Abs(sum - sumCalc) / sumCalc < 0.005);
        Assert.True(Math.Abs(fx - along) / along < 0.005);
        Assert.True(Math.Abs(front - frontCalc) / frontCalc < 0.03 && Math.Abs(rear - rearCalc) / rearCalc < 0.03);
    }

    [Fact]
    public void Parked15PercentGrade_Plane()
    {
        var v = TestCar.Make();
        v.Ground = new PlaneGround(0.15);
        v.Reset(0, 0, 0);
        GradeCheck(v, Math.Atan(0.15), "inclined plane");
    }

    [Fact]
    public void Parked15PercentGrade_RoadFile()
    {
        // Circle R = 1000 m with z = 150 sin(s/R): grade exactly 15 % at s = 0, vertical curvature negligible there.
        double r = 1000;
        var road = Circle(r, s => 150 * Math.Sin(s / r), 0);
        int hint = -1;
        var g0 = road.Sample(0, 0, ref hint);
        output.WriteLine($"road sample at s = 0: height {g0.Height:E2} m, normal ({g0.Normal.X:F5}, {g0.Normal.Y:F5}, {g0.Normal.Z:F5}) vs plane (-0.14834, 0, 0.98894)");
        var v = TestCar.Make();
        v.Ground = road;
        v.Reset(0, 0, 0);
        GradeCheck(v, Math.Atan(0.15), "road file (circle, sinusoidal height)");
    }

    [Fact]
    public void ParkedOn10DegreeBank_RoadFile()
    {
        double beta = 10 * Units.DegToRad, r = 1000;
        var v = TestCar.Make();
        v.Ground = Circle(r, _ => 0, beta);
        v.Reset(0, 0, 0);
        var (fn, _, fy) = Settle(v, 6);
        var sp = v.Spec;
        double m = sp.MassKg, h = sp.CgHeightM, t = 0.5 * (sp.TrackFrontM + sp.TrackRearM);
        double sum = fn.Sum(), sumCalc = m * G * Math.Cos(beta), lat = m * G * Math.Sin(beta);
        double left = fn[0] + fn[2], right = fn[1] + fn[3];
        double leftCalc = m * G * (0.5 * t * Math.Cos(beta) - h * Math.Sin(beta)) / t, rightCalc = sumCalc - leftCalc;
        output.WriteLine($"bank 10 deg (left edge higher), parked along the road, brakes on:");
        output.WriteLine($"  sum F_N {sum:F1} N vs m g cos(beta) {sumCalc:F1} N ({(sum - sumCalc) / sumCalc:P3}); lateral tyre force {fy:F1} N vs m g sin(beta) {lat:F1} N ({(fy - lat) / lat:P3})");
        output.WriteLine($"  left side {left:F1} N vs {leftCalc:F1} N, right side {right:F1} N vs {rightCalc:F1} N (hand calc with mean track {t:F3} m; the side sums follow from statics alone, ARBs do not enter)");
        Assert.True(Math.Abs(sum - sumCalc) / sumCalc < 0.005);
        Assert.True(Math.Abs(fy - lat) / lat < 0.01);
        Assert.True(left < right);
    }

    [Fact]
    public void CrestAndDip_LoadChangeMatchesVerticalCurvature()
    {
        // Near-straight road (R = 20 km) with z = A cos(2 pi s / lambda): crest at s = 0, dip at s = lambda/2.
        double r = 20_000, len = 2 * Math.PI * r, a = 10;
        int waves = 310;
        double lambda = len / waves, k = 2 * Math.PI / lambda;
        var road = Circle(r, s => a * Math.Cos(k * s), 0);
        var v = TestCar.Make();
        v.Ground = road;
        double s0 = -0.4 * lambda;
        var (x0, y0, _) = road.CentreAt(s0);
        v.Reset(x0, y0, road.HeadingAt(s0), 32, 0);
        double m = v.Spec.MassKg;
        var rows = new List<(double S, double Fn, double V, double Theory, double Zpp)>();
        int hint = -1;
        for (int t = 0; t < 30 * 240; t++)
        {
            v.Tick(default);
            var p = v.State.PositionE;
            var gs = road.Sample(p.X, p.Y, ref hint);
            double ss = gs.StationM > len / 2 ? gs.StationM - len : gs.StationM;
            if (ss > 0.8 * lambda) break;
            var (_, zp, zpp) = road.HeightAlong(gs.StationM);
            double cos = 1 / Math.Sqrt(1 + zp * zp);
            double vv = v.State.VelocityE.Length;
            double kappaV = zpp * cos * cos * cos;         // curvature of the vertical profile
            rows.Add((ss, v.Diag.NormalLoad.Sum(), vv, m * (G * cos + vv * vv * kappaV), zpp));
        }
        var crest = rows.MinBy(q => Math.Abs(q.S));
        var dip = rows.MinBy(q => Math.Abs(q.S - lambda / 2));
        double rv = 1 / (a * k * k);
        foreach (var (name, q) in new[] { ("crest", crest), ("dip", dip) })
            output.WriteLine($"{name} (s = {q.S:F1} m, vertical radius {rv:F0} m, v = {q.V:F2} m/s): sum F_N {q.Fn:F0} N vs m (g cos + v^2 kappa_v) {q.Theory:F0} N ({(q.Fn - q.Theory) / q.Theory:P2}); static m g {m * G:F0} N, change {(q.Fn - m * G) / (m * G):P1}");
        output.WriteLine($"wavelength {lambda:F1} m, amplitude {a} m, max grade {a * k:P1}; coasting in neutral, no aero, rolling resistance f_r = {v.Spec.Tyre.RollingResistanceCoeff} (vertical loads only checked)");
        Assert.True(Math.Abs(crest.Fn - crest.Theory) / crest.Theory < 0.02);
        Assert.True(Math.Abs(dip.Fn - dip.Theory) / dip.Theory < 0.02);
        Assert.True(crest.Fn < m * G && dip.Fn > m * G);
    }

    [Fact]
    public void CustomCircuitHeightAndSlopeAreSmooth()
    {
        var road = RoadSurface.Load(ParameterDatabase.FindRepoFile("track/geometry/custom_circuit_v1.csv"));
        double len = road.LengthM, ds = 0.1;
        int n = (int)(len / ds);
        double maxStep = 0, maxDSlope = 0, maxZpp = 0, sAtZpp = 0, maxCentreErr = 0, maxGrade = 0;
        foreach (double e in new[] { 0.0, -4.0, 4.0 })
        {
            int hint = -1;
            double hPrev = double.NaN, slopePrev = double.NaN;
            for (int i = 0; i <= n + 2; i++)
            {
                double s = (i * ds) % len - 1.0; // starts 1 m before S/F, so the wrap is crossed twice
                var (cx, cy, cz) = road.CentreAt(s);
                double hd = road.HeadingAt(s);
                var gs = road.Sample(cx - e * Math.Sin(hd), cy + e * Math.Cos(hd), ref hint);
                if (e == 0) maxCentreErr = Math.Max(maxCentreErr, Math.Abs(gs.Height - cz));
                var (_, zp, zpp) = road.HeightAlong(s);
                if (e == 0 && Math.Abs(zpp) > maxZpp) { maxZpp = Math.Abs(zpp); sAtZpp = (s + len) % len; }
                maxGrade = Math.Max(maxGrade, Math.Abs(zp));
                if (!double.IsNaN(hPrev))
                {
                    double slope = (gs.Height - hPrev) / ds;
                    maxStep = Math.Max(maxStep, Math.Abs(gs.Height - hPrev) - Math.Abs(zp) * ds);
                    if (!double.IsNaN(slopePrev)) maxDSlope = Math.Max(maxDSlope, Math.Abs(slope - slopePrev) / ds);
                    slopePrev = slope;
                }
                hPrev = gs.Height;
            }
        }
        output.WriteLine($"{road.Name}: {road.SampleCount} samples, length {len:F1} m; sampled every {ds} m on the centre line and 4 m either side, across S/F");
        output.WriteLine($"max |height - z(s)| on the centre line {maxCentreErr:E2} m; max height step beyond |grade|*ds {maxStep:E2} m; max grade {maxGrade:P2}");
        output.WriteLine($"max |second difference of height| {maxDSlope:F4} 1/m vs max spline |z''| {maxZpp:F4} 1/m at s = {sAtZpp:F0} m (smallest vertical radius {1 / maxZpp:F0} m)");
        foreach (double s in new[] { len - 0.5, 0.0, 0.5 })
        {
            var (z, zp, zpp) = road.HeightAlong(s);
            output.WriteLine($"  S/F: s = {s:F1}: z = {z:F4} m, slope {zp:F5}, z'' {zpp:F5} 1/m");
        }
        Assert.True(maxCentreErr < 1e-6);
        Assert.True(maxStep < 1e-3, "no step in height");
        Assert.True(maxDSlope < maxZpp * 1.1 + 1e-3, "no kink in slope beyond the spline's own curvature");
    }

    [Fact]
    public void FlatRoadFileReproducesFlatPlane()
    {
        var road = RoadSurface.Load(ParameterDatabase.FindRepoFile("track/geometry/mini_test_track.csv"));
        var a = TestCar.Make(); a.AutoClutch = true;
        var b = TestCar.Make(); b.AutoClutch = true; b.Ground = road;
        a.Reset(0, 0, 0, 0, 1); b.Reset(0, 0, 0, 0, 1);
        int mismatch = 0;
        for (int k = 0; k < 12 * 240; k++)
        {
            var u = new DriverInputs { Throttle = k < 2000 ? 1 : 0, Brake = k >= 2000 ? 0.4 : 0, SteerCmd = 0.3 * Math.Sin(k / 240.0), GearUp = k == 700 };
            a.Tick(u); b.Tick(u);
            if (a.State.Hash() != b.State.Hash()) mismatch++;
        }
        int offRoad = b.Diag.Surface.Count(x => x == SurfaceId.OffRoad);
        output.WriteLine($"12 s drive on the flat plane vs the flat mini-track file: {mismatch} state-hash mismatches; final x {a.State.PositionE.X:F3} / {b.State.PositionE.X:F3} m; wheels off the road at the end (file run): {offRoad}");
        Assert.Equal(0, mismatch);
    }
}
