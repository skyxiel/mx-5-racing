using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;
using Mx5.Sim.Parameters;

namespace Mx5.Sim.Garage;

/// <summary>
/// Garage / modification backend (ADR-033, ADR-034; docs/GARAGE.md, docs/MODIFICATION_ARCHITECTURE.md). Loads the bases,
/// the slots, the component catalogue (<c>config/garage/components/**</c>), the setup parameters
/// (<c>config/garage/setup/</c>) and the presets, checks a build against the rules and builds its <see cref="CarSpec"/>:
/// base DB + component effects (L2) + setup values (L3) + composed mass (L4, PHYSICS_MODEL §7.1) → assembled spec (L5).
/// The base files are only ever read. The stock build skips L2–L4, so it equals <see cref="CarSpec.FromDatabase"/> bitwise.
/// <para>Rules: one component per slot; a component must be offered for the base and the class and its models must exist
/// (<see cref="SimCapabilities"/>); requires/excludes; in Cup class the minimum weight of the base is enforced; an
/// effect may not touch an UNKNOWN value, set null, or write a mass key (mass is written only by mass items); a car that
/// fails validation is refused, never clamped. Damper coefficients c are held at the base car's values unless an option
/// sets damping itself (ADR-033 item 3).</para>
/// </summary>
public sealed partial class GarageService
{
    public const string TyreCategory = "tyre";

    private readonly Dictionary<string, GarageBase> _bases;
    private readonly Dictionary<string, GarageCategory> _categories;
    private readonly Dictionary<string, SetupParameter> _continuous;
    private readonly Dictionary<string, ComponentInfo> _components;
    private readonly Dictionary<string, GaragePreset> _presets = new(StringComparer.Ordinal);
    private readonly Dictionary<string, ParameterDatabase> _baseDb = new(StringComparer.Ordinal);
    private readonly Dictionary<string, CarSpec> _baseSpec = new(StringComparer.Ordinal);
    private readonly Dictionary<string, double> _minimumMassKg = new(StringComparer.Ordinal);
    private readonly SimSettings _settings;

    public string GarageDirectory { get; }
    /// <summary>The sim models this service treats as built (default <see cref="SimCapabilities.Implemented"/>).</summary>
    public IReadOnlySet<string> Capabilities { get; }
    public IReadOnlyList<GarageBase> Bases => _bases.Values.OrderBy(b => b.Id, StringComparer.Ordinal).ToArray();
    /// <summary>Slots and discrete setup parameters as categories, by layer. Includes gated options.</summary>
    public IReadOnlyList<GarageCategory> Categories => _categories.Values.OrderBy(c => c.Layer).ThenBy(c => c.Id, StringComparer.Ordinal).ToArray();
    public IReadOnlyList<GaragePreset> Presets => _presets.Values.OrderBy(p => p.Id, StringComparer.Ordinal).ToArray();
    /// <summary>Every catalogue component, offered or not (MB §E fields).</summary>
    public IReadOnlyList<ComponentInfo> Components => _components.Values.OrderBy(c => c.Id, StringComparer.Ordinal).ToArray();
    /// <summary>Continuous setup parameters (camber …), offered or not.</summary>
    public IReadOnlyList<SetupParameter> ContinuousSetupParameters => _continuous.Values.OrderBy(c => c.Layer).ToArray();

    private GarageService(string dir, Dictionary<string, GarageBase> bases, Dictionary<string, GarageCategory> cats,
        Dictionary<string, SetupParameter> continuous, Dictionary<string, ComponentInfo> components, SimSettings settings, IReadOnlySet<string> caps)
    {
        GarageDirectory = dir;
        _bases = bases;
        _categories = cats;
        _continuous = continuous;
        _components = components;
        _settings = settings;
        Capabilities = caps;
    }

    /// <summary>Loads <c>config/garage/</c> of this repository (found by walking up from <paramref name="start"/>).</summary>
    public static GarageService LoadDefault(string? start = null)
    {
        string basesFile = ParameterDatabase.FindRepoFile(Path.Combine("config", "garage", "bases.json"), start);
        return Load(Path.GetDirectoryName(basesFile)!, SimSettings.LoadDefault(start));
    }

