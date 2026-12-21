using System;
using System.Collections.Generic;

namespace Mx5.Sim;

/// <summary>
/// Unit conversion at boundary B1 (config import), PHYSICS_MODEL §1.2 / §1.2.1.
/// Every factor is defined exactly once, here. All factors are EXACT by definition.
/// </summary>
public static class Units
{
    // Conversion factors (PHYSICS_MODEL §1.2, rows C1..C24). EXACT.
    public const double KmhToMs = 1.0 / 3.6;                       // C1
    public const double MphToMs = 0.44704;                         // C3
    public const double RpmToRadS = 2.0 * Math.PI / 60.0;          // C4
    public const double RadSToRpm = 60.0 / (2.0 * Math.PI);        // C5
    public const double DegToRad = Math.PI / 180.0;                // C6
    public const double RadToDeg = 180.0 / Math.PI;                // C7
    public const double InToM = 0.0254;                            // C8
    public const double LbToKg = 0.45359237;                       // C9
    public const double LbfToN = 4.4482216152605;                  // C10
    public const double LbfPerInToNPerM = LbfToN / InToM;          // C11 (= 175.126835246...)
    public const double PsiToPa = LbfToN / (InToM * InToM);        // C12 (= 6894.75729317...)
    public const double BarToPa = 1.0e5;                           // C13
    public const double KPaToPa = 1.0e3;                           // C13
    public const double HpToW = 745.69987158227;                   // C14 (mechanical hp)
    public const double PsToW = 735.49875;                         // C15
    public const double KwToW = 1.0e3;                             // C16
    public const double CelsiusOffsetK = 273.15;                   // C17 (offset, not factor)
    public const double StandardGravity = 9.80665;                 // C18 and §1.1 g (ASSUMPTION: standard gravity)
    public const double MmToM = 1.0e-3;                            // C23
    public const double LbfFtToNm = LbfToN * 0.3048;               // C24 (= 1.3558179483314004)

    /// <summary>Physical dimension of a unit string, used to reject a unit on the wrong field.</summary>
    public enum Dimension
    {
        Length, Area, Volume, Mass, Inertia, Time, Force, LinearStiffness, LinearDamping, Torque,
        TorsionalStiffness, TorsionalDamping, TorqueQuadratic, Angle, InverseAngle, InverseAngleSquared,
        AngularSpeed, Speed, Acceleration, Pressure, Power, Temperature, Density, Dimensionless, Count, Text,
    }

    private sealed record UnitDef(Dimension Dim, double Factor, double Offset = 0.0);

    // §1.2.1 table, plus the extra strings the parameter database's "conventions.units" declares
    // (1/rad, 1/rad^2, N*m*s^2/rad^2). Exactly these spellings are accepted; anything else is rejected.
    private static readonly Dictionary<string, UnitDef> Table = new(StringComparer.Ordinal)
    {
        ["m"] = new(Dimension.Length, 1.0),
        ["mm"] = new(Dimension.Length, MmToM),
        ["in"] = new(Dimension.Length, InToM),
        ["m^2"] = new(Dimension.Area, 1.0),
        ["m^3"] = new(Dimension.Volume, 1.0),
        ["kg"] = new(Dimension.Mass, 1.0),
        ["lb"] = new(Dimension.Mass, LbToKg),
        ["kg*m^2"] = new(Dimension.Inertia, 1.0),
        ["s"] = new(Dimension.Time, 1.0),
        ["N"] = new(Dimension.Force, 1.0),
        ["N/m"] = new(Dimension.LinearStiffness, 1.0),
        ["lbf/in"] = new(Dimension.LinearStiffness, LbfPerInToNPerM),
        ["N*s/m"] = new(Dimension.LinearDamping, 1.0),
        ["N*m"] = new(Dimension.Torque, 1.0),
        ["lbf*ft"] = new(Dimension.Torque, LbfFtToNm),
        ["N*m/rad"] = new(Dimension.TorsionalStiffness, 1.0),
        ["N*m*s/rad"] = new(Dimension.TorsionalDamping, 1.0),
        ["N*m*s^2/rad^2"] = new(Dimension.TorqueQuadratic, 1.0),
        ["rad"] = new(Dimension.Angle, 1.0),
        ["deg"] = new(Dimension.Angle, DegToRad),
        ["1/rad"] = new(Dimension.InverseAngle, 1.0),
        ["1/rad^2"] = new(Dimension.InverseAngleSquared, 1.0),
        ["rad/s"] = new(Dimension.AngularSpeed, 1.0),
        ["rpm"] = new(Dimension.AngularSpeed, RpmToRadS),
        ["m/s"] = new(Dimension.Speed, 1.0),
        ["km/h"] = new(Dimension.Speed, KmhToMs),
        ["mph"] = new(Dimension.Speed, MphToMs),
        ["m/s^2"] = new(Dimension.Acceleration, 1.0),
        ["Pa"] = new(Dimension.Pressure, 1.0),
        ["kPa"] = new(Dimension.Pressure, KPaToPa),
        ["bar"] = new(Dimension.Pressure, BarToPa),
        ["psi"] = new(Dimension.Pressure, PsiToPa),
        ["W"] = new(Dimension.Power, 1.0),
        ["kW"] = new(Dimension.Power, KwToW),
        ["hp"] = new(Dimension.Power, HpToW),
        ["PS"] = new(Dimension.Power, PsToW),
        ["K"] = new(Dimension.Temperature, 1.0),
        ["degC"] = new(Dimension.Temperature, 1.0, CelsiusOffsetK),
        ["kg/m^3"] = new(Dimension.Density, 1.0),
        ["none"] = new(Dimension.Dimensionless, 1.0),
        ["teeth"] = new(Dimension.Count, 1.0),
        ["text"] = new(Dimension.Text, double.NaN),
    };

    /// <summary>True if <paramref name="unit"/> is one of the accepted unit strings.</summary>
    public static bool IsKnown(string unit) => Table.ContainsKey(unit);

    /// <summary>Dimension of an accepted unit string; throws for an unknown one.</summary>
    public static Dimension DimensionOf(string unit, string parameterName) =>
        Table.TryGetValue(unit, out var d)
            ? d.Dim
            : throw new FormatException($"Parameter '{parameterName}': unknown unit '{unit}' (PHYSICS_MODEL §1.2.1).");

    /// <summary>Converts a value in <paramref name="unit"/> to SI. Throws, naming the parameter, on an unknown or text unit.</summary>
    public static double ToSi(double value, string unit, string parameterName)
    {
        if (!Table.TryGetValue(unit, out var d))
            throw new FormatException($"Parameter '{parameterName}': unknown unit '{unit}' (PHYSICS_MODEL §1.2.1).");
        if (d.Dim == Dimension.Text)
            throw new FormatException($"Parameter '{parameterName}': unit 'text' is not numeric.");
        if (d.Dim == Dimension.Count && (value != Math.Floor(value) || value <= 0))
            throw new FormatException($"Parameter '{parameterName}': tooth count {value} is not a positive integer.");
        return value * d.Factor + d.Offset;
    }

    /// <summary>Converts an SI value back to <paramref name="unit"/> (display and round-trip tests).</summary>
    public static double FromSi(double siValue, string unit)
    {
        if (!Table.TryGetValue(unit, out var d) || d.Dim == Dimension.Text)
            throw new FormatException($"Unknown or non-numeric unit '{unit}'.");
        return (siValue - d.Offset) / d.Factor;
    }

    /// <summary>All accepted unit strings (for tests).</summary>
    public static IEnumerable<string> AllUnits => Table.Keys;
}
