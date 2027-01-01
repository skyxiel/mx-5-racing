using System;
using System.Linq;
using Godot;
using Mx5.Sim.Road;

namespace Mx5Racing;

/// <summary>The track builder's way to <see cref="TrackPlan"/>: points come in as [x, y, z, width, dirt], metres east and north.</summary>
public partial class TrackMaker : RefCounted
{
    public static int Version() => TrackPlan.Version;

    private static TrackPlan Plan(Godot.Collections.Array points, double runOff) => new(points.Select(v =>
    {
        var p = v.AsGodotArray();
        double N(int k, double other) => p.Count > k && p[k].VariantType is Variant.Type.Float or Variant.Type.Int ? p[k].AsDouble() : other;
        return new TrackPlan.Point(N(0, 0), N(1, 0), N(2, 0), N(3, 10), N(4, 0) > 0.5);
    }), runOff);

    /// <summary>What the points give, for drawing: line (east, south), height and half width per sample, dirt, the sample of each point, and what is wrong with it.</summary>
    public Godot.Collections.Dictionary Shape(Godot.Collections.Array points, double runOff)
    {
        var t = Plan(points, runOff);
        var problems = new Godot.Collections.Array();
        foreach (var p in t.Problems) problems.Add(new Godot.Collections.Dictionary { ["text"] = p.Text, ["at"] = new Vector2((float)p.X, (float)-p.Y) });
        return new()
        {
            ["line"] = Enumerable.Range(0, t.Count).Select(i => new Vector2((float)t.X[i], (float)-t.Y[i])).ToArray(),
            ["z"] = t.Z.Select(v => (float)v).ToArray(), ["half"] = t.Half.Select(v => (float)v).ToArray(), ["dirt"] = t.Dirt.Select(d => (byte)(d ? 1 : 0)).ToArray(),
            ["crossings"] = new Godot.Collections.Array(t.Crossings.Select(c => (Variant)new Godot.Collections.Dictionary
                { ["at"] = new Vector2((float)c.X, (float)-c.Y), ["over"] = c.Over, ["under"] = c.Under, ["ok"] = c.Ok })),
            ["at"] = t.At, ["problems"] = problems, ["length"] = t.Length, ["range"] = t.HeightRange, ["steepest"] = t.SteepestPct, ["corners"] = t.Count > 0 ? t.Corners().Count : 0,
        };
    }

    /// <summary>The road's files. Returns "" or why not.</summary>
    public string WriteRoad(Godot.Collections.Array points, double runOff, string dir, string id, string name, string look) =>
        Try(() => Plan(points, runOff).WriteRoad(DataPaths.At(dir), id, name, look));

    /// <summary>The points with the road lifted over the other one where it crosses itself (lap samples of both).</summary>
    public Godot.Collections.Array MakeBridge(Godot.Collections.Array points, double runOff, int over, int under)
    {
        var all = new Godot.Collections.Array();
        foreach (var p in Plan(points, runOff).MakeBridge(over, under)) all.Add(new Godot.Collections.Array { p.X, p.Y, p.Z, p.Width, p.Dirt ? 1.0 : 0.0 });
        return all;
    }

    private static readonly Color[] Ground = [new(0.25f, 0.37f, 0.16f), new(0.33f, 0.46f, 0.20f), new(0.66f, 0.58f, 0.44f), new(0.17f, 0.27f, 0.12f)];

    /// <summary>What the track builder shows in 3D: the land as mesh arrays, trees, houses, barriers and bridges. x = east, y = up, z = south.
    /// May run on another thread. Empty when the track has problems.</summary>
    public Godot.Collections.Dictionary Preview(Godot.Collections.Array points, double runOff)
    {
        var t = Plan(points, runOff);
        if (t.Problems.Count > 0) return [];
        var m = t.Preview();
        var v = new Vector3[m.Nx * m.Ny]; var n = new Vector3[v.Length]; var c = new Color[v.Length]; var idx = new int[6 * (m.Nx - 1) * (m.Ny - 1)];
        float H(int i, int j) => m.Heights[Math.Clamp(j, 0, m.Ny - 1) * m.Nx + Math.Clamp(i, 0, m.Nx - 1)];
        for (int j = 0, q = 0; j < m.Ny; j++)
            for (int i = 0; i < m.Nx; i++)
            {
                int k = j * m.Nx + i;
                v[k] = new((float)(m.X0 + i * m.Cell), m.Heights[k], (float)-(m.Y0 + j * m.Cell));
                n[k] = new Vector3(H(i - 1, j) - H(i + 1, j), (float)(2 * m.Cell), H(i, j + 1) - H(i, j - 1)).Normalized();
                c[k] = Ground[m.Kinds[k]];
                if (i == m.Nx - 1 || j == m.Ny - 1) continue;
                foreach (int o in new[] { 0, m.Nx, m.Nx + 1, 0, m.Nx + 1, 1 }) idx[q++] = k + o;
            }
        var land = new Godot.Collections.Array();
        land.Resize((int)Mesh.ArrayType.Max);
        (land[(int)Mesh.ArrayType.Vertex], land[(int)Mesh.ArrayType.Normal], land[(int)Mesh.ArrayType.Color], land[(int)Mesh.ArrayType.Index]) = (v, n, c, idx);
        return new()
        {
            ["land"] = land, ["trees"] = m.Trees.Select(q => new Vector4((float)q.X, (float)q.Z, (float)-q.Y, (float)q.Size)).ToArray(),
            ["houses"] = new Godot.Collections.Array(m.Houses.Select(h => (Variant)new Godot.Collections.Array { h.Kind, new Vector3((float)h.X, (float)h.Z, (float)-h.Y), h.Yaw, h.Length, h.Width })),
            ["left"] = m.Left.Select(d => (float)d).ToArray(), ["right"] = m.Right.Select(d => (float)d).ToArray(),
            ["bridges"] = new Godot.Collections.Array(m.Bridges.Select(b => (Variant)new Godot.Collections.Dictionary { ["from"] = b.From, ["to"] = b.To, ["over"] = b.Over, ["under"] = b.Under })),
        };
    }

    /// <summary>The land and what stands on it, beside the road's files. May run on another thread.</summary>
    public string WriteGround(Godot.Collections.Array points, double runOff, string dir, string id) => Try(() => Plan(points, runOff).WriteGround(DataPaths.At(dir), id, (path, bytes, w, h) =>
    {
        using var img = Image.CreateFromData(w, h, false, Image.Format.Rgba8, bytes);
        System.IO.File.WriteAllBytes(path, img.SavePngToBuffer());
    }));

    private static string Try(Action what)
    {
        try { what(); return ""; }
        catch (Exception e) { GD.PushError("TrackMaker: " + e.Message); return e.Message; }
    }
}
