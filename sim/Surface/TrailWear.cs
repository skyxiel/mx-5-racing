using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Text.Json;
using Mx5.Sim.Parameters;

namespace Mx5.Sim.Surface;

/// <summary>What wear does under one contact point: a factor on peak grip, a height offset (≤ 0 in a rut) and its slopes.</summary>
public readonly record struct WearSample(double MuFactor, double HeightM, double Dx, double Dy);

/// <summary>Numbers of the wear model (<c>config/sim/surfaces.json</c>, "trail_wear"; RR-241, all ASSUMED). SI units.</summary>
public sealed record TrailWearParams(string Surface, double GripVariation, double PatchMinM, double PatchMaxM,
    double RutDepthM, double RutOffsetM, double RutSigmaM, double PackedGrip, double LooseGrip, double EndFadeM)
{
    public static TrailWearParams LoadDefault(string? start = null) =>
        Load(ParameterDatabase.FindRepoFile(Path.Combine("config", "sim", "surfaces.json"), start));

    public static TrailWearParams Load(string path)
    {
        using var doc = JsonDocument.Parse(File.ReadAllText(path));
        var w = doc.RootElement.GetProperty("trail_wear");
        double V(string k) => w.GetProperty(k).GetProperty("value").GetDouble();
        var p = new TrailWearParams(w.GetProperty("surface").GetString()!, V("grip_variation"), V("patch_length_min"), V("patch_length_max"),
            V("rut_depth"), V("rut_offset"), V("rut_sigma"), V("packed_grip"), V("loose_grip"), V("end_fade"));
        if (!(p.GripVariation is >= 0 and < 0.5) || !(p.PatchMinM > 0 && p.PatchMaxM >= p.PatchMinM) || !(p.RutDepthM is >= 0 and < 0.15)
            || !(p.RutOffsetM > 0 && p.RutSigmaM > 0 && p.RutOffsetM > 3 * p.RutSigmaM) || !(p.PackedGrip is >= 0 and < 0.5)
            || !(p.LooseGrip is >= 0 and < 0.5) || !(p.EndFadeM > 0))
            throw new InvalidDataException("trail_wear: value out of range");
        return p;
    }

    /// <summary>Lowest and highest grip factor the model can give (the tyre curve is checked at both).</summary>
    public (double Lo, double Hi) MuRange => (1 - GripVariation - LooseGrip, 1 + GripVariation + PackedGrip);
}

/// <summary>
/// Worn dirt trails (PHYSICS_MODEL §4.6.7): two wheel ruts either side of each trail's centre line, packed hard along
/// the bottom with looser stuff beside them, and patches of better and worse grip along the way. A smooth function of position
/// alone: same place, same ground, every run. It acts only where the surface map says "dirt" (the caller weights it by the
/// dirt share), so asphalt, concrete, gravel and grass never see it.
/// </summary>
public sealed class TrailWear
{
    private const double CellM = 8.0;
    private readonly record struct Seg(double X0, double Y0, double X1, double Y1, double S0, double S1, double Total);

    private readonly List<Seg> _segs = [];
    private readonly Dictionary<(int, int), List<int>> _cells = [];
    private readonly Roughness _grip, _depth;
    private readonly double _reach;
    public TrailWearParams P { get; }
    public int SegmentCount => _segs.Count;

    public TrailWear(TrailWearParams p, IEnumerable<IReadOnlyList<(double X, double Y)>> trails)
    {
        P = p;
        // Unit-variance waves over the patch lengths; the two seeds only make the patterns differ.
        _grip = new Roughness(1.0, p.PatchMinM, p.PatchMaxM, seed: 3);
        _depth = new Roughness(1.0, p.PatchMinM, p.PatchMaxM, seed: 6);
        _reach = p.RutOffsetM + 4 * p.RutSigmaM;
        foreach (var t in trails)
        {
            double total = 0;
            for (int i = 1; i < t.Count; i++) total += Math.Sqrt(Sq(t[i].X - t[i - 1].X) + Sq(t[i].Y - t[i - 1].Y));
            double s = 0;
            for (int i = 1; i < t.Count; i++)
            {
                double l = Math.Sqrt(Sq(t[i].X - t[i - 1].X) + Sq(t[i].Y - t[i - 1].Y));
                if (l < 1e-6) continue;
                Insert(new Seg(t[i - 1].X, t[i - 1].Y, t[i].X, t[i].Y, s, s + l, total));
                s += l;
            }
        }
    }

    private static double Sq(double v) => v * v;

