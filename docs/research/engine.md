# Engine — sealed SKYACTIV-G 2.0 (MX-5 Cup ND2, 2026 rules)

Owner: `powertrain-engineer`. Status: **Phase 1 research draft v0.1, 2026-12-15.** Brief: DIRECTOR_BRIEF §4 (Engine), §6, §12 T4; MASTER_PROMPT §11. Conventions: `docs/PHYSICS_MODEL.md` (SI, rad/s for engine speed, conversion C4/C14 at boundary B1 only). Status tags per ADR-018: **VERIFIED · PUBLISHED-INCOMPLETE · ESTIMATED · ASSUMED · UNKNOWN**. Register ids `RR-xxx` are existing; `RR-P#` are *proposed* entries listed in §10 (not yet in `RESEARCH_REGISTER.md`).

Four things kept separate throughout: **[REAL]** what the car is documented to do · **[THEORY]** what physics predicts · **[SIM]** what the simulator will do · **[OPEN]** what is unverified.

---

## 1. What is known about the engine

| Item | Value | Tag | Source |
|---|---|---|---|
| Engine | SKYACTIV-G 2.0, sealed, supplied by Mazda Motorsports / Long Road Racing / Flis | VERIFIED | RR-001 4.1.1 |
| ECU | Bosch Motorsport MS6 "Cup" ECU, sealed, series-controlled calibration | VERIFIED | RR-001 4.1.7, RR-007, RR-013 |
| Throttle | electronic (drive-by-wire): the 2025 ECU release changes "throttle body parameters" | VERIFIED (exists); map UNKNOWN | RR-013 |
| Power rating (Cup) | "Sealed 181-HP 7,500 RPM" | PUBLISHED-INCOMPLETE (no rpm for peak, no test standard) | RR-007 |
| Power (road ND2) | 181 hp @ 7000 rpm = 134 972 W @ 733.04 rad/s | VERIFIED (road) | RR-005, RR-006 |
| Torque (road ND2) | 151 lb·ft @ 4000 rpm = 204.73 N·m @ 418.88 rad/s | VERIFIED (road) | RR-005, RR-006 |
| Rev limit | 7500 rpm = 785.40 rad/s | VERIFIED (road redline) / PUBLISHED-INCOMPLETE (Cup) | RR-005, RR-007 |
| Displacement | 1.998e-3 m³ | VERIFIED (road) | RR-005 |
| Flywheel | Mazda OEM "2016-2018 Flywheel PEES-11-500" fitted at assembly (Rev 14) | VERIFIED part (Rev 14; re-check in v18) / mass UNKNOWN | RR-015 p.2 |
| Cup-specific intake/exhaust | airbox cowl N244-56-35X; stainless header and full race exhaust | VERIFIED (parts) | RR-015 p.2, RR-007 |

**Dyno data:** none obtained. Sought: Grassroots Motorsports "2019 MX-5 ND2 dyno test" and Automotive Powertrain Technology International "Engines on test 2019 MX-5" (both returned HTTP 403 to automated fetch); Mazda Motorsports documentation (host refuses connections). No published Cup-engine curve exists in any source reached. A forum excerpt says a *road* ND2 "couldn't get past 7200" rpm on a dyno; that is the road ECU, not the Cup Bosch ECU, and is **not used**.

**[OPEN] Cup vs road.** The Cup car has a different exhaust, airbox cowl, 100-octane fuel (RR-001 3.13.5) and a Bosch calibration. The series still quotes "181 hp", but gives neither the rpm of peak power nor the test standard. Using the road ND2 points for the Cup engine is therefore **ESTIMATED**, not VERIFIED. One secondary article (Motor1, 2023) writes "181 bhp at 7,500 rpm", which conflicts with Mazda's 7000 rpm; Mazda (RR-005/006, primary) wins, and the 7500 rpm variant is used only as a sensitivity case (§3.4).

---

## 2. Model overview

The engine is a single rotating inertia driven by a net (brake) torque map:

```
I_e · dω_e/dt = T_e(ω_e, u_th,eff) − T_cl                                   (E1)
```

