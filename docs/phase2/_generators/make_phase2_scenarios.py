"""Generates tools/scenarios/kl047_*.json (WP-2) and brk_*.json (WP-3) for the Phase 2 investigations.

Run from the repo root:  python -I docs/phase2/_generators/make_phase2_scenarios.py
Keyframes are held per 240 Hz tick (zero-order hold, Scenario.cs); ramps are written as one keyframe per tick.
All values are test inputs (driver actions), not car parameters.
"""
import json
import os

OUT = os.path.join("tools", "scenarios")
TICK = 1.0 / 240.0


def ramp(t0, t1, key, a, b, other=None):
    """Keyframes for key going linearly a -> b over [t0, t1], one per tick; other = fixed fields."""
    n = max(1, round((t1 - t0) / TICK))
    out = []
    for k in range(n + 1):
        t = t0 + k * (t1 - t0) / n
        kf = {"t": round(t, 6), key: round(a + (b - a) * k / n, 6)}
        if other:
            kf.update(other)
        out.append(kf)
    return out


def write(name, doc):
    doc = {"name": name, **doc}
    with open(os.path.join(OUT, name + ".json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump(doc, f, indent=1)
        f.write("\n")


# ---------------------------------------------------------------- WP-2 KL-047 (P2 §8.2)
write("kl047_start_from_rest", {
    "description": "KL-047 P2 §8.2 'starting from rest': 1st gear, at rest, clutch pedal down, throttle 0.5 from t=0; clutch released linearly 1.0 -> 0 over 1.0-3.0 s, then held. Open loop. Telemetry every substep.",
    "duration_s": 5, "initial": {"speed_ms": 0, "gear": 1}, "telemetry_every_substep": True,
    "controls": [{"t": 0, "throttle": 0.5, "clutch": 1.0}] + ramp(1.0, 3.0, "clutch", 1.0, 0.0, {"throttle": 0.5}),
})
write("kl047_very_low_throttle", {
    "description": "KL-047 'very low throttle': 1st gear at rest, throttle 0 (idle controller only), clutch released 1.0 -> 0 over 0.5-2.5 s (idle creep attempt; the engine stalls under the ASSUMED stall rule, which makes this the stall/torque-removal transient case). Open loop.",
    "duration_s": 6, "initial": {"speed_ms": 0, "gear": 1}, "telemetry_every_substep": True,
    "controls": [{"t": 0, "clutch": 1.0}] + ramp(0.5, 2.5, "clutch", 1.0, 0.0),
})
write("kl047_gentle_acceleration", {
    "description": "KL-047 'gentle acceleration': 1st gear at rest, throttle 0.3, clutch released slowly 1.0 -> 0 over 1.0-4.0 s, then throttle 0.3 held: accelerates gently through 0-5 m/s. Open loop.",
    "duration_s": 8, "initial": {"speed_ms": 0, "gear": 1}, "telemetry_every_substep": True,
    "controls": [{"t": 0, "throttle": 0.3, "clutch": 1.0}] + ramp(1.0, 4.0, "clutch", 1.0, 0.0, {"throttle": 0.3}),
})
write("kl047_coast_neutral", {
    "description": "KL-047 'coasting': neutral at 3.5 m/s, no inputs (rolling resistance only). Open loop.",
    "duration_s": 6, "initial": {"speed_ms": 3.5, "gear": 0}, "telemetry_every_substep": True,
    "controls": [{"t": 0}],
})
write("kl047_coast_in_gear", {
    "description": "KL-047 'coasting in gear': 1st gear at 4.0 m/s, clutch engaged, throttle 0 (engine braking + idle controller); clutch pedal down at 3.0 s to avoid the stall. Open loop.",
    "duration_s": 5, "initial": {"speed_ms": 4.0, "gear": 1}, "telemetry_every_substep": True,
    "controls": [{"t": 0}, {"t": 3.0, "clutch": 1.0}],
})
write("kl047_low_speed_braking", {
    "description": "KL-047 'low-speed braking': neutral at 4.0 m/s, brake pedal ramp 0 -> 0.15 over 0.2 s, held to a stop and 2 s beyond. Open loop.",
    "duration_s": 5, "initial": {"speed_ms": 4.0, "gear": 0}, "telemetry_every_substep": True,
    "controls": ramp(0.0, 0.2, "brake", 0.0, 0.15),
})
write("kl047_gear_engagement", {
    "description": "KL-047 'gear engagement': at rest in neutral, clutch down; upshift to 1st at 0.5 s; throttle 0.1 and clutch released 1.0 -> 0 over 1.0-2.0 s. Open loop.",
    "duration_s": 5, "initial": {"speed_ms": 0, "gear": 0}, "telemetry_every_substep": True,
    "gear_events": [{"t": 0.5, "shift": "up"}],
    "controls": [{"t": 0, "clutch": 1.0}] + ramp(1.0, 2.0, "clutch", 1.0, 0.0, {"throttle": 0.1}),
})
write("kl047_diff_transfer", {
    "description": "KL-047 'differential torque transfer': 1st gear at 2.0 m/s, clutch engaged, steer ramp to full lock over 0.5 s, throttle 0.2: inner/outer rear speeds differ, the LSD transfers torque. Open loop.",
    "duration_s": 6, "initial": {"speed_ms": 2.0, "gear": 1}, "telemetry_every_substep": True,
    "controls": ramp(0.0, 0.5, "steer_cmd", 0.0, 1.0, {"throttle": 0.2}),
})
write("kl047_near_zero_breakaway", {
    "description": "KL-047 'near-zero wheel speed': 1st gear at rest, brake 0.1 held, throttle 0.3; clutch pedal 1.0 -> 0.55 over 0.5-4.5 s so the slipping-clutch torque grows until the brakes break away and the car creeps. Open loop.",
    "duration_s": 6, "initial": {"speed_ms": 0, "gear": 1}, "telemetry_every_substep": True,
    "controls": [{"t": 0, "brake": 0.1, "throttle": 0.3, "clutch": 1.0}] + ramp(0.5, 4.5, "clutch", 1.0, 0.55, {"brake": 0.1, "throttle": 0.3}),
})
write("kl047_clutch_slip_constant", {
    "description": "KL-047 core condition, open loop: 1st gear rolling at 2.0 m/s, throttle 1 (engine runs above the gearbox), clutch pedal held at 0.8 from t=0 -> constant slipping torque 61 N m. Passes through 2.5-5 m/s. Open loop.",
    "duration_s": 4, "initial": {"speed_ms": 2.0, "gear": 1}, "telemetry_every_substep": True,
    "controls": [{"t": 0, "throttle": 1.0, "clutch": 0.8}],
})
write("kl047_feather_driver", {
    "description": "KL-047 closed-loop case (hypothesis H2): 1st gear rolling at 2.0 m/s; a TEST-ONLY slip-limiting driver (LowSpeedStabilityTests.SlipDriver) sets the clutch torque once per tick from the rear wheel slip velocity: T = feedforward - K (s - s*). Throttle 1. Not car physics. The controls below are overwritten by the driver.",
    "duration_s": 4, "initial": {"speed_ms": 2.0, "gear": 1}, "telemetry_every_substep": True,
    "controls": [{"t": 0, "throttle": 1.0, "clutch": 0.8}],
    "test_driver": {"type": "slip_limiter_clutch", "target_slip_ms": 0.3, "feedforward_clutch_nm": 120,
                     "gain_nm_per_ms": 150, "gain_sweep_nm_per_ms": [0, 30, 75, 150, 300, 600]},
})

# ---------------------------------------------------------------- WP-3 braking (P2 §7.1)
write("brk_60_0_baseline", {
    "description": "WP-3 60-0 mph matrix base case = RT-4 procedure: 26.8224 m/s in 3rd, throttle 0, clutch down, brake pedal 0 -> 1 over 0.05 s at t = 0, held until v < 0.1 m/s. The matrix (BrakingInvestigationTests) varies torque, bias, ramp, timestep, tyre mu/sliding ratio and the test-only ideal-slip limiter around this.",
    "duration_s": 10, "initial": {"speed_ms": 26.8224, "gear": 3}, "telemetry_every_substep": True,
    "controls": [{"t": 0, "clutch": 1.0}] + ramp(0.0, 0.05, "brake", 0.0, 1.0, {"clutch": 1.0}),
    "test_matrix": {"brake_ramp_s": [0.0, 0.05, 0.2], "pedal": [1.0, 0.8, 0.6, 0.5, 0.4],
                    "rear_torque_nm": [670, 1200], "substeps": [8, 16, 32], "sliding_ratio": [0.8, 0.9, 1.0],
                    "ideal_slip_target": [0.06, 0.08, 0.10, 0.12]},
})
write("kl047_throttle_feather_launch", {
    "description": "KL-047 replication (H2/H3): standing start in 1st. Prelaunch 1 s (brake 1, clutch down, throttle P-control to the launch rpm), then the road-test launch clutch law (clutch torque = max(T_e,0) + 3.0 (omega_e - omega_launch), RoadTest.cs) PLUS a TEST-ONLY throttle-feathering slip loop once per tick: throttle = clamp(1 - K (s - s*), 0, 1), s = (R_e Omega_rear - V)/max(V, 1 m/s). Not car physics; controls below are overwritten.",
    "duration_s": 5, "initial": {"speed_ms": 0, "gear": 1}, "telemetry_every_substep": True,
    "controls": [{"t": 0}],
    "test_driver": {"type": "launch_hold_plus_throttle_feather", "prelaunch_s": 1.0, "launch_rpm": 2500, "target_slip": 0.10,
                     "gain_per_unit_slip": 10, "gain_sweep_per_unit_slip": [0, 2, 5, 10, 20, 40]},
})
print("written")
