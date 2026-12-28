using System;
using System.Collections.Generic;
using Godot;
using Mat = Mx5Racing.BuildingKit.Mat;

namespace Mx5Racing;

/// <summary>Buildings, stands, water and bridges of a British circuit. Where they are and their outlines are map data
/// (OpenStreetMap, <c>track/geometry/uk_*_scene.json</c>); heights without a tag, colours and details are made up (KL-071).
/// Everything stands on the drawn ground (<see cref="TerrainBuilder.HeightIso"/>).</summary>
public partial class CircuitBuildings : Node3D
{
    /// <summary>Lamps that light the ground after dark, as in <see cref="ValeWorld"/>.</summary>
    public Godot.Collections.Array<Vector4> LampPoints { get; } = [];
    public int Buildings { get; private set; }
    public int Stands { get; private set; }
    /// <summary>Places where spectators sit: Godot position and the way they face (rotation.y).</summary>
    public Godot.Collections.Array<Vector4> Seated { get; } = [];
    public int Triangles { get; private set; }

    private static readonly Color Concrete = new(0.62f, 0.61f, 0.58f), White = new(0.90f, 0.90f, 0.88f), Dark = new(0.16f, 0.17f, 0.19f),
        Pane = new(0.20f, 0.27f, 0.33f), Metal = new(0.66f, 0.68f, 0.70f);
    private static readonly Color[] Walls = [new(0.72f, 0.74f, 0.74f), new(0.52f, 0.60f, 0.62f), new(0.60f, 0.64f, 0.52f), new(0.78f, 0.75f, 0.68f), new(0.46f, 0.52f, 0.60f)];
    private static readonly Color[] Bricks = [new(0.62f, 0.38f, 0.30f), new(0.66f, 0.52f, 0.40f), new(0.55f, 0.35f, 0.30f)];
    private static readonly Color[] Seats = [new(0.16f, 0.32f, 0.58f), new(0.70f, 0.16f, 0.15f), new(0.20f, 0.42f, 0.30f), new(0.80f, 0.80f, 0.78f)];

    private readonly ShaderMaterial _mat = new() { Shader = GD.Load<Shader>("res://godot/assets/track/building.gdshader") };
    private TerrainBuilder _g = null!;

    public void Build(Godot.Collections.Dictionary scene, TerrainBuilder ground, ObstacleField? obstacles)
    {
        _g = ground;
        int n = 0;
        foreach (Godot.Collections.Dictionary b in scene["buildings"].AsGodotArray())
        {
            var r = b["r"].AsFloat32Array();
            var to = b["to"].AsFloat32Array();
            var c = new Vector2(r[0], r[1]);
            var rng = new Random(300 + n++);
            string kind = (string)b["k"];
            float d = (float)b["d"], tall = b.ContainsKey("h") ? (float)b["h"] : 0f;
            var k = new BuildingKit(c, r[2], r[3], r[4]);
            float lo = 1e9f, hi = -1e9f;
            for (int s = 0; s < 4; s++)
                foreach (float t in new[] { -0.5f, -0.25f, 0f, 0.25f, 0.5f })
                { var p = k.OnMap(s, t * k.WallLength(s), 0); float h = _g.HeightIso(p.X, p.Y); lo = Math.Min(lo, h); hi = Math.Max(hi, h); }
            // The wall that looks at the track.
            var dir = new Vector2(to[0], to[1]) - c;
            int front = 0;
            float best = -9;
            for (int s = 0; s < 4; s++)
            {
                float f = (k.OnMap(s, 0, 1) - k.OnMap(s, 0, 0)).Dot(dir.Normalized()) + (s < 2 ? 0.25f : 0f);
                if (f > best) { best = f; front = s; }
            }
            if (kind == "shed" && k.Len * k.Wid < 230 && d > 60 && k.Len < 24 && k.Wid > 4.5f) kind = "house";
            if (k.Len * k.Wid < 18 && kind != "stand") kind = "cabin";
            if (kind == "stand") Stand(k, front < 2 ? front : 0, lo, hi, tall, rng);
            else if (b.ContainsKey("p")) Outline(k, Points(b["p"]), kind, lo, hi, tall, rng);
            else
                switch (kind)
                {
                    case "garages": Garages(k, front, lo, hi, tall, d, rng); break;
                    case "tower": Block(k, front, lo, hi, Math.Max(tall, k.Len > 30 ? 7.5f : 10.5f), true, rng); break;
                    case "office": Block(k, front, lo, hi, tall > 0 ? tall : k.Wid > 24 ? 10.5f : 7.2f, false, rng); break;
                    case "house": House(k, front, lo, hi, tall, rng); break;
                    case "cabin": Cabin(k, front, lo, hi, rng); break;
                    case "roof": Canopy(k, lo, hi); break;
                    default: Shed(k, front, lo, hi, tall, rng); break;
                }
            Add(k, kind == "stand" ? "Stand" : "Building", Math.Max(k.Len, k.Wid) < 25 ? 1100f : 0f);
            Buildings++;
            obstacles?.AddBoxIso(c.X, c.Y, r[2], r[3] / 2 + ObstacleField.WallTrim, r[4] / 2 + ObstacleField.WallTrim, true);
        }
        foreach (var w in scene["water"].AsGodotArray()) Pond(Points(w));
        foreach (var l in scene["lamps"].AsGodotArray())
        {
            var p = l.AsFloat32Array();
            LampPost(new Vector2(p[0], p[1]));
        }
    }