| Symbol | Meaning | SI unit |
|---|---|---|
| ω_e | crankshaft angular speed (state) | rad/s |
| I_e | rotating inertia of crank, rods (rotating part), flywheel, clutch pressure plate + disc | kg·m² |
| T_e | net (brake) engine torque at the crank, after internal friction and pumping | N·m |
| u_th,eff | effective throttle after ECU map and actuator lag, ∈ [0, 1] | — |
| T_cl | torque transmitted by the clutch to the gearbox input (drivetrain.md §4) | N·m |

**Important (avoid double counting):** published torque is *brake* torque, i.e. friction and pumping losses are already subtracted. So at full throttle `T_e = T_WOT(ω)` with **no** extra friction term. Friction appears explicitly only at part and closed throttle (§4).

---

## 3. Full-load torque curve T_WOT(ω)

### 3.1 Data constraints [REAL]
Only four facts are published (road ND2, RR-005/006):
1. T(ω₁) = T₁ = 204.73 N·m at ω₁ = 418.88 rad/s (4000 rpm)
2. ω₁ is the torque **maximum** ⇒ dT/dω(ω₁) = 0 and T ≤ T₁ everywhere
3. P(ω₂) = 134 972 W at ω₂ = 733.04 rad/s (7000 rpm) ⇒ T₂ = P/ω₂ = 184.13 N·m
4. ω₂ is the power **maximum** ⇒ dP/dω(ω₂) = 0 ⇒ T₂ + ω₂·dT/dω(ω₂) = 0 ⇒ dT/dω(ω₂) = −T₂/ω₂ = −0.2512 N·m·s/rad

Nothing is published below 4000 rpm.

### 3.2 Model for ω₁ ≤ ω ≤ ω_lim [THEORY → SIM]
A cubic Hermite through facts 1–4 was tried first and **rejected**: it overshoots T₁ by 0.25 % near 4900 rpm, violating fact 2 (the slope at ω₂ is more than 3× the secant slope, the Fritsch–Carlson monotonicity limit). The smallest one-parameter shape that satisfies all four facts exactly is a power-law fall-off from the torque peak:

```
T_WOT(ω) = T₁ − ΔT · ((ω − ω₁)/h)^m        for ω₁ ≤ ω ≤ ω_lim                (E2)
h  = ω₂ − ω₁ = 314.159 rad/s
ΔT = T₁ − T₂ = 20.602 N·m
m  = (T₂/ω₂) · h / ΔT = 3.830    (dimensionless; fixed by fact 4, NOT tuned)
```

| Symbol | Meaning | SI unit |
|---|---|---|
| T₁, ω₁ | peak torque and its speed | N·m, rad/s |
| T₂, ω₂ | torque at peak power, and that speed | N·m, rad/s |
| m | fall-off exponent | — |
| ω_lim | limiter speed (§6) | rad/s |

Properties (checked numerically, `calc2.py` in the session scratchpad): dT/dω(ω₁) = 0 ✓; T monotone decreasing above ω₁ ✓; T(ω₂) = T₂ ✓; P is maximal at exactly 7000 rpm on a 1-rpm grid ✓. The segment 7000–7500 rpm is the same formula continued (no extra assumption beyond smoothness).

Resulting curve (ESTIMATED):

| rpm | ω (rad/s) | T_WOT (N·m) | P (kW) |
|---|---|---|---|
| 4000 | 418.88 | 204.7 | 85.8 |
| 4500 | 471.24 | 204.7 | 96.5 |
| 5000 | 523.60 | 204.4 | 107.0 |
| 5500 | 575.96 | 203.3 | 117.1 |
| 5750 | 602.14 | 202.1 | 121.7 |
| 6000 | 628.32 | 200.4 | 125.9 |
| 6500 | 680.68 | 194.5 | 132.4 |
| 6750 | 706.86 | 190.0 | 134.3 |
| 7000 | 733.04 | 184.1 | 135.0 |
| 7250 | 759.22 | 176.7 | 134.2 |
| 7500 | 785.40 | 167.5 | 131.6 |

The config should store the curve as a **table of (ω, T) knots** (e.g. every 250 rpm, interpolated with a monotone cubic / PCHIP) rather than the formula, so dyno data can replace it later without code changes.

