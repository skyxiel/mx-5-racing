using System;
using System.Collections.Generic;
using Mx5.Sim.Model;

namespace Mx5.Sim.Race;

/// <summary>One bend that needs a lift or the brakes. Everything between two speed peaks belongs to the bend in between, so a slow way
/// out counts against the bend that caused it. Numbers are lap samples of the <see cref="RaceLine"/>.</summary>
/// <param name="From">Speed peak before it: where the plan stops going faster.</param>
/// <param name="Apex">Slowest point of the plan.</param>
/// <param name="Side">+1 left, -1 right.</param>
public sealed record CoachCorner(int From, int Apex, int To, int Side, double ApexMs, int Gear);

public enum CoachFault { None, Wide, BrakedLate, BrakedEarly, SlowMiddle, MissedInside, LateThrottle, Coasted }

/// <summary>How one bend went. Amount: metres, or m/s for <see cref="CoachFault.SlowMiddle"/>.</summary>
public sealed record CoachResult(int Corner, double TimeS, double LostS, CoachFault Fault, double Amount, double SlowestMs, double PlanSlowestMs, double WideM);

/// <summary>
/// The driving line and the tips (ADR-180). The plan is the computer drivers' own: their racing line and the speed this car's tyres, brakes
/// and engine allow on it. Live, it says what the pedals should do on the road ahead from the speed the car has now; afterwards it
/// compares each bend with the plan and names what cost the most.
/// </summary>
public sealed class DrivingCoach
{
    /// <summary>Share of the tyres' grip in the plan. With 0.94 its lap is between 1 % slower and 5 % faster than what the computer
    /// reaches after 14 practice laps in the same car (four pairs of car and circuit, ADR-180), so a good driver can follow it.</summary>
    public const double Pace = 0.94;
    private const double PeakMs = 1.5;                       // the speed has to drop and rise by this much for a bend to count. ASSUMED
    private const double BrakeOn = 0.08, ThrottleOn = 0.7;   // pedal travel that counts as used. ASSUMED

    public RaceLine Line { get; }
    public IReadOnlyList<CoachCorner> Corners => _corners;
    public double PlanLapS { get; private set; }
    private readonly RaceDriver _plan;
    private readonly int _first, _last;                      // samples of the road that are driven: a stage is not a closed lap
    private List<CoachCorner> _corners = [];
    private readonly double[] _t, _v, _off, _gas, _brake;
    private readonly bool[] _seen;
    private int _at = -1;

    /// <param name="last">Last sample that is driven, for a road from A to B; -1 = a closed lap.</param>
    public DrivingCoach(Vehicle car, RaceLine line, double grip = 1, int last = -1, double pace = Pace)
    {
        Line = line;
        Closed = last < 0;
        _first = 0; _last = Closed ? line.Count - 1 : last;
        _plan = new RaceDriver(car, line, pace, grip);
        int n = line.Count;
        _t = new double[n]; _v = new double[n]; _off = new double[n]; _gas = new double[n]; _brake = new double[n]; _seen = new bool[n];
        FindCorners();
    }

    public bool Closed { get; }
    public double PlannedMs(int i) => _plan.PlannedSpeed(i);

    /// <summary>The road or the tyres changed.</summary>
    public void SetGrip(double grip) { _plan.SetGrip(grip); FindCorners(); }

    /// <summary>The plan's time from one sample to another, going forwards. [s]</summary>
    public double PlanTime(int from, int to)
    {
        double t = 0;
        for (int k = Line.Mod(to - from), i = from; k > 0; k--, i = Line.Mod(i + 1)) t += Line.StepM / Math.Max((PlannedMs(i) + PlannedMs(i + 1)) / 2, 1);
        return t;
    }

    private void FindCorners()
    {
        int n = Line.Count, span = _last - _first + 1;
        PlanLapS = Closed ? PlanTime(0, n - 1) + Line.StepM / Math.Max(PlannedMs(n - 1), 1) : PlanTime(_first, _last);
        var found = new List<(int Peak, int Low)>();
        // From the fastest place (or the start of the road) on: peaks and lows, leaving out ripples smaller than PeakMs.
        int start = _first;
        if (Closed) for (int i = 0; i < n; i++) if (PlannedMs(i) > PlannedMs(start)) start = i;
        int peak = start, low = start;
        bool falling = false;
        for (int c = 0; c < span + (Closed ? 1 : 0); c++)
        {
            int i = Line.Mod(start + c);
            double v = PlannedMs(i);
            if (!falling)
            {
                if (v >= PlannedMs(peak)) peak = i;              // the last of equal speeds: where the slowing begins
                else if (v < PlannedMs(peak) - PeakMs) { falling = true; low = i; }
            }
            else if (v < PlannedMs(low)) low = i;
            else if (v > PlannedMs(low) + PeakMs) { falling = false; found.Add((peak, low)); peak = i; }
        }
        if (!Closed && falling) found.Add((peak, low));
        var list = new List<CoachCorner>();
        for (int k = 0; k < found.Count; k++)
        {
            var (from, apex) = found[k];
            int to = k + 1 < found.Count ? found[k + 1].Peak : Closed ? found[0].Peak : _last;
            double bend = 0;
            for (int d = -3; d <= 3; d++) bend += Line.Curvature[Line.Mod(apex + d)];
            list.Add(new CoachCorner(from, apex, to, bend >= 0 ? 1 : -1, PlannedMs(apex), GearFor(PlannedMs(apex))));
        }
        if (Closed) list.Sort((a, b) => a.Apex.CompareTo(b.Apex));  // numbered from the start line
        _corners = list;
    }

