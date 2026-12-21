using System;
using Mx5.Sim.Parameters;

namespace Mx5.Sim.Powertrain;

/// <summary>Engine torque maps (docs/research/engine.md §3-§6). Stateless; state lives in VehicleState.</summary>
public sealed class EngineModel(EngineSpec spec)
{
    public EngineSpec Spec { get; } = spec;

    /// <summary>Full-load torque T_WOT(omega) by linear interpolation of the table, held flat outside it. [N m]</summary>
    public (double T, double dT) Wot(double omegaRadS)
    {
        var w = Spec.WotSpeedRadS;
        var t = Spec.WotTorqueNm;
        if (omegaRadS <= w[0]) return (t[0], 0);
        if (omegaRadS >= w[^1]) return (t[^1], 0);
        int i = 0;
        while (omegaRadS > w[i + 1]) i++;
        double slope = (t[i + 1] - t[i]) / (w[i + 1] - w[i]);
        return (t[i] + slope * (omegaRadS - w[i]), slope);
    }

    /// <summary>Closed-throttle torque T_ct = -(c0 + c1 w + c2 w^2) (E3). [N m]</summary>
    public (double T, double dT) ClosedThrottle(double omegaRadS)
    {
        double w = Math.Max(omegaRadS, 0);
        var s = Spec;
        return (-(s.ClosedThrottleC0Nm + s.ClosedThrottleC1NmSPerRad * w + s.ClosedThrottleC2NmS2PerRad2 * w * w),
                -(s.ClosedThrottleC1NmSPerRad + 2 * s.ClosedThrottleC2NmS2PerRad2 * w));
    }

    /// <summary>T_e(w, u) = T_ct + u (T_WOT - T_ct) with g(u) = u (E4); combustion cut gives T_ct (E6).</summary>
    public (double T, double dT) Torque(double omegaRadS, double throttleEff, bool combustionCut)
    {
        var (tc, dtc) = ClosedThrottle(omegaRadS);
        if (combustionCut) return (tc, dtc);
        var (tw, dtw) = Wot(omegaRadS);
        return (tc + throttleEff * (tw - tc), dtc + throttleEff * (dtw - dtc));
    }

    /// <summary>Idle controller (engine.md §4.4): extra throttle below idle speed.</summary>
    public double IdleThrottle(double omegaRadS) =>
        Math.Clamp((Spec.IdleSpeedRadS - omegaRadS) / Spec.IdleControllerBandRadS, 0.0, Spec.IdleThrottleMax);
}
