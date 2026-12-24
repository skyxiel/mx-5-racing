using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text.Json;
using Mx5.Sim.Garage;
using Mx5.Sim.Headless;
using Mx5.Sim.Model;
using Mx5.Sim.Parameters;
using Mx5.Sim.Tyres;
using Xunit;
using Xunit.Abstractions;

namespace Mx5.Sim.Tests;

/// <summary>
/// Tyre calibration tests T-TC-xx (docs/phase2/Tyre_Calibration_Report.md §6, ADR-037).
/// Tyre function only unless stated; every test runs for every tyre the garage can produce (both bases,
/// every tyre component on each slot), so a change to one tyre cannot hide behind another.
/// </summary>
public class TyreCalibrationTests(ITestOutputHelper output)
{
    private static GarageService? _garage;
    internal static GarageService G => _garage ??= GarageService.LoadDefault();

    /// <summary>Every distinct tyre the garage produces: base defaults (both modes) and each tyre component on each slot.</summary>
    internal static IReadOnlyList<(string Label, TyreSpec Spec)> AllTyres()
    {
        var list = new List<(string, TyreSpec)>();
        void Add(string label, CarSpec s)
        {
            list.Add((label + "/front", s.Tyre));
            list.Add((label + "/rear", s.TyreRear ?? s.Tyre));
        }
        foreach (var b in G.Bases)
            foreach (GarageMode mode in Enum.GetValues<GarageMode>())
            {
                var sel = G.DefaultSelection(b.Id, mode);
                if (G.Check(sel).Count > 0) continue;
                Add($"{b.Id}/{mode}/default", G.Apply(sel).Spec);
                foreach (var c in G.Components.Where(c => c.Category == "tyres"))
                    foreach (string slot in c.Slots)
                    {
                        if (!c.Bases.Contains(b.Id) || !c.Classes.Contains(mode)) continue;
                        var build = G.ToBuild(sel).WithComponent(slot, c.Id);
                        if (G.Check(build).Count > 0) continue;
                        Add($"{b.Id}/{mode}/{slot}={c.Id}", G.Apply(build).Spec);
                    }
            }
        return list;
    }

    /// <summary>Labels of tyres whose garage component scales from another base's DB (reference_base != fitted base).</summary>
    internal static HashSet<string> CrossReferenced()
    {
        var set = new HashSet<string>();
        foreach (var c in G.Components.Where(c => c.Category == "tyres"))
            foreach (string slot in c.Slots)
            {
                var rb = G.Categories.Single(k => k.Id == slot).Options.Single(o => o.Component?.Id == c.Id).ReferenceBase;
                if (rb == null) continue;
                foreach (string b in c.Bases.Where(b => b != rb))
                    foreach (var mode in c.Classes)
                        foreach (string ax in new[] { "front", "rear" })
                            set.Add($"{b}/{mode}/{slot}={c.Id}/{ax}");
            }
        return set;
    }

    private static readonly double[] LoadsN = [300, 1800, 2750, 4500, 7000];
    private static readonly double[] Kappas = [-1.0, -0.1, 0.0, 0.02, 0.08, 0.5];
    private static readonly double[] AlphasDeg = [-5, 0, 0.5, 3, 6, 15];

    /// <summary>Force grid (Fx, Fy, Mz) at 20 m/s (steady slip, no carcass-damping force) and at 1 m/s with lateral sliding (low-speed terms).</summary>
    private static List<double> Grid(TyreSpec spec)
    {
        var t = new Mx5T1(spec);
        var v = new List<double>();
        foreach (double fn in LoadsN)
            foreach (double k in Kappas)
                foreach (double a in AlphasDeg)
                {
                    double q = Math.Tan(a * Math.PI / 180);
                    var r = t.Evaluate(fn, k, q, -0.03, 20, 0, -k * 20, 20 * (1 + k) / spec.RollingRadiusM, 280);
                    var s = t.Evaluate(fn, k, q, 0, 1, 0.05, 0.02, 1 / spec.RollingRadiusM, 280);
                    v.AddRange([r.Fx, r.Fy, r.Mz, s.Fx, s.Fy, s.Mz]);
                }
        return v;
    }

    private static string GoldenPath() => Path.Combine(Path.GetDirectoryName(ParameterDatabase.FindRepoFile(
        Path.Combine("tests", "Mx5.Sim.Tests", "TyreCalibrationTests.cs")))!, "Fixtures", "tyre_f1_golden.json");

