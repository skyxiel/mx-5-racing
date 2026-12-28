using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using Godot;
using Mx5.Sim.Road;

namespace Mx5Racing;

/// <summary>
/// Vale Proving Ground (PROJECT_BRIEF Stage 3): builds the whole drivable world from the world file written by
/// <c>tools/track/build_vale_pg.py</c> (<c>track/geometry/vale_pg_v1.json</c>): terrain, every road, the banked bowl,
/// the round pad, the time-trial course (the owner's custom circuit at its real position) with kerbs and timing gates,
/// the garage (placeholder building, drive-in bay) and plain sheds/signs.
///
/// Display only. The sim reads the drive-surface heightfield (<see cref="HeightfieldGround"/>, bicubic) that the
/// builder generated from the road data; every mesh vertex here is put on THAT surface (plus a small display lift),
/// so what you see is what the tyres touch. Axes: ISO (x east, y north, z up) → Godot (−y, z, −x).
///
/// Hooks for later sessions (documented in docs/PROGRESS.md, Stage 3):
///  - signal <c>GarageEntered</c> / <c>GarageExited</c>: car centre enters / leaves the marked drive-in bay in front of
///    the workshop door. drive_test.gd connects them to a stub (HUD message). The garage UI is built later.
///  - signal <c>TimeTrialStartEntered</c>: car centre enters the yellow start box 40–70 m before the course's line.
///  - <see cref="UpdateTriggers"/> must be called once per physics tick with the car position (Godot frame).
///  - <see cref="SpawnGarage"/>, <see cref="SpawnTimeTrial"/>, <see cref="SpawnBowl"/>: ground point + yaw.
/// </summary>
public partial class ValeWorld : Node3D
{
    /// <summary>Static obstacles (garage, sheds; trees/hedges are added by ValeScenery) for the adapter's contact.</summary>
    public ObstacleField Obstacles { get; } = new();

    [Signal] public delegate void GarageEnteredEventHandler();
    [Signal] public delegate void GarageExitedEventHandler();
    [Signal] public delegate void TimeTrialStartEnteredEventHandler();

    // Display lifts above the drive surface [m] (avoid z-fighting; included in the self-test's mesh/sim check).
    private const float LiftDirt = 0.02f, LiftAsphalt = 0.03f, LiftConcrete = 0.035f, LiftCourse = 0.045f, LiftPaint = 0.055f;
    private const float TerrainSink = 0.12f;          // display terrain under/near roads sits this far below
    private const int ChunkCells = 64;                 // terrain chunk = 64 cells of 2 m = 128 m
    private const float NearLodEnd = 650f;             // 2 m terrain within this, 8 m beyond

    public string LoadError { get; private set; } = "";
    public string Attribution { get; private set; } = "";
    public HeightfieldGround? Field { get; private set; }
    public int RoadCount { get; private set; }
    public int TriangleCount { get; private set; }
    public int TerrainTriangleCount { get; private set; }
    public double CourseLengthM { get; private set; }
    public string CourseCsv { get; private set; } = "";
    public string CourseJson { get; private set; } = "";
    public string GroundJson { get; private set; } = "";
    public bool InGarageBay { get; private set; }
    public bool InStartBox { get; private set; }

    private Godot.Collections.Dictionary _world = new();
    private Vector2 _bayC, _bayU; private float _bayHw, _bayHd;          // ISO: centre, unit along door normal
    private Vector2 _boxC, _boxU; private float _boxHl, _boxHw;
    private Vector2 _spawnXy; private float _spawnYaw;
    private Vector2 _ttStartXy; private float _ttStartYaw;
    private readonly List<Vector3> _tris = new();                       // road-type triangles (Godot) for MeshHeightAt
    private readonly Dictionary<long, List<int>> _triHash = new();
    private const float HashCell = 8f;

    private static Vector3 G(double x, double y, double z) => new((float)-y, (float)z, (float)-x);

    private float H(double x, double y) => (float)Field!.HeightAt(x, y);

    private Vector3 N(double x, double y)
    {
        var (_, gx, gy) = Field!.Eval(x, y);
        return new Vector3((float)gy, 1f, (float)gx).Normalized(); // ISO (−gx, −gy, 1) → Godot (−nY, nZ, −nX)
    }

    // ------------------------------------------------------------------------------------------------ build --

    public bool Build(string worldJsonPath)
    {
        if (!BuildBegin(worldJsonPath)) return false;
        while (BuildStep() != "") { }
        return LoadError == "";
    }

    // >>> ui-menus (godot-developer, 2026-12-19): the same build split into steps so the loading screen can show progress.
    private int _step = -1;
    private static readonly string[] StepNames = ["Terrain", "Roads", "Bowl", "Round pad", "Time-trial course", "Garage", "Buildings", "Signs", "Car park", "Distant hills", "Trackside"];
    /// <summary>Number of <see cref="BuildStep"/> calls after <see cref="BuildBegin"/>.</summary>
    public int BuildStepCount => StepNames.Length;
    /// <summary>Name of the step the next <see cref="BuildStep"/> call will run ("" when done).</summary>
    public string NextStepName => _step >= 0 && _step < StepNames.Length ? StepNames[_step] : "";

    /// <summary>Reads the world file and the drive-surface heightfield (cached: preload it on a thread to hide the ~4 s read).</summary>
    public bool BuildBegin(string worldJsonPath)
    {
        try
        {
            _world = Json.ParseString(Godot.FileAccess.GetFileAsString(DataPaths.At(worldJsonPath))).AsGodotDictionary();
            string root = "res://";
            GroundJson = root + (string)_world["ground"];
            Field = SimVehicleAdapter.LoadHeightfield(GroundJson);
            var attr = _world["attribution"].AsGodotArray();
            Attribution = string.Join(" ", attr);
            var tt = (Godot.Collections.Dictionary)_world["time_trial"];
            CourseCsv = root + (string)tt["csv"];
            CourseJson = root + (string)tt["json"];
            CourseLengthM = (double)tt["length_m"];
            _step = 0;
            return true;
        }
        catch (Exception e)
        {
            LoadError = e.Message + "\n" + e.StackTrace;
            GD.PushError("ValeWorld: " + e.Message);
            _step = -1;
            return false;
        }
    }

    /// <summary>Runs the next build step; returns its name, or "" when there is nothing left (or it failed: see LoadError).</summary>
    public string BuildStep()
    {
        if (_step < 0 || _step >= StepNames.Length) return "";
        string name = StepNames[_step];
        try
        {
            switch (_step)
            {
                case 0: BuildTerrain(); break;
                case 1: BuildRoads("res://" + (string)_world["roads_csv"]); break;
                case 2: BuildBowl(); break;
                case 3: BuildPad(); break;
                case 4: BuildCourse((Godot.Collections.Dictionary)_world["time_trial"]); break;
                case 5: BuildGarage(); break;
                case 6: BuildBuildings(); break;
                case 7: BuildSigns(); break;
                case 8: BuildCarPark(); break;
                case 9: BuildHills(); break;
                case 10: BuildFurniture(); BuildRoadsidePosts(); break;
            }
            _step++;
            return name;
        }
        catch (Exception e)
        {
            LoadError = e.Message + "\n" + e.StackTrace;
            GD.PushError("ValeWorld: " + e.Message);
            _step = -1;
            return "";
        }
    }

    /// <summary>The world file as parsed (roads, junctions, routes, signs, garage...) for the minimap, teleports and scenery.</summary>
    public Godot.Collections.Dictionary WorldData() => _world;
    // <<< ui-menus

    /// <summary>Simple mesh accumulator (vertex colour, own normals).</summary>
    private sealed class MeshAcc
    {
        public readonly List<Vector3> V = new(), Nn = new();
        public readonly List<Color> C = new();
        public readonly List<Vector2> U = new(), U2 = new();      // roads: (metres left of the centre, metres along), (metres to each edge)
        public readonly List<int> I = new();
        public int Tris => I.Count / 3;

        /// <summary>Grid of rows × cols vertices (row-major); quads between neighbours.</summary>
        public void Grid(Vector3[] v, Vector3[] n, Color[] c, int rows, int cols, bool[]? quadMask = null, Vector2[]? uv = null, Vector2[]? uv2 = null)
        {
            int b = V.Count;
            V.AddRange(v); Nn.AddRange(n); C.AddRange(c);
            U.AddRange(uv ?? new Vector2[v.Length]); U2.AddRange(uv2 ?? new Vector2[v.Length]);
            // Godot front faces are clockwise seen from the front, i.e. (p1−p0)×(p2−p0) points AWAY from the
            // viewer. Pick the order per grid so the front face is the side the vertex normals point to
            // (otherwise the back face is drawn, lit with the flipped normal, and looks dark).
            bool flip = false;
            if (rows > 1 && cols > 1)
            {
                var g = (v[1] - v[0]).Cross(v[cols + 1] - v[0]);
                flip = g.Dot(n[0]) > 0;
            }
            for (int r = 0; r + 1 < rows; r++)
                for (int k = 0; k + 1 < cols; k++)
                {
                    if (quadMask != null && !quadMask[r * (cols - 1) + k]) continue;
                    int a = b + r * cols + k, bb = a + 1, cc = a + cols, d = cc + 1;
                    if (flip) { I.Add(a); I.Add(d); I.Add(bb); I.Add(a); I.Add(cc); I.Add(d); }
                    else { I.Add(a); I.Add(bb); I.Add(d); I.Add(a); I.Add(d); I.Add(cc); }
                }
        }

