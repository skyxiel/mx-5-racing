# Differential — sealed limited-slip differential (MX-5 Cup ND2)

Owner: `powertrain-engineer`. Status: **Phase 1 research draft v0.1, 2026-12-15.** Brief: DIRECTOR_BRIEF §4 (Differential), §6, §12 T4; MASTER_PROMPT §11. Conventions: `docs/PHYSICS_MODEL.md`. Tags per ADR-018. former `RR-P#` proposed ids are now register ids (§9). Companion: `drivetrain.md` (equations D6–D7 use T_x from here).

**[REAL]** documented · **[THEORY]** predicted · **[SIM]** what the simulator does · **[OPEN]** unverified.

---

## 1. What is known about the real unit

| Item | Value | Tag | Source |
|---|---|---|---|
| Differential | "Sealed Differential", P/N 0000-02-MS14-SD (SADEV cars), 0000-02-MS14-KT (non-SADEV) | VERIFIED (part) | RR-002, RR-015 pp.2, 36 |
| Listed under | "stock Mazda parts that are added during the assembly process" | VERIFIED (Rev 14) | RR-015 p.2 |
| Lubrication | pump, filter, cooler with fan, temperature sensor in bottom cover, "thermal control"; 75W/90 limited-slip fluid | VERIFIED | RR-015 §4–5, RR-007 |
| Type | "limited slip" | VERIFIED (generic) | RR-007 |
| Origin | Club-trim Mazda LSD | ASSUMED (secondary, excerpt only) | RR-008 |
| Mazda numbering | "MS14" matches Mazda OEM rear-diff assembly MS14-27-100J (listed for 2016–2018 MX-5) | PUBLISHED-INCOMPLETE (parts-site excerpt) | RR-056 |
| Road ND Club LSD (2016–2023) | "torque-sensing limited-slip" | VERIFIED (road) | RR-005 |
| Road ND 2024MY on | new **asymmetric** LSD (different lock on acceleration and deceleration, new cam mechanism) for Club/GT | PUBLISHED-INCOMPLETE (press excerpts) | RR-055 |
| Preload, locking/TBR, ramp angles, plate count | — | **UNKNOWN** | — |

**Identification.** The evidence (Mazda-assembly part list, the Mazda "MS14" number stem, the DSport report) points to a **Mazda OEM ND limited-slip unit, sealed by the series**, not an aftermarket Cusco/OS Giken plate diff. Which *internal* design that is cannot be confirmed:
- The 2016–2023 road unit is described only as "torque-sensing". Mazda's earlier "Super LSD" (Tochigi Fuji, NB/NC) is a torque-sensing **cone-clutch** design (RR-057, low); an ND unit of the same family is plausible but **not documented**.
- The asymmetric LSD arrived on road cars only for 2024MY; whether Cup cars built or rebuilt after that received it is **UNKNOWN**. Mazda Motorsports' Cup documentation (host refuses connections) and the v18 differential page should be checked.

**Verdict:** type = **friction-type torque-sensing LSD with possible preload; accel/coast symmetry UNKNOWN**. Status ESTIMATED (type family), parameters UNKNOWN. The model below covers torque-sensing cone/plate, clutch-ramp (symmetric or asymmetric) and Torsen-like behaviour with the same three parameters, so the type uncertainty becomes a parameter uncertainty, not a model rewrite. **An open differential is not the default**; it is available only as a debug/limitation mode (T_lock ≡ 0), flagged.

---

## 2. Theory

### 2.1 Open differential (reference)
[THEORY] Spider gears enforce `ω_c = (Ω_RL + Ω_RR)/2` and split torque equally: `T_RL = T_RR = T_c/2`. The axle can therefore transmit only twice the torque of the wheel with less grip: an inside wheel that lifts or spins limits drive.

### 2.2 Friction LSD
[THEORY] Friction surfaces between each side gear and the carrier transmit an internal torque T_x from the faster to the slower wheel, up to a locking capacity T_lock:

```
T_RR = T_c/2 + T_x/2,   T_RL = T_c/2 − T_x/2,   |T_x| ≤ T_lock                 (L1)
slipping (ΔΩ ≠ 0):  T_x = −T_lock · sgn(ΔΩ),   ΔΩ = Ω_RR − Ω_RL
```

Locking capacity, general form:
```
T_lock = T_p + k_a · max(T_c, 0) + k_d · max(−T_c, 0)                          (L2)
```

