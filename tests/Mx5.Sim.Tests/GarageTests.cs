using System;
using System.Collections;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Security.Cryptography;
using System.Text.RegularExpressions;
using Mx5.Sim;
using Mx5.Sim.Garage;
using Mx5.Sim.Model;
using Mx5.Sim.Parameters;
using Xunit;
using Xunit.Abstractions;

namespace Mx5.Sim.Tests;

/// <summary>Garage overlay backend (ADR-033, docs/GARAGE.md): T-GAR-1 … T-GAR-12.</summary>
public class GarageTests(ITestOutputHelper output)
{
    private const string Cup = "cup_2026", Road = "road_nd2_club";
    private static GarageService? _garage;
    private static GarageService G => _garage ??= GarageService.LoadDefault();

    // ---------------------------------------------------------------- helpers

    /// <summary>Every leaf value of a CarSpec as path → value (doubles, strings, Vec3/Mat3 as records).</summary>
    private static SortedDictionary<string, object?> Leaves(object root)
    {
        var d = new SortedDictionary<string, object?>(StringComparer.Ordinal);
        void Walk(object? v, string path)
        {
            switch (v)
            {
                case null or double or int or bool or string or Vec3 or Mat3 or Enum: d[path] = v; return;
                case IEnumerable list:
                    int i = 0;
                    foreach (var x in list) Walk(x, $"{path}[{i++}]");
                    d[path + ".Count"] = i;
                    return;
            }
            foreach (var p in v.GetType().GetProperties(BindingFlags.Public | BindingFlags.Instance))
            {
                if (p.GetIndexParameters().Length > 0 || p.Name == "EqualityContract") continue;
                Walk(p.GetValue(v), path.Length == 0 ? p.Name : $"{path}.{p.Name}");
            }
        }
        Walk(root, "");
        return d;
    }

    private static List<string> Diff(CarSpec a, CarSpec b)
    {
        var la = Leaves(a); var lb = Leaves(b);
        return la.Keys.Union(lb.Keys).Where(k => !la.TryGetValue(k, out var x) || !lb.TryGetValue(k, out var y) || !Equals(x, y)).ToList();
    }

    private const string RideHeightFields = @"^CgHeightM$|^Corners\[\d\]\.(PositionB|BumpStopStartM|DroopFromRestM)$|^Movement\.(Front|Rear)\.RestHeightM$";
    private const string DamperFields = @"^Corners\[\d\]\.(Damping|DamperKnee)";

