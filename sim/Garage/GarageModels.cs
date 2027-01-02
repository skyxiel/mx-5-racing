using System;
using System.Collections.Generic;
using System.Linq;
using Mx5.Sim.Parameters;

namespace Mx5.Sim.Garage;

/// <summary>Cup mode: only Cup-legal items, minimum weight enforced. Open mode: any item offered for the base (ADR-033).</summary>
public enum GarageMode { Cup, Open }

/// <summary>Status tags (ADR-018) in order from strongest to weakest; the garage reports the weakest.</summary>
public static class StatusTag
{
    private static readonly string[] Order = ["VERIFIED", "PUBLISHED-INCOMPLETE", "ESTIMATED", "ASSUMED", "UNKNOWN"];

    /// <summary>Non-data tag of a user setup value (ADR-034 item 2.2): it never weakens a result, like SIM-SETTING.</summary>
    public const string Setup = "SETUP";

    /// <summary>0 = VERIFIED … 4 = UNKNOWN. TEST-VALUE ranks with ASSUMED; SETUP ranks with VERIFIED (non-data tag). Unknown strings are rejected.</summary>
    public static int Rank(string status) => status switch
    {
        ParameterDatabase.TestValueStatus => 3,
        Setup => 0,
        _ => Array.IndexOf(Order, status) is var i and >= 0 ? i : throw new FormatException($"Unknown status tag '{status}' (ADR-018)."),
    };

    public static string Weakest(string a, string b) => Rank(a) >= Rank(b) ? a : b;

    /// <summary>True for ESTIMATED, ASSUMED, UNKNOWN and TEST-VALUE: the values the HUD counts as estimates.</summary>
    public static bool IsEstimate(string status) => Rank(status) >= 2;
}

/// <summary>One change an option makes to a base value (garage_tyres_and_mods.md §3.2).</summary>
/// <param name="Op">"scale" (× Value), "add" (+ Value in <see cref="Unit"/>), or "set" (= Value in <see cref="Unit"/>).</param>
/// <param name="Column">For a table parameter: the column that is scaled (e.g. 1 = torque of a [rpm, N*m] table).</param>
/// <param name="Range">Uncertainty band of <see cref="Value"/>, same unit (shown in the UI, used for sensitivity runs).</param>
public sealed record OverlayEntry(
    string Key, string Op, double Value, int? Column, double[] Range, string Unit,
    string Status, string? Ref, string? Confidence, string? Notes)
{
    /// <summary>A whole new list for 'set' (gear ratios); Value is then its first number, for display.</summary>
    public double[]? Values { get; init; }
}

/// <summary>One selectable item of a category (a tyre, an ARB hole, a spring set …).</summary>
public sealed record GarageOption(
    string Id, string CategoryId, string Title, string Kind, int Layer,
    IReadOnlyList<string> Bases, IReadOnlyList<GarageMode> Modes, IReadOnlyList<string> DefaultOn,
    string? ReferenceBase, IReadOnlyList<OverlayEntry> Entries, string? Caveat,
    IReadOnlyDictionary<string, string> Metadata, string SourceFile, string ContentHash)
{
    /// <summary>Weakest status of the option's entries; VERIFIED for an option with no entries.</summary>
    public string WeakestStatus => Entries.Aggregate("VERIFIED", (s, e) => StatusTag.Weakest(s, e.Status));
    public bool HasEstimates => Entries.Any(e => StatusTag.IsEstimate(e.Status));
    public bool IsDefaultOn(string baseId) => DefaultOn.Contains(baseId);
    public bool OfferedFor(string baseId, GarageMode mode) => Bases.Contains(baseId) && Modes.Contains(mode);

    /// <summary>The catalogue component behind this option (MB §E fields), or null for a setup-parameter option.</summary>
    public ComponentInfo? Component { get; init; }
    /// <summary>Mass items composed by the parallel-axis theorem (PHYSICS_MODEL §7.1); position null = mass only.</summary>
    public IReadOnlyList<MassItem> MassItems { get; init; } = [];
    /// <summary>Sim models this option needs (SimCapabilities ids, MODIFICATION_ARCHITECTURE §6.4).</summary>
    public IReadOnlyList<string> ModelRequirements { get; init; } = [];
    /// <summary>Model inputs that are not DB keys (diff type, toe), each tagged.</summary>
    public IReadOnlyList<ModelInput> ModelInputs { get; init; } = [];
    /// <summary>Full-load torque ratio or replacement curve (PHYSICS_MODEL §7.10), or null.</summary>
    public EngineCurve? EngineCurve { get; init; }
    /// <summary>"rear" when the option's tyre.* effects build only the rear-axle tyre (PHYSICS_MODEL §7.2).</summary>
    public string? Axle { get; init; }
}

