using System;
using Mx5.Sim.Model;

namespace Mx5.Sim.Race;

/// <summary>One car as the others see it.</summary>
public struct Rival
{
    public double X, Y, Hx, Hy, Speed, HalfLen, HalfWid;
    /// <summary>Nearest sample, metres left of the centre line, and sideways speed.</summary>
    public int Index;
    public double Off, OffRate;
    public bool InPits;                                         // cars in the pit lane and cars on the road ignore each other
    public bool Out;                                            // parked or not on the circuit: not raced against
}

/// <summary>
/// Drives one car round a <see cref="RaceLine"/> with the same pedals, wheel and gear lever as the player (ADR-062); it has no
/// extra grip or power. Looks ahead along the line, plans its speed, passes where there is room, and stays beside or behind other cars.
/// </summary>
public sealed class RaceDriver
{
    public Vehicle Car { get; set; }
    public RaceLine Line { get; }
    public double Pace { get; private set; }
    /// <summary>Share of the tyre's peak slip used on the pedals.</summary>
    public double SlipUse { get; set; } = 0.95;
    /// <summary>Time left to a car in front that is not being passed [s].</summary>
    public double GapS { get; set; } = 0.35;
    /// <summary>Manners among other cars (ADR-260).</summary>
    public DriverStyle Style { get; set; } = DriverStyle.Middle;
    /// <summary>A leader a lap ahead wants to come past: blue flag. Set by the race.</summary>
    public bool LetBy { get; set; }
    /// <summary>Seconds this driver has been stuck behind a car.</summary>
    public double HeldUpS { get; private set; }
    /// <summary>How hard it tries now: -1 waits for a gift, 0 in the middle, 1 tries everything. Aggression, and patience running out.</summary>
    public double Push => Math.Clamp(2 * Style.Aggression - 1 + 0.9 * Math.Clamp(HeldUpS / Style.WaitS - 1, 0, 1), -1, 1);
    private double Clean => 2 * Style.Clean - 1;
    private double _cover;                                      // covering the inside: metres beside the racing line, one move per straight
    public int Index { get; private set; }
    public double Off { get; private set; }
    /// <summary>Speed cap for a formation, a finished race or a yellow flag [m/s].</summary>
    public double Cap { get; set; } = double.PositiveInfinity;
    /// <summary>Metres off the racing line this driver now wants to be, and is.</summary>
    public double Lane { get; private set; }
    public double StuckS { get; internal set; }
    /// <summary>Lane being moved to, and the speed the traffic allows (for tests and tuning).</summary>
    public double Want => _want;
    public double CapNow { get; private set; }

    // ---- pit stop
    public enum PitPhase { None, Called, Lane, Work, Leave }
    public PitPhase Pit { get; private set; }
    public PitPath? Path { get; set; }
    /// <summary>Seconds of work left in the box.</summary>
    public double WorkS { get; private set; }
    private int _boxK;
    private double _wait, _offGrip = 1;

    /// <summary>Come in at the next pit entry, to that box.</summary>
    public void CallIn(int box, double workS)
    {
        if (Path == null || Pit != PitPhase.None) return;
        _boxK = Path.BoxAt(box); WorkS = workS; Pit = PitPhase.Called; _wait = 0;
    }

    private double[] _plan, _most;                              // _most: what the next corners and the brakes allow, however the car got that fast
    private readonly double[] _learnt;
    private CarLimits _limits;
    private double _want, _shiftWait, _lastOff, _prevErr;
    private int _side;                                          // passing: +1 on the left, -1 on the right
    private double _hold;                                       // seconds left of a decision to pass

    public RaceDriver(Vehicle car, RaceLine line, double pace, double grip = 1)
    {
        Car = car; Line = line; Pace = pace;
        _limits = CarLimits.Of(car, grip);
        _learnt = new double[line.Count];
        Array.Fill(_learnt, 1);
        ReadGround();
        _plan = line.Plan(_limits, pace, _ground);
        _most = line.Plan(_limits, pace, _ground, brakesOnly: true);
        Locate(true);
    }

    public CarLimits Limits => _limits;
    public double PlannedSpeed(int i) => _plan[Line.Mod(i)];

    public void SetPace(double pace) { Pace = pace; Replan(); }

    /// <summary>Speeds against the plan per lap sample, in place of what was learnt so far (<see cref="FastLap"/>).</summary>
    public void Learn(Func<int, double> share)
    {
        for (int i = 0; i < _learnt.Length; i++) _learnt[i] = share(i);
        Replan();
        double a = 0.85 * Pace * _limits.MuLong * 9.81;          // brake in time for a stretch made slower
        for (int c = 2 * _plan.Length; c > 0; c--)
        {
            int i = Line.Mod(c), j = Line.Mod(c - 1);
            _plan[j] = Math.Min(_plan[j], Math.Sqrt(_plan[i] * _plan[i] + 2 * a * Line.StepM));
            _most[j] = Math.Min(_most[j], Math.Sqrt(_most[i] * _most[i] + 2 * a * Line.StepM));
        }
    }

    private void Replan()
    {
        _plan = Line.Plan(_limits, Pace, _ground);
        _most = Line.Plan(_limits, Pace, _ground, brakesOnly: true);
        for (int i = 0; i < _plan.Length; i++) { _plan[i] *= _learnt[i]; _most[i] *= _learnt[i]; }
    }

