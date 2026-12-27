using System;
using System.Collections.Generic;
using System.Linq;
using Mx5.Sim.Garage;
using Mx5.Sim.Model;
using Mx5.Sim.Parameters;

namespace Mx5.Sim.Headless;

/// <summary>Runs every launch of a road-test scenario (sweep + auto-clutch) and picks the best, as magazines report best runs.</summary>
public static class RoadTestSuite
{
    /// <summary>The CarSpec for a road-test base: Cup DB + stage-1 test values, or a road base (ND2, Seven) through the garage (open mode, stock).</summary>
    public static CarSpec SpecFor(string baseId, string? start = null) => baseId switch
    {
        "cup_2026" => CarSpec.LoadDefault(start),
        "road_nd2_club" or "caterham_420r" => GarageService.LoadDefault(start).Apply(GarageService.LoadDefault(start).DefaultSelection(baseId, GarageMode.Open)).Spec,
        _ => throw new ArgumentException($"Unknown road-test base '{baseId}'"),
    };

    public sealed record SweepResult(List<RoadTestRun> Runs, RoadTestRun Best, List<RoadTestRun> ShiftSensitivity);

    /// <summary>Metric used to rank runs (lower is better); NaN ranks last.</summary>
    public static double Metric(RoadTestRun r, string bestBy)
    {
        if (string.IsNullOrEmpty(bestBy)) return r.FinalT;
        var parts = bestBy.Split(':');
        double level = double.Parse(parts[1], System.Globalization.CultureInfo.InvariantCulture);
        return parts[0] switch
        {
            "t_speed" => r.TimeToSpeed(level),
            "t_distance" => r.TimeToDistance(level),
            _ => throw new FormatException($"best_by '{bestBy}'"),
        };
    }

    public static SweepResult Run(Scenario sc, CarSpec spec, SimSettings settings, Func<Vehicle, TestLoads>? extraForce = null)
    {
        var rt = sc.RoadTest ?? throw new ArgumentException($"Scenario '{sc.Name}' has no road_test block");
        Vehicle Make() => new(spec, settings, sc.TickRateHz, sc.Substeps);
        var runs = new List<RoadTestRun>();
        foreach (double rpm in rt.LaunchSweepRpm) runs.Add(RoadTestRunner.Run(sc, rt, Make(), rpm, null, extraForce));
        if (rt.IncludeAutoClutchLaunch || rt.LaunchSweepRpm.Count == 0) runs.Add(RoadTestRunner.Run(sc, rt, Make(), null, null, extraForce));
        static double Rank(double m) => double.IsNaN(m) ? double.PositiveInfinity : m;
        var best = runs.OrderBy(r => Rank(Metric(r, rt.BestBy))).First();
        var sens = rt.ShiftUpRpmSensitivity.Select(s => RoadTestRunner.Run(sc, rt, Make(), best.LaunchRpm, s, extraForce)).ToList();
        return new SweepResult(runs, best, sens);
    }
}
