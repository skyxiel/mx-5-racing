using System;
using System.Collections.Generic;
using Godot;

namespace Mx5Racing;

/// <summary>
/// Builds one low-poly building as a single mesh (one draw): boxes, wall panels and roof planes in the building's own
/// frame, x along its length, y across, z up [m]. Vertex colours and a material code per face, see building.gdshader.
/// </summary>
public sealed class BuildingKit
{
    public enum Mat { Plain = 0, Cladding = 1, Brick = 2, Glass = 3, LitGlass = 4, Lamp = 5, Roller = 6, Reflector = 7 }

    private readonly List<Vector3> _v = [], _n = [];
    private readonly List<Color> _c = [];
    private readonly List<Vector2> _uv = [], _uv2 = [];
    private readonly Vector2 _o, _u, _w;
    public float Len { get; }
    public float Wid { get; }
    public float Yaw { get; }
    public int Triangles => _v.Count / 3;

    public BuildingKit(Vector2 centre, float yaw, float len, float wid)
    {
        _o = centre; Yaw = yaw; Len = len; Wid = wid;
        _u = new Vector2(Mathf.Cos(yaw), Mathf.Sin(yaw)); _w = new Vector2(-_u.Y, _u.X);
    }

    /// <summary>Building frame to the ISO map (x, y).</summary>
    public Vector2 Map(float x, float y) => _o + _u * x + _w * y;
    private Vector3 P(Vector3 a) { var m = Map(a.X, a.Y); return new Vector3(-m.Y, a.Z, -m.X); }

    /// <summary>Flat four-sided face, corners in order round it; `outward` picks the side it is seen from.</summary>
    public void Quad(Vector3 a, Vector3 b, Vector3 c, Vector3 d, Vector3 outward, Color col, Mat mat = Mat.Plain)
    {
        Tri(a, b, c, outward, col, mat);
        Tri(a, c, d, outward, col, mat);
    }

    public void Tri(Vector3 a, Vector3 b, Vector3 c, Vector3 outward, Color col, Mat mat = Mat.Plain)
    {
        var n = (b - a).Cross(c - a).Normalized();
        if (n.Dot(outward) < 0) n = -n;
        // Along the face: level; up the face: at right angles to that.
        var along = Mathf.Abs(n.Z) > 0.99f ? Vector3.Right : new Vector3(-n.Y, n.X, 0).Normalized();
        var up = n.Cross(along);
        Vector3 pa = P(a), pb = P(b), pc = P(c), pn = (P(n) - P(Vector3.Zero)).Normalized();
        // Godot's front face runs clockwise.
        bool flip = (pb - pa).Cross(pc - pa).Dot(pn) > 0;
        foreach (var (q, w) in flip ? new[] { (a, pa), (c, pc), (b, pb) } : new[] { (a, pa), (b, pb), (c, pc) })
        {
            _v.Add(w); _n.Add(pn); _c.Add(col); _uv.Add(new Vector2(q.Dot(along), q.Dot(up))); _uv2.Add(new Vector2(0, (int)mat));
        }
    }

    /// <summary>Box between two corners; the underside is left out.</summary>
    public void Box(Vector3 lo, Vector3 hi, Color col, Mat mat = Mat.Plain, bool top = true, Color? topCol = null)
    {
        Vector3 C(int x, int y, int z) => new(x == 0 ? lo.X : hi.X, y == 0 ? lo.Y : hi.Y, z == 0 ? lo.Z : hi.Z);
        Quad(C(0, 0, 0), C(1, 0, 0), C(1, 0, 1), C(0, 0, 1), new Vector3(0, -1, 0), col, mat);
        Quad(C(0, 1, 0), C(1, 1, 0), C(1, 1, 1), C(0, 1, 1), new Vector3(0, 1, 0), col, mat);
        Quad(C(0, 0, 0), C(0, 1, 0), C(0, 1, 1), C(0, 0, 1), new Vector3(-1, 0, 0), col, mat);
        Quad(C(1, 0, 0), C(1, 1, 0), C(1, 1, 1), C(1, 0, 1), new Vector3(1, 0, 0), col, mat);
        if (top) Quad(C(0, 0, 1), C(1, 0, 1), C(1, 1, 1), C(0, 1, 1), new Vector3(0, 0, 1), topCol ?? col);
    }

