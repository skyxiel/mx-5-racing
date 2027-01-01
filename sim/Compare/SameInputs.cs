using System;
using System.Collections.Generic;
using System.Linq;
using Mx5.Sim.Model;
using Mx5.Sim.Parameters;

namespace Mx5.Sim.Compare;

/// <summary>
/// The same hands and feet in both cars: short stretches of a recording that begin straight and settled are driven again by
/// our car with the recorded steering wheel angle, pedals and gears, and the two reactions are compared. Only stretches on
/// flat ground count, because our car drives them on a flat plain.
/// </summary>
public static class SameInputs
{
    public const double Seconds = 4;
    private const double G = Units.StandardGravity;

    /// <param name="Stretches">how many stretches were used</param>
    /// <param name="TurnTheirs">average turning rate, recorded car [deg/s]</param>
    /// <param name="TurnApart">average distance between the two turning rates [deg/s]</param>
    /// <param name="SpeedTheirs">average change of speed over a stretch, recorded car [m/s]</param>
    public sealed record Result(int Stretches, double TurnTheirs, double TurnOurs, double TurnApart, double SpeedTheirs, double SpeedOurs, double SpeedApart);

    public static Result Run(DriveLog log, CarSpec spec, SimSettings settings, int most = 40)
    {
        int n = (int)Math.Round(Seconds / log.Dt);
        var starts = Starts(log, n, spec.Drivetrain.GearCount);
        // Spread over the whole recording.
        var picked = starts.Count <= most ? starts : Enumerable.Range(0, most).Select(i => starts[i * starts.Count / most]).ToList();
        if (picked.Count == 0) return new Result(0, 0, 0, 0, 0, 0, 0);
        var v = new Vehicle(spec, settings);
        double tt = 0, to = 0, ta = 0, st = 0, so = 0, sa = 0; int turning = 0;
        foreach (int at in picked)
        {
            v.AutoClutch = true;
            v.Reset(0, 0, 0, log.Speed[at], (int)log.Gear[at]);
            double theirs = 0, ours = 0, apart = 0; int samples = 0, tick = 0;
            for (int k = at; k < at + n; k++)
            {
                int toTick = (int)Math.Round((k - at + 1) * log.Dt / v.TickDtS);
                for (bool first = true; tick < toTick; tick++, first = false)
                {
                    int want = (int)log.Gear[k];
                    v.Tick(new DriverInputs
                    {
                        SteerCmd = Math.Clamp(log.Steer[k] / spec.SteeringWheelLockRad, -1, 1), Throttle = log.Throttle[k], Brake = log.Brake[k],
                        // Neutral for a moment during a change is not a gear to select.
                        GearUp = first && want > 0 && want > v.State.Gear && v.State.ShiftTimer == 0, GearDown = first && want > 0 && want < v.State.Gear && v.State.ShiftTimer == 0,
                    });
                }
                double a = log.YawRate[k], b = v.State.AngularVelocityB.Z;
                theirs += Math.Abs(a); ours += Math.Abs(b); apart += Math.Abs(a - b); samples++;
            }
            if (theirs / samples > 0.05) { tt += theirs / samples; to += ours / samples; ta += apart / samples; turning++; }
            var ve = v.State.VelocityE;
            double dv = log.Speed[at + n - 1] - log.Speed[at], dw = Math.Sqrt(ve.X * ve.X + ve.Y * ve.Y) - log.Speed[at];
            st += Math.Abs(dv); so += Math.Abs(dw); sa += Math.Abs(dv - dw);
        }
        double deg = Units.RadToDeg / Math.Max(1, turning), m = picked.Count;
        return new Result(picked.Count, tt * deg, to * deg, ta * deg, st / m, so / m, sa / m);
    }

    private static List<int> Starts(DriveLog l, int n, int gears)
    {
        var res = new List<int>();
        for (int k = 0; k + n < l.Count; k++)
        {
            if (!Calm(l, k) || !Flat(l, k, n, gears)) continue;
            res.Add(k);
            k += n / 2;
        }
        return res;
    }

    private static bool Calm(DriveLog l, int k) =>
        l.Valid[k] && l.Speed[k] > 10 && l.Gear[k] >= 1 && l.Settled[k] > 0.1 && Math.Abs(l.Steer[k]) < 0.06 && Math.Abs(l.YawRate[k]) < 0.03 && Math.Abs(l.LatAccel[k]) < 0.06 * G;

    /// <summary>Something happens in it, the car keeps rolling, and the accelerometer agrees with the change of speed, so there is no slope.</summary>
    private static bool Flat(DriveLog l, int at, int n, int gears)
    {
        double sum = 0, work = 0;
        for (int k = at; k < at + n; k++)
        {
            if (!l.Valid[k] || l.Speed[k] < 5 || l.Gear[k] < 0 || l.Gear[k] > gears) return false;
            sum += l.LongAccel[k] * l.Dt;
            work = Math.Max(work, Math.Max(Math.Abs(l.LatAccel[k]), Math.Abs(l.LongAccel[k])));
        }
        return work > 0.2 * G && Math.Abs(sum - (l.Speed[at + n - 1] - l.Speed[at])) < 0.25 * (n * l.Dt);
    }
}