### 3.3 Below 4000 rpm [OPEN]
**UNKNOWN.** No source. A dev placeholder is needed so the sim never runs on UNKNOWN (ADR-018):

- **ASSUMED (dev placeholder, no source):** T_WOT falls linearly from T₁ at 418.9 rad/s to 0.80·T₁ = 163.8 N·m at 157.1 rad/s (1500 rpm), and is held constant down to idle.

Why this matters little: with the gear set in drivetrain.md, an upshift at 7500 rpm lands at 5750 rpm (1→2) or higher (§ drivetrain 3.4). On track the engine lives in **5750–7500 rpm**, which is the band bounded by the published points. The placeholder affects only launches, pit-lane, spins and very slow hairpins.

### 3.4 Sensitivity cases (for testing-engineer)
- Power peak at 7500 rpm instead of 7000 (secondary claim): T₂ = 171.9 N·m, m = 2.439; torque differs by ≤ 4.1 N·m (2 %) at 6000 rpm, +4.4 N·m at 7500 rpm.
- Cup engine output ±3 % (unknown test standard, exhaust): scale the whole table.

### 3.5 Air density [THEORY, optional]
For a naturally aspirated engine, full-load torque scales roughly with intake air density: `T_WOT(ω, ρ) ≈ T_WOT,ref(ω) · ρ/ρ_ref` (ρ in kg/m³). The rating conditions (ρ_ref, SAE J1349 or other) are **UNKNOWN** for both the road and Cup figures, so the correction is **off by default** (factor 1) and enabled only with the environment model.

---

## 4. Part throttle and closed throttle (engine braking)

### 4.1 Closed-throttle (motoring) torque
[THEORY] With the throttle closed the engine absorbs torque through mechanical friction and pumping (manifold vacuum). In mean-effective-pressure form (four-stroke, Heywood 1988, RR-034):

```
T_ct(ω) = − (fmep(ω) + pmep_ct(ω)) · V_d / (4π)                              (E3)
V_d / (4π) = 1.998e-3 / (4π) = 1.590e-4 m³   ⇒ 100 kPa of mean pressure ≈ 15.9 N·m
```

| Symbol | Meaning | SI unit |
|---|---|---|
| T_ct | closed-throttle net torque (negative) | N·m |
| fmep | friction mean effective pressure (rubbing + accessories) | Pa |
| pmep_ct | pumping mean effective pressure at closed throttle | Pa |
| V_d | displaced volume, all cylinders | m³ |

For the sim use a low-order fit `T_ct(ω) = −(c₀ + c₁·ω + c₂·ω²)`, coefficients in N·m, N·m·s/rad, N·m·s²/rad².

- **Values: UNKNOWN** for this engine. Literature correlations (Chen–Flynn type, Sandoval–Heywood) give fmep as a function of mean piston speed; the coefficients must be read from a registered copy, not from memory.
- **ASSUMED (dev placeholder, no source):** c₀ = 15 N·m, c₁ = 0.03 N·m·s/rad, c₂ = 0 ⇒ T_ct(7500 rpm) = −38.6 N·m (≈ 243 kPa), T_ct(1000 rpm) = −18.1 N·m.
- **Identification route (preferred):** in-gear coast-down with throttle closed and clutch engaged versus a neutral coast-down from onboard AiM logs (the car logs rpm and speed, RR-013); the difference gives engine-side drag reflected through the gearing (needs I_e and aero/rolling drag from other docs).
- **Overrun fuel cut** (the ECU cuts fuel on closed throttle above some rpm) is UNKNOWN; it is already implicit if T_ct is identified from data.

### 4.2 Part throttle
[SIM] Interpolate between the closed-throttle and full-load curves:

```
T_e(ω, u) = T_ct(ω) + g(u_th,eff) · (T_WOT(ω) − T_ct(ω))                     (E4)
```

| Symbol | Meaning | SI unit |
|---|---|---|
| u_th,eff | effective throttle (after map and lag) | — |
| g(u) | torque-fraction map, g(0)=0, g(1)=1, monotone | — |

