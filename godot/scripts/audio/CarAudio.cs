using System;
using Godot;
using Mx5.Sim;
using Mx5.Sim.Road;
using Mx5Racing.Audio;
using Mx5Racing;

/// <summary>
/// Plays the running car: reads the sim once per frame (never writes it) and feeds CarSoundSynth into Godot's mixer.
/// Volumes come from Settings > Sound.
/// </summary>
public partial class CarAudio : Node
{
    private const int Block = 256;
    public CarSoundSynth Synth { get; } = new();
    public SimVehicleAdapter? Sim { get; set; }
    public bool Active { get; set; }           // false: paused or in a menu
    public bool InCar { get; set; }
    public float Rain { get; set; }
    public float Wet { get; set; }
    public bool Turbo { get; set; }
    public bool StraightCut { get; set; }
    public bool OpenExhaust { get; set; }
    public bool OpenCar { get; set; }
    /// <summary>EngineKind of the car, as a number because GDScript sets it.</summary>
    public int Engine { get; set; }
    /// <summary>Drawn kerbs of a circuit, one flag per track sample and side; empty = the ground's own surface map knows them.</summary>
    public byte[] KerbLeft { get; set; } = [];
    public byte[] KerbRight { get; set; } = [];
    /// <summary>[m] from the road's edge to the kerb's near and far side, + = beyond the edge.</summary>
    public Vector2 KerbSpan { get; set; }
    /// <summary>A replay is running: this is heard instead of the car (null = the car itself).</summary>
    public CarSoundState? Recorded { get; private set; }
    /// <summary>Hardest knock since the replay tape last asked.</summary>
    public float KnockSince { get; set; }
    /// <summary>Times the mixer ran dry since the start (a heard gap).</summary>
    public int Gaps => _play?.GetSkips() ?? 0;

    private AudioStreamPlayer _player = null!;
    private AudioStreamGeneratorPlayback? _play;
    private readonly float[] _l = new float[Block], _r = new float[Block];
    private readonly Vector2[] _out = new Vector2[Block];
    private readonly int[] _hint = [-1, -1, -1, -1];
    private Vec3 _lastV;
    private long _lastStep = -1;
    private int _lastTouches, _lastCrash = -1;

    public override void _Ready()
    {
        // A full grid adds up to more than the output can carry; this turns the peaks down instead of cutting them off.
        if (AudioServer.GetBusEffectCount(0) == 0) AudioServer.AddBusEffect(0, new AudioEffectHardLimiter { CeilingDb = -0.5f, Release = 0.15f });
        ProcessMode = ProcessModeEnum.Always;
        _player = new AudioStreamPlayer { Stream = new AudioStreamGenerator { MixRate = CarSoundSynth.Rate, BufferLength = 0.09f } };
        AddChild(_player);
        _player.Play();
        _play = _player.GetStreamPlayback() as AudioStreamGeneratorPlayback;
    }

    public void SetVolumes(float engine, float tyres, float wind)
    {
        Synth.EngineVolume = engine; Synth.TyreVolume = tyres; Synth.WindVolume = wind;
    }

    public void Beep(float hz, float seconds) => Synth.Beep(hz, seconds);

    /// <summary>Without a sim: a cutscene says what is heard, every frame.</summary>
    public void Say(float rpm, float throttle, float speedMs, bool running, int gear) => Synth.Set(new CarSoundState
    {
        Rpm = rpm, Throttle = throttle, SpeedMs = speedMs, Running = running, Gear = gear, OpenExhaust = OpenExhaust, OpenCar = OpenCar, Audible = true, Shelter = 0,
    });

    public override void _Process(double delta)
    {
        if (Recorded is { } r) Synth.Set(r);
        else if (Sim != null)
        {
            var now = Read(Sim);
            Knocks(Sim, ref now);
            KnockSince = Math.Max(KnockSince, now.Hit);
            Synth.Set(now);
        }
        while (_play != null && _play.GetFramesAvailable() >= Block)
        {
            Synth.Render(_l, _r);
            for (int i = 0; i < Block; i++) _out[i] = new Vector2(_l[i], _r[i]);
            _play.PushBuffer(_out);
        }
    }

    /// <summary>Sound of a replay, heard from outside: rate = speed of the replay times the Doppler shift, gain = nearness.</summary>
    public void PlayRecorded(CarSoundState state, bool audible, float rate, float gain)
    {
        state.InCar = false; state.Audible = audible;
        Recorded = state;
        _player.PitchScale = Mathf.Clamp(rate, 0.1f, 2f);
        _player.VolumeDb = Mathf.LinearToDb(Mathf.Clamp(gain, 0.001f, 1f));
    }