    // ---- the start (ADR-086)
    private bool _start;                                        // from the grid to the first corner
    private double _column;                                     // the way straight ahead then, metres left of the centre line
    private int _startEnd;                                      // sample where the first corner begins
    /// <summary>Still going straight ahead from the grid place, not on the racing line yet.</summary>
    public bool Starting => _start;
    /// <summary>Sample where the drivers stop going straight ahead: the turn-in to the first corner that needs the brakes.</summary>
    public int StartEnd => _startEnd;

    /// <summary>Standing on the grid: go straight ahead from here, and take up the racing line only for the first corner.</summary>
    public void OnGrid()
    {
        _start = true; _column = Off;
        _startEnd = FirstCorner();
    }

    /// <summary>Where the first corner begins that is slower than a car coming from a standstill here arrives at it.</summary>
    private int FirstCorner()
    {
        double v2 = 0;
        for (int d = 1; d < Line.Count / 2; d++)
        {
            int i = Line.Mod(Index + d);
            double v = Math.Sqrt(v2), a = Math.Min(0.5 * _limits.MuLong * 9.81, _limits.PowerPerKg / Math.Max(v, 5)) - _limits.DragPerKg * v2;
            v2 += 2 * a * Line.StepM;
            if (Math.Abs(Line.Curvature[i]) < 1.0 / 400) continue;
            double corner = Line.CornerSpeed(i, Line.Curvature[i], _limits, Pace * Ground(i), Line.Offset[i]);
            if (corner * corner > 0.9 * v2) continue;
            // From there back to where the line starts to turn in; a road that bends gently all the way there does not count.
            int back = 0, most = Math.Min(d, (int)(60 / Line.StepM));
            while (back < most && Math.Abs(Line.Curvature[Line.Mod(i - back)]) > 1.0 / 600) back++;
            return Line.Mod(i - back);
        }
        // Nothing to slow for, as on an oval: straight ahead as long as the road is.
        for (int d = (int)(50 / Line.StepM); d < Line.Count / 2; d++)
            if (Math.Abs(Line.CentreCurvature[Line.Mod(Index + d)]) > 1.0 / 1000) return Line.Mod(Index + d);
        return Index;
    }

    /// <summary>Where this driver means to be at sample i, metres left of the centre line. Next to another car it stays in its own
    /// strip of road, so the bend it drives is not the racing line's.</summary>
    private double Way(int i)
    {
        double way = Line.Clamp(i, _start ? _column : Line.Offset[i] + Lane);
        return _beside ? Math.Clamp(way, _lo, _hi) : way;
    }

    /// <summary>Seconds a driver of this pace plans for each of so many equal stretches of the lap, in this car on the road as it is now.</summary>
    public double[] TimesAt(double pace, int parts)
    {
        var t = new double[parts];
        var plan = Line.Plan(_limits, pace, _ground);
        for (int i = 0; i < plan.Length; i++) t[Math.Min(i * parts / plan.Length, parts - 1)] += Line.StepM / Math.Max(plan[i], 3);
        return t;
    }

    /// <summary>What a lap would take on this share of the dry grip. [s]</summary>
    public double LapTimeAt(double grip)
    {
        double t = 0;
        foreach (double v in Line.Plan(CarLimits.Of(Car, grip), Pace, _ground)) t += Line.StepM / Math.Max(v, 3);
        return t;
    }

    /// <summary>The road or the tyres changed: plan the lap again for this share of the dry grip on new tyres.
    /// offLine: grip beside the racing line against on it.</summary>
    public void SetGrip(double grip, double offLine = 1) { _limits = CarLimits.Of(Car, grip); _offGrip = Math.Min(offLine, 1); ReadGround(); Replan(); }

    // ---- loose ground (rallycross, ADR-090)
    private double[]? _ground, _slide;

    /// <summary>Share of the way from a tyre's best slip on tarmac to its best slip on the loose that a driver uses there: past the peak the car is hard to hold.</summary>
    private const double UseOfSlide = 0.6;

    /// <summary>Per lap sample, the grip of the ground under the racing line against tarmac and how much further the tyres have to slide for it.
    /// Null where the lap is sealed all round, so nothing changes there.</summary>
    private void ReadGround()
    {
        _ground = _slide = null;
        if (Car.Surfaces is not { } layer || Car.Ground is not { } road) return;
        var tyre = Car.Spec.Tyre;
        int hint = -1;
        for (int i = 0; i < Line.Count; i++)
        {
            var (x, y) = Line.At(i, Line.Offset[i]);
            var on = layer.Query(x, y, road.Sample(x, y, ref hint), tyre).Tyre;
            if (on.Looseness <= 0) continue;
            if (_ground == null) { _ground = new double[Line.Count]; _slide = new double[Line.Count]; Array.Fill(_ground, 1); Array.Fill(_slide, 1); }
            _ground[i] = on.MuScale * (1 + on.Looseness * (tyre.LooseGripScale - 1));
            _slide![i] = 1 + UseOfSlide * (Math.Max(Car.Tyre.PeakSlipRatioOn(on) / tyre.SlipRatioAtPeak, 1) - 1);
        }
    }

    private double Ground(int i) => _ground?[Line.Mod(i)] ?? 1;
    /// <summary>The ground the car is on, and the best slip there against tarmac.</summary>
    private double Here => _ground?[Index] ?? 1;
    private double SlideHere => _slide?[Index] ?? 1;

