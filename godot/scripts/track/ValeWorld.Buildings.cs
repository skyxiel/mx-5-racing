using System;
using System.Collections.Generic;
using Godot;
using Mat = Mx5Racing.BuildingKit.Mat;

namespace Mx5Racing;

/// <summary>The buildings of Vale: 34 sheds and offices, the workshop, what stands beside them, and the lamps. Where they stand
/// and how big they are is map data (OpenStreetMap outlines); how they look is made up.</summary>
public partial class ValeWorld
{
    private readonly ShaderMaterial _buildingMat = new() { Shader = GD.Load<Shader>("res://godot/assets/track/building.gdshader") };

    /// <summary>Lamps that light the ground after dark: Godot x, y, z and reach [m].</summary>
    public Godot.Collections.Array<Vector4> LampPoints { get; } = [];
    /// <summary>Yard items and posts that stop the car, added with the buildings (self-test).</summary>
    public int YardItems { get; private set; }

    private static readonly Color Concrete = new(0.62f, 0.61f, 0.58f), Frame = new(0.90f, 0.90f, 0.88f), Dark = new(0.16f, 0.17f, 0.19f),
        Pane = new(0.20f, 0.27f, 0.33f), Metal = new(0.66f, 0.68f, 0.70f), Yellow = new(0.95f, 0.76f, 0.10f);

    private void Lamp(Vector2 p, float z, float reach) { var g = G(p.X, p.Y, z); LampPoints.Add(new Vector4(g.X, g.Y, g.Z, reach)); }

    private ShaderMaterial LampMaterial()
    {
        // Plain mesh without the kit's codes: a small shader that is lamp-white by day and glows after dark.
        var m = new ShaderMaterial { Shader = new Shader { Code = "shader_type spatial; global uniform float night; void fragment() { ALBEDO = vec3(0.86, 0.85, 0.78); ROUGHNESS = 0.4; EMISSION = vec3(1.0, 0.86, 0.62) * 5.0 * night; }" } };
        return m;
    }

    private void BuildBuildings()
    {
        var node = new Node3D { Name = "Sheds" };
        AddChild(node);
        int bi = 0;
        foreach (Godot.Collections.Dictionary b in _world["buildings"].AsGodotArray())
        {
            Vector2 c = V2(b["centre_xy"]);
            float yaw = (float)(double)b["yaw_rad"], l = (float)(double)b["length_m"], w = (float)(double)b["width_m"];
            var k = new BuildingKit(c, yaw, l, w);
            float lo = H(c.X, c.Y), hi = lo;
            for (int s = 0; s < 4; s++)
                foreach (float t in new[] { -0.5f, 0f, 0.5f })
                { var p = k.OnMap(s, t * k.WallLength(s), 0); float h = H(p.X, p.Y); lo = Math.Min(lo, h); hi = Math.Max(hi, h); }
            var rng = new Random(100 + bi);
            if (l * w < 260 || w < 9) Office(k, lo, hi, rng);
            else Shed(k, lo, hi, bi, rng);
            bi++;
            var mi = k.Instance("Building" + bi, _buildingMat);
            node.AddChild(mi);
            TriangleCount += k.Triangles;
            Obstacles.AddBoxIso(c.X, c.Y, yaw, l / 2 + ObstacleField.WallTrim, w / 2 + ObstacleField.WallTrim, true);
        }
    }

    /// <summary>The wall nearest to a road or yard: the one with the doors.</summary>
    private int FrontWall(BuildingKit k)
    {
        int best = 0; float near = float.MaxValue;
        for (int s = 0; s < 4; s++)
            for (float d = 2; d < 90 && d < near; d += 2)
            {
                var p = k.OnMap(s, 0, d);
                if (Field!.RawSurfaceAt(p.X, p.Y) == 1) continue;
                near = d; best = s;
            }
        return best;
    }

    internal static Color Shade(Color c, float f) => new(c.R * f, c.G * f, c.B * f);