- g(u): **UNKNOWN** (Bosch MS6 pedal map is sealed). **ASSUMED (dev placeholder):** g(u) = u (linear). A real engine's air-flow vs throttle-angle relation is strongly non-linear at small openings; drive-by-wire ECUs usually re-linearise pedal → torque, which is why linear is the least-bad placeholder. Configurable table.
- At u = 1, E4 gives exactly T_WOT (no double counting, §2).

### 4.3 Throttle response
[SIM] First-order lag for actuator + manifold filling:

```
τ_th · du_th,eff/dt = u_pedal − u_th,eff                                      (E5)
```
τ_th (s): **UNKNOWN**; **ASSUMED (dev placeholder)** 0.05 s. Integrated with the same semi-implicit step; exact discrete form `u_{k+1} = u_k + (u_pedal − u_k)(1 − e^(−dt/τ))` is unconditionally stable and preferred.

### 4.4 Idle and stall
- Idle speed ω_idle: UNKNOWN; **ASSUMED (dev placeholder)** 900 rpm = 94.25 rad/s, held by a proportional idle controller that adds throttle when ω_e < ω_idle: `u_idle = clamp(K_idle (ω_idle − ω_e), 0, u_idle,max)`, K_idle ASSUMED 0.01 s/rad, u_idle,max ASSUMED 0.15. `u_pedal,eff = max(u_pedal, u_idle)`.
- Stall: if ω_e < ω_stall (ASSUMED 300 rpm = 31.4 rad/s) with the clutch engaged, the engine stops (ω_e = 0, T_e = 0) until a restart command. Prevents running the torque table outside its range.

---

## 5. Inertia I_e

- **UNKNOWN.** No Mazda figure found; flywheel part known (PEES-11-500), mass not.
- **Why it matters [THEORY]:** in gear the engine inertia adds an equivalent translating mass `m_eq = η·N²·I_e / R_e²` (N = overall ratio, R_e = rolling radius; drivetrain.md E-D7). With N = 8.29 (1st) and R_e = 0.30 m, every 0.1 kg·m² of I_e adds ≈ 76 kg of equivalent mass in 1st, ≈ 13 kg in 6th. It also sets free-rev rate and dog-engagement shock (drivetrain.md §5).
- **ASSUMED (dev placeholder, no source):** I_e = 0.15 kg·m² (crank + flywheel + clutch). Sensitivity sweep 0.08–0.25 kg·m².
- **Identification routes:** (a) flywheel mass and dimensions from the part (weighing a PEES-11-500, thin-disc estimate `I = ½ m r²` as a lower bound for the flywheel alone); (b) free-rev blip in neutral from AiM data: `I_e = T_e/(dω_e/dt)` (needs T_e, so it gives T/I only, see test T-ENG-5); (c) 1st- vs 2nd-gear acceleration at the same speed from onboard data (difference isolates N²·I_e).

---

## 6. Rev limiter

- [REAL] 7500 rpm (785.40 rad/s); type of cut (fuel, ignition, throttle closure, hard vs soft) **UNKNOWN** for the Bosch MS6 Cup calibration.
- [SIM] **ASSUMED:** hard cut with hysteresis. When ω_e ≥ ω_lim the torque command is replaced by T_ct(ω) (no combustion); combustion resumes when ω_e < ω_lim − Δω_hyst. Δω_hyst ASSUMED 50 rpm = 5.24 rad/s. A cut state flag (boolean) is part of the discrete state (PHYSICS_MODEL §3.1).

```
cut_{k+1} = (ω_e,k ≥ ω_lim) OR (cut_k AND ω_e,k > ω_lim − Δω_hyst)
T_e = cut ? T_ct(ω_e) : T_e(ω_e, u)                                          (E6)
```
- Over-rev from a downshift (wheels drive the engine past ω_lim) is not prevented by the limiter in reality or in the sim; it is logged.
- Upshift ignition cut (flat shift) is a separate gearbox-triggered cut, see drivetrain.md §5.

---

## 7. Fuel mass
Cup fuel cell capacity and consumption are UNKNOWN here (chassis/mass owner). The engine model does not compute fuel flow in v1; fuel mass is a vehicle-mass parameter. Flagged for later only if fuel load effects are to be modelled.

---

## 8. Assumptions and validity range

