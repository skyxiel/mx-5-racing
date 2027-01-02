using System;
using Mx5.Sim.Parameters;

namespace Mx5.Sim.Tyres;

/// <summary>Output of one tyre evaluation, forces on the wheel in the wheel frame W (tyres.md §4.2).</summary>
public struct TyreForces
{
    /// <summary>Longitudinal / lateral force, + forward / + left. [N]</summary>
    public double Fx, Fy;
    /// <summary>Aligning moment about z_W. [N m]</summary>
    public double Mz;
    /// <summary>dFx/dkappa' at the evaluated state (MF part plus the carcass damping -c_xd |V_cx|, before any scale-back). [N]</summary>
    public double DFxDKappa;
    /// <summary>dFx/dq' (combined-slip coupling). [N]</summary>
    public double DFxDQ;
    /// <summary>dFx/dOmega from the carcass damping term: c_xd R_e (ADR-036.1). [N s/rad]</summary>
    public double DFxDOmega;
    /// <summary>Rolling-resistance moment about y_W (opposes rolling). [N m]</summary>
    public double My;
    /// <summary>True when F_N was above the model clamp (flag, never silent: tyres.md §4.10).</summary>
    public bool LoadClamped;
    /// <summary>True when the force vector was scaled back to max(mu_x, mu_y) F_N, or what camber adds to mu_y F_N.</summary>
    public bool ScaledBack;
}

/// <summary>
/// Ground-surface modifiers for one tyre evaluation (PHYSICS_MODEL §4.6, docs/research/loose_surfaces.md).
/// <see cref="Reference"/> (the calibration surface, dry asphalt) is the identity: every factor 1, every
/// override NaN, extra rolling resistance 0, so the MX5-T1 result is bit-identical to the call without a surface.
/// </summary>
public readonly record struct TyreSurface(
    double MuScale, double StiffnessScale, double PeakSlipScale,
    double SlidingRatioX, double SlidingRatioY, double RollingResistanceExtra, double Looseness = 0.0)
{
    /// <summary>0 = sealed surface, 1 = loose ground: how far the tyre's own loose-ground factors apply
    /// (<see cref="TyreSpec.LooseGripScale"/>). Blended like the other factors at a boundary. [-]</summary>
    public double Looseness { get; init; } = Looseness;

    /// <summary>Identity: the surface the tyre parameters were set for.</summary>
    public static readonly TyreSurface Reference = new(1.0, 1.0, 1.0, double.NaN, double.NaN, 0.0);
}

/// <summary>
/// Tyre model MX5-T1 (docs/research/tyres.md §4): simplified Magic Formula from physical targets,
/// normalised-slip combination, brush-trail Mz, relaxation states evaluated by the caller,
/// documented low-speed damping. A leaning wheel pulls the way it leans and grips a little less (PHYSICS_MODEL §7.20.4).
/// </summary>
public sealed class Mx5T1(TyreSpec spec)
{
    public TyreSpec Spec { get; } = spec;

    /// <summary>
    /// The surface as this tyre meets it. On loose ground the tread, not the rubber, decides how well a tyre digs in, so a
    /// tyre may scale the height of its force curve by g (mu and stiffness) and its slip axis by p (peak slip x p, stiffness / p).
    /// B s_m = K s_m / (C mu F_N) is unchanged by both, so E (single peak, tyres.md §4.4) is too. With g = p = 1 (default) or on
    /// a sealed surface the input is returned untouched: bit-identical to a tyre without these factors.
    /// </summary>
    private TyreSurface AsMet(in TyreSurface sf)
    {
        if (sf.Looseness == 0.0 || (Spec.LooseGripScale == 1.0 && Spec.LoosePeakSlipScale == 1.0)) return sf;
        double g = 1.0 + sf.Looseness * (Spec.LooseGripScale - 1.0), p = 1.0 + sf.Looseness * (Spec.LoosePeakSlipScale - 1.0);
        return sf with { MuScale = sf.MuScale * g, StiffnessScale = sf.StiffnessScale * g / p, PeakSlipScale = sf.PeakSlipScale * p };
    }

    /// <summary>Slip ratio at the peak braking force on this surface (kappa_m on a sealed one). [-]</summary>
    public double PeakSlipRatioOn(in TyreSurface sf) => Spec.SlipRatioAtPeak * AsMet(sf).PeakSlipScale;

    private double ClampedLoad(double fn) => Math.Min(fn, Spec.LoadClampN);

    /// <summary>Shape factor C from sliding ratio r (tyres.md §4.4).</summary>
    private static double ShapeC(double r) => 2.0 - (2.0 / Math.PI) * Math.Asin(r);

