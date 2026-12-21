# Road-test results, PB Stage 1 (CT-1, CT-2, RT-1 … RT-4)

Owner: testing-engineer (with csharp-developer for the scenario code, powertrain-engineer for the launch diagnosis). Run 2026-12-20.
Checks and bounds: `road_test_reference.md` §5. Code: `sim/Headless/RoadTest.cs`, `RoadTestSuite.cs`, `PointMassLaunch.cs`; scenarios `tools/scenarios/{ct1,ct2,rt1_rt3,rt2,rt4}_*.json`; tests `tests/Mx5.Sim.Tests/RoadTestValidationTests.cs`; traces `telemetry/road_test/*.csv`; plot `tools/plot_road_test.py`.

The four things are kept apart: **real car** (magazine figures, road car only), **theory** (M2 point-mass hand calc, independent code, same input numbers as the sim), **sim**, and **unverified** (tyre μ, CdA, shift time, inertias: all ASSUMED).

## 1. Results

Production settings (240 Hz × 8), flat road, ISA air, no wind. "Rollout" = clock starts after 0.3048 m (US magazine convention, ASSUMED). Best of a launch-rpm sweep 2 500 … 6 500 rpm (clutch held at the launch rpm until lock-up) plus the auto-clutch launch; upshift at 7 450 rpm, with 7 000 rpm and "on the limiter" as sensitivity.

| Check | Sim (best) | Reference | Bound (note §5) | Result |
|---|---|---|---|---|
| **CT-1** Cup 0–60 mph (theory check) | 6.50 s (5 500 rpm launch); **6.08 s with rollout**; 0–100 km/h 6.81 s (1 shift: tyre slip puts 7 450 rpm just under 60 mph) | M2, same inputs: 6.38 s at 5 500 rpm; note §4.3: 6.0–6.3 s | sim within ±5 % of M2 at the same launch rpm | **PASS**: +1.5 … +2.0 % at all 9 launch rpms |
| **CT-2** Cup solo top speed | **67.9 m/s (151.9 mph)**, 6th, on the rev limiter | ≤ 65.3 m/s (146 mph drafted, RR-064); M2 same inputs 68.2 m/s (limiter-bound) | ≤ 65.3 m/s and ±2 % of M2 | **FAIL** on the bound (no aero model in the sim, §3); within 0.4 % of M2 |
| **RT-1** road ¼-mile trap | **102.5 mph** (mean over the last 20.1 m) | 94.1–97.0 mph (A1–A10) | ±10 % / ±5 % of the band | **PASS ±10 %**, **FAIL ±5 %** (+5.6 % over 97.0) |
| **RT-3** road ¼-mile ET | **14.56 s with rollout** (14.93 s without) | 14.2–14.5 s | ±10 % / ±5 % | **PASS** both (0.4 % over 14.5) |
| **RT-2** road 0–60 (report only) | **6.47 s with rollout** (6.84 s without); 6.12 s if shifting on the limiter | 5.4–5.9 s | not gated: road tyre μ uncalibrated | REPORT: inside ±10 % only at its edge; outside ±5 % |
| **RT-4** road 60–0 (report only) | 45.4 m (149 ft) | 34.1 m (112 ft, B1) | not gated: tyre μ ASSUMED, no ABS | REPORT: +33 % (front wheels lock: no ABS in the sim) |

