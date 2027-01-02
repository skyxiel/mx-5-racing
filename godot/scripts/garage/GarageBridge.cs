using System;
using System.Collections.Generic;
using System.Linq;
using Godot;
using Mx5.Sim.Garage;
using GArray = Godot.Collections.Array;
using GDict = Godot.Collections.Dictionary;

namespace Mx5Racing;

/// <summary>
/// Godot-facing wrapper of the garage backend (<c>sim/Garage/</c>, docs/GARAGE.md) for the GDScript garage screen,
/// time-trial results and the drive scene. Display/selection only: every number comes from the garage data files
/// through <see cref="GarageService"/>; this class never holds car values of its own.
///
/// A selection crosses into GDScript as a Dictionary <c>{"base": id, "mode": "cup"|"open", "options": {category: option}}</c>.
/// Applying a selection builds a new <c>Vehicle</c> in the <see cref="SimVehicleAdapter"/> (<see cref="ApplyTo"/>).
/// </summary>
public partial class GarageBridge : Node
{
    private static GarageService? _service;
    public string LoadError { get; private set; } = "";
    /// <summary>The C# side's data folder, for the self-test (data_path.gd must agree).</summary>
    public string DataRoot => DataPaths.Root;
    public string SetupsPath => ProjectSettings.GlobalizePath(OS.GetCmdlineUserArgs().Any(a => a == "--selftest" || a.StartsWith("--mods-shots") || a.StartsWith("--ui-shots")) ? "user://garage_setups_selftest.json" : "user://garage_setups.json");

    private GarageService Svc => _service ?? throw new InvalidOperationException("GarageBridge.Load() not called or failed");

    /// <summary>Loads config/garage/ once per process (shared by every bridge). False + <see cref="LoadError"/> on failure.</summary>
    public bool Load()
    {
        if (_service != null) return true;
        try { _service = GarageService.LoadDefault(DataPaths.Root); return true; }
        catch (Exception e) { LoadError = e.Message; GD.PushError("GarageBridge: " + e.Message); return false; }
    }

    // ---------------------------------------------------------------- selections

    private static GarageMode Mode(string m) => m == "open" ? GarageMode.Open : GarageMode.Cup;
    private static string ModeName(GarageMode m) => m == GarageMode.Open ? "open" : "cup";

    public static GarageSelection ToSelection(GDict d)
    {
        var opts = new Dictionary<string, string>();
        if (d.TryGetValue("options", out var o))
            foreach (var (k, v) in o.AsGodotDictionary()) opts[k.AsString()] = v.AsString();
        return new GarageSelection(d.TryGetValue("base", out var b) ? b.AsString() : "cup_2026",
            Mode(d.TryGetValue("mode", out var m) ? m.AsString() : "cup"), opts);
    }

    public static GDict FromSelection(GarageSelection s)
    {
        var o = new GDict();
        foreach (var (k, v) in s.Options) o[k] = v;
        return new GDict { ["base"] = s.BaseId, ["mode"] = ModeName(s.Mode), ["options"] = o };
    }

    /// <summary>The base whose parts this one shares, or itself.</summary>
    public string PartsOf(string baseId) => Svc.Bases.FirstOrDefault(b => b.Id == baseId)?.PartsOf ?? baseId;

    public GDict DefaultSelection(string baseId, string mode) => FromSelection(Svc.DefaultSelection(baseId, Mode(mode)));

    // ------------------------------------------------------------------- catalogue

    public GArray Bases()
    {
        var a = new GArray();
        foreach (var b in Svc.Bases)
            a.Add(new GDict { ["id"] = b.Id, ["title"] = b.Title, ["modes"] = new GArray(b.Modes.Select(m => (Variant)ModeName(m))) });
        return a;
    }

    /// <summary>Categories offered for (base, mode), each with its options and every entry's value, range, status and RR id.</summary>
    public GArray Categories(string baseId, string mode)
    {
        var a = new GArray();
        foreach (var c in Svc.CategoriesFor(baseId, Mode(mode)))
        {
            var opts = new GArray();
            foreach (var o in c.Options)
            {
                var entries = new GArray();
                foreach (var e in o.Entries)
                    entries.Add(new GDict
                    {
                        ["key"] = e.Key, ["op"] = e.Op, ["value"] = e.Value, ["unit"] = e.Unit,
                        ["range"] = new GArray(e.Range.Select(x => (Variant)x)), ["status"] = e.Status,
                        ["ref"] = e.Ref ?? "", ["notes"] = e.Notes ?? "", ["estimate"] = StatusTag.IsEstimate(e.Status),
                    });
                opts.Add(new GDict
                {
                    ["id"] = o.Id, ["title"] = o.Title, ["is_default"] = o.IsDefaultOn(baseId),
                    ["weakest"] = o.WeakestStatus, ["estimate"] = o.HasEstimates, ["caveat"] = o.Caveat ?? "",
                    ["cup_legal"] = o.Modes.Contains(GarageMode.Cup), ["entries"] = entries,
                });
            }
            a.Add(new GDict { ["id"] = c.Id, ["title"] = c.Title, ["kind"] = c.Kind, ["options"] = opts });
        }
        return a;
    }