    /// <summary>Curvature factor E so that the peak sits at s_m (tyres.md §4.4).</summary>
    private static double CurvatureE(double b, double c, double sm)
    {
        double bs = b * sm;
        return (bs - Math.Tan(Math.PI / (2.0 * c))) / (bs - Math.Atan(bs));
    }

    /// <summary>MF sine-arctan curve and its derivative (tyres.md §4.4).</summary>
    private static (double F, double dF) PureCurve(double s, double b, double c, double d, double e)
    {
        double bs = b * s;
        double phi = bs - e * (bs - Math.Atan(bs));
        double dphi = b - e * (b - b / (1.0 + bs * bs));
        double ang = c * Math.Atan(phi);
        return (d * Math.Sin(ang), d * Math.Cos(ang) * c / (1.0 + phi * phi) * dphi);
    }

    /// <summary>Load-dependent coefficients (tyres.md §4.3) for the x and y curves.</summary>
    private void Coefficients(double fn, double lean,
        out double muX, out double muY, out double kx, out double ky,
        out double bx, out double cx, out double ex, out double by, out double cy, out double ey)
        => Coefficients(fn, lean, TyreSurface.Reference, out muX, out muY, out kx, out ky, out bx, out cx, out ex, out by, out cy, out ey);

    /// <summary>
    /// Load- and surface-dependent coefficients. Surface factors multiply mu, K and the peak slips; a surface sliding
    /// ratio (not NaN) replaces the tyre's. With <see cref="TyreSurface.Reference"/> every product is x·1.0 (exact).
    /// </summary>
    private void Coefficients(double fn, double lean, in TyreSurface surface,
        out double muX, out double muY, out double kx, out double ky,
        out double bx, out double cx, out double ex, out double by, out double cy, out double ey)
    {
        var s = Spec;
        var sf = AsMet(surface);
        double dfz = (fn - s.NominalLoadN) / s.NominalLoadN;
        muX = s.MuX0 * (1.0 + s.MuLoadSensX * dfz) * sf.MuScale;
        muY = s.MuY0 * (1.0 + s.MuLoadSensY * dfz) / (1.0 + s.CamberMuLoss * lean * lean) * sf.MuScale;
        kx = fn * s.SlipStiffnessXNorm * (1.0 + s.SlipStiffnessXLoadFactor * dfz) * sf.StiffnessScale;
        ky = s.CorneringStiffnessYNorm * s.NominalLoadN
             * Math.Sin(2.0 * Math.Atan(fn / (s.LoadAtMaxCorneringStiffnessFactor * s.NominalLoadN))) * sf.StiffnessScale;
        cx = ShapeC(double.IsNaN(sf.SlidingRatioX) ? s.SlidingRatioX : sf.SlidingRatioX);
        cy = ShapeC(double.IsNaN(sf.SlidingRatioY) ? s.SlidingRatioY : sf.SlidingRatioY);
        bx = kx / (cx * muX * fn);
        by = ky / (cy * muY * fn);
        ex = CurvatureE(bx, cx, s.SlipRatioAtPeak * sf.PeakSlipScale);
        ey = CurvatureE(by, cy, Math.Tan(s.SlipAngleAtPeakRad) * sf.PeakSlipScale);
    }

    /// <summary>E_x, E_y at a load (validation, tyres.md §4.4).</summary>
    public (double Ex, double Ey) CurvatureFactorsAt(double fn) => CurvatureFactorsAt(fn, TyreSurface.Reference);

    /// <summary>E_x, E_y at a load on a surface (validation: must stay below 1, tyres.md §4.4).</summary>
    public (double Ex, double Ey) CurvatureFactorsAt(double fn, in TyreSurface sf)
    {
        Coefficients(fn, 0, sf, out _, out _, out _, out _, out _, out _, out double ex, out _, out _, out double ey);
        return (ex, ey);
    }

    /// <summary>Peak friction coefficients at a load (oracle for tests).</summary>
    public (double MuX, double MuY) PeakMuAt(double fn) => PeakMuAt(fn, TyreSurface.Reference);

    /// <summary>Peak friction coefficients at a load on a surface.</summary>
    public (double MuX, double MuY) PeakMuAt(double fn, in TyreSurface sf)
    {
        Coefficients(ClampedLoad(fn), 0, sf, out double mx, out double my, out _, out _, out _, out _, out _, out _, out _, out _);
        return (mx, my);
    }

    /// <summary>Longitudinal slip stiffness K_x at a load. [N]</summary>
    public double SlipStiffnessX(double fn)
    {
        Coefficients(ClampedLoad(fn), 0, out _, out _, out double kx, out _, out _, out _, out _, out _, out _, out _);
        return kx;
    }

    /// <summary>Cornering stiffness K_y at a load. [N/rad]</summary>
    public double CorneringStiffness(double fn)
    {
        Coefficients(ClampedLoad(fn), 0, out _, out _, out _, out double ky, out _, out _, out _, out _, out _, out _);
        return ky;
    }

