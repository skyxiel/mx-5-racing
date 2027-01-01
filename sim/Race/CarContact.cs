using System;
using Mx5.Sim.Crash;
using Mx5.Sim.Model;

namespace Mx5.Sim.Race;

/// <summary>
/// Two cars touching: rectangles in plan view, pushed apart along the shallowest overlap, and one impulse with restitution and
/// friction on both (mass and yaw inertia of each). Heights are ignored apart from a bridge's worth of difference. ADR-062.
/// </summary>
public static class CarContact
{
    public static bool Resolve(Vehicle a, Vehicle b, in Rival ra, in Rival rb, double e, double mu, out double closing) =>
        Resolve(a, b, ra, rb, e, mu, out closing, out _, out _);

    /// <summary>(nx, ny): the push direction, from a to b.</summary>
    public static bool Resolve(Vehicle a, Vehicle b, in Rival ra, in Rival rb, double e, double mu, out double closing, out double nx, out double ny)
    {
        closing = nx = ny = 0;
        double dx = rb.X - ra.X, dy = rb.Y - ra.Y, reach = ra.HalfLen + rb.HalfLen + ra.HalfWid;
        if (dx * dx + dy * dy > reach * reach || Math.Abs(a.State.PositionE.Z - b.State.PositionE.Z) > 2) return false;
        if (a.Damage != null && b.Damage != null) return CrashContact.Cars(a, b, e, mu, out closing, out nx, out ny);
        // Separating axis test on the four face directions; n points from a to b.
        double best = double.MaxValue;
        for (int k = 0; k < 4; k++)
        {
            ref readonly var r = ref k < 2 ? ref ra : ref rb;
            double ax = (k & 1) == 0 ? r.Hx : -r.Hy, ay = (k & 1) == 0 ? r.Hy : r.Hx;
            double d = dx * ax + dy * ay;
            double depth = Half(ra, ax, ay) + Half(rb, ax, ay) - Math.Abs(d);
            if (depth <= 0) return false;
            if (depth < best) { best = depth; double s = d < 0 ? -1 : 1; nx = ax * s; ny = ay * s; }
        }
        // Where they touch: midway between each car's furthest corner towards the other.
        var (pax, pay) = Corner(ra, nx, ny);
        var (pbx, pby) = Corner(rb, -nx, -ny);
        double px = (pax + pbx) / 2, py = (pay + pby) / 2;
        double ma = a.MassKg, mb = b.MassKg, share = mb / (ma + mb);
        var sa = a.State; var sb = b.State;
        sa.PositionE = new Vec3(sa.PositionE.X - nx * best * share, sa.PositionE.Y - ny * best * share, sa.PositionE.Z);
        sb.PositionE = new Vec3(sb.PositionE.X + nx * best * (1 - share), sb.PositionE.Y + ny * best * (1 - share), sb.PositionE.Z);
        Mat3 Ra = sa.OrientationEB.ToMatrix(), Rb = sb.OrientationEB.ToMatrix();
        double wa = (Ra * sa.AngularVelocityB).Z, wb = (Rb * sb.AngularVelocityB).Z;
        double ax1 = px - ra.X, ay1 = py - ra.Y, bx1 = px - rb.X, by1 = py - rb.Y;
        double vx = sb.VelocityE.X - wb * by1 - sa.VelocityE.X + wa * ay1, vy = sb.VelocityE.Y + wb * bx1 - sa.VelocityE.Y - wa * ax1;
        double vn = vx * nx + vy * ny;
        if (vn >= 0) return true;
        closing = -vn;
        double ia = a.Spec.InertiaB.M22, ib = b.Spec.InertiaB.M22;
        double Inv(double tx, double ty)
        {
            double qa = ax1 * ty - ay1 * tx, qb = bx1 * ty - by1 * tx;
            return 1 / ma + 1 / mb + qa * qa / ia + qb * qb / ib;
        }
        double jn = -(1 + e) * vn / Inv(nx, ny), jx = jn * nx, jy = jn * ny;
        double sx = vx - vn * nx, sy = vy - vn * ny, vt = Math.Sqrt(sx * sx + sy * sy);
        if (vt > 1e-6)
        {
            sx /= vt; sy /= vt;
            double jt = Math.Min(mu * jn, vt / Inv(sx, sy));
            jx -= jt * sx; jy -= jt * sy;
        }
        Push(sa, Ra, -jx, -jy, ax1, ay1, ma, ia);
        Push(sb, Rb, jx, jy, bx1, by1, mb, ib);
        return true;
    }

    private static void Push(VehicleState s, Mat3 r, double jx, double jy, double ax, double ay, double m, double izz)
    {
        s.VelocityE = new Vec3(s.VelocityE.X + jx / m, s.VelocityE.Y + jy / m, s.VelocityE.Z);
        s.AngularVelocityB += r.Transposed() * new Vec3(0, 0, (ax * jy - ay * jx) / izz);
    }

    private static double Half(in Rival r, double ax, double ay) =>
        r.HalfLen * Math.Abs(r.Hx * ax + r.Hy * ay) + r.HalfWid * Math.Abs(-r.Hy * ax + r.Hx * ay);

    private static (double, double) Corner(in Rival r, double nx, double ny)
    {
        double f = r.Hx * nx + r.Hy * ny, l = -r.Hy * nx + r.Hx * ny;
        // A face nearly square to the push has no single corner: use its middle.
        double a = Math.Clamp(f * 8, -1, 1) * r.HalfLen, b = Math.Clamp(l * 8, -1, 1) * r.HalfWid;
        return (r.X + r.Hx * a - r.Hy * b, r.Y + r.Hy * a + r.Hx * b);
    }
}
