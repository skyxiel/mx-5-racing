using System;

namespace Mx5.Sim.Model;

/// <summary>
/// Steering-axis (kingpin) moments and the torque the tyres put on the steering wheel
/// (PHYSICS_MODEL §4.5, steering.md §3.2–3.3). ISO signs: + = tends to steer LEFT / turn the rim
/// counter-clockwise as the driver sees it.
///
/// Small-angle decomposition, per front wheel i (s_i = +1 left, −1 right):
///   M_k,i = M_z,i − t_m F_y,i − s_i r_s F_x,i
/// Weight jacking (KPI/caster, steering.md §3.2 M_N) is NOT included: the axis geometry is UNKNOWN (KL-030).
/// Rim torque by virtual work with a constant overall ratio and A_k = 0 (∂δ_i/∂δ_H = 1/i_s):
///   T_sw = (M_k,FL + M_k,FR) / i_s
/// T_sw is the torque the tyres apply at the car's steering wheel, i.e. what the rim does to the driver's
/// hands with no power assist. In a steady left turn it is negative: it pulls the rim back toward centre.
/// No EPS gain, friction, inertia or end stop here: those are device-side (godot FFB, steering.md §4.2).
/// </summary>
public static class SteeringTorque
{
    /// <summary>Moment about the steering axis of front wheel on side <paramref name="side"/> (+1 left, −1 right). [N m]</summary>
    public static double KingpinMoment(double mzNm, double fxN, double fyN, double mechanicalTrailM, double scrubRadiusM, int side) =>
        mzNm - mechanicalTrailM * fyN - side * scrubRadiusM * fxN;

    /// <summary>Torque at the steering wheel from both front kingpin moments, constant overall ratio. [N m]</summary>
    public static double RimTorque(double kingpinLeftNm, double kingpinRightNm, double steeringRatio) =>
        (kingpinLeftNm + kingpinRightNm) / steeringRatio;

    /// <summary>
    /// The largest rim torque this car's front tyres can be expected to give on dry tarmac [N m]: both front wheels at the slip
    /// angle where |M_z| + t_m F_y peaks, each carrying its static load, a share for braking into a corner and the downforce at
    /// 45 m/s. Used only to scale the force feedback to the car, never in the physics.
    /// </summary>
    public static double PeakEstimate(Parameters.CarSpec car)
    {
        const double brakingShare = 1.25, speed = 45;  // ASSUMED: a comfort scale, not car data
        var tyre = new Tyres.Mx5T1(car.Tyre);
        double load = car.Corners[0].StaticLoadN * brakingShare + Math.Max(0, 0.25 * car.Aero.AirDensityKgM3 * speed * speed * car.Aero.LiftAreaFrontM2);
        double peak = 0;
        for (double deg = 0.25; deg <= 15; deg += 0.25)
        {
            double q = Math.Tan(deg * Math.PI / 180);
            var f = tyre.Evaluate(load, 0, q, 0, 25, -q * 25, 0, 25 / car.Tyre.RollingRadiusM, load / 9.81);
            peak = Math.Max(peak, Math.Abs(2 * f.Mz - 2 * car.MechanicalTrailM * f.Fy) / car.SteeringRatio);
        }
        return peak;
    }
}
