using System;
using System.IO;

namespace Mx5.Sim.Parameters;

/// <summary>One corner element (PHYSICS_MODEL §4.3 parameters), wheel-referred, SI.</summary>
public sealed record CornerSpec
{
    /// <summary>Corner point r_i in the body frame (ground level at design ride height). [m]</summary>
    public Vec3 PositionB { get; init; }
    /// <summary>Main wheel rate k_w = k_spring * MR^2, of the suspension alone (the tyre's spring comes in series with it, §7.16). [N/m]</summary>
    public double WheelRateNPerM { get; init; }
    /// <summary>Compression at which the bump stop starts (delta_0 + gap). [m]</summary>
    public double BumpStopStartM { get; init; }
    /// <summary>Bump stop rate, linear. [N/m]</summary>
    public double BumpStopRateNPerM { get; init; }
    /// <summary>Compression and extension damping, wheel-referred. [N s/m]</summary>
    public double DampingBumpNsPerM { get; init; }
    public double DampingReboundNsPerM { get; init; }
    /// <summary>Bilinear damper (PHYSICS_MODEL §7.8): slope beyond the knee, wheel-referred. Not used while the knee is infinite. [N s/m]</summary>
    public double DampingBumpHighNsPerM { get; init; }
    public double DampingReboundHighNsPerM { get; init; }
    /// <summary>Knee speeds, wheel-referred. Infinite (default) = the linear damper, bitwise. [m/s]</summary>
    public double DamperKneeBumpMs { get; init; } = double.PositiveInfinity;
    public double DamperKneeReboundMs { get; init; } = double.PositiveInfinity;
    /// <summary>Compression at the design pose, delta_0 (derived so that f_k(delta_0) = static load). [m]</summary>
    public double DesignCompressionM { get; init; }
    /// <summary>How far a wheel with its own mass can hang down from where it stands at rest (§7.20). Infinite (default) = not known: it hangs where its spring is free. [m]</summary>
    public double DroopFromRestM { get; init; } = double.PositiveInfinity;
    /// <summary>Rate of the stop there, at the wheel. [N/m]</summary>
    public double DroopStopRateNPerM { get; init; }
    /// <summary>Static corner load from m, a, b and lateral CG offset. [N]</summary>
    public double StaticLoadN { get; init; }

    /// <summary>Corner spring force f_k(delta): piecewise linear, continuous, 0 for delta &lt;= 0. [N]</summary>
    public double SpringForce(double compressionM)
    {
        if (compressionM <= 0) return 0;
        double f = WheelRateNPerM * compressionM;
        if (compressionM > BumpStopStartM) f += BumpStopRateNPerM * (compressionM - BumpStopStartM);
        return f;
    }

    /// <summary>Damper force at compression rate v (> 0 in bump): c1 v up to the knee, then slope c2, continuous. [N]</summary>
    public double DamperForce(double v)
    {
        bool bump = v > 0;
        double c1 = bump ? DampingBumpNsPerM : DampingReboundNsPerM;
        double knee = bump ? DamperKneeBumpMs : DamperKneeReboundMs;
        double s = Math.Abs(v);
        if (s <= knee) return c1 * v;
        double c2 = bump ? DampingBumpHighNsPerM : DampingReboundHighNsPerM;
        return Math.Sign(v) * (c1 * knee + c2 * (s - knee));
    }

    /// <summary>
    /// Force of the spring and both stops on a wheel with its own mass (§7.16) that has moved up by <paramref name="travelM"/> from rest,
    /// where the spring is pressed in by <paramref name="atRestM"/>. The bump stop starts at the same travel as in <see cref="SpringForce"/>.
    /// The wheel hangs on a droop stop, so the force turns negative there. Where that stop is not known it is as stiff as the bump stop and
    /// starts where the spring would be free. [N]
    /// </summary>
    public double HangingForce(double travelM, double atRestM)
    {
        double x = atRestM + travelM, over = travelM - (BumpStopStartM - DesignCompressionM), below = travelM + DroopFromRestM;
        if (below < 0) return Math.Max(0, WheelRateNPerM * x) + DroopStopRateNPerM * below;
        if (x < 0) return double.IsFinite(DroopFromRestM) ? 0 : BumpStopRateNPerM * x;
        return over > 0 ? WheelRateNPerM * x + BumpStopRateNPerM * over : WheelRateNPerM * x;
    }

