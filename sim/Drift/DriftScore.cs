using System;

namespace Mx5.Sim.Drift;

/// <summary>Points for a drift (ADR-064). The rules are a game's own, all ASSUMED: more angle and more speed give more, a drift that
/// goes on is worth more by the second, swinging to the other side keeps it alive, a spin or leaving the tarmac loses what is not yet banked.</summary>
public sealed class DriftScore
{
    public const double MinSpeedMs = 6, StartDeg = 12, KeepDeg = 8, FullDeg = 45, SpinDeg = 100, PauseS = 1.2, StepS = 2.5;
    public const int MostTimes = 6;

    public enum Event { None, Banked, Lost, Switched }

    public double AngleDeg { get; private set; }                 // of the body against the way the car moves, + = nose left
    public bool Drifting { get; private set; }
    public double Banked { get; private set; }
    public double Pending { get; private set; }                  // of the drift going on, before the multiplier
    public double HeldS { get; private set; }
    public int Switches { get; private set; }
    public double BestDrift { get; private set; }
    public double BestAngleDeg { get; private set; }
    public double LongestS { get; private set; }
    public int Spins { get; private set; }
    public int Times => Pending <= 0 ? 1 : Math.Min(MostTimes, 1 + (int)(HeldS / StepS) + Switches);
    public double Value => Pending * Times;
    private double _gap;
    private int _side;

    /// <summary>One step. forward / left: velocity in the body frame [m/s]; onRoad: at least two wheels on a sealed surface;
    /// worth: more than 1 near a clipping point.</summary>
    public Event Step(double forward, double left, bool onRoad, bool touched, double dt, double worth = 1)
    {
        double v = Math.Sqrt(forward * forward + left * left);
        AngleDeg = v < 1 ? 0 : -Math.Atan2(left, forward) * 180 / Math.PI;
        double a = Math.Abs(AngleDeg);
        if (a > SpinDeg && v > 2 && Pending > 0) { Spins++; return Lose(); }
        if (!onRoad || touched)
        {
            if (Pending > 0) return Lose();
            Drifting = false;
            return Event.None;
        }
        Drifting = v > MinSpeedMs && a > (Drifting ? KeepDeg : StartDeg) && a <= SpinDeg;
        if (!Drifting)
        {
            _gap += dt;
            if (Pending <= 0 || _gap < PauseS) return Event.None;
            Banked += Value;
            BestDrift = Math.Max(BestDrift, Value);
            LongestS = Math.Max(LongestS, HeldS);
            Clear();
            return Event.Banked;
        }
        var e = Event.None;
        int side = Math.Sign(AngleDeg);
        if (_side != 0 && side != _side) { Switches++; e = Event.Switched; }
        _side = side;
        _gap = 0;
        HeldS += dt;
        BestAngleDeg = Math.Max(BestAngleDeg, a);
        Pending += 10 * Math.Min(a, FullDeg) / FullDeg * v * dt * worth;     // 100 points for a second at 45 degrees and 36 km/h
        return e;
    }

    /// <summary>End of the run: what is going on counts.</summary>
    public void Finish()
    {
        if (Pending > 0) { Banked += Value; BestDrift = Math.Max(BestDrift, Value); LongestS = Math.Max(LongestS, HeldS); }
        Clear();
    }

    private Event Lose() { LongestS = Math.Max(LongestS, HeldS); Clear(); return Event.Lost; }
    private void Clear() { Pending = 0; HeldS = 0; Switches = 0; _gap = 0; _side = 0; Drifting = false; }
}