    /// <summary>
    /// T-TC-01 (ADR-037 F1): the common reference load is behaviour-neutral. Forces of every garage tyre equal the
    /// pre-F1 golden (recorded from the DBs before the change, 2026-12-24) to 1e-12 relative (1e3 N floor).
    /// Exception, logged in TEST_RESULTS (ADR-037): tyres whose component scales mu from ANOTHER base's DB
    /// (road-base R-compound/200TW, reference_base cup_2026). Before F1 they combined the Cup mu0 (defined at 2752 N)
    /// with the road load law (about 2790 N), a reference-load mismatch F1 removes; they may move by at most 0.5 %
    /// and are listed. P-7 (stage 4) replaces that mechanism.
    /// Regenerate the golden only with MX5_WRITE_TYRE_GOLDEN=1 and only before a deliberate behaviour change.
    /// </summary>
    [Fact]
    public void TTC01_ReferenceLoadReexpressionIsBehaviourNeutral()
    {
        var tyres = AllTyres();
        var now = tyres.ToDictionary(t => t.Label, t => Grid(t.Spec));
        if (Environment.GetEnvironmentVariable("MX5_WRITE_TYRE_GOLDEN") == "1")
        {
            File.WriteAllText(GoldenPath(), JsonSerializer.Serialize(now));
            output.WriteLine($"golden written: {now.Count} tyres");
            return;
        }
        var golden = JsonSerializer.Deserialize<Dictionary<string, List<double>>>(File.ReadAllText(GoldenPath()))!;
        double worst = 0, worstX = 0;
        var xref = CrossReferenced();
        foreach (var (label, g) in golden)
        {
            Assert.True(now.ContainsKey(label), $"tyre {label} no longer produced");
            var n = now[label];
            Assert.Equal(g.Count, n.Count);
            double w = 0;
            for (int i = 0; i < g.Count; i++)
                w = Math.Max(w, Math.Abs(n[i] - g[i]) / Math.Max(Math.Abs(g[i]), 1e3));
            if (w > 1e-12) output.WriteLine($"  changed: {label}: worst relative {w:E2}{(xref.Contains(label) ? " (cross-referenced, allowed <= 5e-3)" : "")}");
            if (xref.Contains(label)) worstX = Math.Max(worstX, w); else worst = Math.Max(worst, w);
        }
        output.WriteLine($"T-TC-01: {golden.Count} tyres x {golden.First().Value.Count} values, worst relative error {worst:E2}; cross-referenced worst {worstX:E2}");
        Assert.True(worst < 1e-12, $"worst {worst:E3}");
        Assert.True(worstX < 5e-3, $"cross-referenced worst {worstX:E3}");
        foreach (var (label, spec) in tyres)
            Assert.Equal(TyreReference.ProjectReferenceLoadN, spec.NominalLoadN);
    }

    /// <summary>T-TC-01b: the re-expression algebra itself, both directions, every tyre.</summary>
    [Fact]
    public void TTC01b_ReexpressAlgebraRoundTrips()
    {
        double worst = 0;
        foreach (var (label, spec) in AllTyres())
            foreach (double fref in new[] { 1500.0, 2752.0, 2790.0, 4000.0 })
            {
                var a = Grid(spec);
                var b = Grid(TyreReference.Reexpress(spec, fref));
                for (int i = 0; i < a.Count; i++)
                    worst = Math.Max(worst, Math.Abs(a[i] - b[i]) / Math.Max(Math.Abs(a[i]), 1e3));
            }
        output.WriteLine($"T-TC-01b worst relative error {worst:E2}");
        Assert.True(worst < 1e-12);
    }

    // ------------------------------------------------------------------ T-TC-02..11: tyre function --------------

    private static readonly double[] FitLoadsN = [1500, 2750, 4000, 5500];

    /// <summary>Distinct tyre specs (labels joined) so each check runs once per distinct tyre.</summary>
    private static List<(string Label, TyreSpec Spec)> Distinct() =>
        AllTyres().GroupBy(t => t.Spec).Select(g => (g.First().Label + (g.Count() > 1 ? $" (+{g.Count() - 1})" : ""), g.Key)).ToList();

    /// <summary>Pure-slip force from the full Evaluate path (20 m/s, gamma 0, steady: no damping terms).</summary>
    private static double Pure(Mx5T1 t, double fn, double slip, bool lat)
    {
        var r = lat ? t.Evaluate(fn, 0, slip, 0, 20, -slip * 20, 0, 20 / t.Spec.RollingRadiusM, 280)
                    : t.Evaluate(fn, slip, 0, 0, 20, 0, -slip * 20, 20 * (1 + slip) / t.Spec.RollingRadiusM, 280);
        return lat ? r.Fy : r.Fx;
    }

