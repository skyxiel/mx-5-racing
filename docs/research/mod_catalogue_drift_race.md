# Modification catalogue for the Drift and Race builds (ND MX-5)

Owner: `technical-researcher`, with `tyre-engineer`, `suspension-engineer`, `powertrain-engineer`, `brake-steering-engineer` and `vehicle-dynamics-researcher` input. Status: **research draft v0.1, 2026-12-20.** Docs only: the parameter DB, the register, config and code are unchanged (ADR-019). Register ids **RR-150 to RR-178 are proposals** (§9), not entries.

Basis: owner requirement `docs/MODIFICATION_BRIEF.md` (MB), especially MB §C (drift), §D (race), §E (17 categories and per-mod fields), §F (physics, not multipliers). This file builds on `garage_tyres_and_mods.md` (cited **GT §n**; its RR-110…RR-133 are re-used, not repeated), `steering_geometry.md` (**SG §n**), `stage1_test_values_research.md`, `differential.md` and `VEHICLE_SPECIFICATION.md` (**VS**).

Tags: ADR-018 **VERIFIED · PUBLISHED-INCOMPLETE · ESTIMATED · ASSUMED · UNKNOWN**. Reading status of each source: **Read** (page fetched and read on 2026-12-20, by me or a research sub-agent), **Excerpt** (search-result text only; nothing below rests on an excerpt without saying so), **Not read** (book or paper known by citation). **V** = vendor claim, **I** = independent. Prices are as seen on 2026-12-20 in listings, not quotes. Labels: **[DOC]** documented for a real car · **[THEORY]** physics prediction · **[SIM]** what the simulator does · **[UNVERIFIED]**.

---

## 0. Bottom line