| Symbol | Meaning | SI unit |
|---|---|---|
| T_c | torque into the carrier from the ring gear (+ drive, − coast/engine braking) | N·m |
| T_x | transfer torque toward the slower wheel (difference T_RR − T_RL) | N·m |
| T_lock | maximum |T_x| before the wheels slip relative to each other | N·m |
| T_p | preload: locking torque at zero input torque (springs) | N·m |
| k_a, k_d | torque-sensing coefficients on acceleration (drive) and deceleration (coast) | — |
| ΔΩ | wheel-speed difference | rad/s |

Physical meaning of k for each candidate design:
- **Clutch-pack with ramps** [THEORY]: carrier torque reaches the pressure rings through cross-pin ramps; with ramp angle α_v measured from the plane of rotation (vendor convention, smaller angle = more lock), each ring gets axial force `F_ax = (T_c / (2 r_r)) · cot α_v`, and the two packs give friction torque `2 · n_f μ r_f F_ax`, so
  `k = n_f · μ · r_f · cot α_v / r_r`
  (n_f friction faces per side, μ plate friction, r_f mean friction radius in m, r_r ramp radius in m). Different ramp angles on the drive and coast flanks give k_a ≠ k_d ("1.5-way", "asymmetric").
- **Torque-sensing cone / gear-separation type** [THEORY]: side-gear separating forces from the bevel-gear contact push the gears into cones; k depends on the gear pressure angle and cone geometry, usually symmetric (k_a ≈ k_d), with preload springs giving T_p.
- **Torsen / helical** [THEORY]: worm/helical gear friction, T_p ≈ 0, characterised by a torque bias ratio.

Torque bias ratio (TBR) relation, for T_p = 0:
```
TBR = T_high / T_low = (1 + k)/(1 − k),    k = (TBR − 1)/(TBR + 1),  0 ≤ k < 1   (L3)
```
k → 1 is a spool (fully locked); k = 0 with T_p = 0 is open.

### 2.3 Behaviour that matters to the driver
- **Yaw moment** from the transfer (ISO signs, right wheel at y = −t_r/2): `M_z = (t_r/2)·(T_x/R_e)` (N·m; t_r rear track, m), positive (yaw left) when more torque goes to the right wheel.
- **Power on, mid-corner:** the outside wheel turns faster kinematically, so friction sends torque to the **inside** (slower) wheel → M_z opposes the turn (power-on understeer).
- **Power on, exit, inside wheel spinning:** the unloaded inside wheel spins up and becomes the faster one, so torque now goes to the **outside** wheel → more traction and M_z pushes the car into the turn (power oversteer once the outside tyre saturates).
- **Lift/brake, entry (k_d, T_p):** lock on coast stabilises the car (resists rotation); a lot of coast lock gives entry understeer. This is exactly what Mazda's asymmetric design tunes (RR-055).
- **Preload:** acts even at zero throttle (mid-corner), adds understeer and tyre scrub at low speed.

---

## 3. Simulation model [SIM]

### 3.1 Coupling with the drivetrain
With equal rear-wheel inertias I_w,r, the rear axle splits into a mean mode Ω_m (driven by the gearbox, drivetrain.md D6) and a difference mode ΔΩ:

```
I_w,r · dΔΩ/dt = T_x − (Q_RR − Q_RL),   Q_i = T_b,i + R_e F_x,i                  (L4)
```
| Symbol | Meaning | SI unit |
|---|---|---|
| I_w,r | rear wheel spin inertia (each) | kg·m² |
| Q_i | load torque on wheel i: brake + tyre reaction | N·m |
| T_b,i | brake torque on wheel i (brake doc) | N·m |
| F_x,i | tyre longitudinal force (+ forward) | N |
| R_e | effective rolling radius | m |

### 3.2 Stick/slip without chatter
A pure sgn(ΔΩ) law chatters around ΔΩ = 0 at a 1 ms step (the same problem as KL-003). Use the same semi-implicit clamp as the clutch (drivetrain.md D8):