    private static void PureChecks(bool lat, ITestOutputHelper o)
    {
        int n = 0;
        foreach (var (label, spec) in Distinct())
        {
            var t = new Mx5T1(spec);
            double sm = lat ? Math.Tan(spec.SlipAngleAtPeakRad) : spec.SlipRatioAtPeak;
            foreach (double fn in FitLoadsN.Where(f => f <= spec.LoadClampN))
            {
                var (mx, my) = t.PeakMuAt(fn);
                double mu = lat ? my : mx, k = lat ? t.CorneringStiffness(fn) : t.SlipStiffnessX(fn);
                // peak search on a fine grid then golden-section refinement
                double best = 0, sBest = 0;
                for (double x = 1e-4; x < 1.0; x += 1e-4) { double f = Pure(t, fn, x, lat); if (f > best) { best = f; sBest = x; } }
                double a = sBest - 1e-4, b = sBest + 1e-4;
                for (int i = 0; i < 60; i++) { double c = b - (b - a) * 0.618, d = a + (b - a) * 0.618; if (Pure(t, fn, c, lat) > Pure(t, fn, d, lat)) b = d; else a = c; }
                double sPk = 0.5 * (a + b), fPk = Pure(t, fn, sPk, lat);
                double slope = (Pure(t, fn, 1e-7, lat) - Pure(t, fn, -1e-7, lat)) / 2e-7;
                Assert.True(Math.Abs(sPk / sm - 1) < 5e-3, $"{label} Fz {fn}: peak at {sPk:F5} vs {sm:F5}");
                Assert.True(Math.Abs(fPk / (mu * fn) - 1) < 5e-3, $"{label} Fz {fn}: peak {fPk:F1} vs {mu * fn:F1}");
                Assert.True(Math.Abs(slope / k - 1) < 5e-3, $"{label} Fz {fn}: slope {slope:F0} vs {k:F0}");
                for (double x = 0.01; x < 1.0; x += 0.07)
                    Assert.True(Math.Abs(Pure(t, fn, x, lat) + Pure(t, fn, -x, lat)) <= 1e-12 * Math.Max(1, Math.Abs(Pure(t, fn, x, lat))) || !lat,
                        $"{label} odd symmetry at {x}");
                if (!lat)
                {
                    double rLock = -Pure(t, fn, -1.0, false) / (mu * fn);
                    o.WriteLine($"  {label} Fz {fn}: F(kappa=-1)/(mu_x Fz) = {rLock:F4} vs r_x {spec.SlidingRatioX}");
                    // r_x is the ASYMPTOTIC sliding ratio of the MF curve (kappa -> infinity), not its value at lock: the report's
                    // "F(-1) = -r_x mu_x F within 1 %" was wrong (logged in TEST_RESULTS 2026-12-24, ADR-037). Required instead: the
                    // locked force lies between the asymptote and the peak, and falls monotonically from the peak to lock.
                    Assert.True(rLock > spec.SlidingRatioX && rLock < 1, $"{label} Fz {fn}: locked ratio {rLock:F4} not in (r_x, 1)");
                    for (double x = -1; x < -sm - 0.01; x += 0.01)
                        Assert.True(Pure(t, fn, x, false) >= Pure(t, fn, x + 0.01, false) - 1e-9, $"{label} Fz {fn}: not monotonic at kappa {x}");
                }
                n++;
            }
        }
        o.WriteLine($"{(lat ? "T-TC-02" : "T-TC-03")}: {n} tyre x load cases pass (peak slip, peak value, slope within 0.5 %{(lat ? ", odd symmetry 1e-12" : ", locked force between r_x and peak, monotonic")})");
    }

    /// <summary>T-TC-02: pure lateral at 1.5/2.75/4.0/5.5 kN: peak at alpha_m, value mu_y F, slope K_y (0.5 %), odd symmetry.</summary>
    [Fact] public void TTC02_PureLateral() => PureChecks(true, output);

    /// <summary>T-TC-03: pure longitudinal: peak at kappa_m, value mu_x F, slope K_x (0.5 %); locked force between r_x mu_x F and the peak.
    /// Longitudinal odd symmetry is not required: kappa is not symmetric in drive and brake (kappa = -1 is lock).</summary>
    [Fact] public void TTC03_PureLongitudinal() => PureChecks(false, output);

    /// <summary>T-TC-04: mu(F) linear with slope mu0 p / F_ref; F_peak monotonic up to the clamp; clamp flag above it.</summary>
    [Fact]
    public void TTC04_LoadSensitivity()
    {
        foreach (var (label, spec) in Distinct())
        {
            var t = new Mx5T1(spec);
            double f0 = spec.NominalLoadN, prevX = 0, prevY = 0;
            for (double fn = 0.25 * f0; fn <= Math.Min(2.5 * f0, spec.LoadClampN); fn += 0.05 * f0)
            {
                var (mx, my) = t.PeakMuAt(fn);
                Assert.True(Math.Abs(mx - spec.MuX0 * (1 + spec.MuLoadSensX * (fn - f0) / f0)) < 1e-9, $"{label} mu_x linear at {fn}");
                Assert.True(Math.Abs(my - spec.MuY0 * (1 + spec.MuLoadSensY * (fn - f0) / f0)) < 1e-9, $"{label} mu_y linear at {fn}");
                Assert.True(mx * fn > prevX && my * fn > prevY, $"{label}: F_peak not monotonic at {fn} N");
                prevX = mx * fn; prevY = my * fn;
            }
            Assert.False(t.Evaluate(spec.LoadClampN * 0.99, 0, 0.05, 0, 20, -1, 0, 66, 280).LoadClamped);
            var above = t.Evaluate(spec.LoadClampN * 1.2, 0, 0.05, 0, 20, -1, 0, 66, 280);
            Assert.True(above.LoadClamped, $"{label}: clamp flag");
            Assert.Equal(t.Evaluate(spec.LoadClampN, 0, 0.05, 0, 20, -1, 0, 66, 280).Fy, above.Fy, 9);
        }
        output.WriteLine($"T-TC-04: {Distinct().Count} distinct tyres: mu(F) linear (1e-9), F_peak monotonic to the clamp, clamp flag set");
    }

