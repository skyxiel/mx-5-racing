# Steering system and force feedback: research and model proposal

Owner: `brake-steering-engineer`. Status: **Phase 1 research draft v0.1 (2026-12-15)**. Covers DIRECTOR_BRIEF §4 (Steering), §6, §12 T4 and MASTER_PROMPT §15–16 for the ND2 Whelen Mazda MX-5 Cup car, 2026 IMSA rules (ADR-010).

Status tags: ADR-018 (**VERIFIED · PUBLISHED-INCOMPLETE · ESTIMATED · ASSUMED · UNKNOWN**). `RR-0xx` = `docs/RESEARCH_REGISTER.md`; former proposed ids (RR-P1…RR-P6) were assigned register ids on 2026-12-15 (RR-016, RR-048–RR-052). Conventions: `docs/PHYSICS_MODEL.md` (ISO 8855: x forward, y left, z up; steer angle δ positive = wheel turned left; the input-sign flip happens only in the binding, ADR-012).

Labels: **[DOC]** documented for the real car · **[THEORY]** physics prediction · **[SIM]** what the simulator will do · **[UNVERIFIED]** unconfirmed.

---

## 1. What is documented about the Cup steering

- **[DOC] IMSA 2026 TR Art. 3.12.13f: "Steering – The rack must be used as supplied by the chassis Manufacturer."** (RR-001). Art. 3.12.13d: toe, camber and caster are adjustable (camber within Michelin limits). Art. 3.11.2: "Steering wheels must be fitted with a quick disconnect device. The steering wheel is free but must be approved in writing by the Technical Director."
- **[DOC] IMSA 2026 TR Art. 3.5.1:** eligible cars are "a 2019 or newer built MX-5 Cup Car" **and** ND1 cars (2016–2018 MX-5 Cup) with the Mazda upgrade kit installed (RR-001, read 2026-12-15). So the 2026 grid can contain cars built on 2016–2018, 2019–2023 and 2024+ bodies.
- **[DOC] Homologation v18 p.3:** all parts are stock 2019+ ND2 unless listed; the steering wheel is an allowed end-user modification; caster and front/rear toe are allowed adjustments (RR-002). p.8: an optional change permits the 2019+ tilt-and-telescopic column ND6N-32-100 in place of the 2016–2018 tilt column NA1J-32-100 (with the AiM logger mount and harness parts). No rack, EPS, tie-rod or steering-knuckle parts are listed, so these are OEM.
- **[DOC] Road ND2** (RR-005): rack-and-pinion with electric assist, overall ratio 15.5:1, 2.7 turns lock-to-lock.
- **[DOC, secondary] The Drive, 2024 MX-5 first drive** (proposed RR-051): the 2024 model year received a new steering rack with revised EPAS calibration. Its ratio is not given in that source.
- **[DOC, secondary, ND1] Winding Road "Racecar Profile: 2016 Mazda MX-5 Cup"** (proposed RR-052, excerpt only): the Cup car's rack is electrically assisted; the road car's assist motor is on the rack, not the column. ND1 context only.

| Item | Finding | Status | Source |
|---|---|---|---|
| Steering type | rack-and-pinion, electric power assist (EPS/EPAS), rack-mounted motor | VERIFIED (rack, electric assist); PUBLISHED-INCOMPLETE (rack-mounted, road/ND1 source) | RR-001 3.12.13f, RR-005, RR-052 |
| Rack in the Cup car | OEM, "as supplied by the chassis Manufacturer" | VERIFIED | RR-001 3.12.13f |
| Which OEM rack | 2016–2018, 2019–2023 or 2024+ body: the 2024 rack differs | UNKNOWN (car-dependent) | RR-001 3.5.1, RR-051 |
| Overall ratio | 15.5:1 (2019 road) | VERIFIED (road 2019) / ASSUMED (Cup) | RR-005 |
| Lock-to-lock | 2.7 turns | VERIFIED (road 2019) / ASSUMED (Cup) | RR-005 |
| Ratio constant or variable | not stated | UNKNOWN | — |
| EPS calibration in the Cup car | not stated (Cup ECU is a sealed Bosch unit; the EPS controller is separate and not mentioned) | UNKNOWN | RR-001 3.12.7 |
| Steering column | OEM tilt (2016–18) or tilt-telescopic (2019+) | VERIFIED (parts) | RR-002 p.8 |
| Steering wheel | free choice, quick release, TD-approved; diameter not fixed | VERIFIED (rule); value team-dependent | RR-001 3.11.2 |
| Caster | adjustable; Cup or road value not published | VERIFIED (adjustable) / UNKNOWN (value) | RR-002 p.3, RR-001 3.12.13d |
| Kingpin inclination, scrub radius, caster offset, steering-arm length, Ackermann, rack travel, rack-to-pinion ratio | not published | UNKNOWN | — |
| Turning circle (road ND) | not in the registered sources (to check in RR-005) | UNKNOWN | — |

