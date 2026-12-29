using System;
using System.Collections.Generic;
using Godot;

namespace Mx5Racing;

/// <summary>Buildings of a street circuit. Outlines are map data (OpenStreetMap, <c>track/geometry/st_*_scene.json</c>), some heights too;
/// colours, windows, top floors and signs are made up. Every wall is one face with the windows in the shader, and a whole block of
/// <see cref="Chunk"/> metres is one mesh, so a city costs less to draw than one stand of a British circuit.</summary>
public partial class CityBuildings : Node3D
{
    private const float Chunk = 180f, FloorHeight = 3.5f;

    /// <summary>Lamps that light the ground after dark (DayCycle); the dressing adds the street lamps.</summary>
    public Godot.Collections.Array<Vector4> LampPoints { get; } = [];
    public Godot.Collections.Array<Vector4> Seated { get; } = [];
    public int Buildings { get; private set; }
    public int Stands => 0;
    public int Triangles { get; private set; }

    private static readonly Color[][] Paint =
    [
        [new(0.80f, 0.76f, 0.67f), new(0.74f, 0.70f, 0.62f), new(0.84f, 0.82f, 0.76f), new(0.70f, 0.67f, 0.61f), new(0.88f, 0.86f, 0.81f)],     // stone
        [new(0.62f, 0.37f, 0.28f), new(0.56f, 0.33f, 0.27f), new(0.68f, 0.48f, 0.34f), new(0.72f, 0.60f, 0.44f)],                             // brick
        [new(0.50f, 0.58f, 0.62f), new(0.42f, 0.50f, 0.56f), new(0.60f, 0.65f, 0.66f)],                                                       // glass
        [new(0.93f, 0.86f, 0.73f), new(0.92f, 0.78f, 0.62f), new(0.95f, 0.92f, 0.86f), new(0.90f, 0.72f, 0.60f), new(0.88f, 0.83f, 0.74f)],     // seaside
        [new(0.66f, 0.66f, 0.65f), new(0.74f, 0.73f, 0.70f), new(0.58f, 0.60f, 0.62f), new(0.70f, 0.64f, 0.57f)],                             // concrete
        [new(0.70f, 0.72f, 0.72f), new(0.55f, 0.62f, 0.66f), new(0.76f, 0.73f, 0.66f)],                                                       // shed
    ];
    private static readonly Color[] Signs = [new(0.95f, 0.18f, 0.22f), new(0.15f, 0.55f, 0.95f), new(0.98f, 0.80f, 0.20f), new(0.20f, 0.80f, 0.50f), new(0.92f, 0.92f, 0.96f), new(0.90f, 0.30f, 0.75f)];
    private static readonly Color Slate = new(0.34f, 0.36f, 0.40f), Roof = new(0.50f, 0.50f, 0.50f);

    private sealed class Batch
    {
        public readonly List<Vector3> V = [], N = [];
        public readonly List<Color> C = [];
        public readonly List<Vector2> Uv = [], Uv2 = [];
    }

    private readonly Dictionary<Vector2I, Batch> _chunks = [];

    public void Build(Godot.Collections.Dictionary scene, TerrainBuilder ground, ObstacleField? _)
    {
        bool neon = false;
        foreach (Godot.Collections.Dictionary m in scene["marks"].AsGodotArray()) neon |= (string)m["k"] == "red_tower";
        foreach (Godot.Collections.Dictionary b in scene["buildings"].AsGodotArray())
        {
            var a = b["p"].AsGodotArray();
            var p = new Vector2[a.Count];
            var mid = Vector2.Zero;
            float lo = 1e9f, hi = -1e9f;
            for (int i = 0; i < p.Length; i++)
            {
                var q = a[i].AsFloat32Array();
                p[i] = new Vector2(q[0], q[1]);
                mid += p[i] / a.Count;
                float h = ground.HeightIso(q[0], q[1]);
                lo = Math.Min(lo, h); hi = Math.Max(hi, h);
            }
            var hidden = new HashSet<int>();
            if (b.ContainsKey("x")) foreach (int i in b["x"].AsInt32Array()) hidden.Add(i);
            var rng = new Random(700 + Buildings++);
            var key = new Vector2I(Mathf.FloorToInt(mid.X / Chunk), Mathf.FloorToInt(mid.Y / Chunk));
            if (!_chunks.TryGetValue(key, out var to)) _chunks[key] = to = new Batch();
            One(to, p, hidden, (int)b["s"], lo, hi, (float)b["h"], (float)b["d"], neon, rng);
        }
        var mat = new ShaderMaterial { Shader = GD.Load<Shader>("res://godot/assets/track/city_building.gdshader") };
        foreach (var (key, c) in _chunks)
        {
            var arrays = new Godot.Collections.Array();
            arrays.Resize((int)Mesh.ArrayType.Max);
            arrays[(int)Mesh.ArrayType.Vertex] = c.V.ToArray();
            arrays[(int)Mesh.ArrayType.Normal] = c.N.ToArray();
            arrays[(int)Mesh.ArrayType.Color] = c.C.ToArray();
            arrays[(int)Mesh.ArrayType.TexUV] = c.Uv.ToArray();
            arrays[(int)Mesh.ArrayType.TexUV2] = c.Uv2.ToArray();
            var mesh = new ArrayMesh();
            mesh.AddSurfaceFromArrays(Mesh.PrimitiveType.Triangles, arrays);
            AddChild(new MeshInstance3D { Name = $"Block_{key.X}_{key.Y}", Mesh = mesh, MaterialOverride = mat });
            Triangles += c.V.Count / 3;
        }
        _chunks.Clear();
    }

