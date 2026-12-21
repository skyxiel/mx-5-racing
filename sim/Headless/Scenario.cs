using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text.Json;
using Mx5.Sim.Model;

namespace Mx5.Sim.Headless;

/// <summary>
/// A headless scenario (PHYSICS_MODEL §2.7): initial state, control keyframes in ISO signs (held until the next
/// keyframe, zero-order hold per tick), gear events, and test-only loads (ADR-028). JSON, SI units.
/// </summary>
public sealed class Scenario
{
    public string Name { get; init; } = "";
    public string Description { get; init; } = "";
    public int TickRateHz { get; init; } = SimInfo.TickRateHz;
    public int Substeps { get; init; } = SimInfo.SubstepsPerTick;
    public double DurationS { get; init; }
    public double X { get; init; }
    public double Y { get; init; }
    public double YawRad { get; init; }
    public double SpeedMs { get; init; }
    public int Gear { get; init; }
    public double HeightOffsetM { get; init; }
    public bool AutoClutch { get; init; }
    public double? GroundHeightM { get; init; }
    /// <summary>Optional automatic upshift above this engine speed (scenario driver, not car physics). [rad/s]</summary>
    public double? AutoShiftUpRadS { get; init; }
    public bool TelemetryEverySubstep { get; init; }
    /// <summary>Optional road-test check (road_test_reference.md §5), run by <see cref="RoadTestRunner"/>.</summary>
    public RoadTestConfig? RoadTest { get; init; }

    public List<(double T, DriverInputs U)> Controls { get; } = [];
    public List<(double T, int Dir)> GearEvents { get; } = [];
    public List<(double T, TestLoads L)> Loads { get; } = [];

    public static Scenario Load(string path) => Parse(File.ReadAllText(path));

    public static Scenario Parse(string json)
    {
        using var doc = JsonDocument.Parse(json);
        var r = doc.RootElement;
        double D(JsonElement e, string n, double def = 0) => e.TryGetProperty(n, out var v) ? v.GetDouble() : def;
        var init = r.TryGetProperty("initial", out var ini) ? ini : default;
        bool hasInit = init.ValueKind == JsonValueKind.Object;
        var s = new Scenario
        {
            Name = r.TryGetProperty("name", out var nm) ? nm.GetString() ?? "" : "",
            Description = r.TryGetProperty("description", out var de) ? de.GetString() ?? "" : "",
            TickRateHz = r.TryGetProperty("tick_rate_hz", out var tr) ? tr.GetInt32() : SimInfo.TickRateHz,
            Substeps = r.TryGetProperty("substeps", out var ss) ? ss.GetInt32() : SimInfo.SubstepsPerTick,
            DurationS = r.GetProperty("duration_s").GetDouble(),
            X = hasInit ? D(init, "x_m") : 0,
            Y = hasInit ? D(init, "y_m") : 0,
            YawRad = hasInit ? D(init, "yaw_deg") * Units.DegToRad : 0,
            SpeedMs = hasInit ? D(init, "speed_ms") : 0,
            Gear = hasInit && init.TryGetProperty("gear", out var g) ? g.GetInt32() : 0,
            HeightOffsetM = hasInit ? D(init, "height_offset_m") : 0,
            AutoClutch = r.TryGetProperty("auto_clutch", out var ac) && ac.GetBoolean(),
            GroundHeightM = r.TryGetProperty("ground_height_m", out var gh) ? gh.GetDouble() : null,
            AutoShiftUpRadS = r.TryGetProperty("auto_shift_up_rpm", out var asu) ? asu.GetDouble() * Units.RpmToRadS : null,
            TelemetryEverySubstep = r.TryGetProperty("telemetry_every_substep", out var tes) && tes.GetBoolean(),
            RoadTest = RoadTestConfig.Parse(r),
        };
        if (r.TryGetProperty("controls", out var cs))
            foreach (var c in cs.EnumerateArray())
                s.Controls.Add((c.GetProperty("t").GetDouble(), new DriverInputs
                {
                    SteerCmd = D(c, "steer_cmd"), Throttle = D(c, "throttle"), Brake = D(c, "brake"), Clutch = D(c, "clutch"),
                }));
        if (r.TryGetProperty("gear_events", out var ge))
            foreach (var e in ge.EnumerateArray())
            {
                string dir = e.GetProperty("shift").GetString() ?? "";
                s.GearEvents.Add((e.GetProperty("t").GetDouble(), dir == "up" ? 1 : dir == "down" ? -1 : throw new FormatException($"shift must be up/down, got '{dir}'")));
            }
        if (r.TryGetProperty("test_loads", out var tl))
            foreach (var l in tl.EnumerateArray())
            {
                Vec3 V(string n) => l.TryGetProperty(n, out var a) ? new Vec3(a[0].GetDouble(), a[1].GetDouble(), a[2].GetDouble()) : Vec3.Zero;
                s.Loads.Add((l.GetProperty("t").GetDouble(), new TestLoads
                {
                    ForceE = V("force_e_n"), MomentB = V("moment_b_nm"),
                    AnchorEnabled = l.TryGetProperty("anchor", out var an) && an.GetBoolean(),
                }));
            }
        s.Controls.Sort((a, b) => a.T.CompareTo(b.T));
        s.Loads.Sort((a, b) => a.T.CompareTo(b.T));
        return s;
    }

