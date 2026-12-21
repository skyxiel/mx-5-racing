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
    public SurfaceTable Table { get; } = table;
    public ISurfaceProvider Provider { get; set; } = provider;

    /// <summary>Surface at (x, y) given the ground sample there; sliding ratios of a blend are completed with the tyre's own.</summary>
    public SurfaceContact Query(double x, double y, in GroundSample g, TyreSpec tyre)
    {
        var mix = Provider.Sample(x, y, g);
        var t = Table.BlendTyre(mix, tyre.SlidingRatioX, tyre.SlidingRatioY);
        var (h, dx, dy) = Table.RoughnessAt(mix, x, y);
        return new SurfaceContact(mix, t, h, dx, dy);
    }

    /// <summary>One surface everywhere (by name; unknown → reference).</summary>
    public static SurfaceLayer Uniform(SurfaceTable table, string name) => new(table, new UniformSurfaceProvider(table.IndexOf(name)));
}
