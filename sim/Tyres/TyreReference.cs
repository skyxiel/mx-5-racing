using System;
using Mx5.Sim.Parameters;

namespace Mx5.Sim.Tyres;

/// <summary>
/// Reference-load algebra for MX5-T1 (ADR-037 F1, Tyre_Calibration_Report §4.2). The load-dependent targets are
/// linear in F_N about the reference load F0 (mu, K_x) or use F0 as a scale (K_y), so a tyre can be re-expressed
/// about another reference load without changing any force: mu0' = mu(F_ref), p' = mu0 p F_ref / (F0 mu0'),
/// k_y0' F_ref = k_y0 F0, p_Ky' F_ref = p_Ky F0, and the same linear rule for K_x/F_N.
/// </summary>
public static class TyreReference
{
    /// <summary>Project reference load for every tyre (ADR-037 D-1, ASSUMED numerical reference). [N]</summary>
    public const double ProjectReferenceLoadN = 2750.0;

    /// <summary>Loose-ground factors a tyre component may scale (<see cref="Mx5T1"/>). The vehicle databases do not hold them;
    /// <see cref="ParameterDatabase"/> supplies the identity 1.0 (a definition, not data) so garage effects have a base value.</summary>
    public const string LooseGripKey = "tyre.loose_grip_scale", LoosePeakSlipKey = "tyre.loose_peak_slip_scale";

    /// <summary>The same tyre written about reference load <paramref name="fRefN"/>; forces are unchanged (to rounding).</summary>
    public static TyreSpec Reexpress(TyreSpec s, double fRefN)
    {
        if (!(fRefN > 0)) throw new ArgumentOutOfRangeException(nameof(fRefN));
        double f0 = s.NominalLoadN;
        (double v0, double p) Lin(double v, double pv)
        {
            double v0 = v * (1.0 + pv * (fRefN - f0) / f0);
            // The value itself cancels out: the new slope depends only on the old one, to the last bit.
            return (v0, v0 == 0 ? 0 : pv * fRefN / (f0 * (1.0 + pv * (fRefN - f0) / f0)));
        }
        var (mux, px) = Lin(s.MuX0, s.MuLoadSensX);
        var (muy, py) = Lin(s.MuY0, s.MuLoadSensY);
        var (kx, pkx) = Lin(s.SlipStiffnessXNorm, s.SlipStiffnessXLoadFactor);
        return s with
        {
            NominalLoadN = fRefN,
            MuX0 = mux, MuLoadSensX = px,
            MuY0 = muy, MuLoadSensY = py,
            SlipStiffnessXNorm = kx, SlipStiffnessXLoadFactor = pkx,
            CorneringStiffnessYNorm = s.CorneringStiffnessYNorm * f0 / fRefN,
            LoadAtMaxCorneringStiffnessFactor = s.LoadAtMaxCorneringStiffnessFactor * f0 / fRefN,
        };
    }
}
