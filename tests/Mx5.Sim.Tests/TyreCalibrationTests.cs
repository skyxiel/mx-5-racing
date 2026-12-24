using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text.Json;
using Mx5.Sim.Garage;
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
}