        public MeshInstance3D? Instance(string name, Material mat)
        {
            if (I.Count == 0) return null;
            var arrays = new Godot.Collections.Array();
            arrays.Resize((int)Mesh.ArrayType.Max);
            arrays[(int)Mesh.ArrayType.Vertex] = V.ToArray();
            arrays[(int)Mesh.ArrayType.Normal] = Nn.ToArray();
            arrays[(int)Mesh.ArrayType.Color] = C.ToArray();
            if (U2.Exists(e => e != Vector2.Zero))
            {
                arrays[(int)Mesh.ArrayType.TexUV] = U.ToArray();
                arrays[(int)Mesh.ArrayType.TexUV2] = U2.ToArray();
            }
            arrays[(int)Mesh.ArrayType.Index] = I.ToArray();
            var m = new ArrayMesh();
            m.AddSurfaceFromArrays(Mesh.PrimitiveType.Triangles, arrays);
            return new MeshInstance3D { Name = name, Mesh = m, MaterialOverride = mat };
        }
    }

    private static readonly Shader SurfaceShader = GD.Load<Shader>("res://godot/assets/track/world_surface.gdshader");

    /// <summary>Vertex-coloured (sRGB) surface; <paramref name="pull"/> layers stacked surfaces without distance flicker
    /// (godot/assets/track/world_surface.gdshader).</summary>
    private static ShaderMaterial SurfaceMat(float grain, float patch, float rough, float pull, int kind = 0)
    {
        var m = new ShaderMaterial { Shader = SurfaceShader };
        m.SetShaderParameter("detail", GD.Load<Texture2D>("res://godot/assets/track/road_detail.png"));
        m.SetShaderParameter("kind", kind);
        m.SetShaderParameter("track_strength", 0.09f);
        m.SetShaderParameter("grain_strength", grain);
        m.SetShaderParameter("patch_strength", patch);
        m.SetShaderParameter("roughness_base", rough);
        m.SetShaderParameter("depth_pull", pull);
        return m;
    }

    private readonly ShaderMaterial _vergeMat = SurfaceMat(0.10f, 0.10f, 1.0f, 0.0004f);
    private readonly ShaderMaterial _roadMat = SurfaceMat(0.10f, 0.10f, 0.9f, 0.0010f, 1);
    private readonly ShaderMaterial _concreteMat = SurfaceMat(0.08f, 0.10f, 0.9f, 0.0010f, 2);
    private readonly ShaderMaterial _dirtMat = SurfaceMat(0.18f, 0.10f, 1.0f, 0.0010f, 3);
    private readonly ShaderMaterial _courseMat = SurfaceMat(0.10f, 0.10f, 0.9f, 0.0016f, 1);
    private readonly ShaderMaterial _paintMat = SurfaceMat(0.05f, 0.12f, 0.7f, 0.0030f);
    private readonly ShaderMaterial _kerbMat = SurfaceMat(0.05f, 0.05f, 0.6f, 0.0022f);
    /// <summary>The ground material (terrain.gdshader); ValeScenery hands it the woodland map.</summary>
    public ShaderMaterial TerrainMaterial { get; } = new() { Shader = GD.Load<Shader>("res://godot/assets/track/terrain.gdshader") };

    /// <summary>Hard surface (road, concrete, dirt track) under an ISO point.</summary>
    private bool Paved(Vector2 p) => Field!.RawSurfaceAt(p.X, p.Y) is not (HeightfieldGround.GrassId or 2);

    /// <summary>Per sample: is there another road just outside this edge (a junction mouth)? Lines and kerbs stop there.</summary>
    private bool[] Mouth(List<Vector2> pts, List<float> hw, bool left, float outside)
    {
        var o = Offset(pts, hw, outside, left);
        var m = new bool[pts.Count];
        for (int i = 0; i < m.Length; i++) m[i] = Paved(o[i]);
        return m;
    }

    /// <summary>Per sample: 1 along the road, falling to 0 at junction mouths and open ends, where roads lie over each other
    /// and must look the same whichever is on top.</summary>
    private float[] ClearOfJunctions(List<Vector2> pts, List<float> hwL, List<float> hwR, bool closed)
    {
        const int Fade = 4;
        int n = pts.Count;
        bool[] l = Mouth(pts, hwL, true, 1.6f), r = Mouth(pts, hwR, false, 1.6f);
        var c = new float[n];
        for (int i = 0; i < n; i++)
        {
            float near = closed ? Fade + 1 : Math.Min(i, n - 1 - i);
            for (int k = -Fade; k <= Fade; k++)
            {
                int j = closed ? (i + k + n) % n : Math.Clamp(i + k, 0, n - 1);
                if (l[j] || r[j]) near = Math.Min(near, Math.Abs(k));
            }
            c[i] = Math.Clamp((near - 1) / Fade, 0f, 1f);
        }
        return c;
    }

    /// <summary>Clears runs of true shorter than <paramref name="minRun"/> samples (closed = the ends join up).</summary>
    private static bool[] DropShortRuns(bool[] m, int minRun, bool closed)
    {
        int n = m.Length;
        var r = (bool[])m.Clone();
        int start = 0;
        if (closed) { start = Array.IndexOf(m, false); if (start < 0) return r; }
        for (int k = 0; k < n;)
        {
            if (!m[(start + k) % n]) { k++; continue; }
            int e = k;
            while (e < n && m[(start + e) % n]) e++;
            if (e - k < minRun) for (int q = k; q < e; q++) r[(start + q) % n] = false;
            k = e;
        }
        return r;
    }

    /// <summary>Worn earth verge from just inside each road edge down into the ground, so a road never looks like a slab.</summary>
    private void Verge(MeshAcc acc, List<Vector2> pts, List<float> hw, bool closed)
    {
        int n = pts.Count, rows = closed ? n + 1 : n;
        var inner = new Color(0.40f, 0.37f, 0.27f); var outer = new Color(0.42f, 0.47f, 0.27f);
        foreach (bool left in new[] { true, false })
        {
            var a = Offset(pts, hw, -0.25f, left, closed); var b = Offset(pts, hw, 0.35f, left, closed); var c = Offset(pts, hw, 1.3f, left, closed);
            var v = new Vector3[rows * 3]; var nn = new Vector3[v.Length]; var cc = new Color[v.Length];
            for (int r = 0; r < rows; r++)
            {
                int i = r % n;
                Vector2[] q = { a[i], b[i], c[i] };
                for (int k = 0; k < 3; k++)
                {
                    v[r * 3 + k] = G(q[k].X, q[k].Y, H(q[k].X, q[k].Y) + (k == 0 ? 0.005f : k == 1 ? 0.005f : -0.16f));
                    nn[r * 3 + k] = N(q[k].X, q[k].Y);
                    cc[r * 3 + k] = k == 2 ? outer : inner;
                }
            }
            acc.Grid(v, nn, cc, rows, 3);
        }
    }

    private void AddMesh(MeshAcc acc, string name, Material mat, Node parent, bool roadSurface, bool terrain = false, bool kerb = false)
    {
        var mi = acc.Instance(name, mat);
        if (mi == null) return;
        mi.CastShadow = GeometryInstance3D.ShadowCastingSetting.Off;    // flat on the ground: a shadow nobody can see (ADR-091)
        parent.AddChild(mi);
        TriangleCount += acc.Tris;
        if (terrain) TerrainTriangleCount += acc.Tris;
        if (!roadSurface && !kerb) return;
        if (kerb) _kerbTris = (_tris.Count / 3, _tris.Count / 3 + acc.I.Count / 3);
        for (int t = 0; t < acc.I.Count; t += 3)
        {
            int id = _tris.Count / 3;
            Vector3 a = acc.V[acc.I[t]], b = acc.V[acc.I[t + 1]], c = acc.V[acc.I[t + 2]];
            _tris.Add(a); _tris.Add(b); _tris.Add(c);
            int x0 = (int)Math.Floor(Math.Min(a.X, Math.Min(b.X, c.X)) / HashCell), x1 = (int)Math.Floor(Math.Max(a.X, Math.Max(b.X, c.X)) / HashCell);
            int z0 = (int)Math.Floor(Math.Min(a.Z, Math.Min(b.Z, c.Z)) / HashCell), z1 = (int)Math.Floor(Math.Max(a.Z, Math.Max(b.Z, c.Z)) / HashCell);
            for (int i = x0; i <= x1; i++)
                for (int k = z0; k <= z1; k++)
                {
                    long key = ((long)i << 32) ^ (uint)k;
                    if (!_triHash.TryGetValue(key, out var l)) _triHash[key] = l = new List<int>();
                    l.Add(id);
                }
        }
    }