**Main findings.** (1) The rack and EPS are OEM; nothing about the Cup car changes the road car's steering ratio. (2) Because the grid mixes body years, and 2024+ cars have a different rack, "the Cup steering ratio" is not a single number until we pick a build year: **recommend the director fixes the simulated car as a 2019–2023-body car (rack per RR-005)**, which matches the only ratio we have. (3) All geometry needed for steering torque (caster, trail, KPI, scrub) is UNKNOWN; it is shared with `suspension-engineer` (front double-wishbone kinematics, G-04).

---

## 2. Kinematic chain: steering-wheel angle to road-wheel angles

### 2.1 Chain

```
steer_cmd u ∈ [−1,1] (ISO, + = left; after the B2 sign flip, ADR-012)
  ▼  δ_H = u · δ_H,lock
steering-wheel angle δ_H [rad]
  ▼  column (+ intermediate shaft U-joints) → pinion: θ_p = δ_H  (column compliance neglected)
  ▼  rack: x_r = c_r · θ_p / (2π)          (c_r = rack travel per pinion revolution)
rack displacement x_r [m]
  ▼  tie rods + steering arms, left/right linkage geometry
road-wheel angles δ_FL(x_r), δ_FR(x_r)  [rad]  (+ static toe, + compliance steer later)
```

| Symbol | Meaning | Unit |
|---|---|---|
| u | normalised steering command, + = left | – |
| δ_H | steering-wheel angle, + = counter-clockwise seen by driver | rad |
| δ_H,lock | steering-wheel angle at full lock (one side) | rad |
| θ_p | pinion angle | rad |
| c_r | rack travel per pinion revolution ("c-factor") | m/rev |
| x_r | rack displacement along the body y axis; which direction steers left depends on whether the rack sits ahead of or behind the wheel centres (UNKNOWN for the ND), so the linkage function δ_i(x_r) owns that sign | m |
| δ_i | road-wheel steer angle of wheel i, + = left | rad |
| i_s | overall steering ratio | – |

### 2.2 Overall ratio (Phase 3 model)

$$\delta_m = \frac{\delta_H}{i_s}, \qquad \delta_{H,lock} = \pi\, n_{ltl}$$

with δ_m the mean (Ackermann-free) road-wheel angle and n_ltl the lock-to-lock turns. From RR-005 (road 2019):
- δ_H,lock = π · 2.7 = 8.482 rad (486°) each side, ASSUMED for the Cup car;
- mean road-wheel lock δ_m,lock = 8.482 / 15.5 = 0.5473 rad (31.4°), **derived**, valid only if the ratio is constant over the whole travel (UNKNOWN; a variable-ratio rack would change this). Tagged ASSUMED.

The ratio i_s is defined as dδ_H/dδ_m near centre; manufacturers usually quote the on-centre value.

### 2.3 Left/right angles and Ackermann

[THEORY] For low-speed rolling without slip, the ideal (Ackermann) geometry makes both front-wheel axes meet the rear-axle line at one point:
$$\cot\delta_{o} - \cot\delta_{i} = \frac{t_{kp}}{L}$$
δ_o, δ_i: outer/inner wheel steer magnitudes [rad]; t_kp: distance between the kingpin axes' ground points [m] (≈ front track minus 2× scrub radius); L: wheelbase [m].

