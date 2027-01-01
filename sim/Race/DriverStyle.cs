using System;

namespace Mx5.Sim.Race;

/// <summary>
/// How a computer driver behaves among other cars, each 0..1 with 0.5 in the middle (ADR-260). None of it changes the car or how fast
/// the driver laps alone. The sizes of the effects in <see cref="RaceDriver"/> are ASSUMED, chosen with test races.
/// </summary>
/// <param name="Aggression">Tries more passes, on less of an advantage and under braking, follows closer, and covers the inside.</param>
/// <param name="Patience">How long it follows a car it could pass before it starts to force the matter.</param>
/// <param name="Clean">Room left beside and behind other cars, giving way when it gets tight, and letting a leader by.</param>
public readonly record struct DriverStyle(double Aggression, double Patience, double Clean)
{
    public static readonly DriverStyle Middle = new(0.5, 0.5, 0.5);

    /// <summary>Seconds behind a car before this driver gets restless. 3, 15 and 75 s at 0, 0.5 and 1.</summary>
    public double WaitS => 3 * Math.Pow(25, Patience);

    /// <summary>The same style with this person's own character added. The same name always gives the same person.</summary>
    public DriverStyle For(string name, double spread = 0.15)
    {
        uint h = 2166136261;
        foreach (char c in name) h = (h ^ c) * 16777619;
        double Own(int shift) => spread * (((h >> shift) & 0xff) / 127.5 - 1);
        return new(Math.Clamp(Aggression + Own(0), 0, 1), Math.Clamp(Patience + Own(8), 0, 1), Math.Clamp(Clean + Own(16), 0, 1));
    }
}

/// <summary>One number for how good a driver is, for computer drivers and the player alike. It is the share of the tyres' grip on
/// paper the driver uses (its pace), stretched so that 0 is a beginner and 100 about the fastest a computer driver can be.</summary>
public static class Skill
{
    public const double PaceAt0 = 0.60, PaceAt100 = 0.97, MostPace = 0.97;
    public static double Of(double pace) => 100 * (pace - PaceAt0) / (PaceAt100 - PaceAt0);
    public static double Pace(double skill) => PaceAt0 + skill / 100 * (PaceAt100 - PaceAt0);
}