    /// <summary>After the car was put somewhere.</summary>
    public void Placed()
    {
        Locate(true);
        Lane = _want = Off - Line.Offset[Index];
        _side = 0; _hold = 0; StuckS = 0; _shiftWait = 0; _start = false; _laneRate = 0; HeldUpS = 0; _cover = 0;
        Pit = PitPhase.None;
    }

    /// <summary>Put back on the road by the marshals: a stop that was not finished is still to do.</summary>
    public void Rescued()
    {
        bool still = Pit != PitPhase.None && WorkS > 0;
        Placed();
        if (still) Pit = PitPhase.Called;
    }

    private void Locate(bool all)
    {
        var p = Car.State.PositionE;
        int from = all ? 0 : Index - 6, to = all ? Line.Count : Index + 25, best = Index;
        if (all && Car.Ground is Road.RoadSurface { Layered: true } road && Car.State.GroundHint[0] >= 0)       // over or under the bridge
        {
            int near = (int)(road.StationOf(Car.State.GroundHint[0]) / Line.StepM), reach = (int)(40 / Line.StepM);
            (from, to, best) = (near - reach, near + reach, Line.Mod(near));
        }
        double b = double.MaxValue;
        for (int c = from; c < to; c++)
        {
            int i = Line.Mod(c);
            double dx = p.X - Line.X[i], dy = p.Y - Line.Y[i], d = dx * dx + dy * dy;
            if (d < b) { b = d; best = i; }
        }
        if (!all && b > 60 * 60) { Locate(true); return; }      // carried somewhere else
        Index = best;
        Off = (p.X - Line.X[best]) * Line.Nx[best] + (p.Y - Line.Y[best]) * Line.Ny[best];
    }

    public Rival Seen(double halfLen, double halfWid, double dt)
    {
        var s = Car.State;
        var f = s.OrientationEB.ToMatrix() * Vec3.UnitX;
        double l = Math.Max(Math.Sqrt(f.X * f.X + f.Y * f.Y), 1e-6), rate = (Off - _lastOff) / dt;
        _lastOff = Off;
        return new Rival { X = s.PositionE.X, Y = s.PositionE.Y, Hx = f.X / l, Hy = f.Y / l, Speed = s.VelocityE.X * f.X / l + s.VelocityE.Y * f.Y / l,
            HalfLen = halfLen, HalfWid = halfWid, Index = Index, InPits = Path?.Holds(Index, Off) ?? false, Off = Off, OffRate = Math.Clamp(rate, -5, 5) };
    }

    /// <summary>Once per tick after the car moved: where it now is. Running wide teaches this driver to be slower there next time.</summary>
    public void Look()
    {
        Locate(false);
        bool wide = Off > Line.HalfL[Index] + 0.2 || Off < -Line.HalfR[Index] - 0.2;
        if (wide && !_wide && Math.Abs(Lane) < 0.8 && (Pit is PitPhase.None or PitPhase.Called))
            for (int d = -(int)(110 / Line.StepM); d < (int)(25 / Line.StepM); d++) { _plan[Line.Mod(Index + d)] *= 0.955; _most[Line.Mod(Index + d)] *= 0.955; _learnt[Line.Mod(Index + d)] *= 0.955; }
        _wide = wide;
    }

    private bool _wide, _beside;
    /// <summary>How quickly a driver starts and ends a move across the road, and how far off its way it still aims for that. ASSUMED. [m/s2, m]</summary>
    private const double SideAcc = 5, LostM = 2.0;
    private double _laneRate;
    private double _lo, _hi;                                    // free strip next to a car alongside, metres left of the centre line

    /// <summary>Controls for this tick. <paramref name="me"/> is this car's row in <paramref name="all"/>.</summary>
    public DriverInputs Drive(Rival[] all, int count, int me, double dt)
    {
        double v = Math.Max(all[me].Speed, 0);
        if (Pit is PitPhase.Lane or PitPhase.Work or PitPhase.Leave) return DrivePit(all, count, me, v, dt);
        double cap = Math.Min(Race(all, count, me, v, dt), Cap);
        cap = Math.Min(cap, Water(all[me].HalfWid, v, Lane, _want, out _));
        if (Pit == PitPhase.Called) cap = Math.Min(cap, Approach(v));
        CapNow = cap;
        // Sideways moves are gradual: a car changes lane at about a tenth of its speed.
        // The racing line may be crossing the road the same way already: both together stay an easy move, begun and ended gently.
        double rate = Math.Clamp(0.09 * v, 0.4, 3.5), sweep = _start ? 0 : (Line.Offset[Line.Mod(Index + 2)] - Line.Offset[Line.Mod(Index - 2)]) / (4 * Line.StepM) * v;
        double way = _want - Lane, room = Math.Max(Math.Sign(way) * sweep, 0);
        double go = Math.Sign(way) * Math.Min(Math.Max(rate - room, 0.25 * rate), Math.Sqrt(2 * SideAcc * Math.Abs(way)));
        _laneRate += Math.Clamp(go - _laneRate, -SideAcc * dt, SideAcc * dt);
        double move = _laneRate * dt;
        if (Math.Abs(move) > Math.Abs(way) && move * way >= 0) { move = way; }
        if (_start)
        {
            _column = Line.Clamp(Index, _column + move);
            Lane = _column - Line.Offset[Index];
            int left = Line.Mod(_startEnd - Index);
            if (left * Line.StepM < 0.6 * v || left > Line.Count / 2) _start = false;
        }
        else
        {
            Lane += move;
            // Carried wide: go on from where the car is, not from where it should have been.
            double miss = Off - Line.Offset[Index] - Lane;
            if (Math.Abs(miss) > LostM) { Lane += miss - Math.Sign(miss) * LostM; _laneRate = 0; }
        }
        if (_beside)                                            // the racing line may swing over to where another car is: stay out of its strip
            Lane = Math.Clamp(Line.Offset[Index] + Lane, _lo, _hi) - Line.Offset[Index];
        if (_start) _column = Line.Offset[Index] + Lane;
        var u = new DriverInputs { SteerCmd = Steer(v, dt) };
        Pedals(ref u, v, cap, dt);
        StuckS = v < 1.5 && Cap > 3 ? StuckS + dt : 0;
        return u;
    }