    /// <summary>CarSpec fields each DB key is allowed to move (through CarSpec.FromDatabase), with damper c held.</summary>
    private static readonly Dictionary<string, string> Allowed = new()
    {
        ["tyre.mu_x_peak_nominal"] = @"^Tyre\.MuX0$",
        ["tyre.mu_y_peak_nominal"] = @"^Tyre\.MuY0$",
        ["tyre.slip_angle_at_peak"] = @"^Tyre\.SlipAngleAtPeakRad$",
        ["tyre.slip_ratio_at_peak"] = @"^Tyre\.SlipRatioAtPeak$",
        ["tyre.wheel_spin_inertia"] = @"^Tyre\.WheelSpinInertiaKgM2$",
        ["tyre.cornering_stiffness_y_normalised"] = @"^Tyre\.CorneringStiffnessYNorm$",
        ["tyre.slip_stiffness_x_normalised"] = @"^Tyre\.SlipStiffnessXNorm$",
        ["tyre.sliding_ratio_x"] = @"^Tyre\.SlidingRatioX$",
        ["tyre.sliding_ratio_y"] = @"^Tyre\.SlidingRatioY$",
        ["tyre.rolling_resistance_coeff"] = @"^Tyre\.RollingResistanceCoeff$",
        ["tyre.loose_grip_scale"] = @"^Tyre\.LooseGripScale$",
        ["tyre.loose_peak_slip_scale"] = @"^Tyre\.LoosePeakSlipScale$",
        ["tyre.radius_unloaded"] = @"^Tyre\.UnloadedRadiusM$|" + RideHeightFields, // a taller tyre lifts the body (§7.6)
        ["tyre.width"] = @"^Tyre\.WidthM$", ["tyre.load_nominal"] = @"^Tyre\.NominalLoadN$",
        ["tyre.radius_effective_rolling"] = @"^Tyre\.RollingRadiusM$",
        ["suspension.damping_ratio_bump_front"] = DamperFields, ["suspension.damping_ratio_rebound_front"] = DamperFields,
        ["suspension.damping_ratio_bump_rear"] = DamperFields, ["suspension.damping_ratio_rebound_rear"] = DamperFields,
        // Tyre pressure (§7.17): only the setting itself; the tyre numbers stay.
        ["model:tyre_pressure_delta_front"] = @"^TyrePressureDeltaFrontPa$", ["model:tyre_pressure_delta_rear"] = @"^TyrePressureDeltaRearPa$",
        ["suspension.droop_from_rest_front"] = @"^Corners\[[01]\]\.DroopFromRestM$", ["suspension.droop_from_rest_rear"] = @"^Corners\[[23]\]\.DroopFromRestM$",
        ["suspension.arb_front_stiffness"] = @"^ArbFrontNPerM$",
        ["suspension.arb_rear_stiffness"] = @"^ArbRearNPerM$",
        ["dimensions_mass.sim_total_mass"] = @"^MassKg$|^Corners\[\d\]\.(StaticLoadN|DesignCompressionM|BumpStopStartM)$",
        ["suspension.spring_rate_front"] = @"^Corners\[[01]\]\.(WheelRateNPerM|DesignCompressionM|BumpStopStartM|BumpStopRateNPerM)$",
        ["suspension.spring_rate_rear"] = @"^Corners\[[23]\]\.(WheelRateNPerM|DesignCompressionM|BumpStopStartM|BumpStopRateNPerM)$",
        ["engine.wot_torque_curve_4000_7500"] = @"^Engine\.WotTorqueNm\[\d+\]$",
        ["engine.wot_torque_curve_below_4000"] = @"^Engine\.WotTorqueNm\[\d+\]$",
        ["dimensions_mass.front_weight_fraction_cup"] = @"^(CgToFrontAxleM|CgToRearAxleM)$|^Corners\[\d\]\.(PositionB|StaticLoadN|DesignCompressionM|BumpStopStartM)$",
        ["dimensions_mass.cg_height"] = @"^CgHeightM$|^Corners\[\d\]\.PositionB$",
        // Ride height (§7.6, §7.20): CG height, the corner points that follow it, both stops, and where on its way each wheel rests.
        ["model:ride_height_delta_front"] = RideHeightFields, ["model:ride_height_delta_rear"] = RideHeightFields,
        // Powertrain parts (§7.10-7.12).
        ["model:engine_curve"] = @"^Engine\.Wot(SpeedRadS|TorqueNm)",
        ["transmission.gear_ratios_1st_to_6th"] = @"^Drivetrain\.(GearRatios|GearCount$|ReverseGearRatio$)",
        ["transmission.reverse_gear_ratio"] = @"^Drivetrain\.ReverseGearRatio$",
        ["transmission.ring_and_pinion"] = @"^Drivetrain\.FinalDriveRatio$",
        ["transmission.shift_time_up"] = @"^Drivetrain\.ShiftTimeUpS$",
        ["transmission.shift_time_down"] = @"^Drivetrain\.ShiftTimeDownS$",
        ["engine.rev_limit"] = @"^Engine\.RevLimitRadS$",
        ["transmission.clutch_torque_capacity"] = @"^Drivetrain\.ClutchCapacityNm$",
        // Damper curves (§7.8): the damper coefficients only.
        ["model:damper_curve"] = DamperFields,
        // Mass items (PHYSICS_MODEL §7.1): the composer writes mass, CG and inertia; corner loads follow; unsprung mass per corner.
        // Steering geometry (PHYSICS_MODEL §7.5): the lock also sets the rim torque scale through the ratio.
        ["steering.mean_road_wheel_lock"] = @"^RoadWheelLockRad$",
        ["steering.max_wheel_angle_inner"] = @"^InnerWheelLockRad$",
        ["steering.ackermann_fraction"] = @"^AckermannFraction$",
        // Toe as an angle and the air settings (ADR-280).
        ["model:toe_front"] = @"^ToeRad\[[01]\]$", ["model:toe_rear"] = @"^ToeRad\[[23]\]$",
        ["aero.lift_area_ClA_front"] = @"^Aero\.LiftAreaFrontM2$", ["aero.lift_area_ClA_rear"] = @"^Aero\.LiftAreaRearM2$",
        ["aero.drag_area_CdA"] = @"^Aero\.DragAreaM2$",
        ["steering.steering_wheel_lock_each_side"] = @"^SteeringWheelLockRad$",
        ["steering.steering_ratio"] = @"^SteeringRatio$",
        // Diff types and handbrake (PHYSICS_MODEL §7.9, §7.13).
        ["transmission.lsd_locking_coefficient_accel"] = @"^Drivetrain\.LsdLockingAccel$",
        ["transmission.lsd_locking_coefficient_decel"] = @"^Drivetrain\.LsdLockingDecel$",
        ["transmission.lsd_preload"] = @"^Drivetrain\.LsdPreloadNm$",
        ["engine.rotating_inertia"] = @"^Engine\.InertiaKgM2$",
        ["brakes.brake_torque_max_front_per_wheel"] = @"^BrakeTorqueMaxNm\[[01]\]$",
        ["brakes.brake_torque_hardware_rear_per_wheel"] = @"^BrakeTorqueMaxNm\[[23]\]$",
        ["brakes.handbrake_torque_max_per_wheel"] = @"^HandbrakeTorqueMaxNm$",
        ["model:diff_type"] = @"^Drivetrain\.DiffType$",
        // Model inputs (PHYSICS_MODEL §7.4): toe per axle.
        ["suspension.toe_front"] = @"^ToeRad\[[01]\]$",
        ["suspension.toe_rear"] = @"^ToeRad\[[23]\]$",
        ["suspension.damper_curve_on"] = DamperFields,
        ["model:toe_front_mm"] = @"^ToeRad\[[01]\]$",
        ["model:toe_rear_mm"] = @"^ToeRad\[[23]\]$",
        ["mass_composition"] = @"^(MassKg|CgToFrontAxleM|CgToRearAxleM|CgHeightM|CgLateralOffsetM)$|^Inertia|^UnsprungMassKg\[\d\]$|^Corners\[\d\]\.(PositionB|StaticLoadN|DesignCompressionM|BumpStopStartM)$",
    };

