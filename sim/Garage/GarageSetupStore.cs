using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace Mx5.Sim.Garage;

/// <summary>A named setup as stored in the user's setups file.</summary>
public sealed record SavedSetup(string Name, GarageSelection Selection, string SetupIdWhenSaved);

/// <summary>
/// Named setups in a user file whose path the caller passes in (the game uses its user-data folder; the sim knows no paths).
/// Format <c>mx5-garage-setups/1</c>: { "format": ..., "setups": { name: { "base", "mode", "options", "setup_id" } } }.
/// Only the selection is stored, never car values, so a setup always rebuilds from the current data files;
/// <see cref="SavedSetup.SetupIdWhenSaved"/> lets the UI say when the data behind a setup has changed since it was saved.
/// </summary>
public static class GarageSetupStore
{
    public const string Format = "mx5-garage-setups/1";

    public static IReadOnlyList<SavedSetup> LoadAll(string path)
    {
        if (!File.Exists(path)) return [];
        var root = JsonNode.Parse(File.ReadAllText(path)) as JsonObject
                   ?? throw new FormatException($"{path}: not a JSON object.");
        if ((string?)root["format"] != Format)
            throw new FormatException($"{path}: format is '{(string?)root["format"]}', expected '{Format}'.");
        var list = new List<SavedSetup>();
        foreach (var (name, node) in root["setups"] as JsonObject ?? [])
        {
            if (node is not JsonObject s) throw new FormatException($"{path}: setup '{name}' is not an object.");
            var opts = (s["options"] as JsonObject ?? []).ToDictionary(kv => kv.Key, kv => (string)kv.Value!);
            list.Add(new SavedSetup(name,
                new GarageSelection((string?)s["base"] ?? throw new FormatException($"{path}: setup '{name}' has no base."),
                                    GarageService.ParseMode((string?)s["mode"] ?? ""), opts),
                (string?)s["setup_id"] ?? ""));
        }
        return list.OrderBy(s => s.Name, StringComparer.Ordinal).ToArray();
    }

    /// <summary>Adds or replaces <paramref name="name"/>. The selection must be legal (checked by <paramref name="garage"/>).</summary>
    public static SavedSetup Save(string path, string name, GarageSelection selection, GarageService garage)
    {
        if (string.IsNullOrWhiteSpace(name)) throw new ArgumentException("Setup name is empty.", nameof(name));
        var errors = garage.Check(selection);
        if (errors.Count > 0) throw new GarageRuleException(errors);
        string id = garage.SetupId(selection);
        var all = LoadAll(path).Where(s => s.Name != name).Append(new SavedSetup(name, selection, id));
        Write(path, all);
        return new SavedSetup(name, selection, id);
    }

    /// <summary>Removes <paramref name="name"/>; returns false if it was not there.</summary>
    public static bool Delete(string path, string name)
    {
        var all = LoadAll(path);
        if (all.All(s => s.Name != name)) return false;
        Write(path, all.Where(s => s.Name != name));
        return true;
    }

    private static void Write(string path, IEnumerable<SavedSetup> setups)
    {
        var obj = new JsonObject();
        foreach (var s in setups.OrderBy(s => s.Name, StringComparer.Ordinal))
        {
            var opts = new JsonObject();
            foreach (var (k, v) in s.Selection.Options) opts[k] = v;
            obj[s.Name] = new JsonObject
            {
                ["base"] = s.Selection.BaseId,
                ["mode"] = GarageService.ModeName(s.Selection.Mode),
                ["options"] = opts,
                ["setup_id"] = s.SetupIdWhenSaved,
            };
        }
        var root = new JsonObject { ["format"] = Format, ["setups"] = obj };
        string? dir = Path.GetDirectoryName(Path.GetFullPath(path));
        if (dir != null) Directory.CreateDirectory(dir);
        string tmp = path + ".tmp";
        File.WriteAllText(tmp, root.ToJsonString(new JsonSerializerOptions { WriteIndented = true }));
        if (File.Exists(path)) File.Copy(path, path + ".bak", overwrite: true);
        File.Move(tmp, path, overwrite: true);
    }
}
