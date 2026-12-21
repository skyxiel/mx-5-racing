# Physics test decisions: T-NUM-9 rollback and T-STR-7 / "wheel goes light" (WP-4, P2 Part 9)

> **Who:** `testing-engineer`, with `brake-steering-engineer`, `suspension-engineer` and `tyre-engineer` as diagnosis roles. **Date:** 2026-12-21.
> **Scope:** analysis and **recommended** verdicts only. No test expectation was changed. `NumericsTests.TNum9_StopWithoutRollingBack` and `SteeringTorqueTests.TStr7_RimTorquePeaksBeforeFrontAxleForce` still fail exactly as recorded in `Regression_Baseline.md`. **The director decides.**
> **Evidence:** two read-only probes in `tests/Mx5.Sim.Tests/BrakingInvestigationTests.cs`:
> - `Wp4_TNum9_RollbackDissection_ReportOnly` re-runs the T-NUM-9 procedure and logs per-wheel quantities.
> - `Wp4_TStr7_WheelLoads_ReportOnly` re-runs the T-STR-7 manoeuvre and logs wheel loads against a load-transfer oracle.
>
> Neither asserts anything about the original tests. The changed specs (pedal, rear 1200 N·m) are in-memory copies, not proposals.

## 0. Summary of recommended verdicts

| Test | What it really is | Recommended verdict | Proposed action |
|---|---|---|---|
| **T-NUM-9 stop**, rollback 5.687 mm vs 1 mm | **Not numerical drift** (drift 8→30 s: 7e-10 mm; dt-converged). Only the **rear** wheels roll back. They do so because the stored tread force released at the stop briefly exceeds the **rear holding torque at 50 % pedal** (335 N·m = 0.5 × the 670 N·m EBD stand-in, KL-032), and the brake model has static = kinetic friction. | **Valid response of the model as parameterised.** It is a **brake-calibration and brake-friction-model** issue, not a numerics or contact defect. | Split the test into a numerical part (keep strict) and a physical part (oracle-based). See §1.6. Re-check after B-1 (EBD). |
| **T-NUM-9 rock-back**, 20.44 mm vs 20 mm (masked) | Body pitch release plus tyre/suspension compliance seen through a CG-derived ground point. It is present even with **zero** wheel rotation (23.5 mm at pedal 1.0). | **Valid physical response; measurement definition issue.** The 20 mm bound has no derivation. | Replace it with a compliance-based expectation, or report it only. Unmask it either way (T-24). |
| **T-STR-7 car**, drop 0.7 % vs > 3 % | A **steering-torque timing** test, not a wheel-load test. Assertion 1 (rim-torque peak before the F_y peak) passes. Assertion 2 (≥ 3 % drop) fails because the ESTIMATED 0.044 m caster trail dominates the pneumatic trail. | **Not a physics defect on present evidence.** The 3 % has no source. It is a steering-feel decision. | Director + brake-steering-engineer: keep assertion 1. Make the 3 % report-only until the caster trail is sourced, or source the 3 %. |
| **"Wheel goes light"** (P2 §9.2) | **No such test exists.** In the T-STR-7 manoeuvre the inside front falls to **916 N (32 % of static)** and stays in contact. The oracle gives 987–1050 N. | Expected behaviour at 8.7 m/s²: **lightly loaded, stays in contact**. The sim agrees within ≈ 7 % of the load transfer. | Add the wheel-load tests W-1…W-4 (§2.4). |

---

## 1. T-NUM-9 `TNum9_StopWithoutRollingBack`

### 1.1 Test conditions (P2 §9.1 list)

