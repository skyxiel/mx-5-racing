# Steering ratio and front steering geometry (ND MX-5 / MX-5 Cup)

Owner: `brake-steering-engineer`, with `suspension-engineer` input on front kingpin geometry. Written 2026-12-18. Status: **proposal for director review**. Nothing here changes the parameter DB, `stage1_test_values.json` or `RESEARCH_REGISTER.md` (ADR-019). `steering.md` is unchanged; this file adds the geometry it lists as UNKNOWN (steering.md §1, §7).

Status tags: ADR-018. Register ids `RR-0xx` are existing entries; **RR-071 … RR-077 are proposed** here (§7), numbered above RR-070 (the highest id proposed so far, in `road_test_reference.md` §6). Signs: ISO 8855 per `PHYSICS_MODEL.md` and steering.md §3.2 (δ + = left; M_k + = tends to steer left).

Labels: **[DOC]** documented for the real car · **[THEORY]** physics prediction · **[SIM]** what the simulator does · **[UNVERIFIED]** unconfirmed.

Reference car: 2025-MY ND2 Cup car, OEM 2023 rack NA1J-32-110F (RR-012, ADR-022), rack "as supplied" (RR-001 Art. 3.12.13f).

---

## 1. Summary of proposals

| Item | Proposed value | Status | Source |
|---|---|---|---|
| `steering_ratio` (on-centre overall) | **15.5** (keep) | VERIFIED road ND 2016 & 2019 → for the Cup car **PUBLISHED-INCOMPLETE** (rack part-number identity with the road spec not confirmed) | RR-005, RR-071 |
| Mean effective ratio, centre → lock | 13.9 (derived) | ESTIMATED | RR-072, RR-005 |
| Max road-wheel angle inner / outer | 37°42′ / 32°06′, ±3° | PUBLISHED-INCOMPLETE (road ND1 2016 manual, used for the 2023 rack) | RR-072 |
| Ackermann at full lock | ≈ 54 % (very uncertain, see §2.4) | ESTIMATED | derived from RR-072 |
| Turning circle kerb-to-kerb | 9.39 m dia. (30.8 ft) | VERIFIED (road ND 2016) | RR-071 |
| Turning circle wall-to-wall | 10.4 m | PUBLISHED-INCOMPLETE (unsourced secondary) | RR-076 |
| Kingpin inclination (SAI) | **13°53′ = 0.2423 rad** | PUBLISHED-INCOMPLETE ("reference value", road ND1 manual) | RR-072 |
| Caster (road spec) | 7°24′ … 8°18′ ±1° (depends on ride height) | VERIFIED road ND 2016 (manual mirror) | RR-072 |
| Caster (Cup car) | **8.3° = 0.1449 rad** (lowest-height band); adjustable | ESTIMATED | RR-072, RR-011 |
| `steering.mechanical_trail` | **0.044 m** (range 0.039–0.046) | ESTIMATED | §3.2 |
| `steering.scrub_radius` | **+0.015 m** (sensitivity 0 … +0.030) | ESTIMATED | §3.3 |
| Spindle offset at wheel-centre height | ≈ 0.089 m (derived from the scrub estimate) | ESTIMATED | §3.4 |
| Static toe F / R (Cup start) | 1.5 mm out per wheel F / 1 mm in per wheel R | PUBLISHED-INCOMPLETE (2019 guide, measurement diameter not stated) | RR-073 |
| Static camber F / R (Cup start) | −2.8° / −3.0° | PUBLISHED-INCOMPLETE (2019 guide; within Michelin limits RR-004) | RR-073 |
| EPS in the Cup car | OEM dual-pinion EPAS retained; Cup calibration UNKNOWN | VERIFIED (retained) / UNKNOWN (map) | RR-001, RR-071, RR-012 |

---

## 2. Ratio, lock and turning circle

### 2.1 What is published