    private static Vector2[] Points(Variant v)
    {
        var a = v.AsGodotArray();
        var o = new Vector2[a.Count];
        for (int i = 0; i < o.Length; i++) { var q = a[i].AsFloat32Array(); o[i] = new Vector2(q[0], q[1]); }
        return o;
    }

    private void Add(BuildingKit k, string name, float seen)
    {
        var mi = k.Instance(name + GetChildCount(), _mat);
        if (seen > 0) mi.VisibilityRangeEnd = seen;
        AddChild(mi);
        Triangles += k.Triangles;
    }

    private void Light(BuildingKit k, int side, float t, float z)
    {
        k.Panel(side, t, 0.6f, z, z + 0.08f, 0.44f, Colors.White, Mat.Lamp, 0.1f);
        if (LampPoints.Count >= 60) return;            // real lights cost; the lamps themselves glow anyway
        var p = k.OnMap(side, t, 1.4f);
        LampPoints.Add(new Vector4(-p.Y, z, -p.X, 14f));
    }

    private static Color Pick(Color[] c, Random r) => c[r.Next(c.Length)];

    /// <summary>Flat roof with a raised edge.</summary>
    private static void FlatRoof(BuildingKit k, float z, Color trim, float over = 0.25f)
    {
        float hl = k.Len / 2 + over, hw = k.Wid / 2 + over;
        k.Box(new Vector3(-hl, -hw, z), new Vector3(hl, hw, z + 0.55f), trim, topCol: new Color(0.42f, 0.43f, 0.44f));
        k.Quad(new Vector3(-hl, -hw, z), new Vector3(hl, -hw, z), new Vector3(hl, hw, z), new Vector3(-hl, hw, z), new Vector3(0, 0, -1), ValeWorld.Shade(trim, 0.8f));
    }

    private void Shed(BuildingKit k, int front, float lo, float hi, float tall, Random rng)
    {
        float eave = hi + (tall > 3 ? tall : Math.Clamp(3.6f + 0.16f * k.Wid, 4.2f, 8.5f));
        var wall = Pick(Walls, rng);
        ValeWorld.Shell(k, lo, eave, hi + 1.0f, wall, Mat.Cladding, ValeWorld.Shade(wall, 0.82f), White, Math.Clamp(0.14f * k.Wid, 0.8f, 3.2f), k.Len > 20);
        float len = k.WallLength(front);
        int n = Math.Clamp((int)(len / 11), 1, 6);
        for (int i = 0; i < n; i++)
        {
            float t = -len / 2 + (i + 0.5f) * len / n;
            k.Panel(front, t, 4.5f, lo - 0.4f, hi + 3.75f, 0.10f, Dark);
            k.Panel(front, t, 4.0f, lo - 0.4f, hi + 3.5f, 0.14f, new Color(0.30f, 0.40f, 0.52f), Mat.Roller);
            if (i % 2 == 0) Light(k, front, t, Math.Min(hi + 4.1f, eave - 0.2f));
        }
        for (int s = 0; s < 4; s++)
        {
            if (s == front) continue;
            float wl = k.WallLength(s);
            for (float t = -wl / 2 + 3; t < wl / 2 - 2; t += 6.5f) ValeWorld.Window(k, s, t, 2.2f, eave - 1.7f, 0.9f, rng.NextDouble() < 0.4);
        }
    }

