using System;
using System.Linq;
using Mx5.Sim.Model;
using Mx5.Sim.Race;
using Mx5.Sim.Road;
using Xunit;
using Xunit.Abstractions;

namespace Mx5.Sim.Tests;

/// <summary>Manners of the computer drivers, measuring a driver's pace, and rivals that follow it (ADR-260).</summary>
public class DriverStyleTests(ITestOutputHelper log)
{
    private static RaceField Field(string id, double[] paces, DriverStyle style, int seed = 2)
    {
        var line = RaceTests.LineOf(id);
        var road = RoadSurface.Load(RaceTests.Csv(id));
        var f = new RaceField(line, 30, 1.0 / SimInfo.TickRateHz, seed);
        for (int k = 0; k < paces.Length; k++)
        {
            var v = new Vehicle(TestCar.Spec, TestCar.Settings, SimInfo.TickRateHz, 4) { AutoClutch = true, Ground = road };
            f.Entries.Add(new RaceEntry { Name = $"{k}", Driver = new RaceDriver(v, line, paces[k]) { Style = style } });
        }
        f.ToGrid();
        return f;
    }

    private static void Run(RaceField f, double untilS) { while (f.TimeS < untilS) { f.Step(); if (f.RestartDue) f.Restart(); } }

    [Theory]
    [InlineData("brands_hatch", 0.70)]
    [InlineData("brands_hatch", 0.90)]
    [InlineData("silverstone", 0.80)]
    [InlineData("knockhill", 0.65)]
    public void TheMeterFindsAKnownPace(string id, double pace)
    {
        var f = Field(id, [pace], DriverStyle.Middle);
        f.Measure(f.Entries[0]);
        Run(f, 200);
        log.WriteLine($"{id}: drives {pace:0.000}, measured {f.PlayerPace:0.000} on {f.PlayerStretches} stretches");
        Assert.InRange(f.PlayerPace, pace - 0.05, pace + 0.05);
    }

    [Theory]
    [InlineData(0.68, 0.90)]                                     // starts too strong
    [InlineData(0.90, 0.70)]                                     // starts too weak
    public void RivalsComeToThePlayersPace(double player, double rivals)
    {
        var f = Field("brands_hatch", [player, rivals, rivals, rivals], DriverStyle.Middle);
        f.Measure(f.Entries[0]);
        f.Adaptive = true;
        f.Entries[1].PaceOff = 0.02; f.Entries[3].PaceOff = -0.02;
        Run(f, 220);
        log.WriteLine($"player {player} measured {f.PlayerPace:0.000}, rivals {string.Join(" ", f.Entries.Skip(1).Select(e => e.Driver.Pace.ToString("0.000")))}");
        Assert.All(f.Entries.Skip(1), e => Assert.InRange(e.Driver.Pace, player - 0.07, player + 0.07));
        Assert.True(f.Entries[1].Driver.Pace > f.Entries[3].Driver.Pace, "the better driver stays the better one");
    }

    [Fact]
    public void ThePatientWaitLongerAndNamesKeepTheirCharacter()
    {
        Assert.True(new DriverStyle(0.5, 0, 0.5).WaitS < 4 && new DriverStyle(0.5, 1, 0.5).WaitS > 60);
        var a = DriverStyle.Middle.For("R. Ashdown");
        Assert.Equal(a, DriverStyle.Middle.For("R. Ashdown"));
        Assert.NotEqual(a, DriverStyle.Middle.For("J. Birkett"));
        Assert.All(new[] { a.Aggression, a.Patience, a.Clean }, x => Assert.InRange(x, 0.35, 0.65));
        Assert.InRange(new DriverStyle(1, 1, 1).For("K. Fenwick").Aggression, 0, 1);
    }

    [Fact]
    public void AggressionBringsMorePassesThanCaution()
    {
        // The quicker drivers start behind. Distance says who got past whom.
        int Passed(DriverStyle s)
        {
            int n = 0;
            foreach (var (id, seed) in new[] { ("brands_hatch", 1), ("snetterton", 2), ("donington", 3) })
            {
                var f = Field(id, [.. Enumerable.Range(0, 8).Select(k => 0.84 + 0.01 * k)], s, seed);
                Run(f, 110);
                for (int a = 0; a < 8; a++) for (int b = a + 1; b < 8; b++) if (f.Entries[b].Distance > f.Entries[a].Distance) n++;
            }
            return n;
        }
        int bold = Passed(new(1, 0, 0.5)), shy = Passed(new(0, 1, 0.5));
        log.WriteLine($"places gained: aggressive and impatient {bold}, cautious and patient {shy}");
        Assert.True(bold > shy);
    }
}