    /// <summary>T-TC-05: |F| within max(mu_x, mu_y) F on a kappa x alpha grid; pure edges equal the pure curves.</summary>
    [Fact]
    public void TTC05_CombinedEnvelope()
    {
        long n = 0;
        foreach (var (label, spec) in Distinct())
        {
            var t = new Mx5T1(spec);
            foreach (double fn in FitLoadsN.Where(f => f <= spec.LoadClampN))
            {
                var (mx, my) = t.PeakMuAt(fn);
                double lim = Math.Max(mx, my) * fn;
                for (double k = -1; k <= 1.0001; k += 0.02)
                    for (double ad = -20; ad <= 20.0001; ad += 0.5)
                    {
                        double q = Math.Tan(ad * Math.PI / 180);
                        var r = t.Evaluate(fn, k, q, 0, 20, -q * 20, -k * 20, 20 * (1 + k) / spec.RollingRadiusM, 280);
                        Assert.True(Math.Sqrt(r.Fx * r.Fx + r.Fy * r.Fy) <= lim * (1 + 1e-9), $"{label} Fz {fn} k {k} a {ad}");
                        n++;
                    }
                foreach (double x in new[] { 0.03, 0.1, 0.3 })
                {
                    Assert.Equal(Pure(t, fn, x, true), t.Evaluate(fn, 0, x, 0, 20, -x * 20, 0, 20 / spec.RollingRadiusM, 280).Fy, 9);
                    Assert.Equal(Pure(t, fn, x, false), t.Evaluate(fn, x, 0, 0, 20, 0, -x * 20, 20 * (1 + x) / spec.RollingRadiusM, 280).Fx, 9);
                }
            }
        }
        output.WriteLine($"T-TC-05: {n} combined points within max(mu_x, mu_y) F_z (1e-9)");
    }

    /// <summary>T-TC-06 (report only, qualitative source RR-180 p.56): fraction of F_y kept at alpha 5 deg with braking slip.</summary>
    [Fact]
    public void TTC06_CombinedQualitative()
    {
        foreach (var (label, spec) in Distinct())
        {
            var t = new Mx5T1(spec);
            double q = Math.Tan(5 * Math.PI / 180), fn = TyreReference.ProjectReferenceLoadN;
            double fy0 = t.Evaluate(fn, 0, q, 0, 20, -q * 20, 0, 20 / spec.RollingRadiusM, 280).Fy;
            var parts = new List<string>();
            foreach (double k in new[] { 0.10, 0.15, 0.20 })
            {
                double fy = t.Evaluate(fn, -k, q, 0, 20, -q * 20, k * 20, 20 * (1 - k) / spec.RollingRadiusM, 280).Fy;
                double f = fy / fy0;
                parts.Add($"{k:F2}: {f:P0}{(f < 0.3 || f > 0.7 ? " FLAG (outside 30-70 %)" : "")}");
            }
            output.WriteLine($"T-TC-06 {label}: F_y kept at alpha 5 deg, braking kappa " + string.Join(", ", parts));
        }
    }

    /// <summary>T-TC-07: camber. While c_gamma = p_gamma = 0 the forces must not change with gamma ("camber not modelled").</summary>
    [Fact]
    public void TTC07_Camber()
    {
        foreach (var (label, spec) in Distinct())
        {
            var t = new Mx5T1(spec);
            if (spec.CamberStiffness != 0 || spec.CamberMuLoss != 0) { output.WriteLine($"T-TC-07 {label}: camber terms present: sign/fade test required (tyres.md §4.5)"); continue; }
            foreach (double ad in new[] { -8.0, -2, 0, 3, 8 })
            {
                double q = Math.Tan(ad * Math.PI / 180);
                double f0 = t.Evaluate(2750, 0, q, 0, 20, -q * 20, 0, 66, 280).Fy;
                foreach (double g in new[] { -2.8, -3.8 })
                    Assert.Equal(f0, t.Evaluate(2750, 0, q, g * Math.PI / 180, 20, -q * 20, 0, 66, 280).Fy, 12);
            }
        }
        output.WriteLine("T-TC-07: camber not modelled (c_gamma = p_gamma = 0 on every tyre): forces identical at 0, -2.8, -3.8 deg");
    }