    private static void House(BuildingKit k, int front, float lo, float hi, float tall, Random rng)
    {
        bool two = tall > 5 || k.Len * k.Wid > 60 && rng.NextDouble() < 0.55;
        float eave = hi + (two ? 5.1f : 2.7f);
        var brick = Pick(Bricks, rng);
        ValeWorld.Shell(k, lo, eave, hi + 0.3f, brick, Mat.Brick, new Color(0.42f, 0.32f, 0.28f), White, Math.Clamp(0.36f * k.Wid, 1.3f, 3.4f), false);
        for (int s = 0; s < 4; s++)
        {
            float len = k.WallLength(s);
            int n = Math.Max(1, (int)(len / 3.4f));
            for (int i = 0; i < n; i++)
            {
                float t = -len / 2 + (i + 0.5f) * len / n;
                if (s == front && i == n / 2) ValeWorld.Door(k, s, t, hi, new Color(0.22f, 0.32f, 0.42f));
                else ValeWorld.Window(k, s, t, 1.2f, hi + 0.95f, 1.15f, rng.NextDouble() < 0.4);
                if (two) ValeWorld.Window(k, s, t, 1.2f, hi + 3.45f, 1.1f, rng.NextDouble() < 0.4);
            }
        }
        k.Box(new Vector3(k.Len * 0.3f - 0.4f, -0.35f, eave), new Vector3(k.Len * 0.3f + 0.4f, 0.35f, eave + 0.36f * k.Wid + 0.9f), ValeWorld.Shade(brick, 0.85f), Mat.Brick);
    }

    private static void Cabin(BuildingKit k, int front, float lo, float hi, Random rng)
    {
        float hl = k.Len / 2, hw = k.Wid / 2;
        k.Box(new Vector3(-hl, -hw, lo - 0.5f), new Vector3(hl, hw, hi + 2.6f), Pick(Walls, rng), Mat.Cladding);
        FlatRoof(k, hi + 2.6f, White, 0.12f);
        if (k.WallLength(front) > 1.6f) k.Panel(front, 0, k.WallLength(front) * 0.6f, hi + 1.1f, hi + 2.1f, 0.06f, Pane, Mat.LitGlass);
    }

    private static void Canopy(BuildingKit k, float lo, float hi)
    {
        FlatRoof(k, hi + 4.2f, White, 0f);
        for (float t = -k.Len / 2 + 0.4f; t <= k.Len / 2 - 0.3f; t += Math.Max(4f, (k.Len - 0.8f) / 4))
            foreach (float y in new[] { -k.Wid / 2 + 0.4f, k.Wid / 2 - 0.4f }) k.Post(new Vector2(t, y), 0.12f, lo - 0.5f, hi + 4.2f, Metal);
    }

