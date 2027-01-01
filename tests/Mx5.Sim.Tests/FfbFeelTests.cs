using System;
using System.Collections.Generic;
using System.Linq;
using Mx5.Sim.Ffb;
using Mx5.Sim.Garage;
using Mx5.Sim.Model;
using Xunit;
using Xunit.Abstractions;

namespace Mx5.Sim.Tests;

/// <summary>What reaches the wheel (ADR-180): even output from bunched ticks, and a force scale that suits each car.</summary>
public class FfbFeelTests(ITestOutputHelper output)
{
    /// <summary>A slalom at 25 m/s, drawn at <paramref name="fps"/>: the steering is read once per frame. Returns the rim torque per tick.</summary>
    private static List<double> Slalom(int fps, bool smooth)
    {
        var v = TestCar.Make();
        v.Reset(0, 0, 0, 25, 4);
        var smoother = new SteerSmoother();
        var torque = new List<double>();
        for (int k = 0; k < 240 * 4; k++)
        {
            int frame = k * fps / 240;
            double read = 0.06 * Math.Sin(2 * Math.PI * 0.7 * frame / fps);
            v.Tick(new DriverInputs { SteerCmd = smooth ? smoother.Step(read, (ulong)frame) : read, Throttle = 0.25 });
            torque.Add(v.SteeringWheelTorqueTickMeanNm);
        }
        return torque;
    }

    /// <summary>RMS of the second difference on an even 4 ms grid: what the hands feel as knocks.</summary>
    private static double Roughness(IReadOnlyList<double> x) =>
        Math.Sqrt(Enumerable.Range(250, x.Count - 255).Average(i => Math.Pow(x[i + 1] - 2 * x[i] + x[i - 1], 2)));

    [Theory]
    [InlineData(30)] [InlineData(60)] [InlineData(90)]
    public void TheForceArrivesEvenly(int fps)
    {
        List<double> Old(List<double> t) => Enumerable.Range(0, 1000 - 10).Select(ms4 => t[Math.Min(t.Count - 1, (int)((ms4 * 0.004 * fps) + 1e-9) * 240 / fps + 240 / fps - 1)]).ToList();
        List<double> New(List<double> t)
        {
            var p = new FfbPlayout();
            var o = new List<double>();
            int k = 0;
            for (int i = 0; i < 1000 - 10; i++)
            {
                double now = i * 0.004;
                for (; k < t.Count && k * fps / 240 / (double)fps <= now + 1e-9; k++) p.Push(t[k], 0, k * fps / 240 / (double)fps);
                o.Add(p.Sample(now).Level);
            }
            output.WriteLine($"  lag at the end {1000 * p.LagS:F1} ms");
            return o;
        }
        double before = Roughness(Old(Slalom(fps, false))), after = Roughness(New(Slalom(fps, true)));
        output.WriteLine($"{fps} fps: roughness before {before:F4} N m, after {after:F4} N m ({before / after:F1} times smoother)");
        Assert.True(after < 0.25 * before);
    }

    /// <summary>The scale comes from an estimate: no car may be far off what its steering really does (curves at 25 m/s, with and without brakes).</summary>
    [Fact]
    public void TheEstimateSuitsEveryCar()
    {
        var g = GarageService.LoadDefault();
        foreach (var p in g.Presets)
        {
            var s = g.Apply(p.Selection).Spec;
            double worst = 0;
            foreach (bool brake in new[] { false, true })
            {
                var v = new Vehicle(s, TestCar.Settings) { AutoClutch = true };
                v.Reset(0, 0, 0, 25, 3);
                for (int k = 0; k < 240 * 5; k++)
                {
                    v.Tick(new DriverInputs { SteerCmd = 0.35 * k / 1200.0, Throttle = brake ? 0 : Math.Clamp(0.3 + 0.5 * (25 - v.State.VelocityE.Length), 0, 1), Brake = brake ? 0.15 : 0 });
                    worst = Math.Max(worst, Math.Abs(v.SteeringWheelTorqueTickMeanNm));
                }
            }
            double e = SteeringTorque.PeakEstimate(s);
            output.WriteLine($"{p.Id,-18} estimate {e,5:F1} N m, peak in a steering ramp {worst,5:F1} N m, ratio {worst / e:F2}");
            Assert.InRange(worst / e, 0.5, 1.4);   // the single-seater has its downforce at 45 m/s in the estimate, not in this test
        }
    }

    /// <summary>
    /// Hands off with the rim 20 degrees to the right. The player's wheel is a simple model (ASSUMED: 2 N m motor, 0.02 kg m2,
    /// a little friction, no damper of its own), through the whole chain. The rim must come back to the centre and stay there.
    /// </summary>
    [Theory]
    [InlineData(12, 60)] [InlineData(25, 30)] [InlineData(25, 60)] [InlineData(40, 30)] [InlineData(40, 90)] [InlineData(50, 60)]
    public void LetGoOfTheWheel_ItCentres(double speed, int fps)
    {
        foreach (double strength in speed > 45 ? new[] { 0.8 } : new[] { 0.8, 1.5 })   // stronger than that at 112 mph it still swings: KL-180
        foreach (double friction in new[] { 0.05, 0.12 })
        {
            var (far, late) = Release(1, new FfbSettings { Strength = strength }, speed, fps, friction);
            output.WriteLine($"{speed} m/s, {fps} fps, strength {strength}, friction {friction}: farthest {far} deg, last second within {late} deg");
            Assert.True(late < 16 && far < 35);
        }
    }

