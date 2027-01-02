using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using Mx5.Sim.Model;

namespace Mx5.Sim.Race;

/// <summary>One car in a race. The player's has <see cref="Human"/> set: its car is stepped elsewhere, everything else is the same.</summary>
public sealed class RaceEntry
{
    public string Name = "", CarName = "";
    public required RaceDriver Driver { get; set; }
    public bool Human;
    public double HalfLen = 1.96, HalfWid = 0.87;
    /// <summary>Place on the grid, 0 = first; -1 = as in the list of entries.</summary>
    public int Slot = -1;
    /// <summary>Metres driven since the start line; negative on the grid.</summary>
    public double Distance;
    public int Laps;                                             // completed
    public double LapStartS, LastLapS = -1, BestLapS = -1, FinishS = -1, HitMs;
    public int Contacts;
    public bool Finished => FinishS >= 0;
    public Vehicle Car => Driver.Car;
    internal int WasIndex;
    /// <summary>Tyres this car can take, the first being its own; and those it is on.</summary>
    public List<TyreSet> Sets = [];
    public TyreSet? On;
    public int Stops, SetSinceLap;
    /// <summary>Seconds of gain a driver wants before stopping, on top of what the stop costs. Differs per driver.</summary>
    public double Patience;
    internal TyreSet? Next;
    /// <summary>Litres ordered for the stop, stops with fuel, and where the car stood on the grid.</summary>
    internal double AddL, StartM;
    public int FuelStops;
    internal bool Decided, Fix;
    /// <summary>Trips off the road that gained time (or lost none), and the seconds added to the race time for them and for speeding in the pits.</summary>
    public int Cuts;
    public double PenaltyS;
    internal double OffS, OffPlanS;
    public double RaceTimeS => FinishS + PenaltyS;
    public double HitAtS = -99;
    /// <summary>What the marshals show this driver now, and contacts it was to blame for.</summary>
    public RaceFlag Flag;
    public int Crashes;
    internal int HitBy = -1;
    internal double JudgedS = -99, BigHitS = -99, WarnUntilS = -99, ClearUntilS = -99, StoppedS, SlowS;
    internal bool Hazard, Crawls, OnRoad;
    /// <summary>Time from the lights going out to this driver's foot. [s]</summary>
    public double ReactS;
    internal DriverInputs Input;
    public double Braking => Input.Brake;
    /// <summary>Pace of this driver against the middle of the field, for a field that follows the player.</summary>
    public double PaceOff;
}

/// <summary>
/// A race: grid, five lights, racing, chequered flag (ADR-062). Step it once per tick after the player's own car was stepped.
/// AI cars are full <see cref="Vehicle"/>s, stepped side by side on the free processor cores; the result does not depend on how many.
/// </summary>
public sealed partial class RaceField
{
    public enum Phase { Lights, Racing, Finished, Red }

    /// <summary>Metres behind the line of the first car's middle, and from one place to the next, as painted by start_line.gd. A track's "grid" overrides them (karts).</summary>
    public double FirstM { get; init; } = 8.1;
    public double GapM { get; init; } = 8.0;
    public RaceLine Line { get; }
    public List<RaceEntry> Entries { get; } = [];
    /// <summary>Laps of the race. In a timed race (<see cref="TimedS"/>) this is the best guess so far, exact once somebody has finished.</summary>
    public int LapCount { get; private set; }
    /// <summary>Above 0: a race over this time [s]. It ends for everybody at the line after the leader has crossed it with the time up.</summary>
    public double TimedS { get; set; }
    /// <summary>Above 0: a run along a road from A to B (<see cref="OpenRoad"/>) that is over so many metres after the start line, once for
    /// each car; there is room to stop until <see cref="StopM"/>. No red flags then: two cars, and no marshals. (ADR-130)</summary>
    public double FinishM { get; set; }
    public double StopM { get; set; }
    /// <summary>Time left in a timed race; 0 in the last lap. [s]</summary>
    public double LeftS => Math.Max(TimedS - Math.Max(TimeS, 0), 0);
    public Phase State { get; private set; } = Phase.Lights;
    /// <summary>Race time [s]; negative before the first start, and standing still from a red flag to the next start.</summary>
    public double TimeS { get; private set; }
    public int LightsOn { get; private set; }
    public int Restarts { get; private set; }
    public double LastHitMs { get; private set; }
    /// <summary>Push a car out of walls; called for each AI car after its tick, one at a time.</summary>
    public Action<int>? Walls { get; set; }
    public double Restitution { get; set; } = 0.15;
    public double Friction { get; set; } = 0.35;