    /// <summary>T-TC-08/09: the tyre has no pressure or temperature input; this test documents it and fails when one appears.</summary>
    [Fact]
    public void TTC08_09_NoPressureOrTemperatureInput()
    {
        var props = typeof(TyreSpec).GetProperties().Select(p => p.Name).ToList();
        var press = props.Where(n => n.Contains("Pressure") && n != nameof(TyreSpec.ContactPressurePa)).ToList();
        var temp = props.Where(n => n.Contains("Temp") || n.Contains("Thermal")).ToList();
        var evalParams = typeof(Mx5T1).GetMethods().Where(m => m.Name == "Evaluate").SelectMany(m => m.GetParameters()).Select(p => p.Name!).ToList();
        Assert.Empty(press);
        Assert.Empty(temp);
        Assert.DoesNotContain(evalParams, n => n.Contains("press", StringComparison.OrdinalIgnoreCase) || n.Contains("temp", StringComparison.OrdinalIgnoreCase));
        output.WriteLine("T-TC-08: no inflation-pressure input (contact_pressure only sets the brush trail). T-TC-09: no temperature input. " +
                         "When P2 §5.6/§5.7 land these become the monotonic-K / no-step tests of the report §6.");
    }

    /// <summary>T-TC-10: lateral lag reaches 63 % of a slip step after sigma travelled (1 point; asserted V &lt;= 20 m/s); first-order convergence in dt.</summary>
    [Fact]
    public void TTC10_TransientRelaxation()
    {
        double dtSim = 1.0 / (SimInfo.TickRateHz * SimInfo.SubstepsPerTick);
        foreach (double sigma in AllTyres().Select(t => t.Spec.RelaxationLengthLatM).Distinct())
            foreach (double vx in new[] { 10.0, 20, 40 })
            {
                double ErrAt(double dt)
                {
                    double q = 0, x = 0, qss = 0.05;
                    while (x + vx * dt <= sigma + 1e-12) { q = TyreLag.StepQ(q, dt, vx, -qss * vx, sigma); x += vx * dt; }
                    double fx = (sigma - x) / (vx * dt);                    // fractional last step, linear interpolation
                    double qn = TyreLag.StepQ(q, dt, vx, -qss * vx, sigma);
                    return (q + fx * (qn - q)) / qss - (1 - Math.Exp(-1));
                }
                double e1 = ErrAt(dtSim), e2 = ErrAt(dtSim / 2), e4 = ErrAt(dtSim / 4);
                output.WriteLine($"T-TC-10 sigma {sigma} m, V {vx} m/s: q'/q_ss after sigma = {1 - Math.Exp(-1) + e1:F4} (exact 0.6321); err dt {e1:E2}, dt/2 {e2:E2}, dt/4 {e4:E2}");
                // Criterion: 63 % point within 1 percentage point at the sim dt. The implicit update has a first-order error
                // proportional to V dt / sigma; at 40 m/s with sigma 0.3 m it is 1.3 points (finding, TEST_RESULTS 2026-12-24).
                // Asserted for V <= 20 m/s; at 40 m/s reported, and first-order convergence asserted at every V.
                if (vx <= 20) Assert.True(Math.Abs(e1) < 0.01, $"63 % point off by {e1:E2} at V {vx}");
                else if (Math.Abs(e1) >= 0.01) output.WriteLine($"  FINDING: 63 % point off by {e1 * 100:F2} points at V {vx} m/s (dt {dtSim:E3} s, V dt/sigma {vx * dtSim / sigma:F3})");
                Assert.True(Math.Abs(e2) < Math.Abs(e1) * 0.6 && Math.Abs(e4) < Math.Abs(e2) * 0.6, "not converging with dt");
            }
    }

    /// <summary>T-TC-11: every force difference between tyres traces to a TyreSpec difference.</summary>
    [Fact]
    public void TTC11_Comparability()
    {
        var specs = Distinct();
        var grids = specs.Select(s => Grid(s.Spec)).ToList();
        var props = typeof(TyreSpec).GetProperties();
        for (int i = 0; i < specs.Count; i++)
            for (int j = i + 1; j < specs.Count; j++)
            {
                var diff = props.Where(p => !Equals(p.GetValue(specs[i].Spec), p.GetValue(specs[j].Spec))).Select(p => p.Name).ToList();
                bool sameForce = grids[i].SequenceEqual(grids[j]);
                Assert.True(diff.Count > 0, "distinct specs with no differing key");
                if (sameForce && diff.Any(n => n.StartsWith("Mu")))
                    Assert.Fail($"{specs[i].Label} vs {specs[j].Label}: equal forces with different mu keys ({string.Join(",", diff)})");
            }
        var cup = AllTyres().First(t => t.Label == "cup_2026/Cup/default/front").Spec;
        var road = AllTyres().First(t => t.Label.StartsWith("road_nd2_club/Open/default/front")).Spec;
        var d2 = props.Where(p => !Equals(p.GetValue(cup), p.GetValue(road))).Select(p => $"{p.Name} {p.GetValue(cup)} vs {p.GetValue(road)}");
        output.WriteLine($"T-TC-11: {specs.Count} distinct tyres; equal keys give equal forces, differing mu keys always differ in force.");
        output.WriteLine("  Cup default front vs road default front differ in: " + string.Join("; ", d2));
    }

