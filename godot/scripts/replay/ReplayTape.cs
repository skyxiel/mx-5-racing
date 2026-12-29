using System;
using Godot;
using Mx5Racing.Audio;

namespace Mx5Racing;

/// <summary>
/// The last five minutes of driving, kept in memory for the replay (ADR-098): 60 times a second the pose of every car, what the
/// player's wheels threw up and how the car sounded. It reads the physics and never writes to it. Old driving makes room for new.
/// </summary>
public partial class ReplayTape : RefCounted
{
    public const int RateHz = 60, KeepS = 300;
    private const int TicksPerFrame = SimTicks / RateHz, SimTicks = 240;
    private const int Block = 600, Blocks = KeepS * RateHz / Block + 1;

    private struct Frame
    {
        public CarPose Car;
        public WheelEffects.Throw W0, W1, W2, W3;
        public CarSoundState Sound;
        public int Marks;
    }

    private readonly Frame[]?[] _frames = new Frame[]?[Blocks];
    private readonly CarPose[]?[] _others = new CarPose[]?[Blocks];
    private long _first, _end;                   // [first, end) are kept, counted since the tape began
    private int _tick;
    private SimVehicleAdapter _sim = null!;
    private RaceGrid? _grid;
    private CarAudio? _sound;
    private WheelEffects? _fx;
    private int _cars;

    /// <summary>[s] of the oldest and the newest moment kept; time runs on through resets.</summary>
    public double StartS => (double)_first / RateHz;
    public double EndS => (double)Math.Max(_end - 1, _first) / RateHz;
    public double LengthS => EndS - StartS;
    public int Cars => _cars;

    public void Setup(SimVehicleAdapter sim, RaceGrid? grid, CarAudio? sound, WheelEffects? effects)
    {
        _sim = sim; _grid = grid; _sound = sound; _fx = effects;
        _cars = grid?.Count ?? 0;
    }

    /// <summary>Forget everything: another car or another setup.</summary>
    public void Clear() { _first = _end; _tick = 0; }

    /// <summary>Forget the newest moments (self-test).</summary>
    public void Drop(int frames) => _end = Math.Max(_first, _end - frames);

    /// <summary>After every physics tick of 1/240 s; keeps each fourth.</summary>
    public void Record(float brake)
    {
        if (_tick++ % TicksPerFrame != 0) return;
        int b = (int)(_end / Block % Blocks), i = (int)(_end % Block);
        if (i == 0)
        {
            _frames[b] ??= new Frame[Block];
            if (_cars > 0) _others[b] ??= new CarPose[Block * _cars];
            _first = Math.Max(_first, _end - (Blocks - 1) * Block);
        }
        ref var f = ref _frames[b]![i];
        f.Car = _sim.ReadPose();
        f.Car.Brake = brake;
        Span<WheelEffects.Throw> w = new WheelEffects.Throw[4];
        WheelEffects.Read(_sim, _fx?.Wet ?? 0, w);
        f.W0 = w[0]; f.W1 = w[1]; f.W2 = w[2]; f.W3 = w[3];
        f.Marks = _fx?.Marks.Laid ?? 0;
        f.Sound = default;
        if (_sound != null)
        {
            f.Sound = _sound.Read(_sim);
            f.Sound.Hit = _sound.KnockSince;
            _sound.KnockSince = 0;
        }
        for (int k = 0; k < _cars; k++)
        {
            if (k == _grid!.Player) continue;
            ref var o = ref _others[b]![i * _cars + k];
            o = _grid.Sim(k).ReadPose();
            o.Brake = _grid.BrakeOf(k);
        }
        _end++;
    }

    private ref Frame At(long n) => ref _frames[(int)(n / Block % Blocks)]![(int)(n % Block)];
    private ref CarPose Other(long n, int k) => ref _others[(int)(n / Block % Blocks)]![(int)(n % Block) * _cars + k];

