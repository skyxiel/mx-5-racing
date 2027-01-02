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

    private const int MaxPuffs = 900;
    /// <summary>
    /// Smoke costs by the pixels it covers: twenty puffs close to the eye fill the screen ten times over, which took a GTX 1060
    /// from 95 to 59 fps (ADR-360). So all puffs together may cover the screen this many times; the rest gives way.
    /// </summary>
    private const float MostScreens = 2f;
    /// <summary>Smaller than this share of the screen a puff is not worth leaving out.</summary>
    private const float Small = 0.01f;
    private struct P { public Vector3 At, V; public Color C; public float Age, Life, Size, Grow, Rise, Rank, Seen; }

    /// <summary>Wetness of the map, 0 dry to 1 wet.</summary>
    public float Wet;
    public SimVehicleAdapter? Sim;
    /// <summary>The other cars of a race; only those near the player throw anything up. Skip = the player's place.</summary>
    public RaceGrid? Others;
    public int Skip = -1;
    public TyreMarks Marks { get; } = new() { Name = "TyreMarks" };
    /// <summary>Puffs made since the map loaded, by kind (self-test).</summary>
    public int[] Made { get; } = new int[3];
    public int Alive { get; private set; }
    /// <summary>Puffs drawn in the last frame, and how many times they covered the screen.</summary>
    public int Drawn { get; private set; }
    public float Screens { get; private set; }
    private float _keep = 1;                            // share of the large puffs that is drawn

    private readonly P[] _p = new P[MaxPuffs];
    private float[] _due = new float[12];               // per car, wheel and kind: puffs owed
    private int _car;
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
        _car = 0;
        Emit(Sim, dt, true);
        if (Others != null)
        {
            if (_due.Length < 12 * (Others.Count + 1)) Array.Resize(ref _due, 12 * (Others.Count + 1));
            for (int k = 0; k < Others.Count; k++)
            {
                _car = k + 1;
                if (k != Skip && Others.Near(k, SimVehicleAdapter.IsoToGodot(Sim.Vehicle.State.PositionE), 90)) Emit(Others.Sim(k), dt, false);
            }
        }
        Move(dt);
        Draw();
    }

    /// <summary>What one wheel throws up and leaves behind at one moment: puffs per second by kind, and the mark under it.</summary>
    public struct Throw
    {
        public bool Known, Contact;
        public Vector3 At, Up;
        public float Dust, Spray, Smoke, DustPower, SprayPower, SmokePower;
        public Color DustColour, SprayColour, MarkColour;
        public float MarkWidth, Mark;
    }

    /// <summary>Reads the four wheels of a car from its physics.</summary>
    public static void Read(SimVehicleAdapter sim, float wet, Span<Throw> to)
    {
        var v = sim.Vehicle; var s = v.State; var d = v.Diag;
        var at = sim.WheelContacts();
        var up = sim.GroundNormals();
        float speed = SimVehicleAdapter.IsoToGodot(s.VelocityE).Length();
        for (int i = 0; i < 4; i++)
        {
            ref var w = ref to[i];
            w = new Throw { Known = true, Contact = d.Contact[i], At = at[i], Up = up[i] };
            if (!w.Contact) continue;
            var ty = v.TyreAt(i).Spec;
            double loose = v.Surfaces == null ? 0 : v.Surfaces.Table[d.SurfaceMain[i]].Tyre.Looseness;
            string ground = v.Surfaces == null ? "asphalt" : v.Surfaces.Table[d.SurfaceMain[i]].Name;
            double vx = v.ContactVx[i], roll = s.WheelSpin[i] * ty.RollingRadiusM;
            double sx = roll - vx, sy = v.ContactVy[i];
            double slide = Math.Sqrt(sx * sx + sy * sy);                         // [m/s] rubber over ground
            if (!double.IsFinite(slide)) { w.Known = false; continue; }
            double ref_ = Math.Max(Math.Max(Math.Abs(vx), Math.Abs(roll)), 1.0);
            double use = Math.Sqrt(Math.Pow(sx / ref_ / ty.SlipRatioAtPeak, 2) + Math.Pow(sy / ref_ / Math.Tan(ty.SlipAngleAtPeakRad), 2));
            float load = (float)Math.Clamp(d.NormalLoad[i] / v.Spec.Corners[i].StaticLoadN, 0, 1.3);
            float dry = 1 - Mathf.Clamp(wet, 0, 1);
            var col = GroundColour(ground);
            float thrown = (float)Math.Clamp(speed / 22.0 + slide / 7.0, 0, 1.8) * load;
            if (loose > 0.5)
            {
                float much = ground == "grass" ? 0.25f : 1f;
                w.Dust = thrown > 0.12f ? 38f * thrown * much * dry : 0; w.DustColour = col; w.DustPower = thrown;
                w.Spray = speed > 4 ? 16f * thrown * much * wet : 0; w.SprayColour = col.Darkened(0.45f); w.SprayPower = thrown;
                w.MarkWidth = 0.20f; w.MarkColour = col.Darkened(0.55f); w.Mark = (float)Math.Clamp((slide - 1.2) / 6, 0, 0.55) * Math.Min(load, 1) * much;
            }
            else
            {
                float splash = v.Conditions is { } c ? (float)Math.Min(c.WaterM[i] / 0.004, 1.5) : 0;      // through a puddle
                w.Spray = wet > 0.05f ? (1 + 2.5f * splash) * 30f * wet * Mathf.Clamp((speed - 6) / 22f, 0, 1.4f) : 0;
                w.SprayColour = new Color(0.80f, 0.84f, 0.88f); w.SprayPower = thrown + 0.5f * splash;
                float burn = (float)(Math.Clamp((use - 1.0) / 1.2, 0, 1) * Math.Clamp((slide - 1.0) / 4.0, 0, 1)) * Math.Min(load, 1f);
                w.Smoke = burn > 0.25f ? 34f * burn * dry * dry : 0; w.SmokePower = burn;
                w.MarkWidth = 0.19f; w.MarkColour = new Color(0.035f, 0.035f, 0.04f); w.Mark = 0.62f * burn * dry;
            }
        }
    }

    private readonly Throw[] _throws = new Throw[4];

    private void Emit(SimVehicleAdapter sim, float dt, bool marks)
    {
        Read(sim, Wet, _throws);
        var car = SimVehicleAdapter.IsoToGodot(sim.Vehicle.State.VelocityE);
        for (int i = marks ? 0 : 2; i < 4; i++)                  // a rival's back wheels are enough to see
        {
            ref readonly var w = ref _throws[i];
            if (!w.Known) continue;
            if (marks) Marks.Put(i, w.At, w.Contact ? w.Up : Vector3.Up, w.MarkWidth, w.MarkColour, w.Mark, dt);
            if (w.Contact) Puffs(i, w, car, dt);
        }
    }

    private void Puffs(int i, in Throw w, Vector3 car, float dt)
    {
        Owe(i, Puff.Dust, w.Dust, w.At, car, w.DustColour, w.DustPower, dt);
        Owe(i, Puff.Spray, w.Spray, w.At, car, w.SprayColour, w.SprayPower, dt);
        Owe(i, Puff.Smoke, w.Smoke, w.At, car, SmokeColour, w.SmokePower, dt);
    }

    private static readonly Color SmokeColour = new(0.86f, 0.87f, 0.89f);

    /// <summary>One step of a replay: puffs from recorded wheels instead of the physics. The marks are on the road already.</summary>
    public void StepRecorded(ReadOnlySpan<Throw> wheels, Vector3 car, float dt, bool draw)
    {
        _car = 0;
        for (int i = 0; i < wheels.Length; i++)
            if (wheels[i].Known && wheels[i].Contact) Puffs(i, wheels[i], car, dt);
        Move(dt);
        if (draw) Draw();
    }

    private static Color GroundColour(string ground) => ground switch
    {
        "gravel" => new Color(0.83f, 0.79f, 0.70f),
        "grass" or "grass_wet" => new Color(0.55f, 0.52f, 0.36f),
        "mud" => new Color(0.40f, 0.32f, 0.22f),
        _ => new Color(0.84f, 0.73f, 0.57f),
    };

    private float R(float a, float b) => a + (b - a) * (float)_rng.NextDouble();

    private void Owe(int wheel, Puff kind, float perSecond, Vector3 at, Vector3 car, Color col, float power, float dt)
    {
        int k = 12 * _car + wheel * 3 + (int)kind;
        if (perSecond <= 0) { _due[k] = 0; return; }
        _due[k] += perSecond * dt;
        while (_due[k] >= 1)
        {
            _due[k] -= 1;
            Add(kind, at, car, col, power);
        }
    }

    /// <summary>Puffs that no wheel made: a crash, steam from a broken radiator.</summary>
    public void Burst(int kind, Vector3 at, Vector3 car, Color col, float power, int n)
    {
        for (int i = 0; i < n; i++) Add((Puff)kind, at, car, col, power);
    }

    private void Add(Puff kind, Vector3 at, Vector3 car, Color col, float power)
    {
        int slot = Alive < MaxPuffs ? Alive++ : _rng.Next(MaxPuffs);
        Made[(int)kind]++;
        float a = Mathf.Clamp(power, 0.2f, 1.2f);
        var spread = new Vector3(R(-0.6f, 0.6f), R(0.3f, 1.1f), R(-0.6f, 0.6f));
        _p[slot] = kind switch
        {
            Puff.Dust => new P { At = at + new Vector3(R(-0.1f, 0.1f), 0.15f, R(-0.1f, 0.1f)), V = car * R(0.12f, 0.28f) + spread * (0.7f + a), C = new Color(col, 0.52f * a), Life = R(1.4f, 2.8f), Size = R(0.5f, 0.9f), Grow = R(1.0f, 1.9f), Rise = 0.25f },
            Puff.Spray => new P { At = at + new Vector3(0, 0.12f, 0), V = car * R(0.25f, 0.5f) + spread * new Vector3(1.0f, 1.6f, 1.0f) * a, C = new Color(col, 0.22f * a), Life = R(0.45f, 0.95f), Size = R(0.3f, 0.55f), Grow = R(1.6f, 2.6f), Rise = -2.2f },
            _ => new P { At = at + new Vector3(R(-0.1f, 0.1f), 0.1f, R(-0.1f, 0.1f)), V = car * R(0.05f, 0.18f) + spread * 0.8f, C = new Color(col, 0.30f * a), Life = R(1.2f, 2.6f), Size = R(0.35f, 0.6f), Grow = R(1.0f, 1.8f), Rise = 0.55f },
        };
        _p[slot].Rank = R(0, 1);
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
        var cam = IsInsideTree() ? GetViewport().GetCamera3D() : null;
        float large = 0, small = 0;
        if (cam != null)
        {
            var eye = cam.GlobalTransform.AffineInverse();
            var window = GetViewport().GetVisibleRect().Size;
            float tall = 1 / MathF.Tan(Mathf.DegToRad(cam.Fov) / 2), wide = tall * window.Y / Math.Max(window.X, 1);
            for (int i = 0; i < Alive; i++)
            {
                ref var p = ref _p[i];
                p.Seen = OnScreen(eye * p.At, p.Size, wide, tall);
                if (p.Seen > Small) large += p.Seen; else small += p.Seen;
            }
        }
        else for (int i = 0; i < Alive; i++) _p[i].Seen = Small;
        // At once when there is too much, slowly back, so that nothing flickers.
        float keep = large > 0 ? Math.Min(Math.Max(MostScreens - small, 0.5f) / large, 1) : 1;
        _keep = keep < _keep ? keep : Math.Min(keep, _keep + 0.01f);
        int n = 0;
        Screens = 0;
        for (int i = 0; i < Alive; i++)
        {
            ref var p = ref _p[i];
            if (p.Seen <= 0) continue;
            float t = p.Age / p.Life, a = p.C.A * Mathf.Min(t * 8f, 1f) * (1 - t) * (1 - t * 0.5f);
            if (_keep < 1 && p.Seen > Small)
            {
                if (p.Rank > _keep) continue;
                // Those that stay are thicker, so that the cloud looks the same, and fade before their turn to go comes.
                a = (1 - MathF.Pow(1 - Math.Min(a, 0.95f), Math.Min(1 / _keep, 4))) * Math.Min((_keep - p.Rank) / (0.2f * _keep), 1);
            }
            if (a < 0.003f) continue;
            int k = n++ * 16;
            _buf[k] = _buf[k + 5] = _buf[k + 10] = p.Size;
            _buf[k + 1] = _buf[k + 2] = _buf[k + 4] = _buf[k + 6] = _buf[k + 8] = _buf[k + 9] = 0;
            _buf[k + 3] = p.At.X; _buf[k + 7] = p.At.Y; _buf[k + 11] = p.At.Z;
            _buf[k + 12] = p.C.R; _buf[k + 13] = p.C.G; _buf[k + 14] = p.C.B; _buf[k + 15] = a;
            Screens += p.Seen;
        }
        Drawn = n;
        if (n > 0) _mm.Buffer = _buf;
        _mm.VisibleInstanceCount = n;
    }

    /// <summary>Share of the screen that a puff covers; 0 = out of sight, or so close that the shader has faded it out. The place is as in puff.gdshader.</summary>
    private static float OnScreen(Vector3 at, float size, float wide, float tall)
    {
        float far = -at.Z;
        if (far <= 1.2f) return 0;
        float h = size / 2, x0 = (at.X - h) * wide / far, x1 = (at.X + h) * wide / far, mid = at.Y + 0.4f * size, y0 = (mid - h) * tall / far, y1 = (mid + h) * tall / far;
        return Math.Max(Math.Min(x1, 1) - Math.Max(x0, -1), 0) * Math.Max(Math.Min(y1, 1) - Math.Max(y0, -1), 0) / 4;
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
