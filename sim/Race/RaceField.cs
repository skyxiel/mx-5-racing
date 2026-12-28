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
    /// <summary>Metres driven since the start line; negative on the grid.</summary>
    public double Distance;
    public int Laps;                                             // completed
    public double LapStartS, LastLapS = -1, BestLapS = -1, FinishS = -1, HitMs;
    public int Contacts;
    public bool Finished => FinishS >= 0;
    public Vehicle Car => Driver.Car;
    internal int WasIndex;
    public double HitAtS = -99;
    internal DriverInputs Input;
    public double Braking => Input.Brake;
}

/// <summary>
/// A race: grid, five lights, racing, chequered flag (ADR-062). Step it once per tick after the player's own car was stepped.
/// AI cars are full <see cref="Vehicle"/>s, stepped side by side on the free processor cores; the result does not depend on how many.
/// </summary>
public sealed class RaceField
{
    public enum Phase { Lights, Racing, Finished }

    public const double FirstM = 8.1, GapM = 8.0;                // as painted by start_line.gd
    public RaceLine Line { get; }
    public List<RaceEntry> Entries { get; } = [];
    public int LapCount { get; }
    public Phase State { get; private set; } = Phase.Lights;
    /// <summary>Race time [s]; negative while the lights are on.</summary>
    public double TimeS { get; private set; }
    public int LightsOn { get; private set; }
    public int Restarts { get; private set; }
    public double LastHitMs { get; private set; }
    /// <summary>Push a car out of walls; called for each AI car after its tick, one at a time.</summary>
    public Action<int>? Walls { get; set; }
    public double Restitution { get; set; } = 0.15;
    public double Friction { get; set; } = 0.35;

    private readonly double _dt;
    private readonly double _hold;
    private Rival[] _seen = [];

    public RaceField(RaceLine line, int laps, double dt, int seed)
    {
        Line = line; LapCount = laps; _dt = dt;
        _hold = 0.6 + 1.6 * new Random(seed).NextDouble();       // the lights stay on for a moment nobody knows
        TimeS = -(6.0 + _hold);
    }

    public (int Index, double Off) GridPlace(int n) =>
        (Line.Mod(-(int)Math.Round((FirstM + GapM * n) / Line.StepM)), (n % 2 == 0 ? 1 : -1) * Line.HalfL[0] * 0.45);

    /// <summary>Puts a car on the road at rest: middle of the wheelbase over that point, facing along the road.</summary>
    public static void Put(Vehicle v, RaceLine line, int index, double off)
    {
        int i = line.Mod(index);
        var (x, y) = line.At(i, off);
        double yaw = Math.Atan2(-line.Nx[i], line.Ny[i]), back = (v.Spec.CgToFrontAxleM - v.Spec.CgToRearAxleM) / 2;
        v.Reset(x - back * Math.Cos(yaw), y - back * Math.Sin(yaw), yaw, 0, 1);
    }

    /// <summary>All entries to their grid places, in list order. The player's car is only looked at: put it there first.</summary>
    public void ToGrid()
    {
        for (int k = 0; k < Entries.Count; k++)
        {
            var e = Entries[k];
            var (i, off) = GridPlace(k);
            if (!e.Human) Put(e.Car, Line, i, off);
            e.Driver.Placed();
            e.WasIndex = e.Driver.Index;
            e.Distance = (e.Driver.Index - Line.Count) * Line.StepM;
        }
        _seen = new Rival[Entries.Count];
    }

    /// <summary>After the player's car was reset or carried somewhere: no distance is gained or lost beyond half a lap.</summary>
    public void Moved(RaceEntry e) => e.Driver.Placed();