    /// <summary>Offices, suites and race control: a band of glass on every floor, a flat roof; `tower` glazes the top floor all round.</summary>
    private void Block(BuildingKit k, int front, float lo, float hi, float tall, bool tower, Random rng)
    {
        float hl = k.Len / 2, hw = k.Wid / 2, top = hi + tall;
        var wall = rng.NextDouble() < 0.5 ? White : Pick(Walls, rng);
        k.Box(new Vector3(-hl, -hw, lo - 1f), new Vector3(hl, hw, top), wall, Mat.Cladding, top: false);
        k.Box(new Vector3(-hl - 0.05f, -hw - 0.05f, lo - 1f), new Vector3(hl + 0.05f, hw + 0.05f, hi + 0.4f), Concrete);
        int floors = Math.Max(1, (int)(tall / 3.3f));
        for (int s = 0; s < 4; s++)
        {
            float len = k.WallLength(s);
            if (len < 2.4f) continue;
            for (int f = 0; f < floors; f++)
            {
                float z = hi + f * tall / floors + 0.9f;
                bool full = tower && f == floors - 1 || s == front && f > 0;
                float h = full ? tall / floors - 1.0f : 1.35f;
                if (full)
                {
                    k.Panel(s, 0, len - 0.5f, z - 0.35f, z - 0.35f + h, 0.08f, Pane, Mat.LitGlass);
                    for (float t = -len / 2 + 2.2f; t < len / 2 - 1; t += 2.2f) k.Panel(s, t, 0.08f, z - 0.35f, z - 0.35f + h, 0.12f, White);
                }
                else
                    for (float t = -len / 2 + 1.8f; t < len / 2 - 1.2f; t += 3.4f) ValeWorld.Window(k, s, t, 2.2f, z, h, rng.NextDouble() < 0.5);
                if (s == front && f > 0 && !tower)      // balcony
                {
                    k.Panel(s, 0, len - 0.4f, z - 0.75f, z - 0.55f, 1.5f, Concrete);
                    k.Panel(s, 0, len - 0.4f, z + 0.35f, z + 0.42f, 1.5f, Metal, from: 1.42f);
                }
            }
        }
        ValeWorld.Door(k, front, Math.Min(2f, k.WallLength(front) * 0.2f), hi, new Color(0.20f, 0.33f, 0.45f));
        Light(k, front, 0, hi + 2.9f);
        FlatRoof(k, top, tower ? new Color(0.24f, 0.36f, 0.48f) : White, tower ? 0.7f : 0.25f);
        for (int i = 0; i < Math.Min(6, (int)(k.Len / 14)); i++)       // plant on the roof
        {
            float x = -hl + (i + 0.5f) * k.Len / Math.Max(1, (int)(k.Len / 14));
            k.Box(new Vector3(x - 1.2f, -0.9f, top + 0.4f), new Vector3(x + 1.2f, 0.9f, top + 1.6f), Metal);
        }
    }

    /// <summary>Pit garages: a door every bay on the track side, a coloured band over them, glass and a balcony above when it is deep enough.</summary>
    private void Garages(BuildingKit k, int front, float lo, float hi, float tall, float d, Random rng)
    {
        float hl = k.Len / 2, hw = k.Wid / 2;
        bool upper = tall > 5.5f || tall == 0 && k.Wid > 9f && k.Len > 60f;
        float top = hi + (upper ? 7.4f : 4.3f);
        k.Box(new Vector3(-hl, -hw, lo - 1f), new Vector3(hl, hw, top), White, Mat.Cladding, top: false);
        var band = Pick(Seats, rng);
        foreach (int s in front < 2 ? new[] { front, 1 - front } : new[] { front })
        {
            float len = k.WallLength(s);
            int n = Math.Max(1, (int)(len / 5.4f));
            for (int i = 0; i < n; i++)
            {
                float t = -len / 2 + (i + 0.5f) * len / n;
                bool open = s == front && rng.NextDouble() < 0.35;
                k.Panel(s, t, 4.5f, lo - 0.4f, hi + 3.2f, 0.06f, Dark);
                k.Panel(s, t, 4.1f, open ? hi + 2.5f : lo - 0.4f, hi + 3.1f, 0.10f, open ? new Color(0.85f, 0.86f, 0.86f) : new Color(0.74f, 0.76f, 0.78f), Mat.Roller);
                if (i % 3 == 0) Light(k, s, t, hi + 3.55f);
            }
            k.Panel(s, 0, len, hi + 3.35f, hi + 4.0f, 0.14f, band);
            if (!upper) continue;
            k.Panel(s, 0, len - 0.6f, hi + 4.7f, hi + 6.7f, 0.08f, Pane, Mat.LitGlass);
            for (float t = -len / 2 + 2.7f; t < len / 2 - 1; t += 2.7f) k.Panel(s, t, 0.1f, hi + 4.7f, hi + 6.7f, 0.13f, White);
            if (s != front) continue;
            k.Panel(s, 0, len, hi + 4.0f, hi + 4.2f, 1.6f, Concrete);
            k.Panel(s, 0, len, hi + 5.1f, hi + 5.17f, 1.6f, Metal, from: 1.52f);
            for (float t = -len / 2 + 0.2f; t < len / 2; t += 2.7f) k.Panel(s, t, 0.06f, hi + 4.2f, hi + 5.1f, 1.58f, Metal, from: 1.53f);
        }
        FlatRoof(k, top, White, 0.35f);
    }

