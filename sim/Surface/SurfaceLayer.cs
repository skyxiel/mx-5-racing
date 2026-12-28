using Mx5.Sim.Road;
using Mx5.Sim.Parameters;
using Mx5.Sim.Tyres;

namespace Mx5.Sim.Surface;

/// <summary>Everything the car needs from the surface under one contact point (PHYSICS_MODEL §4.6).</summary>
public readonly record struct SurfaceContact(SurfaceMix Mix, TyreSurface Tyre, double HeightOffsetM, double DhDx, double DhDy);

/// <summary>
/// Surface table + provider, as the vehicle uses them. <c>Vehicle.Surfaces = null</c> (the default) means "reference
/// surface everywhere" and runs the original code path unchanged.
/// </summary>
public sealed class SurfaceLayer(SurfaceTable table, ISurfaceProvider provider)
{
    /// <summary>Replaced while driving when the ground gets wetter or dries (same surfaces, other numbers).</summary>
    public SurfaceTable Table { get; set; } = table;
    public ISurfaceProvider Provider { get; set; } = provider;

    /// <summary>Ruts and patches of the trails, or null (none). Only the dirt share of a contact feels it.</summary>
    public TrailWear? Wear { get; init; }

    /// <summary>Surface at (x, y) given the ground sample there; sliding ratios of a blend are completed with the tyre's own.</summary>
    public SurfaceContact Query(double x, double y, in GroundSample g, TyreSpec tyre)
    {
        var mix = Provider.Sample(x, y, g);
        var t = Table.BlendTyre(mix, tyre.SlidingRatioX, tyre.SlidingRatioY);
        var (h, dx, dy) = Table.RoughnessAt(mix, x, y);
        if (Wear == null) return new SurfaceContact(mix, t, h, dx, dy);
        int worn = Table.IndexOf(Wear.P.Surface);
        double share = 0;
        for (int j = 0; j < mix.N; j++) if (mix.Id(j) == worn) share += mix.W(j);
        if (worn == 0 || share <= 0) return new SurfaceContact(mix, t, h, dx, dy);
        var r = Wear.At(x, y);
        t = t with { MuScale = t.MuScale * (1 + share * (r.MuFactor - 1)) };
        return new SurfaceContact(mix, t, h + share * r.HeightM, dx + share * r.Dx, dy + share * r.Dy);
    }

    /// <summary>The tyre's curve must stay valid at the lowest and highest grip the wear can give (as SurfaceTable.ValidateAgainst).</summary>
    public void ValidateWear(Mx5T1 tyre)
    {
        if (Wear == null) return;
        var worn = Table[Table.IndexOf(Wear.P.Surface)].Tyre;
        var (lo, hi) = Wear.P.MuRange;
        foreach (double f in new[] { lo, hi })
            for (double fn = 0.1 * tyre.Spec.NominalLoadN; fn <= tyre.Spec.LoadClampN; fn += 0.1 * tyre.Spec.NominalLoadN)
            {
                var (ex, ey) = tyre.CurvatureFactorsAt(fn, worn with { MuScale = worn.MuScale * f });
                if (!(ex < 1) || !(ey < 1)) throw new System.IO.InvalidDataException($"trail_wear: grip factor {f:F2} gives E_x={ex:F3}, E_y={ey:F3} (must be < 1)");
            }
    }

    /// <summary>One surface everywhere (by name; unknown → reference).</summary>
    public static SurfaceLayer Uniform(SurfaceTable table, string name) => new(table, new UniformSurfaceProvider(table.IndexOf(name)));
}
