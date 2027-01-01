using System;

namespace Mx5.Sim.Ffb;

/// <summary>
/// Plays the force back evenly. The game works out its 240 ticks a second in bunches, one bunch per drawn frame; sent
/// straight to the wheel, that is a staircase the hands feel as notches (KL-028). Here the ticks are queued, and a steady
/// output thread reads the force between two ticks at its own rate. The price is a delay of about one drawn frame.
/// The delay sets itself: as long as the latest tick of the last half second needed, never longer.
/// Safe to use from two threads.
/// </summary>
public sealed class FfbPlayout(double tickRateHz = 240)
{
    private const int Size = 256;
    private const double BucketS = 0.25, CatchUp = 0.05;
    /// <summary>With no new tick for this long the game hangs: the force fades out. [s]</summary>
    public const double StaleAfterS = 0.10, StaleFadeS = 0.05;

    private readonly object _lock = new();
    private readonly double[] _level = new double[Size];
    private long _count;
    private double _damper, _lastPush, _lastSample;
    private double _delay, _bucketStart, _bucketMax, _previousMax;    // arrival time minus index / rate

    /// <summary>How far the output runs behind the newest tick now. [s]</summary>
    public double LagS { get; private set; }

    /// <summary>One tick's command, at the time <paramref name="nowS"/> it was worked out.</summary>
    public void Push(double level, double damper, double nowS)
    {
        if (!double.IsFinite(level)) level = 0;
        if (!double.IsFinite(damper)) damper = 0;
        lock (_lock)
        {
            if (_count == 0 || nowS - _lastPush > 0.5) Restart(nowS);
            double late = nowS - _count / tickRateHz;
            if (nowS - _bucketStart > BucketS) { _previousMax = _bucketMax; _bucketMax = late; _bucketStart = nowS; }
            _bucketMax = Math.Max(_bucketMax, late);
            _delay = Math.Max(_delay, late);
            _level[_count % Size] = level;
            _count++;
            _damper = damper;
            _lastPush = nowS;
        }
    }

    /// <summary>The command to send at <paramref name="nowS"/>.</summary>
    public (double Level, double Damper) Sample(double nowS)
    {
        lock (_lock)
        {
            if (_count == 0) return (0, 0);
            double dt = Math.Clamp(nowS - _lastSample, 0, 0.1);
            _lastSample = nowS;
            double wanted = Math.Max(_bucketMax, _previousMax);
            if (_delay > wanted) _delay = Math.Max(wanted, _delay - CatchUp * dt);
            long newest = _count - 1;
            double at = Math.Clamp((nowS - _delay) * tickRateHz, Math.Max(0, newest - Size + 2), newest);
            LagS = (newest - at) / tickRateHz;
            long i = (long)at;
            double a = _level[i % Size], b = _level[Math.Min(i + 1, newest) % Size], level = a + (b - a) * (at - i);
            double gain = 1 - Math.Clamp((nowS - _lastPush - StaleAfterS) / StaleFadeS, 0, 1);
            return (level * gain, _damper * gain);
        }
    }

    /// <summary>Forgets everything queued: the output is zero at once.</summary>
    public void Flush()
    {
        lock (_lock) { _count = 0; _damper = 0; LagS = 0; }
    }

    private void Restart(double nowS)
    {
        _count = 0;
        _delay = _bucketMax = _previousMax = _bucketStart = nowS;
        _lastSample = nowS;
    }
}

/// <summary>
/// The wheel's angle is read once per drawn frame, but the physics runs several ticks in that frame. Without this the front
/// wheels would jump once per frame, and the tyres would answer each jump with a knock in the steering force. The ticks of a
/// frame share the change between them and the last one reaches the angle read, so nothing lags beyond that frame.
/// </summary>
public sealed class SteerSmoother
{
    private ulong _frame;
    private int _k, _ticks = 1;
    private double _from, _now;
    private bool _started;

    public void Reset() => _started = false;

    /// <param name="read">the angle as read for this frame, any unit</param>
    /// <param name="frame">number of the drawn frame this tick belongs to</param>
    public double Step(double read, ulong frame)
    {
        if (!_started) { _started = true; _from = _now = read; _frame = frame; _k = 0; _ticks = 1; }
        else if (frame != _frame) { _ticks = Math.Clamp(_k, 1, 16); _k = 0; _from = _now; _frame = frame; }
        _k++;
        return _now = _from + (read - _from) * Math.Min(1.0, (double)_k / _ticks);
    }
}
