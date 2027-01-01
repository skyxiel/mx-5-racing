using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text;
using Mx5.Sim.Compare;
using Mx5.Sim.Parameters;
using Xunit;
using Xunit.Abstractions;

namespace Mx5.Sim.Tests;

/// <summary>
/// The comparison with iRacing recordings (ADR-180). No recording is in the repository: the tests write files in the same
/// layout from our own car, so the right answer is known.
/// </summary>
public class CompareTests(ITestOutputHelper output)
{
    private static readonly Lazy<DriveLog> Ours = new(() => OurCarRuns.Drive(TestCar.Spec, TestCar.Settings));

    private static string Write(DriveLog l, double massKg, double frontShare = 0.52, bool flip = false, string car = "Global Mazda MX-5 Cup")
    {
        double s = flip ? -1 : 1, w = massKg * Units.StandardGravity / 2;
        (string Name, int Type, Func<int, double> Of)[] vars =
        [
            ("Speed", 4, k => l.Speed[k]), ("RPM", 4, k => l.Rpm[k]), ("Gear", 2, k => l.Gear[k]), ("Throttle", 4, k => l.Throttle[k]), ("Brake", 4, k => l.Brake[k]),
            ("SteeringWheelAngle", 4, k => s * l.Steer[k]), ("YawRate", 4, k => l.YawRate[k]), ("LatAccel", 4, k => s * l.LatAccel[k]), ("LongAccel", 4, k => l.LongAccel[k]),
            ("Roll", 4, k => l.Roll[k]), ("Pitch", 4, k => l.Pitch[k]), ("SteeringWheelTorque", 4, k => l.SteerTorque[k]), ("IsOnTrack", 1, k => l.Valid[k] ? 1 : 0), ("SessionTime", 5, k => k * l.Dt),
        ];
        int[] size = [1, 1, 4, 4, 4, 8];
        string text = FormattableString.Invariant($"---\nWeekendInfo:\n TrackDisplayName: Test pad\nDriverInfo:\n DriverCarIdx: 7\n DriverCarRedLine: 7500.000\n DriverCarGearNumForward: 6\n DriverCarVersion: test\n Drivers:\n - CarIdx: 0\n   CarScreenName: Pace Car\n - CarIdx: 7\n   CarScreenName: {car}\nCarSetup:\n Chassis:\n  LeftFront:\n   CornerWeight: {w * frontShare} N\n  LeftRear:\n   CornerWeight: {w * (1 - frontShare)} N\n  RightFront:\n   CornerWeight: {w * frontShare} N\n  RightRear:\n   CornerWeight: {w * (1 - frontShare)} N\n...\n");
        var yaml = Encoding.Latin1.GetBytes(text);
        int varsAt = 144, textAt = varsAt + 144 * vars.Length, rowsAt = textAt + yaml.Length, row = vars.Sum(v => size[v.Type]);
        string path = Path.Combine(Path.GetTempPath(), $"mx5_compare_{Guid.NewGuid():N}.ibt");
        using var b = new BinaryWriter(File.Create(path));
        foreach (int x in new[] { 2, 1, (int)Math.Round(1 / l.Dt), 0, yaml.Length, textAt, vars.Length, varsAt, 1, row, 0, 0, 0, rowsAt }) b.Write(x);
        b.Write(new byte[varsAt - 56]);
        int offset = 0;
        foreach (var v in vars)
        {
            b.Write(v.Type); b.Write(offset); b.Write(1); b.Write(0);
            b.Write(Encoding.Latin1.GetBytes(v.Name.PadRight(128, '\0')));
            offset += size[v.Type];
        }
        b.Write(yaml);
        for (int k = 0; k < l.Count; k++)
            foreach (var v in vars)
            {
                double x = v.Of(k);
                if (v.Type == 1) b.Write((byte)x); else if (v.Type == 2) b.Write((int)x); else if (v.Type == 4) b.Write((float)x); else b.Write(x);
            }
        return path;
    }

    private CompareResult Compare(string path)
    {
        try
        {
            var r = CarComparison.Run([path], TestCar.Spec, TestCar.Settings);
            foreach (var x in r.Rows) output.WriteLine($"{x.Id,-11} {x.Theirs,9:F3} {x.Ours,9:F3} {x.Unit,-6} {x.OffPercent,7:F1} % {x.Verdict}  apart {x.Apart:F2}");
            return r;
        }
        finally { File.Delete(path); }
    }

    [Fact]
    public void ARecordingOfOurOwnCarIsTheSameCar()
    {
        // Opposite signs for steering and sideways acceleration: the reader has to sort that out.
        var r = Compare(Write(Ours.Value, TestCar.Spec.MassKg, flip: true));
        Assert.Equal("Global Mazda MX-5 Cup", r.Car);
        Assert.Equal(["Test pad"], r.Tracks);
        Assert.All(r.Rows, x => Assert.True(x.Verdict == "same", $"{x.Id}: {x.Theirs} against {x.Ours}"));
    }

    [Fact]
    public void ADifferentCarIsFoundOut()
    {
        var s = TestCar.Spec;
        var other = s with
        {
            SteeringRatio = s.SteeringRatio * 1.2, SteeringWheelLockRad = s.SteeringWheelLockRad * 1.2,
            Tyre = s.Tyre with { MuY0 = s.Tyre.MuY0 * 0.88, MuX0 = s.Tyre.MuX0 * 0.88 },
            Engine = s.Engine with { WotTorqueNm = s.Engine.WotTorqueNm.Select(t => t * 0.85).ToArray() },
        };
        var r = Compare(Write(OurCarRuns.Drive(other, TestCar.Settings), s.MassKg * 0.9));
        CompareRow Row(string id) => r.Rows.Single(x => x.Id == id);
        Assert.InRange(Row("mass").OffPercent, 11, 11.3);
        Assert.InRange(Row("pull_3").OffPercent, 10, 30);
        Assert.InRange(Row("corner").OffPercent, 8, 18);
        Assert.InRange(Row("brake").OffPercent, 6, 18);
        Assert.InRange(Row("ratio").OffPercent, -20, -13);
        Assert.Equal("off", Row("same_turn").Verdict);
        Assert.NotEqual("same", Row("same_speed").Verdict);
        Assert.Equal("same", Row("gear_4").Verdict);
    }

    [Fact]
    public void WhatWasNotDrivenIsMissingNotGuessed()
    {
        var r = new DriveLog.Recorder();
        var v = TestCar.Make();
        v.Reset(0, 0, 0, 20, 3);
        for (int k = 0; k < 240 * 5; k++) { var u = new Model.DriverInputs { Throttle = 0.2 }; v.Tick(u); r.Add(v, u); }
        var rows = CarComparison.Measured(r.Log(), Ours.Value).ToDictionary(x => x.Id);
        foreach (string id in new[] { "zero_60", "brake", "corner", "ratio", "pull_3" }) Assert.Equal("missing", rows[id].Verdict);
        Assert.All(rows.Values, x => Assert.NotEqual("", x.Needs));
    }

    [Fact]
    public void OtherFilesAreRefused()
    {
        string path = Path.GetTempFileName();
        try
        {
            File.WriteAllBytes(path, Enumerable.Range(0, 5000).Select(i => (byte)(i * 7)).ToArray());
            Assert.Throws<FormatException>(() => new IbtFile(path));
            File.WriteAllBytes(path, []);
            Assert.Throws<FormatException>(() => new IbtFile(path));
        }
        finally { File.Delete(path); }
    }
}
