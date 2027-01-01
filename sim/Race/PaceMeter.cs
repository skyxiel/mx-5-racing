using System;
using System.Collections.Generic;
using System.Linq;

namespace Mx5.Sim.Race;

/// <summary>
/// Works out the pace of whoever drives a car (ADR-260): the time through each stretch of the lap against what computer drivers of
/// several paces plan for the same car on the same road. Stretches with a mistake, a contact or a yellow flag do not count, and one
/// behind another car counts only when it was quicker than expected.
/// </summary>
public sealed class PaceMeter(RaceDriver driver)
{
    private const double From = 0.50, Step = 0.06;
    private const int Paces = 10;                                // 0.50 to 1.04
    public const int Enough = 5;
    private readonly RaceLine _line = driver.Line;
    private readonly int _parts = Math.Clamp((int)Math.Round(driver.Line.LengthM / 300), 4, 40);
    private readonly double[][] _plans = new double[Paces][];    // seconds from the line to the start of each stretch
    private int _ready;
    private CarLimits _for;
    private int _part = -1;
    private double _t, _held;
    private bool _bad;
    private readonly List<(double[] Plan, double Took)> _kept = [];

    /// <summary>The pace, as in <see cref="RaceDriver.Pace"/>; 0 = not known yet.</summary>
    public double Pace { get; private set; }
    public int Count { get; private set; }

    /// <summary>This stretch does not count. After a jump or a stop the next one is not whole either.</summary>
    public void Spoil(bool jumped = false) { _bad = true; if (jumped) _part = -1; }

    /// <summary>Once per tick. Returns true when <see cref="Pace"/> was worked out anew.</summary>
    public bool Tick(double dt, bool heldUp)
    {
        if (_for != driver.Limits) { _for = driver.Limits; _ready = 0; _part = -1; }
        if (_ready < Paces) { _plans[_ready] = driver.TimesAt(From + Step * _ready, _parts); _ready++; return false; }     // one a tick: each takes a moment
        int now = Math.Min(driver.Index * _parts / _line.Count, _parts - 1);
        _t += dt;
        if (heldUp) _held += dt;
        if (now == _part) return false;
        bool whole = _part >= 0 && now == (_part + 1) % _parts && !_bad, fresh = false;
        if (whole) fresh = Keep([.. _plans.Select(p => p[_part])], _t, _held > 0.4 * _t);
        // The first stretch seen is not whole.
        _bad = _part < 0 || now != (_part + 1) % _parts;
        _part = now; _t = _held = 0;
        return fresh;
    }

    private bool Keep(double[] plan, double took, bool held)
    {
        if (took > 1.6 * At(plan, Pace > 0 ? Pace : From)) return false;         // stopped, spun or lost
        if (held && (Pace <= 0 || took >= At(plan, Pace))) return false;
        _kept.Add((plan, took));
        if (_kept.Count > Math.Clamp(_parts, 10, 20)) _kept.RemoveAt(0);
        Count++;
        if (_kept.Count < Enough) return false;
        double p = Solve(_kept);
        Pace = Solve(_kept.OrderBy(k => k.Took / At(k.Plan, p)).Take(_kept.Count - _kept.Count / 6));   // without the worst few
        return true;
    }

    private static double At(double[] plan, double pace)
    {
        double x = Math.Clamp((pace - From) / Step, 0, Paces - 1.001);
        int i = (int)x;
        return plan[i] + (x - i) * (plan[i + 1] - plan[i]);
    }

    private static double Solve(IEnumerable<(double[] Plan, double Took)> all)
    {
        var sum = new double[Paces];
        double took = 0;
        foreach (var (plan, t) in all) { for (int i = 0; i < Paces; i++) sum[i] += plan[i]; took += t; }
        double lo = From, hi = From + Step * (Paces - 1);
        for (int k = 0; k < 30; k++) { double m = (lo + hi) / 2; if (At(sum, m) > took) lo = m; else hi = m; }
        return (lo + hi) / 2;
    }
}
