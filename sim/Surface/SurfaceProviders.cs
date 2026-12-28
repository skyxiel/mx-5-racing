using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Text.Json;
using Mx5.Sim.Road;

namespace Mx5.Sim.Surface;

/// <summary>
/// Which surface is under a point (PHYSICS_MODEL §4.6.5). Implementations are pure functions of (x, y) and the
/// ground sample already found there (so a road-based provider can reuse its station s and lateral offset e).
/// Boundaries must be blended (weights continuous in x, y) so tyre forces never jump.
/// </summary>
public interface ISurfaceProvider
{
    SurfaceMix Sample(double x, double y, in GroundSample ground);
}

/// <summary>One surface everywhere (tests, headless scenarios, a flat test pad).</summary>
public sealed class UniformSurfaceProvider(int id) : ISurfaceProvider
{
    public int Id { get; } = id;
    public SurfaceMix Sample(double x, double y, in GroundSample ground) => SurfaceMix.Pure(Id);
}

/// <summary>
/// Surface map on a regular grid (ISO earth frame): cell (i, j) covers x ∈ [x0 + i·c, x0 + (i+1)·c),
/// y ∈ [y0 + j·c, y0 + (j+1)·c). Weights are bilinear between cell centres, so a boundary between two cells is
/// blended over one cell width. Outside the grid: <see cref="OutsideId"/>.
/// </summary>
public sealed class GridSurfaceProvider : ISurfaceProvider
{
    private readonly byte[] _ids; // row-major, j * Nx + i, values are SurfaceTable indices
    public double X0 { get; }
    public double Y0 { get; }
    public double CellM { get; }
    public int Nx { get; }
    public int Ny { get; }
    public int OutsideId { get; }

    public GridSurfaceProvider(double x0, double y0, double cellM, int nx, int ny, byte[] ids, int outsideId = 0)
    {
        if (!(cellM > 0) || nx < 1 || ny < 1 || ids.Length != nx * ny) throw new ArgumentException("bad grid");
        X0 = x0; Y0 = y0; CellM = cellM; Nx = nx; Ny = ny; _ids = ids; OutsideId = outsideId;
    }

    private int At(int i, int j) => i < 0 || j < 0 || i >= Nx || j >= Ny ? OutsideId : _ids[j * Nx + i];

    public SurfaceMix Sample(double x, double y, in GroundSample ground)
    {
        double u = (x - X0) / CellM - 0.5, v = (y - Y0) / CellM - 0.5; // cell-centre coordinates
        int i = (int)Math.Floor(u), j = (int)Math.Floor(v);
        double fu = u - i, fv = v - j;
        int a = At(i, j), b = At(i + 1, j), c = At(i, j + 1), d = At(i + 1, j + 1);
        if (a == b && a == c && a == d) return SurfaceMix.Pure(a);
        var m = new SurfaceMix();
        m.Add(a, (1 - fu) * (1 - fv)); m.Add(b, fu * (1 - fv)); m.Add(c, (1 - fu) * fv); m.Add(d, fu * fv);
        return m.N == 1 ? SurfaceMix.Pure(m.I0) : m;
    }