- **[DOC] Mazda USA, 2016 MX-5 Features & Specs** (RR-071, primary, read 2026-12-18 by local text extraction of the PDF): steering "Rack-and-pinion"; power assist "Double pinion electric power assist (DP-EPAS)"; overall steering ratio "15.5:1"; turns lock-to-lock "2.7"; turning circle "curb-to-curb … Diameter 30.8 ft / Radius 15.4 ft"; front suspension double wishbone; wheelbase 90.9 in; front track 58.9 in. Same ratio and turns as the 2019 sheet (RR-005).
- **[DOC] 2016 ND shop manual, "Front wheel alignment" (SM352850)** (RR-072, Mazda manual on a third-party mirror, read 2026-12-18), "Specification (Unloaded Condition)": steering angle [tolerance ±3°] **inner 37°42′, outer 32°06′**; steering axis inclination (reference value) **13°53′**; caster [±1°] by vehicle height, camber [±1°] by vehicle height; total toe-in 1.6 ± 4 mm at the tyre (0°09′ ± 20′); left–right caster and camber difference within 1°. Steering-angle adjustment is the tie-rod dimension L = 49.8–63.8 mm.
- **[DOC, secondary] roadster.blog ND technical specification, 2015-11-17** (RR-076, unsourced summary, UK units): "Double Pinion Electric Power Assist", "Minimum Turning Circle (Wall-To-Wall) (m) 10.4", 2.7 turns, 15.5:1.
- **[DOC] Variable ratio:** no source states whether the ND rack is constant- or variable-ratio. **UNKNOWN.** No ratio is published for the 2023 rack NA1J-32-110F or the 2024 rack.
- **[DOC] 2024 change** (RR-055, Mazda USA 2024 pricing release, search excerpt only): "a new steering rack", "revised internally, resulting in reduced friction", with new EPAS software. Not relevant to the reference car (2023 rack), but it shows rack friction is a known Mazda tuning item.

### 2.2 Inference chain

1. Wheel lock each side: δ_H,lock = 2.7 turns / 2 = 486° (8.482 rad). Status ASSUMED in the DB; 2.7 is a rounded published figure.
2. Constant ratio 15.5 → mean road-wheel lock 486 / 15.5 = **31.4°**.
3. Manual lock angles: mean (37°42′ + 32°06′)/2 = **34.9°**. With 486° at the wheel this is an average ratio of 486 / 34.9 = **13.9**, 10 % quicker than 15.5. Conversely, a constant 15.5 would need 3.0 turns lock-to-lock to reach 34.9°.
4. Possible explanations, none verified: (a) a variable-ratio rack, quicker off centre (common on EPS racks); (b) linkage nonlinearity (steering-arm angularity makes dδ/dx_r grow towards lock, especially on the inner wheel); (c) 2.7 rounded down from ~2.8; (d) the ±3° tolerance. (a) and (b) are not separable without the rack c-factor or a measured δ(δ_H) curve.
5. **Kerb-to-kerb check.** Published radius 4.694 m. If kerb-to-kerb is measured at the outer front tyre's contact centre (low-speed, no slip, rear axle as pivot line), R = L / sin δ_o gives **δ_o = 29.5°** (30.2° if measured at the outer sidewall, 0.1 m further out). The manual's nominal 32°06′ gives R = 4.35 m (8.69 m dia.). So the published circle sits at the low edge of the ±3° lock tolerance (29.1°); the gap may come from the measurement definition (SAE vs JIS, not confirmed from a source), tyre slip at lock, or as-built lock below nominal. Treat both as consistent within tolerance, not as a cross-check.
6. **Wall-to-wall** 10.4 m (radius 5.2 m) adds front-overhang sweep (~0.5 m beyond the tyre path): plausible, not used by the sim.

**[SIM] Recommendation.** Keep `steering_ratio` = 15.5 as the **on-centre** ratio: it is what sets FFB rim torque and response in normal driving (|δ_H| < ~90° at speed). Note the 13.9 average in the DB entry. If the end-stop angle matters (hairpins, parking), a later model can use a two-slope or table δ_m(δ_H) passing through 15.5 at centre and 34.9° at 486°; that needs a measurement (owner or Flis) before it is more than a guess.

### 2.3 Ackermann at lock

[THEORY] Ideal outer angle for inner δ_i: cot δ_o,ideal = cot δ_i + t_kp / L, with L = 2.310 m (RR-005/RR-001), t_kp ≈ 1.495 − 2 × 0.015 = 1.465 m (§3.3).
- δ_i = 37.70° → δ_o,ideal = 27.4°. Actual outer 32.1°.
- Ackermann percentage A = (δ_i − δ_o) / (δ_i − δ_o,ideal) = 5.6 / 10.3 = **54 %** (53.6–55.3 % for t_kp from 1.495 to 1.435 m).

