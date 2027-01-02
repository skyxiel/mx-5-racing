using System;
using System.Collections.Generic;
using System.Linq;
using Mx5.Sim.Model;
using Mx5.Sim.Parameters;

namespace Mx5.Sim.Headless;

/// <summary>
/// Calibration manoeuvres for the tyre fit (Tyre_Calibration_Report §6.2, ADR-037): T-TC-12 constant-radius
/// skidpad and T-TC-13 straight-line stop. Headless test drivers only (closed-loop path and speed control); they
/// measure the car, they are not car physics. Flat dry reference surface, no wind.
/// </summary>
public static class TyreManoeuvres
{
    /// <summary>In a steady corner the sideslip changes by less than this within the hold time. [rad]</summary>
    private const double SettledSideslipRad = Math.PI / 180;

    public sealed record SkidpadPoint(double SpeedMs, double LatAccelMs2, double MeanSteerRad, double RimTorqueNm,
        double RadiusErrorM, double SideslipRad);

    public sealed record SkidpadResult(double RadiusM, int Gear, double MaxSteadyLatAccelMs2, double SpeedAtMaxMs,
        double UndersteerGradientRadPerG, double RimTorqueAt04gNm, string EndReason, List<SkidpadPoint> Points)
    {
        public double MaxSteadyLatAccelG => MaxSteadyLatAccelMs2 / Units.StandardGravity;
    }

    /// <summary>Lowest gear in which <paramref name="speedMs"/> sits below 80 % of the rev limit.</summary>
    public static int GearFor(CarSpec s, double speedMs)
    {
        for (int g = 1; g <= s.Drivetrain.GearCount; g++)
        {
            double w = speedMs / s.Tyre.RollingRadiusM * s.Drivetrain.OverallRatio(g);
            if (w < 0.8 * s.Engine.RevLimitRadS) return g;
        }
        return s.Drivetrain.GearCount;
    }