    public void Step()
    {
        double was = TimeS;
        TimeS += _dt;
        LightsOn = TimeS < 0 ? Math.Clamp((int)Math.Floor(TimeS + 6.0 + _hold - 0.999), 0, 5) : 0;
        if (was < 0 && TimeS >= 0) { State = Phase.Racing; foreach (var e in Entries) e.LapStartS = 0; }
        int n = Entries.Count;
        for (int k = 0; k < n; k++) _seen[k] = Entries[k].Driver.Seen(Entries[k].HalfLen, Entries[k].HalfWid, _dt);
        bool go = State != Phase.Lights;
        void One(int k)
        {
            var e = Entries[k];
            if (e.Human) return;
            var u = e.Driver.Drive(_seen, n, k, _dt);
            if (!go) { u.Brake = 1; u.Throttle = TimeS > -2.5 ? 0.45 : 0; u.Clutch = 1; u.GearUp = u.GearDown = false; }
            e.Input = u;
            e.Car.Tick(u);
        }
        if (n > 4) Parallel.For(0, n, One); else for (int k = 0; k < n; k++) One(k);
        for (int k = 0; k < n; k++) if (!Entries[k].Human) Walls?.Invoke(k);
        Contacts(n);
        for (int k = 0; k < n; k++)
        {
            var e = Entries[k];
            e.Driver.Look();
            if (go) Progress(e);
            if (!e.Human && go && e.Driver.StuckS > 5) Rescue(k);
        }
        if (State == Phase.Racing && Entries.All(e => e.Finished)) State = Phase.Finished;
    }

    private void Contacts(int n)
    {
        for (int k = 0; k < n; k++) _seen[k] = _seen[k] with { X = Entries[k].Car.State.PositionE.X, Y = Entries[k].Car.State.PositionE.Y };
        for (int a = 0; a < n; a++)
            for (int b = a + 1; b < n; b++)
            {
                if (Math.Abs(_seen[a].X - _seen[b].X) > 5 || Math.Abs(_seen[a].Y - _seen[b].Y) > 5) continue;
                if (!CarContact.Resolve(Entries[a].Car, Entries[b].Car, _seen[a], _seen[b], Restitution, Friction, out double hit)) continue;
                foreach (int k in (ReadOnlySpan<int>)[a, b])
                {
                    var p = Entries[k].Car.State.PositionE;
                    _seen[k] = _seen[k] with { X = p.X, Y = p.Y };
                    if (hit < 0.3) continue;
                    var e = Entries[k];
                    if (TimeS - e.HitAtS > 1) e.Contacts++;       // one long rub is one incident
                    e.HitAtS = TimeS;
                    e.HitMs = Math.Max(e.HitMs, hit);
                    LastHitMs = hit;
                }
            }
    }

    private void Progress(RaceEntry e)
    {
        int d = e.Driver.Index - e.WasIndex, n = Line.Count;
        if (d > n / 2) d -= n; else if (d < -n / 2) d += n;
        e.WasIndex = e.Driver.Index;
        e.Distance += d * Line.StepM;
        while (e.Distance >= (e.Laps + 1) * Line.LengthM - 1e-6)
        {
            e.Laps++;
            if (e.Finished) continue;
            e.LastLapS = TimeS - e.LapStartS;
            e.LapStartS = TimeS;
            if (e.BestLapS < 0 || e.LastLapS < e.BestLapS) e.BestLapS = e.LastLapS;
            if (e.Laps >= LapCount || Entries.Any(o => o.Finished))
            {
                e.FinishS = TimeS;
                e.Driver.Cap = 22;                               // a slow lap to come down
            }
        }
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
        e.Driver.Placed();
        Restarts++;
    }

    /// <summary>Entry numbers in race order: finished cars by time, then by distance.</summary>
    public int[] Order() => [.. Enumerable.Range(0, Entries.Count)
        .OrderBy(k => Entries[k].Finished ? 0 : 1).ThenByDescending(k => Entries[k].Finished ? Entries[k].Laps >= LapCount ? 1 : 0 : 0)
        .ThenBy(k => Entries[k].Finished ? Entries[k].FinishS - (Entries[k].Laps >= LapCount ? 0 : 1e4 * Entries[k].Laps) : -Entries[k].Distance)];
}