    /// <summary>Loads a garage directory. Base paths in bases.json are relative to the repository root (two levels up).</summary>
    /// <param name="capabilities">Models treated as built; default <see cref="SimCapabilities.Implemented"/> (tests pass others).</param>
    public static GarageService Load(string garageDirectory, SimSettings settings, IReadOnlySet<string>? capabilities = null)
    {
        string repoRoot = Path.GetFullPath(Path.Combine(garageDirectory, "..", ".."));
        var bases = LoadBases(Path.Combine(garageDirectory, "bases.json"), repoRoot);
        // Whatever names a base also counts for the bases that share its parts (ADR-156).
        string[] WithSharers(IReadOnlyList<string> ids) => [.. ids, .. bases.Values.Where(b => b.PartsOf is { } p && ids.Contains(p) && !ids.Contains(b.Id)).Select(b => b.Id)];
        var cats = new Dictionary<string, GarageCategory>(StringComparer.Ordinal);
        var components = new Dictionary<string, ComponentInfo>(StringComparer.Ordinal);
        var continuous = new Dictionary<string, SetupParameter>(StringComparer.Ordinal);

        // Slots.
        using var slotsDoc = JsonDocument.Parse(File.ReadAllText(Path.Combine(garageDirectory, "slots.json")));
        var slotDefs = new Dictionary<string, JsonElement>(StringComparer.Ordinal);
        foreach (var sp in slotsDoc.RootElement.GetProperty("slots").EnumerateObject()) slotDefs[sp.Name] = sp.Value.Clone();
        var slotOptions = slotDefs.Keys.ToDictionary(k => k, _ => new List<GarageOption>(), StringComparer.Ordinal);

        // Components: one per file, one option per slot it may occupy.
        foreach (string f in SortedFilesRecursive(Path.Combine(garageDirectory, "components")))
        {
            using var doc = JsonDocument.Parse(File.ReadAllText(f));
            var r = doc.RootElement;
            string file = RelName(f, garageDirectory);
            if (Str(r, "schema") != "mx5-component/2") throw new FormatException($"{file}: schema must be 'mx5-component/2'.");
            string id = Req(r, "id", file);
            if (components.ContainsKey(id)) throw new FormatException($"{file}: component '{id}' is defined twice.");
            string cat = Req(r, "category", file);
            if (!id.StartsWith(cat + ".", StringComparison.Ordinal)) throw new FormatException($"{file}: id '{id}' must start with its category '{cat}.'.");
            var slotList = StrList(r, "slots") is { Length: > 0 } ss ? ss : [Req(r, "slot", file)];
            var compat = r.GetProperty("compatible");
            var bs = WithSharers(StrList(compat, "bases"));
            var classes = StrList(compat, "classes").Select(ParseMode).ToArray();
            var info = new ComponentInfo(id, Req(r, "name", file), Str(r, "description") ?? "", cat, slotList, bs, classes,
                StrList(r, "requires"), StrList(r, "requires_any"), StrList(r, "excludes"), StrList(r, "model_requirements"),
                StrList(r, "setup_parameters"), CostText(r), InstallText(r),
                r.TryGetProperty("performance_implications", out var pi) ? Str(pi, "text") ?? "" : "",
                r.TryGetProperty("performance_implications", out var pi2) ? StrList(pi2, "affects") : [], Str(r, "caveat"), file);
            components[id] = info;
            string optionId = Str(r, "legacy_option_id") ?? id;
            foreach (string slot in slotList)
            {
                if (!slotDefs.TryGetValue(slot, out var sd)) throw new FormatException($"{file}: unknown slot '{slot}'.");
                var defaults = sd.TryGetProperty("default", out var dd) ? WithSharers(dd.EnumerateObject().Where(x => x.Value.GetString() == id).Select(x => x.Name).ToArray()) : [];
                var opt = ParseOption(r, slot, Str(sd, "kind") ?? (slot == TyreCategory ? "tyre" : "part"), Int(sd, "layer", 50), file,
                    id: optionId, title: info.Name, bases: bs, modes: classes, defaultOn: defaults, axle: Str(sd, "axle") == "rear" ? "rear" : null);
                slotOptions[slot].Add(opt with { Component = info });
            }
        }
        foreach (var (slot, sd) in slotDefs)
        {
            cats[slot] = new GarageCategory(slot, Str(sd, "title") ?? slot, slot == TyreCategory ? "tyre" : "part", Int(sd, "layer", 50), slotOptions[slot])
            {
                MbCategory = Str(sd, "category") ?? "",
                Axle = Str(sd, "axle") == "rear" ? "rear" : null,
                ModelRequirements = StrList(sd, "model_requirements"),
                AlwaysListed = sd.TryGetProperty("always_listed", out var al) && al.ValueKind == JsonValueKind.True,
            };
        }

        // Setup parameters.
        foreach (string f in SortedFiles(Path.Combine(garageDirectory, "setup")))
        {
            using var doc = JsonDocument.Parse(File.ReadAllText(f));
            var r = doc.RootElement;
            string file = RelName(f, garageDirectory);
            string id = Req(r, "id", file);
            if (cats.ContainsKey(id) || continuous.ContainsKey(id)) throw new FormatException($"{file}: '{id}' is already a slot or setup parameter.");
            string? cap = Str(r, "requires_capability");
            if (Req(r, "kind", file) == "discrete")
            {
                int layer = Int(r, "layer", 70);
                var opts = r.GetProperty("options").EnumerateArray().Select(o => ParseOption(o, id, "setup", layer, file,
                    bases: WithSharers(StrList(o, "bases")), defaultOn: WithSharers(StrList(o, "default_on")))).ToList();
                cats[id] = new GarageCategory(id, Str(r, "label") ?? id, "setup", layer, opts)
                {
                    MbCategory = "setup", IsSetup = true, ExposedBy = StrList(r, "exposed_by"),
                    ModelRequirements = cap is null ? [] : [cap],
                };
            }
            else
            {
                var maps = r.GetProperty("maps_to").EnumerateArray().First();
                double? cupMin = null, cupMax = null; string? cupRef = null;
                if (r.TryGetProperty("class_limits", out var cl) && cl.TryGetProperty("cup", out var cup))
                {
                    cupMin = cup.TryGetProperty("min", out var a) ? a.GetDouble() : null;
                    cupMax = cup.TryGetProperty("max", out var b) ? b.GetDouble() : null;
                    cupRef = Str(cup, "ref");
                }
                continuous[id] = new SetupParameter(id, Str(r, "label") ?? id, Int(r, "layer", 70), StrList(r, "exposed_by"), cap,
                    Req(r, "unit_display", file), r.GetProperty("min").GetDouble(), r.GetProperty("max").GetDouble(), r.GetProperty("step").GetDouble(),
                    double.NaN, cupMin, cupMax, cupRef, Req(maps, "key", file), Str(r, "range_basis") ?? "", Str(r, "notes"), file)
                { };
                // Default from the DB key of the (only) base that exposes it is resolved per base at use (DefaultValue).
                if (Str(maps, "unit") != Str(r, "unit_display")) throw new FormatException($"{file}: maps_to unit must equal unit_display.");
            }
        }

        var garage = new GarageService(garageDirectory, bases, cats, continuous, components, settings,
            capabilities ?? SimCapabilities.Implemented);
        garage.CheckCatalogue();

        foreach (string f in SortedFiles(Path.Combine(garageDirectory, "presets")))
        {
            using var doc = JsonDocument.Parse(File.ReadAllText(f));
            var r = doc.RootElement;
            string file = RelName(f, garageDirectory);
            if (Str(r, "schema") != "mx5-build/1") throw new FormatException($"{file}: a preset must be a build (schema 'mx5-build/1').");
            var build = new Build(Req(r, "base", file), ParseMode(Req(r, "class", file)),
                r.GetProperty("components").EnumerateObject().ToDictionary(p => p.Name, p => p.Value.GetString()!),
                r.GetProperty("setup").EnumerateObject().ToDictionary(p => p.Name, p => p.Value.ValueKind == JsonValueKind.Number ? p.Value.GetRawText() : p.Value.GetString()!));
            string id = Req(r, "build_id", file);
            garage._presets[id] = new GaragePreset(id, Str(r, "name") ?? id, garage.ToSelection(build), Str(r, "notes"));
        }
        return garage;
    }

    // ------------------------------------------------------------------ public API for the UI

    /// <summary>Categories with the options offered for <paramref name="baseId"/> in <paramref name="mode"/> on the base car
    /// (default components installed), ordered by layer. Hidden: options whose models are not built (§6.4), setup
    /// parameters no default component exposes, and slots with nothing to choose.</summary>
    public IReadOnlyList<GarageCategory> CategoriesFor(string baseId, GarageMode mode) => CategoriesFor(DefaultSelection(baseId, mode));

    /// <summary>As <see cref="CategoriesFor(string, GarageMode)"/>, with the setup parameters the selection's components expose.</summary>
    public IReadOnlyList<GarageCategory> CategoriesFor(GarageSelection selection)
    {
        var (active, _, _) = Resolve(selection);
        var activeIds = ActiveComponentIds(active);
        var result = new List<GarageCategory>();
        foreach (var c in Categories)
        {
            if (!CapabilitiesMet(c.ModelRequirements)) continue;
            if (c.IsSetup && !IsExposed(c.ExposedBy, activeIds)) continue;
            var offered = c.Options.Where(o => o.OfferedFor(selection.BaseId, selection.Mode) && CapabilitiesMet(o.ModelRequirements)).ToArray();
            if (offered.Length == 0) continue;
            if (!c.IsSetup && !c.AlwaysListed && offered.All(o => o.IsDefaultOn(selection.BaseId))) continue;
            result.Add(c with { Options = offered });
        }
        return result;
    }

    /// <summary>Continuous setup parameters offered for this selection (exposed by an installed component, model built), with their default for the base.</summary>
    public IReadOnlyList<(SetupParameter Parameter, double Default)> ContinuousSetupFor(GarageSelection selection)
    {
        var (active, _, _) = Resolve(selection);
        var ids = ActiveComponentIds(active);
        return _continuous.Values.Where(p => CapabilitiesMet(p.RequiresCapability) && IsExposed(p.ExposedBy, ids))
            .OrderBy(p => p.Layer).Select(p => (p, DefaultValue(p, selection.BaseId))).ToArray();
    }

    /// <summary>The base car: every slot at its default.</summary>
    public GarageSelection DefaultSelection(string baseId, GarageMode mode) => new(baseId, mode);

    /// <summary>The option active in <paramref name="categoryId"/> for this selection (selected or default), or null if none.</summary>
    public GarageOption? ActiveOption(GarageSelection selection, string categoryId)
    {
        if (!_categories.TryGetValue(categoryId, out var cat)) return null;
        if (selection.Options.TryGetValue(categoryId, out var id)) return cat.Options.FirstOrDefault(o => o.Id == id);
        var d = cat.DefaultFor(selection.BaseId);
        return d != null && d.OfferedFor(selection.BaseId, selection.Mode) ? d : null;
    }

    public GaragePreset Preset(string id) =>
        _presets.TryGetValue(id, out var p) ? p : throw new KeyNotFoundException($"No garage preset '{id}'.");

    /// <summary>Is the component offered for (base, class) now: compatible and every model it needs built (§6.4)?</summary>
    public bool IsOffered(string componentId, string baseId, GarageMode mode) =>
        _components.TryGetValue(componentId, out var c) && c.Bases.Contains(baseId) && c.Classes.Contains(mode)
        && CapabilitiesMet(c.ModelRequirements) && c.Slots.All(s => CapabilitiesMet(_categories[s].ModelRequirements) || c.Slots.Count > 1)
        && c.Slots.Any(s => CapabilitiesMet(_categories[s].ModelRequirements));

