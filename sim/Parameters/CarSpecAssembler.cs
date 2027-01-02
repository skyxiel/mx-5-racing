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
public static partial class CarSpecAssembler
{
    /// <param name="mass">Composed mass properties (L4), or null for the DB's own values (stock path).</param>
    /// <param name="rearTyre">Database whose tyre.* keys build the rear-axle tyre (per-axle tyre component, PM §7.2), or null.</param>
    public static CarSpec Assemble(ParameterDatabase p, SimSettings settings, MassProperties? mass = null, ParameterDatabase? rearTyre = null)
    {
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

        // Every part reads its own keys (CarSpec.<part>.cs); a missing one is noted and reported for the whole car at once.
        var spec = new CarSpec
        {
            MassKg = m,
            InertiaB = inertia,
            CgHeightM = h,
            CgToFrontAxleM = a,
            CgToRearAxleM = b,
            TrackFrontM = tf,
            TrackRearM = tr,
        };
        spec = AddSuspension(spec, p, L, yCg);
        spec = AddTyres(spec, p, settings, rearTyre);
        spec = AddPowertrain(spec, p, settings);
        double driveline = p.Scalar("transmission.driveline_inertias");
        spec = AddBrakes(spec, p);
        spec = AddSteering(spec, p);
        spec = AddAero(spec, p, settings);

        p.ThrowIfMissing();

        if (driveline != 0)
            throw new NotSupportedException("transmission.driveline_inertias != 0 is not modelled in stage 1 (drivetrain.md §4.1 lumps them as 0).");

        spec = spec with
        {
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

    /// <summary>The key's SI value, or <paramref name="fallback"/> when the base does not have it or it is UNKNOWN.</summary>
    private static double Optional(ParameterDatabase p, string key, double fallback) =>
        p.Contains(key) && !p.Entry(key).IsNull ? p.Scalar(key) : fallback;
}
