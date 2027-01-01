using System;
using System.Collections.Generic;
using System.Linq;
using Mx5.Sim.Model;
using Mx5.Sim.Parameters;

namespace Mx5.Sim.Compare;

/// <summary>
/// What a car did, sampled at a fixed rate: the common form of an iRacing recording and of our own car's test runs, so that
/// both are measured by the same code (<see cref="CarFigures"/>). SI units; + = left and forward. Accelerations are what an
/// accelerometer in the car reads: gravity is included, so a slope does not count as pulling or braking power.
/// </summary>
public sealed class DriveLog
{
    public double Dt { get; private init; }
    public double[] Speed { get; private init; } = [];
    public double[] Rpm { get; private init; } = [];
    public double[] Gear { get; private init; } = [];
    public double[] Throttle { get; private init; } = [];
    public double[] Brake { get; private init; } = [];
    public double[] Steer { get; private init; } = [];          // at the steering wheel [rad]
    public double[] YawRate { get; private init; } = [];
    public double[] LatAccel { get; private init; } = [];
    public double[] LongAccel { get; private init; } = [];
    public double[] Roll { get; private init; } = [];
    public double[] Pitch { get; private init; } = [];
    public double[] SteerTorque { get; private init; } = [];
    /// <summary>False where the car is not driving on the road: pits, grass, garage, or the seam between two recordings.</summary>
    public bool[] Valid { get; private init; } = [];
    /// <summary>Seconds since and until the nearest gear change or gap.</summary>
    public double[] Settled { get; private set; } = [];

    public int Count => Speed.Length;

    public static DriveLog From(IbtFile f)
    {
        var c = f.Channels("Speed", "RPM", "Gear", "Throttle", "Brake", "SteeringWheelAngle", "YawRate", "LatAccel", "LongAccel",
            "Roll", "Pitch", "SteeringWheelTorque", "IsOnTrack", "OnPitRoad", "PlayerTrackSurface");
        int n = f.Rows;
        // 3 = on the track. Places that iRacing does not mark as a track (a test pad may be one) would leave nothing: then it is not used.
        int onTrack = c[14].Count(x => x == 3), moving = c[0].Count(x => x > 5);
        bool useSurface = onTrack > 0.2 * moving;
        var valid = new bool[n];
        for (int k = 0; k < n; k++)
            valid[k] = c[12][k] != 0 && c[13][k] != 1 && (!useSurface || c[14][k] == 3) && Enumerable.Range(0, 9).All(j => double.IsFinite(c[j][k]));
        // The turning direction is checked rather than trusted: all three must point the same way in an ordinary bend.
        Align(c[5], c[6], c[0], valid);
        Align(c[7], c[6], c[0], valid);
        return new DriveLog
        {
            Dt = 1.0 / f.TickRateHz, Speed = c[0], Rpm = c[1], Gear = c[2], Throttle = c[3], Brake = c[4], Steer = c[5], YawRate = c[6],
            LatAccel = c[7], LongAccel = c[8], Roll = c[9], Pitch = c[10], SteerTorque = c[11], Valid = valid,
        }.Finish();
    }

    private static void Align(double[] x, double[] yaw, double[] speed, bool[] valid)
    {
        double sum = 0;
        for (int k = 0; k < x.Length; k++) if (valid[k] && speed[k] > 5) sum += x[k] * yaw[k];
        if (sum < 0) for (int k = 0; k < x.Length; k++) x[k] = -x[k];
    }