    /// <summary>
    /// Loads a surface map: a JSON description plus an 8-bit binary PGM (P5) image beside it.
    /// JSON: { "image": "name.pgm", "origin_x_m", "origin_y_m" (ISO x, y of the image's lower-left corner),
    /// "cell_m", "legend": { "0": "asphalt", "1": "gravel", ... }, "outside": "grass" }.
    /// Image row 0 is the TOP (largest y), column 0 is the smallest x (normal image orientation, north up).
    /// Unknown legend names map to the reference surface (index 0) — the loader reports them in <paramref name="warnings"/>.
    /// </summary>
    public static GridSurfaceProvider Load(string jsonPath, SurfaceTable table, List<string>? warnings = null)
    {
        using var doc = JsonDocument.Parse(File.ReadAllText(jsonPath));
        var root = doc.RootElement;
        string img = Path.Combine(Path.GetDirectoryName(jsonPath) ?? ".", root.GetProperty("image").GetString()!);
        double x0 = root.GetProperty("origin_x_m").GetDouble(), y0 = root.GetProperty("origin_y_m").GetDouble();
        double cell = root.GetProperty("cell_m").GetDouble();
        var map = new int[256];
        foreach (var kv in root.GetProperty("legend").EnumerateObject())
        {
            string name = kv.Value.GetString() ?? "";
            if (!table.Contains(name)) warnings?.Add($"legend {kv.Name}: unknown surface '{name}' → {table[0].Name}");
            map[int.Parse(kv.Name, CultureInfo.InvariantCulture)] = table.IndexOf(name);
        }
        int outside = root.TryGetProperty("outside", out var o) ? table.IndexOf(o.GetString()) : 0;
        var (w, h, px) = ReadPgm(img);
        var ids = new byte[w * h];
        for (int r = 0; r < h; r++)
            for (int c = 0; c < w; c++)
                ids[(h - 1 - r) * w + c] = (byte)map[px[r * w + c]];
        return new GridSurfaceProvider(x0, y0, cell, w, h, ids, outside);
    }

    private static (int W, int H, byte[] Px) ReadPgm(string path)
    {
        var b = File.ReadAllBytes(path);
        int p = 0;
        string Token()
        {
            while (p < b.Length && (char.IsWhiteSpace((char)b[p]) || b[p] == '#'))
            {
                if (b[p] == '#') while (p < b.Length && b[p] != '\n') p++;
                else p++;
            }
            int st = p;
            while (p < b.Length && !char.IsWhiteSpace((char)b[p])) p++;
            return System.Text.Encoding.ASCII.GetString(b, st, p - st);
        }
        if (Token() != "P5") throw new InvalidDataException($"{path}: only binary 8-bit PGM (P5) is supported");
        int w = int.Parse(Token(), CultureInfo.InvariantCulture), h = int.Parse(Token(), CultureInfo.InvariantCulture);
        int max = int.Parse(Token(), CultureInfo.InvariantCulture);
        if (max > 255) throw new InvalidDataException($"{path}: 16-bit PGM not supported");
        p++; // single whitespace after maxval
        if (b.Length - p < w * h) throw new InvalidDataException($"{path}: truncated");
        var px = new byte[w * h];
        Array.Copy(b, p, px, 0, w * h);
        return (w, h, px);
    }
}

/// <summary>One surface inside a rectangle aligned with the axes (ISO x, y), another provider outside; blended across the edge.</summary>
public sealed class RectangleSurfaceProvider(double x0, double y0, double x1, double y1, int insideId, ISurfaceProvider outside, double transitionWidthM) : ISurfaceProvider
{
    public SurfaceMix Sample(double x, double y, in GroundSample g)
    {
        // Distance beyond the edge: < 0 inside.
        double d = Math.Max(Math.Max(x0 - x, x - x1), Math.Max(y0 - y, y - y1));
        double w = Blend.Edge(d, transitionWidthM);
        if (w <= 0) return SurfaceMix.Pure(insideId);
        var o = outside.Sample(x, y, g);
        if (w >= 1) return o;
        var m = new SurfaceMix();
        m.AddScaled(SurfaceMix.Pure(insideId), 1 - w);
        m.AddScaled(o, w);
        return m.N == 1 ? SurfaceMix.Pure(m.I0) : m;
    }
}

/// <summary>
/// Surface from the road data (PHYSICS_MODEL §4.6.5): on the road, the surface of the station segment (blended over
/// the transition width at each segment start); beyond the road edge, <see cref="OffRoad"/> (a terrain map or a
/// uniform verge), blended across the edge over the transition width centred on the edge. Uses only the public
/// read-only API of <see cref="RoadSurface"/> and the station/offset the ground sample already carries.
/// </summary>
public sealed class RoadSurfaceProvider : ISurfaceProvider
{
    private readonly RoadSurface _road;
    private readonly double[] _segStart;
    private readonly int[] _segId;
    public ISurfaceProvider OffRoad { get; }
    public double TransitionWidthM { get; }