[SIM] Parameterised Ackermann with an Ackermann fraction A_k ∈ [−∞, 1] (0 = parallel, 1 = ideal, < 0 = anti-Ackermann). For a turn with mean angle δ_m:
$$R = \frac{L}{\tan|\delta_m|},\quad \delta^{ideal}_{in} = \arctan\frac{L}{R - t_{kp}/2},\quad \delta^{ideal}_{out} = \arctan\frac{L}{R + t_{kp}/2}$$
$$|\delta_{in}| = |\delta_m| + A_k\,(\delta^{ideal}_{in} - |\delta_m|),\qquad |\delta_{out}| = |\delta_m| + A_k\,(\delta^{ideal}_{out} - |\delta_m|)$$
The inner wheel is the left wheel when δ_m > 0 (left turn). Signs of δ_FL, δ_FR equal the sign of δ_m. Static toe is added afterwards: $\delta_i \mathrel{+}= \delta_{toe,i}$ with toe-in positive meaning each wheel points inward (δ_toe,FL < 0, δ_toe,FR > 0 in ISO signs).

- A_k for the ND is UNKNOWN. It is set by the steering-arm angle and rack position (front suspension kinematics). Until the suspension model provides δ_i(x_r) from geometry, use **A_k as a dev placeholder** (ASSUMED) and run sensitivity tests at 0, 0.5, 1. At racing slip angles A_k has a small effect on lap behaviour; it matters mostly at tight hairpins and for steering torque at lock.
- Phase 4 replacement: δ_i(x_r) from the front double-wishbone linkage (`suspension-engineer`), which also gives bump steer and the steering-axis geometry used in §3.

---

## 3. Steering torque: from tyre forces to the hands

### 3.1 Moment about the steering (kingpin) axis, exact vector form

[THEORY] Each front wheel turns about its steering axis, a line through the upper and lower ball joints with unit direction **e**_k,i (tilted rearward by the caster angle ν and inward by the kingpin inclination σ). The moment that the tyre's force and moment exert about that axis is
$$M_{k,i} = \mathbf{e}_{k,i}\cdot\Big[(\mathbf{r}_{P,i} - \mathbf{r}_{A,i})\times\mathbf{F}_{i} + \mathbf{M}_{i}\Big]$$

| Symbol | Meaning | Unit |
|---|---|---|
| e_k,i | unit vector along the steering axis, pointing up | – |
| r_P,i | contact-point position | m |
| r_A,i | any point on the steering axis (e.g. lower ball joint) | m |
| F_i = (F_x, F_y, F_N) | tyre force on the wheel at the contact point (in the same frame) | N |
| M_i | tyre moment at the contact point: aligning moment M_z (and overturning M_x, rolling-resistance M_y if the tyre model gives them) | N·m |
| M_k,i | moment about the steering axis, + = tends to steer the wheel left | N·m |

**[SIM] This vector form is normative**: compute all vectors in the body frame from the suspension state and the tyre output. It contains every geometric effect (caster trail, scrub radius, KPI and caster "jacking" from vertical load) with no small-angle approximations, so it stays valid at full lock.

### 3.2 Small-angle decomposition (for understanding and tests)

For small ν, σ and steer angle, with the ISO signs of this project:
$$M_{k,i} \approx \underbrace{M_{z,i}}_{\text{tyre aligning}} \;-\; \underbrace{t_m\,F_{y,i}}_{\text{caster trail}} \;-\; \underbrace{s_i\, r_s\,F_{x,i}}_{\text{scrub radius}} \;+\; \underbrace{M_{N,i}(\delta_i)}_{\text{weight jacking}}$$

| Symbol | Meaning | Unit |
|---|---|---|
| M_z,i | tyre aligning moment from the tyre model; ≈ −t_p F_y with pneumatic trail t_p > 0, so restoring | N·m |
| t_m | mechanical (caster) trail: distance the contact point sits behind the steering-axis ground point; ≈ r_l tan ν + caster offset | m |
| r_l | loaded tyre radius | m |
| ν | caster angle (top of axis rearward) | rad |
| r_s | scrub radius: lateral distance from the steering-axis ground point to the contact centre, + when the contact point is outboard | m |
| s_i | side sign: +1 for left wheels, −1 for right | – |
| σ | kingpin inclination | rad |
| M_N,i(δ_i) | moment from the vertical load F_N acting through KPI and caster ("weight jacking"): zero at δ_i = 0; the KPI part is restoring for positive σ and r_s, the caster part has opposite signs on the left and right wheels and largely cancels through the rack. No closed form is used: the code takes it from the vector form §3.1 | N·m |

