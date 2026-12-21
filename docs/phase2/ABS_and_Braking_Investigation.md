# ABS and braking investigation: the +33 % 60–0 distance (WP-3, P2 Part 8 §8.3 / audit §2.3)

> **Who:** `testing-engineer`, with `brake-steering-engineer` and `tyre-engineer` as diagnosis roles. **Date:** 2026-12-21.
> **Scope:** investigation only. Nothing in `sim/` or `config/` was changed (`sim/` = git `c4e6b17`). Every "rear 1200", "μ × 1.075", "sliding ratio 1.0" or "ideal slip" case below is an **in-memory test copy** used to split the error. None of them is a parameter proposal (ADR-019).
> **Test:** `tests/Mx5.Sim.Tests/BrakingInvestigationTests.cs`, `Brk_60_0_Matrix_ReportOnly`. Its one assertion is that case A reproduces the recorded RT-4 baseline (45.3–45.45 m). **Scenario/matrix definition:** `tools/scenarios/brk_60_0_baseline.json`. **Results:** `telemetry/phase2/braking/matrix.json`. **Plots:** `Braking_Test_Results/`.
> **Ideal slip limiter:** a **TEST-ONLY** emulation of ideal ABS that lives in the test file and nowhere else. It is not a model of the Mazda ABS and must not be ported into `sim/` as one.

## 0. Summary

| Item | Finding |
|---|---|
| Error | RT-4 (road base, 60–0 mph from 26.82 m/s, pedal 1 with a 0.05 s ramp) stops in **45.37 m** against the 34.1 m reference (RR-059). That is **+33.0 %**. |
| Where it comes from | **≈ 60 %: the wheels lock** (no ABS, no EBD), and a locked tyre runs on the ASSUMED sliding ratio 0.8 of peak μ. Ideal slip control alone brings the stop to 38.63 m. **≈ 40 %: the μ level** of the calibrated tyre (or the reference conditions): even an ideal stop is +13 % long. |
| Not the cause | Numerics (8/16/32 substeps: ±0.01 m). Brake torque: ample, the fronts lock at pedal 0.093 s into the stop. The slip and force code: the ideal-slip run lands within 2.6 % of a point-mass oracle. |
| Bias | With fixed hardware bias and no ABS, no constant pedal beats locking: the best is ≈ 47–48 m. With rear torque at its hardware value (1200 N·m), the rears lock first. That confirms KL-032 (the 670 N·m rear value is a stand-in for EBD). |
| ABS on the car | **Road ND: ABS + EBD + Brake Assist standard (VERIFIED,** Mazda USA 2024 spec deck). **2025 Cup: OEM ABS/EBD hardware required (VERIFIED,** RR-012). **Whether it is active in race trim, and its calibration: UNKNOWN.** The DB text `abs_active` = "modelled active" does not match the code: the sim has **no** ABS or EBD. |
| Proposed model work | (1) **EBD / brake-force distribution** first: a rear limit tied to rear load, replacing the 670 N·m calibration. (2) **ABS** as a labelled ASSUMED model with UNKNOWN calibration, behind the existing "ABS off" switch idea, only after the Flis question is answered or the director accepts it as ASSUMED. (3) The **sliding ratio** goes to `tyre-engineer` as the dominant ASSUMED sensitivity. (4) The 34.1 m reference stays as it is. |

---

## 1. Theory and equations

**Point-mass stop with load transfer** (the oracle in `Oracle()`). Car mass m, CG height h, wheelbase L, static axle loads W_f, W_r, deceleration a:

```
F_zf = W_f + m a h / L,      F_zr = W_r − m a h / L
F_x,axle = μ(F_z) F_z            μ(F_z): MX5-T1 load-sensitive peak (or the κ = −1 value for "locked")
a = (F_x,f + F_x,r) / m          solved by fixed-point iteration
s = V0² / (2 a)                   no ramp, no aero, constant a
```

- **Ideal braking:** both axles at their own peak. Result: a = 9.731 m/s², **s = 37.64 m**.
- **All four locked:** κ = −1, so μ = sliding ratio × peak (0.8, ASSUMED). Result: a = 8.111 m/s², **s = 45.02 m**.

**Brake bias needed.** At the ideal deceleration, the tyre torque capacity per wheel is R_e μ F_z: **front 1166 N·m, rear 491 N·m**. The ideal rear share is 491/(1166+491) = **0.296**. The fitted hardware share is 670/(670+2000) = **0.251**.
- Pedal at which each axle reaches capacity: front 0.583, rear 0.733.
- With rear 1200 N·m: rear 0.409, so the rears go first.