    /// <summary>For the bridges a British circuit has; a street circuit builds its own (CityWorks).</summary>
    public void Bridge(Vector3 road, float yaw, float half, float wide) { }

    private static void One(Batch to, Vector2[] p, HashSet<int> hidden, int look, float lo, float hi, float tall, float away, bool neon, Random rng)
    {
        var wall = Paint[look][rng.Next(Paint[look].Length)];
        float own = (float)rng.NextDouble(), top = hi + tall;
        int floors = Math.Max(1, (int)MathF.Round(tall / (look == 5 ? 6f : FloorHeight)));
        // Older streets: the top floor stands back behind the parapet, in slate.
        Vector2[]? back = null;
        if (look is 0 or 1 or 3 && tall > 11f && away < 160f)
        {
            var inner = Geometry2D.OffsetPolygon(p, -1.8f);
            if (inner.Count == 1 && inner[0].Length < 40 && !Geometry2D.IsPolygonClockwise(inner[0])) { back = inner[0]; top -= 3.1f; floors = Math.Max(1, floors - 1); }
        }
        Walls(to, p, hidden, lo - 2.5f, hi, top + 0.7f, floors, top, look, wall, own);
        if (away < 140f && look != 2 && tall > 6f)            // the parapet stands out a little
        {
            var trim = look == 5 ? wall : wall.Lightened(0.22f);
            for (int i = 0; i < p.Length; i++)
            {
                if (hidden.Contains(i)) continue;
                Vector2 a = p[i], e = p[(i + 1) % p.Length] - a;
                float len = e.Length();
                if (len < 1.2f) continue;
                var o = new Vector2(e.Y, -e.X) / len * 0.32f;
                Quad(to, At(a + o, top + 0.15f), At(a + e + o, top + 0.15f), At(a + e + o, top + 0.85f), At(a + o, top + 0.85f), o, 0, trim, 6, own);
                Quad(to, At(a, top + 0.15f), At(a + e, top + 0.15f), At(a + e + o, top + 0.15f), At(a + o, top + 0.15f), o, -1, trim.Darkened(0.3f), 6, own);
                Quad(to, At(a + o, top + 0.85f), At(a + e + o, top + 0.85f), At(a + e, top + 0.85f), At(a, top + 0.85f), o, 1, trim, 6, own);
            }
        }
        Cap(to, p, top, back != null || look == 5 ? Slate.Lightened(0.15f) : Roof, own);
        if (back != null)
        {
            Walls(to, back, [], top, top, top + 3.0f, 1, top + 3.0f, 8, Slate, own);
            Cap(to, back, top + 3.0f, Slate.Darkened(0.1f), own);
        }
        if (look is 2 or 4 && away < 200f)                     // plant on the roof
        {
            var (c, u, len, wide) = Longest(p);
            Box(to, c, u, Math.Min(len * 0.35f, 9f), Math.Min(wide * 0.35f, 6f), top, top + 2.6f, new Color(0.60f, 0.62f, 0.63f), 6, own);
        }
        if (tall > 58f)
        {
            var (c, u, len, wide) = Longest(p);
            foreach (float s in new[] { -0.32f, 0.32f }) Box(to, c + u * len * s, u, 0.9f, 0.9f, top + 0.6f, top + 1.6f, new Color(1f, 0.08f, 0.05f), 7, own);
        }
        if (neon && away < 170f && tall > 12f && look != 5 && rng.NextDouble() < 0.4)       // a lit board on the roof, no words on it
        {
            var (c, u, len, wide) = Longest(p);
            float w = Math.Clamp(len * 0.7f, 5f, 16f), h = w * 0.34f;
            Box(to, c, u, w, 0.7f, top + 1.6f, top + 1.6f + h, Signs[rng.Next(Signs.Length)], 9, own);
            foreach (float s in new[] { -0.35f, 0.35f }) Box(to, c + u * w * s, u, 0.25f, 0.25f, top, top + 1.6f, Slate, 6, own);
        }
    }

    private static Vector3 At(Vector2 p, float z) => new(-p.Y, z, -p.X);

