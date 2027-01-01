using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading;
using Mx5.Sim.Model;

namespace Mx5.Sim.Race;

/// <summary>
/// The fastest lap the computer finds in a given car (ADR-069). A <see cref="RaceDriver"/> drives lap after lap through the
/// normal pedals and wheel; after each lap every piece of the circuit it got through cleanly is planned a little faster, and a
/// piece where it ran wide or missed its line a little slower. No extra grip or power, and always the same result for the same car.
/// </summary>
public sealed class FastLap
{
    public sealed record Point(double S, double T, double X, double Y, double Z, Quat Q, double Speed, double Throttle, double Brake);

    public double LapS { get; private set; } = double.PositiveInfinity;
    /// <summary>The best lap at 60 points a second, from the start line.</summary>
    public List<Point> Points { get; private set; } = [];
    public List<double> Laps { get; } = [];

    private const double PieceM = 60;

    /// <summary>Instead of a flying lap: from rest at a point of the circuit, for a distance (may be more than a lap). A sprint run (ADR-090).</summary>
    /// <param name="WideM">The car's middle may be this far past the edge of the road.</param>
    /// <param name="RescueS">Above 0, for a rally stage: a car that left the road is put back on it, standing still, for this many seconds, as the player is.</param>
    public sealed record Run(double StartM, double LengthM, double BackM, double WideM = 1.5, double RescueS = 0);

    /// <summary>Times the car was put back on the road in the best run.</summary>
    public int Rescues { get; private set; }

    /// <param name="car">A fresh car on its road, at most half the player's inner steps; it is driven here and thrown away.</param>
    /// <param name="progress">After every lap: laps done, best time so far.</param>
    public static FastLap Find(Vehicle car, RaceLine line, int laps = 14, Action<int, double>? progress = null, CancellationToken stop = default, Run? run = null)
    {
        var found = new FastLap();
        var driver = new RaceDriver(car, line, 0.90) { SlipUse = 1 };
        double dt = 1.0 / SimInfo.TickRateHz;
        int back = Math.Min((int)(400 / line.StepM), line.Count / 3), first = 0, pieces = Math.Max((int)(line.LengthM / PieceM), 8);
        double goalM = run?.LengthM ?? line.LengthM;
        if (run != null) { first = line.Mod((int)Math.Round(run.StartM / line.StepM)); back = (int)Math.Ceiling(run.BackM / line.StepM); }
        var gain = new double[pieces];                           // speed of each piece against the plan
        var step = new double[pieces];
        Array.Fill(gain, 1); Array.Fill(step, 0.03);
        var keep = (double[])gain.Clone();
        double floor = run is { RescueS: > 0 } ? 0.3 : 0.6;      // loose, narrow roads need more care than any circuit
        int Piece(int i) => Math.Min(line.Mod(i) * pieces / line.Count, pieces - 1);
        for (int lap = 0; lap < laps && !stop.IsCancellationRequested; lap++)
        {
            driver.Learn(i => gain[Piece(i)]);
            // A flying start: 400 m before the line, at the speed planned there.
            int from = line.Mod(first - back);
            Place(car, line, from, run == null ? driver.PlannedSpeed(from) : 0);
            driver.Placed();
            var bad = new bool[pieces];
            var points = new List<Point>();
            var self = new Rival[1];
            double t = 0, started = -1, gone = -back * line.StepM; int was = driver.Index, tick = 0;
            bool over = false; var offAt = new List<int>();
            double wide = run?.WideM ?? 1.5, rescue = run?.RescueS ?? 0;
            while (t < 60 + 3 * goalM / 25 && !stop.IsCancellationRequested)
            {
                self[0] = driver.Seen(2, 0.87, dt);
                var u = driver.Drive(self, 1, 0, dt);
                car.Tick(u);
                driver.Look();
                t += dt;
                int d = driver.Index - was;
                if (d > line.Count / 2) d -= line.Count; else if (d < -line.Count / 2) d += line.Count;
                was = driver.Index; gone += d * line.StepM;
                int k = driver.Index;
                double edge = Math.Max(driver.Off - line.HalfL[k], -driver.Off - line.HalfR[k]), miss = Math.Abs(driver.Off - line.Offset[k] - driver.Lane);
                if (edge > -0.55 || miss > 1.6) bad[Piece(k)] = true;
                if (edge > wide)                                                // the car's middle off the road: no lap, or put back a little further on
                {
                    offAt.Add(Piece(k));
                    if (rescue <= 0) { over = true; break; }
                    int to = line.Mod(k + (int)Math.Ceiling(8 / line.StepM));
                    Place(car, line, to, 0);
                    driver.Placed();
                    t += rescue; gone += line.Mod(to - k) * line.StepM; was = driver.Index;
                }
                if (started < 0 && gone >= 0) started = t;
                if (started >= 0 && tick++ % 4 == 0)
                {
                    var p = car.State.PositionE;
                    points.Add(new Point(gone, t - started, p.X, p.Y, p.Z, car.State.OrientationEB, car.State.VelocityE.Length, u.Throttle, u.Brake));
                }
                if (gone >= goalM) break;
            }
            double time = gone >= goalM && started >= 0 ? t - started : double.PositiveInfinity;
            bool clean = !over && double.IsFinite(time);
            found.Laps.Add(clean ? time : double.PositiveInfinity);
            if (clean && time < found.LapS)
            {
                found.LapS = time; found.Rescues = offAt.Count; found.Points = points; keep = (double[])gain.Clone();
            }
            progress?.Invoke(lap + 1, found.LapS);
            if (over)
            {
                Slower(offAt[0]);
                continue;
            }
            // A mistake shows where the car leaves the line; its cause is the speed into that piece and the one before.
            for (int q = 0; q < pieces; q++)
            {
                if (bad[q] || bad[(q + 1) % pieces]) { step[q] *= 0.5; gain[q] = Math.Min(gain[q], keep[q]) - step[q]; }
                else gain[q] += step[q];
                gain[q] = Math.Clamp(gain[q], floor, 1.2);
            }
            foreach (int q in offAt.Distinct()) Slower(q);
        }

        void Slower(int at)
        {
            for (int b = 0; b < 4; b++)                          // it began before the car left the road
            {
                int q = (at - b + pieces) % pieces;
                gain[q] = Math.Max(Math.Min(gain[q], keep[q]) - (b == 3 ? 0.03 : 0.06), floor);
                keep[q] = Math.Min(keep[q], gain[q] + 0.02); step[q] = 0.01;
            }
        }

        return found;
    }

    /// <summary>Puts a car on the racing line at sample i, rolling at this speed in a gear that suits it.</summary>
    public static void Place(Vehicle v, RaceLine line, int i, double speed)
    {
        var (x, y) = line.At(i, line.Offset[i]);
        var (x1, y1) = line.At(line.Mod(i + 2), line.Offset[line.Mod(i + 2)]);
        double yaw = Math.Atan2(y1 - y, x1 - x), back = (v.Spec.CgToFrontAxleM - v.Spec.CgToRearAxleM) / 2;
        int gear = 1;
        while (gear < v.Spec.Drivetrain.GearCount && speed / v.Spec.TyreAt(2).RollingRadiusM * v.Spec.Drivetrain.OverallRatio(gear) > 0.85 * v.Spec.Engine.RevLimitRadS) gear++;
        v.Reset(x - back * Math.Cos(yaw), y - back * Math.Sin(yaw), yaw, speed, gear);
    }
}
