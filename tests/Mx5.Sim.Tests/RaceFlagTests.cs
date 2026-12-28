using System;
using System.Linq;
using Mx5.Sim.Model;
using Mx5.Sim.Race;
using Xunit;
using Xunit.Abstractions;

namespace Mx5.Sim.Tests;

/// <summary>Flags, blame for contacts and the red flag (ADR-071).</summary>
public class RaceFlagTests(ITestOutputHelper log)
{
    /// <summary>Cars that only go where the test puts them, some time after the start.</summary>
    private static RaceField Racing(int cars, int laps = 5, double at = 20)
    {
        var f = RainRaceTests.Field("silverstone", cars, laps, 0, RainRaceTests.Slick);
        foreach (var e in f.Entries) e.Human = true;
        while (f.TimeS < at) { for (int k = 0; k < cars; k++) Hold(f, k, 300 + 300 * k); f.Step(); }
        return f;
    }

    /// <summary>At its own planned speed at a place on the lap [m], unless another speed is given.</summary>
    private static void Hold(RaceField f, int k, double s, double off = 0, double speed = -1)
    {
        int i = f.Line.Mod((int)(s / f.Line.StepM));
        RaceTests.Place(f.Entries[k].Car, f.Line, i, off, speed < 0 ? f.Entries[k].Driver.PlannedSpeed(i) : speed);
    }

    private static void Steps(RaceField f, double seconds, Action each)
    {
        for (double t = 0; t < seconds; t += 1.0 / 240) { each(); f.Step(); }
    }

    [Fact]
    public void GreenAtTheStart_ChequeredAtTheEnd()
    {
        var f = RainRaceTests.Field("knockhill", 2, 1, 0, RainRaceTests.Slick);
        while (f.State == RaceField.Phase.Lights) { Assert.Equal(RaceFlag.None, f.FlagAt(0, true)); f.Step(); }
        f.Step();
        Assert.All(f.Entries, e => Assert.Equal(RaceFlag.Green, e.Flag));
        while (f.State != RaceField.Phase.Finished && f.TimeS < 200) f.Step();
        f.Step();
        Assert.All(f.Entries, e => Assert.Equal(RaceFlag.Chequered, e.Flag));
        Assert.Equal(RaceFlag.Chequered, f.FlagAt(0, true));
        Assert.Equal(RaceFlag.None, f.FlagAt(f.Line.Count / 2, false));
        Assert.Equal(0, f.Reds);
    }

    [Fact]
    public void AStoppedCarBringsOutTheYellows_AndGreenFollows()
    {
        var f = Racing(3);
        double wide = f.Line.HalfL[f.Line.Mod((int)(900 / f.Line.StepM))] + 4;
        Steps(f, 2, () => { Hold(f, 0, 900, wide, 0); Hold(f, 1, 700); Hold(f, 2, 1500); });
        Assert.Equal(RaceFlag.Yellow, f.Entries[1].Flag);
        Assert.NotEqual(RaceFlag.Yellow, f.Entries[0].Flag);     // not for its own sake
        Assert.Equal(RaceFlag.None, f.Entries[2].Flag);          // already past it
        Assert.Equal(RaceFlag.Yellow, f.FlagAt((int)(650 / f.Line.StepM), false));
        Assert.Equal(RaceFlag.None, f.FlagAt((int)(1000 / f.Line.StepM), false));
        Steps(f, 2, () => { Hold(f, 0, 900, 0, 0); Hold(f, 1, 700); Hold(f, 2, 1500); });
        Assert.Equal(RaceFlag.DoubleYellow, f.Entries[1].Flag);
        Steps(f, 1, () => { Hold(f, 0, 900); Hold(f, 1, 700); Hold(f, 2, 1500); });
        Assert.Equal(RaceFlag.Green, f.Entries[1].Flag);
        Steps(f, 4, () => { Hold(f, 0, 900); Hold(f, 1, 700); Hold(f, 2, 1500); });
        Assert.Equal(RaceFlag.None, f.Entries[1].Flag);
    }

