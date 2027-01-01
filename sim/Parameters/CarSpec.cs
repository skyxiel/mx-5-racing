using System;
using System.IO;
using System.Linq;

namespace Mx5.Sim.Parameters;

/// <summary>One corner element (PHYSICS_MODEL §4.3 parameters), wheel-referred, SI.</summary>
public sealed record CornerSpec
{
    /// <summary>Corner point r_i in the body frame (ground level at design ride height). [m]</summary>
    public Vec3 PositionB { get; init; }
    /// <summary>Main wheel rate k_w = k_spring * MR^2 (suspension in series with the tyre once k_t is known; not yet). [N/m]</summary>
    public double WheelRateNPerM { get; init; }
    /// <summary>Compression at which the bump stop starts (delta_0 + gap). [m]</summary>
    public double BumpStopStartM { get; init; }
    /// <summary>Bump stop rate, linear. [N/m]</summary>
    public double BumpStopRateNPerM { get; init; }
    /// <summary>Compression and extension damping, wheel-referred. [N s/m]</summary>
    public double DampingBumpNsPerM { get; init; }
    public double DampingReboundNsPerM { get; init; }
    /// <summary>Bilinear damper (PHYSICS_MODEL §7.8): slope beyond the knee, wheel-referred. Not used while the knee is infinite. [N s/m]</summary>
    public double DampingBumpHighNsPerM { get; init; }
    public double DampingReboundHighNsPerM { get; init; }
    /// <summary>Knee speeds, wheel-referred. Infinite (default) = the linear damper, bitwise. [m/s]</summary>
    public double DamperKneeBumpMs { get; init; } = double.PositiveInfinity;
    public double DamperKneeReboundMs { get; init; } = double.PositiveInfinity;
    /// <summary>Compression at the design pose, delta_0 (derived so that f_k(delta_0) = static load). [m]</summary>
    public double DesignCompressionM { get; init; }
    /// <summary>Static corner load from m, a, b and lateral CG offset. [N]</summary>
    public double StaticLoadN { get; init; }

    /// <summary>Corner spring force f_k(delta): piecewise linear, continuous, 0 for delta &lt;= 0. [N]</summary>
    public double SpringForce(double compressionM)
    {
        if (compressionM <= 0) return 0;
        double f = WheelRateNPerM * compressionM;
        if (compressionM > BumpStopStartM) f += BumpStopRateNPerM * (compressionM - BumpStopStartM);
        return f;
    }

    /// <summary>Damper force at compression rate v (> 0 in bump): c1 v up to the knee, then slope c2, continuous. [N]</summary>
    public double DamperForce(double v)
    {
        bool bump = v > 0;
        double c1 = bump ? DampingBumpNsPerM : DampingReboundNsPerM;
        double knee = bump ? DamperKneeBumpMs : DamperKneeReboundMs;
        double s = Math.Abs(v);
        if (s <= knee) return c1 * v;
        double c2 = bump ? DampingBumpHighNsPerM : DampingReboundHighNsPerM;
        return Math.Sign(v) * (c1 * knee + c2 * (s - knee));
    }

    /// <summary>Stored energy of f_k from 0 to delta (for energy tests). [J]</summary>
    public double SpringEnergy(double compressionM)
    {
        if (compressionM <= 0) return 0;
        double e = 0.5 * WheelRateNPerM * compressionM * compressionM;
        if (compressionM > BumpStopStartM)
        {
            double d = compressionM - BumpStopStartM;
            e += 0.5 * BumpStopRateNPerM * d * d;
        }
        return e;
    }
}