```
T_x* = −I_w,r · ΔΩ_k / dt + (Q_RR − Q_RL)          (torque that makes ΔΩ_{k+1} = 0)   (L5)
T_x  = clamp(T_x*, −T_lock, +T_lock)
```
- |T_x*| ≤ T_lock → the axle stays locked this step (ΔΩ_{k+1} = 0 exactly).
- Otherwise the wheels slip relative to each other with |T_x| = T_lock, opposing the relative motion.
- T_lock uses T_c from the drivetrain solve of the same step (clutch torque from D8 is computed first; L2 then uses `T_c = η^s N_n T_cl`). If the inertial part of T_c is needed, it is taken from step k (one-substep lag, 1.04 ms, documented).
- Q uses step-k tyre and brake torques (explicit), consistent with PHYSICS_MODEL §4; its stiffness is the tyre slip stiffness already bounded by §2.4 of PHYSICS_MODEL (v_crit).
- Energy: in pure slip T_x·ΔΩ < 0 (dissipative); dissipated power `P_LSD = −T_x·ΔΩ ≥ 0` (W) is logged (feeds a future diff-temperature model only if needed).

### 3.3 Modes
| Mode | Parameters | Use |
|---|---|---|
| `lsd` (default) | T_p, k_a, k_d | normal |
| `open` | T_p = k_a = k_d = 0 | **debug only; flagged as a limitation if ever used for results** |
| `spool` | T_lock = ∞ (clamp disabled) | reference test only |

---

## 4. Assumptions and validity range
1. Friction LSD lock law L2 (Coulomb, no viscous term, μ constant, no temperature effect; the real diff is temperature-controlled, RR-007, which supports a constant μ).
2. Equal rear-wheel inertias; spider-gear and side-gear inertia neglected (small vs wheel inertia).
3. Rigid half-shafts (no wind-up).
4. No wear, no break-in, no stick-slip μ difference (static = kinetic).
Valid for all speeds and torques the drivetrain produces; at standstill the clamp still works (no division by speed).

---

## 5. Parameters

| Name (config key proposal) | Value | Unit | Status | Source |
|---|---|---|---|---|
| `diff.type` | friction torque-sensing LSD | — | ESTIMATED (family) | RR-002, RR-015, RR-008, RR-005 |
| `diff.preload` T_p | 50 | N·m | ASSUMED (dev placeholder, no source) | none |
| `diff.k_accel` k_a | 0.333 (TBR 2.0) | — | ASSUMED (dev placeholder) | none |
| `diff.k_decel` k_d | 0.333 (TBR 2.0, symmetric) | — | ASSUMED (dev placeholder) | none |
| `diff.mode` | lsd | — | — | DIRECTOR_BRIEF §4 |

Sensitivity sweep for testing/vehicle-dynamics: T_p ∈ {0, 25, 50, 100, 150} N·m; TBR_a ∈ {1.0, 1.5, 2.0, 3.0, 4.0}; k_d/k_a ∈ {0.5, 1.0}.

**Identification routes (to replace placeholders):**
1. **Preload (bench, cheap, standard shop test):** car on stands, one rear wheel on the ground or held, gearbox in neutral; torque wrench on the free wheel's hub nut, read breakaway torque. With the other wheel held, the measured torque equals T_p (plus bearing drag). A Cup team could do this on a sealed unit without opening it.
2. **Locking coefficient:** μ-split or lifted-inside-wheel onboard data (AiM logs wheel speeds and rpm): with one wheel spinning at known (small) tyre force, `T_c,high − T_c,low = T_lock` gives k_a from L2.
3. **Coast lock:** engine-braking corner entry, wheel-speed difference vs engine-braking torque.
4. Documentary: Mazda workshop manual for the ND LSD (breakaway/"limited slip torque" check value), Mazda Motorsports diff TSB if any.

---

## 6. Test plan (DIRECTOR_BRIEF §6 "differential")

| ID | Description | Inputs / theory | Expected | Pass criterion |
|---|---|---|---|---|
| T-DIF-1 | Open mode split | open, equal and unequal wheel loads | T_RL = T_RR = T_c/2 | exact |
| T-DIF-2 | Preload breakaway | T_c = 0, one wheel held, ramp torque on the other | no relative slip until |applied| > T_p, then |T_x| = T_p | breakaway within one substep's torque increment |
| T-DIF-3 | Torque bias | T_p = 0, k_a set; μ-split (one wheel low force) | T_high/T_low = (1+k_a)/(1−k_a) while slipping | < 0.5 % |
| T-DIF-4 | Accel vs coast asymmetry | k_a ≠ k_d, T_c = ±X | T_lock follows L2 per sign | exact |
| T-DIF-5 | No chatter | car straight, equal grip, small ΔΩ perturbation | ΔΩ → 0 and stays 0; locked flag steady | no sign oscillation over 10⁴ steps |
| T-DIF-6 | Energy | slip case | P_LSD ≥ 0 every step; Σ wheel work + P_LSD + η losses = input work | balance < 1e-9 relative |
| T-DIF-7 | Spool limit | k → 0.999 | ΔΩ ≈ 0 for all legal inputs | — |
| T-DIF-8 | Constant-radius cornering (vehicle level) | 40 m radius, power on, LSD vs open | inside-wheel spin onset delayed; understeer gradient change reported (DB §6) | documented, no accuracy claim |
| T-DIF-9 | Timestep convergence | power-on exit with wheelspin at dt…dt/8 | first-order convergence | per T-NUM-2 |
| T-DIF-10 | Validation (later) | onboard wheel-speed data | wheel-speed difference vs throttle | documented error only |

