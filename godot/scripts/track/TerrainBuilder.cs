using System;
using Godot;

namespace Mx5Racing;

/// <summary>
/// Builds the ground mesh from a heightfield written by <c>tools/track/build_terrain.py</c>
/// (<c>track/terrain/*_ground.json</c> + <c>.f32</c>). Display only: the sim never reads this mesh; it reads the road
/// data file (ADR-030, PHYSICS_MODEL §4.4). Heights and grid are in the track's ISO frame; converted to Godot here
/// (circuits with a "cover" entry also get the ground map, the hills beyond and the look-ups the scenery asks) with the same axis map as everywhere else: (x_g, y_g, z_g) = (−y, z, −x).
/// </summary>
public partial class TerrainBuilder : Node3D
{
    private const int ChunkCells = 64;
    /// <summary>Whether the land itself throws shadows. Off for the stages, whose land is several times larger; it shows only with a low sun.</summary>
    public bool Shadows { get; set; } = true;

    public string Attribution { get; private set; } = "";
    public int Nx { get; private set; }
    public int Ny { get; private set; }
    /// <summary>Ground look of a mapped circuit; null for a plain one.</summary>
    public ShaderMaterial? TerrainMaterial { get; private set; }
    public float SeaLevel { get; private set; } = -1e4f;
    private float[] _h = [];
    private double _x0, _y0, _cell;
    private bool _city;
    private byte[] _cover = [];          // R, G, B, A per 2 m pixel: tarmac, gravel, wood, mown strip (128 = edge)
    private int _cw, _ch;
    private double _cc;
    public string LoadError { get; private set; } = "";

    /// <summary>Loads the header at <paramref name="jsonPath"/> (res:// or absolute) and builds one mesh child. Returns false on failure.</summary>
    public bool Build(string jsonPath)
    {
        try
        {
            jsonPath = DataPaths.At(jsonPath);
            var header = Json.ParseString(FileAccess.GetFileAsString(jsonPath)).AsGodotDictionary();
            string dir = jsonPath.GetBaseDir();
            byte[] bytes = FileAccess.GetFileAsBytes(dir.PathJoin((string)header["heights_file"]));
            int nx = (int)header["nx"], ny = (int)header["ny"];
            double x0 = (double)header["x0_m"], y0 = (double)header["y0_m"], cell = (double)header["cell_m"];
            if (bytes.Length != nx * ny * 4) throw new InvalidOperationException($"heights file has {bytes.Length} bytes, expected {nx * ny * 4}");
            var h = new float[nx * ny];
            Buffer.BlockCopy(bytes, 0, h, 0, bytes.Length);
            if (!BitConverter.IsLittleEndian) throw new PlatformNotSupportedException("big-endian host");
            Attribution = (string)header["attribution"];
            Nx = nx; Ny = ny; _h = h; _x0 = x0; _y0 = y0; _cell = cell;
            LoadCover(header, dir);

            var verts = new Vector3[nx * ny];
            var normals = new Vector3[nx * ny];
            var colours = new Color[nx * ny];
            float H(int ix, int iy) => h[Math.Clamp(iy, 0, ny - 1) * nx + Math.Clamp(ix, 0, nx - 1)];
            for (int iy = 0; iy < ny; iy++)
                for (int ix = 0; ix < nx; ix++)
                {
                    int k = iy * nx + ix;
                    double x = x0 + ix * cell, y = y0 + iy * cell;
                    verts[k] = new Vector3((float)-y, h[k], (float)-x);
                    // ISO gradient by central differences, then the normal mapped to Godot.
                    double gx = (H(ix + 1, iy) - H(ix - 1, iy)) / (2 * cell), gy = (H(ix, iy + 1) - H(ix, iy - 1)) / (2 * cell);
                    var nIso = new Vector3((float)-gx, (float)-gy, 1).Normalized();
                    normals[k] = new Vector3(-nIso.Y, nIso.Z, -nIso.X);
                    float steep = Mathf.Clamp((float)Math.Sqrt(gx * gx + gy * gy) / 0.8f, 0, 1);
                    colours[k] = new Color(0.17f, 0.27f, 0.10f).Lerp(new Color(0.30f, 0.26f, 0.17f), steep);
                }
            Material mat = TerrainMaterial != null ? TerrainMaterial : new StandardMaterial3D
            {
                VertexColorUseAsAlbedo = true,
                VertexColorIsSrgb = true,
                CullMode = BaseMaterial3D.CullModeEnum.Disabled,
                Roughness = 1.0f,
            };
            // In squares, so that what is behind the camera or out of reach of the shadows is not drawn.
            for (int y0c = 0; y0c + 1 < ny; y0c += ChunkCells)
                for (int x0c = 0; x0c + 1 < nx; x0c += ChunkCells)
                {
                    int cols = Math.Min(ChunkCells, nx - 1 - x0c) + 1, rows = Math.Min(ChunkCells, ny - 1 - y0c) + 1;
                    var cv = new Vector3[cols * rows]; var cn = new Vector3[cols * rows]; var cc = new Color[cols * rows];
                    for (int r = 0; r < rows; r++)
                    {
                        int from = (y0c + r) * nx + x0c;
                        Array.Copy(verts, from, cv, r * cols, cols);
                        Array.Copy(normals, from, cn, r * cols, cols);
                        Array.Copy(colours, from, cc, r * cols, cols);
                    }
                    var idx = new int[(cols - 1) * (rows - 1) * 6];
                    int t = 0;
                    for (int r = 0; r + 1 < rows; r++)
                        for (int k = 0; k + 1 < cols; k++)
                        {
                            int a = r * cols + k, b = a + 1, c = a + cols, d = c + 1;
                            idx[t++] = a; idx[t++] = d; idx[t++] = b;
                            idx[t++] = a; idx[t++] = c; idx[t++] = d;
                        }
                    var arrays = new Godot.Collections.Array();
                    arrays.Resize((int)Mesh.ArrayType.Max);
                    arrays[(int)Mesh.ArrayType.Vertex] = cv;
                    arrays[(int)Mesh.ArrayType.Normal] = cn;
                    arrays[(int)Mesh.ArrayType.Color] = cc;
                    arrays[(int)Mesh.ArrayType.Index] = idx;
                    var mesh = new ArrayMesh();
                    mesh.AddSurfaceFromArrays(Mesh.PrimitiveType.Triangles, arrays);
                    AddChild(new MeshInstance3D { Name = $"Ground_{x0c}_{y0c}", Mesh = mesh, MaterialOverride = mat, CastShadow = Shadows ? GeometryInstance3D.ShadowCastingSetting.On : GeometryInstance3D.ShadowCastingSetting.Off });
                }
            if (header.ContainsKey("far")) BuildFar((Godot.Collections.Dictionary)header["far"], dir);
            return true;
        }
        catch (Exception e)
        {
            LoadError = e.Message;
            GD.PushError("TerrainBuilder: " + e.Message);
            return false;
        }
    }

