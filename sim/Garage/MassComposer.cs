using System;
using System.Collections.Generic;
using System.Linq;
using Mx5.Sim.Parameters;

namespace Mx5.Sim.Garage;

/// <summary>
/// L4 of the modification pipeline (PHYSICS_MODEL §7.1, MODIFICATION_ARCHITECTURE §4.3): composes mass, CG and the
/// inertia tensor about the CG from the base car (one item) and the components' mass items by the parallel-axis theorem.
/// Pure function. Frame V: origin on the ground at design ride height under the front axle, x forward, y left, z up;
/// the base CG is at (−a, y_cg, h).
/// <code>
/// M = m0 + Σ m_k;  r_cg = (m0 r0 + Σ m_k r_k) / M;  I_cg = Σ_j [ I_j + m_j (|d_j|² E − d_j d_jᵀ) ],  d_j = r_j − r_cg
/// </code>
/// Items with an UNKNOWN position are placed at the composed CG (§4.6): they add mass only. Refusals (never clamps):
/// M ≤ 0, I not symmetric positive-definite or failing the triangle inequalities, CG outside the wheelbase or track.
/// </summary>
public static class MassComposer
{
    /// <summary>Composes <paramref name="items"/> onto <paramref name="baseMass"/>. Throws <see cref="FormatException"/> with one sentence per refusal.</summary>
    public static MassProperties Compose(MassProperties baseMass, double wheelbaseM, double trackFrontM, double trackRearM, IEnumerable<MassItem> items)
    {
        var list = items.ToList();
        var r0 = new Vec3(-baseMass.CgToFrontAxleM, baseMass.CgLateralOffsetM, baseMass.CgHeightM);
        double m = baseMass.MassKg;
        var mr = r0 * baseMass.MassKg;
        foreach (var it in list.Where(i => i.PositionV.HasValue))
        {
            m += it.MassKg;
            mr += it.PositionV!.Value * it.MassKg;
        }
        if (!(m > 0)) throw new FormatException($"Composed mass {m:F2} kg is not positive.");
        var r = mr / m;
        var inertia = baseMass.InertiaCg + ParallelAxis(baseMass.MassKg, r0 - r);
        foreach (var it in list.Where(i => i.PositionV.HasValue))
            inertia += ParallelAxis(it.MassKg, it.PositionV!.Value - r);
        foreach (var it in list.Where(i => !i.PositionV.HasValue))
            m += it.MassKg; // placed at the composed CG: no CG or inertia change (§4.6)

        var result = new MassProperties(m, -r.X, r.Y, r.Z, inertia);
        var errors = Check(result, wheelbaseM, trackFrontM, trackRearM);
        if (errors.Count > 0) throw new FormatException(string.Join(" ", errors));
        return result;
    }

    /// <summary>m (|d|² E − d dᵀ): the inertia of a point mass m at offset d about the origin of d.</summary>
    public static Mat3 ParallelAxis(double m, Vec3 d)
    {
        double dd = d.Dot(d);
        return new Mat3(
            m * (dd - d.X * d.X), -m * d.X * d.Y, -m * d.X * d.Z,
            -m * d.Y * d.X, m * (dd - d.Y * d.Y), -m * d.Y * d.Z,
            -m * d.Z * d.X, -m * d.Z * d.Y, m * (dd - d.Z * d.Z));
    }

    /// <summary>The §4.3 refusal checks; empty when the mass properties are physical.</summary>
    public static List<string> Check(MassProperties p, double wheelbaseM, double trackFrontM, double trackRearM)
    {
        var e = new List<string>();
        if (!(p.MassKg > 0)) e.Add($"Composed mass {p.MassKg:F2} kg is not positive.");
        var I = p.InertiaCg;
        double tol = 1e-9 * Math.Max(1.0, Math.Abs(I.M00) + Math.Abs(I.M11) + Math.Abs(I.M22));
        if (Math.Abs(I.M01 - I.M10) > tol || Math.Abs(I.M02 - I.M20) > tol || Math.Abs(I.M12 - I.M21) > tol)
            e.Add("Composed inertia tensor is not symmetric.");
        double m1 = I.M00, m2 = I.M00 * I.M11 - I.M01 * I.M10, m3 = I.Determinant();
        if (!(m1 > 0 && m2 > 0 && m3 > 0)) e.Add("Composed inertia tensor is not positive-definite.");
        if (I.M00 + I.M11 < I.M22 - tol || I.M11 + I.M22 < I.M00 - tol || I.M22 + I.M00 < I.M11 - tol)
            e.Add("Composed inertia fails the triangle inequalities (Ixx + Iyy >= Izz etc.).");
        if (!(p.CgToFrontAxleM > 0 && p.CgToFrontAxleM < wheelbaseM))
            e.Add($"Composed CG is {p.CgToFrontAxleM:F3} m behind the front axle: outside the wheelbase {wheelbaseM:F3} m.");
        if (!(Math.Abs(p.CgLateralOffsetM) < 0.5 * Math.Min(trackFrontM, trackRearM)))
            e.Add($"Composed CG lateral offset {p.CgLateralOffsetM:F3} m is outside the track.");
        return e;
    }
}