    public static IEnumerable<object[]> AllNonDefaultOptions()
    {
        var g = G;
        foreach (var b in g.Bases)
            foreach (var c in g.CategoriesFor(b.Id, GarageMode.Open))
                foreach (var o in c.Options.Where(o => !o.IsDefaultOn(b.Id)))
                    yield return [b.Id, c.Id, o.Id];
    }

    /// <summary>The base in Open mode, with whatever tyres, wheels or cage the option cannot be fitted without.</summary>
    private static GarageSelection StartFor(string baseId, string category, string option)
    {
        var part = G.Categories.Single(c => c.Id == category).Options.Single(o => o.Id == option).Component;
        IEnumerable<string> needs = part?.Requires.Where(n => n.StartsWith("tyres.", StringComparison.Ordinal) || n.StartsWith("wheels.", StringComparison.Ordinal)) ?? [];
        if (part is { RequiresAny.Count: > 0 } && G.Components.Any(c => c.Id == part.RequiresAny[0])) needs = needs.Append(part.RequiresAny[0]);
        return needs.Aggregate(G.DefaultSelection(baseId, GarageMode.Open), (s, n) =>
        {
            var slot = G.Categories.First(c => c.Options.Any(o => o.Component?.Id == n));
            return s.With(slot.Id, slot.Options.Single(o => o.Component?.Id == n).Id);
        });
    }

    // ---------------------------------------------------------------- tests

