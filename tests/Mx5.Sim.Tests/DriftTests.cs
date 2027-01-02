using System;
using System.Linq;
using Mx5.Sim.Drift;
using Mx5.Sim.Garage;
using Mx5.Sim.Model;
using Xunit;
using Xunit.Abstractions;

namespace Mx5.Sim.Tests;

/// <summary>Drift scoring and the drift car (ADR-064).</summary>
public class DriftTests(ITestOutputHelper log)
{
    private static (double Forward, double Left) Body(Vehicle v)
    {
        var m = v.State.OrientationEB.ToMatrix();
        Vec3 x = m * Vec3.UnitX, y = m * new Vec3(0, 1, 0), u = v.State.VelocityE;
        return (u.X * x.X + u.Y * x.Y + u.Z * x.Z, u.X * y.X + u.Y * y.Y + u.Z * y.Z);
    }

    /// <summary>A scripted driver on a flat pad: flick, then hold an angle with opposite lock and throttle.</summary>
    private (double HeldS, double MeanDeg, DriftScore Score) Hold(string preset, double wantDeg, double seconds)
    {
        var g = CatalogueTests.G;
        var v = new Vehicle(g.Apply(g.Preset(preset).Selection).Spec, TestCar.Settings) { AutoClutch = true };
        v.Reset(0, 0, 0, 16, 2);
        var sp = v.Spec;
        var score = new DriftScore();
        const double dt = 1.0 / SimInfo.TickRateHz;
        double t = 0, sum = 0, rate = 0, was = 0; int n = 0; double longest = 0, run = 0;
        while (t < seconds)
        {
            var (fw, left) = Body(v);
            double beta = Math.Atan2(left, Math.Max(fw, 0.1)), yaw = v.State.AngularVelocityB.Z, speed = Math.Sqrt(fw * fw + left * left);
            var u = new DriverInputs();
            double rpm = v.State.EngineSpeed * 30 / Math.PI;
            if (t < 0.6) { u.SteerCmd = 14 / 57.3 / sp.RoadWheelLockRad; u.Throttle = 1; u.Clutch = t is > 0.25 and < 0.45 ? 1 : 0; u.Handbrake = t is > 0.2 and < 0.45 ? 1 : 0; }
            else
            {
                double want = -wantDeg * Math.PI / 180, err = beta - want;    // turning left: beta is negative; err < 0 = too much angle
                rate += (( beta - was) / dt - rate) * 0.05;
                double front = Math.Atan2(left + yaw * sp.CgToFrontAxleM, Math.Max(fw, 1));
                u.SteerCmd = Math.Clamp((front + Math.Clamp(0.06 + 0.55 * err + 0.22 * rate, -0.16, 0.16)) / sp.RoadWheelLockRad, -1, 1);
                u.Throttle = Math.Clamp(0.75 + 0.8 * err + (rpm < 4200 ? 0.4 : 0) - 0.12 * Math.Max(speed - 15, 0), 0.25, 1);
            }
            was = beta;
            v.Tick(u);
            t += dt;
            (fw, left) = Body(v);
            score.Step(fw, left, true, false, dt);
            if (score.Drifting) { run += dt; if (run > longest) longest = run; sum += Math.Abs(score.AngleDeg); n++; } else run = 0;
        }
        score.Finish();
        log.WriteLine($"{preset}, {wantDeg} deg: longest {longest:0.0} s, mean {sum / Math.Max(n, 1):0.0} deg, most {score.BestAngleDeg:0} deg, spins {score.Spins}, points {score.Banked:0}, end speed {v.State.VelocityE.Length * 3.6:0} km/h, lock {sp.RoadWheelLockRad * 57.3:0} deg");
        return (longest, sum / Math.Max(n, 1), score);
    }

    [Theory]
    [InlineData(20)]
    [InlineData(30)]
    [InlineData(40)]
    public void TheDriftCarHoldsAnAngle(double deg)
    {
        var (held, mean, score) = Hold("drift_starter", deg, 12);
        Assert.True(held > 8, $"held {held:0.0} s");
        Assert.InRange(mean, deg - 6, deg + 6);
        Assert.Equal(0, score.Spins);
    }

    /// <summary>What the big steering angle is for: with 31 degrees of lock 40 degrees of drift cannot be held. The car lets go, or stays well below.</summary>
    [Fact]
    public void MoreLockHoldsMoreAngle()
    {
        var road = Hold("road_stock", 40, 20);
        var drift = Hold("drift_starter", 40, 20);
        Assert.True(drift.HeldS > 15 && drift.Score.BestAngleDeg > 40);
        Assert.True(road.HeldS < drift.HeldS - 3 || road.Score.BestAngleDeg < 37);
        Assert.True(Hold("road_stock", 30, 12).HeldS > 8, "a standard car can drift, at a smaller angle");
    }

    private const double Dt = 1.0 / 240;
    private static DriftScore.Event Run(DriftScore s, double deg, double speed, double seconds, bool road = true, bool touched = false)
    {
        var last = DriftScore.Event.None;
        double a = deg * Math.PI / 180;
        for (int k = 0; k < (int)Math.Round(seconds / Dt); k++)
        {
            var e = s.Step(speed * Math.Cos(a), -speed * Math.Sin(a), road, touched, Dt);
            if (e != DriftScore.Event.None) last = e;
        }
        return last;
    }

    [Fact]
    public void PointsFollowAngleSpeedAndTime()
    {
        var s = new DriftScore();
        Run(s, 45, 10, 1);
        Assert.InRange(s.Pending, 99, 101);
        Assert.Equal(1, s.Times);
        Run(s, 45, 10, 2);
        Assert.Equal(2, s.Times);                                // longer is worth more
        Assert.Equal(DriftScore.Event.Switched, Run(s, -45, 10, 0.5));
        Assert.Equal(3, s.Times);
        Assert.Equal(DriftScore.Event.Banked, Run(s, 0, 10, 1.5));
        Assert.InRange(s.Banked, 1040, 1060);                    // 350 x 3
        Assert.Equal(0, s.Pending);
        double b = s.Banked;
        Run(s, 0, 30, 5); Run(s, 45, 3, 5);                      // straight on, or too slow: nothing
        Assert.Equal(b, s.Banked);
    }

    [Theory]
    [InlineData(130, true, false)]                               // spun round
    [InlineData(30, false, false)]                               // on the grass
    [InlineData(30, true, true)]                                 // against a wall
    public void WhatIsNotBankedCanBeLost(double deg, bool road, bool touched)
    {
        var s = new DriftScore();
        Run(s, 40, 12, 3);
        Assert.Equal(DriftScore.Event.Lost, Run(s, deg, 12, 0.1, road, touched));
        s.Finish();
        Assert.Equal(0, s.Banked);
    }
}