    public PitPath? Pits { get; set; }
    /// <summary>Changing four wheels. [s] The same for the player (PitStop.TYRES_S). A game rule.</summary>
    public double TyreWorkS { get; set; } = 12;

    private readonly double _dt;
    private readonly double _hold;
    private readonly Random _rnd;
    private double _count;                                       // to the start, negative while the lights are on
    private Rival[] _seen = [];

    public RaceField(RaceLine line, int laps, double dt, int seed)
    {
        Line = line; LapCount = laps; _dt = dt;
        _rnd = new Random(seed);
        _hold = 0.6 + 1.6 * _rnd.NextDouble();                   // the lights stay on for a moment nobody knows
        TimeS = _count = -(6.0 + _hold);
    }

    public (int Index, double Off) GridPlace(int n) =>
        (Line.Mod(-(int)Math.Round((FirstM + GapM * n) / Line.StepM)), (n % 2 == 0 ? 1 : -1) * Line.HalfL[0] * 0.45);

    /// <summary>Puts a car on the road at rest: middle of the wheelbase over that point, facing along the road.</summary>
    public static void Put(Vehicle v, RaceLine line, int index, double off)
    {
        int i = line.Mod(index);
        var (x, y) = line.At(i, off);
        double yaw = Math.Atan2(-line.Nx[i], line.Ny[i]), back = (v.Spec.CgToFrontAxleM - v.Spec.CgToRearAxleM) / 2;
        v.Reset(x - back * Math.Cos(yaw), y - back * Math.Sin(yaw), yaw, 0, 1, 0, v.Ground is Road.RoadSurface { Layered: true } road ? road.SampleAt(i * line.StepM) : -1);
    }

    public int SlotOf(int k) => Entries[k].Slot >= 0 ? Entries[k].Slot : k;

    /// <summary>All entries to their grid places, in list order. The player's car is only looked at: put it there first.</summary>
    public void ToGrid()
    {
        for (int k = 0; k < Entries.Count; k++)
        {
            var e = Entries[k];
            var (i, off) = GridPlace(SlotOf(k));
            if (!e.Human) { Put(e.Car, Line, i, off); e.Car.Damage?.Repair(); }
            e.Driver.Placed();
            e.Driver.OnGrid();
            e.ReactS = 0.18 + 0.17 * _rnd.NextDouble();          // ASSUMED
            e.WasIndex = e.Driver.Index;
            e.StartM = e.Distance = (e.Driver.Index - Line.Count) * Line.StepM;
        }
        _seen = new Rival[Entries.Count];
        if (TimedS > 0) LapCount = LapsIn(TimedS, Entries.Min(e => PlannedLapS(e.Driver)));
    }

    /// <summary>What a driver's plan takes for one lap. [s]</summary>
    private double PlannedLapS(RaceDriver d)
    {
        double t = 0;
        for (int i = 0; i < Line.Count; i++) t += Line.StepM / Math.Max(d.PlannedSpeed(i), 5);
        return t;
    }

    private static int LapsIn(double left, double lapS) => Math.Max((int)Math.Ceiling(left / lapS), 1);

    /// <summary>A timed race is counted again each time the leader crosses the line: over, or so many laps more at the pace so far.</summary>
    private void Recount(RaceEntry e)
    {
        if (TimedS <= 0 || Entries.Any(o => o.Finished || o != e && o.Laps >= e.Laps)) return;
        LapCount = e.Laps + (LeftS <= 0 ? 0 : LapsIn(LeftS, (TimeS - _goS) / Math.Max(e.Laps - _goLaps, 1)));
    }

    /// <summary>After the player's car was reset or carried somewhere: no distance is gained or lost beyond half a lap.</summary>
    public void Moved(RaceEntry e) { if (e == _measured) _meter?.Spoil(true); e.Driver.Placed(); e.OffS = e.OffPlanS = 0; }

