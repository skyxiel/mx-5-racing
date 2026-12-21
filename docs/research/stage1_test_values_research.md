# Stage-1 TEST-VALUE replacement research (ADR-031, KL-024)

*Author: technical-researcher (with suspension-, tyre-, brake- and powertrain-engineer input) · 2026-12-18 · status: **proposals for director review, nothing applied** (ADR-019).*

Scope: the 13 TEST-VALUEs in `config/vehicle/stage1_test_values.json` other than `steering.mechanical_trail` and `steering.scrub_radius` (another session covers those). For each value this note gives: the proposed number, its ADR-018 tag, sources or derivation, confidence, the sim behaviour it affects, where it should live (parameter DB or sim settings), and a proposed register entry. Register ids start at **RR-091**, leaving a gap after RR-070 for another session's proposals.

Conventions: SI units throughout. Conversions used: 1 in = 0.0254 m; 1 lbf = 4.44822 N; 1 lbf/in = 175.127 N/m; 1 lbf/(in/s) = 175.127 N·s/m; G (spring steel) = 79.3 GPa = 11.5×10⁶ psi (ASSUMED). Car numbers used in the hand calculations come from the DB: m = 1122.6 kg, 52 % front (ASSUMED), L = 2.31 m, b (CG to rear axle) = 1.201 m, a = 1.109 m, h = 0.45 m (ESTIMATED), tracks 1.495/1.505 m, springs 87 563/52 538 N/m (PUBLISHED-INCOMPLETE), corner masses 291.9/269.4 kg, R_e = 0.30 m.

The four things are kept apart in each section: **[DOC]** what a source says about the car, **[THEORY]** what a calculation predicts, **[SIM]** what the sim does with it, **[UNVERIFIED]** what is still open.

---

## 0. Summary table

| Key | TEST-VALUE now | Proposed | Unit | Tag | Confidence | Home |
|---|---|---|---|---|---|---|
| suspension.motion_ratio_front | 1.0 | **0.67** (range 0.65–0.71) | – | ESTIMATED | medium-low | DB (replaces UNKNOWN) |
| suspension.arb_front_stiffness | 0 | **47 000** (range 30 000–70 000) | N·m/rad | ESTIMATED | low | DB |
| suspension.arb_rear_stiffness | 0 | **7 800** (range 5 000–11 200) | N·m/rad | ESTIMATED | low-medium | DB |
| suspension.bump_stop_gap_from_static | 0.05 | **0.05** (keep; no data) | m | ASSUMED | low | DB entry `wheel_travel_and_bump_stop_gap` stays UNKNOWN; value moves to an ASSUMED DB entry |
| suspension.bump_stop_rate_factor | 10 | **10** (keep) | – | ASSUMED | low | DB (`bump_stops` text entry already ASSUMED) |
| suspension.damping_ratio_bump | 0.5 | **front 0.80 / rear 1.10** (single-value fallback 0.95) | – | ESTIMATED | medium-low | derived in CarSpec from damper curves in the DB |
| suspension.damping_ratio_rebound | 0.7 | **front 0.85 / rear 1.00** (single-value fallback 0.90) | – | ESTIMATED | medium-low | as above |
| tyre.wheel_spin_inertia | 1.0 | **0.96** (range 0.85–1.10) | kg·m² | ESTIMATED | medium-low | DB |
| tyre.rolling_resistance_coeff | 0 | **0.012** (range 0.010–0.020) | – | ESTIMATED | low-medium | DB |
| brakes.brake_torque_max_front_per_wheel | 1500 | **2000** (range 1700–2500) | N·m | ESTIMATED (rests on ASSUMED p_max and μ_pad) | low | DB as a derived entry, with its inputs |
| brakes.brake_torque_max_rear_per_wheel | 600 | **670** effective (hardware capacity ≈ 1200) | N·m | ASSUMED (EBD stand-in) | low | **sim calibration** until EBD is modelled; hardware value to DB |
| engine.idle_controller_band | 100 | 100 (or 20 with a stability check) | rad/s | not car data → SIM-SETTING | n/a | `config/sim/sim_settings.json` |
| engine.idle_throttle_max | 0.15 | 0.15 | – | not car data → SIM-SETTING | n/a | `config/sim/sim_settings.json` |

**Main findings**
1. **The front motion ratio is very probably ≈ 0.65–0.71, not 1.0.** The 1.0 came from a search snippet (RR-053) that could never be read. Three readable sources put the ND front damper on the lower arm with MR ≈ 0.65–0.7. With 0.67 the front wheel rate falls by 55 % (87.6 → 39.3 kN/m), and front and rear ride frequencies come out nearly equal (≈ 1.95 / 2.10 Hz), which fits the 500/300 lbf/in spring split. This changes ride, roll, pitch, and the front/rear balance more than any other value here.
2. **Penske published "typical" force–velocity curves for the Cup dampers** (Flis TSB 2024-11-25, RR-097). Read off the plots, the low-speed damping comes out at about **ζ ≈ 0.8 front and 1.0–1.1 rear**, higher than the 0.5/0.7 placeholders. High-speed damping is much lower (ζ ≈ 0.13–0.26). A linear damper cannot represent both ranges.
3. **The brake hardware bias is about 0.62 front**, if the piston sizes from a search excerpt are right. That is rear-heavy compared with the ideal 0.71–0.77. The road-derived system needs the OEM EBD ("variable proportioning", RR-048) to keep the rears from locking first. A sim without EBD cannot use the rear hardware torque directly.
4. **Data discrepancy:** the Penske/Mazda Motorsports manual REV1 (RR-098) shows a front damper overall length of **19.050 in**, but the DB has `damper_overall_length_front` = 19.35 in. Rear (19.51 in) and both exposed-shaft lengths (4.470 / 4.93 in) agree.
5. The engine idle values are **controller settings, not car data**, and belong in `config/sim/`.