    /// <summary>Every reason the selection is refused; empty when it is legal and builds a valid car.</summary>
    public IReadOnlyList<string> Check(GarageSelection selection) => Evaluate(selection).Errors;
    public IReadOnlyList<string> Check(Build build) => Check(ToSelection(build));

    /// <summary>Builds the car. Throws <see cref="GarageRuleException"/> listing every reason when the selection is refused.</summary>
    public GarageResult Apply(GarageSelection selection)
    {
        var (result, errors) = Evaluate(selection);
        if (errors.Count > 0) throw new GarageRuleException(errors);
        return result!;
    }

    public GarageResult Apply(Build build) => Apply(ToSelection(build));

    /// <summary>Stable id of a selection: base id + base version + the non-default items and the hash of their content
    /// (MODIFICATION_ARCHITECTURE §9.2). Equal for equal cars from equal files; changes when an item's data changes.</summary>
    public string SetupId(GarageSelection selection)
    {
        var (active, cont, errors) = Resolve(selection);
        if (errors.Count > 0) throw new GarageRuleException(errors);
        return ComputeSetupId(_bases[selection.BaseId], NonDefault(active, selection.BaseId), cont);
    }

    public string SetupId(Build build) => SetupId(ToSelection(build));

    /// <summary>Build → selection (component ids → option ids; setup values unchanged).</summary>
    public GarageSelection ToSelection(Build build)
    {
        var d = new Dictionary<string, string>(StringComparer.Ordinal);
        foreach (var (slot, cid) in build.Components)
        {
            var opt = _categories.TryGetValue(slot, out var c) ? c.Options.FirstOrDefault(o => o.Component?.Id == cid || o.Id == cid) : null;
            d[slot] = opt?.Id ?? cid; // an unknown id is kept so Check reports it
        }
        foreach (var (k, v) in build.Setup) d[k] = v;
        return new GarageSelection(build.BaseId, build.Class, d);
    }

    /// <summary>Selection → build (option ids → component ids).</summary>
    public Build ToBuild(GarageSelection selection)
    {
        var comps = new Dictionary<string, string>(StringComparer.Ordinal);
        var setup = new Dictionary<string, string>(StringComparer.Ordinal);
        foreach (var (k, v) in selection.Options)
        {
            if (_categories.TryGetValue(k, out var c) && !c.IsSetup)
                comps[k] = c.Options.FirstOrDefault(o => o.Id == v)?.Component?.Id ?? v;
            else setup[k] = v;
        }
        return new Build(selection.BaseId, selection.Mode, comps, setup);
    }

    // ------------------------------------------------------------------ evaluation

    private bool CapabilitiesMet(IEnumerable<string> reqs) => reqs.All(Capabilities.Contains);
    private bool CapabilitiesMet(string? req) => req is null || Capabilities.Contains(req);

    private static HashSet<string> ActiveComponentIds(Dictionary<string, GarageOption> active) =>
        active.Values.Where(o => o.Component != null).Select(o => o.Component!.Id).ToHashSet(StringComparer.Ordinal);

    private static bool IsExposed(IReadOnlyList<string> exposedBy, HashSet<string> activeIds) =>
        exposedBy.Any(g => activeIds.Any(id => GlobMatch(g, id)));

    private static bool GlobMatch(string glob, string id) =>
        Regex.IsMatch(id, "^" + Regex.Escape(glob).Replace("\\*", ".*") + "$");

    private double DefaultValue(SetupParameter p, string baseId)
    {
        var db = BaseDb(baseId);
        if (!db.Contains(p.MapsToKey) || db.Entry(p.MapsToKey).IsNull) return double.NaN;
        var e = db.Entry(p.MapsToKey);
        return Units.FromSi(Units.ToSi(Number(e, p.MapsToKey), e.Unit, p.MapsToKey), p.UnitDisplay);
    }

    private (Dictionary<string, GarageOption> Active, Dictionary<string, double> Continuous, List<string> Errors) Resolve(GarageSelection sel)
    {
        var errors = new List<string>();
        var active = new Dictionary<string, GarageOption>(StringComparer.Ordinal);
        var cont = new Dictionary<string, double>(StringComparer.Ordinal);
        if (!_bases.TryGetValue(sel.BaseId, out var b))
        {
            errors.Add($"Unknown base '{sel.BaseId}'.");
            return (active, cont, errors);
        }
        if (!b.Modes.Contains(sel.Mode))
            errors.Add($"Base '{b.Id}' is not offered in {sel.Mode} mode (only {string.Join("/", b.Modes)}).");
        var explicitSetup = new List<string>();
        foreach (var (catId, optId) in sel.Options)
        {
            if (_continuous.TryGetValue(catId, out var sp))
            {
                if (!double.TryParse(optId, NumberStyles.Float, CultureInfo.InvariantCulture, out double v) || !double.IsFinite(v))
                    errors.Add($"Setup '{catId}' = '{optId}' is not a number.");
                else cont[catId] = v;
                continue;
            }
            if (!_categories.TryGetValue(catId, out var cat)) { errors.Add($"Unknown category '{catId}'."); continue; }
            var opt = cat.Options.FirstOrDefault(o => o.Id == optId);
            if (opt == null) { errors.Add($"Unknown option '{catId}={optId}'."); continue; }
            if (!opt.Bases.Contains(b.Id)) { errors.Add($"'{catId}={optId}' is not offered for base '{b.Id}'."); continue; }
            if (!opt.Modes.Contains(sel.Mode))
            {
                errors.Add(sel.Mode == GarageMode.Cup
                    ? $"'{catId}={optId}' ({opt.Title}) is not Cup-legal."
                    : $"'{catId}={optId}' is not offered in open mode.");
                continue;
            }
            var missing = cat.ModelRequirements.Concat(opt.ModelRequirements).Where(m => !Capabilities.Contains(m)).Distinct().ToArray();
            if (missing.Length > 0)
            {
                errors.Add($"'{catId}={optId}' ({opt.Title}) needs the {string.Join(", ", missing)} model (not built yet).");
                continue;
            }
            active[catId] = opt;
            if (cat.IsSetup) explicitSetup.Add(catId);
        }
        foreach (var cat in _categories.Values)
        {
            if (active.ContainsKey(cat.Id) || sel.Options.ContainsKey(cat.Id)) continue;
            var d = cat.DefaultFor(b.Id);
            if (d != null && d.OfferedFor(b.Id, sel.Mode)) active[cat.Id] = d;
        }

        // Setup parameters apply only while a component that exposes them is installed; otherwise they are dormant
        // (kept in the build, not applied, not hashed: MODIFICATION_ARCHITECTURE §7.4).
        var ids = ActiveComponentIds(active);
        foreach (var cat in _categories.Values.Where(c => c.IsSetup))
            if (active.ContainsKey(cat.Id) && (!IsExposed(cat.ExposedBy, ids) || !CapabilitiesMet(cat.ModelRequirements)))
                active.Remove(cat.Id);
        foreach (var (id, v) in cont.ToArray())
        {
            var sp = _continuous[id];
            if (!CapabilitiesMet(sp.RequiresCapability))
            {
                errors.Add($"Setup '{id}' ({sp.Label}) needs the {sp.RequiresCapability} model (not built yet).");
                cont.Remove(id);
                continue;
            }
            if (!IsExposed(sp.ExposedBy, ids)) { cont.Remove(id); continue; }
            double lo = sp.Min, hi = sp.Max;
            if (sel.Mode == GarageMode.Cup) { lo = Math.Max(lo, sp.CupMin ?? lo); hi = Math.Min(hi, sp.CupMax ?? hi); }
            if (v < lo - 1e-12 || v > hi + 1e-12)
                errors.Add($"Setup '{id}' = {v.ToString(CultureInfo.InvariantCulture)} {sp.UnitDisplay} is outside {lo.ToString(CultureInfo.InvariantCulture)}..{hi.ToString(CultureInfo.InvariantCulture)}" + (sel.Mode == GarageMode.Cup && sp.CupRef != null ? $" (Cup limit, {sp.CupRef})." : "."));
            if (DefaultValue(sp, b.Id) == v) cont.Remove(id); // the default is not a change
        }

        // Component requirements and exclusions (§6.5).
        foreach (var o in active.Values.Where(o => o.Component != null))
        {
            var c = o.Component!;
            foreach (var req in c.Requires)
                if (!ids.Any(x => GlobMatch(req, x) && x != c.Id)) errors.Add($"'{c.Id}' requires a '{req}' component.");
            if (c.RequiresAny.Count > 0 && !c.RequiresAny.Any(req => ids.Any(x => GlobMatch(req, x))))
                errors.Add($"'{c.Id}' requires one of {string.Join(", ", c.RequiresAny)}.");
            foreach (var ex in c.Excludes)
                foreach (var x in ids.Where(x => GlobMatch(ex, x) && x != c.Id)) errors.Add($"'{c.Id}' cannot be fitted with '{x}'.");
        }
        return (active, cont, errors);
    }