    /// <summary>Walls, base, corner trims, gutters with downpipes, and a low-pitch roof with ridge and rooflights.</summary>
    internal static void Shell(BuildingKit k, float lo, float eave, float baseTop, Color wall, Mat wallMat, Color roof, Color trim, float pitch, bool rooflights)
    {
        float hl = k.Len / 2, hw = k.Wid / 2, bottom = lo - 1f;
        k.Box(new Vector3(-hl, -hw, bottom), new Vector3(hl, hw, eave), wall, wallMat, top: false);
        k.Box(new Vector3(-hl - 0.06f, -hw - 0.06f, bottom), new Vector3(hl + 0.06f, hw + 0.06f, baseTop), wallMat == Mat.Brick ? Shade(wall, 0.75f) : new Color(0.50f, 0.40f, 0.35f), Mat.Brick, topCol: Concrete);
        for (int s = 0; s < 2; s++)
        {
            float e = s == 0 ? 1 : -1;
            // Gable ends.
            k.Tri(new Vector3(e * hl, -hw, eave), new Vector3(e * hl, hw, eave), new Vector3(e * hl, 0, eave + pitch), new Vector3(e, 0, 0), wall, wallMat);
            // Roof slope, its edges, and the underside of the overhang.
            const float over = 0.45f;
            float drop = pitch * over / hw, y = e * (hw + over), x = hl + over;
            Vector3 a = new(-x, y, eave - drop), b = new(x, y, eave - drop), c = new(x, 0, eave + pitch), d = new(-x, 0, eave + pitch);
            var t = new Vector3(0, 0, 0.14f);
            k.Quad(a + t, b + t, c + t, d + t, new Vector3(0, 0, 1), roof, Mat.Cladding);
            k.Quad(a, b, c, d, new Vector3(0, 0, -1), Shade(roof, 0.8f));
            k.Quad(a, b, b + t, a + t, new Vector3(0, e, 0), trim);
            k.Quad(b, c, c + t, b + t, new Vector3(1, 0, 0), trim);
            k.Quad(a, d, d + t, a + t, new Vector3(-1, 0, 0), trim);
            // Gutter along the eaves, a downpipe near each end.
            float gy = e * (hw + over + 0.07f);
            k.Box(new Vector3(-x, Math.Min(gy, gy - e * 0.14f), eave - drop - 0.06f), new Vector3(x, Math.Max(gy, gy - e * 0.14f), eave - drop + 0.10f), Shade(trim, 0.85f));
            foreach (float px in new[] { -hl + 0.6f, hl - 0.6f })
                k.Post(new Vector2(px, e * (hw + 0.12f)), 0.07f, bottom, eave, Shade(trim, 0.85f));
            if (rooflights)
            {
                int n = Math.Max(1, (int)(k.Len / 9));
                for (int i = 0; i < n; i++)
                {
                    float cx = -hl + (i + 0.5f) * k.Len / n;
                    Vector3 R(float rx, float f) => new(rx, e * hw * f, eave + pitch * (1 - f) + 0.19f);
                    k.Quad(R(cx - 0.6f, 0.82f), R(cx + 0.6f, 0.82f), R(cx + 0.6f, 0.25f), R(cx - 0.6f, 0.25f), new Vector3(0, 0, 1), new Color(0.80f, 0.86f, 0.88f), Mat.Plain);
                }
            }
            foreach (float f in new[] { -1f, 1f })   // corner trims
                k.Box(new Vector3(Math.Min(e * hl, e * (hl + 0.05f)) - 0.02f, f * hw - 0.13f, baseTop), new Vector3(Math.Max(e * hl, e * (hl + 0.05f)) + 0.02f, f * hw + 0.13f, eave), trim);
        }
        k.Box(new Vector3(-hl - 0.45f, -0.22f, eave + pitch + 0.05f), new Vector3(hl + 0.45f, 0.22f, eave + pitch + 0.24f), trim);
    }

    internal static void Window(BuildingKit k, int side, float t, float w, float z, float h, bool lit)
    {
        k.Panel(side, t, w + 0.16f, z - 0.08f, z + h + 0.08f, 0.07f, Frame);
        k.Panel(side, t, w, z, z + h, 0.09f, Pane, lit ? Mat.LitGlass : Mat.Glass);
        k.Panel(side, t, 0.06f, z, z + h, 0.11f, Frame);
        k.Panel(side, t, w + 0.3f, z - 0.16f, z - 0.08f, 0.16f, Concrete);
    }