| Condition | Value in the test |
|---|---|
| Ground slope | none: flat, z = 0 |
| Speed before stopping | 15 m/s, straight line |
| Brake input | step to pedal 0.5 at t = 0, held 8 s. Per wheel: front 0.5 × 2000 = 1000 N·m, rear 0.5 × 670 = 335 N·m |
| Gear | neutral (gear 0): no drivetrain holding torque |
| Suspension state | free. The car pitches nose-down under braking and releases the pitch at the stop |
| Interval | 8 s (1920 ticks at 240 Hz × 8 substeps) |
| Measurement | "Stop" = first tick with CG V_x ≤ 0. Then: (a) backward wheel angle × R_e, max over wheels; (b) backward travel of the CG-derived ground point midway between the axles (rock-back); (c) where it rests; (d) max speed in the last second |
| Asserts | (a) < 1 mm **FAIL 5.687 mm**; (d) < 1e-3 m/s pass (8.5e-10); (b) < 20 mm **would fail, 20.44 mm** (masked by the first assert) |

### 1.2 Theory: why a stopped car rolls back at all

At the stop instant the tread is still deflected by the braking force. Since the stop is brake-limited at pedal 0.5, the stored tread force per wheel is F_x = T_b / R_e:
- front 3333 N, rear 1117 N
- deceleration 7.93 m/s² (0.81 g)
- quasi-static longitudinal transfer 867 N per wheel

When the car stops, two stored energies release together:
- pitch (springs)
- tread deflection (κ′ relaxes through σκ̇′ = R_eΩ − V − |V|κ′; with V ≈ 0 only the low-speed damping acts)

The reaction on each wheel is R_e·F_x. In a quasi-static release that reaction equals the brake torque that built it, a **ratio of exactly 1.0**. So **any dynamic overshoot of the release exceeds the holding torque**, because the model's brake friction pair has static capacity = kinetic capacity (`Cap = pedal × T_max`, no breakaway margin). A real caliper has static friction above kinetic, but by how much is UNKNOWN for these pads.

### 1.3 Results (probe output, Cup spec)

| Case | Wheel roll-back max (mm) | Which wheels | max R_e\|F_x\|/cap after the stop, F / R | stuck→slip events, F / R | Rock-back (mm) | Rests back (mm) |
|---|---:|---|---|---|---:|---:|
| **As T-NUM-9** (pedal 0.5, 8 substeps) | **5.687** | rears only | 0.89 / **1.13** | 0 / 1 | 20.45 | 14.67 |
| 32 substeps | 5.533 | rears only | 0.89 / 1.13 | 0 / 1 | 20.30 | 14.59 |
| 128 substeps | 5.495 | rears only | 0.89 / 1.13 | 0 / 1 | 20.27 | 14.57 |
| Pedal 1.0 | **0.000** | — | 0.46 / 0.75 | 0 / 0 | 23.52 | 14.82 |
| Pedal 0.5, rear 1200 N·m (test copy) | **0.000** | — | 0.91 / 0.84 | 0 / 0 | 23.57 | 14.83 |
| Pedal 0.3 | 4.550 | rears only | 0.98 / 1.15 | 0 / 1 | 12.53 | 9.18 |

Further measurements:
- **Drift after settling** (as T-NUM-9, extended 8 → 30 s): **7.3e-10 mm**, final |v| 1.4e-14 m/s.
- **Timing:** all four brakes are stuck 1 tick after the CG-V_x stop instant (2.046 / 2.047 s). Measured from all-stuck, roll-back is 5.690 mm, so the instant definition does not change the answer.

### 1.4 Interpretation, against the P2 §9.1 list

