using System;
using System.Linq;
using Mx5.Sim.Model;
using Mx5.Sim.Race;
using Xunit;
using Xunit.Abstractions;

namespace Mx5.Sim.Tests;

/// <summary>Slipstream and track limits (ADR-068).</summary>
public class RaceRulesTests(ITestOutputHelper log)
{
    [Fact]
    public void TheTowFadesBehindAndBesideACar()
    {
        double S(double gap, double side = 0, double v = 45) => 1 - Slipstream.Share(gap, side, 3.9, 1.74, v);
        Assert.InRange(S(2), 0.25, 0.30);
        Assert.InRange(S(3.9), 0.2, 0.25);
        Assert.True(S(20) < S(10) && S(10) < S(2) && S(60) < 0.02);
        Assert.Equal(0, S(5, 3.5), 12);
        Assert.Equal(0, S(-1), 12);
        Assert.Equal(0, S(5, 0, 5), 12);
    }

    [Fact]
    public void ACarBehindAnotherIsPulledAlong()
    {
        double After(double share)
        {
            var v = new Vehicle(TestCar.Make().Spec, TestCar.Make().Settings) { AutoClutch = true };
            v.Reset(0, 0, 0, 45, 5);
            for (int k = 0; k < 240 * 8; k++) { v.AirShare = share; v.Tick(new DriverInputs { Throttle = 1 }); }
            return v.State.VelocityE.Length;
        }
        double alone = After(1), tow = After(0.77);
        log.WriteLine($"8 s flat out from 45 m/s: {alone:F2} alone, {tow:F2} m/s behind another car");
        Assert.InRange(tow - alone, 0.5, 5);
    }

    [Fact]
    public void InTheFieldOnlyTheCarBehindGetsIt()
    {
        var f = RainRaceTests.Field("silverstone", 2, 1, 0, RainRaceTests.Slick);
        f.Entries[1].Driver.SetPace(0.88);                       // a little faster than the 0.86 in front, and following as close
        f.Entries[1].Driver.GapS = 0.28;                         // as an expert: it stays in the tow
        double behind = 1, front = 1;
        while (f.TimeS < 60) { f.Step(); behind = Math.Min(behind, f.Entries[1].Car.AirShare); front = Math.Min(front, f.Entries[0].Car.AirShare); }
        log.WriteLine($"most saved: behind {1 - behind:P0}, in front {1 - front:P0}");
        Assert.InRange(behind, 0.7, 0.9);
        Assert.Equal(1, front);
    }

    /// <summary>A car carried off the road and back: at full speed it is a cut, slowly it is not; the fourth cut costs 5 s.</summary>
    [Fact]
    public void CuttingCostsTime_ASlowMistakeDoesNot()
    {
        var f = RainRaceTests.Field("silverstone", 1, 3, 0, RainRaceTests.Slick);
        var e = f.Entries[0];
        e.Human = true;
        while (f.State == RaceField.Phase.Lights) f.Step();
        double at = 500;
        void Trip(double share)
        {
            for (int part = 0; part < 3; part++)                 // on the road, 50 m beside it, on the road
                for (double end = at + 50; at < end;)
                {
                    int i = f.Line.Mod((int)(at / f.Line.StepM));
                    at += share * e.Driver.PlannedSpeed(i) / 240;
                    RaceTests.Place(e.Car, f.Line, i, part == 1 ? f.Line.HalfL[i] + 2.5 : 0);
                    if (part == 0 && end - at > 49) e.Driver.Placed();
                    f.Step();
                }
        }
        Trip(0.6); Trip(0.7);
        Assert.Equal(0, e.Cuts);
        Trip(1); Trip(1.1); Trip(1);
        Assert.Equal((3, 0.0), (e.Cuts, e.PenaltyS));
        Trip(1);
        Assert.Equal((4, RaceField.CutS), (e.Cuts, e.PenaltyS));
    }

    [Fact]
    public void APenaltyChangesTheOrder()
    {
        var f = RainRaceTests.Field("knockhill", 2, 1, 0, RainRaceTests.Slick);
        while (f.State != RaceField.Phase.Finished && f.TimeS < 200) f.Step();
        Assert.Equal([0, 1], f.Order());
        f.Entries[0].PenaltyS = 60;
        Assert.Equal([1, 0], f.Order());
    }

    /// <summary>The computer drivers get no advantage from the grass either.</summary>
    [Fact]
    public void ComputerDriversRarelyCut()
    {
        var f = RainRaceTests.Field("oulton", 8, 2, 0, RainRaceTests.Slick);
        while (f.State != RaceField.Phase.Finished && f.TimeS < 400) f.Step();
        log.WriteLine("cuts " + string.Join(",", f.Entries.Select(e => e.Cuts)) + ", touches " + f.Entries.Sum(e => e.Contacts));
        Assert.True(f.Entries.Sum(e => e.Cuts) <= 3);
        Assert.All(f.Entries, e => Assert.Equal(0, e.PenaltyS));
    }
}