    /// <summary>Id of the option in force for a category (selected, or the base default).</summary>
    public string ActiveOption(GDict sel, string categoryId) => Svc.ActiveOption(ToSelection(sel), categoryId)?.Id ?? "";

    public GArray Presets()
    {
        var a = new GArray();
        foreach (var p in Svc.Presets)
            a.Add(new GDict { ["id"] = p.Id, ["title"] = p.Title, ["notes"] = p.Notes ?? "", ["selection"] = FromSelection(p.Selection) });
        return a;
    }

    // ---------------------------------------------------------------------- checks

    /// <summary>Legality reasons (empty = legal), one plain sentence each.</summary>
    public GArray Check(GDict sel) => new(Svc.Check(ToSelection(sel)).Select(s => (Variant)s));

    public string SetupId(GDict sel)
    {
        try { return Svc.SetupId(ToSelection(sel)); } catch (Exception e) { return "?" + e.Message; }
    }

    /// <summary>Everything the garage screen shows for a selection. "ok" false → "errors" lists why.</summary>
    public GDict Evaluate(GDict sel)
    {
        var s = ToSelection(sel);
        var errors = Svc.Check(s);
        var d = new GDict { ["ok"] = errors.Count == 0, ["errors"] = new GArray(errors.Select(x => (Variant)x)) };
        if (errors.Count > 0) return d;
        try
        {
            var r = Svc.Apply(s);
            d["setup_id"] = r.SetupId;
            d["badge"] = r.Badge;
            d["hud_flag"] = r.HudFlag;
            d["modified"] = r.IsModified;
            d["estimate_count"] = r.Estimates.Count;
            var est = new GArray();
            foreach (var e in r.Estimates)
                est.Add(new GDict { ["category"] = e.CategoryId, ["option"] = e.OptionId, ["title"] = e.Title, ["status"] = e.WeakestStatus, ["caveat"] = e.Caveat ?? "" });
            d["estimates"] = est;
            var ch = new GArray();
            foreach (var c in r.Changes)
                ch.Add(new GDict
                {
                    ["key"] = c.Key, ["unit"] = c.Unit, ["old"] = c.OldValue ?? double.NaN, ["new"] = c.NewValue ?? double.NaN,
                    ["status"] = c.ResultStatus, ["ref"] = c.Ref ?? "", ["category"] = c.CategoryId, ["option"] = c.OptionId,
                    ["range"] = new GArray(c.Range.Select(x => (Variant)x)), ["overlay_unit"] = c.OverlayUnit, ["op"] = c.Op,
                });
            d["changes"] = ch;
            d["manifest"] = new GArray(r.ManifestLines().Select(x => (Variant)x));
        }
        catch (GarageRuleException e) { d["ok"] = false; d["errors"] = new GArray(e.Reasons.Select(x => (Variant)x)); }
        catch (Exception e) { d["ok"] = false; d["errors"] = new GArray { e.Message }; }
        return d;
    }

