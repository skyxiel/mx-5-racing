using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text;
using Mx5.Sim.Parameters;

namespace Mx5.Sim.Headless;

/// <summary>The bench's tables as Markdown, and their place in docs/VALIDATION_RESULTS.md (between two marker lines;
/// the rest of the document is written by hand and left alone).</summary>
public static class BenchReport
{
    public const string Begin = "<!-- bench:begin (written by `Mx5.Sim.Runner bench --write`; do not edit by hand) -->";
    public const string End = "<!-- bench:end -->";

    public static string Markdown(IReadOnlyList<BenchCar> cars, BenchConfig cfg, int physicsVersion)
    {
        var inv = CultureInfo.InvariantCulture;
        var b = new StringBuilder();
        string N(double d, int places) => double.IsFinite(d) ? d.ToString("F" + places, inv) : "–";
        string V(BenchCar c, string m, int places) => c.Values.TryGetValue(m, out var d) ? N(d, places) : "–";
        void Table(string title, string note, string[] heads, Func<BenchCar, string[]> row, IEnumerable<BenchCar>? which = null)
        {
            b.Append("\n### ").Append(title).Append("\n\n");
            if (note.Length > 0) b.Append(note).Append("\n\n");
            b.Append("| Car | ").Append(string.Join(" | ", heads)).Append(" |\n|---|").Append(string.Concat(Enumerable.Repeat("---|", heads.Length))).Append('\n');
            foreach (var c in which ?? cars) b.Append("| ").Append(c.Title).Append(" | ").Append(string.Join(" | ", row(c))).Append(" |\n");
        }
        var road = cars.Where(c => !c.Kart).ToList();
        var karts = cars.Where(c => c.Kart).ToList();

        b.Append("## Measured by the bench\n\nPhysics version ").Append(physicsVersion.ToString(inv))
            .Append(". Every car as it comes, on a flat, dry reference surface, by the same test drivers. Left out: cars that still drive on another car's numbers (KL-155, KL-156). Settings and targets: `config/sim/bench.json`.\n");

        b.Append("\n### Against published figures\n\n| Car | Quantity | Target | Game | Difference | Source | Fitted |\n|---|---|---|---|---|---|---|\n");
        foreach (var t in cfg.Targets)
        {
            var c = cars.FirstOrDefault(x => x.Id == t.Car);
            if (c is null || !c.Values.TryGetValue(t.Metric, out var d)) continue;
            string target = t.Low is null ? $"at most {N(t.High!.Value, Places(t.Unit))}" : t.Low == t.High ? N(t.Low.Value, Places(t.Unit)) : $"{N(t.Low.Value, Places(t.Unit))} to {N(t.High!.Value, Places(t.Unit))}";
            double over = t.High is { } hi && d > hi ? (d / hi - 1) * 100 : t.Low is { } lo && d < lo ? (d / lo - 1) * 100 : 0;
            string diff = !double.IsFinite(d) ? "–" : Math.Abs(over) < 0.5 ? "inside" : over.ToString("+0;-0", inv) + " %";
            b.Append("| ").Append(c.Title).Append(" | ").Append(Names.GetValueOrDefault(t.Metric, t.Metric)).Append(" | ").Append(target).Append(' ').Append(t.Unit)
                .Append(" | ").Append(N(d, Places(t.Unit))).Append(' ').Append(t.Unit).Append(" | ").Append(diff).Append(" | ").Append(t.Source)
                .Append(" | ").Append(t.Fitted ? "**Yes**" : "No").Append(" |\n");
        }

        Table("Cornering (100 ft radius circle)", "Slow: speed raised very gently, the limit as published tests find it. Quick: the ramp that also gives understeer and wheel torque.",
            ["Slow g", "Quick g", "Understeer °/g", "Wheel torque at 0.4 g, Nm"],
            c => [V(c, "skidpad_g", 3), V(c, "skidpad_ramp_g", 3), V(c, "understeer_deg_per_g", 2), V(c, "rim_torque_04g_nm", 1)]);
        Table("Camber sweep (cornering limit, all four wheels)", "Minus = the tops lean in. Columns equal within 0.003: the car's tyres have no camber numbers yet, and leaning wheels only stand a little further apart.",
            cfg.CamberDeg.Select(d => $"{d.ToString(inv)}°, g").ToArray(), c => cfg.CamberDeg.Select((_, i) => V(c, $"camber_{i}_g", 3)).ToArray());
        var cases = cars.SelectMany(c => c.Cases).ToList();
        if (cases.Count > 0)
            Table("Suspension cases", "The way the wheels move is estimated, with a low, a middle and a high case (PHYSICS_MODEL §7.20). Every car here comes with the middle one. Roll centres are at rest, above the road. Nose dip after a second at a quarter of the brake pedal.",
                ["Roll centre front, mm", "Rear, mm", "Quick g", "Understeer °/g", "Step steer roll °", "Nose dip °", "60–0 mph, m", "Lap 2, s"],
                c => [V(c, "roll_centre_front_mm", 0), V(c, "roll_centre_rear_mm", 0), V(c, "skidpad_ramp_g", 3), V(c, "understeer_deg_per_g", 2), V(c, "step_roll_deg", 2), V(c, "dip_deg", 2), V(c, "brake_60_m", 1), V(c, "lap_2_s", 2)], cases);
        Table("Braking in a turn", $"Brakes and steering held together for 1.5 s, from a straight at {(cfg.KerbSpeedCar / Bench.Mph).ToString("F0", inv)} mph (karts {(cfg.KerbSpeedKart / Bench.Mph).ToString("F0", inv)} mph): how far the car turned.",
            Bench.BrakeAndSteer.Select(x => $"Pedal {x.Brake.ToString(inv)}, {x.Steer.ToString("P0", inv)} of the steering lock, °").ToArray(), c => Bench.BrakeAndSteer.Select((_, i) => V(c, $"brake_turn_{i}_deg", 1)).ToArray());
        Table("Braking to a stop", "From 60 mph, or the speed shown if the car is slower. Full: pedal on the floor. Best: the pedal position that stops shortest.",
            ["From mph", "Full pedal, m", "Best, m", "Best pedal"],
            c => [V(c, "brake_from_mph", 0), V(c, "brake_60_m", 1), V(c, "brake_best_m", 1), V(c, "brake_best_pedal", 2)]);
        Table("Acceleration, cars", "Best of several launches, no rollout unless said.",
            ["0–60 mph, s", "0–100 mph, s", "0–60 with rollout, s", "Quarter mile with rollout, s", "Trap mph", "Top speed mph"],
            c => [V(c, "to_low_s", 2), V(c, "to_high_s", 2), V(c, "to_60_rollout_s", 2), V(c, "quarter_rollout_s", 2), V(c, "quarter_trap_mph", 1), V(c, "top_speed_mph", 1)], road);
        if (karts.Count > 0)
            Table("Acceleration, karts", "", ["0–30 mph, s", "0–45 mph, s", "Top speed mph"],
                c => [V(c, "to_low_s", 2), V(c, "to_high_s", 2), V(c, "top_speed_mph", 1)], karts);
        Table("Coast down in neutral", "From 100 km/h (less for slow cars) to half that speed.", ["From km/h", "Time, s", "Distance, m"],
            c => [V(c, "coast_from_kmh", 0), V(c, "coast_s", 1), V(c, "coast_m", 0)]);
        Table("Step steer", $"The wheel turned in 0.1 s to the angle for {cfg.ResponseG.ToString(inv)} g, at {(cfg.StepSpeedCar / Bench.Mph).ToString("F0", inv)} mph (karts {(cfg.StepSpeedKart / Bench.Mph).ToString("F0", inv)} mph).",
            ["Reached g", "Steering wheel °", "90 % of turn after, s", "Overshoot %", "Roll °"],
            c => [V(c, "step_g", 2), V(c, "step_wheel_deg", 1), V(c, "step_t90_s", 2), V(c, "step_overshoot_pct", 0), V(c, "step_roll_deg", 2)]);
        Table("Slow sine steer", $"The same angle, side to side at {cfg.SineHz.ToString(inv)} Hz.", ["Cornering g", "Car behind the wheel, ms", "Peak wheel torque, Nm"],
            c => [V(c, "sine_g", 2), V(c, "sine_lag_ms", 0), V(c, "sine_torque_nm", 1)]);
        Table("Kerb strike", $"{(cfg.KerbHeightM * 1000).ToString("F0", inv)} mm kerb under the left wheels at {(cfg.KerbSpeedCar / Bench.Mph).ToString("F0", inv)} mph (karts {(cfg.KerbSpeedKart / Bench.Mph).ToString("F0", inv)} mph). The size of the peak rests on estimated tyre stiffness: about 15 % either way (package 2.3). Karts have no wheel mass or tyre spring in the model, so theirs are not to be trusted.",
            ["Peak load, front left, kN", "× standing load", "Off the ground, ms", "Peak roll °", "Turned off line °"],
            c => [V(c, "kerb_peak_kn", 1), V(c, "kerb_peak_x_static", 1), V(c, "kerb_air_ms", 0), V(c, "kerb_roll_deg", 1), V(c, "kerb_yaw_deg", 1)]);
        Table($"{cfg.Laps} laps by the computer driver", $"Cars on `{cfg.CircuitCar}`, karts on `{cfg.CircuitKart}`, from a standing start, driver pace {cfg.DriverPace.ToString(inv)}. Not lap records.",
            Enumerable.Range(1, cfg.Laps).Select(i => $"Lap {i}, s").ToArray(), c => Enumerable.Range(1, cfg.Laps).Select(i => V(c, $"lap_{i}_s", 2)).ToArray());

        var runs = cars.SelectMany(c => c.Hashes.Select(h => h.Run)).Distinct().ToArray();
        Table("Fingerprints", "A short code of each run. The same code means the physics did exactly the same thing (the test for package 2.2).",
            runs, c => runs.Select(r => c.Hashes.Where(h => h.Run == r).Select(h => $"{(uint)(h.Hash ^ (h.Hash >> 32)):x8}").FirstOrDefault() ?? "–").ToArray());
        return b.ToString();
    }

    private static readonly Dictionary<string, string> Names = new()
    {
        ["skidpad_g"] = "Cornering", ["brake_60_m"] = "60 to 0 mph", ["to_60_rollout_s"] = "0 to 60 mph, rollout",
        ["quarter_rollout_s"] = "Quarter mile, rollout", ["quarter_trap_mph"] = "Quarter mile speed", ["top_speed_mph"] = "Top speed",
    };

    private static int Places(string unit) => unit switch { "g" => 2, "s" => 2, "m" => 1, _ => 1 };

    /// <summary>Puts the tables into the document at <paramref name="path"/>, between the marker lines (added at the end if missing).</summary>
    public static void Write(string path, string tables)
    {
        string text = File.Exists(path) ? File.ReadAllText(path).Replace("\r\n", "\n") : "# Validation results\n";
        int a = text.IndexOf(Begin, StringComparison.Ordinal), z = text.IndexOf(End, StringComparison.Ordinal);
        string head = a >= 0 ? text[..a] : text.TrimEnd('\n') + "\n\n";
        string tail = a >= 0 && z >= a ? text[(z + End.Length)..] : "\n";
        File.WriteAllText(path, head + Begin + "\n" + tables + End + tail, new UTF8Encoding(false));
    }
}
