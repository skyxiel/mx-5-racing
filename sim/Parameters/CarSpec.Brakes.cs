namespace Mx5.Sim.Parameters;

public sealed partial record CarSpec
{
    /// <summary>Brake torque capacity per wheel at full pedal, FL FR RL RR (rear = hardware since ADR-036.2). [N m]</summary>
    public double[] BrakeTorqueMaxNm { get; init; } = [];
    /// <summary>Electronic brake-force distribution on the rear service brakes (ADR-036.2; PHYSICS_MODEL §7.13a).</summary>
    public bool EbdEnabled { get; init; }
    /// <summary>EBD inactive below this contact speed (wheel-speed sensing cut-out; ASSUMED). [m/s]</summary>
    public double EbdCutoutSpeedMs { get; init; }
    /// <summary>ABS (idealised slip regulator, Stage D of ADR-036.2): on for the road car, off for the Cup (UNKNOWN).</summary>
    public bool AbsEnabled { get; init; }
    /// <summary>ABS target slip as a fraction of the tyre's peak slip ratio (ASSUMED). [-]</summary>
    public double AbsTargetSlipFraction { get; init; }
    /// <summary>Largest slip ratio the ABS target may reach on loose ground (calibrated, ADR-051). [-]</summary>
    public double AbsTargetSlipMax { get; init; }
    /// <summary>Handbrake capacity per rear wheel at full lever (PHYSICS_MODEL §7.13); 0 = not modelled. [N m]</summary>
    public double HandbrakeTorqueMaxNm { get; init; }
}

public static partial class CarSpecAssembler
{
    private static CarSpec AddBrakes(CarSpec car, ParameterDatabase p)
    {
        double front = p.Scalar("brakes.brake_torque_max_front_per_wheel");
        // ADR-036.2: the rear calibration stand-in (670 N m) is retired; the rear hardware torque sits behind EBD.
        double rear = p.Scalar("brakes.brake_torque_hardware_rear_per_wheel");
        return car with
        {
            BrakeTorqueMaxNm = [front, front, rear, rear],
            EbdEnabled = p.Scalar("brakes.ebd_enabled") != 0,
            EbdCutoutSpeedMs = p.Scalar("brakes.ebd_cutout_speed"),
            AbsEnabled = p.Scalar("brakes.abs_enabled") != 0,
            AbsTargetSlipFraction = p.Scalar("brakes.abs_target_slip_fraction"),
            AbsTargetSlipMax = p.Scalar("brakes.abs_target_slip_max"),
            HandbrakeTorqueMaxNm = Optional(p, "brakes.handbrake_torque_max_per_wheel", 0),
        };
    }
}