/// <summary>Tyre model MX5-T1 parameters (docs/research/tyres.md §4-5), SI.</summary>
public sealed record TyreSpec
{
    public double NominalLoadN { get; init; }
    public double LoadClampN { get; init; }
    public double UnloadedRadiusM { get; init; }
    public double RollingRadiusM { get; init; }
    public double WidthM { get; init; }
    public double ContactPressurePa { get; init; }
    public double MuX0 { get; init; }
    public double MuY0 { get; init; }
    public double MuLoadSensX { get; init; }
    public double MuLoadSensY { get; init; }
    public double SlipStiffnessXNorm { get; init; }
    public double CorneringStiffnessYNorm { get; init; }
    public double LoadAtMaxCorneringStiffnessFactor { get; init; }
    public double SlipStiffnessXLoadFactor { get; init; }
    public double SlipRatioAtPeak { get; init; }
    public double SlipAngleAtPeakRad { get; init; }
    public double SlidingRatioX { get; init; }
    public double SlidingRatioY { get; init; }
    public double CamberMuLoss { get; init; }
    public double CamberStiffness { get; init; }
    public double RelaxationLengthLongM { get; init; }
    public double RelaxationLengthLatM { get; init; }
    public double LowSpeedBlendSpeedMs { get; init; }
    /// <summary>Backward rolling speed over which the pneumatic trail changes sign (numerical, sim_settings.json); 0 = at once. [m/s]</summary>
    public double ReverseTrailBlendMs { get; init; }
    public double LowSpeedDampingRatio { get; init; }
    /// <summary>Longitudinal carcass/tread damping ratio zeta_c on sigma dkappa'/dt, non-fading (ADR-036.1; ASSUMED). [-]</summary>
    public double CarcassDampingRatioLong { get; init; }
    public double RollingResistanceCoeff { get; init; }
    public double RollingResistanceSmoothingSpeedMs { get; init; }
    public double WheelSpinInertiaKgM2 { get; init; }
    /// <summary>Loose ground only: factor on the whole force curve (tread that digs in &gt; 1, slick &lt; 1). 1 = no tyre effect. [-]</summary>
    public double LooseGripScale { get; init; } = 1.0;
    /// <summary>Loose ground only: factor on the slip at the peak. 1 = no tyre effect. [-]</summary>
    public double LoosePeakSlipScale { get; init; } = 1.0;
}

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
    /// <summary>Four-wheel drive only: front differential and centre coupling, friction torque = preload + locking x torque through it.</summary>
    /// <summary>A centrifugal clutch (karts, ADR-180): starts to take hold at the first speed, holds fully from the second. 0 = none. [rad/s]</summary>
    public double CentrifugalStartRadS { get; init; }
    public double CentrifugalFullRadS { get; init; }
    public bool CentrifugalClutch => CentrifugalFullRadS > CentrifugalStartRadS;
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

/// <summary>Aerodynamic coefficients (PHYSICS_MODEL §7.7), SI. All zero = no aero.</summary>
public sealed record AeroSpec
{
    /// <summary>Drag area C_D A. [m^2]</summary>
    public double DragAreaM2 { get; init; }
    /// <summary>Downforce area at the front and rear axle, + = downforce. [m^2]</summary>
    public double LiftAreaFrontM2 { get; init; }
    public double LiftAreaRearM2 { get; init; }
    /// <summary>Air density. [kg/m^3]</summary>
    public double AirDensityKgM3 { get; init; }
    /// <summary>Height of the drag line above the CG (DB drag_application_height "= cg_height" gives 0). [m]</summary>
    public double DragHeightAboveCgM { get; init; }
}

/// <summary>The car, typed and in SI (PHYSICS_MODEL §1.2.1, §4.3). Built from the parameter database (B1).</summary>
public sealed record CarSpec
{
    public double MassKg { get; init; }
    /// <summary>Inertia tensor about the CG, body axes. [kg m^2]</summary>
    public Mat3 InertiaB { get; init; }
    public double CgHeightM { get; init; }
    /// <summary>CG to front axle (a) and CG to rear axle (b). [m]</summary>
    public double CgToFrontAxleM { get; init; }
    public double CgToRearAxleM { get; init; }
    public double TrackFrontM { get; init; }
    public double TrackRearM { get; init; }
    /// <summary>Wheel-referred anti-roll bar rates k_ARB (A_L = k (delta_L - delta_R)). [N/m]</summary>
    public double ArbFrontNPerM { get; init; }
    public double ArbRearNPerM { get; init; }
    public CornerSpec[] Corners { get; init; } = [];
    /// <summary>Front-axle tyre; also the rear one unless <see cref="TyreRear"/> is set (PHYSICS_MODEL §7.2).</summary>
    public TyreSpec Tyre { get; init; } = new();
    /// <summary>Rear-axle tyre when it differs from the front (per-axle tyre component); null = same as <see cref="Tyre"/>.</summary>
    public TyreSpec? TyreRear { get; init; }
    public EngineSpec Engine { get; init; } = new();
    public DrivetrainSpec Drivetrain { get; init; } = new();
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
    /// <summary>Kingpin offset x sin(caster): a front wheel moves this x sin(steer) up or down in the frame (karts, §7.18). 0 = not modelled. [m]</summary>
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
    /// <summary>Static toe per wheel FL FR RL RR, setup sign + = toe-in (PHYSICS_MODEL §7.4). [rad]</summary>
    public double[] ToeRad { get; init; } = [0, 0, 0, 0];
    /// <summary>Static camber per wheel FL FR RL RR, setup sign c (top outward +, §1.4). Acts only through the tyre camber coefficients. [rad]</summary>
    public double[] StaticCamberRad { get; init; } = [0, 0, 0, 0];
    /// <summary>Fraction of body roll reaching the wheel inclination, front and rear (PHYSICS_MODEL §7.3 epsilon). [-]</summary>
    public double CamberRollFactorFront { get; init; } = 1;
    public double CamberRollFactorRear { get; init; } = 1;
    /// <summary>Handbrake capacity per rear wheel at full lever (PHYSICS_MODEL §7.13); 0 = not modelled. [N m]</summary>
    public double HandbrakeTorqueMaxNm { get; init; }
    /// <summary>Tyre pressure setting against the standard, front and rear (PHYSICS_MODEL §7.17). Acts only with <c>Vehicle.Conditions</c>. [Pa]</summary>
    public double TyrePressureDeltaFrontPa { get; init; }
    public double TyrePressureDeltaRearPa { get; init; }
    /// <summary>Per-corner unsprung mass FL FR RL RR, recorded only: no separate dynamics until the unsprung DOF (PM §7.16). [kg]</summary>
    public double[] UnsprungMassKg { get; init; } = [];
    public AeroSpec Aero { get; init; } = new();