**Ideal slip limiter (TEST-ONLY).** Applied every substep on a cloned torque array:

```
T_cmd,i = R_e F_peak,i (1 + G (κ'_i + κ_target)),  clamped to [0, T_max,i]
```

- Below 1 m/s it falls back to T_max.
- It holds κ′ near −κ_target, sitting on the force peak. This is the upper bound any ABS could reach with this tyre.

## 2. Initial conditions and inputs

- **RT-4 procedure** (`RoadTest.cs`): V0 = 26.8224 m/s (60 mph), 3rd gear, clutch 1 (disengaged), pedal ramp 0 → target over 0.05 s, held to a stop.
- Stop = the first tick with V_x < 0.1 m/s. Distance = CG path length.
- **Lock flag:** wheel speed < 10 % of V while V > 1 m/s.
- **Base:** the road base spec that RT-4 uses. Cup-spec rows are labelled.

## 3. Results: expected vs simulated

| Case | Distance (m) | vs 34.1 m | Notes |
|---|---:|---:|---|
| **A baseline (RT-4)** | **45.37** | **+33.0 %** | locked time: F 97 %, R 87 %. First lock: F 0.093 s, R 0.429 s |
| Ramp 0 s / 0.2 s | 44.96 / 46.53 | | input ramp: ±1.2 m |
| Pedal 0.8 / 0.6 / 0.55 / 0.5 | 45.64 / 47.12 / 48.07 / 48.13 | | below lock, front-limited: longer |
| Pedal 0.45 / 0.42 / 0.4 | 53.29 / 56.98 / 59.74 | | brake-torque limited |
| Substeps 16 / 32 | 45.36 / 45.36 | | numerics: nil |
| Sliding ratio 0.9 / 1.0 (test copy) | 41.68 / 38.32 | | **dominant ASSUMED sensitivity** |
| μ × 1.075 / × 1.10, pedal 1 | 42.55 / 41.70 | | locked, so μ only helps through the sliding value |
| Rear 1200 N·m, pedal 1 / 0.6 / 0.5 / 0.45 | 45.42 / 45.22 / 44.67 / 47.43 | | at 0.5 the **rears lock first** |
| **Ideal slip 0.06 / 0.08 / 0.10 / 0.12** | 41.01 / 39.19 / **38.63** / 38.81 | **+13.3 %** at 0.10 | oracle 37.64 m (+2.6 %, ramp and transients) |
| Ideal 0.10, 32 substeps | 38.62 | | |
| Ideal 0.10 + μ × 1.075 | 36.24 | +6.3 % | |
| Cup baseline / Cup ideal 0.10 | 45.17 / 38.14 | | the Cup spec behaves the same |

Plots:
- ![speed traces](Braking_Test_Results/brk_speed_traces.png)
- ![matrix distances](Braking_Test_Results/brk_matrix_distances.png)

Peak deceleration values in `matrix.json` include the transients at the stop. Use mean deceleration (V0²/2s) when comparing.

## 4. Error budget

```
45.37 m (sim, locked)  ──[ideal slip control]──▶  38.63 m  ──[μ level / reference]──▶  34.1 m
          Δ 6.74 m ≈ 60 % of the error                  Δ 4.53 m ≈ 40 %
```

**Wheel lock (≈ 60 %).**
- The fronts lock 93 ms into the stop and stay locked 97 % of the time.
- The locked force is set by `sliding_ratio` 0.8, which is ASSUMED. At 1.0 the stop would be 38.3 m.
- The real road car would not lock, because it has ABS (VERIFIED, §5). The reference 34.1 m is an ABS stop ("at its best", RR-059).
- So **most of the gap is a missing system, not wrong tyre physics.**

**μ level / reference (≈ 40 %).**
- An ideal stop with this tyre is 38.6 m.
- To reach 34.1 m with ideal slip control, the mean deceleration must be 1.075 g. That needs μ0 ≈ 1.13 against the calibrated value.
- This is an **inference, not a proposal**. The reference tyre, surface, temperature and brake package are UNKNOWN (RR-059 is a magazine figure for a 2019 Club on road tyres).
- This residual belongs to the tyre calibration review (`Tyre_Calibration_Report.md`), not to the brakes.

## 5. Does the car have ABS / EBD? (sources)

