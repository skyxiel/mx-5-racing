using System;
using System.Linq;
using System.Text.RegularExpressions;

namespace Mx5Launcher.Core;

/// <summary>A version such as 0.2.0-alpha, ordered as semantic versioning says: 0.2.0-alpha &lt; 0.2.0-alpha.2 &lt; 0.2.0.</summary>
public sealed class GameVersion : IComparable<GameVersion>, IEquatable<GameVersion>
{
    // The same shape tools/release/package.py accepts.
    static readonly Regex Shape = new(@"^v?([0-9]{1,6})\.([0-9]{1,6})\.([0-9]{1,6})(?:-([0-9A-Za-z.]+))?$");

    readonly int[] _numbers;
    readonly string[] _pre;
    readonly string _text;

    GameVersion(int[] numbers, string pre)
    {
        _numbers = numbers;
        _pre = pre.Length == 0 ? Array.Empty<string>() : pre.Split('.');
        _text = string.Join(".", numbers) + (pre.Length == 0 ? "" : "-" + pre);
    }

    public static GameVersion? TryParse(string? text)
    {
        var m = Shape.Match(text?.Trim() ?? "");
        if (!m.Success) return null;
        return new GameVersion(new[] { 1, 2, 3 }.Select(i => int.Parse(m.Groups[i].Value)).ToArray(), m.Groups[4].Value);
    }

    public int CompareTo(GameVersion? other)
    {
        if (other is null) return 1;
        for (int i = 0; i < 3; i++)
            if (_numbers[i] != other._numbers[i]) return _numbers[i].CompareTo(other._numbers[i]);
        if (_pre.Length == 0 || other._pre.Length == 0) return other._pre.Length.CompareTo(_pre.Length);
        for (int i = 0; i < Math.Min(_pre.Length, other._pre.Length); i++)
        {
            bool aNumber = int.TryParse(_pre[i], out int a), bNumber = int.TryParse(other._pre[i], out int b);
            int c = aNumber && bNumber ? a.CompareTo(b)
                : aNumber != bNumber ? (aNumber ? -1 : 1)
                : string.CompareOrdinal(_pre[i], other._pre[i]);
            if (c != 0) return c;
        }
        return _pre.Length.CompareTo(other._pre.Length);
    }

    public static bool operator >(GameVersion a, GameVersion b) => a.CompareTo(b) > 0;
    public static bool operator <(GameVersion a, GameVersion b) => a.CompareTo(b) < 0;
    public bool Equals(GameVersion? other) => other is not null && CompareTo(other) == 0;
    public override bool Equals(object? obj) => Equals(obj as GameVersion);
    public override int GetHashCode() => _text.GetHashCode();
    public override string ToString() => _text;
}
