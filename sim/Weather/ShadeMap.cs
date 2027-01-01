using System;
using System.Collections.Generic;

namespace Mx5.Sim.Weather;

/// <summary>
/// What keeps the sun off the road: crowns of trees (upright cylinders), buildings and roofs (outlines with a top). Hills are left
/// out. ISO earth frame. A query walks from the place towards the sun through a grid, so its cost does not grow with the map.
/// </summary>
public sealed class ShadeMap
{
    private const double CellM = 16, FarM = 130;
    private readonly record struct Crown(double X, double Y, double R, double From, double Top);
    private sealed record Block((double X, double Y)[] P, double Top);
    private readonly List<Crown> _crowns = [];
    private readonly List<Block> _blocks = [];
    private readonly Dictionary<(int, int), List<int>> _cells = [];           // crown k as k, block k as -1 - k
    private readonly List<int> _done = [];

    public int Count => _crowns.Count + _blocks.Count;

    public void AddCrown(double x, double y, double radius, double fromZ, double topZ)
    {
        _crowns.Add(new(x, y, radius, fromZ, topZ));
        Enter(_crowns.Count - 1, x - radius, y - radius, x + radius, y + radius);
    }

    /// <summary>A building, or a roof over a road: its outline and the height of its top.</summary>
    public void AddBlock((double X, double Y)[] outline, double topZ)
    {
        if (outline.Length < 3) return;
        double x0 = double.MaxValue, y0 = x0, x1 = -x0, y1 = -x0;
        foreach (var (x, y) in outline) { x0 = Math.Min(x0, x); y0 = Math.Min(y0, y); x1 = Math.Max(x1, x); y1 = Math.Max(y1, y); }
        _blocks.Add(new(outline, topZ));
        Enter(-_blocks.Count, x0, y0, x1, y1);
    }

    private static int Cell(double v) => (int)Math.Floor(v / CellM);

    private void Enter(int id, double x0, double y0, double x1, double y1)
    {
        for (int i = Cell(x0); i <= Cell(x1); i++)
            for (int j = Cell(y0); j <= Cell(y1); j++)
            {
                if (!_cells.TryGetValue((i, j), out var l)) _cells[(i, j)] = l = [];
                l.Add(id);
            }
    }

    /// <summary>Share of the direct sun that gets through to (x, y, z): 1 = open, 0 = behind a building, a tree in between.</summary>
    public double Through(double x, double y, double z, in Vec3 toSun, double tree)
    {
        double flat = Math.Sqrt(toSun.X * toSun.X + toSun.Y * toSun.Y), ux = flat < 1e-9 ? 1 : toSun.X / flat, uy = flat < 1e-9 ? 0 : toSun.Y / flat;
        double rise = toSun.Z / Math.Max(flat, 1e-9), through = 1;
        _done.Clear();
        // Every cell the line crosses, in order.
        int i = Cell(x), j = Cell(y), di = ux > 0 ? 1 : -1, dj = uy > 0 ? 1 : -1;
        double stepI = Math.Abs(ux) < 1e-12 ? double.MaxValue : CellM / Math.Abs(ux), stepJ = Math.Abs(uy) < 1e-12 ? double.MaxValue : CellM / Math.Abs(uy);
        double nextI = stepI == double.MaxValue ? stepI : ((i + (di > 0 ? 1 : 0)) * CellM - x) / ux, nextJ = stepJ == double.MaxValue ? stepJ : ((j + (dj > 0 ? 1 : 0)) * CellM - y) / uy;
        for (double at = 0; at <= FarM;)
        {
            if (_cells.TryGetValue((i, j), out var here))
                foreach (int id in here)
                {
                    if (_done.Contains(id)) continue;
                    _done.Add(id);
                    if (id < 0) { if (Blocked(_blocks[-1 - id], x, y, z, ux, uy, rise)) return 0; }
                    else if (Crossed(_crowns[id], x, y, z, ux, uy, rise)) { through *= tree; if (through < 0.02) return 0; }
                }
            if (nextI < nextJ) { at = nextI; nextI += stepI; i += di; } else { at = nextJ; nextJ += stepJ; j += dj; }
        }
        return through;
    }

    private static bool Crossed(in Crown c, double x, double y, double z, double ux, double uy, double rise)
    {
        double dx = c.X - x, dy = c.Y - y, along = dx * ux + dy * uy, aside = dx * uy - dy * ux, half = c.R * c.R - aside * aside;
        if (half <= 0) return false;
        half = Math.Sqrt(half);
        if (along + half < 0) return false;
        double low = z + Math.Max(along - half, 0) * rise, high = z + (along + half) * rise;
        return low < c.Top && high > c.From;
    }

    private static bool Blocked(Block b, double x, double y, double z, double ux, double uy, double rise)
    {
        bool inside = false;
        double near = double.MaxValue;
        for (int k = 0, l = b.P.Length - 1; k < b.P.Length; l = k++)
        {
            // Edge in the frame of the line: along it and beside it.
            double ax = b.P[l].X - x, ay = b.P[l].Y - y, bx = b.P[k].X - x, by = b.P[k].Y - y;
            double s0 = ay * ux - ax * uy, s1 = by * ux - bx * uy;
            if (s0 > 0 == s1 > 0) continue;
            double a0 = ax * ux + ay * uy, a1 = bx * ux + by * uy, at = a0 + (a1 - a0) * s0 / (s0 - s1);
            if (at > 0) { inside = !inside; near = Math.Min(near, at); }
        }
        return inside ? z < b.Top : near < FarM && z + near * rise < b.Top;
    }
}