---

## 1. suspension.motion_ratio_front

**[DOC]**
- Grassroots Motorsports, A. Hollis, "Too good to be true? Custom-built coil-overs at off-the-shelf prices" (from the June 2023 print issue; web date 2026-07-25), read in the browser on 2026-12-18: *"Our ND-chassis Miata has motion ratios of 0.65 in front and 0.88 at the rear."* It does not say how this was found (measured or quoted). Road car with aftermarket coilovers, **same arms and mounts as the Cup car** (the homologation keeps stock ND2 arms, RR-002 p.3). → proposed **RR-091**.
- Underground Dynamics, "Miata suspension geometry explained by generation" (2026-08-23), read 2026-12-18: front shock *"mounts to the lower arm rather than directly to the knuckle"*, MR *"roughly 0.7:1"*. Covers all generations and is not ND-specific; it cites an Autoblog article. → **RR-092**.
- Dežru Performance Suspension, "What are motion ratios?" (undated), read 2026-12-18: ND *"≈ 0.65 – 0.70"*, given as *"approximate industry-normal values"*. → **RR-093**.
- Search excerpts only, not read (forum.miata.net returns 403 and a Cloudflare check, which was not bypassed): front 0.69 and rear 1.00 ("shock mounts directly to the knuckle"); "0.71 front & 0.56 rear according to 949Racing". → noted under RR-094/RR-102, not relied on.
- RR-053 (Autoblog, *"1-to-1"*) is still unread. Its claim now conflicts with every readable source.