    /// <summary>Height (Godot Y) of the topmost road-type mesh triangle under a Godot point; NaN if none.</summary>
    public float MeshHeightAt(Vector3 p) => MeshHeightAt(p, false);

    private (int From, int To) _kerbTris;

    /// <summary>How far the drawn road or kerb lies above the ground the tyres stand on, at a Godot point; 0 beside the roads.</summary>
    public float DrawnLift(Vector3 p)
    {
        float y = MeshHeightAt(p, true);
        return float.IsNaN(y) ? 0 : Mathf.Clamp(y - H(-p.Z, -p.X), 0, LiftCourse + 0.07f);
    }

    private float MeshHeightAt(Vector3 p, bool kerbs)
    {
        long key = ((long)(int)Math.Floor(p.X / HashCell) << 32) ^ (uint)(int)Math.Floor(p.Z / HashCell);
        if (!_triHash.TryGetValue(key, out var l)) return float.NaN;
        float best = float.NaN;
        foreach (int id in l)
        {
            if (!kerbs && id >= _kerbTris.From && id < _kerbTris.To) continue;
            Vector3 a = _tris[3 * id], b = _tris[3 * id + 1], c = _tris[3 * id + 2];
            float v0x = b.X - a.X, v0z = b.Z - a.Z, v1x = c.X - a.X, v1z = c.Z - a.Z, v2x = p.X - a.X, v2z = p.Z - a.Z;
            float den = v0x * v1z - v1x * v0z;
            if (Math.Abs(den) < 1e-9f) continue;
            float u = (v2x * v1z - v1x * v2z) / den, v = (v0x * v2z - v2x * v0z) / den;
            if (u < -1e-5f || v < -1e-5f || u + v > 1 + 1e-5f) continue;
            float y = a.Y + u * (b.Y - a.Y) + v * (c.Y - a.Y);
            if (float.IsNaN(best) || y > best) best = y;
        }
        return best;
    }

    // ---------------------------------------------------------------------------------------------- terrain --

    private void BuildTerrain()
    {
        var f = Field!;
        var node = new Node3D { Name = "Terrain" };
        AddChild(node);
        var mat = TerrainMaterial;
        int step = 2;                                       // 2 m display grid from the 1 m drive surface
        int nxd = (f.Nx - 1) / step + 1, nyd = (f.Ny - 1) / step + 1;
        // Road proximity on the display grid: sink the display ground under and next to roads.
        bool NearRoad(int ix1, int iy1)
        {
            for (int dy = -2; dy <= 2; dy++)
                for (int dx = -2; dx <= 2; dx++)
                {
                    double x = f.X0 + (ix1 + dx) * f.CellM, y = f.Y0 + (iy1 + dy) * f.CellM;
                    if (f.RawSurfaceAt(x, y) != HeightfieldGround.GrassId) return true;
                }
            return false;
        }
        for (int cy = 0; cy < nyd - 1; cy += ChunkCells)
            for (int cx = 0; cx < nxd - 1; cx += ChunkCells)
                foreach (var (lod, s, begin, end) in new[] { (0, 1, 0f, NearLodEnd), (1, 4, NearLodEnd, 0f) })
                {
                    int cols = Math.Min(ChunkCells, nxd - 1 - cx) / s + 1, rows = Math.Min(ChunkCells, nyd - 1 - cy) / s + 1;
                    var v = new Vector3[rows * cols]; var n = new Vector3[rows * cols]; var c = new Color[rows * cols];
                    for (int r = 0; r < rows; r++)
                        for (int k = 0; k < cols; k++)
                        {
                            int ix1 = (cx + k * s) * step, iy1 = (cy + r * s) * step;
                            double x = f.X0 + ix1 * f.CellM, y = f.Y0 + iy1 * f.CellM;
                            float h = H(x, y);
                            bool road = lod == 0 && NearRoad(ix1, iy1);
                            if (road) h -= TerrainSink;
                            if (lod == 1) h -= 0.3f;                // far LOD slightly lower: never pokes through roads
                            var nn = N(x, y);
                            float steep = Mathf.Clamp((1 - nn.Y) * 6f, 0, 1);
                            int idx = r * cols + k;
                            v[idx] = G(x, y, h); n[idx] = nn;
                            c[idx] = new Color(0.36f, 0.52f, 0.25f).Lerp(new Color(0.55f, 0.47f, 0.33f), steep);
                        }
                    var acc = new MeshAcc();
                    acc.Grid(v, n, c, rows, cols);
                    // skirts on the chunk edges hide LOD cracks
                    void Skirt(IEnumerable<int> ids)
                    {
                        var list = new List<int>(ids);
                        var sv = new Vector3[list.Count * 2]; var sn = new Vector3[list.Count * 2]; var sc = new Color[list.Count * 2];
                        for (int q = 0; q < list.Count; q++)
                        {
                            sv[q] = v[list[q]]; sv[list.Count + q] = v[list[q]] - new Vector3(0, 3f, 0);
                            sn[q] = sn[list.Count + q] = n[list[q]];
                            sc[q] = sc[list.Count + q] = c[list[q]];
                        }
                        acc.Grid(sv, sn, sc, 2, list.Count);
                    }
                    Skirt(Range(0, cols, 1));
                    Skirt(Range((rows - 1) * cols, cols, 1));
                    Skirt(Range(0, rows, cols));
                    Skirt(Range(cols - 1, rows, cols));
                    var mi = acc.Instance($"Chunk_{cx}_{cy}_L{lod}", mat);
                    if (mi == null) continue;
                    mi.VisibilityRangeBegin = begin;
                    mi.VisibilityRangeEnd = end;
                    mi.CastShadow = lod == 0 ? GeometryInstance3D.ShadowCastingSetting.On : GeometryInstance3D.ShadowCastingSetting.Off;
                    node.AddChild(mi);
                    if (lod == 0) { TerrainTriangleCount += acc.Tris; TriangleCount += acc.Tris; }
                }
    }

    private static IEnumerable<int> Range(int start, int count, int stride)
    {
        for (int i = 0; i < count; i++) yield return start + i * stride;
    }

    // ------------------------------------------------------------------------------------------------ roads --

    // sRGB, as seen on screen.
    private static readonly Color Asphalt = new(0.50f, 0.505f, 0.515f);
    private static Color SurfaceColour(string s) => s switch
    {
        "concrete" => new Color(0.60f, 0.59f, 0.55f),
        "dirt" or "gravel" => new Color(0.55f, 0.44f, 0.30f),
        _ => Asphalt,
    };

    private static float SurfaceLift(string s) => s switch
    {
        "concrete" => LiftConcrete,
        "dirt" or "gravel" => LiftDirt,
        _ => LiftAsphalt,
    };

    /// <summary>Ribbon draped on the drive surface. pts: ISO centre line; hwL/hwR half widths; lateral spacing ~2.5 m.
    /// clear (roads only, see <see cref="ClearOfJunctions"/>): also tells the shader where on the road each point is.</summary>
    private void Ribbon(MeshAcc acc, IList<Vector2> pts, IList<float> hwL, IList<float> hwR, float lift, Func<int, Color> colour, bool closed,
        float e0Frac = -1, float e1Frac = 1, bool[]? mask = null, float maxLat = 2.5f, float[]? clear = null)
    {
        int n = pts.Count;
        int rows = closed ? n + 1 : n;
        float wmax = 0;
        for (int i = 0; i < n; i++) wmax = Math.Max(wmax, hwL[i] + hwR[i]);
        int cols = Math.Max(2, (int)Math.Ceiling(wmax * (e1Frac - e0Frac) / 2 / maxLat) + 1);
        var v = new Vector3[rows * cols]; var nn = new Vector3[rows * cols]; var c = new Color[rows * cols];
        var uv = clear == null ? null : new Vector2[v.Length];
        var uv2 = clear == null ? null : new Vector2[v.Length];
        float along = 0;
        for (int r = 0; r < rows; r++)
        {
            int i = r % n;
            if (r > 0) along += pts[i].DistanceTo(pts[r - 1]);
            Vector2 a = pts[closed ? (i - 1 + n) % n : Math.Max(0, i - 1)], b = pts[closed ? (i + 1) % n : Math.Min(n - 1, i + 1)];
            Vector2 t = (b - a).Normalized();
            Vector2 left = new(-t.Y, t.X);
            for (int k = 0; k < cols; k++)
            {
                float fr = e0Frac + (e1Frac - e0Frac) * k / (cols - 1);      // −1 right edge … +1 left edge
                float e = fr >= 0 ? fr * hwL[i] : fr * hwR[i];
                Vector2 p = pts[i] + left * e;
                int idx = r * cols + k;
                v[idx] = G(p.X, p.Y, H(p.X, p.Y) + lift);
                nn[idx] = N(p.X, p.Y);
                c[idx] = colour(i);
                if (clear == null) continue;
                c[idx].A = clear[i];
                uv![idx] = new Vector2(e, along);
                uv2![idx] = new Vector2(hwL[i] - e, hwR[i] + e);
            }
        }
        bool[]? qm = null;
        if (mask != null)
        {
            qm = new bool[(rows - 1) * (cols - 1)];
            for (int r = 0; r + 1 < rows; r++)
                for (int k = 0; k + 1 < cols; k++) qm[r * (cols - 1) + k] = mask[r % n] && mask[(r + 1) % n];
        }
        acc.Grid(v, nn, c, rows, cols, qm, uv, uv2);
    }