    /// <summary>Puddles ahead that matter to these tyres. round = metres beside the racing line that miss the next one, if there is
    /// room close by. Returns the speed that keeps enough of the tyres on the road through those a car this far off the line
    /// (laneNow, on its way to laneSoon) meets.</summary>
    private double Water(double halfWid, double v, double laneNow, double laneSoon, out double round)
    {
        round = 0;
        if (Car.Conditions is not { Water: Puddles w, Fill: > 0 } c) return double.PositiveInfinity;
        double best = double.PositiveInfinity, brake = 0.6 * Pace * Here * _limits.MuLong * 9.81, sight = 25 + v * v / (2 * brake), nearest = double.MaxValue;
        for (int k = 0; k < w.All.Count; k++)
        {
            var p = w.All[k];
            double ahead = w.Ahead(k, Index);
            if (ahead < -p.HalfLengthM - 2 || ahead - p.HalfLengthM > sight) continue;
            int i = Line.Mod((int)Math.Round(p.S / Line.StepM));
            double far = Math.Max(ahead - p.HalfLengthM, 0), lane = laneNow + Math.Clamp(laneSoon - laneNow, -0.07 * far, 0.07 * far);
            double depth = p.DepthM * c.Fill, off = Line.Offset[i] + lane - p.Off, reach = 0.85 * p.HalfWidthM + halfWid;
            if (Math.Abs(off) > reach) continue;
            double deepest = Math.Max(Math.Abs(off) - halfWid, 0) / p.HalfWidthM;
            depth *= 1 - deepest * deepest;
            // The contact left, 1 - loss (v / floats)^2, has to cover what the bend needs, v^2 bend / grip.
            var (floats, loss) = c.Floats(depth);
            if (loss <= 0) continue;
            double needs = 1.15 * Math.Abs(Line.Curvature[i]) / (Pace * _limits.MuLat * 9.81), plan = PlannedSpeed(i);
            if (needs * plan * plan <= Math.Max(1 - loss * Math.Min(plan * plan / (floats * floats), 1), 0.08)) continue;
            // Past it on the nearer side, or the other one where the road ends, begun in time for an easy move.
            bool later = false;
            foreach (int side in (ReadOnlySpan<int>)[off >= 0 ? 1 : -1, off >= 0 ? -1 : 1])
            {
                double move = (side * reach - off) * 1.05, there = Line.Offset[i] + lane + move;
                if (Math.Abs(move) > 3.6 || Line.Clamp(i, there) != there) continue;
                later = far >= 12 + 14 * Math.Abs(move);
                if (!later && far < nearest) { nearest = far; round = move; }
                break;
            }
            if (!later) best = Math.Min(best, Math.Sqrt(1 / (loss / (floats * floats) + needs) + 2 * brake * far));
        }
        return best;
    }

    /// <summary>On the way to the pit entry: over to the middle of the road, and slow enough for the ramp.</summary>
    private double Approach(double v)
    {
        int k = Path!.At(Index);
        double left = -k * Line.StepM;
        if (k is >= 0 and <= 8) { Pit = PitPhase.Lane; return EntryCap(k); }
        if (left > 260 || left <= 0) return double.PositiveInfinity;
        if (left < 130 && !_beside) _want = Math.Clamp(Path.Side * 0.5, -Line.HalfR[Index] + RaceLine.MarginM, Line.HalfL[Index] - RaceLine.MarginM) - Line.Offset[Index];
        return EntryCap(k);
    }

    private double EntryCap(int k)
    {
        double brake = 0.45 * Pace * _limits.MuLong * 9.81, ramp = 1.15 * Path!.LimitMs, on = ramp;
        if (k < 0) return Math.Sqrt(ramp * ramp + 2 * brake * -k * Line.StepM);
        double to = Math.Max(Path.WallA - 9 - k, 0) * Line.StepM;
        return Math.Min(on, Math.Sqrt(Path.LimitMs * Path.LimitMs * 0.93 + 2 * brake * to));
    }

