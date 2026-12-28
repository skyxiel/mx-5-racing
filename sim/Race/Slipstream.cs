using System;

namespace Mx5.Sim.Race;

/// <summary>Less drag behind another car (ADR-068, RR-265). The size close up is in line with wind-tunnel platoons; how it fades
/// with distance and to the side is ASSUMED. The car in front is not helped, and there is no side wind or loss of downforce.</summary>
public static class Slipstream
{
    public const double Most = 0.30, FadeLengths = 4, SlowestMs = 12;

    /// <summary>Drag left for a car at speed v with another one <paramref name="gapM"/> in front (bumper to bumper) and <paramref name="sideM"/> to the side.</summary>
    public static double Share(double gapM, double sideM, double lengthM, double widthM, double v)
    {
        if (gapM < 0 || v < SlowestMs) return 1;
        double wide = widthM * (1 + 0.12 * gapM / lengthM);                         // the wake widens
        double beside = Math.Clamp(1.5 - Math.Abs(sideM) / wide, 0, 1);
        return 1 - Most * Math.Exp(-gapM / lengthM / FadeLengths) * beside;
    }
}
