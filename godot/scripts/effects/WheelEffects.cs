using System;
using Godot;

namespace Mx5Racing;

/// <summary>
/// What the wheels throw up and leave behind, read from the physics each frame: dust from dry loose ground, spray and mud
/// from wet ground, smoke and black marks from tyres sliding on dry tarmac. Looks only. How much there is per metre and
/// per slip is chosen by eye; no measurement stands behind it.
/// </summary>
public partial class WheelEffects : Node3D
{
    public enum Puff { Dust, Spray, Smoke }

    private const int MaxPuffs = 420;
    private struct P { public Vector3 At, V; public Color C; public float Age, Life, Size, Grow, Rise; }

    /// <summary>Wetness of the map, 0 dry to 1 wet.</summary>
    public float Wet;
    public SimVehicleAdapter? Sim;
    public TyreMarks Marks { get; } = new() { Name = "TyreMarks" };
    /// <summary>Puffs made since the map loaded, by kind (self-test).</summary>
    public int[] Made { get; } = new int[3];
    public int Alive { get; private set; }

    private readonly P[] _p = new P[MaxPuffs];
    private readonly float[] _due = new float[12];      // per wheel and kind: puffs owed
    private readonly float[] _buf = new float[MaxPuffs * 16];
    private readonly Random _rng = new(5);
    private MultiMesh _mm = null!;

    public override void _Ready()
    {
        AddChild(Marks);
        var quad = new QuadMesh { Size = Vector2.One, Material = new ShaderMaterial { Shader = GD.Load<Shader>("res://godot/assets/track/puff.gdshader"), RenderPriority = 1 } };
        _mm = new MultiMesh { TransformFormat = MultiMesh.TransformFormatEnum.Transform3D, UseColors = true, Mesh = quad, InstanceCount = MaxPuffs, VisibleInstanceCount = 0 };
        AddChild(new MultiMeshInstance3D { Name = "Puffs", Multimesh = _mm, CastShadow = GeometryInstance3D.ShadowCastingSetting.Off,
            CustomAabb = new Aabb(new Vector3(-1e4f, -1e3f, -1e4f), new Vector3(2e4f, 2e3f, 2e4f)) });
    }

    /// <summary>Once per drawn frame, not while paused.</summary>
    public void Step(float dt)
    {
        if (Sim == null || dt <= 0) return;
        dt = Math.Min(dt, 0.1f);
        Emit(Sim, dt);
        Move(dt);
        Draw();
    }

    private void Emit(SimVehicleAdapter sim, float dt)
    {
        var v = sim.Vehicle; var s = v.State; var d = v.Diag;
        var at = sim.WheelContacts();
        var up = sim.GroundNormals();
        var car = SimVehicleAdapter.IsoToGodot(s.VelocityE);
        float speed = car.Length();
        for (int i = 0; i < 4; i++)
        {
            if (!d.Contact[i]) { Marks.Put(i, at[i], Vector3.Up, 0, Colors.Black, 0, dt); continue; }
            var ty = v.TyreAt(i).Spec;
            double loose = v.Surfaces == null ? 0 : v.Surfaces.Table[d.SurfaceMain[i]].Tyre.Looseness;
            string ground = v.Surfaces == null ? "asphalt" : v.Surfaces.Table[d.SurfaceMain[i]].Name;
            double vx = v.ContactVx[i], roll = s.WheelSpin[i] * ty.RollingRadiusM;
            double sx = roll - vx, sy = v.ContactVy[i];
            double slide = Math.Sqrt(sx * sx + sy * sy);                         // [m/s] rubber over ground
            if (!double.IsFinite(slide)) continue;
            double ref_ = Math.Max(Math.Max(Math.Abs(vx), Math.Abs(roll)), 1.0);
            double use = Math.Sqrt(Math.Pow(sx / ref_ / ty.SlipRatioAtPeak, 2) + Math.Pow(sy / ref_ / Math.Tan(ty.SlipAngleAtPeakRad), 2));
            float load = (float)Math.Clamp(d.NormalLoad[i] / v.Spec.Corners[i].StaticLoadN, 0, 1.3);
            float dry = 1 - Mathf.Clamp(Wet, 0, 1);
            var col = GroundColour(ground);
            float thrown = (float)Math.Clamp(speed / 22.0 + slide / 7.0, 0, 1.8) * load;
            if (loose > 0.5)
            {
                float much = ground == "grass" ? 0.25f : 1f;
                Owe(i, Puff.Dust, thrown > 0.12f ? 26f * thrown * much * dry : 0, at[i], car, col, thrown, dt);
                Owe(i, Puff.Spray, speed > 4 ? 16f * thrown * much * Wet : 0, at[i], car, col.Darkened(0.35f), thrown, dt);
                Marks.Put(i, at[i], up[i], 0.20f, col.Darkened(0.45f), (float)Math.Clamp((slide - 1.2) / 6, 0, 0.55) * Math.Min(load, 1) * much, dt);
            }
            else
            {
                Owe(i, Puff.Spray, Wet > 0.05f ? 30f * Wet * Mathf.Clamp((speed - 6) / 22f, 0, 1.4f) : 0, at[i], car, new Color(0.80f, 0.84f, 0.88f), thrown, dt);
                float burn = (float)(Math.Clamp((use - 1.0) / 1.2, 0, 1) * Math.Clamp((slide - 1.0) / 4.0, 0, 1)) * Math.Min(load, 1f);
                Owe(i, Puff.Smoke, burn > 0.25f ? 34f * burn * dry * dry : 0, at[i], car, new Color(0.86f, 0.87f, 0.89f), burn, dt);
                Marks.Put(i, at[i], up[i], 0.19f, new Color(0.035f, 0.035f, 0.04f), 0.62f * burn * dry, dt);
            }
        }
    }

