using System;
using Mx5.Sim.Parameters;

namespace Mx5.Sim.Model;

/// <summary>
/// Front steering geometry (PHYSICS_MODEL §7.5, docs/research/steering_geometry.md). Pure functions.
/// Angles + = steer left (ISO). Sign of camber: setup sign c, top outward +.
/// </summary>
public static class SteeringGeometry
{
    /// <summary>|δ_ref| below this is treated as on centre: δ_i = δ_ref exactly (§7.5 limit of the Ackermann formula).</summary>
    public const double OnCentreRad = 1e-9;

    /// <summary>
    /// (δ_FL, δ_FR) from the reference angle with Ackermann fraction A: δ_i = δ_ref + A·(δ_Ack,i − δ_ref), with the 100 %
    /// angles from the turn centre on the rear-axle line, R = L / tan|δ_ref|: δ_in = atan(L / (R − t_k/2)),
    /// δ_out = atan(L / (R + t_k/2)). A = 0 (and on centre) returns δ_ref for both, exactly.
    /// </summary>
    public static (double Left, double Right) FrontAngles(double deltaRef, double ackermann, double wheelbaseM, double kingpinTrackM)
    {
        if (ackermann == 0 || Math.Abs(deltaRef) < OnCentreRad) return (deltaRef, deltaRef);
        double a = Math.Abs(deltaRef), L = wheelbaseM, h = 0.5 * kingpinTrackM;
        double R = L / Math.Tan(a);
        // Inner wheel: the turn centre may pass inside the kingpin (R < t_k/2) at very large lock; atan2 keeps it continuous.
        double dIn = Math.Atan2(L, R - h), dOut = Math.Atan2(L, R + h);
        double inner = a + ackermann * (dIn - a), outer = a + ackermann * (dOut - a);
        double s = Math.Sign(deltaRef);
        return deltaRef > 0 ? (s * inner, s * outer) : (s * outer, s * inner);
    }

    /// <summary>Inner-wheel angle magnitude for δ_ref (the left wheel in a left turn).</summary>
    public static double InnerAngle(double deltaRef, double ackermann, double wheelbaseM, double kingpinTrackM)
    {
        var (l, r) = FrontAngles(deltaRef, ackermann, wheelbaseM, kingpinTrackM);
        return Math.Abs(deltaRef >= 0 ? l : r);
    }

    /// <summary>
    /// The reference angle actually reached: the rack stops when the inner wheel reaches its lock (§7.5). The inner angle
    /// grows monotonically with |δ_ref| for A ≥ −1, so the stop is found by bisection. Returns δ_ref unchanged when the stop
    /// is not reached (or is not finite).
    /// </summary>
    public static double LimitReference(double deltaRef, double ackermann, double wheelbaseM, double kingpinTrackM, double innerLockRad)
    {
        if (!double.IsFinite(innerLockRad) || InnerAngle(deltaRef, ackermann, wheelbaseM, kingpinTrackM) <= innerLockRad) return deltaRef;
        double lo = 0, hi = Math.Abs(deltaRef);
        for (int k = 0; k < 64; k++)
        {
            double m = 0.5 * (lo + hi);
            if (InnerAngle(m, ackermann, wheelbaseM, kingpinTrackM) > innerLockRad) hi = m; else lo = m;
        }
        return Math.CopySign(lo, deltaRef);
    }

    /// <summary>Mechanical trail from caster ν, loaded radius R_l and caster offset e_c: t_m = R_l tan ν + e_c (steering_geometry.md §3.2).</summary>
    public static double MechanicalTrailM(double casterRad, double loadedRadiusM, double casterOffsetM = 0) =>
        loadedRadiusM * Math.Tan(casterRad) + casterOffsetM;

    /// <summary>Scrub radius from the steering-axis spindle offset d_wc at wheel-centre height and KPI σ: r_s = d_wc − R_l tan σ (§3.3).</summary>
    public static double ScrubRadiusM(double spindleOffsetM, double kpiRad, double loadedRadiusM) =>
        spindleOffsetM - loadedRadiusM * Math.Tan(kpiRad);

    /// <summary>A change of wheel offset ΔET moves the wheel plane inboard by ΔET: Δr_s = −ΔET, Δtrack = −2ΔET (§7.5).</summary>
    public static (double ScrubDeltaM, double TrackDeltaM) WheelOffsetChange(double deltaEtM) => (-deltaEtM, -2 * deltaEtM);

    /// <summary>
    /// Camber change with steer (small-angle oracle, §7.5), setup sign c (top outward +), side s = +1 right, −1 left:
    /// Δc = −s·sin ν·sin δ + sin σ·(1 − cos δ). A formula to check by: the model turns each front
    /// wheel about its steering axis (§7.20).
    /// </summary>
    public static double CamberWithSteerRad(double casterRad, double kpiRad, double deltaRad, int side) =>
        -side * Math.Sin(casterRad) * Math.Sin(deltaRad) + Math.Sin(kpiRad) * (1 - Math.Cos(deltaRad));

    /// <summary>Kerb-to-kerb style turning radius of the outer front wheel's contact point, no slip: R = L / sin δ_out.</summary>
    public static double OuterWheelTurningRadiusM(CarSpec sp, double deltaRef)
    {
        var (l, r) = FrontAngles(deltaRef, sp.AckermannFraction, sp.WheelbaseM, sp.KingpinTrackM);
        return sp.WheelbaseM / Math.Sin(Math.Abs(deltaRef >= 0 ? r : l));
    }
}