    private int GearFor(double speed)
    {
        var s = _plan.Car.Spec;
        int gear = 1;
        while (gear < s.Drivetrain.GearCount && speed / s.TyreAt(2).RollingRadiusM * s.Drivetrain.OverallRatio(gear) > 0.85 * s.Engine.RevLimitRadS) gear++;
        return gear;
    }

    /// <summary>The next bend whose slowest point is still ahead of sample i, or -1.</summary>
    public int NextCorner(int i)
    {
        int best = -1, least = int.MaxValue;
        for (int k = 0; k < _corners.Count; k++)
        {
            int d = Closed ? Line.Mod(_corners[k].Apex - i) : _corners[k].Apex - i;
            if (d >= 0 && d < least) { least = d; best = k; }
        }
        return best;
    }

    /// <summary>
    /// What the pedals should do on the road ahead, for a car at sample i with this speed: 1 = throttle, 0 = lift, -1 = full brake.
    /// The car is thought to speed up as it can until the corners ahead forbid it, so the colours follow the speed it really has: too
    /// fast turns the road red earlier, slow leaves it green for longer.
    /// </summary>
    public void Ahead(int i, double speed, Span<float> pedals)
    {
        var car = _plan.Limits;
        double v = Math.Max(speed, 3), ds = Line.StepM;
        for (int k = 0; k < pedals.Length; k++)
        {
            int at = Line.Mod(i + k);
            double most = _plan.MostSpeed(at + 1), full = 0.85 * Pace * car.MuLong * 9.81 * _plan.GroundAt(at);
            double push = Math.Min(0.6 * full, car.PowerPerKg / Math.Max(v, 5)) - car.DragPerKg * v * v - 9.81 * Math.Sin(Line.Climb[at]);
            double free = Math.Sqrt(Math.Max(v * v + 2 * push * ds, 4));
            if (free <= most) { pedals[k] = most - free < 0.02 * most ? 0.5f : 1; v = free; continue; }
            double need = (v * v - most * most) / (2 * ds);      // slowing needed to be down to it in time
            pedals[k] = (float)Math.Clamp(need <= 0 ? 0.3 : -need / full, -1, 1);
            v = Math.Sqrt(Math.Max(v * v - 2 * Math.Clamp(need, 0, full) * ds, 4));
        }
    }

    // ------------------------------------------------------------------ what the player did --

    /// <summary>Forget the lap so far: after a reset.</summary>
    public void Clear() { Array.Clear(_seen); _at = -1; }

    /// <summary>Where the car is now. Returns the bend it has just finished, or null.</summary>
    /// <param name="i">Nearest lap sample; off = metres left of the centre line; time = any running clock. [s]</param>
    public CoachResult? Record(int i, double off, double time, double speed, double throttle, double brake)
    {
        if (!Closed && i > _last) i = _last;
        int step = _at < 0 ? 0 : Line.Mod(i - _at);
        if (_at >= 0 && step == 0) return null;
        if (step > Line.Count / 2) return null;                  // rolled back a little
        if (step * Line.StepM > 40) { Clear(); step = 0; }       // carried somewhere else
        double t0 = _at < 0 ? time : _t[_at], v0 = _at < 0 ? speed : _v[_at], o0 = _at < 0 ? off : _off[_at];
        int from = _at;
        for (int k = step == 0 ? 0 : 1; k <= step; k++)
        {
            double f = step == 0 ? 1 : (double)k / step;
            int j = step == 0 ? i : Line.Mod(from + k);
            _t[j] = t0 + f * (time - t0); _v[j] = v0 + f * (speed - v0); _off[j] = o0 + f * (off - o0);
            _gas[j] = throttle; _brake[j] = brake; _seen[j] = true;
        }
        _at = i;
        for (int c = 0; c < _corners.Count; c++)
        {
            int to = _corners[c].To, past = Closed ? Line.Mod(i - to) : i - to;
            if (past >= 0 && past < step && Whole(_corners[c])) return Judge(c);
        }
        return null;
    }

    private int Steps(int a, int b) => Line.Mod(b - a);

    private bool Whole(CoachCorner c)
    {
        int n = Steps(c.From, c.To);
        if (n == 0) return false;
        for (int k = 0; k <= n; k++) if (!_seen[Line.Mod(c.From + k)]) return false;
        return _t[c.To] > _t[c.From];
    }