    private DriverInputs DrivePit(Rival[] all, int count, int me, double v, double dt)
    {
        var p = Path!;
        int k = p.At(Index);
        if (k >= p.Count - 1 || k < -5)                         // back on the road
        {
            Pit = PitPhase.None;
            Lane = _want = Off - Line.Offset[Index];
            return Drive(all, count, me, dt);
        }
        double cap = k < p.WallA ? EntryCap(k) : k > p.WallB ? 1.5 * p.LimitMs : 0.96 * p.LimitMs;
        double toBox = (_boxK - k) * Line.StepM;
        if (Pit == PitPhase.Lane) cap = Math.Min(cap, toBox <= 0.6 ? 0 : Math.Sqrt(2 * 2.5 * toBox));
        // Behind another car in the lane, but not one standing in its own box.
        for (int o = 0; o < count; o++)
        {
            if (o == me || !all[o].InPits) continue;
            double ahead = (p.At(all[o].Index) - k) * Line.StepM, len = all[o].HalfLen + all[me].HalfLen;
            if (ahead > 0 && ahead < 60 && Math.Abs(all[o].Off - p.Offset(p.At(all[o].Index), _boxK)) < all[o].HalfWid + all[me].HalfWid + 0.2)
                cap = Math.Min(cap, ahead - len < 1.5 ? 0 : Math.Max(all[o].Speed, 0) + 0.8 * (ahead - len - 1.5));
            if (Pit == PitPhase.Work && WorkS <= 0 && _wait < 15 && ahead < 2 && ahead > -30 && all[o].Speed > 2) cap = 0;
        }
        if (Pit == PitPhase.Lane && toBox <= 0.6 && v < 0.3) Pit = PitPhase.Work;
        if (Pit == PitPhase.Work)
        {
            WorkS -= dt;
            if (WorkS > 0) cap = 0;
            else if (cap > 0) { Pit = PitPhase.Leave; Serviced = true; }
            else _wait += dt;
        }
        CapNow = cap;
        StuckS = v < 1.5 && cap > 1 ? StuckS + dt : 0;
        Lane = _want = p.Offset(k, _boxK) - Line.Offset[Index];
        _beside = false;
        var u = new DriverInputs { SteerCmd = Steer(v, dt) };
        Pedals(ref u, v, cap, dt);
        return u;
    }

    /// <summary>Set when the work is done; the race fits the tyres and clears it.</summary>
    public bool Serviced { get; set; }

