using System;

namespace Mx5Racing.Audio;

/// <summary>What the car is doing now, as far as it can be heard. Filled once per drawn frame.</summary>
public struct CarSoundState
{
    public float Rpm, Throttle, SpeedMs;      // Throttle: the engine's own load, 0..1
    public bool Cut, Running;                 // Cut: rev limiter holding the spark
    public int Gear;
    public float Squeal, Scrub, Loose;        // 0..1: sealed-road sliding, loose-ground sliding, share of wheels on loose ground
    public float Impact;                      // 0..1: suspension hit since the last frame
    public float Wet, Rain;                   // 0..1
    public bool Turbo, StraightCut, OpenExhaust, InCar;
    public bool OpenCar;                      // no roof, doors or sound deadening; side exhaust beside the driver
    public bool Audible;                      // false = fade out (paused, menus)
}

/// <summary>
/// Makes the car's sound from its state, sample by sample. No recordings: every part is generated here. No Godot types, so
/// the tests can render and measure it (CarSoundTests). The shapes and levels are chosen by judgement, not
/// measured from a real MX-5; what is exact is the pitch: a four-cylinder four-stroke fires twice per crank turn.
/// </summary>
public sealed class CarSoundSynth
{
    public const int Rate = 32000;
    private const float Dt = 1f / Rate;

    // Player volumes 0..1.
    public float EngineVolume = 1, TyreVolume = 1, WindVolume = 1;

    private CarSoundState _to;
    private float _rpm = 900, _load, _speed, _squeal, _scrub, _loose, _wet, _rain, _level, _in, _open;
    private float _cycle, _gearPhase, _whistlePhase, _squealPhase, _boost, _thump, _thumpPhase, _clunk, _pop, _beepLeft, _beepHz, _beepPhase;
    private int _gear;
    private float _cylGain = 1;
    private int _cyl;
    private static readonly float[] CylBalance = [1.00f, 0.93f, 1.05f, 0.97f];   // small differences give a four its texture
    private uint _seed = 0x9E3779B9;
    private readonly float[] _pipe = new float[512];
    private int _pipeAt;
    private Band _b1, _b2, _b3, _intake, _gravel, _road, _rainHi, _sq;
    private float _lpPulse, _lpPipe, _lpWind, _lpRumble, _dcX, _dcY, _cabL, _cabR, _stoneL, _stoneR;

    /// <summary>State-variable band-pass filter.</summary>
    private struct Band
    {
        private float _low, _band;
        public float Step(float x, float hz, float q)
        {
            float f = 2f * MathF.Sin(MathF.PI * MathF.Min(hz, Rate * 0.16f) * Dt);
            _low += f * _band;
            float high = x - _low - q * _band;
            _band += f * high;
            return _band;
        }
    }

    private float Noise()
    {
        _seed ^= _seed << 13; _seed ^= _seed >> 17; _seed ^= _seed << 5;
        return (_seed & 0xFFFFFF) / 8388608f - 1f;
    }

    public void Set(in CarSoundState s)
    {
        // One bad number would stay in the filters and silence the car for good, so such a frame is dropped.
        if (!float.IsFinite(s.Rpm + s.Throttle + s.SpeedMs + s.Squeal + s.Scrub + s.Loose + s.Impact)) return;
        if (s.Gear != _gear && s.Audible) _clunk = 1;
        // Lifting off at high revs with an open exhaust: a few pops.
        if (s.OpenExhaust && _to.Throttle > 0.6f && s.Throttle < 0.2f && s.Rpm > 4200) _pop = 0.35f;
        if (s.Impact > _thump) { _thump = s.Impact; _thumpPhase = 0; }
        _gear = s.Gear;
        _to = s;
    }

    /// <summary>A short tone over everything else (countdown).</summary>
    public void Beep(float hz, float seconds) { _beepHz = hz; _beepLeft = seconds; _beepPhase = 0; }

    private static float Clamp01(float x) => x < 0 ? 0 : x > 1 ? 1 : x;

