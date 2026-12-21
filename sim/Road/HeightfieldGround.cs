using System;
using System.IO;
using System.Text.Json;

namespace Mx5.Sim.Road;

/// <summary>
/// Ground from a drive-surface heightfield (<c>track/terrain/*_ground.json</c> + <c>.f32</c> + optional <c>.u8</c>
/// surface ids), as written by <c>tools/track/build_vale_pg.py</c> for an open map with a road network
/// (Vale Proving Ground). The grid is generated FROM the road data file: on each road it holds that road's own
/// cross-section heights (cut/fill, bowl banking), blended only where roads meet; off the roads it is the terrain.
///
/// Interpolation is bicubic Catmull-Rom (C1): height and slope are continuous everywhere, so no mesh-triangle edges
/// are felt through the wheel (PROJECT_BRIEF Stage 3). The normal is the exact gradient of the interpolant.
/// Outside the grid the edge values continue (clamped).
///
/// Surface: the raw id of the nearest node is available from <see cref="RawSurfaceAt"/> with names in
/// <see cref="SurfaceNames"/> (asphalt/grass/kerb/concrete/dirt/gravel); <see cref="GroundSample.Surface"/> reports only
/// <see cref="SurfaceId.Road"/> or <see cref="SurfaceId.OffRoad"/> (grass), as the rest of the stage-1 sim expects.
/// Station and lateral offset are NaN (a network has no single station).
/// </summary>
public sealed class HeightfieldGround : IGround
{
    private readonly float[] _h;
    private readonly byte[]? _surf;
    public int Nx { get; }
    public int Ny { get; }
    public double X0 { get; }
    public double Y0 { get; }
    public double CellM { get; }
    public string SourcePath { get; }
    /// <summary>Raw surface id → name (index = id). Grass is the off-road id.</summary>
    public string[] SurfaceNames { get; } = ["asphalt", "grass", "kerb", "concrete", "dirt", "gravel"];
    public const byte GrassId = 1;

    public HeightfieldGround(double x0, double y0, double cellM, int nx, int ny, float[] heights, byte[]? surface = null, string source = "(in memory)")
    {
        if (nx < 4 || ny < 4 || heights.Length != nx * ny) throw new ArgumentException("heightfield must be at least 4 x 4 and match nx*ny");
        if (surface != null && surface.Length != nx * ny) throw new ArgumentException("surface ids must match nx*ny");
        if (!(cellM > 0)) throw new ArgumentException("cell size must be positive");
        X0 = x0; Y0 = y0; CellM = cellM; Nx = nx; Ny = ny; _h = heights; _surf = surface; SourcePath = source;
    }

    /// <summary>Loads the JSON header and the binary files beside it.</summary>
    public static HeightfieldGround Load(string jsonPath)
    {
        using var doc = JsonDocument.Parse(File.ReadAllText(jsonPath));
        var r = doc.RootElement;
        string dir = Path.GetDirectoryName(jsonPath) ?? ".";
        int nx = r.GetProperty("nx").GetInt32(), ny = r.GetProperty("ny").GetInt32();
        var bytes = File.ReadAllBytes(Path.Combine(dir, r.GetProperty("heights_file").GetString()!));
        if (bytes.Length != nx * ny * 4) throw new InvalidDataException($"{jsonPath}: heights file has {bytes.Length} bytes, expected {nx * ny * 4}");
        if (!BitConverter.IsLittleEndian) throw new PlatformNotSupportedException("big-endian host");
        var h = new float[nx * ny];
        Buffer.BlockCopy(bytes, 0, h, 0, bytes.Length);
        byte[]? s = null;
        if (r.TryGetProperty("surface_file", out var sf))
        {
            s = File.ReadAllBytes(Path.Combine(dir, sf.GetString()!));
            if (s.Length != nx * ny) throw new InvalidDataException($"{jsonPath}: surface file has {s.Length} bytes, expected {nx * ny}");
        }
        return new HeightfieldGround(r.GetProperty("x0_m").GetDouble(), r.GetProperty("y0_m").GetDouble(), r.GetProperty("cell_m").GetDouble(),
            nx, ny, h, s, jsonPath);
    }

    private double Node(int ix, int iy) => _h[Math.Clamp(iy, 0, Ny - 1) * Nx + Math.Clamp(ix, 0, Nx - 1)];

    /// <summary>Catmull-Rom weights and their derivatives (per unit t) for the 4 nodes i−1..i+2.</summary>
    private static void Weights(double t, Span<double> w, Span<double> d)
    {
        double t2 = t * t, t3 = t2 * t;
        w[0] = 0.5 * (-t3 + 2 * t2 - t);
        w[1] = 0.5 * (3 * t3 - 5 * t2 + 2);
        w[2] = 0.5 * (-3 * t3 + 4 * t2 + t);
        w[3] = 0.5 * (t3 - t2);
        d[0] = 0.5 * (-3 * t2 + 4 * t - 1);
        d[1] = 0.5 * (9 * t2 - 10 * t);
        d[2] = 0.5 * (-9 * t2 + 8 * t + 1);
        d[3] = 0.5 * (3 * t2 - 2 * t);
    }

    /// <summary>Height and gradient (∂h/∂x, ∂h/∂y) at (x, y).</summary>
    public (double H, double Dx, double Dy) Eval(double x, double y)
    {
        double u = Math.Clamp((x - X0) / CellM, 0, Nx - 1), v = Math.Clamp((y - Y0) / CellM, 0, Ny - 1);
        int i = Math.Min((int)u, Nx - 2), j = Math.Min((int)v, Ny - 2);
        double tu = u - i, tv = v - j;
        Span<double> wu = stackalloc double[4], du = stackalloc double[4], wv = stackalloc double[4], dv = stackalloc double[4];
        Weights(tu, wu, du);
        Weights(tv, wv, dv);
        double h = 0, hx = 0, hy = 0;
        for (int b = 0; b < 4; b++)
        {
            double row = 0, rowD = 0;
            for (int a = 0; a < 4; a++)
            {
                double n = Node(i - 1 + a, j - 1 + b);
                row += wu[a] * n;
                rowD += du[a] * n;
            }
            h += wv[b] * row;
            hx += wv[b] * rowD;
            hy += dv[b] * row;
        }
        return (h, hx / CellM, hy / CellM);
    }

    public double HeightAt(double x, double y) => Eval(x, y).H;

    /// <summary>Raw surface id of the nearest node (see <see cref="SurfaceNames"/>); asphalt (0) when no surface file.</summary>
    public int RawSurfaceAt(double x, double y)
    {
        if (_surf == null) return 0;
        int ix = (int)Math.Round((x - X0) / CellM), iy = (int)Math.Round((y - Y0) / CellM);
        return _surf[Math.Clamp(iy, 0, Ny - 1) * Nx + Math.Clamp(ix, 0, Nx - 1)];
    }

    public GroundSample Sample(double x, double y, ref int hint)
    {
        var (h, gx, gy) = Eval(x, y);
        double norm = Math.Sqrt(gx * gx + gy * gy + 1);
        int surf = RawSurfaceAt(x, y) == GrassId ? SurfaceId.OffRoad : SurfaceId.Road;
        return new GroundSample(h, new Vec3(-gx / norm, -gy / norm, 1 / norm), surf, double.NaN, double.NaN);
    }
}