Diagnostic only (a test-only drag load, ADR-028, with the Cup's ASSUMED CdA 0.7 m², not car physics): CT-2 64.1 m/s (M2 64.6) → would pass the bound; RT-1 trap 95.95 mph → inside the band; RT-3 14.91 s; 0–60 +0.15 s (Cup) / +0.17 s (road).

![speed vs time](img/road_test_speed_vs_time.png)

### Launch-rpm sweep (0–60 mph, no rollout / with rollout, s)

| Launch | 2 500 | 3 000 | 3 500 | 4 000 | 4 500 | 5 000 | 5 500 | 6 000 | 6 500 | auto-clutch |
|---|---|---|---|---|---|---|---|---|---|---|
| Cup (CT-1) | 7.11 / 6.67 | 6.95 / 6.51 | 6.77 / 6.35 | 6.60 / 6.18 | 6.56 / 6.14 | 6.52 / 6.10 | **6.50 / 6.08** | 6.53 / 6.11 | 6.65 / 6.23 | 7.23 / 6.63 |
| Cup clutch heat [kJ] | 56 | 81 | 109 | 142 | 180 | 223 | 270 | 321 | 378 | 65 |
| Road (RT-2) | **6.84 / 6.47** | 6.84 / 6.47 | 6.85 / 6.49 | 6.85 / 6.48 | 6.84 / 6.48 | 6.84 / 6.48 | 6.87 / 6.50 | 6.86 / 6.49 | 6.85 / 6.49 | 6.98 / 6.49 |

The road car does not care about launch rpm: it is traction-limited, the rear tyres spin past peak slip at any launch. The Cup car does: its 1st gear is engine-limited, and a higher launch rpm keeps the engine nearer peak torque while the clutch slips for longer. Above 4 000 rpm the gain is ≤ 0.1 s, but the clutch dissipates 140–380 kJ. Clutch heating is not modelled, so launches above ~4 000 rpm are optimistic (KL-048).

## 2. Standing-start diagnosis (PB Stage 1: "fix the slow standing start")

Losses removed one at a time, cumulatively, from the T-GAR-12 smoke configuration (0–60 mph, no rollout). Each step also runs through M2 with the same change. The changed specs are in-memory test copies, not proposals (test `StandingStart_TimeLossBreakdown`).

**Road ND2 base** (smoke 7.01 s; magazines 5.4–5.9 s with rollout)

| Step | Sim [s] | Δ sim | M2 [s] | Δ M2 | Sim: shifts / rear slip > 0.15 time |
|---|---|---|---|---|---|
| 0 smoke: auto-clutch, shift 7 000 | 7.014 | | 6.427 | | 2 / 3.11 s |
| 1 test method: best launch (2 500 rpm), shift 7 450 | 6.835 | 0.18 | 5.947 | 0.48 | 2 / 3.42 s |
| 2 shift on the limiter | 6.484 | **0.35** | 5.942 | 0.01 | 1 / 3.39 s |
| 3 shift time → 0 (one 0.35 s shift) | 6.098 | 0.39 | 5.583 | 0.36 | 1 / 3.48 s |
| 4 tyre μ × 3 (no traction limit) | 5.379 | **0.72** | 5.432 | 0.15 | 1 / 0.06 s |
| 5 rotating inertia × 0.2 | 4.874 | 0.51 | 4.784 | 0.65 | |
| 6 driveline η = 1 (from 0.922) | 4.490 | 0.38 | 4.413 | 0.37 | |
| 7 rolling resistance 0 | 4.401 | 0.09 | 4.326 | 0.09 | |
| aero (not in the sim): diagnostic CdA 0.7 | | −0.17 | | | |

**Cup car** (smoke 7.21 s; note §4.3 6.0–6.3 s)

| Step | Sim [s] | Δ sim | M2 [s] | Δ M2 |
|---|---|---|---|---|
| 0 smoke: auto-clutch, shift 7 000 | 7.206 | | 6.457 | |
| 1 test method: best launch (5 500 rpm), shift 7 450 | 6.501 | **0.71** | 6.384 | 0.07 |
| 2 shift on the limiter / 3 shift time → 0 | 6.501 | 0 | 6.384 | 0 |
| 4 tyre μ × 3 | 6.484 | 0.02 | 6.384 | 0 |
| 5 rotating inertia × 0.2 | 6.176 | 0.31 | 6.097 | 0.29 |
| 6 driveline η = 1 | 5.688 | 0.49 | 5.611 | 0.49 |
| 7 rolling resistance 0 | 5.551 | 0.14 | 5.476 | 0.14 |

### Reading: wrong physics vs real

| Item | Road | Cup | Verdict |
|---|---|---|---|
| Test method (auto-clutch launch, 7 000 rpm shifts) | 0.18 s | **0.71 s** | **Not physics.** The auto-clutch (driver aid, `sim_settings.auto_clutch_full_engagement_speed` 4 000 rpm) behaves like a ≈ 2 800 rpm launch. The 7.0 s smoke figure was never a road-test result. |
| 2→3 shift at 59.7 mph (road) | **0.35 s** | – | **Test method.** At 7 450 rpm with the tyre's ≈ 3 % drive slip, 2nd gear ends at 26.7 m/s, just short of 60 mph, so the run takes a third gear. Shifting on the limiter (the note's stated intent) removes it. Real ND2 2nd gear tops out at ≈ 62 mph, so this is marginal for the real car too. |
| Shift time | 0.39 s (one 0.35 s shift) | 0 (no shift) | Real mechanism; the value is ASSUMED for both cars. |
| Traction | **0.72 s** vs M2 0.15 s | 0.02 s | The Cup car is not traction-limited, which confirms the note. The road car's excess 0.57 s comes from full-throttle wheelspin: the rear tyres run at κ 1–4 (sliding, μ_slide = 0.8 μ_peak, ASSUMED) through 1st and early 2nd, and the 1→2 shift comes at ≈ 18 mph instead of 36. The real cause is the **uncalibrated placeholder tyre plus a driver that never feathers the throttle**. A slip-limited driver was tried twice and dropped (§3). |
| Rotating inertia | 0.5–0.65 s | 0.3 s | **Real physics** that the note's §4.3 hand calc left out. In 1st the engine adds m_eq = I_e n² η / r² ≈ 320 kg (road, n = 14.58) and ≈ 105 kg (Cup, n = 8.29), and the wheels ≈ 42 kg. Engine 0.15 kg·m² and wheel 0.96 kg·m² are ASSUMED. |
| Driveline efficiency | 0.38 s | 0.49 s | Real mechanism; η = 0.98² × 0.96 = 0.922 ASSUMED. The note's hand calc used 0.98 × 0.96 = 0.941. |
| Rolling resistance | 0.09 s | 0.14 s | Real, f_r 0.012 ESTIMATED. |
| Aero | would add 0.17 s | would add 0.15 s | Missing from the sim (KL-046): it makes the sim slightly **too fast**, not slow. |

