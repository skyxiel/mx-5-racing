using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading;
using Mx5.Sim.Headless;
using Mx5.Sim.Model;
using Mx5.Sim.Parameters;
using Mx5.Sim.Powertrain;
using Mx5.Sim.Tyres;

namespace Mx5.Sim.Garage;

/// <summary>One figure of a build, always calculated from its CarSpec (MODIFICATION_ARCHITECTURE §11). Better: +1 more is better, -1 less is better, 0 neither.</summary>
public sealed record BuildFigure(string Id, string Group, string Label, string Unit, int Decimals, double Value, int Better);

/// <summary>
/// Figures of a build for the Mods screen (MB §H). <see cref="Quick"/>: hand calculations. <see cref="TestDrive"/>: runs of the
/// same <see cref="Vehicle"/> as the game with scripted drivers. No part file supplies any of these numbers.
/// </summary>
public static class BuildAnalyzer
{
    private const double Bhp = 745.699872;

    public static IReadOnlyList<BuildFigure> Quick(CarSpec s)
    {
        double g = Units.StandardGravity;
        var engine = new EngineModel(s.Engine);
        double limit = s.Engine.RevLimitRadS, idle = s.Engine.IdleSpeedRadS;
        var sweep = Enumerable.Range(0, 401).Select(i => idle + (limit - idle) * i / 400).Select(w => (W: w, T: engine.Wot(w).T)).ToArray();
        var power = sweep.MaxBy(x => x.W * x.T); var torque = sweep.MaxBy(x => x.T);
        double Grip(int i0, Func<(double MuX, double MuY), double> pick) =>
            Enumerable.Range(i0, 2).Sum(i => pick(new Mx5T1(s.TyreAt(i)).PeakMuAt(s.Corners[i].StaticLoadN)) * s.Corners[i].StaticLoadN) / Enumerable.Range(i0, 2).Sum(i => s.Corners[i].StaticLoadN);
        double RollK(int i0, double track, double arb) => (s.Corners[i0].WheelRateNPerM + 2 * arb) * track * track / 2;
        double kf = RollK(0, s.TrackFrontM, s.ArbFrontNPerM), kr = RollK(2, s.TrackRearM, s.ArbRearNPerM);
        double Freq(int i) => Math.Sqrt(s.Corners[i].WheelRateNPerM * g / s.Corners[i].StaticLoadN) / (2 * Math.PI);
        var (top, _) = PointMassLaunch.FromSpec(s, true, s.Aero.DragAreaM2).TopSpeed();
        return
        [
            new("mass", "Weight", "Weight with driver", "kg", 0, s.MassKg, -1),
            new("front_share", "Weight", "Weight on the front wheels", "%", 1, 100 * s.CgToRearAxleM / s.WheelbaseM, 0),
            new("cg_height", "Weight", "Centre of gravity height", "mm", 0, 1000 * s.CgHeightM, -1),
            new("power", "Engine", "Peak power", "bhp", 0, power.W * power.T / Bhp, 1),
            new("power_rpm", "Engine", "Peak power at", "rpm", 0, power.W * Units.RadSToRpm, 0),
            new("torque", "Engine", "Peak torque", "N m", 0, torque.T, 1),
            new("power_to_weight", "Engine", "Power to weight", "bhp/t", 0, power.W * power.T / Bhp / (s.MassKg / 1000), 1),
            new("rev_limit", "Engine", "Rev limit", "rpm", 0, limit * Units.RadSToRpm, 0),
            new("clutch", "Drivetrain", "Clutch holds", "N m", 0, s.Drivetrain.ClutchCapacityNm, 0),
            new("first_gear", "Drivetrain", "1st gear, overall ratio", "", 2, s.Drivetrain.OverallRatio(1), 0),
            new("top_gear", "Drivetrain", "Top gear, overall ratio", "", 2, s.Drivetrain.OverallRatio(s.Drivetrain.GearCount), 0),
            new("diff_drive", "Drivetrain", "Differential lock on power", "%", 0, s.Drivetrain.DiffType == DiffType.Spool ? 100 : 100 * s.Drivetrain.LsdLockingAccel, 0),
            new("diff_coast", "Drivetrain", "Differential lock off power", "%", 0, s.Drivetrain.DiffType == DiffType.Spool ? 100 : 100 * s.Drivetrain.LsdLockingDecel, 0),
            new("top_speed", "Drivetrain", "Top speed (calculated)", "km/h", 0, top * 3.6, 1),
            new("grip_front", "Tyres", "Front tyre cornering grip", "g", 2, Grip(0, m => m.MuY), 1),
            new("grip_rear", "Tyres", "Rear tyre cornering grip", "g", 2, Grip(2, m => m.MuY), 1),
            new("rate_front", "Suspension", "Front stiffness at the wheel", "N/mm", 1, s.Corners[0].WheelRateNPerM / 1000, 0),
            new("rate_rear", "Suspension", "Rear stiffness at the wheel", "N/mm", 1, s.Corners[2].WheelRateNPerM / 1000, 0),
            new("freq_front", "Suspension", "Front ride frequency", "Hz", 2, Freq(0), 0),
            new("freq_rear", "Suspension", "Rear ride frequency", "Hz", 2, Freq(2), 0),
            new("roll_front", "Suspension", "Roll stiffness at the front", "%", 1, 100 * kf / (kf + kr), 0),
            new("roll_total", "Suspension", "Total roll stiffness", "N m/deg", 0, (kf + kr) * Math.PI / 180, 0),
            new("steer_lock", "Steering", "Front wheel lock", "deg", 0, s.RoadWheelLockRad * 180 / Math.PI, 0),
            new("handbrake", "Brakes", "Handbrake torque per wheel", "N m", 0, s.HandbrakeTorqueMaxNm, 0),
        ];
    }