    [Fact]
    public void TGar1_BaseSelection_IsIdenticalToTodaysCarSpec()
    {
        var today = CarSpec.LoadDefault();
        foreach (var mode in new[] { GarageMode.Cup, GarageMode.Open })
        {
            var r = G.Apply(G.DefaultSelection(Cup, mode));
            var diff = Diff(today, r.Spec);
            output.WriteLine($"{mode}: {Leaves(today).Count} CarSpec leaves compared, {diff.Count} differ; setup id {r.SetupId}; badge '{r.Badge}'; flag '{r.HudFlag}'; changes {r.Changes.Count}");
            output.WriteLine($"  Source: '{r.Spec.Source}'");
            Assert.Empty(diff);
            Assert.False(r.IsModified);
            Assert.Equal("", r.HudFlag);
        }
        Assert.Equal("CUP-SPEC", G.Apply(G.DefaultSelection(Cup, GarageMode.Cup)).Badge);
    }

    [Fact]
    public void TGar2_RoadBase_Loads()
    {
        var r = G.Apply(G.DefaultSelection(Road, GarageMode.Open));
        var s = r.Spec;
        output.WriteLine($"road base: mass {s.MassKg:F1} kg ({s.MassKg / Units.LbToKg:F0} lb), L {s.WheelbaseM:F4} m, a {s.CgToFrontAxleM:F4} b {s.CgToRearAxleM:F4}, h {s.CgHeightM:F4} m");
        output.WriteLine($"  tracks {s.TrackFrontM:F4}/{s.TrackRearM:F4} m; gears [{string.Join(", ", s.Drivetrain.GearRatios)}] FD {s.Drivetrain.FinalDriveRatio}; shift {s.Drivetrain.ShiftTimeUpS} s");
        output.WriteLine($"  wheel rates F {s.Corners[0].WheelRateNPerM:F0} R {s.Corners[2].WheelRateNPerM:F0} N/m; ARB F {s.ArbFrontNPerM:F0} R {s.ArbRearNPerM:F0} N/m; tyre R0 {s.Tyre.UnloadedRadiusM} Re {s.Tyre.RollingRadiusM} mu {s.Tyre.MuX0}/{s.Tyre.MuY0}; badge {r.Badge}; id {r.SetupId}");
        Assert.Equal(2509 * Units.LbToKg, s.MassKg, 9);
        Assert.Equal(90.9 * Units.InToM, s.WheelbaseM, 9);
        Assert.Equal(2.866, s.Drivetrain.FinalDriveRatio);
        Assert.Equal([5.087, 2.991, 2.035, 1.594, 1.286, 1.000], s.Drivetrain.GearRatios);
        Assert.Equal(0.308, s.Tyre.UnloadedRadiusM);
        Assert.Equal(18.5 * Units.InToM, s.CgHeightM, 12);
        Assert.Equal(0.67 * 0.67 * 27300, s.Corners[0].WheelRateNPerM, 6);
        Assert.Equal("OPEN", r.Badge);
        Assert.False(r.IsModified);
        Assert.Throws<GarageRuleException>(() => G.Apply(G.DefaultSelection(Road, GarageMode.Cup)));
    }