    /// <summary>Roller door in its frame, with a lamp over it and a yellow post each side.</summary>
    private void RollerDoor(BuildingKit k, int side, float t, float z, float w, float h, Color col, bool posts, bool light)
    {
        k.Panel(side, t, w + 0.5f, z - 0.4f, z + h + 0.25f, 0.10f, Dark);
        k.Panel(side, t, w, z - 0.4f, z + h, 0.14f, col, Mat.Roller);
        k.Panel(side, t, w + 0.7f, z + h + 0.1f, z + h + 0.55f, 0.42f, Shade(col, 0.7f));
        k.Panel(side, t, 0.7f, z + h + 0.75f, z + h + 0.95f, 0.45f, Metal);
        k.Panel(side, t, 0.6f, z + h + 0.68f, z + h + 0.76f, 0.44f, Colors.White, Mat.Lamp, 0.1f);
        if (light) Lamp(k.OnMap(side, t, 1.4f), z + h + 0.7f, 14f);
        if (!posts) return;
        foreach (float e in new[] { -1f, 1f })
        {
            float pt = t + e * (w / 2 + 0.55f);
            var p = k.OnMap(side, pt, 0.9f);
            float g = H(p.X, p.Y);
            k.Post(k.On(side, pt, 0.9f), 0.10f, g - 0.3f, g + 1.0f, Yellow);
            k.Post(k.On(side, pt, 0.9f), 0.105f, g + 0.62f, g + 0.80f, Dark);
            Solid(p, 0, 0.10f, 0);
        }
    }

    /// <summary>Door for people: frame, leaf with a small pane, step, canopy.</summary>
    internal static void Door(BuildingKit k, int side, float t, float z, Color col)
    {
        k.Panel(side, t, 1.2f, z - 0.4f, z + 2.2f, 0.06f, Frame);
        k.Panel(side, t, 0.98f, z - 0.4f, z + 2.08f, 0.10f, col);
        k.Panel(side, t, 0.34f, z + 1.25f, z + 1.85f, 0.12f, Pane, Mat.LitGlass);
        k.Panel(side, t + 0.36f, 0.05f, z + 0.95f, z + 1.12f, 0.16f, Metal);
        k.Panel(side, t, 1.5f, z - 0.4f, z + 0.08f, 0.8f, Concrete);
        k.Panel(side, t, 1.6f, z + 2.35f, z + 2.45f, 0.9f, Dark);
    }

    private void Solid(Vector2 p, float yaw, float hl, float hw)
    {
        if (hw <= 0) Obstacles.AddCircleIso(p.X, p.Y, hl); else Obstacles.AddBoxIso(p.X, p.Y, yaw, hl, hw);
        YardItems++;
    }

    private void Shed(BuildingKit k, float lo, float hi, int index, Random rng)
    {
        Color[] walls = [new(0.60f, 0.64f, 0.62f), new(0.72f, 0.69f, 0.61f), new(0.42f, 0.53f, 0.62f), new(0.73f, 0.75f, 0.76f), new(0.45f, 0.54f, 0.44f), new(0.66f, 0.58f, 0.48f)];
        Color[] doors = [new(0.23f, 0.38f, 0.58f), new(0.60f, 0.20f, 0.17f), new(0.82f, 0.83f, 0.82f), new(0.22f, 0.42f, 0.30f), new(0.36f, 0.38f, 0.41f)];
        Color wall = walls[index % walls.Length], door = doors[(index * 3 + 1) % doors.Length], trim = index % 2 == 0 ? Shade(door, 0.8f) : new Color(0.32f, 0.34f, 0.37f);
        Color roof = index % 3 == 0 ? new Color(0.46f, 0.50f, 0.53f) : new Color(0.36f, 0.39f, 0.42f);
        float eave = hi + 6f, pitch = Math.Clamp(0.12f * k.Wid, 1.2f, 2.8f), baseTop = hi + 0.9f;
        Shell(k, lo, eave, baseTop, wall, Mat.Cladding, roof, trim, pitch, true);

        int front = FrontWall(k), back = front ^ 1;
        float fl = k.WallLength(front);
        float Z(int side, float t) { var p = k.OnMap(side, t, 0.5f); return H(p.X, p.Y); }
        // Front: roller doors, a door for people and office windows at one end, a number board.
        int rollers = Math.Clamp((int)((fl - 8) / 9), 1, 4);
        float room = fl - 7.5f, x0 = -fl / 2 + 0.6f;
        for (int i = 0; i < rollers; i++)
        {
            float t = x0 + room * (i + 0.5f) / rollers;
            RollerDoor(k, front, t, Z(front, t), 4.4f, 4.4f, door, true, i == 0);
        }
        float dt = fl / 2 - 5.6f;
        Door(k, front, dt, Z(front, dt), door);
        foreach (float wt in new[] { fl / 2 - 3.6f, fl / 2 - 1.8f }) Window(k, front, wt, 1.3f, Math.Max(Z(front, wt) + 1.1f, baseTop + 0.15f), 1.1f, rng.NextDouble() < 0.5);
        var np = k.OnMap(front, dt, 0.10f);
        float nz = eave - 0.85f;
        k.Panel(front, dt, 1.7f, nz - 0.42f, nz + 0.42f, 0.08f, Shade(trim, 0.9f));
        SideText($"UNIT {index + 1}", np, k, front, nz, 0.42f);
        // Long walls: a band of high windows; vents and an air-conditioning unit at the back.
        for (int s = 0; s < 4; s++)
        {
            if (s == front) continue;
            float len = k.WallLength(s);
            int n = (int)(len / 5.5f);
            for (int i = 0; i < n; i++)
                Window(k, s, -len / 2 + (i + 0.5f) * len / n, 2.6f, eave - 1.75f, 0.95f, rng.NextDouble() < 0.3);
        }
        float bl = k.WallLength(back), bt = bl * 0.22f, bz = Z(back, bt);
        Door(k, back, -bt, Z(back, -bt), Shade(door, 0.9f));
        k.Panel(back, bt, 1.5f, bz, bz + 1.1f, 0.75f, Metal, from: 0.1f);
        k.Panel(back, bt, 0.9f, bz + 0.15f, bz + 0.95f, 0.78f, Dark, from: 0.7f);
        k.Panel(back, bt + 1.6f, 0.9f, eave - 3.2f, eave - 2.4f, 0.12f, Dark);
        // Roof: ridge vents, one flue.
        int vents = Math.Max(1, (int)(k.Len / 16));
        for (int i = 0; i < vents; i++)
        {
            float vx = -k.Len / 2 + (i + 0.5f) * k.Len / vents;
            k.Box(new Vector3(vx - 0.9f, -0.55f, eave + pitch), new Vector3(vx + 0.9f, 0.55f, eave + pitch + 0.75f), Metal);
            k.Box(new Vector3(vx - 1.05f, -0.7f, eave + pitch + 0.75f), new Vector3(vx + 1.05f, 0.7f, eave + pitch + 0.86f), Shade(Metal, 0.8f));
        }
        float fy = k.Wid * 0.2f, fx = k.Len * (index % 2 == 0 ? 0.3f : -0.3f);
        k.Post(new Vector2(fx, fy), 0.22f, eave, eave + pitch + 1.6f, Metal);
        k.Post(new Vector2(fx, fy), 0.32f, eave + pitch + 1.6f, eave + pitch + 1.75f, Dark);
        Yard(k, front, rng);
    }