    /// <summary>Renders n stereo samples in -1..1.</summary>
    public void Render(Span<float> left, Span<float> right)
    {
        const float kFast = 1f - 0.9975f, kSlow = 1f - 0.9996f;      // smoothing: about 12 ms and 80 ms
        for (int n = 0; n < left.Length; n++)
        {
            _rpm += (_to.Rpm - _rpm) * kFast;
            _load += (_to.Throttle - _load) * kFast;
            _speed += (_to.SpeedMs - _speed) * kSlow;
            _squeal += (_to.Squeal * (1 - 0.8f * _to.Wet) - _squeal) * kFast * 0.5f;
            _scrub += (_to.Scrub - _scrub) * kFast * 0.5f;
            _loose += (_to.Loose - _loose) * kSlow;
            _wet += (_to.Wet - _wet) * kSlow;
            _rain += (_to.Rain - _rain) * kSlow;
            _in += ((_to.InCar ? 1f : 0f) - _in) * kSlow;
            _open += ((_to.OpenCar ? 1f : 0f) - _open) * kSlow;
            _level += ((_to.Audible ? 1f : 0f) - _level) * kSlow * 3;

            float white = Noise();
            float engine = _to.Running ? Engine(white) : 0;

            // Straight-cut gears whine at a pitch set by road speed and gear, loudest under load.
            float gears = 0;
            if (_to.StraightCut && _gear != 0)
            {
                _gearPhase = Frac(_gearPhase + _rpm / 60f * 19f * Dt);                   // 19 teeth: ASSUMED, only sets the pitch
                float s = MathF.Sin(MathF.Tau * _gearPhase);
                gears = (s + 0.35f * MathF.Sin(2 * MathF.Tau * _gearPhase)) * (0.012f + 0.030f * _load) * Clamp01(_speed / 12f);
            }
            if (_clunk > 0.001f)
            {
                gears += _clunk * (MathF.Sin(MathF.Tau * 95f * (1 - _clunk) * 0.11f * 10) + 0.5f * white) * 0.10f;
                _clunk *= 0.9985f;
            }

            // ---- tyres
            _squealPhase = Frac(_squealPhase + (690f + 140f * _squeal + 25f * _lpRumble * 40f) * Dt);
            float saw = 2f * _squealPhase - 1f;
            float squeal = _sq.Step(saw * 0.6f + white * 0.5f, 760f + 160f * _squeal, 0.18f) * _squeal * _squeal * 0.16f;
            float roll = Clamp01(_speed / 45f);
            float road = _road.Step(white, 160f + 240f * roll, 0.9f) * roll * (0.10f + 0.10f * _loose);
            float scrub = _gravel.Step(white, 900f + 700f * _scrub, 0.8f) * (_scrub * 0.17f + _loose * roll * 0.13f);
            // Stones thrown at the floor: separate clicks, more of them with speed.
            if (_loose > 0.05f && Noise() > 1f - 2f * _loose * (_speed + 12f * _scrub) * 1.6f * Dt)
            {
                float hit = 0.05f + 0.16f * MathF.Abs(Noise());
                if (Noise() > 0) _stoneL += hit; else _stoneR += hit;
            }
            _stoneL *= 0.9962f; _stoneR *= 0.9962f;
            float spray = white * _wet * roll * 0.055f;
            float tyres = squeal + road + scrub;

            // ---- wind, rain, knocks
            _lpWind += (white - _lpWind) * (0.02f + 0.10f * roll);
            float wind = _lpWind * _speed * _speed / 2500f * 0.42f * (1f + 0.9f * _open * _in);     // the head sits in the wind of an open car
            float rain = _rainHi.Step(white, 4200f, 1.2f) * _rain * 0.09f;
            _lpRumble += (white - _lpRumble) * 0.004f;
            float knock = 0;
            if (_thump > 0.002f)
            {
                _thumpPhase += 62f * Dt;
                knock = MathF.Sin(MathF.Tau * _thumpPhase) * _thump * 0.45f;
                _thump *= 0.9988f;
            }

            float eng = (engine + gears) * EngineVolume, tyre = (tyres + knock) * TyreVolume, air = (wind + rain + spray) * WindVolume;
            float l = eng + tyre + _stoneL * white * TyreVolume + air, r = eng + tyre + _stoneR * white * TyreVolume + air * 0.96f;
            // Inside the car the high notes are dulled and the engine sits a little further back.
            float cab = 1f - 0.62f * _in * (1f - 0.75f * _open);
            _cabL += (l - _cabL) * cab; _cabR += (r - _cabR) * cab;
            float beep = 0;
            if (_beepLeft > 0)
            {
                _beepLeft -= Dt;
                _beepPhase = Frac(_beepPhase + _beepHz * Dt);
                beep = MathF.Sin(MathF.Tau * _beepPhase) * 0.22f * Clamp01(_beepLeft * 80f);
            }
            left[n] = Soft(_cabL * _level * 1.5f) + beep * _level;
            right[n] = Soft(_cabR * _level * 1.5f) + beep * _level;
        }
    }

