using System;
using System.Collections.Generic;
using System.Linq;
using Mx5.Sim.Tyres;

namespace Mx5.Sim.Race;

/// <summary>Standing water: an oval across the road, deepest in the middle. S = metres round the lap, Off = metres left of the centre line.</summary>
public readonly record struct Puddle(double S, double HalfLengthM, double Off, double HalfWidthM, double DepthM);

/// <summary>
/// Where water stands on a circuit in heavy rain (ADR-070): in the low points of the road, and in smaller ones on its flattest
/// stretches. Always the same for a circuit. Only the height along the road is known, not its crossfall, so the places are
/// worked out, not surveyed; sizes and depths are ASSUMED.
/// </summary>
public sealed class Puddles : IStandingWater
{
    public RaceLine Line { get; }
    public IReadOnlyList<Puddle> All { get; }
    private readonly int[] _at;                                  // puddle beside each lap sample, -1 = none

    public Puddles(RaceLine line)
    {
        Line = line;
        int n = line.Count;
        int W(double m) => Math.Max(1, (int)Math.Round(m / line.StepM));
        var rnd = new Random(n);
        List<Puddle> all = [];
        bool Free(int i, double m) => all.All(p => { double d = Math.Abs(p.S - i * line.StepM); return Math.Min(d, line.LengthM - d) > m; });
        void Add(int i, double halfLength, double halfWidth, double depth, double inwards)
        {
            // Water runs to the inside of a bend; on a straight to either side.
            double bend = line.CentreCurvature[i], side = Math.Abs(bend) > 1.0 / 400 ? Math.Sign(bend) : rnd.Next(2) * 2 - 1;
            double edge = side > 0 ? line.HalfL[i] : line.HalfR[i];
            all.Add(new Puddle(i * line.StepM, halfLength, side * Math.Max(edge - inwards, 0), halfWidth, depth));
        }
        double R(double a, double b) => a + (b - a) * rnd.NextDouble();
        int far = W(60);
        for (int i = 0; i < n; i++)                              // low points
        {
            bool low = true;
            for (int k = -far; k <= far && low; k++) low = line.Z[line.Mod(i + k)] > line.Z[i] || k == 0 || (line.Z[line.Mod(i + k)] == line.Z[i] && k > 0);
            if (low && Free(i, 90)) Add(i, R(9, 15), R(1.4, 2.2), R(0.006, 0.009), R(1.2, 2.4));
        }
        int piece = W(450);
        for (int a = 0; a + piece <= n; a += piece)              // the flattest place of every 450 m
        {
            int best = -1;
            for (int i = a; i < a + piece; i += 5) if (Free(i, 90) && (best < 0 || Math.Abs(line.Climb[i]) < Math.Abs(line.Climb[best]))) best = i;
            if (best >= 0) Add(best, R(4, 9), R(0.8, 1.5), R(0.004, 0.006), R(0.8, 1.8));
        }
        All = [.. all.OrderBy(p => p.S)];
        _at = new int[n];
        Array.Fill(_at, -1);
        for (int p = 0; p < All.Count; p++)
        {
            int c = (int)Math.Round(All[p].S / line.StepM), h = (int)Math.Ceiling(All[p].HalfLengthM / line.StepM) + 1;
            for (int k = -h; k <= h; k++) _at[line.Mod(c + k)] = p;
        }
    }

    /// <summary>Number of the puddle beside lap sample i, or -1.</summary>
    public int Beside(int i) => _at[Line.Mod(i)];

    /// <summary>Metres round the lap from sample i to puddle p's middle, the short way; negative = behind.</summary>
    public double Ahead(int p, int i)
    {
        double d = All[p].S - Line.Mod(i) * Line.StepM;
        return d > Line.LengthM / 2 ? d - Line.LengthM : d < -Line.LengthM / 2 ? d + Line.LengthM : d;
    }

    public double DepthM(double x, double y, ref int hint)
    {
        int i = Line.Nearest(x, y, ref hint), k = _at[i];
        if (k < 0) return 0;
        double dx = x - Line.X[i], dy = y - Line.Y[i], off = dx * Line.Nx[i] + dy * Line.Ny[i];
        if (off > Line.HalfL[i] || off < -Line.HalfR[i]) return 0;
        var p = All[k];
        double s = (dx * Line.Ny[i] - dy * Line.Nx[i] - Ahead(k, i)) / p.HalfLengthM, w = (off - p.Off) / p.HalfWidthM;
        return p.DepthM * Math.Max(1 - s * s - w * w, 0);
    }
}
