using System;

namespace Mx5Racing.Audio;

/// <summary>Kinds of engine by the order their cylinders are heard in. V8Cross: road V8 with its crank throws at right angles;
/// V8Flat: racing V8, throws in one plane.</summary>
public enum EngineKind { Four, V8Cross, FlatSix, V8Flat, Single, TwoStroke }

/// <summary>What the car is doing now, as far as it can be heard. Filled once per drawn frame.</summary>
public struct CarSoundState
{
    public float Rpm, Throttle, SpeedMs;      // Throttle: the engine's own load, 0..1
    public bool Cut, Running;                 // Cut: rev limiter holding the spark
    public int Gear;
    public float Squeal, SquealRear;          // 0..1: front and rear tyres sliding on a sealed road
    public float Work;                        // 0..1: sealed-road grip in use, from well below the limit up to it
    public float Scrub, Loose;                // 0..1: loose-ground sliding, share of wheels on loose ground
    public float TyrePan;                     // -1 left .. 1 right: where the sliding tyres are
    public float Kerb, KerbPan;               // 0..1: wheels on a kerb, and on which side
    public float Impact;                      // 0..1: suspension hit since the last frame
    public float Hit, HitPan;                 // 0..1: the body struck something since the last frame
    public float Scrape;                      // 0..1: the body sliding along a wall
    public float Shelter;                     // 0..1: air taken away by a car close in front
    public float Wet, Rain;                   // 0..1
    public bool Turbo, StraightCut, OpenExhaust, InCar;
    public EngineKind Engine;
    public bool OpenCar;                      // no roof, doors or sound deadening; side exhaust beside the driver
    public bool Audible;                      // false = fade out (paused, menus)
}

/// <summary>
/// Makes the car's sound from its state, sample by sample. No recordings: every part is generated here. No Godot types, so
/// the tests can render and measure it (CarSoundTests). The shapes and levels are chosen by judgement, not
/// measured from a real car; what is exact is the pitch: a four-stroke fires half its cylinders per crank turn.
/// </summary>
public sealed class CarSoundSynth
{
    public const int Rate = 32000;
    private const float Dt = 1f / Rate;

    // Player volumes 0..1.
    public float EngineVolume = 1, TyreVolume = 1, WindVolume = 1;

    private CarSoundState _to;
    private float _rpm = 900, _load, _speed, _work, _scrub, _loose, _wet, _rain, _level, _in, _open, _tyrePan, _kerb, _kerbPan, _scrape, _shelter;
    private float _cycle, _gearPhase, _whistlePhase, _boost, _blowOff, _flutter, _thump, _thumpPhase, _beepLeft, _beepHz, _beepPhase;
    private float _shift, _shiftPhase, _loadPeak, _pop, _crackle, _hit, _hitTail, _hitPhase, _hitPan, _duck, _toothPhase, _tooth;
    private int _gear;
    private float _cylGain = 1;
    private int _cyl;
    /// <summary>How an engine is told from another. Balance: loudness of each firing in turn, Late: unequal manifold pipes as a
    /// share of a firing, Body: pitch of the three broad resonances against the four's, Rasp: tearing edge, Echo: the exhaust's
    /// first reflection [samples].</summary>
    private readonly record struct Voice(float[] Balance, float[] Late, float Body, float Rasp, int Echo);
    // The banks of a V8 with a cross-plane crank fire left, right, left, right, right, left, right, left (order 1-5-4-8-6-3-7-2,
    // cylinders 1 to 4 on one side): each pipe gets its pulses unevenly, which is the burble. One bank is heard louder than the other.
    // A flat six and a flat-plane V8 change sides at every firing, so they stay smooth. Loudness and resonances: ASSUMED, by ear only.
    private static readonly Voice[] Voices =
    [
        new([1.00f, 0.90f, 1.06f, 0.95f], [0f, 0.050f, 0.012f, 0.062f], 1f, 1f, 190),
        new([1.34f, 0.50f, 1.26f, 0.54f, 0.46f, 1.32f, 0.52f, 1.24f], [0f, 0.10f, 0.03f, 0.13f, 0.09f, 0.02f, 0.12f, 0.04f], 0.80f, 0.75f, 236),
        new([1.03f, 0.94f, 1.00f, 0.96f, 1.04f, 0.93f], [0f, 0.02f, 0.01f, 0.03f, 0.01f, 0.02f], 1.22f, 1.35f, 128),
        new([1.03f, 0.93f, 1.00f, 0.95f, 1.04f, 0.92f, 1.01f, 0.94f], [0f, 0.02f, 0.01f, 0.03f, 0f, 0.02f, 0.01f, 0.02f], 1.30f, 1.40f, 96),
        new([1f], [0f], 1.15f, 0.55f, 120),                   // one four-stroke cylinder: one bang every second turn
        new([0.72f, 0.70f], [0f, 0f], 1.55f, 1.55f, 84),         // one two-stroke cylinder: one bang every turn
    ];
    private Voice _voice = Voices[0];
    private uint _seed = 0x9E3779B9;
    private readonly float[] _pipe = new float[512];
    private int _pipeAt;
    private readonly float[] _room = new float[1024];                            // the last 32 ms, for echoes off the road and the cabin
    private int _roomAt;
    private Band _b1, _b2, _b3, _rasp, _intakeLo, _intakeHi, _valves, _popLo, _popHi, _gravel, _road, _rainL, _rainR, _workBand, _blowBand;
    private Band _kerbLo, _kerbHi, _crunchLo, _crunchHi, _scrapeLo, _scrapeHi, _dog, _boomL, _boomR;
    private Squealer _front = new(880f), _rear = new(690f);
    private float _lpPulse, _lpPipe, _lpWindL, _lpWindR, _lpRumble, _lpRoom, _dcX, _dcY, _cabL, _cabR, _cab2L, _cab2R, _stoneL, _stoneR;

