using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Threading.Tasks;
using Godot;

namespace Mx5Racing;

/// <summary>
/// Bends the drawn bodywork to the depths the physics worked out (ADR-240). The car's meshes are read once while loading.
/// After a crash the changed points are worked out beside the game and only then handed to the graphics card, as a copy of the
/// mesh that belongs to this car alone; a whole car keeps sharing its meshes and costs nothing. Looks only.
/// </summary>
public partial class CarDents : RefCounted
{
    private const float FrontL = 1.15f, RearL = 1.0f, SideL = 0.45f;     // how far into the car a dent is spread [m], by eye
    private const int FormatNormal = 2, FormatTangent = 4, Compressed = 1 << 29;

    private sealed class Source { public Godot.Collections.Array Surfaces = []; public byte[][] Verts = []; public int[] Count = [], Stride = []; }
    private sealed class Part { public MeshInstance3D Node = null!; public Mesh Whole = null!; public Source From = null!; public Transform3D ToCar; public ArrayMesh? Own; public byte[]?[] Made = []; public bool Changed; }

    /// <summary>What was read from the graphics card, by mesh: equal cars share their meshes.</summary>
    private static readonly Dictionary<ulong, Source?> Read = [];
    public static void Forget() => Read.Clear();

    private readonly List<Part> _parts = [];
    private float _nose, _tail, _hw, _height;
    private float[] _want = new float[13], _have = new float[13];
    private Task? _work;

    /// <summary>Meshes drawn bent now, and points moved by the last change (self-test).</summary>
    public int Bent { get; private set; }
    public int Moved { get; private set; }
    /// <summary>Time the last change took beside the game, and on the game's own thread. [ms]</summary>
    public double WorkMs { get; private set; }
    public double HandOverMs { get; private set; }

    /// <summary>While loading. nodes: MeshInstance3D of the body; the rest from Mx5Car.body_shape().</summary>
    public void Setup(Node3D car, Godot.Collections.Array<MeshInstance3D> nodes, double front, double rear, double halfWidth, double height)
    {
        Whole();
        _parts.Clear();
        (_nose, _tail, _hw, _height) = ((float)-front, (float)rear, (float)halfWidth, (float)height);
        var home = car.GlobalTransform.AffineInverse();
        foreach (var n in nodes)
            if (n.Mesh is ArrayMesh m && SourceOf(m) is { } from)
                _parts.Add(new Part { Node = n, Whole = m, From = from, ToCar = home * n.GlobalTransform });
    }

    private static Source? SourceOf(ArrayMesh m)
    {
        ulong id = m.GetInstanceId();
        if (Read.TryGetValue(id, out var s)) return s;
        var all = m.Get("_surfaces").AsGodotArray();
        s = new Source { Surfaces = all, Verts = new byte[all.Count][], Count = new int[all.Count], Stride = new int[all.Count] };
        for (int i = 0; i < all.Count; i++)
        {
            var d = all[i].AsGodotDictionary();
            long format = d["format"].AsInt64();
            s.Verts[i] = d["vertex_data"].AsByteArray();
            s.Count[i] = d["vertex_count"].AsInt32();
            s.Stride[i] = (format & FormatNormal) == 0 ? 0 : (format & FormatTangent) == 0 ? 4 : 8;
            if ((format & Compressed) != 0 || s.Verts[i].Length != s.Count[i] * (12 + s.Stride[i])) { s = null; break; }     // not how our cars are made
        }
        return Read[id] = s;
    }

    /// <summary>dents: SimVehicleAdapter.Dents().</summary>
    public void Show(float[] dents) => _want = dents;

    /// <summary>Every frame: starts the work and hands over what is finished.</summary>
    public void Frame()
    {
        if (_work is { } w)
        {
            if (!w.IsCompleted) return;
            _work = null;
            if (w.IsFaulted) GD.PushError("dents: " + w.Exception!.InnerException!.Message);
            else HandOver();
        }
        if (_want.AsSpan().SequenceEqual(_have)) return;
        _have = (float[])_want.Clone();
        if (Array.TrueForAll(_have, c => c <= 0)) { Whole(); return; }
        _work = Task.Run(Work);
    }

    /// <summary>Self-test and pictures: until the car is drawn as it is.</summary>
    public void Settle()
    {
        do { Frame(); _work?.Wait(); } while (_work != null || !_want.AsSpan().SequenceEqual(_have));
    }