    /// <summary>Flat lettering on a wall.</summary>
    private void SideText(string text, Vector2 p, BuildingKit k, int side, float z, float height)
    {
        var a = k.OnMap(side, 0, 0); var b = k.OnMap(side, 0, 1);
        var d = G(b.X, b.Y, 0) - G(a.X, a.Y, 0);
        AddChild(new Label3D { Text = text, FontSize = 72, PixelSize = height / 72f, OutlineSize = 0, Modulate = new Color(0.96f, 0.96f, 0.94f), DoubleSided = false, VisibilityRangeEnd = 220f,
            Position = G(p.X, p.Y, z), Rotation = new Vector3(0, Mathf.Atan2(d.X, d.Z), 0) });
    }

    /// <summary>Brick office: windows all round, a door, a steeper tiled roof with a chimney.</summary>
    private void Office(BuildingKit k, float lo, float hi, Random rng)
    {
        Color[] bricks = [new(0.62f, 0.38f, 0.30f), new(0.66f, 0.52f, 0.40f), new(0.55f, 0.35f, 0.30f)];
        var brick = bricks[rng.Next(bricks.Length)];
        float eave = hi + 3.6f, pitch = Math.Clamp(0.32f * k.Wid, 1.3f, 3.0f);
        Shell(k, lo, eave, hi + 0.35f, brick, Mat.Brick, new Color(0.46f, 0.32f, 0.27f), new Color(0.88f, 0.88f, 0.85f), pitch, false);
        int front = FrontWall(k);
        for (int s = 0; s < 4; s++)
        {
            float len = k.WallLength(s);
            int n = Math.Max(1, (int)(len / 3.2f));
            for (int i = 0; i < n; i++)
            {
                float t = -len / 2 + (i + 0.5f) * len / n;
                if (s == front && i == n / 2)
                {
                    var p = k.OnMap(s, t, 0.5f);
                    Door(k, s, t, H(p.X, p.Y), new Color(0.20f, 0.33f, 0.45f));
                    k.Panel(s, t + 1.0f, 0.22f, H(p.X, p.Y) + 2.0f, H(p.X, p.Y) + 2.25f, 0.2f, Colors.White, Mat.Lamp);
                }
                else Window(k, s, t, 1.3f, hi + 1.0f, 1.3f, rng.NextDouble() < 0.45);
            }
        }
        float cx = k.Len * 0.28f;
        k.Box(new Vector3(cx - 0.45f, -0.35f, eave), new Vector3(cx + 0.45f, 0.35f, eave + pitch + 1.1f), Shade(brick, 0.85f), Mat.Brick);
        k.Post(new Vector2(cx, 0), 0.16f, eave + pitch + 1.1f, eave + pitch + 1.45f, new Color(0.60f, 0.36f, 0.26f));
    }

