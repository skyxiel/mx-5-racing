namespace Mx5.Sim.Parameters;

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
    /// <summary>Grip lost with lean: mu_y / (1 + this x sin^2 lean) (PHYSICS_MODEL §7.20.4). 0 = none. [1/rad^2]</summary>
    public double CamberMuLoss { get; init; }
    /// <summary>Side force per lean and load without slip, towards the side the wheel leans to. 0 = none. [1/rad]</summary>
    public double CamberStiffness { get; init; }
    /// <summary>Share of that force which is left at the limit of grip. [-]</summary>
    public double CamberThrustAtPeak { get; init; }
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
    /// <summary>Vertical stiffness k_t at the tyre's standard warm pressure (PHYSICS_MODEL §7.16). 0 = not known: the corner then has no wheel mass. [N/m]</summary>
    public double VerticalStiffnessNPerM { get; init; }
    /// <summary>Vertical damping c_t of the rolling tyre. [N s/m]</summary>
    public double VerticalDampingNsPerM { get; init; }
    /// <summary>Relative change of k_t per relative change of gauge pressure. [-]</summary>
    public double VerticalStiffnessPressureGain { get; init; }
    /// <summary>Loose ground only: factor on the whole force curve (tread that digs in &gt; 1, slick &lt; 1). 1 = no tyre effect. [-]</summary>
    public double LooseGripScale { get; init; } = 1.0;
    /// <summary>Loose ground only: factor on the slip at the peak. 1 = no tyre effect. [-]</summary>
    public double LoosePeakSlipScale { get; init; } = 1.0;
}

public sealed partial record CarSpec
{
    /// <summary>Front-axle tyre; also the rear one unless <see cref="TyreRear"/> is set (PHYSICS_MODEL §7.2).</summary>
    public TyreSpec Tyre { get; init; } = new();
    /// <summary>Rear-axle tyre when it differs from the front (per-axle tyre component); null = same as <see cref="Tyre"/>.</summary>
    public TyreSpec? TyreRear { get; init; }
    /// <summary>Tyre pressure setting against the standard, front and rear (PHYSICS_MODEL §7.17). Acts only with <c>Vehicle.Conditions</c>. [Pa]</summary>
    public double TyrePressureDeltaFrontPa { get; init; }
    public double TyrePressureDeltaRearPa { get; init; }

    /// <summary>Tyre of corner i (FL FR RL RR).</summary>
    public TyreSpec TyreAt(int corner) => corner < 2 ? Tyre : TyreRear ?? Tyre;
}

public static partial class CarSpecAssembler
{
    /// <param name="rearTyre">Database whose tyre.* keys build the rear-axle tyre, or null.</param>
    private static CarSpec AddTyres(CarSpec car, ParameterDatabase p, SimSettings settings, ParameterDatabase? rearTyre)
    {
        var tyre = ReadTyre(p, settings);
        // A car whose rear tyres are another size has a tyre_rear group (size only; the compound is the front's, ADR-150).
        var tyreRear = rearTyre is null && !p.Contains("tyre_rear.radius_unloaded") ? null : ReadTyre(rearTyre ?? p, settings, true);
        if (tyreRear != null && p.Contains("tyre_rear.load_nominal")) tyreRear = Tyres.TyreReference.Reexpress(tyreRear, Tyres.TyreReference.ProjectReferenceLoadN);
        return car with { Tyre = tyre, TyreRear = tyreRear };
    }

    private static TyreSpec ReadTyre(ParameterDatabase p, SimSettings settings, bool rear = false)
    {
        string SizeKey(string key) => rear && p.Contains("tyre_rear." + key) ? "tyre_rear." + key : "tyre." + key;
        double Size(string key) => p.Scalar(SizeKey(key));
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
            CamberThrustAtPeak = Optional(p, "tyre.camber_thrust_at_peak", 0),
            RelaxationLengthLongM = p.Scalar("tyre.relaxation_length_long"),
            RelaxationLengthLatM = p.Scalar("tyre.relaxation_length_lat"),
            LowSpeedBlendSpeedMs = p.Scalar("tyre.low_speed_blend_speed"),
            ReverseTrailBlendMs = settings.ReverseTrailBlendMs,
            LowSpeedDampingRatio = p.Scalar("tyre.low_speed_damping_ratio"),
            CarcassDampingRatioLong = p.Scalar("tyre.carcass_damping_ratio_long"),
            RollingResistanceCoeff = p.Scalar("tyre.rolling_resistance_coeff"),
            RollingResistanceSmoothingSpeedMs = p.Scalar("tyre.rolling_resistance_smoothing_speed"),
            WheelSpinInertiaKgM2 = Size("wheel_spin_inertia"),
            VerticalStiffnessNPerM = Optional(p, SizeKey("vertical_stiffness"), 0),
            VerticalDampingNsPerM = Optional(p, SizeKey("vertical_damping"), 0),
            VerticalStiffnessPressureGain = Optional(p, "tyre.vertical_stiffness_pressure_gain", 0),
            LooseGripScale = p.Scalar(Tyres.TyreReference.LooseGripKey),
            LoosePeakSlipScale = p.Scalar(Tyres.TyreReference.LoosePeakSlipKey),
        };
    }
}