    /// <summary>Stand: rows of seats rising away from the track, a clad back, a roof on posts when it is deep enough.</summary>
    private void Stand(BuildingKit k, int front, float lo, float hi, float tall, Random rng)
    {
        Stands++;
        float hl = k.Len / 2, hw = k.Wid / 2, e = front == 0 ? 1 : -1;       // the front edge is at y = e·hw
        int rows = Math.Clamp((int)(k.Wid / 0.85f), 3, 26);
        float deep = k.Wid / rows, rise = Math.Min(0.42f, 9.5f / rows), z = hi + 0.9f;
        var one = Pick(Seats, rng);
        var two = Seats[3] == one ? Seats[0] : Seats[3];
        int blocks = Math.Max(1, (int)(k.Len / 14));
        for (int r = 0; r < rows; r++)
        {
            float y0 = e * (hw - r * deep), y1 = e * (hw - (r + 1) * deep), t = z + r * rise;
            // riser and tread
            k.Quad(new Vector3(-hl, y0, t - rise), new Vector3(hl, y0, t - rise), new Vector3(hl, y0, t), new Vector3(-hl, y0, t), new Vector3(0, e, 0), Concrete);
            k.Quad(new Vector3(-hl, y0, t), new Vector3(hl, y0, t), new Vector3(hl, y1, t), new Vector3(-hl, y1, t), new Vector3(0, 0, 1), ValeWorld.Shade(Concrete, 0.9f));
            for (int b = 0; b < blocks; b++)
            {
                float x0 = -hl + b * k.Len / blocks + 0.6f, x1 = -hl + (b + 1) * k.Len / blocks - 0.6f;
                float ya = e * (hw - r * deep - 0.42f * deep), yb = e * (hw - r * deep - 0.95f * deep);
                var col = (b + r / 6) % 3 == 1 ? two : one;
                for (float x = x0 + 0.4f; x < x1 - 0.2f; x += 0.62f)
                {
                    if (rng.NextDouble() > 0.42) continue;
                    var m = k.Map(x + 0.12f * (float)rng.NextDouble(), 0.5f * (ya + yb));
                    var to = k.Map(0, e) - k.Map(0, 0);          // ISO direction the seats face
                    Seated.Add(new Vector4(-m.Y, t + 0.42f, -m.X, Mathf.Atan2(-to.Y, -to.X)));
                }
                k.Quad(new Vector3(x0, ya, t + 0.40f), new Vector3(x1, ya, t + 0.40f), new Vector3(x1, yb, t + 0.40f), new Vector3(x0, yb, t + 0.40f), new Vector3(0, 0, 1), col);
                k.Quad(new Vector3(x0, yb, t + 0.40f), new Vector3(x1, yb, t + 0.40f), new Vector3(x1, yb, t + 0.78f), new Vector3(x0, yb, t + 0.78f), new Vector3(0, e, 0.2f), col);
            }
        }
        float top = z + rows * rise, back = -e * hw;
        k.Quad(new Vector3(-hl, e * hw, lo - 1f), new Vector3(hl, e * hw, lo - 1f), new Vector3(hl, e * hw, z), new Vector3(-hl, e * hw, z), new Vector3(0, e, 0), ValeWorld.Shade(Concrete, 0.85f));
        k.Quad(new Vector3(-hl, back, lo - 1f), new Vector3(hl, back, lo - 1f), new Vector3(hl, back, top + 0.9f), new Vector3(-hl, back, top + 0.9f), new Vector3(0, -e, 0), Walls[1], Mat.Cladding);
        k.Quad(new Vector3(-hl, back, top), new Vector3(hl, back, top), new Vector3(hl, back, top + 0.9f), new Vector3(-hl, back, top + 0.9f), new Vector3(0, e, 0), Walls[1], Mat.Cladding);
        foreach (float x in new[] { -hl, hl })
        {
            var o = new Vector3(MathF.Sign(x), 0, 0);
            k.Quad(new Vector3(x, e * hw, lo - 1f), new Vector3(x, back, lo - 1f), new Vector3(x, back, top), new Vector3(x, e * hw, z), o, Walls[1], Mat.Cladding);
        }
        k.Box(new Vector3(-hl, Math.Min(e * hw, e * (hw + 0.06f)), z + 0.95f), new Vector3(hl, Math.Max(e * hw, e * (hw + 0.06f)), z + 1.02f), Metal);
        for (float x = -hl + 0.1f; x < hl; x += 2.5f) k.Post(new Vector2(x, e * hw), 0.03f, z - 0.1f, z + 1.0f, Metal);
        if (k.Wid < 8f && tall < 7f) return;
        float roofZ = Math.Max(top + 2.6f, hi + tall), fy = e * (hw + 0.8f), fz = roofZ + 1.1f;
        var th = new Vector3(0, 0, 0.22f);
        Vector3 a1 = new(-hl - 0.4f, fy, fz), b1 = new(hl + 0.4f, fy, fz), c1 = new(hl + 0.4f, back, roofZ), d1 = new(-hl - 0.4f, back, roofZ);
        k.Quad(a1 + th, b1 + th, c1 + th, d1 + th, new Vector3(0, 0, 1), White, Mat.Cladding);
        k.Quad(a1, b1, c1, d1, new Vector3(0, 0, -1), new Color(0.74f, 0.75f, 0.75f));
        k.Quad(a1, b1, b1 + th, a1 + th, new Vector3(0, e, 0), one);
        k.Quad(b1, c1, c1 + th, b1 + th, new Vector3(1, 0, 0), one);
        k.Quad(a1, d1, d1 + th, a1 + th, new Vector3(-1, 0, 0), one);
        int posts = Math.Max(2, (int)(k.Len / 9) + 1);
        for (int i = 0; i < posts; i++)
        {
            float x = -hl + 0.3f + i * (k.Len - 0.6f) / (posts - 1);
            k.Post(new Vector2(x, back + e * 0.3f), 0.16f, top - 0.5f, roofZ + 0.05f, Metal);
            float my = e * (hw - 0.62f * k.Wid);
            k.Post(new Vector2(x, my), 0.11f, z + 0.6f * rows * rise, roofZ + 0.42f, Metal);
        }
    }

