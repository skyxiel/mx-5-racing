using System;
using System.Collections.Generic;
using System.Linq;

namespace Mx5.Sim.Compare;

/// <summary>One thing that is measured. Measure gives a value per bin (a speed band, an rpm band); two cars are compared on the bins both have.</summary>
public sealed record Measure(string Id, string Group, string Label, string Unit, int Decimals, string Needs, Func<DriveLog, IReadOnlyDictionary<int, double>> Of);

/// <summary>
/// Turns a <see cref="DriveLog"/> into figures. Written for ordinary driving as well as for set tests, so every figure picks
/// out the moments that show it and is left out when there are too few.
/// </summary>
public static class CarFigures
{
    public const int Gears = 6;
    private const double G = Units.StandardGravity, Wheelbase = 2.31;
    private const int MinSamples = 12;

    public static IReadOnlyList<Measure> All { get; } = Build();

    private static List<Measure> Build()
    {
        var m = new List<Measure> { new("zero_60", "Speed", "0 to 60 mph", "s", 2, "a full-throttle start from standstill", ZeroToSixty) };
        for (int g = 1; g <= Gears; g++)
        {
            int gear = g;
            if (g > 1) m.Add(new($"pull_{g}", "Speed", $"Pull in gear {g}, flat out", "g", 3, $"full throttle in gear {g}", l => Pull(l, gear)));
        }
        m.Add(new("coast", "Speed", "Slowing down off the throttle", "g", 3, "rolling in gear without the pedals", Coast));
        m.Add(new("brake", "Brakes", "Hardest braking", "g", 2, "hard braking in a straight line", Braking));
        m.Add(new("corner", "Cornering", "Most cornering grip", "g", 2, "cornering until the car slides", Cornering));
        m.Add(new("ratio", "Steering", "Steering ratio", ": 1", 1, "steady bends at different speeds", l => One(Steering(l).Ratio)));
        m.Add(new("understeer", "Steering", "Extra steering wheel angle per g", "deg", 1, "steady bends at different speeds", l => One(Steering(l).DegPerG)));
        m.Add(new("torque", "Steering", "Steering weight per g", "N m", 1, "steady bends", l => One(Slope(l, l.SteerTorque, false, 1))));
        m.Add(new("roll", "Body", "Body roll per g", "deg", 2, "bends on flat ground", l => One(Slope(l, l.Roll, false, Units.RadToDeg))));
        m.Add(new("pitch", "Body", "Nose dive and squat per g", "deg", 2, "braking on flat ground", l => One(Slope(l, l.Pitch, true, Units.RadToDeg))));
        for (int g = 1; g <= Gears; g++)
        {
            int gear = g;
            m.Add(new($"gear_{g}", "Gearbox", $"Speed at 7,000 rpm in gear {g}", "mph", 1, $"driving in gear {g}", l => One(Gearing(l, gear))));
        }
        return m;
    }

    private static Dictionary<int, double> One(double v) => double.IsFinite(v) ? new() { [0] = v } : [];

    /// <summary>Collects samples per bin and reduces each bin with enough of them by its quantile q.</summary>
    private static Dictionary<int, double> Bins(IEnumerable<(int Bin, double Value)> samples, double q, int min = MinSamples) =>
        samples.GroupBy(s => s.Bin).Where(b => b.Count() >= min).ToDictionary(b => b.Key, b => Quantile(b.Select(s => s.Value), q));

    private static double Quantile(IEnumerable<double> x, double q)
    {
        var s = x.Order().ToArray();
        return s.Length == 0 ? double.NaN : s[(int)Math.Round(q * (s.Length - 1))];
    }

    private static IEnumerable<int> Where(DriveLog l, Func<int, bool> pick)
    {
        for (int k = 0; k < l.Count; k++) if (l.Valid[k] && pick(k)) yield return k;
    }

    private static int SpeedBand(double ms) => (int)Math.Floor(ms / Units.MphToMs / 10) * 10;

    private static Dictionary<int, double> ZeroToSixty(DriveLog l)
    {
        double best = double.NaN, start = double.NaN;
        for (int k = 1; k < l.Count; k++)
        {
            if (!l.Valid[k]) { start = double.NaN; continue; }
            double v0 = l.Speed[k - 1], v1 = l.Speed[k];
            if (l.Valid[k - 1] && v0 < 0.5 && v1 >= 0.5) start = k - (v1 - 0.5) / (v1 - v0);
            // A lift ends the run, apart from the dip of a gear change.
            if (l.Brake[k] > 0.05 && v1 > 2 || l.Throttle[k] < 0.5 && l.Settled[k] > 0.3 && v1 > 5) start = double.NaN;
            if (double.IsFinite(start) && v1 >= 60 * Units.MphToMs)
            {
                double t = (k - (v1 - 60 * Units.MphToMs) / Math.Max(1e-9, v1 - v0) - start) * l.Dt;
                if (!(t >= best)) best = t;
                start = double.NaN;
            }
        }
        return One(best);
    }

    /// <summary>Full throttle, settled in the gear, straight on: median pull per 300 rpm.</summary>
    private static Dictionary<int, double> Pull(DriveLog l, int gear) =>
        Bins(Where(l, k => l.Gear[k] == gear && l.Throttle[k] > 0.98 && l.Brake[k] < 0.01 && l.Settled[k] > 0.25 && Math.Abs(l.LatAccel[k]) < 0.15 * G && l.Rpm[k] is > 3900 and < 7200)
            .Select(k => ((int)l.Rpm[k] / 300, l.LongAccel[k] / G)), 0.5, 6);