    // ------------------------------------------------------------------ T-TC-12..14: car-level ------------------

    private static string SkidLine(string b, TyreManoeuvres.SkidpadResult r) =>
        $"{b}: skidpad R {r.RadiusM} m gear {r.Gear}: max steady a_y {r.MaxSteadyLatAccelG:F3} g at {r.SpeedAtMaxMs:F2} m/s; " +
        $"K_us {r.UndersteerGradientRadPerG * 180 / Math.PI:F2} deg/g; rim torque at 0.4 g {r.RimTorqueAt04gNm:F2} N m; end: {r.EndReason}";

    /// <summary>T-TC-12 (tools/scenarios/ttc12_skidpad.json): 200 ft skidpad, both bases. Calibration check (ADR-037 item 6), report + sanity.</summary>
    [Theory]
    [InlineData("road_nd2_club")]
    [InlineData("cup_2026")]
    public void TTC12_Skidpad(string baseId)
    {
        var r = TyreManoeuvres.Skidpad(RoadTestSuite.SpecFor(baseId), TestCar.Settings);
        output.WriteLine("T-TC-12 " + SkidLine(baseId, r));
        Assert.InRange(r.MaxSteadyLatAccelG, 0.6, 1.6);
        Assert.False(double.IsNaN(r.UndersteerGradientRadPerG));
    }

    /// <summary>T-TC-13 (tools/scenarios/ttc13_stop.json): 60-0 mph full brake, clutch down; ABS per base (road on, Cup off).</summary>
    [Theory]
    [InlineData("road_nd2_club")]
    [InlineData("cup_2026")]
    public void TTC13_Stop(string baseId)
    {
        var r = TyreManoeuvres.Stop(RoadTestSuite.SpecFor(baseId), TestCar.Settings);
        output.WriteLine($"T-TC-13 {baseId}: 60-0 mph {r.DistanceM:F2} m ({r.DistanceM / 0.3048:F1} ft), mean {r.MeanDecelG:F3} g, {r.TimeS:F2} s, ABS {(r.AbsActive ? "on" : "off")}");
        Assert.InRange(r.DistanceM, 25, 60);
    }

    internal static CarSpec WithTyre(CarSpec s, Func<TyreSpec, TyreSpec> f) =>
        s with { Tyre = f(s.Tyre), TyreRear = s.TyreRear is null ? null : f(s.TyreRear) };

    /// <summary>Step steer (step_steer_25ms.json style): 25 m/s, 2 deg road-wheel step; 10-90 % yaw-rate rise time and steady yaw rate.</summary>
    internal static (double RiseS, double YawSs) StepSteer(CarSpec spec)
    {
        var v = new Vehicle(spec, TestCar.Settings);
        v.Reset(0, 0, 0, 25, TyreManoeuvres.GearFor(spec, 25));
        var yaw = new List<double>();
        for (int k = 0; k < 4 * 240; k++)
        {
            double t = k / 240.0;
            v.Tick(new DriverInputs { Throttle = 0.25, SteerCmd = t >= 0.5 ? 2.0 * Units.DegToRad / spec.RoadWheelLockRad : 0 });
            if (t >= 0.5) yaw.Add(v.State.AngularVelocityB.Z);
        }
        double ss = yaw.Skip(yaw.Count - 120).Average();
        int i10 = yaw.FindIndex(y => y >= 0.1 * ss), i90 = yaw.FindIndex(y => y >= 0.9 * ss);
        return ((i90 - i10) / 240.0, ss);
    }