    /// <summary>Things that stand by a shed: containers, skips, pallets, drums. On grass by the side walls only, and solid.</summary>
    private void Yard(BuildingKit k, int front, Random rng)
    {
        for (int s = 0; s < 4; s++)
        {
            if (s == front) continue;
            float len = k.WallLength(s);
            for (float t = -len / 2 + 5; t < len / 2 - 5; t += 9 + 6 * (float)rng.NextDouble())
            {
                if (rng.NextDouble() < 0.45) continue;
                int kind = rng.Next(5);
                (float hl, float hw, float off) = kind switch { 0 => (3.05f, 1.22f, 2.6f), 1 => (1.8f, 0.9f, 2.0f), 2 => (1.3f, 0.6f, 1.6f), 3 => (0.9f, 0.6f, 1.5f), _ => (0.6f, 0.6f, 1.5f) };
                bool free = true; float g = float.MaxValue;
                foreach (float a in new[] { -hl - 0.8f, 0, hl + 0.8f })
                    foreach (float b in new[] { off - hw, off + hw + 1.5f })
                    { var q = k.OnMap(s, t + a, b); free &= Field!.RawSurfaceAt(q.X, q.Y) == 1; g = Math.Min(g, H(q.X, q.Y)); }
                if (!free || Math.Abs(H(k.OnMap(s, t, off).X, k.OnMap(s, t, off).Y) - g) > 0.6f) continue;
                void B(float da, float w, float z0, float z1, float o0, float o1, Color col, Mat m = Mat.Plain) => k.Panel(s, t + da, w, g + z0, g + z1, off + o1, col, m, off + o0);
                switch (kind)
                {
                    case 0:                                                        // shipping container
                        Color[] cc = [new(0.24f, 0.42f, 0.58f), new(0.62f, 0.27f, 0.20f), new(0.32f, 0.48f, 0.36f), new(0.78f, 0.62f, 0.25f)];
                        var col = cc[rng.Next(cc.Length)];
                        B(0, 6.1f, -0.2f, 2.6f, -hw, hw, col, Mat.Cladding);
                        foreach (float e in new[] { -1f, 1f })          // corner posts, top and bottom rails
                        {
                            foreach (float o in new[] { -hw, hw }) B(e * 3.0f, 0.16f, -0.2f, 2.66f, o - 0.09f, o + 0.09f, Shade(col, 0.75f));
                            B(0, 6.1f, 2.50f, 2.64f, e * hw - 0.05f, e * hw + 0.05f, Shade(col, 0.75f));
                            B(0, 6.1f, -0.2f, 0.16f, e * hw - 0.05f, e * hw + 0.05f, Shade(col, 0.70f));
                        }
                        B(3.06f, 0.05f, 0.10f, 2.50f, -hw + 0.12f, -0.03f, Shade(col, 0.88f));       // two doors with their lock bars
                        B(3.06f, 0.05f, 0.10f, 2.50f, 0.03f, hw - 0.12f, Shade(col, 0.88f));
                        foreach (float o in new[] { -0.85f, -0.35f, 0.35f, 0.85f })
                        {
                            B(3.11f, 0.05f, 0.14f, 2.46f, o - 0.02f, o + 0.02f, Metal);
                            B(3.13f, 0.05f, 1.10f, 1.16f, o - 0.02f, o + 0.20f, Metal);
                        }
                        break;
                    case 1:                                                        // skip
                        var sk = s % 2 == 0 ? Yellow : new Color(0.24f, 0.44f, 0.62f);
                        k.Taper(s, t, g - 0.1f, new Vector3(1.9f, off - 0.80f, off + 0.80f), g + 1.05f, new Vector3(3.5f, off - hw + 0.04f, off + hw - 0.04f), sk);
                        foreach (float o in new[] { -hw + 0.04f, hw - 0.04f }) B(0, 3.6f, 1.03f, 1.14f, o - 0.05f, o + 0.05f, Shade(sk, 0.85f));     // rim
                        foreach (float e in new[] { -1.76f, 1.76f }) B(e, 0.10f, 1.03f, 1.14f, -hw, hw, Shade(sk, 0.85f));
                        foreach (float e in new[] { -0.8f, 0.8f })
                        {
                            foreach (float o in new[] { -hw, hw }) B(e, 0.09f, 0.05f, 1.03f, o - 0.05f, o + 0.05f, Shade(sk, 0.8f));               // ribs
                        }
                        k.Taper(s, t - 0.4f, g + 1.02f, new Vector3(2.5f, off - 0.78f, off + 0.78f), g + 1.40f, new Vector3(0.9f, off - 0.25f, off + 0.30f), new Color(0.46f, 0.40f, 0.33f));
                        k.Taper(s, t + 0.9f, g + 1.02f, new Vector3(1.4f, off - 0.70f, off + 0.60f), g + 1.28f, new Vector3(0.5f, off - 0.1f, off + 0.2f), new Color(0.58f, 0.52f, 0.45f));
                        B(0.6f, 1.7f, 1.22f, 1.27f, -0.1f, 0.05f, new Color(0.72f, 0.58f, 0.40f));                                              // an old plank
                        break;
                    case 2:                                                        // pallets
                        foreach (float e in new[] { -0.65f, 0.65f })
                        {
                            int n = 2 + rng.Next(6);
                            for (int i = 0; i < n; i++)
                            {
                                B(e, 1.2f, -0.05f + i * 0.15f + 0.09f, -0.05f + i * 0.15f + 0.135f, -hw, hw, new Color(0.72f, 0.58f, 0.40f));
                                B(e, 1.1f, -0.05f + i * 0.15f, -0.05f + i * 0.15f + 0.09f, -hw + 0.06f, hw - 0.06f, new Color(0.50f, 0.38f, 0.25f));
                            }
                        }
                        break;
                    case 3:                                                        // drums
                        foreach (var (a, b) in new[] { (-0.55f, -0.25f), (0.1f, 0.2f), (0.65f, -0.3f) })
                        {
                            var at = k.On(s, t + a, off + b);
                            var dc = rng.Next(2) == 0 ? new Color(0.20f, 0.36f, 0.60f) : new Color(0.25f, 0.45f, 0.32f);
                            k.Post(at, 0.29f, g - 0.1f, g + 0.88f, dc);
                            foreach (float z in new[] { 0.0f, 0.28f, 0.56f, 0.85f }) k.Post(at, 0.31f, g + z, g + z + 0.045f, Shade(dc, 0.8f));
                            k.Post(at + new Vector2(0.14f, 0), 0.035f, g + 0.86f, g + 0.91f, Metal);
                        }
                        break;
                    default:                                                       // wheelie bins
                        foreach (float a in new[] { -0.35f, 0.35f })
                        {
                            var lid = a < 0 ? new Color(0.24f, 0.42f, 0.62f) : new Color(0.26f, 0.48f, 0.30f);
                            k.Taper(s, t + a, g + 0.05f, new Vector3(0.44f, off - 0.24f, off + 0.22f), g + 0.95f, new Vector3(0.57f, off - 0.32f, off + 0.32f), new Color(0.24f, 0.27f, 0.28f));
                            k.Taper(s, t + a, g + 0.95f, new Vector3(0.62f, off - 0.37f, off + 0.37f), g + 1.07f, new Vector3(0.50f, off - 0.34f, off + 0.12f), lid);
                            B(a, 0.46f, 0.98f, 1.02f, -0.43f, -0.37f, Dark);                                   // handle
                            foreach (float e in new[] { -0.25f, 0.25f }) B(a + e, 0.06f, -0.02f, 0.20f, -0.33f, -0.13f, Dark);  // wheels
                        }
                        break;
                }
                var m0 = k.OnMap(s, t, off);
                Solid(m0, k.Yaw + (s < 2 ? 0 : Mathf.Pi / 2), hl, hw);
            }
        }
    }