    [Fact]
    public void BlueForACarAboutToBeLapped_WhiteForASlowOne()
    {
        var f = Racing(2);
        void Go() { Hold(f, 0, 700); Hold(f, 1, 730); }
        Steps(f, 0.1, Go);
        Assert.Equal(RaceFlag.None, f.Entries[1].Flag);          // racing for position
        f.Entries[0].Distance += f.Line.LengthM;
        Steps(f, 0.1, Go);
        Assert.Equal((RaceFlag.None, RaceFlag.Blue), (f.Entries[0].Flag, f.Entries[1].Flag));
        f = Racing(2);
        Steps(f, 3, () => { Hold(f, 0, 700); Hold(f, 1, 900, 0, 0.4 * f.Entries[1].Driver.PlannedSpeed((int)(900 / f.Line.StepM))); });
        Assert.Equal(RaceFlag.White, f.Entries[0].Flag);
    }

    /// <summary>Two cars driven into each other: a at (0, 0) of its own frame, b ahead and to the left of it.</summary>
    private static RaceField Hit(double aheadM, double leftM, double va, double vb, double leftwardsA = 0, bool backB = false, double leftwardsB = 0, RaceField? again = null)
    {
        var f = again ?? Racing(2);
        Hold(f, 0, 700, 0, va); Hold(f, 1, 700 + aheadM, leftM, vb);
        foreach (var e in f.Entries) e.Driver.Placed();
        f.Step();                                                // the field sees them standing apart before they are moved in
        int i = f.Line.Mod((int)(700 / f.Line.StepM));
        Vec3 left = new(f.Line.Nx[i], f.Line.Ny[i], 0);
        var (a, b) = (f.Entries[0].Car.State, f.Entries[1].Car.State);
        a.VelocityE += leftwardsA * left;
        b.VelocityE += leftwardsB * left;
        if (backB) b.VelocityE = -1 * b.VelocityE;
        var on = new Vec3(left.Y, -left.X, 0);
        double shrink = Math.Abs(aheadM) > 3 ? 3.7 : aheadM;
        b.PositionE = new Vec3(a.PositionE.X + on.X * shrink + left.X * Math.Min(leftM, 1.65), a.PositionE.Y + on.Y * shrink + left.Y * Math.Min(leftM, 1.65), a.PositionE.Z);
        f.Step();
        return f;
    }

    private static (int Car, double S)[] Decisions(RaceField f) => [.. f.Rulings.Select(r => (r.Car, r.Seconds))];

    [Fact]
    public void TheOneWhoRunsIntoAnotherIsToBlame()
    {
        var f = Hit(6, 0, 34, 30);
        Assert.Equal([(0, 0.0)], Decisions(f));                  // first one, not hard: a warning
        Assert.Equal(1, f.Entries[0].Crashes);
        Assert.Equal(1, f.Rulings[0].Other);
        Steps(f, 5, () => { Hold(f, 0, 700); Hold(f, 1, 1000); });
        Hit(6, 0, 34, 30, again: f);
        Assert.Equal([(0, 0.0), (0, RaceField.ContactS)], Decisions(f));
        Assert.Equal((RaceField.ContactS, 0.0), (f.Entries[0].PenaltyS, f.Entries[1].PenaltyS));
        Assert.Equal([(0, RaceField.HardContactS)], Decisions(Hit(6, 0, 42, 30)));
        Assert.Equal([(0, 0.0)], Decisions(Hit(0, 2.6, 30, 30, leftwardsA: 4)));       // moved over into the car beside it
        Assert.Equal([(1, 0.0)], Decisions(Hit(0, 2.6, 30, 30, leftwardsB: -4)));
        Assert.Equal(1, Decisions(Hit(6, 0, 15, 12, backB: true)).Single().Car);       // against the traffic
    }

