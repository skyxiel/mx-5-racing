using System;
using System.IO;
using System.Linq;
using System.Text.Json;

namespace Mx5.Sim.Race;

/// <summary>The pit lane as a path beside the lap: offsets from the centre line per lap sample, from the "pit" entry of a circuit's
/// file. Same numbers as pit_lane.gd uses for the player. Offsets are metres left of the centre line.</summary>
public sealed class PitPath(RaceLine line, double side, int from, double[] mid, double[] outer, double half, int wallFrom, int wallTo, double limitMs, double[] boxesM)
{
    /// <summary>A car turns into and out of its box over this distance. [m]</summary>
    public const double TurnM = 13;

    /// <summary>From a circuit's json; null when it has no pit lane.</summary>
    public static PitPath? Load(RaceLine line, string json)
    {
        using var doc = JsonDocument.Parse(File.ReadAllText(json));
        if (!doc.RootElement.TryGetProperty("pit", out var p)) return null;
        double[] A(string n) => [.. p.GetProperty(n).EnumerateArray().Select(e => e.GetDouble())];
        var wall = A("wall_i"); var boxes = A("boxes_s_m");
        return boxes.Length == 0 ? null : new PitPath(line, p.GetProperty("side").GetDouble(), p.GetProperty("from_i").GetInt32(), A("mid_m"), A("outer_m"),
            p.GetProperty("half_width_m").GetDouble(), (int)wall[0], (int)wall[1], p.GetProperty("limit_kph").GetDouble() / 3.6, boxes);
    }

    public int Count => mid.Length;
    public double Side => side;
    public double LimitMs => limitMs;
    public int Boxes => boxesM.Length;
    /// <summary>First and last lane sample where the speed limit counts.</summary>
    public int WallA { get; } = wallFrom - from;
    public int WallB { get; } = wallTo - from;
    public int EntryIndex => line.Mod(from);
    public double StepM => line.StepM;

    /// <summary>Lane sample beside lap sample i; negative = before the entry (nearest way round), Count or more = past the exit.</summary>
    public int At(int i)
    {
        int k = line.Mod(i - from);
        return k > (line.Count + mid.Length) / 2 ? k - line.Count : k;
    }

    public int BoxAt(int box) => Math.Clamp((int)Math.Round(boxesM[Math.Clamp(box, 0, boxesM.Length - 1)] / line.StepM) - from, 0, mid.Length - 1);

    /// <summary>Where a car on its way to (or from) the box at sample boxK drives.</summary>
    public double Offset(int k, int boxK)
    {
        k = Math.Clamp(k, 0, mid.Length - 1);
        double x = Math.Clamp(1 - Math.Abs(k - boxK) * line.StepM / TurnM, 0, 1), turn = x * x * (3 - 2 * x);
        double lane = mid[k], box = outer[k] - Math.Min(1.7, Math.Max(outer[k] - mid[k] - half, 2.6) * 0.5);
        return side * (lane + turn * (box - lane));
    }

    /// <summary>Metres from a point in the lane to the edge of the lane on the road's side, where the pit wall stands.</summary>
    public double WallGap(int k, double off) => side * off - (mid[Math.Clamp(k, 0, mid.Length - 1)] - half);

    /// <summary>Beside the road on the pit side, on the lane or its ramps.</summary>
    public bool Holds(int i, double off)
    {
        int k = At(i);
        if (k < 0 || k >= mid.Length) return false;
        double edge = side > 0 ? line.HalfL[line.Mod(i)] : line.HalfR[line.Mod(i)], a = off * side;
        return a > edge + 0.3 && a < outer[k] + 1.5;
    }

    /// <summary>Seconds a stop costs against driving past, with <paramref name="workS"/> of work.</summary>
    public double LossS(Func<int, double> planned, double workS)
    {
        double past = 0;
        for (int k = 0; k < Count; k++) past += line.StepM / Math.Max(planned(from + k), 5);
        return Count * line.StepM / limitMs - past + workS + 5;   // 5 s: braking to a stop and getting going (ASSUMED)
    }
}