    private static List<GarageOption> NonDefault(Dictionary<string, GarageOption> active, string baseId) =>
        active.Values.Where(o => !o.IsDefaultOn(baseId))
              .OrderBy(o => o.Layer).ThenBy(o => o.CategoryId, StringComparer.Ordinal).ThenBy(o => o.Id, StringComparer.Ordinal).ToList();

    private (GarageResult? Result, List<string> Errors) Evaluate(GarageSelection sel)
    {
        var (active, cont, errors) = Resolve(sel);
        if (errors.Count > 0) return (null, errors);
        var b = _bases[sel.BaseId];
        var baseDb = BaseDb(b.Id);
        var nonDefault = NonDefault(active, b.Id);
        bool rearSlot = nonDefault.Any(o => o.Axle == "rear");

        // L2: effects. The main database gets every option except a rear-axle slot; the rear-tyre database (only when a
        // rear-axle tyre is fitted) gets every option except the both-axle tyre slot, which the rear tyre replaces.
        var current = new Dictionary<string, ParameterEntry>(StringComparer.Ordinal);
        var currentRear = new Dictionary<string, ParameterEntry>(StringComparer.Ordinal);
        var changes = new List<AppliedChange>();
        void Apply(Dictionary<string, ParameterEntry> into, OverlayEntry e, GarageOption opt, bool record)
        {
            try
            {
                var before = into.TryGetValue(e.Key, out var c) ? c : baseDb.Contains(e.Key) ? baseDb.Entry(e.Key)
                    : throw new FormatException($"'{e.Key}' is not in base '{b.Id}'.");
                var after = ApplyEntry(before, e, opt);
                into[e.Key] = after;
                if (record)
                    changes.Add(new AppliedChange(e.Key, e.Op, e.Value, e.Unit, before.Unit, ScalarOrNull(before), ScalarOrNull(after), opt.Id, opt.CategoryId,
                        e.Status, after.Status, e.Ref, e.Range, opt.SourceFile, opt.ContentHash));
            }
            catch (FormatException ex)
            {
                errors.Add($"{opt.CategoryId}={opt.Id}: {ex.Message}");
            }
        }
        var positioned = nonDefault.SelectMany(o => o.MassItems.Where(m => m.PositionV.HasValue)).ToList();
        foreach (var opt in nonDefault)
        {
            bool rear = opt.Axle == "rear";
            foreach (var e in opt.Entries)
            {
                if (!rear) Apply(current, e, opt, true);
                if (rearSlot && (rear || opt.CategoryId != TyreCategory)) Apply(currentRear, e, opt, rear);
            }
            // Mass items with an UNKNOWN position: mass only (§4.6). With no positioned item anywhere this is exactly the
            // ADR-033 "add to sim_total_mass" path, so the car is bit-identical to before the migration.
            if (positioned.Count == 0)
                foreach (var m in opt.MassItems)
                    Apply(current, MassOnlyEntry(m), opt, true);
        }
        // L3: continuous setup values (user choices, tag SETUP; ADR-034 item 2.2).
        foreach (var (id, v) in cont.OrderBy(kv => kv.Key, StringComparer.Ordinal))
        {
            var sp = _continuous[id];
            var pseudo = new GarageOption(id, id, sp.Label, "setup", sp.Layer, [b.Id], [sel.Mode], [], null, [], null,
                new Dictionary<string, string>(), sp.SourceFile, "");
            Apply(current, new OverlayEntry(sp.MapsToKey, "set", v, null, [sp.Min, sp.Max], sp.UnitDisplay, StatusTag.Setup, id, null, null), pseudo, true);
        }
        if (errors.Count > 0) return (null, errors);

        CarSpec spec;
        MassProperties? mass = null;
        var effectiveDb = baseDb.WithOverrides(current.Values);
        try
        {
            if (positioned.Count > 0)
            {
                // L4 (PHYSICS_MODEL §7.1): composer, including the mass-only items at the composed CG.
                var all = nonDefault.SelectMany(o => o.MassItems).ToList();
                double L = effectiveDb.Scalar("dimensions_mass.wheelbase_max"), tf = effectiveDb.Scalar("dimensions_mass.track_front_max"), tr = effectiveDb.Scalar("dimensions_mass.track_rear_max");
                mass = MassComposer.Compose(CarSpecAssembler.BaseMassProperties(effectiveDb), L, tf, tr, all);
                foreach (var opt in nonDefault.Where(o => o.MassItems.Count > 0))
                    changes.Add(new AppliedChange("mass_composition", "compose", opt.MassItems.Sum(m => m.MassKg), "kg", "kg", null, mass.MassKg, opt.Id, opt.CategoryId,
                        opt.MassItems.Aggregate("VERIFIED", (s, m) => StatusTag.Weakest(s, StatusTag.Weakest(m.Status, m.PositionV.HasValue ? m.PositionStatus : "VERIFIED"))),
                        "ESTIMATED", string.Join(", ", opt.MassItems.Select(m => m.Ref).Where(r => r != null).Distinct()), [0, 0], opt.SourceFile, opt.ContentHash));
            }
            var rideHeight = SuspensionSetup.RideHeightDelta(nonDefault);
            if (rideHeight != (0, 0))
            {
                SuspensionSetup.CheckRideHeight(effectiveDb, rideHeight, sel.Mode);
                mass = SuspensionSetup.RaiseSprungMass(mass ?? CarSpecAssembler.BaseMassProperties(effectiveDb), effectiveDb, rideHeight);
            }
            var tyreLift = SuspensionSetup.TyreLift(nonDefault);   // taller tyre: body and wheels rise, bump travel stays
            if (tyreLift != (0, 0))
            {
                mass ??= CarSpecAssembler.BaseMassProperties(effectiveDb);
                double atCg = tyreLift.Front == tyreLift.Rear ? tyreLift.Front
                    : tyreLift.Front + (tyreLift.Rear - tyreLift.Front) * mass.CgToFrontAxleM / effectiveDb.Scalar("dimensions_mass.wheelbase_max");
                mass = mass with { CgHeightM = mass.CgHeightM + atCg };
            }
            var rearDb = rearSlot ? baseDb.WithOverrides(currentRear.Values) : null;
            spec = CarSpecAssembler.Assemble(effectiveDb, _settings, mass, rearDb);
            spec = SuspensionSetup.ShiftBumpStops(spec, rideHeight);
            spec = ApplyModelInputs(spec, nonDefault, effectiveDb, changes);
            if (spec.UnsprungMassKg.Length == 4) spec = spec with { UnsprungMassKg = AddUnsprung(spec.UnsprungMassKg, nonDefault.SelectMany(o => o.MassItems)) };
            spec.Validate();
        }
        catch (Exception ex) when (ex is FormatException or MissingParametersException or NotSupportedException)
        {
            return (null, [$"The resulting car is not valid: {ex.Message}"]);
        }

        bool modified = nonDefault.Count > 0 || cont.Count > 0;
        bool damperHeld = !SuspensionSetup.HasDamperCurve(nonDefault)
            && !nonDefault.Any(o => o.Entries.Any(e => e.Key.StartsWith("suspension.damping_ratio_", StringComparison.Ordinal) || e.Key == "suspension.damper_curve_on"));
        if (modified && damperHeld)
        {
            var baseCorners = BaseSpec(b.Id).Corners;
            spec = spec with
            {
                Corners = spec.Corners.Select((c, i) => c with
                {
                    DampingBumpNsPerM = baseCorners[i].DampingBumpNsPerM,
                    DampingReboundNsPerM = baseCorners[i].DampingReboundNsPerM,
                    DampingBumpHighNsPerM = baseCorners[i].DampingBumpHighNsPerM, DampingReboundHighNsPerM = baseCorners[i].DampingReboundHighNsPerM,
                    DamperKneeBumpMs = baseCorners[i].DamperKneeBumpMs, DamperKneeReboundMs = baseCorners[i].DamperKneeReboundMs,
                }).ToArray(),
            };
        }

        if (b.MinimumMassKey != null && b.MinimumMassModes.Contains(sel.Mode))
        {
            double min = _minimumMassKg[b.Id];
            if (spec.MassKg < min - 1e-9)
            {
                double shortLb = (min - spec.MassKg) / Units.LbToKg;
                errors.Add($"Mass {spec.MassKg / Units.LbToKg:F1} lb is below the minimum {min / Units.LbToKg:F1} lb by {shortLb:F1} lb: add ballast. ({b.MinimumMassRule})");
                return (null, errors);
            }
        }

        var warnings = new List<string>();
        if (PowertrainParts.ClutchShortfall(spec) is { } slip)
        {
            if (sel.Mode == GarageMode.Cup) { errors.Add(slip); return (null, errors); }
            warnings.Add(slip);
        }

        string setupId = ComputeSetupId(b, nonDefault, cont);
        if (modified) spec = spec with { Source = spec.Source + $" + garage {setupId}" };
        string ChangeStatus(GarageOption o) => changes.Where(c => c.OptionId == o.Id && c.CategoryId == o.CategoryId)
            .Aggregate("VERIFIED", (s, c) => StatusTag.Weakest(s, c.ResultStatus));
        var estimates = nonDefault.Where(o => o.HasEstimates || o.MassItems.Any(m => StatusTag.IsEstimate(m.Status)) || o.ModelInputs.Any(m => StatusTag.IsEstimate(m.Status))
                                              || changes.Any(c => c.OptionId == o.Id && c.CategoryId == o.CategoryId && c.Key.StartsWith("model:", StringComparison.Ordinal) && StatusTag.IsEstimate(c.ResultStatus)))
            .Select(o => new EstimateItem(o.CategoryId, o.Id, o.Title,
                StatusTag.Weakest(o.MassItems.Aggregate(o.ModelInputs.Aggregate(o.WeakestStatus, (s, m) => StatusTag.Weakest(s, m.Status)), (s, m) => StatusTag.Weakest(s, m.Status)),
                    o.ModelInputs.Count > 0 ? ChangeStatus(o) : "VERIFIED"),
                o.Caveat, o.Entries.Where(e => StatusTag.IsEstimate(e.Status)).ToArray()))
            .ToArray();
        var activeIds = new SortedDictionary<string, string>(active.ToDictionary(kv => kv.Key, kv => kv.Value.Id), StringComparer.Ordinal);
        foreach (var (id, v) in cont) activeIds[id] = v.ToString("R", CultureInfo.InvariantCulture);
        return (new GarageResult(sel, spec, setupId, modified, activeIds, changes, estimates, damperHeld) { Mass = mass, Warnings = warnings }, errors);
    }

