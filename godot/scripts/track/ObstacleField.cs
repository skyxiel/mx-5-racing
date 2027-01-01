using System;
using System.Collections.Generic;
using Godot;

namespace Mx5Racing;

/// <summary>
/// Static obstacles of a world (buildings, tree trunks, hedges) as 2-D shapes in the ISO earth frame (x east, y north),
/// with a uniform spatial hash for cheap queries near the car. The sim has no obstacle contact yet (KL-044); the adapter
/// (<see cref="SimVehicleAdapter.ResolveObstacles"/>) uses this field for a Godot-side impulse response until the
/// proposed sim interface exists. Shapes are infinite in height (a car cannot drive over a tree or a shed), but for the barriers of a
/// road that crosses over itself (<see cref="AddBarrier"/>).
/// </summary>
public partial class ObstacleField : RefCounted
{
    public enum Kind { Circle, Box }

    /// <summary>Circle: centre (Cx, Cy), radius Hl. Box: centre, unit axis (Ux, Uy), half-length Hl along it, half-width Hw.
    /// Tall: reaches up to a car's mirrors (walls of buildings; not steel barriers).</summary>
    public readonly record struct Shape(Kind K, double Cx, double Cy, double Ux, double Uy, double Hl, double Hw, bool Tall = false, double Low = double.NegativeInfinity, double High = double.PositiveInfinity)
    {
        public double Reach => K == Kind.Circle ? Hl : Math.Sqrt(Hl * Hl + Hw * Hw);
    }

    private const double CellM = 16.0;
    private readonly List<Shape> _shapes = [];
    private readonly Dictionary<long, List<int>> _cells = [];
    private readonly HashSet<int> _seen = [];

    public int Count => _shapes.Count;
    public IReadOnlyList<Shape> Shapes => _shapes;

    private static long Key(int i, int j) => ((long)i << 32) ^ (uint)j;

    private void Insert(Shape s)
    {
        int id = _shapes.Count;
        _shapes.Add(s);
        double r = s.Reach;
        int i0 = (int)Math.Floor((s.Cx - r) / CellM), i1 = (int)Math.Floor((s.Cx + r) / CellM);
        int j0 = (int)Math.Floor((s.Cy - r) / CellM), j1 = (int)Math.Floor((s.Cy + r) / CellM);
        for (int i = i0; i <= i1; i++)
            for (int j = j0; j <= j1; j++)
            {
                if (!_cells.TryGetValue(Key(i, j), out var l)) _cells[Key(i, j)] = l = [];
                l.Add(id);
            }
    }

    /// <summary>What stands within r metres of a Godot position, in words (test messages).</summary>
    public string Near(Vector3 p, float r)
    {
        var ids = new List<int>();
        Query(-p.Z, -p.X, r, ids);
        var words = new List<string>();
        foreach (int id in ids)
        {
            var s = _shapes[id];
            double dx = -p.Z - s.Cx, dy = -p.X - s.Cy, along = dx * s.Ux + dy * s.Uy, across = dy * s.Ux - dx * s.Uy;
            words.Add(FormattableString.Invariant($"{s.K} {2 * s.Hl:0.0}x{2 * s.Hw:0.0} m at {along:0.0}/{across:0.0}"));
        }
        return string.Join("; ", words);
    }

    /// <summary>ISO circle.</summary>
    public void AddCircleIso(double x, double y, double radius) => Insert(new Shape(Kind.Circle, x, y, 1, 0, radius, radius));

    /// <summary>ISO oriented box: long axis at <paramref name="yaw"/> (rad from east, anticlockwise).</summary>
    public void AddBoxIso(double x, double y, double yaw, double halfLen, double halfWid, bool tall = false) =>
        Insert(new Shape(Kind.Box, x, y, Math.Cos(yaw), Math.Sin(yaw), halfLen, halfWid, tall));

    /// <summary>Circle at a Godot position (x, z used).</summary>
    public void AddCircle(Vector3 p, float radius) => AddCircleIso(-p.Z, -p.X, radius);

    /// <summary>Box at a Godot position with Godot yaw (rotation.y = ISO yaw); length along the node's local Z.</summary>
    public void AddBox(Vector3 p, float godotYaw, float halfLen, float halfWid) => AddBoxIso(-p.Z, -p.X, godotYaw, halfLen, halfWid);