    /// <summary>The Vale Workshop: the player's garage, with its big door at the marked bay.</summary>
    private Node3D BuildWorkshop(Vector2 c, float yaw, float len, float dep, float hgt, float floor, Vector2 doorSide, Vector2 door)
    {
        var k = new BuildingKit(c, yaw, len, dep);
        var blue = new Color(0.17f, 0.31f, 0.47f);
        int front = (k.Map(0, 1) - k.Map(0, 0)).Dot(doorSide) > 0 ? 0 : 1;
        Shell(k, floor - 2f, floor + hgt, floor + 1.0f, new Color(0.80f, 0.81f, 0.81f), Mat.Cladding, new Color(0.33f, 0.37f, 0.42f), blue, 2.6f, true);
        k.Panel(front, 0, len - 0.6f, floor + hgt - 1.0f, floor + hgt - 0.35f, 0.07f, blue);
        // Where the bay's door sits along the wall.
        var d = door - k.OnMap(front, 0, 0);
        float td = d.Dot((k.OnMap(front, 1, 0) - k.OnMap(front, 0, 0)).Normalized());
        RollerDoor(k, front, td, floor, 9f, 5.2f, blue, false, true);
        k.Panel(front, td, 11.5f, floor + 6.55f, floor + 8.0f, 0.2f, blue);           // sign board
        foreach (float t in new[] { td - 15f, td + 15f })
            if (Math.Abs(t) < len / 2 - 4) RollerDoor(k, front, t, floor, 4.8f, 4.6f, new Color(0.82f, 0.83f, 0.83f), true, true);
        foreach (float t in new[] { td - 7.6f, td + 7.6f }) Door(k, front, t, floor, blue);
        foreach (float t in new[] { td - 25.5f, td - 22.5f, td + 22.5f, td + 25.5f })
            if (Math.Abs(t) < len / 2 - 1.2f) Window(k, front, t, 2.2f, floor + 1.3f, 1.5f, true);
        for (int s = 0; s < 4; s++)
        {
            if (s == front) continue;
            float wl = k.WallLength(s); int n = (int)(wl / 6f);
            for (int i = 0; i < n; i++) Window(k, s, -wl / 2 + (i + 0.5f) * wl / n, 3f, floor + hgt - 2.3f, 1.2f, i % 3 != 0);
        }
        for (int i = 0; i < 4; i++)
        {
            float vx = -len / 2 + (i + 0.5f) * len / 4;
            k.Box(new Vector3(vx - 1.0f, -0.6f, floor + hgt + 2.6f), new Vector3(vx + 1.0f, 0.6f, floor + hgt + 3.4f), Metal);
        }
        TriangleCount += k.Triangles;
        return k.Instance("Workshop", _buildingMat);
    }

