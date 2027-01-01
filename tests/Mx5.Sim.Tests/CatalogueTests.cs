using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text.Json;
using Mx5.Sim;
using Mx5.Sim.Garage;
using Mx5.Sim.Model;
using Mx5.Sim.Parameters;
using Mx5.Sim.Surface;
using Mx5.Sim.Tyres;
using Xunit;
using Xunit.Abstractions;

namespace Mx5.Sim.Tests;

/// <summary>Component catalogue (ADR-034 MB stage 2; MODIFICATION_ARCHITECTURE §13): T-MOD-CAT-1 and T-MOD-CAT-2 over every component file.</summary>
public class CatalogueTests(ITestOutputHelper output)
{
    private static GarageService? _garage;
    internal static GarageService G => _garage ??= GarageService.LoadDefault();

    /// <summary>Each compatible (base, class, slot) where the component is not the default, as a build with it fitted.</summary>
    private static IEnumerable<(string Base, GarageMode Mode, string Slot, Build Build)> Fits(GarageService g, ComponentInfo c)
    {
        foreach (string b in c.Bases)
            foreach (var mode in c.Classes)
                foreach (string slot in c.Slots)
                {
                    var cat = g.Categories.Single(k => k.Id == slot);
                    var opt = cat.Options.Single(o => o.Component?.Id == c.Id);
                    if (opt.IsDefaultOn(b)) continue;
                    yield return (b, mode, slot, g.ToBuild(g.DefaultSelection(b, mode)).WithComponent(slot, c.Id));
                }
    }

    private static bool Drive(CarSpec spec, SurfaceTable table, string surface, ITestOutputHelper o, string label)
    {
        var v = TestCar.Make(spec); v.AutoClutch = true; v.Reset(0, 0, 0, 0, 1);
        v.Surfaces = new SurfaceLayer(table, new UniformSurfaceProvider(table.IndexOf(surface)));
        double maxW = 0;
        for (int k = 0; k < 10 * SimInfo.TickRateHz; k++)
        {
            double t = k / (double)SimInfo.TickRateHz;
            v.Tick(new DriverInputs { Throttle = t < 6 ? 0.7 : 0, Brake = t > 8 ? 0.4 : 0, SteerCmd = 0.2 * Math.Sin(0.8 * t), GearUp = k == 3 * SimInfo.TickRateHz });
            maxW = Math.Max(maxW, v.State.AngularVelocityB.Length);
        }
        var s = v.State;
        bool finite = double.IsFinite(s.PositionE.Length) && double.IsFinite(s.VelocityE.Length) && double.IsFinite(s.AngularVelocityB.Length);
        bool stable = finite && maxW < 20 && s.PositionE.Z > -1 && s.PositionE.Z < 3;
        o.WriteLine($"    {label} on {surface}: 10 s, end speed {s.VelocityE.Length:F2} m/s, max |omega| {maxW:F2} rad/s, z {s.PositionE.Z:F3} m: {(stable ? "stable" : "UNSTABLE")}");
        return stable;
    }