    /// <summary>Compares a bend with the plan. The time each fault cost is a rough estimate, used only to choose which one to name.</summary>
    private CoachResult Judge(int k)
    {
        var c = _corners[k];
        double ds = Line.StepM, time = _t[c.To] - _t[c.From], lost = time - PlanTime(c.From, c.To);
        int n = Steps(c.From, c.To), a = Steps(c.From, c.Apex);
        // The slowest the car was, near where the plan is slowest.
        int low = a, near = Math.Max((int)(25 / ds), 3);
        for (int d = Math.Max(a - near, 0); d <= Math.Min(a + near, n); d++) if (V(d) < V(low)) low = d;
        double slow = Math.Max(V(low), 2), plan = c.ApexMs;
        var worst = (Fault: CoachFault.None, Amount: 0.0, Cost: 0.03);
        void Blame(CoachFault f, double amount, double cost) { if (cost > worst.Cost) worst = (f, amount, cost); }

        // Off the road on either side: nothing else matters as much.
        double wide = 0;
        for (int d = 0; d <= n; d++) { int i = Line.Mod(c.From + d); wide = Math.Max(wide, Math.Max(_off[i] - Line.HalfL[i], -_off[i] - Line.HalfR[i])); }
        // Where the brakes went on, and where they had to at that speed.
        int on = -1;
        for (int d = -(int)(60 / ds); d < low; d++) if (_seen[Line.Mod(c.From + d)] && _brake[Line.Mod(c.From + d)] > BrakeOn) { on = d; break; }
        double late = 0;
        if (on > -(int)(60 / ds) && on < low)
        {
            double v = V(on);
            int j = on;
            if (v <= Most(j)) { while (j < a && v <= Most(j + 1)) j++; if (j < a) late = -(j - on) * ds; }
            else { while (on - j < (int)(80 / ds) && v > Most(j)) j--; late = (on - j) * ds; }
            if (late < -10) Blame(CoachFault.BrakedEarly, -late, -late * Math.Max(1 / slow - 1 / Math.Max(v, slow), 0));
        }
        double inside = c.Side * (Line.Offset[c.Apex] - _off[c.Apex]);   // metres further from the inside than the line
        if (late > 8 && (inside > 1 || wide > 0 || V(a) > 1.04 * plan)) Blame(CoachFault.BrakedLate, late, 0.1 + late / 60);
        if (wide > 0.3) Blame(CoachFault.Wide, wide, 0.25 + wide / 10);
        // The bend itself: as long as the plan stays near its slowest.
        double middle = 0;
        for (int d = 0; d <= n; d++) if (PlannedMs(c.From + d) < 1.12 * plan) middle += ds;
        if (slow < 0.96 * plan) Blame(CoachFault.SlowMiddle, plan - slow, middle * (1 / slow - 1 / plan));
        if (inside > 1.2) Blame(CoachFault.MissedInside, inside, 0.04 * inside);
        // Back on the throttle: the speed missing on the way out stays missing down to the next bend.
        int gas = low;
        while (gas < n && _gas[Line.Mod(c.From + gas)] < ThrottleOn) gas++;
        double wait = (gas - low) * ds, due = ThrottleDue(c, n, a) * ds;
        if (wait > due + 12)
        {
            double away = (n - gas) * ds, missing = 0.25 * 9.81 * (wait - due) / slow / 2, v = Math.Max(V(Math.Min(gas + (n - gas) / 2, n)), slow);
            Blame(CoachFault.LateThrottle, wait - due, (wait - due) * 0.1 / slow + away * missing / (v * v));
        }
        double idle = 0;
        for (int d = 0; d < low; d++) { int i = Line.Mod(c.From + d); if (_gas[i] < 0.1 && _brake[i] < 0.04) idle += ds; }
        if (idle > 15) Blame(CoachFault.Coasted, idle, 0.5 * idle * Math.Max(1 / slow - 1 / Math.Max(V(0), slow), 0));
        bool fine = lost < 0.06 && wide <= 0.3;
        return new CoachResult(k, time, lost, fine ? CoachFault.None : worst.Fault, fine ? 0 : worst.Amount, slow, plan, Math.Max(wide, 0));

        double V(int d) => _v[Line.Mod(c.From + d)];
        double Most(int d) => _plan.MostSpeed(Line.Mod(c.From + d));
    }

    /// <summary>Samples after the slowest point until the plan itself speeds up properly.</summary>
    private int ThrottleDue(CoachCorner c, int n, int a)
    {
        int d = a;
        while (d < n && PlannedMs(c.From + d) < c.ApexMs + 1) d++;
        return d - a;
    }

    /// <summary>Speed the car had at every sample since the last Clear; -1 where it has not been.</summary>
    public double DrivenMs(int i) => _seen[i] ? _v[i] : -1;
}