    /// <summary>A mass-only item as the equivalent ADR-033 entry: add its mass to dimensions_mass.sim_total_mass.</summary>
    private static OverlayEntry MassOnlyEntry(MassItem m) =>
        new("dimensions_mass.sim_total_mass", "add", m.MassValue, null, m.Range, m.MassUnit, m.Status, m.Ref, null, m.Notes);

    /// <summary>Lighter or heavier wheels, tyres and brakes: what moves with each wheel (PHYSICS_MODEL §7.16).</summary>
    private static double[] AddUnsprung(double[] baseKg, IEnumerable<MassItem> items)
    {
        var u = (double[])baseKg.Clone();
        foreach (var m in items.Where(m => m.MassClass is "unsprung" or "rotating"))
        {
            int[] corners = m.Corner switch { "FL" => [0], "FR" => [1], "RL" => [2], "RR" => [3], "F" => [0, 1], "R" => [2, 3], _ => [] };
            foreach (int c in corners) u[c] += m.MassKg / corners.Length;
        }
        return u;
    }

    /// <summary>Applies the non-DB model inputs of the active options (diff type, toe) to the assembled spec.</summary>
    private static CarSpec ApplyModelInputs(CarSpec spec, List<GarageOption> nonDefault, ParameterDatabase db, List<AppliedChange> changes)
    {
        foreach (var opt in nonDefault)
            foreach (var mi in opt.ModelInputs)
            {
                string result = mi.Status; // the converted value's tag: weakest of the input and what the conversion used
                switch (mi.Name)
                {
                    case "diff_type":
                        spec = spec with { Drivetrain = spec.Drivetrain with { DiffType = mi.Text == "spool" ? DiffType.Spool : mi.Text == "clutch_pack" ? DiffType.ClutchPack : throw new FormatException($"Unknown diff_type '{mi.Text}'.") } };
                        break;
                    case "toe_front_mm":
                    case "toe_rear_mm":
                    {
                        // PHYSICS_MODEL §7.4: tau = asin(delta / D), D = measurement diameter (rim, ASSUMED; ADR-034 item 5).
                        double d = db.Scalar("suspension.toe_measurement_diameter");
                        db.ThrowIfMissing();
                        double tau = Math.Asin(Units.ToSi(mi.Value, mi.Unit, mi.Name) / d);
                        result = StatusTag.Weakest(result, db.Entry("suspension.toe_measurement_diameter").Status); // D is ASSUMED (KL-049)
                        var toe = (double[])spec.ToeRad.Clone();
                        if (mi.Name == "toe_front_mm") toe[0] = toe[1] = tau; else toe[2] = toe[3] = tau;
                        spec = spec with { ToeRad = toe };
                        break;
                    }
                    case "toe_front":
                    case "toe_rear":        // an angle per wheel, + = in: needs no measurement diameter (ADR-280)
                    {
                        double tau = Units.ToSi(mi.Value, mi.Unit, mi.Name);
                        var toe = (double[])spec.ToeRad.Clone();
                        if (mi.Name == "toe_front") toe[0] = toe[1] = tau; else toe[2] = toe[3] = tau;
                        spec = spec with { ToeRad = toe };
                        break;
                    }
                    case "tyre_pressure_delta_front":
                        spec = spec with { TyrePressureDeltaFrontPa = Units.ToSi(mi.Value, mi.Unit, mi.Name) };
                        break;
                    case "tyre_pressure_delta_rear":
                        spec = spec with { TyrePressureDeltaRearPa = Units.ToSi(mi.Value, mi.Unit, mi.Name) };
                        break;
                    case "engine_curve":
                        spec = spec with { Engine = PowertrainParts.Compose(spec.Engine, opt.EngineCurve!) };
                        break;
                    case var n when SuspensionSetup.Handles(n):
                        break; // ride height is in the mass/bump-stop steps; damper curves are fitted below from all inputs together
                    default:
                        throw new FormatException($"Unknown model input '{mi.Name}'.");
                }
                changes.Add(new AppliedChange("model:" + mi.Name, "set", mi.Value, mi.Unit, mi.Unit, null, mi.Text is null ? mi.Value : null, opt.Id, opt.CategoryId,
                    mi.Status, result, mi.Ref, mi.Range, opt.SourceFile, opt.ContentHash));
            }
        return SuspensionSetup.ApplyDamperCurves(spec, nonDefault, db);
    }

