using System;
using Mx5.Sim.Parameters;

namespace Mx5.Sim.Model;

/// <summary>Steering (PHYSICS_MODEL §4.5, §7.4, §7.5): from the driver's command to the angle of each wheel, and from the tyres back to the rim.</summary>
internal static class SteeringModel
{
    public static void Turn(CarSpec sp, double steerCmd, StepWork w)
    {
        WheelAngles(sp, Math.Clamp(steerCmd, -1, 1) * sp.RoadWheelLockRad, w.WheelAngle);
        if (w.Hurt != null) for (int i = 0; i < 4; i++) w.WheelAngle[i] += w.Hurt.ToeRad[i];
    }

    /// <summary>Steering-axis moments and rim torque from the front tyres (§4.5, steering.md §3.2-3.3).</summary>
    public static void Feedback(CarSpec sp, StepWork w, StepDiagnostics d)
    {
        for (int i = 0; i < 2; i++)
        {
            ref readonly var f = ref w.Wheel[i].F;
            d.KingpinMoment[i] = SteeringTorque.KingpinMoment(f.Mz, f.Fx, f.Fy, sp.MechanicalTrailM, sp.ScrubRadiusM, i == 0 ? 1 : -1);
        }
        d.SteeringWheelTorqueNm = SteeringTorque.RimTorque(d.KingpinMoment[0], d.KingpinMoment[1], sp.SteeringRatio);
    }

    /// <summary>
    /// Road-wheel angle per corner FL, FR, RL, RR (PHYSICS_MODEL §7.4), + = steer left (ISO), from the reference angle δ_ref.
    /// Steering geometry (§7.5): the rack stops when the inner wheel reaches its lock, then Ackermann gives the two front
    /// angles (<see cref="SteeringGeometry"/>). Static toe: δ_i += s_i·τ_i with τ + = toe-in and s = +1 right, −1 left
    /// (a left wheel toed in points right). With A = 0, the inner stop not reached and zero toe both fronts are at δ_ref
    /// and the rears at 0, bitwise.
    /// </summary>
    public static void WheelAngles(CarSpec sp, double deltaRef, double[] d)
    {
        deltaRef = SteeringGeometry.LimitReference(deltaRef, sp.AckermannFraction, sp.WheelbaseM, sp.KingpinTrackM, sp.InnerWheelLockRad);
        var (fl, fr) = SteeringGeometry.FrontAngles(deltaRef, sp.AckermannFraction, sp.WheelbaseM, sp.KingpinTrackM);
        d[0] = fl; d[1] = fr; d[2] = 0.0; d[3] = 0.0;
        var toe = sp.ToeRad;
        for (int i = 0; i < 4; i++)
            if (toe[i] != 0) d[i] += (i % 2 == 1 ? 1.0 : -1.0) * toe[i];
    }
}
