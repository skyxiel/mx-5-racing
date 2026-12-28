using System;

namespace Mx5Racing;

/// <summary>For the debug menu (ADR-081).</summary>
public partial class SimVehicleAdapter
{
    /// <summary>All four tyres as if driven until this much of the tread was gone, 0 .. 1.</summary>
    public void WearTyres(double worn)
    {
        if (_vehicle?.Conditions is { } c) Array.Fill(c.Wear, Math.Clamp(worn, 0, 1));
    }

    /// <summary>Self-test: length of the shape that hits things. [m]</summary>
    public double BodyLengthM() => 2 * BodyHalfSize().Length;
}
