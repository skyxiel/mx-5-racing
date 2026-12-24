using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using Mx5.Sim.Model;
using Mx5.Sim.Parameters;
using Mx5.Sim.Road;
using Mx5.Sim.Surface;
using Mx5.Sim.Tyres;
using Xunit;
using Xunit.Abstractions;

namespace Mx5.Sim.Tests;

/// <summary>Ground surfaces: asphalt unchanged, loose-surface curve shape, braking, rolling resistance, blending (PHYSICS_MODEL §4.6).</summary>
public class SurfaceTests(ITestOutputHelper output)
{
    private static readonly double G = Units.StandardGravity;
    private static SurfaceTable? _table;
    private static SurfaceTable Table => _table ??= SurfaceTable.LoadDefault();

    /// <summary>The loaded table with all roughness removed (isolates tyre effects from vertical excitation).</summary>
    private static SurfaceTable Smooth() =>
        new(Enumerable.Range(0, Table.Count).Select(i => Table[i] with { RoughnessRmsM = 0 }).ToList(), Table.TransitionWidthM);

    /// <summary>Half plane x ≥ x0 is surface b, else a; blended over <paramref name="width"/> (0 = hard switch).</summary>
    private sealed class HalfPlane(int a, int b, double x0, double width) : ISurfaceProvider
    {
        public SurfaceMix Sample(double x, double y, in GroundSample g) => SurfaceMix.Pair(a, b, Blend.Edge(x - x0, width));
    }

    [Fact]
    public void TableLoadsAndEveryBlendKeepsASinglePeakCurve()
    {
        var tyre = new Mx5T1(TestCar.Spec.Tyre);
        Assert.Equal("asphalt", Table[0].Name);
        foreach (var n in new[] { "asphalt", "concrete", "gravel", "dirt", "grass", "mud" }) Assert.True(Table.Contains(n), n);
        Assert.Equal(0, Table.IndexOf("no-such-surface")); // unknown → reference
        Table.ValidateAgainst(tyre); // throws if E ≥ 1 anywhere (surfaces and all pairwise blends, 0.1..2.1 F_N0)
        for (int i = 0; i < Table.Count; i++)
        {
            var (ex, ey) = tyre.CurvatureFactorsAt(tyre.Spec.NominalLoadN, Table[i].Tyre);
            output.WriteLine($"{Table[i].Name,-10} mu x{Table[i].Tyre.MuScale:F3} K x{Table[i].Tyre.StiffnessScale:F2} peak-slip x{Table[i].Tyre.PeakSlipScale:F1}  E_x={ex:F3} E_y={ey:F3}  f_rr+{Table[i].Tyre.RollingResistanceExtra:F3}  rough {Table[i].RoughnessRmsM * 1000:F1} mm");
        }
    }

    [Fact]
    public void AsphaltTyreEvaluationIsBitIdentical()
    {
        var tyre = new Mx5T1(TestCar.Spec.Tyre);
        var asphalt = Table[0].Tyre;
        Assert.Equal(TyreSurface.Reference, asphalt);
        int n = 0;
        foreach (double fn in new[] { 0.0, 500, 2752, 4000, 7000 })
            foreach (double k in new[] { -1.0, -0.2, -0.05, 0, 1e-12, 0.03, 0.1, 0.5 })
                foreach (double q in new[] { -0.4, -0.05, 0, 0.02, 0.1, 0.3 })
                    foreach (double v in new[] { 0.0, 1.5, 20 })
                    {
                        var a = tyre.Evaluate(fn, k, q, 0, v, 0.3, v * k, v / 0.3, 280);
                        var b = tyre.Evaluate(fn, k, q, 0, v, 0.3, v * k, v / 0.3, 280, asphalt);
                        Assert.Equal(BitConverter.DoubleToInt64Bits(a.Fx), BitConverter.DoubleToInt64Bits(b.Fx));
                        Assert.Equal(BitConverter.DoubleToInt64Bits(a.Fy), BitConverter.DoubleToInt64Bits(b.Fy));
                        Assert.Equal(BitConverter.DoubleToInt64Bits(a.Mz), BitConverter.DoubleToInt64Bits(b.Mz));
                        Assert.Equal(BitConverter.DoubleToInt64Bits(a.My), BitConverter.DoubleToInt64Bits(b.My));
                        Assert.Equal(BitConverter.DoubleToInt64Bits(a.DFxDKappa), BitConverter.DoubleToInt64Bits(b.DFxDKappa));
                        n++;
                    }
        output.WriteLine($"{n} tyre states: asphalt surface == no surface, bit for bit");
    }