**Conclusion.** No physics or controller bug in the car model was found. The sim matches the independent hand calculation within 2 % (Cup) whenever traction is not involved, and step by step within 0.05 s for shift time, η and rolling resistance on both cars and for inertia on the Cup. The road inertia step differs by 0.14 s (sim 0.51, M2 0.65), because in the sim part of 1st gear is traction-limited, so the inertia matters less there. Traction is the one large difference.
- **Cup:** the "slow standing start" is (a) the auto-clutch driver aid, worth 0.7 s, and (b) real physics the note's §4.3 estimate left out: rotating inertia 0.3 s, against no aero −0.15 s. The best sim launch, **6.08 s with rollout / 6.50 s without**, sits at the top of the note's 6.0–6.3 s once inertia is counted. That is gearing, as the note predicted. Nothing to fix by tuning.
- **Road:** **6.12 s with rollout** when shifting on the limiter (6.47 s at 7 450 rpm), against 5.4–5.9 s. The gap is traction: wheelspin on a placeholder tyre with a non-feathering driver. With μ × 3 the sim gives 5.38 s no rollout, and M2 with the real inputs gives 5.94 s no rollout (≈ 5.6 s with rollout, inside the magazine band). Closing the gap needs a calibrated road tyre (tyre-engineer), not a code change.

## 3. Things found on the way

1. **Low-speed wheel/tyre oscillation while the clutch slips (new, KL-047).** Below about 3 m/s, with the clutch slipping (so the engine inertia is decoupled), the driven wheels' spin oscillates at ≈ 15 Hz between ≈ 0 and 20 rad/s. Once one wheel turned briefly backwards at 2.8 m/s while the lagged slip still gave +2.9 kN of drive. It shows up when the throttle or clutch torque is modulated, which is why the slip-limited driver failed twice. The wheel + tyre-carcass mode (≈ 18 kN·m/rad on ≈ 1 kg·m², relaxation 0.3 m) is almost undamped at low speed. Proposed to tyre-engineer / simulation-engineer; not touched here (tyre model, outside this task).
2. **No aero model** (KL-046): CT-2 fails its only real-car bound, and RT-1 trap is 5.6 % high. With the diagnostic CdA 0.7 load both land inside the bounds. The DB key `aero.drag_area_CdA` (0.7 ASSUMED) exists but CarSpec does not read it.
3. **Clutch heat not modelled** (KL-048): the best Cup launch dissipates 270 kJ in 4.6 s of slip.
4. **Pitch/heave oscillation at launch**: the rear axle load swings by up to about ±15 % (≈ 3 000–4 100 N per wheel) in a few-Hz pitch/heave motion on the road base's placeholder damping (KL-043; read off 0.25 s samples, frequency not measured). This lowers mean traction during wheelspin.
5. **RT-4**: without ABS the fronts lock and the car stops in 45 m against 34 m. That is expected (KL on ABS) and not a tyre finding.

## 4. Proposals (not applied, ADR-019)

| # | To | Proposal |
|---|---|---|
| P-RT-1 | director / architect | Add a drag model reading `aero.drag_area_CdA` and `aero.drag_application_height` (Cup 0.7 ASSUMED; road CdA UNKNOWN: technical-researcher to source). It is the only open item that fails a real-car bound (CT-2) and the 5 % trap check (RT-1). |
| P-RT-2 | tyre-engineer / simulation-engineer | Look at the low-speed wheel/tyre torsional mode with a slipping clutch (§3.1, KL-047) before any launch-control or traction-control work. |
| P-RT-3 | tyre-engineer (road base, ADR-019) | Road tyre μ and sliding ratio are the remaining 0.5 s of RT-2. Calibrate them from tyre data, **not** from the 0–60 time. |
| P-RT-4 | powertrain-engineer / director | The note's shift rule "7 450 rpm" should read "on the limiter". The 50 rpm margin plus tyre slip costs a whole shift in the road 0–60 (0.35 s). Both are reported. |
| P-RT-5 | director (sim setting, not car data) | The game's auto-clutch launches like a ≈ 2 800 rpm hold, which costs the Cup car 0.7 s against a good launch. Raising `auto_clutch_full_engagement_speed` is a driver-aid / game-feel decision. Proposed, not changed. |
| P-RT-6 | technical-researcher | Engine (0.15) and wheel (0.96 kg·m²) inertias are worth 0.3–0.65 s of 0–60. They are now the largest ASSUMED contributors after tyre μ. |
| P-RT-7 | director | Register the clutch-energy figure as a sanity column (no limit known: UNKNOWN). Decide whether the launch sweep should be capped (e.g. at 4 000 rpm, 142 kJ) once a clutch thermal limit is sourced. |

## 5. Not covered

Road test masses ± 10 kg (§2.3 sensitivity); the road FD conflict (2.866 vs 3.58, note §2.3; the base uses 2.866); repeatability across tick rates; SAE J1349 correction; RT checks on the garage's other road tyres.
