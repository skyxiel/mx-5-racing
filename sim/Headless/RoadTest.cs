using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.Json;
using Mx5.Sim.Model;

namespace Mx5.Sim.Headless;

/// <summary>
/// Road-test check definition (road_test_reference.md §5): the optional "road_test" block of a scenario file.
/// Everything here is the scenario DRIVER (launch technique, shift point, clock conventions), not car physics.
/// </summary>
public sealed class RoadTestConfig
{
    /// <summary>Check id, e.g. "CT-1".</summary>
    public string CheckId { get; init; } = "";
    /// <summary>"cup_2026" (Cup DB + stage-1 test values) or "road_nd2_club" (road base, ADR-033 item 4).</summary>
    public string Base { get; init; } = "cup_2026";
    /// <summary>Launch-rpm sweep (held by clutch slip until the driveline catches up). [rpm]</summary>
    public List<double> LaunchSweepRpm { get; } = [];
    /// <summary>Also run the auto-clutch "no hold" launch (throttle from idle, auto-clutch on).</summary>
    public bool IncludeAutoClutchLaunch { get; init; } = true;
    /// <summary>Time spent before t = 0 holding the launch rpm with the clutch pedal down and the brake on. [s]</summary>
    public double PrelaunchS { get; init; } = 1.5;
    /// <summary>Upshift when engine speed exceeds this. [rpm]</summary>
    public double ShiftUpRpm { get; init; } = 7450;
    /// <summary>Sensitivity shift points, run at the best launch rpm. [rpm]</summary>
    public List<double> ShiftUpRpmSensitivity { get; } = [];
    /// <summary>End: speed reached [m/s], distance reached [m], steady state (|dv/dt| below a for hold time), or duration.</summary>
    public double? EndSpeedMs { get; init; }
    public double? EndDistanceM { get; init; }
    public double? SteadyAccelMs2 { get; init; }
    public double SteadyHoldS { get; init; } = 5;
    public List<double> TimeToSpeedMs { get; } = [];
    public List<double> TimeToDistanceM { get; } = [];
    public double RolloutM { get; init; } = 0.3048;
    public double TrapWindowM { get; init; } = 20.1;
    /// <summary>Braking check (RT-4): pedal step at t = 0 with this ramp time. Null = acceleration run.</summary>
    public double? BrakeRampS { get; init; }
    /// <summary>Which metric the best run is chosen by ("t_speed:26.822", "t_distance:402.336").</summary>
    public string BestBy { get; init; } = "";

    public static RoadTestConfig? Parse(JsonElement root)
    {
        if (!root.TryGetProperty("road_test", out var r)) return null;
        double? N(JsonElement e, string n) => e.TryGetProperty(n, out var v) && v.ValueKind == JsonValueKind.Number ? v.GetDouble() : null;
        var end = r.TryGetProperty("end_conditions", out var en) ? en : default;
        var rep = r.TryGetProperty("report", out var rp) ? rp : default;
        bool hasEnd = end.ValueKind == JsonValueKind.Object, hasRep = rep.ValueKind == JsonValueKind.Object;
        var c = new RoadTestConfig
        {
            CheckId = r.TryGetProperty("check_id", out var id) ? id.GetString() ?? "" : "",
            Base = r.TryGetProperty("base", out var b) ? b.GetString() ?? "cup_2026" : "cup_2026",
            IncludeAutoClutchLaunch = !r.TryGetProperty("include_auto_clutch_launch", out var ia) || ia.GetBoolean(),
            PrelaunchS = N(r, "prelaunch_s") ?? 1.5,
            ShiftUpRpm = N(r, "shift_up_rpm") ?? 7450,
            EndSpeedMs = hasEnd ? N(end, "speed_ms") : null,
            EndDistanceM = hasEnd ? N(end, "distance_m") : null,
            SteadyAccelMs2 = hasEnd ? N(end, "steady_accel_ms2") : null,
            SteadyHoldS = (hasEnd ? N(end, "steady_hold_s") : null) ?? 5,
            RolloutM = (hasRep ? N(rep, "rollout_m") : null) ?? 0.3048,
            TrapWindowM = (hasRep ? N(rep, "trap_window_m") : null) ?? 20.1,
            BrakeRampS = N(r, "brake_ramp_s"),
            BestBy = r.TryGetProperty("best_by", out var bb) ? bb.GetString() ?? "" : "",
        };
        void L(JsonElement e, string n, List<double> into) { if (e.ValueKind == JsonValueKind.Object && e.TryGetProperty(n, out var a)) into.AddRange(a.EnumerateArray().Select(x => x.GetDouble())); }
        L(r, "launch_sweep_rpm", c.LaunchSweepRpm);
        L(r, "shift_up_rpm_sensitivity", c.ShiftUpRpmSensitivity);
        L(rep, "t_to_speed_ms", c.TimeToSpeedMs);
        L(rep, "t_to_distance_m", c.TimeToDistanceM);
        return c;
    }
}