| Candidate | Verdict | Evidence |
|---|---|---|
| Numerical drift | **No** | Drift 7e-10 mm over 22 s. Roll-back converges with dt (5.69 → 5.53 → 5.50 mm), so it is not a dt artefact. |
| Contact solver | **No** | No contact events. The slip happens at a brake pair, not the contact. |
| Tyre deformation | **Yes, energy source** | The stored tread force drives the reaction, ratio peak 1.13 on the rear. |
| Suspension settling | **Yes, energy source and most of the rock-back** | Rock-back is 23.5 mm even with zero wheel rotation (pedal 1.0). |
| Brake compliance / calibration | **Yes, the reason it slips** | Rear holding 335 N·m at pedal 0.5 is the EBD stand-in (KL-032). Hardware rear torque or pedal 1.0 gives zero roll-back. Static = kinetic friction leaves no margin. |
| Drivetrain movement | **No** | Neutral. The fronts never slip. |
| Measurement issue | **Partly** | The 1 mm and 20 mm bounds have no derivation. Rock-back is measured from a CG-derived ground point, so it includes body pitch, not only rolling. |
| Genuine physical response | **Plausible in kind** | A car stopped on half pedal with a weak rear brake can creep a few mm as the body settles. The size here depends on two UNKNOWN or calibrated inputs: rear torque and pad static/kinetic ratio. |

**Recommended verdict:**
- The 5.7 mm roll-back is a **valid response of the model as parameterised**, not a numerical defect.
- It is driven by the KL-032 rear calibration and the static = kinetic brake friction assumption.
- It is **not** a reason to add holding damping or to tighten the integrator.
- The 20.44 mm rock-back is **valid physical settling**, measured with a bound that was never derived.

### 1.5 Tolerance from the actual conditions

- **Numerical part.** After all four brakes stick plus 1 s, the solver should hold the car exactly: drift and speed limited only by round-off. The sim is at 1e-9 mm / 1e-14 m/s, so a 1e-6 mm / 1e-6 m/s bound has margin of 10³+ and still catches drift.
- **Physical part.** Roll-back is expected to be zero when the holding capacity comfortably exceeds the release reaction (pedal 1.0: rear ratio 0.75). It is allowed to be non-zero when it does not (pedal 0.5 with the 670 N·m stand-in: ratio 1.13).
  - The size of allowed roll-back cannot be derived without the pad static/kinetic ratio (UNKNOWN). So the physical case should **assert the condition, not a millimetre bound**.

### 1.6 Proposed redefinition (for the director; the existing test is unchanged)

| New test | Conditions | Assertion | Today's sim |
|---|---|---|---|
| **T-NUM-9a hold (numerical)** | As now, measured from the instant all four brakes are stuck plus 1 s, to 30 s | ground-point drift < 1e-6 mm, max \|v\| < 1e-6 m/s | 7.3e-10 mm, 1.4e-14 m/s: **pass** |
| **T-NUM-9b no slip with margin (physical)** | Pedal 1.0, else as now | wheel roll-back from all-stuck < 0.01 mm, and max R_e\|F_x\|/cap < 1 on every wheel | 0.000 mm, 0.46/0.75: **pass** |
| **T-NUM-9c half pedal (report-only until B-1/EBD)** | Pedal 0.5, as now | report roll-back, ratio and slip events. After B-1 (hardware rear torque behind EBD), promote to "roll-back < 0.01 mm" if the ratio < 1 | 5.69 mm, 1.13: report |
| **Rock-back** | Any of the above | Replace the 20 mm bound with an oracle (pitch release h·Δθ plus tread recoil F_x/k_x), measured at the wheel centres rather than the CG-derived point. Report-only until the oracle exists | 20.45 mm |

**Also needed:**
- Unmask the hidden rock-back assertion (Task_Register T-24). It is currently unreachable after the first assert fails.
- Keep the existing T-NUM-9 stop test failing until the director approves this split. Do not delete it silently.

