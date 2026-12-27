using System;
using Godot;

namespace Mx5Racing;

/// <summary>
/// Builds the ground mesh from a heightfield written by <c>tools/track/build_terrain.py</c>
/// (<c>track/terrain/*_ground.json</c> + <c>.f32</c>). Display only: the sim never reads this mesh; it reads the road
/// data file (ADR-030, PHYSICS_MODEL §4.4). Heights and grid are in the track's ISO frame; converted to Godot here
/// with the same axis map as everywhere else: (x_g, y_g, z_g) = (−y, z, −x).
/// </summary>
public partial class TerrainBuilder : Node3D
{
    public string Attribution { get; private set; } = "";
    public int Nx { get; private set; }
    public int Ny { get; private set; }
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
            Nx = nx; Ny = ny;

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
            var idx = new int[(nx - 1) * (ny - 1) * 6];
            int t = 0;
            for (int iy = 0; iy + 1 < ny; iy++)
                for (int ix = 0; ix + 1 < nx; ix++)
                {
                    int a = iy * nx + ix, b = a + 1, c = a + nx, d = c + 1;
                    idx[t++] = a; idx[t++] = d; idx[t++] = b;
                    idx[t++] = a; idx[t++] = c; idx[t++] = d;
                }
            var arrays = new Godot.Collections.Array();
            arrays.Resize((int)Mesh.ArrayType.Max);
            arrays[(int)Mesh.ArrayType.Vertex] = verts;
            arrays[(int)Mesh.ArrayType.Normal] = normals;
            arrays[(int)Mesh.ArrayType.Color] = colours;
            arrays[(int)Mesh.ArrayType.Index] = idx;
            var mesh = new ArrayMesh();
            mesh.AddSurfaceFromArrays(Mesh.PrimitiveType.Triangles, arrays);
            var mat = new StandardMaterial3D
            {
                VertexColorUseAsAlbedo = true,
                VertexColorIsSrgb = true,
                CullMode = BaseMaterial3D.CullModeEnum.Disabled,
                Roughness = 1.0f,
            };
            AddChild(new MeshInstance3D { Name = "GroundMesh", Mesh = mesh, MaterialOverride = mat });
            return true;
        }
        catch (Exception e)
        {
            LoadError = e.Message;
            GD.PushError("TerrainBuilder: " + e.Message);
            return false;
        }
    }
}