/// <summary>One sample per tick after the tick (t = 0 at clutch release / throttle application / brake application).</summary>
public readonly record struct RoadTestSample(double T, double X, double V, double Rpm, int Gear, bool Shifting, bool ClutchSlipping,
    double FxRear, double FzRear, double SlipRear, bool LimiterCut);

/// <summary>Result of one run: the samples plus the derived road-test figures.</summary>
public sealed class RoadTestRun
{
    public string Label { get; init; } = "";
    /// <summary>Launch hold speed, or null for the auto-clutch launch. [rpm]</summary>
    public double? LaunchRpm { get; init; }
    public double ShiftUpRpm { get; init; }
    public List<RoadTestSample> Samples { get; } = [];
    public bool Stalled { get; set; }
    /// <summary>Heat dissipated in the slipping clutch over the run (tick-sampled ∫|T_cl (ω_e − n ω_m)| dt). Clutch heating is not
    /// modelled, so a launch that dissipates far more than a real clutch tolerates is optimistic. [J]</summary>
    public double ClutchEnergyJ { get; set; }
    public long PivotGuards { get; set; }

    /// <summary>First time a quantity reaches a level (linear interpolation between ticks), NaN if never.</summary>
    private double Cross(Func<RoadTestSample, double> f, double level)
    {
        for (int i = 1; i < Samples.Count; i++)
        {
            double a = f(Samples[i - 1]), b = f(Samples[i]);
            if (a < level && b >= level)
                return Samples[i - 1].T + (level - a) / (b - a) * (Samples[i].T - Samples[i - 1].T);
        }
        return Samples.Count > 0 && f(Samples[0]) >= level ? Samples[0].T : double.NaN;
    }

    public double TimeToSpeed(double v) => Cross(s => s.V, v);
    public double TimeToDistance(double x) => Cross(s => s.X, x);
    /// <summary>Clock starts when the car has moved the rollout distance (1 ft = drag-strip beam).</summary>
    public double RolloutTime(double rolloutM) => TimeToDistance(rolloutM);
    public double TimeToSpeedWithRollout(double v, double rolloutM) => TimeToSpeed(v) - RolloutTime(rolloutM);
    public double TimeToDistanceWithRollout(double x, double rolloutM) => TimeToDistance(x) - RolloutTime(rolloutM);
    /// <summary>Mean speed over the last <paramref name="windowM"/> before <paramref name="x"/>. [m/s]</summary>
    public double TrapSpeed(double x, double windowM) => windowM / (TimeToDistance(x) - TimeToDistance(x - windowM));
    public double SpeedAtDistance(double x)
    {
        for (int i = 1; i < Samples.Count; i++)
            if (Samples[i - 1].X < x && Samples[i].X >= x)
            {
                double w = (x - Samples[i - 1].X) / (Samples[i].X - Samples[i - 1].X);
                return Samples[i - 1].V + w * (Samples[i].V - Samples[i - 1].V);
            }
        return double.NaN;
    }
    public double FinalSpeed => Samples.Count > 0 ? Samples[^1].V : double.NaN;
    public double FinalT => Samples.Count > 0 ? Samples[^1].T : double.NaN;
    public double FinalX => Samples.Count > 0 ? Samples[^1].X : double.NaN;