    /// <summary>
    /// Forces from the lagged slips (kappa', q') and load. Velocities are the contact-point velocity in W
    /// (vcx, vcy) and the longitudinal slip velocity vsx = vcx - Omega R_e, used only by the low-speed damping.
    /// <paramref name="cornerMassKg"/> is the corner's static mass share m_c (tyres.md §4.7).
    /// <paramref name="lean"/> is the sine of the angle between wheel and road, + = top to the right.
    /// </summary>
    public TyreForces Evaluate(double fnN, double kappa, double q, double lean,
        double vcx, double vcy, double vsx, double omegaRadS, double cornerMassKg)
        => Evaluate(fnN, kappa, q, lean, vcx, vcy, vsx, omegaRadS, cornerMassKg, TyreSurface.Reference);

    /// <summary>As above, on the ground surface <paramref name="sf"/> (PHYSICS_MODEL §4.6).</summary>
    public TyreForces Evaluate(double fnN, double kappa, double q, double lean,
        double vcx, double vcy, double vsx, double omegaRadS, double cornerMassKg, in TyreSurface sf)
    {
        var r = new TyreForces();
        if (fnN <= 0) return r; // airborne: no forces (tyres.md §4.10)
        var s = Spec;
        double fn = fnN;
        if (fn > s.LoadClampN) { fn = s.LoadClampN; r.LoadClamped = true; }

        Coefficients(fn, lean, sf, out double muX, out double muY, out double kx, out double ky,
            out double bx, out double cx, out double ex, out double by, out double cy, out double ey);
        double dx = muX * fn, dy = muY * fn;
        double standing = 1.0 - SmoothStep(0.0, s.LowSpeedBlendSpeedMs, Math.Abs(vcx));     // 1 on a standing wheel, 0 above v_low (tyres.md §4.7)
        // Camber (§7.20.4): only a rolling tyre pulls the way it leans. A part of the pull stays at the limit of grip and adds to it. The rest only
        // moves the slip at which the tyre makes no side force, so it is gone at the limit. Without slip the two add up to camber stiffness x lean x load.
        double pull = s.CamberStiffness * lean * fn * (1.0 - standing), stays = s.CamberThrustAtPeak * pull * sf.MuScale, shift = (1.0 - s.CamberThrustAtPeak) * pull / ky;
        double peakSlipScale = AsMet(sf).PeakSlipScale;
        double km = s.SlipRatioAtPeak * peakSlipScale, tanAm = Math.Tan(s.SlipAngleAtPeakRad) * peakSlipScale;

        // Combined slip, normalised slip vector (tyres.md §4.5).
        double sx = kappa / km, sy = (q - shift) / tanAm;
        double sn = Math.Sqrt(sx * sx + sy * sy);
        double fx, fy, fromSlip, dFxDk, dFxDq;
        if (sn < 1e-9)
        {
            fx = kx * kappa;
            fy = ky * (q - shift) - stays;
            fromSlip = ky * q;
            dFxDk = kx;
            dFxDq = 0;
        }
        else
        {
            var (f0x, df0x) = PureCurve(sn * km, bx, cx, dx, ex);
            var (f0y, _) = PureCurve(sn * tanAm, by, cy, dy, ey);
            fx = f0x * sx / sn;
            fy = f0y * sy / sn - stays / (1.0 + sx * sx);       // a sliding, locked wheel is pushed against its motion only
            fromSlip = f0y * (q / tanAm) / sn;
            // Analytic slope: Fx = G(sn) sx with G = F0x(sn km)/sn.
            double g = f0x / sn;
            double dg = (df0x * km * sn - f0x) / (sn * sn);
            dFxDk = dg * (sx / (sn * km)) * sx + g / km;
            dFxDq = dg * (sy / (sn * tanAm)) * sx;
        }

        // Aligning moment, brush trail (tyres.md §4.6).
        double a = ContactPatch.HalfLengthM(fn, s.ContactPressurePa, s.WidthM);
        double t0 = a / 3.0;
        double tanAlphaSl = 3.0 * muY * fn / ky;
        double trail = t0 * Math.Max(0.0, 1.0 - Math.Abs(q) / tanAlphaSl);
        // The side force acts behind the contact centre in the direction of travel, so rolling backwards puts it ahead of the
        // centre along x_W and the trail changes sign. Blended over a small speed so nothing jumps at standstill; V_cx >= 0 untouched.
        if (vcx < 0) trail *= s.ReverseTrailBlendMs > 0 ? 1.0 - 2.0 * SmoothStep(0.0, s.ReverseTrailBlendMs, -vcx) : -1.0;
        double mz = -trail * fromSlip;      // camber pulls at the middle of the patch (RR-389)

        // Longitudinal carcass/tread damping (ADR-036.1, KL-047 fix F-1): a damper in parallel with the tread spring,
        // F = c_xd sigma dkappa'/dt = c_xd (Omega R_e - V_cx - |V_cx| kappa'). It does not fade with speed and is zero
        // in steady state (dkappa'/dt = 0), so the force-slip curve and steady wheelspin are unchanged. With V = 0 it is
        // the old low-speed term with w = 1. Slopes: dF/dOmega = c_xd R_e, dF/dkappa' = -c_xd |V_cx|.
        double dFxDOmega;
        {
            double iw = s.WheelSpinInertiaKgM2, re = s.RollingRadiusM;
            double wnx = re * Math.Sqrt(kx / (s.RelaxationLengthLongM * iw));
            double cxd = 2.0 * s.CarcassDampingRatioLong * wnx * iw / (re * re);
            fx += -cxd * (vsx + Math.Abs(vcx) * kappa);
            dFxDOmega = cxd * re;
            dFxDk -= cxd * Math.Abs(vcx);
        }

        // Lateral low-speed damping (tyres.md §4.7): numerical, below v_low only (unchanged by ADR-036.1).
        if (standing > 0)
        {
            double wny = Math.Sqrt(ky / (s.RelaxationLengthLatM * cornerMassKg));
            double cyd = 2.0 * s.LowSpeedDampingRatio * wny * cornerMassKg;
            fy += -cyd * vcy * standing;
        }

        // Scale back to the friction limit (tyres.md §4.5, §4.7).
        double fMax = Math.Max(Math.Max(muX, muY) * fn, muY * fn + Math.Abs(stays));
        double mag = Math.Sqrt(fx * fx + fy * fy);
        if (mag > fMax)
        {
            double k = fMax / mag;
            fx *= k; fy *= k; mz *= k;
            r.ScaledBack = true;
        }

        r.Fx = fx; r.Fy = fy; r.Mz = mz;
        r.DFxDKappa = dFxDk; r.DFxDQ = dFxDq; r.DFxDOmega = dFxDOmega;
        // Rolling resistance (tyres.md §4.8); loaded radius approximated by R_0 while k_z is UNKNOWN.
        // Surface: extra rolling resistance (sinkage, loose material) added to f_r (loose_surfaces.md §5).
        r.My = -(s.RollingResistanceCoeff + sf.RollingResistanceExtra) * fnN * s.UnloadedRadiusM
               * Math.Tanh(omegaRadS * s.RollingRadiusM / s.RollingResistanceSmoothingSpeedMs);
        return r;
    }