    /// <summary>Both pedals up: median slowing per gear and 500 rpm.</summary>
    private static Dictionary<int, double> Coast(DriveLog l) =>
        Bins(Where(l, k => l.Gear[k] >= 2 && l.Throttle[k] < 0.01 && l.Brake[k] < 0.01 && l.Settled[k] > 0.4 && Math.Abs(l.LatAccel[k]) < 0.15 * G && l.Rpm[k] is > 3000 and < 7200)
            .Select(k => ((int)l.Gear[k] * 100 + (int)l.Rpm[k] / 500, -l.LongAccel[k] / G)), 0.5);

    /// <summary>The best a driver got out of the brakes per 10 mph, smoothed over bumps. Pedal force is left out: one game's 100 % is not the other's.</summary>
    private static Dictionary<int, double> Braking(DriveLog l)
    {
        var a = l.Smooth(l.LongAccel, 0.15);
        return Hard(Where(l, k => l.Brake[k] > 0.3 && Math.Abs(l.LatAccel[k]) < 0.2 * G && l.Speed[k] > 9 && double.IsFinite(a[k])).Select(k => (SpeedBand(l.Speed[k]), -a[k] / G)), 0.9, 8);
    }

    private static Dictionary<int, double> Cornering(DriveLog l)
    {
        var a = l.Smooth(l.LatAccel, 0.5);
        return Hard(Where(l, k => l.Speed[k] > 9 && double.IsFinite(a[k])).Select(k => (SpeedBand(l.Speed[k]), Math.Abs(a[k]) / G)), 0.98, 60);
    }

    /// <summary>Per speed band the value at quantile q, but only for bands in which the car was really pushed: a straight says nothing about grip.</summary>
    private static Dictionary<int, double> Hard(IEnumerable<(int, double)> samples, double q, int min)
    {
        var b = Bins(samples, q, min);
        double top = b.Count > 0 ? b.Values.Max() : 0;
        return b.Where(x => x.Value > 0.5 && x.Value > 0.85 * top).ToDictionary(x => x.Key, x => x.Value);
    }

    /// <summary>
    /// Steady bends: wheel angle = ratio × wheelbase × yaw rate / speed + K × lateral g. The first part is pure geometry, the
    /// second is understeer. Needs bends at clearly different speeds, or the two cannot be told apart.
    /// </summary>
    public static (double Ratio, double DegPerG) Steering(DriveLog l)
    {
        var steer = l.Smooth(l.Steer, 0.25);
        var lat = l.Smooth(l.LatAccel, 0.25);
        var yaw = l.Smooth(l.YawRate, 0.25);
        int h = Math.Max(1, (int)Math.Round(0.25 / l.Dt));
        double s11 = 0, s12 = 0, s22 = 0, b1 = 0, b2 = 0; int n = 0;
        foreach (int k in Where(l, k => k >= h && k + h < l.Count && l.Speed[k] > 6 && l.Settled[k] > 0.2 && Math.Abs(l.LongAccel[k]) < 0.15 * G))
        {
            double ay = lat[k] / G;
            if (!(Math.Abs(ay) is > 0.1 and < 0.5) || !(Math.Abs(steer[k + h] - steer[k - h]) < 0.2) || !(Math.Abs(yaw[k + h] - yaw[k - h]) < 0.08)) continue;
            double x = Wheelbase * yaw[k] / l.Speed[k];
            s11 += x * x; s12 += x * ay; s22 += ay * ay; b1 += x * steer[k]; b2 += ay * steer[k]; n++;
        }
        double det = s11 * s22 - s12 * s12;
        if (n < 120 || det < 0.05 * s11 * s22) return (double.NaN, double.NaN);
        return ((b1 * s22 - b2 * s12) / det, (b2 * s11 - b1 * s12) / det * Units.RadToDeg);
    }

    /// <summary>
    /// Change of x per g, sideways or along the car, from moments on flat ground: there the accelerometer agrees with what
    /// speed and yaw rate say. The size only; each game has its own sign.
    /// </summary>
    private static double Slope(DriveLog l, double[] x, bool along, double scale)
    {
        var a = l.Smooth(along ? l.LongAccel : l.LatAccel, 0.25);
        var y = l.Smooth(x, 0.25);
        int h = Math.Max(1, (int)Math.Round(0.1 / l.Dt));
        double n = 0, sa = 0, sy = 0, saa = 0, say = 0;
        foreach (int k in Where(l, k => k >= h && k + h < l.Count && l.Speed[k] > 6 && double.IsFinite(a[k]) && double.IsFinite(y[k])))
        {
            double seen = along ? (l.Speed[k + h] - l.Speed[k - h]) / (2 * h * l.Dt) : l.Speed[k] * l.YawRate[k];
            double other = along ? l.LatAccel[k] : l.LongAccel[k];
            if (Math.Abs(a[k] - seen) > 0.08 * G || Math.Abs(a[k]) > 0.7 * G || Math.Abs(other) > 0.15 * G) continue;
            n++; sa += a[k] / G; sy += y[k]; saa += a[k] * a[k] / (G * G); say += a[k] * y[k] / G;
        }
        double var = n > 0 ? saa / n - sa * sa / (n * n) : 0;
        return n < 120 || var < 0.01 ? double.NaN : Math.Abs(say / n - sa * sy / (n * n)) / var * scale;
    }

    private static double Gearing(DriveLog l, int gear)
    {
        var r = Where(l, k => l.Gear[k] == gear && l.Brake[k] < 0.01 && l.Settled[k] > 0.3 && l.Speed[k] > 7 && l.Rpm[k] > 2500 && Math.Abs(l.LatAccel[k]) < 0.3 * G && Math.Abs(l.LongAccel[k]) < 0.3 * G)
            .Select(k => l.Speed[k] / l.Rpm[k]).ToArray();
        return r.Length < MinSamples ? double.NaN : Quantile(r, 0.5) * 7000 / Units.MphToMs;
    }
}
