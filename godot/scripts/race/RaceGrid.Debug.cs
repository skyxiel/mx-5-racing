using System;
using System.Linq;
using Godot;
using Mx5.Sim.Race;

namespace Mx5Racing;

/// <summary>What the debug menu can do to a race (ADR-081). See <see cref="RaceField"/>.Debug.</summary>
public partial class RaceGrid
{
    /// <summary>A <see cref="RaceFlag"/> shown to the player and by every marshal, whatever happens in the race; -1 = the real ones.</summary>
    public int ShownFlag { get; set; } = -1;

    /// <summary>"cut", "contact" (the player's fault), "hit" (another driver's) or "pitspeed".</summary>
    public void Decide(string what)
    {
        int other = CarAhead();
        switch (what)
        {
            case "cut": _field!.Decide(Ruling.For.Cut, _slot); break;
            case "contact" when other >= 0: _field!.Decide(Ruling.For.Contact, _slot, other); break;
            case "hit" when other >= 0: _field!.Decide(Ruling.For.Contact, other, _slot); break;
            case "pitspeed": _field!.Decide(Ruling.For.PitSpeed, _slot); break;
        }
    }

    /// <summary>The next car on the road in front of the player that is still racing, not in the pits; -1 = none.</summary>
    public int CarAhead()
    {
        int me = _field!.Entries[_slot].Driver.Index;
        return Enumerable.Range(0, _cars.Count).Where(k => k != _slot && !_field.Entries[k].Finished && _field.Entries[k].Driver.Pit == RaceDriver.PitPhase.None)
            .OrderBy(k => _line!.Mod(_field.Entries[k].Driver.Index - me)).DefaultIfEmpty(-1).First();
    }

    /// <summary>The player has a finishing time, whoever drives the car.</summary>
    public bool PlayerPlaced() => _field!.Entries[_slot].Finished;

    public void MakeLastLap() => _field!.MakeLastLap();
    public void FinishNow(int place) => _field!.FinishNow(_slot, place);

    /// <summary>Undoes <see cref="DrivePlayer"/>: the player drives again from where the car is now.</summary>
    public void TakeBack()
    {
        if (_player >= 0) return;
        var e = _field!.Entries[_slot];
        e.Human = true;
        e.Driver.Placed();
        _player = _slot;
    }
}
