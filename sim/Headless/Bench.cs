using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text.Json;
using System.Threading.Tasks;
using Mx5.Sim.Garage;
using Mx5.Sim.Model;
using Mx5.Sim.Parameters;
using Mx5.Sim.Race;
using Mx5.Sim.Road;

namespace Mx5.Sim.Headless;

/// <summary>Settings of the bench (config/sim/bench.json).</summary>
public sealed record BenchConfig(string CircuitCar, string CircuitKart, int Laps, double DriverPace,
    double StepSpeedCar, double StepSpeedKart, double KerbSpeedCar, double KerbSpeedKart,
    double KerbHeightM, double KerbRampM, double KerbTopM, double ResponseG, double SineHz,
    double[] CamberDeg, IReadOnlyList<BenchTarget> Targets)
{
    public static BenchConfig Load(string path)
    {
        using var doc = JsonDocument.Parse(File.ReadAllText(path));
        var r = doc.RootElement;
        double D(string a, string b) => r.GetProperty(a).GetProperty(b).GetDouble();
        double? N(JsonElement e) => e.ValueKind == JsonValueKind.Null ? null : e.GetDouble();
        return new BenchConfig(r.GetProperty("circuit_car").GetString()!, r.GetProperty("circuit_kart").GetString()!,
            r.GetProperty("laps").GetInt32(), r.GetProperty("driver_pace").GetDouble(),
            D("step_speed_ms", "car"), D("step_speed_ms", "kart"), D("kerb_speed_ms", "car"), D("kerb_speed_ms", "kart"),
            D("kerb", "height_m"), D("kerb", "ramp_m"), D("kerb", "top_m"),
            r.GetProperty("response_lateral_g").GetDouble(), r.GetProperty("sine_hz").GetDouble(),
            r.GetProperty("camber_deg").EnumerateArray().Select(x => x.GetDouble()).ToArray(),
            r.GetProperty("targets").EnumerateArray().Select(t => new BenchTarget(t.GetProperty("car").GetString()!,
                t.GetProperty("metric").GetString()!, N(t.GetProperty("low")), N(t.GetProperty("high")),
                t.GetProperty("unit").GetString()!, t.GetProperty("source").GetString()!, t.GetProperty("fitted").GetBoolean())).ToList());
    }
}

public sealed record BenchTarget(string Car, string Metric, double? Low, double? High, string Unit, string Source, bool Fitted);

/// <summary>What one car did. Values by metric name (NaN = the car never got there), and the hash of each run's last state:
/// equal hashes mean bit-identical physics.</summary>
public sealed class BenchCar(string id, string title, bool kart)
{
    public string Id { get; } = id;
    public string Title { get; } = title;
    public bool Kart { get; } = kart;
    public Dictionary<string, double> Values { get; } = [];
    public List<(string Run, ulong Hash)> Hashes { get; } = [];
    /// <summary>The same car with each case of its estimated suspension tables.</summary>
    public List<BenchCar> Cases { get; } = [];
}

/// <summary>
/// The measuring bench (roadmap package 2.1): every car of the garage, as it comes, through the same tests on a flat dry
/// reference surface, and three laps. The drivers here are test drivers, not car physics. Same build, same result.
/// </summary>
public static class Bench
{
    public const double Mph = 0.44704;

    public static int PhysicsVersion(string? start = null)
    {
        using var doc = JsonDocument.Parse(File.ReadAllText(ParameterDatabase.FindRepoFile("config/sim/physics_version.json", start)));
        return doc.RootElement.GetProperty("physics_version").GetInt32();
    }

