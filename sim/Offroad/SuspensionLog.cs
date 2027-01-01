using System;
using Mx5.Sim.Model;
using Mx5.Sim.Parameters;

namespace Mx5.Sim.Offroad;

/// <summary>
/// What the suspension did over a run (ADR-210): how much of its travel each wheel used, hard knocks, wheels in the air, shaking,
/// landings. Reads the car after each tick and changes nothing, so a run is the same with and without it.
/// </summary>
public sealed class SuspensionLog
{
    /// <summary>A bump stop that carries more than this many times the wheel's standing load is a hard knock. ASSUMED game rule.</summary>
    public const double KnockShare = 1.0;
    /// <summary>Knocks closer together than this are one: both wheels of an axle meet a bump together. [s]</summary>
    public const double OneKnockS = 0.35;
    /// <summary>A wheel with less than this share of its standing load hardly grips.</summary>
    private const double LightShare = 0.35;

    private readonly bool[] _in = new bool[4];
    private readonly double[] _off = new double[4], _light = new double[4];
    private double _shake, _flying, _sinceKnock = double.PositiveInfinity, _sinceFloor = double.PositiveInfinity;

    public double TimeS { get; private set; }
    /// <summary>Travel now and the most used, per wheel (FL FR RL RR): -1 = hanging free, 0 = as the car stands, 1 = touching the bump stop, above 1 = into it.</summary>
    public double[] Travel { get; } = new double[4];
    public double[] MostTravel { get; } = new double[4];
    /// <summary>Times each wheel hit its bump stop hard.</summary>
    public int[] StopHits { get; } = new int[4];
    /// <summary>Times the floor hit the ground.</summary>
    public int FloorHits { get; private set; }
    /// <summary>Hard knocks of the car as a whole, suspension or floor: what costs time in a challenge.</summary>
    public int Knocks { get; private set; }
    /// <summary>Longest time with all four wheels in the air. [s]</summary>
    public double LongestFlightS { get; private set; }
    /// <summary>Hardest push upwards, in g; 1 = standing still.</summary>
    public double HardestG { get; private set; } = 1;
    public double MaxRollRad { get; private set; }
    public double MaxPitchRad { get; private set; }

    /// <summary>Share of the time wheel i was off the ground.</summary>
    public double OffGround(int i) => TimeS > 0 ? _off[i] / TimeS : 0;
    /// <summary>Share of the time wheel i had too little load to grip, in the air or not.</summary>
    public double Light(int i) => TimeS > 0 ? _light[i] / TimeS : 0;
    /// <summary>How much the car was shaken: RMS of the vertical acceleration about 1 g. [g]</summary>
    public double ShakeG => TimeS > 0 ? Math.Sqrt(_shake / TimeS) : 0;

    /// <summary>After each tick. <paramref name="floor"/>: the underside is on the ground.</summary>
    public void Step(Vehicle car, double dt, bool floor)
    {
        var d = car.Diag;
        bool knock = false, air = true;
        TimeS += dt; _sinceKnock += dt; _sinceFloor += dt;
        for (int i = 0; i < 4; i++)
        {
            var c = car.Spec.Corners[i];
            double x = d.Compression[i];
            Travel[i] = Share(c, x);
            MostTravel[i] = Math.Max(MostTravel[i], Travel[i]);
            if (!_in[i] && c.BumpStopRateNPerM * (x - c.BumpStopStartM) > KnockShare * c.StaticLoadN) { _in[i] = true; StopHits[i]++; knock = true; }
            else if (_in[i] && x < c.BumpStopStartM) _in[i] = false;
            if (d.Contact[i]) air = false; else _off[i] += dt;
            if (d.NormalLoad[i] < LightShare * c.StaticLoadN) _light[i] += dt;
        }
        if (floor)
        {
            if (_sinceFloor > OneKnockS) { FloorHits++; knock = true; }
            _sinceFloor = 0;                                    // a floor that keeps sliding along is one hit
        }
        if (knock && _sinceKnock > OneKnockS) { Knocks++; _sinceKnock = 0; }
        _flying = air ? _flying + dt : 0;
        LongestFlightS = Math.Max(LongestFlightS, _flying);
        Mat3 r = car.State.OrientationEB.ToMatrix();
        double up = (r.Transposed() * (d.AccelerationE + new Vec3(0, 0, G))).Z / G;
        HardestG = Math.Max(HardestG, up);
        _shake += (up - 1) * (up - 1) * dt;
        Vec3 ahead = r * Vec3.UnitX, left = r * Vec3.UnitY;
        MaxPitchRad = Math.Max(MaxPitchRad, Math.Abs(Math.Asin(Math.Clamp(ahead.Z, -1, 1))));
        MaxRollRad = Math.Max(MaxRollRad, Math.Abs(Math.Asin(Math.Clamp(left.Z, -1, 1))));
    }

    /// <summary>Compression as <see cref="Travel"/> gives it.</summary>
    public static double Share(CornerSpec c, double compressionM)
    {
        double from = compressionM - c.DesignCompressionM;
        return from > 0 ? from / (c.BumpStopStartM - c.DesignCompressionM) : Math.Max(from / c.DesignCompressionM, -1);
    }

    private const double G = 9.80665;
}