    private void LoadCover(Godot.Collections.Dictionary header, string dir)
    {
        if (!header.ContainsKey("cover")) return;
        var c = (Godot.Collections.Dictionary)header["cover"];
        var img = new Image();
        if (img.LoadPngFromBuffer(FileAccess.GetFileAsBytes(dir.PathJoin((string)c["file"]))) != Error.Ok) throw new InvalidOperationException("cover map cannot be read");
        img.Convert(Image.Format.Rgba8);
        _cw = img.GetWidth(); _ch = img.GetHeight(); _cc = (double)c["cell_m"]; _cover = img.GetData();
        if (header.ContainsKey("sea_level_m")) SeaLevel = (float)header["sea_level_m"];
        _city = header.ContainsKey("city");              // a street circuit: the bands are tarmac, hole, park, paving (build_street_circuits.py)
        TerrainMaterial = new ShaderMaterial { Shader = GD.Load<Shader>($"res://godot/assets/track/{(_city ? "city" : "circuit")}_ground.gdshader") };
        TerrainMaterial.SetShaderParameter("detail", GD.Load<Texture2D>("res://godot/assets/track/road_detail.png"));
        TerrainMaterial.SetShaderParameter("cover", ImageTexture.CreateFromImage(img));
        TerrainMaterial.SetShaderParameter("cover_rect", new Vector4((float)_x0, (float)_y0, (float)(_cw * _cc), (float)(_ch * _cc)));
        TerrainMaterial.SetShaderParameter("sea_level", SeaLevel);
    }

    private float[] _far = [];
    private double _fx, _fy, _fc;
    private int _fnx, _fny;

    /// <summary>Height of the coarse land beyond the map.</summary>
    public float FarHeightAt(Vector3 p)
    {
        if (_far.Length == 0) return -1e5f;
        double u = Math.Clamp((-p.Z - _fx) / _fc, 0, _fnx - 1.001), v = Math.Clamp((-p.X - _fy) / _fc, 0, _fny - 1.001);
        int i = (int)u, j = (int)v;
        float a = _far[j * _fnx + i], b = _far[j * _fnx + i + 1], c = _far[(j + 1) * _fnx + i], d = _far[(j + 1) * _fnx + i + 1];
        double fu = u - i, fv = v - j;
        return (float)((a * (1 - fu) + b * fu) * (1 - fv) + (c * (1 - fu) + d * fu) * fv);
    }