    private ParameterEntry ApplyEntry(ParameterEntry before, OverlayEntry e, GarageOption opt)
    {
        if (before.IsNull)
            throw new FormatException($"'{e.Key}' is UNKNOWN in the base; an overlay may not fill it (ADR-018).");
        string unit = before.Unit;
        bool table = unit.StartsWith("table[", StringComparison.Ordinal);
        if (!table && Units.DimensionOf(unit, e.Key) is Units.Dimension.Text or Units.Dimension.Count)
            throw new FormatException($"'{e.Key}' ({unit}) cannot be changed by the garage.");
        if (!double.IsFinite(e.Value))
            throw new FormatException($"'{e.Key}': overlay value is not a finite number.");

        JsonElement value;
        string status;
        switch (e.Op)
        {
            case "scale":
            {
                if (e.Unit != "none") throw new FormatException($"'{e.Key}': a scale factor must have unit 'none'.");
                if (table)
                {
                    if (opt.ReferenceBase != null) throw new FormatException($"'{e.Key}': a table cannot be scaled from a reference base.");
                    if (e.Column is not int col) throw new FormatException($"'{e.Key}': scaling a table needs 'column'.");
                    var rows = before.Value.EnumerateArray().Select(r => r.EnumerateArray().Select(x => x.GetDouble()).ToArray()).ToArray();
                    if (rows.Any(r => col < 0 || col >= r.Length)) throw new FormatException($"'{e.Key}': column {col} is outside the table.");
                    foreach (var r in rows) r[col] *= e.Value;
                    value = JsonSerializer.SerializeToElement(rows);
                    status = StatusTag.Weakest(before.Status, e.Status);
                    break;
                }
                var source = before;
                if (opt.ReferenceBase != null)
                {
                    var refDb = BaseDb(opt.ReferenceBase);
                    if (!refDb.Contains(e.Key) || refDb.Entry(e.Key).IsNull)
                        throw new FormatException($"'{e.Key}' is missing or UNKNOWN in reference base '{opt.ReferenceBase}'.");
                    source = refDb.Entry(e.Key);
                }
                if (source.Value.ValueKind == JsonValueKind.Array)
                {
                    // A list (the gear ratios), from the reference base or scaled in place.
                    if (source.Unit != unit) throw new FormatException($"'{e.Key}': reference unit '{source.Unit}' differs from '{unit}'.");
                    value = JsonSerializer.SerializeToElement(source.Value.EnumerateArray().Select(x => x.GetDouble() * e.Value).ToArray());
                    status = StatusTag.Weakest(source.Status, e.Status);
                    break;
                }
                double si = Units.ToSi(Number(source, e.Key), source.Unit, e.Key) * e.Value;
                value = JsonSerializer.SerializeToElement(Units.FromSi(si, unit));
                status = StatusTag.Weakest(source.Status, e.Status);
                break;
            }
            case "add":
            {
                CheckSameDimension(e, unit);
                if (Units.DimensionOf(unit, e.Key) == Units.Dimension.Temperature)
                    throw new FormatException($"'{e.Key}': 'add' is not defined for temperatures.");
                double deltaSi = Units.ToSi(e.Value, e.Unit, e.Key) - Units.ToSi(0, e.Unit, e.Key);
                double si = Units.ToSi(Number(before, e.Key), unit, e.Key) + deltaSi;
                value = JsonSerializer.SerializeToElement(Units.FromSi(si, unit));
                status = StatusTag.Weakest(before.Status, e.Status);
                break;
            }
            case "set":
            {
                if (table) throw new FormatException($"'{e.Key}': 'set' on a table is not supported.");
                CheckSameDimension(e, unit);
                if (e.Values != null)
                {
                    if (before.Value.ValueKind != JsonValueKind.Array || e.Unit != unit) throw new FormatException($"'{e.Key}': a list can only replace a list in the same unit.");
                    value = JsonSerializer.SerializeToElement(e.Values);
                    status = e.Status;
                    break;
                }
                Number(before, e.Key);
                value = JsonSerializer.SerializeToElement(Units.FromSi(Units.ToSi(e.Value, e.Unit, e.Key), unit));
                status = e.Status; // the base value is replaced, so its tag no longer applies
                break;
            }
            default:
                throw new FormatException($"'{e.Key}': unknown op '{e.Op}' (scale | add | set).");
        }
        string? reference = string.Join(", ", new[] { before.Ref, e.Ref }.Where(s => !string.IsNullOrEmpty(s)).Distinct());
        return new ParameterEntry(e.Key, value, unit, status, reference.Length == 0 ? null : reference, false,
            $"garage {opt.CategoryId}={opt.Id} ({opt.SourceFile})");
    }

    private static void CheckSameDimension(OverlayEntry e, string baseUnit)
    {
        if (Units.DimensionOf(e.Unit, e.Key) != Units.DimensionOf(baseUnit, e.Key))
            throw new FormatException($"'{e.Key}': overlay unit '{e.Unit}' has a different dimension from the base unit '{baseUnit}'.");
    }

    private static double Number(ParameterEntry p, string key) =>
        p.Value.ValueKind == JsonValueKind.Number ? p.Value.GetDouble() : throw new FormatException($"'{key}' is not a single number in the base.");

    private static double? ScalarOrNull(ParameterEntry p) => p.Value.ValueKind == JsonValueKind.Number ? p.Value.GetDouble() : null;

    private ParameterDatabase BaseDb(string baseId)
    {
        if (_baseDb.TryGetValue(baseId, out var db)) return db;
        if (!_bases.TryGetValue(baseId, out var b)) throw new FormatException($"Unknown base '{baseId}'.");
        db = ParameterDatabase.Load(b.DatabasePath, b.TestValuesPath);
        _baseDb[baseId] = db;
        return db;
    }

    /// <summary>The base car as <see cref="CarSpec.FromDatabase"/> builds it, with no overlays.</summary>
    private CarSpec BaseSpec(string baseId)
    {
        if (_baseSpec.TryGetValue(baseId, out var s)) return s;
        s = CarSpec.FromDatabase(BaseDb(baseId).WithOverrides([]), _settings);
        _baseSpec[baseId] = s;
        return s;
    }

    /// <summary>
    /// MODIFICATION_ARCHITECTURE §9.2: the ADR-033 payload, extended only by lines absent for migrated content:
    /// <c>mass:&lt;item&gt;=&lt;hash&gt;</c> for options with positioned mass items and <c>setup:&lt;id&gt;=&lt;value&gt;</c>
    /// for non-default continuous setup values.
    /// </summary>
    private static string ComputeSetupId(GarageBase b, IEnumerable<GarageOption> nonDefault, IReadOnlyDictionary<string, double> continuous)
    {
        var list = nonDefault.OrderBy(o => o.CategoryId, StringComparer.Ordinal).ToList();
        var sb = new StringBuilder("mx5-garage-setup/1\n");
        sb.Append(CultureInfo.InvariantCulture, $"base={b.Id};schema={b.SchemaVersion};definition={b.DefinitionVersion}\n");
        foreach (var o in list)
            sb.Append(CultureInfo.InvariantCulture, $"{o.CategoryId}={o.Id}:{o.ContentHash}\n");
        foreach (var o in list.Where(o => o.MassItems.Any(m => m.PositionV.HasValue)))
            sb.Append(CultureInfo.InvariantCulture, $"mass:{o.CategoryId}={MassHash(o.MassItems)}\n");
        foreach (var (id, v) in continuous.OrderBy(kv => kv.Key, StringComparer.Ordinal))
            sb.Append(CultureInfo.InvariantCulture, $"setup:{id}={v:R}\n");
        return $"{b.Id}-{Sha256Hex(sb.ToString())[..12]}";
    }

