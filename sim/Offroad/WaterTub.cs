using System;
using Mx5.Sim.Model;

namespace Mx5.Sim.Offroad;

/// <summary>
/// An open tub of water in the middle of the car, as a measure of how smoothly it is driven and sprung (ADR-210). The surface is one
/// swinging plane: it wants to stand across the pull the car feels, and overshoots, like the first wave in a tub. Where it stands
/// above the rim, water runs out. A game rule, not a fluid model: every number is ASSUMED.
/// </summary>
public sealed class WaterTub
{
    public const double FullL = 20;
    private const double HalfM = 0.20, DepthM = 0.125, RimM = 0.10;      // half the tub's width, water when full, rim above the full level
    private const double WaveHz = 1.35, Damping = 0.18;                     // the first wave of a tub 0.4 m wide
    private const double RunOut = 5;                                         // share of what stands above the rim that leaves per second

    private double _ax, _ay, _vx, _vy;                                       // slope of the surface, forwards and left, and its rate

    public double LeftL { get; private set; } = FullL;
    public double LostL => FullL - LeftL;
    public double SlopeX => _ax;
    public double SlopeY => _ay;

    public void Step(Vehicle car, double dt)
    {
        Vec3 pull = car.State.OrientationEB.ToMatrix().Transposed() * (car.Diag.AccelerationE + new Vec3(0, 0, 9.80665));
        Step(pull, dt);
    }

    /// <summary>pull: what a scale in the car would feel, body axes. [m/s²]</summary>
    public void Step(Vec3 pull, double dt)
    {
        double g = 9.80665, up = Math.Max(pull.Z, 0.15 * g), w = 2 * Math.PI * WaveHz * Math.Sqrt(up / g);
        double wantX = Math.Clamp(-pull.X / up, -2, 2), wantY = Math.Clamp(-pull.Y / up, -2, 2);
        _vx += (w * w * (wantX - _ax) - 2 * Damping * w * _vx) * dt;
        _vy += (w * w * (wantY - _ay) - 2 * Damping * w * _vy) * dt;
        _ax += _vx * dt; _ay += _vy * dt;
        double level = DepthM * LeftL / FullL;
        double over = level + HalfM * Math.Sqrt(_ax * _ax + _ay * _ay) - DepthM - RimM;
        // Thrown up when the car drops away from under it.
        if (pull.Z < 0.2 * g) over = Math.Max(over, 0.02 * (1 - pull.Z / (0.2 * g)));
        if (over > 0) LeftL = Math.Max(0, LeftL - FullL * Math.Min(over / DepthM, 1) * 0.5 * RunOut * dt * Math.Min(1, LeftL / FullL + 0.1));
    }
}
