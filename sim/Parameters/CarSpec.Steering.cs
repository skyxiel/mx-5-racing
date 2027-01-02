namespace Mx5.Sim.Parameters;

public sealed partial record CarSpec
{
    /// <summary>Road-wheel angle at full steering command (both fronts, no Ackermann in v1). [rad]</summary>
    public double RoadWheelLockRad { get; init; }
    /// <summary>Steering-wheel angle at full lock, each side, delta_H,lock (steering.md §2.2). [rad]</summary>
    public double SteeringWheelLockRad { get; init; }
    /// <summary>Overall steering ratio i_s = d delta_H / d delta_m (steering.md §2.2, constant-ratio model). [-]</summary>
    public double SteeringRatio { get; init; }
    /// <summary>Mechanical (caster) trail t_m, contact point behind the steering-axis ground point (steering.md §3.2). [m]</summary>
    public double MechanicalTrailM { get; init; }
    /// <summary>Scrub radius r_s, + when the contact point is outboard of the steering-axis ground point (steering.md §3.2). [m]</summary>
    public double ScrubRadiusM { get; init; }
    /// <summary>Kingpin offset x sin(caster): a front wheel moves this x sin(steer) up or down in the frame (karts, §7.19). 0 = not modelled. [m]</summary>
    public double SteerJackingArmM { get; init; }
    /// <summary>Ackermann fraction A (PHYSICS_MODEL §7.5): 0 parallel, 1 full Ackermann, &lt; 0 anti. [-]</summary>
    public double AckermannFraction { get; init; }
    /// <summary>Kingpin track t_k used by the Ackermann geometry. [m]</summary>
    public double KingpinTrackM { get; init; }
    /// <summary>Lock limit of the inner road wheel, each side (PHYSICS_MODEL §7.5). +Infinity = no separate limit. [rad]</summary>
    public double InnerWheelLockRad { get; init; } = double.PositiveInfinity;
    /// <summary>Caster ν and kingpin inclination σ (camber with steer, PHYSICS_MODEL §7.5). [rad]</summary>
    public double CasterRad { get; init; }
    public double KingpinInclinationRad { get; init; }
}

public static partial class CarSpecAssembler
{
    /// <summary>Keys a base may lack get the value that switches the effect off, never an invented number (PM §7).</summary>
    private static CarSpec AddSteering(CarSpec car, ParameterDatabase p) => car with
    {
        RoadWheelLockRad = p.Scalar("steering.mean_road_wheel_lock"),
        SteeringWheelLockRad = p.Scalar("steering.steering_wheel_lock_each_side"),
        SteeringRatio = p.Scalar("steering.steering_ratio"),
        MechanicalTrailM = p.Scalar("steering.mechanical_trail"),
        ScrubRadiusM = p.Scalar("steering.scrub_radius"),
        SteerJackingArmM = Optional(p, "steering.jacking_arm", 0),
        AckermannFraction = Optional(p, "steering.ackermann_fraction", 0),
        KingpinTrackM = Optional(p, "steering.kingpin_track", car.TrackFrontM),
        // Inner-wheel lock stop (PM §7.5). Absent/UNKNOWN: no stop beyond the mean lock.
        InnerWheelLockRad = Optional(p, "steering.max_wheel_angle_inner", double.PositiveInfinity),
        CasterRad = Optional(p, "steering.caster_angle", 0),
        KingpinInclinationRad = Optional(p, "steering.kingpin_inclination", 0),
    };
}
