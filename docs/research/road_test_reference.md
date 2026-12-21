# Road-test reference: what the sim is checked against (PB Stage 1)

Owner: technical-researcher. Written 2026-12-18. Status: **proposal for director review**. Nothing here changes the parameter DB or RESEARCH_REGISTER (ADR-019). Proposed register ids RR-059 … RR-070 are in §6.

PB quality bar: "every result within 10 %, and within 5 % by the end of Stage 1"; Stage 1: "fix the slow standing start, and recheck the other road-test results". This document defines what "the real road test" can honestly mean for this car.

**Bottom line**
1. **There is no published instrumented test (0–60, quarter mile, braking, skidpad) of the ND2 MX-5 Cup car.** None was found from Mazda, Flis, IMSA, the series or the magazines. The only Cup numbers are lap times, which need a track model, and Daytona onboard speeds in the draft.
2. The **ND2 road car** (181 hp, 2019 MY on) has plenty of instrumented tests from MotorTrend and Car and Driver. They agree well: 0–60 mph 5.4–5.8 s, ¼ mile 14.2–14.5 s at 94–97 mph (manual, soft top and RF).
3. **Road-car times are not targets for the Cup car.** The Cup car's 1st gear is about 1.76 × taller than the road car's. 1st reaches about 102 km/h (≈ 63 mph) at 7 500 rpm, against about 36 mph for the road car. A first-principles hand calculation (§4.3) gives the **Cup car 0–60 mph ≈ 6.0–6.3 s, about 0.5 s slower than the road car**, even with the same mass and power. Part of the "slow standing start" may be real. It should not be "fixed" by tuning against a road-car 0–60 figure.
4. Road-test data can validate the sim directly in one way only: run the same physics with a **road-car configuration** (road gearing, road tyre, road mass). The road-car figures then check the shared engine → drivetrain → wheel → body chain. The Cup car itself is checked against theory (hand calculation) and against the few Cup bounds that exist (§5).

---

## 1. Reference car and why it matters

The reference build is the 2025-MY ND2 Cup car to the 2026 IMSA technical regulations (ADR-022, VEHICLE_SPECIFICATION). Differences from the road ND2 that change straight-line results:

| Item | Road ND2 (6MT, Club) | Cup car (DB) | Effect on road-test figures |
|---|---|---|---|
| Mass | curb 2 339 lb (RR-005, VERIFIED); measured 2 318–2 372 lb by magazines (§2); test mass = curb + driver + test gear (not published) | 2 475 lb **incl. driver** (RR-001, minimum weight; `sim_total_mass` ASSUMED at the minimum) | Test masses are similar, within about ±3 % (road curb + ≈ 77 kg driver ≈ 2 509 lb, an ASSUMED driver mass). Direct comparison is not ruled out on mass. |
| Engine | 181 hp @ 7 000, 151 lb-ft @ 4 000, limiter 7 500 (RR-005/006) | "Sealed 181-HP", limiter 7 500 rpm, Bosch MS6 ECU, different exhaust (RR-010, RR-013; `peak_power_cup` PUBLISHED-INCOMPLETE) | Same nominal power, but the Cup curve is not published. Trap speed is the most sensitive figure. |
| Gearbox | 6MT 5.087 / 2.991 / 2.035 / 1.594 / 1.286 / 1.000, FD 2.866 (RR-005) | SADEV 6-speed sequential, overall 8.287 / 6.354 / 5.144 / 4.382 / 3.841 / 3.455 (ESTIMATED, ADR-023) | **Decisive for 0–30 and 0–60.** Road overall 1st is 14.58, Cup 8.29. The road car is traction-limited in 1st and needs one shift to reach 60 mph. The Cup car is engine-limited and reaches 60 mph in 1st. |
| Shift | Manual clutch + H-pattern; time not published (≈ 0.3–0.5 s typical for magazine runs, ASSUMED) | Sequential, `shift_time_up` 0.06 s ASSUMED (upper bound 0.1 s, PUBLISHED-INCOMPLETE) | Road ¼ mile has 3 shifts (1→4). The Cup car has fewer and faster shifts. |
| Tyres | Club: 205/45 R17 road tyre (Bridgestone on ND1 Club, RR-068; ND2 Club tyre model not confirmed) | Michelin 20/61-17 race tyre (RR-003, ADR-022) | Braking, skidpad and the traction-limited launch depend on μ. **Road-tyre μ is unknown, and so is Cup-tyre μ.** |
| Aero | Soft top or RF, road body; C_D ≈ 0.39 claims only (RR-054) | Cup body with cage, `drag_area_CdA` 0.7 m² ASSUMED | Trap speed and top speed depend on CdA. Neither car has a primary CdA. |
| ABS | Road ABS/EBD | Mazda OEM 2023 ABS unit retained (VERIFIED); calibration UNKNOWN | Braking distance tests the tyre + ABS chain together. |
| Brakes | 11-in discs, road pads | Brembo 4-pot front + PAGID (VERIFIED); dimensions UNKNOWN | Braking is μ-limited in both cars, so the brake hardware matters little for distance. |