    private void BuildRoads(string csvPath)
    {
        var node = new Node3D { Name = "Roads" };
        AddChild(node);
        var lines = Godot.FileAccess.GetFileAsString(DataPaths.At(csvPath)).Split('\n');
        var byId = new Dictionary<string, (List<Vector2> P, List<float> W, string Surf)>();
        var sById = new Dictionary<string, List<float>>();
        var order = new List<string>();
        for (int k = 1; k < lines.Length; k++)
        {
            var f = lines[k].Trim().Split(',');
            if (f.Length < 9) continue;
            if (!byId.TryGetValue(f[0], out var r)) { byId[f[0]] = r = (new List<Vector2>(), new List<float>(), f[8]); order.Add(f[0]); }
            r.P.Add(new Vector2(P(f[2]), P(f[3])));
            if (!sById.TryGetValue(f[0], out var sl)) sById[f[0]] = sl = new List<float>();
            sl.Add(P(f[1]));
            r.W.Add(P(f[5]));
        }
        var bowlIds = new HashSet<string>();
        var groups = new Dictionary<string, string>();
        foreach (Godot.Collections.Dictionary m in _world["roads"].AsGodotArray())
            groups[(string)m["id"]] = (string)m["group"];
        foreach (Godot.Collections.Dictionary m in _world["roads"].AsGodotArray())
            if ((string)m["group"] == "bowl") bowlIds.Add((string)m["id"]);
        // Stretches shared with the time-trial course carry the course's own markings: no road paint there.
        var onCourse = new Dictionary<string, List<(float, float)>>();
        foreach (Godot.Collections.Dictionary o in ((Godot.Collections.Dictionary)_world["time_trial"])["overlap_with_vale_roads"].AsGodotArray())
        {
            string rid = (string)o["road"];
            if (!onCourse.TryGetValue(rid, out var ol)) onCourse[rid] = ol = new List<(float, float)>();
            ol.Add(((float)(double)o["s0_m"] - 15f, (float)(double)o["s1_m"] + 15f));
        }
        _wear = SimVehicleAdapter.LoadTrailWear(GroundJson);
        var paint = new MeshAcc();
        var verge = new MeshAcc();
        foreach (var id in order)
        {
            if (bowlIds.Contains(id)) continue;   // the bowl annulus is built from its cross-section
            var (pts, w, surf) = byId[id];
            if (pts.Count < 2) continue;
            var acc = new MeshAcc();
            var col = SurfaceColour(surf);
            if (surf == "dirt" && _wear != null) TrailRibbon(acc, pts, w, col, _wear);
            else Ribbon(acc, pts, w, w, SurfaceLift(surf), _ => col, false, clear: surf is "dirt" or "gravel" ? null : ClearOfJunctions(pts, w, w, false));
            AddMesh(acc, "Road_" + id, surf switch { "concrete" => _concreteMat, "dirt" or "gravel" => _dirtMat, _ => _roadMat }, node, true);
            Verge(verge, pts, w, false);
            RoadCount++;
            _postRoads.Add((pts, w, groups.GetValueOrDefault(id, "")));
            if (surf == "asphalt" && pts.Count > 14 && w[0] >= 2.5f) RoadPaint(paint, pts, w, sById[id], onCourse.GetValueOrDefault(id));
        }
        AddMesh(paint, "RoadPaint", _paintMat, node, false);
        AddMesh(verge, "Verges", _vergeMat, node, false);
    }

    private static float P(string s) => float.Parse(s, CultureInfo.InvariantCulture);

    private static readonly Color LineWhite = new(0.9f, 0.9f, 0.87f);

    /// <summary>Edge lines 0.3 m inside both edges, open across junction mouths, and on roads 6 m and wider a centre dash
    /// (2 m paint, 6 m gap) that stops 12 m before each end; nothing on stretches shared with the time-trial course.</summary>
    private void RoadPaint(MeshAcc acc, List<Vector2> pts, List<float> w, List<float> s, List<(float, float)>? skip)
    {
        int n = pts.Count;
        var free = new bool[n];
        for (int i = 0; i < n; i++)
        {
            free[i] = true;
            if (skip != null) foreach (var (a, b) in skip) if (s[i] >= a && s[i] <= b) free[i] = false;
        }
        var both = new bool[n];
        Array.Fill(both, true);
        foreach (bool left in new[] { true, false })
        {
            var mouth = Mouth(pts, w, left, 1.6f);
            var line = new bool[n];
            for (int i = 0; i < n; i++) { line[i] = free[i] && !mouth[i]; both[i] &= !mouth[i]; }
            line = DropShortRuns(line, 8, false);
            Ribbon(acc, Offset(pts, w, -0.3f, left, false), Fill(n, 0.07f), Fill(n, 0.07f), LiftPaint, _ => LineWhite, false, mask: line);
        }
        if (w[0] < 3f) return;
        var dash = new bool[n];
        for (int i = 0; i < n; i++) dash[i] = free[i] && both[i] && i >= 6 && i < n - 6 && i % 4 < 2;
        Ribbon(acc, pts, Fill(n, 0.06f), Fill(n, 0.06f), LiftPaint, _ => LineWhite, false, mask: dash);
    }

    /// <summary>Raised kerb outside one edge of a closed course: 0.9 m wide, crowned 0.06 m above the course surface
    /// (display only: the sim drive surface has no kerb lip, KL-037), 1 m red/white blocks, resampled at 0.5 m,
    /// normals from the cross-section on the ground normal.</summary>
    private void Kerb(MeshAcc acc, List<Vector2> pts, List<float> hw, bool[] mask, bool left)
    {
        float[] lat = { 0f, 0.12f, 0.35f, 0.65f, 0.9f };    // outward from the road edge
        float[] dz = { 0f, 0.045f, 0.06f, 0.045f, 0f };
        var red = new Color(0.80f, 0.16f, 0.14f); var white = new Color(0.92f, 0.92f, 0.90f);
        int n = pts.Count;
        var edge = Offset(pts, hw, 0f, left);
        int block = 0;
        for (int i = 0; i < n; i++)
        {
            int j = (i + 1) % n;
            if (!mask[i] || !mask[j]) continue;
            Vector2 a = edge[i], b = edge[j];
            float segLen = (b - a).Length();
            int sub = Math.Max(1, (int)Math.Round(segLen / 1.0f));
            for (int q = 0; q < sub; q++, block++)
            {
                var col = block % 2 == 0 ? red : white;
                var v = new Vector3[3 * lat.Length]; var nn = new Vector3[v.Length]; var cc = new Color[v.Length];
                for (int r = 0; r < 3; r++)
                {
                    float f = (q + r * 0.5f) / sub;
                    Vector2 p0 = a.Lerp(b, f);
                    Vector2 t = (b - a) / Math.Max(segLen, 1e-3f);
                    Vector2 outv = left ? new Vector2(-t.Y, t.X) : new Vector2(t.Y, -t.X);
                    Vector3 outG = new(-outv.Y, 0, -outv.X);
                    for (int k = 0; k < lat.Length; k++)
                    {
                        Vector2 p = p0 + outv * lat[k];
                        int idx = r * lat.Length + k;
                        v[idx] = G(p.X, p.Y, H(p.X, p.Y) + LiftCourse + dz[k]);
                        int k0 = Math.Max(0, k - 1), k1 = Math.Min(lat.Length - 1, k + 1);
                        float slope = (dz[k1] - dz[k0]) / (lat[k1] - lat[k0]);
                        nn[idx] = (N(p.X, p.Y) - outG * slope).Normalized();
                        cc[idx] = col;
                    }
                }
                acc.Grid(v, nn, cc, 3, lat.Length);
            }
        }
    }