    public void StopRecorded()
    {
        Recorded = null;
        _player.PitchScale = 1; _player.VolumeDb = 0;
        KnockSince = 0;
        _lastStep = -1;
    }

    /// <summary>
    /// Hits against walls, trees and other cars, read from what they do to the car: a jump in its speed over the ground that no
    /// tyre could give. Works for every kind of contact without the physics having to report it.
    /// </summary>
    private void Knocks(SimVehicleAdapter sim, ref CarSoundState now)
    {
        var s = sim.Vehicle.State;
        long steps = s.StepCount - _lastStep;
        var dv = s.VelocityE - _lastV;
        int touches = sim.ObstacleContactTicks - _lastTouches;
        bool follows = _lastStep >= 0 && steps >= 0 && steps * sim.Vehicle.Dt < 0.25 && touches >= 0;     // else: put back on the road, or another car
        _lastV = s.VelocityE; _lastStep = s.StepCount; _lastTouches = sim.ObstacleContactTicks;
        if (!follows || steps == 0) return;
        double shove = Math.Sqrt(dv.X * dv.X + dv.Y * dv.Y) - (0.25 + 25.0 * steps * sim.Vehicle.Dt);     // 25 m/s²: beyond any tyre here
        if (shove > 0)
        {
            now.Hit = (float)Math.Clamp(0.18 + shove / 7.0, 0, 1);
            var left = s.OrientationEB.ToMatrix() * Vec3.UnitY;
            now.HitPan = (float)Math.Clamp((dv.X * left.X + dv.Y * left.Y) / Math.Sqrt(dv.X * dv.X + dv.Y * dv.Y), -1, 1);      // pushed left = struck on the right
        }
        // Crumpling takes a crash many ticks, so no single jump is large: the physics says how hard the blow was.
        if (_lastCrash >= 0 && sim.CrashCount != _lastCrash)
        {
            now.Hit = Math.Max(now.Hit, (float)Math.Clamp(0.18 + sim.CrashMs / 7.0, 0, 1));
            now.HitPan = Mathf.Clamp(sim.CrashPoint.X, -1, 1);
        }
        _lastCrash = sim.CrashCount;
        if (touches > 0) now.Scrape = (float)Math.Clamp(now.SpeedMs / 12.0, 0, 1);
    }

    /// <summary>Is wheel i on a kerb? Circuits: the painted kerbs along the road's edge. Vale: the ground's surface map.</summary>
    private bool OnKerb(SimVehicleAdapter sim, int i)
    {
        var v = sim.Vehicle;
        var p = v.State.PositionE + v.State.OrientationEB.ToMatrix() * v.Spec.Corners[i].PositionB;
        if (v.Ground is HeightfieldGround field) return field.RawSurfaceAt(p.X, p.Y) == 2;
        if (KerbLeft.Length == 0 || KerbLeft.Length != KerbRight.Length || v.Ground is not RoadSurface road || road.SampleCount != KerbLeft.Length) return false;
        var g = road.Sample(p.X, p.Y, ref _hint[i]);
        var (wl, wr) = road.HalfWidthsAt(g.StationM);
        bool left = g.LateralM > 0;
        double beyond = left ? g.LateralM - wl : -g.LateralM - wr;
        const double tyre = 0.10;                                                                         // half a tyre's width still touches
        return beyond > KerbSpan.X - tyre && beyond < KerbSpan.Y + tyre && (left ? KerbLeft : KerbRight)[_hint[i]] != 0;
    }

    /// <summary>Self-test: loudness (RMS) of a quarter second made from the car's present state, heard on its own.</summary>
    public float LevelNow()
    {
        if (Sim == null) return 0;
        var s = new CarSoundSynth();
        s.Set(Read(Sim) with { Audible = true });
        var l = new float[CarSoundSynth.Rate / 4]; var r = new float[l.Length];
        s.Render(l, r); s.Render(l, r);
        double sum = 0;
        foreach (float v in l) sum += v * v;
        return (float)Math.Sqrt(sum / l.Length);
    }

    private static readonly System.Collections.Generic.Dictionary<string, AudioStreamWav> Loops = [];