    public void Step()
    {
        if (State == Phase.Lights)
        {
            _count += _dt;
            if (Reds == 0) TimeS = _count;
            LightsOn = _count < 0 ? Math.Clamp((int)Math.Floor(_count + 6.0 + _hold - 0.999), 0, 5) : 0;
            if (_count >= 0) { State = Phase.Racing; _goS = Reds == 0 ? 0 : TimeS; _goLaps = Entries.Max(e => e.Laps); foreach (var e in Entries) e.LapStartS = _goS; }
        }
        else if (State == Phase.Red) _redS += _dt;
        else TimeS += _dt;
        int n = Entries.Count;
        for (int k = 0; k < n; k++) _seen[k] = Entries[k].Driver.Seen(Entries[k].HalfLen, Entries[k].HalfWid, _dt);
        bool go = State != Phase.Lights;
        double since = State == Phase.Racing ? TimeS - _goS : double.MaxValue;
        Slip(n);
        void One(int k)
        {
            var e = Entries[k];
            if (e.Human) return;
            var u = e.Driver.Drive(_seen, n, k, _dt);
            if (!go || since < e.ReactS) { u.Brake = 1; u.Throttle = _count > -2.5 ? 0.45 : 0; u.Clutch = 1; u.GearUp = u.GearDown = false; }
            e.Input = u;
            e.Car.Tick(u);
        }
        if (n > 4) Parallel.For(0, n, One); else for (int k = 0; k < n; k++) One(k);
        Contacts(n);
        for (int k = 0; k < n; k++) Walls?.Invoke(k);       // last: a car pushed by another must not end up in the wall
        for (int k = 0; k < n; k++)
        {
            var e = Entries[k];
            e.Driver.Look();
            if (State is Phase.Lights or Phase.Red) { e.Driver.StuckS = 0; continue; }      // waiting for the lights is not being stuck
            Limits(k); Progress(e);
            if (!e.Human && Pits != null) Stops(k);
            if (!e.Human && e.Driver.StuckS > 5) Rescue(k);
        }
        Flags(n);
        Adapt();
        if (State == Phase.Racing && Entries.All(e => e.Finished)) State = Phase.Finished;
    }

    private void Contacts(int n)
    {
        for (int k = 0; k < n; k++) _seen[k] = _seen[k] with { X = Entries[k].Car.State.PositionE.X, Y = Entries[k].Car.State.PositionE.Y };
        for (int a = 0; a < n; a++)
            for (int b = a + 1; b < n; b++)
            {
                if (Math.Abs(_seen[a].X - _seen[b].X) > 5 || Math.Abs(_seen[a].Y - _seen[b].Y) > 5) continue;
                Vec3 va = Entries[a].Car.State.VelocityE, vb = Entries[b].Car.State.VelocityE;
                if (!CarContact.Resolve(Entries[a].Car, Entries[b].Car, _seen[a], _seen[b], Restitution, Friction, out double hit, out double nx, out double ny)) continue;
                Judge(a, b, hit, nx, ny, va, vb);
                foreach (int k in (ReadOnlySpan<int>)[a, b])
                {
                    var p = Entries[k].Car.State.PositionE;
                    _seen[k] = _seen[k] with { X = p.X, Y = p.Y };
                    if (hit < 0.3) continue;
                    var e = Entries[k];
                    if (TimeS - e.HitAtS > 1) e.Contacts++;       // one long rub is one incident
                    e.HitAtS = TimeS;
                    e.HitBy = k == a ? b : a;
                    if (hit >= RedHitMs) e.BigHitS = TimeS;
                    e.HitMs = Math.Max(e.HitMs, hit);
                    LastHitMs = hit;
                }
            }
    }

    private void Slip(int n)
    {
        for (int a = 0; a < n; a++)
        {
            double share = 1;
            ref var me = ref _seen[a];
            for (int b = 0; b < n; b++)
            {
                if (b == a) continue;
                double dx = _seen[b].X - me.X, dy = _seen[b].Y - me.Y;
                if (dx * dx + dy * dy > 60 * 60 || me.Hx * _seen[b].Hx + me.Hy * _seen[b].Hy < 0.8) continue;
                double gap = dx * me.Hx + dy * me.Hy - me.HalfLen - _seen[b].HalfLen;
                share = Math.Min(share, Slipstream.Share(gap, dy * me.Hx - dx * me.Hy, 2 * _seen[b].HalfLen, 2 * _seen[b].HalfWid, me.Speed));
            }
            Entries[a].Car.AirShare = share;
        }
    }

