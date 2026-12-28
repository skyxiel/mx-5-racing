using System;
using System.Linq;

namespace Mx5.Sim.Race;

/// <summary>Shortcuts of the debug menu (ADR-081): put the race in a state instead of driving to it. No race uses them by itself.</summary>
public sealed partial class RaceField
{
    /// <summary>A decision as if it had just happened, counted like a real one: warnings first, then seconds.</summary>
    public void Decide(Ruling.For why, int k, int other = -1)
    {
        var e = Entries[k];
        if (e.Finished) return;
        switch (why)
        {
            case Ruling.For.Cut:
                e.Cuts++;
                Rule(why, k, e.Cuts > FreeCuts ? CutS : 0, -1, e.Cuts == FreeCuts);
                break;
            case Ruling.For.Contact:
                e.Crashes++;
                Rule(why, k, e.Crashes == 1 ? 0 : ContactS, other, e.Crashes == 1);
                break;
            default:
                PitSpeeding(k);
                break;
        }
    }

    /// <summary>The race ends when the leader next crosses the line.</summary>
    public void MakeLastLap() => LapCount = Math.Max(Entries.Max(e => e.Laps), 0) + 1;

    /// <summary>The race is over now: entry k is classified in this place (1 = the winner), the others keep their order. The times are made up, without penalties.</summary>
    public void FinishNow(int k, int place)
    {
        var order = Order().Where(o => o != k).ToList();
        order.Insert(Math.Clamp(place - 1, 0, order.Count), k);
        TimeS = Math.Max(TimeS, 1);
        for (int n = 0; n < order.Count; n++)
        {
            var e = Entries[order[n]];
            e.Laps = LapCount;
            e.PenaltyS = 0;
            e.FinishS = TimeS + 1.2 * n;
            e.Driver.Cap = 22;
        }
        LightsOn = 0;
        State = Phase.Finished;
    }
}