### 1.7 Implemented (2026-12-21, ADR-036.3; session phase2-fixes)
- `TNum9a_HoldIsNumericallyExact`, `TNum9b_FullPedalNoSlipWithMargin`, `TNum9c_HalfPedal_RollBackAndRockBack` replace `TNum9_StopWithoutRollingBack`.
- **Hold window:** max(all-stuck + 1 s, 8 s) → 30 s. The 7.3e-10 mm above came from the probe's 8 s → 30 s window. At all-stuck + 1 s the spring-back is still settling (0.37 mm), which is physical, not drift.
- **Derived rock-back limit:** L = h |θ_stop − θ_rest| + 2 ū, with ū = ¼ Σ |F_x,i| / k_x,i at the stop and k_x,i = K_x(F_N,i)/σ.
  - ū is the quasi-static tread recoil. The settled offset, 14.8 mm, equals it.
  - 2ū bounds the overshoot of a spring released from a preload without damping.
  - h Δθ is the pitch release moved to the support-point level.
  - Today: 23.5 mm against L = 34.4 mm (pedal 0.5) and 35.0 mm (pedal 1).
  - It is an upper bound, not a prediction: it still fails a release that overshoots by more than an undamped spring could.
- **9c promoted** (ratio 0.91 / 0.83 < 1 after EBD): roll-back < 0.01 mm is asserted.

---

## 2. T-STR-7 car and the "wheel goes light" check

### 2.1 What the test asserts

`TStr7_RimTorquePeaksBeforeFrontAxleForce` (`SteeringTorqueTests.cs:99-123`):
- **Inputs:** 20 m/s in 3rd, steer command ramp 0 → 0.30 over 8 s, speed-holding throttle 0.3 + (20 − v)·0.5.
- **Assertions:**
  1. The peak restoring rim torque comes before the front-axle F_y peak: 3.98 s vs 4.47 s, **pass**.
  2. At the F_y peak, |T_sw| < 0.97·|peak|, i.e. it has fallen > 3 %: measured **0.7 %, fail**.

So "light" means the **steering** goes light. It does not measure wheel load at all. The P2 §9.2 description ("a wheel becoming very lightly loaded or unloaded") does not match this test.

### 2.2 Theory of the steering-torque drop

Rim torque comes from the kingpin moment:

```
M_k ≈ F_y·(t_p + t_c) + scrub terms
T_sw = M_k / steering ratio (15.5)
```

- t_p is the pneumatic trail. It collapses as the front approaches saturation, which gives the drop.
- t_c is the caster trail, 0.044 m ESTIMATED. It does not collapse.

Where t_c ≫ t_p (t_p ≈ 10 mm at 1° and less near the peak; Regression_Baseline: 10.1 mm), the falling pneumatic part is masked by the still-rising F_y·t_c. The relative drop scales with t_p/(t_p + t_c), so a small drop is the **expected** result at this trail. steering_geometry.md §5.2 predicted this after ADR-032.

### 2.3 Recommended verdict on T-STR-7

- Assertion 1 (timing) is the physically meaningful part. Keep it.
- The 3 % in assertion 2 has no source, and the current trail values predict less. It is a **steering-feel target**, not a physics check.
- Recommendation: **director + brake-steering-engineer decide**. Either:
  - (a) make assertion 2 report-only until the caster trail is better than ESTIMATED, or
  - (b) source a measured rim-torque drop for this car and set the bound from it.
- Do not change the caster trail to make 3 % pass (that would be tuning to a target).
- Rename the test to say what it checks, e.g. `TStr7_SteeringGoesLightTiming`, once the decision is made.

### 2.4 What the car does: wheel loads in the T-STR-7 manoeuvre (probe)

**Oracle** (steady state, `Wp4_TStr7_WheelLoads_ReportOnly`):
- Roll moment m·a_y·h is shared in proportion to roll stiffness, K_φ = k_w t²/2 + k_arb t² per axle.
- Forces act at the contact patch: no roll centres (KL-014), no aero.
- Cup spec: static F_N F/R 2862 / 2642 N. K_φ F/R 90 926 / 55 995 N·m/rad (front share 0.619). h 0.45 m, track 1.495 / 1.505 m.
- **Correction:** roll moves the CG sideways by h·φ. This adds a factor K_φ/(K_φ − m g h) = 1.035.