    private void Progress(RaceEntry e)
    {
        int d = e.Driver.Index - e.WasIndex, n = Line.Count;
        if (d > n / 2) d -= n; else if (d < -n / 2) d += n;
        e.WasIndex = e.Driver.Index;
        e.Distance += d * Line.StepM;
        if (FinishM > 0)
        {
            if (!e.Finished && e.Distance >= FinishM) { e.Laps = 1; e.LastLapS = e.BestLapS = TimeS - e.LapStartS; e.FinishS = TimeS; }
            if (e.Finished) e.Driver.Cap = Math.Sqrt(2 * 3.0 * Math.Max(StopM - e.Distance, 0));     // to a stop before the road ends
            return;
        }
        while (e.Distance >= (e.Laps + 1) * Line.LengthM - 1e-6)
        {
            e.Laps++;
            if (e.Finished) continue;
            e.LastLapS = TimeS - e.LapStartS;
            e.LapStartS = TimeS;
            Recount(e);
            if (e.BestLapS < 0 || e.LastLapS < e.BestLapS) e.BestLapS = e.LastLapS;
            if (e.Laps >= LapCount || Entries.Any(o => o.Finished))
            {
                e.FinishS = TimeS;
                e.Driver.Cap = 22;                               // a slow lap to come down
            }
        }
    }

    /// <summary>What the marshals put in a car that ran dry. [L] The same for the player (PitStop.SPLASH_L).</summary>
    public const double SplashL = 4;

    /// <summary>Litres a lap so far, and what is missing to the flag (with a fifth of a lap in hand). Zero without a tank or with fuel use off.</summary>
    public (double PerLapL, double MissingL) FuelNeed(RaceEntry e)
    {
        if (e.Car.Fuel is not { Rate: > 0 } f) return (0, 0);
        double perLap = f.BurnedL / Math.Max((e.Distance - e.StartM) / Line.LengthM, 0.1), toGo = LapCount - e.Distance / Line.LengthM;
        if (TimedS > 0 && toGo > 2) toGo++;                      // the count may still go up by one
        return (perLap, Math.Max(perLap * (toGo + 0.2) - f.LevelL, 0));
    }

    /// <summary>Once a lap, 300 m before the pit entry, each computer driver thinks about fuel and new tyres.</summary>
    private void Stops(int k)
    {
        var e = Entries[k];
        var d = e.Driver;
        if (d.Serviced)
        {
            d.Serviced = false;
            if (e.AddL > 0 || e.Next != null || e.Fix) e.Stops++;
            if (e.Fix) e.Car.Damage?.Repair();
            if (e.AddL > 0 && e.Car.Fuel is { } tank) { tank.Set(tank.LevelL + e.AddL); e.FuelStops++; }
            if (e.Next is { } t && e.Car.Conditions is { } c)
            {
                c.Fit(t.Front, t.Rear, t.DryFront, t.DryRear);
                e.On = t; e.SetSinceLap = e.Laps;
                var (grip, off) = GripNow(e);
                d.SetGrip(grip, off);
            }
            e.Next = null; e.AddL = 0; e.Fix = false;
        }
        double before = -Pits!.At(d.Index) * Line.StepM;
        if (before is < 260 or > 320) { e.Decided = false; return; }
        if (e.Decided || e.Finished || d.Pit != RaceDriver.PitPhase.None) return;
        e.Decided = true;
        // Fuel: in when it will not last to the same place a lap from now. Then as much as the race still needs.
        var (perLap, missing) = FuelNeed(e);
        double add = 0, fuelS = 0;
        bool must = false, once = false;
        if (missing > 0)
        {
            var f = e.Car.Fuel!;
            add = Math.Min(missing, f.Data.TankL - f.LevelL);
            fuelS = Math.Max(add / f.Data.RefuelLPerS, 2);
            must = f.LevelL < perLap * (1 + 600 / Line.LengthM);
            once = add >= missing;                               // one stop is enough, whenever it is
        }
        // Crash damage that costs more than the repair does, unless this is the last lap.
        bool fix = e.Car.Damage is { NeedsPit: true } && LapCount - e.Laps - 1 >= 1;
        double fixS = fix ? e.Car.Damage!.RepairS : 0;
        bool startInLane = Pits.At(0) >= 0;                      // the lap ends on the way through the pits
        int left = LapCount - e.Laps - 1;
        TyreSet? pick = null;
        if (e.Sets.Count > 0 && e.Car.Conditions is { } now && left >= 1)
        {
            double wear = now.WorstWorn / Math.Max(e.Laps + (startInLane ? 1 : 0.5) - e.SetSinceLap, 0.5);
            // A stop that has to come anyway costs the tyres only the time they take longer than the fuel.
            double loss = must || once || fix ? Math.Max(TyreWorkS - Math.Max(fuelS, fixS), 0) + 1 : Pits.LossS(d.PlannedSpeed, TyreWorkS);
            pick = PitStrategy.Decide(d, e.Sets, e.On ?? e.Sets[0], wear, left, loss + e.Patience);
        }
        if (pick == null && !must && !fix) return;
        e.Next = pick; e.AddL = add; e.Fix = fix;
        d.CallIn(k * Pits.Boxes / Entries.Count, Math.Max(Math.Max(fuelS, fixS), pick != null ? TyreWorkS : 0));
    }

