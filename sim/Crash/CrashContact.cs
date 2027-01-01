using System;
using Mx5.Sim.Model;

namespace Mx5.Sim.Crash;

/// <summary>
/// A car meeting a wall, a tree or another car, with bodywork that gives way (ADR-190). Works once per tick on what a flat
/// contact test found: push direction n, overlap of the undamaged outlines, and the stretch over which they touch.
/// Light touches are a rigid impulse as before. Harder ones let the cars run into each other while the crush force
/// (A + B·C)·width slows them, until what is left of the closing speed is no more than the body can spring back from.
/// </summary>
public static class CrashContact
{
    /// <summary>Contact seen from one car: body-frame push direction and which stretches of which faces are loaded.</summary>
    private struct Side
    {
        public CrashDamage D;
        public double Nx, Ny;            // push on this car, body frame (x ahead, y left)
        public int FaceX, FaceY;
        public double MidX, MidY;        // where along the two faces
        public double Width;
        public double Depth;             // how far its outline is already in, along n
        public double Force;             // [N] now needed to push it further
        public double Spring;            // [J] it can take without a lasting dent
        public bool Full;                // crushed to the limit
    }

    /// <summary>A rectangle in plan (centre, unit axis, half length along it, half width), or a circle of radius Hl.</summary>
    public readonly record struct Solid(double X, double Y, double Ux, double Uy, double Hl, double Hw, bool Circle = false);

    /// <summary>A contact: n pushes the car away from the other thing.</summary>
    private struct Touch
    {
        public double Nx, Ny, Depth, X, Y;
        public Side Car, Other;
    }

    /// <summary>The undamaged outline of a car on the ground.</summary>
    private static Solid Outline(Vehicle v)
    {
        var d = v.Damage!;
        Vec3 f = v.State.OrientationEB.ToMatrix() * Vec3.UnitX, p = v.State.PositionE;
        double l = Math.Max(Math.Sqrt(f.X * f.X + f.Y * f.Y), 1e-6), hx = f.X / l, hy = f.Y / l;
        return new Solid(p.X + d.Ahead * hx, p.Y + d.Ahead * hy, hx, hy, d.HalfLen, d.HalfWid);
    }

    /// <summary>
    /// Separating directions, each judged with the bodywork as it is: a nose pushed in by half a metre still meets the tree in
    /// front of it, not beside it. other: the second car's damage, or null for something rigid.
    /// </summary>
    private static bool Find(in Solid car, CrashDamage d, in Solid b, CrashDamage? other, out Touch best)
    {
        best = new Touch { Depth = double.MaxValue };
        double dx = car.X - b.X, dy = car.Y - b.Y, reach = Math.Sqrt(car.Hl * car.Hl + car.Hw * car.Hw) + (b.Circle ? b.Hl : Math.Sqrt(b.Hl * b.Hl + b.Hw * b.Hw));
        if (dx * dx + dy * dy > reach * reach) return false;
        if (b.Circle)
        {
            double lx = -(dx * car.Ux + dy * car.Uy), ly = dx * car.Uy - dy * car.Ux;        // the circle's centre seen from the car
            double ex = Math.Clamp(lx, -car.Hl, car.Hl) - lx, ey = Math.Clamp(ly, -car.Hw, car.Hw) - ly, away = Math.Sqrt(ex * ex + ey * ey);
            if (away >= b.Hl) return false;
            if (away > 1e-6) return Try(car, d, b, null, (ex * car.Ux - ey * car.Uy) / away, (ex * car.Uy + ey * car.Ux) / away, b.Hl - away, ref best);
        }
        for (int k = 0; k < (b.Circle ? 2 : 4); k++)
        {
            ref readonly var r = ref k < 2 ? ref car : ref b;
            double nx = (k & 1) == 0 ? r.Ux : -r.Uy, ny = (k & 1) == 0 ? r.Uy : r.Ux, along = dx * nx + dy * ny;
            if (along < 0) { nx = -nx; ny = -ny; along = -along; }
            if (!Try(car, d, b, other, nx, ny, Half(car, nx, ny) + (b.Circle ? b.Hl : Half(b, nx, ny)) - along, ref best)) return false;
        }
        return true;
    }