    private static string MassHash(IEnumerable<MassItem> items)
    {
        var sb = new StringBuilder();
        foreach (var m in items)
            sb.Append(CultureInfo.InvariantCulture, $"{m.MassKg:R}|{m.MassClass}|{m.Corner}|{m.PositionV?.X:R}|{m.PositionV?.Y:R}|{m.PositionV?.Z:R}\n");
        return Sha256Hex(sb.ToString());
    }

    // ------------------------------------------------------------------ loading helpers

    private void CheckCatalogue()
    {
        foreach (var b in _bases.Values)
        {
            var db = BaseDb(b.Id);
            if (b.MinimumMassKey != null)
                _minimumMassKg[b.Id] = Units.ToSi(Number(db.Entry(b.MinimumMassKey), b.MinimumMassKey), db.Entry(b.MinimumMassKey).Unit, b.MinimumMassKey);
        }
        foreach (var cat in _categories.Values)
        {
            var dupes = cat.Options.GroupBy(o => o.Id).Where(g => g.Count() > 1).Select(g => g.Key).ToArray();
            if (dupes.Length > 0) throw new FormatException($"Category '{cat.Id}': duplicate option ids {string.Join(", ", dupes)}.");
            foreach (var o in cat.Options)
            {
                foreach (string bid in o.Bases.Concat(o.DefaultOn).Concat(o.ReferenceBase is { } rb ? [rb] : []))
                    if (!_bases.ContainsKey(bid)) throw new FormatException($"{o.SourceFile}: '{o.Id}' names unknown base '{bid}'.");
                if (o.DefaultOn.Count > 0 && (o.Entries.Count > 0 || o.MassItems.Count > 0 || o.ModelInputs.Count > 0))
                    throw new FormatException($"{o.SourceFile}: default option '{o.Id}' must be the identity (no effects, mass items or model inputs).");
                foreach (var e in o.Entries)
                {
                    StatusTag.Rank(e.Status);
                    Units.DimensionOf(e.Unit, e.Key);
                    if (e.Range.Length != 2 || e.Range[0] > e.Range[1])
                        throw new FormatException($"{o.SourceFile}: '{o.Id}' entry '{e.Key}' needs a range [low, high].");
                    if (string.IsNullOrWhiteSpace(e.Ref))
                        throw new FormatException($"{o.SourceFile}: '{o.Id}' entry '{e.Key}' has no RR id (ADR-018).");
                    if (e.Key.StartsWith("dimensions_mass.", StringComparison.Ordinal) && MassKeys.Contains(e.Key))
                        throw new FormatException($"{o.SourceFile}: '{o.Id}' writes '{e.Key}': mass, CG and inertia are written only by mass items (MODIFICATION_ARCHITECTURE §4.6).");
                    if (cat.Axle == "rear" && !e.Key.StartsWith("tyre.", StringComparison.Ordinal))
                        throw new FormatException($"{o.SourceFile}: '{o.Id}' in rear-axle slot '{cat.Id}' may change only tyre.* keys.");
                }
                foreach (var m in o.MassItems)
                {
                    StatusTag.Rank(m.Status); StatusTag.Rank(m.PositionStatus);
                    if (string.IsNullOrWhiteSpace(m.Ref)) throw new FormatException($"{o.SourceFile}: '{o.Id}' mass item '{m.Name}' has no RR id (ADR-018).");
                    if (!double.IsFinite(m.MassKg)) throw new FormatException($"{o.SourceFile}: '{o.Id}' mass item '{m.Name}' has no mass.");
                }
                foreach (var mi in o.ModelInputs) StatusTag.Rank(mi.Status);
            }
            foreach (var b in _bases.Values)
                if (cat.Options.Count(o => o.IsDefaultOn(b.Id)) > 1)
                    throw new FormatException($"Category '{cat.Id}' has more than one default for base '{b.Id}'.");
        }
        foreach (var c in _components.Values)
            foreach (string sp in c.SetupParameters)
                if (!_categories.ContainsKey(sp) && !_continuous.ContainsKey(sp))
                    throw new FormatException($"{c.SourceFile}: exposes unknown setup parameter '{sp}'.");
    }

    private static readonly HashSet<string> MassKeys = new(StringComparer.Ordinal)
    {
        "dimensions_mass.sim_total_mass", "dimensions_mass.front_weight_fraction_cup", "dimensions_mass.cg_height",
        "dimensions_mass.cg_lateral_offset", "dimensions_mass.inertia_roll_Ixx", "dimensions_mass.inertia_pitch_Iyy",
        "dimensions_mass.inertia_yaw_Izz", "dimensions_mass.inertia_product_Ixz",
    };

    private static Dictionary<string, GarageBase> LoadBases(string path, string repoRoot)
    {
        using var doc = JsonDocument.Parse(File.ReadAllText(path));
        var result = new Dictionary<string, GarageBase>(StringComparer.Ordinal);
        foreach (var p in doc.RootElement.GetProperty("bases").EnumerateObject())
        {
            var e = p.Value;
            string db = Path.GetFullPath(Path.Combine(repoRoot, Req(e, "database", path)));
            string? tv = Str(e, "test_values") is { } t ? Path.GetFullPath(Path.Combine(repoRoot, t)) : null;
            using var baseDoc = JsonDocument.Parse(File.ReadAllText(db));
            string schema = baseDoc.RootElement.GetProperty("schema_version").GetString() ?? "?";
            string def = baseDoc.RootElement.TryGetProperty("vehicle", out var v) && Str(v, "definition_version") is { } dv ? dv : "?";
            string? minKey = null, minRule = null;
            GarageMode[] minModes = [];
            if (e.TryGetProperty("minimum_mass", out var mm) && mm.ValueKind == JsonValueKind.Object)
            {
                minKey = Req(mm, "key", path);
                minRule = Str(mm, "rule");
                minModes = mm.GetProperty("modes").EnumerateArray().Select(m => ParseMode(m.GetString()!)).ToArray();
            }
            result[p.Name] = new GarageBase(p.Name, Str(e, "title") ?? p.Name, db, tv,
                e.GetProperty("modes").EnumerateArray().Select(m => ParseMode(m.GetString()!)).ToArray(),
                minKey, minModes, minRule, schema, def, Str(e, "parts_of"));
        }
        foreach (var b in result.Values)
            if (b.PartsOf is { } p && (!result.TryGetValue(p, out var from) || from.PartsOf != null))
                throw new FormatException($"{path}: '{b.Id}' shares the parts of '{p}', which is not a base with parts of its own.");
        return result;
    }

