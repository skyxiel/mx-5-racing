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
    public int Index { get; private set; }
    public double Off { get; private set; }
    /// <summary>Speed cap for a formation, a finished race or a yellow flag [m/s].</summary>
    public double Cap { get; set; } = double.PositiveInfinity;
    /// <summary>Metres off the racing line this driver now wants to be, and is.</summary>
    public double Lane { get; private set; }
    public double StuckS { get; private set; }
    /// <summary>Lane being moved to, and the speed the traffic allows (for tests and tuning).</summary>
    public double Want => _want;
    public double CapNow { get; private set; }

    private double[] _plan;
    private CarLimits _limits;
    private double _want, _shiftWait, _lastOff, _prevErr;
    private int _side;                                          // passing: +1 on the left, -1 on the right
    private double _hold;                                       // seconds left of a decision to pass

    public RaceDriver(Vehicle car, RaceLine line, double pace, double grip = 1)
    {
        Car = car; Line = line; Pace = pace;
        _limits = CarLimits.Of(car, grip);
        _plan = line.Plan(_limits, pace);
        Locate(true);
    }

    public CarLimits Limits => _limits;
    public double PlannedSpeed(int i) => _plan[Line.Mod(i)];

    public void SetPace(double pace) { Pace = pace; _plan = Line.Plan(_limits, pace); }

    /// <summary>The road or the tyres changed: plan the lap again for this share of the dry grip on new tyres.</summary>
    public void SetGrip(double grip) { _limits = CarLimits.Of(Car, grip); _plan = Line.Plan(_limits, Pace); }

    /// <summary>After the car was put somewhere.</summary>
    public void Placed()
    {
        Locate(true);
        Lane = _want = Off - Line.Offset[Index];
        _side = 0; _hold = 0; StuckS = 0; _shiftWait = 0;
    }

    private void Locate(bool all)
    {
        var p = Car.State.PositionE;
        int from = all ? 0 : Index - 6, to = all ? Line.Count : Index + 25, best = Index;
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
            HalfLen = halfLen, HalfWid = halfWid, Index = Index, Off = Off, OffRate = Math.Clamp(rate, -5, 5) };
    }

    /// <summary>Once per tick after the car moved: where it now is. Running wide teaches this driver to be slower there next time.</summary>
    public void Look()
    {
        Locate(false);
        bool wide = Off > Line.HalfL[Index] + 0.2 || Off < -Line.HalfR[Index] - 0.2;
        if (wide && !_wide && Math.Abs(Lane) < 0.8)
            for (int d = -(int)(110 / Line.StepM); d < (int)(25 / Line.StepM); d++) _plan[Line.Mod(Index + d)] *= 0.955;
        _wide = wide;
    }

    private bool _wide, _beside;
    private double _lo, _hi;                                    // free strip next to a car alongside, metres left of the centre line

    /// <summary>Controls for this tick. <paramref name="me"/> is this car's row in <paramref name="all"/>.</summary>
    public DriverInputs Drive(Rival[] all, int count, int me, double dt)
    {
        double v = Math.Max(all[me].Speed, 0), cap = Math.Min(Race(all, count, me, v, dt), Cap);
        CapNow = cap;
        // Sideways moves are gradual: a car changes lane at about a tenth of its speed.
        double rate = Math.Clamp(0.09 * v, 0.4, 3.5) * dt;
        Lane += Math.Clamp(_want - Lane, -rate, rate);
        if (_beside)                                            // the racing line may swing over to where another car is: stay out of its strip
            Lane = Math.Clamp(Line.Offset[Index] + Lane, _lo, _hi) - Line.Offset[Index];
        var u = new DriverInputs { SteerCmd = Steer(v, dt) };
        Pedals(ref u, v, cap, dt);
        StuckS = v < 1.5 && Cap > 3 ? StuckS + dt : 0;
        return u;
    }

    /// <summary>Room around other cars. Sets the wanted lane; returns the speed the car in front allows.</summary>
    private double Race(Rival[] all, int count, int me, double v, double dt)
    {
        double step = Line.StepM, cap = double.PositiveInfinity;
        int n = Line.Count;
        double line = Line.Offset[Index], wide = all[me].HalfWid;
        double lo = -Math.Max(Line.HalfR[Index] - RaceLine.MarginM, 0), hi = Math.Max(Line.HalfL[Index] - RaceLine.MarginM, 0);   // free band here, centre-line metres
        double aim = line + (_hold > 0 ? _want : 0);
        _hold = Math.Max(_hold - dt, 0);
        if (_hold <= 0) { _side = 0; aim = line; }
        int front = -1;
        _beside = false;
        double frontGap = double.MaxValue;
        for (int k = 0; k < count; k++)
        {
            if (k == me || all[k].Out) continue;
            ref var r = ref all[k];
            int di = r.Index - Index;
            if (di > n / 2) di -= n; else if (di < -n / 2) di += n;
            double ahead = di * step, both = r.HalfLen + all[me].HalfLen;
            if (ahead > 90 || ahead < -12) continue;
            double side = r.HalfWid + wide + 0.75;
            double off = r.Off + Math.Clamp(r.OffRate * 0.25, -0.8, 0.8);
            if (Math.Abs(ahead) < both + 1.0 + (ahead < 0 ? 0.12 * Math.Max(r.Speed - v, 0) : 0))
            {
                if (ahead > 0.6 * both && Math.Abs(r.Off - Off) < r.HalfWid + wide - 0.1)
                {                                               // nose to tail, not beside
                    if (ahead - both < frontGap) { frontGap = Math.Max(ahead - both, 0); front = k; }
                    continue;
                }
                // beside: that strip of road is taken
                if (r.Off > Off) hi = Math.Min(hi, off - side); else lo = Math.Max(lo, off + side);
                _beside = true;
                // Too close and not clearly ahead: give way a little.
                if (ahead > -0.5 && Math.Abs(r.Off - Off) < side - 0.35) cap = Math.Min(cap, Math.Max(r.Speed - 1.2, 3));
                continue;
            }
            if (ahead <= 0 || ahead - both >= frontGap) continue;
            // In front, and in the strip this car is going to use?
            double myWay = Line.Offset[r.Index] + Lane;
            if (Math.Abs(off - myWay) > side && Math.Abs(r.Off - Off) > side - 0.3) continue;
            frontGap = ahead - both; front = k;
        }
        if (front >= 0)
        {
            ref var r = ref all[front];
            double closing = v - r.Speed, reach = Math.Max(1.6 * Math.Max(v, 5) * 0.25, 5) + Math.Max(closing, 0) * 2.2;
            double faster = PlannedSpeed(Index + (int)(20 / step)) - r.Speed;
            if (frontGap < reach && (closing > 0.3 || faster > 0.8 || r.Speed < 8))
            {
                int j = r.Index;
                double side = r.HalfWid + wide + 0.85;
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
                double leave = 1.4 + GapS * Math.Max(r.Speed, 0) * (_side != 0 ? 0.45 : 1);
                double spare = Math.Max(frontGap - 0.8, 0);
                double brake = 0.75 * Pace * _limits.MuLong * 9.81;
                cap = Math.Min(cap, Math.Min(Math.Max(r.Speed, 0) + (frontGap - leave) * 0.9, Math.Sqrt(r.Speed * r.Speed + 2 * brake * spare)));
                cap = Math.Max(cap, frontGap > 1.5 ? 2.0 : 0);
            }
        }
        if (lo > hi) lo = hi = Math.Clamp((lo + hi) / 2, -Line.HalfR[Index] + RaceLine.MarginM, Line.HalfL[Index] - RaceLine.MarginM);   // three wide: share what is left
        _lo = lo; _hi = hi;
        _want = Math.Clamp(aim, lo, hi) - line;
        return cap;
    }

    private double Steer(double v, double dt)
    {
        var s = Car.State;
        var sp = Car.Spec;
        double look = Math.Clamp(3.0 + 0.32 * v, 4.5, 22);
        int j = Line.Mod(Index + (int)Math.Round(look / Line.StepM));
        double way = Line.Clamp(j, Line.Offset[j] + Lane);
        if (_beside) way = Math.Clamp(way, _lo, _hi);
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
            double want = Math.Clamp(bend * v, -Pace * _limits.MuLat * 9.81 / v * 1.15, Pace * _limits.MuLat * 9.81 / v * 1.15), err = want - yaw;
            steer += 0.10 * err + 0.004 * Math.Clamp((err - _prevErr) / dt, -8, 8);
            _prevErr = err;
            double rear = Math.Atan2(vy - yaw * sp.CgToRearAxleM, v), limit = sp.TyreAt(2).SlipAngleAtPeakRad;
            // No more front slip than the tyre can use.
            double front = Math.Atan2(vy + yaw * sp.CgToFrontAxleM, v), most = 1.05 * sp.Tyre.SlipAngleAtPeakRad;
            steer = Math.Clamp(steer, front - most, front + most);
            // The tail steps out: point the front wheels where the car is going until it comes back.
            steer += (front - steer) * Math.Clamp((Math.Abs(rear) - 0.9 * limit) / (0.7 * limit), 0, 1);
        }
        return Math.Clamp(steer / sp.RoadWheelLockRad, -1, 1);
    }

    private void Pedals(ref DriverInputs u, double v, double cap, double dt)
    {
        var s = Car.State;
        var sp = Car.Spec;
        // Speed to have a moment from now, and the one here. Off the racing line the bend is another one.
        int ahead = Line.Mod(Index + (int)Math.Round(v * 0.12 / Line.StepM));
        double target = Math.Min(_plan[ahead], _plan[Index] + 1.5);
        double tight = Line.Curvature[ahead], off = Lane;
        double own = Math.Abs(tight) > 1e-4 ? Math.Abs(tight / Math.Clamp(1 - tight * off, 0.6, 1.6)) : 0;
        if (own > Math.Abs(tight)) target *= Math.Sqrt(Math.Abs(tight) / own);
        if (Math.Abs(off) > 0.8) target *= 0.985;
        if (_beside) target *= 0.965;                           // two abreast through a bend needs a margin
        double miss = Math.Abs(Off - Line.Offset[Index] - Lane);
        if (miss > 1.2) target *= 1 - Math.Min(0.06 * (miss - 1.2), 0.25);
        target = Math.Min(target, cap);
        double e = target - v;
        double vy = Math.Abs(s.AngularVelocityB.Z * v) / (_limits.MuLat * 9.81);      // share of the grip the corner uses
        double free = Math.Sqrt(Math.Max(1 - Math.Min(vy * vy, 1), 0));
        if (e > -0.4)
        {
            u.Throttle = Math.Clamp(0.55 * (e + 0.4) + (v < 4 ? 0.35 : 0.1), 0, 1);
            double slip = Math.Max(s.SlipKappa[2], s.SlipKappa[3]), most = SlipUse * sp.TyreAt(2).SlipRatioAtPeak * (0.25 + 0.75 * free);
            if (slip > most && v > 1) u.Throttle *= Math.Clamp(1 - (slip - most) / most * 1.6, 0.05, 1);
        }
        else
        {
            double max = 0;
            for (int i = 0; i < 4; i++) max += sp.BrakeTorqueMaxNm[i] / sp.TyreAt(i).RollingRadiusM;
            double need = Math.Min(-e * 5.0, Pace * _limits.MuLong * 9.81 * 1.05);
            u.Brake = Math.Clamp(need * Car.MassKg / Math.Max(max, 1), 0, 1);
            double slip = Math.Max(Math.Max(-s.SlipKappa[0], -s.SlipKappa[1]), Math.Max(-s.SlipKappa[2], -s.SlipKappa[3]));
            double most = SlipUse * sp.Tyre.SlipRatioAtPeak * (0.3 + 0.7 * free);
            if (slip > most) u.Brake *= Math.Clamp(1 - (slip - most) / most * 1.6, 0.1, 1);
        }
        if (cap <= 0.01) { u.Throttle = 0; u.Brake = 1; }
        _shiftWait -= dt;
        if (s.ShiftTimer > 0 || _shiftWait > 0) return;
        var d = sp.Drivetrain;
        double w = s.EngineSpeed, top = sp.Engine.RevLimitRadS;
        if (s.Gear < 1) { u.GearUp = true; _shiftWait = 0.3; }
        else if (w > 0.965 * top && s.Gear < d.GearCount && u.Throttle > 0.2) { u.GearUp = true; _shiftWait = 0.25; }
        else if (s.Gear > 1 && v / sp.TyreAt(2).RollingRadiusM * d.OverallRatio(s.Gear - 1) < 0.86 * top && w < 0.72 * top) { u.GearDown = true; _shiftWait = 0.18; }
    }
}
