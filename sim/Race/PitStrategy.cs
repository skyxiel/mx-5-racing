using System;
using System.Collections.Generic;
using Mx5.Sim.Tyres;

namespace Mx5.Sim.Race;

/// <summary>A set of tyres a car can take: compound and dry grip against the tyres it was built with, front and rear.</summary>
public sealed record TyreSet(string Id, string Front, string Rear, double DryFront = 1, double DryRear = 1);

/// <summary>Whether a computer driver should stop, and for which tyres (ADR-067). It knows the road as it is now, not the forecast.</summary>
public static class PitStrategy
{
    /// <summary>Grip on the racing line at 30 m/s against new dry tyres on a dry road.</summary>
    public static double Grip(TyreConditions c, TyreSet s, double wear, double wetness) =>
        Math.Min(s.DryFront * c.GripOf(s.Front, wear, wetness), s.DryRear * c.GripOf(s.Rear, wear, wetness));

    /// <summary>The best set for a start on this road.</summary>
    public static TyreSet Best(TyreConditions c, IReadOnlyList<TyreSet> sets, double wetness)
    {
        var best = sets[0];
        foreach (var s in sets) if (Grip(c, s, 0, wetness) > Grip(c, best, 0, wetness) + 1e-9) best = s;
        return best;
    }

    /// <param name="wearPerLap">Wear of the worst tyre per lap so far.</param>
    /// <param name="lapsLeft">Whole laps left after the stop.</param>
    /// <param name="lossS">What a stop costs.</param>
    /// <returns>The set to take, or null to stay out.</returns>
    public static TyreSet? Decide(RaceDriver d, IReadOnlyList<TyreSet> sets, TyreSet now, double wearPerLap, int lapsLeft, double lossS)
    {
        if (lapsLeft < 1 || d.Car.Conditions is not { } c) return null;
        double worst = Math.Max(Math.Max(c.Wear[0], c.Wear[1]), Math.Max(c.Wear[2], c.Wear[3])), half = 0.5 * lapsLeft * wearPerLap;
        double Lap(TyreSet s, double wear) => d.LapTimeAt(Grip(c, s, Math.Min(wear, 1.5), c.LineWetness));
        double stay = Lap(now, worst + half), gain = lossS / lapsLeft;
        TyreSet? pick = null;
        foreach (var s in sets)
        {
            double g = stay - Lap(s, half);
            if (g > gain) { gain = g; pick = s; }
        }
        return pick;
    }
}
