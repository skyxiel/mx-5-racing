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
            ["at"] = t.At, ["problems"] = problems, ["length"] = t.Length, ["range"] = t.HeightRange, ["steepest"] = t.SteepestPct, ["corners"] = t.Count > 0 ? t.Corners().Count : 0,
        };
    }

    /// <summary>The road's files. Returns "" or why not.</summary>
    public string WriteRoad(Godot.Collections.Array points, double runOff, string dir, string id, string name) =>
        Try(() => Plan(points, runOff).WriteRoad(DataPaths.At(dir), id, name));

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