    private static bool Try(in Solid car, CrashDamage d, in Solid b, CrashDamage? other, double nx, double ny, double overlap, ref Touch best)
    {
        if (overlap <= 0) return false;
        var ea = Edge(car, -nx, -ny);
        double mid = -b.X * ny + b.Y * nx, arc = Math.Max(Math.Sqrt(Near * (2 * b.Hl)), 0.1);
        var eb = b.Circle ? (From: mid - arc, To: mid + arc, Reach: b.X * nx + b.Y * ny + b.Hl) : Edge(b, nx, ny);
        // The car's stretch is measured along the opposite tangent.
        double a0 = -ea.To, a1 = -ea.From, lo = Math.Max(a0, eb.From), hi = Math.Min(a1, eb.To);
        double t = lo <= hi ? (lo + hi) / 2 : a1 - a0 < eb.To - eb.From ? (a0 + a1) / 2 : (eb.From + eb.To) / 2;
        var c = new Touch { Nx = nx, Ny = ny, X = nx * eb.Reach - ny * t, Y = ny * eb.Reach + nx * t };
        double width = Math.Max(hi - lo, LeastWidth);
        c.Car = Look(car, d, nx, ny, c.X, c.Y, width);
        c.Depth = overlap - c.Car.Depth;
        if (other != null) { c.Other = Look(b, other, -nx, -ny, c.X, c.Y, width); c.Depth -= c.Other.Depth; }
        if (c.Depth <= 0) return false;
        if (c.Depth < best.Depth) best = c;
        return true;
    }

    /// <summary>Against something that does not move. True while they touch.</summary>
    public static bool Wall(Vehicle car, in Solid thing, double e, double mu, out double closing)
    {
        closing = 0;
        var s = car.State;
        var D = car.Damage!;
        if (!Find(Outline(car), D, thing, null, out var c)) return false;
        double depth = c.Depth;
        Mat3 R = s.OrientationEB.ToMatrix();
        Vec3 n = new(c.Nx, c.Ny, 0), r = Arm(car, R, c.X, c.Y);
        Mat3 inv = R * car.Spec.InertiaB.Inverse() * R.Transposed();
        Vec3 v = s.VelocityE + (R * s.AngularVelocityB).Cross(r);
        double vn = v.Dot(n), im = 1 / car.MassKg;
        double k = im + (inv * r.Cross(n)).Cross(r).Dot(n);
        if (vn < (D.Sprung ? D.Data.ReboundMs : 0))
        {
            closing = Math.Max(-vn, 0);
            D.Struck(closing, R.Transposed() * r);
            double jn;
            if (vn < 0 && 0.5 * vn * vn / k > c.Car.Spring && !c.Car.Full)
            {
                jn = Math.Min(c.Car.Force * car.TickDtS, -vn / k);
                Crumple(c.Car, c.Car.Depth + depth);
                depth = 0;
            }
            else
            {
                // The last of a crash is taken up springily over a few ticks, not in one blow, and then the car parts at the
                // speed measured in crash tests. A light touch bounces by e.
                bool sprung = D.Sprung;
                double most = Springy * c.Car.Force * car.TickDtS;
                jn = (sprung ? D.Data.ReboundMs - vn : -(1 + e) * vn) / k;
                if (sprung && !c.Car.Full && jn > most) { jn = most; depth = 0; } else D.Sprung = false;
            }
            Vec3 j = n * jn, slide = v - n * vn;
            double vt = slide.Length;
            if (vt > 1e-6)
            {
                Vec3 t = slide / vt;
                j -= t * Math.Min(mu * jn, vt / (im + (inv * r.Cross(t)).Cross(r).Dot(t)));
            }
            Push(s, R, inv, r, j, im);
        }
        if (depth > 0) s.PositionE += n * depth;
        return true;
    }

