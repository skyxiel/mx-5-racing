using System;

namespace Mx5.Sim.Race;

/// <summary>Measuring how good the player is, and rivals that follow it (ADR-260).</summary>
public sealed partial class RaceField
{
    /// <summary>Rivals move to the player's pace while racing.</summary>
    public bool Adaptive { get; set; }
    /// <summary>Pace of the middle of the field against the player's. Negative: the player should beat them.</summary>
    public double Challenge { get; set; }
    /// <summary>Most a rival's pace changes at once, and how often one of them changes. [-, s]</summary>
    private const double AdaptStep = 0.015, AdaptEveryS = 0.5;
    private PaceMeter? _meter;
    private RaceEntry? _measured;
    private double _adaptS;
    private int _adaptNext;

    /// <summary>The player's pace in this race, 0 = not known yet, and the stretches of road it was measured on.</summary>
    public double PlayerPace => _meter?.Pace ?? 0;
    public int PlayerStretches => _meter?.Count ?? 0;

    /// <summary>Measure this entry. Done for the player by itself; the tests measure a computer driver.</summary>
    public void Measure(RaceEntry e) { _measured = e; _meter = new PaceMeter(e.Driver); }

    private void Adapt()
    {
        if (FinishM > 0) return;                                 // one run from A to B is over too soon
        if (_measured == null && Entries.Find(e => e.Human) is { } player) Measure(player);
        if (_measured is not { } me || _meter == null) return;
        if (State != Phase.Racing || me.Finished || TimeS - _goS < 12) { _meter.Spoil(true); return; }
        var d = me.Driver;
        if (me.OffS > 0.4 || TimeS - me.HitAtS < 3 || me.Flag is RaceFlag.Yellow or RaceFlag.DoubleYellow or RaceFlag.Blue || (Pits?.Holds(d.Index, d.Off) ?? false)) _meter.Spoil();
        _meter.Tick(_dt, HeldUp(me));
        if (!Adaptive || _meter.Pace <= 0) return;
        _adaptS += _dt;
        if (_adaptS < AdaptEveryS) return;
        _adaptS = 0;
        _adaptNext = (_adaptNext + 1) % Entries.Count;
        var r = Entries[_adaptNext];
        if (r == me || r.Human || r.Finished) return;
        double to = Math.Clamp(_meter.Pace + Challenge + r.PaceOff, 0.5, Skill.MostPace), by = to - r.Driver.Pace;
        if (Math.Abs(by) > 0.004) r.Driver.SetPace(r.Driver.Pace + Math.Clamp(by, -AdaptStep, AdaptStep));
    }

    private bool HeldUp(RaceEntry me)
    {
        int i = me.Driver.Index;
        double v = me.Car.State.VelocityE.Length;
        for (int k = 0; k < Entries.Count; k++)
            if (Entries[k] != me && !_seen[k].InPits && Ahead(i, _seen[k].Index) is > 0 and var gap && gap < 5 + 0.8 * v) return true;
        return false;
    }
}