    private void BuildBowl()
    {
        var b = (Godot.Collections.Dictionary)_world["bowl"];
        double ri = (double)b["inner_radius_m"], ro = (double)b["outer_radius_m"];
        int na = 720, nr = 14;
        var v = new Vector3[(na + 1) * nr]; var n = new Vector3[v.Length]; var c = new Color[v.Length];
        for (int a = 0; a <= na; a++)
        {
            double th = 2 * Math.PI * a / na;
            for (int k = 0; k < nr; k++)
            {
                double r = ri + (ro - ri) * k / (nr - 1);
                double x = r * Math.Cos(th), y = r * Math.Sin(th);
                int idx = a * nr + k;
                v[idx] = G(x, y, H(x, y) + LiftAsphalt);
                n[idx] = N(x, y);
                c[idx] = Asphalt;
            }
        }
        var acc = new MeshAcc();
        acc.Grid(v, n, c, na + 1, nr);
        AddMesh(acc, "Bowl", _roadMat, this, true);
        // Lane lines: dashed white (6 m dash, 6 m gap).
        var lines = new MeshAcc();
        foreach (var lr in b["lane_line_radii_m"].AsGodotArray())
        {
            double r0 = (double)lr;
            int nd = (int)(2 * Math.PI * r0 / 12);
            for (int d = 0; d < nd; d++)
            {
                double t0 = d * 2 * Math.PI / nd, t1 = t0 + 6 / r0;
                var pv = new Vector3[4]; var pn = new Vector3[4]; var pc = new Color[4];
                int q = 0;
                foreach (double th in new[] { t0, t1 })
                    foreach (double rr in new[] { r0 - 0.08, r0 + 0.08 })
                    {
                        double x = rr * Math.Cos(th), y = rr * Math.Sin(th);
                        pv[q] = G(x, y, H(x, y) + LiftPaint); pn[q] = N(x, y); pc[q] = new Color(0.92f, 0.92f, 0.9f); q++;
                    }
                lines.Grid(pv, pn, pc, 2, 2);
            }
        }
        AddMesh(lines, "BowlLaneLines", _paintMat, this, false);
    }

    private void BuildPad()
    {
        var p = (Godot.Collections.Dictionary)_world["pad"];
        var cxy = p["centre_xy"].AsGodotArray();
        double cx = (double)cxy[0], cy = (double)cxy[1], R = (double)p["radius_m"];
        int nr = 18, na = 96;
        var v = new Vector3[nr * (na + 1)]; var n = new Vector3[v.Length]; var c = new Color[v.Length];
        for (int k = 0; k < nr; k++)
            for (int a = 0; a <= na; a++)
            {
                double r = R * k / (nr - 1), th = 2 * Math.PI * a / na;
                double x = cx + r * Math.Cos(th), y = cy + r * Math.Sin(th);
                int idx = k * (na + 1) + a;
                v[idx] = G(x, y, H(x, y) + LiftConcrete); n[idx] = N(x, y);
                c[idx] = SurfaceColour("concrete") * (k % 4 == 3 ? 0.9f : 1f);
            }
        var acc = new MeshAcc();
        acc.Grid(v, n, c, nr, na + 1);
        AddMesh(acc, "RoundPad", _concreteMat, this, true);
    }

    // ------------------------------------------------------------------------------------------ time trial --

    private void BuildCourse(Godot.Collections.Dictionary tt)
    {
        var node = new Node3D { Name = "TimeTrialCourse" };
        AddChild(node);
        var lines = Godot.FileAccess.GetFileAsString(DataPaths.At(CourseCsv)).Split('\n');
        var pts = new List<Vector2>(); var wl = new List<float>(); var wr = new List<float>(); var kerb = new List<bool>(); var s = new List<float>();
        for (int k = 1; k < lines.Length; k++)
        {
            var f = lines[k].Trim().Split(',');
            if (f.Length < 8) continue;
            s.Add(P(f[0])); pts.Add(new Vector2(P(f[1]), P(f[2]))); wl.Add(P(f[4])); wr.Add(P(f[5])); kerb.Add(f[7] == "1");
        }
        int n = pts.Count;
        var road = new MeshAcc();
        Ribbon(road, pts, wl, wr, LiftCourse, _ => new Color(0.30f, 0.305f, 0.315f), true, clear: ClearOfJunctions(pts, wl, wr, true));
        AddMesh(road, "CourseRoad", _courseMat, node, true);
        var verge = new MeshAcc();
        Verge(verge, pts, wl, true);
        AddMesh(verge, "CourseVerge", _vergeMat, node, false);
        // Edge lines and kerbs
        var paint = new MeshAcc();
        bool[] mouthL = Mouth(pts, wl, true, 2.2f), mouthR = Mouth(pts, wr, false, 2.2f);
        // Lines and kerbs: open across side roads, and no fragments (lines >= 8 m, kerbs >= 12 m).
        bool[] Open(bool[]? want, bool[] mouth, int minRun)
        {
            var m = new bool[n];
            for (int i = 0; i < n; i++) m[i] = (want == null || want[i]) && !mouth[i];
            return DropShortRuns(m, minRun, true);
        }
        Ribbon(paint, Offset(pts, wl, -0.35f, true), Fill(n, 0.09f), Fill(n, 0.09f), LiftPaint, _ => LineWhite, true, mask: Open(null, mouthL, 4));
        Ribbon(paint, Offset(pts, wr, -0.35f, false), Fill(n, 0.09f), Fill(n, 0.09f), LiftPaint, _ => LineWhite, true, mask: Open(null, mouthR, 4));
        var km = kerb.ToArray();
        var kerbs = new MeshAcc();
        Kerb(kerbs, pts, wl, Open(km, mouthL, 6), true);
        Kerb(kerbs, pts, wr, Open(km, mouthR, 6), false);
        AddMesh(kerbs, "CourseKerbs", _kerbMat, node, false, kerb: true);
        // start/finish (white), sector lines (yellow), start box outline (yellow)
        double L = CourseLengthM;
        void CrossLine(double st, Color col, float len)
        {
            int i = Index(s, st);
            var seg = new List<Vector2> { pts[i], pts[(i + 1) % n] };
            var dir = (pts[(i + 1) % n] - pts[i]).Normalized();
            seg[1] = pts[i] + dir * len;
            Ribbon(paint, seg, new List<float> { wl[i], wl[i] }, new List<float> { wr[i], wr[i] }, LiftPaint, _ => col, false);
        }
        CrossLine(0, new Color(1, 1, 1), 1.0f);
        var sectors = tt["sector_start_s_m"].AsGodotArray();
        for (int k = 1; k < sectors.Count; k++) CrossLine((double)sectors[k], new Color(1f, 0.85f, 0.1f), 0.6f);
        var box = tt["start_box_s_m"].AsGodotArray();
        double b0 = (double)box[0], b1 = (double)box[1];
        CrossLine(b0, new Color(1f, 0.85f, 0.1f), 0.4f);
        CrossLine(b1, new Color(1f, 0.85f, 0.1f), 0.4f);
        var boxMask = new bool[n];
        for (int i = 0; i < n; i++) boxMask[i] = s[i] >= b0 && s[i] <= b1;
        Ribbon(paint, Offset(pts, wl, -0.9f, true), Fill(n, 0.08f), Fill(n, 0.08f), LiftPaint + 0.002f, _ => new Color(1f, 0.85f, 0.1f), true, mask: boxMask);
        Ribbon(paint, Offset(pts, wr, -0.9f, false), Fill(n, 0.08f), Fill(n, 0.08f), LiftPaint + 0.002f, _ => new Color(1f, 0.85f, 0.1f), true, mask: boxMask);
        AddMesh(paint, "CoursePaint", _paintMat, node, false);

        // Gate posts with labels
        void Gate(double st, string text, Color col)
        {
            int i = Index(s, st);
            var dir = (pts[(i + 1) % n] - pts[i]).Normalized();
            var left = new Vector2(-dir.Y, dir.X);
            foreach (var side in new[] { 1f, -1f })
            {
                var p = pts[i] + left * side * ((side > 0 ? wl[i] : wr[i]) + 2.0f);
                var post = new MeshInstance3D { Mesh = new BoxMesh { Size = new Vector3(0.3f, 4f, 0.3f) }, MaterialOverride = new StandardMaterial3D { AlbedoColor = col } };
                post.Position = G(p.X, p.Y, H(p.X, p.Y) + 2f);
                node.AddChild(post);
            }
            var lab = new Label3D { Text = text, Billboard = BaseMaterial3D.BillboardModeEnum.Enabled, PixelSize = 0.01f, FontSize = 96, OutlineSize = 16, Modulate = col };
            lab.Position = G(pts[i].X, pts[i].Y, H(pts[i].X, pts[i].Y) + 5.5f);
            node.AddChild(lab);
        }
        Gate(0, "START / FINISH", new Color(1, 1, 1));
        for (int k = 1; k < sectors.Count; k++) Gate((double)sectors[k], $"S{k + 1}", new Color(1f, 0.85f, 0.1f));
        Gate(0.5 * (b0 + b1), "TIME TRIAL START", new Color(1f, 0.85f, 0.1f));

        int im = Index(s, 0.5 * (b0 + b1));
        _boxC = pts[im];
        _boxU = (pts[(im + 1) % n] - pts[(im - 1 + n) % n]).Normalized();
        _boxHl = (float)(0.5 * (b1 - b0)); _boxHw = wl[im];
        int i0 = Index(s, b0 + 6);   // inside the box: arms the time trial at once
        _ttStartXy = pts[i0];
        var d0 = pts[(i0 + 1) % n] - pts[i0];
        _ttStartYaw = Mathf.Atan2(d0.Y, d0.X);
    }