Sign check (left turn, δ > 0): front tyres produce F_y > 0; pneumatic trail gives M_z < 0; caster trail gives −t_m F_y < 0. Both push the wheels back toward the straight-ahead: **restoring**, as the driver feels. Braking (F_x < 0) on a left wheel with positive scrub gives −r_s F_x > 0: the left wheel is pulled left (outward); the right wheel is pulled right by the same amount, so with equal brake forces the two moments cancel through the rack. Unequal braking (split-μ, one locked wheel) gives a net steering pull: a real effect the FFB should transmit.

### 3.3 Rack force and steering-wheel torque

By virtual work (no need to know the rack or arm lengths separately):
$$T_{sw}^{tyre} = \sum_{i \in \{FL,FR\}} M_{k,i}\,\frac{\partial \delta_i}{\partial \delta_H}$$
In the Phase 3 model $\partial\delta_i/\partial\delta_H = 1/i_s$ for both wheels (plus the Ackermann derivative if A_k ≠ 0, computed numerically from §2.3). T_sw^tyre [N·m] is the torque the tyres apply at the steering wheel, + = tends to turn the wheel counter-clockwise (left). Equivalent rack force: $F_{rack} = \sum_i M_{k,i}\,\partial\delta_i/\partial x_r$ [N].

### 3.4 What the driver feels: EPS, friction, inertia

[THEORY] In the real car the driver's hands load the torsion bar of the EPS; the controller adds motor torque as a function of torsion-bar torque and vehicle speed. In steady state:
$$T_{tb} + T_{assist}(T_{tb}, v) = -\,T_{sw}^{tyre} + T_{fric}$$
With a boost characteristic $T_{assist} = G_a(T_{tb}, v)\,T_{tb}$:
$$T_{driver} = T_{tb} = \frac{-T_{sw}^{tyre} + T_{fric}}{1 + G_a(T_{tb}, v)}$$
Column/rack friction T_fric (Coulomb plus viscous) opposes the steering rate:
$$T_{fric} = -\big(T_{c}\,\mathrm{sat}(\dot\delta_H/\omega_\epsilon) + c_v\,\dot\delta_H\big)$$
and inertia adds $-J_{sw}\,\ddot\delta_H$.

| Symbol | Meaning | Unit |
|---|---|---|
| T_tb | torsion-bar torque = torque the driver applies (steady state) | N·m |
| T_assist | EPS motor torque referred to the steering wheel | N·m |
| G_a | assist gain (dimensionless boost curve; depends on T_tb and speed v) | – |
| v | vehicle speed | m/s |
| T_c | Coulomb friction of column + rack + ball joints, referred to the wheel | N·m |
| ω_ε | regularisation speed for the friction sign | rad/s |
| c_v | viscous damping at the wheel | N·m·s/rad |
| J_sw | steering wheel + column (+ reflected rack, wheels about the kingpins, motor) inertia | kg·m² |
| T_driver | torque the driver must apply to hold the wheel | N·m |

All of G_a, T_c, c_v, J_sw are UNKNOWN for this car. The Cup EPS map is not documented.

### 3.5 Steering model level for the simulator

[SIM] **Position-controlled steering (recommended).** The driver's wheel angle sets δ_H directly; the steering system has no dynamic state (PHYSICS_MODEL §3.1, stage 3). This is how a sim wheel works: the human holds the rim, so the rim angle is a measured input, and the computed torque is sent back to the motor.
- Keyboard/gamepad: δ_H comes from the input layer's rate-limited value; no torque output.
- A dynamic column (δ_H as a state driven by driver torque) is **not** proposed: the driver's torque is not measured by consumer wheels, and it would add a stiff mode for no validation gain. Revisit only if a torque-sensing wheel or a driver model needs it.

