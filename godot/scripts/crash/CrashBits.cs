using System;
using Godot;

namespace Mx5Racing;

/// <summary>Bits of bodywork, plastic and glass that fly off in a crash and stay on the road for a while (ADR-240). One draw call. Looks only: cars drive through them.</summary>
public partial class CrashBits : Node3D
{
    private const int Most = 120;
    private const float LieS = 20;            // [s] before a bit is taken away
    private struct Bit { public Vector3 At, V, Axis, Size; public Color C; public float Angle, Spin, Age; public bool Lies; }

    /// <summary>Ground height comes from this car's physics.</summary>
    public SimVehicleAdapter? Sim;
    /// <summary>How far the road is drawn above that ground where the last bits fell. [m]</summary>
    public float Lift;
    public int Alive { get; private set; }
    public int Made { get; private set; }

    private readonly Bit[] _b = new Bit[Most];
    private readonly float[] _buf = new float[Most * 16];
    private readonly Random _rng = new(11);
    private MultiMesh _mm = null!;
    private int _next;
    private bool _dirty;

    public override void _Ready()
    {
        var mat = new StandardMaterial3D { VertexColorUseAsAlbedo = true, Roughness = 0.55f };
        _mm = new MultiMesh { TransformFormat = MultiMesh.TransformFormatEnum.Transform3D, UseColors = true, Mesh = new BoxMesh { Material = mat }, InstanceCount = Most, VisibleInstanceCount = 0 };
        AddChild(new MultiMeshInstance3D { Name = "Bits", Multimesh = _mm, CastShadow = GeometryInstance3D.ShadowCastingSetting.Off,
            CustomAabb = new Aabb(new Vector3(-1e4f, -1e3f, -1e4f), new Vector3(2e4f, 2e3f, 2e4f)) });
    }

    private float R(float a, float b) => a + (b - a) * (float)_rng.NextDouble();

    /// <summary>n bits from a point, thrown away from the car, which goes on at v.</summary>
    public void Burst(Vector3 at, Vector3 away, Vector3 v, Color paint, int n, float closing)
    {
        for (int i = 0; i < n; i++)
        {
            int kind = _rng.Next(10);
            float big = R(0.03f, 0.09f) * (kind == 0 ? 2.4f : 1);
            var c = kind < 5 ? paint : kind < 8 ? new Color(0.03f, 0.03f, 0.035f) : new Color(0.75f, 0.82f, 0.85f);
            _b[_next] = new Bit
            {
                At = at + new Vector3(R(-0.35f, 0.35f), R(-0.1f, 0.3f), R(-0.35f, 0.35f)),
                V = v * R(0.3f, 0.8f) + (away * R(-0.6f, 0.2f) + new Vector3(R(-0.7f, 0.7f), R(0.2f, 0.8f), R(-0.7f, 0.7f))) * Math.Min(closing * 0.5f + 1, 7),
                Axis = new Vector3(R(-1, 1), R(-1, 1), R(-1, 1) + 0.01f).Normalized(), Spin = R(-22, 22), Angle = R(0, 6),
                Size = kind >= 8 ? new Vector3(0.03f, 0.008f, 0.025f) : new Vector3(big * R(1, 2.2f), 0.02f, big), C = c,
            };
            _next = (_next + 1) % Most;
            Alive = Math.Min(Alive + 1, Most);
            Made++;
        }
    }

    public void Step(float dt)
    {
        if (Alive == 0 || Sim == null) return;
        dt = Math.Min(dt, 0.05f);
        bool any = false;
        for (int i = 0; i < Alive; i++)
        {
            ref var b = ref _b[i];
            if (b.Age > LieS) continue;
            any = true;
            b.Age += dt;
            if (b.Age > LieS - 1) { _dirty = true; if (b.Age > LieS) { Write(i, b); continue; } }
            if (!b.Lies)
            {
                _dirty = true;
                b.V.Y -= 9.81f * dt;
                b.At += b.V * dt;
                b.Angle += b.Spin * dt;
                float floor = Sim.GroundHeightAt(b.At) + Lift + 0.01f;
                if (b.At.Y < floor)
                {
                    b.At.Y = floor;
                    b.V = new Vector3(b.V.X * 0.6f, -b.V.Y * 0.35f, b.V.Z * 0.6f);
                    b.Spin *= 0.5f;
                    if (b.V.LengthSquared() < 0.35f) { b.Lies = true; b.Axis = Vector3.Up; }
                }
            }
            if (_dirty) Write(i, b);
        }
        if (_dirty) { _mm.Buffer = _buf; _mm.VisibleInstanceCount = Alive; _dirty = false; }
        if (!any) Clear();
    }

    private void Write(int i, in Bit b)
    {
        float small = Math.Clamp(LieS - b.Age, 0, 1);
        var m = new Basis(b.Axis, b.Angle) * Basis.FromScale(b.Size * small);
        int k = 16 * i;
        _buf[k] = m.X.X; _buf[k + 1] = m.Y.X; _buf[k + 2] = m.Z.X; _buf[k + 3] = b.At.X;
        _buf[k + 4] = m.X.Y; _buf[k + 5] = m.Y.Y; _buf[k + 6] = m.Z.Y; _buf[k + 7] = b.At.Y;
        _buf[k + 8] = m.X.Z; _buf[k + 9] = m.Y.Z; _buf[k + 10] = m.Z.Z; _buf[k + 11] = b.At.Z;
        _buf[k + 12] = b.C.R; _buf[k + 13] = b.C.G; _buf[k + 14] = b.C.B; _buf[k + 15] = 1;
    }

    public void Clear() { Alive = 0; _next = 0; if (_mm != null) _mm.VisibleInstanceCount = 0; }
}