    [Fact]
    public void AsphaltCarRunIsBitIdenticalToNoSurfaceLayer()
    {
        var a = TestCar.Make();
        var b = TestCar.Make();
        b.Surfaces = SurfaceLayer.Uniform(Table, "asphalt");
        a.AutoClutch = b.AutoClutch = true;
        a.Reset(0, 0, 0, 0, 1); b.Reset(0, 0, 0, 0, 1);
        for (int k = 0; k < 240 * 12; k++)
        {
            double t = k / 240.0;
            var u = new DriverInputs
            {
                Throttle = t < 6 ? 1 : 0,
                Brake = t >= 8 ? 0.6 : 0,
                SteerCmd = t is > 3 and < 7 ? 0.15 * Math.Sin(t * 2) : 0,
                GearUp = k == 240 * 3,
            };
            a.Tick(u); b.Tick(u);
            Assert.Equal(a.State.Hash(), b.State.Hash());
        }
        output.WriteLine($"12 s launch/shift/slalom/brake: state hash equal every tick; final v = {a.State.VelocityE.Length:F3} m/s, hash {a.State.Hash():X16}");
    }

    [Fact]
    public void GravelPeakIsLowerAndCurveDoesNotFallPastThePeak()
    {
        var tyre = new Mx5T1(TestCar.Spec.Tyre);
        double fn = tyre.Spec.NominalLoadN;
        var gravel = Table[Table.IndexOf("gravel")].Tyre;
        var asphalt = Table[0].Tyre;
        output.WriteLine("kappa   asphalt Fx/FN   gravel Fx/FN   dirt Fx/FN   mud Fx/FN   grass Fx/FN");
        double pa = 0, pg = 0, prevG = 0; bool gMonotone = true;
        foreach (double k in new[] { 0.02, 0.05, 0.1, 0.15, 0.2, 0.3, 0.5, 0.7, 1.0 })
        {
            double fa = tyre.PureForce(fn, k, false, asphalt) / fn, fg = tyre.PureForce(fn, k, false, gravel) / fn;
            double fd = tyre.PureForce(fn, k, false, Table[Table.IndexOf("dirt")].Tyre) / fn;
            double fm = tyre.PureForce(fn, k, false, Table[Table.IndexOf("mud")].Tyre) / fn;
            double fgr = tyre.PureForce(fn, k, false, Table[Table.IndexOf("grass")].Tyre) / fn;
            output.WriteLine($"{k,5:F2}   {fa,10:F3}   {fg,12:F3}   {fd,10:F3}   {fm,9:F3}   {fgr,10:F3}");
            pa = Math.Max(pa, fa); pg = Math.Max(pg, fg);
            if (fg < prevG - 1e-12) gMonotone = false;
            prevG = fg;
        }
        double laA = tyre.PureForce(fn, 1.0, false, asphalt) / fn, laG = tyre.PureForce(fn, 1.0, false, gravel) / fn;
        output.WriteLine($"peak: asphalt {pa:F3}, gravel {pg:F3}; locked/peak: asphalt {laA / pa:F3}, gravel {laG / pg:F3}");
        Assert.True(pg < 0.8 * pa, "gravel peak must be well below asphalt");
        Assert.True(laA / pa < 0.85, "asphalt falls off past the peak (sliding ratio 0.8)");
        Assert.True(gMonotone, "gravel force must not fall with slip up to lock");
        Assert.True(laG / pg > 0.99);
        // Lateral too.
        double ya = tyre.PureForce(fn, Math.Tan(0.5), true, asphalt) / tyre.PeakMuAt(fn, asphalt).MuY / fn;
        double yg = tyre.PureForce(fn, Math.Tan(0.5), true, gravel) / tyre.PeakMuAt(fn, gravel).MuY / fn;
        output.WriteLine($"F_y at 0.5 rad / peak: asphalt {ya:F3}, gravel {yg:F3}");
        Assert.True(yg > ya);
    }

