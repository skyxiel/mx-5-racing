using System;
using Godot;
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
    /// <summary>Times the mixer ran dry since the start (a heard gap).</summary>
    public int Gaps => _play?.GetSkips() ?? 0;

    private AudioStreamPlayer _player = null!;
    private AudioStreamGeneratorPlayback? _play;
    private readonly float[] _l = new float[Block], _r = new float[Block];
    private readonly Vector2[] _out = new Vector2[Block];

    public override void _Ready()
    {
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

    public override void _Process(double delta)
    {
        if (Sim != null) Synth.Set(Read(Sim));
        while (_play != null && _play.GetFramesAvailable() >= Block)
        {
            Synth.Render(_l, _r);
            for (int i = 0; i < Block; i++) _out[i] = new Vector2(_l[i], _r[i]);
            _play.PushBuffer(_out);
        }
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

    /// <summary>The sim's last step in terms of what can be heard. Public for the self-test.</summary>
    public CarSoundState Read(SimVehicleAdapter sim)
    {
        var v = sim.Vehicle; var s = v.State; var d = v.Diag;
        var st = new CarSoundState
        {
            Rpm = (float)(s.EngineSpeed * 60 / (2 * Math.PI)), Throttle = (float)Math.Clamp(s.ThrottleEff, 0, 1), SpeedMs = (float)s.VelocityE.Length,
            Cut = s.LimiterCut, Running = !s.Stalled, Gear = s.Gear, Wet = Wet, Rain = Rain, Turbo = Turbo, StraightCut = StraightCut,
            OpenExhaust = OpenExhaust, OpenCar = OpenCar, InCar = InCar, Audible = Active,
        };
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
            st.Squeal = Math.Max(st.Squeal, (float)((1 - loose) * Math.Clamp((use - 0.75) / 0.9, 0, 1) * Math.Min(sliding / 1.5, 1) * Math.Min(load, 1)));
            st.Scrub = Math.Max(st.Scrub, (float)(loose * Math.Min(sliding / 6, 1) * Math.Min(load, 1)));
            st.Impact = Math.Max(st.Impact, (float)Math.Clamp((Math.Abs(d.CompressionRate[i]) - 0.7) / 2.0, 0, 1));
        }
        return st;
    }
}