1. **Published data for an ND drift or race conversion is thin, and almost all of it is vendor data.** In a full sweep of all 17 categories (four parallel searches plus my own), about 15 pages could be read; the rest were excerpts, and the best independent sources (Grassroots Motorsports, IMSA TR, Mazda homologation PDFs, Tire Rack pages) refused automated access (403, size limits, bot checks). **No independent ND aero measurement, ND angle kit, ND torsional-stiffness figure, ND cage mass, ND brake-duct test or ND drift-tyre test was found.**
2. **Drift behaviour can be earned from physics the sim already has, if four things are true** (§1): the rear axle can be driven into combined-slip saturation (enough wheel torque for the rear tyre μ and load), the diff keeps both rear wheels driving (high lock), the front wheels can reach the needed countersteer (lock), and the steering lets the front wheels follow the velocity (caster/self-aligning). A worked check on the **stock Cup car** (§1.2) shows it is only marginal: peak wheel torque in 1st ≈ the rear axle's traction limit at the placeholder μ = 1.0, and 2nd/3rd gear are well short. So a drift build needs **more torque, more lock (diff and steering) and possibly a lower-μ rear tyre**, each a real component with physical parameters, not a "drift mode".
3. **The sim needs four model features before the drift build is more than mass and torque changes:** per-wheel steering with Ackermann and a lock parameter (PHYSICS_MODEL: "ratio / Ackermann: later stage"), a separate hydraulic handbrake input on the rear brakes, a spool (k = 1) case in the diff, and a steering-torque degree of freedom so caster self-steer can act (today steering is position-controlled, δ_H = u·δ_H,lock).
4. **The Race build has the reverse problem:** most real race gains are aero, brake thermal, camber and tyre-temperature effects, and **none of those is modelled** (GT §5). What can be honest now: ballast removal and repositioning (mass, CG, inertia), diff accel/decel locking (ASSUMED values), a vendor-claimed torque increase, and ARB changes. Aero, BBK/pads/ducts and camber/toe stay deferred until their models exist (§7).
5. **Base vehicle decision for the director/architect:** MB says all three builds share one base. Most aftermarket parts found are **road-ND parts**, several of which are downgrades on the Cup car (e.g. Öhlins Road & Track 70/40 N/mm springs vs the Cup car's 87.6/52.5 N/mm). I recommend the Drift and Race builds start from **the Cup car** (cage, sequential, Penske, Brembo already fitted) and that road-car parts stay tied to the road ND2 base proposed in GT §2b (P3), if that base is approved.

---

## 1. Drift physics: what lets a car sustain oversteer and transition (MB §C)

### 1.1 Literature

| Source | What it establishes | Status |
|---|---|---|
| Hindiyeh, *Dynamics and Control of Drifting in Automobiles*, PhD thesis, Stanford 2013 (RR-150) | A drift is an **open-loop unstable equilibrium with the rear tyres saturated**, with countersteer, large sideslip and substantial rear wheelspin from large rear drive torque. Around the equilibrium, yaw-rate dynamics dominate; the front lateral force is close to saturation; **rear drive force has strong lateral authority through the rear tyre's combined-slip coupling**, so the driver steers the car with the throttle once the front tyre is friction-limited. | Abstract read; PDF (10.7 MB) not readable by the fetch tool. Tag: PUBLISHED-INCOMPLETE (abstract), high confidence in the qualitative result |
| Edelmann & Plöchl, "Handling characteristics and stability of the steady-state powerslide motion of an automobile", *Regular and Chaotic Dynamics* 14(6), 2009, 682–692 (RR-151) | Nonlinear four-wheel model with nonlinear tyres, inner/outer load transfer and the effect of traction on lateral force; the steady powerslide of their test car is **unstable**, confirmed by measurements on a RWD SUV on a wet circle. Later work (2025, *Vehicle System Dynamics*) treats post-critical powerslide behaviour. | Abstract read. PUBLISHED-INCOMPLETE |
| Velenis, Frazzoli, Tsiotras and others; Georgia Tech DCSL (RR-152) | Steady-state cornering equilibria of a single-track model with tyres over their full range; drift equilibria of a RWD car need coordinated steering and drive torque. | Excerpts of the DCSL papers only. Title of `cep10.pdf` not confirmed |
| Righetti et al., SAE WCX 2024 (search excerpt, part of RR-152) | Classifies equilibria as stable normal, unstable normal and drifting; drifting ones are unstable, with steering opposite to the yaw-rate sign (countersteer). | Excerpt |
| Gadola, Chindamo, Lenzo, "Revisiting the mechanical limited-slip differential for high-performance and race car applications", *Engineering Letters* 29(3), 2021, 824–839; and AVEC'18 paper (RR-153) | A passive LSD changes handling through the **yaw moment it generates by unequal torque across the axle**; traction, handling and stability effects; single-seater data. | **Not read** (repository refused automated access). Cited for scope only |
| Milliken & Milliken, *Race Car Vehicle Dynamics* (RR-028); Pacejka (RR-027); `differential.md` §2 | Combined slip (friction ellipse), LSD locking relations, Ackermann vs load, caster and trail. | Already registered; theory |

### 1.2 The four conditions, and how the stock Cup car meets them

**(a) Rear axle saturation needs wheel torque against rear traction.** [THEORY] A rear tyre with load F_z,r and peak μ_x can carry at most μ_x·F_z,r of drive force, less when it also carries lateral force (combined slip, friction ellipse). Wheelspin, and hence drive-force steering, begins when the axle torque exceeds μ_x·F_z,r·R_e.

Worked check on the Cup car [SIM inputs from the DB; derived numbers are ESTIMATED and inherit the ASSUMED placeholder μ]:

| Quantity | Value | Basis |
|---|---|---|
| Mass with driver | 1122.6 kg | VS, 2475 lb (VERIFIED minimum; ASSUMED operating mass) |
| Static rear axle load | 0.48 × 1122.6 × 9.81 = **5 286 N** | 52/48 split ASSUMED (VS) |
| Rear traction limit, μ_x = 1.0, R_e ≈ 0.300 m | **≈ 1 590 N·m** axle torque | μ is the ASSUMED dev placeholder (ADR-027) |
| Axle torque at peak engine torque, η ≈ 0.94 (0.98 × 0.96, ASSUMED) | 1st 204.73 × 8.287 × 0.94 = **1 595 N·m**; 2nd 1 223; 3rd 990 | VS torque (VERIFIED peak) and overall ratios (ESTIMATED) |
| Ratio axle torque / traction limit | 1st **1.00**; 2nd **0.77**; 3rd **0.62** | derived |

Reading: in a straight line the stock car can just spin the rears in 1st (more with longitudinal load transfer added, less with it removed at the rear under lateral load). In a corner, the friction ellipse helps: if the rear tyre already uses a lateral fraction f_y of its capacity, spin needs only √(1 − f_y²) of the straight-line torque (e.g. 0.77 at f_y = 0.64, 0.62 at f_y = 0.78). So the stock car **can** be provoked into a slide in 2nd near the limit, but holding a long drift in 2nd/3rd, where drift speeds sit (Cup 1st reaches 102 km/h, VS), is marginal. Every drift-build component in §3 acts on one term of this ratio: torque (engine, ECU, gearing), μ_x (tyres, pressure), F_z,r (weight distribution) and how the torque is shared (diff).

**(b) Both rear wheels must keep driving: diff locking.** [THEORY, differential.md] With an open diff the axle torque is limited to about twice what the unloaded inside wheel can carry; in a drift the inside rear is light, spins, and the drive force collapses, so the car straightens. A plate LSD transmits up to T_lock = T_p + k_a·T_c (on power) or T_p + k_d·|T_c| (on coast); TBR = (1 + k)/(1 − k); **k → 1 is a spool** (welded diff). With high k both rears slip together, the drive force stays high and the yaw moment from the speed difference keeps the slide going. The coast side (k_d) matters for drift entries (clutch kick, handbrake, lift-off): a 2-way or spool keeps the rears locked off-throttle, while a 1-way unlocks and tends to straighten the car. Ramp-plate relation (differential.md §2): **k = n_f·μ·r_f·cot α_v / r_r**, so for one unit, changing the ramp from 45° to 55° scales k by cot 55°/cot 45° = **0.70** (ESTIMATED, theory; only a ratio, since n_f, μ, r_f, r_r of aftermarket units are not published).

**(c) Countersteer needs lock.** [THEORY, ISO signs] Slip angle of the front axle: α_f = δ − atan((v + a·r)/u). In a left-hand drift (r > 0) the car's velocity points to the right of its heading (β < 0); for the front tyres to push toward the centre (α_f > 0) the road wheels must point roughly along the velocity, i.e. a countersteer of about |δ| ≈ |β| − a·r/u − α_f. Example (illustrative inputs, ESTIMATED): V = 20 m/s on a 30 m radius, a = 1.11 m (0.48 × 2.31 m), α_f ≈ 4°: the needed countersteer is |β| − 6°. The stock ND road-wheel lock is **37°42′ inner / 32°06′ outer** (SG §2.1, RR-072). In a left-hand drift the countersteer is to the right, so the **heavily loaded left front is the outer wheel of that right-hand lock and gets the smaller angle, 32°**. So the stock car can hold a sideslip of about **38°** before the loaded front tyre runs out of lock; a 65° angle kit (published for NA/NC kits, §3.9) raises that to about 70°. Beyond lock the front tyre's slip grows past its peak and the car spins.

**(d) Ackermann works against the loaded wheel at countersteer.** [THEORY, RCVD] Ackermann gives the inner wheel of a turn more angle than the outer. At countersteer the loaded front wheel is the outer one, so positive Ackermann (ND ≈ 54 % at lock, ESTIMATED, SG §2.3) **reduces** the angle of the wheel that does the work and toes the light wheel out, adding drag. This is the physical reason drift knuckles advertise parallel or adjustable Ackermann (Wisefab WFR80: "parallel steering", RR-170). In the sim it appears only once road-wheel angles are computed per wheel from rack travel and steering-arm geometry.

**(e) Caster and self-steer.** [THEORY, SG §3.2] Caster gives mechanical trail t_m ≈ R·tan ν − e (≈ 0.044 m on the Cup car, SG); lateral force at the trail plus pneumatic trail gives a self-aligning torque that turns the front wheels toward the velocity direction, i.e. toward the countersteer a drift needs. Drifters use caster for this hands-light "self-steer" and for the camber gain on the loaded outer wheel at large steer angles. **[SIM] The sim cannot show this yet**: steering is position-controlled (PHYSICS_MODEL: δ_H = u·δ_H,lock). Self-steer needs a steering-system DOF (column inertia, EPS, driver torque) where the aligning torque can move the wheel, i.e. the FFB steering model run with a torque-input driver.

**(f) Weight distribution and yaw inertia.** [THEORY] More rear load raises the rear traction limit in (a) (harder to light up the rears) but also the rear lateral capacity; a lower yaw inertia I_zz makes transitions (direction changes) faster, since yaw acceleration = yaw moment / I_zz. Moving mass changes I_zz by the parallel-axis term m·d² (e.g. 20 kg moved from 1.0 m to 0.3 m from the CG: ΔI_zz = 20 × (0.09 − 1.0) = −18 kg·m², about 1 % of the DB's 1600 kg·m², ESTIMATED). Weight changes therefore act through mass, CG and inertia, which MB §F already requires.

**(g) Tyres.** [THEORY] Only the μ ratio front/rear and the rear μ·F_z against torque matter for (a); a lower rear μ makes the rear easier to saturate **and** lowers the lateral grip the car drifts on. Fitting a harder (lower-μ) tyre at the rear is what drifters actually do, so a per-axle tyre choice is a legitimate component, provided each tyre carries its own sourced data (GT §1). No published drift-tyre μ was found (§3.10), so a "drift tyre" class cannot be created honestly; the existing classes (R-compound 0.96, 200TW 0.92, extreme-performance summer 0.88, GT §1.3) can be mixed per axle.

**What this means for MB §C ("do not simply increase steering angle or reduce rear grip"):** none of the components below sets a yaw gain or a grip multiplier on the rear. Each changes a physical input (lock geometry, k_a/k_d, torque curve, tyre class per axle, mass position), and the sustained drift and the transitions follow from the tyre model's combined slip, the diff and the yaw dynamics.

### 1.3 Race physics notes (MB §D)

| Topic | Physics | What the sim needs | Data found |
|---|---|---|---|
| **Aero balance** | Downforce F = ½ρV²·C_L A at each axle. For neutral balance at speed, the front share of downforce should be close to the static front weight fraction (adjusted for tyre load sensitivity): a front-only device (canards, splitter) adds front load and makes the car oversteer at speed, a rear wing alone does the reverse. A wing therefore needs a splitter/canards and vice versa (MB §D). Ride height changes both (9 Lives CFD, §3.13: lowering 2 in changed lift +36 %, drag −6 %, vendor CFD, generation unclear) | `ClA_front`, `ClA_rear`, CdA, centre-of-pressure position, ride-height map (aerodynamics.md) | Verus canards: 60 lb at 100 mph, −10 lb drag (vendor CFD, read). No wing, splitter or whole-car number in lbs/N. **Not enough for a balanced package** |
| **Brake cooling and fade** | Pad μ depends on temperature (Ferodo DS2500 avg μ 0.41 over 0–500 °C, DS1.11 0.46 over 200–750 °C; Hawk optimum windows; §3.12); fluid boils at 312–325 °C dry (Motul, excerpt). Ducts raise heat rejection, not peak torque | brake thermal model (disc mass, cp, convection vs speed and duct flow), pad μ(T) | pad μ windows (vendor); **no duct flow or disc-temperature data**. Defer |
| **Diff tuning** | On power, more lock → more traction and more corner-exit understeer; on coast, more lock → stable entry but less rotation; 1.5-way splits the two (k_a > k_d). The yaw moment from a locked axle opposes turning when inner and outer rears turn at different speeds (RR-153 scope, RCVD) | already modelled (T_p, k_a, k_d) | only ramp angles for Cusco units (§3.7); **no k or TBR** → values ASSUMED with sweeps |
| **Ballast position** | Mass m at (x, y, z) changes CG (x̄ = Σm x / Σm), weight split, cross weight, I_zz by m·d² and roll inertia by m·(height)²; low and central is best | ballast mass and position per item (needs coordinates) | Cup: ballast box in the passenger floor, 10 lb plates (GT §2a; RR-116); exact position UNKNOWN |
| **Springs, ARBs, dampers** | wheel rate = k·MR²; roll-stiffness split sets steady-state balance | modelled | Cup values (VS); ND road parts in GT §2b and §3.8 |
| **Camber, toe** | camber thrust and μ loss; toe = static slip | not modelled (GT §5) | offset bushings (§3.8); FM recommended alignment (read) |

---

## 2. Base vehicle and how the catalogue is organised

- **Stock Cup = the DB** (`config/vehicle/mx5_cup_2026.json`, MB §B). Every catalogue item is a **delta from that base**, in SI, with its mass and position, so returning to stock is removing all deltas (MB §I).
- **Drift and Race builds start from the Cup car** (§0 item 5). Items marked **road** only make sense on the road ND2 base (GT §2b, P3) and are listed for completeness.
- **Positions** are given as a location class (e.g. "front overhang, ahead of front axle, low"). Coordinates are **UNKNOWN** for every item; the architecture needs a coordinate per item, which must be **ASSUMED** (stated method: measured from a public ND drawing or the item's known mounting point) until measured.
- Ids below are **research ids** (`<CAT>-nn`), proposals for the architecture session's catalogue ids, not final.
- Column **D/R**: D = drift relevance, R = race relevance, D+R both.

---

## 3. Catalogue (17 categories, MB §E)

Common fields per row: what it changes physically · published numbers (SI conversions mine, ESTIMATED arithmetic only) · mass/position · cost · installation/dependencies · source · tag/confidence.

### 3.1 Engine (ENG)

| Id | Class | D/R | Physical change | Published numbers | Mass / position | Cost | Install / dependencies | Source | Tag, conf. |
|---|---|---|---|---|---|---|---|---|---|
| ENG-00 | Sealed SKYACTIV-G 2.0 (Cup, stock) | — | base | 181 hp, 151 lb-ft (204.73 N·m) @ 4000; curve ESTIMATED | base | — | — | VS §2 | VERIFIED peaks / ESTIMATED curve |
| ENG-01 | Bolt-on turbo kit, ~7 psi (BBR Stage 1 class) | D+R | new WOT torque curve (higher and earlier peak), boost lag, intake temperature, more heat to cooling | **248 bhp @ 7150 rpm (184.9 kW); 236 lb-ft @ 3250 rpm (320.0 N·m)**, "about 7 psi"; crank or wheel **not stated** (a dyno sheet ships with the car); TSX30-71R twin-scroll turbo, front-mount intercooler, downpipe, intake, EcuTek calibration. A second quote, "250 hp at the tires" (FM marketing, excerpt), conflicts | turbo/manifold at the engine (front, high), intercooler in the front opening (ahead of front axle, low); **kit mass UNKNOWN** | GBP 4 995 + VAT fitted, GBP 4 395 + VAT DIY (2017); USD 5 695 at US launch (excerpt) | needs ECU calibration (ECU-02), uprated clutch (CLU-01: 320 N·m exceeds the ACT-derived OE ≈ 290 N·m), fuel system and cooling not specified by the press release; **not legal in Cup** | RR-122 (Motor1 2017-04-21, now **read**) | ASSUMED (V; crank/wheel basis unknown), low |
| ENG-02 | Engine swap (rotary turbo, Ford EcoBoost etc.) | D | whole engine: torque curve, mass, inertia, CG | ND drift car by Mazda Motorsports with a turbo 20B three-rotor, "1,000+ hp" (excerpt, V); EcoBoost-swapped ND with OS Giken LSD (excerpt) | UNKNOWN | UNKNOWN | gearbox, diff, cooling, chassis | RR-169 | UNKNOWN → **defer** |

Gap: no independent ND2 turbo/supercharger dyno curve was readable (GRM 403); no Rotrex/Kraftwerks/Edelbrock ND numbers.

### 3.2 Intake and exhaust (INX)

| Id | Class | D/R | Physical change | Published numbers | Mass / position | Cost | Source | Tag |
|---|---|---|---|---|---|---|---|---|
| INX-01 | Cold-air intake (ND1) | — | intake restriction, air temperature | Mishimoto dynamometer test (Dynapack, correction not stated): small low-rpm gain; **gains became negligible after a tune** | not stated | not captured | RR-162 (read, V) | UNKNOWN as a number → **defer** |
| INX-02 | Cat-back exhaust + tune | D+R | back-pressure; mass | CorkSport package +8 whp / +6 lb-ft @ 6500 rpm (GT §2b, excerpt V) | exhaust under the floor (centre/rear, low); masses not found | not found | RR-122 | ASSUMED (V) |
| INX-03 | Header | D+R | exhaust scavenging | no ND2 number; BBR reportedly dropped its ND2 header (emissions) and its intake after dyno testing (GRM, excerpt) | — | — | RR-122 | UNKNOWN → defer |

Forum figures (muffler 4–6 hp, header 0–4, cat 0–2) are not used: undated, unsourced.

### 3.3 ECU (ECU)

| Id | Class | D/R | Physical change | Published numbers | Cost | Install | Source | Tag |
|---|---|---|---|---|---|---|---|---|
| ECU-00 | Bosch MS6 Cup, sealed | — | base | release 0112 (VS) | — | — | VS §2 | VERIFIED |
| ECU-01 | Reflash tune (VersaTuner/Fab9 N1 class) on a road ECU | D+R | ignition/fuel map; possibly rev limit | ND2: **+7–11 whp** (ND1 +14–19 whp); dyno type not stated. One owner reports a 7300 rpm limit and 160 → 185 bhp (anecdotal) | not captured | road ECU only; **the Cup ECU is sealed**, so on the Cup base this item means "replace the Cup ECU", which is a different item (ECU-02) | RR-122 (Fab9 via lapmeta, excerpt) | ASSUMED (V) |
| ECU-02 | Standalone or open calibration (needed by ENG-01) | D+R | full map, boost control, limiter, launch | EcuTek RaceROM exists for the ND (excerpt; ND2 access status unclear) | — | prerequisite for ENG-01 | RR-122 | UNKNOWN |

Sim mapping: a torque change must be a new curve, not a multiplier (MB §F). With only "+x whp at y rpm" published, the honest form is the stock curve plus a vendor delta at the stated rpm, with the shape elsewhere ASSUMED (GT §2b proposed a uniform ×1.04–1.065; same ASSUMED status).

### 3.4 Cooling (COL)

| Id | Class | D/R | Physical change | Published numbers | Mass / position | Cost | Source | Tag |
|---|---|---|---|---|---|---|---|---|
| COL-00 | Cup: OEM cooling + Setrab diff cooler, pump, thermal control | — | base | VS §3 | — | — | VS | VERIFIED (parts) |
| COL-01 | Engine oil cooler, thermostatic (Mishimoto class), ND1 2016–18 | D+R | oil temperature under sustained load | claimed reduction "up to 57 °F" (the page also prints "29.5 °C", which does not match 57 °F = 31.7 K: vendor inconsistency); core 11 × 5.43 × 1.97 in (279 × 138 × 50 mm), 19-row stacked plate; ND2 version replaces the factory liquid-to-liquid cooler | front opening, ahead of front axle; **mass not published** | USD 742.95 | RR-163 (read, V) | ASSUMED (V); **no thermal model** → mass item only |
| COL-02 | Aluminium radiator | D+R | coolant heat rejection | **no ND radiator data found** (the Mishimoto aluminium radiator in results is NC-only) | — | — | — | UNKNOWN → defer |

Cooling has no physical effect in the sim until engine/oil/coolant temperatures exist. Under MB §F, its only honest effect today is **mass and position**, which itself is not published.

### 3.5 Gearbox (GBX)

| Id | Class | D/R | Physical change | Published numbers | Cost | Source | Tag |
|---|---|---|---|---|---|---|---|
| GBX-00 | SADEV 6-speed sequential (Cup) | — | base | overall 8.287 / 6.354 / 5.144 / 4.382 / 3.841 / 3.455 (VS, ESTIMATED reading) | retrofit kit USD 18 600, USD 19 755 installed (2017); Tom Long Racing claims a 1–2 s per-lap gain over the road 6MT | RR-165 (read, V), VS | ESTIMATED ratios |
| GBX-01 | ND road 6MT (road base; or a "budget" drift box) | D | ratios, shift time (H-pattern, clutch) | **5.087 / 2.991 / 2.035 / 1.594 / 1.286 / 1.000, R 4.696, FD 2.866** (same as RR-005); overall 14.58 / 8.57 / 5.83 / 4.57 / 3.69 / 2.866 | — | RR-164 (read, compiled from Mazda data), RR-005 | VERIFIED (RR-005 agrees) |
| GBX-02 | ND 6AT ratios (context only) | — | — | 3.538 / 2.060 / 1.404 / 1.000 / 0.713 / 0.582, FD 3.454 (USA) or 4.100 (JDM) | — | RR-164 | PUBLISHED-INCOMPLETE; not proposed |
| GBX-03 | Alternative final drive | D+R | wheel torque and speed per gear | **No manual ND alternative ratio found.** 3.909 (NB) and 4.10 (NA) are other generations (excerpt); the Cup ring and pinion is 3.455 (VS) | — | RR-128, VS | UNKNOWN → **defer** for the Cup box; road box 2.866 only |

Drift note (derived from §1.2): Cup 1st reaches 102 km/h at 7500 rpm, road 2nd 99 km/h, so the road box's 2nd ≈ the Cup's 1st (overall 8.57 vs 8.29). Gearing for drift therefore does not need a new part on the Cup car; torque is the limit.

### 3.6 Clutch and flywheel (CLU)

| Id | Class | D/R | Physical change | Published numbers | Mass / position | Cost | Source | Tag |
|---|---|---|---|---|---|---|---|---|
| CLU-00 | Cup: OEM pressure plate + ACT disc 0000-02-5438-SS + OEM flywheel | — | base | `clutch_torque_capacity` 307 N·m ASSUMED (VS) | — | — | VS | ASSUMED |
| CLU-01 | Uprated clutch, street (ACT HD class), 2016–18 | D+R | torque capacity, engagement | **312 lb-ft (423 N·m), "46 % over OE"** → OE ≈ 214 lb-ft (≈ 290 N·m), derived from the vendor's own ratio | bellhousing | not captured | RR-166 (excerpt, V) | ASSUMED (V); the OE ≈ 290 N·m inference is a **lead** for the ASSUMED 307 N·m (road clutch, not the Cup ACT disc) |
| CLU-02 | Race clutch, 6-pad (ACT HD/Race, SFI 1.1) | D | as above; harsher engagement | **399 lb-ft (541 N·m) at the crank, "87 % over OE"** (same OE ≈ 213 lb-ft) | as above | not captured | RR-166 (excerpt, V) | ASSUMED (V) |
| CLU-03 | Lightweight flywheel (ACT Streetlite class) | D+R | engine rotating inertia → rev rate, gear-change and clutch-kick response | **12.3 lb (5.58 kg)**; OEM ND mass **not found**, so the inertia change cannot be computed | engine rear (centre) | not captured | RR-166 (excerpt, V) | UNKNOWN (delta) → defer until the OEM mass is found |

Note: `rotating_inertia` in the DB is itself ASSUMED (0.15 kg·m², VS), so a flywheel delta would be a delta on a placeholder.

### 3.7 Differential (DIF)

| Id | Class | D/R | Physical change (model: T_p, k_a, k_d; differential.md) | Published numbers | Cost | Source | Tag |
|---|---|---|---|---|---|---|---|
| DIF-00 | Cup sealed LSD (0000-02-MS14-SD) | — | base | T_p 50 N·m, k 0.333/0.333 ASSUMED (VS) | — | VS | ASSUMED |
| DIF-01 | Mazda 2024 asymmetric LSD (ND3 road) | R | k_a < k_d by cam ramps | cam mechanism with different drive/coast ramp angles; **more lock on decel, less on accel**; manual cars only; no numbers (excerpt; GRM 403; Mazda USA spec deck not read) | — | RR-168 | PUBLISHED-INCOMPLETE (qualitative); values UNKNOWN |
| DIF-02 | Plate LSD, 1-way (Cusco Type MZ class) | D(entry-weak)/R | k_d ≈ 0 | ramp "55/0" or "55/55" (vendor notation not explained) | not captured | RR-167 (excerpt, V) | ASSUMED k |
| DIF-03 | Plate LSD, 1.5-way (Cusco MZ 1.5-way ND5RC; OS Giken Super Lock class) | R | k_a > k_d > 0 | no ND ramp angles/preload readable (Cusco's 8–10 kgf·m initial torque is the **NC** part, not used); OS Giken ND fits ND1/ND2, listing unreadable (410); earlier excerpt ramps 25/38, 24 plates (GT §2b) | Cusco USD 1 547 MSRP (USD 1 392–1 488 retail); OS Giken USD 1 450 MSRP (+ USD 150 tune) | RR-167, RR-128 | ASSUMED k, T_p |
| DIF-04 | Plate LSD, 2-way (Cusco Type RS class) | **D**/R | k_a ≈ k_d, high | ramp "55/20" or "55/55" (default); vendor claims initial torque 50–70 % lower than conventional cone-plate units | not captured | RR-167 (excerpt, V) | ASSUMED k |
| DIF-05 | Spool / welded diff | **D** | k → 1 (rigid axle) | no published numbers (common drift practice, unsourced) | — | — | ASSUMED (physics is exact: both wheels same speed); **needs a spool case in the solver** (k = 1 makes TBR infinite) |
| DIF-06 | Torsen-type (TBR-specified) | R | gear-type torque sensing, TBR | one excerpt mentions a Mazda Motorsports Torsen unit, TBR 2.7:1 drive / 2.2:1 coast, **generation not confirmed** | — | RR-168 (excerpt) | UNKNOWN for the ND |

What the published ramp angles can and cannot give: for one unit, k ∝ cot α_v (§1.2b), so a 55°/20° unit's coast/drive lock ratio would be cot 20°/cot 55° = **3.9** if "55/20" means drive/coast flank angles measured from the plane of rotation (convention **not confirmed**). Absolute k needs n_f, μ, r_f, r_r, which no ND unit publishes. A measured breakaway torque (bench, or "lift one wheel and torque-wrench") for any ND unit would turn T_p into PUBLISHED data.

### 3.8 Suspension (SUS)

Cup base springs 500 F / 300 R lbf/in = **87.6 / 52.5 N/mm** (VS, VERIFIED); Penske 12 + 12 LS clicks, HS 2-position (GT §2a).

| Id | Class | D/R | Physical change | Published numbers | Mass / position | Cost | Source | Tag |
|---|---|---|---|---|---|---|---|---|
| SUS-01 | Road coilover, 1-way (Öhlins Road & Track class) | road | spring rate, damping, ride height | **70 / 40 N/mm** (400/228 lb/in), target drop F 20 mm / R 15 mm; 1-way adjustable; mass and height range not found | unsprung/sprung split at each corner | USD 2 397–2 937 (retail) | RR-124 (excerpt V; page 429) | PUBLISHED-INCOMPLETE (V) once read |
| SUS-02 | Road coilover (MeisterR ZetaSport class) | road | as above | **8 / 4 kg/mm (78.5 / 39.2 N/mm)** | — | not captured | RR-171 (excerpt) | ASSUMED (V) |
| SUS-03 | Lowering springs (Swift Sport) | road | rate, ride height | **268 / 134 lb/in (46.9 / 23.5 N/mm)**; Spec-R 4.8/2.4 kg/mm (GT §2b) | — | not captured | RR-124 | ASSUMED (V) |
| SUS-04 | Flyin' Miata ND springs | road | rate | 300 F / 175 R lb/in (RF 205) at 13 in / 13.5 in "ride height" (basis unclear) | — | not captured | RR-123 | PUBLISHED-INCOMPLETE (V) |
| SUS-05 | Cup spring swap (stiffer/softer rates) | D+R | rate | **no published alternative Cup springs** (Cup rule: four matched springs) | — | — | RR-117 | ASSUMED if offered |
| SUS-06 | Front ARB 3 holes / disconnects (Cup) | R | roll stiffness | positions VERIFIED, per-hole rate UNKNOWN (GT §2a) | — | — | RR-116 | ESTIMATED/ASSUMED |
| SUS-07 | Tube ARBs (Racing Beat, Eibach class) | D+R | roll stiffness | 1.125 in × 0.188 in F; 27/16 mm (GT §2b) | — | — | RR-125 | ESTIMATED (geometry) |
| SUS-08 | Offset camber bushings / offset knuckle bushings | D+R | static camber range | FM ND offset camber bushing kit **≈ −2.3°** extra; Supermiata ND offset knuckle bushings **−2°** extra | — | not captured | RR-173 (excerpt, V) | ASSUMED (V); **no camber effect in the sim** |
| SUS-09 | Adjustable arms, roll-centre adjusters, bump stops | D+R | geometry | **none found for the ND** | — | — | — | UNKNOWN → defer |

Damping caution from GT §2b still applies: a spring part must state its damper, otherwise ζ-based damping silently rescales.

### 3.9 Steering (STR)

Base: ratio 15.5 on centre, lock 37°42′ / 32°06′, caster ≈ 8.3° (Cup, ESTIMATED), trail 0.044 m (SG §1).

| Id | Class | D/R | Physical change | Published numbers | Mass / position | Cost | Install / dependencies | Source | Tag |
|---|---|---|---|---|---|---|---|---|---|
| STR-01 | **Angle kit (knuckle + lower arm, often rack relocation)** | **D** | max road-wheel angle, Ackermann (often parallel), steering arm length (→ ratio), scrub/caster change | **No ND kit found.** Analogues: Wisefab WFR80 (NC / RX-8): **65°** lock, parallel steering, tie-rod pick-up in 2 positions, **uses a BMW E36/E46 rack** on the subframe, needs coilovers for clearance; Destroy or Die (NA/NB): **up to 65°** with rack spacers | knuckles at the front corners (unsprung); mass not found | Wisefab USD 2 750 (one listing) | rack change, coilovers, wheel offset/clearance; **ND EPS rack means NA-style rack spacers do not transfer** | RR-170 (excerpt, V) | **ASSUMED for the ND** (analogue chassis); D-only |
| STR-02 | Rack spacers / extended tie rods | D | rack travel → lock | NA-only products (SPL); no ND part | — | — | — | RR-170 | UNKNOWN for ND |
| STR-03 | Caster adjustment (Cup-legal) | D+R | trail, self-aligning torque, camber with steer | road spec 7°24′–8°18′ ±1° (RR-072); FM recommends "as much as possible" (8.0° suggested) | — | — | camber/caster need the geometry model | RR-172 (read, V), RR-072 | ESTIMATED |
| STR-04 | Quick-ratio rack | D+R | steering ratio | **none found for the ND** | — | — | — | — | UNKNOWN → defer |
| STR-05 | Hydraulic handbrake (see BRK-05) | D | rear brake torque without the pedal | — | — | — | — | — | — |

### 3.10 Tyres (TYR)

Base and classes: GT §1 (Cup slick base; R-compound 0.96; 200TW 0.92; extreme-performance summer 0.88; ratios ESTIMATED on an ASSUMED base μ).

| Id | Class | D/R | Physical change | Published numbers | Source | Tag |
|---|---|---|---|---|---|---|
| TYR-01 | Per-axle tyre choice (front ≠ rear class) | **D** | μ front/rear ratio; rear μ·F_z vs torque (§1.2a) | uses GT §1.3 class ratios; no new data needed | GT | ESTIMATED (ratio) |
| TYR-02 | 100–120TW "semi-slick" (Nankang NS-2R class), common drift/club tyre | D+R | μ, wear | UTQG **TW120** for 205/45 R17 88W and **TW180** for 205/50 R15 (retail listings; BRSCC lists 215/45 R17 91W XL as "100TW", RR-120: **conflict**); **no independent grip test** (Tyre Reviews has none) | RR-161 (excerpt), RR-120 | UNKNOWN μ → **defer** (or map to the 200TW class, ASSUMED, flagged) |
| TYR-03 | Dedicated "drift tyre" (low-μ, high-wear rear) | D | lower rear μ | **no published μ, test or mass found** | — | UNKNOWN → defer |
| TYR-04 | 200TW in other brands (RT660+, A052) | D+R | as 200TW class | Tire Rack 2025 (via Tyre Reviews, excerpt): dry braking RT660+ 28.7 m, A052 29.2 m (speed not captured), **245/40 R18 test size** | RR-113 | inside the 1–3 % class spread (GT §1.2C); one class entry |
| TYR-05 | Wider tyre (e.g. 225/45 or 245/40 R17) | D+R | contact patch, cornering stiffness, mass, rotating inertia, needs wider wheel | **no same-tyre width comparison found**; tyre masses not found | — | UNKNOWN → defer |

Tyre pressure as a drift tool (rear pressure up) needs the pressure model (GT §5) → deferred.

### 3.11 Wheels (WHL)

| Id | Class | D/R | Physical change | Published numbers | Cost | Source | Tag |
|---|---|---|---|---|---|---|---|
| WHL-00 | Cup Rays 17×7.5 | — | base | mass not found | — | VS | UNKNOWN mass |
| WHL-01 | OEM ND 17×7 | road | — | **17.8 lb (8.07 kg)** | — | RR-127 (excerpt; page 403) | ASSUMED (provenance) |
| WHL-02 | Lightweight 17×9 forged (Tobu class) | D+R | unsprung mass, wheel inertia, width (allows wider tyre), offset → track and scrub | **15.5 lb (7.03 kg)** | not captured | RR-160 (excerpt, V) | ASSUMED (V) |
| WHL-03 | 17×9 ET45 cast/flow-formed (Apex SM-8RS) | D+R | as above | **16.0 lb (7.26 kg)**, ET45 | not captured | RR-160 | ASSUMED (V) |
| WHL-04 | 17×8 +45 flow-formed (Kogeki) | D+R | as above | **15.95 lb (7.23 kg)** | not captured | RR-160 | ASSUMED (V) |
| — | Enkei RPF1 17×9 +35 | — | — | 25.55 lb vs 11.8 lb in two listings: both implausible | RR-160 | not used |

Rule: a wheel item changes unsprung mass and spin inertia (annulus method, RR-099), and its offset changes track width and scrub radius; a wider wheel is a precondition for a wider tyre (TYR-05). Cup track max 1495/1505 mm (VS) applies only in Cup mode.

### 3.12 Brakes (BRK)

Base: Brembo Racing front kit 4-piston, PAGID pads; rear stock 280 mm; front torque 2000 N·m ESTIMATED (VS §8).

| Id | Class | D/R | Physical change | Published numbers | Mass / position | Cost | Source | Tag |
|---|---|---|---|---|---|---|---|---|
| BRK-01 | OEM ND rotors (road base) | road | — | **front 280 × 22 mm vented (min 20); rear 280 × 9.5 mm solid (min 7.5)** | — | — | RR-126 (Brembo catalogue, now **read**) | PUBLISHED-INCOMPLETE (aftermarket catalogue) |
| BRK-02 | Race pad, high-temperature (Ferodo DS1.11 class) | R | pad μ(T) | **avg μ 0.46 over 200–750 °C** | — | not captured | RR-154 (read, V) | PUBLISHED-INCOMPLETE (V, average not a curve) |
| BRK-03 | Track pad, all-round (Ferodo DS2500 class) | D+R | pad μ(T) | **avg μ 0.41 over 0–500 °C** (older catalogues 0.42 / 0.46, other ranges; a retailer's 0.50 is an outlier) | — | not captured | RR-154 (read, V) | PUBLISHED-INCOMPLETE (V) |
| BRK-03b | Hawk track compounds (temperature windows only) | D+R | μ(T) | HP+ 38–427 °C (opt. 149–316); DTC-30 38–649 (opt. 38–427); DTC-60 204–871 (opt. 371–593); DTC-70 204–871 (opt. 427–649; a second source differs). μ only as a graph | — | — | RR-155 (read, retailer) | PUBLISHED-INCOMPLETE (ranges); μ UNKNOWN |
| BRK-03c | Pagid RS29 class | R | μ(T) | μ ≈ 0.40–0.50 (three distributor values), ≈ 100–700 °C | — | — | RR-156 (excerpt) | ASSUMED |
| BRK-04 | Big brake kit (Brembo GT; Wilwood; FM Stage 4/5) | R | disc radius (torque per bar), thermal mass, unsprung mass, bias | Brembo GT: **328 × 28 mm two-piece, 4-piston monobloc** (read); Wilwood: 12.19 in (310 mm) or 11.00 in (279 mm) rotors; FM Stage 4 2-piece/4-piston from USD 2 198; Stage 5 6-piston from USD 2 728. FM front "little big brake" (aluminium caliper, stock rotor): **−5.45 lb (−2.47 kg) per front corner** vs stock, USD 649–699. Piston diameters and per-corner masses not found | front corners (unsprung) | as listed | RR-126, RR-157 (excerpt, V) | ESTIMATED/ASSUMED; **effect in a cold, μ-limited sim ≈ only mass** (GT §2b) |
| BRK-05 | Hydraulic handbrake (drift) | **D** | rear brake torque on a separate lever; locks rears for entry/rotation | universal levers (Wilwood, IRP); **no ND kit or rear-caliper data**; FM drift caliper kit is NA/NB only | cabin (centre) | — | RR-157 (excerpt) | rear torque from the DB's 1200 N·m hardware ESTIMATE (VS); input mapping needs a new driver input |
| BRK-06 | Proportioning (bias) valve | D+R | rear line pressure reduction → bias | Wilwood: activation 150–1200 psi (retailers 100–1500 / 100–1000 psi), up to 57 % rear reduction (sources conflict) | cabin | — | RR-158 (excerpt, V) | ASSUMED; **not Cup-legal** (bias fixed, VS) |
| BRK-07 | Racing brake fluid | R | boiling point → fade limit | Motul RBF 660 **325 °C dry / 204 °C wet**; RBF 600 **312 / 205 °C** (another seller 216 °C wet); Castrol SRF only from an old forum post (not used) | — | — | RR-159 (excerpt of the maker's sheet) | PUBLISHED-INCOMPLETE once the PDF is read; **needs a thermal model** |
| BRK-08 | Brake cooling ducts | R | convective cooling vs speed | **no ND data found** | front corners | — | — | UNKNOWN → defer |

### 3.13 Aerodynamics (AER)

Base: no downforce, CdA 0.7 m² ASSUMED (VS §9). Cup rule: bodywork as delivered.

| Id | Class | D/R | Physical change | Published numbers | Mass / position | Cost | Install / dependency | Source | Tag |
|---|---|---|---|---|---|---|---|---|---|
| AER-01 | Front canards (Verus class) | R | front downforce, drag | **60 lbf (267 N) downforce at 100 mph and 10 lbf (44 N) less drag**, from vendor CFD of the ND body. At q = ½·1.225·44.7² = 1 224 Pa: **ΔC_L A_front ≈ 0.22 m², ΔC_D A ≈ −0.036 m²** (my conversion). Earlier excerpt said 54 lb / −14 lb (RR-130): superseded by the read page | front bumper corners, ahead of front axle; mass not stated (carbon) | USD 229 (sold out) | front-only: **shifts balance forward; must pair with rear downforce** | RR-174 (read, V) | ASSUMED (V, CFD without conditions), low |
| AER-02 | Aero kit: dive planes, side splitters, flat underbody, diffuser, rear suspension covers (Verus Ventus 1) | R | downforce F/R, drag | page claims only "increases downforce vs OEM"; a 22-page informative PDF (likely with AoA data) **could not be extracted** | underbody (low) | USD 1 649.95 | non-invasive; dive planes taped | RR-175 (read, V) | UNKNOWN → re-read the PDF |
| AER-03 | Rear wing, uprights to the boot lid (Verus A0173A) | R | rear downforce, drag, pitch | **no downforce/drag published**; "300+ lb" is a load capacity, not a measurement; adjoint CFD (blog 2024-03-14) | boot lid (rear overhang, high: raises CG slightly) | not captured | reinforcement of the boot lid; balance needs a front device | RR-175 (read, V) | UNKNOWN |
| AER-04 | Rear wing (9 Lives "Big Wang" class), 68 in (1.73 m) | R | as above | "up to 15.2:1 lift/drag" (open-air CFD, wing alone); airfoil **13.6 lb (6.2 kg)** without end plates | rear, high | not captured | mounts; front balance device | RR-176 (excerpt, V) | ASSUMED (V); no absolute force |
| AER-05 | Wing + splitter + air dam package (9 Lives CFD, Morlind) | R | downforce, balance | **percent only**: drag within 0.5 % of stock, downforce +253 %, aero balance 69 % (definition not given); wing at 5° stalled; car lowered 2 in: drag −6 %, lift +36 %. **Generation not stated (probably pre-ND)**, and no baseline lift in N | — | — | — | RR-176 (read, V) | not usable without a baseline (UNKNOWN) |

Conclusion: no balanced front + rear package has absolute numbers. Aero is **deferred**; the first step is extracting the Verus Ventus PDF and getting any baseline ND C_L/C_D (the road ND's Cd was not found in any source read; the NC was 0.32 RHT / 0.34 soft top, excerpt).

### 3.14 Chassis (CHS)

| Id | Class | D/R | Physical change | Published numbers | Source | Tag |
|---|---|---|---|---|---|---|
| CHS-00 | Cup roll cage (homologated) | — | base | mass UNKNOWN | VS | — |
| CHS-01 | Bolt-in roll bar (road base: Hard Dog, Blackbird class) | road | mass (high, behind seats), torsional stiffness | ND versions exist; **no mass**; NC Zerek bar 37 lb (different chassis) | RR-177 (excerpt) | UNKNOWN → defer |
| CHS-02 | Braces, seam welding | D+R | torsional stiffness | **no ND figure**; the sim treats the body as rigid (no chassis compliance), so stiffness gains have **no modelled effect** | — | not representable; defer |

### 3.15 Weight reduction (WGT)

| Id | Class | D/R | Physical change | Published numbers | Source | Tag |
|---|---|---|---|---|---|---|
| WGT-00 | Road ND2 masses (context) | road | — | soft top 2 332 lb (MT) / 2 381 lb (AT) (2016, excerpt); RF 2 445 lb (≈ +113 lb); Mazda Japan 990S 990 kg | RR-129, RR-178 (excerpt) | PUBLISHED-INCOMPLETE once read |
| WGT-01 | Remove Cup ballast plates | D+R | mass, CG, inertia | plates are 10 lb (4.54 kg) steel, P/N 0000-08-5128-10 (GT §2a); **how many a typical Cup car carries is UNKNOWN** (it depends on the car's dry mass, also UNKNOWN) | RR-116 | ASSUMED count |
| WGT-02 | Lightweight battery | D+R | mass at the battery location | Fab9 lithium 1.7 kg; OEM mass not found (GT §2b) | RR-129 | UNKNOWN delta |
| WGT-03 | Strip items (seats, carpet, A/C, airbag), carbon panels, polycarbonate glass | road | mass, CG | **no per-item ND masses found** | — | UNKNOWN → defer |

Implementation rule (MB §F): each removal is a negative point mass at its location; the CG, weight split and I_xx/I_yy/I_zz update by the parallel-axis theorem. With no item masses, only WGT-01 can be offered, and only with an ASSUMED plate count.

### 3.16 Ballast (BAL)

| Id | Class | D/R | Physical change | Published numbers | Source | Tag |
|---|---|---|---|---|---|---|
| BAL-00 | Cup ballast box, passenger floor, 10 lb plates | — | base | box mandatory, in the passenger-side floor (GT §2a; excerpt for location); position coordinates UNKNOWN | RR-116 | VERIFIED (plates, box) / UNKNOWN (coordinates) |
| BAL-01 | Ballast repositioning (open rules) | R | CG, cross weight, I_zz | no data needed: physics is exact (§1.3); legal rules (Cup: box fixed) only | — | implementable with ASSUMED coordinates |
| BAL-02 | Driver-side vs passenger-side placement | R | lateral CG offset (left/right corners) | `cg_lateral_offset` = 0 ASSUMED today (VS) | VS | ASSUMED |

The older Global MX-5 Cup minimum of 2 415 lb with driver, no fuel (excerpt, ≈ 2017) differs from the TR's 2 475 lb incl. fuel (VS, VERIFIED); the TR governs.

### 3.17 Vehicle setup and alignment (SET)

| Id | Item | D/R | Range / value | Source | Sim now? |
|---|---|---|---|---|---|
| SET-01 | Cup baseline (camber −2.8/−3.0°, toe 1.5 mm out F / 1 mm in R, RH 4-3/8 in, cross 50.5 %) | — | GT §2a | RR-116 | camber/toe: no |
| SET-02 | Road alignment, FM recommendation (ND) | road | front camber −1.8° ("as much as possible"), caster 8.0°, toe-in 1/16 in total F and R; rear camber −1.8°; FM notes the ND is "not really aligned at the factory" | RR-172 (read, V) | no |
| SET-03 | "Spirited" road alignment (TopMiata) | road | F −1.2 to −1.6°, R −1.5 to −1.9°, caster 6–7° | RR-172 (excerpt) | no |
| SET-04 | Drift alignment | D | **no published ND drift alignment found**; physics (§1.2e): max caster, front camber for the loaded wheel at lock, rear toe for stability | — | no |
| SET-05 | Diff preload / locking, brake bias, ARB, springs, ride height | D+R | per installed component (MB §G) | §3.7, §3.8, §3.12 | partly (ARB, diff, springs) |

---

## 4. Proposed initial builds (MB §J stage 4)

### 4.1 Stock Cup (reference, MB §B)

Exactly the DB: ENG-00 sealed 2.0, ECU-00 Bosch MS6 Cup, GBX-00 SADEV, CLU-00, DIF-00 sealed LSD, Cup springs 87.6/52.5 N/mm + Penske dampers, front ARB Medium, rear ARB, Brembo front kit + PAGID pads, Michelin 20/61-17 H on Rays 17×7.5, BAL-00 ballast to 2 475 lb with driver and fuel, Cup baseline alignment (SET-01). **No catalogue item installed.** Justification: MB §B; every number already carries its DB status.

### 4.2 Drift build (proposal)

| Component | Choice | Why (§1.2) | Data status |
|---|---|---|---|
| Diff | **DIF-04 2-way plate LSD**, high k_a = k_d; option DIF-05 spool | condition (b): both rears drive; coast lock for entries | k, T_p ASSUMED (sweep k 0.5–0.9); spool needs a solver case |
| Steering | **STR-01 angle kit**, ~60–65° lock, parallel Ackermann; STR-03 caster at max | conditions (c), (d), (e) | lock and Ackermann ASSUMED by analogy (NC/NA kits); needs per-wheel steer + lock parameter; self-steer needs a steering DOF |
| Engine | **ENG-01 turbo** (BBR class) + ECU-02 + CLU-01/02 | condition (a): 320 N·m (if crank) gives axle torque ÷ traction ≈ 1.2 in 2nd (vs 0.77 stock) | peak values vendor (ASSUMED), curve shape ESTIMATED by the engine.md two-point method + ASSUMED spool; crank/wheel basis unknown |
| Tyres | **TYR-01**: front R-compound class (0.96), rear 200TW class (0.92) | condition (a), (g): lower rear μ than front, both real tyre classes | ESTIMATED ratios on the ASSUMED base μ |
| Brakes | **BRK-05 hydraulic handbrake** on the stock rear calipers | entry and rotation by rear lock | rear torque ESTIMATED 1200 N·m (VS); new driver input |
| Mass | WGT-01 remove ballast (no minimum weight) | lower mass and I_zz for transitions | plate count ASSUMED |
| Gearbox, springs, ARB, wheels | keep Cup | no evidence-based change; Cup 1st/2nd suit drift speeds | — |
| Cooling | COL-01 oil cooler (mass only) | sustained high load | thermal effect not modelled |

### 4.3 Race build (proposal, open rules)

| Component | Choice | Why | Data status |
|---|---|---|---|
| Mass | **WGT-01** remove ballast; **BAL-01** any ballast kept placed low and central | lower mass, CG, I_zz | ASSUMED plate count and coordinates |
| Diff | **DIF-03 1.5-way** (k_a > k_d) | traction on exit, stable but rotatable entry (§1.3) | ASSUMED k_a, k_d, T_p with sweeps |
| Engine / ECU | **ENG-01** at lower boost is speculative; a defensible first step is an open ECU (ECU-02) with the ECU-01 vendor delta (+7–11 whp) | power | ASSUMED (V) |
| Tyres | keep the Cup slick (already the best class in GT §1) | — | base |
| Suspension | Cup springs and Penske dampers; SUS-06 front ARB hole as a setup item | Cup parts already race parts | per-hole rate ESTIMATED/ASSUMED |
| Brakes | BRK-02/03 pad + BRK-07 fluid + BRK-08 ducts **as data-only items until a brake thermal model exists** | consistency, not peak torque | vendor μ windows; no duct data |
| Aero | **deferred**; AER-01 canards alone would make the car oversteer at speed and are not a balanced package | MB §D needs balance | vendor CFD only |
| Alignment | SET camber/toe **deferred** (no camber/toe model) | — | — |

Honest summary for the owner: on today's model the Race build differs from Stock mainly through mass and diff settings; the larger race gains (aero, brakes, camber) come after their models.

---

## 5. Implement now vs ESTIMATED/ASSUMED vs defer (MB §J stage 3 readiness)

| Category | Implement now (existing CarSpec fields, sourced) | Implement with ESTIMATED/ASSUMED values (method) | Defer (reason) |
|---|---|---|---|
| 1 Engine | — | ENG-01: two-point curve (peak torque @ rpm, peak power @ rpm) by the engine.md §3.2 method (ESTIMATED shape), spool region ASSUMED, crank basis ASSUMED | ENG-02 swaps (no data) |
| 2 Intake/exhaust | — | INX-02 vendor delta at one rpm, shape ASSUMED | INX-01, INX-03 |
| 3 ECU | — | ECU-01 vendor delta (road base only) | ECU-02 as a physics item (no data beyond enabling ENG-01) |
| 4 Cooling | — | mass only, mass ASSUMED | thermal effect (no model, no data) |
| 5 Gearbox | GBX-01 road 6MT ratios (VERIFIED, road base) | — | GBX-03 final drives (none found) |
| 6 Clutch | — | CLU-01/02 capacity (vendor) | CLU-03 flywheel (OEM mass unknown; base inertia ASSUMED) |
| 7 Differential | model exists (T_p, k_a, k_d) | DIF-02/03/04 with ASSUMED k and T_p, sweeps; relative ramp-angle scaling (cot α) ESTIMATED | DIF-05 spool until the solver supports k = 1; DIF-01/06 values |
| 8 Suspension | SUS-01/03/04 rates (road base), SUS-06 disconnect | SUS-06 holes, SUS-07 bars (geometry) | SUS-08 camber, SUS-09 geometry parts (no model/data) |
| 9 Steering | — | STR-01 lock and Ackermann (ASSUMED, analogue), once per-wheel steer exists | STR-04 quick rack; self-steer until a steering DOF |
| 10 Tyres | TYR-01 per-axle classes (GT ratios) | — | TYR-02/03/05 (no μ, no masses) |
| 11 Wheels | — | WHL-01…04 masses (vendor) → unsprung mass and spin inertia (annulus, RR-099) | Cup wheel mass UNKNOWN |
| 12 Brakes | — | BRK-05 handbrake (rear torque ESTIMATED), BRK-04 mass only | pads, fluid, ducts, BBK torque/fade (thermal model) |
| 13 Aero | — | — | all (no balanced package; no baseline C_L) |
| 14 Chassis | — | — | rigid body; no stiffness data |
| 15 Weight reduction | — | WGT-01 plates (count ASSUMED) | WGT-02/03 (item masses) |
| 16 Ballast | mass (plates VERIFIED) | position (coordinates ASSUMED) | — |
| 17 Setup | ARB, diff (when items installed) | ride height via CG only (crude, GT) | camber, toe, pressures, damper clicks (GT §4) |

Model work this implies (for `simulation-engineer`, report only): (1) per-wheel road-wheel angles from rack travel with Ackermann geometry and a max-lock parameter; (2) a handbrake driver input acting on the rear brakes only; (3) a spool case in the diff (rigid coupling); (4) a steering DOF with aligning torque for caster self-steer; (5) catalogue items as point masses with coordinates feeding mass, CG and inertia (MB §A); plus the GT §5 list (camber, toe, ride height, damper map, pressure, aero, wet, thermal).

---

## 6. Assumptions

1. Rear static load 48 % and μ = 1.0 in §1.2 are the DB's ASSUMED values; the drift-condition ratios scale directly with them (rear μ 0.92 → ratios ÷ 0.92).
2. Drivetrain efficiency 0.94 (product of the DB's ASSUMED 0.98 and 0.96).
3. The BBR 236 lb-ft is treated as crank torque for the worked example; if it is wheel torque, the axle-torque ratio is higher.
4. NA/NC angle-kit lock figures stand in for an ND kit (ASSUMED analogue); ND knuckle, rack and EPS packaging may not allow 65°.
5. Cusco "55/20" read as drive/coast ramp angles from the plane of rotation (convention not confirmed).
6. Vendor CFD numbers assumed to be for a complete car at the stated speed (conditions not stated).

---

## 7. Validation implications (MB §I, for `testing-engineer`)

- **Drift emergence test (proposal):** on a skidpad, Stock vs Drift build with identical driver inputs; expect only the Drift build to hold |β| > 20° for > 5 s with countersteer, and expect the result to disappear if (separately) k is set to the stock value, the lock is reset, or the turbo is removed. This tests that drift comes from the components, not a mode.
- **Diff:** with DIF-05 the rear wheel speeds stay equal; with DIF-02 (k_d = 0) the coast torque split is open.
- **Lock:** with STR-01 the maximum road-wheel angle equals the item's value; Ackermann percentage matches the geometry.
- **Mass:** each WGT/BAL item changes mass, CG and I_zz by the parallel-axis amounts (exact).
- **Aero (later):** force ∝ V², balance at a stated speed.

---

## 8. Outstanding questions

1. Director/architect: Drift and Race builds based on the **Cup car** (recommended) or on the road ND2 base (P3)?
2. Director: may ASSUMED-analogue items (STR-01 angle kit with NC/NA lock figures; DIF-04 with sweep values) be offered, flagged, or must they wait for ND data?
3. `simulation-engineer`: the four model features in §5 (per-wheel steer + lock, handbrake input, spool, steering DOF).
4. Research leads (need a browser or a manual download): the Verus Ventus informative PDF (aero vs AoA); the Hindiyeh thesis PDF (numeric drift examples, test car diff); the Gadola/Chindamo/Lenzo LSD paper; GRM ND2 dyno and ND turbo articles; the Mazda Motorsports 2019 ND2 homologation PDF (part masses, ballast); IMSA 2026 TR; Mazda USA 2024 MX-5 spec deck (asymmetric LSD numbers); the Motul data-sheet PDFs; any ND road Cd from a Mazda press kit.
5. Data that would unlock items: OEM ND flywheel mass; any ND LSD breakaway torque; Cup car dry mass (→ ballast count); ND per-item masses (seats, roof, battery, A/C).
6. Clutch lead for `powertrain-engineer`: ACT's ratios imply an OE ND road clutch capacity ≈ 213 lb-ft ≈ 290 N·m (vendor-derived), versus the DB's ASSUMED 307 N·m (Cup car: different ACT disc).

---

## 9. Proposed register entries (not applied; ADR-019)

| Id | Title | Org / author | URL | Date | Type | Read? | Use |
|---|---|---|---|---|---|---|---|
| RR-150 | Dynamics and Control of Drifting in Automobiles (PhD thesis) | R. Y. Hindiyeh, Stanford DDL | https://ddl.stanford.edu/publications/thesis/dynamics-and-control-drifting-automobiles | 2013 | Secondary (thesis) | Abstract read; PDF too large for the fetch tool | Drift equilibrium, rear-drive lateral authority |
| RR-151 | Handling characteristics and stability of the steady-state powerslide motion of an automobile, Regular and Chaotic Dynamics 14(6) 682–692 | J. Edelmann, M. Plöchl (TU Wien) | https://www.mathnet.ru/eng/rcd1007 | 2009 | Secondary (journal) | Abstract read | Powerslide instability, four-wheel model |
| RR-152 | Drift equilibria and control of RWD vehicles (Georgia Tech DCSL papers, e.g. cep10.pdf; Righetti et al. SAE WCX 2024) | E. Velenis, P. Tsiotras et al.; Righetti et al. | https://dcsl.gatech.edu/papers/cep10.pdf ; https://www.research.unipd.it/bitstream/11577/3514061/1/SAE_WCX_Drifting_Binetti.pdf | 2010 (ASSUMED); 2024 | Secondary | **Excerpt only** | Context for drift equilibria |
| RR-153 | Revisiting the mechanical limited-slip differential for high-performance and race car applications, Engineering Letters 29(3) 824–839; and On the passive LSD… (AVEC'18) | M. Gadola, D. Chindamo, B. Lenzo | https://shura.shu.ac.uk/30090/ ; https://shura.shu.ac.uk/21372/1/Gadola2018passive.pdf | 2021; 2018 | Secondary (journal/conference) | **Not read** (bot block) | LSD yaw moment, scope |
| RR-154 | Ferodo Racing DS2500 and DS1.11 product pages | Ferodo Racing | https://www.ferodoracing.com/products/car-racing/brake-pads/DS2500 ; …/DS1.11 | n/d | Vendor (maker) | **Read** | Pad average μ and range (§3.12) |
| RR-155 | Hawk brake compound temperature ranges (HP+, DTC-30/60/70); Hawk compound chart | Pegasus Auto Racing; Hawk via Tire Rack | https://www.pegasusautoracing.com/productdetails.asp?RecID=8347 ; https://www.tirerack.com/images/pdf/product/HawkCompoundChartTRACK.pdf | n/d | Retailer / maker | Read (Pegasus); chart excerpt | Pad temperature windows |
| RR-156 | Pagid RS29 μ and temperature (distributor listings); Pagid RST chart | distributors; Pagid | https://www.design911.com/uploads/images/product/pagid/Pagid_RST_Friction-Compound.pdf | n/d | Distributor / maker | **Excerpt**; maker PDF 403 | Pad μ (ASSUMED) |
| RR-157 | Flyin' Miata ND brake kits (front LBBK, Stage 2–5) | Flyin' Miata | https://flyinmiata.com/products/nd-stage-4-big-brake-kit ; https://flyinmiata.com/ND/fm-nd-front-little-big-brake-kit.html | n/d (prices seen 2026-12-20) | Vendor | **Excerpt** (429) | BBK masses/prices |
| RR-158 | Wilwood proportioning valve data sheet ds488; Wilwood ND kit listing | Wilwood; JEGS | https://www.wilwood.com/PDF/DataSheets/ds488.pdf ; https://www.jegs.com/i/wilwood-950-140-14233-d-forged-dynalite-big-brake-front-hat-kit-2016-2017-mazda-miata-fiat-124-spider | n/d | Vendor / retailer | **Excerpt** | Bias valve range; BBK rotor |
| RR-159 | Motul RBF 600 and RBF 660 Factory Line data sheets | Motul | https://azupim01.motul.com/media/motulData/DO/base/rbf_660_factory_line_en_za_motul_48200_20250911.pdf ; …rbf_600… | 2025-09-11 (file name) | Maker | **Excerpt** (PDF not decodable by the fetch tool) | Fluid boiling points |
| RR-160 | ND wheel masses: Tobu 17×9 (Flyin' Miata), Apex SM-8RS 17×9 ET45, Kogeki 17×8 | Flyin' Miata; Apex | https://flyinmiata.com/products/tobu-17x9-forged-wheel ; https://apexwheels.com/wheels/apex-sm8rs-17x9-et45-wheels-4x100mm-54-1mm | n/d | Vendor | **Excerpt** | Wheel masses |
| RR-161 | Nankang NS-2R ND-size listings (UTQG) and Tyre Reviews NS2R page | retailers; Tyre Reviews | https://tyrereviews.com/Tyre/nankang/NS2R | n/d | Retailer / tertiary | **Excerpt** | UTQG; absence of grip tests |
| RR-162 | Mishimoto 2016 Mazda Miata intake, part 3: testing and results | Mishimoto | https://www.mishimoto.com/engineering/2016/02/the-2016-mazda-miata-intake-part-3-testing-and-results | 2016-02-08 | Vendor (test) | **Read** | Intake effect (negligible after tune) |
| RR-163 | Mishimoto ND oil cooler kit, thermostatic (MMOC-MIA-16T) | Mishimoto | https://www.mishimoto.com/oil-cooler-kit-silver-thermostatic-fits-mazda-miata-2016-2018.html | n/d | Vendor | **Read** | Oil cooler data, price |
| RR-164 | MX-5 SkyActiv transmission ratios (6MT, 6AT, LSD fitment) | roadster.blog | https://www.roadster.blog/2015/03/mx-5-skyactiv-transmission.html | 2015-06-11 | Secondary (compiled from Mazda data) | **Read** | Road gear ratios; OEM Super-LSD (GKN), 6AT no LSD |
| RR-165 | Gearbox testing for Mazda Global MX-5 Cup | Tom Long Racing | https://tomlongracing.com/2020/02/13/gearbox-testing-for-mazda-global-mx-5-cup/ | 2020-02-13 | Team (V) | **Read** | SADEV retrofit price, claimed gain |
| RR-166 | ACT ND clutch kits (HD/Perf Street 312 lb-ft; HD/Race SFI 399 lb-ft) and Streetlite flywheel 12.3 lb | ACT; MA Performance; Vivid | https://advancedclutch.com/articles/new-product-press-releases/act-releases-sfi-approved-performance-clutch-kits-for-the-mazda-mx-5-miata-nd ; https://www.maperformance.com/products/act-hd-perf-street-sprung-clutch-kit-2016-mazda-mx-5-miata-nd-zm10-hdss | n/d | Vendor | **Excerpt** | Clutch capacity, flywheel mass |
| RR-167 | Cusco ND LSD listings (Type MZ 1-way, Type RS 2-way, MZ 1.5-way ND5RC) | Vivid Racing; ModBargains | https://www.vividracing.com/cusco-lsd-typers-2way-way-rear-mazda-mx5-20162022-p-156484450.html ; https://modbargains.com/cusco-lsd-mz-1-5-way-nd5rc-miata | n/d | Retailer | **Excerpt** | Ramp angles, prices |
| RR-168 | Mazda 2024 MX-5 asymmetric LSD (GRM, Motor1, Mazda USA spec deck) | GRM; Motor1; Mazda USA | https://grassrootsmotorsports.com/news/icymi-2024-nd-miata-club-gets-new-limited-slip-and-driving-mode | 2023–24 | Press / primary | **Excerpt** (GRM 403; deck not read) | Asymmetric LSD (qualitative) |
| RR-169 | Rotary-powered ND Miata drift car build (Kyle Mohan) | Mazda Motorsports; PASMAG | https://www.mazdamotorsports.com/2017/05/02/racecar-build-rotary-powered-nd-miata-drift-car/ ; https://pasmag.com/features/vehicle-features/rotary-at-heart-kyle-mohan-mazda-mx5-nd | 2017-05-02 | Press (V) | **Excerpt** | Context (swap) |
| RR-170 | Drift angle kits: Wisefab WFR80 (NC/RX-8); Destroy or Die (NA/NB); SPL NA rack parts | Wisefab via DriftHQ, MA Performance; Driftworks | https://drifthq.com/products/wisefab-mazda-rx-8-miata-nc-front-drift-angle-lock-kit-wfr80-lhd ; https://www.driftworks.com/destroy-or-die-mazda-mx5-miata-eunos-front-knuckle-kit.html | n/d | Vendor | **Excerpt** | Lock-angle analogue (ASSUMED for ND) |
| RR-171 | MeisterR ZetaSport ND coilover rates | Tegiwa | https://www.tegiwa.com/collections/meisterr/products/meisterr-zetasport-coilovers-mazda-mx5-nd-15 | n/d | Retailer | **Excerpt** | Spring rates |
| RR-172 | Align your suspension (ND recommended alignment); TopMiata ND alignment | Flyin' Miata; TopMiata | https://help.flyinmiata.com/en_us/align-your-suspension-chakras-By4oIc2zj.md ; https://www.topmiata.com/?p=203810 | n/d | Vendor / enthusiast | **Read** (FM); excerpt (TopMiata) | Road alignment ranges |
| RR-173 | ND offset camber bushing kit; Supermiata ND offset knuckle bushings | Flyin' Miata; 949 Racing | https://flyinmiata.com/products/nd-offset-camber-bushing-kit ; https://949racing.com/product/supermiata-nd-offset-knuckle-bushings/ | n/d | Vendor | **Excerpt** (429/403) | Camber range extension |
| RR-174 | Verus canards for ND (Flyin' Miata listing) | Verus Engineering / Flyin' Miata | https://flyinmiata.com/products/verus-canards-for-nd | n/d (seen 2026-12-20) | Vendor CFD | **Read** | Front downforce/drag claim |
| RR-175 | Verus Ventus 1 ND kit page; Verus ND rear wing blog (A0173A); Ventus informative PDF | Verus Engineering | https://www.verus-engineering.com (A0723A-V1; blog 141) | 2024-03-14 (blog) | Vendor | Pages **read**; PDF **not extracted** | Aero kit scope, price; wing method |
| RR-176 | CFD testing (Miata wing, splitter, ride height); Big Wang ND listing | 9 Lives Racing (Morlind Engineering); Flyin' Miata | https://9livesracing.com/pages/cfd-testing | n/d | Vendor CFD | **Read** (CFD page); excerpt (listing) | Percent aero effects; wing mass |
| RR-177 | ND roll bars (Hard Dog listing; GRM forum thread) | Flyin' Miata; GRM forum | https://www.flyinmiata.com/products/hard-dog-transformer-roll-bar ; https://classicmotorsports.com/forum/grm/can-we-talk-nd-rollbars/205999/page1 | n/d | Vendor / forum | **Excerpt** | Existence only (no mass) |
| RR-178 | 2016 ND spec page (curb weights MT/AT) | Moss Miata | (mossmiata.com ND 2016 spec page) | n/d | Retailer (copy of Mazda data) | **Excerpt** | Road masses |

Updates to existing proposals (not new ids): **RR-122** — the Motor1 BBR article (2017-04-21) is now **read** (248 bhp @ 7150, 236 lb-ft @ 3250, ~7 psi, GBP prices); **RR-126** — the Brembo ND catalogue page is now **read** (front 280 × 22 vented, rear 280 × 9.5 solid; Brembo GT 328 × 28, 4-piston monobloc); **RR-130** — superseded for the canards by RR-174 (60 lb / −10 lb, read, vs the earlier 54 / −14 excerpt). Re-used existing entries: RR-005, RR-027, RR-028, RR-072, RR-116, RR-117, RR-120, RR-123, RR-124, RR-125, RR-127, RR-128, RR-129, RR-099, RR-113.

Sources sought and not obtained (2026-12-20): GRM (all pages 403), IMSA TR PDFs (403), Mazda Motorsports homologation/User Guide PDFs (size/timeouts), Tire Rack spec pages (bot check), springrates.com/flyinmiata.com (429), 949racing.com (403), Sheffield Hallam repository (bot block), Stanford thesis PDF (size), Verus PDF (not extractable), Motul PDFs (not decodable).

---

## 10. Plain-language summary (for the owner)

Drifting is not a special mode: it is the car balanced on an unstable knife-edge with the rear tyres sliding and spinning, steered mostly by the throttle while the front wheels point where the car is actually going. The research literature (Stanford, TU Wien) agrees on that picture. For the sim to earn it, four physical things must be in place: enough torque at the rear wheels to overcome the rear tyres' grip, a differential that keeps both rear wheels driving, enough steering lock for the front wheels to follow the slide, and steering geometry that lets the wheels self-align. A quick calculation shows the stock Cup car only just has the torque to spin its rear tyres in first gear, so a drift build needs more torque, a locking diff and more steering lock. Each of these is a real part with real numbers, not a grip slider.

The catch is the data. For the ND, almost everything published comes from parts makers, and the independent sources (magazines, race rules, factory documents) mostly block automated reading. There is no published ND drift steering kit at all (kits for older MX-5s reach about 65°), no measured aero data for a complete ND, and no brake-cooling data. So the first drift and race builds can honestly change mass, torque, differential, steering lock and tyre choice, with clear flags where values are assumed. Aero, brake temperature and alignment effects wait until the sim can model them and someone measures them.
