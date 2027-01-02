using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;
using Godot;
using Mx5.Sim.Garage;
using Mx5.Sim.Parameters;
using GArray = Godot.Collections.Array;
using GDict = Godot.Collections.Dictionary;

namespace Mx5Racing;

/// <summary>What the Mods screen needs on top of the garage: parts with their state, setup, build files, figures and test drives.</summary>
public partial class GarageBridge
{
    /// <summary>MB §E categories in the order of the brief, with the player's names.</summary>
    private static readonly (string Id, string Title)[] Shelves =
    [
        ("engine", "Engine"), ("intake_exhaust", "Intake and exhaust"), ("ecu", "Engine computer"), ("cooling", "Cooling"), ("gearbox", "Gearbox and drive"),
        ("clutch", "Clutch"), ("differential", "Differential"), ("suspension", "Suspension"), ("steering", "Steering"), ("tyres", "Tyres"), ("wheels", "Wheels"),
        ("brakes", "Brakes"), ("aerodynamics", "Aerodynamics"), ("chassis", "Body"), ("weight_reduction", "Weight saving"), ("ballast", "Ballast"),
    ];

    private static readonly Dictionary<string, string> KeyNames = new()
    {
        ["tyre.mu_x_peak_nominal"] = "Grip, braking and traction", ["tyre.mu_y_peak_nominal"] = "Grip, cornering", ["tyre.slip_ratio_at_peak"] = "Wheel slip at best grip",
        ["tyre.slip_angle_at_peak"] = "Slip angle at best grip", ["suspension.spring_rate_front"] = "Front springs", ["suspension.spring_rate_rear"] = "Rear springs",
        ["suspension.arb_front_stiffness"] = "Front anti-roll bar", ["suspension.arb_rear_stiffness"] = "Rear anti-roll bar", ["tyre.wheel_spin_inertia"] = "Wheel inertia",
        ["engine.rev_limit"] = "Rev limit", ["engine.wot_torque_curve_4000_7500"] = "Torque, 4000 rpm and up", ["engine.wot_torque_curve_below_4000"] = "Torque, below 4000 rpm",
        ["transmission.gear_ratios_1st_to_6th"] = "Gear ratios", ["transmission.shift_time_up"] = "Upshift time", ["transmission.shift_time_down"] = "Downshift time",
        ["transmission.ring_and_pinion"] = "Final drive", ["transmission.clutch_torque_capacity"] = "Clutch torque limit", ["transmission.lsd_locking_coefficient_accel"] = "Lock on power",
        ["transmission.lsd_locking_coefficient_decel"] = "Lock off power", ["steering.mean_road_wheel_lock"] = "Steering lock", ["steering.max_wheel_angle_inner"] = "Inner wheel lock",
        ["steering.ackermann_fraction"] = "Ackermann", ["steering.steering_ratio"] = "Steering ratio", ["brakes.handbrake_torque_max_per_wheel"] = "Handbrake torque",
        ["dimensions_mass.sim_total_mass"] = "Total weight",
    };

    private static string Num(double v) => Math.Abs(v) >= 1000 ? v.ToString("F0", System.Globalization.CultureInfo.InvariantCulture) : v.ToString("0.####", System.Globalization.CultureInfo.InvariantCulture);

