using System;

namespace Mx5.Sim.Road;

/// <summary>Surface identifiers. Stage 1 uses one grip level everywhere; the id is reported only (KL-023).</summary>
public static class SurfaceId
{
    public const int Road = 0;
    /// <summary>Beyond the road edge (grass/run-off). Height there follows the fallback of <see cref="RoadSurface"/>.</summary>
    public const int OffRoad = 1;
}

/// <summary>Ground under one horizontal position (ISO earth frame). Normal is a unit vector pointing up.</summary>
public readonly record struct GroundSample(double Height, Vec3 Normal, int Surface, double StationM, double LateralM);

/// <summary>
/// Ground query used by the contact model (PHYSICS_MODEL §4.4). Implementations are pure functions of (x, y)
/// apart from the search hint, which only speeds the search up and never changes a well-posed answer.
/// </summary>
public interface IGround
{
    /// <param name="hint">Per-caller search hint (e.g. one per wheel); −1 = none. Updated in place.</param>
    GroundSample Sample(double x, double y, ref int hint);

    /// <summary>
    /// True when the ground within <paramref name="reachM"/> of (x, y) has shapes too short for a tyre to follow at one point, such as a
    /// kerb. The tyre then reads it over its length (<see cref="Tyres.ContactPatch"/>). Default: smooth everywhere.
    /// </summary>
    bool HasDetail(double x, double y, double reachM, int hint) => false;
}

/// <summary>Horizontal plane z = height (the stage-1 ground; reproduces the previous <c>GroundHeightM</c> behaviour exactly).</summary>
public sealed class FlatGround(double heightM) : IGround
{
    public double HeightM { get; } = heightM;

    public GroundSample Sample(double x, double y, ref int hint) => new(HeightM, Vec3.UnitZ, SurfaceId.Road, double.NaN, double.NaN);
}
