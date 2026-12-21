using System;

namespace Mx5.Sim.Ffb;

/// <summary>One tick of force-feedback output (device-independent).</summary>
public struct FfbOutput
{
    /// <summary>Command to the wheel, fraction of device maximum, + = push the rim clockwise (right). Never exceeds the cap.</summary>
    public double Command;
    /// <summary>Command before the hard cap and the ramp gain (what the physics asked for).</summary>
    public double Requested;
    /// <summary>True when the requested command was cut by the cap this tick.</summary>
    public bool Clipped;
    /// <summary>Device damper coefficient, fraction of device maximum (already ramped).</summary>
    public double Damper;
    /// <summary>Safety ramp gain 0..1.</summary>
    public double Gain;
    /// <summary>End-stop part of <see cref="Requested"/>.</summary>
    public double EndStop;
}

/// <summary>
/// Turns the physics steering torque into a wheel command (steering.md §4.1–4.3, PHYSICS_MODEL §4.5). No device
/// code here, so it runs and is tested headless. Layers, in order:
///   1. road-detail split: one-pole low-pass at f_split; out = LP + road_detail·(T − LP)   (physics content only)
///   2. scale: x = −T / full_scale · strength                   (ISO + = CCW  →  + = push right)
///   3. end stop (approximated rack stop, steering.md §4.2) when the rim is past the car's lock
///   4. minimum force (smooth near zero), 5. hard cap + clip flag, 6. safety ramp gain (ramp in / fade out).
/// Anything non-finite is treated as zero and fades the output out.
/// </summary>
public sealed class FfbProcessor
{
    public FfbSettings Settings { get; private set; }
    private double _lp;
    private bool _lpInit;
    private double _gain;
    private double _holdS;

    public FfbProcessor(FfbSettings settings) => Settings = settings.Sanitised();

    public void ApplySettings(FfbSettings s) => Settings = s.Sanitised();

    /// <summary>Current safety gain (0 = silent).</summary>
    public double Gain => _gain;

    /// <summary>Drops the output to zero at once and keeps it there for <paramref name="holdS"/>, then ramps in again.</summary>
    public void Silence(double holdS)
    {
        _gain = 0;
        _holdS = Math.Max(_holdS, holdS);
        _lpInit = false;
    }

    /// <param name="rimTorqueNm">physics torque at the car's steering wheel, ISO (+ = CCW) [N m]</param>
    /// <param name="rimAngleRightRad">rim angle, + = turned right (clockwise) [rad]</param>
    /// <param name="carLockRad">the car's steering-wheel lock each side [rad]; the end stop acts beyond it</param>
    /// <param name="dt">tick period [s]</param>
    /// <param name="allow">false = fade out (pause, reset, focus lost, no device, disabled)</param>
    public FfbOutput Step(double rimTorqueNm, double rimAngleRightRad, double carLockRad, double dt, bool allow)
    {
        var s = Settings;
        var o = new FfbOutput();
        bool finite = double.IsFinite(rimTorqueNm) && double.IsFinite(rimAngleRightRad);
        if (!finite) { rimTorqueNm = 0; rimAngleRightRad = 0; }

        // 1. Road-detail split (applied to the physics signal only).
        double a = 1 - Math.Exp(-2 * Math.PI * s.RoadDetailSplitHz * dt);
        if (!_lpInit) { _lp = rimTorqueNm; _lpInit = true; }
        _lp += (rimTorqueNm - _lp) * a;
        double t = _lp + s.RoadDetail * (rimTorqueNm - _lp);

        // 2. Scale to device fraction, + = right.
        double x = -t / s.FullScaleNm * s.Strength;

        // 3. End stop beyond the car's lock (only reachable if the wheel turns further than the car's lock).
        double over = Math.Abs(rimAngleRightRad) - carLockRad;
        if (carLockRad > 0 && over > 0)
        {
            o.EndStop = -Math.Sign(rimAngleRightRad) * s.MaxOutput * Math.Min(1.0, over / (s.EndStopDeg * Math.PI / 180));
            x += o.EndStop;
        }

        // 4. Minimum force, blended in over |x| < 0.02 so there is no step at zero.
        double ax = Math.Abs(x);
        if (s.MinForce > 0 && ax > 0)
            x = Math.Sign(x) * (s.MinForce * SmoothStep(0, 0.02, ax) + (1 - s.MinForce) * ax);

        // 5. Hard cap.
        o.Requested = x;
        o.Clipped = Math.Abs(x) > s.MaxOutput;
        x = Math.Clamp(x, -s.MaxOutput, s.MaxOutput);
        if (s.Invert) x = -x;

        // 6. Safety ramp.
        bool on = allow && finite && s.Enabled && _holdS <= 0;
        if (_holdS > 0) _holdS -= dt;
        double target = on ? 1 : 0;
        _gain = target > _gain ? Math.Min(target, _gain + dt / s.RampInS) : Math.Max(target, _gain - dt / s.FadeOutS);
        o.Gain = _gain;
        o.Command = x * _gain;
        o.Damper = s.Damping * _gain;
        return o;
    }

    private static double SmoothStep(double e0, double e1, double x)
    {
        double u = Math.Clamp((x - e0) / (e1 - e0), 0, 1);
        return u * u * (3 - 2 * u);
    }
}

/// <summary>Running latency/interval statistics without allocation (mean, max, 99th percentile from a 10 µs histogram up to 100 ms).</summary>
public sealed class LatencyStats
{
    private readonly int[] _bins = new int[10_001];
    public long Count { get; private set; }
    public double SumMs { get; private set; }
    public double MaxMs { get; private set; }
    public double MeanMs => Count > 0 ? SumMs / Count : 0;

    public void Add(double ms)
    {
        if (!double.IsFinite(ms) || ms < 0) return;
        Count++; SumMs += ms; MaxMs = Math.Max(MaxMs, ms);
        _bins[Math.Min(_bins.Length - 1, (int)(ms * 100))]++;
    }

    public double PercentileMs(double p)
    {
        if (Count == 0) return 0;
        long want = (long)Math.Ceiling(p / 100.0 * Count), acc = 0;
        for (int i = 0; i < _bins.Length; i++) { acc += _bins[i]; if (acc >= want) return (i + 1) / 100.0; }
        return MaxMs;
    }

    public void Clear() { Array.Clear(_bins); Count = 0; SumMs = 0; MaxMs = 0; }

    public override string ToString() => $"n {Count}, mean {MeanMs:F3} ms, p99 {PercentileMs(99):F2} ms, max {MaxMs:F3} ms";
}