    /// <summary>A building that is no rectangle: walls round its outline, a flat roof.</summary>
    private void Outline(BuildingKit frame, Vector2[] map, string kind, float lo, float hi, float tall, Random rng)
    {
        var c = frame.Map(0, 0);
        Vector2 u = (frame.Map(1, 0) - c), w = (frame.Map(0, 1) - c);
        var p = new Vector2[map.Length];
        for (int i = 0; i < p.Length; i++) p[i] = new Vector2((map[i] - c).Dot(u), (map[i] - c).Dot(w));
        bool glass = kind is "office" or "tower" or "garages";
        float h = tall > 3 ? tall : kind == "house" ? 5.2f : glass ? 7.2f : 5.4f, top = hi + h;
        var wall = kind == "house" ? Pick(Bricks, rng) : glass ? White : Pick(Walls, rng);
        var mat = kind == "house" ? Mat.Brick : Mat.Cladding;
        int floors = Math.Max(1, (int)(h / 3.3f));
        for (int i = 0; i < p.Length; i++)
        {
            Vector2 a = p[i], b = p[(i + 1) % p.Length], e = b - a;
            float len = e.Length();
            if (len < 0.05f) continue;
            e /= len;
            var o = new Vector3(e.Y, -e.X, 0);        // outlines run anticlockwise
            Vector3 V(float t, float z, float off) => new(a.X + e.X * t + o.X * off, a.Y + e.Y * t + o.Y * off, z);
            k4(0, len, lo - 1f, top + 0.5f, 0, wall, mat);
            k4(0, len, top + 0.1f, top + 0.5f, 0.05f, White, Mat.Plain);
            for (int f = 0; f < floors && len > 3f; f++)
            {
                float z = hi + f * h / floors + 1.0f;
                if (glass && f > 0) { k4(0.4f, len - 0.4f, z - 0.3f, z + 1.6f, 0.05f, Pane, Mat.LitGlass); continue; }
                int n = Math.Max(1, (int)(len / 4f));
                for (int j = 0; j < n; j++)
                {
                    float m = (j + 0.5f) * len / n;
                    k4(m - 0.85f, m + 0.85f, z - 0.08f, z + 1.28f, 0.03f, White, Mat.Plain);
                    k4(m - 0.75f, m + 0.75f, z, z + 1.2f, 0.05f, Pane, rng.NextDouble() < 0.4 ? Mat.LitGlass : Mat.Glass);
                }
            }
            void k4(float t0, float t1, float z0, float z1, float off, Color col, Mat m) => frame.Quad(V(t0, z0, off), V(t1, z0, off), V(t1, z1, off), V(t0, z1, off), o, col, m);
        }
        var tri = Geometry2D.TriangulatePolygon(p);
        for (int i = 0; i + 2 < tri.Length; i += 3)
            frame.Tri(new Vector3(p[tri[i]].X, p[tri[i]].Y, top), new Vector3(p[tri[i + 1]].X, p[tri[i + 1]].Y, top), new Vector3(p[tri[i + 2]].X, p[tri[i + 2]].Y, top), new Vector3(0, 0, 1), new Color(0.42f, 0.43f, 0.44f));
    }

