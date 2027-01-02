using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text.Json;

namespace Mx5.Sim.Parameters;

/// <summary>Raised when the model needs values that are UNKNOWN (null) in the database and no test value supplies them.</summary>
public sealed class MissingParametersException(IReadOnlyList<string> names)
    : Exception("The model needs these parameters, which are UNKNOWN in the database and have no explicitly marked test value: "
                + string.Join(", ", names) + " (ADR-018, PHYSICS_MODEL §4.3 'Checks').")
{
    public IReadOnlyList<string> Names { get; } = names;
}

/// <summary>One database entry as loaded (value still in its published unit).</summary>
public sealed record ParameterEntry(
    string Name, JsonElement Value, string Unit, string Status, string? Ref, bool IsTestValue, string? Basis)
{
    public bool IsNull => Value.ValueKind == JsonValueKind.Null;
}

/// <summary>
/// Read-only view of <c>config/vehicle/mx5_cup_2026.json</c> (the single source of truth, ADR-019),
/// plus an optional overlay of explicitly marked TEST VALUES that may only fill parameters the database
/// leaves UNKNOWN or does not hold yet (PHYSICS_MODEL §4.3 "Checks"). Conversions to SI happen here (B1).
/// </summary>
public sealed class ParameterDatabase
{
    public const string TestValueStatus = "TEST-VALUE";

    private readonly Dictionary<string, ParameterEntry> _entries = new(StringComparer.Ordinal);
    private readonly List<string> _missing = [];
    private readonly HashSet<string> _testValuesUsed = new(StringComparer.Ordinal);

    public string SchemaVersion { get; }
    public string SourcePath { get; }
    public string? TestValuePath { get; }

    /// <summary>Test values the model actually read (for the telemetry header and the report).</summary>
    public IReadOnlyCollection<string> TestValuesUsed => _testValuesUsed;

    private ParameterDatabase(string schema, string source, string? testPath)
    {
        SchemaVersion = schema;
        SourcePath = source;
        TestValuePath = testPath;
    }

    public static ParameterDatabase Load(string databasePath, string? testValuePath = null)
    {
        using var doc = JsonDocument.Parse(File.ReadAllText(databasePath));
        var root = doc.RootElement;
        var db = new ParameterDatabase(root.GetProperty("schema_version").GetString() ?? "?", databasePath, testValuePath);
        foreach (var group in root.GetProperty("parameters").EnumerateObject())
        {
            foreach (var p in group.Value.EnumerateObject())
            {
                string name = group.Name + "." + p.Name;
                var e = p.Value;
                string unit = e.GetProperty("unit").GetString() ?? "";
                string status = e.GetProperty("status").GetString() ?? "";
                string? reference = e.TryGetProperty("ref", out var r) && r.ValueKind == JsonValueKind.String ? r.GetString() : null;
                CheckUnit(name, unit);
                bool isNull = e.GetProperty("value").ValueKind == JsonValueKind.Null;
                if (isNull != (status == "UNKNOWN"))
                    throw new FormatException($"Parameter '{name}': status {status} but value is {(isNull ? "null" : "set")} (ADR-018).");
                db._entries[name] = new ParameterEntry(name, e.GetProperty("value").Clone(), unit, status, reference, false, null);
            }
        }
        if (testValuePath != null)
            db.ApplyTestValues(testValuePath);
        // Tyre model factors that are 1 by definition for the base tyre; a value in the file wins.
        foreach (string key in new[] { Tyres.TyreReference.LooseGripKey, Tyres.TyreReference.LoosePeakSlipKey })
            db._entries.TryAdd(key, new ParameterEntry(key, JsonSerializer.SerializeToElement(1.0), "none", "ASSUMED", null, false, "identity (model default)"));
        return db;
    }

    private void ApplyTestValues(string path)
    {
        using var doc = JsonDocument.Parse(File.ReadAllText(path));
        foreach (var p in doc.RootElement.GetProperty("values").EnumerateObject())
        {
            var e = p.Value;
            string status = e.GetProperty("status").GetString() ?? "";
            if (status != TestValueStatus)
                throw new FormatException($"Test value '{p.Name}' must have status \"{TestValueStatus}\".");
            if (_entries.TryGetValue(p.Name, out var existing) && !existing.IsNull)
                throw new FormatException($"Test value '{p.Name}' would override a database value ({existing.Status}); test values may only fill UNKNOWN or absent parameters.");
            string unit = e.GetProperty("unit").GetString() ?? "";
            CheckUnit(p.Name, unit);
            if (existing != null && Units.DimensionOf(unit, p.Name) != Units.DimensionOf(existing.Unit, p.Name))
                throw new FormatException($"Test value '{p.Name}': unit '{unit}' has a different dimension from the database's '{existing.Unit}'.");
            string basis = e.GetProperty("basis").GetString() ?? "";
            if (basis.Length == 0)
                throw new FormatException($"Test value '{p.Name}' has no 'basis'.");
            _entries[p.Name] = new ParameterEntry(p.Name, e.GetProperty("value").Clone(), unit, status, existing?.Ref, true, basis);
        }
    }

    private static void CheckUnit(string name, string unit)
    {
        if (unit.StartsWith("table[", StringComparison.Ordinal))
        {
            foreach (var u in TableUnits(unit, name))
                Units.DimensionOf(u, name);
        }
        else
        {
            Units.DimensionOf(unit, name);
        }
    }

