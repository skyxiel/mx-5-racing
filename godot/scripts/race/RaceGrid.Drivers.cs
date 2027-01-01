using System;
using System.IO;
using System.Linq;
using System.Text.Json;
using Mx5.Sim.Race;

namespace Mx5Racing;

/// <summary>How good the computer drivers are and how they behave (ADR-260). What is chosen comes from ai_choice.gd.</summary>
public partial class RaceGrid
{
    private DriverStyle _style = DriverStyle.Middle;
    private double _ownPace = 0.8;

    /// <summary>The three sliders, 0..100. Also while racing.</summary>
    public void SetManners(double aggression, double patience, double clean)
    {
        _style = new DriverStyle(aggression / 100, patience / 100, clean / 100);
        if (_field == null) return;
        foreach (var e in _field.Entries) if (!e.Human) e.Driver.Style = _style.For(e.Name);
    }

    /// <summary>What the levels "custom" and "adaptive" mean in this race; before the cars are added.</summary>
    public void SetOwnLevel(double chosen, double players, string challenge, bool adaptive)
    {
        double more = _cfg.GetProperty("challenge").GetProperty(challenge).GetDouble();
        _ownPace = Math.Clamp(adaptive ? Skill.Pace(players) + more : Skill.Pace(chosen), 0.5, Skill.MostPace);
        _field!.Adaptive = adaptive;
        _field.Challenge = more;
    }

    /// <summary>Pace, spread, use of the tyres' slip and gap to the car in front for a level. Between the four levels the last three are in between too.</summary>
    private (double Pace, double Spread, double Slip, double Gap) LevelOf(string id)
    {
        var all = _cfg.GetProperty("levels").EnumerateObject().Select(l => (l.Name, Pace: N(l.Value, "pace"), Spread: N(l.Value, "spread"), Slip: N(l.Value, "slip"), Gap: N(l.Value, "gap_s"))).OrderBy(l => l.Pace).ToArray();
        if (id is not ("custom" or "adaptive")) { var l = all.First(x => x.Name == id); return (l.Pace, l.Spread, l.Slip, l.Gap); }
        int i = Math.Clamp(Array.FindLastIndex(all, x => x.Pace <= _ownPace), 0, all.Length - 2);
        var (a, b) = (all[i], all[i + 1]);
        double t = Math.Clamp((_ownPace - a.Pace) / (b.Pace - a.Pace), 0, 1);
        return (_ownPace, double.Lerp(a.Spread, b.Spread, t), double.Lerp(a.Slip, b.Slip, t), double.Lerp(a.Gap, b.Gap, t));
    }

    private static double N(JsonElement e, string key) => e.GetProperty(key).GetDouble();

    /// <summary>The level nearest to a skill number.</summary>
    public static string NearestLevel(double skill)
    {
        using var doc = JsonDocument.Parse(File.ReadAllText(Path.Combine(DataPaths.Root, "config/race/ai.json")));
        return doc.RootElement.GetProperty("levels").EnumerateObject().MinBy(l => Math.Abs(N(l.Value, "pace") - Skill.Pace(skill)))!.Name;
    }

    private static double ShownSkill(double pace) => Math.Clamp(Skill.Of(pace), 0, 120);
    /// <summary>The player's skill in this race, -1 = not known yet, and on how many stretches of road it was measured.</summary>
    public double PlayerSkill => _field!.PlayerPace > 0 ? ShownSkill(_field.PlayerPace) : -1;
    public int PlayerStretches => _field!.PlayerStretches;
    /// <summary>Self-test: measure the player's car while the computer drives it.</summary>
    public void MeasurePlayer() => _field!.Measure(_field.Entries[_slot]);
}