    public static List<BenchCar> Run(string? start = null, IReadOnlyCollection<string>? only = null)
    {
        var cfg = BenchConfig.Load(ParameterDatabase.FindRepoFile("config/sim/bench.json", start));
        var settings = SimSettings.LoadDefault(start);
        var garage = GarageService.LoadDefault(start);
        var root = Path.GetDirectoryName(Path.GetDirectoryName(Path.GetDirectoryName(ParameterDatabase.FindRepoFile("config/sim/bench.json", start))))!;
        // Cars that borrow another car's numbers and have only their sizes of their own (ADR-155, ADR-156) say nothing new; they run when named.
        var bases = garage.Bases.Where(b => only is null || only.Count == 0 ? b.DefinitionVersion != "sizes only" : only.Contains(b.Id)).ToList();
        var cars = new BenchCar[bases.Count];
        Parallel.For(0, bases.Count, i =>
        {
            var spec = RoadTestSuite.SpecFor(bases[i].Id, start);
            var car = new BenchCar(bases[i].Id, bases[i].Title, spec.Drivetrain.CentrifugalClutch);
            Acceleration(car, spec, settings);
            Skidpad(car, spec, settings);
            Braking(car, spec, settings);
            var cmd = StepSteer(car, spec, settings, cfg);
            SineSteer(car, spec, settings, cfg, cmd);
            Kerb(car, spec, settings, cfg);
            Camber(car, spec, settings, cfg);
            BrakeInTurn(car, spec, settings, cfg);
            CoastDown(car, spec, settings);
            string circuit = Path.Combine(root, car.Kart ? cfg.CircuitKart : cfg.CircuitCar);
            Laps(car, spec, settings, cfg, circuit);
            SuspensionCases(car, spec, settings, cfg, circuit);
            cars[i] = car;
        });
        return [.. cars];
    }

    private static double Speed(Vehicle v) => v.State.VelocityE.Length;

    private static Vehicle Rolling(CarSpec spec, SimSettings settings, double speed, IGround? ground = null)
    {
        var v = new Vehicle(spec, settings) { AutoClutch = true };
        if (ground != null) v.Ground = ground;
        v.Reset(0, 0, 0, speed, speed > 0 ? TyreManoeuvres.GearFor(spec, speed) : 1);
        return v;
    }

    /// <summary>Throttle that holds a speed (PI), with a little brake when far too fast.</summary>
    private sealed class Hold(double target)
    {
        private double _sum;
        public DriverInputs Input(Vehicle v, double steer)
        {
            double e = target - Speed(v);
            _sum = Math.Clamp(_sum + e * v.TickDtS, -3, 3);
            return new DriverInputs { SteerCmd = steer, Throttle = Math.Clamp(0.15 + 0.6 * e + 0.3 * _sum, 0, 1), Brake = e < -1 ? Math.Min(0.3, -0.1 * e) : 0 };
        }
    }

    // ------------------------------------------------------------------ straight line

    private static void Acceleration(BenchCar car, CarSpec spec, SimSettings settings)
    {
        double limit = spec.Engine.RevLimitRadS * Units.RadSToRpm;
        var levels = car.Kart ? new[] { 30 * Mph, 45 * Mph } : [60 * Mph, 100 * Mph];
        var inv = CultureInfo.InvariantCulture;
        string Sweep() => car.Kart ? "" : string.Join(",", new[] { 0.35, 0.42, 0.5, 0.58, 0.66, 0.74 }.Select(f => (f * limit).ToString("F0", inv)));
        var sc = Scenario.Parse($$$"""
            {"name":"bench_launch","duration_s":120,"initial":{"gear":1},
             "road_test":{"base":"{{{car.Id}}}","launch_sweep_rpm":[{{{Sweep()}}}],"include_auto_clutch_launch":true,"shift_up_rpm":{{{(limit - 100).ToString("F0", inv)}}},
               "end_conditions":{"steady_accel_ms2":0.05,"steady_hold_s":5},
               "report":{"t_to_speed_ms":[],"rollout_m":0.3048},"best_by":"t_speed:{{{levels[0].ToString("R", inv)}}}"}}
            """);
        var res = RoadTestSuite.Run(sc, spec, settings);
        var r = res.Best;
        car.Values["to_low_s"] = r.TimeToSpeed(levels[0]);
        car.Values["to_high_s"] = r.TimeToSpeed(levels[1]);
        car.Values["top_speed_mph"] = r.Samples.Max(s => s.V) / Mph;
        if (!car.Kart)
        {
            car.Values["to_60_rollout_s"] = r.TimeToSpeedWithRollout(60 * Mph, 0.3048);
            car.Values["quarter_rollout_s"] = r.TimeToDistanceWithRollout(402.336, 0.3048);
            car.Values["quarter_trap_mph"] = r.TrapSpeed(402.336, 20.1) / Mph;
        }
        ulong h = 14695981039346656037UL;
        foreach (var s in r.Samples) h = (h ^ (ulong)BitConverter.DoubleToInt64Bits(s.V)) * 1099511628211UL;
        car.Hashes.Add(("acceleration", h));
    }