    /// <summary>Two cars; (nx, ny) points from a to b.</summary>
    public static bool Cars(Vehicle a, Vehicle b, double e, double mu, out double closing, out double nx, out double ny)
    {
        closing = nx = ny = 0;
        var sa = a.State; var sb = b.State;
        CrashDamage Da = a.Damage!, Db = b.Damage!;
        if (!Find(Outline(b), Db, Outline(a), Da, out var c)) return false;
        nx = c.Nx; ny = c.Ny;
        double depth = c.Depth;
        ref readonly var la = ref c.Other; ref readonly var lb = ref c.Car;
        Mat3 Ra = sa.OrientationEB.ToMatrix(), Rb = sb.OrientationEB.ToMatrix();
        Vec3 n = new(nx, ny, 0), qa = Arm(a, Ra, c.X, c.Y), qb = Arm(b, Rb, c.X, c.Y);
        Mat3 ia = Ra * a.Spec.InertiaB.Inverse() * Ra.Transposed(), ib = Rb * b.Spec.InertiaB.Inverse() * Rb.Transposed();
        double ma = 1 / a.MassKg, mb = 1 / b.MassKg;
        double Inv(Vec3 t) => ma + mb + (ia * qa.Cross(t)).Cross(qa).Dot(t) + (ib * qb.Cross(t)).Cross(qb).Dot(t);
        Vec3 v = sb.VelocityE + (Rb * sb.AngularVelocityB).Cross(qb) - sa.VelocityE - (Ra * sa.AngularVelocityB).Cross(qa);
        double vn = v.Dot(n);
        if (vn < (Da.Sprung && Db.Sprung ? Da.Data.ReboundMs : 0))
        {
            closing = Math.Max(-vn, 0);
            Da.Struck(closing, Ra.Transposed() * qa);
            Db.Struck(closing, Rb.Transposed() * qb);
            double k = Inv(n), jn;
            if (vn < 0 && 0.5 * vn * vn / k > la.Spring + lb.Spring && !(la.Full && lb.Full))
            {
                jn = Math.Min(Math.Min(la.Full ? double.MaxValue : la.Force, lb.Full ? double.MaxValue : lb.Force) * a.TickDtS, -vn / k);
                // The weaker of the two gives way more.
                double share = la.Full ? 0 : lb.Full ? 1 : lb.Force / (la.Force + lb.Force);
                Crumple(la, la.Depth + depth * share);
                Crumple(lb, lb.Depth + depth * (1 - share));
                depth = 0;
            }
            else
            {
                bool sprung = Da.Sprung && Db.Sprung;
                double most = Springy * Math.Min(la.Force, lb.Force) * a.TickDtS;
                jn = (sprung ? Da.Data.ReboundMs - vn : -(1 + e) * vn) / k;
                if (sprung && !la.Full && !lb.Full && jn > most) { jn = most; depth = 0; } else Da.Sprung = Db.Sprung = false;
            }
            Vec3 j = n * jn, slide = v - n * vn;
            double vt = slide.Length;
            if (vt > 1e-6) { Vec3 t = slide / vt; j -= t * Math.Min(mu * jn, vt / Inv(t)); }
            Push(sa, Ra, ia, qa, -j, ma);
            Push(sb, Rb, ib, qb, j, mb);
        }
        if (depth > 0)
        {
            sa.PositionE -= n * (depth * ma / (ma + mb));
            sb.PositionE += n * (depth * mb / (ma + mb));
        }
        return true;
    }

    /// <summary>From the CG to the contact. Lying on its side or roof, a car is pushed at the height of its CG.</summary>
    private static Vec3 Arm(Vehicle car, Mat3 R, double px, double py)
    {
        var s = car.State;
        double up = R.M22 > 0.7 ? car.Damage!.Data.ContactHeightM - car.Spec.CgHeightM : 0;
        return new Vec3(px - s.PositionE.X, py - s.PositionE.Y, up);
    }

    private static void Push(VehicleState s, Mat3 R, Mat3 inv, Vec3 r, Vec3 j, double im)
    {
        s.VelocityE += j * im;
        s.AngularVelocityB += R.Transposed() * (inv * r.Cross(j));
    }