    /// <summary>Keeps the mix inside -0.75..0.75 without hard clipping.</summary>
    private static float Soft(float x) => 0.75f * MathF.Tanh(x / 0.75f);
    private static float Frac(float x) => x - MathF.Floor(x);

    private float Engine(float white)
    {
        // One four-stroke cycle is two crank turns with four firings, so firing frequency = rpm / 30.
        _cycle = Frac(_cycle + _rpm / 120f * Dt);
        float x4 = _cycle * 4f;
        int cyl = Math.Min((int)x4, 3);
        if (cyl != _cyl)
        {
            _cyl = cyl;
            bool pop = _pop > 0 && Noise() > 0.55f;
            _cylGain = CylBalance[cyl] * (1f + 0.05f * Noise()) * (_to.Cut ? 0.12f : 1f) + (pop ? 1.6f : 0f);
        }
        if (_pop > 0) _pop -= Dt;
        float t = x4 - cyl;
        // The side exhaust is one short pipe: its echo is quicker and sharper than the MX-5's full-length system.
        float load = 0.22f + 0.78f * _load;
        // Exhaust pulse: sharp rise, slower fall; more load makes it sharper and louder.
        float pulse = (1f - MathF.Exp(-t * 38f)) * MathF.Exp(-t * (4.2f + 2.5f * _load)) * _cylGain;
        pulse *= 1f + 0.35f * white * load;
        float bright = 0.10f + 0.42f * load * Clamp01(_rpm / 6500f);
        _lpPulse += (pulse - _lpPulse) * bright;
        // Exhaust pipe: a reflection that comes back after about 6 ms, duller each time.
        int delay = _to.OpenCar ? 118 : 190;
        float back = _pipe[(_pipeAt - delay + _pipe.Length) % _pipe.Length];
        _lpPipe += (back - _lpPipe) * 0.45f;
        float inPipe = _lpPulse - 0.48f * _lpPipe;
        _pipe[_pipeAt] = inPipe;
        _pipeAt = (_pipeAt + 1) % _pipe.Length;
        // Block out the steady part, then three broad body resonances.
        _dcY = inPipe - _dcX + 0.995f * _dcY; _dcX = inPipe;
        float y = _dcY * 0.75f + _b1.Step(_dcY, 125f, 0.55f) * 0.55f + _b2.Step(_dcY, 310f, 0.6f) * 0.40f + _b3.Step(_dcY, 1050f, 0.8f) * 0.30f * load;
        float intake = _intake.Step(white * pulse, 420f + 0.06f * _rpm, 0.5f) * _load * (0.55f + 0.30f * _open);
        float mech = white * 0.010f * Clamp01(_rpm / 7000f);
        float level = (0.30f + 0.70f * load) * (0.55f + 0.45f * Clamp01(_rpm / 6000f)) * (_to.OpenExhaust ? 1.15f : 0.75f + 0.45f * _open);
        float outv = MathF.Tanh((y + intake) * (1.2f + 1.3f * load)) * level * 0.42f + mech;
        if (_to.Turbo)
        {
            _boost += (_load * Clamp01((_rpm - 1800f) / 2200f) - _boost) * 0.00012f;    // about 0.25 s to build: sound only
            _whistlePhase = Frac(_whistlePhase + (2600f + 3400f * _boost) * Dt);
            outv += (MathF.Sin(MathF.Tau * _whistlePhase) * 0.012f + white * 0.012f) * _boost;
        }
        return outv;
    }
}