    /// <summary>Length of a wall: 0 = +y side, 1 = −y side, 2 = +x end, 3 = −x end.</summary>
    public float WallLength(int side) => side < 2 ? Len : Wid;

    /// <summary>Point on a wall: t along it from the middle, `off` out from it.</summary>
    public Vector2 On(int side, float t, float off) => side switch
    {
        0 => new Vector2(t, Wid / 2 + off), 1 => new Vector2(-t, -Wid / 2 - off), 2 => new Vector2(Len / 2 + off, -t), _ => new Vector2(-Len / 2 - off, t),
    };
    public Vector2 OnMap(int side, float t, float off) { var p = On(side, t, off); return Map(p.X, p.Y); }

    /// <summary>A panel on a wall, standing out from `from` to `proud` [m].</summary>
    public void Panel(int side, float t, float width, float z0, float z1, float proud, Color col, Mat mat = Mat.Plain, float from = 0)
    {
        Vector2 a = On(side, t - width / 2, from), b = On(side, t + width / 2, proud);
        Box(new Vector3(Mathf.Min(a.X, b.X), Mathf.Min(a.Y, b.Y), z0), new Vector3(Mathf.Max(a.X, b.X), Mathf.Max(a.Y, b.Y), z1), col, mat);
    }

    /// <summary>As Panel, but with a different width and depth at the top: width, and how far out from the wall it starts and ends.</summary>
    public void Taper(int side, float t, float z0, Vector3 low, float z1, Vector3 high, Color col, Mat mat = Mat.Plain)
    {
        Vector3 C(int x, int y, bool up)
        {
            var q = up ? high : low;
            var p = On(side, t + (x - 0.5f) * q.X, y == 0 ? q.Y : q.Z);
            return new Vector3(p.X, p.Y, up ? z1 : z0);
        }
        var mid = (C(0, 0, false) + C(1, 1, false)) / 2;
        int[,] ring = { { 0, 0 }, { 1, 0 }, { 1, 1 }, { 0, 1 } };
        for (int i = 0; i < 4; i++)
        {
            int j = (i + 1) % 4;
            Vector3 a = C(ring[i, 0], ring[i, 1], false), b = C(ring[j, 0], ring[j, 1], false);
            Quad(a, b, C(ring[j, 0], ring[j, 1], true), C(ring[i, 0], ring[i, 1], true), (a + b) / 2 - mid, col, mat);
        }
        Quad(C(0, 0, true), C(1, 0, true), C(1, 1, true), C(0, 1, true), new Vector3(0, 0, 1), col, mat);
    }

    /// <summary>Upright post, six-sided.</summary>
    public void Post(Vector2 at, float r, float z0, float z1, Color col, Mat mat = Mat.Plain)
    {
        for (int k = 0; k < 6; k++)
        {
            float a = Mathf.Tau * k / 6, b = Mathf.Tau * (k + 1) / 6;
            Vector3 p = new(at.X + Mathf.Cos(a) * r, at.Y + Mathf.Sin(a) * r, z0), q = new(at.X + Mathf.Cos(b) * r, at.Y + Mathf.Sin(b) * r, z0);
            var up = new Vector3(0, 0, z1 - z0);
            var o = new Vector3(Mathf.Cos((a + b) / 2), Mathf.Sin((a + b) / 2), 0);
            Quad(p, q, q + up, p + up, o, col, mat);
            Tri(p + up, q + up, new Vector3(at.X, at.Y, z1), new Vector3(0, 0, 1), col);
        }
    }

    public MeshInstance3D Instance(string name, Material mat)
    {
        var a = new Godot.Collections.Array(); a.Resize((int)Mesh.ArrayType.Max);
        a[(int)Mesh.ArrayType.Vertex] = _v.ToArray();
        a[(int)Mesh.ArrayType.Normal] = _n.ToArray();
        a[(int)Mesh.ArrayType.Color] = _c.ToArray();
        a[(int)Mesh.ArrayType.TexUV] = _uv.ToArray();
        a[(int)Mesh.ArrayType.TexUV2] = _uv2.ToArray();
        var m = new ArrayMesh();
        m.AddSurfaceFromArrays(Mesh.PrimitiveType.Triangles, a);
        return new MeshInstance3D { Name = name, Mesh = m, MaterialOverride = mat };
    }
}
