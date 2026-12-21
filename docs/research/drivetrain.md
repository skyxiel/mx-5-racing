# Drivetrain — SADEV 6-speed sequential, final drive, clutch, coupled equations

Owner: `powertrain-engineer`. Status: **Phase 1 research draft v0.1, 2026-12-15.** Brief: DIRECTOR_BRIEF §4 (Drivetrain), §6, §12 T4; MASTER_PROMPT §11. Conventions: `docs/PHYSICS_MODEL.md` (SI; Ω_i wheel spin positive rolling forward; ω_e engine speed in rad/s; F_x along +x; semi-implicit Euler at dt = 1/960 s). Tags per ADR-018. former `RR-P#` proposed ids are now register ids (§10). Companion docs: `engine.md` (T_e), `differential.md` (torque split).

**[REAL]** documented · **[THEORY]** predicted · **[SIM]** what the simulator does · **[OPEN]** unverified.

---

## 1. What is known

| Item | Value | Tag | Source |
|---|---|---|---|
| Gearbox | SADEV 6-speed sequential, sealed, P/N 0000-02-5901-SD | VERIFIED | RR-002, RR-007, RR-015 p.35 |
| Gear list (tooth pairs) 1–6 | 14/29, 17/27, 21/27, 21/23, 25/24, 22/19 | VERIFIED (as printed) | RR-002 p.51 |
| "Final drive" pair | 19/22 | VERIFIED (as printed) | RR-002 p.51 |
| Ring and pinion | 3.455 | VERIFIED | RR-002 p.51 |
| Shift actuation | shift rod with load cell, P/N 0000-02-5903 | VERIFIED (part, Rev 14) | RR-015 p.36 |
| Upshift | "no-lift upshift" / "auto-cut upshift"; clutch "isn't necessary at any point on the track" once rolling | PUBLISHED-INCOMPLETE (team blog) | RR-017, RR-018 |
| Downshift | "auto-blip downshift" (ECU blips the throttle) | PUBLISHED-INCOMPLETE | RR-017, RR-018 |
| Shift time | "a quick, decisive shift … in less than 100 milliseconds" | PUBLISHED-INCOMPLETE (upper bound, no definition) | RR-017 |
| Clutch | OEM pressure plate PE31-16-410, ACT disc 0000-02-5438-SS (ND.2 SADEV only), OEM release bearing LF01-16-510; flywheel PEES-11-500 | VERIFIED (parts, Rev 14; re-check v18) | RR-015 pp.2, 36 |
| Clutch capacity, μ, clamp force, radii | — | UNKNOWN | — |
| Gear / diff oil | Flis 75W/90; SADEV ≈ 2 qt with pump and cooler | VERIFIED (Rev 14) | RR-015, RR-007 |
| Efficiency, inertias | — | UNKNOWN | — |
| Road 6MT ratios / FD 2.866 | not fitted to the Cup car — **not used** | n/a | RR-005 |

Sources tried and not reachable: Mazda Motorsports ND.2 documentation page, 2019 ND2 Cup User Guide and Upgrades PDFs, AiM protocol TSB (host refuses connections); Grassroots Motorsports Cup-car track test (HTTP 403); RACER 2017 Long Road sequential article (HTTP 429). The AiM "pre-calculated gear" channel in Mazda's logger configuration would contain the ratios; it is the best primary route to VERIFIED.

---

## 2. Gear-ratio reading: resolved to a bounded ESTIMATE

### 2.1 Candidate readings
For a tooth pair z_a/z_b, the ratio is driven/driving teeth. Four readings of RR-002 p.51 are possible:

| Reading | Gearbox ratio i_g,n | Overall N_n |
|---|---|---|
| **A** (pair = driving/driven; "19/22" = input constant-mesh pair 19 → 22) | (22/19)·(z_b/z_a) | i_g,n · 3.455 |
| B (every pair read the other way) | (19/22)·(z_a/z_b) | 1st ≈ 1.2 overall: impossible |
| C (gear pairs as A, constant mesh as a step-up 22 → 19) | (19/22)·(z_b/z_a) | i_g,n · 3.455 |
| D (gear pairs as A, "19/22" not a separate stage) | z_b/z_a | i_g,n · 3.455 |