### 2.4 Caveat

The ±3° tolerance on each angle allows anything from strongly anti-Ackermann to over 100 %, so 54 % is **ESTIMATED** from nominal values only and says nothing about Ackermann at racing angles (≤ 5° road-wheel), which is set by the steering-arm geometry and is UNKNOWN. Proposal: keep `ackermann_fraction` as a sweep parameter; add 0.54 as the "nominal at lock" sweep point, not as a replacement default. At racing angles the Ackermann effect on lap behaviour is small (steering.md §2.3).

---

## 3. Front geometry

### 3.1 Angles

| Quantity | Value | Status | Source / note |
|---|---|---|---|
| Kingpin inclination σ | 13°53′ (13.88°) | PUBLISHED-INCOMPLETE | RR-072, "reference value", no tolerance; road ND1 2016. Same knuckle and arms on the Cup car (homologation lists no knuckle parts, steering.md §1). Owner measurements on a 2024 ND3 read 14.8° L / 12.7° R (RR-075, excerpt only): consistent in mean. |
| Caster ν, road spec | 8°18′ / 8°04′ / 7°51′ / 7°38′ / 7°24′ for vehicle heights 350–358 / 359–367 / 368–376 / 377–385 / 386–394 mm, ±1° | VERIFIED (road ND 2016) | RR-072. Caster falls ≈ 0.025°/mm of height (body pitch and wishbone geometry). Measured ND values reported 7°48′ (RR-074) and 8.7° / 7.3° (RR-075), within spec. |
| Caster ν, Cup car | **8.3°** proposed | ESTIMATED | Adjustable by cam bolts (RR-072; RR-011 legal adjustments). The Cup car sits lower than the road car (4 in minimum ground clearance, RR-073), so the lowest published band is the nearest anchor; road-car tuners run "as much as possible", about 8° (Flyin' Miata, quoted in RR-074). No Cup setup sheet with caster was found: the Flis 2019 user guide gives toe and camber only (RR-073). |
| Caster offset (side-view spindle offset) | — | UNKNOWN | Assumed 0 below. |

### 3.2 Mechanical trail (working)

[THEORY] t_m = r · tan ν + e_c, with r the loaded radius and e_c the side-view distance of the wheel centre ahead of the steering axis (caster offset; UNKNOWN, assumed 0).

r: DB `radius_effective_rolling` = 0.300 m (ESTIMATED), `radius_unloaded` = 0.305 m (ESTIMATED, RR-003). Use 0.300 m (loaded radius is close to effective rolling radius for a radial tyre).

| ν | r = 0.300 m | r = 0.305 m |
|---|---|---|
| 7°24′ | 39.0 mm | 39.6 mm |
| 7°51′ | 41.4 mm | 42.1 mm |
| 8°18′ (proposed) | **43.8 mm** | 44.5 mm |
| 8°30′ | 44.8 mm | 45.6 mm |

**Proposal: `steering.mechanical_trail` = 0.044 m, ESTIMATED**, method: ν = 8.3° (RR-072 band, §3.1) × r = 0.300 m, e_c = 0. Sensitivity range 0.039–0.046 m. The caster offset is the largest unknown: a few millimetres either way shifts t_m by the same amount.

### 3.3 Scrub radius (working)

No ND scrub radius, kingpin offset or ball-joint coordinates are published (searched 2026-12-18). **UNKNOWN**. Estimate:

- Over the loaded radius the inclined axis (top leaning inboard) moves outboard, towards the wheel plane, by r · tan σ = 0.300 × tan 13.88° = **0.074 m** between wheel-centre height and the ground; so scrub radius r_s = d_wc − r tan σ, where d_wc is the lateral distance from the steering axis to the wheel centre plane at wheel-centre height (spindle offset). d_wc is UNKNOWN.
- Earlier MX-5 generations, enthusiast sources only (RR-077, low reliability): NA near-zero scrub with ET45 wheels, NB "a smidge" positive with ET40, NC ≈ +15 mm estimated. The ND road car uses 17 × 7 ET45 (RR-077, retailer listing).
- **Cup wheel:** Rays 17 × 7.5, offset 40 mm (DB `wheel_offset`, RR-011, PUBLISHED-INCOMPLETE). ET40 vs OEM ET45 moves the wheel centre plane **5 mm outboard**, so the Cup car's scrub radius is the road car's **+5 mm** (exact, given the offsets).

**Proposal: `steering.scrub_radius` = +0.015 m, ESTIMATED**, method: generic positive-scrub double-wishbone layout consistent with the earlier-generation MX-5 claims (0 … +15 mm), plus the Cup wheel's +5 mm. Sensitivity sweep 0 … +0.030 m. Sign per steering.md §3.2: + = contact point outboard of the axis ground point. Kingpin track t_kp = 1.495 − 2 × 0.015 = **1.465 m**.

### 3.4 Spindle offset

Derived, not published: d_wc = r_s + r tan σ = 0.015 + 0.074 = **0.089 m** (ESTIMATED; inherits the scrub estimate). Only needed if the full vector form (steering.md §3.1) is implemented with explicit axis points.

### 3.5 Static toe and camber (Cup)

- **[DOC] Flis/Long Road Racing 2019 ND2 Global MX-5 Cup User Guide v1.2, 2019-02-07** (RR-073, primary builder document, read 2026-12-18): "Recommended Toe Settings are 1.5mm out on both front tires (3mm out total) and 1mm in on each rear tire (2mm in total). A very good starting point for camber is 2.8 degrees in the front and 3.0 degrees in the rear." Sign of camber implied negative. No caster figure. This is the 2019 guide (Multimatic DSSV dampers then); the current guide (2023 URL) did not resolve and is unread.
- Toe as an angle depends on where 1.5 mm is measured (not stated): at a 0.61 m tyre diameter 0.14°, at the 17-in rim 0.20° per wheel. Propose −0.0025 rad per front wheel (toe-out) and +0.0017 rad per rear wheel, PUBLISHED-INCOMPLETE, as setup defaults (G-11), replacing the 0/0 ASSUMED.
- Camber −2.8° F matches the Michelin front limit exactly (RR-004); −3.0° R is inside −3.8°. These are setup starting points, not car properties; owner of the setup defaults is `suspension-engineer`.

---

## 4. EPS in the Cup car and what it means for FFB

- **[DOC]** The road ND uses a **double-pinion EPAS** (DP-EPAS: the assist motor drives a second pinion on the rack, separate from the driver's pinion) (RR-071, RR-076). The Cup rules require the rack "as supplied" (RR-001 3.12.13f) and the 2025-MY Cup car uses the OEM 2023 rack (RR-012). The assist is therefore present in the Cup car.
- **UNKNOWN:** the Cup car's EPS calibration (assist curve, speed dependence, return and damping functions). The EPS controller is a separate OEM module, not the sealed Bosch Cup ECU (RR-001 3.12.7), and the Cup car does not have the road car's body electronics, so its speed input and map may differ from the road car. Nothing public describes it. Questions for Flis are in §8.
- [THEORY] A boost-curve EPS gives driver torque T_tb = T_sw / (1 + G_a(T_tb, v)) (steering.md §3.4). Three consequences for FFB:
  1. **Constant G_a** is a plain scale: the user's strength setting absorbs it. The sim may keep outputting the unassisted rim torque `SteeringTorque.RimTorque`.
  2. **Torque-dependent G_a** (boost rising with T_tb, the usual shape) compresses large torques. That flattens the high-load part of the curve and makes the near-limit drop look smaller in relative terms at the driver's hands. Not modelled; would be a device-side shaping curve if ever data exists.
  3. **Speed-dependent G_a** changes weight with speed, not with slip at a given speed. Not modelled.
- [SIM] Keep the physics output = unassisted tyre torque at the car's steering wheel. Its magnitude (§5: ~16 N·m near the limit with the proposed geometry) is a real unassisted value; drivers feel a fraction of it in the real car. That fraction is UNKNOWN and is handled by the FFB scale, not by a hidden constant (CLAUDE.md non-negotiables).

---

## 5. Effect on the force-feedback model

`sim/Model/SteeringTorque.cs`: M_k,i = M_z,i − t_m F_y,i − s_i r_s F_x,i; T_sw = (M_k,FL + M_k,FR) / i_s. No weight-jacking term (KL-030).

### 5.1 What each value changes

| Value | Effect on T_sw |
|---|---|
| t_m | Adds −t_m F_y per wheel: a centring torque that follows **lateral force**, not pneumatic trail. It does not collapse at the grip limit, it only stops growing when F_y saturates. Dominates the on-centre weight. |
| r_s | Only through F_x **differences** between left and right: brake pull on split-μ or a locking/ABS-cycling wheel, drive torque steer (none: RWD), and trail braking where the outer front brakes harder. Symmetric straight braking cancels. |
| i_s | Scales everything by 1/i_s. 15.5 vs a lock-average 13.9 matters only near lock. |
| σ (KPI), ν (caster) | Through t_m, r_s, and the weight-jacking moment not yet in code. |

### 5.2 Hand calculation at a typical cornering load

Single-track simplification: both fronts at the same slip angle α and load F_N = 2752 N (DB `load_nominal`), so load transfer is ignored; T-STR-7 on the full car is the real check. Tyre: MX5-T1 brush trail (`Mx5T1.cs`): half contact length a = F_N / (2 p w) = 2752 / (2 × 206 800 × 0.20) = 0.0333 m; t_0 = a/3 = **11.1 mm**; t_p = t_0 (1 − tan α / tan α_sl). tan α_sl = 0.194 (M_z reaches zero at ~11°, measured in the FFB stage-1 run, `ffb-stage1-handover`). F_y at 3.6° and 5.75° back-calculated from the measured M_z (18.2 N·m peak at 3.6°; 78 % of that at the F_y peak 5.75°); F_y at 1° from the implied cornering stiffness 15.5 F_N/rad; F_y at 8° and 11° are my approximations (0.99 and 0.93 × μF_N), for shape only.

| α | F_y [N] | t_p [mm] | M_z [N·m] | T_sw, t_m = 0 [N·m] | T_sw, t_m = 0.044 m [N·m] |
|---|---|---|---|---|---|
| 1° | 743 | 10.1 | −7.5 | −0.97 | −5.18 |
| 3.6° (M_z peak) | 2429 | 7.5 | −18.2 | **−2.35 (peak)** | −16.14 |
| 5.75° (F_y peak) | 2662 | 5.3 | −14.2 | −1.83 | **−16.94 (peak)** |
| 8° | ~2724 | 3.1 | −8.3 | −1.07 | −16.5 |
| 11° | ~2559 | 0 | 0 | 0 | −14.5 |

T_sw = 2 M_k / 15.5. With t_m = 0.044 m the mechanical term is 4–6× the pneumatic term.

**Expected effect on "going light":**
- **Now (t_m = 0):** torque peaks at 3.6°, about 2.2° before the F_y peak, and falls 22 % by the F_y peak and to zero beyond. Strong, early cue; absolute torque is small (~2 N·m unassisted), which is why the current FFB feels weak and light.
- **With t_m = 0.044 m:** torque is ~7× larger and keeps rising to the F_y peak; the cue becomes a **gradient collapse**, not a drop: from ~5 N·m/deg around 1° to ~0.4 N·m/deg between 3.6° and 5.75°, then a ~14 % fall past the peak. This is the textbook behaviour of real cars with significant caster trail: the driver feels the build-up of weight stop rather than the wheel going slack.
- The pneumatic share (M_z) still provides the early warning; its size relative to t_m decides how pronounced the cue is. The brush model's t_0 = a/3 = 11 mm uses a contact length from inflation pressure over the full section width; whether this is realistic for the Michelin Cup tyre is a tyre-engineer question (G-01). A larger real t_p (longer patch) would restore part of the pre-limit fall.

**Scrub radius, r_s = 0.015 m:**
- One front wheel braking 3000 N more than the other (split-μ, lock-up): ΔM_k = 0.015 × 3000 = 45 N·m → **2.9 N·m** at the rim, toward the braking side. Clear, physical pull.
- Trail braking into a left turn, F_x,L = −800 N (inner), F_x,R = −2000 N (outer): M_k = −(+1)(0.015)(−800) − (−1)(0.015)(−2000) = +12 − 30 = −18 N·m → **−1.16 N·m**, i.e. extra centring while braking into the corner.

**Weight jacking (not in code):** KPI lift moment ≈ F_N,axle r_s sin σ sin δ = 5700 × 0.015 × 0.240 × sin 3° ≈ 1.1 N·m at the kingpins (0.07 N·m at the rim) at a 3° road-wheel angle: negligible at speed, relevant only at parking speeds and lock. KL-030 can stay as is for stage 1.

---

## 6. Assumptions

| # | Assumption | Effect if wrong |
|---|---|---|
| G-A1 | 2016 road-car shop-manual angles (KPI, caster, lock) apply to the 2023 rack and the Cup car's OEM knuckles and arms | geometry off by the change, if any |
| G-A2 | Caster offset e_c = 0 | t_m off by e_c (mm for mm) |
| G-A3 | Cup caster at the lowest published band (8.3°); teams may run other values | t_m ±3 mm per ±0.5° |
| G-A4 | Road ND scrub radius ≈ +10 mm (Cup +15 mm) | brake-pull magnitude scales linearly |
| G-A5 | Loaded radius = 0.300 m | t_m ∝ r |
| G-A6 | Kerb-to-kerb measured at the outer tyre's contact centre | lock-angle cross-check shifts by ~0.7° |

## 7. Proposed register entries (for `technical-researcher`; not applied)

| Proposed id | Title | Organisation | URL | Date | Prim./sec. | Reliability / read status | Claims |
|---|---|---|---|---|---|---|---|
| RR-071 | 2016 MX-5 Features & Specifications | Mazda North American Operations | https://portal.mazdausa.com/m176/MusaWeb/musa2/pdf/specs/2016_MX-5_Features_Specs.pdf | 2015 (2016 MY) | Primary | High; read 2026-12-18 (pdftotext) | DP-EPAS; 15.5:1; 2.7 turns; kerb-to-kerb 30.8 ft dia.; double wishbone F; WB 90.9 in; track F 58.9 in |
| RR-072 | 2016 ND Shop Manual — Front Wheel Alignment (SM352850) | Mazda Motor Corp. (mirror: hexorcism.com; also mx5manual.com docid SM352850) | https://hexorcism.com/16ND/sm352850 | 2016 MY | Primary content on a third-party mirror | Medium-high; read 2026-12-18 | Lock inner 37°42′ / outer 32°06′ ±3°; SAI 13°53′ (reference); caster 7°24′–8°18′ ±1° by height; camber by height; total toe 1.6 ± 4 mm |
| RR-073 | 2019 ND2 Global MX-5 Cup User Guide, Version 1.2 | Long Road Racing / Flis Performance | https://flisperformance.com/wp-content/uploads/2020/03/ND2-Owner-Info-2019-02-07-ND_2-Global-MX-5-Cup-User-Guide-Version-1_2.pdf | 2019-02-07 | Primary (builder) | Medium (superseded edition); read 2026-12-18 | Toe 1.5 mm out/front tyre, 1 mm in/rear tyre; camber start −2.8° F / −3.0° R; min ride height 4 in; no caster |
| RR-074 | ND Alignment Spec (forum thread, pp. 1–2) | MX-5 Owners Club UK forum | https://forum.mx5oc.co.uk/t/nd-alignment-spec/121103 | 2021-05-20…23 | Secondary (forum) | Low; read 2026-12-18 | Measured ND caster 7°48′; Flyin' Miata ND recommendation caster ~8° "as much as possible"; no KPI |
| RR-075 | As-delivered ND3 factory "alignment" | forum.miata.net | https://forum.miata.net/vb/showthread.php?t=781602 | n/a | Secondary (forum) | Low; **not read** (search excerpt) | ND3 measured caster 8.7/7.3°, KPI 14.8/12.7° |
| RR-076 | MX-5 Roadster ND Technical Specification | roadster.blog | https://www.roadster.blog/2015/11/mx-5-roadster-nd-technical-specification.html | 2015-11-17 | Secondary, unsourced | Low-medium; read 2026-12-18 | DP-EPAS; wall-to-wall 10.4 m; 2.7 turns; 15.5:1; track 1495/1505 mm |
| RR-077 | MX-5 wheel offset vs scrub radius (forum) + OEM ND 17×7 ET45 wheel listing | forum.miata.net t=336114; mazdashopusa.com | https://forum.miata.net/vb/archive/index.php/t-336114.html ; https://mazdashopusa.com/products/mazda-mx-5-oem-alloy-wheel-design-159b-metallic-black-17-mx-5-2019-2023 | n/a | Secondary | Low; **not read** (search excerpts) | NA ≈ 0 scrub at ET45, NB slightly positive at ET40, NC ≈ +15 mm (estimate); ND OEM 17×7 +45 |

Addition to RR-055: Mazda states the 2024 rack was "revised internally, resulting in reduced friction" with new EPAS software (excerpt; read before use).

Id clash risk: another session (`test-values-research`) is also working now and may propose ids above RR-070; technical-researcher should renumber on entry.

## 8. Proposed parameter changes (for `technical-researcher`, director approval; not applied)

`config/vehicle/stage1_test_values.json`:
1. `steering.mechanical_trail`: 0.0 → **0.044 m**, basis "ESTIMATED: caster 8.3° (RR-072 lowest-height band, Cup car lowered) × loaded radius 0.300 m, caster offset assumed 0; range 0.039–0.046 m (steering_geometry.md §3.2)".
2. `steering.scrub_radius`: 0.0 → **+0.015 m**, basis "ESTIMATED: no published ND value; earlier-MX-5 claims 0…+15 mm (RR-077) + Cup ET40 wheel vs OEM ET45 = +5 mm; sweep 0…0.030 m (steering_geometry.md §3.3)".

`config/vehicle/mx5_cup_2026.json` (`steering.*`):
3. `steering_ratio` 15.5: status ASSUMED → **PUBLISHED-INCOMPLETE**, refs RR-005, RR-071; note "on-centre; manual lock angles imply 13.9 average to lock (RR-072); variable ratio UNKNOWN".
4. `kingpin_inclination`: null → **13.88 deg** (0.2423 rad), PUBLISHED-INCOMPLETE, RR-072.
5. `caster_angle`: null → **8.3 deg**, ESTIMATED, RR-072 (road spec 7.4–8.3° ±1° by ride height, VERIFIED road; Cup value adjustable).
6. `mechanical_trail` 0.044 m and `scrub_radius` 0.015 m ESTIMATED (as 1–2); `kingpin_track` 1.465 m ESTIMATED.
7. New: `max_wheel_angle_inner` 37.70 deg, `max_wheel_angle_outer` 32.10 deg (±3°), PUBLISHED-INCOMPLETE, RR-072; `turning_circle_kerb_to_kerb` 9.39 m VERIFIED (road), RR-071; `turning_circle_wall_to_wall` 10.4 m PUBLISHED-INCOMPLETE, RR-076; `eps_type` "dual-pinion EPAS" VERIFIED, RR-071.
8. `mean_road_wheel_lock` (currently 31.4° derived from 15.5): add note that the manual gives 34.9° mean; keep the derived value until the ratio map is known, or switch to 34.9° if the director prefers the measured lock (then i_s at centre stays 15.5 and the model needs a ratio map).
9. Setup defaults (owner `suspension-engineer`, G-11): front toe −0.0025 rad/wheel (out), rear +0.0017 rad/wheel (in), camber −2.8° F / −3.0° R, PUBLISHED-INCOMPLETE, RR-073.

## 9. Outstanding questions

- For Flis: Cup baseline caster; EPS calibration in Cup trim (speed input present? same map as road?); ratio or c-factor of rack NA1J-32-110F; vehicle height (fender-to-wheel-centre) at race ride height.
- For the owner (if access to a car or a measured video): steering-wheel angle at full lock vs road-wheel angle, to separate variable ratio from linkage effect.
- For `tyre-engineer`: is t_0 = a/3 ≈ 11 mm realistic for the Michelin Cup tyre at 2.75 kN? It sets how strong the pre-limit cue is next to t_m.
- For `simulation-engineer`: the ffb-stage1 hand-over notes a sign inconsistency in steering.md §4.1 (T_ffb,phys); not addressed here.

## 10. Plain-language summary

The road MX-5's steering is 15.5 degrees at the steering wheel per degree at the front wheels near centre, and the Cup car keeps the same Mazda rack. At full lock the front wheels turn further than that ratio suggests (about 35° on average, not 31°), so the rack is probably quicker away from centre; that only matters for hairpins and parking. The steering axis leans back about 8° (caster) and inwards about 14° (kingpin inclination). The lean-back puts the tyre's contact patch about 44 mm behind the point where the steering axis meets the road, so every newton of cornering force pulls the wheel back to centre with a 44 mm lever. That lever is four times longer than the tyre's own one (pneumatic trail), so with real geometry the wheel gets much heavier, and near the limit it stops getting heavier rather than going slack. The scrub radius (about 15 mm, estimated) makes the wheel pull towards a front wheel that brakes harder than the other.
