using System;
using System.IO;
using System.Linq;

namespace Mx5.Sim.Parameters;

/// <summary>
/// Composed mass properties of a build (PHYSICS_MODEL §7.1, MODIFICATION_ARCHITECTURE §4): total mass, CG and
/// inertia about the CG in body axes. The CG is given by its distance behind the front axle (a), its lateral offset
/// (+ = left) and its height above ground at design ride height.
/// </summary>
public sealed record MassProperties(double MassKg, double CgToFrontAxleM, double CgLateralOffsetM, double CgHeightM, Mat3 InertiaCg);

/// <summary>
/// L5 of the modification pipeline (MODIFICATION_ARCHITECTURE §2.1): reads the parameters of an (effective) database
/// and assembles a <see cref="CarSpec"/>. With no <see cref="MassProperties"/> the mass, CG and inertia are the DB
/// values verbatim: that is the stock path <see cref="CarSpec.FromDatabase"/>, bit-identical by construction (§10).
/// </summary>
public static class CarSpecAssembler
{
    /// <param name="mass">Composed mass properties (L4), or null for the DB's own values (stock path).</param>
    /// <param name="rearTyre">Database whose tyre.* keys build the rear-axle tyre (per-axle tyre component, PM §7.2), or null.</param>
    public static CarSpec Assemble(ParameterDatabase p, SimSettings settings, MassProperties? mass = null, ParameterDatabase? rearTyre = null)
    {
        double g = Units.StandardGravity;
        double m = p.Scalar("dimensions_mass.sim_total_mass");
        double L = p.Scalar("dimensions_mass.wheelbase_max");
        double frontFrac = p.Scalar("dimensions_mass.front_weight_fraction_cup");
        double h = p.Scalar("dimensions_mass.cg_height");
        double yCg = p.Scalar("dimensions_mass.cg_lateral_offset");
        double tf = p.Scalar("dimensions_mass.track_front_max");
        double tr = p.Scalar("dimensions_mass.track_rear_max");
        double ixx = p.Scalar("dimensions_mass.inertia_roll_Ixx");
        double iyy = p.Scalar("dimensions_mass.inertia_pitch_Iyy");
        double izz = p.Scalar("dimensions_mass.inertia_yaw_Izz");
        double ixz = p.Scalar("dimensions_mass.inertia_product_Ixz");

        double kSpringF = p.Scalar("suspension.spring_rate_front");
        double kSpringR = p.Scalar("suspension.spring_rate_rear");
        double mrF = p.Scalar("suspension.motion_ratio_front");
        double mrR = p.Scalar("suspension.motion_ratio_rear");
        double arbF = p.Scalar("suspension.arb_front_stiffness");
        double arbR = p.Scalar("suspension.arb_rear_stiffness");
        double bsGap = p.Scalar("suspension.bump_stop_gap_from_static");
        double bsFactor = p.Scalar("suspension.bump_stop_rate_factor");
        // Per-axle linear damping ratios (ADR-032, from the Penske typical curves RR-097).
        double zetaBumpF = p.Scalar("suspension.damping_ratio_bump_front");
        double zetaRebF = p.Scalar("suspension.damping_ratio_rebound_front");
        double zetaBumpR = p.Scalar("suspension.damping_ratio_bump_rear");
        double zetaRebR = p.Scalar("suspension.damping_ratio_rebound_rear");

        // Digressive dampers (PM §7.8, ADR-250): knee speed at the wheel and the slope beyond it. Absent = straight line.
        double kneeF = Optional(p, "suspension.damper_knee_speed_front", double.PositiveInfinity), kneeR = Optional(p, "suspension.damper_knee_speed_rear", double.PositiveInfinity);
        double highF = Optional(p, "suspension.damper_high_speed_ratio_front", 1), highR = Optional(p, "suspension.damper_high_speed_ratio_rear", 1);

        var tyre = ReadTyre(p, settings);
        // A car whose rear tyres are another size has a tyre_rear group (size only; the compound is the front's, ADR-150).
        var tyreRear = rearTyre is null && !p.Contains("tyre_rear.radius_unloaded") ? null : ReadTyre(rearTyre ?? p, settings, true);
        if (tyreRear != null && p.Contains("tyre_rear.load_nominal")) tyreRear = Tyres.TyreReference.Reexpress(tyreRear, Tyres.TyreReference.ProjectReferenceLoadN);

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
        double driveline = p.Scalar("transmission.driveline_inertias");

        double brakeF = p.Scalar("brakes.brake_torque_max_front_per_wheel");
        // ADR-036.2: the rear calibration stand-in (670 N m) is retired; the rear hardware torque sits behind EBD.
        double brakeR = p.Scalar("brakes.brake_torque_hardware_rear_per_wheel");
        bool ebd = p.Scalar("brakes.ebd_enabled") != 0;
        double ebdCut = p.Scalar("brakes.ebd_cutout_speed");
        bool abs = p.Scalar("brakes.abs_enabled") != 0;
        double absFrac = p.Scalar("brakes.abs_target_slip_fraction");
        double absMax = p.Scalar("brakes.abs_target_slip_max");
        double wheelLock = p.Scalar("steering.mean_road_wheel_lock");
        double swLock = p.Scalar("steering.steering_wheel_lock_each_side");
        double ratio = p.Scalar("steering.steering_ratio");
        double trailM = p.Scalar("steering.mechanical_trail");
        double scrubM = p.Scalar("steering.scrub_radius");

        // Keys added for the modification system (PM §7). A base that lacks one gets the value that switches the
        // effect off (identity), never an invented number: the road base has no camber, handbrake or drag data.
        double ack = Optional(p, "steering.ackermann_fraction", 0);
        double kingpinTrack = Optional(p, "steering.kingpin_track", tf);
        double caster = Optional(p, "steering.caster_angle", 0);
        double kpi = Optional(p, "steering.kingpin_inclination", 0);
        // Inner-wheel lock stop (PM §7.5). Absent/UNKNOWN: no stop beyond the mean lock.
        double innerLock = Optional(p, "steering.max_wheel_angle_inner", double.PositiveInfinity);
        double camberF = Optional(p, "suspension.static_camber_front", 0);
        double camberR = Optional(p, "suspension.static_camber_rear", 0);
        double epsF = Optional(p, "suspension.camber_roll_factor_front", 1);
        double epsR = Optional(p, "suspension.camber_roll_factor_rear", 1);
        double handbrake = Optional(p, "brakes.handbrake_torque_max_per_wheel", 0);
        double unsprungF = Optional(p, "dimensions_mass.unsprung_mass_front", double.NaN);
        double unsprungR = Optional(p, "dimensions_mass.unsprung_mass_rear", double.NaN);
        // Aero (PM §7.7, ADR-034 item 3): drag from the DB's CdA; a base whose CdA is UNKNOWN gets no aero (KL-050).
        double cda = Optional(p, "aero.drag_area_CdA", 0);
        double claF = Optional(p, "aero.lift_area_ClA_front", 0);
        double claR = Optional(p, "aero.lift_area_ClA_rear", 0);

        // Static toe per tyre in mm across the measuring diameter (PM §7.4, KL-049). Absent = straight wheels.
        double toeF = Optional(p, "suspension.toe_front", 0), toeR = Optional(p, "suspension.toe_rear", 0);
        double toeD = toeF != 0 || toeR != 0 ? p.Scalar("suspension.toe_measurement_diameter") : 1;

        p.ThrowIfMissing();

        if (driveline != 0)
            throw new NotSupportedException("transmission.driveline_inertias != 0 is not modelled in stage 1 (drivetrain.md §4.1 lumps them as 0).");

        // Geometry: front weight fraction = b / L.
        double a, b;
        Mat3 inertia;
        if (mass is null)
        {
            b = frontFrac * L; a = L - b;
            inertia = new Mat3(ixx, 0, -ixz, 0, iyy, 0, -ixz, 0, izz);
        }
        else
        {
            // Composed build (L4): mass, CG and inertia replace the DB values.
            m = mass.MassKg; a = mass.CgToFrontAxleM; b = L - a; h = mass.CgHeightM; yCg = mass.CgLateralOffsetM;
            inertia = mass.InertiaCg;
        }
        double mg = m * g;
        double frontAxle = mg * b / L, rearAxle = mg * a / L;
        double leftShareF = 0.5 + yCg / tf, leftShareR = 0.5 + yCg / tr;
        double[] staticLoad = [frontAxle * leftShareF, frontAxle * (1 - leftShareF), rearAxle * leftShareR, rearAxle * (1 - leftShareR)];
        double kwF = kSpringF * mrF * mrF, kwR = kSpringR * mrR * mrR; // suspension.md §3.2: k_w = k_s MR^2
        var corners = new CornerSpec[4];
        for (int i = 0; i < 4; i++)
        {
            bool front = i < 2, left = i % 2 == 0;
            double t = front ? tf : tr;
            double kw = front ? kwF : kwR;
            double d0 = staticLoad[i] / kw;
            double mc = staticLoad[i] / g;
            double cCrit = 2.0 * Math.Sqrt(kw * mc); // suspension.md §8.3
            corners[i] = new CornerSpec
            {
                PositionB = new Vec3(front ? a : -b, (left ? 0.5 * t : -0.5 * t) - yCg, -h),
                WheelRateNPerM = kw,
                BumpStopStartM = d0 + bsGap,
                BumpStopRateNPerM = bsFactor * kw,
                DampingBumpNsPerM = (front ? zetaBumpF : zetaBumpR) * cCrit,
                DampingReboundNsPerM = (front ? zetaRebF : zetaRebR) * cCrit,
                DamperKneeBumpMs = front ? kneeF : kneeR, DamperKneeReboundMs = front ? kneeF : kneeR,
                DampingBumpHighNsPerM = (front ? zetaBumpF * highF : zetaBumpR * highR) * cCrit,
                DampingReboundHighNsPerM = (front ? zetaRebF * highF : zetaRebR * highR) * cCrit,
                DesignCompressionM = d0,
                StaticLoadN = staticLoad[i],
            };
        }

        var spec = new CarSpec
        {
            MassKg = m,
            InertiaB = inertia,
            CgHeightM = h,
            CgToFrontAxleM = a,
            CgToRearAxleM = b,
            TrackFrontM = tf,
            TrackRearM = tr,
            // Roll stiffness K_phi of a wheel-referred bar k between L and R: K_phi = k t^2, so k = K_phi / t^2.
            ArbFrontNPerM = arbF / (tf * tf),
            ArbRearNPerM = arbR / (tr * tr),
            Corners = corners,
            Tyre = tyre,
            TyreRear = tyreRear,
            Engine = engine,
            Drivetrain = drivetrain,
            BrakeTorqueMaxNm = [brakeF, brakeF, brakeR, brakeR],
            EbdEnabled = ebd,
            EbdCutoutSpeedMs = ebdCut,
            AbsEnabled = abs,
            AbsTargetSlipFraction = absFrac,
            AbsTargetSlipMax = absMax,
            SteeringWheelLockRad = swLock,
            SteeringRatio = ratio,
            MechanicalTrailM = trailM,
            ScrubRadiusM = scrubM,
            SteerJackingArmM = Optional(p, "steering.jacking_arm", 0),
            RoadWheelLockRad = wheelLock,
            AckermannFraction = ack,
            KingpinTrackM = kingpinTrack,
            InnerWheelLockRad = innerLock,
            CasterRad = caster,
            KingpinInclinationRad = kpi,
            ToeRad = [Math.Asin(toeF / toeD), Math.Asin(toeF / toeD), Math.Asin(toeR / toeD), Math.Asin(toeR / toeD)],
            StaticCamberRad = [camberF, camberF, camberR, camberR],
            CamberRollFactorFront = epsF,
            CamberRollFactorRear = epsR,
            HandbrakeTorqueMaxNm = handbrake,
            UnsprungMassKg = double.IsNaN(unsprungF) || double.IsNaN(unsprungR) ? [] : [unsprungF, unsprungF, unsprungR, unsprungR],
            Aero = new AeroSpec
            {
                DragAreaM2 = cda,
                LiftAreaFrontM2 = claF,
                LiftAreaRearM2 = claR,
                AirDensityKgM3 = settings.AirDensityKgM3,
                DragHeightAboveCgM = 0, // DB drag_application_height "= cg_height" (ASSUMED)
            },
            TestValuesUsed = p.TestValuesUsed.OrderBy(s => s, StringComparer.Ordinal).ToArray(),
            Source = $"{Path.GetFileName(p.SourcePath)} schema {p.SchemaVersion}" + (p.TestValuePath != null ? $" + {Path.GetFileName(p.TestValuePath)}" : ""),
        };
        if (Optional(p, "suspension.damper_curve_on", 0) != 0)
            spec = Garage.SuspensionSetup.WithPublishedCurve(spec, p, new System.Collections.Generic.Dictionary<string, double>());
        spec.Validate();
        return spec;
    }