    private static Color GroundColour(string ground) => ground switch
    {
        "gravel" => new Color(0.72f, 0.67f, 0.57f),
        "grass" or "grass_wet" => new Color(0.55f, 0.52f, 0.36f),
        "mud" => new Color(0.40f, 0.32f, 0.22f),
        _ => new Color(0.68f, 0.56f, 0.41f),
    };

    private float R(float a, float b) => a + (b - a) * (float)_rng.NextDouble();

    private void Owe(int wheel, Puff kind, float perSecond, Vector3 at, Vector3 car, Color col, float power, float dt)
    {
        int k = wheel * 3 + (int)kind;
        if (perSecond <= 0) { _due[k] = 0; return; }
        _due[k] += perSecond * dt;
        while (_due[k] >= 1)
        {
            _due[k] -= 1;
            Add(kind, at, car, col, power);
        }
    }

    private void Add(Puff kind, Vector3 at, Vector3 car, Color col, float power)
    {
        int slot = Alive < MaxPuffs ? Alive++ : _rng.Next(MaxPuffs);
        Made[(int)kind]++;
        float a = Mathf.Clamp(power, 0.2f, 1.2f);
        var spread = new Vector3(R(-0.6f, 0.6f), R(0.3f, 1.1f), R(-0.6f, 0.6f));
        _p[slot] = kind switch
        {
            Puff.Dust => new P { At = at + new Vector3(R(-0.1f, 0.1f), 0.15f, R(-0.1f, 0.1f)), V = car * R(0.12f, 0.28f) + spread * (0.7f + a), C = new Color(col, 0.34f * a), Life = R(1.4f, 2.8f), Size = R(0.4f, 0.7f), Grow = R(1.0f, 1.9f), Rise = 0.25f },
            Puff.Spray => new P { At = at + new Vector3(0, 0.12f, 0), V = car * R(0.25f, 0.5f) + spread * new Vector3(1.0f, 1.6f, 1.0f) * a, C = new Color(col, 0.22f * a), Life = R(0.45f, 0.95f), Size = R(0.3f, 0.55f), Grow = R(1.6f, 2.6f), Rise = -2.2f },
            _ => new P { At = at + new Vector3(R(-0.1f, 0.1f), 0.1f, R(-0.1f, 0.1f)), V = car * R(0.05f, 0.18f) + spread * 0.8f, C = new Color(col, 0.30f * a), Life = R(1.2f, 2.6f), Size = R(0.35f, 0.6f), Grow = R(1.0f, 1.8f), Rise = 0.55f },
        };
    }

    private void Move(float dt)
    {
        float drag = Mathf.Exp(-1.8f * dt);
        for (int i = 0; i < Alive;)
        {
            ref var p = ref _p[i];
            p.Age += dt;
            if (p.Age >= p.Life) { p = _p[--Alive]; continue; }
            p.V *= drag;
            p.V.Y += p.Rise * dt;
            p.At += (p.V + new Vector3(0.5f, 0, 0.3f)) * dt;                      // a light breeze
            p.Size += p.Grow * dt;
            i++;
        }
    }

    private void Draw()
    {
        for (int i = 0; i < Alive; i++)
        {
            ref var p = ref _p[i];
            float t = p.Age / p.Life, a = p.C.A * Mathf.Min(t * 8f, 1f) * (1 - t) * (1 - t * 0.5f);
            int k = i * 16;
            _buf[k] = _buf[k + 5] = _buf[k + 10] = p.Size;
            _buf[k + 1] = _buf[k + 2] = _buf[k + 4] = _buf[k + 6] = _buf[k + 8] = _buf[k + 9] = 0;
            _buf[k + 3] = p.At.X; _buf[k + 7] = p.At.Y; _buf[k + 11] = p.At.Z;
            _buf[k + 12] = p.C.R; _buf[k + 13] = p.C.G; _buf[k + 14] = p.C.B; _buf[k + 15] = a;
        }
        if (Alive > 0) _mm.Buffer = _buf;
        _mm.VisibleInstanceCount = Alive;
    }

    /// <summary>The car was put somewhere else: no marks across the map, no old dust in view.</summary>
    public void Clear()
    {
        Alive = 0;
        Array.Clear(_due);
        Marks.Lift4();
        if (_mm != null) _mm.VisibleInstanceCount = 0;
    }
}