    /// <summary>Upshifts started before time t.</summary>
    public int ShiftsBefore(double t)
    {
        int n = 0;
        for (int i = 1; i < Samples.Count && Samples[i].T <= t; i++) if (Samples[i].Gear > Samples[i - 1].Gear) n++;
        return n;
    }
    /// <summary>Time with the gear path open for a shift, before t. [s]</summary>
    public double ShiftTimeBefore(double t) => DurationWhere(s => s.Shifting, t);
    /// <summary>Time with the clutch slipping in gear (launch), before t. [s]</summary>
    public double ClutchSlipTimeBefore(double t) => DurationWhere(s => s.ClutchSlipping && !s.Shifting, t);
    /// <summary>Time with mean rear slip ratio above <paramref name="kappa"/>, before t. [s]</summary>
    public double WheelspinTimeBefore(double t, double kappa) => DurationWhere(s => s.SlipRear > kappa, t);
    /// <summary>Time on the rev limiter (combustion cut), before t. [s]</summary>
    public double LimiterTimeBefore(double t) => DurationWhere(s => s.LimiterCut, t);
    private double DurationWhere(Func<RoadTestSample, bool> p, double t)
    {
        double d = 0;
        for (int i = 1; i < Samples.Count && Samples[i].T <= t; i++) if (p(Samples[i])) d += Samples[i].T - Samples[i - 1].T;
        return d;
    }
}