/// <summary>
/// A component's full-load curve (PHYSICS_MODEL §7.10). Kind "ratio": torque multiplier over engine speed, held constant
/// outside its points. Kind "table": replaces the full-load torque table. [rad/s, – or N m]
/// </summary>
public sealed record EngineCurve(string Kind, double[] SpeedRadS, double[] Value);

/// <summary>A non-DB model input of a component or setup option (MODIFICATION_ARCHITECTURE §7.2): a switch (Text) or a number in Unit.</summary>
public sealed record ModelInput(string Name, string? Text, double Value, string Unit, string Status, string? Ref, double[] Range);

/// <summary>
/// One mass item of a component (MODIFICATION_ARCHITECTURE §4.3–4.4), SI. Position in the vehicle reference frame V
/// (x forward from the front axle, y left, z up from the ground at design ride height); null = UNKNOWN, mass only.
/// <see cref="MassValue"/>/<see cref="MassUnit"/> keep the value as published (setup-id hashing).
/// </summary>
public sealed record MassItem(
    string Name, double MassKg, double MassValue, string MassUnit, string MassClass, string? Corner, Vec3? PositionV,
    string Status, string PositionStatus, string? Ref, double[] Range, string? Notes);

/// <summary>The MB §E fields of a catalogue component (text and metadata; the physics reads only effects and mass items).</summary>
public sealed record ComponentInfo(
    string Id, string Name, string Description, string Category, IReadOnlyList<string> Slots,
    IReadOnlyList<string> Bases, IReadOnlyList<GarageMode> Classes,
    IReadOnlyList<string> Requires, IReadOnlyList<string> RequiresAny, IReadOnlyList<string> Excludes,
    IReadOnlyList<string> ModelRequirements, IReadOnlyList<string> SetupParameters,
    string Cost, string Installation, string PerformanceText, IReadOnlyList<string> Affects, string? Caveat, string SourceFile);

/// <summary>A continuous setup parameter (MODIFICATION_ARCHITECTURE §7.1). Values are in <see cref="UnitDisplay"/>.</summary>
public sealed record SetupParameter(
    string Id, string Label, int Layer, IReadOnlyList<string> ExposedBy, string? RequiresCapability, string UnitDisplay,
    double Min, double Max, double Step, double Default, double? CupMin, double? CupMax, string? CupRef,
    string MapsToKey, string RangeBasis, string? Notes, string SourceFile);

/// <summary>A garage category: a slot (one component at a time) or a discrete setup parameter. One option is active at a time.</summary>
public sealed record GarageCategory(string Id, string Title, string Kind, int Layer, IReadOnlyList<GarageOption> Options)
{
    /// <summary>MB §E category of a slot; "setup" for a setup parameter.</summary>
    public string MbCategory { get; init; } = "";
    public bool IsSetup { get; init; }
    /// <summary>Slot axle: "rear" for the rear-tyre slot, else null.</summary>
    public string? Axle { get; init; }
    /// <summary>Models the slot (or setup parameter) needs before any of its non-default options is offered.</summary>
    public IReadOnlyList<string> ModelRequirements { get; init; } = [];
    /// <summary>Setup parameter: component ids (globs) that expose it.</summary>
    public IReadOnlyList<string> ExposedBy { get; init; } = [];
    /// <summary>Listed even when only the default is offered (the tyre slot, as in ADR-033).</summary>
    public bool AlwaysListed { get; init; }

    /// <summary>The option that is active on <paramref name="baseId"/> when nothing else is selected (identity: no entries), or null.</summary>
    public GarageOption? DefaultFor(string baseId) => Options.FirstOrDefault(o => o.IsDefaultOn(baseId));
}

/// <summary>A base file the garage builds on (config/garage/bases.json). PartsOf: the base whose parts, settings and defaults this one shares (ADR-156).</summary>
public sealed record GarageBase(
    string Id, string Title, string DatabasePath, string? TestValuesPath, IReadOnlyList<GarageMode> Modes,
    string? MinimumMassKey, IReadOnlyList<GarageMode> MinimumMassModes, string? MinimumMassRule,
    string SchemaVersion, string DefinitionVersion, string? PartsOf = null);

/// <summary>A named preset (config/garage/presets).</summary>
public sealed record GaragePreset(string Id, string Title, GarageSelection Selection, string? Notes);