    /// <summary>The DB's own mass properties (the composer's base item, PM §7.1).</summary>
    public static MassProperties BaseMassProperties(ParameterDatabase p)
    {
        double L = p.Scalar("dimensions_mass.wheelbase_max");
        double b = p.Scalar("dimensions_mass.front_weight_fraction_cup") * L;
        double ixz = p.Scalar("dimensions_mass.inertia_product_Ixz");
        var mp = new MassProperties(p.Scalar("dimensions_mass.sim_total_mass"), L - b,
            p.Scalar("dimensions_mass.cg_lateral_offset"), p.Scalar("dimensions_mass.cg_height"),
            new Mat3(p.Scalar("dimensions_mass.inertia_roll_Ixx"), 0, -ixz, 0, p.Scalar("dimensions_mass.inertia_pitch_Iyy"), 0, -ixz, 0, p.Scalar("dimensions_mass.inertia_yaw_Izz")));
        p.ThrowIfMissing();
        return mp;
    }

    private static TyreSpec ReadTyre(ParameterDatabase p, SimSettings settings, bool rear = false)
    {
        double Size(string key) => p.Scalar(rear && p.Contains("tyre_rear." + key) ? "tyre_rear." + key : "tyre." + key);
        return new()
        {
            NominalLoadN = Size("load_nominal"),
            LoadClampN = Size("load_clamp_model"),
            UnloadedRadiusM = Size("radius_unloaded"),
            RollingRadiusM = Size("radius_effective_rolling"),
            WidthM = Size("width"),
            ContactPressurePa = Size("contact_pressure"),
            MuX0 = p.Scalar("tyre.mu_x_peak_nominal"),
            MuY0 = p.Scalar("tyre.mu_y_peak_nominal"),
            MuLoadSensX = p.Scalar("tyre.mu_load_sensitivity_x"),
            MuLoadSensY = p.Scalar("tyre.mu_load_sensitivity_y"),
            SlipStiffnessXNorm = p.Scalar("tyre.slip_stiffness_x_normalised"),
            CorneringStiffnessYNorm = p.Scalar("tyre.cornering_stiffness_y_normalised"),
            LoadAtMaxCorneringStiffnessFactor = p.Scalar("tyre.load_at_max_cornering_stiffness_factor"),
            SlipStiffnessXLoadFactor = p.Scalar("tyre.slip_stiffness_x_load_factor"),
            SlipRatioAtPeak = p.Scalar("tyre.slip_ratio_at_peak"),
            SlipAngleAtPeakRad = p.Scalar("tyre.slip_angle_at_peak"),
            SlidingRatioX = p.Scalar("tyre.sliding_ratio_x"),
            SlidingRatioY = p.Scalar("tyre.sliding_ratio_y"),
            CamberMuLoss = p.Scalar("tyre.camber_mu_loss"),
            CamberStiffness = p.Scalar("tyre.camber_stiffness"),
            RelaxationLengthLongM = p.Scalar("tyre.relaxation_length_long"),
            RelaxationLengthLatM = p.Scalar("tyre.relaxation_length_lat"),
            LowSpeedBlendSpeedMs = p.Scalar("tyre.low_speed_blend_speed"),
            ReverseTrailBlendMs = settings.ReverseTrailBlendMs,
            LowSpeedDampingRatio = p.Scalar("tyre.low_speed_damping_ratio"),
            CarcassDampingRatioLong = p.Scalar("tyre.carcass_damping_ratio_long"),
            RollingResistanceCoeff = p.Scalar("tyre.rolling_resistance_coeff"),
            RollingResistanceSmoothingSpeedMs = p.Scalar("tyre.rolling_resistance_smoothing_speed"),
            WheelSpinInertiaKgM2 = Size("wheel_spin_inertia"),
            LooseGripScale = p.Scalar(Tyres.TyreReference.LooseGripKey),
            LoosePeakSlipScale = p.Scalar(Tyres.TyreReference.LoosePeakSlipKey),
        };
    }

    /// <summary>The key's SI value, or <paramref name="fallback"/> when the base does not have it or it is UNKNOWN.</summary>
    private static double Optional(ParameterDatabase p, string key, double fallback) =>
        p.Contains(key) && !p.Entry(key).IsNull ? p.Scalar(key) : fallback;
}