Numbers (R_e = 0.300 m ASSUMED, ω_lim = 785.40 rad/s; `v = ω_e R_e / N`):

| Gear | A: i_g | A: N | A: v @ 7500 rpm | C: v @ 7500 | D: v @ 7500 |
|---|---|---|---|---|---|
| 1 | 2.3985 | 8.2868 | 28.43 m/s = 102.4 km/h | 137.2 km/h | 118.5 km/h |
| 2 | 1.8390 | 6.3538 | 37.08 m/s = 133.5 km/h | 179.0 km/h | 154.6 km/h |
| 3 | 1.4887 | 5.1435 | 45.81 m/s = 164.9 km/h | 221.1 km/h | 190.9 km/h |
| 4 | 1.2682 | 4.3815 | 53.78 m/s = 193.6 km/h | 259.6 km/h | 224.2 km/h |
| 5 | 1.1116 | 3.8405 | 61.35 m/s = 220.9 km/h | 296.1 km/h | 255.7 km/h |
| 6 | **1.0000** | 3.4550 | 68.20 m/s = 245.5 km/h | 329.2 km/h | 284.3 km/h |

### 2.2 Evidence
1. **Structure (RR-002, primary).** The "19/22" pair is the exact inverse of the 6th-gear pair 22/19. Under A, 6th is exactly 1.0000 (a 1:1 top gear), the overall 6th ratio equals the ring-and-pinion 3.455, and the box is a classic two-stage layshaft design (input pair + gear pair). This is a coherent design; C and D are not ruled out by structure alone.
2. **Tyre speed rating (RR-004, primary).** The Michelin Cup tyre is rated to 240 km/h. Under A, the limiter in 6th is 245 km/h (≈ the rating) and in 5th 221 km/h. Under C, gears 4–6 would all exceed the tyre rating at the limiter (up to 329 km/h); under D, gears 5–6 would (256, 284 km/h). A series supplier would not gear a 135 kW car so that its top two or three gears can never reach the power band and exceed the tyre's rating. **C and D are rejected.**
3. **Power band (THEORY, engine.md).** Under A, an upshift at 7500 rpm lands at 5750 rpm (1→2), 6070 (2→3), 6390 (3→4), 6570 (4→5), 6750 (5→6): all above the torque peak and around the power peak, as a race gearbox is designed to do. A plausible Cup top speed of ~190–215 km/h (not sourced for this car) falls in 5th/6th at 6000–7000 rpm.
4. **Driver report (RR-058, forum, low).** "1st gear goes to 60mph+": A gives 63.6 mph at 7500 rpm; C gives 85 mph, D 74 mph. Consistent with A, weak evidence.

### 2.3 Verdict
**Reading A is adopted. Proposed status: ESTIMATED** (up from ASSUMED): it rests on primary tooth counts plus a primary-source plausibility bound that eliminates the alternatives, but no source states a ratio directly. It becomes VERIFIED when either (a) SADEV/Flis/Mazda state the ratios, or (b) onboard data gives ω_e/v per gear matching the table below within the rolling-radius uncertainty.

Kinematic check quantity (independent of the engine model):

```
ω_e / v = N_n / R_e        [rad/m]                                           (D1)
```
| Gear | 1 | 2 | 3 | 4 | 5 | 6 |
|---|---|---|---|---|---|---|
| N_n / R_e at R_e = 0.300 m | 27.62 | 21.18 | 17.15 | 14.61 | 12.80 | 11.52 |
| ratio to 6th (independent of R_e) | 2.3985 | 1.8390 | 1.4887 | 1.2682 | 1.1116 | 1.0000 |