    /// <summary>Room around other cars. Sets the wanted lane; returns the speed the car in front allows.</summary>
    private double Race(Rival[] all, int count, int me, double v, double dt)
    {
        double step = Line.StepM, cap = double.PositiveInfinity;
        int n = Line.Count;
        double line = Line.Offset[Index], wide = all[me].HalfWid;
        double lo = -Math.Max(Line.HalfR[Index] - RaceLine.MarginM, 0), hi = Math.Max(Line.HalfL[Index] - RaceLine.MarginM, 0);   // free band here, centre-line metres
        double edgeL = hi, edgeR = lo;
        double aim = _start && _hold <= 0 ? _column : line + (_hold > 0 ? _want : 0);
        double push = Push, clean = Clean;
        _hold = Math.Max(_hold - dt, 0);
        if (_hold <= 0) { _side = 0; Water(wide, v, 0, 0, out double round); if (!_start) aim = line + round + Cover(all, count, me, v, push); }
        int front = -1;
        _beside = false;
        double frontGap = double.MaxValue;
        for (int k = 0; k < count; k++)
        {
            if (k == me || all[k].Out || all[k].InPits) continue;
            ref var r = ref all[k];
            int di = r.Index - Index;
            if (di > n / 2) di -= n; else if (di < -n / 2) di += n;
            double ahead = di * step, both = r.HalfLen + all[me].HalfLen;
            if (ahead > 90 || ahead < -12) continue;
            double side = r.HalfWid + wide + 0.75 + 0.3 * clean;
            double off = r.Off + Math.Clamp(r.OffRate * 0.25, -0.8, 0.8);
            if (Math.Abs(ahead) < both + 1.0 + (ahead < 0 ? 0.12 * Math.Max(r.Speed - v, 0) : 0))
            {
                if (ahead > 0.6 * both && Math.Abs(r.Off - Off) < r.HalfWid + wide - 0.1)
                {                                               // nose to tail, not beside
                    if (ahead - both < frontGap) { frontGap = Math.Max(ahead - both, 0); front = k; }
                    continue;
                }
                // beside: that strip of road is taken
                // and never so near the edge that the other one has no road left
                if (r.Off > Off) hi = Math.Min(hi, Math.Min(off, edgeL) - side); else lo = Math.Max(lo, Math.Max(off, edgeR) + side);
                _beside = true;
                // Too close and not clearly ahead: give way a little.
                if (ahead > -0.5 - 0.8 * clean && Math.Abs(r.Off - Off) < side - 0.35 && clean > -0.6) cap = Math.Min(cap, Math.Max(r.Speed - 1.2, 3));
                continue;
            }
            if (ahead <= 0 || ahead - both >= frontGap) continue;
            // In front, and in the strip this car is going to use?
            double myWay = Way(r.Index);
            if (Math.Abs(off - myWay) > side && Math.Abs(r.Off - Off) > side - 0.3 && !(MeetingAt(r, wide, v, ahead - both) < double.MaxValue)) continue;
            frontGap = ahead - both; front = k;
        }
        // Stuck behind somebody on the road: patience runs out, and comes back quicker than it went.
        HeldUpS = front >= 0 && frontGap < 0.8 * v && !_start ? HeldUpS + dt : Math.Max(HeldUpS - 3 * dt, 0);
        if (front >= 0)
        {
            ref var r = ref all[front];
            double gapS = GapS * (1 - 0.35 * push);
            double closing = v - r.Speed, near = 0.7 * gapS * v + 3;
            // Everybody bunches up under braking. What counts is how much faster this driver would be where the other car is now.
            double faster = PlannedSpeed(r.Index) - r.Speed;
            // Off the grid everybody is slower than the plan of a flying lap: only a car that is really being caught is passed.
            if (_start ? closing > 2.5 && frontGap < near + 2.2 * closing
                : frontGap < near + 2.2 * Math.Max(Math.Min(faster, closing), 0) && (faster > (push > 0 ? 0.8 - 0.7 * push : 0.8 - 1.2 * push) && (_side != 0 || Straight()) || r.Speed < 8)
                || Dive(r, v, frontGap, push))
            {
                int j = r.Index;
                double side = r.HalfWid + wide + 0.85 + 0.3 * clean;
                double roomL = Math.Max(Line.HalfL[j] - RaceLine.MarginM, 0) - (r.Off + side), roomR = r.Off - side + Math.Max(Line.HalfR[j] - RaceLine.MarginM, 0);
                // The inside of the next bend is worth more than the outside.
                double next = 0;
                for (int d = 0; d < 80; d += 8) next += Line.CentreCurvature[Line.Mod(Index + (int)(d / step))];
                double l = roomL + Math.Clamp(next * 12, -1.5, 1.5) + (_side > 0 ? 1.0 : 0), q = roomR - Math.Clamp(next * 12, -1.5, 1.5) + (_side < 0 ? 1.0 : 0);
                bool okL = roomL > 0 && r.Off + side < hi + 0.3, okR = roomR > 0 && r.Off - side > lo - 0.3;
                if (okL || okR)
                {
                    _side = okL && (!okR || l >= q) ? 1 : -1;
                    aim = r.Off + _side * side;
                    _hold = 0.8;
                }
            }
            // Keep off its bumper unless this car is already past the corner of it.
            if (Math.Abs(Off - r.Off) < r.HalfWid + wide + 0.1)
            {
                double leave = Math.Max(1.4 + 0.8 * clean, 0.7) + 0.7 * gapS * Math.Max(r.Speed, 0) * (_side != 0 ? 0.45 : 1);
                double spare = Math.Max(frontGap - 0.8, 0);
                double brake = (0.6 - 0.12 * clean) * Pace * Here * _limits.MuLong * 9.81;
                cap = Math.Min(cap, Math.Min(Math.Max(r.Speed, 0) + (frontGap - leave) * 0.9, Math.Sqrt(r.Speed * r.Speed + 2 * brake * spare)));
                cap = Math.Max(cap, frontGap > 1.5 ? 2.0 : 0);
            }
            // Not behind it yet, but this car will be by the time it gets there: brake now, not when the noses line up.
            else if (MeetingAt(r, wide, v, frontGap) < double.MaxValue)
                cap = Math.Min(cap, Math.Sqrt(r.Speed * r.Speed + 2 * 0.5 * Pace * Here * _limits.MuLong * 9.81 * Math.Max(frontGap - 1, 0)));
        }
        if (lo > hi) lo = hi = Math.Clamp((lo + hi) / 2, -Line.HalfR[Index] + RaceLine.MarginM, Line.HalfL[Index] - RaceLine.MarginM);   // three wide: share what is left
        _lo = lo; _hi = hi;
        _want = Math.Clamp(aim, lo, hi) - line;
        return cap;
    }

    /// <summary>Metres to the next place where this driver brakes for a bend, and which way the bend goes; MaxValue = none near.</summary>
    private double ToBraking(double v, out int inside)
    {
        int h = Math.Max((int)(8 / Line.StepM), 1);
        double reach = 30 + 2.5 * v;
        inside = 0;
        for (int k = 1; k * h * Line.StepM < reach; k++)
        {
            int i = Line.Mod(Index + k * h);
            if (_plan[i] > 0.93 * v && _plan[i] > _plan[Line.Mod(i - h)] - 0.6) continue;
            double bend = 0;
            for (int d = 0; d < 120; d += 8) bend += Line.CentreCurvature[Line.Mod(i + (int)(d / Line.StepM))];
            inside = Math.Sign(bend);
            return k * h * Line.StepM;
        }
        return double.MaxValue;
    }

    /// <summary>Close behind another car on the way to a bend: a driver that pushes goes for the inside, even with no more speed.</summary>
    private bool Dive(in Rival r, double v, double gap, double push) =>
        push > 0.15 && !_start && v > 15 && gap < 2 + 8 * push && v > r.Speed - 0.5 && Straight() && ToBraking(v, out int inside) < 2.2 * v && inside != 0
        && Math.Abs(Off - r.Off) < r.HalfWid + 3.5;