---

## 4. Force feedback (MASTER_PROMPT §16)

### 4.1 Signal path

```
physics substep (960 Hz):  M_k,FL, M_k,FR (§3.1) → T_sw^tyre (§3.3)
                            → T_ffb,phys = T_sw^tyre / (1 + G_a)    [N·m at the car's wheel]
                              + T_fric(δ̇_H) + T_damp(δ̇_H)          [approximated terms]
outer tick (120 Hz, ADR-014): average T_ffb,phys over the N substeps → snapshot field
Godot (B2/B3): T_dev = clamp( k_ffb · T_ffb,phys , ±T_dev,max ) → device API (normalised −1..1)
```

Sign: T_ffb,phys is the torque the **wheel rim exerts on the driver's hands**, ISO sign (+ = rim tries to turn counter-clockwise). In a steady left turn it is negative: the wheel pulls back toward centre. *(Sign corrected 2026-12-18 by csharp-developer acting as simulation-engineer, director-approved: v0.1 wrote −T_sw^tyre, which contradicts this sentence and §3.2–3.3, where T_sw^tyre is already the torque the tyres put on the rim and is negative in a left turn. The driver's holding torque in §3.4 is the one with the minus sign.)* The binding flips the sign along with steering (ADR-012) if the device API uses + = clockwise; this is checked by T-STR-9.

### 4.2 Represented vs approximated (the honest table)

| Effect | Status in sim | Basis |
|---|---|---|
| Tyre aligning moment M_z (pneumatic trail, its collapse near the limit: "going light") | **Modelled** — quality equals the tyre model's M_z, which is not Michelin data (G-01) | tyre model |
| Caster trail × F_y | **Modelled** (geometry UNKNOWN → ESTIMATED from suspension work) | §3.1 |
| Scrub radius × F_x (brake pull, split-μ, one-wheel lock) | **Modelled** | §3.1 |
| Weight jacking from KPI/caster (self-centring at low speed and at lock) | **Modelled** via vector form, once geometry exists | §3.1 |
| Load transfer effects on all of the above | **Modelled** (through F_N, F_y, M_z) | suspension/tyre models |
| Road and kerb inputs | **Modelled only through physics**: kerb bumps change F_N, F_y, M_z, which change M_k. **No canned vibration or "rumble" effect** (MASTER_PROMPT §16, agent rule). | track surface model |
| Tyre transient (relaxation length) shaping M_z build-up | **Modelled** if the tyre model has relaxation states | tyre model |
| EPS assist | **Approximated**: constant gain G_a (effectively an overall scale), no speed map, no assist dynamics | §3.4, data UNKNOWN |
| Column/rack friction and damping | **Approximated**: Coulomb + viscous with ASSUMED values; set conservatively so they don't mask tyre information | §3.4 |
| Steering compliance (torsion bar, rubber joints) and compliance steer | **Not modelled** (Phase 8 if data) | — |
| Rack end-stop torque at full lock | **Approximated**: stiff spring–damper beyond δ_H,lock so the user feels the lock | geometry |
| Standstill/parking torque | **Approximated**: tyre M_z is ill-defined at v → 0 (KL-001); fade a low-speed scrub-torque model in below v_min, flagged | tyre model owner |
| Motor/device dynamics, latency | **Not modelled in physics**; documented: one outer tick (8.3 ms) + device update period (KL-010) | ADR-014 |

### 4.3 Scaling and clipping

- **Physical units first.** The physics outputs T_ffb,phys in N·m at the real car's steering wheel. The binding scales once: k_ffb [–] = user strength setting × (device max torque / chosen full-scale torque). Why: keeps physics and hardware separate (MASTER_PROMPT §15 "separate raw device inputs from simulated vehicle controls").
- **Wheel diameter.** The Cup steering wheel is free (RR-001 3.11.2). Rim force = torque / rim radius; the physics reports torque only, so the user's wheel size handles rim force naturally.
- **Clipping.** Default: linear scaling with hard clamp at ±T_dev,max, and a telemetry channel "FFB clip fraction" (share of ticks at the clamp). No soft compression by default, because it distorts the M_z drop-off near the limit that drivers use to feel grip; an optional, documented compression curve may be offered in the UI as a comfort setting.
- **Update rate.** The device receives one value per outer tick (120 Hz). Average over the substeps (not the last substep) to avoid aliasing of wheel-hop frequencies into the low-rate signal. Higher rates need a separate FFB thread and are deferred (KL-010).
- **API and hardware compatibility** (DirectInput constant-force on Windows, SDL haptics) is the `godot-developer`'s item and is outside this document; the physics only provides T_ffb,phys.

