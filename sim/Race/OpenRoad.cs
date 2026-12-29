using System;
using System.Collections.Generic;

namespace Mx5.Sim.Race;

/// <summary>
/// Lets the computer drive a road from A to B (rally stages, ADR-094). <see cref="RaceLine"/> and <see cref="RaceDriver"/> only know
/// closed circuits, so the road is closed with an imaginary way back from its end to its start. A run stops before it gets there.
/// </summary>
public static class OpenRoad
{
    private const double StraightM = 80;                     // straight on at both ends, so the way back changes nothing on the road itself

    /// <summary>The road as a closed line. The road's sample <paramref name="first"/> gets number 0, those before it the last numbers;
    /// so with first = 0 the road's own samples keep their numbers.</summary>
    public static RaceLine Close(double[] x, double[] y, double[] z, double[] halfLeft, double[] halfRight, int first = 0)
    {
        int n = x.Length;
        double step = 0;
        for (int i = 1; i < n; i++) step += Math.Sqrt((x[i] - x[i - 1]) * (x[i] - x[i - 1]) + (y[i] - y[i - 1]) * (y[i] - y[i - 1]));
        step /= n - 1;
        var (ax, ay) = Heading(x, y, n - 4, n - 1);
        var (bx, by) = Heading(x, y, 0, 3);
        double x0 = x[^1] + ax * StraightM, y0 = y[^1] + ay * StraightM, x1 = x[0] - bx * StraightM, y1 = y[0] - by * StraightM;
        double pull = Math.Max(Math.Sqrt((x1 - x0) * (x1 - x0) + (y1 - y0) * (y1 - y0)), 200);
        // Straight on, a smooth curve round to the start's own direction, straight on.
        var way = new List<(double X, double Y)> { (x[^1], y[^1]), (x0, y0) };
        for (int k = 1; k <= 2000; k++)
        {
            double t = k / 2000.0, t2 = t * t, t3 = t2 * t;
            double h1 = 2 * t3 - 3 * t2 + 1, h2 = t3 - 2 * t2 + t, h3 = 3 * t2 - 2 * t3, h4 = t3 - t2;
            way.Add((h1 * x0 + h2 * pull * ax + h3 * x1 + h4 * pull * bx, h1 * y0 + h2 * pull * ay + h3 * y1 + h4 * pull * by));
        }
        way.Add((x[0], y[0]));
        double length = 0;
        for (int k = 1; k < way.Count; k++) length += Far(way[k - 1], way[k]);
        int extra = (int)Math.Round(length / step) - 1;
        double[] X = Longer(x, extra), Y = Longer(y, extra), Z = Longer(z, extra), L = Longer(halfLeft, extra), R = Longer(halfRight, extra);
        double gone = 0; int at = 1;
        for (int k = 0; k < extra; k++)
        {
            double s = (k + 1) * length / (extra + 1), share = s / length;
            while (at < way.Count - 1 && gone + Far(way[at - 1], way[at]) < s) gone += Far(way[at - 1], way[at++]);
            double f = (s - gone) / Far(way[at - 1], way[at]);
            X[n + k] = way[at - 1].X + f * (way[at].X - way[at - 1].X);
            Y[n + k] = way[at - 1].Y + f * (way[at].Y - way[at - 1].Y);
            Z[n + k] = z[^1] + share * (z[0] - z[^1]);
            L[n + k] = halfLeft[^1]; R[n + k] = halfRight[^1];
        }
        if (first > 0)
            foreach (var v in new[] { X, Y, Z, L, R }) Turn(v, first);
        return new RaceLine(X, Y, Z, L, R);
    }

    private static double Far((double X, double Y) a, (double X, double Y) b) => Math.Sqrt((a.X - b.X) * (a.X - b.X) + (a.Y - b.Y) * (a.Y - b.Y));

    private static (double, double) Heading(double[] x, double[] y, int a, int b)
    {
        double dx = x[b] - x[a], dy = y[b] - y[a], l = Math.Sqrt(dx * dx + dy * dy);
        return (dx / l, dy / l);
    }

    private static void Turn(double[] v, int first)
    {
        double[] head = v[..first];
        Array.Copy(v, first, v, 0, v.Length - first);
        head.CopyTo(v, v.Length - first);
    }

    private static double[] Longer(double[] v, int extra)
    {
        var o = new double[v.Length + extra];
        Array.Copy(v, o, v.Length);
        return o;
    }
}