1. Road ND2 published points apply to the sealed Cup engine (ESTIMATED; series quotes the same 181 hp).
2. Curve shape between the points is the minimal power law E2 (ESTIMATED, data-bounded between 4000 and 7000 rpm, a smooth extension to 7500).
3. Quasi-static torque: no cycle-resolved pulsation, no thermal derating, no knock (fine for vehicle dynamics at 1 kHz).
4. Valid for 4000 ≤ rpm ≤ 7500 at full load with the published-data caveat; below 4000 rpm and all part-throttle behaviour rest on ASSUMED placeholders.
5. Standard air (no density correction) unless the environment model enables §3.5.

---

## 9. Parameter table

| Name (config key proposal) | Value | Unit | Status | Source |
|---|---|---|---|---|
| `engine.wot_curve` knots 4000–7500 rpm | §3.2 table | rad/s, N·m | ESTIMATED | RR-005, RR-006, this doc E2 |
| `engine.wot_curve` knots < 4000 rpm | §3.3 | rad/s, N·m | ASSUMED (dev placeholder) | none |
| `engine.peak_torque` | 204.73 @ 418.88 | N·m @ rad/s | VERIFIED (road) / ESTIMATED (Cup) | RR-005 |
| `engine.peak_power` | 134 972 @ 733.04 | W @ rad/s | VERIFIED (road) / PUBLISHED-INCOMPLETE (Cup) | RR-005, RR-007 |
| `engine.falloff_exponent` m | 3.830 | — | ESTIMATED (derived) | this doc |
| `engine.inertia` I_e | 0.15 | kg·m² | ASSUMED (dev placeholder) | none |
| `engine.closed_throttle` c₀, c₁, c₂ | 15, 0.03, 0 | N·m, N·m·s/rad, N·m·s²/rad² | ASSUMED (dev placeholder) | method RR-034 |
| `engine.throttle_map` g(u) | linear | — | ASSUMED | none |
| `engine.throttle_tau` τ_th | 0.05 | s | ASSUMED | none |
| `engine.rev_limit` ω_lim | 785.40 | rad/s | VERIFIED (road) / PUBLISHED-INCOMPLETE (Cup) | RR-005, RR-007 |
| `engine.limiter_hysteresis` | 5.24 | rad/s | ASSUMED | none |
| `engine.idle_speed` | 94.25 | rad/s | ASSUMED | none |
| `engine.stall_speed` | 31.42 | rad/s | ASSUMED | none |
| `engine.displacement` | 1.998e-3 | m³ | VERIFIED (road) | RR-005 |

---

## 10. Proposed register entries and parameter changes *(Register ids assigned 2026-12-15 by technical-researcher; see `docs/RESEARCH_REGISTER.md`.)*

**Proposed register entries** (technical-researcher to assign ids):
- **RR-015** — *ND.2 Mazda MX-5 Cup Vehicle Homologation Rev 14, 2022-02-01*, Flis Performance, https://flisperformance.com/wp-content/uploads/2022/02/ND2-Mazda-MX-5-Cup-Vehicle-Homologation-Rev-14-2022-02-01.pdf. Primary, high, **superseded by v18 (RR-002)**: use only where v18 has not been re-checked. Claims: OEM flywheel PEES-11-500 and clutch cover PE01-16-220 (p.2); SADEV gearbox 0000-02-5901-SD, shift rod with load cell 0000-02-5903, OEM pressure plate PE31-16-410, ACT clutch disc 0000-02-5438-SS "ND.2 SADEV only", differential 0000-02-MS14-SD (pp.35–36); SADEV oil ≈ 2 qt (fluids section).
- **RR-013** — *Mazda MX-5 Cup Car TSB #2025-07-25: Bosch MS6 Cup ECU Update, Release 0112*, Mazda Motorsports/Flis. Primary, high. Claims: MS6 Cup ECU; "Extended Throttle Body Parameters"; AiM logging configuration. (URL to be recorded by technical-researcher; text was read from a copy fetched by another session.)
- **RR-034** — Heywood, J.B., *Internal Combustion Engine Fundamentals*, McGraw-Hill, 1988 (ch. 13, engine friction). Textbook; method only (mean-effective-pressure relation, friction correlations). No values taken yet.