    /// <summary>Parses a component (as an option of <paramref name="categoryId"/>) or a discrete setup option.</summary>
    private static GarageOption ParseOption(JsonElement o, string categoryId, string kind, int layer, string file,
        string? id = null, string? title = null, IReadOnlyList<string>? bases = null, IReadOnlyList<GarageMode>? modes = null,
        IReadOnlyList<string>? defaultOn = null, string? axle = null)
    {
        id ??= Req(o, "id", file);
        var entries = ReadEntries(o, "effects", file).Concat(ReadEntries(o, "entries", file)).ToArray();
        var meta = o.TryGetProperty("metadata", out var m) && m.ValueKind == JsonValueKind.Object
            ? m.EnumerateObject().ToDictionary(p => p.Name, p => p.Value.ValueKind == JsonValueKind.String ? p.Value.GetString()! : p.Value.GetRawText())
            : new Dictionary<string, string>();
        string? refBase = Str(o, "reference_base");
        var massItems = o.TryGetProperty("mass_items", out var mis) && mis.ValueKind == JsonValueKind.Array
            ? mis.EnumerateArray().Select(x => ParseMassItem(x, file)).ToArray() : [];
        var inputs = new List<ModelInput>();
        if (o.TryGetProperty("model_inputs", out var mi) && mi.ValueKind == JsonValueKind.Object)
            foreach (var p in mi.EnumerateObject())
            {
                if (p.Value.ValueKind == JsonValueKind.String) inputs.Add(new ModelInput(p.Name, p.Value.GetString(), double.NaN, "text", "VERIFIED", null, []));
                else inputs.Add(new ModelInput(p.Name, null, p.Value.GetProperty("value").GetDouble(), Req(p.Value, "unit", file), Req(p.Value, "status", file),
                    Str(p.Value, "ref"), p.Value.TryGetProperty("range", out var rg) ? rg.EnumerateArray().Select(y => y.GetDouble()).ToArray() : []));
            }
        EngineCurve? curve = null;
        string curveHash = "";
        if (o.TryGetProperty("engine_curve", out var ec) && ec.ValueKind == JsonValueKind.Object)
        {
            curve = PowertrainParts.ParseCurve(ec, file);
            inputs.Add(new ModelInput("engine_curve", curve.Kind, double.NaN, "table", Req(ec, "status", file), Req(ec, "ref", file), []));
            curveHash = string.Concat(curve.SpeedRadS.Zip(curve.Value, (w, y) => string.Create(CultureInfo.InvariantCulture, $"{w:R},{y:R};")));
        }
        var modelReq = StrList(o, "model_requirements");
        return new GarageOption(id, categoryId, title ?? Str(o, "title") ?? id, kind, Int(o, "layer", layer),
            bases ?? StrList(o, "bases"), modes ?? StrList(o, "modes").Select(ParseMode).ToArray(), defaultOn ?? StrList(o, "default_on"),
            refBase, entries, Str(o, "caveat"), meta, file, ContentHash(categoryId, id + curveHash, refBase, entries, massItems, inputs))
        {
            EngineCurve = curve,
            MassItems = massItems,
            ModelRequirements = modelReq,
            ModelInputs = inputs,
            Axle = axle,
        };
    }

    private static IEnumerable<OverlayEntry> ReadEntries(JsonElement o, string name, string file) =>
        o.TryGetProperty(name, out var es) && es.ValueKind == JsonValueKind.Array
            ? es.EnumerateArray().Select(x => new OverlayEntry(
                Req(x, "key", file), Req(x, "op", file), x.TryGetProperty("values", out var vs) ? vs[0].GetDouble() : x.GetProperty("value").GetDouble(),
                x.TryGetProperty("column", out var c) && c.ValueKind == JsonValueKind.Number ? c.GetInt32() : null,
                x.TryGetProperty("range", out var r) && r.ValueKind == JsonValueKind.Array ? r.EnumerateArray().Select(y => y.GetDouble()).ToArray() : [],
                Req(x, "unit", file), Req(x, "status", file), Str(x, "ref"), Str(x, "confidence"), Str(x, "notes"))
            { Values = x.TryGetProperty("values", out var l) ? l.EnumerateArray().Select(y => y.GetDouble()).ToArray() : null }).ToArray()
            : [];

    private static MassItem ParseMassItem(JsonElement x, string file)
    {
        double value = x.GetProperty("mass").GetDouble();
        string unit = Req(x, "mass_unit", file);
        if (Units.DimensionOf(unit, "mass") != Units.Dimension.Mass) throw new FormatException($"{file}: mass_unit '{unit}' is not a mass.");
        Vec3? pos = null;
        if (x.TryGetProperty("position", out var p) && p.ValueKind == JsonValueKind.Array)
        {
            string pu = Req(x, "position_unit", file);
            var v = p.EnumerateArray().Select(y => Units.ToSi(y.GetDouble(), pu, "position")).ToArray();
            if (v.Length != 3) throw new FormatException($"{file}: a position needs [x, y, z].");
            pos = new Vec3(v[0], v[1], v[2]);
        }
        string cls = Req(x, "mass_class", file);
        if (cls is not ("sprung" or "unsprung" or "rotating")) throw new FormatException($"{file}: mass_class '{cls}' (sprung | unsprung | rotating).");
        return new MassItem(Req(x, "name", file), Units.ToSi(value, unit, "mass"), value, unit, cls, Str(x, "corner"), pos,
            Req(x, "status", file), Str(x, "position_status") ?? "UNKNOWN", Str(x, "ref"),
            x.TryGetProperty("range", out var r) && r.ValueKind == JsonValueKind.Array ? r.EnumerateArray().Select(y => y.GetDouble()).ToArray() : [value, value],
            Str(x, "notes"));
    }

    /// <summary>ADR-033 content hash (unchanged for migrated content): mass items with an UNKNOWN position hash as the
    /// equivalent sim_total_mass entries they replaced; model inputs add lines only when present.</summary>
    private static string ContentHash(string cat, string id, string? refBase, IEnumerable<OverlayEntry> entries, IEnumerable<MassItem> mass, IEnumerable<ModelInput> inputs)
    {
        var sb = new StringBuilder();
        sb.Append(CultureInfo.InvariantCulture, $"{cat}|{id}|{refBase}\n");
        foreach (var e in entries.Concat(mass.Where(m => !m.PositionV.HasValue).Select(MassOnlyEntry)))
            sb.Append(CultureInfo.InvariantCulture, $"{e.Key}|{e.Op}|{e.Value:R}|{e.Column}|{e.Unit}\n");
        foreach (var m in inputs)
            sb.Append(CultureInfo.InvariantCulture, $"model|{m.Name}|{m.Text}|{m.Value:R}|{m.Unit}\n");
        return Sha256Hex(sb.ToString());
    }

    private static string CostText(JsonElement r)
    {
        if (!r.TryGetProperty("cost", out var c) || c.ValueKind != JsonValueKind.Object) return "UNKNOWN";
        string v = c.TryGetProperty("value", out var x) && x.ValueKind == JsonValueKind.Number ? x.GetRawText() : "?";
        return $"{v} {Str(c, "currency") ?? ""} [{Str(c, "status") ?? "UNKNOWN"}; {Str(c, "ref") ?? "no ref"}]".Trim();
    }

    private static string InstallText(JsonElement r) =>
        r.TryGetProperty("installation", out var i) && i.ValueKind == JsonValueKind.Object ? Str(i, "notes") ?? "" : "";

    private static string Sha256Hex(string s) => Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(s))).ToLowerInvariant();

    internal static GarageMode ParseMode(string s) => s switch
    {
        "cup" => GarageMode.Cup,
        "open" => GarageMode.Open,
        _ => throw new FormatException($"Unknown garage mode '{s}' (cup | open)."),
    };

    internal static string ModeName(GarageMode m) => m == GarageMode.Cup ? "cup" : "open";

    private static IEnumerable<string> SortedFiles(string dir) =>
        Directory.Exists(dir) ? Directory.GetFiles(dir, "*.json").OrderBy(f => f, StringComparer.Ordinal) : [];

    private static IEnumerable<string> SortedFilesRecursive(string dir) =>
        Directory.Exists(dir) ? Directory.GetFiles(dir, "*.json", SearchOption.AllDirectories).Select(f => f.Replace('\\', '/')).OrderBy(f => f, StringComparer.Ordinal) : [];

    private static string RelName(string file, string garageDir) => Path.GetRelativePath(garageDir, file).Replace('\\', '/');

    private static string? Str(JsonElement e, string name) =>
        e.TryGetProperty(name, out var v) && v.ValueKind == JsonValueKind.String ? v.GetString() : null;

    private static string Req(JsonElement e, string name, string file) =>
        Str(e, name) ?? throw new FormatException($"{file}: missing string '{name}'.");

    private static int Int(JsonElement e, string name, int fallback) =>
        e.TryGetProperty(name, out var v) && v.ValueKind == JsonValueKind.Number ? v.GetInt32() : fallback;

    private static string[] StrList(JsonElement e, string name) =>
        e.TryGetProperty(name, out var v) && v.ValueKind == JsonValueKind.Array ? v.EnumerateArray().Select(x => x.GetString()!).ToArray() : [];
}
