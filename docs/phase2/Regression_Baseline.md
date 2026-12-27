# Stock-car regression baseline (P2 §12 Priority 0, P2 §2.2)

> testing-engineer, 2026-12-20. Values from `dotnet test` run A (21:19, assembly built from the code **before** `mod-build-core`'s 21:23 `Vehicle.cs` edit), the same assembly re-run on its own for the 5 tests that run A missed, and run B (~21:25, 166 tests). Every failing value below was identical in A and B. Environment: Windows 11, .NET 10.0.8, Debug, Ryzen 5 PRO 5650GE, 240 Hz × 8 (dt 1/1920 s). Godot self-test: 111/111.

## 1. Rules
- **Reference vehicle:** `cup_2026` = `config/vehicle/mx5_cup_2026.json` schema 1.2.0 (vehicle definition v1.1), **no components**, default setup (setup id `cup_2026-862585c984b8`).
- "Must not change" means: a Phase 2 change that is not meant to alter stock physics must reproduce these values. Bit-identical ones must match exactly (hash). Measured ones must match to the printed precision.
- A change that **is** meant to alter stock physics (ADR-034 item 3 aero, EBD/ABS, KL-047 fix, unsprung DOF, a tyre calibration) needs a director decision **before** it lands. The new values replace these in a dated section below, with the reason. Never update them silently (P2 final instruction).
- Failing tests are part of the baseline: their current values are recorded so that a change in a failure is visible too.
- **Test count:** 166 in `tests/Mx5.Sim.Tests` at run B. A run reporting fewer tests is invalid (PD-008).
- **Gap:** no code snapshot exists (not a git repo). These numbers describe the stock behaviour, but the code that produced them cannot be recovered. See `Task_Register.md` T-01.

## 2. Identity and determinism (exact)

| Test | Baseline | Must hold |
|---|---|---|
| TModStock1 stock build = `CarSpec.FromDatabase` | 214 CarSpec leaves, 0 differ (Cup and Open); road base 0 differ | exact |
| TModStock2 1000 random builds, then stock | 0 leaves differ; 20 s drive hash **83353F8CDAA60E72** before and after | exact |
| TModStock3 add then remove a component | 0 differ, id unchanged | exact |
| TMig1/TMig2 ADR-033 setup ids and presets | unchanged except the RF roof (accepted, ADR-034 2.4) | exact |
| T-GAR-1 base selection = today's CarSpec | 0 of 164 leaves differ (GarageTests) | exact |
| T-NUM-4 repeatability | 2880 ticks twice: 0 mismatches, final hash **FC9C08F510B7450C**; restore at tick 2000: 0; 120 Hz × 16 vs 240 Hz × 8: 0 (final gear 3, 5.23 m/s) | exact |
| Surface asphalt car run = no surface layer | hash **D919E5D06E1BD8B1**, final v 0.000 m/s | exact |
| Asphalt tyre evaluation = no surface | 720 states bit-identical | exact |
| Godot self-test | 111/111; asphalt runs layer on/off identical: Vale bowl 3 s → (510.9453, −0.160194, −5.704893), custom circuit → (8.319798, −0.500522, 0.173951) | exact |

The hashes change legitimately with any intended physics change; then they are re-baselined by decision.

## 3. Static and modal (stock Cup)

| Quantity | Baseline | Test |
|---|---|---|
| Mass, a/b, h | 1122.64 kg, a 1.1088 m, h 0.45 m (TModMass1 base) | CarSpec |
| Static corner loads | FL/FR 2862.4 N, RL/RR 2642.2 N; ΣF_N 11009.3485 N = mg; front 0.52000 | T-VD-1, T-NUM-7 |
| Heave / pitch modes | 1.8336 / 1.9886 Hz (eigen) | T-VD-2 |
| Roll | K_φ 141 967 N·m/rad, 2.9616 Hz | T-NUM-10 |
| Pitch/roll signs | +2000 N·m about y: θ 9.383e-3 rad, front Δ 11.27 mm; about x: φ 1.408e-2 rad, FR Δ 10.53 mm | T-SIGN-3 |
| Undamped energy | drift 2.33e-7 over 60 s, 0 contact losses | T-VD-7 |
| Drop 0.3 m | max energy rise 0; settles to the static loads | T-NUM-7 |
| Parked flat 60 s | drift 0.0000 mm, max \|v\| 4.3e-17 m/s | T-NUM-9 parked |
| 10 % grade, brakes on / released | creep 0.0000 mm/60 s; a = −0.8241 vs oracle −0.8254 m/s² (−0.15 %) | T-NUM-9 slope |

## 4. Tyre, powertrain, numerics (stock Cup)

| Quantity | Baseline | Test |
|---|---|---|
| Pure-slip peaks at F_N0 2752 N | F_x peak 2752.00 N at κ 0.10000; F_y peak 2752.00 N at tan α 0.10033; sliding 0.8000 | PureSlipPeakSitsAtTarget |
| Force limit | max \|F\|/(μF_N) 1.000000 | T-TY-07 |
| Analytic slope | worst mismatch 5.65e-9 | AnalyticSlope |
| Aligning moment, F_N 2752 N | trail 10.1 mm at 1°, M_z −7.8 N·m at 1° | T-STR-7 tyre |
| Engine | T_WOT 204.73 N·m @4000 rpm; 184.13 @7000 → 181.00 hp; T_ct(7500) −38.56 N·m | EngineCurveAndPower |
| Limiter | max 7510 rpm in neutral, 78 cut events / 3 s | RevLimiter |
| Upshift 2→3 | path open 15 ticks (0.062 s); after engagement 3723 rpm | UpshiftOpensPath |
| Brake stick/slip | stop at 0.048438 s (expected 0.048000), 0 sign flips | T-NUM-12 |
| Launch, auto-clutch, 2 s | 0 alternating runs; 6.85 m/s | T-NUM-9 launch |
| Convergence step steer | lateral error 1.169 cm at 1/1920 (5.169, 2.505, 1.169, … per halving); yaw RMS 0.0309 % | T-NUM-2 |
| Convergence braking 40→10 m/s | 96.93638 m at 1/1920 (ref 96.92746, 0.00921 %) | T-NUM-2 braking |
| Energy bookkeeping | residual 0.1519 % at 1/1920, ratio 1.99/2.00 per halving | T-NUM-6 |
| Stability sweep | 144 cells, pivot guard 0, no chatter | T-NUM-8 |
| Signs | drive κ 0.0414; 40 % brake κ −0.0437; locked κ −1.000000; v_cy −1 m/s → α 0.0500 rad, F_y 2132.0 N; steer +0.1 at 20 m/s → r 0.3745 rad/s, a_y 7.555 m/s² | T-SIGN-1/2 |
| Steering torque | ±0.05 at 20 m/s: T_sw ∓8.811 N·m symmetric; straight 25 m/s: 5.7e-17 N·m; parking sweeps max 1.012 N·m | T-STR-4, straight, T-STR-8 |
| Cost | 39.04 µs/substep Debug (7.5 % of a core), budget 250 µs | T-PERF-1 (machine-dependent; budget only) |

## 5. Vehicle-level road checks (road_test_reference.md §5)

| Check | Baseline | Criterion / status |
|---|---|---|
| CT-1 Cup 0–60 mph (best of sweep, 5500 rpm hold) | 6.501 s; **6.083 s** with 1-ft rollout | ±5 % of M2 hand calc: PASS |
| CT-2 Cup solo top speed | **67.91 m/s** (151.9 mph), limiter-bound | ≤ 65.3 m/s: **FAIL** (KL-046). Will change when stock aero lands (ADR-034 item 3, decided) |
| RT-1/RT-3 road ¼ mile (road base) | 14.93 s / 14.56 s with rollout; trap 102.5 mph | RT-3 PASS; RT-1 PASS ±10 %, FAIL ±5 % |
| RT-2 road 0–60 | 6.84 / 6.47 s | report only |
| RT-4 road 60–0 | **45.37 m** in 3.31 s (ratio 1.330 to 34.1 m) | report only (no ABS) |
| Launch driver | lock-up 3.367 s, mean 4000 rpm, 1→2 at 6.812 s, 7476 rpm | PASS |

## 6. Known failures (their values are part of the baseline)

| Test | Value | Bound |
|---|---|---|
| T-NUM-11 | ζ 0.2708 vs 0.2472 (+9.55 %) at 1/1920; ω_d −0.46 % | 1 % |
| T-NUM-9 stop | rollback 5.687 mm; rock-back 20.44 mm (masked second failure); rests 14.67 mm back | 1 mm; 20 mm |
| T-NUM-9 full lock | yaw −11.59 % (0.2114 vs 0.2391 rad/s), R 4.49 vs 3.97 m | 5 % |
| T-STR-7 car | peak −18.844 N·m at 3.98 s; F_y peak 4.47 s; drop 0.7 % | > 3 % drop |
| CT-2 | 67.91 m/s | ≤ 65.3 m/s |

## 7. How to re-run
```powershell
dotnet test tests/Mx5.Sim.Tests --logger "console;verbosity=normal"
```
```powershell
& "$env:USERPROFILE\Godot\Godot_v4.8-stable_mono_win64\Godot_v4.8-stable_mono_win64_console.exe" --headless --path . -- --selftest
```
Proposed (Task T-02): a `RegressionBaselineTests` class asserting the exact items in §2 and the tolerances in §3–5, plus the expected test count.

## 8. Re-baselines (append, dated, with the deciding ADR)
_None yet._