    /// <summary>
    /// Scripted test drives on flat dry asphalt: standing start (best of three launches), full-pedal stop from 100 km/h and a
    /// 30 m skid pad. Without ABS the wheels lock in the stop, as they would with a full pedal.
    /// </summary>
    public static IReadOnlyList<BuildFigure> TestDrive(CarSpec s, SimSettings settings, Action<double, string>? progress = null, CancellationToken ct = default)
    {
        double shift = Math.Min(7450, s.Engine.RevLimitRadS * Units.RadSToRpm - 50);
        var sc = new Scenario { Name = "mods_launch", DurationS = 40, Gear = 1 };
        var rt = new RoadTestConfig { ShiftUpRpm = shift, EndDistanceM = 402.336 };
        RoadTestRun? best = null;
        double[] launches = [3000, 4500, 6000];
        for (int i = 0; i < launches.Length; i++)
        {
            progress?.Invoke(0.2 * i, "Standing start");
            var run = RoadTestRunner.Run(sc, rt, new Vehicle(s, settings), launches[i], perTick: (_, _) => ct.ThrowIfCancellationRequested());
            if (best is null || Rank(run) < Rank(best)) best = run;
        }
        ct.ThrowIfCancellationRequested();
        progress?.Invoke(0.6, "Braking");
        var stop = TyreManoeuvres.Stop(s, settings, 100 / 3.6);
        ct.ThrowIfCancellationRequested();
        progress?.Invoke(0.7, "Skid pad");
        var pad = TyreManoeuvres.Skidpad(s, settings, startMs: 13, rampMs2: 0.1, maxS: 90);
        progress?.Invoke(1, "Done");
        return
        [
            new("t_100", "Test drive", "0 to 100 km/h", "s", 2, best!.TimeToSpeed(100 / 3.6), -1),
            new("t_quarter", "Test drive", "Quarter mile", "s", 2, best.TimeToDistance(402.336), -1),
            new("v_quarter", "Test drive", "Speed at the quarter mile", "km/h", 0, best.SpeedAtDistance(402.3) * 3.6, 1),
            new("d_100", "Test drive", "100 to 0 km/h, full pedal", "m", 1, stop.DistanceM, -1),
            new("lateral_g", "Test drive", "Cornering on a 30 m circle", "g", 2, pad.MaxSteadyLatAccelG, 1),
        ];
    }

    private static double Rank(RoadTestRun r) => r.TimeToSpeed(100 / 3.6) is var t && double.IsNaN(t) ? double.PositiveInfinity : t;

    /// <summary>Full-load engine curve: [rpm, N m, bhp] from idle to the rev limit.</summary>
    public static IReadOnlyList<(double Rpm, double Nm, double Bhp)> EngineCurveOf(CarSpec s)
    {
        var e = new EngineModel(s.Engine);
        double lo = 1000, hi = s.Engine.RevLimitRadS * Units.RadSToRpm;
        return Enumerable.Range(0, 81).Select(i => lo + (hi - lo) * i / 80).Select(r => { double w = r * Units.RpmToRadS, t = e.Wot(w).T; return (r, t, t * w / Bhp); }).ToArray();
    }
}