    /// <summary>State-variable band-pass filter. Tune sets the frequency, now and then; Step runs for every sample.</summary>
    private struct Band
    {
        private float _low, _band, _f;
        public void Tune(float hz) => _f = 2f * MathF.Sin(MathF.PI * MathF.Min(hz, Rate * 0.16f) * Dt);
        public float Step(float x, float q)
        {
            _low += _f * _band;
            float high = x - _low - q * _band;
            _band += _f * high;
            return _band;
        }
    }

    /// <summary>The howl of one axle: rubber sticking and slipping, a rough buzz through two resonances of the tyre.</summary>
    private struct Squealer(float hz)
    {
        private readonly float _hz = hz;
        private float _phase, _amount, _drift;
        private Band _one, _two;
        public void Tune() { _one.Tune(_hz * (1f + 0.16f * _amount)); _two.Tune(_hz * (2.13f + 0.2f * _amount)); }
        public float Step(float to, float white)
        {
            _amount += (to - _amount) * 0.0012f;                                          // about 25 ms
            _drift += (white - _drift) * 0.003f;
            float rough = Math.Clamp(_drift * 26f, -1.5f, 1.5f);
            _phase = Frac(_phase + _hz * (1f + 0.16f * _amount + 0.035f * rough) * Dt);
            if (_amount < 0.002f) return 0;
            float buzz = (2f * _phase - 1f) * 0.45f + white * 0.55f;
            float howl = _one.Step(buzz, 0.17f) + 0.45f * _two.Step(buzz, 0.24f);
            return howl * _amount * MathF.Sqrt(_amount) * (1f + 0.35f * rough) * 0.10f;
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
        if (!float.IsFinite(s.Rpm + s.Throttle + s.SpeedMs + s.Squeal + s.SquealRear + s.Work + s.Scrub + s.Loose + s.TyrePan + s.Kerb + s.KerbPan
            + s.Impact + s.Hit + s.HitPan + s.Scrape + s.Shelter)) return;
        if (s.Gear != _gear && s.Audible) { _shift = 1; _shiftPhase = 0; }
        // Lifting off with an open exhaust: a few pops. The throttle takes several frames to close, so its recent peak counts.
        if (s.Throttle < 0.2f && _loadPeak > 0.6f)
        {
            if (s.OpenExhaust && s.Rpm > 3800) _pop = 0.55f;
            if (s.Turbo && _boost > 0.3f) _blowOff = _boost;
            _loadPeak = 0;
        }
        _loadPeak = Math.Max(s.Throttle, _loadPeak);
        if (s.Impact > _thump) { _thump = s.Impact; _thumpPhase = 0; }
        if (s.Hit > _hit) { _hit = _hitTail = s.Hit; _hitPhase = 0; _hitPan = Math.Clamp(s.HitPan, -1, 1); }
        _gear = s.Gear;
        _voice = Voices[Math.Clamp((int)s.Engine, 0, Voices.Length - 1)];
        _to = s;
    }

    /// <summary>A short tone over everything else (countdown).</summary>
    public void Beep(float hz, float seconds) { _beepHz = hz; _beepLeft = seconds; _beepPhase = 0; }