---

## 2. ND2 road car: published instrumented figures

Rules: values as printed by the source; no averaging; conflicts listed side by side. Car and Driver, MotorTrend and Road & Track block automated access, so **no primary magazine page was read in this session**. Each row says which copy was read. Status tags (ADR-018) apply to the figure as a description of the real road car:
- **PUBLISHED-INCOMPLETE**: a magazine figure read in full text (repost) without its test conditions.
- **UNKNOWN (to verify)**: seen only in a search excerpt or aggregator.

None of these is VERIFIED. That needs the original page with its conditions, read by a person (owner) or a source we can open.

### 2.1 Acceleration (manual 6MT, 181 hp)

| # | Car (MY, trim, body) | 0–60 mph | ¼ mile | Trap | Curb weight | Source (as credited) | Read via | Tag | RR (proposed) |
|---|---|---|---|---|---|---|---|---|---|
| A1 | 2019 Club, soft top | 5.7 s | 14.4 s | 95.5 mph | 2 318 lb (test car), 52/48 % | MotorTrend First Test | full-text repost (blogspot), original URL below | PUBLISHED-INCOMPLETE | RR-059 |
| A2 | 2019 Club | 5.7 s | 14.4 s | 95.5 mph | 2 345 lb | MotorTrend | 0-60specs aggregator | UNKNOWN (to verify) — agrees with A1 except weight | RR-060 |
| A3 | 2019 Club | 5.7 s | 14.5 s | 95.0 mph | 2 345 lb | Car and Driver | aggregator | UNKNOWN (to verify) | RR-060 |
| A4 | 2019 RF Club | 5.8 s | 14.5 s | 96.0 mph | 2 495 lb | Car and Driver | aggregator; 0–60 5.8 s also in a C&D syndication excerpt | UNKNOWN (to verify) | RR-060, RR-061 |
| A5 | 2021 RF Grand Touring | 5.8 s | 14.5 s | 94.7 mph | 2 453 lb | MotorTrend | aggregator | UNKNOWN | RR-060 |
| A6 | 2022 Club | 5.4 s | 14.2 s | 97.0 mph | 2 341 lb | Car and Driver | aggregator | UNKNOWN | RR-060 |
| A7 | 2022 RF Club | 5.9 s | 14.5 s | 95.0 mph | 2 453 lb | MotorTrend | aggregator | UNKNOWN | RR-060 |
| A8 | 2024 Club | 5.6 s | 14.2 s | 96.1 mph | 2 372 lb | MotorTrend | aggregator | UNKNOWN | RR-060 |
| A9 | 2024 RF Club | 5.5 s | 14.3 s | 96.0 mph | 2 496 lb | Car and Driver | aggregator; a SlashGear excerpt credits C&D with 14.3 s @ 96 mph | UNKNOWN | RR-060, RR-069 |
| A10 | 2024 RF Club | 5.7 s | 14.5 s | 94.1 mph | 2 496 lb | MotorTrend | aggregator | UNKNOWN | RR-060 |
| A11 | 2024 RF Club | 6.4 s | 14.8 s | 92.9 mph | — | Edmunds | search excerpt (page 403) | UNKNOWN | RR-070 |
| A12 | 2024 Grand Touring | 7.0 s | 15.4 s | 92.0 mph | 2 366 lb | MotorWeek | aggregator | UNKNOWN | RR-060 |
| A13 | 2025 Club | 5.5 s | — | — | — | Car and Driver (via an R&T "Tested" syndication on AOL) | search excerpt only (page 404) | UNKNOWN | RR-062 |
| A14 | ND 2.0 181 bhp (UK) | 0–62 mph 6.5 s | — | — | evo long-termer "1073kg on our scales" (engine of that car not stated) | evo, 2026-07-27 | read | PUBLISHED-INCOMPLETE; evo does not say whether 6.5 s is measured or Mazda's claim (Mazda UK's 184 PS claim is also 6.5 s, Auto Express spec page) | RR-063 |

