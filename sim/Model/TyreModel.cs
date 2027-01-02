using System;
using Mx5.Sim.Tyres;

namespace Mx5.Sim.Model;

/// <summary>
/// The four tyres on the car: wheel directions on the road, slip, and the forces of <see cref="Mx5T1"/>; then their lagged slips
/// at the end of the substep (docs/research/tyres.md §4.7). The force law itself is in <c>sim/Tyres</c>.
/// </summary>
internal static class TyreModel
{
    /// <summary>Wheel frames, contact velocities and the forces at the start of the substep.</summary>
    public static void Forces(Vehicle car, StepWork w)
    {
        var s = car.State;
        var d = car.Diag;
        var wk = w.Wheel;
        double[] re = w.RollingRadius, fn = w.Load;
        Vec3[] xw = w.Xw, yw = w.Yw, nG = w.Normal;
        for (int i = 0; i < 4; i++)
        {
            double st = w.WheelsLean ? w.Heading[i] : w.WheelAngle[i], lean = 0;     // lean: its sine
            d.SteerAngle[i] = st;
            Vec3 hz;
            if (w.WheelsLean)
            {
                // §7.20: the wheel rolls square to its spin axis, and leans by what that axis is off the road's plane (top to the right +).
                var axle = w.R * w.Axle[i];
                hz = axle.Cross(nG[i]);
                lean = axle.Dot(nG[i]);
            }
            else
            {
                Vec3 hE = w.R * new Vec3(Math.Cos(st), Math.Sin(st), 0);
                hz = hE - nG[i] * hE.Dot(nG[i]); // heading projected on the road tangent plane
            }
            d.Camber[i] = Math.Asin(Math.Clamp(i % 2 == 0 ? -lean : lean, -1, 1));
            double hl = hz.Length;
            xw[i] = hl > 1e-9 ? hz / hl : Vec3.UnitX;
            yw[i] = nG[i].Cross(xw[i]); // y_W = z_W x x_W, z_W = road normal
            wk[i].Vcx = w.VP[i].Dot(xw[i]);
            wk[i].Vcy = w.VP[i].Dot(yw[i]);
            wk[i].Vsx = wk[i].Vcx - s.WheelSpin[i] * re[i];
            car.ContactVx[i] = wk[i].Vcx; car.ContactVy[i] = wk[i].Vcy;
            wk[i].F = car.HorizontalTyreForces
                ? car.TyreAt(i).Evaluate(fn[i], s.SlipKappa[i], s.SlipQ[i], lean, wk[i].Vcx, wk[i].Vcy, wk[i].Vsx, s.WheelSpin[i], w.CornerMassKg[i], w.Surface[i])
                : default;
            d.Fx[i] = wk[i].F.Fx; d.Fy[i] = wk[i].F.Fy; d.Mz[i] = wk[i].F.Mz; d.TyreLoadClamped[i] = wk[i].F.LoadClamped;
            d.ContactPatchLength[i] = 2 * ContactPatch.HalfLengthM(fn[i], car.Spec.TyreAt(i).ContactPressurePa, car.Spec.TyreAt(i).WidthM);
            double avx = Math.Abs(wk[i].Vcx);
            d.SlipRatio[i] = avx > 0.1 ? (s.WheelSpin[i] * re[i] - wk[i].Vcx) / avx : double.NaN;
            d.SlipAngle[i] = avx > 0.1 ? Math.Atan2(-wk[i].Vcy, avx) : double.NaN;
        }
    }

    /// <summary>q' (lagged tan alpha) does not depend on the wheel solve, so it goes first (tyres.md §4.7).</summary>
    public static void StepLateralSlip(Vehicle car, StepWork w)
    {
        for (int i = 0; i < 4; i++)
            w.QNew[i] = TyreLag.StepQ(car.State.SlipQ[i], w.Dt, w.Wheel[i].Vcx, w.Wheel[i].Vcy, car.Spec.TyreAt(i).RelaxationLengthLatM, car.Settings.WheelSolveTheta);
    }

    /// <summary>
    /// Carcass damper force seen by the body (ADR-036.1): the damper term at the SOLVED tread rate,
    /// c_xd sigma (kappa'_{k+1} - kappa'_k)/dt = start value + theta c_xd (R dOmega - |V_cx| dkappa'), instead of the
    /// start-of-step value (theta: <see cref="Parameters.SimSettings.WheelSolveTheta"/>). The body speed is updated after the wheel block, so the start-of-step value carries a slip
    /// speed jump of a dt every substep (first-order bias c_xd a dt; T-NUM-2 braking 0.009 % -> 0.21 % without this).
    /// Zero in steady state like the damper itself; not applied when the force was scaled back to the friction limit.
    /// </summary>
    public static void ForceOnBody(Vehicle car, StepWork w)
    {
        var s = car.State;
        var wk = w.Wheel;
        for (int i = 0; i < 4; i++)
        {
            w.FxBody[i] = wk[i].F.Fx;
            if (wk[i].F.ScaledBack || w.Load[i] <= 0) continue;
            double cxd = wk[i].F.DFxDOmega / w.RollingRadius[i];
            w.FxBody[i] += car.Settings.WheelSolveTheta * (wk[i].F.DFxDOmega * (w.SpinNew[i] - s.WheelSpin[i]) - cxd * Math.Abs(wk[i].Vcx) * (w.KappaNew[i] - s.SlipKappa[i]));
        }
    }

    /// <summary>Low-speed deflection limit (numerical treatment, see SimSettings).</summary>
    public static void LimitSlipAtLowSpeed(Vehicle car, StepWork w)
    {
        for (int i = 0; i < 4; i++)
        {
            var (kl, ql) = car.TyreAt(i).LowSpeedDeflectionLimits(w.Load[i], w.Wheel[i].Vcx, w.Surface[i]);
            w.KappaNew[i] = Math.Clamp(w.KappaNew[i], -kl, kl);
            w.QNew[i] = Math.Clamp(w.QNew[i], -ql, ql);
        }
    }
}