    private void Whole()
    {
        _work?.Wait();
        _work = null;
        foreach (var p in _parts)
        {
            if (p.Own == null) continue;
            if (IsInstanceValid(p.Node)) SwapMesh(p.Node, p.Whole);
            p.Own = null;
        }
        Bent = 0;
        _have = new float[13];
    }

    /// <summary>A new mesh clears nothing: the materials of the node are put back in any case.</summary>
    private static void SwapMesh(MeshInstance3D node, Mesh to)
    {
        int n = node.GetSurfaceOverrideMaterialCount();
        var mats = new Material?[n];
        for (int i = 0; i < n; i++) mats[i] = node.GetSurfaceOverrideMaterial(i);
        node.Mesh = to;
        for (int i = 0; i < n; i++) if (mats[i] != null) node.SetSurfaceOverrideMaterial(i, mats[i]);
    }

    private void Work()
    {
        var sw = System.Diagnostics.Stopwatch.StartNew();
        int moved = 0;
        foreach (var p in _parts)
        {
            p.Changed = false;
            if (p.Made.Length == 0) p.Made = new byte[p.From.Verts.Length][];
            var back = p.ToCar.AffineInverse();
            for (int i = 0; i < p.From.Verts.Length; i++)
            {
                int n = Bend(p, i, back);
                moved += n;
                p.Changed |= n > 0;
            }
        }
        Moved = moved;
        WorkMs = sw.Elapsed.TotalMilliseconds;
    }

    private int Bend(Part p, int i, in Transform3D back)
    {
        int count = p.From.Count[i], stride = p.From.Stride[i], moved = 0;
        var made = p.Made[i] ??= new byte[p.From.Verts[i].Length];
        p.From.Verts[i].CopyTo(made, 0);
        var at = MemoryMarshal.Cast<byte, Vector3>(made.AsSpan(0, 12 * count));
        var toCar = p.ToCar.Basis;
        for (int k = 0; k < count; k++)
        {
            var v = p.ToCar * at[k];
            if (!Reached(v)) continue;
            var d = Shift(v);
            if (d.LengthSquared() < 1e-8f) continue;
            moved++;
            at[k] = back * (v + d);
            if (stride == 0) continue;
            // The normal turns with the sheet: cofactors of the gradient, taken over 4 mm.
            const float e = 0.004f;
            Vector3 gx = Vector3.Right + (Shift(v + new Vector3(e, 0, 0)) - d) / e, gy = Vector3.Up + (Shift(v + new Vector3(0, e, 0)) - d) / e, gz = Vector3.Back + (Shift(v + new Vector3(0, 0, e)) - d) / e;
            var o = made.AsSpan(12 * count + stride * k, 4);
            var nrm = toCar * Unpack(o);
            var turned = gy.Cross(gz) * nrm.X + gz.Cross(gx) * nrm.Y + gx.Cross(gy) * nrm.Z;
            if (turned.LengthSquared() > 1e-10f) Pack((back.Basis * turned).Normalized(), o);
        }
        return moved;
    }

    private void HandOver()
    {
        var sw = System.Diagnostics.Stopwatch.StartNew();
        Bent = 0;
        foreach (var p in _parts)
        {
            if (!IsInstanceValid(p.Node)) continue;
            if (!p.Changed)
            {
                if (p.Own != null) { SwapMesh(p.Node, p.Whole); p.Own = null; }
                continue;
            }
            Bent++;
            if (p.Own != null)
            {
                for (int i = 0; i < p.Made.Length; i++) p.Own.SurfaceUpdateVertexRegion(i, 0, p.Made[i]);
                continue;
            }
            var all = new Godot.Collections.Array();
            for (int i = 0; i < p.Made.Length; i++)
            {
                var d = p.From.Surfaces[i].AsGodotDictionary().Duplicate();
                d["vertex_data"] = p.Made[i]!;
                all.Add(d);
            }
            p.Own = new ArrayMesh();
            p.Own.Set("_surfaces", all);
            SwapMesh(p.Node, p.Own);
        }
        HandOverMs = sw.Elapsed.TotalMilliseconds;
    }

    // ------------------------------------------------------------------- the shape, in the car's frame: x right, y up, z back --