    /// <summary>With a car close behind before a bend, a pushing driver moves over to the inside, once, and stays there. And under a blue
    /// flag a driver leaves the racing line to the leader. Metres beside the racing line.</summary>
    private double Cover(Rival[] all, int count, int me, double v, double push)
    {
        if (LetBy && Style.Clean > 0.2 && Straight())
        {
            double off = Line.Offset[Index];
            return off > 0 ? -2.6 : 2.6;
        }
        if (_start || push <= 0.1 || v < 15 || !Straight()) { _cover = 0; return 0; }
        if (_cover != 0) return _cover;
        double to = ToBraking(v, out int inside);
        // Moving over when the other one is already there or already braking is not racing. The dirtier ones still do it late.
        if (inside == 0 || to > 2.5 * v || to < (0.9 + 0.5 * Clean) * v) return 0;
        for (int k = 0; k < count; k++)
        {
            if (k == me || all[k].Out || all[k].InPits) continue;
            int di = Index - all[k].Index, n = Line.Count;
            if (di > n / 2) di -= n; else if (di < -n / 2) di += n;
            double gap = di * Line.StepM - all[k].HalfLen - all[me].HalfLen;
            if (gap < 1 || gap > 4 + 10 * push || all[k].Speed < v - 0.3) continue;
            return _cover = inside * (1.2 + push);
        }
        return 0;
    }

    /// <summary>In a bend a car that leaves the racing line only loses time: a pass begins on a straight or under braking.</summary>
    private bool Straight()
    {
        for (int d = 0; d < 20; d += 5)
            if (Math.Abs(Line.Curvature[Line.Mod(Index + (int)(d / Line.StepM))]) > 0.006) return false;
        return true;
    }

    /// <summary>Seconds until this car, on the way it is taking, runs into the back of r; MaxValue = it goes past beside it.</summary>
    private double MeetingAt(in Rival r, double wide, double v, double gap)
    {
        double closing = v - r.Speed;
        if (closing < 0.5) return double.MaxValue;
        double t = Math.Max(gap, 0) / closing;
        if (t > 2.5) return double.MaxValue;
        double to = Line.Clamp(r.Index, _start ? _want + Line.Offset[Index] : Line.Offset[r.Index] + _want);
        double mine = Off + Math.Clamp(to - Off, -3 * t, 3 * t), its = r.Off + Math.Clamp(r.OffRate * Math.Min(t, 0.5), -1, 1);
        return Math.Abs(mine - its) < r.HalfWid + wide + 0.1 ? t : double.MaxValue;
    }

    private double Steer(double v, double dt)
    {
        var s = Car.State;
        var sp = Car.Spec;
        double look = Math.Clamp(3.0 + 0.32 * v, 4.5, 22);
        int j = Line.Mod(Index + (int)Math.Round(look / Line.StepM));
        double way = Way(j);
        if (Pit is PitPhase.Lane or PitPhase.Work or PitPhase.Leave) way = Path!.Offset(Path.At(j), _boxK);
        var (tx, ty) = Line.At(j, way);
        var f = s.OrientationEB.ToMatrix() * Vec3.UnitX;
        double l = Math.Max(Math.Sqrt(f.X * f.X + f.Y * f.Y), 1e-6), hx = f.X / l, hy = f.Y / l;
        double dx = tx - (s.PositionE.X - hx * sp.CgToRearAxleM), dy = ty - (s.PositionE.Y - hy * sp.CgToRearAxleM);
        double along = dx * hx + dy * hy, across = dy * hx - dx * hy, dist2 = Math.Max(dx * dx + dy * dy, 1);
        double bend = 2 * across / dist2;
        if (along < 0) bend = Math.Sign(across) * 0.3;          // facing the wrong way: turn round
        double yaw = s.AngularVelocityB.Z, vy = s.VelocityE.Y * hx - s.VelocityE.X * hy;
        double steer = Math.Atan(bend * sp.WheelbaseM);
        if (v > 6)
        {
            // Understeer at speed: more lock until the car turns as fast as the path asks. A sliding tail is caught.
            double turnMost = (Pace * Here * _limits.MuLat * 9.81 * 1.15 + Math.Max(Line.BankPull(Index, Off, bend), 0)) / v, want = Math.Clamp(bend * v, -turnMost, turnMost), err = want - yaw;
            steer += 0.10 * err + 0.004 * Math.Clamp((err - _prevErr) / dt, -8, 8);
            _prevErr = err;
            double rear = Math.Atan2(vy - yaw * sp.CgToRearAxleM, v), limit = sp.TyreAt(2).SlipAngleAtPeakRad * SlideHere;
            // No more front slip than the tyre can use.
            double front = Math.Atan2(vy + yaw * sp.CgToFrontAxleM, v), most = 1.05 * sp.Tyre.SlipAngleAtPeakRad * SlideHere;
            steer = Math.Clamp(steer, front - most, front + most);
            // The tail steps out: point the front wheels where the car is going until it comes back.
            steer += (front - steer) * Math.Clamp((Math.Abs(rear) - 0.9 * limit) / (0.7 * limit), 0, 1);
        }
        return Math.Clamp(steer / sp.RoadWheelLockRad, -1, 1);
    }

    /// <summary>Beside the racing line the bends ahead are other bends, mostly tighter ones: the speed now that still makes them.</summary>
    private double OffLine(double v)
    {
        int h = Math.Max((int)Math.Round(10 / Line.StepM), 1), n = (int)((25 + v * v / (0.9 * Pace * _limits.MuLong * 9.81)) / (h * Line.StepM));
        double brake = 0.45 * Pace * Here * _limits.MuLong * 9.81, best = double.PositiveInfinity;
        (double, double) P(int i) { i = Line.Mod(i); return Line.At(i, Way(i)); }
        var (a, b) = (P(Index - h), P(Index));
        for (int k = 0; k <= n; k++)
        {
            int i = Line.Mod(Index + k * h);
            var c = P(i + h);
            double ux = b.Item1 - a.Item1, uy = b.Item2 - a.Item2, wx = c.Item1 - b.Item1, wy = c.Item2 - b.Item2;
            double turn = Math.Atan2(ux * wy - uy * wx, ux * wx + uy * wy), bend = turn / (0.5 * (Math.Sqrt(ux * ux + uy * uy) + Math.Sqrt(wx * wx + wy * wy)));
            if (Math.Abs(bend) > 1.0 / 500)
            {
                double c1 = Line.CornerSpeed(i, bend, _limits, Pace * Ground(i), Way(i));
                best = Math.Min(best, c1 * c1 + 2 * brake * k * h * Line.StepM);
            }
            (a, b) = (b, c);
        }
        return Math.Sqrt(best);
    }