    /// <summary>Hand calc: locked wheels, no aero (none in the model): d = v0² / (2 g μ_lock), μ_lock = Σ F0x(F_N,i, κ = 1) / Σ F_N,i at static loads.</summary>
    [Fact]
    public void LockedWheelBrakingDistanceFrom20MsMatchesHandCalc()
    {
        var table = Smooth();
        var tyre = new Mx5T1(TestCar.Spec.Tyre);
        const double v0 = 20;
        output.WriteLine("surface     mu_lock   d_hand [m]   d_sim [m]   err     mean|kappa'|");
        foreach (var name in new[] { "asphalt", "concrete", "gravel", "dirt", "mud", "grass", "grass_wet" })
        {
            var sf = table[table.IndexOf(name)].Tyre;
            double sumF = 0, sumN = 0;
            for (int i = 0; i < 4; i++)
            {
                double fn = TestCar.Spec.Corners[i].StaticLoadN;
                sumF += tyre.PureForce(fn, 1.0, false, sf); sumN += fn;
            }
            double mu = sumF / sumN, dHand = v0 * v0 / (2 * G * mu);

            // EBD off (ADR-036.2): the hand calc needs all four wheels locked; EBD keeps the rears off lock by design.
            var v = TestCar.Make(TestCar.Spec with { EbdEnabled = false });
            v.Surfaces = SurfaceLayer.Uniform(table, name);
            v.Reset(0, 0, 0, v0, 0);
            double kapSum = 0; int kapN = 0;
            for (int k = 0; k < 240 * 30; k++)
            {
                v.Tick(new DriverInputs { Brake = 1 });
                double sp = v.State.VelocityE.Length;
                if (sp is < 15 and > 5) { kapSum += Math.Abs(v.State.SlipKappa[0]) + Math.Abs(v.State.SlipKappa[2]); kapN += 2; }
                if (sp < 0.05) break;
            }
            double dSim = v.State.PositionE.X, err = (dSim - dHand) / dHand;
            output.WriteLine($"{name,-10}  {mu,7:F3}   {dHand,9:F2}   {dSim,9:F2}   {err,6:P1}   {kapSum / kapN:F3}");
            Assert.True(kapSum / kapN > 0.9, $"{name}: wheels not locked, the hand calc does not apply");
            Assert.True(Math.Abs(err) < 0.05, $"{name}: braking distance {dSim:F2} m vs hand calc {dHand:F2} m");
        }
    }

    /// <summary>
    /// Hand calc: extra rolling-resistance deceleration Δa = Δf_r · m g · (R_0 / R_e) / (m + 4 I_w / R_e²)
    /// (M_y = f_r F_N R_0 on each wheel; the wheels' spin inertia adds to the mass being slowed).
    /// </summary>
    [Fact]
    public void CoastDownRollingResistanceDifference()
    {
        var table = Smooth();
        // Isolates rolling resistance: aero drag (PM §7.7) off, since it does not cancel in the difference (∝ v²).
        var spec = TestCar.Spec with { Aero = new AeroSpec() };
        double T = 5, v0 = 20;
        double VEnd(string name)
        {
            var v = TestCar.Make(spec);
            v.Surfaces = SurfaceLayer.Uniform(table, name);
            v.Reset(0, 0, 0, v0, 0);
            for (int k = 0; k < 240 * T; k++) v.Tick(default);
            return v.State.VelocityE.Length;
        }
        double va = VEnd("asphalt");
        output.WriteLine($"asphalt: v(5 s) = {va:F4} m/s (own f_r {spec.Tyre.RollingResistanceCoeff})");
        foreach (var name in new[] { "gravel", "dirt", "mud", "grass" })
        {
            double df = table[table.IndexOf(name)].Tyre.RollingResistanceExtra;
            double re = spec.Tyre.RollingRadiusM, mEff = spec.MassKg + 4 * spec.Tyre.WheelSpinInertiaKgM2 / (re * re);
            double dvHand = df * spec.MassKg * G * spec.Tyre.UnloadedRadiusM / re / mEff * T;
            double vs = VEnd(name), dvSim = va - vs;
            output.WriteLine($"{name,-7} Δf_r {df:F3}: Δv hand {dvHand:F4}, sim {dvSim:F4} m/s ({(dvSim - dvHand) / dvHand:P1})");
            Assert.True(Math.Abs(dvSim - dvHand) < 0.05 * dvHand, name);
        }
    }