    /// <summary>Middle, direction of the longest wall, and the size along and across it.</summary>
    private static (Vector2, Vector2, float, float) Longest(Vector2[] p)
    {
        var u = Vector2.Right;
        float best = 0;
        for (int i = 0; i < p.Length; i++) { var e = p[(i + 1) % p.Length] - p[i]; if (e.Length() > best) { best = e.Length(); u = e / best; } }
        var w = new Vector2(-u.Y, u.X);
        float a0 = 1e9f, a1 = -1e9f, b0 = 1e9f, b1 = -1e9f;
        foreach (var q in p) { a0 = Math.Min(a0, q.Dot(u)); a1 = Math.Max(a1, q.Dot(u)); b0 = Math.Min(b0, q.Dot(w)); b1 = Math.Max(b1, q.Dot(w)); }
        return (u * (a0 + a1) / 2 + w * (b0 + b1) / 2, u, a1 - a0, b1 - b0);
    }

    private static void Walls(Batch to, Vector2[] p, HashSet<int> hidden, float bottom, float ground, float top, int floors, float eave, int look, Color col, float own)
    {
        float bay = look switch { 2 => 2.4f, 3 => 4.2f, 4 => 4.5f, 5 => 6f, 8 => 4f, _ => 3.3f }, high = (eave - ground) / floors;
        for (int i = 0; i < p.Length; i++)
        {
            if (hidden.Contains(i)) continue;
            Vector2 a = p[i], b = p[(i + 1) % p.Length], e = b - a;
            float len = e.Length();
            if (len < 0.1f) continue;
            int code = len < 1.6f ? 6 : look;                  // a wall too narrow for a window
            float bays = Math.Max(1, MathF.Round(len / bay)), v0 = (bottom - ground) / high, v1 = (eave - ground) / high;
            Quad(to, At(a, bottom), At(b, bottom), At(b, eave), At(a, eave), new Vector2(e.Y, -e.X), 0, col, code, own, floors, new Vector2(0, v0), new Vector2(bays, v1));
            if (top > eave) Quad(to, At(a, eave), At(b, eave), At(b, top), At(a, top), new Vector2(e.Y, -e.X), 0, col, 6, own);
        }
    }

    private static void Cap(Batch to, Vector2[] p, float z, Color col, float own)
    {
        var t = Geometry2D.TriangulatePolygon(p);
        for (int i = 0; i + 2 < t.Length; i += 3) Tri(to, At(p[t[i]], z), At(p[t[i + 1]], z), At(p[t[i + 2]], z), Vector3.Up, col, 6, own);
    }

    private static void Box(Batch to, Vector2 c, Vector2 u, float len, float wide, float z0, float z1, Color col, int look, float own)
    {
        var w = new Vector2(-u.Y, u.X);
        Vector2[] p = [c - u * len / 2 - w * wide / 2, c + u * len / 2 - w * wide / 2, c + u * len / 2 + w * wide / 2, c - u * len / 2 + w * wide / 2];
        for (int i = 0; i < 4; i++)
        {
            var e = p[(i + 1) % 4] - p[i];
            Quad(to, At(p[i], z0), At(p[(i + 1) % 4], z0), At(p[(i + 1) % 4], z1), At(p[i], z1), new Vector2(e.Y, -e.X), 0, col, look, own);
        }
        Tri(to, At(p[0], z1), At(p[1], z1), At(p[2], z1), Vector3.Up, col, look, own);
        Tri(to, At(p[0], z1), At(p[2], z1), At(p[3], z1), Vector3.Up, col, look, own);
    }

    private static void Quad(Batch to, Vector3 a, Vector3 b, Vector3 c, Vector3 d, Vector2 outIso, int up, Color col, int look, float own, int floors = 1, Vector2 uv0 = default, Vector2 uv1 = default)
    {
        var n = up != 0 ? new Vector3(0, up, 0) : new Vector3(-outIso.Y, 0, -outIso.X).Normalized();
        Tri(to, a, b, c, n, col, look, own, floors, uv0, new Vector2(uv1.X, uv0.Y), uv1);
        Tri(to, a, c, d, n, col, look, own, floors, uv0, uv1, new Vector2(uv0.X, uv1.Y));
    }

    private static void Tri(Batch to, Vector3 a, Vector3 b, Vector3 c, Vector3 n, Color col, int look, float own, int floors = 1, Vector2 ua = default, Vector2 ub = default, Vector2 uc = default)
    {
        bool flip = (b - a).Cross(c - a).Dot(n) > 0;            // Godot's front face runs clockwise
        col.A = Math.Min(floors, 63) / 64f;
        foreach (var (v, uv) in flip ? new[] { (a, ua), (c, uc), (b, ub) } : new[] { (a, ua), (b, ub), (c, uc) })
        {
            to.V.Add(v); to.N.Add(n); to.C.Add(col); to.Uv.Add(uv); to.Uv2.Add(new Vector2(look, own));
        }
    }
}
