using System;
using System.Collections.Generic;
using System.IO;
using System.Text.Json;
using Mx5.Sim.Parameters;
using Mx5.Sim.Tyres;

namespace Mx5.Sim.Weather;

/// <summary>Numbers of config/sim/road_heat.json (all tagged there). SI units, angles in degrees.</summary>
public sealed record RoadHeatData(
    double LatitudeDeg, double DeclinationDeg, double ClearWm2, double ClearExponent, double DiffuseShare, double CloudLoss, double CloudExponent, double TreeThrough,
    double Absorbed, double Emissivity, double HeatCapacity, double Conductivity, double TopM, double LowerM, double AirStill, double AirPerWind, double WindMs,
    double Humidity, double HeavyRainMmH, double DaySwingK, IReadOnlyDictionary<string, double> Warmth)
{
    public static RoadHeatData LoadDefault(string? start = null)
    {
        using var doc = JsonDocument.Parse(File.ReadAllText(ParameterDatabase.FindRepoFile(Path.Combine("config", "sim", "road_heat.json"), start)));
        double V(string group, string key) => doc.RootElement.GetProperty(group).GetProperty(key).GetProperty("value").GetDouble();
        var warmth = new Dictionary<string, double>();
        foreach (var p in doc.RootElement.GetProperty("warmth_against_asphalt").EnumerateObject())
            if (p.Value.ValueKind == JsonValueKind.Number) warmth[p.Name] = p.Value.GetDouble();
        const string s = "sun", g = "ground";
        return new(V(s, "latitude_deg"), V(s, "declination_deg"), V(s, "clear_w_m2"), V(s, "clear_exponent"), V(s, "diffuse_share"), V(s, "cloud_loss"), V(s, "cloud_exponent"), V(s, "tree_lets_through"),
            V(g, "absorbed"), V(g, "emissivity"), V(g, "heat_capacity"), V(g, "conductivity"), V(g, "top_layer"), V(g, "lower_layer"), V(g, "air_still"), V(g, "air_per_wind"), V(g, "wind"),
            V(g, "humidity"), V(g, "heavy_rain_mm_h"), V("air", "day_swing"), warmth);
    }
}

/// <summary>
/// Temperature of the ground (ADR-190, PHYSICS_MODEL §11): an energy balance of sun, cloud, sky, wind, rain and the ground below,
/// for level asphalt in the sun and in the shade. Any place lies between the two, by its shade (<see cref="Shade"/>) and its slope
/// towards the sun. One state for the whole map, shared by every car on it.
/// </summary>
public sealed class RoadHeat(RoadHeatData data) : IRoadHeat
{
    private const double Kelvin = 273.15, Sigma = 5.670374e-8, SettleStepS = 60, MaxStepS = 60;
    private readonly RoadHeatData _d = data;
    private readonly double[] _top = new double[2], _low = new double[2], _holdTop = new double[2], _holdLow = new double[2];   // 0 sun, 1 shade
    private double _air13 = 20, _deepC = 20;

    public ShadeMap? Shade { get; set; }
    /// <summary>Solar time. [h]</summary>
    public double Hour { get; private set; } = 13;
    public double AirC { get; private set; } = 20;
    /// <summary>Level asphalt in the sun, and in full shade. [deg C]</summary>
    public double SunC => _top[0];
    public double ShadeC => _top[1];
    /// <summary>Unit vector to the sun, ISO earth frame (x east, y north, z up).</summary>
    public Vec3 ToSun { get; private set; } = Vec3.UnitZ;

    public double AirAt(double hour, double cloud)
    {
        double c(double h) => Math.Cos((h - 15) * Math.PI / 12);
        return _air13 + _d.DaySwingK * (1 - 0.6 * cloud) * (c(hour) - c(13));
    }

    /// <summary>Same sun as the picture's (DayCycle.sun_at).</summary>
    public Vec3 SunAt(double hour)
    {
        double a = (hour - 12) * Math.PI / 12, lat = _d.LatitudeDeg * Math.PI / 180, dec = _d.DeclinationDeg * Math.PI / 180;
        return new Vec3(-Math.Cos(dec) * Math.Sin(a), Math.Cos(lat) * Math.Sin(dec) - Math.Sin(lat) * Math.Cos(dec) * Math.Cos(a),
            Math.Sin(lat) * Math.Sin(dec) + Math.Cos(lat) * Math.Cos(dec) * Math.Cos(a));
    }

