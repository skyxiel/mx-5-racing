using System.Collections.Generic;
using System.Text.RegularExpressions;

namespace Mx5Launcher.Core;

public enum NoteKind { Heading, Bullet, Text }

public sealed class NoteLine
{
    public NoteKind Kind;
    /// <summary>Pieces of the line; every second one, starting with the second, is bold.</summary>
    public string[] Pieces = { };
}

/// <summary>Reads the little Markdown the changelog uses: headings, bullets, bold and links.</summary>
public static class ReleaseNotes
{
    public static IReadOnlyList<NoteLine> Read(string markdown)
    {
        var lines = new List<NoteLine>();
        foreach (string raw in markdown.Split('\n'))
        {
            string line = raw.Trim();
            if (line.Length == 0) continue;
            var kind = NoteKind.Text;
            if (line.StartsWith("#")) { kind = NoteKind.Heading; line = line.TrimStart('#').Trim(); }
            else if (line.StartsWith("- ") || line.StartsWith("* ")) { kind = NoteKind.Bullet; line = line.Substring(2).Trim(); }
            line = Regex.Replace(line, @"\[([^\]]+)\]\([^)]*\)", "$1").Replace("`", "");
            lines.Add(new NoteLine { Kind = kind, Pieces = Regex.Split(line, @"\*\*") });
        }
        return lines;
    }
}