    /// <summary>Parameters filled from the test-value file, as read (shown in telemetry headers).</summary>
    public string[] TestValuesUsed { get; init; } = [];
    public string Source { get; init; } = "";

    public double WheelbaseM => CgToFrontAxleM + CgToRearAxleM;

    /// <summary>Tyre of corner i (FL FR RL RR).</summary>
    public TyreSpec TyreAt(int corner) => corner < 2 ? Tyre : TyreRear ?? Tyre;

    /// <summary>Loads the repository's database and stage-1 test values.</summary>
    public static CarSpec LoadDefault(string? start = null)
    {
        string db = ParameterDatabase.FindRepoFile(Path.Combine("config", "vehicle", "mx5_cup_2026.json"), start);
        string tv = ParameterDatabase.FindRepoFile(Path.Combine("config", "vehicle", "stage1_test_values.json"), start);
        return FromDatabase(ParameterDatabase.Load(db, tv), SimSettings.LoadDefault(start));
    }

    /// <summary>Builds the spec; throws <see cref="MissingParametersException"/> naming every UNKNOWN value the model needs.
    /// The idle-controller settings come from <paramref name="settings"/> (controller tuning, not car data, ADR-032).
    /// The stock path of the modification system (MODIFICATION_ARCHITECTURE §10): mass properties taken from the DB verbatim.</summary>
    public static CarSpec FromDatabase(ParameterDatabase p, SimSettings settings) => CarSpecAssembler.Assemble(p, settings);

    /// <summary>Rejects parameter sets the model cannot represent (tyres.md §4.4: r in (0,1), E &lt; 1).</summary>
    public void Validate()
    {
        foreach (var tyre in TyreRear is null ? new[] { Tyre } : new[] { Tyre, TyreRear })
        {
            foreach (var (r, name) in new[] { (tyre.SlidingRatioX, "tyre.sliding_ratio_x"), (tyre.SlidingRatioY, "tyre.sliding_ratio_y") })
                if (!(r > 0 && r < 1)) throw new FormatException($"{name} = {r} must be in (0, 1) (tyres.md §4.4).");
            if (!(tyre.LooseGripScale > 0 && tyre.LoosePeakSlipScale > 0))
                throw new FormatException("tyre loose-ground factors must be > 0.");
            var t = new Tyres.Mx5T1(tyre);
            var (ex, ey) = t.CurvatureFactorsAt(tyre.NominalLoadN);
            if (ex >= 1 || ey >= 1)
                throw new FormatException($"Tyre curvature factor E >= 1 (E_x = {ex}, E_y = {ey}): the curve would lose its single peak (tyres.md §4.4).");
        }
        if (Engine.WotSpeedRadS.Zip(Engine.WotSpeedRadS.Skip(1)).Any(z => z.Second <= z.First))
            throw new FormatException("Engine torque table speeds must be strictly ascending.");
        if (Drivetrain.GearRatios.Zip(Drivetrain.GearRatios.Skip(1)).Any(z => z.Second >= z.First))
            throw new FormatException("Gear ratios must fall strictly from 1st to top gear.");
        if (!(Drivetrain.ReverseGearRatio > 0) || !double.IsFinite(Drivetrain.ReverseGearRatio))
            throw new FormatException($"transmission.reverse_gear_ratio = {Drivetrain.ReverseGearRatio} must be a positive magnitude.");
    }
}