    private static void Braking(BenchCar car, CarSpec spec, SimSettings settings)
    {
        double v0 = Math.Min(60 * Mph, 0.9 * car.Values["top_speed_mph"] * Mph);
        car.Values["brake_from_mph"] = v0 / Mph;
        double full = TyreManoeuvres.Stop(spec, settings, v0).DistanceM;
        // Without ABS a pedal on the floor locks wheels: also the best of the gentler pedals.
        double best = full, pedal = 1;
        for (int p = 95; p >= 30; p -= 5)
        {
            double d = Stop(spec, settings, v0, p / 100.0, out _);
            if (d < best) { best = d; pedal = p / 100.0; }
        }
        Stop(spec, settings, v0, pedal, out ulong hash);
        car.Values["brake_60_m"] = full;
        car.Values["brake_best_m"] = best;
        car.Values["brake_best_pedal"] = pedal;
        car.Hashes.Add(("braking", hash));
    }

    private static double Stop(CarSpec spec, SimSettings settings, double v0, double pedal, out ulong hash)
    {
        var v = new Vehicle(spec, settings) { AutoClutch = false };
        v.Reset(0, 0, 0, v0, TyreManoeuvres.GearFor(spec, v0));
        double x0 = v.State.PositionE.X;
        for (int k = 0; k < 30 * 240 && v.State.VelocityE.X >= 0.1; k++)
            v.Tick(new DriverInputs { Brake = pedal * Math.Clamp((k + 1) * v.TickDtS / 0.05, 0, 1), Clutch = 1 });
        hash = v.State.Hash();
        // A car that did not stop, or stopped sideways, does not count.
        if (v.State.VelocityE.X >= 0.1 || Math.Abs(v.State.OrientationEB.ToEuler().Yaw) > 0.2) return double.PositiveInfinity;
        return v.State.PositionE.X - x0;
    }

    private static void CoastDown(BenchCar car, CarSpec spec, SimSettings settings)
    {
        double v0 = Math.Min(100 / 3.6, 0.8 * car.Values["top_speed_mph"] * Mph), v1 = v0 / 2;
        var v = new Vehicle(spec, settings) { AutoClutch = false };
        v.Reset(0, 0, 0, v0, 0);
        int k = 0;
        for (; k < 300 * 240 && Speed(v) > v1; k++) v.Tick(default);
        car.Values["coast_from_kmh"] = v0 * 3.6;
        car.Values["coast_s"] = Speed(v) > v1 ? double.NaN : k * v.TickDtS;
        car.Values["coast_m"] = Speed(v) > v1 ? double.NaN : v.State.PositionE.X;
        car.Hashes.Add(("coast down", v.State.Hash()));
    }

    // ------------------------------------------------------------------ cornering

    private static void Skidpad(BenchCar car, CarSpec spec, SimSettings settings)
    {
        // Slow: the limit as published tests find it. Quicker ramp: understeer and wheel torque on the way up.
        var slow = TyreManoeuvres.Skidpad(spec, settings, startMs: car.Kart ? 15 : 13, rampMs2: 0.025, maxS: 400);
        var ramp = TyreManoeuvres.Skidpad(spec, settings);
        car.Values["skidpad_g"] = slow.MaxSteadyLatAccelG;
        car.Values["skidpad_ramp_g"] = ramp.MaxSteadyLatAccelG;
        car.Values["understeer_deg_per_g"] = ramp.UndersteerGradientRadPerG * 180 / Math.PI;
        car.Values["rim_torque_04g_nm"] = Math.Abs(ramp.RimTorqueAt04gNm);
        car.Hashes.Add(("skidpad", Fold(slow.Points.Concat(ramp.Points).Select(p => p.LatAccelMs2))));
    }

    private static ulong Fold(IEnumerable<double> values)
    {
        ulong h = 14695981039346656037UL;
        foreach (double d in values) h = (h ^ (ulong)BitConverter.DoubleToInt64Bits(d)) * 1099511628211UL;
        return h;
    }

