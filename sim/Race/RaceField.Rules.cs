using System;
using System.Collections.Generic;
using System.Linq;

namespace Mx5.Sim.Race;

/// <summary>What the marshals show a driver. Meanings as in the FIA International Sporting Code, Appendix H.</summary>
public enum RaceFlag
{
    None,
    /// <summary>Go, or the danger is past.</summary>
    Green,
    /// <summary>A car stopped beside the road ahead; and one stopped on it.</summary>
    Yellow, DoubleYellow,
    /// <summary>A slow car ahead.</summary>
    White,
    /// <summary>A car a lap or more in front wants to come past.</summary>
    Blue,
    /// <summary>Yellow and red stripes: the road became slippery.</summary>
    Slippery,
    /// <summary>Black and white halves: last warning about your driving.</summary>
    BlackWhite,
    /// <summary>The race is stopped.</summary>
    Red,
    Chequered,
}

/// <summary>A decision of the stewards. <paramref name="Seconds"/> 0 = a warning. <paramref name="Other"/>: the car that was hit, else -1.</summary>
public readonly record struct Ruling(Ruling.For Why, int Car, double Seconds, int Other)
{
    public enum For { Cut, Contact, PitSpeed }
}

/// <summary>Flags and penalties (ADR-068, ADR-071). All sizes here are game rules, not a championship's regulations.</summary>
public sealed partial class RaceField
{
    /// <summary>Track limits: warnings that cost nothing, then seconds for each further one.</summary>
    public const int FreeCuts = 3;
    public const double CutS = 5, PitSpeedingS = 5;
    /// <summary>A short cut that gained this much gets no warning first. [s]</summary>
    public const double BigCutS = 2;
    /// <summary>Contacts softer than this are racing; harder than the second cost more. Closing speed. [m/s]</summary>
    public const double BlameMs = 2.5, HardMs = 8;
    public const double ContactS = 5, HardContactS = 10;
    /// <summary>Share of the closing speed a driver must have brought along to be the one at fault.</summary>
    public const double BlameShare = 0.75;
    /// <summary>A crash this hard that leaves a car on the road stops the race. [m/s]</summary>
    public const double RedHitMs = 15;
    public const int MostReds = 2;
    /// <summary>Time between the red flag and the new grid, and the speed the computer drivers keep to. [s, m/s]</summary>
    public const double RedDriveS = 8, RedMs = 14;
    /// <summary>How far before a stopped car the yellow flags start. [m]</summary>
    public const double YellowM = 400;

    /// <summary>Everything the stewards decided so far, oldest first.</summary>
    public List<Ruling> Rulings { get; } = [];
    public int Reds { get; private set; }
    /// <summary>The cars have slowed down after a red flag: put the player on <see cref="RestartPlace"/>, then call <see cref="Restart"/>.</summary>
    public bool RestartDue => State == Phase.Red && _redS >= RedDriveS;
    private int _goLaps;
    private double _redS, _goS, _slipUntilS = -1, _wetWas;
    private int[] _redOrder = [];

    // ------------------------------------------------------------ penalties --

    /// <summary>With the whole car beyond the edge a driver has to lose time. A trip that did not is a cut.</summary>
    private void Limits(int k)
    {
        var e = Entries[k];
        var d = e.Driver;
        double beyond = Math.Max(d.Off - Line.HalfL[d.Index], -d.Off - Line.HalfR[d.Index]) - e.HalfWid;
        if (beyond > 0 && !e.Finished && !(Pits?.Holds(d.Index, d.Off) ?? false))
        {
            int step = d.Index - e.WasIndex;
            if (step < -Line.Count / 2) step += Line.Count;
            e.OffS += _dt;
            if (Math.Abs(step) < Line.Count / 2) e.OffPlanS += step * Line.StepM / Math.Max(d.PlannedSpeed(d.Index), 5);
            return;
        }
        if (e.OffS > 0.4 && e.OffS < 1.1 * e.OffPlanS && !e.Finished)
        {
            e.Cuts++;
            double gain = e.OffPlanS - e.OffS;
            Rule(Ruling.For.Cut, k, gain > BigCutS ? CutS + Math.Ceiling(gain) : e.Cuts > FreeCuts ? CutS : 0, -1, e.Cuts == FreeCuts);
        }
        e.OffS = e.OffPlanS = 0;
    }

    /// <summary>Too fast in the pit lane.</summary>
    public void PitSpeeding(int k) { if (!Entries[k].Finished) Rule(Ruling.For.PitSpeed, k, PitSpeedingS, -1, false); }

    private void Rule(Ruling.For why, int k, double seconds, int other, bool lastWarning)
    {
        Entries[k].PenaltyS += seconds;
        if (lastWarning) Entries[k].WarnUntilS = TimeS + 5;
        Rulings.Add(new Ruling(why, k, seconds, other));
    }