    /// <summary>The tyres a stop now would pay for, as a computer driver works it out, or null: for advice to the player.</summary>
    public TyreSet? WorthAStop(RaceEntry e)
    {
        int left = LapCount - e.Laps - 1;
        if (Pits == null || State != Phase.Racing || e.Finished || e.Sets.Count < 2 || left < 1 || e.Car.Conditions is not { } now) return null;
        double wear = now.WorstWorn / Math.Max(e.Laps + 0.5 - e.SetSinceLap, 0.5);
        var on = e.On ?? e.Sets[0];
        var pick = PitStrategy.Decide(e.Driver, e.Sets, on, wear, left, Pits.LossS(e.Driver.PlannedSpeed, TyreWorkS));
        return pick == on ? null : pick;
    }

    /// <summary>Grip on the racing line against new dry tyres on a dry road, and beside the line against on it.</summary>
    public static (double Grip, double Off) GripNow(RaceEntry e)
    {
        if (e.Car.Conditions is not { } c) return (1, 1);
        var on = e.On ?? new TyreSet("", c.Compound(0).Id, c.Compound(2).Id);
        double worst = c.WorstWorn;
        double g = PitStrategy.Grip(c, on, worst, c.LineWetness);
        return (g, PitStrategy.Grip(c, on, worst, c.Wetness) / g);
    }

    private void Rescue(int k)
    {
        var e = Entries[k];
        int i = e.Driver.Index;
        for (int o = 0; o < Entries.Count; o++)
        {
            if (o == k) continue;
            double dx = _seen[o].X - Line.X[i], dy = _seen[o].Y - Line.Y[i], away = Math.Sqrt(dx * dx + dy * dy);
            if (away < 12) return;                               // wait until nobody is there
            int gap = Line.Mod(i - _seen[o].Index);
            if (gap * Line.StepM < 4 * Math.Max(_seen[o].Speed, 0)) return;
        }
        Put(e.Car, Line, i, Line.Offset[i]);
        e.Driver.Rescued();
        e.Car.Damage?.PatchUp();
        if (e.Car.Fuel is { Empty: true } dry) dry.Set(SplashL);
        Restarts++;
    }

    /// <summary>Entry numbers in race order: finished cars by time, then by distance.</summary>
    public int[] Order() => [.. Enumerable.Range(0, Entries.Count)
        .OrderBy(k => Entries[k].Finished ? 0 : 1).ThenByDescending(k => Entries[k].Finished ? Entries[k].Laps >= LapCount ? 1 : 0 : 0)
        .ThenBy(k => Entries[k].Finished ? Entries[k].RaceTimeS - (Entries[k].Laps >= LapCount ? 0 : 1e4 * Entries[k].Laps) : -Entries[k].Distance)];
}