    private static (double Ay, double Yaw, double RollDeg, List<double> YawTrace, ulong Hash) Step(CarSpec spec, SimSettings settings, double speed, double steer)
    {
        var v = Rolling(spec, settings, speed);
        var hold = new Hold(speed);
        var trace = new List<double>();
        double ay = 0, yaw = 0, roll = 0; int n = 0;
        for (int k = 0; k < 6 * 240; k++)
        {
            // Wheel turned over 0.1 s, one second after the start.
            double c = steer * Math.Clamp((k * v.TickDtS - 1) / 0.1, 0, 1);
            v.Tick(hold.Input(v, c));
            double r = v.State.AngularVelocityB.Z;
            if (k >= 240) trace.Add(r);
            if (k >= 5 * 240) { yaw += r; ay += r * Speed(v); roll += v.State.OrientationEB.ToEuler().Roll; n++; }
        }
        return (ay / n, yaw / n, Math.Abs(roll / n) * 180 / Math.PI, trace, v.State.Hash());
    }

    /// <summary>A quick turn of the wheel to the angle that gives the target cornering force. Returns that steer command.</summary>
    private static double StepSteer(BenchCar car, CarSpec spec, SimSettings settings, BenchConfig cfg)
    {
        double speed = car.Kart ? cfg.StepSpeedKart : cfg.StepSpeedCar, want = cfg.ResponseG * Units.StandardGravity;
        double cmd = Math.Clamp(want * spec.WheelbaseM / (speed * speed) / spec.RoadWheelLockRad, 0.001, 0.9);
        var s = Step(spec, settings, speed, cmd);
        for (int i = 0; i < 6 && Math.Abs(s.Ay - want) > 0.005 * want; i++)
        {
            cmd = Math.Clamp(cmd * Math.Clamp(want / Math.Max(s.Ay, 0.1), 0.5, 2), 0.001, 0.9);
            s = Step(spec, settings, speed, cmd);
        }
        int t90 = s.YawTrace.FindIndex(r => r >= 0.9 * s.Yaw);
        car.Values["step_g"] = s.Ay / Units.StandardGravity;
        car.Values["step_wheel_deg"] = cmd * spec.RoadWheelLockRad * spec.SteeringRatio * 180 / Math.PI;
        car.Values["step_t90_s"] = t90 < 0 ? double.NaN : Math.Max(t90 / 240.0 - 0.05, 0);   // from half the turn of the wheel
        car.Values["step_overshoot_pct"] = Math.Max(s.YawTrace.Max() / s.Yaw - 1, 0) * 100;
        car.Values["step_roll_deg"] = s.RollDeg;
        car.Hashes.Add(("step steer", s.Hash));
        return cmd;
    }

    private static void SineSteer(BenchCar car, CarSpec spec, SimSettings settings, BenchConfig cfg, double cmd)
    {
        double speed = car.Kart ? cfg.StepSpeedKart : cfg.StepSpeedCar, w = 2 * Math.PI * cfg.SineHz;
        var v = Rolling(spec, settings, speed);
        var hold = new Hold(speed);
        double period = 1 / cfg.SineHz, sin = 0, cos = 0, torque = 0; int n = 0;
        for (int k = 0; k < (int)Math.Round((1 + 3 * period) * 240); k++)
        {
            double t = k * v.TickDtS - 1;
            v.Tick(hold.Input(v, t < 0 ? 0 : cmd * Math.Sin(w * t)));
            if (t < period) continue;                          // the first wave settles
            double ay = v.State.AngularVelocityB.Z * Speed(v);
            sin += ay * Math.Sin(w * t); cos += ay * Math.Cos(w * t); n++;
            torque = Math.Max(torque, Math.Abs(v.SteeringWheelTorqueTickMeanNm));
        }
        car.Values["sine_g"] = 2 * Math.Sqrt(sin * sin + cos * cos) / n / Units.StandardGravity;
        car.Values["sine_lag_ms"] = -Math.Atan2(cos, sin) / w * 1000;
        car.Values["sine_torque_nm"] = torque;
        car.Hashes.Add(("sine steer", v.State.Hash()));
    }

