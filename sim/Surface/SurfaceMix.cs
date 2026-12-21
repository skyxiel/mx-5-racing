using System;

namespace Mx5.Sim.Surface;

/// <summary>
/// Up to four surfaces with weights that sum to 1 (a blend at a boundary, PHYSICS_MODEL §4.6). Value type, no
/// allocation. Ids index a <see cref="SurfaceTable"/>.
/// </summary>
public struct SurfaceMix
{
    public int N;
    public int I0, I1, I2, I3;
    public double W0, W1, W2, W3;

    public readonly int Id(int j) => j switch { 0 => I0, 1 => I1, 2 => I2, _ => I3 };
    public readonly double W(int j) => j switch { 0 => W0, 1 => W1, 2 => W2, _ => W3 };

    /// <summary>One surface, weight 1.</summary>
    public static SurfaceMix Pure(int id) => new() { N = 1, I0 = id, W0 = 1.0 };

    /// <summary>(1 − w)·a + w·b; collapses to a pure mix when w is 0 or 1 or a == b.</summary>
    public static SurfaceMix Pair(int a, int b, double w)
    {
        if (a == b || w <= 0) return Pure(a);
        if (w >= 1) return Pure(b);
        return new SurfaceMix { N = 2, I0 = a, W0 = 1 - w, I1 = b, W1 = w };
    }

    /// <summary>Adds weight to a surface (merging equal ids). Used by the providers to build bilinear mixes.</summary>
    public void Add(int id, double w)
    {
        if (w <= 0) return;
        for (int j = 0; j < N; j++)
            if (Id(j) == id)
            {
                switch (j) { case 0: W0 += w; break; case 1: W1 += w; break; case 2: W2 += w; break; default: W3 += w; break; }
                return;
            }
        if (N >= 4) throw new InvalidOperationException("SurfaceMix holds at most four surfaces");
        switch (N) { case 0: I0 = id; W0 = w; break; case 1: I1 = id; W1 = w; break; case 2: I2 = id; W2 = w; break; default: I3 = id; W3 = w; break; }
        N++;
    }

    /// <summary>Scales a mix by <paramref name="s"/> and adds it (nesting providers: road over terrain).</summary>
    public void AddScaled(in SurfaceMix other, double s)
    {
        for (int j = 0; j < other.N; j++) Add(other.Id(j), s * other.W(j));
    }
}

/// <summary>Smooth weight 0 → 1 as d goes from −w/2 to +w/2 (C1 smoothstep); a step when w = 0.</summary>
public static class Blend
{
    public static double Edge(double d, double widthM)
    {
        if (widthM <= 0) return d >= 0 ? 1.0 : 0.0;
        double t = Math.Clamp(d / widthM + 0.5, 0.0, 1.0);
        return t * t * (3.0 - 2.0 * t);
    }
}