    /// <summary>The engineering lines of an option: name, value, range, tag and source.</summary>
    private static GArray DetailOf(GarageOption o)
    {
        var a = new GArray();
        void Add(string name, string value, string status, string? source, string? notes) =>
            a.Add(new GDict { ["name"] = name, ["value"] = value, ["status"] = status, ["ref"] = source ?? "", ["notes"] = notes ?? "", ["estimate"] = StatusTag.IsEstimate(status) });
        foreach (var e in o.Entries)
        {
            string unit = e.Unit == "none" ? "" : " " + e.Unit;
            string v = e.Op switch { "scale" => $"x {Num(e.Value)}", "add" => $"{(e.Value >= 0 ? "+" : "")}{Num(e.Value)}{unit}", _ => $"{Num(e.Value)}{unit}" };
            if (e.Range.Length == 2 && e.Range[0] != e.Range[1]) v += $"  (between {Num(e.Range[0])} and {Num(e.Range[1])})";
            Add(KeyNames.GetValueOrDefault(e.Key, e.Key), v, e.Status, e.Ref, e.Notes);
        }
        foreach (var m in o.MassItems)
            Add(m.Name, $"{(m.MassValue >= 0 ? "+" : "")}{Num(m.MassValue)} {m.MassUnit}{(m.PositionV is null ? ", position not known" : "")}", m.Status, m.Ref, m.Notes);
        foreach (var i in o.ModelInputs)
            Add(i.Name == "engine_curve" ? "Engine torque curve" : i.Name.Replace('_', ' '), i.Text is null ? $"{Num(i.Value)} {i.Unit}" : i.Name == "engine_curve" ? "replaced" : i.Text.Replace('_', ' '), i.Status, i.Ref, null);
        return a;
    }

    /// <summary>What the part does, in words. Older files only list parameter keys: those become names.</summary>
    private static string EffectText(GarageOption o, bool isDefault)
    {
        string t = o.Component?.PerformanceText ?? "";
        if (isDefault) return "";
        return t.StartsWith("Changes ") && o.Entries.Count > 0
            ? "Changes: " + string.Join(", ", o.Entries.Select(e => KeyNames.GetValueOrDefault(e.Key, e.Key).ToLowerInvariant()).Distinct()) + "." : t;
    }

    private static (string Status, bool Estimate) Evidence(GarageOption o)
    {
        string w = o.MassItems.Aggregate(o.ModelInputs.Aggregate(o.WeakestStatus, (s, m) => StatusTag.Weakest(s, m.Status)), (s, m) => StatusTag.Weakest(s, m.Status));
        return (w, StatusTag.IsEstimate(w));
    }

    /// <summary>All shelves: {id, title, changed, items: [{id, slot, slot_title, name, description, state, reasons, is_default, estimate, status, caveat, cost, install, effect, detail}]}.</summary>
    public GArray ModShelves(GDict sel)
    {
        var items = Svc.CatalogueFor(ToSelection(sel));
        var a = new GArray();
        foreach (var (id, title) in Shelves)
        {
            var list = new GArray(); bool changed = false;
            foreach (var i in items.Where(i => i.Slot.MbCategory == id))
            {
                var (status, estimate) = Evidence(i.Option);
                var c = i.Option.Component;
                changed |= i.State == "fitted" && !i.IsDefault;
                list.Add(new GDict
                {
                    ["id"] = i.Option.Id, ["slot"] = i.Slot.Id, ["slot_title"] = i.Slot.Title.Replace(" (road base)", ""), ["name"] = i.Option.Title,
                    ["description"] = c?.Description ?? "", ["state"] = i.State, ["reasons"] = new GArray(i.Reasons.Select(x => (Variant)x)), ["is_default"] = i.IsDefault,
                    ["estimate"] = estimate, ["status"] = status, ["caveat"] = i.Option.Caveat ?? "", ["cost"] = (c?.Cost ?? "").Contains("UNKNOWN") ? "" : (c?.Cost ?? "").Split(" [")[0], ["install"] = c?.Installation ?? "",
                    ["effect"] = EffectText(i.Option, i.IsDefault), ["detail"] = DetailOf(i.Option),
                });
            }
            a.Add(new GDict { ["id"] = id, ["title"] = title, ["changed"] = changed, ["items"] = list });
        }
        return a;
    }

    public GDict Fit(GDict sel, string slot, string option) => FromSelection(Svc.Fit(ToSelection(sel), slot, option));

    /// <summary>What the car model draws: {road, drop_front, drop_rear [m], parts: {slot: option id}}.</summary>
    public GDict Look(GDict sel)
    {
        var s = ToSelection(sel);
        var (parts, f, r) = Svc.LookOf(s);
        var d = new GDict();
        foreach (var (k, v) in parts) d[k] = v;
        return new GDict { ["car"] = s.BaseId.StartsWith("caterham") ? "seven" : s.BaseId.StartsWith("road") || s.BaseId.StartsWith("cup") ? "mx5" : s.BaseId, ["road"] = s.BaseId.StartsWith("road"), ["drop_front"] = f, ["drop_rear"] = r, ["parts"] = d,
            ["year"] = s.BaseId.StartsWith("road_nd1") ? 2016 : s.BaseId.StartsWith("road_nd3") ? 2024 : 2019 };      // year: which lamps and wheels the ND body shows
    }