    /// <summary>
    /// Who caused a contact? The driver who brought along most of the speed at which the cars met, along the line between them:
    /// the one behind in a shunt, the one who moved over in a side swipe. Nobody when both did, when the other car stood still or
    /// moved across just before, or when the driver was pushed into it. (nx, ny) points from a to b; velocities are from before the hit.
    /// </summary>
    private void Judge(int a, int b, double closing, double nx, double ny, Vec3 va, Vec3 vb)
    {
        var (ea, eb) = (Entries[a], Entries[b]);
        if (State != Phase.Racing || closing < BlameMs || ea.Finished || eb.Finished || _seen[a].InPits || _seen[b].InPits) return;
        double ca = va.X * nx + va.Y * ny, cb = -(vb.X * nx + vb.Y * ny);
        bool backA = Along(ea, va) < -2, backB = Along(eb, vb) < -2;
        int who = backA != backB ? (backA ? a : b) : ca >= BlameShare * (ca + cb) && ca > 0 ? a : cb >= BlameShare * (ca + cb) && cb > 0 ? b : -1;
        if (who < 0) return;
        int other = who == a ? b : a;
        var (e, o) = (Entries[who], Entries[other]);
        if (backA == backB)
        {
            if ((other == a ? va : vb).Length < 5) return;       // stopped or spun in front of everybody
            bool shunt = Math.Abs(nx * _seen[who].Hx + ny * _seen[who].Hy) > 0.7;
            if (shunt && Math.Abs(_seen[other].OffRate) > 2.5) return;
        }
        if (e.HitBy != other && TimeS - e.HitAtS < 1) return;
        if (TimeS - e.JudgedS < 3 || TimeS - o.JudgedS < 3) return;                // one crash, one decision
        e.JudgedS = TimeS;
        e.Crashes++;
        bool warn = e.Crashes == 1 && closing < HardMs;
        Rule(Ruling.For.Contact, who, warn ? 0 : closing < HardMs ? ContactS : HardContactS, other, warn);
    }

    /// <summary>Speed in the direction of the race.</summary>
    private double Along(RaceEntry e, Vec3 v) => v.X * Line.Ny[e.Driver.Index] - v.Y * Line.Nx[e.Driver.Index];

    // ------------------------------------------------------------ flags --

    /// <summary>Metres from sample <paramref name="from"/> forward to <paramref name="to"/>.</summary>
    private double Ahead(int from, int to) => Line.Mod(to - from) * Line.StepM;

    private void Flags(int n)
    {
        if (State == Phase.Lights)
        {
            foreach (var e in Entries) e.Flag = RaceFlag.None;
            return;
        }
        if (State == Phase.Racing) { Watch(n); if (Blocked(n)) ThrowRed(); }
        double wet = Entries.Count > 0 ? Entries[0].Car.Conditions?.Wetness ?? 0 : 0;
        if (wet >= 0.15 && _wetWas < 0.15) _slipUntilS = TimeS + 15;
        _wetWas = wet;
        for (int k = 0; k < n; k++) { var e = Entries[k]; e.Flag = FlagFor(k, n); e.Driver.LetBy = e.Flag == RaceFlag.Blue; }
    }

    /// <summary>How long each car has been standing or crawling.</summary>
    private void Watch(int n)
    {
        double since = TimeS - _goS;
        for (int k = 0; k < n; k++)
        {
            var e = Entries[k];
            double v = e.Car.State.VelocityE.Length, plan = e.Driver.PlannedSpeed(e.Driver.Index);
            bool away = e.Finished || e.Driver.Pit != RaceDriver.PitPhase.None || (Pits?.Holds(e.Driver.Index, e.Driver.Off) ?? false);
            e.StoppedS = !away && v < Math.Min(0.3 * plan, 8) ? e.StoppedS + _dt : 0;
            e.SlowS = !away && v < 0.5 * plan ? e.SlowS + _dt : 0;
            // Everybody is slow for a moment after the start.
            e.Hazard = e.StoppedS > (since < 10 ? 5 : 1);
            e.Crawls = !e.Hazard && since > 15 && e.SlowS > 2.5;
            e.OnRoad = e.Driver.Off < Line.HalfL[e.Driver.Index] + e.HalfWid && e.Driver.Off > -Line.HalfR[e.Driver.Index] - e.HalfWid;
        }
    }