    /// <summary>The two kept moments round t and how far t lies between them.</summary>
    private (long A, long B, float U) Around(double t)
    {
        double x = Math.Clamp(t * RateHz, _first, Math.Max(_end - 1, _first));
        long a = (long)Math.Floor(x);
        return (a, Math.Min(a + 1, _end - 1), (float)(x - a));
    }

    /// <summary>Fills a VehicleState for the player's car (car = -1) or for a car of the race at time t.</summary>
    public void Fill(GodotObject state, int car, double t)
    {
        using var _ = state;
        if (_end == _first) return;
        var (na, nb, u) = Around(t);
        var a = car < 0 ? At(na).Car : Other(na, car);
        var b = car < 0 ? At(nb).Car : Other(nb, car);
        if (a.P.DistanceTo(b.P) > 1.5f + 3f * a.V.Length() / RateHz) { a = u < 0.5f ? a : b; b = a; }      // put back on the road in between
        state.Set("position", a.P.Lerp(b.P, u));
        state.Set("orientation", a.Q.Slerp(b.Q, u));
        var v = a.V.Lerp(b.V, u);
        state.Set("velocity", v);
        state.Set("speed", v.Length());
        state.Set("engine_rpm", Mathf.Lerp(a.Rpm, b.Rpm, u));
        state.Set("gear", a.Gear);
        state.Set("steering_angle", Mathf.Lerp(a.Steer, b.Steer, u));
        state.Set("wheel_spin_angle", new[] { Mix(a.Spin0, b.Spin0, u), Mix(a.Spin1, b.Spin1, u), Mix(a.Spin2, b.Spin2, u), Mix(a.Spin3, b.Spin3, u) });
        state.Set("suspension_travel", new[] { Mix(a.Travel0, b.Travel0, u), Mix(a.Travel1, b.Travel1, u), Mix(a.Travel2, b.Travel2, u), Mix(a.Travel3, b.Travel3, u) });
        state.Set("sim_time", (float)t);
    }

    private static double Mix(double a, double b, float u) => a + (b - a) * u;

    public float BrakeAt(int car, double t) { if (_end == _first) return 0; var (a, _, _) = Around(t); return car < 0 ? At(a).Car.Brake : Other(a, car).Brake; }
    public float ThrottleAt(int car, double t) { if (_end == _first) return 0; var (a, _, _) = Around(t); return car < 0 ? At(a).Car.Throttle : Other(a, car).Throttle; }

    // ------------------------------------------------------------ playing it back --

    /// <summary>Puts the marks on the road in order. Once, before the first Show.</summary>
    public void Begin() => _fx?.Marks.Sort();

    /// <summary>
    /// Smoke, dust, marks and sound at time t. dt [s] = how much of the drive went by since the last picture; 0 = standing still;
    /// jumped = not simply played on (rewinding, another place): the smoke is made afresh from the seconds before t.
    /// </summary>
    public void Show(double t, float dt, bool jumped, float rate, float gain)
    {
        if (_end == _first) return;
        var (n, _, _) = Around(t);
        ref var f = ref At(n);
        if (_fx != null)
        {
            _fx.Marks.ShowUpTo(f.Marks);
            if (jumped)
            {
                _fx.Clear();
                const float step = 1f / 30;
                for (double s = Math.Max(t - 2.6, StartS); s < t; s += step) Puff(At(Around(s).A), step, s + step >= t);
            }
            else if (dt > 0) Puff(f, Math.Min(dt, 0.1f), true);
        }
        _sound?.PlayRecorded(f.Sound, rate > 0, rate, gain);
    }

    private void Puff(in Frame f, float dt, bool draw) => _fx!.StepRecorded([f.W0, f.W1, f.W2, f.W3], f.Car.V, dt, draw);

    /// <summary>Back to the drive: all marks, no old smoke, the car's own sound.</summary>
    public void Finish()
    {
        if (_fx != null)
        {
            _fx.Marks.ShowUpTo(int.MaxValue);
            _fx.Clear();
        }
        _sound?.StopRecorded();
    }
}