    /// <summary>Builds the car for <paramref name="sel"/> and gives it to the adapter (new Vehicle; caller resets the car).
    /// Returns "" on success, else the reason.</summary>
    /// <summary>Tyres a car can take in a race stop (config/race/ai.json "race_tyres"): its own first, then the other kind.
    /// Per set: id "dry" or "wet", title, front, rear, and dry grip against the car's own tyres.</summary>
    public Godot.Collections.Array<GDict> TyreSets(GDict sel)
    {
        var a = new Godot.Collections.Array<GDict>();
        try
        {
            var own = ToSelection(sel);
            using var doc = System.Text.Json.JsonDocument.Parse(System.IO.File.ReadAllText(System.IO.Path.Combine(DataPaths.Root, "config/race/ai.json")));
            var pair = doc.RootElement.GetProperty("race_tyres").GetProperty(own.BaseId);
            string wet = pair.GetProperty("wet").GetString()!, dry = pair.GetProperty("dry").GetString()!;
            string front = Svc.ActiveOption(own, "tyre")!.Id, rear = Svc.ActiveOption(own, "tyre_rear")?.Id ?? front;
            var spec = Svc.Apply(own).Spec;
            GDict Row(string id, string title, string f, string r, double mf, double mr) => new() { ["id"] = id, ["title"] = title, ["front"] = Full(f), ["rear"] = Full(r), ["dry_front"] = mf, ["dry_rear"] = mr };
            bool onWet = front == wet;
            a.Add(Row(onWet ? "wet" : "dry", onWet ? "Rain tyres" : "Dry tyres", front, rear, 1, 1));
            string other = onWet ? dry : wet;
            if (other == front || !Svc.Check(own.Without("tyre_rear").With("tyre", other)).All(m => m.Length == 0)) return a;      // nothing else, or it needs other wheels
            var o = Svc.Apply(own.Without("tyre_rear").With("tyre", other)).Spec;
            a.Add(Row(onWet ? "dry" : "wet", onWet ? "Dry tyres" : "Rain tyres", other, other, o.Tyre.MuY0 / spec.Tyre.MuY0, (o.TyreRear ?? o.Tyre).MuY0 / (spec.TyreRear ?? spec.Tyre).MuY0));
        }
        catch (Exception e) { GD.PushWarning("GarageBridge: no other tyres for the race: " + e.Message); }
        return a;
        static string Full(string id) => id.StartsWith("tyres.") ? id : "tyres." + id;
    }

    public string ApplyTo(Node adapter, GDict sel)
    {
        if (adapter is not SimVehicleAdapter a) return "no sim adapter";
        try
        {
            var chosen = ToSelection(sel);
            var r = Svc.Apply(chosen);
            a.UseBody(Svc.Bases.First(b => b.Id == chosen.BaseId).DatabasePath);
            return a.UseSpec(r.Spec) ? "" : a.LoadError;
        }
        catch (GarageRuleException e) { return string.Join(" ", e.Reasons); }
        catch (Exception e) { return e.Message; }
    }

    // ---------------------------------------------------------------- named setups

    /// <summary>Saved setups: name, selection, setup id when saved, and "changed" when the data behind it has changed since.</summary>
    public GArray SavedSetups()
    {
        var a = new GArray();
        try
        {
            foreach (var s in GarageSetupStore.LoadAll(SetupsPath))
            {
                string now = "";
                try { now = Svc.SetupId(s.Selection); } catch (Exception) { now = "?"; }
                a.Add(new GDict { ["name"] = s.Name, ["selection"] = FromSelection(s.Selection), ["setup_id"] = s.SetupIdWhenSaved, ["changed"] = now != s.SetupIdWhenSaved });
            }
        }
        catch (Exception e) { GD.PushWarning("GarageBridge: setups file not read: " + e.Message); }
        return a;
    }

    /// <summary>"" on success, else why it was refused.</summary>
    public string SaveSetup(string name, GDict sel)
    {
        try { GarageSetupStore.Save(SetupsPath, name.Trim(), ToSelection(sel), Svc); return ""; }
        catch (GarageRuleException e) { return string.Join(" ", e.Reasons); }
        catch (Exception e) { return e.Message; }
    }

    public bool DeleteSetup(string name)
    {
        try { return GarageSetupStore.Delete(SetupsPath, name); } catch (Exception) { return false; }
    }

    /// <summary>Readable name for a setup id in the time-trial log: a saved setup or preset with that id, the base
    /// default ("Cup-spec"), or the id itself: then the car in use is not saved under any name.</summary>
    public string NameForSetupId(string id)
    {
        if (id == "" || id == "base") return "Cup race car (standard)";
        foreach (var b in Svc.Bases)
            foreach (var m in b.Modes)
                if (SetupId(FromSelection(Svc.DefaultSelection(b.Id, m))) == id) return ShortName(b) + " (standard)";
        try
        {
            foreach (var s in GarageSetupStore.LoadAll(SetupsPath))
                if (s.SetupIdWhenSaved == id) return s.Name;
        }
        catch (Exception) { }
        foreach (var p in Svc.Presets)
            if (SetupId(FromSelection(p.Selection)) == id) return p.Title;
        return id;
    }

    /// <summary>As NameForSetupId, for an id out of a log: the car alone when its data have changed since (they are part of the id).</summary>
    public string NameInRecords(string id)
    {
        string name = NameForSetupId(id);
        if (name != id) return name;
        foreach (var b in Svc.Bases)
            if (id.StartsWith(b.Id + "-", StringComparison.Ordinal)) return ShortName(b) + " (older data)";
        return id;
    }

    private static string ShortName(GarageBase b) => b.Id.StartsWith("road") && b.PartsOf is null ? "Road car" : b.Id.StartsWith("cup") ? "Cup race car" : b.Title;
}