    [Theory]
    [MemberData(nameof(AllNonDefaultOptions))]
    public void TGar3_EachOption_ChangesOnlyItsIntendedFields(string baseId, string category, string option)
    {
        var start = StartFor(baseId, category, option);
        var before = G.Apply(start);
        var baseSpec = before.Spec;
        var r = G.Apply(start.With(category, option));
        // The rear tyre as driven: TyreRear null means "same as Tyre" (PM §7.2).
        static CarSpec Eff(CarSpec s) => s with { TyreRear = s.TyreRear ?? s.Tyre };
        var diff = Diff(Eff(baseSpec), Eff(r.Spec)).Where(k => k != "Source").ToList();
        var startOwners = before.Changes.Select(c => c.OptionId).ToHashSet();
        var keys = r.Changes.Where(c => !startOwners.Contains(c.OptionId)).Select(c => c.Key).Distinct().ToList();
        var patterns = keys.Select(k => k.StartsWith("model:damper_ratio_", StringComparison.Ordinal) ? DamperFields : Allowed.TryGetValue(k, out var p) ? p : throw new Xunit.Sdk.XunitException($"No field map for '{k}'"))
            // PM §7.2: a rear-axle slot changes TyreRear only; any other tyre key changes both axles' tyres.
            .Select(p => category == "tyre_rear" ? p.Replace(@"^Tyre\.", @"^TyreRear\.") : p.Replace(@"^Tyre\.", @"^Tyre(Rear)?\.")).ToList();
        var unexpected = diff.Where(f => !patterns.Any(p => Regex.IsMatch(f, p))).ToList();
        output.WriteLine($"{baseId} {category}={option}: keys [{string.Join(", ", keys)}]");
        foreach (var f in diff)
        {
            Leaves(baseSpec).TryGetValue(f, out var a); Leaves(r.Spec).TryGetValue(f, out var b);
            output.WriteLine($"  {f}: {a} -> {b}");
        }
        output.WriteLine($"  unexpected: {unexpected.Count}; flag '{r.HudFlag}'; id {r.SetupId}");
        Assert.Empty(unexpected);
        // A rear tyre equal to the base's own tyre is a legal no-change choice.
        bool sameAsFront = category == "tyre_rear" && G.ActiveOption(G.DefaultSelection(baseId, GarageMode.Open), "tyre")?.Id == option;
        bool looksOnly = keys.Count == 0 && G.Categories.Single(c => c.Id == category).Options.Single(o => o.Id == option).Caveat?.StartsWith("Looks only", StringComparison.Ordinal) == true;
        if (!sameAsFront && !looksOnly) Assert.NotEmpty(diff);
        if (!category.StartsWith("damper_", StringComparison.Ordinal) && !keys.Any(k => k.StartsWith("suspension.damping_ratio_", StringComparison.Ordinal))) Assert.DoesNotContain(diff, f => f.Contains("Damping"));
    }

    [Fact]
    public void TGar4_IllegalCupCombinations_AreRejected()
    {
        var cup = G.DefaultSelection(Cup, GarageMode.Cup);
        var cases = new (string Label, GarageSelection Sel)[]
        {
            ("R-compound tyre in Cup mode", cup.With("tyre", "r_compound")),
            ("200TW tyre in Cup mode", cup.With("tyre", "tw200")),
            ("road base in Cup mode", G.DefaultSelection(Road, GarageMode.Cup)),
            ("road springs on the Cup base", cup.With("springs", "fm_300_175")),
            ("-20 L fuel, no ballast (below 2475 lb)", cup.With("fuel", "minus20l")),
            ("-30 L fuel, 2 plates (below 2475 lb)", cup.With("fuel", "minus30l").With("ballast", "2")),
            ("unknown option", cup.With("front_arb", "extra_stiff")),
            ("unknown category", cup.With("wings", "big")),
        };
        foreach (var (label, sel) in cases)
        {
            var reasons = G.Check(sel);
            output.WriteLine($"REFUSED {label}: {string.Join(" | ", reasons)}");
            Assert.NotEmpty(reasons);
            Assert.Throws<GarageRuleException>(() => G.Apply(sel));
        }
        var legal = new (string Label, GarageSelection Sel)[]
        {
            ("-20 L fuel + 4 plates", cup.With("fuel", "minus20l").With("ballast", "4")),
            ("front Soft, rear disconnected, +10 L, 3 plates", cup.With("front_arb", "soft").With("rear_arb", "disconnected").With("fuel", "plus10l").With("ballast", "3")),
            ("front disconnected", cup.With("front_arb", "disconnected")),
        };
        foreach (var (label, sel) in legal)
        {
            var r = G.Apply(sel);
            output.WriteLine($"LEGAL {label}: mass {r.Spec.MassKg / Units.LbToKg:F1} lb, ARB F {r.Spec.ArbFrontNPerM:F0} R {r.Spec.ArbRearNPerM:F0} N/m; {r.Badge}; '{r.HudFlag}'; {r.SetupId}");
            Assert.True(r.Spec.MassKg >= 2475 * Units.LbToKg - 1e-9);
            Assert.Equal("CUP SETUP", r.Badge);
        }
        // The same short-fuel car is allowed in open mode (the minimum weight is a Cup rule).
        var open = G.Apply(G.DefaultSelection(Cup, GarageMode.Open).With("fuel", "minus20l"));
        output.WriteLine($"OPEN -20 L: mass {open.Spec.MassKg / Units.LbToKg:F1} lb, {open.Badge}");
        Assert.True(open.Spec.MassKg < 2475 * Units.LbToKg);
    }

