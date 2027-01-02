using System.Linq;

namespace Mx5.Sim.Parameters;

/// <summary>Engine (docs/research/engine.md), SI.</summary>
public sealed record EngineSpec
{
    /// <summary>Full-load torque knots (engine speed [rad/s], torque [N m]), ascending.</summary>
    public double[] WotSpeedRadS { get; init; } = [];
    public double[] WotTorqueNm { get; init; } = [];
    public double InertiaKgM2 { get; init; }
    public double ClosedThrottleC0Nm { get; init; }
    public double ClosedThrottleC1NmSPerRad { get; init; }
    public double ClosedThrottleC2NmS2PerRad2 { get; init; }
    public double ThrottleTimeConstantS { get; init; }
    public double IdleSpeedRadS { get; init; }
    public double StallSpeedRadS { get; init; }
    public double RevLimitRadS { get; init; }
    public double LimiterHysteresisRadS { get; init; }
    /// <summary>Idle controller band, from sim settings (controller tuning, not car data, ADR-032). [rad/s]</summary>
    public double IdleControllerBandRadS { get; init; }
    /// <summary>Idle controller throttle clamp, from sim settings (ADR-032). [-]</summary>
    public double IdleThrottleMax { get; init; }
}

/// <summary>SADEV gearbox, final drive, clutch, LSD (docs/research/drivetrain.md, differential.md), SI.</summary>
public sealed record DrivetrainSpec
{
    /// <summary>Gearbox ratios 1st..6th (input to output). [-]</summary>
    public double[] GearRatios { get; init; } = [];
    /// <summary>Gear number of reverse; 0 = neutral, 1..n forward.</summary>
    public const int Reverse = -1;
    /// <summary>Reverse gearbox ratio, magnitude (> 0). The real SADEV value is UNKNOWN: a marked test value (ASSUMED = 1st),
    /// or the car's own 1st-gear ratio when its data has no reverse entry. [-]</summary>
    public double ReverseGearRatio { get; init; }
    /// <summary>Reverse can be selected from neutral only below this |forward speed|. ASSUMED sim rule (walking pace), not car
    /// data: the real dog-box/ECU interlock is UNKNOWN. [m/s]</summary>
    public double ReverseSelectMaxSpeedMs { get; init; } = 1.0;
    public double FinalDriveRatio { get; init; }
    /// <summary>Overall efficiency eta_n = mesh^2 * hypoid (drivetrain.md §3.2). [-]</summary>
    public double Efficiency { get; init; }
    public double ClutchCapacityNm { get; init; }
    public double ShiftTimeUpS { get; init; }
    public double ShiftTimeDownS { get; init; }
    public double BlipBandRadS { get; init; }
    public double LsdPreloadNm { get; init; }
    public double LsdLockingAccel { get; init; }
    public double LsdLockingDecel { get; init; }
    /// <summary>Differential type (PHYSICS_MODEL §7.9): the clutch-pack friction law (covers open, 1/1.5/2-way and Torsen
    /// as parameter sets) or a spool / welded diff (rear wheels rigidly coupled). Default: the stock clutch-pack LSD.</summary>
    public DiffType DiffType { get; init; } = DiffType.ClutchPack;
    /// <summary>Which axles are driven (ADR-150). The Lsd values belong to the driven axle, with four-wheel drive to the rear one.</summary>
    public DriveLayout Layout { get; init; } = DriveLayout.Rear;
    /// <summary>A centrifugal clutch (karts, ADR-270): starts to take hold at the first speed, holds fully from the second. 0 = none. [rad/s]</summary>
    public double CentrifugalStartRadS { get; init; }
    public double CentrifugalFullRadS { get; init; }
    public bool CentrifugalClutch => CentrifugalFullRadS > CentrifugalStartRadS;
    /// <summary>Four-wheel drive only: front differential and centre coupling, friction torque = preload + locking x torque through it.</summary>
    public double FrontLsdPreloadNm { get; init; }
    public double FrontLsdLocking { get; init; }
    public double CentrePreloadNm { get; init; }
    public double CentreLocking { get; init; }

    /// <remarks>Engine speed / carrier speed; negative in reverse (-1). Neutral (0) has no ratio.</remarks>
    public double OverallRatio(int gear) => gear == Reverse ? -ReverseGearRatio * FinalDriveRatio : GearRatios[gear - 1] * FinalDriveRatio;
    public int GearCount => GearRatios.Length;
}