---

## 5. Assumptions

| # | Assumption | Effect if wrong |
|---|---|---|
| S-A1 | The simulated car is a 2019–2023-body ND2 (pending director decision), so the 2019 road ratio applies | ratio and lock wrong for 2024+ racks |
| S-A2 | Overall ratio constant at 15.5 over the whole travel | lock angle and off-centre response |
| S-A3 | Column, intermediate shaft and torsion bar rigid (δ_pinion = δ_H) | small response delay and torque-dependent extra angle missing |
| S-A4 | Ackermann fraction A_k is a placeholder until kinematics exist | tight-corner scrub, lock torque |
| S-A5 | EPS represented by a constant gain | feel changes with speed missing |
| S-A6 | Friction/damping values ASSUMED, not measured | on-centre feel |
| S-A7 | Steering position-controlled by the driver; no column dynamics | none for a wheel user; gamepad handled by the input layer |

## 6. Validity range

- Kinematics: full lock to full lock, any speed; Ackermann accuracy limited by S-A4.
- Steering torque: valid wherever the tyre model's F_x, F_y, M_z are valid (above the low-speed blend speed); geometry terms valid once caster/KPI/scrub/trail are ESTIMATED from suspension work.
- FFB: qualitative and directionally correct (sign, build-up, drop-off at the limit, brake pull, kerb kicks through physics). **Not validated in absolute magnitude** against the Cup car; no steering-torque data exists.

## 7. Parameter table

| Parameter | Symbol | Value | Unit | Status | Source |
|---|---|---|---|---|---|
| Overall steering ratio | i_s | 15.5 | – | VERIFIED (road 2019) / ASSUMED (Cup) | RR-005 |
| Lock-to-lock | n_ltl | 2.7 | turns | VERIFIED (road 2019) / ASSUMED (Cup) | RR-005 |
| Steering-wheel lock (each side) | δ_H,lock | 8.482 (486°) | rad | ASSUMED (derived) | RR-005 |
| Mean road-wheel lock | δ_m,lock | 0.5473 (31.4°) | rad | ASSUMED (derived, constant ratio) | RR-005 |
| Rack c-factor | c_r | — | m/rev | UNKNOWN | — |
| Ratio variation with angle | – | — | – | UNKNOWN | — |
| Ackermann fraction | A_k | — (dev placeholder for tests: 0) | – | UNKNOWN → ASSUMED placeholder | — |
| Kingpin track | t_kp | — (≈ front track − 2 r_s) | m | UNKNOWN | — |
| Caster angle | ν | — (adjustable) | rad | UNKNOWN | RR-002 p.3 (adjustable) |
| Kingpin inclination | σ | — | rad | UNKNOWN | — |
| Mechanical trail | t_m | — | m | UNKNOWN | — |
| Scrub radius | r_s | — | m | UNKNOWN | — |
| Static toe F | δ_toe | setup, legal range not limited in rules | rad | setup (G-11) | RR-002 p.3 |
| EPS assist gain | G_a | — | – | UNKNOWN | — |
| Column/rack Coulomb friction (at wheel) | T_c | — | N·m | UNKNOWN | — |
| Viscous damping (at wheel) | c_v | — | N·m·s/rad | UNKNOWN | — |
| Steering inertia (at wheel) | J_sw | — | kg·m² | UNKNOWN (only needed if a dynamic column is added) | — |
| Steering wheel diameter | – | team choice | m | VERIFIED free (RR-001 3.11.2) | RR-001 |

Before C++ steering code (Phase 3): only i_s and δ_H,lock are needed (both ASSUMED above). Before FFB (Phase 4/7): caster, KPI, scrub, trail as ESTIMATED from suspension geometry; G_a, T_c, c_v as ASSUMED with a DECISIONS.md entry.