    [Fact]
    public void TGar5_SetupId_IsStableAndDistinct()
    {
        var other = GarageService.LoadDefault(); // a second, independent load
        var ids = new Dictionary<string, string>();
        foreach (var b in G.Bases)
        {
            var d = G.DefaultSelection(b.Id, b.Modes[0]);
            ids[$"{b.Id} base"] = G.Apply(d).SetupId;
            foreach (var c in G.CategoriesFor(b.Id, GarageMode.Open))
                foreach (var o in c.Options.Where(o => !o.IsDefaultOn(b.Id)))
                {
                    var sel = StartFor(b.Id, c.Id, o.Id).With(c.Id, o.Id);
                    string id = G.Apply(sel).SetupId;
                    Assert.Equal(id, G.Apply(sel).SetupId);
                    Assert.Equal(id, other.Apply(sel).SetupId);
                    ids[$"{b.Id} {c.Id}={o.Id}"] = id;
                }
        }
        foreach (var (k, v) in ids) output.WriteLine($"{v}  {k}");
        int distinct = ids.Values.Distinct().Count();
        output.WriteLine($"{ids.Count} selections, {distinct} distinct ids");
        Assert.Equal(ids.Count, distinct);

        // Listing a default explicitly is the same car, so the same id; option order does not matter.
        var a = G.DefaultSelection(Cup, GarageMode.Cup).With("front_arb", "medium").With("ballast", "2").With("fuel", "plus10l");
        var b2 = G.DefaultSelection(Cup, GarageMode.Cup).With("fuel", "plus10l").With("ballast", "2");
        Assert.Equal(G.Apply(a).SetupId, G.Apply(b2).SetupId);
        Assert.Equal(G.Apply(G.DefaultSelection(Cup, GarageMode.Cup)).SetupId, G.Apply(G.DefaultSelection(Cup, GarageMode.Cup).With("front_arb", "medium")).SetupId);
    }

    [Theory]
    // garage_tyres_and_mods.md §1.3: chained ratios to the Cup slick, and winter/summer on dry asphalt.
    [InlineData(Cup, "r_compound", Cup, 0.96, 0.96)]
    [InlineData(Cup, "tw200", Cup, 0.92, 0.93)]
    [InlineData(Road, "r_compound", Cup, 0.96, 0.96)]
    [InlineData(Road, "tw200", Cup, 0.92, 0.93)]
    [InlineData(Road, "winter_dry", Road, 0.94, 0.77)]
    public void TGar6_TyreMuRatios_MatchTheResearchNote(string baseId, string tyre, string refBase, double fy, double fx)
    {
        var reference = G.Apply(G.DefaultSelection(refBase, GarageMode.Open)).Spec.Tyre;
        var t = G.Apply(G.DefaultSelection(baseId, GarageMode.Open).With("tyre", tyre)).Spec.Tyre;
        double ry = t.MuY0 / reference.MuY0, rx = t.MuX0 / reference.MuX0;
        double sy = t.SlipAngleAtPeakRad / reference.SlipAngleAtPeakRad, sx = t.SlipRatioAtPeak / reference.SlipRatioAtPeak;
        output.WriteLine($"{tyre} on {baseId} vs {refBase} base tyre: mu_y {t.MuY0:R} ratio {ry:R} (note {fy}); mu_x {t.MuX0:R} ratio {rx:R} (note {fx}); peak-slip ratios {sy:R} / {sx:R}");
        Assert.Equal(fy, ry, 12);
        Assert.Equal(fx, rx, 12);
        Assert.Equal(fy, sy, 12);
        Assert.Equal(fx, sx, 12);
    }