    private static List<float> Fill(int n, float v) { var l = new List<float>(n); for (int i = 0; i < n; i++) l.Add(v); return l; }

    private static int Index(List<float> s, double st)
    {
        int best = 0;
        for (int i = 0; i < s.Count; i++) if (Math.Abs(s[i] - st) < Math.Abs(s[best] - st)) best = i;
        return best;
    }

    /// <summary>Points offset sideways from the centre line to (edge + extra), left or right.</summary>
    private static List<Vector2> Offset(List<Vector2> pts, List<float> hw, float extra, bool left, bool closed = true)
    {
        int n = pts.Count;
        var o = new List<Vector2>(n);
        for (int i = 0; i < n; i++)
        {
            var t = (closed ? pts[(i + 1) % n] - pts[(i - 1 + n) % n] : pts[Math.Min(i + 1, n - 1)] - pts[Math.Max(i - 1, 0)]).Normalized();
            var l = new Vector2(-t.Y, t.X);
            o.Add(pts[i] + l * (left ? 1 : -1) * (hw[i] + extra));
        }
        return o;
    }

    // ------------------------------------------------------------------------------------- garage, sheds --

    private static Vector2 V2(Variant v) { var a = v.AsGodotArray(); return new Vector2((float)(double)a[0], (float)(double)a[1]); }

    private void BuildGarage()
    {
        var g = (Godot.Collections.Dictionary)_world["garage"];
        var node = new Node3D { Name = "Garage" };
        AddChild(node);
        Vector2 c = V2(g["centre_xy"]);
        float yaw = (float)(double)g["yaw_rad"];
        float len = (float)(double)g["length_m"], dep = (float)(double)g["depth_m"], hgt = (float)(double)g["height_m"];
        float floor = (float)(double)g["floor_z_m"];
        Vector2 ds = V2(g["door_side_xy"]), door = V2(g["door_centre_xy"]);
        node.AddChild(BuildWorkshop(c, yaw, len, dep, hgt, floor, ds, door));
        Obstacles.AddBoxIso(c.X, c.Y, yaw, len / 2 + ObstacleField.WallTrim, dep / 2 + ObstacleField.WallTrim, true);
        float dyaw = Mathf.Atan2(ds.Y, ds.X);
        var lab = new Label3D { Text = "VALE WORKSHOP", PixelSize = 0.03f, FontSize = 96, OutlineSize = 0, Modulate = new Color(0.95f, 0.95f, 0.95f), DoubleSided = false };
        lab.Position = G(door.X + ds.X * 0.24f, door.Y + ds.Y * 0.24f, floor + 7.3f);
        lab.Rotation = new Vector3(0, dyaw + Mathf.Pi, 0);
        node.AddChild(lab);
        // Apron (concrete) and the marked bay
        var ap = (Godot.Collections.Dictionary)g["apron"];
        Vector2 ac = V2(ap["centre_xy"]);
        float ahl = (float)(double)ap["half_length_m"], ahd = (float)(double)ap["half_depth_m"];
        Vector2 u = new(Mathf.Cos(yaw), Mathf.Sin(yaw));      // along the building (apron length)
        var apron = new MeshAcc();
        Rect(apron, ac, u, ahl, ahd, LiftConcrete, SurfaceColour("concrete"), 2f);
        AddMesh(apron, "Apron", _concreteMat, node, true);
        var bay = (Godot.Collections.Dictionary)g["bay"];
        _bayC = V2(bay["centre_xy"]); _bayU = ds.Normalized();
        _bayHw = (float)(double)bay["half_width_m"]; _bayHd = (float)(double)bay["half_depth_m"];
        var paint = new MeshAcc();
        var yel = new Color(1f, 0.85f, 0.1f);
        Vector2 across = new(-_bayU.Y, _bayU.X);
        Rect(paint, _bayC + across * _bayHw, _bayU, 0.08f, _bayHd, LiftPaint, yel, 2f, swap: true);
        Rect(paint, _bayC - across * _bayHw, _bayU, 0.08f, _bayHd, LiftPaint, yel, 2f, swap: true);
        Rect(paint, _bayC + _bayU * _bayHd, across, _bayHw, 0.08f, LiftPaint, yel, 2f);
        AddMesh(paint, "BayMarking", _paintMat, node, false);
        var bl = new Label3D { Text = "GARAGE BAY", Billboard = BaseMaterial3D.BillboardModeEnum.Enabled, PixelSize = 0.015f, FontSize = 80, OutlineSize = 12, Modulate = yel };
        bl.Position = G(_bayC.X, _bayC.Y, H(_bayC.X, _bayC.Y) + 3f);
        node.AddChild(bl);
        var sp = (Godot.Collections.Dictionary)_world["spawn"];
        _spawnXy = V2(sp["xy"]);
        _spawnYaw = (float)(double)sp["yaw_rad"];
    }

    /// <summary>Oriented rectangle draped on the surface: half extents hl along u, hd across (swap: hl across, hd along).</summary>
    private void Rect(MeshAcc acc, Vector2 c, Vector2 u, float hl, float hd, float lift, Color col, float spacing, bool swap = false)
    {
        Vector2 a = swap ? new Vector2(-u.Y, u.X) : u, b = swap ? u : new Vector2(-u.Y, u.X);
        int nl = Math.Max(2, (int)Math.Ceiling(2 * hl / spacing) + 1), nd = Math.Max(2, (int)Math.Ceiling(2 * hd / spacing) + 1);
        var v = new Vector3[nl * nd]; var n = new Vector3[v.Length]; var cc = new Color[v.Length];
        for (int r = 0; r < nd; r++)
            for (int k = 0; k < nl; k++)
            {
                var p = c + a * (-hl + 2 * hl * k / (nl - 1)) + b * (-hd + 2 * hd * r / (nd - 1));
                int i = r * nl + k;
                v[i] = G(p.X, p.Y, H(p.X, p.Y) + lift); n[i] = N(p.X, p.Y); cc[i] = col;
            }
        acc.Grid(v, n, cc, nd, nl);
    }

    private void BuildSigns()
    {
        var node = new Node3D { Name = "Signs" };
        AddChild(node);
        var postMat = new StandardMaterial3D { AlbedoColor = new Color(0.3f, 0.3f, 0.32f) };
        foreach (Godot.Collections.Dictionary s in _world["signs"].AsGodotArray())
        {
            Vector2 p = V2(s["xy"]);
            float h = H(p.X, p.Y);
            var post = new MeshInstance3D { Mesh = new BoxMesh { Size = new Vector3(0.15f, 2.6f, 0.15f) }, MaterialOverride = postMat };
            post.Position = G(p.X, p.Y, h + 1.3f);
            node.AddChild(post);
            Obstacles.AddCircleIso(p.X, p.Y, 0.1);
            var lab = new Label3D { Text = (string)s["text"], Billboard = BaseMaterial3D.BillboardModeEnum.Enabled, PixelSize = 0.007f, FontSize = 72, OutlineSize = 14,
                Modulate = new Color(1, 1, 1), VisibilityRangeEnd = 160f };
            lab.Position = G(p.X, p.Y, h + 3.0f);
            node.AddChild(lab);
        }
    }

    // ------------------------------------------------------------------------------- trackside furniture --

    private static StandardMaterial3D Flat(float r, float g, float b) => new() { AlbedoColor = new Color(r, g, b), Roughness = 0.8f };