    [Fact]
    public void TModCat1_EveryComponent_Loads_ChangesOnlyItsAffects_RemovesExactly_AndDrives()
    {
        var table = SurfaceTable.LoadDefault();
        // No ice surface is defined yet (config/sim/surfaces.json); the lowest-grip surface stands in for it (KNOWN_LIMITATIONS).
        string low = table.Contains("ice") ? "ice" : "grass_wet";
        int fitted = 0, gated = 0;
        var drives = new List<(CarSpec Spec, string Surface, string Label)>();
        foreach (var c in G.Components)
        {
            Assert.False(string.IsNullOrWhiteSpace(c.Name), c.Id);
            Assert.False(string.IsNullOrWhiteSpace(c.Description), c.Id);
            Assert.NotEmpty(c.Slots); Assert.NotEmpty(c.Bases); Assert.NotEmpty(c.Classes);
            Assert.False(string.IsNullOrWhiteSpace(c.PerformanceText), c.Id);
            Assert.NotNull(c.Cost);
            bool built = c.ModelRequirements.All(G.Capabilities.Contains);
            output.WriteLine($"{c.Id} [{c.Category}] slots [{string.Join(",", c.Slots)}] needs [{string.Join(",", c.ModelRequirements)}] affects [{string.Join(", ", c.Affects)}]");
            foreach (var (b, mode, slot, build) in Fits(G, c))
            {
                if (!built || !G.Categories.Single(k => k.Id == slot).ModelRequirements.All(G.Capabilities.Contains))
                {
                    var errs = G.Check(build);
                    bool listedNotOffered = !G.CategoriesFor(G.DefaultSelection(b, mode)).Any(k => k.Options.Any(o => o.Component?.Id == c.Id && k.Id == slot));
                    output.WriteLine($"  {b}/{mode} {slot}: gated, listed but not offered {listedNotOffered}; Check: {string.Join(" | ", errs)}");
                    Assert.True(listedNotOffered);
                    Assert.Contains(errs, e => e.Contains("not built"));
                    gated++;
                    continue;
                }
                var errors = G.Check(build);
                if (errors.Count > 0) { output.WriteLine($"  {b}/{mode} {slot}: refused by the rules: {string.Join(" | ", errors)}"); continue; }
                var baseR = G.Apply(G.DefaultSelection(b, mode));
                var r = G.Apply(build);
                // PM §7.2: a rear-axle slot changes TyreRear only; any other tyre field changes both axles' (effective) tyres.
                var prefixes = c.Affects.SelectMany(a => slot == "tyre_rear" ? [a.Replace("Tyre.", "TyreRear.")]
                    : a.StartsWith("Tyre.", StringComparison.Ordinal) ? new[] { a, "TyreRear." + a[5..] } : [a]).ToArray();
                static CarSpec Eff(CarSpec s) => s with { TyreRear = s.TyreRear ?? s.Tyre }; // rear tyre as driven (PM §7.2)
                var diff = ModificationTests.BitDiff(Eff(baseR.Spec), Eff(r.Spec), "Source");
                var unexpected = diff.Where(f => !prefixes.Any(p => f.StartsWith(p, StringComparison.Ordinal))).ToList();
                var back = ModificationTests.BitDiff(baseR.Spec, G.Apply(build.WithoutComponent(slot)).Spec);
                output.WriteLine($"  {b}/{mode} {slot}: {diff.Count} leaves change, unexpected [{string.Join(", ", unexpected)}]; removed -> {back.Count} differ; id {r.SetupId}");
                Assert.Empty(unexpected);
                bool sameAsFront = slot == "tyre_rear" && G.ActiveOption(G.DefaultSelection(b, mode), "tyre")?.Component?.Id == c.Id;
                bool looksOnly = c.Affects.Count == 0 && c.Caveat?.StartsWith("Looks only", StringComparison.Ordinal) == true;
                if (looksOnly) Assert.Empty(diff); // drawn on the car, must not touch the physics
                else if (!sameAsFront) Assert.NotEmpty(diff);
                Assert.Empty(back);
                foreach (string surface in new[] { "asphalt", low }) drives.Add((r.Spec, surface, $"{c.Id} {b} {slot}"));
                fitted++;
            }
        }
        // Each drive has its own car, so they run side by side.
        var bad = new System.Collections.Concurrent.ConcurrentBag<string>();
        System.Threading.Tasks.Parallel.ForEach(drives, d => { if (!Drive(d.Spec, table, d.Surface, output, d.Label)) bad.Add($"{d.Label} on {d.Surface}"); });
        Assert.Empty(bad);
        output.WriteLine($"{G.Components.Count} components loaded; {fitted} fits applied and driven; {gated} gated fits refused with the reason");
        Assert.True(fitted >= 12);
    }

    // ---------------------------------------------------------------- T-MOD-CAT-2

