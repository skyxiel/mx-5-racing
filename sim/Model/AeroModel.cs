using System;

namespace Mx5.Sim.Model;

/// <summary>Air forces on the body (PHYSICS_MODEL §7.7): drag, and the downforce of each axle. No wind, no side force.</summary>
internal static class AeroModel
{
    public static void Add(Vehicle car, StepWork w)
    {
        var aero = car.Spec.Aero;
        var s = car.State;
        var hurt = w.Hurt;
        double rho = car.Settings.AirDensityKgM3;
        // Drag (ADR-034 item 3, KL-046): F = -1/2 rho CdA |v_x| v_x along x_B, applied at DragHeightAboveCgM above the CG
        // (DB aero.drag_application_height); rho from the sim settings.
        car.Diag.AeroDragN = 0;
        if (aero.DragAreaM2 > 0)
        {
            var vB = w.Rt * s.VelocityE;
            var rD = new Vec3(0, 0, aero.DragHeightAboveCgM);
            var fD = new Vec3(DragForceN(aero.DragAreaM2, rho, vB.X) * car.AirShare * (hurt?.AirDrag ?? 1), 0, 0);
            w.ForceE += w.R * fD;
            w.MomentB += rD.Cross(fD);
            w.PowerNc += fD.Dot(vB + w.RatesB.Cross(rD));
            car.Diag.AeroDragN = fD.X;
        }
        // Downforce of each axle (ADR-150): 1/2 rho CzA v_x^2 along -z_B at the axle, height of the CG. Null without wings.
        if (aero.LiftAreaFrontM2 != 0 || aero.LiftAreaRearM2 != 0)
        {
            double vx = (w.Rt * s.VelocityE).X, q = 0.5 * rho * vx * vx;
            double zf = -q * aero.LiftAreaFrontM2 * (hurt?.FrontLift ?? 1), zr = -q * aero.LiftAreaRearM2 * (hurt?.RearLift ?? 1);
            var fZ = new Vec3(0, 0, zf + zr);
            var mZ = new Vec3(0, car.Spec.CgToRearAxleM * zr - car.Spec.CgToFrontAxleM * zf, 0);
            w.ForceE += w.R * fZ;
            w.MomentB += mZ;
            w.PowerNc += (w.R * fZ).Dot(s.VelocityE) + mZ.Dot(w.RatesB);
        }
    }

    /// <summary>Drag force along x_B: -1/2 rho CdA |v_x| v_x. [N]</summary>
    public static double DragForceN(double cdaM2, double rhoKgM3, double vxMs) => -0.5 * rhoKgM3 * cdaM2 * Math.Abs(vxMs) * vxMs;
}