    /// <summary>
    /// T-TC-12: drive a left-hand circle of radius R (centre at (0, R), start at the origin heading +x) while the
    /// target speed ramps up at <paramref name="rampMs2"/>. Steering: kinematic feed-forward L/R + radius-error PI +
    /// heading-error P. Throttle: speed PI. A point is "held" when |radius error| &lt; tol and the speed tracks the target
    /// within 0.3 m/s and the sideslip has settled; the result is the highest a_y = v r (yaw rate) held for <paramref name="holdS"/> seconds.
    /// The run ends when the car cannot hold the circle (radius error &gt; 3 tol), spins (|beta| &gt; 0.25 rad) or time is up.
    /// </summary>
    public static SkidpadResult Skidpad(CarSpec spec, SimSettings settings, double radiusM = 30.48, double startMs = 8,
        double rampMs2 = 0.15, double tolM = 0.5, double holdS = 1.0, double maxS = 150, int? gear = null)
    {
        var v = new Vehicle(spec, settings);
        int g = gear ?? GearFor(spec, Math.Sqrt(1.6 * Units.StandardGravity * radiusM));
        v.AutoClutch = false;
        v.Reset(0, 0, 0, startMs, g);
        double L = spec.WheelbaseM, lock_ = spec.RoadWheelLockRad;
        double integE = 0, integV = 0, target = startMs;
        var pts = new List<SkidpadPoint>();
        var window = new Queue<(double t, double ay, double steer, double tq, double e, double beta, double vv)>();
        double bestAy = 0, bestV = 0; string end = "time";
        int ticksPerS = (int)Math.Round(1 / v.TickDtS);
        double nextLog = 0;
        for (long k = 0; k < (long)(maxS * ticksPerS); k++)
        {
            var s = v.State;
            double px = s.PositionE.X, py = s.PositionE.Y;
            double rx = px, ry = py - radiusM, rr = Math.Sqrt(rx * rx + ry * ry);
            double e = rr - radiusM;                                   // + outside the circle
            double tangent = Math.Atan2(rx / rr, -ry / rr);            // CCW tangent direction
            double yaw = s.OrientationEB.ToEuler().Yaw;
            double headErr = Math.IEEERemainder(tangent - yaw, 2 * Math.PI);
            double vx = s.VelocityE.X, vy = s.VelocityE.Y, speed = Math.Sqrt(vx * vx + vy * vy);
            double beta = Math.IEEERemainder(Math.Atan2(vy, vx) - yaw, 2 * Math.PI);
            integE = Math.Clamp(integE + e * v.TickDtS, -20, 20);
            double steer = L / radiusM + 0.03 * e + 0.004 * integE + 0.8 * headErr;
            double cmd = Math.Clamp(steer / lock_, -1, 1);
            target += rampMs2 * v.TickDtS;
            double ev = target - speed;
            integV = Math.Clamp(integV + ev * v.TickDtS, -5, 5);
            double thr = Math.Clamp(0.15 + 0.6 * ev + 0.3 * integV, 0, 1);
            v.Tick(new DriverInputs { SteerCmd = cmd, Throttle = thr });
            double t = v.SimTimeS;
            double ay = speed * s.AngularVelocityB.Z;
            window.Enqueue((t, ay, cmd * lock_, v.SteeringWheelTorqueTickMeanNm, e, beta, speed));
            while (window.Count > 0 && window.Peek().t < t - holdS) window.Dequeue();
            // A car that starts to spin turns faster than it corners; that is not grip, so the sideslip must have settled too.
            bool held = window.All(w => Math.Abs(w.e) < tolM) && Math.Abs(ev) < 0.3 && t > 5 && Math.Abs(beta - window.Peek().beta) < SettledSideslipRad;
            if (held && window.Count > ticksPerS * holdS * 0.9)
            {
                double mAy = window.Average(w => w.ay);
                if (mAy > bestAy) { bestAy = mAy; bestV = window.Average(w => w.vv); }
            }
            if (t >= nextLog && t > 5 && window.Count > 0)
            {
                pts.Add(new SkidpadPoint(window.Average(w => w.vv), window.Average(w => w.ay), window.Average(w => w.steer),
                    window.Average(w => w.tq), window.Average(w => w.e), window.Average(w => w.beta)));
                nextLog = t + 0.5;
            }
            if (Math.Abs(beta) > 0.25) { end = "spin (|beta| > 0.25 rad)"; break; }
            if (e > 3 * tolM && t > 5) { end = "cannot hold radius (understeer)"; break; }
            if (e < -3 * tolM && t > 5) { end = "inside the circle (oversteer)"; break; }
            if (double.IsNaN(e)) { end = "NaN"; break; }
        }
        // Understeer gradient: d(delta)/d(a_y) over held points 0.1-0.5 g (linear range), rad per g.
        var lin = pts.Where(p => Math.Abs(p.RadiusErrorM) < tolM && p.LatAccelMs2 > 0.1 * Units.StandardGravity && p.LatAccelMs2 < 0.5 * Units.StandardGravity).ToList();
        double kus = double.NaN, tq04 = double.NaN;
        if (lin.Count >= 3)
        {
            double mx = lin.Average(p => p.LatAccelMs2 / Units.StandardGravity), my = lin.Average(p => p.MeanSteerRad - L / radiusM);
            kus = lin.Sum(p => (p.LatAccelMs2 / Units.StandardGravity - mx) * (p.MeanSteerRad - L / radiusM - my))
                  / lin.Sum(p => Math.Pow(p.LatAccelMs2 / Units.StandardGravity - mx, 2));
            var near = pts.OrderBy(p => Math.Abs(p.LatAccelMs2 - 0.4 * Units.StandardGravity)).First();
            tq04 = near.RimTorqueNm;
        }
        return new SkidpadResult(radiusM, g, bestAy, bestV, kus, tq04, end, pts);
    }

    public sealed record StopResult(double V0Ms, double DistanceM, double MeanDecelMs2, double TimeS, bool AbsActive)
    {
        public double MeanDecelG => MeanDecelMs2 / Units.StandardGravity;
    }

    /// <summary>T-TC-13: full brake (0.05 s ramp, clutch down) from <paramref name="v0Ms"/> to &lt; 0.1 m/s; with the spec's ABS setting.</summary>
    public static StopResult Stop(CarSpec spec, SimSettings settings, double v0Ms = 26.8224, double rampS = 0.05)
    {
        var v = new Vehicle(spec, settings);
        v.AutoClutch = false;
        v.Reset(0, 0, 0, v0Ms, GearFor(spec, v0Ms));
        double x0 = v.State.PositionE.X, t0 = v.SimTimeS;
        for (int k = 0; k < 20 * 240 * 8; k++)
        {
            double t = v.SimTimeS - t0;
            v.Tick(new DriverInputs { Brake = Math.Clamp((t + v.TickDtS) / rampS, 0, 1), Clutch = 1 });
            if (v.State.VelocityE.X < 0.1) break;
        }
        double d = v.State.PositionE.X - x0, tt = v.SimTimeS - t0;
        return new StopResult(v0Ms, d, v0Ms * v0Ms / (2 * d), tt, spec.AbsEnabled);
    }
}