/// <summary>
/// Runs a road-test check through the same <see cref="Vehicle.Tick"/> as the game. The launch driver (ASSUMED, the way
/// magazine testers launch a manual car): engine held at the launch rpm with the clutch pedal down and the brake on, then
/// at t = 0 brake off, full throttle, and the clutch pedal modulated so the clutch transmits the engine torque plus a
/// proportional correction (engine speed stays at the launch rpm) until the gearbox input catches up; then pedal fully up.
/// Upshift when the engine passes the shift rpm. With <c>launchRpm = null</c> the auto-clutch aid launches the car instead.
/// No throttle feathering: a slip-limited driver was tried and dropped (road_test_results.md §3, low-speed wheel oscillation).
/// </summary>
public static class RoadTestRunner
{
    /// <summary>Launch controller gain: clutch torque correction per rad/s of engine overspeed; time constant I_e / k. [N m s/rad]</summary>
    public const double LaunchGainNmSPerRad = 3.0;
    /// <summary>Prelaunch throttle controller gain. [1/(rad/s)]</summary>
    public const double PrelaunchThrottleGain = 0.02;
    /// <param name="extraForce">Optional test-only load (ADR-028), e.g. a diagnostic drag force, from the current state.</param>
    public static RoadTestRun Run(Scenario sc, RoadTestConfig rt, Vehicle v, double? launchRpm, double? shiftUpRpm = null,
        Func<Vehicle, TestLoads>? extraForce = null, double? maxDurationS = null, Action<Vehicle, double>? perTick = null)
    {
        double shiftRpm = shiftUpRpm ?? rt.ShiftUpRpm;
        var run = new RoadTestRun
        {
            Label = launchRpm.HasValue ? $"hold {launchRpm.Value:F0} rpm" : "auto-clutch (no hold)",
            LaunchRpm = launchRpm, ShiftUpRpm = shiftRpm,
        };
        bool brakeRun = rt.BrakeRampS.HasValue;
        v.AutoClutch = brakeRun ? sc.AutoClutch : !launchRpm.HasValue;
        if (sc.GroundHeightM.HasValue) v.GroundHeightM = sc.GroundHeightM.Value;
        v.Reset(sc.X, sc.Y, sc.YawRad, sc.SpeedMs, sc.Gear, sc.HeightOffsetM);
        double x0 = sc.X;
        TestLoads Loads() => extraForce?.Invoke(v) ?? default;

        // Prelaunch: clutch down, brake on, throttle P-control to the launch rpm (not timed).
        if (launchRpm.HasValue && !brakeRun)
        {
            double target = launchRpm.Value * Units.RpmToRadS;
            int n = (int)Math.Round(rt.PrelaunchS * sc.TickRateHz);
            for (int k = 0; k < n; k++)
            {
                double thr = Math.Clamp(0.3 + PrelaunchThrottleGain * (target - v.State.EngineSpeed), 0, 1);
                v.Tick(new DriverInputs { Throttle = thr, Clutch = 1, Brake = 1 }, Loads());
            }
            x0 = v.State.PositionE.X;
        }
        double tStart = v.SimTimeS;
        double maxT = maxDurationS ?? sc.DurationS;
        long ticks = (long)Math.Round(maxT * sc.TickRateHz);
        bool launching = launchRpm.HasValue && !brakeRun;
        double holdRad = (launchRpm ?? 0) * Units.RpmToRadS;
        double steadyFor = 0, vPrev = v.State.VelocityE.X;
        var sp = v.Spec;
                for (long k = 0; k < ticks; k++)
        {
            var s = v.State;
            var u = new DriverInputs();
            if (brakeRun)
            {
                double t = v.SimTimeS - tStart;
                u.Brake = rt.BrakeRampS!.Value <= 0 ? 1 : Math.Clamp((t + v.TickDtS) / rt.BrakeRampS.Value, 0, 1);
                u.Clutch = 1; // ASSUMED: driver declutches for a 60-0 stop (no engine braking, no stall)
            }
            else
            {
                u.Throttle = 1;
                if (launching)
                {
                    double ratio = sp.Drivetrain.OverallRatio(Math.Max(s.Gear, 1));
                    double inputSpeed = ratio * v.DrivenSpeed;
                    if (s.ClutchStuck || inputSpeed >= holdRad - 1.0) launching = false;
                    else
                    {
                        double want = Math.Max(v.Diag.EngineTorque, 0) + LaunchGainNmSPerRad * (s.EngineSpeed - holdRad);
                        u.Clutch = Math.Clamp(1 - want / sp.Drivetrain.ClutchCapacityNm, 0, 1);
                    }
                }
                // Shift point at or above the limiter means "shift when the limiter cuts" (magazine practice, road_test_reference §5).
                bool atShiftPoint = s.EngineSpeed > shiftRpm * Units.RpmToRadS || (shiftRpm * Units.RpmToRadS >= sp.Engine.RevLimitRadS && s.LimiterCut);
                if (s.ShiftTimer == 0 && s.Gear > 0 && s.Gear < sp.Drivetrain.GearCount && atShiftPoint)
                    u.GearUp = true;
            }
            v.Tick(u, Loads());
            perTick?.Invoke(v, v.SimTimeS - tStart);
            s = v.State;
            var d = v.Diag;
            double slip = DrivenSum(v, d.SlipRatio) / v.DrivenWheels.Count;
            bool slipping = !s.ClutchStuck && s.Gear > 0 && s.ShiftTimer == 0 && !s.Stalled;
            if (slipping)
                run.ClutchEnergyJ += Math.Abs(d.ClutchTorque * (s.EngineSpeed - sp.Drivetrain.OverallRatio(s.Gear) * v.DrivenSpeed)) * v.TickDtS;
            run.Samples.Add(new RoadTestSample(v.SimTimeS - tStart, s.PositionE.X - x0, s.VelocityE.X, s.EngineSpeed * Units.RadSToRpm,
                s.Gear, s.ShiftTimer > 0, slipping, DrivenSum(v, d.Fx), DrivenSum(v, d.NormalLoad), slip, s.LimiterCut));
            if (s.Stalled) run.Stalled = true;
            double vx = s.VelocityE.X;
            if (brakeRun && vx < 0.1) break;
            if (rt.EndSpeedMs.HasValue && vx >= rt.EndSpeedMs.Value && (!rt.EndDistanceM.HasValue || s.PositionE.X - x0 >= rt.EndDistanceM.Value)) break;
            if (!rt.EndSpeedMs.HasValue && rt.EndDistanceM.HasValue && s.PositionE.X - x0 >= rt.EndDistanceM.Value) break;
            if (rt.SteadyAccelMs2.HasValue)
            {
                double a = (vx - vPrev) / v.TickDtS;
                steadyFor = Math.Abs(a) < rt.SteadyAccelMs2.Value ? steadyFor + v.TickDtS : 0;
                if (steadyFor >= rt.SteadyHoldS) break;
            }
            vPrev = vx;
        }
        run.PivotGuards = v.State.PivotGuardCount;
        return run;
    }

    private static double DrivenSum(Vehicle v, double[] each)
    {
        double sum = 0;
        foreach (int i in v.DrivenWheels) sum += Nz(each[i]);
        return sum;
    }

    private static double Nz(double x) => double.IsFinite(x) ? x : 0;

    /// <summary>Diagnostic drag (NOT car physics: the sim has no aero model yet, KNOWN_LIMITATIONS): F = -½ ρ CdA v|v| at the CG.</summary>
    public static Func<Vehicle, TestLoads> DiagnosticDrag(double cdaM2, double rhoKgM3 = 1.225) => v =>
    {
        double vx = v.State.VelocityE.X;
        return new TestLoads { ForceE = new Vec3(-0.5 * rhoKgM3 * cdaM2 * vx * Math.Abs(vx), 0, 0) };
    };
}