    /// <summary>As AddBox, only for what is on this level: a car on the bridge does not touch the barriers below it, nor the other way round.</summary>
    public void AddBarrier(Vector3 p, float godotYaw, float halfLen, float halfWid) =>
        Insert(new Shape(Kind.Box, -p.Z, -p.X, Math.Cos(godotYaw), Math.Sin(godotYaw), halfLen, halfWid, false, p.Y - 2, p.Y + 3));

    /// <summary>As AddBox, for what is high enough to touch a car's mirrors.</summary>
    public void AddWall(Vector3 p, float godotYaw, float halfLen, float halfWid) => AddBoxIso(-p.Z, -p.X, godotYaw, halfLen, halfWid, true);

    /// <summary>How far a building's brick base and door frames stand out from its outline [m].</summary>
    public const double WallTrim = 0.08;

    private double _trunkR = double.NaN, _hedgeHw;

    private void LoadSizes()
    {
        if (!double.IsNaN(_trunkR)) return;
        try { (_, _, _, _, _trunkR, _hedgeHw) = SimVehicleAdapter.ObstacleParams(); }
        catch (Exception e) { GD.PushError("ObstacleField: " + e.Message); _trunkR = 0.3; _hedgeHw = 0.65; }
    }

    /// <summary>Tree trunk at a Godot position, collision radius config tree_trunk_radius_m × the tree's scale.</summary>
    public void AddTree(Vector3 p, float scale) { LoadSizes(); AddCircleIso(-p.Z, -p.X, _trunkR * scale); }

    /// <summary>Hedge segment (Godot yaw, length along local Z), half-width from the config.</summary>
    public void AddHedge(Vector3 p, float godotYaw, float halfLen) { LoadSizes(); AddBoxIso(-p.Z, -p.X, godotYaw, halfLen, _hedgeHw); }

    private readonly List<int> _walk = [];

    /// <summary>Where someone of this radius stands when they try to stand at p: pushed out of every shape (Godot frame, y kept).</summary>
    public Vector3 PushOut(Vector3 p, float r)
    {
        double x = -p.Z, y = -p.X;
        for (int round = 0; round < 3; round++)       // out of one shape can be into the next: a corner
        {
            bool hit = false;
            Query(x, y, r + 0.5, _walk);
            foreach (int id in _walk)
            {
                var s = _shapes[id];
                if (p.Y < s.Low || p.Y > s.High) continue;
                double dx = x - s.Cx, dy = y - s.Cy;
                double lx = dx * s.Ux + dy * s.Uy, ly = dy * s.Ux - dx * s.Uy;
                double hl = s.K == Kind.Circle ? 0 : s.Hl, hw = s.K == Kind.Circle ? 0 : s.Hw, reach = r + (s.K == Kind.Circle ? s.Hl : 0);
                double qx = Math.Clamp(lx, -hl, hl), qy = Math.Clamp(ly, -hw, hw);
                double ex = lx - qx, ey = ly - qy, d = Math.Sqrt(ex * ex + ey * ey);
                if (d >= reach) continue;
                hit = true;
                if (d > 1e-6) { lx = qx + ex / d * reach; ly = qy + ey / d * reach; }
                else if (hl - Math.Abs(lx) < hw - Math.Abs(ly)) lx = (lx < 0 ? -1 : 1) * (hl + reach);
                else ly = (ly < 0 ? -1 : 1) * (hw + reach);
                x = s.Cx + lx * s.Ux - ly * s.Uy; y = s.Cy + lx * s.Uy + ly * s.Ux;
            }
            if (!hit) break;
        }
        return new Vector3((float)-y, p.Y, (float)-x);
    }

    /// <summary>Indices of shapes whose cells touch the square of half-size <paramref name="r"/> around (x, y).</summary>
    public void Query(double x, double y, double r, List<int> result)
    {
        result.Clear();
        _seen.Clear();
        int i0 = (int)Math.Floor((x - r) / CellM), i1 = (int)Math.Floor((x + r) / CellM);
        int j0 = (int)Math.Floor((y - r) / CellM), j1 = (int)Math.Floor((y + r) / CellM);
        for (int i = i0; i <= i1; i++)
            for (int j = j0; j <= j1; j++)
                if (_cells.TryGetValue(Key(i, j), out var l))
                    foreach (int id in l)
                        if (_seen.Add(id)) result.Add(id);
    }

