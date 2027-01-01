using System;
using Mx5.Sim.Road;

namespace Mx5.Sim.Model;

/// <summary>
/// The underside of the body touching the ground: points fixed to the body are pushed out of the ground, each with a rigid-body
/// impulse (no bounce, Coulomb friction) that takes away the closing velocity. The wheels carry the car as before; this only acts
/// where the ground rises between or ahead of them, e.g. the nose meeting a bank. Called after a tick, like the wall contact. ADR-079.
/// </summary>
public sealed class BodyGroundContact
{
    /// <summary>Depth left alone [m]: hidden by the grass, and it stops the contact from flickering.</summary>
    public const double Slop = 0.005;
    /// <summary>Share of the remaining depth taken out per tick; the whole depth at once would make the car jump.</summary>
    private const double Share = 0.25;

    private readonly Vec3[] _points;      // body frame, from the CG [m]
    private readonly int[] _hint;

    public BodyGroundContact(Vec3[] pointsB)
    {
        _points = pointsB;
        _hint = new int[pointsB.Length];
        Array.Fill(_hint, -1);
    }

    /// <summary>Hardest closing speed of the last pass [m/s], and the point it was at (body frame).</summary>
    public double HardestMs { get; private set; }
    public Vec3 HardestB { get; private set; }

    /// <summary>One pass over the points. Returns the greatest depth found below the ground [m], 0 if clear.</summary>
    public double Resolve(Vehicle car, double friction)
    {
        var s = car.State;
        double im = 1 / car.MassKg, deepest = 0;
        Mat3 inv = car.Spec.InertiaB.Inverse();
        HardestMs = 0;
        if (car.Ground is RoadSurface { Layered: true } && s.GroundHint[0] >= 0) Array.Fill(_hint, s.GroundHint[0]);      // over or under a bridge: the level the wheels are on
        for (int i = 0; i < _points.Length; i++)
        {
            Mat3 R = s.OrientationEB.ToMatrix();
            Vec3 r = R * _points[i], p = s.PositionE + r;
            var g = car.Ground.Sample(p.X, p.Y, ref _hint[i]);
            Vec3 n = g.Normal;
            double depth = (g.Height - p.Z) * n.Z;
            if (depth <= Slop) continue;
            deepest = Math.Max(deepest, depth);
            Mat3 Rt = R.Transposed();
            Vec3 Turn(Vec3 j) => inv * (Rt * r.Cross(j));                       // change of the body rates for impulse j
            double Inv(Vec3 a) => im + (R * Turn(a)).Cross(r).Dot(a);           // 1 / effective mass along a
            Vec3 v = s.VelocityE + R * s.AngularVelocityB.Cross(_points[i]);
            double vn = v.Dot(n);
            if (vn < 0)
            {
                if (-vn > HardestMs) { HardestMs = -vn; HardestB = _points[i]; }
                double jn = -vn / Inv(n);
                Vec3 j = n * jn, slide = v - n * vn;
                double vt = slide.Length;
                if (vt > 1e-6)
                {
                    Vec3 t = slide / vt;
                    j -= t * Math.Min(friction * jn, vt / Inv(t));
                }
                s.VelocityE += j * im;
                s.AngularVelocityB += Turn(j);
            }
            // Out of the ground by moving and turning the body, in the same proportion as a push there would.
            Vec3 push = n * (Share * (depth - Slop) / Inv(n));
            s.PositionE += push * im;
            s.OrientationEB = (s.OrientationEB * Quat.ExpPure(Turn(push) * 0.5)).Normalized();
        }
        return deepest;
    }
}