Spread across the US magazines (manual, A1–A10): **0–60 mph 5.4–5.9 s; ¼ mile 14.2–14.5 s; trap 94.1–97.0 mph.** Edmunds (A11) and MotorWeek (A12) are slower. The likely reason is a different launch practice or no rollout (see 2.4), but that is not confirmed.

### 2.2 Braking, grip, top speed

| # | Figure | Value | Car | Source | Read via | Tag | RR |
|---|---|---|---|---|---|---|---|
| B1 | 60–0 mph | 112 ft (34.1 m) "at its best" | 2019 Club | MotorTrend | repost | PUBLISHED-INCOMPLETE | RR-059 |
| B2 | 70–0 mph | 164 ft and 161 ft (two figures quoted, 49.99 / 49.07 m); the excerpt does not make clear which is the RF and which the roadster | 2019 RF Club vs 2019 roadster | Car and Driver | syndication excerpt | UNKNOWN (to verify) | RR-061 |
| B3 | Lateral accel. | 0.95 g (avg) | 2019 Club | MotorTrend | repost | PUBLISHED-INCOMPLETE (skidpad size not stated) | RR-059 |
| B4 | Figure eight | 25.2 s @ 0.73 g (avg) | 2019 Club | MotorTrend | repost | PUBLISHED-INCOMPLETE | RR-059 |
| B5 | Skidpad | 0.90 g | "latest Miata" (2024?) | Car and Driver, quoted by SlashGear | excerpt | UNKNOWN | RR-069 |
| B6 | Top speed | 136 mph (219 km/h) | ND 2.0 (UK) | evo; also Auto Express spec page | read (evo) | PUBLISHED-INCOMPLETE (probably Mazda's claim, not measured) | RR-063 |

Not found (do not fill in): 0–30 mph, 30–50 / 50–70 mph in top gear, 5–60 mph, 100–0 mph, a measured top speed, test temperatures. C&D publishes all of these in its spec boxes, but the pages could not be opened. **The owner, reading caranddriver.com in a browser, could fill these in from the C&D 2019, 2022 and 2024/2025 tests.** That is the cheapest big gain; see Outstanding questions.

### 2.3 Gearing and mass facts used in §4

- Road 6MT ratios and FD 2.866: RR-005 (Mazda primary, VERIFIED), corroborated by roadster.blog and Moss Miata for the ND1 (RR-068).
- **Conflict:** the MotorTrend 2019 text says the final drive changed "from 3.45 to 3.58" (RR-059). That disagrees with Mazda's 2019 spec sheet (2.866, RR-005). The OEM spec wins. An aftermarket shop sells Mazda-original ND 2.0 final drives in both 3.45 and 3.58, so MotorTrend may have meant something else. **This must be settled before a road-car configuration is built**, because the final drive changes the road 0–60 run (one shift with 2.866, two with 3.58).
- Road test masses: curb only is published. MotorTrend gives 2 318 lb as tested; the aggregator gives 2 341–2 372 lb for soft tops and 2 453–2 496 lb for RFs. Driver and equipment are not stated: ASSUMED +77 kg (170 lb) for the scenarios, with a ±10 kg sensitivity run.

### 2.4 Rollout and test conventions

- US magazines (Car and Driver; MotorTrend in its current method) are widely understood to report acceleration times with the first foot of travel subtracted (a 1-ft rollout, like a drag-strip timing beam). **No method page was read this session**, so this is **ASSUMED (to verify)**. Proposed check: C&D "How We Test" and the MotorTrend testing-method page, read by the owner.
- The rollout is worth roughly 0.2–0.3 s on a 0–60 time. That is about 4–5 % of 5.7 s, so it is as large as the whole Stage-1 tolerance. **Every scenario must output times both with and without a 1-ft (0.3048 m) rollout.** The comparison uses the "with rollout" time for C&D and MotorTrend figures and "no rollout" for evo/Mazda claims.
- Magazines report the best of several launches; drivers vary launch rpm and clutch slip. The sim therefore sweeps launch rpm and reports the best, as they do (§4.2).
- Surface, temperature, altitude and wind are not printed in what was read. Use ISA sea level, dry, no wind, matching the DB `environment_default`. Car and Driver corrects to SAE J1349 standard conditions (as generally understood, ASSUMED); the uncertainty is about ±2 % on trap speed.

---

## 3. Cup car: what exists

| # | Figure | Value | Car / conditions | Source | Tag | Use |
|---|---|---|---|---|---|---|
| C1 | Max speed on data recorder | "146-ish" mph (≈ 65 m/s) | "2024 Mazda MX-5 Cup car" (generation not stated; 2024 season = ND2 body, sequential, Michelin), Daytona, **in a pack, in the draft**, race 1 onboard | Jalopnik, B. Brownell, 2024-02-09 | UNKNOWN (secondary, read off a video by a journalist) | Upper bound on solo flat-road top speed; bound on gearing |
| C2 | Speed in the draft | "approaching 150mph" | Daytona test, Dec 2020 (sequential era; generation not stated) | Tom Long Racing blog, 2020-12-16 | UNKNOWN (team blog, no data) | Context only |
| C3 | Solo top speed | ≈ 140 mph | Jalopnik author's **own assumption**, not measured | RR-064 | not a datum | Do not use |
| C4 | Lap times | ND1 2016 Cup 1:21.2 vs road MX-5 1:26.53 at an unnamed track; ND1 Cup 160 hp, 2 100 lb (as printed) | AutoGuide, 2016-10-05 | ND1, ADR-010: **context only** | Not usable (wrong generation, unknown track) |
| C5 | ND1 Cup | "about 1,100kg", BFGoodrich slicks, "not noticeably quicker than a normal 2.0" | PistonHeads, 2016-04-17 | ND1: context only | — |
| C6 | IMSA timing (Al Kamel) | Lap and sector times per car and session exist for every MX-5 Cup round; no speed-trap column was found (the Daytona 2026 PDF URLs returned 404 to the fetcher; the site index shows RESULTS, FASTEST LAP BY DRIVER, BEST SECTOR TIMES, TIME CARDS in PDF/CSV/JSON) | imsa.results.alkamelcloud.com | VERIFIED as a source type, not yet read | **Stage 3+ lap-time validation** once a real track exists |
| C7 | Spec page | "Engine calibration sealed and series-limited at 7,500 rpm"; "Michelin 215/40R17 Race Spec Tires" | mx-5cup.com (RR-010) | already registered | Naming discrepancy already logged (ADR-022) |

**Consistency check of C1 against the DB (theory, not validation):** with the ESTIMATED gearing (6th overall 3.455) and r = 0.300 m (ESTIMATED), 146 mph = 65.3 m/s means 7 180 rpm in 6th, under the 7 500 limit. Reading A of ADR-023 gives 245 km/h (152 mph) at the limiter, so it is consistent: the car was drag-limited, not at the limiter. C1 cannot tell the two readings apart beyond that. The rejected reading B (≈ 329 km/h) is not contradicted either. No change proposed.

Not found anywhere: Cup 0–60 / 0–100 km/h, Cup braking distance, Cup skidpad, Cup solo top speed, Cup onboard rpm/speed trace with numbers. A single onboard video frame showing rpm and speed together (in 1st and 6th) would move the gear ratios from ESTIMATED towards VERIFIED (ADR-023's own condition). That is a good owner task.

---

## 4. Mapping road car → Cup car, and what each figure can validate

### 4.1 Validation strategy (honest correction methods)

There are three methods, from strongest to weakest:

- **M1. Same physics, road configuration.** Run the sim with a road-ND2 overlay: road ratios and FD, road mass + driver, road tyre radius, the road car's published engine figures, and road CdA. Compare with §2 directly. This validates the shared code: engine torque → clutch/launch → gearbox/diff efficiency → wheel → longitudinal tyre → body/drag. It does **not** validate Cup-specific values (SADEV ratios, Cup tyre, Cup CdA). The overlay must be a separate test-only file, never merged into `mx5_cup_2026.json`. Its unknowns (road tyre μ, road CdA) are themselves ASSUMED, which limits what each test proves (see the tolerance column in §4.2).
- **M2. Theory cross-check for the Cup car.** An independent hand calculation (point mass, the same DB inputs) predicts Cup 0–60, ¼ mile and top speed. This catches sim bugs, such as a slow launch from clutch logic, but **does not validate against the real car**. It keeps "what theory predicts" separate from "what the sim does" (CLAUDE.md).
- **M3. Cup bounds.** The only real Cup datum for Stage 1 is C1: solo top speed on a flat road must be **≤ 146 mph**. This is an inequality, not a 5 % match.

**Not allowed:** scaling road-car times by a power-to-weight or gear-ratio factor and calling the result a Cup target. That would hide the tall-1st-gear effect, which is exactly the effect that makes the Cup start slower.

### 4.2 Which figure validates which subsystem

| Figure | Traction-limited? | Validates (M1) | Needs from road overlay | Usable for Cup? |
|---|---|---|---|---|
| ¼-mile **trap speed** (94–97 mph) | No (end of run, 3rd/4th gear) | Engine WOT curve × drivetrain efficiency × mass × drag: the **power chain** | Road ratios/FD, mass, road CdA (ASSUMED) | Indirect: same engine and nominal power |
| ¼-mile ET (14.2–14.5 s) | Partly (first 1–2 s) | Power chain + launch + shift model | As above + shift time | No |
| 0–60 mph (5.4–5.9 s, rollout) | Yes in 1st with FD 2.866 (hand calc: μ 1.0 → 5.5 s, μ 1.3 → 4.9 s) | Launch + longitudinal tyre + load transfer + shift | Road tyre μ (UNKNOWN) | No: Cup launch is engine-limited |
| 60–0 / 70–0 braking | Yes (μ-limited) | Tyre μ + ABS + load transfer | Road tyre μ (UNKNOWN) | No: different tyre. Using it would be calibrating road-tyre μ, not validating |
| Skidpad 0.90–0.95 g | Yes | Tyre lateral μ + load transfer | Road tyre | No |
| Top speed 136 mph (claim) | No | Drag vs power | Road CdA | Weak: the claim's conditions are unknown, and it may be limiter- or claim-based |
| Cup C1 ≤ 146 mph solo | No | Cup power + Cup CdA + gearing | none (Cup config) | **Yes, as a bound** |

### 4.3 Hand calculation (theory, M2), for the director's orientation

Point mass, DB torque curve (ASSUMED/ESTIMATED), η = 0.98 × 0.96, CdA 0.70 m² (ASSUMED for both), C_rr 0.015 (ASSUMED; DB value UNKNOWN), r = 0.300 m, rear axle traction limit μ·(static + transfer) with h = 0.45 m, L = 2.31 m, no rotating inertia, no rollout, launch rpm held until clutch lock-up. Script: scratch only, not committed. Numbers are rounded.

| Config | Shift | 0–30 mph | 0–60 mph | ¼ mile |
|---|---|---|---|---|
| Cup, launch 3 000 rpm | 0.06 s | 3.2 s | 6.3 s | 14.7 s @ 102 mph |
| Cup, launch 5 000 rpm | 0.06 s | 2.9 s | 6.0 s | 14.5 s @ 102 mph |
| Road (FD 2.866), μ 1.0 | 0.35 s | 2.2 s | 5.5 s | 14.3 s @ 100 mph |
| Road, μ 1.3 | 0.35 s | 1.7 s | 4.9 s | 13.8 s @ 100 mph |

Readings:
- The Cup car is **not traction-limited** in 1st; the result is identical for μ = 1.0 and 1.3. Its 0–60 time is set by engine torque × the tall 1st gear and by the launch rpm and clutch.
- Road-config with μ = 1.0 lands inside the magazine spread for 0–60 (5.4–5.9 s) and ET (14.2–14.5 s). Trap speed comes out 3–6 % **high** (100 vs 94–97 mph). That is expected without rotating inertia, with an optimistic CdA and no test-mass margin. So the road-config trap speed is a meaningful 5 % test of the power chain.
- If the sim gives a Cup 0–60 well above ≈ 6.0–6.3 s (say > 7 s), the launch, clutch or auto-clutch logic is losing time: a sim bug, fixable without touching car data. If it gives ≈ 6.2 s, the "slow start" is the Cup gearing, and the fix is to explain it, not to tune it.

---

## 5. Recommended Stage-1 checks (for csharp-developer and testing-engineer)

Common to all:
- Flat road, μ_road = 1, ISA sea level (1.225 kg/m³), no wind, dry. 240 Hz × 4 (production settings).
- Each run logs t, x, v, rpm, gear, clutch state, Fx per axle.
- Each scenario reports times **with and without** 1-ft rollout. "With rollout" means the clock starts when x = 0.3048 m, and times are measured from that instant.
- Launch-rpm sweep: 2 500 → 6 500 rpm in 500 rpm steps, plus "no hold" (auto-clutch default). Report every run and the best. Magazines report best runs.
- Shift: upshift when engine speed reaches 7 450 rpm (just under the 7 500 limiter, typical magazine practice of shifting at the limiter; ASSUMED). Also run 7 000 rpm (the current scenario default) as sensitivity.
- Road overlay (needs a director/architect decision, see Proposals P3): file `config/vehicle/validation/nd2_road_club_6mt.json`, test-only, every value tagged. Road ratios and FD 2.866 (RR-005); mass 2 339 lb curb + 170 lb driver (ASSUMED); r from 205/45 R17, ≈ 0.31 m unloaded (computed; loaded radius ESTIMATED); road tyre μ and road CdA ASSUMED and **labelled as unvalidated**; shift time 0.35 s ASSUMED.

| ID | Check | Config | Start | End | Reference | Tolerance (Stage 1a / end Stage 1) | Validates |
|---|---|---|---|---|---|---|---|
| **RT-1** | Road ¼-mile trap speed | road overlay | standing, 1st, launch sweep, shifts at 7 450 rpm | x = 402.336 m; trap = mean speed over the last 66 ft (20.1 m), C&D style (ASSUMED convention; also log instantaneous speed) | 94.1–97.0 mph (A1–A10); nominal 95.5 mph (A1, MotorTrend, only full-text source) | inside [94.1, 97.0] ± 10 % / ± 5 % | power chain (M1) |
| **RT-2** | Road 0–60 mph | road overlay | as RT-1 | v = 26.822 m/s | 5.4–5.9 s (A1–A10); nominal 5.7 s (A1) | ± 10 % / ± 5 % of the band, **with rollout**. Only meaningful once the road tyre μ is set and documented; until then report and do not gate | launch + traction + 1 shift (M1) |
| **RT-3** | Road ¼-mile ET | road overlay | as RT-1 | x = 402.336 m | 14.2–14.5 s; nominal 14.4 s (A1) | ± 10 % / ± 5 % | power + shifts (M1) |
| **CT-1** | Cup 0–60 mph and 0–100 km/h (the "standing start") | Cup DB + stage-1 test overlay | standing, 1st, launch sweep, sequential with auto-clutch only at launch | v = 26.822 m/s (60 mph, in 1st, no shift) and v = 27.778 m/s (100 km/h: **may hit the 102 km/h limiter first**, log whether a shift happened) | **no real-car data**. Theory (M2, independent hand calc rerun by testing-engineer with the exact DB inputs): ≈ 6.0–6.3 s | sim within ± 5 % of the M2 hand calc at the same launch rpm; label it "theory check", not "road test" | launch/clutch logic, Cup gearing |
| **CT-2** | Cup solo top speed | Cup DB | rolling start at 30 m/s in 5th, full throttle; shifts as above | dv/dt < 0.01 m/s² for 5 s, or 120 s | Real-car bound: ≤ 146 mph (65.3 m/s) (C1, drafted). Theory: solve P_wheel(v) = ½ρCdA v³ + C_rr m g v | sim ≤ 65.3 m/s (hard bound) and within ± 2 % of the M2 equilibrium | drag/power balance (M3 + M2) |
| **RT-4** (optional, report only) | Road 60–0 mph | road overlay | v = 26.822 m/s steady, in gear, throttle 0 | v < 0.1 m/s; distance from brake application (pedal step 1.0, 0.05 s ramp) | 112 ft / 34.1 m (B1) | **not gated**: depends on ASSUMED road tyre μ | ABS behaviour, pitch/load transfer sanity |

Order: CT-1 first (it answers the standing-start question). Then RT-1 (needs the overlay) and CT-2, then RT-2/RT-3. RT-4 waits for tyre data.

Proposed scenario JSON additions, kept compatible with `tools/scenarios/launch_and_brake.json`: `config_overlay`, `launch_hold_rpm` (and a `sweep` list), `auto_shift_up_rpm`, `end_conditions` (speed, distance, steady state), `report` (`t_to_speed_ms[]`, `t_to_distance_m[]`, `rollout_m: 0.3048`, `trap_window_m: 20.1`). Their exact shape is the architect's call.

---

## 6. Proposed RESEARCH_REGISTER entries (not applied, ADR-019)

| id | Title | Author/org | URL | Date | Type | Read status | Claim used | How used |
|---|---|---|---|---|---|---|---|---|
| RR-059 | 2019 Mazda MX-5 Miata Club First Test | MotorTrend (staff; no byline in the copy read) | https://www.motortrend.com/cars/mazda/miata/2019/2019-mazda-mx-5-miata-club-first-test-review/ (read via the repost https://cars-news-10.blogspot.com/2018/08/2019-mazda-mx-5-miata-club-first-test.html) | 2018-08 | Secondary (magazine) | Full text read **from a repost**; original not opened (motortrend.com blocks automated access) | 0–60 5.7 s; ¼ 14.4 s @ 95.5 mph; 60–0 112 ft; 0.95 g avg; fig-8 25.2 s @ 0.73 g; 2 318 lb, 52/48; text says FD "3.45 to 3.58" (conflicts with RR-005) | RT-1…RT-4 nominal; FD conflict flagged |
| RR-060 | Mazda MX-5 Miata 0-60 Times (aggregated tests) | 0-60specs.com | https://www.0-60specs.com/mazda-mx-5-miata-0-60-times/ | updated 2026-07 | Tertiary (aggregator) | Read; no test dates, no conditions | Table §2.1 A2–A12 with credited sources | Spread of results only; never a nominal |
| RR-061 | 2019 Mazda MX-5 Miata RF (Club, manual) test | Car and Driver (syndicated on Yahoo News) | https://news.yahoo.com/2019-mazda-mx-5-miata-120000698.html | 2019 | Secondary | **Not read — search excerpt only** | 0–60 5.8 s; 70–0 164 / 161 ft | Braking context |
| RR-062 | Tested: 2025 Mazda MX-5 Miata Club | Road & Track / Car and Driver (syndicated on AOL) | https://www.aol.com/tested-2025-mazda-mx-5-175900887.html | 2025 | Secondary | **Not read** (404); excerpt only | 0–60 5.5 s (C&D testing) | Spread only |
| RR-063 | Mazda MX-5 review: performance and 0-60mph time | evo (Y. Ashraf, E. Jupp) | https://www.evo.co.uk/mazda/mx-5/performance-and-0-60mph-time | 2026-07-27 | Secondary | Read | 181 bhp 2.0: 0–62 mph 6.5 s, 136 mph (claim vs measured not stated); long-termer 1 073 kg on evo's scales | Top-speed context; no-rollout reference |
| RR-064 | Could A Mazda Miata Win The 1959 Indianapolis 500? | Jalopnik, B. Brownell | https://www.jalopnik.com/could-a-mazda-miata-win-the-1959-indianapolis-500-1851243741/ | 2024-02-09 | Secondary (journalist reading an onboard video) | Read | 2024 MX-5 Cup car, Daytona race 1 onboard: max ≈ 146 mph in the draft; 140 mph solo is the author's assumption | CT-2 upper bound |
| RR-065 | Drafting at Daytona: A Thrilling MX-5 Cup Test | Tom Long Racing ("Tom") | https://tomlongracing.com/2020/12/16/drafting-at-daytona-a-thrilling-mx-5-cup-test/ | 2020-12-16 | Secondary (team blog) | Read | "approaching 150mph" in the draft; no downforce | Context only |
| RR-066 | 2016 Mazda MX-5 Cup Car Review | AutoGuide, S. Haj-Assaad | https://autoguide.com/manufacturer/mazda/2016-mazda-mx-5-cup-car-review | 2016-10-05 | Secondary, **ND1** | Read | ND1 Cup 160 hp / 150 lb-ft / 2 100 lb; lap 1:21.2 vs road 1:26.53 (track not named) | Context only (ADR-010) |
| RR-067 | Mazda Global MX-5 Cup: driven | PistonHeads, M. Bird | https://www.pistonheads.com/news/ph-driven/mazda-global-mx-5-cup-driven/34077 | 2016-04-17 | Secondary, **ND1** | Read | ≈ 1 100 kg, BFG slicks, not much quicker than a road 2.0 | Context only |
| RR-068 | ND MX-5 transmission ratios; 2016 ND specifications | roadster.blog (2015-06-11); Moss Miata | https://www.roadster.blog/2015/03/mx-5-skyactiv-transmission.html ; https://mossmiata.com/miata-mx5-2016-nd | 2015; n/a | Secondary | Read | 6MT 5.087 / 2.991 / 2.035 / 1.594 / 1.286 / 1.000, FD 2.866 (6MT); 6AT FD 3.454 (US); ND1 Club 205/45 R17 Bridgestone | Corroborates RR-005 against the RR-059 FD claim |
| RR-069 | Sports cars with better ratings than the Mazda MX-5 Miata | SlashGear | https://www.slashgear.com/2212157/sports-cars-better-ratings-than-mazda-mx-5-miata/ | 2025/26 | Tertiary | **Not read — excerpt** | Credits C&D: ¼ 14.3 s @ 96 mph, skidpad 0.90 g | Spread only |
| RR-070 | 2024 Mazda MX-5 Miata RF Club track tested | Edmunds | https://www.edmunds.com/car-news/2024-mazda-mx-5-miata-rf-club-track-tested.html | 2024 | Secondary | **Not read** (403); excerpt only | 0–60 6.4 s, ¼ 14.8 s @ 92.9 mph | Shows the method spread (rollout?) |

Also worth registering once read: Car and Driver "How We Test" (rollout and SAE correction), and the IMSA Al Kamel results index (https://imsa.results.alkamelcloud.com/) for future lap-time validation.

---

## 7. Findings against current DB values (proposals only)

| P | DB key | Current | Finding | Proposal |
|---|---|---|---|---|
| P1 | `transmission.overall_ratios_1st_to_6th` | ESTIMATED (reading A) | C1 (146 mph drafted at Daytona) is consistent with reading A: 7 180 rpm in 6th, below the limiter. It does not discriminate further. | No change. Add RR-064 as a supporting (weak) reference in the notes. Owner task: an onboard frame with rpm + speed in 1st and 6th (ADR-023 route to VERIFIED). |
| P2 | `engine.peak_power_cup` | 181 hp PUBLISHED-INCOMPLETE | The ND1 Cup was printed at 160 hp (RR-066) and expected "+20hp" (RR-067), but that is ND1 and does not apply (ADR-010). Jalopnik (2024 car) says 181 hp, a secondary source. | No change. Optionally add RR-064 as a secondary corroboration for the 2024 car. |
| P3 | none (new) | n/a | Road-config validation needs road values in a test-only overlay. | Director/architect decide whether `config/vehicle/validation/nd2_road_club_6mt.json` is allowed, populated by technical-researcher from RR-005 and tagged. Road tyre μ and road CdA stay ASSUMED and are excluded from gating. |
| P4 | `transmission.final_drive_teeth` / road FD | Road FD 2.866 (RR-005, docs only) | MotorTrend text claims 3.45 → 3.58 for 2019 (RR-059). | Keep RR-005 (OEM primary). Note the conflict in RESEARCH_REGISTER. Interesting: the Cup "6th overall 3.455" equals the ND "3.45" diff that MotorTrend mentions; check whether the Cup car uses the Mazda 3.45 ring and pinion. Question for the powertrain-engineer (ADR-023 context). |
| P5 | `dimensions_mass.*` | curb 2 339 lb VERIFIED | Magazine-measured 2 318–2 372 lb (soft-top manual) bracket it. | No change. |
| P6 | `aero.drag_area_CdA` | 0.7 ASSUMED | CT-2 gives the first real bound: if the sim's solo top speed exceeds 146 mph, CdA (or power) is too optimistic. | No change now; revisit after CT-2. |
| P7 | `tyres_wheels.tyre_dry` | 20/61-17 VERIFIED | mx-5cup.com still says 215/40R17 (already logged, ADR-022). | No change. |

No contradiction was found for mass, power, torque, rev limit or tyre size.