    public GDict Preset(string id) => FromSelection(Svc.Preset(id).Selection);

    /// <summary>Id of the ready-made build with this title, or "".</summary>
    public string PresetId(string title) => Svc.Presets.FirstOrDefault(p => p.Title == title)?.Id ?? "";

    public GDict Unfit(GDict sel, string slot) => FromSelection(ToSelection(sel).Without(slot));

    public GDict WithMode(GDict sel, string mode)
    {
        var s = ToSelection(sel);
        return FromSelection(new GarageSelection(s.BaseId, Mode(mode), s.Options));
    }

    /// <summary>Settings the fitted parts allow: {id, title, value, options: [{id, title, is_default, allowed, estimate, caveat}]}.</summary>
    public GArray SetupRows(GDict sel)
    {
        var s = ToSelection(sel);
        var before = Svc.Check(s);
        var a = new GArray();
        foreach (var c in Svc.CategoriesFor(s).Where(c => c.IsSetup))
        {
            var opts = new GArray();
            foreach (var o in c.Options)
            {
                var errors = Svc.Check(Svc.Fit(s, c.Id, o.Id)).Except(before).ToArray();
                opts.Add(new GDict
                {
                    ["id"] = o.Id, ["title"] = o.Title, ["is_default"] = o.IsDefaultOn(s.BaseId), ["allowed"] = errors.Length == 0,
                    ["reason"] = string.Join(" ", errors.Select(Svc.Plain)), ["estimate"] = Evidence(o).Estimate, ["caveat"] = o.Caveat ?? "", ["detail"] = DetailOf(o),
                });
            }
            a.Add(new GDict { ["id"] = c.Id, ["title"] = c.Title, ["value"] = Svc.ActiveOption(s, c.Id)?.Id ?? "", ["options"] = opts });
        }
        return a;
    }

    /// <summary>{ok, errors (plain), warnings, setup_id, badge, estimates, changes} without the raw rule text.</summary>
    public GDict Status(GDict sel)
    {
        var s = ToSelection(sel);
        var errors = Svc.Check(s);
        var d = new GDict { ["ok"] = errors.Count == 0, ["errors"] = new GArray(errors.Select(Svc.Plain).Distinct().Select(x => (Variant)x)), ["warnings"] = new GArray() };
        if (errors.Count > 0) return d;
        var r = Svc.Apply(s);
        d["warnings"] = new GArray(r.Warnings.Select(x => (Variant)x));
        d["setup_id"] = r.SetupId; d["badge"] = r.Badge; d["estimates"] = r.Estimates.Count; d["changes"] = s.Options.Count;
        return d;
    }

    // --------------------------------------------------------------- build files

    /// <summary>Ready-made builds, then the player's: {name, preset, notes, selection, setup_id, changed, ok, error}.</summary>
    public GArray Builds()
    {
        var a = new GArray();
        foreach (var p in Svc.Presets)
            a.Add(new GDict { ["name"] = p.Title, ["preset"] = true, ["notes"] = p.Notes ?? "", ["selection"] = FromSelection(p.Selection), ["setup_id"] = SetupId(FromSelection(p.Selection)), ["changed"] = false, ["ok"] = true, ["error"] = "" });
        foreach (GDict s in SavedSetups())
        {
            var errors = Svc.Check(ToSelection((GDict)s["selection"]));
            a.Add(new GDict { ["name"] = s["name"], ["preset"] = false, ["notes"] = "", ["selection"] = s["selection"], ["setup_id"] = s["setup_id"], ["changed"] = s["changed"], ["ok"] = errors.Count == 0, ["error"] = string.Join(" ", errors.Select(Svc.Plain)) });
        }
        return a;
    }