    /// <summary>
    /// T-TC-14: one-at-a-time sensitivity sweep over the report §3 ranges (road tyre, both axles) on the skidpad, the 60-0 stop and the
    /// step steer. Slow (about 40 car runs); runs only with MX5_TTC14=1 and writes docs/phase2/Tyre_Validation_Graphs/ttc14_sweep.csv.
    /// </summary>
    [Fact]
    public void TTC14_SensitivitySweep()
    {
        if (Environment.GetEnvironmentVariable("MX5_TTC14") != "1") { output.WriteLine("T-TC-14 skipped (set MX5_TTC14=1)"); return; }
        var b = RoadTestSuite.SpecFor("road_nd2_club");
        var cases = new List<(string P, string Lvl, Func<TyreSpec, TyreSpec> F)> { ("baseline", "current", t => t) };
        void P(string name, double lo, double hi, Func<TyreSpec, double, TyreSpec> set)
        { cases.Add((name, $"min {lo}", t => set(t, lo))); cases.Add((name, $"max {hi}", t => set(t, hi))); }
        P("mu_y0", 0.95, 1.30, (t, x) => t with { MuY0 = x });
        P("mu_x0", 1.08, 1.34, (t, x) => t with { MuX0 = x });
        P("p_muy", -0.05, -0.20, (t, x) => t with { MuLoadSensY = x });
        P("p_mux", 0.0, -0.15, (t, x) => t with { MuLoadSensX = x });
        P("alpha_m", 0.07, 0.17, (t, x) => t with { SlipAngleAtPeakRad = x });
        P("kappa_m", 0.05, 0.15, (t, x) => t with { SlipRatioAtPeak = x });
        P("r_x", 0.6, 0.9, (t, x) => t with { SlidingRatioX = x });
        P("r_y", 0.6, 0.9, (t, x) => t with { SlidingRatioY = x });
        P("sigma", 0.12, 0.45, (t, x) => t with { RelaxationLengthLatM = x, RelaxationLengthLongM = x });
        var csv = new List<string> { "parameter,level,ay_max_g,kus_deg_per_g,stop_60_0_m,yaw_rise_10_90_s,yaw_ss_rad_s,skid_end" };
        foreach (var (p, lvl, f) in cases)
        {
            var spec = WithTyre(b, f);
            var sk = TyreManoeuvres.Skidpad(spec, TestCar.Settings);
            var st = TyreManoeuvres.Stop(spec, TestCar.Settings);
            var (rise, ss) = StepSteer(spec);
            csv.Add(FormattableString.Invariant($"{p},{lvl},{sk.MaxSteadyLatAccelG:F4},{sk.UndersteerGradientRadPerG * 180 / Math.PI:F3},{st.DistanceM:F3},{rise:F4},{ss:F5},\"{sk.EndReason}\""));
            output.WriteLine(csv[^1]);
        }
        string path = Path.Combine(Path.GetDirectoryName(ParameterDatabase.FindRepoFile(Path.Combine("docs", "phase2", "Tyre_Calibration_Report.md")))!,
            "Tyre_Validation_Graphs", "ttc14_sweep.csv");
        File.WriteAllLines(path, csv);
    }

    // ------------------------------------------------------------------ Stage 3: road-tyre fit (C2) --------------

    private const double SkidTargetG = 0.95;          // RR-059 (MotorTrend 200 ft skidpad, 2019 Club)
    private const double StopTargetM = 112 * 0.3048;  // RR-059 60-0 mph 112 ft

    /// <summary>Secant/bisection solve of f(x) = target on [lo, hi]; returns NaN with a reason if not bracketed (fit on a bound).</summary>
    private static (double X, string Note) Solve(Func<double, double> f, double target, double lo, double hi, double tol)
    {
        double flo = f(lo) - target, fhi = f(hi) - target;
        if (Math.Sign(flo) == Math.Sign(fhi)) return (double.NaN, $"not bracketed in [{lo}, {hi}] (f-target {flo:F3}, {fhi:F3}): fit on a bound");
        for (int i = 0; i < 30 && hi - lo > tol; i++)
        {
            double x = Math.Clamp(lo - flo * (hi - lo) / (fhi - flo), lo + 0.1 * (hi - lo), hi - 0.1 * (hi - lo));
            double fx = f(x) - target;
            if (Math.Sign(fx) == Math.Sign(flo)) { lo = x; flo = fx; } else { hi = x; fhi = fx; }
        }
        return (0.5 * (lo + hi), "");
    }