    private static float Clamp01(float x) => x < 0 ? 0 : x > 1 ? 1 : x;

    /// <summary>Filter frequencies that follow the car: every 32 samples (1 ms) is often enough.</summary>
    private void Tune()
    {
        float roll = Clamp01(_speed / 45f), revs = Clamp01(_rpm / 7000f);
        float body = _voice.Body;
        _b1.Tune(118f * body); _b2.Tune((300f + 40f * revs) * body); _b3.Tune((980f + 260f * revs) * body); _rasp.Tune((1900f + 900f * revs) * body);
        _intakeLo.Tune(235f + 0.012f * _rpm); _intakeHi.Tune(520f + 0.06f * _rpm); _valves.Tune(3300f); _popLo.Tune(190f); _popHi.Tune(1150f);
        _road.Tune(160f + 240f * roll); _gravel.Tune(900f + 700f * _scrub); _workBand.Tune(430f + 260f * _work);
        _rainL.Tune(4200f); _rainR.Tune(3900f); _blowBand.Tune(1300f + 2200f * _blowOff);
        _kerbLo.Tune(92f); _kerbHi.Tune(270f); _crunchLo.Tune(420f); _crunchHi.Tune(1700f); _scrapeLo.Tune(1150f); _scrapeHi.Tune(2700f);
        _dog.Tune(_to.StraightCut ? 1250f : 420f); _boomL.Tune(92f); _boomR.Tune(97f);
        _front.Tune(); _rear.Tune();
    }