    /// <summary>Boards, stop signs and lines, SLOW markings, gravel and tyre walls (positions: tools/track/vale_furniture.py).</summary>
    private void BuildFurniture()
    {
        if (!_world.ContainsKey("furniture")) return;
        var f = (Godot.Collections.Dictionary)_world["furniture"];
        var node = new Node3D { Name = "Furniture" };
        AddChild(node);
        var post = Flat(0.35f, 0.36f, 0.38f); var white = Flat(0.92f, 0.92f, 0.9f); var red = Flat(0.78f, 0.06f, 0.07f);
        var postMesh = new BoxMesh { Size = new Vector3(0.08f, 2.4f, 0.08f) };
        var plate = new BoxMesh { Size = new Vector3(1.0f, 0.75f, 0.04f) };
        var octagon = new CylinderMesh { TopRadius = 0.46f, BottomRadius = 0.46f, Height = 0.04f, RadialSegments = 8, Rings = 0 };
        var rim = new CylinderMesh { TopRadius = 0.5f, BottomRadius = 0.5f, Height = 0.03f, RadialSegments = 8, Rings = 0 };

        // A post at p whose face looks back at traffic travelling along dir.
        Node3D Stand(Vector2 p, Vector2 dir)
        {
            var d = G(dir.X, dir.Y, 0).Normalized();
            var n = new Node3D { Position = G(p.X, p.Y, H(p.X, p.Y)), Rotation = new Vector3(0, Mathf.Atan2(-d.X, -d.Z), 0) };
            n.AddChild(new MeshInstance3D { Mesh = postMesh, MaterialOverride = post, Position = new Vector3(0, 1.2f, -0.06f), VisibilityRangeEnd = 400f });
            node.AddChild(n);
            Obstacles.AddCircleIso(p.X, p.Y, 0.06);
            return n;
        }
        void Part(Node3D n, Mesh m, Material mat, Vector3 at, Vector3 rot) =>
            n.AddChild(new MeshInstance3D { Mesh = m, MaterialOverride = mat, Position = at, Rotation = rot, VisibilityRangeEnd = 700f });
        // Flat text on the road, read by traffic travelling along dir.
        void RoadText(string text, Vector2 p, Vector2 dir)
        {
            Vector3 up = N(p.X, p.Y), along = G(dir.X, dir.Y, 0).Normalized();
            along = (along - up * along.Dot(up)).Normalized();
            var lab = new Label3D { Text = text, FontSize = 96, PixelSize = 0.009f, OutlineSize = 0, Modulate = LineWhite, Shaded = true, DoubleSided = false, VisibilityRangeEnd = 180f };
            lab.Transform = new Transform3D(new Basis(along.Cross(up), along * 2.4f, up), G(p.X, p.Y, H(p.X, p.Y)) + up * 0.06f);
            node.AddChild(lab);
        }

        foreach (Godot.Collections.Dictionary b in f["boards"].AsGodotArray())
        {
            var n = Stand(V2(b["xy"]), V2(b["dir"]));
            Part(n, plate, white, new Vector3(0, 2.1f, 0), Vector3.Zero);
            n.AddChild(new Label3D { Text = (string)b["text"], FontSize = 96, PixelSize = 0.0058f, OutlineSize = 0, Modulate = new Color(0.05f, 0.05f, 0.05f), Position = new Vector3(0, 2.1f, 0.03f), DoubleSided = false, VisibilityRangeEnd = 350f });
        }
        foreach (Godot.Collections.Dictionary s in f["slow"].AsGodotArray()) RoadText("SLOW", V2(s["xy"]), V2(s["dir"]));

        var paint = new MeshAcc();
        foreach (Godot.Collections.Dictionary s in f["stops"].AsGodotArray())
        {
            Vector2 a = V2(s["a"]), b = V2(s["b"]), dir = V2(s["dir"]).Normalized();
            var pts = new List<Vector2>();
            int m = Math.Max(2, (int)Math.Ceiling(a.DistanceTo(b)) + 1);
            for (int i = 0; i < m; i++) pts.Add(a.Lerp(b, i / (m - 1f)));
            Ribbon(paint, pts, Fill(m, 0.2f), Fill(m, 0.2f), LiftPaint, _ => LineWhite, false);
            RoadText("STOP", (a + b) / 2 - dir * 3.2f, dir);
            if (s["sign"].VariantType == Variant.Type.Nil) continue;
            var n = Stand(V2(s["sign"]), dir);
            var face = new Vector3(Mathf.Pi / 2, 0, 0); 
            var turn = Basis.FromEuler(face) * new Basis(Vector3.Up, Mathf.Pi / 8);
            Part(n, rim, white, new Vector3(0, 2.3f, -0.012f), turn.GetEuler());
            Part(n, octagon, red, new Vector3(0, 2.3f, 0), turn.GetEuler());
            n.AddChild(new Label3D { Text = "STOP", FontSize = 96, PixelSize = 0.0033f, OutlineSize = 0, Position = new Vector3(0, 2.3f, 0.03f), DoubleSided = false, VisibilityRangeEnd = 250f });
        }
        AddMesh(paint, "StopLines", _paintMat, node, false);

        var gravel = new MeshAcc();
        foreach (Godot.Collections.Dictionary g in f["gravel"].AsGodotArray())
        {
            var pts = new List<Vector2>(); var hw = new List<float>();
            foreach (Variant p in g["pts"].AsGodotArray()) pts.Add(V2(p));
            foreach (Variant w in g["half_width"].AsGodotArray()) hw.Add((float)(double)w);
            Ribbon(gravel, pts, hw, hw, LiftDirt, _ => new Color(0.74f, 0.68f, 0.55f), false, maxLat: 1.2f);
        }
        AddMesh(gravel, "Gravel", SurfaceMat(0.45f, 0.18f, 1.0f, 0.0006f), node, false);

        var tyre = new CylinderMesh { TopRadius = 0.34f, BottomRadius = 0.34f, Height = 0.9f, RadialSegments = 10, Rings = 0,
            Material = new StandardMaterial3D { VertexColorUseAsAlbedo = true, Roughness = 0.95f } };
        foreach (Godot.Collections.Dictionary w in f["tyre_walls"].AsGodotArray())
        {
            var st = w["stacks"].AsGodotArray();
            var mm = new MultiMesh { TransformFormat = MultiMesh.TransformFormatEnum.Transform3D, UseColors = true, Mesh = tyre, InstanceCount = st.Count * 2 };
            for (int i = 0; i < st.Count; i++)
            {
                Vector2 p = V2(st[i]); float h = H(p.X, p.Y);
                mm.SetInstanceTransform(2 * i, new Transform3D(Basis.Identity, G(p.X, p.Y, h + 0.4f)));
                mm.SetInstanceColor(2 * i, new Color(0.06f, 0.06f, 0.065f));
                // Painted top band: four stacks red, four white.
                mm.SetInstanceTransform(2 * i + 1, new Transform3D(Basis.FromScale(new Vector3(1.03f, 0.28f, 1.03f)), G(p.X, p.Y, h + 0.85f)));
                mm.SetInstanceColor(2 * i + 1, i / 4 % 2 == 0 ? new Color(0.75f, 0.07f, 0.07f) : new Color(0.9f, 0.9f, 0.88f));
                Obstacles.AddCircleIso(p.X, p.Y, 0.36);
            }
            node.AddChild(new MultiMeshInstance3D { Multimesh = mm, Name = "TyreWall" });
        }
    }

    // ------------------------------------------------------------------------------- car park, distant hills --

    private Vector2 _parkXy; private float _parkYaw; private bool _hasPark;

    /// <summary>Central car park (the game's spawn): asphalt, two double rows of bays, lamp posts, entrance onto the road beside it.</summary>
    private void BuildCarPark()
    {
        if (!_world.ContainsKey("car_park")) return;
        var cp = (Godot.Collections.Dictionary)_world["car_park"];
        var node = new Node3D { Name = "CarPark" };
        AddChild(node);
        Vector2 c = V2(cp["centre_xy"]);
        float yaw = (float)(double)cp["yaw_rad"], hl = (float)(double)cp["half_length_m"], hd = (float)(double)cp["half_depth_m"];
        Vector2 u = new(Mathf.Cos(yaw), Mathf.Sin(yaw)), v = new(-u.Y, u.X);
        var slab = new MeshAcc();
        Rect(slab, c, u, hl, hd, LiftAsphalt, Asphalt, 3f);
        var gate = (Godot.Collections.Dictionary)cp["gate"];
        Vector2 gc = V2(gate["centre_xy"]);
        float ghl = (float)(double)gate["half_length_m"], ghw = (float)(double)gate["half_width_m"];
        Rect(slab, gc, new Vector2(1, 0), ghl, ghw, LiftAsphalt, Asphalt, 2f);
        AddMesh(slab, "CarParkSurface", _roadMat, node, true);

        const float BayW = 2.8f, BayL = 5.0f;
        var paint = new MeshAcc();
        int bays = (int)((2 * hl - 16f) / BayW);
        float run = bays * BayW;
        foreach (float row in new[] { -0.5f * hd + 1f, 0.5f * hd - 1f })            // spine of each double row, across the park
        {
            Rect(paint, c + v * row, u, run / 2, 0.05f, LiftPaint, LineWhite, 3f);
            for (int b = 0; b <= bays; b++)
                Rect(paint, c + v * row + u * (-run / 2 + b * BayW), v, BayL, 0.05f, LiftPaint, LineWhite, 2.5f);
        }
        AddMesh(paint, "CarParkBays", _paintMat, node, false);

        var steel = new StandardMaterial3D { AlbedoColor = new Color(0.42f, 0.44f, 0.46f), Roughness = 0.6f };
        var lamp = LampMaterial();
        foreach (float a in new[] { -hl + 1.0f, hl - 1.0f })
            foreach (float d in new[] { -hd + 1.0f, 0f, hd - 1.0f })
            {
                Vector2 p = c + u * a + v * d;
                float h = H(p.X, p.Y);
                node.AddChild(new MeshInstance3D { Mesh = new CylinderMesh { TopRadius = 0.07f, BottomRadius = 0.11f, Height = 7f, RadialSegments = 8 }, MaterialOverride = steel, Position = G(p.X, p.Y, h + 3.5f) });
                node.AddChild(new MeshInstance3D { Mesh = new BoxMesh { Size = new Vector3(0.45f, 0.12f, 0.9f) }, MaterialOverride = lamp, Position = G(p.X, p.Y, h + 7f) });
                Obstacles.AddCircleIso(p.X, p.Y, 0.12);
                Lamp(p, h + 6.9f, 26f);
            }
        ParkDetail(node, c, yaw, hl, hd);
        var sp = (Godot.Collections.Dictionary)cp["spawn"];
        _parkXy = V2(sp["xy"]); _parkYaw = (float)(double)sp["yaw_rad"]; _hasPark = true;
    }