/// <summary>
/// What the player chose: a base, a mode and one option id per category. Categories left out use the base default.
/// Immutable; <see cref="With"/> returns a new selection.
/// </summary>
public sealed record GarageSelection
{
    public string BaseId { get; }
    public GarageMode Mode { get; }
    /// <summary>Category id → option id, sorted by category id.</summary>
    public IReadOnlyDictionary<string, string> Options { get; }

    public GarageSelection(string baseId, GarageMode mode, IReadOnlyDictionary<string, string>? options = null)
    {
        BaseId = baseId;
        Mode = mode;
        Options = new SortedDictionary<string, string>(
            (options ?? new Dictionary<string, string>()).ToDictionary(kv => kv.Key, kv => kv.Value), StringComparer.Ordinal);
    }

    public GarageSelection With(string categoryId, string optionId)
    {
        var d = Options.ToDictionary(kv => kv.Key, kv => kv.Value);
        d[categoryId] = optionId;
        return new GarageSelection(BaseId, Mode, d);
    }

    public GarageSelection Without(string categoryId) =>
        new(BaseId, Mode, Options.Where(kv => kv.Key != categoryId).ToDictionary(kv => kv.Key, kv => kv.Value));

    public override string ToString() =>
        $"{BaseId}/{Mode}" + (Options.Count == 0 ? "" : " {" + string.Join(", ", Options.Select(kv => $"{kv.Key}={kv.Value}")) + "}");
}

/// <summary>One base value an overlay changed (provenance for the telemetry header and the HUD detail list).</summary>
/// <param name="OverlayValue">The entry's own value: the factor for "scale", the amount for "add"/"set" (in <paramref name="OverlayUnit"/>); <see cref="Range"/> is its band.</param>
public sealed record AppliedChange(
    string Key, string Op, double OverlayValue, string OverlayUnit, string Unit, double? OldValue, double? NewValue, string OptionId, string CategoryId,
    string OverlayStatus, string ResultStatus, string? Ref, double[] Range, string SourceFile, string ContentHash);

/// <summary>An active non-default item that carries ESTIMATED/ASSUMED values (the "n estimates" of the HUD flag).</summary>
public sealed record EstimateItem(string CategoryId, string OptionId, string Title, string WeakestStatus, string? Caveat, IReadOnlyList<OverlayEntry> Entries);

/// <summary>Result of applying a legal selection.</summary>
public sealed record GarageResult(
    GarageSelection Selection,
    CarSpec Spec,
    string SetupId,
    bool IsModified,
    IReadOnlyDictionary<string, string> ActiveOptions,
    IReadOnlyList<AppliedChange> Changes,
    IReadOnlyList<EstimateItem> Estimates,
    bool DamperCoefficientsHeld)
{
    /// <summary>CUP-SPEC (Cup mode, base), CUP SETUP (Cup mode, legal changes), OPEN (open mode). garage note §3.4.</summary>
    /// <summary>Composed mass properties (PHYSICS_MODEL §7.1) when positioned mass items were installed; null otherwise.</summary>
    public Mx5.Sim.Parameters.MassProperties? Mass { get; init; }
    /// <summary>Things that are allowed in open class but that the driver will notice (e.g. a clutch that slips at full torque).</summary>
    public IReadOnlyList<string> Warnings { get; init; } = [];
    public string Badge => Selection.Mode == GarageMode.Open ? "OPEN" : IsModified ? "CUP SETUP" : "CUP-SPEC";

    /// <summary>"MODIFIED · n estimates" when any non-base item is active, else "" (ADR-033 item 3).</summary>
    public string HudFlag => IsModified ? $"MODIFIED · {Estimates.Count} estimate{(Estimates.Count == 1 ? "" : "s")}" : "";

    /// <summary>Lines for a telemetry CSV header (one per change, plus the setup id).</summary>
    public IEnumerable<string> ManifestLines()
    {
        yield return $"garage_setup_id={SetupId}";
        yield return $"garage_selection={Selection}";
        yield return $"garage_badge={Badge}; {HudFlag}";
        foreach (var c in Changes)
            yield return $"garage_change={c.Key} {c.Op} {c.OverlayValue:R} {c.OverlayUnit} (range {string.Join("..", c.Range)}) -> {(c.NewValue is double v ? v.ToString("R", System.Globalization.CultureInfo.InvariantCulture) + " " + c.Unit : "table")} [{c.ResultStatus}; overlay {c.OverlayStatus}; {c.Ref}] from {c.CategoryId}={c.OptionId} ({c.SourceFile} #{c.ContentHash[..8]})";
        foreach (string w in Warnings) yield return $"garage_warning={w}";
        if (DamperCoefficientsHeld && IsModified)
            yield return "garage_note=damper coefficients c held at the base car's values (ADR-033 item 3)";
    }
}