    [Fact]
    public void RacingIncidentsCostNobodyAnything()
    {
        Assert.Empty(Decisions(Hit(6, 0, 31, 30)));                                    // a nudge
        Assert.Empty(Decisions(Hit(0, 2.6, 30, 30, leftwardsA: 2, leftwardsB: -2)));   // both moved over
        Assert.Empty(Decisions(Hit(6, 0, 20, 2)));                                     // it stood on the road
    }

    [Fact]
    public void ABigShortCutCostsWhatItGainedAndMore()
    {
        var f = Racing(1);
        double off = f.Line.HalfL.Max() + 4;
        Hold(f, 0, 700); f.Entries[0].Driver.Placed(); f.Step();
        for (double s = 700; s < 900; s += 1) { Hold(f, 0, s, off); f.Step(); }         // 200 m in under a second
        Hold(f, 0, 900); f.Step();
        Assert.Equal(1, f.Entries[0].Cuts);
        Assert.InRange(f.Entries[0].PenaltyS, RaceField.CutS + 3, RaceField.CutS + 9);
    }

    [Fact]
    public void ThreeCarsBlockingTheRoadStopTheRace_ItStartsAgainInOrder()
    {
        var f = Racing(5, laps: 3);
        int[] order = [];
        f.Entries[4].Distance -= f.Line.LengthM;                 // one a lap down
        f.Entries[4].Laps = -1;
        Steps(f, 6, () =>
        {
            if (f.State == RaceField.Phase.Red) return;
            order = f.Order();
            for (int k = 0; k < 3; k++) Hold(f, k, 900 + 10 * k, 0, 0);
            Hold(f, 3, 300); Hold(f, 4, 500);
        });
        Assert.Equal((RaceField.Phase.Red, 1), (f.State, f.Reds));
        Assert.All(f.Entries, e => Assert.Equal(RaceFlag.Red, e.Flag));
        Assert.Equal(RaceFlag.Red, f.FlagAt(1000, false));
        double clock = f.TimeS;
        while (!f.RestartDue) f.Step();
        foreach (var e in f.Entries) e.Human = false;            // the computer takes over
        f.Restart();
        Assert.Equal(order, f.Order());
        Assert.Equal(-1, f.Entries[4].Laps);
        Assert.Equal(0, f.Entries[order[0]].Laps);
        int lights = 0;
        while (f.State == RaceField.Phase.Lights) { f.Step(); lights = Math.Max(lights, f.LightsOn); }
        Assert.Equal((5, clock), (lights, f.TimeS));
        while (f.State != RaceField.Phase.Finished && f.TimeS < 700) f.Step();
        log.WriteLine(string.Join(", ", f.Entries.Select(e => $"{e.Laps} laps {e.FinishS:F1} s best {e.BestLapS:F1}")));
        Assert.All(f.Entries, e => Assert.True(e.Finished));
        Assert.Equal(3, f.Entries[f.Order()[0]].Laps);
        Assert.False(f.ThrowRed());                              // too late now
    }

    /// <summary>Ordinary races between computer drivers: hardly ever stopped, and few drivers blamed.</summary>
    [Theory]
    [InlineData("knockhill", 12)]
    [InlineData("brands_hatch", 12)]
    [InlineData("oulton", 8)]
    public void ComputerDriversKeepToTheRules(string id, int cars)
    {
        var f = RainRaceTests.Field(id, cars, 2, 0, RainRaceTests.Slick);
        while (f.State != RaceField.Phase.Finished && f.TimeS < 500) { f.Step(); if (f.RestartDue) f.Restart(); }
        log.WriteLine($"{id}: {f.Entries.Sum(e => e.Contacts)} touches, reds {f.Reds}, rescues {f.Restarts}, {string.Join("; ", f.Rulings)}");
        Assert.Equal(RaceField.Phase.Finished, f.State);
        Assert.Equal(0, f.Reds);
        Assert.True(f.Rulings.Count(r => r.Why == Ruling.For.Contact) <= cars / 2);
    }
}