Graphs: T_RL, T_RR, ΔΩ vs time; T_lock vs T_c (the "lock line"); yaw moment from the diff in T-DIF-8.

---

## 7. Limitations
- **LSD parameters are placeholders** (no preload/TBR/ramp data); diff-related handling (power-on understeer, entry stability) is qualitatively right but not quantitatively validated.
- Internal design (cone vs ramp, symmetric vs asymmetric) unconfirmed; covered parametrically.
- No thermal model (the real unit is temperature-controlled by a pump/cooler), no wear.
- Rigid half-shafts; no wind-up or tramp.

---

## 8. Proposed parameter changes
1. VEHICLE_SPECIFICATION §2 "LSD type": change from "Mazda Club-trim torque-sensing LSD — ASSUMED" to "**Mazda OEM ND friction-type torque-sensing LSD, sealed — ESTIMATED (family); internal design and symmetry UNKNOWN**", citing RR-015 p.2 (Mazda part added at assembly), RR-056 (MS14 stem) and RR-008.
2. Add `diff.preload`, `diff.k_accel`, `diff.k_decel` as ASSUMED dev placeholders (§5) so the sim never uses an open diff by default.
3. Note in VEHICLE_SPECIFICATION open checks: "Did Cup cars receive the 2024MY asymmetric LSD?"

---

## 9. Proposed register entries *(Register ids assigned 2026-12-15 by technical-researcher; see `docs/RESEARCH_REGISTER.md`.)*
- **RR-015** — Flis Rev 14 homologation (engine.md §10): diff P/N; diff listed among "stock Mazda parts added during assembly"; diff pump/cooler/filter/temperature sensor parts.
- **RR-055** — *2024 Mazda MX-5 Miata pricing and packaging* (Mazda North American Operations, 2024-01-25), https://news.mazdausa.com/2024-01-25-24MY-2024-Mazda-MX-5-Miata-Pricing-and-Packaging; plus Mazda Australia 2024 MX-5 release (2023-10-05), https://mazda.com.au/mazda-news/2024-mazda-mx-5. Primary for the *road* car, reliability medium until the pages are read in full (search excerpts only). Claims: new asymmetric LSD for 2024MY with different lock on acceleration/deceleration. Not a Cup source.
- **RR-056** — coxmazdaparts.com listing "Differential Assembly – Mazda (MS14-27-100J)", https://www.coxmazdaparts.com/oem-parts/mazda-differential-assembly-ms1427100j. Low (dealer parts site, search excerpt). Claim: MS14 is a Mazda MX-5 rear differential assembly number.
- **RR-057** — *Miata differential guide* (miata.net garage, updated 2010-01-17), https://miata.net/garage/diffguide. Low (enthusiast site). Claim: 2003+ Tochigi Fuji "Super LSD" is a torque-sensing cone-clutch type (NB/NC). Background only.

---

## 10. In plain words (for the owner)
A differential lets the two rear wheels turn at different speeds in a corner (the outside wheel travels further). A plain "open" diff always splits the engine's torque 50/50, so if the inside wheel lifts or loses grip, it spins and the car stops accelerating. A limited-slip diff has friction clutches inside that resist the wheels turning at different speeds: they push torque towards the wheel with more grip. How hard they resist depends on a fixed spring "preload" plus a part that grows with engine torque (on throttle) or engine braking (off throttle).

The Cup car's diff is a sealed Mazda limited-slip unit with its own oil pump and cooler. Nobody publishes how strongly it locks. So the sim uses a general friction-LSD model whose three numbers (preload, lock on power, lock off power) can describe any of the likely designs, starts from clearly labelled placeholder values, and lists simple workshop and data-log tests that would measure the real numbers. We do not fall back on an open diff, because that would make power-on corner exits unrealistically easy to spin the inside wheel.