    private static Side Look(in Solid car, CrashDamage d, double nx, double ny, double px, double py, double width)
    {
        double dx = px - car.X, dy = py - car.Y;
        var o = new Side
        {
            D = d, Nx = nx * car.Ux + ny * car.Uy, Ny = -nx * car.Uy + ny * car.Ux, Width = width,
            MidX = Math.Clamp(dx * car.Ux + dy * car.Uy, -d.HalfLen, d.HalfLen), MidY = Math.Clamp(-dx * car.Uy + dy * car.Ux, -d.HalfWid, d.HalfWid),
        };
        o.FaceX = o.Nx < 0 ? CrashDamage.Front : CrashDamage.Rear;          // pushed backwards: struck in front
        o.FaceY = o.Ny < 0 ? CrashDamage.Left : CrashDamage.Right;
        double Face(int face, double share, double mid, ref Side to)
        {
            bool full = true;
            if (share < 0.05) return 0;
            double least = double.MaxValue, str = d.Strength(face);
            for (int p = 0; p < 3; p++)
            {
                double w = d.Covered(face, p, mid, width);
                if (w < 0.02) continue;
                double c = d.Crush[3 * face + p];
                least = Math.Min(least, c);
                to.Force += share * share * str * (d.Data.A + d.Data.B * c) * w;
                to.Spring += share * share * str * d.Data.A * d.Data.A / (2 * d.Data.B) * w;
                full &= c >= d.MaxM(face) - 1e-3;
            }
            if (share > 0.7) to.Full = full;                     // the face that takes most of it decides
            return least == double.MaxValue ? 0 : least * share;
        }
        o.Depth = Face(o.FaceX, Math.Abs(o.Nx), o.MidY, ref o) + Face(o.FaceY, Math.Abs(o.Ny), o.MidX, ref o);
        return o;
    }

    /// <summary>The pieces that were touching now lie this deep along n.</summary>
    private static void Crumple(in Side s, double depth)
    {
        if (s.Full) return;
        for (int p = 0; p < 3; p++)
        {
            if (Math.Abs(s.Nx) >= 0.05 && s.D.Covered(s.FaceX, p, s.MidY, s.Width) >= 0.02) s.D.Press(s.FaceX, p, depth * Math.Abs(s.Nx));
            if (Math.Abs(s.Ny) >= 0.05 && s.D.Covered(s.FaceY, p, s.MidX, s.Width) >= 0.02) s.D.Press(s.FaceY, p, depth * Math.Abs(s.Ny));
        }
    }

    // ------------------------------------------------------------------ where they touch --

    /// <summary>How near to the foremost corner a part of an edge has to be to count as touching. [m]</summary>
    private const double Near = 0.10;
    /// <summary>Bodywork spreads a pointed load over at least this much. [m]</summary>
    private const double LeastWidth = 0.45;
    /// <summary>Most the body pushes back while it springs, against the force that crushes it.</summary>
    private const double Springy = 2.0;

    private static double Half(in Solid r, double nx, double ny) => r.Hl * Math.Abs(r.Ux * nx + r.Uy * ny) + r.Hw * Math.Abs(-r.Uy * nx + r.Ux * ny);

    /// <summary>Stretch along the tangent (−ny, nx) of the side of a rectangle that faces n, and how far that side reaches along n.</summary>
    private static (double From, double To, double Reach) Edge(in Solid r, double nx, double ny)
    {
        double f = r.Ux * nx + r.Uy * ny, l = -r.Uy * nx + r.Ux * ny, sf = f < 0 ? -1 : 1, sl = l < 0 ? -1 : 1;
        // From the foremost corner along the edge that falls away least, as far as it stays near.
        bool across = Math.Abs(l) < Math.Abs(f);
        double fall = 2 * (across ? r.Hw * Math.Abs(l) : r.Hl * Math.Abs(f)), part = fall <= Near ? 1 : Near / fall;
        double ax = sf * r.Hl, ay = sl * r.Hw, bx = across ? ax : ax * (1 - 2 * part), by = across ? ay * (1 - 2 * part) : ay;
        double tx = -ny * r.Ux + nx * r.Uy, ty = ny * r.Uy + nx * r.Ux, t0 = -ny * r.X + nx * r.Y;      // tangent along the car's two axes
        double ta = t0 + ax * tx + ay * ty, tb = t0 + bx * tx + by * ty;
        return (Math.Min(ta, tb), Math.Max(ta, tb), r.X * nx + r.Y * ny + Half(r, nx, ny));
    }
}