    /// <param name="segments">(station where the segment starts [m], surface index), any order; empty = one surface
    /// <paramref name="defaultRoadId"/> all round. On a closed road the last segment runs on to the first.</param>
    public RoadSurfaceProvider(RoadSurface road, ISurfaceProvider offRoad, double transitionWidthM,
        IReadOnlyList<(double StationM, int Id)>? segments = null, int defaultRoadId = 0)
    {
        _road = road; OffRoad = offRoad; TransitionWidthM = transitionWidthM;
        var segs = new List<(double, int)>(segments ?? []);
        if (segs.Count == 0) segs.Add((0.0, defaultRoadId));
        segs.Sort((p, q) => p.Item1.CompareTo(q.Item1));
        _segStart = segs.ConvertAll(t => road.Closed && road.LengthM > 0 ? ((t.Item1 % road.LengthM) + road.LengthM) % road.LengthM : t.Item1).ToArray();
        _segId = segs.ConvertAll(t => t.Item2).ToArray();
        Array.Sort(_segStart, _segId);
    }

    /// <summary>Road-surface mix at station s (blend centred on each segment start).</summary>
    public SurfaceMix OnRoad(double s)
    {
        int n = _segStart.Length;
        if (n == 1) return SurfaceMix.Pure(_segId[0]);
        double L = _road.LengthM;
        if (!_road.Closed)
        {
            int i = 0;
            while (i + 1 < n && _segStart[i + 1] <= s) i++;
            if (i > 0 && s - _segStart[i] < 0.5 * TransitionWidthM) return SurfaceMix.Pair(_segId[i - 1], _segId[i], Blend.Edge(s - _segStart[i], TransitionWidthM));
            if (i + 1 < n && _segStart[i + 1] - s < 0.5 * TransitionWidthM) return SurfaceMix.Pair(_segId[i], _segId[i + 1], Blend.Edge(s - _segStart[i + 1], TransitionWidthM));
            return SurfaceMix.Pure(_segId[i]);
        }
        s = ((s % L) + L) % L;
        int k = n - 1;
        for (int j = 0; j < n; j++) if (_segStart[j] <= s) k = j;
        // Distance past the start of the current segment and before the start of the next (wrapping).
        double past = s - _segStart[k]; if (past < 0) past += L;
        int kn = (k + 1) % n;
        double toNext = _segStart[kn] - s; if (toNext <= 0) toNext += L;
        int prev = (k - 1 + n) % n;
        if (past < 0.5 * TransitionWidthM) // just after a boundary: blend from the previous segment
            return SurfaceMix.Pair(_segId[prev], _segId[k], Blend.Edge(past, TransitionWidthM));
        if (toNext < 0.5 * TransitionWidthM)
            return SurfaceMix.Pair(_segId[k], _segId[kn], Blend.Edge(-toNext, TransitionWidthM));
        return SurfaceMix.Pure(_segId[k]);
    }

    public SurfaceMix Sample(double x, double y, in GroundSample g)
    {
        if (double.IsNaN(g.StationM)) return OffRoad.Sample(x, y, g);
        var (wl, wr) = _road.HalfWidthsAt(g.StationM);
        // Signed distance beyond the nearer edge: < 0 on the road, > 0 off it.
        double d = g.LateralM >= 0 ? g.LateralM - wl : -g.LateralM - wr;
        double wOff = Blend.Edge(d, TransitionWidthM);
        if (wOff <= 0) return OnRoad(g.StationM);
        if (wOff >= 1) return OffRoad.Sample(x, y, g);
        var m = new SurfaceMix();
        m.AddScaled(OnRoad(g.StationM), 1 - wOff);
        m.AddScaled(OffRoad.Sample(x, y, g), wOff);
        return m.N == 1 ? SurfaceMix.Pure(m.I0) : m;
    }
}