    /// <summary>Car park: a kerb line flush with the tarmac, a notice board, benches and bins at the ends.</summary>
    private void ParkDetail(Node3D node, Vector2 c, float yaw, float hl, float hd)
    {
        var k = new BuildingKit(c, yaw, 2 * hl, 2 * hd);
        var wood = new Color(0.60f, 0.44f, 0.28f);
        float Z(Vector2 at) { var p = k.Map(at.X, at.Y); return H(p.X, p.Y); }
        bool Grass(Vector2 at) { var p = k.Map(at.X, at.Y); return Field!.RawSurfaceAt(p.X, p.Y) == 1; }
        for (int s = 0; s < 4; s++)
        {
            float len = k.WallLength(s);
            for (float t = -len / 2 + 6; t <= len / 2 - 6; t += 14)
            {
                var at = k.On(s, t, 2.2f);
                if (!Grass(at) || !Grass(k.On(s, t, 4f)) || !Grass(k.On(s, t - 3, 2.2f)) || !Grass(k.On(s, t + 3, 2.2f))) continue;
                float z = Z(at);
                foreach (float e in new[] { -0.7f, 0.7f }) k.Panel(s, t + e, 0.1f, z - 0.2f, z + 0.42f, 2.45f, Dark, from: 2.0f);
                k.Panel(s, t, 1.9f, z + 0.42f, z + 0.49f, 2.5f, wood, from: 1.95f);
                k.Panel(s, t, 1.9f, z + 0.62f, z + 0.86f, 2.55f, wood, from: 2.48f);
                k.Panel(s, t + 1.6f, 0.45f, z - 0.1f, z + 0.85f, 2.45f, new Color(0.20f, 0.30f, 0.25f), from: 2.0f);
                k.Panel(s, t + 1.6f, 0.5f, z + 0.85f, z + 0.93f, 2.48f, Dark, from: 1.97f);
                Solid(k.OnMap(s, t + 0.4f, 2.25f), k.Yaw + (s < 2 ? 0 : Mathf.Pi / 2), 1.45f, 0.3f);
            }
        }
        node.AddChild(k.Instance("ParkDetail", _buildingMat));
        TriangleCount += k.Triangles;
    }

    // ----------------------------------------------------------------------------------- roadside posts --

    public int RoadsidePosts { get; private set; }