    /// <summary>"" or why not. The new file entry is written before the old one goes.</summary>
    public string RenameBuild(string from, string to)
    {
        to = to.Trim();
        if (to == "") return "Type a name first.";
        try
        {
            var all = GarageSetupStore.LoadAll(SetupsPath);
            if (to != from && all.Any(s => s.Name == to)) return $"There is already a build called {to}.";
            var old = all.FirstOrDefault(s => s.Name == from);
            if (old is null) return "That build is gone.";
            string e = SaveSetup(to, FromSelection(old.Selection));
            if (e == "" && to != from) GarageSetupStore.Delete(SetupsPath, from);
            return e;
        }
        catch (Exception e) { return e.Message; }
    }

    public string FreeBuildName(string wanted)
    {
        var names = SavedSetups().Select(s => s.AsGodotDictionary()["name"].AsString()).Concat(Svc.Presets.Select(p => p.Title)).ToHashSet();
        string n = wanted; for (int i = 2; names.Contains(n); i++) n = $"{wanted} {i}";
        return n;
    }

    // ------------------------------------------------------------------ figures

    private static GArray Pack(IEnumerable<BuildFigure> f) => new(f.Select(x => (Variant)new GDict
        { ["id"] = x.Id, ["group"] = x.Group, ["label"] = x.Label, ["unit"] = x.Unit, ["decimals"] = x.Decimals, ["value"] = x.Value, ["better"] = x.Better }));

    /// <summary>Calculated figures of a build; empty when the build is refused.</summary>
    public GArray Figures(GDict sel)
    {
        try { return Pack(BuildAnalyzer.Quick(Svc.Apply(ToSelection(sel)).Spec)); } catch (GarageRuleException) { return []; }
    }

    /// <summary>{rpm, torque, power} for the plot; empty when the build is refused.</summary>
    public GDict EngineCurve(GDict sel)
    {
        try
        {
            var c = BuildAnalyzer.EngineCurveOf(Svc.Apply(ToSelection(sel)).Spec);
            return new GDict { ["rpm"] = c.Select(p => p.Rpm).ToArray(), ["torque"] = c.Select(p => p.Nm).ToArray(), ["power"] = c.Select(p => p.Bhp).ToArray() };
        }
        catch (GarageRuleException) { return []; }
    }

    // -------------------------------------------------------------- test drives

    private sealed class Run { public double Progress; public string Stage = ""; public string Error = ""; public IReadOnlyList<BuildFigure>? Result; public CancellationTokenSource Cancel = new(); }
    private static readonly Dictionary<string, Run> Runs = [];

    /// <summary>Starts the test drives of a build in the background (once per setup id). The car is built here; the worker touches no Godot object.</summary>
    public string StartTestDrive(GDict sel)
    {
        GarageResult r;
        try { r = Svc.Apply(ToSelection(sel)); } catch (GarageRuleException) { return ""; }
        if (Runs.TryGetValue(r.SetupId, out var old) && old.Error == "" && !old.Cancel.IsCancellationRequested) return r.SetupId;
        var run = Runs[r.SetupId] = new Run();
        var settings = SimSettings.LoadDefault(DataPaths.Root);
        Task.Run(() =>
        {
            try { run.Result = BuildAnalyzer.TestDrive(r.Spec, settings, (p, s) => { run.Progress = p; run.Stage = s; }, run.Cancel.Token); }
            catch (OperationCanceledException) { run.Error = "Stopped."; }
            catch (Exception e) { run.Error = e.Message; }
        });
        return r.SetupId;
    }

    public GDict TestDriveStatus(string setupId)
    {
        if (!Runs.TryGetValue(setupId, out var r)) return new GDict { ["state"] = "none" };
        if (r.Result is { } f) return new GDict { ["state"] = "done", ["figures"] = Pack(f) };
        return new GDict { ["state"] = r.Error != "" ? "failed" : "running", ["error"] = r.Error, ["progress"] = r.Progress, ["stage"] = r.Stage };
    }

    public void CancelTestDrives() { foreach (var r in Runs.Values.Where(r => r.Result is null)) r.Cancel.Cancel(); }

    public override void _ExitTree() => CancelTestDrives();
}