## 8. Test plan (DIRECTOR_BRIEF §6)

Report format per §6: description, theory, inputs, expected, simulated, graph, error, interpretation, pass/fail, improvements.

| ID | Description | Theory / expected | Inputs | Pass criterion |
|---|---|---|---|---|
| T-STR-1 | Steering ratio | δ_m = δ_H / i_s | sweep u from −1 to 1, A_k = 0 | δ_m matches within 1e-12 rad; δ_m(u=±1) = ±0.5473 rad |
| T-STR-2 | Lock limits | |δ_H| ≤ δ_H,lock; end-stop torque engages beyond | u beyond ±1 (should be clamped), FFB end-stop | no angle beyond lock; end-stop torque restoring |
| T-STR-3 | Ackermann angles | §2.3 formulas; A_k = 1 gives cot δ_o − cot δ_i = t_kp/L | A_k ∈ {0, 0.5, 1}, δ_m sweep | identity within 1e-9; inner wheel = left for δ_m > 0 |
| T-STR-4 | Aligning torque sign | steady left turn → M_z < 0, −t_m F_y < 0, T_ffb,phys < 0 (pulls to centre) | constant-radius left and right turns | correct sign at every speed above v_min; mirror symmetry |
| T-STR-5 | Brake pull via scrub radius | equal F_x → net M_k = 0; F_x only on FL → wheel pulled left (positive r_s) | straight-line braking, symmetric and split-μ | symmetric: |T_sw| < 1e-9 N·m; split: sign as predicted |
| T-STR-6 | Virtual-work consistency | T_sw^tyre · δ̇_H = Σ M_k,i δ̇_i (power balance) | slow sweep with tyre forces present | residual < 1e-9 relative |
| T-STR-7 | Steering torque vs lateral acceleration ("going light") | |T_sw| rises with a_y, then falls as pneumatic trail collapses before peak F_y | constant-radius ramp to the limit | peak |T_sw| occurs before peak a_y; shape consistent with the tyre model's M_z(α) |
| T-STR-8 | Low-speed / standstill behaviour | no NaN/blow-up as v → 0; torque bounded and continuous across v_min | parking-speed sweeps | finite, continuous; documented blend |
| T-STR-9 | End-to-end sign incl. device | `VehicleControls.steering = +1` (right) at speed → car turns right (T-STEER-1) and the device torque pushes the rim back toward centre (anticlockwise) | Godot + headless replay | correct direction; headless and Godot T_ffb identical |
| T-STR-10 | FFB update rate / aliasing | substep-averaged torque vs last-substep torque on a 12 Hz wheel-hop input | synthetic hop | averaged signal shows less alias amplitude; documented |
| T-STR-11 | No synthetic effects | FFB output is a function of physics state only | code inspection + test toggling surface noise off | zero output difference from any non-physics source |
| T-STR-12 | Repeatability | bit-identical T_ffb,phys channel on replay | any | identical |

Validation: **no Cup steering-torque or steering-angle data available.** Proposed later validation: steering-angle trace vs lateral acceleration from any registered Cup data-logger file (an AiM logger is homologated, RR-002 p.21) to check i_s and understeer gradient; subjective driver assessment is recorded as such, never as validation.

## 9. Limitations

- Ratio and lock are road-car values; the 2024 rack change and the mixed-body grid make the "Cup" value car-dependent.
- All steering-axis geometry (caster, KPI, trail, scrub, Ackermann) is UNKNOWN until suspension kinematics are estimated; until then FFB magnitude and centring feel are placeholders.
- EPS is a constant gain; real speed-dependent assist and its dynamics are not represented.
- FFB quality is bounded by the tyre M_z model, which is not Michelin data (G-01).
- FFB update at 120 Hz with one tick of latency (KL-010); device behaviour is outside the physics.
- Physical steering-wheel rotation vs car lock mapping is an input-layer matter (KL-013): if the user's wheel rotates ±450° and the car's lock is ±486°, the input layer must decide 1:1 vs scaled mapping. Recommend 1:1 (set the device range to 972° where supported).

