namespace Mx5.Sim.Parameters;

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

public sealed partial record CarSpec
{
    public AeroSpec Aero { get; init; } = new();
}

public static partial class CarSpecAssembler
{
    /// <summary>Aero (PM §7.7, ADR-034 item 3): drag from the DB's CdA; a base whose CdA is UNKNOWN gets no aero (KL-050).</summary>
    private static CarSpec AddAero(CarSpec car, ParameterDatabase p, SimSettings settings) => car with
    {
        Aero = new AeroSpec
        {
            DragAreaM2 = Optional(p, "aero.drag_area_CdA", 0),
            LiftAreaFrontM2 = Optional(p, "aero.lift_area_ClA_front", 0),
            LiftAreaRearM2 = Optional(p, "aero.lift_area_ClA_rear", 0),
            AirDensityKgM3 = settings.AirDensityKgM3,
            DragHeightAboveCgM = 0, // DB drag_application_height "= cg_height" (ASSUMED)
        },
    };
}