    /// <summary>Renders n stereo samples in -1..1.</summary>
    public void Render(Span<float> left, Span<float> right)
    {
        const float kFast = 1f - 0.9975f, kSlow = 1f - 0.9996f;      // smoothing: about 12 ms and 80 ms
        for (int n = 0; n < left.Length; n++)
        {
            if ((n & 31) == 0) Tune();
            _rpm += (_to.Rpm - _rpm) * kFast;
            _load += (_to.Throttle - _load) * kFast;
            _loadPeak *= 0.99992f;                                       // forgotten in about 0.4 s
            _speed += (_to.SpeedMs - _speed) * kSlow;
            _work += (_to.Work - _work) * kFast * 0.5f;
            _scrub += (_to.Scrub - _scrub) * kFast * 0.5f;
            _tyrePan += (_to.TyrePan - _tyrePan) * kFast * 0.5f;
            _kerb += (_to.Kerb - _kerb) * kFast;
            _kerbPan += (_to.KerbPan - _kerbPan) * kFast;
            _scrape += (_to.Scrape - _scrape) * kFast;
            _shelter += (_to.Shelter - _shelter) * kSlow;
            _loose += (_to.Loose - _loose) * kSlow;
            _wet += (_to.Wet - _wet) * kSlow;
            _rain += (_to.Rain - _rain) * kSlow;
            _in += ((_to.InCar ? 1f : 0f) - _in) * kSlow;
            _open += ((_to.OpenCar ? 1f : 0f) - _open) * kSlow;
            _level += ((_to.Audible ? 1f : 0f) - _level) * kSlow * 3;

            float white = Noise(), other = Noise();
            _lpRumble += (white - _lpRumble) * 0.004f;
            float engine = _to.Running ? Engine(white, other) : 0;

            // Straight-cut gears whine at a pitch set by engine speed and gear, loudest under load.
            float gears = 0;
            if (_to.StraightCut && _gear != 0)
            {
                _gearPhase = Frac(_gearPhase + _rpm / 60f * 19f * Dt);                   // 19 teeth: ASSUMED, only sets the pitch
                float s = MathF.Sin(MathF.Tau * _gearPhase);
                gears = (s + 0.35f * MathF.Sin(2 * MathF.Tau * _gearPhase)) * (0.012f + 0.030f * _load) * Clamp01(_speed / 12f);
            }
            if (_shift > 0.001f)
            {
                // The gear going in: a clack of the dogs in a racing box, a softer knock through the lever in a road box.
                _shiftPhase += (_to.StraightCut ? 165f : 120f) * Dt;
                gears += _shift * (MathF.Sin(MathF.Tau * _shiftPhase) * 0.13f + _dog.Step(white, 0.35f) * (_to.StraightCut ? 0.16f : 0.07f));
                _shift *= _to.StraightCut ? 0.9985f : 0.9980f;
            }

            // ---- tyres
            float dry = 1 - 0.8f * _to.Wet, roll = Clamp01(_speed / 45f);
            float squeal = _front.Step(_to.Squeal * dry, white) + _rear.Step(_to.SquealRear * dry, other);
            // Before a tyre howls it scrubs: a rising rush that says how much grip is left.
            float work = _workBand.Step(white, 0.7f) * _work * _work * Clamp01(_speed / 8f) * (1 - 0.5f * _wet) * 0.12f;
            float road = _road.Step(white, 0.9f) * roll * (0.10f + 0.10f * _loose);
            float scrub = _gravel.Step(white, 0.8f) * (_scrub * 0.17f + _loose * roll * 0.13f);
            // Stones thrown at the floor: separate clicks, more of them with speed.
            if (_loose > 0.05f && Noise() > 1f - 2f * _loose * (_speed + 12f * _scrub) * 1.6f * Dt)
            {
                float hit = 0.05f + 0.16f * MathF.Abs(Noise());
                if (Noise() > 0) _stoneL += hit; else _stoneR += hit;
            }
            _stoneL *= 0.9962f; _stoneR *= 0.9962f;
            float slide = squeal + work + scrub;

            // Kerb: one knock per ridge, so the note rises with speed. Ridges 0.45 m apart: ASSUMED, sound only.
            float kerb = 0;
            if (_kerb > 0.004f)
            {
                _toothPhase += _speed / 0.45f * Dt;
                if (_toothPhase >= 1) { _toothPhase = Frac(_toothPhase); _tooth = 1; }
                _tooth *= 0.990f;
                float push = _tooth * (0.7f + 0.5f * white) * _kerb;
                kerb = _kerbLo.Step(push, 0.35f) * 0.37f + _kerbHi.Step(push, 0.40f) * 0.25f;
            }

            // ---- wind, rain, knocks
            float windK = 0.02f + 0.10f * roll, air = _speed * _speed / 2500f * 0.42f * (1f + 0.9f * _open * _in);     // the head sits in the wind of an open car
            // Behind another car the rush drops and turns uneven.
            air *= (1f - 0.55f * _shelter) * (1f + Math.Clamp(_lpRumble * 40f, -1f, 1f) * (0.12f + 0.40f * _shelter));
            _lpWindL += (white - _lpWindL) * windK; _lpWindR += (other - _lpWindR) * windK;
            float wet = _wet * roll * 0.055f;
            float airL = _lpWindL * air + _rainL.Step(white, 1.2f) * _rain * 0.09f + white * wet;
            float airR = _lpWindR * air + _rainR.Step(other, 1.2f) * _rain * 0.09f + other * wet;
            float knock = 0;
            if (_thump > 0.002f)
            {
                _thumpPhase += 62f * Dt;
                knock = MathF.Sin(MathF.Tau * _thumpPhase) * _thump * 0.45f;
                _thump *= 0.9988f;
            }

            // ---- bodywork: a thud, crushed panels, and bits that rattle for a moment
            float bang = 0;
            if (_hitTail > 0.002f || _scrape > 0.004f)
            {
                _hitPhase += (44f + 40f * _hit) * Dt;
                float grit = white * (0.6f + 0.8f * Clamp01(MathF.Abs(_lpRumble) * 60f));
                bang = MathF.Sin(MathF.Tau * _hitPhase) * _hit * 0.75f
                    + _crunchLo.Step(white * _hit, 0.5f) * 0.55f + _crunchHi.Step(white * (0.8f * _hit + 0.2f * _hitTail * Clamp01(_lpRumble * 60f)), 0.45f) * 0.42f;
                float along = _scrape * Clamp01(_speed / 10f);
                bang += (_scrapeLo.Step(grit * along, 0.35f) + 0.6f * _scrapeHi.Step(grit * along, 0.30f)) * 0.12f;
                _hit *= 0.99955f; _hitTail *= 0.99985f;
            }
            _duck += (_hit - _duck) * kFast;

            // ---- where each part comes from
            float eng = (engine + gears) * EngineVolume * (1f - 0.45f * _duck);
            float mid = eng + (road + knock) * TyreVolume;
            float tl = Side(-_tyrePan), tr = Side(_tyrePan), kl = Side(-_kerbPan), kr = Side(_kerbPan), hl = Side(-_hitPan), hr = Side(_hitPan);
            float l = mid + (slide * tl + kerb * kl + bang * hl + _stoneL * white) * TyreVolume + airL * WindVolume;
            float r = mid + (slide * tr + kerb * kr + bang * hr + _stoneR * white) * TyreVolume + airR * WindVolume;
            // Echoes that differ between the ears, so that the car has a size: road and surroundings outside, glass and floor inside.
            _lpRoom += (mid + (slide + kerb) * TyreVolume - _lpRoom) * 0.35f;
            _room[_roomAt] = _lpRoom;
            float closed = _in * (1f - 0.75f * _open);
            l += (0.20f * Echo(357) + 0.13f * Echo(811)) * (1f - closed) + (0.24f * Echo(93) - 0.15f * Echo(171)) * closed;
            r += (0.20f * Echo(463) + 0.13f * Echo(947)) * (1f - closed) + (0.24f * Echo(127) - 0.15f * Echo(209)) * closed;
            _roomAt = (_roomAt + 1) & 1023;
            // Inside the car the high notes are dulled and the shell booms a little.
            float cab = 1f - 0.52f * closed;
            _cabL += (l - _cabL) * cab; _cabR += (r - _cabR) * cab;
            _cab2L += (_cabL - _cab2L) * cab; _cab2R += (_cabR - _cab2R) * cab;
            l = _cab2L + _boomL.Step(_cab2L, 0.8f) * 0.30f * closed;
            r = _cab2R + _boomR.Step(_cab2R, 0.8f) * 0.30f * closed;
            float beep = 0;
            if (_beepLeft > 0)
            {
                _beepLeft -= Dt;
                _beepPhase = Frac(_beepPhase + _beepHz * Dt);
                beep = MathF.Sin(MathF.Tau * _beepPhase) * 0.22f * Clamp01(_beepLeft * 80f);
            }
            left[n] = Soft(l * _level * 1.5f) + beep * _level;
            right[n] = Soft(r * _level * 1.5f) + beep * _level;
        }
    }