    /// <summary>Flat road with one kerb across the left half: up a ramp, along the top, down again.</summary>
    private sealed class KerbGround(double atM, double height, double ramp, double top) : IGround
    {
        public GroundSample Sample(double x, double y, ref int hint)
        {
            double d = x - atM, z = 0, slope = 0;
            if (y > 0 && d > 0 && d < 2 * ramp + top)
            {
                if (d < ramp) { z = height * d / ramp; slope = height / ramp; }
                else if (d < ramp + top) z = height;
                else { z = height * (2 * ramp + top - d) / ramp; slope = -height / ramp; }
            }
            var n = new Vec3(-slope, 0, 1);
            return new GroundSample(z, n * (1 / n.Length), SurfaceId.Road, double.NaN, double.NaN);
        }

        public bool HasDetail(double x, double y, double reachM, int hint) => y > 0 && x > atM - reachM && x < atM + 2 * ramp + top + reachM;
    }

    private static void Kerb(BenchCar car, CarSpec spec, SimSettings settings, BenchConfig cfg)
    {
        double speed = car.Kart ? cfg.KerbSpeedKart : cfg.KerbSpeedCar, at = speed * 1.5;
        var v = Rolling(spec, settings, speed, new KerbGround(at, cfg.KerbHeightM, cfg.KerbRampM, cfg.KerbTopM));
        var hold = new Hold(speed);
        double peak = 0, rest = 0, air = 0, roll = 0;
        for (int k = 0; k < 4 * 240; k++)
        {
            var u = hold.Input(v, 0);
            for (int n = 0; n < v.SubstepsPerTick; n++)
            {
                v.StepSubstep(u, default, n == 0);
                if (v.State.PositionE.X < at - 5) { rest = Math.Max(v.Diag.NormalLoad[0], 1); continue; }
                peak = Math.Max(peak, v.Diag.NormalLoad[0]);
                if (!v.Diag.Contact[0]) air += v.Dt;
            }
            roll = Math.Max(roll, Math.Abs(v.State.OrientationEB.ToEuler().Roll));
        }
        car.Values["kerb_peak_kn"] = peak / 1000;
        car.Values["kerb_peak_x_static"] = peak / rest;
        car.Values["kerb_air_ms"] = air * 1000;
        car.Values["kerb_roll_deg"] = roll * 180 / Math.PI;
        car.Values["kerb_yaw_deg"] = Math.Abs(v.State.OrientationEB.ToEuler().Yaw) * 180 / Math.PI;
        car.Hashes.Add(("kerb", v.State.Hash()));
    }

    private static void Camber(BenchCar car, CarSpec spec, SimSettings settings, BenchConfig cfg)
    {
        var hashes = new List<double>();
        for (int i = 0; i < cfg.CamberDeg.Length; i++)
        {
            double c = cfg.CamberDeg[i] * Math.PI / 180;
            var r = TyreManoeuvres.Skidpad(spec with { StaticCamberRad = [c, c, c, c] }, settings, startMs: car.Kart ? 15 : 13, rampMs2: 0.05, maxS: 250);
            car.Values[$"camber_{i}_g"] = r.MaxSteadyLatAccelG;
            hashes.Add(r.MaxSteadyLatAccelG);
        }
        car.Hashes.Add(("camber sweep", Fold(hashes)));
    }

    /// <summary>Brakes and steering held together from a straight: how far the car has turned. Here the load moves forward and across at once.</summary>
    private static void BrakeInTurn(BenchCar car, CarSpec spec, SimSettings settings, BenchConfig cfg)
    {
        var hashes = new List<double>();
        for (int i = 0; i < BrakeAndSteer.Length; i++)
        {
            var (brake, steer) = BrakeAndSteer[i];
            var v = Rolling(spec, settings, car.Kart ? cfg.KerbSpeedKart : cfg.KerbSpeedCar);
            double turned = 0, last = 0;
            for (int k = 0; k < 360; k++)
            {
                v.Tick(new DriverInputs { Brake = brake, SteerCmd = steer });
                double yaw = v.State.OrientationEB.ToEuler().Yaw;
                turned += Math.IEEERemainder(yaw - last, 2 * Math.PI); last = yaw;
            }
            car.Values[$"brake_turn_{i}_deg"] = turned * 180 / Math.PI;
            hashes.Add(turned);
        }
        car.Hashes.Add(("braking in a turn", Fold(hashes)));
    }

