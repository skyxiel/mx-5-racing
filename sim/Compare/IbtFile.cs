using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text;

namespace Mx5.Sim.Compare;

/// <summary>
/// Reads an iRacing telemetry recording (.ibt), which the driver makes with Alt+L. Layout as in the public irsdk header:
/// main header (112 bytes), disk header (32), variable headers (144 each), session text (YAML), then one fixed-size row per
/// sample. Only reads; nothing of iRacing's own files is used.
/// </summary>
public sealed class IbtFile
{
    private const int MainHeader = 112, VarHeader = 144;
    private static readonly int[] TypeSize = [1, 1, 4, 4, 4, 8];   // char, bool, int, bit field, float, double

    private sealed record Var(int Type, int Offset);

    private readonly Dictionary<string, Var> _vars = new(StringComparer.Ordinal);
    private readonly string _path;
    private readonly int _rowBytes;
    private readonly long _rowsAt;

    public int TickRateHz { get; }
    public int Rows { get; }
    public string SessionText { get; }
    public string Car => Text("CarScreenName");
    public string Track => Text("TrackDisplayName");
    public bool Has(string variable) => _vars.ContainsKey(variable);

    public IbtFile(string path)
    {
        _path = path;
        using var f = File.Open(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite);
        var h = Read(f, 0, MainHeader);
        int I(int at) => BitConverter.ToInt32(h, at);
        TickRateHz = I(8);
        int textLen = I(16), textAt = I(20), nVars = I(24), varsAt = I(28);
        _rowBytes = I(36);
        _rowsAt = I(52);
        if (I(0) is < 1 or > 10 || TickRateHz is < 1 or > 1000 || nVars is < 1 or > 5000 || _rowBytes is < 1 or > 1 << 20 || textLen is < 0 or > 1 << 24 || _rowsAt < MainHeader)
            throw new FormatException("This is not an iRacing recording.");
        var v = Read(f, varsAt, nVars * VarHeader);
        for (int i = 0; i < nVars; i++)
        {
            int at = i * VarHeader, type = BitConverter.ToInt32(v, at), offset = BitConverter.ToInt32(v, at + 4);
            if (type < 0 || type >= TypeSize.Length || offset < 0 || offset + TypeSize[type] > _rowBytes) continue;
            _vars[Encoding.Latin1.GetString(v, at + 16, 32).TrimEnd('\0')] = new Var(type, offset);
        }
        SessionText = Encoding.Latin1.GetString(Read(f, textAt, textLen)).TrimEnd('\0');
        // The row count in the disk header is missing when the recording was cut off, so count the rows themselves.
        Rows = (int)Math.Max(0, (f.Length - _rowsAt) / _rowBytes);
    }

    private static byte[] Read(Stream f, long at, int n)
    {
        if (at < 0 || n < 0 || at + n > f.Length) throw new FormatException("The recording is incomplete.");
        var b = new byte[n];
        f.Position = at;
        f.ReadExactly(b);
        return b;
    }

    /// <summary>The named channels, one array each (first element of array channels); NaN throughout when the file lacks one.</summary>
    public double[][] Channels(params string[] names)
    {
        var vars = names.Select(n => _vars.GetValueOrDefault(n)).ToArray();
        var res = names.Select(_ => new double[Rows]).ToArray();
        using var f = new BufferedStream(File.Open(_path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite), 1 << 20);
        f.Position = _rowsAt;
        var row = new byte[_rowBytes];
        for (int k = 0; k < Rows; k++)
        {
            f.ReadExactly(row);
            for (int j = 0; j < vars.Length; j++)
                res[j][k] = vars[j] is not { } v ? double.NaN : v.Type switch
                {
                    0 or 1 => row[v.Offset],
                    2 or 3 => BitConverter.ToInt32(row, v.Offset),
                    4 => BitConverter.ToSingle(row, v.Offset),
                    _ => BitConverter.ToDouble(row, v.Offset),
                };
        }
        return res;
    }

    /// <summary>
    /// First value of a key in the session text, or "". For the driver's own car this is right in test drives; with others on
    /// track the entry of DriverCarIdx is used.
    /// </summary>
    public string Text(string key)
    {
        int from = 0;
        if (key.StartsWith("Car", StringComparison.Ordinal) && Value("DriverCarIdx", 0) is var idx && idx != "")
            from = Math.Max(0, SessionText.IndexOf($"- CarIdx: {idx}\n", StringComparison.Ordinal));
        return Value(key, from);
    }

    public double Number(string key) => Leading(Text(key));

    private string Value(string key, int from)
    {
        foreach (var line in SessionText[from..].Split('\n'))
        {
            var t = line.TrimStart(' ', '-');
            if (t.StartsWith(key + ":", StringComparison.Ordinal)) return t[(key.Length + 1)..].Trim().Trim('"');
        }
        return "";
    }

    /// <summary>Corner weights of the setup in newtons, in the order LF, LR, RF, RR as iRacing lists them; empty when not given.</summary>
    public double[] CornerWeightsN()
    {
        var res = new Dictionary<string, double>();
        string corner = "";
        int at = SessionText.IndexOf("\nCarSetup:", StringComparison.Ordinal);
        if (at < 0) return [];
        foreach (var line in SessionText[at..].Split('\n'))
        {
            var t = line.Trim();
            if (t.EndsWith(':')) corner = t[..^1];
            else if (t.StartsWith("CornerWeight:", StringComparison.Ordinal))
            {
                double v = Leading(t[13..].Trim());
                res[corner] = t.EndsWith("lbs", StringComparison.OrdinalIgnoreCase) ? v * Units.LbToKg * Units.StandardGravity : v;
            }
        }
        string[] order = ["LeftFront", "LeftRear", "RightFront", "RightRear"];
        return order.All(res.ContainsKey) ? order.Select(o => res[o]).ToArray() : [];
    }

    private static double Leading(string s)
    {
        int n = 0;
        while (n < s.Length && (char.IsAsciiDigit(s[n]) || s[n] is '.' or '-' or '+')) n++;
        return double.TryParse(s[..n], NumberStyles.Float, CultureInfo.InvariantCulture, out double v) ? v : double.NaN;
    }
}