    private float Echo(int samples) => _room[(_roomAt - samples) & 1023];
    /// <summary>Loudness in one ear of something that far (-1..1) towards it. The far ear still hears some.</summary>
    private static float Side(float towards) => 1f + 0.45f * towards - 0.15f * towards * towards;

    /// <summary>Keeps the mix inside -0.75..0.75 without hard clipping.</summary>
    private static float Soft(float x) => 0.75f * MathF.Tanh(x / 0.75f);
    private static float Frac(float x) => x - MathF.Floor(x);

    private float Engine(float white, float other)
    {
        // One four-stroke cycle is two crank turns in which every cylinder fires once: a four gives rpm / 30 firings a second.
        int cylinders = _voice.Balance.Length;
        _cycle = Frac(_cycle + _rpm / 120f * Dt);
        float at = _cycle * cylinders;
        int cyl = Math.Min((int)at, cylinders - 1);
        float coast = Clamp01(1f - _load * 5f) * Clamp01((_rpm - 1800f) / 1800f);        // engine braking
        if (cyl != _cyl)
        {
            _cyl = cyl;
            // On the overrun the mixture burns unevenly: each pulse differs, and with an open exhaust some fire in the pipe.
            _cylGain = _voice.Balance[cyl] * (1f + (0.05f + 0.22f * coast) * Noise()) * (_to.Cut ? 0.12f : 1f);
            if ((_pop > 0 || _to.Cut && _to.OpenExhaust) && Noise() > 0.62f) _crackle = 0.7f + 0.3f * Noise();
        }
        if (_pop > 0) _pop -= Dt;
        float t = MathF.Max(0, at - cyl - _voice.Late[cyl]);
        float load = 0.22f + 0.78f * _load;
        // Exhaust pulse: sharp rise, slower fall, then the suction behind it; more load makes it sharper and louder.
        float back1 = (t - 0.52f) * 7f;
        float pulse = ((1f - MathF.Exp(-t * 38f)) * MathF.Exp(-t * (4.2f + 2.5f * _load)) - 0.16f * load * MathF.Exp(-back1 * back1)) * _cylGain;
        pulse *= 1f + 0.18f * white * load;
        float bright = (0.10f + 0.42f * load * Clamp01(_rpm / 6500f)) * (1f - 0.25f * coast);
        _lpPulse += (pulse - _lpPulse) * bright;
        // Exhaust pipe: a reflection that comes back after about 6 ms, duller each time. The Seven's side exhaust is one short
        // pipe: its echo is quicker and sharper than the MX-5's full-length system.
        int delay = _to.OpenCar ? Math.Min(118, _voice.Echo) : _voice.Echo;
        float back = _pipe[(_pipeAt - delay + _pipe.Length) % _pipe.Length];
        _lpPipe += (back - _lpPipe) * 0.45f;
        float inPipe = _lpPulse - (0.48f + 0.10f * coast) * _lpPipe;
        _pipe[_pipeAt] = inPipe;
        _pipeAt = (_pipeAt + 1) % _pipe.Length;
        // Block out the steady part, then three broad body resonances and the tearing edge of a hard-worked exhaust.
        _dcY = inPipe - _dcX + 0.995f * _dcY; _dcX = inPipe;
        float hot = load * Clamp01((_rpm - 2500f) / 4000f);
        float y = _dcY * 0.75f + _b1.Step(_dcY, 0.50f) * 0.60f + _b2.Step(_dcY, 0.55f) * 0.42f + _b3.Step(_dcY, 0.7f) * 0.30f * load
            + _rasp.Step(_dcY * (1f + 0.8f * other), 0.6f) * (_to.OpenExhaust ? 0.34f : 0.20f) * _voice.Rasp * hot;
        // Intake: the same pulses drawn the other way through the airbox. It roars with the throttle open, most of all from the seat.
        float draw = pulse * (0.75f + 0.55f * white);
        float intake = (_intakeLo.Step(draw, 0.45f) * 0.42f + _intakeHi.Step(draw, 0.5f) * 0.50f) * _load * (0.50f + 0.30f * _open + 0.28f * _in);
        // Valve gear and injectors: a light tick, twice per firing, that only idle leaves room for.
        float tick = Frac(at * 2f);
        float mech = _valves.Step(white * MathF.Exp(-tick * 9f), 0.5f) * (0.020f + 0.012f * Clamp01(_rpm / 7000f));
        float level = (0.30f + 0.70f * load) * (0.55f + 0.45f * Clamp01(_rpm / 6000f)) * (_to.OpenExhaust ? 1.15f + 0.20f * _open : 0.75f + 0.45f * _open);
        float outv = MathF.Tanh((y - intake) * (1.1f + 1.0f * load)) * level * 0.42f + mech;
        if (_crackle > 0.01f)
        {
            float bark = _crackle * (0.5f + 1.2f * other);
            outv += _popLo.Step(bark, 0.5f) * 0.26f + _popHi.Step(bark, 0.6f) * 0.22f;
            _crackle *= 0.9950f;
        }
        if (_to.Turbo)
        {
            _boost += (_load * Clamp01((_rpm - 1800f) / 2200f) - _boost) * 0.00012f;    // about 0.25 s to build: sound only
            _whistlePhase = Frac(_whistlePhase + (2600f + 3400f * _boost) * Dt);
            outv += (MathF.Sin(MathF.Tau * _whistlePhase) * 0.012f + white * 0.012f) * _boost;
            if (_blowOff > 0.01f)
            {
                // Lifting off dumps the boost: a falling rush of air.
                _flutter = Frac(_flutter + 26f * Dt);
                outv += _blowBand.Step(white, 0.6f) * _blowOff * (0.75f + 0.25f * MathF.Sin(MathF.Tau * _flutter)) * 0.11f;
                _blowOff *= 0.99982f;
            }
        }
        return outv;
    }

    /// <summary>
    /// A loop of the engine alone as heard from outside at steady revs, for the other cars: whole engine cycles, so pulling and
    /// coasting loops made at the same revs stay in step and can be faded into each other.
    /// </summary>
    public static float[] EngineLoop(float rpm, float throttle, bool openExhaust, int cycles, EngineKind engine = EngineKind.Four)
    {
        var s = new CarSoundSynth();
        int n = (int)MathF.Round(cycles * 120f / rpm * Rate), lead = Rate, fade = Rate / 25;
        s.Set(new() { Rpm = rpm, Throttle = throttle, Running = true, OpenExhaust = openExhaust, Engine = engine, Audible = true });
        s._rpm = rpm;
        var all = new float[lead + n]; var r = new float[lead + n];
        s.Render(all, r);
        var loop = new float[n];
        for (int i = 0; i < n; i++) loop[i] = (all[lead + i] + r[lead + i]) * 0.5f;
        // The last moments turn into what came just before the start, so that the join is not heard.
        for (int i = 0; i < fade; i++)
        {
            float k = (i + 1f) / fade; int at = n - fade + i;
            loop[at] += ((all[lead - fade + i] + r[lead - fade + i]) * 0.5f - loop[at]) * k;
        }
        return loop;
    }
}