    /// <summary>Low-poly hills round the edge of the LIDAR ground, so the world does not end in a cliff (scenery only).</summary>
    private void BuildHills()
    {
        var f = Field!;
        double x0 = f.X0, x1 = f.X0 + (f.Nx - 1) * f.CellM, y0 = f.Y0, y1 = f.Y0 + (f.Ny - 1) * f.CellM;
        const int Seg = 192;
        float[] outw = { 0f, 60f, 220f, 480f, 850f, 1400f, 2100f, 2800f };
        var noise = new FastNoiseLite { Seed = 7, Frequency = 0.0011f, FractalOctaves = 3 };
        var v = new Vector3[outw.Length * (Seg + 1)]; var c = new Color[v.Length]; var n = new Vector3[v.Length];
        for (int k = 0; k <= Seg; k++)
        {
            double t = 4.0 * (k % Seg) / Seg; int side = (int)t; double q = t - side;     // walk the rectangle's edge
            (double x, double y) = side switch { 0 => (x0 + (x1 - x0) * q, y0), 1 => (x1, y0 + (y1 - y0) * q), 2 => (x1 - (x1 - x0) * q, y1), _ => (x0, y1 - (y1 - y0) * q) };
            double cx = 0.5 * (x0 + x1), cy = 0.5 * (y0 + y1), dl = Math.Sqrt((x - cx) * (x - cx) + (y - cy) * (y - cy));
            float edge = H(x, y);
            for (int r = 0; r < outw.Length; r++)
            {
                double px = x + (x - cx) / dl * outw[r], py = y + (y - cy) / dl * outw[r];
                float far = Mathf.Clamp(outw[r] / 1400f, 0f, 1f);
                float hill = 60f + 190f * noise.GetNoise2D((float)px, (float)py);
                v[r * (Seg + 1) + k] = G(px, py, r == 0 ? edge - 0.4f : Mathf.Lerp(edge, hill, far * far * (3 - 2 * far)));
                c[r * (Seg + 1) + k] = new Color(1, 1, 1);
            }
        }
        for (int r = 0; r < outw.Length; r++)
            for (int k = 0; k <= Seg; k++)
            {
                Vector3 a = v[r * (Seg + 1) + (k + 1) % Seg] - v[r * (Seg + 1) + (k - 1 + Seg) % Seg];
                Vector3 b = v[Math.Min(r + 1, outw.Length - 1) * (Seg + 1) + k] - v[Math.Max(r - 1, 0) * (Seg + 1) + k];
                var nn = a.Cross(b).Normalized();
                n[r * (Seg + 1) + k] = nn.Y < 0 ? -nn : nn;
            }
        var acc = new MeshAcc();
        acc.Grid(v, n, c, outw.Length, Seg + 1);
        var mi = acc.Instance("Hills", TerrainMaterial)!;
        mi.CastShadow = GeometryInstance3D.ShadowCastingSetting.Off;
        AddChild(mi);
    }

    /// <summary>The ground's extent in the Godot frame: (min x, min z, size x, size z).</summary>
    public Vector4 GroundRect()
    {
        var f = Field!;
        float sx = (float)((f.Ny - 1) * f.CellM), sz = (float)((f.Nx - 1) * f.CellM);
        return new Vector4((float)-f.Y0 - sx, (float)-f.X0 - sz, sx, sz);
    }

    /// <summary>Drive-surface maps for the grass shader: heights (R32F, half resolution) and a grass mask (R8), u = ISO x, v = ISO y.
    /// Returns [height texture, mask texture, rect (x0, y0, size x, size y)].</summary>
    public Godot.Collections.Array GrassMaps()
    {
        var f = Field!;
        int nx = f.Nx / 2, ny = f.Ny / 2;
        var hb = new byte[nx * ny * 4]; var mb = new byte[nx * ny];
        for (int j = 0; j < ny; j++)
            for (int i = 0; i < nx; i++)
            {
                double x = f.X0 + 2 * i * f.CellM, y = f.Y0 + 2 * j * f.CellM;
                BitConverter.TryWriteBytes(new Span<byte>(hb, 4 * (j * nx + i), 4), H(x, y));
                bool grass = true;
                for (int b = -1; b <= 1 && grass; b++) for (int a = -1; a <= 1 && grass; a++) grass = f.RawSurfaceAt(x + a, y + b) == HeightfieldGround.GrassId;
                mb[j * nx + i] = grass ? (byte)255 : (byte)0;
            }
        var ht = ImageTexture.CreateFromImage(Image.CreateFromData(nx, ny, false, Image.Format.Rf, hb));
        var mt = ImageTexture.CreateFromImage(Image.CreateFromData(nx, ny, false, Image.Format.R8, mb));
        float cell = 2 * (float)f.CellM;                    // texel centres sit on the nodes: shift by half a texel
        return new() { ht, mt, new Vector4((float)f.X0 - cell / 2, (float)f.Y0 - cell / 2, nx * cell, ny * cell) };
    }

    // ------------------------------------------------------------------------------------- spawns, triggers --

    private (Vector3 Point, float Yaw) Spawn(Vector2 xy, float yaw) => (G(xy.X, xy.Y, H(xy.X, xy.Y)), yaw);

    /// <summary>On the garage apron, facing away from the door. Godot ground point + Godot yaw (= ISO yaw).</summary>
    public Godot.Collections.Array SpawnGarage() { var (p, y) = Spawn(_spawnXy, _spawnYaw); return new() { p, y }; }

    /// <summary>Central car park, facing its exit (the garage apron on an old world file without a car park).</summary>
    public Godot.Collections.Array SpawnCarPark() { if (!_hasPark) return SpawnGarage(); var (p, y) = Spawn(_parkXy, _parkYaw); return new() { p, y }; }

    /// <summary>Inside the time-trial start box, facing the line.</summary>
    public Godot.Collections.Array SpawnTimeTrial() { var (p, y) = Spawn(_ttStartXy, _ttStartYaw); return new() { p, y }; }

    /// <summary>On bowl lane 3 (r = 511 m) at the south point, facing anticlockwise (the bowl's direction).</summary>
    public Godot.Collections.Array SpawnBowl() { var (p, y) = Spawn(new Vector2(0, -511f), 0f); return new() { p, y }; }

    /// <summary>Call once per physics tick with the car position (Godot frame); emits the trigger signals on entry/exit.</summary>
    public void UpdateTriggers(Vector3 carGodot)
    {
        var q = new Vector2(-carGodot.Z, -carGodot.X);
        bool bay = Inside(q, _bayC, _bayU, _bayHd, _bayHw);
        if (bay && !InGarageBay) EmitSignal(SignalName.GarageEntered);
        else if (!bay && InGarageBay) EmitSignal(SignalName.GarageExited);
        InGarageBay = bay;
        bool box = Inside(q, _boxC, _boxU, _boxHl, _boxHw);
        if (box && !InStartBox) EmitSignal(SignalName.TimeTrialStartEntered);
        InStartBox = box;
    }

    /// <summary>Godot position of the garage bay centre (for tests and the later garage screen).</summary>
    public Vector3 GarageBayCentre() => G(_bayC.X, _bayC.Y, H(_bayC.X, _bayC.Y));

    public Vector3 StartBoxCentre() => G(_boxC.X, _boxC.Y, H(_boxC.X, _boxC.Y));

    private static bool Inside(Vector2 q, Vector2 c, Vector2 u, float halfAlong, float halfAcross)
    {
        var d = q - c;
        return Math.Abs(d.Dot(u)) <= halfAlong && Math.Abs(d.Dot(new Vector2(-u.Y, u.X))) <= halfAcross;
    }
}