**Proposed parameter changes** (for `config/vehicle/mx5_cup_2026.json`, director approval required):
1. Add `engine.wot_curve` as (ω, T) knot table per §3.2 (ESTIMATED) + §3.3 (ASSUMED), every 250 rpm.
2. Add the ASSUMED dev placeholders of §9 explicitly tagged so no UNKNOWN reaches the sim.
3. In VEHICLE_SPECIFICATION §1, change "Redline / limiter" note to say limiter *type* is UNKNOWN.

---

## 11. Test plan (DIRECTOR_BRIEF §6 format: description, theory, inputs, expected, simulated, graph, error, interpretation, pass/fail, improvements)

| ID | Description | Theory / inputs | Expected | Pass criterion |
|---|---|---|---|---|
| T-ENG-1 | Torque curve reproduction | evaluate T_e(ω, u=1) at every knot and at 4000/7000 rpm | table §3.2 | error < 0.1 % at knots; T(4000) = 204.73, T(7000) = 184.13 N·m |
| T-ENG-2 | Peak locations | sweep 1000–7500 rpm in 1 rpm steps | argmax T = 4000 ± 50 rpm (within plateau tolerance 0.1 N·m); argmax P = 7000 ± 25 rpm | both hold |
| T-ENG-3 | No double-counted friction | u = 1 vs table | T_e(ω,1) = T_WOT(ω) exactly | exact |
| T-ENG-4 | Engine braking sign and monotonicity | u = 0, 1000–7500 rpm | T_e < 0, more negative with ω | holds for all ω |
| T-ENG-5 | Free-rev in neutral | clutch open, u = 1 from idle, analytic `dω/dt = T_e/I_e` integrated with RK4 reference | time to 7500 rpm matches reference; plot ω(t) | error < 1 % at dt; first-order convergence over dt/2, dt/4 (T-NUM-2 style) |
| T-ENG-6 | Limiter | clutch open, u = 1 held | ω_e oscillates within [ω_lim − Δω_hyst − margin, ω_lim + dt·max(T)/I_e] | never exceeds bound; no NaN |
| T-ENG-7 | Throttle lag | step u_pedal 0→1 | u_eff = 1 − e^(−t/τ) | < 1e-9 abs (exact discrete form) |
| T-ENG-8 | Stall | clutch engaged, car held, u = 0 | ω_e → 0, flag stalled | state correct |
| T-ENG-9 | Validation (when data exists) | AiM log rpm/speed/throttle, in-gear WOT pulls | sim acceleration vs logged in 3rd/4th | documented error; no pass claim until data registered |

Graphs: T_WOT and P vs rpm with the two published points marked; closed-throttle curve; free-rev ω(t) sim vs reference.

---

## 12. Limitations
- **The curve shape is ESTIMATED from two published points**; real Cup engines may have dips (intake/exhaust resonance) of several %. No accuracy claim for in-gear acceleration until dyno or onboard data is registered.
- Below 4000 rpm, part throttle, engine braking, inertia, idle and limiter behaviour are ASSUMED placeholders.
- No thermal, altitude (unless §3.5 enabled), fuel-quality or ageing effects; no torsional crank dynamics.
- Inertia uncertainty directly changes acceleration in low gears (§5).

---

## 13. In plain words (for the owner)
An engine's "torque curve" says how hard it twists at each speed. Mazda publishes only two points for this engine: the most twist (205 N·m) at 4000 rpm, and the most power (181 hp) at 7000 rpm. Power = torque × speed, so "most power at 7000" also tells us how steeply torque must be falling there. We found the simplest smooth curve that honours all four of those facts exactly, without adding any made-up numbers, and it gives a flat-topped torque curve that falls away above about 5500 rpm. Because the gears are close together, a racing driver keeps the engine between about 5750 and 7500 rpm — exactly the region the published numbers pin down. Everything else (how fast the engine revs on its own, how much it brakes when you lift off, what the throttle pedal really does) is unknown for this sealed race engine; the sim uses clearly labelled placeholder values until real data (dyno sheet or in-car data logs) replaces them.
