# Numerical simulation: stiffness, integrator stability, low speed, contact, determinism

*DIRECTOR_BRIEF §12 T4 (numerical simulation) · DB §5 · author: simulation-engineer · 2026-12-15 · status: **research draft for director review***

Related: `docs/PHYSICS_MODEL.md` §2 (timestep, integrator, determinism) and §4 (update order); `docs/DECISIONS.md` ADR-013 (dt = 1/960 s), ADR-014 (120 Hz tick), ADR-015 (semi-implicit Euler); `docs/KNOWN_LIMITATIONS.md` KL-001 to KL-004, KL-007, KL-010.

**Read this first.**
- Every number below is an **order-of-magnitude estimate made only to size the numerics**. None of them is proposed as a parameter-database value, and none of them may be copied into `config/vehicle/mx5_cup_2026.json`. When the database holds real values, the analysis is re-run (the script is described in §2.3).
- Tags follow ADR-018: VERIFIED / PUBLISHED-INCOMPLETE / ESTIMATED / ASSUMED / UNKNOWN. RR ids refer to `docs/RESEARCH_REGISTER.md`; G-ids refer to the gaps in `docs/VEHICLE_SPECIFICATION.md` §7.
- Four things are kept apart: what the real car does (almost nothing is published for these modes), what theory predicts (the formulas), what the simulator will do (the stability results), and what is unverified (everything until the tests in §8 have run).

---

## 1. Summary

| Question | Answer |
|---|---|
| Is dt = 1/960 s stable for the **oscillatory** modes (ride, wheel hop, bump stops, steering, driveline torsion, tyre transients)? | **Yes, with wide margin.** Largest estimated ω·dt ≈ 0.26 (limit 2). Exceptions only if a tiny mass is put between two stiff springs (a free rack mass, a separate clutch-disc inertia): §4.5, §4.6. Don't model them that way. |
| Is it stable for **wheel spin with steady-state slip** (κ computed from the current velocities)? | **No, not at low speed.** Below v_crit ≈ 2–9 m/s (nominal 4.7 m/s, i.e. 17 km/h) the wheel-spin update diverges; below about 2·v_crit it rings at the step frequency. Shrinking dt only moves v_crit (§4.2). |
| Is it stable for wheel spin with **transient slip (relaxation length)**? | **Yes**, at every speed up to ≈ 87 m/s even in the worst estimate, *if* the wheel is updated before the slip state (semi-implicit order). At standstill the wheel–tyre pair is undamped (spectral radius exactly 1), so a low-speed damping term is needed (§4.3, §6). |
| Is it stable for **dry friction** (brakes, clutch, LSD) smoothed with a tanh or linear ramp? | Only if the ramp width exceeds ≈ 0.3–1.7 rad/s, which is an unphysically wide "slip at standstill". Use a stick/slip treatment instead (§4.7). |
| Recommendation | **Keep dt = 1/960 s.** Keep semi-implicit Euler for the body, suspension, steering and driveline. **Update each wheel's spin and tyre-slip states (per driven axle: both wheels, differential and engine) with a linearly implicit Euler step**, and treat dry friction with stick/slip. Use transient slip with low-speed damping as the tyre formulation from stage 2. No RK4 at run time. Fallback if the accuracy test fails: dt = 1/1920 s (§5). |
| Contact | Penalty (compliant) contact everywhere: the tyre's vertical stiffness and the bump stop are real springs. **No constraint solver** as long as suspension kinematics stay algebraic (§7). |
| Determinism | Double precision; disable floating-point contraction (FMA fusing) explicitly on every compiler; pin the compiler and C runtime; check the FPU control word; hash-compare states in tests (§8). |

---

## 2. Inputs used for the estimates

### 2.1 Values

"Nominal" is the value used in the headline numbers; "range" is the spread used for worst cases. Where a value comes from the registered sources it is cited; otherwise it is an engineering-judgement ESTIMATE for a car of this size and type and needs to be replaced once the responsible engineer has a sourced value.

| Symbol | Meaning | Nominal | Range | Tag | Source / basis |
|---|---|---|---|---|---|
| m | total mass incl. driver | 1122.6 kg | — | ASSUMED (car at minimum weight) | RR-001 3.13.1 |
| — | static weight split F/R | 52/48 | — | VERIFIED for the road car; ASSUMED for the Cup car | RR-005 |
| L | wheelbase | 2.310 m | — | VERIFIED (limit) | RR-001 |
| a, b | CG to front / rear axle | 1.109 / 1.201 m | — | ESTIMATED from 52/48 | derived |
| I_z | yaw inertia | 1500 kg·m² | 1300–1700 | ESTIMATED | G-02 |
| m_u | unsprung mass per corner | 35 kg | 28–45 | ESTIMATED | G-02, G-10 |
| m_s | sprung mass per front corner | 257 kg | — | ESTIMATED: m·0.52/2 − m_u | derived |
| k_s | front / rear spring | 87 563 / 52 538 N/m | — | PUBLISHED-INCOMPLETE (unit lbf/in assumed) | RR-002 p.43 |
| MR | motion ratio (wheel → spring) | 0.75 | 0.6–0.9 | UNKNOWN | G-04 |
| k_w | wheel rate = k_s·MR² | 49 kN/m (front) | 32–71 kN/m | ESTIMATED | derived |
| k_bs | bump-stop wheel rate, fully engaged | 500 kN/m | — | ESTIMATED (upper bound) | G-04 |
| c_w | damper coefficient at the wheel | 3000 N·s/m | 1500–10 000 | ESTIMATED | G-04 |
| k_t | tyre vertical stiffness | 230 kN/m | 180–300 | ESTIMATED | G-10 |
| R_e | effective rolling radius | 0.30 m | 0.29–0.305 | ASSUMED (61 cm diameter tyre) | RR-003 |
| I_w | wheel + tyre + hub + disc spin inertia | 1.0 kg·m² | 0.8–1.3 | ESTIMATED | G-10 |
| C_κ | longitudinal slip stiffness, per unit slip | 100 kN | 60–150 | ESTIMATED | G-01 |
| C_α | cornering stiffness per tyre | 60 kN/rad | 40–90 | ESTIMATED | G-01 |
| σ_κ | longitudinal relaxation length | 0.15 m | 0.05–0.30 | ESTIMATED | G-10 |
| σ_α | lateral relaxation length | 0.30 m | 0.2–0.5 | ESTIMATED | G-10 |
| c_x, d_x | tyre carcass longitudinal stiffness / damping (deflection form) | 500 kN/m / 800 N·s/m | 300–800 kN/m / 300–1500 N·s/m | ESTIMATED | G-10 |
| J_e | engine + flywheel + clutch inertia | 0.12 kg·m² | 0.08–0.20 | ESTIMATED | G-06 |
| i_1, i_6 | overall ratio 1st / 6th | 8.287 / 3.455 | — | ASSUMED | RR-002 |
| k_hs | half-shaft torsional stiffness, each | 10 kN·m/rad | 5–20 | ESTIMATED | — (no gap id yet) |
| J_sw | steering wheel + column inertia | 0.04 kg·m² | 0.03–0.06 | ESTIMATED | — |
| k_tb | EPS torsion-bar stiffness | 150 N·m/rad | 100–200 | ESTIMATED; whether a torsion bar is in the Cup rack is UNKNOWN | RR-001 3.12.13f (rack "as supplied") |
| J_kp, k_kp | road-wheel inertia about the kingpin / steering compliance at the kingpin | 1.0 kg·m² / 20 kN·m/rad | 0.5–1.5 / 5–30 k | ESTIMATED | — |
| T_b, T_cl, T_lsd | max brake torque per front wheel / clutch capacity / LSD locking torque | 2000 / 400 / 300 N·m | — | ESTIMATED | G-03, G-05, G-06 |
| V_max | top speed | ≈ 57 m/s (205 km/h) | — | ESTIMATED | — |
| — | tyre speed rating | 66.7 m/s (240 km/h) | — | VERIFIED | RR-004 |