    /// <summary>The coarse land out to the horizon, with a hole where the detailed ground is.</summary>
    private void BuildFar(Godot.Collections.Dictionary f, string dir)
    {
        int nx = (int)f["nx"], ny = (int)f["ny"];
        double x0 = (double)f["x0_m"], y0 = (double)f["y0_m"], c = (double)f["cell_m"];
        var h = new float[nx * ny];
        Buffer.BlockCopy(FileAccess.GetFileAsBytes(dir.PathJoin((string)f["file"])), 0, h, 0, nx * ny * 4);
        _far = h; _fx = x0; _fy = y0; _fc = c; _fnx = nx; _fny = ny;
        double x1 = _x0 + (Nx - 1) * _cell, y1 = _y0 + (Ny - 1) * _cell;
        var st = new SurfaceTool();
        st.Begin(Mesh.PrimitiveType.Triangles);
        for (int j = 0; j < ny; j++)
            for (int i = 0; i < nx; i++)
            {
                double x = x0 + i * c, y = y0 + j * c;
                // Under the rim of the detailed ground it lies a little lower, so the two never fight.
                bool rim = x > _x0 - c && x < x1 + c && y > _y0 - c && y < y1 + c;
                st.SetSmoothGroup(0);
                st.AddVertex(new Vector3((float)-y, h[j * nx + i] - (rim ? 1.5f : 0f), (float)-x));
            }
        for (int j = 0; j + 1 < ny; j++)
            for (int i = 0; i + 1 < nx; i++)
            {
                double x = x0 + i * c, y = y0 + j * c;
                if (x > _x0 + _cell && x + c < x1 - _cell && y > _y0 + _cell && y + c < y1 - _cell) continue;
                int a = j * nx + i, b = a + 1, d = a + nx, e = d + 1;
                foreach (int k in new[] { a, e, b, a, d, e }) st.AddIndex(k);
            }
        st.GenerateNormals();
        AddChild(new MeshInstance3D { Name = "FarLand", Mesh = st.Commit(), MaterialOverride = TerrainMaterial, CastShadow = GeometryInstance3D.ShadowCastingSetting.Off });
        // A skirt under the rim closes the step to the coarse land.
        var sk = new SurfaceTool();
        sk.Begin(Mesh.PrimitiveType.Triangles);
        void Side(Func<int, (int, int)> at, int n)
        {
            for (int k = 0; k + 1 < n; k++)
            {
                var (ai, aj) = at(k); var (bi, bj) = at(k + 1);
                Vector3 V(int i, int j, float down) => new((float)-(_y0 + j * _cell), _h[j * Nx + i] - down, (float)-(_x0 + i * _cell));
                foreach (var v in new[] { V(ai, aj, 0), V(bi, bj, 0), V(bi, bj, 12), V(ai, aj, 0), V(bi, bj, 12), V(ai, aj, 12) }) { sk.SetNormal(Vector3.Up); sk.AddVertex(v); }
            }
        }
        Side(k => (k, 0), Nx); Side(k => (k, Ny - 1), Nx); Side(k => (0, k), Ny); Side(k => (Nx - 1, k), Ny);
        AddChild(new MeshInstance3D { Name = "Rim", Mesh = sk.Commit(), MaterialOverride = TerrainMaterial, CastShadow = GeometryInstance3D.ShadowCastingSetting.Off });
    }

    // --------------------------------------------------------------- look-ups (Godot-frame points, like SimVehicleAdapter's) --

    /// <summary>Height of the drawn ground at an ISO point, on the very triangle that is drawn.</summary>
    public float HeightIso(double x, double y)
    {
        double u = Math.Clamp((x - _x0) / _cell, 0, Nx - 1.0001), v = Math.Clamp((y - _y0) / _cell, 0, Ny - 1.0001);
        int i = (int)u, j = (int)v;
        double fu = u - i, fv = v - j;
        float a = _h[j * Nx + i], b = _h[j * Nx + i + 1], c = _h[(j + 1) * Nx + i], d = _h[(j + 1) * Nx + i + 1];
        return (float)(fu >= fv ? a + fu * (b - a) + fv * (d - b) : a + fv * (c - a) + fu * (d - c));
    }