The **ratio-to-6th row is radius-free**: any onboard source with rpm and speed in two gears tests reading A without knowing the tyre radius (A predicts 4th/5th = 1.1409; C and D predict the same step ratios, so the absolute ω_e/v with R_e ∈ [0.295, 0.305] m is what separates A from D: 6th-gear ω_e/v = 11.33–11.71 rad/m for A versus 9.78–10.11 for D and C's 8.45–8.74).

---

## 3. Steady-state relations

### 3.1 Speeds and torques
```
ω_in  = ω_e                          (clutch locked)
ω_c   = ω_in / N_n,  N_n = i_g,n · i_fd                                      (D2)
Ω_m   = (Ω_RL + Ω_RR)/2 = ω_c         (open-diff kinematics, differential.md)
T_c   = η_n^s · N_n · T_in           s = +1 if T_in ≥ 0 (drive), −1 (coast)  (D3)
v     ≈ Ω_m · R_e                     (zero slip, for checks only)
```

| Symbol | Meaning | SI unit |
|---|---|---|
| ω_in | gearbox input-shaft speed | rad/s |
| ω_c | differential carrier speed | rad/s |
| Ω_m | mean rear-wheel spin speed | rad/s |
| i_g,n | gearbox ratio in gear n | — |
| i_fd | ring-and-pinion ratio, 3.455 | — |
| N_n | overall ratio engine → carrier | — |
| T_in | torque into the gearbox input | N·m |
| T_c | torque delivered to the differential carrier (sum of both half-shaft torques) | N·m |
| η_n | overall efficiency in gear n (gear meshes × hypoid) | — |
| R_e | effective rolling radius of the rear tyre (tyre doc) | m |

**Efficiency direction.** In drive, losses reduce output torque (×η); in coast, the wheels drive the engine and the engine sees `T_in = T_c / (N η)`, so the wheels must supply more torque (÷η). Written once as η^s.

### 3.2 Efficiency
- **UNKNOWN** for the SADEV and the Mazda hypoid.
- **ASSUMED (dev placeholder):** η_mesh = 0.98 per spur/helical mesh, η_hyp = 0.96 for the hypoid. Under reading A every gear (including 6th) passes **two** meshes, so η_n = 0.98² × 0.96 = **0.922** for all gears. Typical ranges must be taken from a registered transmission text (RR-035) before upgrading to ESTIMATED.
- Torque-independent drag (oil churning, pump, seals) neglected in v1; the gearbox/diff oil pumps (RR-007) are assumed electrically driven (UNKNOWN).

### 3.3 Wheel torque per gear (test reference values)
Total rear-axle torque `T_c = η N_n T_e` at full load:

| Gear | N_n | T_c at 4000 rpm, η = 1 (N·m) | T_c at 7000 rpm, η = 1 | T_c at 4000 rpm, η = 0.922 | Tractive force at 4000 rpm, η = 0.922, R_e = 0.3 m (N) |
|---|---|---|---|---|---|
| 1 | 8.2868 | 1697 | 1526 | 1564 | 5214 |
| 2 | 6.3538 | 1301 | 1170 | 1199 | 3998 |
| 3 | 5.1435 | 1053 | 947 | 971 | 3236 |
| 4 | 4.3815 | 897 | 807 | 827 | 2757 |
| 5 | 3.8405 | 786 | 707 | 725 | 2417 |
| 6 | 3.4550 | 707 | 636 | 652 | 2174 |

### 3.4 Engine speed after an upshift at 7500 rpm (no slip)
`ω_e,after = ω_lim · N_{n+1}/N_n`: 1→2 5751 rpm; 2→3 6071; 3→4 6389; 4→5 6574; 5→6 6747.

---

## 4. Coupled engine-to-wheel dynamics [SIM]

Degrees of freedom: ω_e (engine), Ω_RL, Ω_RR (rear wheels). The front wheels are undriven (brake doc). Because an ideal differential separates the rear wheels into a **sum (mean) mode** Ω_m and a **difference mode** ΔΩ = Ω_RR − Ω_RL (equal wheel inertias), the drivetrain only touches Ω_m; the LSD only touches ΔΩ (differential.md). Spider-gear inertia and half-shaft compliance are neglected (§8).

### 4.1 Inertias
```
I_E   = I_e + I_in,n                                   engine side of the clutch  (D4)
I_D,n = 2 I_w,r + I_c + i_fd² I_ps + I_out             driveline side, at the wheels
```

| Symbol | Meaning | SI unit | Status |
|---|---|---|---|
| I_e | engine + flywheel + clutch (engine.md) | kg·m² | ASSUMED 0.15 |
| I_in,n | gearbox input-side parts reflected to the input shaft in gear n (input shaft, constant-mesh gears, layshaft, selected pair) | kg·m² | UNKNOWN; ASSUMED 0 in v1 (lumped into I_e) |
| I_w,r | one rear wheel + tyre + hub + rotor + half-shaft, about its spin axis | kg·m² | from tyre/chassis docs (G-10) |
| I_c | differential carrier + ring gear about the axle | kg·m² | UNKNOWN; ASSUMED 0 in v1 |
| I_ps | propshaft (Mazda PPF/propshaft; homologated drive shaft 0000-02-5902) about its axis | kg·m² | UNKNOWN; ASSUMED 0 in v1 |
| I_out | gearbox output-side parts reflected to the wheels | kg·m² | UNKNOWN; ASSUMED 0 |

Engine inertia reflected to the wheels in gear n is `η N_n² I_E` (rad-scale), equivalent to a translating mass `m_eq = η N_n² I_E / R_e²` (kg). With I_E = 0.15 kg·m², η = 0.922, R_e = 0.3 m: 1st 105 kg, 2nd 62 kg, 3rd 41 kg, 4th 29 kg, 5th 23 kg, 6th 18 kg. This is why I_e is a high-priority unknown.

### 4.2 Equations (clutch slipping or locked, gear engaged)
```
I_E · dω_e/dt  = T_e(ω_e, u) − T_cl                                            (D5)
I_D,n · dΩ_m/dt = η^s N_n T_cl − Q,   Q = Σ_{RL,RR} (T_b,i + R_e F_x,i)        (D6)
I_w,r · dΔΩ/dt  = T_x − (Q_RR − Q_RL),   Q_i = T_b,i + R_e F_x,i                (D7)
T_RR = T_c/2 + T_x/2,  T_RL = T_c/2 − T_x/2,  T_c = η^s N_n T_cl − (I_c + i_fd² I_ps) dΩ_m/dt
```

| Symbol | Meaning | SI unit |
|---|---|---|
| T_cl | clutch torque (engine → gearbox input) | N·m |
| T_b,i | brake torque on wheel i, opposing spin (brake doc, KL-003) | N·m |
| F_x,i | tyre longitudinal force on the car at wheel i (+ forward) | N |
| Q | load torque of the rear axle (brakes + tyre reaction) | N·m |
| T_x | LSD internal transfer torque (differential.md) | N·m |
| T_RL, T_RR | half-shaft drive torques | N·m |

Each rear wheel then obeys the PHYSICS_MODEL §4 equation `I_w dΩ_i/dt = T_d,i − T_b,i − R_e F_x,i` with T_d,i = T_RL/T_RR; D6 and D7 are its sum and difference.

### 4.3 Clutch: one formula for stick and slip
[THEORY] A dry clutch transmits whatever torque keeps both sides together (stick) up to its capacity, otherwise its kinetic friction torque (slip). A naive sign(ω_e − ω_in) model chatters around lock-up at ~1 kHz. [SIM] Use the semi-implicit "torque that makes the slip vanish at the end of the step, clamped to capacity":

```
T_cl* = [ (ω_e − N_n Ω_m)/dt + T_e/I_E + N_n Q/I_D,n ] / ( 1/I_E + η^s N_n²/I_D,n )   (D8)
T_cl  = clamp(T_cl*, −T_cl,max(u_c), +T_cl,max(u_c))
T_cl,max(u_c) = (1 − c(u_c)) · T_cl,cap,   T_cl,cap = μ_cl · F_clamp · n_s · r_eff
r_eff = (2/3)(r_o³ − r_i³)/(r_o² − r_i²)     (uniform-pressure assumption)
```

| Symbol | Meaning | SI unit | Status |
|---|---|---|---|
| u_c | clutch pedal, 0 = released (engaged), 1 = pressed | — | input |
| c(u_c) | engagement curve, c(0) = 0, c(1) = 1 | — | ASSUMED linear |
| T_cl,cap | static capacity | N·m | UNKNOWN; ASSUMED 307 N·m (= 1.5 × 204.7, dev placeholder) |
| μ_cl, F_clamp, n_s, r_o, r_i | friction coefficient, clamp force (N), friction surfaces (2), outer/inner radii (m) | — | UNKNOWN (ACT disc, OEM plate) |

If |T_cl*| ≤ T_cl,max the result is exact lock (ω_e = N_n Ω_m after the step); otherwise full slip. η^s is evaluated with the sign of T_cl* (re-evaluate once if the sign flips). Q uses step-k tyre and brake torques (explicit), consistent with PHYSICS_MODEL §4.

### 4.4 Neutral and shift-in-progress
Gear path open: `T_cl` acts on the input shaft only (lumped into I_E), the driveline gets no drive torque:
```
I_E dω_e/dt = T_e;     (2 I_w,r + I_c) dΩ_m/dt = −Q                         (D9)
```

---

## 5. Shifting [SIM]

### 5.1 Sequence
- Gear range: N (neutral), 1–6. **ASSUMED:** neutral is below 1st; reverse not modelled in v1 (SADEV reverse arrangement UNKNOWN). One gear per `gear_up`/`gear_down` event (PHYSICS_MODEL §2.3).
- **Upshift (flat shift).** On `gear_up`: ignition cut (engine torque replaced by T_ct, engine.md E6) and gear path open (D9) for t_up; then the new gear engages (§5.2). Clutch stays engaged; throttle may stay at 1.
- **Downshift (auto-blip).** On `gear_down`: gear path open for t_dn; the ECU blip sets u_th = 1 while ω_e < N_{n−1} Ω_m − Δω_blip and u_th = 0 above (bang-bang, ASSUMED); then engage (§5.2). Over-rev is not blocked (logged; real ECU protection UNKNOWN).
- t_up, t_dn: **ASSUMED 0.060 s** (dev placeholder) with the published bound t < 0.100 s (RR-017, ESTIMATED as an upper bound). Sweep 0.03–0.10 s. Δω_blip ASSUMED 10 rad/s.
- Shifts with clutch pressed behave the same (the clamp D8 just limits torque).

### 5.2 Dog engagement (speed mismatch)
[THEORY] Dogs have no synchronisers; on engagement both sides are forced to a common speed by a short torque impulse. Treated as a perfectly plastic impact on the clutch-locked engine side (tyre and brake torques are finite and do not contribute during the instant):

```
Ω_m⁺ = (I_D,n Ω_m⁻ + N_n I_E ω_e⁻) / (I_D,n + N_n² I_E),   ω_e⁺ = N_n Ω_m⁺    (D10)
ΔE  = ½ · (I_E I_D,n / (I_D,n + N_n² I_E)) · (ω_e⁻ − N_n Ω_m⁻)² ≥ 0            (D11)
```
(η omitted in the impulse: losses during a 1 ms impact are second order.) If the clutch is slipping at engagement, only the input side (I_in) is synchronised (ASSUMED negligible) and D8 handles the engine. ΔE is logged as "shift shock energy" (J). Option for later: a finite-duration dog/clutch slip with capacity T_dog,max to spread the impulse over several substeps; D10 is its limit.

---

## 6. Assumptions and validity range
1. Rigid shafts (no driveline torsional compliance, no shunt/shuffle oscillation); valid for vehicle-dynamics frequencies below ~10 Hz drivetrain modes. KL candidate.
2. Constant efficiency per gear, direction-dependent; no speed-dependent drag.
3. Equal rear wheel inertias (needed for the clean sum/difference split).
4. Rolling radius from the tyre model; ratio table independent of it.
5. Instant plastic dog engagement after a fixed neutral time.
6. Clutch used for launch/pit; no thermal model.
Valid: all gears, 0 < ω_e ≤ ω_lim, clutch any state. Not valid for driveline NVH, gear rattle, clutch wear/heat.

---

## 7. Parameter table

| Name (config key proposal) | Value | Unit | Status | Source |
|---|---|---|---|---|
| `gearbox.tooth_pairs` | (14,29),(17,27),(21,27),(21,23),(25,24),(22,19) | — | VERIFIED (as printed) | RR-002 p.51 |
| `gearbox.input_pair` | (19,22) | — | VERIFIED (as printed) | RR-002 p.51 |
| `gearbox.ratios` i_g,1..6 | 2.3985, 1.8390, 1.4887, 1.2682, 1.1116, 1.0000 | — | ESTIMATED (reading A, §2) | RR-002, RR-004 |
| `final_drive.ratio` i_fd | 3.455 | — | VERIFIED | RR-002 p.51 |
| overall N_1..6 | 8.2868, 6.3538, 5.1435, 4.3815, 3.8405, 3.4550 | — | ESTIMATED | derived |
| `drivetrain.eta_mesh` | 0.98 | — | ASSUMED (dev placeholder) | method RR-035 |
| `drivetrain.eta_hypoid` | 0.96 | — | ASSUMED (dev placeholder) | method RR-035 |
| `gearbox.shift_time_up` / `_down` | 0.060 / 0.060 | s | ASSUMED (bound < 0.100 s ESTIMATED) | RR-017 |
| `gearbox.blip_band` | 10 | rad/s | ASSUMED | none |
| `clutch.capacity` | 307 | N·m | ASSUMED (dev placeholder) | none |
| `clutch.engagement_curve` | linear | — | ASSUMED | none |
| `drivetrain.I_in`, `I_c`, `I_ps`, `I_out` | 0 (lumped) | kg·m² | ASSUMED; true values UNKNOWN | none |
| `gearbox.neutral_position` | below 1st | — | ASSUMED | none |

---

## 8. Limitations
- Ratios are ESTIMATED, not VERIFIED, until a ratio statement or onboard rpm/speed data is registered.
- Efficiency, all drivetrain inertias, clutch capacity and shift timing are placeholders: in-gear acceleration and shift feel carry no accuracy claim.
- No driveline torsional compliance: no "shunt" after a flat shift, no axle wind-up; dog engagement is an ideal impulse.
- No over-rev protection, no gearbox damage, no missed shifts.
- Rev 14 parts list used for clutch/shift-rod items; v18 must be re-checked for changes.

---

## 9. Test plan (DIRECTOR_BRIEF §6 "gearbox")

| ID | Description | Inputs / theory | Expected | Pass criterion |
|---|---|---|---|---|
| T-DT-1 | Ratio table | config tooth pairs | i_g and N_n of §7 | exact to 1e-12 |
| T-DT-2 | Speed per gear at limiter | each gear, clutch locked, no slip (R_e fixed 0.300 m), ω_e = ω_lim | §2.1 column A | < 0.1 % |
| T-DT-3 | Wheel torque per gear | fixed T_e, locked clutch, wheels held (Ω = 0 constraint) | T_c = η N T_e (table §3.3) | < 0.1 % |
| T-DT-4 | Power balance | steady drive and coast | P_wheel = η^s P_engine | < 1e-9 relative |
| T-DT-5 | Shift interruption | flat upshift at 7500 rpm, 1→2 | zero drive torque for t_up ± dt; engine at new speed ≈ 5751 rpm after engagement (minus engine decel during t_up) | timing within one substep |
| T-DT-6 | Dog engagement | D10/D11 with arbitrary inputs | momentum conserved; ΔE ≥ 0; ΔE = 0 when speeds already match | exact to 1e-12 |
| T-DT-7 | Clutch lock/slip | launch: u_c 1 → 0 ramp, throttle 0.5 | no chatter (slip sign changes ≤ 1 at lock-up); locked state holds while |T_cl*| < cap | criterion met; graph ω_e, N Ω_m |
| T-DT-8 | Timestep convergence | launch + 1→2 shift at dt, dt/2, dt/4, dt/8 | first-order error ratio ≈ 2 | per T-NUM-2 |
| T-DT-9 | Validation: ω_e/v per gear | onboard data (when registered) | §2.3 table; radius-free step ratios | within R_e uncertainty; upgrades ratios to VERIFIED |
| T-DT-10 | Acceleration per gear | full-throttle straight-line run | compare to onboard data once available | documented error only |

Graphs: rpm vs speed sawtooth (all gears), wheel torque vs speed per gear (traction "envelope"), shift event time trace.

---

## 10. Proposed register entries and parameter changes *(Register ids assigned 2026-12-15 by technical-researcher; see `docs/RESEARCH_REGISTER.md`.)*

**Proposed register entries:**
- **RR-015** — Flis Rev 14 homologation (see engine.md §10). Clutch parts, flywheel, shift rod with load cell, drive shaft 0000-02-5902, diff P/N.
- **RR-017** — *Getting Technical with the New Mazda MX-5 Cup Gearbox*, Tom Long Racing blog ("by Tom"), 2020-07-07, https://tomlongracing.com/2020/07/07/getting-technical-with-the-new-mazda-mx-5-cup-gearbox/. Secondary (competitor/team), medium. Claims: SADEV via Flis; no-lift upshift; auto-blip downshift; shift "in less than 100 milliseconds".
- **RR-018** — *Gearbox Testing for Mazda Global MX-5 Cup*, Tom Long Racing, 2020-02-13, https://tomlongracing.com/2020/02/13/gearbox-testing-for-mazda-global-mx-5-cup/. Secondary, medium. Claims: SADEV required for ND2 from 2020; "auto-cut upshift"; downshift "automatically blips the throttle"; clutch not needed once rolling.
- **RR-058** — forum.miata.net thread "Sequential Transmissions – Questions", https://forum.miata.net/vb/showthread.php?t=799225. Low (search excerpt only, anonymous). Claim: SADEV "1st gear goes to 60mph+". Cross-check only.
- **RR-035** — a registered transmission engineering text for mesh and hypoid efficiency ranges (e.g. Naunheimer et al., *Automotive Transmissions*, Springer, 2nd ed. 2011). Not yet read; method only.

**Proposed parameter changes** (director approval; technical-researcher applies):
1. VEHICLE_SPECIFICATION §2 and the database: change "Gear ratios 1–6" from (2.071 … 0.864) **ASSUMED** to **gearbox ratios 2.3985, 1.8390, 1.4887, 1.2682, 1.1116, 1.0000 ESTIMATED** (the current table lists the gear-pair ratios without the 22/19 input stage, while its "overall" column already includes it; the overall ratios 8.287 … 3.455 are unchanged). Status of the overall ratios: ASSUMED → ESTIMATED, citing the §2 tyre-rating bound (RR-004).
2. Add clutch part numbers (Rev 14) and "Clutch capacity: UNKNOWN".
3. Add shift-time bound "< 0.100 s" PUBLISHED-INCOMPLETE (RR-017) and the ASSUMED 0.060 s sim value.
4. Add η and inertia placeholders of §7.

---

## 11. In plain words (for the owner)
The race gearbox drawing lists each gear as two tooth counts, like "14/29", but not which wheel drives which. We tested every possible reading against something we know for certain: the Michelin tyre is only rated to 240 km/h. Only one reading makes sense: it puts the top of 6th gear at about 245 km/h (right at the tyre's limit), 1st gear at about 102 km/h (63 mph, which matches a driver's comment), and drops the engine to 5750–6750 rpm after each upshift, inside its strong band. The other readings would let three gears go faster than the tyre is allowed. So the gear ratios are now a well-argued estimate, but they become "verified" only when in-car data (rpm and speed in two gears) or SADEV confirm them.

The drivetrain maths treats the engine and the rear wheels as spinning masses joined by gear ratios. Gears multiply torque and divide speed; the engine's own spinning mass also gets multiplied (by the ratio squared), which is why the car feels heavier to accelerate in 1st gear than in 6th. The clutch and the gear dogs are modelled so that they "grab" smoothly in the simulation without numerical chatter. On track, upshifts are flat-shift: the ECU cuts the engine for a fraction of a second (under 0.1 s) while the next gear clicks in; downshifts get an automatic throttle blip.
