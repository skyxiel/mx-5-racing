using System;
using System.Diagnostics;
using System.IO;
using System.Linq;
using Mx5Racing.Audio;
using Xunit;
using Xunit.Abstractions;

namespace Mx5.Sim.Tests;

/// <summary>The generated car sound, measured: pitch, level, clipping, silence and cost. Nobody has judged how it sounds here.</summary>
public class CarSoundTests(ITestOutputHelper output)
{
    private static CarSoundState Idle => new() { Rpm = 850, Throttle = 0.03f, Running = true, Audible = true };

    private static float[] Render(CarSoundSynth s, CarSoundState st, double seconds, double settle = 0.5)
    {
        s.Set(st);
        var skip = new float[(int)(settle * CarSoundSynth.Rate)];
        s.Render(skip, new float[skip.Length]);
        var l = new float[(int)(seconds * CarSoundSynth.Rate)];
        s.Render(l, new float[l.Length]);
        return l;
    }

    private static double Rms(float[] x) => Math.Sqrt(x.Average(v => (double)v * v));

    /// <summary>Goertzel power at one frequency.</summary>
    private static double Tone(float[] x, double hz)
    {
        double w = 2 * Math.PI * hz / CarSoundSynth.Rate, re = 0, im = 0;
        for (int i = 0; i < x.Length; i++) { double h = 0.5 - 0.5 * Math.Cos(2 * Math.PI * i / x.Length); re += h * x[i] * Math.Cos(w * i); im += h * x[i] * Math.Sin(w * i); }
        return Math.Sqrt(re * re + im * im) / x.Length;
    }

    [Theory]
    [InlineData(850, 0.03f)]
    [InlineData(3000, 0.5f)]
    [InlineData(6800, 1f)]
    public void Engine_PitchIsTheFiringFrequency(float rpm, float throttle)
    {
        var x = Render(new CarSoundSynth(), Idle with { Rpm = rpm, Throttle = throttle }, 1);
        double firing = rpm / 30.0, at = Tone(x, firing);
        double beside = new[] { 0.62, 0.81, 1.19, 1.38 }.Max(f => Tone(x, firing * f));
        output.WriteLine($"{rpm} rpm: firing {firing:F0} Hz stands {20 * Math.Log10(at / beside):F0} dB above its neighbours; level {20 * Math.Log10(Rms(x)):F0} dB");
        Assert.True(at > 4 * beside);
    }

    [Fact]
    public void Levels_AreOrdered_NeverClip_AndFadeToSilence()
    {
        double Db(CarSoundState st) => 20 * Math.Log10(Rms(Render(new CarSoundSynth(), st, 1)));
        var full = Idle with { Rpm = 7000, Throttle = 1, SpeedMs = 50, Gear = 4 };
        double idle = Db(Idle), cruise = Db(Idle with { Rpm = 3000, Throttle = 0.25f, SpeedMs = 25, Gear = 5 }), flat = Db(full);
        double off = Db(new() { Audible = true }), squeal = Db(new() { Audible = true, SpeedMs = 15, Squeal = 1 }), rollOnly = Db(new() { Audible = true, SpeedMs = 15 });
        double gravel = Db(new() { Audible = true, SpeedMs = 15, Loose = 1, Scrub = 0.6f }), rain = Db(new() { Audible = true, Rain = 1 });
        output.WriteLine($"dB: idle {idle:F0}, cruise {cruise:F0}, flat out {flat:F0}; engine off and still {off:F0}; rolling {rollOnly:F0}, squeal {squeal:F0}, gravel {gravel:F0}, rain {rain:F0}");
        Assert.True(idle < cruise - 1 && cruise < flat - 2);
        Assert.True(off < -80);
        Assert.True(squeal > rollOnly + 6 && gravel > rollOnly + 6);
        double seven = Db(full with { OpenCar = true, InCar = true }), closed = Db(full with { InCar = true });
        output.WriteLine($"inside, flat out: MX-5 {closed:F1}, Seven {seven:F1}");
        Assert.True(seven > closed + 2);
        var s = new CarSoundSynth();
        var everything = full with { Squeal = 1, Scrub = 1, Loose = 1, Impact = 1, Wet = 1, Rain = 1, Turbo = true, StraightCut = true, OpenExhaust = true, OpenCar = true, InCar = true };
        var x = Render(s, everything, 2);
        Assert.All(x, v => Assert.True(float.IsFinite(v) && Math.Abs(v) < 0.98f));
        Assert.True(Rms(Render(s, everything with { Squeal = float.NaN }, 0.2)) > 0.01);   // a bad frame is dropped, not kept
        Assert.True(Rms(Render(s, everything with { Audible = false }, 0.2, 1.0)) < 1e-4);
    }

    [Fact]
    public void AMinuteOfDriving_StaysFinite_AndIsCheap()
    {
        var s = new CarSoundSynth(); var l = new float[533]; var r = new float[533];
        var file = Environment.GetEnvironmentVariable("CAR_SOUND_WAV");
        using var raw = file == null ? null : new BinaryWriter(File.Create(file));
        var sw = Stopwatch.StartNew(); float worst = 0;
        for (int f = 0; f < 3600; f++)
        {
            float t = f / 60f, g = t % 6f; int gear = 1 + (int)(t / 6f) % 5;
            s.Set(new() { Rpm = 2500 + 700 * g, Throttle = g < 5.4f ? 1 : 0, SpeedMs = 8 * gear + g, Gear = gear, Running = true, Audible = true, StraightCut = true, OpenExhaust = true,
                Loose = t > 30 ? 1 : 0, Scrub = t > 30 ? 0.5f + 0.5f * MathF.Sin(t) : 0, Squeal = t < 30 && t % 7 > 5.5f ? 0.9f : 0, Impact = f % 97 == 0 ? 0.6f : 0, Rain = t > 50 ? 1 : 0, Turbo = t > 40 });
            s.Render(l, r);
            foreach (float v in l) { Assert.True(float.IsFinite(v)); worst = Math.Max(worst, Math.Abs(v)); }
            if (raw != null) for (int i = 0; i < l.Length; i++) { raw.Write((short)(l[i] * 32000)); raw.Write((short)(r[i] * 32000)); }
        }
        output.WriteLine($"60 s rendered in {sw.Elapsed.TotalSeconds:F2} s ({sw.Elapsed.TotalSeconds / 3600 * 1000:F2} ms a frame at 60 fps), peak {worst:F2}");
        Assert.True(sw.Elapsed.TotalSeconds < 15);
    }
}