    /// <summary>Stored energy of <see cref="HangingForce"/>. [J]</summary>
    public double HangingEnergy(double travelM, double atRestM)
    {
        double x = atRestM + travelM, over = Math.Max(0, travelM - (BumpStopStartM - DesignCompressionM)), below = Math.Min(0, travelM + DroopFromRestM);
        double free = double.IsFinite(DroopFromRestM) ? 0 : BumpStopRateNPerM;
        return 0.5 * (x < 0 ? free : WheelRateNPerM) * x * x + 0.5 * BumpStopRateNPerM * over * over + 0.5 * DroopStopRateNPerM * below * below;
    }

    /// <summary>Stored energy of f_k from 0 to delta (for energy tests). [J]</summary>
    public double SpringEnergy(double compressionM)
    {
        if (compressionM <= 0) return 0;
        double e = 0.5 * WheelRateNPerM * compressionM * compressionM;
        if (compressionM > BumpStopStartM)
        {
            double d = compressionM - BumpStopStartM;
            e += 0.5 * BumpStopRateNPerM * d * d;
        }
        return e;
    }
}

public sealed partial record CarSpec
{
    /// <summary>Wheel-referred anti-roll bar rates k_ARB (A_L = k (delta_L - delta_R)). [N/m]</summary>
    public double ArbFrontNPerM { get; init; }
    public double ArbRearNPerM { get; init; }
    public CornerSpec[] Corners { get; init; } = [];
    /// <summary>Static toe per wheel FL FR RL RR, setup sign + = toe-in (PHYSICS_MODEL §7.4). [rad]</summary>
    public double[] ToeRad { get; init; } = [0, 0, 0, 0];
    /// <summary>Static camber per wheel FL FR RL RR, setup sign c (top outward +, §1.4): at rest, wheels straight. Acts only through the tyre camber coefficients. [rad]</summary>
    public double[] StaticCamberRad { get; init; } = [0, 0, 0, 0];
    /// <summary>How the suspension leads the wheels as they go up and down (PHYSICS_MODEL §7.20). Null = not known: straight up and down.</summary>
    public WheelMovement? Movement { get; init; }
    /// <summary>Mass that moves with each wheel, FL FR RL RR, part of <see cref="MassKg"/> (PM §7.16). Empty = not known. [kg]</summary>
    public double[] UnsprungMassKg { get; init; } = [];
    /// <summary>Everything the model with wheel mass needs is known: what moves with each wheel, and the vertical stiffness of the tyres.</summary>
    public bool HasWheelMass => UnsprungMassKg.Length == 4 && Tyre.VerticalStiffnessNPerM > 0 && TyreAt(2).VerticalStiffnessNPerM > 0;
}