    [Fact]
    public void RoadProviderBlendsContinuouslyAcrossEdgeAndAlongStation()
    {
        // Straight-ish big circle road, 10 m half width; asphalt on the road, gravel beyond; gravel segment from s = 100 m.
        double r = 200, len = 2 * Math.PI * r; int n = 400;
        var s = new double[n]; var x = new double[n]; var y = new double[n]; var z = new double[n]; var b = new double[n]; var w = new double[n];
        for (int k = 0; k < n; k++) { s[k] = k * len / n; x[k] = r * Math.Sin(s[k] / r); y[k] = r * (1 - Math.Cos(s[k] / r)); w[k] = 5; }
        var road = RoadSurface.FromSamples("c", len, s, x, y, z, b, w, w);
        int gr = Table.IndexOf("gravel"), gs = Table.IndexOf("grass");
        var prov = new RoadSurfaceProvider(road, new UniformSurfaceProvider(gs), Table.TransitionWidthM, [(0.0, 0), (100.0, gr)]);
        var layer = new SurfaceLayer(Table, prov);
        var tyre = TestCar.Spec.Tyre;
        double MuAt(double px, double py)
        {
            int h = -1;
            var g = road.Sample(px, py, ref h);
            return layer.Query(px, py, g, tyre).Tyre.MuScale;
        }
        // Across the left edge at s = 50 (asphalt → grass): lateral offsets 4..6 m, step 1 mm.
        double maxStep = 0, maxStepS = 0;
        double prev = double.NaN;
        for (double e = 4.0; e <= 6.0; e += 0.001)
        {
            double th = 50 / r, px = r * Math.Sin(th) - e * Math.Sin(th), py = r * (1 - Math.Cos(th)) + e * Math.Cos(th);
            double m = MuAt(px, py);
            if (!double.IsNaN(prev)) maxStep = Math.Max(maxStep, Math.Abs(m - prev));
            prev = m;
        }
        prev = double.NaN;
        for (double ss = 99.0; ss <= 101.0; ss += 0.001)
        {
            double th = ss / r, m = MuAt(r * Math.Sin(th), r * (1 - Math.Cos(th)));
            if (!double.IsNaN(prev)) maxStepS = Math.Max(maxStepS, Math.Abs(m - prev));
            prev = m;
        }
        double dMuEdge = 1 - Table[gs].Tyre.MuScale, dMuSeg = 1 - Table[gr].Tyre.MuScale, wdt = Table.TransitionWidthM;
        double boundEdge = 1.5 * dMuEdge * 0.001 / wdt * 1.01, boundSeg = 1.5 * dMuSeg * 0.001 / wdt * 1.01; // smoothstep max slope 1.5/w
        output.WriteLine($"edge: max Δmu per mm {maxStep:E3} (bound {boundEdge:E3}); station: {maxStepS:E3} (bound {boundSeg:E3})");
        Assert.True(maxStep <= boundEdge && maxStep > 0);
        Assert.True(maxStepS <= boundSeg && maxStepS > 0);
        Assert.Equal(1.0, MuAt(r * Math.Sin(0.1), r * (1 - Math.Cos(0.1)))); // s = 20 m, centre: pure asphalt
    }

    /// <summary>Braking lightly across an asphalt → gravel line: the blended boundary removes the force jump a hard switch gives.</summary>
    [Fact]
    public void NoTyreForceJumpCrossingASurfaceBoundary()
    {
        var table = Smooth();
        int gr = table.IndexOf("gravel");
        (double MaxJump, double FxBefore, double FxAfter) Run(double width)
        {
            var v = TestCar.Make(tickRateHz: 1920, substeps: 1); // one substep per tick: Diag is every substep
            v.Surfaces = new SurfaceLayer(table, new HalfPlane(0, gr, 20, width));
            v.Reset(0, 0, 0, 15, 0);
            double prev = double.NaN, maxJ = 0, before = 0, after = 0;
            for (int k = 0; k < 1920 * 3; k++)
            {
                v.Tick(new DriverInputs { Brake = 0.15 });
                double fx = v.Diag.Fx[0];
                double xf = v.State.PositionE.X + v.Spec.Corners[0].PositionB.X;
                if (xf is > 18 and < 22 && !double.IsNaN(prev)) maxJ = Math.Max(maxJ, Math.Abs(fx - prev));
                if (xf < 19) before = fx;
                if (xf < 22) after = fx;
                prev = fx;
                Assert.False(double.IsNaN(fx));
            }
            return (maxJ, before, after);
        }
        var hard = Run(0);
        var soft = Run(table.TransitionWidthM);
        output.WriteLine($"FL F_x before {soft.FxBefore:F0} N, after {soft.FxAfter:F0} N; largest change per substep (1/1920 s): hard switch {hard.MaxJump:F1} N, blended {soft.MaxJump:F1} N");
        Assert.True(soft.MaxJump < 0.25 * hard.MaxJump, "blending must spread the change");
    }