    /// <summary>The engine of another car, pulling and coasting at the same revs and in step: RivalSound fades between the two.</summary>
    public static AudioStreamWav EngineLoop(float rpm, float throttle, bool openExhaust, int engine)
    {
        string key = $"{rpm} {throttle} {openExhaust} {engine}";
        if (Loops.TryGetValue(key, out var made)) return made;
        var x = CarSoundSynth.EngineLoop(rpm, throttle, openExhaust, 48, (EngineKind)engine);
        var data = new byte[x.Length * 2];
        for (int i = 0; i < x.Length; i++) BitConverter.TryWriteBytes(data.AsSpan(i * 2), (short)(x[i] * 32000));
        return Loops[key] = new AudioStreamWav
        {
            Format = AudioStreamWav.FormatEnum.Format16Bits, MixRate = CarSoundSynth.Rate, Data = data,
            LoopMode = AudioStreamWav.LoopModeEnum.Forward, LoopEnd = x.Length,
        };
    }

    /// <summary>The sim's last step in terms of what can be heard. Public for the self-test.</summary>
    public CarSoundState Read(SimVehicleAdapter sim)
    {
        var v = sim.Vehicle; var s = v.State; var d = v.Diag;
        var st = new CarSoundState
        {
            Rpm = (float)(s.EngineSpeed * 60 / (2 * Math.PI)), Throttle = (float)Math.Clamp(s.ThrottleEff, 0, 1), SpeedMs = (float)s.VelocityE.Length,
            Cut = s.LimiterCut, Running = !s.Stalled, Gear = s.Gear, Wet = Wet, Rain = Rain, Turbo = Turbo, StraightCut = StraightCut,
            OpenExhaust = OpenExhaust, OpenCar = OpenCar, Engine = (EngineKind)Engine, InCar = InCar, Audible = Active,
            Shelter = (float)Math.Clamp((1 - v.AirShare) / 0.3, 0, 1),
        };
        float slideL = 0, slideR = 0, kerbL = 0, kerbR = 0;
        for (int i = 0; i < 4; i++)
        {
            if (!d.Contact[i]) continue;
            var ty = v.TyreAt(i).Spec;
            double loose = v.Surfaces == null ? 0 : v.Surfaces.Table[d.SurfaceMain[i]].Tyre.Looseness;
            double k = double.IsFinite(d.SlipRatio[i]) ? d.SlipRatio[i] : 0, ta = double.IsFinite(d.SlipAngle[i]) ? Math.Tan(Math.Clamp(d.SlipAngle[i], -1.2, 1.2)) : 0;   // both are NaN at a standstill
            double sliding = Math.Min(Math.Sqrt(k * k + ta * ta) * st.SpeedMs, 12);                                   // [m/s] roughly
            double use = Math.Sqrt(Math.Pow(k / ty.SlipRatioAtPeak, 2) + Math.Pow(ta / Math.Tan(ty.SlipAngleAtPeakRad), 2));
            double load = Math.Clamp(d.NormalLoad[i] / v.Spec.Corners[i].StaticLoadN, 0, 1.6);
            st.Loose += (float)(loose * 0.25);
            float howl = (float)((1 - loose) * Math.Clamp((use - 0.75) / 0.9, 0, 1) * Math.Min(sliding / 1.5, 1) * Math.Min(load, 1));
            float work = (float)((1 - loose) * Math.Clamp((use - 0.40) / 0.6, 0, 1) * Math.Min(load, 1));
            float dig = (float)(loose * Math.Min(sliding / 6, 1) * Math.Min(load, 1));
            if (i < 2) st.Squeal = Math.Max(st.Squeal, howl); else st.SquealRear = Math.Max(st.SquealRear, howl);
            st.Work = Math.Max(st.Work, work);
            st.Scrub = Math.Max(st.Scrub, dig);
            float kerb = st.SpeedMs > 0.5f && OnKerb(sim, i) ? (float)Math.Clamp(0.45 + 0.4 * load, 0, 1) : 0;
            if (i % 2 == 0) { slideL += howl + 0.3f * work + dig; kerbL = Math.Max(kerbL, kerb); }
            else { slideR += howl + 0.3f * work + dig; kerbR = Math.Max(kerbR, kerb); }
            st.Impact = Math.Max(st.Impact, (float)Math.Clamp((Math.Abs(d.CompressionRate[i]) - 0.7) / 2.0, 0, 1));
        }
        st.TyrePan = 0.8f * (slideR - slideL) / (slideL + slideR + 0.05f);
        st.Kerb = Math.Max(kerbL, kerbR);
        st.KerbPan = st.Kerb > 0 ? (kerbR - kerbL) / st.Kerb : 0;
        return st;
    }
}