    [Fact]
    public void TGar7_SpringPart_KeepsDamperCoefficient()
    {
        var b = G.Apply(G.DefaultSelection(Road, GarageMode.Open)).Spec;
        var r = G.Apply(G.DefaultSelection(Road, GarageMode.Open).With("springs", "fm_300_175"));
        for (int i = 0; i < 4; i++)
        {
            var c0 = b.Corners[i]; var c1 = r.Spec.Corners[i];
            double z0 = c0.DampingBumpNsPerM / (2 * Math.Sqrt(c0.WheelRateNPerM * c0.StaticLoadN / Units.StandardGravity));
            double z1 = c1.DampingBumpNsPerM / (2 * Math.Sqrt(c1.WheelRateNPerM * c1.StaticLoadN / Units.StandardGravity));
            output.WriteLine($"corner {i}: k_w {c0.WheelRateNPerM:F0} -> {c1.WheelRateNPerM:F0} N/m; c_bump {c0.DampingBumpNsPerM:F1} -> {c1.DampingBumpNsPerM:F1} N s/m; effective zeta {z0:F3} -> {z1:F3}");
            Assert.Equal(c0.DampingBumpNsPerM, c1.DampingBumpNsPerM);
            Assert.Equal(c0.DampingReboundNsPerM, c1.DampingReboundNsPerM);
        }
        Assert.True(r.DamperCoefficientsHeld);
    }

    [Fact]
    public void TGar8_EstimateFlags_AndBadges()
    {
        foreach (var p in G.Presets)
        {
            var r = G.Apply(p.Selection);
            output.WriteLine($"preset {p.Id}: {r.Badge} '{r.HudFlag}' id {r.SetupId}; mass {r.Spec.MassKg / Units.LbToKg:F1} lb");
            foreach (var e in r.Estimates) output.WriteLine($"   estimate: {e.CategoryId}={e.OptionId} [{e.WeakestStatus}] {e.Caveat}");
            foreach (var line in r.ManifestLines()) output.WriteLine($"   {line}");
        }
        Assert.Equal("", G.Apply(G.Preset("cup_spec").Selection).HudFlag);
        Assert.Equal("", G.Apply(G.Preset("road_stock").Selection).HudFlag);
        var track = G.Apply(G.Preset("road_track_day").Selection);
        // 200TW and tube bars are ESTIMATED; the FM spring rates are PUBLISHED-INCOMPLETE (vendor catalogue).
        Assert.Equal(["sway_bars", "tyre"], track.Estimates.Select(e => e.CategoryId).OrderBy(s => s).ToArray());
        Assert.Equal("MODIFIED · 2 estimates", track.HudFlag);
        var ballastOnly = G.Apply(G.DefaultSelection(Cup, GarageMode.Cup).With("ballast", "1"));
        Assert.Equal("MODIFIED · 0 estimates", ballastOnly.HudFlag);
        Assert.Equal("CUP SETUP", ballastOnly.Badge);
        // Result status: the ESTIMATED chain ratio on the ESTIMATED fitted road root (ADR-037 P-3/P-4/P-7) is ESTIMATED.
        // (Was ASSUMED while the root was the dev placeholder; changed 2026-12-24, TEST_RESULTS, ADR-037.)
        Assert.All(track.Changes.Where(c => c.Key.StartsWith("tyre.mu_")), c => Assert.Equal("ESTIMATED", c.ResultStatus));
    }

    [Fact]
    public void TGar9_EcuTune_ScalesEveryTorqueKnot()
    {
        var b = G.Apply(G.DefaultSelection(Road, GarageMode.Open)).Spec.Engine;
        var t = G.Apply(G.DefaultSelection(Road, GarageMode.Open).With("ecu", "tune_n1_class")).Spec.Engine;
        var ratios = b.WotTorqueNm.Zip(t.WotTorqueNm, (x, y) => y / x).ToArray();
        output.WriteLine($"{ratios.Length} knots; torque ratio min {ratios.Min():R} max {ratios.Max():R}; speeds unchanged: {b.WotSpeedRadS.SequenceEqual(t.WotSpeedRadS)}");
        Assert.All(ratios, x => Assert.Equal(1.054, x, 12));
        Assert.Equal(b.WotSpeedRadS, t.WotSpeedRadS);
    }