    public double FieldHeightAt(Vector3 p) => HeightIso(-p.Z, -p.X);

    private int Cover(double x, double y, int band)
    {
        int i = (int)Math.Floor((x - _x0) / _cc), j = (int)Math.Floor((y - _y0) / _cc);
        return i < 0 || j < 0 || i >= _cw || j >= _ch ? 0 : _cover[4 * (j * _cw + i) + band];
    }

    /// <summary>1 = open grass or wood floor; 0 = tarmac, gravel, or the mown strip inside the barriers; −1 outside the map.</summary>
    public int FieldSurfaceAt(Vector3 p)
    {
        double x = -p.Z, y = -p.X;
        if (_cover.Length == 0 || x < _x0 || y < _y0 || x > _x0 + _cw * _cc || y > _y0 + _ch * _cc || _h.Length == 0) return -1;
        return Cover(x, y, 0) >= 128 || Cover(x, y, 1) >= 128 || Cover(x, y, 3) >= 128 || HeightIso(x, y) < SeaLevel + 1f ? 0 : 1;
    }

    /// <summary>What the map shows here: 0 grass, 1 tarmac, 2 gravel.</summary>
    public int GroundKindAt(Vector3 p) => _city ? Cover(-p.Z, -p.X, 2) >= 128 ? 0 : 1 : Cover(-p.Z, -p.X, 1) >= 128 ? 2 : Cover(-p.Z, -p.X, 0) >= 128 ? 1 : 0;

    /// <summary>A street circuit's water (or its own trench): the ground is cut away there.</summary>
    public bool HoleAt(Vector3 p) => _city && Cover(-p.Z, -p.X, 1) >= 128;

    /// <summary>−8 .. 8: metres inside the edge of a wood.</summary>
    public float WoodAt(Vector3 p) => _cover.Length == 0 ? -8f : (Cover(-p.Z, -p.X, 2) - 128) * (8f / 127f);

    public Vector4 GroundRect()
    {
        float sx = (float)((Ny - 1) * _cell), sz = (float)((Nx - 1) * _cell);
        return new Vector4((float)-_y0 - sx, (float)-_x0 - sz, sx, sz);
    }

    /// <summary>Height and grass maps for grass.gdshader, as ValeWorld gives them.</summary>
    public Godot.Collections.Array GrassMaps()
    {
        var hb = new byte[Nx * Ny * 4];
        Buffer.BlockCopy(_h, 0, hb, 0, hb.Length);
        var mb = new byte[_cw * _ch];
        for (int k = 0; k < mb.Length; k++)
            mb[k] = _cover[4 * k] < 110 && _cover[4 * k + 1] < 110 && _cover[4 * k + 3] < 110 ? (byte)255 : (byte)0;
        return [ImageTexture.CreateFromImage(Image.CreateFromData(Nx, Ny, false, Image.Format.Rf, hb)),
            ImageTexture.CreateFromImage(Image.CreateFromData(_cw, _ch, false, Image.Format.R8, mb)),
            new Vector4((float)_x0, (float)_y0, (float)(_cw * _cc), (float)(_ch * _cc))];
    }

    /// <summary>Which ground is where beside the road, for the sim: tarmac and gravel from the cover map, grass elsewhere.</summary>
    public static Mx5.Sim.Surface.ISurfaceProvider? Verges(string groundJson, Mx5.Sim.Surface.SurfaceTable table)
    {
        string path = DataPaths.At(groundJson);
        if (!FileAccess.FileExists(path)) return null;
        var header = Json.ParseString(FileAccess.GetFileAsString(path)).AsGodotDictionary();
        if (!header.ContainsKey("cover")) return null;
        var t = new TerrainBuilder { _x0 = (double)header["x0_m"], _y0 = (double)header["y0_m"] };
        try
        {
            t.LoadCover(header, path.GetBaseDir());
            byte grass = (byte)table.IndexOf("grass"), gravel = (byte)table.IndexOf("gravel"), asphalt = (byte)table.IndexOf("asphalt");
            var ids = new byte[t._cw * t._ch];
            for (int k = 0; k < ids.Length; k++) ids[k] = t._city ? t._cover[4 * k + 2] >= 128 ? grass : asphalt : t._cover[4 * k + 1] >= 128 ? gravel : t._cover[4 * k] >= 128 ? asphalt : grass;
            return new Mx5.Sim.Surface.GridSurfaceProvider(t._x0, t._y0, t._cc, t._cw, t._ch, ids, grass);
        }
        finally { t.Free(); }
    }
}