    /// <summary>Keyframe value held at time t (last keyframe with T &lt;= t).</summary>
    public DriverInputs ControlsAt(double t)
    {
        var u = new DriverInputs();
        foreach (var (kt, ku) in Controls) { if (kt <= t + 1e-12) u = ku; else break; }
        return u;
    }

    public TestLoads LoadsAt(double t)
    {
        var l = new TestLoads();
        foreach (var (kt, kl) in Loads) { if (kt <= t + 1e-12) l = kl; else break; }
        return l;
    }

    /// <summary>Gear events whose time falls in [t, t + tick).</summary>
    public int GearEventIn(double t, double tick)
    {
        foreach (var (et, dir) in GearEvents)
            if (et >= t - 1e-12 && et < t + tick - 1e-12) return dir;
        return 0;
    }
}

/// <summary>Runs a scenario through the same <see cref="Vehicle.Tick"/> as the game (§2.7).</summary>
public static class ScenarioRunner
{
    public static Vehicle Run(Scenario sc, Vehicle v, TelemetryWriter? telemetry = null, Action<Vehicle>? perTick = null)
    {
        v.AutoClutch = sc.AutoClutch;
        if (sc.GroundHeightM.HasValue) v.GroundHeightM = sc.GroundHeightM.Value;
        v.Reset(sc.X, sc.Y, sc.YawRad, sc.SpeedMs, sc.Gear, sc.HeightOffsetM);
        long ticks = (long)Math.Round(sc.DurationS * sc.TickRateHz);
        telemetry?.WriteRow(v);
        for (long k = 0; k < ticks; k++)
        {
            double t = k * v.TickDtS;
            var u = sc.ControlsAt(t);
            int ev = sc.GearEventIn(t, v.TickDtS);
            if (sc.AutoShiftUpRadS.HasValue && v.State.ShiftTimer == 0 && v.State.Gear > 0
                && v.State.Gear < v.Spec.Drivetrain.GearCount && v.State.EngineSpeed > sc.AutoShiftUpRadS.Value)
                ev = 1;
            u.GearUp = ev > 0;
            u.GearDown = ev < 0;
            var loads = sc.LoadsAt(t);
            if (telemetry != null && sc.TelemetryEverySubstep)
            {
                for (int n = 0; n < v.SubstepsPerTick; n++)
                {
                    v.StepSubstep(u, loads, n == 0);
                    telemetry.WriteRow(v);
                }
            }
            else
            {
                v.Tick(u, loads);
                telemetry?.WriteRow(v);
            }
            perTick?.Invoke(v);
        }
        return v;
    }
}
