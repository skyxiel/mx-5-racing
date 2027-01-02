using System;

namespace Mx5.Sim.Model;

/// <summary>
/// Brakes (PHYSICS_MODEL §7.13): how much torque each brake can hold this substep, from the pedal, the brake-force distribution,
/// the ABS and the handbrake. What it then does to the wheel (drag it or lock it) is found by <see cref="WheelSolver"/>.
/// </summary>
internal static class BrakeModel
{
    public static void Prepare(Vehicle car, in DriverInputs u, StepWork w)
    {
        var s = car.State;
        var sp = car.Spec;
        var d = car.Diag;
        for (int i = 0; i < 4; i++)
        {
            d.EbdLimited[i] = false;
            double cap = Math.Clamp(u.Brake, 0, 1) * sp.BrakeTorqueMaxNm[i];
            // EBD (ADR-036.2, PHYSICS_MODEL §7.13a; behaviour ASSUMED, calibration UNKNOWN): a rear wheel's service-brake
            // torque is limited to what its tyre reacts at the front axle's lagged slip, R_e |F_x0,rear(kappa'_front, F_N)|,
            // so the rear never slips more than the front (steady state). kappa' is the low-passed slip (KL-047 F-2), not raw
            // wheel speed. Off below the cut-out speed (no wheel-speed signal near standstill).
            if (i >= 2 && sp.EbdEnabled && cap > 0 && w.Load[i] > 0 && Math.Abs(w.Wheel[i].Vcx) > sp.EbdCutoutSpeedMs)
            {
                double kf = 0.5 * (s.SlipKappa[0] + s.SlipKappa[1]);
                double fBrake = -car.TyreAt(i).PureForce(w.Load[i], kf, false, w.Surface[i]) * Math.Sign(w.Wheel[i].Vcx); // > 0 opposes motion
                double tEbd = w.RollingRadius[i] * Math.Max(0.0, fBrake);
                if (tEbd < cap) { cap = tEbd; d.EbdLimited[i] = true; }
            }
            // ABS (ADR-036.2 stage D; idealised slip regulator, behaviour ASSUMED, calibration UNKNOWN): the brake torque is
            // limited to what the tyre reacts at the target slip kappa_t = f kappa_peak (below the peak, where the force
            // still rises with slip, so the wheel settles there instead of locking). No valve cycling: an upper bound on
            // real ABS performance. Same wheel-speed cut-out as EBD.
            d.AbsLimited[i] = false;
            if (sp.AbsEnabled && cap > 0 && w.Load[i] > 0 && Math.Abs(w.Wheel[i].Vcx) > sp.EbdCutoutSpeedMs)
            {
                var ty = car.TyreAt(i);
                // The peak moves to much higher slip on loose ground, so the target follows it, up to the limit a real ABS
                // allows: it never lets a wheel near lock-up, which is why it stops longer than locked wheels on gravel.
                double kt = Math.Min(sp.AbsTargetSlipFraction * ty.PeakSlipRatioOn(w.Surface[i]), sp.AbsTargetSlipMax);
                double tAbs = w.RollingRadius[i] * Math.Abs(ty.PureForce(w.Load[i], kt, false, w.Surface[i]));
                // Past the peak the force falls with slip and the wheel would run on to lock-up, so the ABS lets go of it.
                double kRelease = kt / sp.AbsTargetSlipFraction, kNow = Math.Abs(s.SlipKappa[i]);
                if (kNow > kRelease) tAbs *= kRelease / kNow;
                if (tAbs < cap) { cap = tAbs; d.AbsLimited[i] = true; }
            }
            // Handbrake (PHYSICS_MODEL §7.13): its own hydraulic line on the rear calipers, added after the EBD and ABS
            // limits because it bypasses both valves. Skipped at zero so a car without one is unchanged bitwise.
            if (i >= 2 && sp.HandbrakeTorqueMaxNm != 0 && u.Handbrake != 0)
                cap += Math.Clamp(u.Handbrake, 0, 1) * sp.HandbrakeTorqueMaxNm;
            w.Brakes[i].Set(cap, s.BrakeStuck[i], s.BrakeDir[i]);
            w.Brakes[i].Row[i] = 1;
            if (!w.Brakes[i].Stuck && s.WheelSpin[i] != 0) w.Brakes[i].Dir = Math.Sign(s.WheelSpin[i]);
        }
    }
}