    /// <summary>
    /// Low-speed deflection limits for (kappa', q') at speed |vcx| (numerical treatment, sim_settings
    /// "tyre_low_speed_deflection_limit"): mu F_N / (K w), infinite above v_low.
    /// </summary>
    public (double KappaLim, double QLim) LowSpeedDeflectionLimits(double fnN, double vcx)
        => LowSpeedDeflectionLimits(fnN, vcx, TyreSurface.Reference);

    /// <summary>As above, on a surface.</summary>
    public (double KappaLim, double QLim) LowSpeedDeflectionLimits(double fnN, double vcx, in TyreSurface sf)
    {
        double w = 1.0 - SmoothStep(0.0, Spec.LowSpeedBlendSpeedMs, Math.Abs(vcx));
        if (w <= 0 || fnN <= 0) return (double.PositiveInfinity, double.PositiveInfinity);
        double fn = ClampedLoad(fnN);
        Coefficients(fn, 0, sf, out double muX, out double muY, out double kx, out double ky, out _, out _, out _, out _, out _, out _);
        return (muX * fn / (kx * w), muY * fn / (ky * w));
    }

    /// <summary>Steady-state pure-slip curve F0 for tests: x (s = kappa) or y (s = tan alpha).</summary>
    public double PureForce(double fn, double slip, bool lateral) => PureForce(fn, slip, lateral, TyreSurface.Reference);

    /// <summary>Steady-state pure-slip curve on a surface.</summary>
    public double PureForce(double fn, double slip, bool lateral, in TyreSurface sf)
    {
        Coefficients(ClampedLoad(fn), 0, sf, out double muX, out double muY, out _, out _,
            out double bx, out double cx, out double ex, out double by, out double cy, out double ey);
        return lateral ? PureCurve(slip, by, cy, muY * fn, ey).F : PureCurve(slip, bx, cx, muX * fn, ex).F;
    }

    private static double SmoothStep(double e0, double e1, double x)
    {
        double t = Math.Clamp((x - e0) / (e1 - e0), 0.0, 1.0);
        return t * t * (3.0 - 2.0 * t);
    }
}