### 2.2 What would change the conclusions
The answers in §1 are robust to the ranges above except in three places, which the responsible engineers should pin down first: **I_w** and **C_κ** (set v_crit and the wheel–tyre frequency), **σ_κ** (sets the high-speed limit of the explicit transient-slip update), and the **carcass damping/stiffness ratio d_x/c_x** if the tyre engineer chooses a carcass-deflection formulation (§4.4).

### 2.3 How the numbers were produced
A short Python/NumPy script computed every eigenvalue below from the formulas shown, and checked the semi-implicit Euler stability by the spectral radius of the actual one-step update matrix (not only by the rule of thumb). The script is outside the repo (this task writes one file only); a copy is in the sessions' shared notes folder as `stiffness_map.py`. Proposal: `python-developer` adds it under `tools/` and makes it read the parameter database, so the map is regenerated whenever parameters change.

---

## 3. Stability and accuracy of semi-implicit Euler: the three rules

Semi-implicit (symplectic) Euler, per PHYSICS_MODEL §2.2: `v_{k+1} = v_k + h·a(x_k, v_k)`, then `x_{k+1} = x_k + h·v_{k+1}` (h = dt).

**Rule 1: undamped spring-mass** (`ẍ + ω²x = 0`). Stable for **ω·h < 2**. At dt = 1/960 s that is ω < 1920 rad/s (306 Hz). The amplitude stays bounded (the method conserves a slightly modified energy) and the frequency error is about (ωh)²/24, so ≥ 20 steps per period (ωh ≤ 0.3) gives a period error below 0.4 %.

**Rule 2: damped spring-mass** (`ẍ + 2ζωẋ + ω²x = 0`). The one-step matrix has determinant 1 − 2ζωh and trace 2 − (ωh)² − 2ζωh; the Jury conditions give
```
(ω·h)² + 4·ζ·(ω·h) < 4        and        2·ζ·ω·h < 2
```
Damping *uses up* stability margin, because the damping force depends on the velocity, which the method treats explicitly.