| Car | Finding | Status | Source |
|---|---|---|---|
| ND road car (2024 MY, all trims) | "Anti-lock Brake System (ABS) w/ Electronic Brakeforce Distribution (EBD) with Brake Assist" standard; DSC with Traction Control. Channel count not stated | **VERIFIED** (read) | Mazda USA 2024 MX-5 Spec Deck, https://news.mazdausa.com/download/2024+MX-5+Spec+Deck.pdf. **Proposed new RR entry** |
| 2025 Cup: hardware | OEM 2023 ABS/EBD unit NGY0-43-7A0, SAS module, four wheel-speed sensors **required** | **VERIFIED** | RR-012 (Flis TSB #2026-01-08) |
| 2025 Cup: active in race trim? calibration? | Not found. Primary PDFs (IMSA TR-MX5-2026 redline, Flis homologation v18, Flis 2025 user guide) could not be read in this session. Snippet-only hints: an NC-era Cup article calls ABS "a little intrusive"; Brembo's Cup kit "works with OEM ABS" | **UNKNOWN** | snippets only; not registerable as evidence |

**Mismatch to fix (documentation, not physics).** `mx5_cup_2026.json` → `abs_active` reads "modelled active, OEM-like four-channel logic". The sim has no ABS and no EBD (the `Vehicle.cs` brake pairs are a plain Cap = pedal × T_max).
- The value should say "not modelled (ASSUMED active on the real car; G-07 open)" until a model exists.
- Edit by `technical-researcher` on director approval.

## 6. Interpretation

1. The +33 % is **expected behaviour of a car with no ABS on a tyre with an ASSUMED 0.8 sliding ratio**. It is not a brake, slip-calculation or numerics bug. It should not be closed by raising μ or the brake torque.
2. **Fixed bias cannot fix it.**
   - Without ABS, every constant pedal is worse than locking (best ≈ 47–48 m).
   - Hardware rear torque without EBD locks the rears first, which is unstable.
   - So the 670 N·m rear calibration (KL-032) cannot simply be returned to hardware.
3. The road car being VERIFIED to have ABS+EBD means a road-car RT-4 comparison **requires** at least slip control to be meaningful. The Cup car's race-trim ABS status is UNKNOWN, so a Cup braking target cannot be set yet.

## 7. Proposed model work (for the director; nothing applied)

| # | Proposal | Owner | Status of data |
|---|---|---|---|
| B-1 | **EBD / brake-force distribution model.** Rear pressure limited as a function of rear load or decel (proportioning knee). Use the hardware rear torque (1200 N·m) behind it, and retire the 670 N·m calibration (KL-032, ADR-032). | brake-steering-engineer → simulation-engineer spec | Knee point and slope: UNKNOWN; ASSUMED design rule "rears never lock before fronts" (testable). |
| B-2 | **ABS model**, a simple wheel-slip regulator with pressure build/hold/dump states. It is labelled **ASSUMED behaviour, UNKNOWN calibration** and has a switch. Only after the Flis race-trim answer, or the director accepts the ASSUMED status. The test-only limiter here is the upper bound it may not beat. | brake-steering-engineer | Cycle rate, slip target, thresholds: UNKNOWN. |
| B-3 | `sliding_ratio` 0.8 review: 0.8 → 1.0 moves the locked stop by 7 m. | tyre-engineer | ASSUMED. Needs a source. |
| B-4 | DB text `abs_active` corrected to "not modelled" (§5). | technical-researcher | Documentation. |
| B-5 | New RR entry: Mazda USA 2024 MX-5 Spec Deck (ABS+EBD+Brake Assist standard, road car). | technical-researcher | Read in this session. |
| B-6 | Keep RT-4 at 34.1 m ± its band. **Do not** change the reference. After B-1/B-2, re-run this matrix as the regression (`Brk_60_0_Matrix_ReportOnly`, cases A, ideal and rear 1200). | testing-engineer | — |

**Regression tests proposed once B-1/B-2 exist:**
- R-BRK-1: with EBD, at no pedal does a rear lock before a front (pedal sweep 0.3–1.0).
- R-BRK-2: with ABS on, the RT-4 distance is ≥ the ideal-slip bound (38.6 m on today's tyre) and ≤ that bound + 5 %.
- R-BRK-3: ABS off reproduces today's 45.37 m.
- R-BRK-4: dt independence (8/32 substeps within 0.5 %).

## 8. Validation performed

- Case A = recorded RT-4 baseline (asserted).
- Oracle cross-check: ideal-slip 38.63 m vs point-mass 37.64 m. The difference is the 0.05 s ramp, settling and the low-speed fallback.
- Substep independence for the baseline and ideal cases.
- `sim/` hash unchanged.
- Not validated: the reference itself (tyre and conditions UNKNOWN), and Cup race-trim behaviour.
