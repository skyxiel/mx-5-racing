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

    /// <summary>The firing note follows the number of cylinders, and only the V8 with a cross-plane crank burbles below it.</summary>
    [Theory]
    [InlineData(EngineKind.V8Cross, 8, 3500)] [InlineData(EngineKind.FlatSix, 6, 6000)] [InlineData(EngineKind.V8Flat, 8, 8000)]
    public void OtherEngines_FireAtTheirOwnPitch_AsLoudAsTheFour(EngineKind engine, int cylinders, float rpm)
    {
        var state = Idle with { Rpm = rpm, Throttle = 1, OpenExhaust = true, Engine = engine };
        var x = Render(new CarSoundSynth(), state, 1); var four = Render(new CarSoundSynth(), state with { Engine = EngineKind.Four }, 1);
        double firing = rpm / 120.0 * cylinders, at = Tone(x, firing), beside = new[] { 0.57, 0.81, 1.19, 1.43 }.Max(f => Tone(x, firing * f));
        double turn = rpm / 60.0, below = Enumerable.Range(1, cylinders - 1).Max(i => Tone(x, turn * 0.5 * i)) / at, level = 20 * Math.Log10(Rms(x) / Rms(four));
        output.WriteLine($"{engine}: firing {firing:F0} Hz, {20 * Math.Log10(at / beside):F0} dB above its neighbours; strongest note below it {below:F2} of it; {level:F1} dB against the four");
        Assert.True(at > 4 * beside);
        Assert.InRange(level, -3, 3);
        if (engine == EngineKind.V8Cross) Assert.True(below > 0.35); else Assert.True(below < 0.35);
    }

    /// <summary>A kart's single cylinder: the four-stroke bangs every second turn, the two-stroke every turn.</summary>
    [Theory]
    [InlineData(EngineKind.Single, 5000, 0.5)] [InlineData(EngineKind.TwoStroke, 9000, 1.0)]
    public void KartEngines_FireAtTheirOwnPitch(EngineKind engine, float rpm, double perTurn)
    {
        var state = Idle with { Rpm = rpm, Throttle = 1, OpenExhaust = true, Engine = engine };
        var x = Render(new CarSoundSynth(), state, 1); var four = Render(new CarSoundSynth(), state with { Engine = EngineKind.Four }, 1);
        double firing = rpm / 60.0 * perTurn, beside = new[] { 0.57, 0.81, 1.19, 1.43 }.Max(f => Tone(x, firing * f)), level = 20 * Math.Log10(Rms(x) / Rms(four));
        output.WriteLine($"{engine}: firing {firing:F0} Hz, {20 * Math.Log10(Tone(x, firing) / beside):F0} dB above its neighbours; {level:F1} dB against the four");
        Assert.True(Tone(x, firing) > 4 * beside);
        Assert.InRange(level, -4, 3);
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
        var everything = full with { Squeal = 1, SquealRear = 1, Work = 1, Scrub = 1, Loose = 1, Impact = 1, Kerb = 1, Hit = 1, Scrape = 1, TyrePan = 1, KerbPan = 1, HitPan = 1, Wet = 1, Rain = 1, Turbo = true, StraightCut = true, OpenExhaust = true, OpenCar = true, InCar = true };
        var x = Render(s, everything, 2);
        Assert.All(x, v => Assert.True(float.IsFinite(v) && Math.Abs(v) < 0.98f));
        Assert.True(Rms(Render(s, everything with { Squeal = float.NaN }, 0.2)) > 0.01);   // a bad frame is dropped, not kept
        Assert.True(Rms(Render(s, everything with { Audible = false }, 0.2, 1.0)) < 1e-4);
    }

    private static (double L, double R) Ears(CarSoundState st, double seconds = 0.6)
    {
        var s = new CarSoundSynth(); s.Set(st);
        var l = new float[(int)(0.4 * CarSoundSynth.Rate)]; var r = new float[l.Length];
        s.Render(l, r);
        l = new float[(int)(seconds * CarSoundSynth.Rate)]; r = new float[l.Length];
        s.Render(l, r);
        return (Rms(l), Rms(r));
    }

    [Fact]
    public void TyresAndKerbs_AreHeardOnTheirSide_AndOverTheEngine()
    {
        var still = new CarSoundState { Audible = true, SpeedMs = 25 };
        foreach (var (name, st) in new[] { ("squeal", still with { Squeal = 0.8f, TyrePan = 0.8f }), ("kerb", still with { Kerb = 0.9f, KerbPan = 1 }) })
        {
            var (l, r) = Ears(st);
            output.WriteLine($"{name} on the right: {20 * Math.Log10(r / l):F1} dB louder in the right ear");
            Assert.True(r > 1.4 * l);
        }
        double Db(CarSoundState st) => 20 * Math.Log10(Ears(st).L);
        var drive = new CarSoundState { Audible = true, Running = true, Rpm = 5500, Throttle = 0.5f, SpeedMs = 25, Gear = 3, InCar = true };
        double engine = Db(drive with { SpeedMs = 0 }), kerb = Db(still with { InCar = true, Kerb = 0.9f }), work = Db(still with { InCar = true, Work = 1 }), howl = Db(still with { InCar = true, Work = 1, Squeal = 0.8f }), roll = Db(still with { InCar = true });
        output.WriteLine($"in the cabin at 25 m/s, dB: engine at half throttle {engine:F0}, kerb {kerb:F0}, tyres near the limit {work:F0}, howling {howl:F0}, rolling only {roll:F0}");
        Assert.True(kerb > engine - 9 && howl > engine - 9 && work > roll + 5 && howl > work + 4);
    }

    [Fact]
    public void FrontAndRearTyres_HowlAtDifferentPitch()
    {
        var st = new CarSoundState { Audible = true, SpeedMs = 20 };
        double Pitch(CarSoundState s)
        {
            var x = Render(new CarSoundSynth(), s, 1);
            return Enumerable.Range(0, 80).Select(k => 600.0 + 8 * k).MaxBy(hz => Enumerable.Range(-6, 13).Sum(d => Tone(x, hz + 5 * d)));
        }
        double front = Pitch(st with { Squeal = 0.8f }), rear = Pitch(st with { SquealRear = 0.8f });
        output.WriteLine($"front {front:F0} Hz, rear {rear:F0} Hz");
        Assert.True(front > rear * 1.12);
    }

    [Fact]
    public void AHit_IsHeardOverTheEngine_AndDiesAway()
    {
        var s = new CarSoundSynth(); var st = Idle with { Rpm = 4000, Throttle = 0.6f, SpeedMs = 20, Gear = 3, InCar = true };
        double before = Rms(Render(s, st, 0.2));
        double hit = Rms(Render(s, st with { Hit = 0.8f }, 0.12, 0)), after = Rms(Render(s, st, 0.2, 1.5));
        output.WriteLine($"hit {20 * Math.Log10(hit / before):F1} dB over the engine, afterwards {20 * Math.Log10(after / before):F1} dB");
        Assert.True(hit > 1.5 * before && Math.Abs(20 * Math.Log10(after / before)) < 1);
        Assert.True(Rms(Render(s, new() { Audible = true, SpeedMs = 15, Scrape = 1 }, 0.3, 1)) > 3 * Rms(Render(new(), new() { Audible = true, SpeedMs = 15 }, 0.3, 1)));
    }

    /// <summary>The throttle needs 0.05 s to close (CarSpec), so it never drops from full to nothing within one drawn frame.</summary>
    [Theory]
    [InlineData(30)]
    [InlineData(75)]
    [InlineData(240)]
    public void LiftingOff_PopsWithAnOpenExhaustOnly_AtAnyFrameRate(int fps)
    {
        double Loudest(bool open)
        {
            var s = new CarSoundSynth(); double throttle = 1; var all = new System.Collections.Generic.List<float>();
            for (int f = 0; f < 1.6 * fps; f++)
            {
                if (f > fps) throttle *= Math.Exp(-1.0 / fps / 0.05);
                s.Set(Idle with { Rpm = 6000, Throttle = (float)throttle, OpenExhaust = open });
                var l = new float[CarSoundSynth.Rate / fps]; s.Render(l, new float[l.Length]);
                if (f > 1.15 * fps) all.AddRange(l);
            }
            return all.Max(Math.Abs) / Rms([.. all]);
        }
        double open = Loudest(true), shut = Loudest(false);
        output.WriteLine($"{fps} fps: peak over average {open:F1} with an open exhaust, {shut:F1} with the standard one");
        Assert.True(open > 1.25 * shut);
    }

    [Fact]
    public void RivalLoops_KeepStep_AndJoinWithoutAClick()
    {
        float[] pull = CarSoundSynth.EngineLoop(5000, 1, true, 48), coast = CarSoundSynth.EngineLoop(5000, 0, true, 48);
        Assert.Equal(48 * 120.0 / 5000 * CarSoundSynth.Rate, pull.Length, 0.5);
        Assert.Equal(pull.Length, coast.Length);
        foreach (var x in new[] { pull, coast })
        {
            double step = 0;
            for (int i = 1; i < x.Length; i++) step = Math.Max(step, Math.Abs(x[i] - x[i - 1]));
            output.WriteLine($"level {20 * Math.Log10(Rms(x)):F0} dB, largest step {step:F3}, at the join {Math.Abs(x[0] - x[^1]):F3}");
            Assert.True(Math.Abs(x[0] - x[^1]) <= step);
        }
        Assert.True(Rms(pull) > 1.5 * Rms(coast));
        // Faded into each other the firing note must add up, not cancel.
        var both = pull.Zip(coast, (a, b) => a + b).ToArray();
        output.WriteLine($"firing note: pulling {Tone(pull, 5000 / 30.0):F3}, coasting {Tone(coast, 5000 / 30.0):F3}, together {Tone(both, 5000 / 30.0):F3}");
        Assert.True(Tone(both, 5000 / 30.0) > Tone(pull, 5000 / 30.0));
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