**Rule 3: first-order decay** (`ẏ = −y/τ`, e.g. a mass on a damper only, or a wheel's spin relaxing to free rolling). Here semi-implicit Euler **is** explicit Euler: the force depends only on the velocity being updated, so there is no "use the new velocity" benefit. Stable for **h < 2τ**, free of sign-alternating ringing for **h < τ**, accurate (≤ 2 % error per step) for h ≲ 0.2·τ.

The symplectic advantage therefore helps only **position-dependent** forces (springs). Every mode in this car that is governed by a **velocity-dependent** force (tyre slip, dampers, friction) behaves as under explicit Euler. That is why the wheel-spin mode, not the stiffest spring, sets the numerical design.

---

## 4. Stiffness map

### 4.1 Overview table (dt = 1/960 s, h = 1.042 ms)

| # | Mode | Formula | Nominal | Range of estimates | ω·h or h/τ | Verdict at 1/960 s |
|---|---|---|---|---|---|---|
| 1 | Ride (sprung mass) | ω = √(k_ride/m_s), k_ride = k_w·k_t/(k_w+k_t) | 12.6 rad/s (2.0 Hz) front, 10.6 rad/s (1.7 Hz) rear | 10–18 rad/s | ≤ 0.02 | stable, accurate |
| 2 | Wheel hop (unsprung) | ω = √((k_w+k_t)/m_u) | 89 rad/s (14 Hz); coupled 2-DOF: 85 rad/s | 68–164 rad/s | ≤ 0.17 | stable, accurate |
| 2b | Wheel hop on bump stop | ω = √((k_bs+k_t)/m_u) | 171 rad/s (27 Hz) | — | 0.18 | stable |
| 2c | Unsprung mass on its damper (first-order part) | τ = m_u/c_w | 9.3 ms | 2.8–19 ms | 0.06–0.37 | stable; combined test with Rule 2 passes (spectral radius < 1 for all four quarter-car cases) |
| 3 | Wheel spin, steady-state slip | τ_κ = I_w·\|V\| / (C_κ·R_e²) | 3.3 ms at 30 m/s | — | h/τ_κ = 2 at v_crit | **unstable below v_crit = h·C_κ·R_e²/(2·I_w) = 4.7 m/s** (range 2.2–8.8 m/s) |
| 4 | Wheel spin + transient longitudinal slip | ω₀ = √(R_e²·C_κ/(I_w·σ_κ)); fast pole ≈ −\|V\|/σ_κ | ω₀ = 245 rad/s (39 Hz) | ω₀ 173–424 rad/s; worst ω₀h = 0.61 | ω₀h ≤ 0.61 | stable at all V up to 87 m/s (worst case); **undamped at V = 0** |
| 4b | Carcass-deflection form at/after the force peak | τ_min = d_x/c_x | 1.6 ms | 0.38–5 ms | 0.21–2.8 | stable for the nominal; **unstable for a stiff, lightly damped carcass** |
| 5 | Lateral transient slip | τ = σ_α/\|V\| | 5.3 ms at 57 m/s | 3.5–8.8 ms | ≤ 0.30 | stable for V < 2σ_α/h = 384–960 m/s |
| 5b | Body lateral / yaw without relaxation | τ_y = m·V/(4C_α); τ_r = I_z·V/(2C_α(a²+b²)) | — | — | — | unstable only below ≈ 0.11 m/s (covered by the low-speed treatment, §6) |
| 6 | Steering wheel on EPS torsion bar | ω = √(k_tb/J_sw) | 61 rad/s (9.7 Hz) | — | 0.06 | stable |
| 6b | Road wheel about kingpin on steering compliance | ω = √(k_kp/J_kp) | 141 rad/s (22 Hz) | up to 245 rad/s | ≤ 0.26 | stable |
| 6c | Rack modelled as a free 3 kg mass between two 5 MN/m tie rods | ω = √(2k_tr/m_rack) | 1826 rad/s (291 Hz) | — | 1.90 | **at the limit: don't model it this way** |
| 7 | Driveline torsion, engine against wheels (free–free upper bound) | ω = √(2k_hs·(1/(J_e·i²) + 1/(2I_w))) | 111 rad/s (18 Hz) in 1st, 155 rad/s (25 Hz) in 6th | 76–249 rad/s | ≤ 0.26 | stable |
| 7b | Driveline "shuffle" with the wheels held by the tyres | ω ≈ √(2k_hs/(J_e·i²)) | 49 rad/s (7.8 Hz) in 1st | — | 0.05 | stable |
| 7c | Clutch disc 0.005 kg·m² as its own inertia on a 5 kN·m/rad shaft | ω = √(k/J) | 1000 rad/s | — | 1.04 | stable but inaccurate; **lump it** |
| 8 | Dry friction smoothed as T = T_max·tanh(Δω/ω_reg) | τ = J·ω_reg/T_max | — | — | — | needs ω_reg > h·T_max/(2J): brake 1.0, clutch 1.7, LSD 0.3 rad/s; **use stick/slip instead** |
| 9 | Rigid body (roll, pitch, yaw rate) | from §4.1 rows 1, 5b | ≤ 20 rad/s | — | ≤ 0.02 | stable |
| 10 | Penalty contact for a barrier (5 cm penetration at 30 m/s) | k = m·V²/δ², ω = √(k/m) | 600 rad/s | — | 0.62 | stable (barriers are out of scope for now) |

Spread of time scales: from ~1 ms (tyre/wheel at high speed) to ~1 s (ride, yaw): a stiffness ratio of about 10³, all of it concentrated in the per-wheel tyre and spin states.

### 4.2 Wheel spin with steady-state slip (the stiff one)
Wheel equation `I_w·dΩ/dt = T_drive − T_brake − R_e·F_x`, slip `κ = (Ω·R_e − V)/|V|` (ISO, + = driving, PHYSICS_MODEL §1.4), linear tyre `F_x = C_κ·κ`:
```
dΩ/dt = −(R_e²·C_κ / (I_w·|V|))·Ω + …     ⇒   τ_κ = I_w·|V| / (C_κ·R_e²)
explicit (= semi-implicit) stable for h < 2·τ_κ   ⇔   |V| > v_crit = h·C_κ·R_e² / (2·I_w)
```
Results at dt = 1/960 s:

| Case | I_w (kg·m²) | C_κ (kN) | v_crit (m/s) | Rings (h > τ) below | Accurate (h < 0.2τ) above |
|---|---|---|---|---|---|
| nominal free wheel | 1.0 | 100 | 4.7 | 9.4 | 47 |
| light wheel, stiff tyre | 0.8 | 150 | 8.8 | 17.6 | 88 |
| heavy wheel, soft tyre | 1.3 | 60 | 2.2 | 4.3 | 22 |
| driven wheel, clutch open | 1.15 | 100 | 4.1 | 8.2 | 41 |
| driven wheel, 1st gear, rigid driveline (½·J_e·i₁² added) | 5.1 | 100 | 0.9 | 1.8 | 9 |

So with steady-state slip the free (front) wheels at 1/960 s are **unstable in the pit lane** and **inaccurate in slow corners**. Halving dt halves v_crit; no dt removes it, because τ_κ → 0 as V → 0. The same holds for the **differential mode** of the driven axle: the difference Ω_L − Ω_R sees only the wheel inertias (the engine is not involved), so a rigid driveline does not help it.

### 4.3 Wheel spin with transient slip (relaxation length)
Single-contact-point transient model (Pacejka 2012, single-contact-point transient models; Bernard & Clover 1995), linear form:
```
σ_κ·dκ'/dt + |V|·κ' = Ω·R_e − V          F_x = C_κ·κ'           I_w·dΩ/dt = T − R_e·C_κ·κ'
⇒  σ_κ·κ̈' + |V|·κ̇' + (R_e²·C_κ/I_w)·κ' = …     ω₀ = √(R_e²·C_κ/(I_w·σ_κ)),   2ζω₀ = |V|/σ_κ
```
- **At V = 0 it is a pure oscillator**: no singularity, ω₀ = 245 rad/s nominal (39 Hz), 173–424 rad/s over the ranges. Semi-implicit Euler keeps it bounded (ω₀h ≤ 0.61 < 2) **but only if Ω is updated first and κ' then uses the new Ω**. The plain explicit order (both from step k) is unstable at V = 0 for every case computed. The spectral radius at V = 0 is exactly 1: the oscillation never decays. Real tyres have carcass damping; the model needs it too (§6.2).
- **At high speed** the mode becomes over-damped with a fast pole near −|V|/σ_κ. With the Rule 2 condition, semi-implicit Euler stays stable for all V ≤ 120 m/s when σ_κ ≥ 0.10 m, and up to 91 m/s (σ_κ = 0.05 m) or 87 m/s (σ_κ = 0.05 m with the light/stiff wheel). That is ≥ 1.3× the tyre's 66.7 m/s speed rating and ≥ 1.5× the estimated top speed. Enough, but not by much at the short end of σ_κ.
- **Pitfall.** Some formulations define the relaxation length as σ = (local slope of F(κ))/c_x. Near the force peak the slope → 0, so σ → 0 and |V|/σ → ∞: the update goes unstable exactly at the limit of grip. Either use a constant σ (with a documented floor) or update the slip state implicitly (§5).

### 4.4 Carcass-deflection formulation (alternative transient model)
In a carcass-spring formulation (e.g. Rill's first-order tyre dynamics, TMeasy) the state is the contact-point deflection u with `F = c_x·u + d_x·u̇`. The local time constant is `τ = d_x/c_x + σ/|V|` (σ = slope/c_x). It no longer goes singular at V = 0 (τ → ∞), but at and beyond the force peak τ → d_x/c_x: 5 ms, 1.6 ms or **0.38 ms** for the three combinations estimated. The last one (stiff carcass, low damping) is **unstable** at 1/960 s. If the tyre engineer chooses this formulation, its state needs the implicit update recommended in §5.

### 4.5 Steering
A lumped model (steering-wheel inertia on the EPS torsion bar, road wheels about the kingpin on a steering compliance) is comfortably inside the limit (ωh ≤ 0.26). A rack modelled as a **free small mass between two stiff tie rods** sits at ωh ≈ 1.9: stable only just, and 100 % inaccurate. Recommendation for `brake-steering-engineer`: rack, pinion and EPS motor reflected into one inertia; tie-rod compliance in series with the kingpin, not around a free rack mass. A dynamic steering model with tyre aligning torque and lateral relaxation can show **shimmy** (Pacejka 2012, wheel-shimmy theory); that would be a physical mode, not a numerical one, and the sweep in §9.3 distinguishes the two by checking that the frequency does not change with dt.

### 4.6 Drivetrain
With estimated half-shaft stiffness, all torsion modes sit at 11–40 Hz (ωh ≤ 0.26). Shuffle (engine against the car, with the tyres holding the wheels) is near 8 Hz in 1st. Small inertias between stiff shafts (clutch disc, gearbox input shaft, differential spider gears) must be **lumped** with their neighbour: on their own they reach ωh ≈ 1. Recommendation for `powertrain-engineer`: a rigid driveline when the clutch is locked is enough for stage 2; half-shaft compliance only if shuffle or shift shock is a validation target (it is cheap and stable if added).

### 4.7 Dry friction (brakes, clutch, limited-slip clutch packs)
Coulomb friction is a discontinuous torque `−T_max·sign(Δω)`. Smoothing it to `−T_max·tanh(Δω/ω_reg)` creates a first-order mode with `τ = J·ω_reg/T_max`. For stability it needs ω_reg > h·T_max/(2J): **1.0 rad/s** for a front brake at full pressure, **1.7 rad/s** for the clutch, **0.3 rad/s** for the LSD. That ramp lets the car creep on a hill with the brakes on (KL-003) and blurs lock-up. Use a **stick/slip treatment** instead (Karnopp 1985): each step, compute the torque that would stop the relative motion within the step; if it is within the static capacity, the pair sticks (relative speed set to 0, friction torque equals the needed torque); otherwise it slips at ±T_max. This is a local implicit step, exact for the stop event, stable for any dt.

### 4.8 Other subsystems
- **Engine speed**: J_e = 0.12 kg·m² with torque slope ∂T/∂ω_e of order 0.1 N·m·s/rad, τ ≈ 1 s: not stiff. The rev limiter is an event (fuel cut), not a stiffness.
- **Aerodynamics**: forces ∝ V², slope 2F/V gives τ of seconds: not stiff.
- **Rigid-body rotation**: body rates are a few rad/s, so rotation per step is ≤ 0.005 rad and the exponential-map quaternion update (PHYSICS_MODEL §2.2) is far inside its accuracy range.
- **Suspension dampers**: real Penske curves are digressive (steep at low velocity). The **steepest slope** of the damper curve, not the average coefficient, sets τ = m_u/c_max; at c_max = 10 000 N·s/m it is 2.8 ms (h/τ = 0.37): still fine.

---

## 5. Is dt = 1/960 s enough? Options and recommendation

### 5.1 Verdict
- **For every spring–mass mode: yes.** The largest ωh is about 0.26 (driveline, kingpin steer), 0.18 on bump stops: 7× inside the limit and ≥ 24 steps per period. dt is set by accuracy, not stability, for these modes, and T-NUM-2 decides it.
- **For wheel spin with steady-state slip: no** (v_crit 2–9 m/s, inaccurate below 20–90 m/s).
- **For wheel spin with transient slip: yes, marginally at short σ_κ,** and the standstill case needs damping.
- **For smoothed dry friction: no**; use stick/slip.

### 5.2 Options

| Option | What it is | Effect on the stiff modes | Cost | Risks / trade-offs |
|---|---|---|---|---|
| A. Smaller dt (1/1920, 1/3840) | Same method, more steps | v_crit and the friction ramp width halve per halving; never zero | ×2 per halving for the **whole** model | Doesn't fix the root cause (τ_κ → 0 at V → 0). N stays an integer at 120 Hz (16, 32). Simple; good as a fallback. |
| B. Sub-cycle the wheel and tyre states k times per body step | Body, suspension at h; wheel spin + slip states at h/k with body velocity frozen | v_crit / k | k tyre evaluations per step (the tyre is the expensive part) | Coupling error between body and wheels is first order in h anyway; more code paths; still no fix at V → 0. |
| C. **Linearly implicit (local backward-Euler) update of the per-wheel block** | For each wheel (or each driven axle): states s = (Ω, κ' or u), Jacobian J = ∂f/∂s from the tyre's analytic slope; `s_{k+1} = s_k + h·(I − h·J)⁻¹·f(s_k)`; everything outside the block (body velocity, F_z) taken from step k | Unconditionally stable for the stable (positive-slope) part of the tyre; exact steady state; the peak-slope pitfall of §4.3 disappears | One tyre evaluation + its slope (analytic for Magic Formula; else one extra evaluation); a 2×2 solve per free wheel, ≤ 5×5 per driven axle (Ω_L, Ω_R, ω_e, κ'_L, κ'_R) with fixed-order elimination | Adds numerical damping to the fast tyre modes (they are physically heavily damped anyway). Still first order. Past the force peak J has a positive eigenvalue (the physical lock-up/spin-up instability): the solve must not divide by a near-zero pivot; clamp as specified in §5.4. More code than A. |
| D. RK4 for the wheel/tyre subsystem | 4 stages | Real-axis stability limit h·\|λ\| < 2.79 instead of 2: only 1.4× better | 4 tyre evaluations per step | Worst of both: 4× cost, singularity remains, false confidence across discontinuities (stick/slip, gear change). Keep RK4 as a test reference only (ADR-015 unchanged on this). |

### 5.3 Recommendation
**Option C together with the transient-slip tyre formulation (§6), at dt = 1/960 s.**

1. Body (v_E, ω_B, q_EB), suspension, steering, driveline torsion if any: semi-implicit Euler as in ADR-015.
2. Per free wheel (front): a 2-state block (Ω, κ'_x) updated linearly implicitly. Lateral slip state α' (τ = σ_α/|V| ≥ 3.5 ms) may stay explicit, but it is cheap to include in the same block, which removes the σ-floor question entirely. Proposed: include it.
3. Per driven axle (rear): block (Ω_L, Ω_R, κ'_L, κ'_R, plus ω_e when the clutch is locked and the driveline is rigid), so that the differential mode and the engine coupling are implicit together. The LSD locking torque and the clutch are dry friction: stick/slip (§4.7) applied around the block solve.
4. Brakes: stick/slip on each wheel (fixes KL-003).

Why C rather than A: it removes the stiffness at its source for about the price of one extra small solve per wheel, so dt is decided by accuracy (T-NUM-2) and not by the tyre's worst-case parameters, which are UNKNOWN for this car. A stays the fallback: **if T-NUM-2 shows the error at 1/960 s is above tolerance, go to 1/1920 s (N = 16 at 120 Hz)**; the step budget at 1/1920 s is ≈ 0.13 ms per substep for a quarter of one core.

Why not plain semi-implicit with transient slip and no implicit block: §4.3 shows it would work for nominal values, but with only 1.3–1.5× margin at short σ_κ, the peak-slope trap, and the carcass-deflection case failing outright. C makes the result independent of which formulation the tyre engineer chooses.

### 5.4 Specification sketch for the block update (for cpp-developer, after the tyre model is chosen)
```
for each block b (wheel or driven axle), using state k and inputs held for the tick:
    f  = rhs_b(s_k; V_k, F_z,k, T_drive,k, T_brake → handled by stick/slip)   // one tyre evaluation
    J  = d rhs_b / d s_b at s_k                                              // analytic slope
    A  = I − h·J
    if min pivot of A < ε_pivot (post-peak, A nearly singular): use J' = J with its positive
         slope terms set to 0 (i.e. explicit for the unstable part), and log a counter
    Δs = solve(A, h·f)                                                       // fixed-order elimination
    s_{k+1} = s_k + Δs
    apply stick/slip projections (brake, clutch, LSD) on the new speeds
```
- The body force uses the tyre force at step k (`F_x(s_k)`), as the update order in PHYSICS_MODEL §4 requires. A consistent alternative is to feed `F_x(s_{k+1})` (linearised) to the body; it is more accurate but couples the block to the body. Decision deferred to T-NUM-2 (both are first order).
- ε_pivot and the counter go into telemetry; a run in which the counter is non-zero away from deliberate lock-ups is a test failure.

---

## 6. Low-speed handling

### 6.1 The singularity
Slip ratio κ = (ΩR_e − V)/|V| and slip angle α = atan(V_y/|V_x|) divide by the speed. At V → 0: (a) a tiny velocity gives a large slip, hence a full tyre force in a random direction: jitter, creep, a car that slides off a parked position; (b) the time constants τ_κ, τ_y, τ_r of §4 go to zero: numerical instability (KL-001, KL-002). Both are artefacts of the **steady-state** slip definition, which assumes the tyre has rolled far enough for the contact patch to settle; at a standstill it hasn't.

### 6.2 Standard fixes

| Fix | Idea | Pros | Cons | References |
|---|---|---|---|---|
| a. **Transient slip (relaxation length)** | Slip becomes a state with `σ·dκ'/dt + \|V\|·κ' = V_slip`; the force follows the deflection the tyre has built up | Physical (it models the carcass winding up); no division by V; force is bounded and smooth at V = 0; gives realistic tyre lag at speed | Undamped at V = 0 (§4.3); needs σ values (ESTIMATED here, G-10) | Pacejka 2012 (transient single-contact-point models); Bernard & Clover 1995; Guiggiani 2018 |
| b. **Low-speed damping added to (a)** | Extra damping term on the deflection state, faded in below a speed v_low and out above it | Removes the standstill oscillation; standard in Magic Formula implementations | One more parameter (damping, v_low); must be documented as a low-speed correction, not tuned to hide other errors | Pacejka 2012 (low-speed damping in the transient model); MF-Tyre/MF-Swift documentation (low-speed parameters) — to verify |
| c. Carcass-deflection model | Contact point on a spring–damper; force from deflection; slip velocity corrected by deflection rate | Physical; handles standstill holding (static friction) naturally | Stiff at the peak (§4.4); needs c_x, d_x | Rill 2006, 2011 (TMeasy first-order dynamics) |
| d. "Damped slip" denominator floor | κ = V_slip / max(\|V\|, v_ε) | Trivial | Changes the force law below v_ε, a hidden tuning constant (§26); still stiff just above v_ε; a parked car still creeps | widely used in games; not recommended |
| e. Blend to a static-friction model near zero | Below v_blend, replace slip-based force by a stick/slip contact (spring–damper anchored where the tyre stopped) | Holds the car on a slope exactly | Switching logic; anchoring must be reset on slip | Karnopp 1985 (stick/slip); also how (c) behaves |

### 6.3 Recommendation
**(a) + (b)**, longitudinal and lateral, from the stage in which wheel spin is first integrated (stage 2), not from stage 3 as PHYSICS_MODEL §3.1 currently lists tyre transients. Combined with the implicit block of §5.3, the standstill case is stable for any σ and the damping term only controls how fast the 28–68 Hz tyre–wheel oscillation dies out (target: critically damped below v_low; the value of v_low (order 1–3 m/s) and of the damping are for `tyre-engineer` to source, not for this document). Holding the car on a slope with the brakes on is then the brake stick/slip (§4.7) plus the tyre's deflection spring, which together act like (e) without a separate mode switch. Fix (d) is rejected because it is a tuning constant that changes physics (CLAUDE.md non-negotiables).

---

## 7. Contact

### 7.1 Tyre–road contact
- **Vertical**: the tyre is a unilateral spring–damper, `F_z = max(0, k_t·δ + c_t·δ̇)` with δ the radial penetration of the undeformed tyre into the road surface at the contact point. This is a penalty formulation, but here the "penalty stiffness" is **physical** (k_t is the real tyre vertical stiffness), so it is the right model, not an approximation of a rigid contact. Clipping at zero lets the wheel leave the ground (kerbs, crests). The clip is a discontinuity in slope; it reduces the convergence order locally (expected, see §9.1).
- **Road sampling**: one road query per wheel per substep (PHYSICS_MODEL §4 step 1). At 57 m/s the car moves 5.9 cm per substep, so road features shorter than about 12 cm are under-sampled, and a single contact point feels sharp edges that a real tyre envelops over its ~0.1–0.15 m contact patch. For kerbs and bumps, filter the road profile over the contact length or use an enveloping model (Pacejka 2012, tyre response to short road unevenness). This is an input-modelling issue for `tyre-engineer` and the track work (DB §11 step 6), not an integrator issue.
- **Tangential**: the tyre model's force (with §6 low-speed treatment). No separate friction-cone constraint.

### 7.2 Bump stops and rebound limits
Bump stops on the Cup car are compliant elastomer parts (data UNKNOWN, G-04): a stiffening nonlinear spring, which is physical penalty contact again. Estimated worst case ωh = 0.18 (row 2b). Requirements: force continuous at first touch (no step), stiffness slope bounded so that ωh < 0.5 at the deepest compression reached in the sweep (§9.3); a **hard end-stop** (full droop, metal-to-metal) is modelled as a stiff penalty spring with damping and tested for the drop test (§9.3), not as a velocity reset.

### 7.3 Is a constraint solver needed?
**No, under one condition: the suspension kinematics stay algebraic** (wheel position, camber, toe as functions of one travel coordinate per corner, from tables or closed-form geometry, MASTER_PROMPT stage 4). Then every contact is a force law and the whole model is an ODE: semi-implicit Euler with penalties is consistent, deterministic and cheap.

A constraint solver (Lagrange multipliers, sequential impulses, Catto 2005) would be needed only if the wishbones, uprights and links were simulated as separate rigid bodies joined by joints, or for rigid car-to-wall/car-to-car collisions. Both are outside the brief (one car; Jolt is not used for the car, CLAUDE.md). For car-to-barrier contact, if ever needed, a penalty spring of order 4×10⁸ N/m (5 cm penetration at 30 m/s) gives ωh ≈ 0.6, which is still stable at 1/960 s. Recommendation recorded under §11.

---

## 8. Determinism and floating point

PHYSICS_MODEL §2.6 and ADR-015 already require: no wall-clock time, seeded randomness, fixed iteration order, no threads in a step, MSVC `/fp:precise`, bit-identity only within one build (KL-007). Additions:

1. **Floating-point contraction (fused multiply-add) must be disabled explicitly.** An FMA computes a·b + c with one rounding instead of two, so the result changes depending on whether the compiler fuses. Defaults differ: GCC fuses by default (`-ffp-contract=fast` outside strict ISO modes), Clang fuses within one expression by default, MSVC has a separate `/fp:contract` switch (check the current Microsoft documentation for its default under `/fp:precise` in the pinned compiler version). Proposal: `-ffp-contract=off` on GCC/Clang, and MSVC `/fp:precise` without `/fp:contract`, with the flags printed into the test report header.
2. **Pin the compiler and the C runtime version.** `sin`, `cos`, `exp`, `pow`, `atan2`, `tanh` (Magic Formula uses `atan` and `sin`) come from the runtime library and are not required to be correctly rounded, so they can differ between library versions and platforms. Within one build they are deterministic. Cross-platform bit-identity would need the library's own implementations of these functions; not required now (KL-007 stays).
3. **Check the floating-point control state at step entry** (rounding mode to nearest, flush-to-zero / denormals-are-zero off, x64 SSE2, no x87). A host process or a driver can change it; a debug assertion catches that. Rationale: denormals and FTZ change results of near-zero quantities, exactly the low-speed region of §6.
4. **Release and Debug builds**: with contraction off and `/fp:precise` they should produce identical results; test it (T-NUM-4c) rather than assume it.
5. **Precision budget (double)**:
   - Position at 2 km from the origin: double spacing 2.3×10⁻¹³ m (float32: 1.2×10⁻⁴ m, display only, KL-009).
   - Slip velocity V_slip = ΩR_e − V subtracts two numbers of ~50 m/s to get ~0.01 m/s: the relative rounding error is ~10⁻¹⁶·50/0.01 ≈ 5×10⁻¹³ in double, ~5×10⁻⁴ in float32. **The tyre path must stay in double.**
   - Wheel rotation angle grows by ~190 rad/s at top speed (≈ 7×10⁵ rad per hour): keep it wrapped to (−π, π] each step so the angle used for rendering, or any later angle-dependent effect, keeps full resolution.
   - Time: `step_count` (int64) as already specified; 24 h is 8.3×10⁷ steps.
6. **No order-dependent containers in the step** (`std::unordered_map` iteration, pointer-address sorting) and no uninitialised memory; both give run-to-run differences that look like "physics noise".
7. **Snapshots / save states** must contain the complete state, including tyre slip states, stick/slip flags, the RNG state and the implicit-block counters; T-NUM-4b checks that a resumed run is bit-identical.

---

## 9. Numerical test plan

IDs continue PHYSICS_MODEL §5; existing tests are refined, new ones added. Pass thresholds marked *(proposed)* need director approval and are recorded in TEST_RESULTS.md with the build flags. All runs headless, telemetry at the **substep** rate (960 Hz, not the 120 Hz snapshot rate, which would alias the 28–68 Hz tyre–wheel mode and the 11–27 Hz wheel hop).

### 9.1 Convergence and order (T-NUM-2, refined)
- **Scenarios**: (a) smooth: 25 m/s, step steer 2° at the wheels, 5 s, flat road, no gear change, no lock-up; (b) straight braking from 40 m/s to 10 m/s without lock-up; (c) a full lap with shifts, kerbs and a lock-up (non-smooth, informational).
- **Method**: run at dt ∈ {1/480, 1/960, 1/1920, 1/3840, 1/7680} s; reference = 1/15 360 s. Errors on yaw rate, speed, lateral position, wheel speeds, tyre forces, as RMS over the run and the final value. Observed order `p = log₂(e(h)/e(h/2))`.
- **Pass** *(proposed)*: for (a) and (b), p ∈ [0.8, 1.2] for the three smallest steps (first-order method); at dt = 1/960 s: yaw-rate RMS error ≤ 1 % of its peak, speed error ≤ 0.1 %, lateral position after 5 s ≤ 2 cm, stopping distance ≤ 0.1 %. For (c), only the error at 1/960 s is judged (non-smooth events lower the observed order; that is expected, not a failure): lap time within 1 ms of the reference.
- **Result is written to ADR-013** (dt confirmed or moved to 1/1920 s).

### 9.2 Energy checks
- **T-NUM-3 (refined)**, undamped spring–mass at ωh ∈ {0.1, 0.5, 1.0, 1.9} for 10⁶ steps: no secular drift (relative change of the energy averaged per period < 10⁻⁹ per period) and bounded oscillation of the energy (relative amplitude ≤ ωh). At ωh = 2.05: growth detected (proves the test can fail).
- **T-NUM-6, energy bookkeeping of the full car** (new): with all power flows logged per substep, `Δ(kinetic + potential + rotational) = W_engine − (tyre slip losses Σ F·V_slip + brake losses Σ T_b·Ω + damper losses Σ c·ẋ² + aero drag work + rolling resistance work)`. **Pass** *(proposed)*: residual ≤ 0.5 % of the total energy throughput over a lap, and the residual shrinks ∝ dt (it is integration error, so it must converge; if it does not, a force is missing or doubled).
- **T-NUM-7, passivity** (new): car dropped 0.3 m onto a flat road, engine off, brakes off, then left: total mechanical energy never rises above its initial value by more than 10⁻⁶ of it, and it settles to static equilibrium with wheel loads within 0.1 % of the static analytic values (links to DB §6 "static equilibrium").

### 9.3 Stability sweeps (T-NUM-8, new)
- **Grid**: dt ∈ {1/480, 1/960, 1/1920}; speed V ∈ {0, 0.05, 0.1, 0.5, 1, 2, 5, 10, 20, 40, 57, 67} m/s; parameter corners = the min/max of every ESTIMATED range in §2.1 (later: of the database uncertainties), one at a time and the worst-case combinations of I_w, C_κ, σ_κ, m_u, k_t.
- **Events at each point**: coast; full throttle in 1st from that speed; full brake to lock-up and release; 5° steering step; a 50 mm kerb strike on one side; full bump-stop compression; full droop (drop test from 0.3 m).
- **Pass**: no NaN/Inf; states bounded; no oscillation in Ω, κ', α', suspension travel or steering whose frequency **changes with dt** (a numerical mode) with amplitude above 1 % of the signal range (checked by the share of spectral energy above 200 Hz at 1/960 s and above 400 Hz at 1/1920 s); implicit-block pivot counter = 0 except during deliberate lock-up/wheelspin. dt = 1/480 s is informational (it shows the margin); dt = 1/960 s must pass all.

### 9.4 Low-speed and standstill (T-NUM-9, new)
- Parked on flat road, 60 s: |position drift| < 1 mm, |Ω| < 10⁻³ rad/s, no oscillation above 1 Hz after the first 2 s.
- Parked on a 10 % grade with the brakes on: creep < 1 mm per minute. Brakes released: acceleration matches g·sinθ minus rolling resistance within 2 % after 1 s.
- Braking to a stop: no backward motion after the stop; the stop time and distance converge with dt as in §9.1.
- Launch from rest in 1st: no wheel-speed oscillation at the step frequency; the 0–10 m/s time converges with dt.
- Slow manoeuvre at 0.5–2 m/s with full lock: yaw rate and path radius consistent with the kinematic (Ackermann) value within 5 % *(proposed)*.

### 9.5 Repeatability and determinism (T-NUM-4, refined)
- **4a** same binary, same inputs, run twice: per-tick hash of the full raw state identical for 10⁶ substeps.
- **4b** save the state at tick 5000, reload, continue: identical hashes to the uninterrupted run.
- **4c** Release vs Debug build of the same source and compiler: identical hashes (or a documented, explained difference).
- **4d** Godot-recorded run replayed headless: identical hashes (already in PHYSICS_MODEL §5).
- **4e** tick-rate invariance: 60 Hz × N=16 and 120 Hz × N=8 with a control sequence that changes only on 60 Hz boundaries: identical states at the common ticks.
- **4f** cross-compiler (MSVC vs Clang, when CI has both): differences within a documented tolerance (KL-007), e.g. lap-time difference < 1 ms *(proposed)*.

### 9.6 Unit-level analytic checks (T-NUM-1, T-NUM-5 and new)
- **T-NUM-10**: quarter-car free vibration: simulated ride and hop frequencies equal the 2-DOF eigenvalues of the same parameters within 0.5 % at 1/960 s.
- **T-NUM-11**: single wheel + transient tyre at fixed V: step drive torque; the simulated response matches the linear analytic solution of §4.3 (frequency, damping) within 1 % in the linear range.
- **T-NUM-12**: stick/slip brake: wheel at 10 rad/s, constant brake torque: stops at t = I_w·Ω₀/T_b exactly within one step, then stays at Ω = 0 with zero chatter.
- T-NUM-1 (free fall, a = F/m, torque-free spin with RK4 reference) and T-NUM-5 (quaternion norm) unchanged.

### 9.7 Performance budget (T-PERF-1, new)
Measure the cost of one substep. Target *(proposed)*: ≤ 0.25 ms per substep at 1/960 s (≤ 25 % of one core in real time), so that the fallback dt = 1/1920 s still fits.

---

## 10. Plain-language explanation (for the owner)

A simulator moves the car forward in tiny time steps: here 960 per second, each 1.04 milliseconds. In each step it works out all the forces, then nudges every speed and position a little. Doing it this way only works if nothing in the car changes noticeably faster than one step. If something does, the computer "overshoots": it pushes too far, then corrects too far the other way, and the numbers explode. That's numerical instability, and it has nothing to do with real physics.

So the first job was to list everything in the car that moves or changes quickly and estimate how fast it is:
- The body bouncing on its springs: about 2 times a second. Very slow.
- The wheel bouncing on the tyre (wheel hop): about 14 times a second. Slow.
- The steering and the driveshafts twisting: 10–40 times a second. Fine.
- **The wheel's spin speed being pulled back to the road speed by the tyre's grip.** A wheel is light, and the tyre grips very hard, so this happens in a few thousandths of a second. At low speed it gets even faster, because a tiny speed difference counts as a big slip when the car is barely moving. This is the one that matters.

The result: 960 steps per second is plenty for everything that bounces like a spring (the margin is about seven times). The wheel spin is the trouble: with the simplest tyre formula the wheels would go unstable below roughly 17 km/h, so the car would twitch in the pit lane. Running more steps per second only moves that speed lower; it never removes it.

The fix has two parts:
1. **Make the tyre behave like a real tyre at low speed.** A real tyre doesn't produce full force instantly. The rubber has to twist a little first, over a short rolling distance (the "relaxation length", roughly 10–30 cm). Modelling that twist removes the divide-by-speed problem at standstill. A little damping stops it ringing when the car is parked.
2. **Calculate the wheel spin a smarter way.** Instead of "push by the current force", each step asks "where will this wheel settle by the end of the step?" (an implicit step). It costs a tiny bit more maths per wheel but cannot overshoot. Brakes and the clutch get similar treatment, so a braked wheel can stop dead and stay stopped instead of shuddering.

Other conclusions: contact with the road and with the bump stops can simply be modelled as springs (they *are* springs), so no special collision solver is needed. And the simulator must give exactly the same answer every time for the same inputs, down to the last digit, so that tests and replays mean something. That needs some care with compiler settings, because computers can round the same sum in slightly different ways.

Finally, none of this is trusted until it is tested: run the same lap with smaller and smaller steps and check the answers converge, check energy adds up, sweep through speeds and extreme parameters looking for blow-ups, and check repeat runs are identical (§9).

---

## 11. Proposed decision changes (not applied; for the director)

1. **ADR-013 (dt)**: keep dt = 1/960 s as the baseline. Add: "Oscillatory modes estimated at ωh ≤ 0.26 (numerical_simulation.md §4), so dt is accuracy-limited; the stiff wheel/tyre states are handled by the integrator exception in ADR-015. Fallback if T-NUM-2 fails: dt = 1/1920 s (N = 16 at 120 Hz)."
2. **ADR-015 (integrator)**: amend to "semi-implicit Euler globally, with two specified exceptions: (a) the per-wheel / per-driven-axle block of wheel-spin and tyre-slip (or carcass-deflection) states is updated with a linearly implicit Euler step using the tyre's analytic slope; (b) dry friction (brakes, clutch, LSD clutch packs) uses a stick/slip (Karnopp-type) treatment, never a tanh/linear regularisation. RK4 remains a test reference only." Replace "the low-speed wheel-spin instability is handled in the tyre model, not by shrinking dt" with "… handled by transient slip with low-speed damping (tyre model) plus the implicit wheel block".
3. **PHYSICS_MODEL §3.1**: move "tyre transients (relaxation states)" from stage 3 to stage 2 (the stage that first integrates wheel spin), longitudinal and lateral.
4. **New ADR (contact)**: "All contacts (tyre vertical, bump stops, end-stops, any future barrier) are compliant force laws; no constraint solver. Suspension kinematics are algebraic in one travel coordinate per corner; linkages are not simulated as jointed rigid bodies."
5. **ADR-015 determinism bullet**: add "floating-point contraction disabled explicitly (GCC/Clang `-ffp-contract=off`; MSVC without `/fp:contract`); compiler and C-runtime version pinned; FP control state asserted at step entry; wheel angle wrapped to (−π, π]."
6. **Telemetry for validation**: headless validation runs log at the substep rate (960 Hz); the 120 Hz snapshot is for display. (Owner: software-architect, telemetry schema.)
7. **Steering and drivetrain modelling rules** (to the responsible engineers): lump small inertias between stiff elements (rack, clutch disc, input shaft, spider gears) with a neighbour; never a free small mass between two stiff springs.

Proposed KNOWN_LIMITATIONS changes (simulation-engineer owns the file; not edited in this task): KL-001 plan → "transient slip + low-speed damping (numerical_simulation.md §6.3)"; KL-002 add the computed v_crit range 2.2–8.8 m/s for steady-state slip and the reason it no longer applies with the implicit block; KL-003 plan → "stick/slip per §4.7"; new KL "Single-point tyre contact under-samples road features shorter than ~0.12 m at top speed (§7.1)".

---

## 12. Proposed register entries (for technical-researcher; not applied) *(Register ids assigned 2026-12-15 by technical-researcher; see `docs/RESEARCH_REGISTER.md`.)*

These are textbook and standard references cited from the author's knowledge. **They were not fetched or re-checked in this session** (no web access): bibliographic details, and in particular the chapter numbers in Pacejka 2012, must be verified before registration. None of them supplies a value for this car; they support methods only.

| Proposed id | Reference | Type | Used for |
|---|---|---|---|
| RR-027 | H. B. Pacejka, *Tire and Vehicle Dynamics*, 3rd ed., Butterworth-Heinemann, 2012 (ISBN 978-0-08-097016-5) | book, primary for method | transient single-contact-point models, relaxation length, low-speed damping, shimmy, short-wavelength road unevenness (§4.3, §4.5, §6, §7.1) |
| RR-036 | J. E. Bernard, C. L. Clover, "Tire Modeling for Low-Speed and High-Speed Calculations", SAE Technical Paper 950311, 1995 | paper | low-speed slip singularity and relaxation-based fix (§6) |
| RR-032 | G. Rill, "First Order Tire Dynamics", Proc. III European Conference on Computational Mechanics (ECCM), Lisbon, 2006 | conference paper | carcass-deflection first-order tyre dynamics (§4.4, §6.2c) |
| RR-031 | G. Rill, *Road Vehicle Dynamics: Fundamentals and Modeling*, CRC Press, 2011 | book | TMeasy, wheel and tyre dynamics (§4.4) |
| RR-037 | M. Guiggiani, *The Science of Vehicle Dynamics*, 2nd ed., Springer, 2018 | book | slip definitions, tyre transients (§6) |
| RR-038 | D. Karnopp, "Computer Simulation of Stick-Slip Friction in Mechanical Dynamic Systems", ASME J. Dynamic Systems, Measurement, and Control 107(1), 1985 | paper | stick/slip treatment of brakes, clutch, LSD (§4.7) |
| RR-039 | E. Hairer, C. Lubich, G. Wanner, *Geometric Numerical Integration*, 2nd ed., Springer, 2006 | book | symplectic Euler properties, modified energy (§3, §9.2) |
| RR-040 | E. Hairer, G. Wanner, *Solving Ordinary Differential Equations II: Stiff and Differential-Algebraic Problems*, 2nd ed., Springer, 1996 | book | stiffness, linearly implicit (Rosenbrock-type) methods, RK4 stability region (§5) |
| RR-041 | E. Catto, "Iterative Dynamics with Temporal Coherence", Game Developers Conference, 2005 | talk/paper | constraint (sequential impulse) vs penalty contact (§7.3) |
| RR-042 | Microsoft Learn, "/fp (Specify floating-point behavior)", https://learn.microsoft.com/en-us/cpp/build/reference/fp-specify-floating-point-behavior | vendor documentation | `/fp:precise`, `/fp:contract` (§8) |
| RR-043 | B. Dawson, "Floating-Point Determinism", randomascii blog, 2013 | technical article | sources of FP non-determinism (§8) |
| RR-044 | D. Goldberg, "What Every Computer Scientist Should Know About Floating-Point Arithmetic", ACM Computing Surveys 23(1), 1991 | paper | cancellation in slip velocity, precision budget (§8) |
| RR-028 + RR-029 | W. F. Milliken, D. L. Milliken, *Race Car Vehicle Dynamics*, SAE, 1995; T. D. Gillespie, *Fundamentals of Vehicle Dynamics*, SAE, 1992 | books | sanity ranges for ride and wheel-hop frequencies (§4.1 rows 1–2), to be checked |

Parameter needs raised by this analysis (to the gap list, not the database): I_w, C_κ, σ_κ, σ_α, carcass c_x/d_x and low-speed damping (G-10/G-01); motion ratios and bump-stop curve (G-04); half-shaft stiffness and engine/flywheel/clutch inertia (G-06; half-shaft stiffness needs a new gap id); steering-system inertia/compliance and whether the Cup rack keeps the road EPS torsion bar (new gap id).