    /// <summary>
    /// Contact of an oriented rectangle (centre c, unit axis h, half-length hl, half-width hw) with shape s.
    /// Returns false if apart; else the normal n (unit, pushes the rectangle out of the shape), depth and contact point.
    /// </summary>
    public static bool Contact(in Shape s, double cx, double cy, double hx, double hy, double hl, double hw,
        out double nx, out double ny, out double depth, out double px, out double py)
    {
        nx = ny = depth = px = py = 0;
        double vx = -hy, vy = hx;
        if (s.K == Kind.Circle)
        {
            double dx = s.Cx - cx, dy = s.Cy - cy;
            double lx = dx * hx + dy * hy, ly = dx * vx + dy * vy;          // circle centre in the rectangle frame
            double qx = Math.Clamp(lx, -hl, hl), qy = Math.Clamp(ly, -hw, hw);
            double ex = qx - lx, ey = qy - ly, d = Math.Sqrt(ex * ex + ey * ey);
            double r = s.Hl;
            double nlx, nly;
            if (d > 1e-6)
            {
                if (d >= r) return false;
                depth = r - d; nlx = ex / d; nly = ey / d;
            }
            else
            {   // centre inside the rectangle: leave through the nearest face
                double ox = hl - Math.Abs(lx), oy = hw - Math.Abs(ly);
                if (ox < oy) { depth = ox + r; nlx = -Math.Sign(lx == 0 ? 1 : lx); nly = 0; }
                else { depth = oy + r; nlx = 0; nly = -Math.Sign(ly == 0 ? 1 : ly); }
            }
            nx = nlx * hx + nly * vx; ny = nlx * hy + nly * vy;
            px = cx + qx * hx + qy * vx; py = cy + qx * hy + qy * vy;
            return true;
        }
        // Box vs rectangle: separating axes (2 + 2), least overlap.
        double ux = s.Ux, uy = s.Uy, wx = -uy, wy = ux;
        double tx = cx - s.Cx, ty = cy - s.Cy;
        Span<double> ax = [hx, vx, ux, wx], ay = [hy, vy, uy, wy];
        double best = double.MaxValue; int bi = -1;
        for (int k = 0; k < 4; k++)
        {
            double rA = hl * Math.Abs(hx * ax[k] + hy * ay[k]) + hw * Math.Abs(vx * ax[k] + vy * ay[k]);
            double rB = s.Hl * Math.Abs(ux * ax[k] + uy * ay[k]) + s.Hw * Math.Abs(wx * ax[k] + wy * ay[k]);
            double dist = tx * ax[k] + ty * ay[k];
            double ov = rA + rB - Math.Abs(dist);
            if (ov <= 0) return false;
            if (ov < best) { best = ov; bi = k; }
        }
        double sgn = (tx * ax[bi] + ty * ay[bi]) >= 0 ? 1 : -1;
        nx = ax[bi] * sgn; ny = ay[bi] * sgn;
        depth = best;
        if (bi >= 2)
        {   // obstacle face: the rectangle corner deepest along −n
            double bestP = double.MaxValue;
            for (int a = -1; a <= 1; a += 2)
                for (int b = -1; b <= 1; b += 2)
                {
                    double qx = cx + a * hl * hx + b * hw * vx, qy = cy + a * hl * hy + b * hw * vy;
                    double p = qx * nx + qy * ny;
                    if (p < bestP) { bestP = p; px = qx; py = qy; }
                }
        }
        else
        {   // rectangle face: the obstacle corner deepest along +n
            double bestP = double.MinValue;
            for (int a = -1; a <= 1; a += 2)
                for (int b = -1; b <= 1; b += 2)
                {
                    double qx = s.Cx + a * s.Hl * ux + b * s.Hw * wx, qy = s.Cy + a * s.Hl * uy + b * s.Hw * wy;
                    double p = qx * nx + qy * ny;
                    if (p > bestP) { bestP = p; px = qx; py = qy; }
                }
        }
        return true;
    }
}