public static partial class CarSpecAssembler
{
    /// <summary>Corners, anti-roll bars and wheel alignment. Needs the mass, its position and the tracks in <paramref name="car"/>.</summary>
    /// <param name="L">Wheelbase as given. [m]</param>
    /// <param name="yCg">CG beside the middle line, + = left. [m]</param>
    private static CarSpec AddSuspension(CarSpec car, ParameterDatabase p, double L, double yCg)
    {
        double g = Units.StandardGravity, m = car.MassKg, a = car.CgToFrontAxleM, b = car.CgToRearAxleM, h = car.CgHeightM;
        double tf = car.TrackFrontM, tr = car.TrackRearM;
        double kSpringF = p.Scalar("suspension.spring_rate_front");
        double kSpringR = p.Scalar("suspension.spring_rate_rear");
        double mrF = p.Scalar("suspension.motion_ratio_front");
        double mrR = p.Scalar("suspension.motion_ratio_rear");
        double arbF = p.Scalar("suspension.arb_front_stiffness");
        double arbR = p.Scalar("suspension.arb_rear_stiffness");
        double bsGap = p.Scalar("suspension.bump_stop_gap_from_static");
        double bsFactor = p.Scalar("suspension.bump_stop_rate_factor");
        // Per-axle linear damping ratios (ADR-032, from the Penske typical curves RR-097).
        double zetaBumpF = p.Scalar("suspension.damping_ratio_bump_front");
        double zetaRebF = p.Scalar("suspension.damping_ratio_rebound_front");
        double zetaBumpR = p.Scalar("suspension.damping_ratio_bump_rear");
        double zetaRebR = p.Scalar("suspension.damping_ratio_rebound_rear");

        // Digressive dampers (PM §7.8, ADR-250): knee speed at the wheel and the slope beyond it. Absent = straight line.
        double kneeF = Optional(p, "suspension.damper_knee_speed_front", double.PositiveInfinity), kneeR = Optional(p, "suspension.damper_knee_speed_rear", double.PositiveInfinity);
        double highF = Optional(p, "suspension.damper_high_speed_ratio_front", 1), highR = Optional(p, "suspension.damper_high_speed_ratio_rear", 1);

        // Absent = no camber (PM §7).
        double camberF = Optional(p, "suspension.static_camber_front", 0);
        double camberR = Optional(p, "suspension.static_camber_rear", 0);
        // How the wheels move in the body, and how far they can hang down (PM §7.20). Absent = straight up and down, to where the spring is free.
        var movement = !p.Contains("suspension.geometry") ? null : WheelMovement.Load(
            ParameterDatabase.FindRepoFile(p.Text("suspension.geometry"), Path.GetDirectoryName(Path.GetFullPath(p.SourcePath))), p.Text("suspension.geometry_case"),
            p.Scalar("suspension.rest_height_front"), p.Scalar("suspension.rest_height_rear"));
        double droopF = Optional(p, "suspension.droop_from_rest_front", double.PositiveInfinity), droopR = Optional(p, "suspension.droop_from_rest_rear", double.PositiveInfinity);
        double droopRate = double.IsFinite(droopF) || double.IsFinite(droopR) ? p.Scalar("suspension.droop_stop_rate") : 0;
        double unsprungF = Optional(p, "dimensions_mass.unsprung_mass_front", double.NaN);
        double unsprungR = Optional(p, "dimensions_mass.unsprung_mass_rear", double.NaN);

        // Static toe per tyre in mm across the measuring diameter (PM §7.4, KL-049). Absent = straight wheels.
        double toeF = Optional(p, "suspension.toe_front", 0), toeR = Optional(p, "suspension.toe_rear", 0);
        double toeD = toeF != 0 || toeR != 0 ? p.Scalar("suspension.toe_measurement_diameter") : 1;

        double mg = m * g;
        double frontAxle = mg * b / L, rearAxle = mg * a / L;
        double leftShareF = 0.5 + yCg / tf, leftShareR = 0.5 + yCg / tr;
        double[] staticLoad = [frontAxle * leftShareF, frontAxle * (1 - leftShareF), rearAxle * leftShareR, rearAxle * (1 - leftShareR)];
        double kwF = kSpringF * mrF * mrF, kwR = kSpringR * mrR * mrR; // suspension.md §3.2: k_w = k_s MR^2
        var corners = new CornerSpec[4];
        for (int i = 0; i < 4; i++)
        {
            bool front = i < 2, left = i % 2 == 0;
            double t = front ? tf : tr;
            double kw = front ? kwF : kwR;
            double d0 = staticLoad[i] / kw;
            double mc = staticLoad[i] / g;
            double cCrit = 2.0 * Math.Sqrt(kw * mc); // suspension.md §8.3
            corners[i] = new CornerSpec
            {
                PositionB = new Vec3(front ? a : -b, (left ? 0.5 * t : -0.5 * t) - yCg, -h),
                WheelRateNPerM = kw,
                BumpStopStartM = d0 + bsGap,
                BumpStopRateNPerM = bsFactor * kw,
                DampingBumpNsPerM = (front ? zetaBumpF : zetaBumpR) * cCrit,
                DampingReboundNsPerM = (front ? zetaRebF : zetaRebR) * cCrit,
                DamperKneeBumpMs = front ? kneeF : kneeR, DamperKneeReboundMs = front ? kneeF : kneeR,
                DampingBumpHighNsPerM = (front ? zetaBumpF * highF : zetaBumpR * highR) * cCrit,
                DampingReboundHighNsPerM = (front ? zetaRebF * highF : zetaRebR * highR) * cCrit,
                DesignCompressionM = d0,
                DroopFromRestM = front ? droopF : droopR,
                DroopStopRateNPerM = droopRate,
                StaticLoadN = staticLoad[i],
            };
        }

        return car with
        {
            Corners = corners,
            // Roll stiffness K_phi of a wheel-referred bar k between L and R: K_phi = k t^2, so k = K_phi / t^2.
            ArbFrontNPerM = arbF / (tf * tf),
            ArbRearNPerM = arbR / (tr * tr),
            ToeRad = [Math.Asin(toeF / toeD), Math.Asin(toeF / toeD), Math.Asin(toeR / toeD), Math.Asin(toeR / toeD)],
            StaticCamberRad = [camberF, camberF, camberR, camberR],
            Movement = movement,
            UnsprungMassKg = double.IsNaN(unsprungF) || double.IsNaN(unsprungR) ? [] : [unsprungF, unsprungF, unsprungR, unsprungR],
        };
    }
}
