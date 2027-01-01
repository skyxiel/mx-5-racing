using System;
using Godot;

namespace Mx5Racing;

/// <summary>What a gamepad needs from the physics: how much steering is useful, and what to feel. Reads only.</summary>
public partial class SimVehicleAdapter
{
    /// <summary>Full stick asks for this much more front slip than the tyre's peak: past the limit can be felt, but not by far.
    /// Comfort value (ASSUMPTION), not car data.</summary>
    private const double PadOverPeak = 1.25;
    /// <summary>A kart has no understeer to steer through: front and rear slip alike, so the corner's own angle is nearly all it
    /// needs, and more spins it. Shares found by trying speeds from 8 to 22 m/s in both karts (ADR-270, test Kart_TakesFullStick).</summary>
    private const double KartCorner = 0.7, KartOverPeak = 0.2;

    /// <summary>Share of full lock that full stick should give now, x = to the left, y = to the right (0 to 1).
    /// Road-wheel angle = the angle the corner needs at the tyres' grip (wheelbase · g · μ / v²) + the slip angle of peak grip.
    /// Where the front axle already travels sideways, that direction counts instead, so opposite lock is never short.</summary>
    public Vector2 PadSteerRange()
    {
        var v = Vehicle; var s = v.State; var sp = v.Spec; var d = v.Diag;
        var r = s.OrientationEB.ToMatrix().Transposed() * s.VelocityE;                                  // body frame, y left
        if (r.X < 3 || !double.IsFinite(r.X)) return Vector2.One;                                        // parking, reversing, spun round
        double slip = 0, mu = 0;
        for (int i = 0; i < 2; i++)
        {
            var ty = v.TyreAt(i).Spec;
            double scale = 1, grip = 1;
            if (v.Surfaces != null)
            {
                var sf = v.Surfaces.Table[d.SurfaceMain[i]].Tyre;
                scale = v.TyreAt(i).PeakSlipRatioOn(sf) / ty.SlipRatioAtPeak;
                grip = sf.MuScale;
            }
            slip += 0.5 * Math.Atan(Math.Tan(ty.SlipAngleAtPeakRad) * scale);
            mu += 0.5 * ty.MuY0 * grip;
        }
        bool kart = sp.SteerJackingArmM > 0;
        double corner = (kart ? KartCorner : 1) * Math.Atan(sp.WheelbaseM * 9.81 * mu / (r.X * r.X));
        double front = Math.Atan2(r.Y + s.AngularVelocityB.Z * sp.CgToFrontAxleM, r.X);                 // where the front axle goes, + left
        double Share(double side) => Math.Clamp(((kart ? KartOverPeak : PadOverPeak) * slip + Math.Max(corner, side * front)) / sp.RoadWheelLockRad, 0.02, 1);
        return new Vector2((float)Share(1), (float)Share(-1));
    }

    private const int KerbId = 2;                                                                       // see FieldSurfaceAt
    private Mx5.Sim.Vec3? _padV;                                                                        // null: nothing to compare with yet
    private int? _padGear;
    private double _padClock, _padKick;

    /// <summary>What the driver would feel, 0 to 1: x = heavy motor (bumps, kerbs, loose ground, hits), y = light motor (tyres
    /// past their grip, ABS, rev limiter, gear changes). Once per drawn frame. The amounts are chosen by feel (ASSUMPTION).</summary>
    public Vector2 PadRumble(double dt)
    {
        var v = Vehicle; var s = v.State; var d = v.Diag;
        if (dt <= 0) return Vector2.Zero;
        dt = Math.Min(dt, 0.1);
        double heavy = 0, light = 0, speed = s.VelocityE.Length;
        _padClock += dt;
        var at = _field != null ? WheelContacts() : null;                                                // only heightfields know kerbs
        for (int i = 0; i < 4; i++)
        {
            if (!d.Contact[i]) continue;
            var ty = v.TyreAt(i).Spec;
            double load = Math.Clamp(d.NormalLoad[i] / v.Spec.Corners[i].StaticLoadN, 0, 1);
            double loose = v.Surfaces == null ? 0 : v.Surfaces.Table[d.SurfaceMain[i]].Tyre.Looseness;
            heavy = Math.Max(heavy, Math.Clamp((Math.Abs(d.CompressionRate[i]) - 0.25) / 1.5, 0, 0.8));
            if (at != null && FieldSurfaceAt(at[i]) == KerbId) heavy = Math.Max(heavy, 0.45 * Math.Clamp(speed / 15, 0, 1));
            heavy = Math.Max(heavy, 0.22 * loose * Math.Clamp(speed / 20, 0, 1));
            double vx = v.ContactVx[i], roll = s.WheelSpin[i] * ty.RollingRadiusM, sx = roll - vx, sy = v.ContactVy[i];
            double slide = Math.Sqrt(sx * sx + sy * sy), along = Math.Max(Math.Max(Math.Abs(vx), Math.Abs(roll)), 1.0);
            if (!double.IsFinite(slide)) continue;
            double use = Math.Sqrt(Math.Pow(sx / along / ty.SlipRatioAtPeak, 2) + Math.Pow(sy / along / Math.Tan(ty.SlipAngleAtPeakRad), 2));
            // Starts as the tyre reaches its best grip, so the limit is felt before it is passed. Gravel and dirt always slide: less there.
            light = Math.Max(light, 0.55 * (1 - 0.7 * loose) * load * Math.Clamp((use - 0.9) / 1.1, 0, 1) * Math.Clamp(slide / 1.5, 0, 1));
            if (d.AbsLimited[i] && speed > 2) light = Math.Max(light, _padClock * 9 % 1 < 0.5 ? 0.5 : 0.1);
        }
        if (s.LimiterCut) light = Math.Max(light, 0.3);
        if (_padGear != null && s.Gear != _padGear) _padKick = 0.07;
        _padGear = s.Gear;
        if (_padKick > 0) { _padKick -= dt; light = Math.Max(light, 0.35); heavy = Math.Max(heavy, 0.2); }
        // A hit: the car's speed changes faster than any tyre could do it. A reset or teleport changes it at a standstill: not a hit.
        double jump = _padV is { } was ? (s.VelocityE - was).Length : 0;
        if (jump / dt > 40 && jump > 0.5 && speed > 0.2) { heavy = Math.Max(heavy, Math.Clamp(jump / 5, 0.3, 1)); light = Math.Max(light, 0.5 * heavy); }
        _padV = s.VelocityE;
        return new Vector2((float)heavy, (float)light);
    }
}