    [Fact]
    public void TGar10_SavedSetups_RoundTrip()
    {
        string dir = Path.Combine(Path.GetTempPath(), "mx5-garage-test-" + Guid.NewGuid().ToString("N"));
        string path = Path.Combine(dir, "setups.json");
        try
        {
            var a = G.Preset("cup_low_fuel_ballasted").Selection;
            var b = G.Preset("road_track_day").Selection;
            var sa = GarageSetupStore.Save(path, "Sebring low fuel", a, G);
            GarageSetupStore.Save(path, "Track day", b, G);
            Assert.Throws<GarageRuleException>(() => GarageSetupStore.Save(path, "Bad", G.DefaultSelection(Cup, GarageMode.Cup).With("fuel", "minus30l"), G));
            var all = GarageSetupStore.LoadAll(path);
            output.WriteLine(File.ReadAllText(path));
            Assert.Equal(2, all.Count);
            var back = all.Single(s => s.Name == "Sebring low fuel");
            Assert.Equal(sa.SetupIdWhenSaved, back.SetupIdWhenSaved);
            Assert.Equal(G.Apply(a).SetupId, G.Apply(back.Selection).SetupId);
            Assert.True(GarageSetupStore.Delete(path, "Track day"));
            Assert.False(GarageSetupStore.Delete(path, "Track day"));
            Assert.Single(GarageSetupStore.LoadAll(path));
        }
        finally
        {
            if (Directory.Exists(dir)) Directory.Delete(dir, true);
        }
    }

    [Fact]
    public void TGar11_BaseFiles_AreNeverWritten()
    {
        string cupDb = ParameterDatabase.FindRepoFile(Path.Combine("config", "vehicle", "mx5_cup_2026.json"));
        string roadDb = ParameterDatabase.FindRepoFile(Path.Combine("config", "vehicle", "validation", "nd2_road_club_6mt.json"));
        string Hash(string f) => Convert.ToHexString(SHA256.HashData(File.ReadAllBytes(f)));
        var before = (Hash(cupDb), Hash(roadDb), File.GetLastWriteTimeUtc(cupDb), File.GetLastWriteTimeUtc(roadDb));
        foreach (var row in AllNonDefaultOptions())
            G.Apply(StartFor((string)row[0], (string)row[1], (string)row[2]).With((string)row[1], (string)row[2]));
        var after = (Hash(cupDb), Hash(roadDb), File.GetLastWriteTimeUtc(cupDb), File.GetLastWriteTimeUtc(roadDb));
        output.WriteLine($"cup {before.Item1[..12]} -> {after.Item1[..12]}; road {before.Item2[..12]} -> {after.Item2[..12]}");
        Assert.Equal(before, after);
    }

    [Theory]
    [InlineData("road_stock")]
    [InlineData("road_track_day")]
    [InlineData("cup_low_fuel_ballasted")]
    public void TGar12_GarageCars_Drive(string preset)
    {
        // Smoke run, not validation: launch with auto-clutch and shifts at 7000 rpm for 10 s, then brake for 5 s.
        var spec = G.Apply(G.Preset(preset).Selection).Spec;
        var v = TestCar.Make(spec);
        v.AutoClutch = true;
        v.Reset(0, 0, 0, 0, 1);
        double t60 = -1, vmax = 0;
        var u = new DriverInputs { Throttle = 1 };
        for (int k = 0; k < 240 * 10; k++)
        {
            var s = v.State;
            u.GearUp = s.EngineSpeed > 7000 * Units.RpmToRadS && s.ShiftTimer == 0 && s.Gear < 6;
            v.Tick(u);
            vmax = Math.Max(vmax, v.State.VelocityE.X);
            if (t60 < 0 && v.State.VelocityE.X >= 26.8224) t60 = v.SimTimeS;
        }
        double gear = v.State.Gear;
        u = new DriverInputs { Brake = 1 };
        for (int k = 0; k < 240 * 5; k++) v.Tick(u);
        output.WriteLine($"{preset}: 0-60 mph {t60:F2} s (no rollout, no launch sweep: smoke only), v at 10 s {vmax:F1} m/s in gear {gear}; after 5 s braking v {v.State.VelocityE.X:F2} m/s, z {v.State.PositionE.Z:F4} m, pivot guards {v.State.PivotGuardCount}");
        Assert.True(double.IsFinite(v.State.PositionE.X) && double.IsFinite(v.State.VelocityE.X));
        Assert.True(t60 > 0, "did not reach 60 mph in 10 s");
        Assert.True(Math.Abs(v.State.VelocityE.X) < 0.5, "did not stop");
    }
}