    [Fact]
    public void RoughnessHasTheTableRmsAndAnExactGradient()
    {
        var r = new Roughness(0.0048, 1, 10, 3);
        double s2 = 0; int n = 0;
        for (double x = 0; x < 300; x += 0.37)
            for (double y = 0; y < 300; y += 0.41) { double h = r.Eval(x, y).H; s2 += h * h; n++; }
        double rms = Math.Sqrt(s2 / n);
        var (h0, dx, dy) = r.Eval(12.3, 45.6);
        double fdx = (r.Eval(12.3 + 1e-6, 45.6).H - r.Eval(12.3 - 1e-6, 45.6).H) / 2e-6;
        double fdy = (r.Eval(12.3, 45.6 + 1e-6).H - r.Eval(12.3, 45.6 - 1e-6).H) / 2e-6;
        output.WriteLine($"rms {rms * 1000:F2} mm (target 4.80); dh/dx {dx:E4} vs FD {fdx:E4}; dh/dy {dy:E4} vs FD {fdy:E4}");
        Assert.InRange(rms, 0.9 * 0.0048, 1.1 * 0.0048);
        Assert.Equal(fdx, dx, 1e-7);
        Assert.Equal(fdy, dy, 1e-7);
    }

    [Fact]
    public void GravelDriveWithRoughnessIsStableAndRepeatable()
    {
        ulong Run()
        {
            var v = TestCar.Make();
            v.AutoClutch = true;
            v.Surfaces = SurfaceLayer.Uniform(Table, "gravel");
            v.Reset(0, 0, 0, 0, 1);
            for (int k = 0; k < 240 * 10; k++)
                v.Tick(new DriverInputs { Throttle = k < 240 * 6 ? 0.7 : 0, SteerCmd = 0.1 * Math.Sin(k / 240.0), Brake = k > 240 * 7 ? 0.5 : 0 });
            Assert.False(double.IsNaN(v.State.PositionE.X));
            output.WriteLine($"gravel 10 s: x = {v.State.PositionE.X:F2} m, v = {v.State.VelocityE.Length:F2} m/s, mu scale FL {v.Diag.SurfaceMuScale[0]:F3}, pivot guard {v.State.PivotGuardCount}");
            return v.State.Hash();
        }
        Assert.Equal(Run(), Run());
    }

    [Fact]
    public void GridMapLoadsFromPgm()
    {
        string dir = Path.Combine(Path.GetTempPath(), "mx5_surface_test_" + Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(dir);
        try
        {
            // 2 × 2 cells of 1 m: top row (larger y) = 1 (gravel), bottom row = 0 (asphalt).
            var head = System.Text.Encoding.ASCII.GetBytes("P5\n2 2\n255\n");
            File.WriteAllBytes(Path.Combine(dir, "m.pgm"), [.. head, 1, 1, 0, 0]);
            File.WriteAllText(Path.Combine(dir, "m.json"), """{ "image": "m.pgm", "origin_x_m": 0, "origin_y_m": 0, "cell_m": 1, "legend": { "0": "asphalt", "1": "gravel" }, "outside": "grass" }""");
            var warn = new List<string>();
            var p = GridSurfaceProvider.Load(Path.Combine(dir, "m.json"), Table, warn);
            var g = new GroundSample(0, Vec3.UnitZ, 0, double.NaN, double.NaN);
            Assert.Empty(warn);
            Assert.Equal(0, p.Sample(0.5, 0.5, g).I0);   // a cell centre: pure
            Assert.Equal(1, p.Sample(0.5, 0.5, g).N);
            Assert.Equal(Table.IndexOf("gravel"), p.Sample(1.5, 1.5, g).I0);
            var mid = p.Sample(0.5, 1.0, g); // halfway between the centres of rows 0 and 1
            Assert.Equal(2, mid.N);
            Assert.Equal(0.5, mid.W0, 12);
            Assert.Equal(Table.IndexOf("grass"), p.Sample(-5, -5, g).I0);
        }
        finally { Directory.Delete(dir, true); }
    }
}