    /// <summary>Pedal and steering command of <see cref="BrakeInTurn"/>.</summary>
    public static readonly (double Brake, double Steer)[] BrakeAndSteer = [(0.3, 0.15), (0.5, 0.15), (0.5, 0.08)];

    /// <summary>The low, middle and high case of an estimated suspension (PHYSICS_MODEL §7.20), to see what the estimate decides. A car comes with one of them.</summary>
    private static void SuspensionCases(BenchCar car, CarSpec spec, SimSettings settings, BenchConfig cfg, string circuit)
    {
        if (spec.Movement is not { } movement) return;
        var names = movement.Cases;
        var all = names.Select(name => new BenchCar(car.Id, $"{car.Title}, {name}", car.Kart)).ToArray();
        Parallel.For(0, all.Length, i =>
        {
            var one = all[i];
            var s = spec with { Movement = movement.As(names[i]) };
            one.Values["roll_centre_front_mm"] = s.Movement.Front.RollCentreM(s.TrackFrontM, LoadedRadius(0), 0) * 1000;
            one.Values["roll_centre_rear_mm"] = s.Movement.Rear.RollCentreM(s.TrackRearM, LoadedRadius(2), 0) * 1000;
            double LoadedRadius(int w) => s.TyreAt(w).UnloadedRadiusM - s.Corners[w].StaticLoadN / s.TyreAt(w).VerticalStiffnessNPerM;
            var ramp = TyreManoeuvres.Skidpad(s, settings);
            one.Values["skidpad_ramp_g"] = ramp.MaxSteadyLatAccelG;
            one.Values["understeer_deg_per_g"] = ramp.UndersteerGradientRadPerG * 180 / Math.PI;
            one.Values["brake_60_m"] = TyreManoeuvres.Stop(s, settings, 60 * Mph).DistanceM;
            var v = Rolling(s, settings, 60 * Mph);
            for (int k = 0; k < 240; k++) v.Tick(new DriverInputs { Brake = 0.25 });
            one.Values["dip_deg"] = v.State.OrientationEB.ToEuler().Pitch * 180 / Math.PI;
            StepSteer(one, s, settings, cfg);
            Laps(one, s, settings, cfg with { Laps = Math.Min(cfg.Laps, 2) }, circuit);
        });
        car.Cases.AddRange(all);
    }

    // ------------------------------------------------------------------ laps

    public static RaceLine LineOf(string csv)
    {
        var rows = File.ReadLines(csv).Where(l => l.Length > 0 && (char.IsDigit(l[0]) || l[0] == '-'))
            .Select(l => l.Split(',').Select(t => double.Parse(t, CultureInfo.InvariantCulture)).ToArray()).ToArray();
        double[] C(int k) => rows.Select(r => r[k]).ToArray();
        return new RaceLine(C(1), C(2), C(3), C(4), C(5), null);
    }

    private static void Laps(BenchCar car, CarSpec spec, SimSettings settings, BenchConfig cfg, string csv)
    {
        var line = LineOf(csv);
        var v = new Vehicle(spec, settings) { AutoClutch = true, Ground = RoadSurface.Load(csv) };
        var field = new RaceField(line, cfg.Laps, SimInfo.TickDtS, 1);
        var entry = new RaceEntry { Name = car.Id, Driver = new RaceDriver(v, line, cfg.DriverPace) };
        field.Entries.Add(entry);
        field.ToGrid();
        int done = 0;
        for (int k = 0; k < 900 * 240 && done < cfg.Laps; k++)
        {
            field.Step();
            if (field.RestartDue) field.Restart();
            if (entry.Laps > done) car.Values[$"lap_{++done}_s"] = entry.LastLapS;
        }
        for (int i = done + 1; i <= cfg.Laps; i++) car.Values[$"lap_{i}_s"] = double.NaN;
        car.Hashes.Add(("laps", v.State.Hash()));
    }
}