    /// <summary>No change up while the wheels only spin, as at the start: the road has to turn the engine at this share of its limit in
    /// this gear. Well below what the best slip on the loose leaves. ASSUMED.</summary>
    private const double MovingShare = 0.6;

    private void Pedals(ref DriverInputs u, double v, double cap, double dt)
    {
        var s = Car.State;
        var sp = Car.Spec;
        // Speed to have a moment from now, and the one here. Off the racing line the bend is another one.
        int ahead = Line.Mod(Index + (int)Math.Round(v * 0.12 / Line.StepM));
        double target = Math.Min(_plan[ahead], _plan[Index] + 1.5);
        // In another car's tow a straight can be faster than planned alone; the braking point moves with the speed.
        if (Car.AirShare < 0.99 && Math.Abs(Line.Curvature[Index]) < 1.0 / 500) target = Math.Max(target, Math.Min(_most[ahead], _most[Index]));
        double off = Lane;
        if (Math.Abs(off) > 0.5 || _beside || _start) target = Math.Min(target, OffLine(v));
        if (Math.Abs(off) > 0.8) target *= 1 - 0.02 * Math.Min(Math.Abs(off), 4);
        if (Math.Abs(off) > 1.5 && _offGrip < 1) target *= Math.Sqrt(_offGrip);      // the wet part of a drying road
        if (_beside) target *= 0.965 - 0.012 * Clean;
        if (_side != 0) target *= 1 + 0.025 * Math.Max(Push, 0);    // braver than usual while it goes for a place
        if (LetBy && Style.Clean > 0.2 && Math.Abs(Lane) > 1) target *= 0.94;                           // two abreast through a bend needs a margin
        double miss = Math.Abs(Off - Line.Offset[Index] - Lane);
        if (miss > 1.2) target *= 1 - Math.Min(0.06 * (miss - 1.2), 0.25);
        target = Math.Min(target, cap);
        double e = target - v;
        double vy = Math.Abs(Math.Abs(s.AngularVelocityB.Z * v) - Line.BankPull(Index, Off, s.AngularVelocityB.Z)) / (Here * _limits.MuLat * 9.81);      // share of the grip the corner uses
        double free = Math.Sqrt(Math.Max(1 - Math.Min(vy * vy, 1), 0));
        if (e > -0.4)
        {
            u.Throttle = Math.Clamp(0.55 * (e + 0.4) + (v < 4 ? 0.35 : 0.1), 0, 1);
            double slip = 0; foreach (int w0 in Car.DrivenWheels) slip = Math.Max(slip, s.SlipKappa[w0]);
            double most = SlipUse * SlideHere * sp.TyreAt(2).SlipRatioAtPeak * (0.25 + 0.75 * free);
            if (slip > most && v > 1) u.Throttle *= Math.Clamp(1 - (slip - most) / most * 1.6, 0.05, 1);
        }
        else
        {
            double max = 0;
            for (int i = 0; i < 4; i++) max += sp.BrakeTorqueMaxNm[i] / sp.TyreAt(i).RollingRadiusM;
            double need = Math.Min(-e * 5.0, Pace * Here * _limits.MuLong * 9.81 * 1.05);
            u.Brake = Math.Clamp(need * Car.MassKg / Math.Max(max, 1), 0, 1);
            double slip = Math.Max(Math.Max(-s.SlipKappa[0], -s.SlipKappa[1]), Math.Max(-s.SlipKappa[2], -s.SlipKappa[3]));
            double most = SlipUse * SlideHere * sp.Tyre.SlipRatioAtPeak * (0.3 + 0.7 * free);
            if (slip > most) u.Brake *= Math.Clamp(1 - (slip - most) / most * 1.6, 0.1, 1);
        }
        if (cap <= 0.01) { u.Throttle = 0; u.Brake = 1; }
        _shiftWait -= dt;
        if (s.ShiftTimer > 0 || _shiftWait > 0) return;
        var d = sp.Drivetrain;
        double w = s.EngineSpeed, top = sp.Engine.RevLimitRadS, road = v / sp.TyreAt(2).RollingRadiusM;     // road: what the wheels turn when they roll
        if (s.Gear < 1) { u.GearUp = true; _shiftWait = 0.3; }
        else if (w > 0.965 * top && s.Gear < d.GearCount && u.Throttle > 0.2 && road * d.OverallRatio(s.Gear) > MovingShare * top) { u.GearUp = true; _shiftWait = 0.25; }
        else if (s.Gear > 1 && road * d.OverallRatio(s.Gear - 1) < 0.86 * top && w < 0.72 * top) { u.GearDown = true; _shiftWait = 0.18; }
    }
}