    /// <summary>White plastic marker posts with reflectors every 40 m along the hill and mile roads. They bend over in life, so the car
    /// drives through them; every one stands on grass.</summary>
    private void BuildRoadsidePosts()
    {
        var kit = new BuildingKit(Vector2.Zero, 0, 1, 1);
        kit.Box(new Vector3(-0.03f, -0.06f, -0.1f), new Vector3(0.03f, 0.06f, 0.95f), new Color(0.93f, 0.93f, 0.91f));
        kit.Box(new Vector3(-0.032f, -0.062f, 0.72f), new Vector3(0.032f, 0.062f, 0.86f), Dark);
        kit.Box(new Vector3(-0.036f, -0.035f, 0.745f), new Vector3(0.036f, 0.035f, 0.835f), new Color(0.95f, 0.30f, 0.12f), Mat.Reflector);
        var at = new List<Transform3D>();
        foreach (var (pts, w, group) in _postRoads)
        {
            if (group is not ("hill" or "mile")) continue;
            for (int i = 10; i < pts.Count - 10; i += 20)
            {
                var t = (pts[i + 1] - pts[i - 1]).Normalized();
                foreach (float e in new[] { -1f, 1f })
                {
                    var p = pts[i] + new Vector2(-t.Y, t.X) * e * (w[i] + 1.3f);
                    if (Field!.RawSurfaceAt(p.X, p.Y) != 1 || Field!.RawSurfaceAt(p.X - t.Y * e * 0.8f, p.Y + t.X * e * 0.8f) != 1) continue;
                    at.Add(new Transform3D(new Basis(Vector3.Up, Mathf.Atan2(t.Y, t.X)), G(p.X, p.Y, H(p.X, p.Y))));
                }
            }
        }
        var inst = kit.Instance("post", _buildingMat);
        inst.Mesh.SurfaceSetMaterial(0, _buildingMat);
        var mm = new MultiMesh { TransformFormat = MultiMesh.TransformFormatEnum.Transform3D, Mesh = inst.Mesh, InstanceCount = at.Count };
        for (int i = 0; i < at.Count; i++) mm.SetInstanceTransform(i, at[i]);
        inst.Free();
        AddChild(new MultiMeshInstance3D { Name = "RoadsidePosts", Multimesh = mm, CastShadow = GeometryInstance3D.ShadowCastingSetting.Off });
        RoadsidePosts = at.Count;
    }

    private readonly List<(List<Vector2> Pts, List<float> W, string Group)> _postRoads = [];

    // ----------------------------------------------------------------------------------- worn trails --

    private Mx5.Sim.Surface.TrailWear? _wear;

    /// <summary>A dirt trail with its two wheel ruts, coloured from the same wear the physics uses.</summary>
    private void TrailRibbon(MeshAcc acc, List<Vector2> pts, List<float> w, Color col, Mx5.Sim.Surface.TrailWear wear)
    {
        float o = (float)wear.P.RutOffsetM, s = (float)wear.P.RutSigmaM;
        int n = pts.Count;
        float[] inner = [0, o - 2 * s, o - s * 0.9f, o, o + s * 0.9f, o + 2 * s];
        var lat = new List<float>();
        for (int i = inner.Length - 1; i > 0; i--) lat.Add(-inner[i]);
        lat.AddRange(inner);
        int cols = lat.Count + 2;
        var v = new Vector3[n * cols]; var nn = new Vector3[v.Length]; var c = new Color[v.Length];
        for (int r = 0; r < n; r++)
        {
            Vector2 t = (pts[Math.Min(n - 1, r + 1)] - pts[Math.Max(0, r - 1)]).Normalized(), left = new(-t.Y, t.X);
            for (int k = 0; k < cols; k++)
            {
                float e = k == 0 ? -w[r] : k == cols - 1 ? w[r] : Mathf.Clamp(lat[k - 1], -w[r] + 0.05f, w[r] - 0.05f);
                var p = pts[r] + left * e;
                var x = wear.At(p.X, p.Y);
                var (rut, _, _) = wear.Rut(p.X, p.Y);
                // Packed ruts are darker; loose, low-grip patches are paler and sandier.
                float grip = (float)((x.MuFactor - 1) / wear.P.GripVariation);
                float f = (1 - 0.30f * (float)rut) * (1 - 0.09f * Mathf.Clamp(grip, -1, 1));
                int i = r * cols + k;
                v[i] = G(p.X, p.Y, H(p.X, p.Y) + LiftDirt);
                nn[i] = (N(p.X, p.Y) + G((float)-x.Dx, (float)-x.Dy, 0) * 1.5f).Normalized();
                c[i] = new Color(col.R * f, col.G * f, col.B * f);
            }
        }
        acc.Grid(v, nn, c, n, cols);
    }
}