/// <summary>A selection that breaks a garage rule (Cup legality, minimum weight, unknown item). Lists every reason.</summary>
public sealed class GarageRuleException(IReadOnlyList<string> reasons)
    : Exception("Garage selection refused: " + string.Join(" | ", reasons))
{
    public IReadOnlyList<string> Reasons { get; } = reasons;
}

/// <summary>
/// A build (MODIFICATION_ARCHITECTURE §8): base, class, installed components (slot → component id, non-default slots
/// only) and setup values (parameter id → option id for a discrete parameter, invariant number in the display unit for
/// a continuous one). Immutable. The game's <see cref="GarageSelection"/> is the same thing keyed by option ids
/// (GarageService.ToBuild / ToSelection convert).
/// </summary>
public sealed record Build
{
    public string BaseId { get; }
    public GarageMode Class { get; }
    public IReadOnlyDictionary<string, string> Components { get; }
    public IReadOnlyDictionary<string, string> Setup { get; }

    public Build(string baseId, GarageMode @class, IReadOnlyDictionary<string, string>? components = null, IReadOnlyDictionary<string, string>? setup = null)
    {
        BaseId = baseId;
        Class = @class;
        Components = new SortedDictionary<string, string>((components ?? new Dictionary<string, string>()).ToDictionary(kv => kv.Key, kv => kv.Value), StringComparer.Ordinal);
        Setup = new SortedDictionary<string, string>((setup ?? new Dictionary<string, string>()).ToDictionary(kv => kv.Key, kv => kv.Value), StringComparer.Ordinal);
    }

    public Build WithComponent(string slot, string componentId) =>
        new(BaseId, Class, Components.Where(kv => kv.Key != slot).Append(new(slot, componentId)).ToDictionary(kv => kv.Key, kv => kv.Value), Setup);

    public Build WithoutComponent(string slot) =>
        new(BaseId, Class, Components.Where(kv => kv.Key != slot).ToDictionary(kv => kv.Key, kv => kv.Value), Setup);

    public Build WithSetup(string parameterId, string value) =>
        new(BaseId, Class, Components, Setup.Where(kv => kv.Key != parameterId).Append(new(parameterId, value)).ToDictionary(kv => kv.Key, kv => kv.Value));

    public override string ToString() =>
        $"{BaseId}/{Class}" + (Components.Count == 0 ? "" : " {" + string.Join(", ", Components.Select(kv => $"{kv.Key}={kv.Value}")) + "}")
        + (Setup.Count == 0 ? "" : " setup {" + string.Join(", ", Setup.Select(kv => $"{kv.Key}={kv.Value}")) + "}");
}

/// <summary>
/// The sim models this build of <c>sim/</c> implements (MODIFICATION_ARCHITECTURE §6.4; ids = PHYSICS_MODEL §7 headings).
/// A component or setup parameter that needs a model not listed here is loaded but never offered. A flag is added
/// only when that model's tests pass (TEST_RESULTS.md).
/// </summary>
public static class SimCapabilities
{
    public static readonly IReadOnlySet<string> Implemented = new HashSet<string>(StringComparer.Ordinal)
    {
        "mass_composition_v1", // T-MOD-MASS-1…4, T-MOD-STOCK-1…3
        "per_axle_tyres_v1",   // T-MOD-TYRE-1/2 (PhysicsExtensionTests)
        "ride_height_v1",      // T-MOD-SUSP-2 (SuspensionSetupTests)
        "damper_bilinear_v1",  // T-DMP-1…3 (SuspensionSetupTests)
        "engine_curve_mods_v1", // T-MOD-ENG-1, T-ENG-2 (PowertrainPartsTests)
        "gearsets_v1",         // T-GEAR-1/2 (PowertrainPartsTests)
        "clutch_v1",           // T-CLU-1/2 (PowertrainPartsTests)
        "toe_v1",              // T-TOE-1…4 (HandlingTests)
        "steer_geometry_v1",   // T-STG-1…6 (HandlingTests)
        "diff_types_v1",       // T-MOD-DIFF-1/2 (HandlingTests)
        "handbrake_v1",        // T-BRK-3a…c (HandlingTests)
    };
}