    /// <summary>Several drives one after another, with a gap in between.</summary>
    public static DriveLog Join(IReadOnlyList<DriveLog> logs)
    {
        if (logs.Count == 1) return logs[0];
        if (logs.Any(l => Math.Abs(l.Dt - logs[0].Dt) > 1e-9)) throw new FormatException("The recordings have different sample rates. Compare them one at a time.");
        double[] J(Func<DriveLog, double[]> get) => logs.SelectMany(l => get(l).Append(0.0)).ToArray();
        return new DriveLog
        {
            Dt = logs[0].Dt, Speed = J(l => l.Speed), Rpm = J(l => l.Rpm), Gear = J(l => l.Gear), Throttle = J(l => l.Throttle), Brake = J(l => l.Brake),
            Steer = J(l => l.Steer), YawRate = J(l => l.YawRate), LatAccel = J(l => l.LatAccel), LongAccel = J(l => l.LongAccel),
            Roll = J(l => l.Roll), Pitch = J(l => l.Pitch), SteerTorque = J(l => l.SteerTorque), Valid = logs.SelectMany(l => l.Valid.Append(false)).ToArray(),
        }.Finish();
    }

    private DriveLog Finish()
    {
        int n = Count;
        Settled = new double[n];
        double since = 0;
        for (int k = 0; k < n; k++) Settled[k] = since = k > 0 && Valid[k] && Gear[k] == Gear[k - 1] ? since + Dt : 0;
        double until = 0;
        for (int k = n - 1; k >= 0; k--)
        {
            until = k < n - 1 && Valid[k] && Gear[k] == Gear[k + 1] ? until + Dt : 0;
            Settled[k] = Math.Min(Settled[k], until);
        }
        return this;
    }

    /// <summary>Centred moving average, without reaching across a gap.</summary>
    public double[] Smooth(double[] x, double seconds)
    {
        int half = Math.Max(0, (int)Math.Round(0.5 * seconds / Dt));
        var sum = new double[Count + 1];
        var bad = new int[Count + 1];
        for (int k = 0; k < Count; k++) { sum[k + 1] = sum[k] + (Valid[k] ? x[k] : 0); bad[k + 1] = bad[k] + (Valid[k] ? 0 : 1); }
        var y = new double[Count];
        for (int k = 0; k < Count; k++)
        {
            int a = k - half, b = k + half + 1;
            y[k] = a < 0 || b > Count || bad[b] > bad[a] ? double.NaN : (sum[b] - sum[a]) / (b - a);
        }
        return y;
    }

    /// <summary>Records our own car while it is driven, in the same form.</summary>
    public sealed class Recorder(double dt = 1.0 / 60)
    {
        private readonly List<double[]> _rows = [];
        private readonly List<bool> _valid = [];
        private double _next;

        /// <summary>A new run starts: what follows is not a continuation of what came before.</summary>
        public void Cut() { _rows.Add(new double[12]); _valid.Add(false); _next = 0; }

        /// <summary>After every tick. The sample is kept when it is due.</summary>
        public void Add(Vehicle v, in DriverInputs u)
        {
            _next -= v.TickDtS;
            if (_next > 1e-9) return;
            _next += dt;
            var s = v.State;
            var body = s.OrientationEB.ToMatrix().Transposed();
            var a = body * (v.Diag.AccelerationE + new Vec3(0, 0, Units.StandardGravity));
            var (_, pitch, roll) = s.OrientationEB.ToEuler();
            _rows.Add([Math.Sqrt(s.VelocityE.X * s.VelocityE.X + s.VelocityE.Y * s.VelocityE.Y), s.EngineSpeed * Units.RadSToRpm, s.Gear, u.Throttle, u.Brake,
                u.SteerCmd * v.Spec.SteeringWheelLockRad, s.AngularVelocityB.Z, a.Y, a.X, roll, pitch, v.SteeringWheelTorqueTickMeanNm]);
            _valid.Add(true);
        }

        public DriveLog Log()
        {
            double[] C(int j) => _rows.Select(r => r[j]).ToArray();
            return new DriveLog
            {
                Dt = dt, Speed = C(0), Rpm = C(1), Gear = C(2), Throttle = C(3), Brake = C(4), Steer = C(5), YawRate = C(6), LatAccel = C(7),
                LongAccel = C(8), Roll = C(9), Pitch = C(10), SteerTorque = C(11), Valid = [.. _valid],
            }.Finish();
        }
    }
}
