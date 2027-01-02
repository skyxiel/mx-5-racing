using System;
using System.IO;
using System.Text.Json;

namespace Mx5.Sim.Parameters;

/// <summary>Numerical settings and driver aids from <c>config/sim/sim_settings.json</c> (SI after load). Not vehicle data.</summary>
public sealed record SimSettings
{
    /// <summary>Pivot guard threshold for the implicit wheel blocks (PHYSICS_MODEL §2.2.1 item 1). [-]</summary>
    public double ImplicitPivotEpsilon { get; init; }
    /// <summary>Weight of the step's end for wheel speeds and lagged slips: 0.5 = midpoint, second order; 1 = linearly implicit Euler, as before physics version 3 (PHYSICS_MODEL §2.2.1 item 1). [-]</summary>
    public double WheelSolveTheta { get; init; } = 1.0;
    /// <summary>Test-only anchor spring per corner, horizontal (ADR-028). [N/m]</summary>
    public double AnchorStiffnessNPerM { get; init; }
    /// <summary>Test-only anchor damper per corner. [N s/m]</summary>
    public double AnchorDampingNsPerM { get; init; }
    /// <summary>Driver aid default: auto clutch on launch. Game only; scenarios choose explicitly.</summary>
    public bool AutoClutchEnabledDefault { get; init; }
    /// <summary>Engine speed where the auto-clutch command reaches 0 (fully engaged). [rad/s]</summary>
    public double AutoClutchFullEngagementRadS { get; init; }
    /// <summary>Flat ground height z_g. [m]</summary>
    public double GroundHeightM { get; init; }
    /// <summary>Low-speed tread-deflection limit on the lagged slips (numerical treatment, see the settings file).</summary>
    public bool TyreLowSpeedDeflectionLimit { get; init; }
    /// <summary>Idle controller band (reciprocal gain), controller tuning, not car data (ADR-032). [rad/s]</summary>
    public double IdleControllerBandRadS { get; init; }
    /// <summary>Backward rolling speed over which the pneumatic trail changes sign. [m/s]</summary>
    public double ReverseTrailBlendMs { get; init; }
    /// <summary>Largest throttle the idle controller adds (ADR-032). [-]</summary>
    public double IdleThrottleMax { get; init; }
    /// <summary>Air density for the aero model (environment, ISA sea level, ASSUMED; PHYSICS_MODEL §7.7). [kg/m^3]</summary>
    public double AirDensityKgM3 { get; init; } = 1.225;
    /// <summary>Wheels with their own mass on springy tyres (PHYSICS_MODEL §7.16) where the car's data allows it; false = the model before physics version 3.</summary>
    public bool WheelMassModel { get; init; }
    /// <summary>Those wheels move, lean and toe the way their suspension leads them, and are round on every road (PHYSICS_MODEL §7.20); false = physics version 3.</summary>
    public bool SuspensionGeometry { get; init; }
    /// <summary>Distance between the two cams that read a kerb, as a share of the contact patch length. [-]</summary>
    public double ContactPatchCamSpacing { get; init; }
    /// <summary>Distance between the points at which the cams read the road. [m]</summary>
    public double ContactPatchSampleStepM { get; init; }

    public static SimSettings Load(string path)
    {
        using var doc = JsonDocument.Parse(File.ReadAllText(path));
        var v = doc.RootElement.GetProperty("values");
        double Get(string name)
        {
            var e = v.GetProperty(name);
            return Units.ToSi(e.GetProperty("value").GetDouble(), e.GetProperty("unit").GetString() ?? "", name);
        }
        return new SimSettings
        {
            ImplicitPivotEpsilon = Get("implicit_pivot_epsilon"),
            WheelSolveTheta = Get("wheel_solve_theta"),
            AnchorStiffnessNPerM = Get("anchor_stiffness"),
            AnchorDampingNsPerM = Get("anchor_damping"),
            AutoClutchEnabledDefault = Get("auto_clutch_enabled_default") != 0.0,
            AutoClutchFullEngagementRadS = Get("auto_clutch_full_engagement_speed"),
            GroundHeightM = Get("ground_height"),
            TyreLowSpeedDeflectionLimit = Get("tyre_low_speed_deflection_limit") != 0.0,
            IdleControllerBandRadS = Get("idle_controller_band"),
            ReverseTrailBlendMs = Get("reverse_trail_blend"),
            IdleThrottleMax = Get("idle_throttle_max"),
            AirDensityKgM3 = Get("air_density"),
            WheelMassModel = Get("wheel_mass_model") != 0.0,
            SuspensionGeometry = Get("suspension_geometry") != 0.0,
            ContactPatchCamSpacing = Get("contact_patch_cam_spacing"),
            ContactPatchSampleStepM = Get("contact_patch_sample_step"),
        };
    }

    public static SimSettings LoadDefault(string? start = null) =>
        Load(ParameterDatabase.FindRepoFile(Path.Combine("config", "sim", "sim_settings.json"), start));
}