| At the front F_y peak (t 4.47 s, a_y 8.67 m/s²) | Oracle | Oracle × 1.035 | Sim |
|---|---:|---:|---:|
| Front lateral transfer (N) | 1812 | 1875 | 1930 = (4775 − 916)/2 |
| Rear lateral transfer (N) | 1109 | 1148 | 1180 = (3839 − 1479)/2 |
| Inside-front F_N (N) | 1050 | 987 | **916** |
| Inside-rear F_N (N) | 1534 | 1494 | 1479 |
| Contact lost (wheel-ticks over the run) | — | — | **0** |

- The minimum F_N over the run is 915 N at 4.34 s.
- The sim's transfer is +2.9 % (front) / +2.8 % (rear) above the corrected oracle. Plausible causes: the ramp is not steady state, and small longitudinal transfer from the speed-holding throttle (the axle sums differ from static by ±33 N).

**Expected behaviour (P2 §9.2 "define before deciding"):**
- At 8.7 m/s² the inside front should become **lightly loaded (≈ 32–35 % of static) and stay in contact**. It should not unload.
- Unloading the inside front would need roughly a_y ≈ g·(static/transfer per g) ≈ 13 m/s², beyond this tyre's grip.
- On a flat road the inside **rear** cannot lift before the inside front here, because the front share of roll stiffness is 0.62.
- The sim does this. **No evidence of a load-transfer, geometry or contact defect** in this manoeuvre.

### 2.5 Proposed wheel-load tests (new; spec only)

| ID | Manoeuvre | Expected behaviour (defined first) | Assertion / tolerance |
|---|---|---|---|
| **W-1 steady turn** | Constant-radius circle, speeds giving a_y 3, 6, 8 m/s² held ≥ 3 s, flat road, no aero | Lateral transfer per axle = oracle × roll-CG correction. Inside front lightly loaded, in contact | Per-axle transfer within ±8 % of the corrected oracle. Sum of loads = m g within 0.5 %. Contact kept on all four |
| **W-2 combined braking + turn** | Trail-braking: a_y ≈ 6 m/s² with a_x ramp 0 → −6 m/s² | Add m a_x h/L longitudinal. Inside **rear** is the lightest | Corner loads within ±10 % of the oracle with both transfers. Inside rear minimum at the expected instant |
| **W-3 unloading allowed** | Same as W-1 with a test-copy roll stiffness or CG height raised until the oracle inside-front load reaches 0 | The wheel **may** fully unload and lose contact. The model must not force loads to stay positive | F_N ≥ 0 always. Contact flag false ⇔ F_N = 0. Lift a_y within ±5 % of the oracle. No NaN, recovery on return |
| **W-4 static and integrator** | Parked; then W-1 at 8 / 32 substeps | Static loads = DB static loads. dt-independent | Static within 0.1 %. Transfer change < 0.5 % between substep counts |

- **Owners:** suspension-engineer (oracle with roll centres once KL-014 is closed), testing-engineer (code).
- The existing `TVd7` "contact lost: 0" check stays as is.

## 3. Decisions required from the director

1. T-NUM-9 split into 9a / 9b / 9c and rock-back as in §1.6. Or keep the current test failing, as documented.
2. Unmask the rock-back assertion (T-24) at the same time.
3. T-STR-7 assertion 2: report-only (a) or a sourced bound (b). Rename after.
4. Approve the W-1…W-4 wheel-load tests as the actual P2 §9.2 check.

## 4. Validation performed

- Both probes run on the current Cup spec.
- T-NUM-9 values reproduce `Regression_Baseline.md` exactly (5.687 mm, 20.44 mm, 14.67 mm), and the T-STR-7 times reproduce it (F_y peak 4.47 s).
- dt convergence of the roll-back checked at 8 / 32 / 128 substeps.
- Not validated:
  - Pad static/kinetic friction ratio (UNKNOWN).
  - The roll-centre effect on the load oracle (KL-014).
  - Any measured rim-torque drop for the car.
