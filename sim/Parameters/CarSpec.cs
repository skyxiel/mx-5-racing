using System;
using System.IO;
using System.Linq;

namespace Mx5.Sim.Parameters;

/// <summary>
/// The car, typed and in SI (PHYSICS_MODEL §1.2.1, §4.3). Built from the parameter database (B1). This file holds the body; every
/// other part has its own file with its values and how they are read: <c>CarSpec.Suspension/Steering/Tyres/Brakes/Powertrain/Aero.cs</c> (ADR-322).
/// </summary>
public sealed partial record CarSpec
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

    /// <summary>Parameters filled from the test-value file, as read (shown in telemetry headers).</summary>
    public string[] TestValuesUsed { get; init; } = [];
    public string Source { get; init; } = "";

    public double WheelbaseM => CgToFrontAxleM + CgToRearAxleM;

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
        if (HasWheelMass) Model.WheelMassModel.Check(this);
    }
}