    /// <summary>The direction metrics named in the components' performance_implications.direction.</summary>
    internal static double Metric(CarSpec s, string name)
    {
        double g = Units.StandardGravity, W = s.MassKg * g;
        double Grip(Func<(double MuX, double MuY), double> pick) =>
            Enumerable.Range(0, 4).Sum(i => pick(new Mx5T1(s.TyreAt(i)).PeakMuAt(s.Corners[i].StaticLoadN)) * s.Corners[i].StaticLoadN) / W;
        double RollK(int i0, double t, double arb) => (s.Corners[i0].WheelRateNPerM + arb) * t * t / 2;
        return name switch
        {
            "mass" => s.MassKg,
            "cg_height" => s.CgHeightM,
            "front_fraction" => s.CgToRearAxleM / s.WheelbaseM,
            "lateral_grip" => Grip(m => m.MuY),
            "longitudinal_grip" => Grip(m => m.MuX),
            "roll_stiffness" => RollK(0, s.TrackFrontM, s.ArbFrontNPerM) + RollK(2, s.TrackRearM, s.ArbRearNPerM),
            "peak_engine_torque" => s.Engine.WotTorqueNm.Max(),
            "wheel_inertia" => s.Tyre.WheelSpinInertiaKgM2,
            "lsd_lock_accel" => s.Drivetrain.LsdLockingAccel,
            "lsd_lock_decel" => s.Drivetrain.LsdLockingDecel,
            "diff_spool" => s.Drivetrain.DiffType == DiffType.Spool ? 1 : 0,
            "handbrake" => s.HandbrakeTorqueMaxNm,
            "steer_lock" => s.RoadWheelLockRad,
            "clutch_capacity" => s.Drivetrain.ClutchCapacityNm,
            "first_gear" => s.Drivetrain.GearRatios[0],
            "final_drive" => s.Drivetrain.FinalDriveRatio,
            "shift_time" => s.Drivetrain.ShiftTimeUpS,
            "engine_inertia" => s.Engine.InertiaKgM2,
            "downforce_front" => s.Aero.LiftAreaFrontM2,
            "downforce_rear" => s.Aero.LiftAreaRearM2,
            "drag" => s.Aero.DragAreaM2,
            "steering_ratio" => s.SteeringRatio,
            "front_brake" => s.BrakeTorqueMaxNm[0],
            "rear_brake" => s.BrakeTorqueMaxNm[2],
            _ => throw new Xunit.Sdk.XunitException($"Unknown direction metric '{name}'."),
        };
    }

    [Fact]
    public void TModCat2_EveryComponent_MovesItsMetricsInTheStatedDirection()
    {
        // With every capability on, so components whose models exist in the files are checked as soon as their flag turns on.
        int checkedN = 0, withoutDirection = 0;
        foreach (var c in G.Components)
        {
            using var doc = JsonDocument.Parse(File.ReadAllText(Path.Combine(G.GarageDirectory, c.SourceFile)));
            var pi = doc.RootElement.GetProperty("performance_implications");
            if (!pi.TryGetProperty("direction", out var dir))
            {
                if (c.Affects.Count > 0) { withoutDirection++; output.WriteLine($"{c.Id}: changes [{string.Join(", ", c.Affects)}] but states no direction"); }
                continue;
            }
            bool built = c.ModelRequirements.All(G.Capabilities.Contains);
            foreach (var (b, mode, slot, build) in Fits(G, c).Where(f => f.Mode == GarageMode.Open))
            {
                var spec = dir.TryGetProperty(b, out var d) ? d : dir.TryGetProperty("*", out var any) ? any : default;
                if (spec.ValueKind != JsonValueKind.Object) continue;
                if (!built || G.Check(build).Count > 0) { output.WriteLine($"{c.Id} on {b}: not offered yet ({string.Join(", ", c.ModelRequirements)}), direction not checked"); continue; }
                var s0 = G.Apply(G.DefaultSelection(b, mode)).Spec;
                var s1 = G.Apply(build).Spec;
                foreach (var m in spec.EnumerateObject())
                {
                    double v0 = Metric(s0, m.Name), v1 = Metric(s1, m.Name);
                    string want = m.Value.GetString()!;
                    bool ok = want switch { "+" => v1 > v0, "-" => v1 < v0, "0" => v1 == v0, _ => false };
                    output.WriteLine($"{c.Id} on {b}: {m.Name} {v0:G6} -> {v1:G6} (expected {want}): {(ok ? "ok" : "WRONG")}");
                    Assert.True(ok, $"{c.Id} on {b}: {m.Name}");
                    checkedN++;
                }
            }
        }
        output.WriteLine($"{checkedN} direction checks passed; {withoutDirection} changing components without a stated direction");
        Assert.Equal(0, withoutDirection);
        Assert.True(checkedN >= 12);
    }
}
