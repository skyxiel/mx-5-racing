using System;
using System.IO;
using System.Text.Json;
using Mx5.Sim.Model;
using Mx5.Sim.Parameters;

namespace Mx5.Sim.Powertrain;

/// <summary>Numbers of <c>config/sim/fuel.json</c>, SI except litres (ADR-061).</summary>
public sealed record FuelData(double DensityKgPerL, double HeatingValueJPerKg, double IndicatedEfficiency, double StartFraction, double RefuelLPerS, double TankL)
{
    /// <param name="car">"cup", "road" or "seven".</param>
    public static FuelData Load(string path, string car)
    {
        using var doc = JsonDocument.Parse(File.ReadAllText(path));
        var r = doc.RootElement;
        double V(string k) => r.GetProperty(k).GetProperty("value").GetDouble();
        var tanks = r.GetProperty("tank_l");
        var tank = tanks.TryGetProperty(car, out var t) ? t : tanks.GetProperty("road");
        return new FuelData(V("density_kg_per_l"), V("heating_value_mj_per_kg") * 1e6, V("indicated_efficiency"), V("start_fraction"), V("refuel_l_per_s"),
            tank.GetProperty("value").GetDouble());
    }

    public static FuelData LoadDefault(string car, string? start = null) =>
        Load(ParameterDatabase.FindRepoFile(Path.Combine("config", "sim", "fuel.json"), start), car);
}

/// <summary>
/// Fuel on board (PHYSICS_MODEL §7.18). Burn = work on the pistons / (indicated efficiency × heating value), where the
/// work is the engine torque above its closed-throttle torque. The car's listed weight belongs to <see cref="ReferenceL"/>
/// litres; the difference is added to or taken from the car's mass at the CG, as the garage's fuel options do. Empty: no combustion.
/// </summary>
public sealed class FuelTank
{
    public FuelData Data { get; }
    public double ReferenceL { get; }
    public double LevelL { get; private set; }
    public double BurnedL { get; private set; }
    /// <summary>1 = real consumption; 0 = none; larger for short races with a stop.</summary>
    public double Rate { get; set; } = 1;
    public bool Empty => Rate > 0 && LevelL <= 0;

    public FuelTank(FuelData data, double optionL = 0)
    {
        Data = data;
        ReferenceL = LevelL = Math.Clamp(data.StartFraction * data.TankL + optionL, 1, data.TankL);
    }

    public double ExtraMassKg => (LevelL - ReferenceL) * Data.DensityKgPerL;

    public void Set(double litres) => LevelL = Math.Clamp(litres, 0, Data.TankL);

    /// <summary>Litres per second for this work on the pistons [W], at rate 1.</summary>
    public double BurnLPerS(double pistonPowerW) =>
        Math.Max(pistonPowerW, 0) / (Data.IndicatedEfficiency * Data.HeatingValueJPerKg * Data.DensityKgPerL);

    /// <summary>After each tick of <paramref name="v"/>.</summary>
    public void Step(Vehicle v, double dt)
    {
        if (Rate <= 0) return;
        double w = v.State.EngineSpeed;
        double used = v.State.Stalled || Empty ? 0 : BurnLPerS((v.Diag.EngineTorque - v.Engine.ClosedThrottle(w).T) * w) * Rate * dt;
        used = Math.Min(used, LevelL);
        LevelL -= used;
        BurnedL += used;
    }
}
