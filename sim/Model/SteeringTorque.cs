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
}
