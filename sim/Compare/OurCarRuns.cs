using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;
using Mx5.Sim.Headless;
using Mx5.Sim.Model;
using Mx5.Sim.Parameters;

namespace Mx5.Sim.Compare;

/// <summary>Drives our own car through what a driver is asked to do in iRacing, on flat dry asphalt, and logs it. Scripted drivers only; no car physics here.</summary>
public static class OurCarRuns
{
    private const double G = Units.StandardGravity;

    public static DriveLog Drive(CarSpec spec, SimSettings settings, CancellationToken ct = default)
    {
        var jobs = new List<Action<DriveLog.Recorder, Vehicle>>();
        foreach (double rpm in new[] { 3000.0, 4500, 6000 }) jobs.Add((r, v) => Launch(r, v, rpm, ct));
        for (int g = 1; g <= spec.Drivetrain.GearCount; g++) { int gear = g; jobs.Add((r, v) => UpAndDown(r, v, gear, ct)); }
        foreach (double pedal in new[] { 0.35, 0.45, 0.55, 0.65, 0.75, 0.85, 1.0 }) jobs.Add((r, v) => Stop(r, v, pedal, ct));
        foreach (double mph in new[] { 25.0, 35, 45, 55, 65, 75, 85 }) jobs.Add((r, v) => Bend(r, v, mph * Units.MphToMs, ct));
        var logs = new DriveLog[jobs.Count];
        Parallel.For(0, jobs.Count, new ParallelOptions { CancellationToken = ct, MaxDegreeOfParallelism = Math.Max(1, Environment.ProcessorCount - 1) }, i =>
        {
            var r = new DriveLog.Recorder();
            jobs[i](r, new Vehicle(spec, settings));
            logs[i] = r.Log();
        });
        return DriveLog.Join(logs);
    }

    private static void Launch(DriveLog.Recorder r, Vehicle v, double rpm, CancellationToken ct)
    {
        var sc = new Scenario { Name = "compare_launch", DurationS = 20, Gear = 1 };
        var rt = new RoadTestConfig { ShiftUpRpm = ShiftRpm(v.Spec), EndSpeedMs = 65 * Units.MphToMs };
        RoadTestRunner.Run(sc, rt, v, rpm, perTick: (car, _) => { ct.ThrowIfCancellationRequested(); r.Add(car, new DriverInputs { Throttle = 1 }); });
    }

    private static double ShiftRpm(CarSpec s) => s.Engine.RevLimitRadS * Units.RadSToRpm - 100;

    /// <summary>One gear: flat out from 3,000 rpm to the limit, then roll down again with both pedals up.</summary>
    private static void UpAndDown(DriveLog.Recorder r, Vehicle v, int gear, CancellationToken ct)
    {
        double PerRpm(double rpm) => rpm * Units.RpmToRadS / v.Spec.Drivetrain.OverallRatio(gear) * v.Spec.TyreAt(2).RollingRadiusM;
        v.AutoClutch = false;
        v.Reset(0, 0, 0, PerRpm(3000), gear);
        bool up = true;
        for (int k = 0; k < 90 * SimInfo.TickRateHz; k++)
        {
            ct.ThrowIfCancellationRequested();
            double rpm = v.State.EngineSpeed * Units.RadSToRpm;
            if (rpm > ShiftRpm(v.Spec) || k > 60 * SimInfo.TickRateHz) up = false;
            if (!up && rpm < 2900) break;
            var u = new DriverInputs { Throttle = up ? 1 : 0 };
            v.Tick(u);
            r.Add(v, u);
        }
    }

    /// <summary>A stop from 110 mph with one pedal position; a driver finds the best one, so several are tried.</summary>
    private static void Stop(DriveLog.Recorder r, Vehicle v, double pedal, CancellationToken ct)
    {
        v.AutoClutch = false;
        v.Reset(0, 0, 0, 110 * Units.MphToMs, v.Spec.Drivetrain.GearCount);
        for (int k = 0; k < 20 * SimInfo.TickRateHz && v.State.VelocityE.X > 3; k++)
        {
            ct.ThrowIfCancellationRequested();
            var u = new DriverInputs { Brake = Math.Min(pedal, k * v.TickDtS / 0.1 * pedal), Clutch = 1 };
            v.Tick(u);
            r.Add(v, u);
        }
    }

    /// <summary>A bend at a steady speed that is turned tighter and tighter until the car slides.</summary>
    private static void Bend(DriveLog.Recorder r, Vehicle v, double speed, CancellationToken ct)
    {
        var s = v.Spec;
        v.AutoClutch = false;
        v.Reset(0, 0, 0, speed, TyreManoeuvres.GearFor(s, speed));
        // Wheel angle at 1.3 g if there were no understeer, reached in 20 s.
        double full = Wheelbase(s) * 1.3 * G / (speed * speed) * s.SteeringRatio, integral = 0, best = 0;
        for (int k = 0; k < 40 * SimInfo.TickRateHz; k++)
        {
            ct.ThrowIfCancellationRequested();
            double vx = v.State.VelocityE.X, vy = v.State.VelocityE.Y, now = Math.Sqrt(vx * vx + vy * vy), e = speed - now;
            integral = Math.Clamp(integral + e * v.TickDtS, -5, 5);
            var u = new DriverInputs { SteerCmd = Math.Clamp(full * k * v.TickDtS / 20 / s.SteeringWheelLockRad, 0, 1), Throttle = Math.Clamp(0.15 + 0.6 * e + 0.3 * integral, 0, 1) };
            v.Tick(u);
            r.Add(v, u);
            double grip = now * v.State.AngularVelocityB.Z;
            best = Math.Max(best, grip);
            if (k * v.TickDtS > 3 && (e > 3 || best > 0.5 * G && grip < 0.85 * best || u.SteerCmd >= 1)) break;
        }
    }

    private static double Wheelbase(CarSpec s) => s.CgToFrontAxleM + s.CgToRearAxleM;
}