    private static string[] TableUnits(string unit, string name)
    {
        if (!unit.EndsWith(']'))
            throw new FormatException($"Parameter '{name}': malformed table unit '{unit}'.");
        return unit["table[".Length..^1].Split(',').Select(s => s.Trim()).ToArray();
    }

    public bool Contains(string name) => _entries.ContainsKey(name);

    public ParameterEntry Entry(string name) =>
        _entries.TryGetValue(name, out var e) ? e : throw new KeyNotFoundException($"Parameter '{name}' is not in the database or test values.");

    /// <summary>Entry the model needs: null if UNKNOWN/absent (recorded as missing).</summary>
    private ParameterEntry? Need(string name)
    {
        if (!_entries.TryGetValue(name, out var e) || e.IsNull)
        {
            if (!_missing.Contains(name)) _missing.Add(name);
            return null;
        }
        if (e.IsTestValue) _testValuesUsed.Add(name);
        return e;
    }

    /// <summary>A scalar in SI. Returns NaN and records the name if missing; call <see cref="ThrowIfMissing"/> afterwards.</summary>
    public double Scalar(string name)
    {
        var e = Need(name);
        if (e == null) return double.NaN;
        if (e.Value.ValueKind != JsonValueKind.Number)
            throw new FormatException($"Parameter '{name}': expected a number.");
        return Units.ToSi(e.Value.GetDouble(), e.Unit, name);
    }

    /// <summary>A text the model reads: the name of a file or of a choice. Empty, and recorded, if missing.</summary>
    public string Text(string name) => Need(name)?.Value.GetString() ?? "";

    /// <summary>A list of numbers in SI.</summary>
    public double[] Vector(string name)
    {
        var e = Need(name);
        if (e == null) return [];
        return e.Value.EnumerateArray().Select(v => Units.ToSi(v.GetDouble(), e.Unit, name)).ToArray();
    }

    /// <summary>A list of rows of numbers, each converted with the same unit (e.g. tooth-count pairs).</summary>
    public double[][] Rows(string name)
    {
        var e = Need(name);
        if (e == null) return [];
        if (e.Unit.StartsWith("table[", StringComparison.Ordinal))
        {
            var units = TableUnits(e.Unit, name);
            return e.Value.EnumerateArray().Select(row =>
            {
                var cells = row.EnumerateArray().ToArray();
                if (cells.Length != units.Length)
                    throw new FormatException($"Parameter '{name}': table row has {cells.Length} cells, unit declares {units.Length}.");
                return cells.Select((c, i) => Units.ToSi(c.GetDouble(), units[i], name)).ToArray();
            }).ToArray();
        }
        return e.Value.EnumerateArray().Select(row => row.ValueKind == JsonValueKind.Array
            ? row.EnumerateArray().Select(c => Units.ToSi(c.GetDouble(), e.Unit, name)).ToArray()
            : [Units.ToSi(row.GetDouble(), e.Unit, name)]).ToArray();
    }

    /// <summary>
    /// Garage overlay layer (ADR-033 item 3): a fresh copy of this database with some entries replaced.
    /// The file on disk is never touched. Each replacement must name an existing, non-UNKNOWN entry, keep its unit,
    /// and carry a value; the TEST-VALUE rule (fill nulls only) is unaffected and stays the only way to fill an UNKNOWN.
    /// </summary>
    public ParameterDatabase WithOverrides(IEnumerable<ParameterEntry> overrides)
    {
        var db = new ParameterDatabase(SchemaVersion, SourcePath, TestValuePath);
        foreach (var kv in _entries) db._entries[kv.Key] = kv.Value;
        foreach (var e in overrides)
        {
            if (!_entries.TryGetValue(e.Name, out var old))
                throw new FormatException($"Garage overlay '{e.Name}': not in the base database.");
            if (old.IsNull)
                throw new FormatException($"Garage overlay '{e.Name}': the base value is UNKNOWN; an overlay may not fill it (ADR-018).");
            if (e.IsNull)
                throw new FormatException($"Garage overlay '{e.Name}': an overlay may not set a value to null.");
            if (e.Unit != old.Unit)
                throw new FormatException($"Garage overlay '{e.Name}': unit '{e.Unit}' differs from the base unit '{old.Unit}'.");
            db._entries[e.Name] = e;
        }
        return db;
    }

    /// <summary>Throws one exception naming every missing parameter recorded so far.</summary>
    public void ThrowIfMissing()
    {
        if (_missing.Count > 0) throw new MissingParametersException(_missing.ToArray());
    }

    /// <summary>The file that the text value <paramref name="name"/> names, such as <c>config/vehicle/suspension/mx5_nd.json</c>: looked for above this
    /// database's own folder, and then, for a copy kept elsewhere, above the program.</summary>
    public string FileNamedBy(string name)
    {
        string file = Text(name), own = Path.GetDirectoryName(Path.GetFullPath(SourcePath))!;
        try { return FindRepoFile(file, own); }
        catch (FileNotFoundException) { return FindRepoFile(file); }
    }

    /// <summary>Finds <c>config/vehicle/mx5_cup_2026.json</c> by walking up from <paramref name="start"/>.</summary>
    public static string FindRepoFile(string relativePath, string? start = null)
    {
        var dir = new DirectoryInfo(start ?? AppContext.BaseDirectory);
        while (dir != null)
        {
            string candidate = Path.Combine(dir.FullName, relativePath);
            if (File.Exists(candidate)) return candidate;
            dir = dir.Parent;
        }
        throw new FileNotFoundException($"Could not find '{relativePath}' above '{start ?? AppContext.BaseDirectory}'.");
    }
}