/// <summary>Differential types (PHYSICS_MODEL §7.9). Open, 1-, 1.5-, 2-way and Torsen are parameter sets of <see cref="ClutchPack"/>.</summary>
public enum DiffType { ClutchPack, Spool }

/// <summary>Driven axles. All = a 50:50 centre differential with a friction coupling across it.</summary>
public enum DriveLayout { Rear, Front, All }

public sealed partial record CarSpec
{
    public EngineSpec Engine { get; init; } = new();
    public DrivetrainSpec Drivetrain { get; init; } = new();
}

public static partial class CarSpecAssembler
{
    private static CarSpec AddPowertrain(CarSpec car, ParameterDatabase p, SimSettings settings)
    {
        var wotHigh = p.Rows("engine.wot_torque_curve_4000_7500");
        var wotLow = p.Rows("engine.wot_torque_curve_below_4000");
        var wot = wotLow.Concat(wotHigh).ToArray();
        var engine = new EngineSpec
        {
            WotSpeedRadS = wot.Select(r => r[0]).ToArray(),
            WotTorqueNm = wot.Select(r => r[1]).ToArray(),
            InertiaKgM2 = p.Scalar("engine.rotating_inertia"),
            ClosedThrottleC0Nm = p.Scalar("engine.closed_throttle_c0"),
            ClosedThrottleC1NmSPerRad = p.Scalar("engine.closed_throttle_c1"),
            ClosedThrottleC2NmS2PerRad2 = p.Scalar("engine.closed_throttle_c2"),
            ThrottleTimeConstantS = p.Scalar("engine.throttle_time_constant"),
            IdleSpeedRadS = p.Scalar("engine.idle_speed"),
            StallSpeedRadS = p.Scalar("engine.stall_speed"),
            RevLimitRadS = p.Scalar("engine.rev_limit"),
            LimiterHysteresisRadS = p.Scalar("engine.limiter_hysteresis"),
            IdleControllerBandRadS = settings.IdleControllerBandRadS,
            IdleThrottleMax = Optional(p, "engine.idle_throttle_max", settings.IdleThrottleMax),
        };

        double mesh = p.Scalar("transmission.efficiency_per_gear_mesh");
        double hypoid = p.Scalar("transmission.efficiency_hypoid");
        double[] gears = p.Vector("transmission.gear_ratios_1st_to_6th");
        var drivetrain = new DrivetrainSpec
        {
            GearRatios = gears,
            // Real reverse ratios are UNKNOWN: the Cup car has a marked test value, a gearbox without one uses its own 1st gear.
            ReverseGearRatio = Optional(p, "transmission.reverse_gear_ratio", gears.Length > 0 ? gears[0] : double.NaN),
            FinalDriveRatio = p.Scalar("transmission.ring_and_pinion"),
            Efficiency = mesh * mesh * hypoid, // drivetrain.md §3.2: two meshes in every gear (reading A) x hypoid
            ClutchCapacityNm = p.Scalar("transmission.clutch_torque_capacity"),
            ShiftTimeUpS = p.Scalar("transmission.shift_time_up"),
            ShiftTimeDownS = p.Scalar("transmission.shift_time_down"),
            BlipBandRadS = p.Scalar("transmission.blip_band"),
            LsdPreloadNm = p.Scalar("transmission.lsd_preload"),
            LsdLockingAccel = p.Scalar("transmission.lsd_locking_coefficient_accel"),
            LsdLockingDecel = p.Scalar("transmission.lsd_locking_coefficient_decel"),
            // Absent = rear-wheel drive, as every car before ADR-150. 0 rear, 1 front, 2 all.
            Layout = (DriveLayout)(int)Optional(p, "transmission.driven_axles", 0),
            DiffType = Optional(p, "transmission.solid_axle", 0) != 0 ? DiffType.Spool : DiffType.ClutchPack,
            CentrifugalStartRadS = Optional(p, "transmission.centrifugal_clutch_start", 0),
            CentrifugalFullRadS = Optional(p, "transmission.centrifugal_clutch_full", 0),
            FrontLsdPreloadNm = Optional(p, "transmission.front_lsd_preload", 0),
            FrontLsdLocking = Optional(p, "transmission.front_lsd_locking_coefficient", 0),
            CentrePreloadNm = Optional(p, "transmission.centre_coupling_preload", 0),
            CentreLocking = Optional(p, "transmission.centre_coupling_locking_coefficient", 0),
        };
        return car with { Engine = engine, Drivetrain = drivetrain };
    }
}