## 10. Proposed register entries (for `technical-researcher`; not applied) *(Register ids assigned 2026-12-15 by technical-researcher; see `docs/RESEARCH_REGISTER.md`.)*

| Proposed id | Title | Organisation | URL | Date | Prim./sec. | Reliability | Claims |
|---|---|---|---|---|---|---|---|
| RR-051 | 2024 Mazda MX-5 Miata first drive review | The Drive | https://www.thedrive.com/car-reviews/2024-mazda-mx-5-miata-first-drive-review | 2023 (not recorded exactly) | Secondary | Medium (search excerpt; read before use) | 2024 model year: new steering rack, revised EPAS calibration |
| RR-052 | Racecar Profile: 2016 Mazda MX-5 Cup | Winding Road | https://windingroad.com/articles/reviews/racecar-profile-2016-mazda-mx-5-cup/ | not recorded | Secondary | Low (excerpt; ND1 car) | Cup car rack electrically assisted; road car assist on the rack, not column — context only |

Additions to existing entries: RR-001 Art. 3.5.1 (ND1 cars with upgrade kit eligible), 3.11.2, 3.12.13d/f; RR-002 p.3 (steering wheel free modification; caster/toe adjustable), p.8 (column part numbers). (Brake-related additions and RR-016, RR-048, RR-049, RR-050 are in `brakes.md` §10.)

## 11. Proposed parameter changes (for `technical-researcher`, director approval; not applied)

1. VEHICLE_SPECIFICATION §4 "Steering ratio 15.5:1 … ASSUMPTION (Cup)": keep, add note "2019 road rack; 2024+ bodies have a different rack (RR-051); 2016–18 bodies eligible (RR-001 3.5.1)".
2. Add rows: δ_H,lock = 8.482 rad (ASSUMED, derived from RR-005); δ_m,lock = 0.5473 rad (ASSUMED, derived, constant ratio).
3. Add rows: "EPS: OEM, retained" VERIFIED (RR-001 3.12.13f, RR-005); "EPS calibration" UNKNOWN; "Steering column: OEM tilt or tilt-telescopic" VERIFIED (RR-002 p.8); "Steering wheel: free, quick-release" VERIFIED (RR-001 3.11.2).
4. Add UNKNOWN rows to the parameter database (`steering.*`): c_r, ratio map, A_k, ν, σ, t_m, r_s, t_kp, G_a, T_c, c_v, J_sw.
5. Director decision requested: fix the simulated car's body year (recommend 2019–2023 body) — affects rack, column and possibly other OEM parts.

## 12. Plain-language summary (for the owner)

Turning the steering wheel rotates a small gear (the pinion) that slides a toothed bar (the rack) sideways; tie rods on each end of the rack push the steering arms and turn the front wheels. The overall steering ratio says how many degrees you turn the wheel per degree of road-wheel angle: 15.5 for the road ND, which the Cup car keeps because the rules say the rack must stay as Mazda supplied it. With 2.7 turns lock to lock, that gives about 31° of road-wheel angle at full lock. One catch: Mazda changed the rack for 2024 road cars, and older upgraded Cup cars may also race, so we should pick one build year.

The inside front wheel follows a tighter circle than the outside one, so ideally it turns more ("Ackermann"). How much the MX-5 does this is unknown, so the sim treats it as an adjustable placeholder until the suspension geometry is worked out.

What you feel through the wheel comes from the tyres. A cornering tyre's sideways force acts a little behind the centre of its contact patch (pneumatic trail), and the steering axis is tilted back (caster), so the force also acts behind the axis (mechanical trail). Both create a torque that turns the wheels back to straight: that is the self-centring you feel. Near the grip limit the pneumatic trail shrinks, so the steering goes light just before the tyre gives up; that is useful information and the force feedback must keep it, which is why we avoid squashing the signal. Braking harder on one side pulls the wheel, because the brake force acts at a small sideways distance from the steering axis (scrub radius). The car's electric power steering reduces all of these torques; its settings are unknown, so we treat it as a constant factor, which the strength slider absorbs anyway. Everything the wheel does must come out of the physics: no canned vibrations.