    private bool Reached(Vector3 v) => v.Z < _nose + FrontL || v.Z > _tail - RearL || Math.Abs(v.X) > _hw - SideL || _have[12] > 0 && v.Y > 0.65f;

    /// <summary>Depth at u = -1..1 along a face whose three pieces start at k.</summary>
    private float Depth(int k, float u)
    {
        float t = Math.Clamp(1.5f * u + 1, 0, 2);
        int i = Math.Min((int)t, 1);
        t -= i;
        return Mathf.Lerp(_have[k + i], _have[k + i + 1], t * t * (3 - 2 * t));
    }

    private static float Smooth(float a, float b, float x) { float t = Math.Clamp((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t); }

    /// <summary>Triangle wave, -1..1.</summary>
    private static float Fold(float x) { float t = x / Mathf.Tau; return 4 * Math.Abs(t - MathF.Floor(t + 0.5f)) - 1; }

    public Vector3 Shift(Vector3 v)
    {
        float dx = 0, dy = 0, dz = 0, hurt = 0, f = 1 - (v.Z - _nose) / FrontL, r = 1 - (_tail - v.Z) / RearL, s = 1 - (_hw - Math.Abs(v.X)) / SideL;
        if (f > 0)
        {
            float c = Depth(0, v.X / _hw) * Math.Min(f, 1);
            dz += c; hurt += c;
            dy += 0.55f * c * (1 - Math.Min(f, 1)) * Smooth(0.45f, 0.75f, v.Y);          // the bonnet folds upwards
        }
        if (r > 0)
        {
            float c = Depth(6, v.X / _hw) * Math.Min(r, 1);
            dz -= c; hurt += c;
            dy += 0.45f * c * (1 - Math.Min(r, 1)) * Smooth(0.45f, 0.75f, v.Y);
        }
        if (s > 0)
        {
            float mid = (_nose + _tail) / 2, c = Depth(v.X < 0 ? 3 : 9, (v.Z - mid) / (_tail - mid)) * Math.Min(s, 1) * (1 - 0.7f * Smooth(0.80f, 1.15f, v.Y));
            dx -= Math.Sign(v.X) * c; hurt += c;
        }
        if (_have[12] > 0)
        {
            float c = _have[12] * Smooth(0.65f, _height, v.Y);
            dy -= c * (0.75f + 0.25f * Mathf.Sin(5 * v.X + 3 * v.Z)); hurt += 0.5f * c;
        }
        if (hurt > 0)
        {
            // Sheet metal folds along creases rather than waves: triangles, not sines.
            hurt = Math.Min(hurt, 0.3f);
            dx += 0.14f * hurt * Fold(13.1f * v.Y + 7.3f * v.Z + 1.3f);
            dy += 0.30f * hurt * Fold(12.7f * v.Z + 4.1f * v.X) * (0.6f + 0.4f * Fold(6.3f * v.X + 1));
            dz += 0.26f * hurt * Fold(8.7f * v.X + 5.9f * v.Y + 2);
        }
        return new Vector3(dx, dy, dz);
    }

    // Godot's packed normals: octahedral, two times 16 bits.
    private static Vector3 Unpack(ReadOnlySpan<byte> b)
    {
        float x = BitConverter.ToUInt16(b) / 65535f * 2 - 1, y = BitConverter.ToUInt16(b[2..]) / 65535f * 2 - 1, z = 1 - Math.Abs(x) - Math.Abs(y), t = Math.Clamp(-z, 0, 1);
        return new Vector3(x + (x >= 0 ? -t : t), y + (y >= 0 ? -t : t), z).Normalized();
    }

    private static void Pack(Vector3 n, Span<byte> to)
    {
        n /= Math.Abs(n.X) + Math.Abs(n.Y) + Math.Abs(n.Z);
        float x = n.X, y = n.Y;
        if (n.Z < 0) { x = (1 - Math.Abs(n.Y)) * (n.X >= 0 ? 1 : -1); y = (1 - Math.Abs(n.X)) * (n.Y >= 0 ? 1 : -1); }
        BitConverter.TryWriteBytes(to, (ushort)Math.Clamp((x * 0.5f + 0.5f) * 65535f, 0, 65535));
        BitConverter.TryWriteBytes(to[2..], (ushort)Math.Clamp((y * 0.5f + 0.5f) * 65535f, 0, 65535));
    }
}