    /// <summary>What the owner had on 2026-12-30 (strength 1.2 of 20 N m, cap 0.4): with the wrong sign the rim runs to one side, and
    /// with the right sign alone, without the drag, it would still swing from side to side.</summary>
    [Theory]
    [InlineData(-1, 1)] [InlineData(1, 0)]
    public void LetGoOfTheWheel_TheOldForceRanAway(int sign, double steadiness)
    {
        var s = new FfbSettings { Strength = 1.2, AutoScale = false, FullScaleNm = 20, MaxOutput = 0.4, Linear = true, MinForce = 0, Steadiness = steadiness };
        var (far, late) = Release(sign, s, 25, 60, 0.12);
        output.WriteLine($"sign {sign}, steadiness {steadiness}: farthest {far} deg, last second within {late} deg");
        Assert.True(far > 90);
    }

    private (double, double) Release(int sign, FfbSettings settings, double speed, int fps, double friction)
    {
        var v = TestCar.Make();
        v.Reset(0, 0, 0, speed, speed > 30 ? 5 : 4);
        settings.RampInS = 0.2;
        var proc = new FfbProcessor(settings) { CarScaleNm = SteeringTorque.PeakEstimate(v.Spec) };
        var queue = new FfbPlayout();
        var smoother = new SteerSmoother();
        double rim = 20 * Math.PI / 180, rate = 0, farthest = 0, late = 0, lockRad = v.Spec.SteeringWheelLockRad;
        int tick = 0;
        for (int ms = 0; ms < 5000; ms++)
        {
            double now = ms / 1000.0;
            int frame = (int)(now * fps + 1e-9);
            if (ms == 0 || frame != (int)((ms - 1) / 1000.0 * fps + 1e-9))
                for (double read = rim; tick < (frame + 1) * 240 / fps; tick++)
                {
                    double angle = smoother.Step(read, (ulong)frame);
                    v.Tick(new DriverInputs { SteerCmd = -Math.Clamp(angle / lockRad, -1, 1), Throttle = 0.25 });
                    queue.Push(proc.Step(v.SteeringWheelTorqueTickMeanNm, angle, lockRad, 1.0 / 240, true, speed).Command, 0, now);
                }
            double motor = 2.0 * sign * queue.Sample(now).Level;
            rate += (motor - friction * Math.Tanh(rate / 0.05)) / 0.02 * 0.001;
            rim += rate * 0.001;
            if (Math.Abs(rim) > 450 * Math.PI / 180) { rim = Math.Sign(rim) * 450 * Math.PI / 180; rate = 0; }
            farthest = Math.Max(farthest, Math.Abs(rim));
            if (ms > 4000) late = Math.Max(late, Math.Abs(rim));
        }
        return (Math.Round(farthest * 57.3), Math.Round(late * 57.3, 1));
    }

    [Fact]
    public void AHangingGameFadesOut_AndAFlushIsSilentAtOnce()
    {
        var p = new FfbPlayout();
        for (int k = 0; k < 240; k++) p.Push(0.5, 0.2, k / 240.0);
        Assert.Equal(0.5, p.Sample(1.0).Level, 6);
        Assert.Equal((0.0, 0.0), p.Sample(1.0 + FfbPlayout.StaleAfterS + FfbPlayout.StaleFadeS + 0.01));
        p.Push(0.5, 0.2, 1.2);
        p.Flush();
        Assert.Equal((0.0, 0.0), p.Sample(1.2));
        // A stall, then the game goes on: the delay grows for it and comes back down.
        for (int k = 0; k < 240; k++) p.Push(k, 0, 2 + k / 240.0);
        for (int k = 0; k < 480; k++) { p.Push(240 + k, 0, 3.08 + k / 240.0); p.Sample(3.08 + k / 240.0); }
        Assert.InRange(p.LagS, 0, 0.01);
    }

    [Fact]
    public void ScaleCurveParkedAndOldSettings()
    {
        double Sent(FfbSettings s, double torque, double speed)
        {
            var p = new FfbProcessor(s) { CarScaleNm = 25 };
            FfbOutput o = default;
            for (int k = 0; k < 480; k++) o = p.Step(-torque, 0, 0, 1.0 / 240, true, speed);
            return o.Command;
        }
        FfbSettings S(bool linear) => new() { Strength = 1, Linear = linear, MinForce = 0 };
        Assert.Equal(1.0, Sent(S(false), 25, 30), 6);           // the car's peak fills the wheel either way, and does not clip
        Assert.Equal(0.2, Sent(S(true), 5, 30), 6);
        Assert.InRange(Sent(S(false), 5, 30), 0.24, 0.27);      // small forces lifted
        Assert.Equal(0.25 * 0.2, Sent(S(true), 5, 0), 6);       // parked
        // The owner's file of 2026-12-30: the strength was chosen against a force of the wrong sign.
        var old = FfbSettings.FromJson("{\"enabled\": true, \"strength\": 1.2, \"full_scale_nm\": 20, \"max_output\": 0.4, \"invert\": true, \"wheel_rotation_deg\": 1080}");
        Assert.Equal((0.8, 1.0, false, 1080.0), (old.Strength, old.MaxOutput, old.Invert, old.WheelRotationDeg));
        old.Strength = 1.1; old.Invert = true; old.CarTrim["gt3"] = 0.7;
        var back = FfbSettings.FromJson(old.ToJson());
        Assert.Equal((1.1, true, 0.7), (back.Strength, back.Invert, back.CarTrim["gt3"]));
    }

    [Fact]
    public void TheAutoButtonFindsThePeak()
    {
        var a = new FfbAutoScale();
        for (int k = 0; k < 240 * 30; k++) a.Add(10, 30, 1.0 / 240);
        Assert.Equal(0, a.PeakNm());
        for (int k = 0; k < 240 * 40; k++) a.Add(k < 10 ? 90 : k % 20 == 0 ? 22 : 8, 30, 1.0 / 240);   // ten ticks of a kerb
        Assert.InRange(a.PeakNm(), 22, 22.5);
    }
}