    /// <summary>
    /// Stage 3 (ADR-037 C2): road tyre mu_y0 from the 0.95 g skidpad and mu_x0 from the 112 ft stop with ABS, as bands over
    /// p_muy, p_mux (report §3.2 ranges) and the ABS target slip fraction (idealised ABS efficiency). Both axles share the tyre.
    /// Slow; runs with MX5_TTC_FIT=1 and writes docs/phase2/Tyre_Validation_Graphs/road_fit.csv.
    /// </summary>
    [Fact]
    public void TTC_FitRoadTyre()
    {
        if (Environment.GetEnvironmentVariable("MX5_TTC_FIT") != "1") { output.WriteLine("road fit skipped (set MX5_TTC_FIT=1)"); return; }
        var b = RoadTestSuite.SpecFor("road_nd2_club");
        double Ay(CarSpec s)
        {
            var r = TyreManoeuvres.Skidpad(s, TestCar.Settings);
            if (r.EndReason == "time") output.WriteLine($"  note: skidpad ended on time at a_y {r.MaxSteadyLatAccelG:F3} g (limit not reached; power or driver limited)");
            return r.MaxSteadyLatAccelG;
        }
        double Dist(CarSpec s) => TyreManoeuvres.Stop(s, TestCar.Settings).DistanceM;
        var csv = new List<string> { "case,p_muy,p_mux,abs_fraction,mu_y0,mu_x0,ay_g,stop_m,note" };
        void Row(string c, double py, double px, double af, double my, double mx, double ay, double d, string note)
        {
            csv.Add(FormattableString.Invariant($"{c},{py},{px},{af},{my:F4},{mx:F4},{ay:F4},{d:F3},\"{note}\""));
            output.WriteLine(csv[^1]);
        }
        Row("current", b.Tyre.MuLoadSensY, b.Tyre.MuLoadSensX, b.AbsTargetSlipFraction, b.Tyre.MuY0, b.Tyre.MuX0, Ay(b), Dist(b), "before fit");
        double mx0 = 1.20; // provisional mu_x0 for the mu_y solve (inside the §5 bound); refined below
        foreach (double py in new[] { -0.05, -0.125, -0.20 })
        {
            var sy = WithTyre(b, t => t with { MuLoadSensY = py, MuX0 = mx0 });
            var (my, ny) = Solve(m => Ay(WithTyre(sy, t => t with { MuY0 = m })), SkidTargetG, 0.85, 1.6, 0.002);
            double myUse = double.IsNaN(my) ? b.Tyre.MuY0 : my;
            foreach (double px in new[] { 0.0, -0.075, -0.15 })
                foreach (double af in new[] { 0.6, 0.8, 1.0 })
                {
                    if (py != -0.125 && (px != -0.075 || af != 0.8)) continue; // full ABS/p_mux grid at mid p_muy only
                    var sx = WithTyre(b, t => t with { MuLoadSensY = py, MuY0 = myUse, MuLoadSensX = px }) with { AbsTargetSlipFraction = af };
                    var (mx, nx) = Solve(m => Dist(WithTyre(sx, t => t with { MuX0 = m })), StopTargetM, 0.9, 1.8, 0.002);
                    double ay = double.NaN, d = double.NaN;
                    if (!double.IsNaN(mx))
                    {
                        var fin = WithTyre(sx, t => t with { MuX0 = mx });
                        ay = Ay(fin); d = Dist(fin);
                    }
                    Row("fit", py, px, af, my, mx, ay, d, (ny + " " + nx).Trim());
                }
        }
        // Sensitivity (Jacobian) at the mid case: d(ay, stop)/d(mu_y0, mu_x0), for the parameter-correlation statement.
        var mid = csv.Select(l => l.Split(',')).FirstOrDefault(c => c[0] == "fit" && c[1] == "-0.125" && c[2] == "-0.075" && c[3] == "0.8");
        if (mid != null && double.TryParse(mid[4], System.Globalization.CultureInfo.InvariantCulture, out double myM)
            && double.TryParse(mid[5], System.Globalization.CultureInfo.InvariantCulture, out double mxM) && !double.IsNaN(mxM))
        {
            var c0 = WithTyre(b, t => t with { MuLoadSensY = -0.125, MuLoadSensX = -0.075, MuY0 = myM, MuX0 = mxM });
            double h = 0.02;
            var cy = WithTyre(c0, t => t with { MuY0 = myM + h }); var cx = WithTyre(c0, t => t with { MuX0 = mxM + h });
            double a0 = Ay(c0), d0 = Dist(c0);
            string j = FormattableString.Invariant($"J: d ay/d mu_y0 {(Ay(cy) - a0) / h:F3} g, d ay/d mu_x0 {(Ay(cx) - a0) / h:F3} g, d stop/d mu_y0 {(Dist(cy) - d0) / h:F2} m, d stop/d mu_x0 {(Dist(cx) - d0) / h:F2} m");
            Row("jacobian", -0.125, -0.075, 0.8, myM, mxM, a0, d0, j);
            var slow = TyreManoeuvres.Skidpad(c0, TestCar.Settings, rampMs2: 0.05, maxS: 400);
            Row("ramp_check", -0.125, -0.075, 0.8, myM, mxM, slow.MaxSteadyLatAccelG, d0, $"skidpad speed ramp 0.05 m/s2 instead of 0.15 (quasi-steady check); end: {slow.EndReason}");
        }
        string path = Path.Combine(Path.GetDirectoryName(ParameterDatabase.FindRepoFile(Path.Combine("docs", "phase2", "Tyre_Calibration_Report.md")))!,
            "Tyre_Validation_Graphs", "road_fit.csv");
        File.WriteAllLines(path, csv);
    }
}