    private void Insert(Seg g)
    {
        int id = _segs.Count;
        _segs.Add(g);
        for (int i = Cell(Math.Min(g.X0, g.X1) - _reach); i <= Cell(Math.Max(g.X0, g.X1) + _reach); i++)
            for (int j = Cell(Math.Min(g.Y0, g.Y1) - _reach); j <= Cell(Math.Max(g.Y0, g.Y1) + _reach); j++)
            {
                if (!_cells.TryGetValue((i, j), out var l)) _cells[(i, j)] = l = [];
                l.Add(id);
            }
    }

    private static int Cell(double v) => (int)Math.Floor(v / CellM);

    /// <summary>Wear at (x, y) [m, ISO earth frame], as if the ground there were all dirt.</summary>
    public WearSample At(double x, double y)
    {
        double patch = Math.Tanh(_grip.Eval(x, y).H);
        var (rut, dx, dy) = Rut(x, y);
        double mu = 1 + P.GripVariation * patch + P.PackedGrip * rut - P.LooseGrip * (1 - rut);
        return new WearSample(mu, -P.RutDepthM * rut, -P.RutDepthM * dx, -P.RutDepthM * dy);
    }

    /// <summary>How rutted (x, y) is, 0..1, and its slopes [1/m]: 1 = bottom of the deepest rut.</summary>
    public (double R, double Dx, double Dy) Rut(double x, double y)
    {
        if (!_cells.TryGetValue((Cell(x), Cell(y)), out var near)) return default;
        double best = _reach * _reach, bx = 0, by = 0, bs = 0, bt = 0;
        bool found = false;
        foreach (int id in near)
        {
            var g = _segs[id];
            double ex = g.X1 - g.X0, ey = g.Y1 - g.Y0;
            double u = Math.Clamp(((x - g.X0) * ex + (y - g.Y0) * ey) / (ex * ex + ey * ey), 0, 1);
            double qx = g.X0 + u * ex, qy = g.Y0 + u * ey, d2 = Sq(x - qx) + Sq(y - qy);
            if (d2 >= best) continue;
            best = d2; bx = qx; by = qy; bs = g.S0 + u * (g.S1 - g.S0); bt = g.Total; found = true;
        }
        if (!found) return default;
        double d = Math.Sqrt(best);
        double ends = Smooth(Math.Min(bs, bt - bs) / P.EndFadeM);       // ruts fade out where trails meet
        if (ends <= 0) return default;
        double z = (d - P.RutOffsetM) / P.RutSigmaM, bump = Math.Exp(-0.5 * z * z);
        // Depth changes along the trail between a quarter and all of rut_depth.
        var (h, hx, hy) = _depth.Eval(x, y);
        double th = Math.Tanh(h), deep = 0.625 + 0.375 * th, dDeep = 0.375 * (1 - th * th);
        double side = d > 1e-9 ? -z / P.RutSigmaM * bump * deep * ends / d : 0;
        // The end fade's own slope (under 0.4 % of the depth per cm) is left out of the gradient.
        return (bump * deep * ends, side * (x - bx) + bump * ends * dDeep * hx, side * (y - by) + bump * ends * dDeep * hy);
    }

    private static double Smooth(double t) { t = Math.Clamp(t, 0, 1); return t * t * (3 - 2 * t); }

    /// <summary>The trails of a road network file (road_id, x_m, y_m, surface columns): every road of the worn surface.</summary>
    public static TrailWear FromRoads(string roadsCsv, TrailWearParams p)
    {
        using var rd = new StreamReader(roadsCsv);
        var head = (rd.ReadLine() ?? "").Trim().Split(',');
        int iId = Array.IndexOf(head, "road_id"), iX = Array.IndexOf(head, "x_m"), iY = Array.IndexOf(head, "y_m"), iF = Array.IndexOf(head, "surface");
        if (iId < 0 || iX < 0 || iY < 0 || iF < 0) throw new InvalidDataException($"{roadsCsv}: not a road network file");
        var byId = new Dictionary<string, List<(double, double)>>();
        var order = new List<string>();
        for (string? line = rd.ReadLine(); line != null; line = rd.ReadLine())
        {
            var c = line.Trim().Split(',');
            if (c.Length <= iF || c[iF] != p.Surface) continue;
            if (!byId.TryGetValue(c[iId], out var l)) { byId[c[iId]] = l = []; order.Add(c[iId]); }
            l.Add((double.Parse(c[iX], CultureInfo.InvariantCulture), double.Parse(c[iY], CultureInfo.InvariantCulture)));
        }
        return new TrailWear(p, order.ConvertAll(id => (IReadOnlyList<(double, double)>)byId[id]));
    }
}