**[THEORY] plausibility check.** k_w = k_s·MR². With MR_f = 0.67 and MR_r = 0.88 (the DB's rear 0.9 ASSUMED is close):
- k_w,f = 87 563 × 0.449 = 39 300 N/m, so f_f = √(39 300/256.9)/2π = **1.97 Hz** (m_u = 35 kg, rigid tyre).
- k_w,r = 52 538 × 0.774 = 40 700 N/m, so f_r = √(40 700/234.4)/2π = **2.10 Hz**.
- At MR_f = 1.0 the front would be 2.94 Hz against 2.10 Hz at the rear. A spec racer would be unlikely to choose such a split. Near-equal frequencies with the rear slightly higher are the usual design choice, so the 500/300 lbf/in split itself supports MR_f ≈ 0.65–0.7.

**Proposal.** 0.67, ESTIMATED, range 0.65–0.71, confidence medium-low (three secondary sources agree and the theory is consistent, but there is no Mazda/Flis figure or measurement). Treat it as constant over travel (ASSUMED, as now). **Optional:** set `motion_ratio_rear` to 0.88 ESTIMATED (RR-091; a SakeBomb Garage excerpt gives 0.86, RR-102, not read). This replaces the 0.9 ASSUMED.

**[SIM] affects** front wheel rate (−55 %), static compression (d₀,f rises from 33 to 73 mm), roll stiffness (front spring share drops from 62 % to ≈ 49 % before ARBs), pitch under braking (more dive), all damping derived from ζ, and the bump-stop start point (d₀ + gap). Re-run T-SUS, the roll/pitch frequency oracles and T-NUM-11 after the change. KL-022(a): more pitch compliance stores more energy in the dive, so the rock-back after a stop may grow. It needs re-checking together with the new brake and damping values.

**Home:** parameter DB (car geometry). **Register:** RR-091 to RR-093 (see §8).

**[UNVERIFIED]** Installation angle and variation over travel. Mazda/Flis do not publish them. A measurement (wheel travel against damper travel on a Cup car) would settle the question.

---

## 2. suspension.arb_front_stiffness and suspension.arb_rear_stiffness

**[SIM] definition.** In the DB these are axle roll stiffnesses K_φ [N·m/rad], referred to the wheels. `CarSpec` converts them to a wheel-pair rate k_ARB = K_φ/t² [N/m] (CarSpec.cs:313). Torsion model from suspension.md §3.4: k_θ = GJ/ℓ_b, J = π(d_o⁴ − d_i⁴)/32. Rate at the bar ends for relative end deflection is k_end = k_θ/R² with rigid arms. Arm bending is allowed for by Puhn's factor f = 0.4244R²(ℓ/2)/(0.4244R²(ℓ/2) + 0.2264C³). The wheel-referred rate is k_ARB = k_end·MR_a².

**[DOC] stock ND bars** (search excerpt of a 2016 vendor post, forum.miata.net t=603931, **not read**: Cloudflare; → **RR-094**, low):
- Front: hollow, d = 0.90 in, wall t = 0.09 in, R = 9.06 in, C = 9.28 in, L = 36.81 in.
- Rear: solid, d = 0.44 in (11.2 mm), R = 5.25 in, C = 6.75 in, L = 32.00 in. Another excerpt says 11.2 mm or 12.1 mm depending on the suspension package. Racing Beat (excerpt, 403) gives the stock rear as 0.433 in.
- R/C/L are not defined in the excerpt. They are read here as effective arm, actual arm length and torsion length (ASSUMED).

Cross-checks that were read: roadster.blog ND sway-bar roundup (2015-09-11, **RR-096**): AutoExe solid 23 mm front = "1.40×" stock, and Cusco solid 14 mm rear = "3.25×" stock. Solving (d/d_stock)⁴ for an equivalent solid stock bar gives ≈ 21 mm front and 10.4 mm rear. The rear is consistent with 11 mm solid; the front equivalent is consistent with a hollow 0.90 × 0.09 in bar of similar geometry. Flyin' Miata ND bars (product page, read 2026-12-18, **RR-095**): front tubular 1.125 in × 0.188 in wall, rear solid 0.625 in, *"designed … to keep the same handling balance as your stock sways."*

**[DOC] Cup car:** the front bar is the Flis adjustable P/N 0000-04-5606-FT (VERIFIED), bushing bore 1.25 in (PUBLISHED-INCOMPLETE). Diameter, wall, arm lengths and hole positions are not published. The rear bar is stock Mazda (VERIFIED).

**[THEORY] working**
| | stock front | stock rear |
|---|---|---|
| J | 0.03803 in⁴ | 0.00368 in⁴ |
| k_θ = GJ/L | 11 881 lbf·in/rad | 1 322 lbf·in/rad |
| k_end rigid / with arm bending (f) | 144.7 / **112.9 lbf/in** (0.78) | 48.0 / **35.0 lbf/in** (0.73) |
| link MR_a | 0.5 (RR-053 excerpt "≈0.5:1", ESTIMATED) | 0.75 (**ASSUMED**, range 0.6–0.9; no source) |
| k_ARB at wheel | 4 942 N/m | 3 445 N/m |
| K_φ = k_ARB t² | **11 050 N·m/rad** (193 N·m/deg) | **7 800 N·m/rad** (136 N·m/deg) |

Checks: a forum excerpt gives the stock rear bar as "41 lb/in" (not read), against 35–48 here. The MotoIQ figures of 263/89 lbf/in are for the NA chassis and are not comparable.

Cup front bar: OD 1.25 in (= bushing bore, ASSUMED) on stock arm geometry (ASSUMED). The wall is UNKNOWN, so the bar is scaled by (d_o⁴ − d_i⁴) against the stock bar:
| wall | × stock | K_φ,f (N·m/rad) |
|---|---|---|
| 0.120 in | 3.62 | 40 000 |
| 0.156 in | 4.30 | **47 600** |
| 0.188 in (FM ND wall) | 4.80 | 53 000 |
| solid | 6.30 | 69 700 |
Hole position changes R. Within a ±15 % lever range the rate moves by about ±30 %.

**Balance check (THEORY, roll centres at ground, rigid tyres):** with MR 0.67/0.88, spring roll stiffness is front 43 900 and rear 46 100 N·m/rad. Adding 47 000 front and 7 800 rear bars gives elastic LLTD_front ≈ 0.63 and a roll gradient ≈ 2.0 deg/g (≈ 1.7 deg/g once roll centres of 0.05–0.10 m are included). Both are plausible for a road-derived spec racer. Nothing to validate against yet.

**Proposals**
- `arb_front_stiffness` = **47 000 N·m/rad**, ESTIMATED, range 30 000–70 000, confidence **low**. Default link position = middle hole (ASSUMED). Ask Flis/Mazda Motorsports for the bar drawing or rate per hole (gap G-04).
- `arb_rear_stiffness` = **7 800 N·m/rad**, ESTIMATED, range 5 000–11 200 (rear link MR 0.6–0.9; the 12.1 mm-bar variant gives 10 700), confidence low-medium. Confirm which stock rear bar the Cup car (ND2 Club-based) carries.

**[SIM] affects** roll gradient, LLTD and so understeer/oversteer balance, transient roll, and single-wheel bump coupling. 0 → non-zero is a large change: the ARB code path has only been tested with unit-test values. It does not bear directly on KL-022.

**Home:** DB (car data); add the per-hole rates later as a setup table. **Register:** RR-094 to RR-096.

---

## 3. suspension.bump_stop_gap_from_static and suspension.bump_stop_rate_factor

**[DOC]** The Cup Penske coilover (RR-098, read) uses Mazda bump rubber **P/N F151-28-775B** on the shaft under the upper mount, with Penske spacer DS-MX5CUP ("bump rubber support"). Exposed shaft at full extension is 4.470 in front (113.5 mm) and 4.93 in rear (125.2 mm), matching the DB. The rubber's free length, rate curve and the static shaft position are **not published**. The TSB says the high-speed "HARD" setting "may not be as compliant over curbs", which says nothing about gap.

**[THEORY]** Bound only: wheel travel from full droop to metal-to-metal ≤ shaft stroke / MR = 113.5/0.67 ≈ 170 mm front and 125.2/0.88 ≈ 142 mm rear. The gap to the rubber is that stroke, minus the rubber length, minus the droop-to-static travel. Both are UNKNOWN, so no number can be derived. Polyurethane jounce bumpers are progressive (exponent > 1). The linear 10 × k_w placeholder is a simplification.

**Proposals**
- `bump_stop_gap_from_static` = **0.05 m, ASSUMED** (keep), confidence low. The DB entry `wheel_travel_and_bump_stop_gap` stays UNKNOWN. Note: with MR_f = 0.67, k_w,f halves, so the same 50 mm gap is reached at about half the load. Check after the MR change that the stop is not hit in normal braking (log `compression − d₀` in the braking tests).
- `bump_stop_rate_factor` = **10, ASSUMED** (keep). Recommend that simulation-engineer consider an absolute progressive rate (N/m and exponent) instead of a multiple of k_w, so that a change of MR or spring does not silently change the bump-stop stiffness.
- Data route: measure the F151-28-775B rubber (length, force–deflection) or ask Penske/Flis. Proposed register **RR-098**: the part number becomes VERIFIED.

**[SIM] affects** kerb strikes, large bumps and heavy braking dive (bigger now that the front is softer), and the max-load clamp on the tyre. No effect on KL-022.

**Home:** DB (car data, ASSUMED).

---

## 4. suspension.damping_ratio_bump and suspension.damping_ratio_rebound

**[DOC]** Flis/Mazda TSB #2024-11-25 "Required Penske dampers" (RR-097, PDF read 2026-12-18) has the dampers required in Mazda MX-5 Cup from 2025: front 0000-04-5630, rear 0000-04-5640. Low-speed compression and rebound bleed are adjustable over 12 clicks (clockwise harder); the high-speed compression lever has two positions, SOFT and HARD. Recommended start: *"6 Compression Bleed / 6 Rebound Bleed and Soft on the High Speed"*. Page 3: **"Typical Force Vs. Velocity Front Damper"** and **"… Rear Damper"**, from Penske dyno files (`F4 194415 …`, `R4 194415 …`, settings HS-2/HS-6, LSC 0–12, RB 0–12). Velocities are in in/s (0–2 and 0–9.8 in/s) and forces in lbf. These are shaft (damper) values.

**Reading the plots** (read from the image, ±10 lbf). Sign convention: the positive branch moves with the HS *compression* lever and not with the RB clicks, so positive = compression (inferred, medium confidence). HS-6 has the lower compression curves on both axles, so it is read as SOFT (inferred). Values are mid-bundle, near the recommended 6/6/SOFT.

| | 1 in/s | 2 in/s | ≈ 9.8 in/s |
|---|---|---|---|
| Front compression (HS-6) | ≈ 100 lbf | ≈ 140 | ≈ 235 |
| Front rebound | ≈ −110 (−85…−120 by click) | ≈ −145 | ≈ −325 (−310…−340) |
| Rear compression (HS-6) | ≈ 75 | ≈ 107 | ≈ 155 |
| Rear compression (HS-2) | ≈ 145 | ≈ 150 | ≈ 200 |
| Rear rebound | ≈ −85 | ≈ −95 | ≈ −180 |

The curves are digressive, with a knee near 1–2 in/s (25–50 mm/s). The LSC/RB clicks spread the curves less than the HS lever does. Curiously, rear rebound is no stronger than rear compression. That is unusual, so the sign reading is flagged.

**[THEORY] working.** Shaft damping as a secant at 2 in/s (0.0508 m/s), which suits body motion (roll, pitch, heave): front c_d = 12 260 (bump) / 12 700 (rebound) N·s/m, rear 9 370 / 8 320 N·s/m. Wheel-referred c_w = c_d·MR². The sim's critical damping is c_cr = 2√(k_w m_c), with m_c the full static corner mass (CarSpec.cs). So
ζ = c_d·MR² / (2√(k_s MR² m_c)) = c_d·MR / (2√(k_s m_c)), linear in MR.

| | front (MR 0.67) | rear (MR 0.88) |
|---|---|---|
| c_cr | 6 775 N·s/m | 6 620 N·s/m |
| ζ bump, secant 2 in/s | **0.81** | **1.10** |
| ζ rebound, secant 2 in/s | **0.84** | **0.97** |
| ζ, secant 1 in/s (bump/reb) | 1.16 / 1.27 | 1.54 / 1.74 |
| ζ above knee, slope 2→9.8 in/s (bump/reb) | 0.14 / 0.27 | 0.13 / 0.22 |

**Proposals**
1. **Car data into the DB:** new entries `suspension.damper_fv_front_typical` and `…_rear_typical` (tables of shaft velocity [m/s] against force [N], at 6/6/SOFT and also HS-HARD), PUBLISHED-INCOMPLETE ("typical", read off a plot), RR-097. The sim (or a later bilinear model, suspension.md §3.2) derives its coefficients from these and MR.
2. **Stage-1 linear damper:** ζ_bump = **0.80 front / 1.10 rear**, ζ_rebound = **0.85 front / 1.00 rear**, ESTIMATED, confidence medium-low (depends on the MR estimate, the plot reading and the sign inference). That needs per-axle keys (a CarSpec change by csharp-developer, after the architect agrees). If one value per key must stay: bump **0.95**, rebound **0.90**. These replace the ASSUMED 0.5/0.7, which are now known to be low for body motion.
3. Known consequence (record in KNOWN_LIMITATIONS): a linear damper with low-speed ζ ≈ 0.8–1.1 **over-damps kerb and bump inputs by about 3–6 times** compared with the real digressive curve. A bilinear damper (knee ≈ 0.04 m/s shaft) is the next model step; data now exists for it.

**[SIM] affects** body roll/pitch/heave settling, transient load transfer, kerb behaviour, and T-NUM-11 (the damped-frequency oracle changes). For KL-022(a), higher pitch damping should reduce the rock-back after a stop, but this needs re-running.

**Home:** F–v tables → DB (car data); ζ → derived values computed in CarSpec, not stored as car data.

---

## 5. tyre.wheel_spin_inertia

**[DOC]** No published mass for the Rays forged 17×7.5 Cup wheel (P/N 0000-04-5806) or for the Michelin Pilot Sport Competition 20/61-17. Context only (excerpt, not read): Mazda Motorsports lists the Rays ZE40-based forged **15×8** Spec Miata wheel at 13.2 lb (6.0 kg) (**RR-101**). Front disc 310 × 28 mm two-piece (RR-048, excerpt). Rear disc 11 in solid (RR-005); a DRI listing gives 280 mm (RR-099).

**[THEORY] working** (I = Σ m·r², annulus I = m(r_i² + r_o²)/2). Masses are **ASSUMED** with stated ranges; radii come from the DB and the rim size.
| Part | Mass (ASSUMED) | Radii | I (kg·m²) |
|---|---|---|---|
| Tyre (20/61-17 slick) | 9 kg (8–10) | 0.216–0.305 m | 0.629 (0.56–0.70) |
| Wheel, forged 17×7.5 | 7.5 kg (7–8.5): 70 % barrel at 0.205 m, 30 % centre disc to 0.19 m | | 0.262 (0.24–0.30) |
| Front disc + hat | 4.5 kg ring 0.095–0.155 m + 0.6 kg hat | | 0.077 |
| Rear disc | 4.0 kg ring 0.085–0.140 m | | 0.054 |
| Hub, studs | 1.5 kg at ≈ 0.06 m | | 0.003 |
| Rear half-shaft + CV (rear only) | | | ≈ 0.006 |
| **Total** | | | **front 0.97, rear 0.95** (range 0.85–1.10) |

**Proposal.** **0.96 kg·m²** for all four wheels (the sim has one value), ESTIMATED, range 0.85–1.10, confidence medium-low (the tyre mass dominates and is ASSUMED). Gear-train and engine inertia reflected through the driveline are separate (`transmission.driveline_inertias`, engine inertia). Also propose `tyre.wheel_mass` stays UNKNOWN until weighed; the 7.5 + 9 kg here are working assumptions, not DB values.

**[SIM] affects** wheel spin-up/lock rate, ABS-free lock-up onset, the low-speed tyre damping (Mx5T1.cs uses I_w) and the T-NUM wheel-spin stability margin. The change from 1.0 is −4 %, negligible for KL-022.

**Home:** DB (car data, ESTIMATED). Ask Mazda Motorsports/Michelin for the wheel and tyre masses (cheap to obtain: weigh one).

---

## 6. tyre.rolling_resistance_coeff

**[DOC]** Wikipedia "Rolling resistance", coefficient table (read 2026-12-18; secondary, cites primary measurements): *"0.0062 to 0.0150 Car tire measurements"*; *"0.0100 to 0.0150 Ordinary car tires on concrete"*; EU label class A ≤ 0.0065 (**RR-100**). Gillespie (RR-029) is still unread. No figure for the Michelin slick. Race compounds are high-hysteresis, which raises f_r, and slicks at 1.5–2.0 bar sit at the low-pressure end.

**Proposal.** **f_r = 0.012**, ESTIMATED, range 0.010–0.020, confidence low-medium. Constant with speed (ASSUMED; Gillespie's speed term is to be added if RR-029 confirms it).

**[THEORY] effect.** F_rr = 0.012 × 11 009 N = 132 N, so coast-down deceleration ≈ 0.12 m/s² (aero off). Per wheel at rest the moment is f_r·F_N·R₀ ≈ 0.012 × 2750 × 0.305 ≈ 10 N·m, smoothed by tanh over 0.1 m/s.

**[SIM] affects** coast-down (currently too long, KL-023), fuel/energy bookkeeping (T-NUM-6 non-conservative power) and low-speed creep. For KL-022(a) it adds a small resisting moment (≈ 10 N·m per wheel, against hundreds of N·m of brake), so it is not a fix.

**Home:** DB (tyre data, ESTIMATED).

---

## 7. brakes.brake_torque_max_front_per_wheel and _rear_per_wheel

Model from brakes.md §2.3: T = μ_pad·p·A_eff·r_eff = K_b·p.

**[DOC]**
- Front: Brembo Racing 4-piston opposed (VERIFIED as 4-piston). Search excerpts of the Mazda Motorsports Brembo spotlight (RR-048; host unreachable twice in the browser on 2026-12-18) list **"30mm caliper piston rebuild seals" P/N 0000-03-5441** and **"36mm" P/N 0000-03-5444**, and calipers 0000-03-5442/-5443. Read as one 36 mm and one 30 mm piston per side (PUBLISHED-INCOMPLETE, low: excerpt only). Disc 310 × 28 mm (excerpt). Mazda Motorsports also says the piston sizing was chosen *"to work with the OEM ABS / variable proportioning"*.
- Rear: OEM ND single-piston floating caliper (ASSUMED retained). A DRI 4204130 aftermarket listing for the ND (autodoc excerpt, not read, **RR-099**) gives **piston 38 mm, disc 280 mm**. The same catalogue page shows 32 and 43 mm calipers for other fitments.
- Pad μ (PAGID 0000-03-5106-61 / -5116-29), master cylinder, pedal ratio, booster: UNKNOWN (unchanged from brakes.md).

**[THEORY] working**
- A_eff,f = 2·π/4·(0.036² + 0.030²) = 3.449×10⁻³ m². A_eff,r = 2·π/4·0.038² = 2.268×10⁻³ m².
- r_eff (ASSUMED pad heights): front 0.128 m (310 mm disc, ≈ 48 mm pad), rear 0.118 m (280 mm disc, ≈ 40 mm pad).
- μ_pad = 0.45 ASSUMED (range 0.40–0.55, typical race-pad band; no PAGID figure for these P/Ns).
- K_b,f = 1.99×10⁻⁴ and K_b,r = 1.20×10⁻⁴ N·m/Pa, so **hardware bias β = 0.62** at equal pressure (it does not depend on μ if front and rear pads have equal μ).
- p_max at full pedal = **100 bar** ASSUMED (typical boosted road-car panic stop; no ND figure found). Then T_f = **1990 N·m** (1720–2500 over the μ range) and T_r = **1200 N·m** (1040–1510).
- Lock torques (THEORY, R_e 0.30 m): μ = 1.0 gives front 1180 / rear 471 N·m, β* = 0.715; μ = 1.3 gives 1660 / 487, β* = 0.773.
- **Consequence:** with β = 0.62 < β*, the **rears lock first** at about 40 bar while the fronts need about 60–85 bar. On the road ND the EBD inside the ABS unit (VERIFIED present, RR-012) limits rear pressure. The stage-1 sim has neither ABS nor EBD (KL-023), so the hardware rear torque would make it spin under braking.

**Proposals**
- `brake_torque_max_front_per_wheel` = **2000 N·m**, ESTIMATED (built on PUBLISHED-INCOMPLETE pistons, ASSUMED r_eff, μ and p_max), range 1700–2500, confidence low. It locks the fronts at about 59 % pedal on the μ = 1 provisional tyre (margin 1.69). Better still: put the inputs in the DB (piston diameters, r_eff, μ_pad, p_max, each tagged) and let CarSpec compute T_max.
- `brake_torque_max_rear_per_wheel`: record the **hardware value 1200 N·m ESTIMATED** in the DB, but the sim value is **670 N·m ASSUMED effective (EBD-limited)**, giving β = 0.75. That is front-first up to μ ≈ 1.18, close to ideal near the provisional μ. This is a **calibration standing in for EBD** and must get a DECISIONS.md entry (CLAUDE.md: no hidden tuning constants). It is to be removed when EBD/ABS is modelled (ADR-024).
- **KL-022(a):** holding torque at 50 % pedal rises from 750 to 1000 N·m front and from 300 to 335 N·m rear. The rear slip that caused the 3.5–3.7 mm roll-back is only slightly relieved (+12 %). Do not expect T-NUM-9 to pass from the brake values alone. The stored-tyre-force release (KL-021/022) is the main cause, and the higher pitch damping (§4) and softer front (§1) also change it. Re-run after all changes together.

**[SIM] affects** stopping distance, lock-up onset, bias/stability under braking, trail-braking, FFB lightening under lock, and KL-022(a).

**Home:** inputs and hardware torques → DB. The 670 N·m effective rear → `config/sim/` (or a DB entry clearly tagged ASSUMED-calibration) until EBD exists.

---

## 8. engine.idle_controller_band and engine.idle_throttle_max

**[DOC]** The Cup engine runs a sealed Bosch ECU (RR-007). Its idle strategy and target are not published. The DB `engine.idle_speed` = 900 rpm is ASSUMED. KL-023 speaks of an "850 target" with the sim settling at ≈ 808 rpm. **That target conflicts with the DB's 900 rpm; project-manager or simulation-engineer should reconcile it.**

**Classification.** Both are **parameters of the sim's own stand-in controller**: a proportional gain stored as its reciprocal, and a throttle clamp. They are not properties of the car, so ADR-018 status tags do not apply in the usual sense. Proposal:
- Move both to **`config/sim/sim_settings.json`**, e.g. `engine_idle.controller_band_rad_s` and `engine_idle.throttle_max`, with a note "SIM-SETTING: controller tuning, not vehicle data; real ECU idle logic UNKNOWN". Remove them from the TEST-VALUE list and the HUD TEST-VALUE count. KL-024 then drops from 13 to 11 values (or fewer once §1–7 are approved).
- Values: keep **100 rad/s** and **0.15** for now. Droop from a P-only controller is u_ss·band. With the observed ≈ 92 rpm (9.6 rad/s) droop, u_ss ≈ 0.096. A band of 20 rad/s would cut the droop to about 18 rpm, but loop stability with the throttle time constant must be checked first. A small integral term (PI) is the cleaner fix. Both choices belong to simulation-engineer/powertrain-engineer (a DECISIONS.md entry), not to the parameter DB.
- `engine.idle_speed` itself **is** car behaviour: it stays in the DB as ASSUMED until a Cup idle rpm is found (data logs, Flis).

**[SIM] affects** idle rpm, stall avoidance on launch and in slow corners, and engine braking at very low speed. No effect on KL-022.

---

## 9. Proposed register entries (not applied; ids RR-091 onward)

| ID | Title | Author / org | URL | Date | Type | Status / reliability | Key content | Used for |
|---|---|---|---|---|---|---|---|---|
| RR-091 | Too good to be true? Custom-built coil-overs at off-the-shelf prices | A. Hollis, Grassroots Motorsports | https://grassrootsmotorsports.com/articles/inexpensive-custom-coil-overs/ | June 2023 issue (web 2026-07-25) | Secondary (ND road car, same arms) | Read in browser 2026-12-18; medium-low (method not stated) | ND MR 0.65 front, 0.88 rear | motion_ratio_front (and rear) |
| RR-092 | What is Miata suspension geometry? Explained by generation | Underground Dynamics | https://www.undergrounddynamics.com/blogs/news/what-is-miata-suspension-geometry-explained | 2026-08-23 | Secondary (shop blog, all generations) | Read 2026-12-18; low | Front shock on lower arm; front MR ≈ 0.7 | motion_ratio_front (corroboration) |
| RR-093 | What are motion ratios? | Dežru Performance Suspension | https://dezrususpension.com/learn-stuff/motion-ratios | n/a | Tertiary (vendor education) | Read 2026-12-18; low ("approximate") | ND ≈ 0.65–0.70 | corroboration only |
| RR-094 | ND Swaybar Width and Arm Length (vendor post) | forum.miata.net (Karcepts post) | https://forum.miata.net/vb/showthread.php?t=603931 | 2016 | Secondary (forum, vendor measurement) | **Not read — to verify** (search excerpt; Cloudflare) | Stock ND front hollow 0.90×0.09 in, R 9.06, C 9.28, L 36.81 in; rear solid 0.44 in, R 5.25, C 6.75, L 32.00 in | ARB F/R ESTIMATE |
| RR-095 | Flyin' Miata ND sway bar set | Flyin' Miata | https://flyinmiata.com/products/nd-flyin-miata-sway-bars | n/a (accessed 2026-12-18) | Secondary (vendor) | Read 2026-12-18; medium for its own parts | FM front 1.125 in tube, 0.188 in wall; rear solid 0.625 in; "same handling balance as stock" | ARB wall-thickness range |
| RR-096 | MX-5 Roadster ND sway bars (aftermarket roundup) | roadster.blog | https://www.roadster.blog/2015/09/mx-5-roadster-nd-sway-bars.html | 2015-09-11 | Secondary | Read (via fetch) 2026-12-18; low-medium | Aftermarket diameters with stiffness ratios vs stock (AutoExe 23 mm = 1.40×, Cusco 14 mm rear = 3.25×) | ARB cross-check |
| RR-097 | Mazda MX-5 Cup TSB #2024-11-25 — Required Penske dampers | Flis Performance | https://flisperformance.com/wp-content/uploads/2024/11/ND2-TSB-2024-11-25-Penske-Damper-Required.pdf | 2024-11-25 | **Primary** | Read (PDF) 2026-12-18; high for parts/adjusters, medium for curves (read off a plot) | P/Ns 0000-04-5630/-5640; LS 12 clicks C/R; HS 2-position; start 6/6/SOFT; typical F–v plots front/rear | damper curves, damping ratios |
| RR-098 | MX-5 Cup Adjustable Coilover Shocks, REV1 (user manual) | Mazda Motorsports by Penske Racing Shocks (hosted by Flis) | https://flisperformance.com/wp-content/uploads/2025/01/MX-5-CUP-ADJUSTABLE-COILOVER-REAR-DAMPER-USER-MANUAL.pdf | REV1 (file 2025-01) | **Primary** | Read (PDF) 2026-12-18; high | Bump rubber Mazda P/N F151-28-775B; overall length front **19.050 in** / rear 19.51 in; exposed shaft 4.470 / 4.93 in; 12-click bleed adjusters, "−6 clicks" start | bump stop P/N; **flags DB front damper length 19.35 in** |
| RR-099 | DRI 4204130 brake caliper, rear right, Mazda MX-5 ND | DRI via autodoc.co.uk | https://www.autodoc.co.uk/dri/14574565 | n/a | Secondary (aftermarket catalogue) | **Not read — to verify** (search excerpt) | Rear caliper piston 38 mm; disc 280 mm | rear brake gain |
| RR-100 | Rolling resistance (coefficient table) | Wikipedia | https://en.wikipedia.org/wiki/Rolling_resistance | accessed 2026-12-18 | Tertiary (cites primary) | Read 2026-12-18; low-medium | Car tyres 0.0062–0.015; ordinary car tyres on concrete 0.010–0.015 | f_r range (until RR-029 read) |
| RR-101 | Rays Engineering ZE40-based forged wheels for Spec Miata | Mazda Motorsports | https://www.mazdamotorsports.com/2026/04/27/rays-engineering-ze40-based-forged-wheels-for-spec-miata-performance-applications/ | 2026-04-27 | Primary (marketing; other wheel) | **Not read — to verify** (excerpt; host unreachable) | Forged 15×8 wheel 13.2 lb | wheel-mass context only |
| RR-102 | The actual S2000 suspension motion ratios (thread; SakeBomb Garage ND post) | s2ki.com | https://www.s2ki.com/forums/s2000-brakes-suspension-249/actual-s2000-suspension-motion-ratios-1160445-printthread/ | 2016 | Secondary (forum, vendor) | **Not read — to verify** (excerpt; 403) | ND rear MR ≈ 0.86 | rear MR corroboration |
| RR-103 | FrankenMiata – Handling with a hacksaw | D. Coleman, MotoIQ | https://motoiq.com/frankenmiata-handling-with-a-hacksaw/ | ≈ 2009–10 | Secondary (**NA chassis**) | Read p.1 2026-12-18 | NA MR 0.69/0.75 measured; ARB method | method context only (ADR-010: no NA values) |

**Amendment to RR-048** (Brembo spotlight): add "excerpt lists 30 mm seals P/N 0000-03-5441, 36 mm seals P/N 0000-03-5444, calipers 0000-03-5442/-5443; host still unreachable 2026-12-18 (browser, twice)".
**Amendment to RR-053:** "front '1-to-1' claim contradicted by RR-091 to RR-093; recommend marking it superseded for MR."

## 10. Proposed DB changes (for technical-researcher on director approval; not applied)

1. `suspension.motion_ratio_front`: null/UNKNOWN → 0.67 ESTIMATED, refs RR-091 to RR-093, confidence medium-low, range 0.65–0.71.
2. (optional) `suspension.motion_ratio_rear`: 0.9 ASSUMED → 0.88 ESTIMATED, RR-091 (RR-102).
3. `suspension.arb_front_stiffness` → 47 000 N·m/rad ESTIMATED (RR-094 to RR-096, working in §2); `arb_rear_stiffness` → 7 800 N·m/rad ESTIMATED.
4. New `suspension.bump_stop_part` = "Mazda F151-28-775B" VERIFIED (RR-098); new `suspension.bump_stop_gap_from_static` = 0.05 m ASSUMED; `bump_stops` text unchanged.
5. New `suspension.damper_fv_front_typical`, `…_rear_typical` tables (§4 values, SI), PUBLISHED-INCOMPLETE (RR-097); `damper_force_velocity` text → "Penske typical curves RR-097; stage 1 linearised at 2 in/s shaft".
6. **Correct** `suspension.damper_overall_length_front` 19.35 → 19.050 in, VERIFIED-from-drawing (RR-098), after the director checks the RR-002 p.41 figure it came from.
7. `tyre.wheel_spin_inertia` → 0.96 kg·m² ESTIMATED (§5 working). `tyre.rolling_resistance_coeff` → 0.012 ESTIMATED (RR-100).
8. Brakes: `front_piston_diameters` → [0.036, 0.030] m per side, PUBLISHED-INCOMPLETE (RR-048 excerpt); `rear_piston_diameter` → 0.038 m PUBLISHED-INCOMPLETE (RR-099); `front_effective_radius` 0.128 m, `rear_effective_radius` 0.118 m ESTIMATED; `pad_friction_front/rear` 0.45 ASSUMED; `max_line_pressure` 1.0e7 Pa ASSUMED; `rear_disc_diameter` 11 in ASSUMED → 0.280 m PUBLISHED-INCOMPLETE (RR-099 agrees with RR-005's 11 in). New derived `brake_torque_max_front_per_wheel` 2000 N·m ESTIMATED and `brake_torque_hardware_rear_per_wheel` 1200 N·m ESTIMATED.
9. Sim settings (not DB; owner simulation-engineer): `brake_rear_effective_max_ebd_standin` 670 N·m (ASSUMED calibration, DECISIONS entry), `engine_idle.controller_band_rad_s` 100, `engine_idle.throttle_max` 0.15.

## 11. Plain-language summary (for the owner)

The sim has been running on placeholder numbers for 13 car settings. For most of them I found real data or could work out a reasoned estimate:
- **The front springs are less stiff at the wheel than we assumed.** The front shock is mounted part-way along the lower arm, not at the wheel, so the wheel feels only about 45 % of the spring's stiffness. The front and rear then bounce at almost the same rate (≈ 2 Hz), which is what a race-car designer would aim for.
- **Penske published typical shock curves for the Cup car.** They show the car is damped much more firmly at slow body movements than the placeholders assumed, and much more softly over sharp bumps.
- **The anti-roll bars are no longer zero.** I estimated the stock rear bar from its measured size. The Cup front bar is a Flis part whose wall thickness isn't published, so its stiffness is only good to about ±40 %.
- **The brakes:** the front brake can produce about 2000 N·m per wheel at a hard pedal. The rear hardware is strong enough that, without the road car's electronic brake-force distribution, the rears would lock first. Until that electronics is modelled, the sim limits the rear to 670 N·m and the decision is written down.
- The **idle controller numbers** are not car data at all. They are settings of our own software, so they should move to the sim settings file.

None of this is validated against the real car. Each value says where it came from and how sure we are.