    /// <summary>Footbridge over the track at Godot point <paramref name="road"/>: a deck with solid sides, a leg and stairs' foot each side.</summary>
    public void Bridge(Vector3 road, float yaw, float half, float wide)
    {
        float w = Math.Clamp(wide, 2.6f, 9f) / 2, z = road.Y + 5.6f;
        var k = new BuildingKit(new Vector2(-road.Z, -road.X), yaw, half * 2, w * 2);
        k.Box(new Vector3(-half, -w, z), new Vector3(half, w, z + 0.5f), Concrete);
        k.Quad(new Vector3(-half, -w, z), new Vector3(half, -w, z), new Vector3(half, w, z), new Vector3(-half, w, z), new Vector3(0, 0, -1), ValeWorld.Shade(Concrete, 0.8f));
        foreach (float y in new[] { -w, w })
        {
            k.Box(new Vector3(-half, y - 0.05f, z + 0.5f), new Vector3(half, y + 0.05f, z + 1.7f), new Color(0.24f, 0.36f, 0.48f), Mat.Cladding);
            k.Box(new Vector3(-half, y - 0.09f, z + 1.7f), new Vector3(half, y + 0.09f, z + 1.8f), White);
        }
        foreach (float x in new[] { -half + 0.5f, half - 0.5f })
        {
            var p = k.Map(x, 0);
            float g = _g.HeightIso(p.X, p.Y) - 1f;
            k.Box(new Vector3(x - 0.5f, -w * 0.8f, g), new Vector3(x + 0.5f, w * 0.8f, z), Concrete);
            float s = MathF.Sign(x);
            for (int i = 0; i < 14; i++)        // steps down, away from the track
            {
                float a = x + s * (0.5f + i * 0.55f), zt = z + 0.5f - (i + 1) * (z - g - 0.8f) / 14f;
                k.Box(new Vector3(Math.Min(a, a + s * 0.55f), -1f, zt - 0.6f), new Vector3(Math.Max(a, a + s * 0.55f), 1f, zt), ValeWorld.Shade(Concrete, 0.92f));
            }
        }
        Add(k, "Bridge", 0);
    }

    private void Pond(Vector2[] p)
    {
        float lo = 1e9f;
        foreach (var q in p) lo = Math.Min(lo, _g.HeightIso(q.X, q.Y));
        float level = lo + 0.12f;
        var tri = Geometry2D.TriangulatePolygon(p);
        var k = new BuildingKit(Vector2.Zero, 0, 1, 1);
        for (int i = 0; i + 2 < tri.Length; i += 3)
            k.Tri(new Vector3(p[tri[i]].X, p[tri[i]].Y, level), new Vector3(p[tri[i + 1]].X, p[tri[i + 1]].Y, level), new Vector3(p[tri[i + 2]].X, p[tri[i + 2]].Y, level), new Vector3(0, 0, 1), new Color(0.30f, 0.45f, 0.50f), Mat.Glass);
        if (tri.Length > 2) Add(k, "Water", 0);
    }

    private void LampPost(Vector2 p)
    {
        float g = _g.HeightIso(p.X, p.Y);
        var k = new BuildingKit(p, 0, 1, 1);
        k.Post(Vector2.Zero, 0.08f, g - 0.3f, g + 6f, Metal);
        k.Box(new Vector3(-0.15f, -0.5f, g + 6f), new Vector3(0.15f, 0.5f, g + 6.12f), Dark);
        k.Box(new Vector3(-0.12f, -0.45f, g + 5.95f), new Vector3(0.12f, 0.45f, g + 6f), Colors.White, Mat.Lamp);
        Add(k, "Lamp", 500f);
        if (LampPoints.Count < 60) LampPoints.Add(new Vector4(-p.Y, g + 5.9f, -p.X, 16f));
    }
}