    /// <summary>Sunlight on level ground [W/m2].</summary>
    public double Sunlight(double hour, double cloud)
    {
        double s = SunAt(hour).Z;
        return s <= 0.01 ? 0 : _d.ClearWm2 * s * Math.Exp(-_d.ClearExponent / s) * (1 - _d.CloudLoss * Math.Pow(Math.Clamp(cloud, 0, 1), _d.CloudExponent));
    }

    /// <summary>The ground as it is at this hour after two days of this weather. airC: of the weather, at 13:00.</summary>
    public void Settle(double hour, double airC, double cloud, double wet, double rain)
    {
        _air13 = airC; _deepC = airC - _d.DaySwingK / 2;
        Array.Fill(_top, airC); Array.Fill(_low, airC);
        Array.Clear(_holdTop); Array.Clear(_holdLow);
        for (int k = (int)(48 * 3600 / SettleStepS); k > 0; k--)
            Advance(SettleStepS, hour - k * SettleStepS / 3600, cloud, wet, rain);
        Hour = hour; AirC = AirAt(hour, cloud); ToSun = SunAt(hour);
        for (int i = 0; i < 2; i++) (_holdTop[i], _holdLow[i]) = Rates(i, hour, cloud, wet, rain);
    }

    /// <param name="clock">True: the clock runs, dt is clock time and hour is the new time. False: the sun stands still, and with the
    /// weather of the start the ground then keeps its temperature, so that laps can be compared.</param>
    public void Step(double dt, double hour, bool clock, double cloud, double wet, double rain)
    {
        if (clock) { Array.Clear(_holdTop); Array.Clear(_holdLow); }
        int n = Math.Max(1, (int)Math.Ceiling(dt / MaxStepS));
        for (int k = 0; k < n; k++) Advance(dt / n, hour, cloud, wet, rain);
        Hour = hour; AirC = AirAt(hour, cloud); ToSun = SunAt(hour);
    }

    /// <summary>For the debug menu: this much warmer or colder at once.</summary>
    public void Shift(double by) { for (int i = 0; i < 2; i++) { _top[i] += by; _low[i] += by; } }

    private void Advance(double dt, double hour, double cloud, double wet, double rain)
    {
        for (int i = 0; i < 2; i++)
        {
            var (t, l) = Rates(i, hour, cloud, wet, rain);
            _top[i] += dt * (t - _holdTop[i]);
            _low[i] += dt * (l - _holdLow[i]);
        }
    }

    private static double VapourPa(double c) => 610.94 * Math.Exp(17.625 * c / (c + 243.04));       // Magnus
    private static double P4(double c) { double k = c + Kelvin; return k * k * k * k; }

    /// <summary>Warming of the top and the lower layer. [K/s]</summary>
    private (double Top, double Low) Rates(int i, double hour, double cloud, double wet, double rain)
    {
        double t = _top[i], air = AirAt(hour, cloud), airK = air + Kelvin;
        double g = Sunlight(hour, cloud) * (i == 0 ? 1 : _d.DiffuseShare);
        double skyK = 0.0552 * Math.Pow(airK, 1.5);                                                 // Swinbank, clear sky
        double sky = P4(skyK - Kelvin) + cloud * (P4(air) - P4(skyK - Kelvin));
        double h = _d.AirStill + _d.AirPerWind * _d.WindMs;
        double dries = wet * h / 66 * Math.Max(0, VapourPa(t) - _d.Humidity * VapourPa(air));       // 66 Pa/K: psychrometric constant
        double falls = rain * _d.HeavyRainMmH / 3600 * 4186;
        double down = _d.Conductivity / (0.5 * (_d.TopM + _d.LowerM)) * (t - _low[i]);
        double into = _d.Absorbed * g + _d.Emissivity * Sigma * (sky - P4(t)) - (h + falls) * (t - air) - dries - down;
        double deep = _d.Conductivity / (2 * _d.LowerM) * (_low[i] - _deepC);
        return (into / (_d.HeatCapacity * _d.TopM), (down - deep) / (_d.HeatCapacity * _d.LowerM));
    }

    /// <summary>Share of the direct sun that reaches a place, 0..1.</summary>
    public double Lit(double x, double y, double z) => ToSun.Z < 0.03 ? 0 : Shade?.Through(x, y, z, ToSun, _d.TreeThrough) ?? 1;

    public double GroundC(double x, double y, double z, in Vec3 normal, string surface)
    {
        double lit = Lit(x, y, z), slope = ToSun.Z < 0.03 ? 1 : Math.Clamp(normal.Dot(ToSun) / ToSun.Z, 0, 1.6);
        double c = ShadeC + lit * slope * (SunC - ShadeC);
        return _d.Warmth.TryGetValue(surface, out double w) && w != 1 ? AirC + w * (c - AirC) : c;
    }
}