    private RaceFlag FlagFor(int k, int n)
    {
        var e = Entries[k];
        if (State == Phase.Red) return RaceFlag.Red;
        if (e.Finished) return RaceFlag.Chequered;
        if (_seen[k].InPits) return RaceFlag.None;
        int i = e.Driver.Index;
        var danger = Danger(i, k);
        if (danger != RaceFlag.None) { e.ClearUntilS = TimeS + 3; return danger; }
        if (TimeS - _goS < 4 || TimeS < e.ClearUntilS) return RaceFlag.Green;
        if (TimeS < e.WarnUntilS) return RaceFlag.BlackWhite;
        if (TimeS < _slipUntilS) return RaceFlag.Slippery;
        bool white = false;
        for (int o = 0; o < n; o++)
        {
            var r = Entries[o];
            if (o == k || r.Finished || _seen[o].InPits) continue;
            if (r.Distance - e.Distance > 0.5 * Line.LengthM && Ahead(r.Driver.Index, i) < Math.Max(20, 1.5 * _seen[o].Speed)) return RaceFlag.Blue;
            white |= r.Crawls && Ahead(i, r.Driver.Index) < 300;
        }
        return white ? RaceFlag.White : RaceFlag.None;
    }

    /// <summary>Yellow flags at lap sample i because of cars stopped ahead, other than <paramref name="self"/>.</summary>
    private RaceFlag Danger(int i, int self)
    {
        var f = RaceFlag.None;
        for (int o = 0; o < Entries.Count; o++)
        {
            var r = Entries[o];
            if (o == self || !r.Hazard || Ahead(i, r.Driver.Index) > YellowM) continue;
            if (r.OnRoad) return RaceFlag.DoubleYellow;
            f = RaceFlag.Yellow;
        }
        return f;
    }

    /// <summary>What the marshal at lap sample i holds out. The starter also has the green and the chequered flag.</summary>
    public RaceFlag FlagAt(int i, bool starter)
    {
        if (State == Phase.Lights) return RaceFlag.None;
        if (State == Phase.Red) return RaceFlag.Red;
        if (starter && Entries.Any(e => e.Finished)) return RaceFlag.Chequered;
        var danger = Danger(i, -1);
        if (danger != RaceFlag.None) return danger;
        if (TimeS - _goS < 4) return RaceFlag.Green;
        if (TimeS < _slipUntilS) return RaceFlag.Slippery;
        foreach (var e in Entries)
            if (e.Flag is RaceFlag.Blue or RaceFlag.White && Ahead(e.Driver.Index, i) < 200) return e.Flag;
        return RaceFlag.None;
    }

    // ------------------------------------------------------------ red flag --

    /// <summary>Three cars standing close together on the road, or one left there by a very hard crash.</summary>
    private bool Blocked(int n)
    {
        if (Reds >= MostReds || FinishM > 0) return false;
        for (int k = 0; k < n; k++)
        {
            var e = Entries[k];
            if (!e.Hazard || !e.OnRoad) continue;
            if (e.StoppedS > 2 && TimeS - e.BigHitS < 10) return true;
            int near = 0;
            for (int o = 0; o < n; o++)
                if (Entries[o] is { Hazard: true, OnRoad: true, StoppedS: > 3 } r && Ahead(e.Driver.Index, r.Driver.Index) < 100) near++;
            if (near >= 3) return true;
        }
        return false;
    }

    /// <summary>Stops the race. The clock stands still until it is started again from the grid. Not once somebody has finished.</summary>
    public bool ThrowRed()
    {
        if (State != Phase.Racing || Entries.Any(e => e.Finished)) return false;
        _redOrder = Order();
        State = Phase.Red;
        _redS = 0; Reds++;
        foreach (var e in Entries) e.Driver.Cap = RedMs;
        return true;
    }

    /// <summary>Grid place of entry k for the new start: in the order the race was stopped in.</summary>
    public (int Index, double Off) RestartPlace(int k) => GridPlace(Array.IndexOf(_redOrder, k));

    /// <summary>Everyone to the grid, lights on again. The leader drives the interrupted lap again; whoever was a lap down stays a lap down.</summary>
    public void Restart()
    {
        if (State != Phase.Red) return;
        var first = Entries[_redOrder[0]];
        double lead = first.Distance;
        int laps = first.Laps;
        for (int k = 0; k < Entries.Count; k++)
        {
            var e = Entries[k];
            var (i, off) = RestartPlace(k);
            if (!e.Human) { Put(e.Car, Line, i, off); e.Car.Damage?.PatchUp(); }
            e.Driver.Rescued();
            e.Driver.OnGrid();
            e.Driver.Cap = double.PositiveInfinity;
            e.WasIndex = e.Driver.Index;
            e.Laps = laps - (int)Math.Floor((lead - e.Distance) / Line.LengthM);
            e.Distance = e.Laps * Line.LengthM + (e.Driver.Index - Line.Count) * Line.StepM;
            e.OffS = e.OffPlanS = e.StoppedS = e.SlowS = 0;
            e.Hazard = e.Crawls = false;
            e.Flag = RaceFlag.None;
            e.BigHitS = e.HitAtS = e.JudgedS = e.ClearUntilS = -99;
        }
        State = Phase.Lights;
        _count = -(6.0 + _hold);
    }
}
