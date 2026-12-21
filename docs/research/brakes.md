# Brakes and wheel rotational dynamics: research and model proposal

Owner: `brake-steering-engineer`. Status: **Phase 1 research draft v0.1 (2026-12-15)**. Covers DIRECTOR_BRIEF §4 (Brakes, Wheels), §6, §12 T4 and MASTER_PROMPT §12 for the ND2 Whelen Mazda MX-5 Cup car under the 2026 IMSA rules (ADR-010).

Status tags follow ADR-018: **VERIFIED · PUBLISHED-INCOMPLETE · ESTIMATED · ASSUMED · UNKNOWN**. Register ids `RR-0xx` are in `docs/RESEARCH_REGISTER.md`; ids `RR-016…RR-050` are **proposed** entries (§10), not yet merged. Axes, signs and units follow `docs/PHYSICS_MODEL.md` (ISO 8855, SI, wheel order FL, FR, RL, RR = 0..3).

Four things are kept apart throughout: **[DOC]** what the real car is documented to have, **[THEORY]** what physics predicts, **[SIM]** what the simulator will do, **[UNVERIFIED]** what nobody has confirmed.

---

## 1. What is documented about the Cup brake system

### 1.1 Governing documents
- **[DOC] IMSA 2026 TR Art. 3.12.14 "Brakes and Ducts": "As specified in the Homologation."** (RR-001, read in the browser 2026-12-15). The rules add nothing else about brakes; ABS, bias and master cylinders are not mentioned anywhere in the 15-page document (checked: 3.5, 3.11, 3.12.1–3.12.18).
- **[DOC] IMSA 2026 TR Art. 3.12.6 "Pedals": pedal faces may be modified; "Mechanical functions must remain as delivered."** (RR-001). So pedal ratio, booster and master cylinder are as built.
- **[DOC] Homologation v18, General Notes p.3** (RR-002):
  - "All parts on vehicle must be stock 2019+ Mazda MX-5 ND2 Chassis parts unless specifically listed in this document."
  - Brake calipers 0000-03-5423 and caliper pins are listed as added parts, referring to TSB ND2-TSB-2022-12-21 #A.
  - The list of allowed adjustments is: tyre pressure, front ARB and link positions, ARB link lengths/disconnection, ride height and rake, damper clicks, front and rear toe, front and rear camber, caster. **Brake bias is not in the list.** "If it is not specifically listed above, no other adjustments … of any kind are allowed."
- **[DOC] Homologation v18, §3 Brakes pp.10–12** (RR-002): Brembo front kit 0000-03-5423 and PAGID pads F 0000-03-5106-61 / R 0000-03-5116-29 "are required for the Mazda MX-5 Cup Series Only"; earlier rotor P/Ns 0000-03-5406-LT/RT and pads -03/-44 superseded; SS brake lines 0000-03-5213; brake-duct hoses, nozzles and an optional dual duct kit. No dimensions, piston sizes, master cylinder, booster, proportioning or ABS items appear.
- **[DOC] TSB #2022-12-21 #A** (proposed RR-016, read in the browser 2026-12-15): the Brembo Racing Brake Package and new PAGID pads are "required for the 2023 Mazda MX-5 Cup Series and forward". Kit contents: left/right front Brembo calipers, left/right caliper brackets, mounting hardware, banjo bolts and washers, left/right front rotors with hats preassembled. **No rear parts** apart from the rear pad. Torques: caliper to bracket 108 N·m; disc screws 7–8 N·m; caliper bridge bolts 16.9 N·m; bleed screw 14 N·m. No dimensions.
- **[DOC, weak] Mazda Motorsports "Parts Spotlight: Brembo MX-5 Cup Big Brake Package", 2024-09-11** (proposed RR-048). The page itself could not be reached (mazdamotorsports.com refused/timed out twice, as in the earlier research session); the claims below come from **search-engine excerpts only**: 310 mm × 28 mm two-piece, full-floating, slotted front discs; forged aluminium four-piston calipers; "Brembo and Mazda Motorsports worked together to achieve the proper caliper piston sizing, ensuring it works with the OEM ABS / variable proportioning"; introduced for the 2022 season (dealer listing). Treat as PUBLISHED-INCOMPLETE, low reliability, until the page is read directly.
- **[DOC, other generation] Mazda Motorsports, "The 2016 Global MX-5 Cup car: Braking", 2015-09-28** (proposed RR-049, excerpt only, ND1-era Cup car): four-piston front caliper with larger discs; "ABS programming has also been improved". This is the **ND1** Cup car and is used only as context for the ABS question (ADR-010 forbids mixing values).
- **[DOC] Road ND2** (RR-005): 11-in discs, 4-channel ABS with EBD and Brake Assist. A Brembo aftermarket catalogue lists the road ND 2.0 front disc as 280 mm × 22 mm ventilated (proposed RR-050, low; context only).

### 1.2 What this means

| Item | Finding | Status | Source |
|---|---|---|---|
| Front caliper | Brembo Racing, forged aluminium, 4-piston, opposed (fixed) | VERIFIED (4-piston, Brembo); PUBLISHED-INCOMPLETE (forged, opposed) | RR-007, RR-016, RR-048 |
| Front caliper piston diameters | not published | UNKNOWN | — |
| Front disc | 310 mm × 28 mm, two-piece, full-floating, slotted | PUBLISHED-INCOMPLETE (excerpt only) | RR-048 |
| Front pad | PAGID 0000-03-5106-61 (compound name and μ not published) | VERIFIED (P/N); UNKNOWN (μ) | RR-002, RR-016 |
| Rear caliper and disc | **OEM ND2** (not in the kit; homologation lists only the rear pad); road spec 11-in solid disc, single-piston floating caliper | ASSUMED (OEM retained, strongly implied by RR-002 p.3 and RR-016); disc size VERIFIED (road) | RR-002, RR-016, RR-005 |
| Rear pad | PAGID 0000-03-5116-29 (μ not published) | VERIFIED (P/N); UNKNOWN (μ) | RR-002 |
| Master cylinder, booster, pedal ratio | OEM ND2, unchanged ("mechanical functions as delivered"); sizes not published | ASSUMED (OEM); UNKNOWN (values) | RR-001 3.12.6, RR-002 p.3 |
| Brake bias adjuster / balance bar | **none; bias is not an allowed adjustment** | VERIFIED (by the explicit exclusion rule) | RR-002 p.3 |
| Front/rear distribution | set by hardware (piston areas, radii, pad μ) plus OEM EBD in the ABS unit | ASSUMED | RR-005, RR-048 |
| ABS hardware | OEM ND2 4-channel unit; no delete part in the homologation; Brembo kit sized to work with it | ASSUMED present | RR-002 p.3, RR-005, RR-048 |
| ABS active in race trim, Cup calibration | not documented | UNKNOWN | (RR-049 is ND1 only) |
| Brake cooling | ducts (single standard, dual optional) | VERIFIED (parts) | RR-002 pp.11–12 |
| Thermal data (pad μ–T, disc mass, cooling) | none | UNKNOWN | — |

**Main finding (changes gap G-07).** The evidence points to the Cup car **keeping the OEM ABS/EBD unit**, and to **no driver- or team-adjustable bias**. The current G-07 strategy "bias from geometry; ABS off by default" should be revisited by the director: if the real car races with ABS active, running the sim without it misrepresents the car (DIRECTOR_BRIEF §4 "ABS only if the real car has it" cuts both ways). Recommendation in §6.

---

## 2. Model: from pedal to wheel torque

### 2.1 Chain

```
brake pedal travel b ∈ [0,1]  (DriverInputs.brake, after B2)
   │  pedal map (pedal ratio, booster, master cylinder) – OEM, values UNKNOWN
   ▼
master-cylinder pressure p_mc [Pa]
   │  hydraulic split, OEM EBD/ABS modulation (if modelled)
   ▼
line pressures p_f (fronts), p_r (rears) [Pa]
   │  caliper: clamp force, pad μ, effective radius
   ▼
brake torque capacity T_b,i [N·m]  ──►  wheel spin equation (§3)
```

### 2.2 Pedal to pressure

[THEORY] Pedal force F_p acts through pedal ratio i_p and a vacuum booster of gain G_bst on a master-cylinder piston of area A_mc:
$$p_{mc} = \frac{i_p\,(1+G_{bst})\,F_p - F_{0}}{A_{mc}}$$

| Symbol | Meaning | Unit |
|---|---|---|
| F_p | driver force on the pedal pad | N |
| i_p | pedal lever ratio | – |
| G_bst | booster assist gain (above knee-point; saturates at run-out) | – |
| F_0 | return-spring and seal preload | N |
| A_mc | master-cylinder piston area | m² |
| p_mc | master-cylinder pressure | Pa |

[SIM] None of i_p, G_bst, F_0, A_mc are published (UNKNOWN). The input layer delivers **pedal travel**, not force (PHYSICS_MODEL §1.5), and a sim pedal (load cell or potentiometer) is not the car's pedal. So the sim uses a **direct map from the normalised brake input to master-cylinder pressure**:
$$p_{mc} = p_{max}\, g(b), \qquad g(0)=0,\; g(1)=1,\; g \text{ monotonic}$$
with g linear by default (ASSUMED). A load-cell pedal makes b approximately proportional to force, which matches the real system's near-linear force→pressure relation above the booster knee; any curve shaping belongs to the input layer (driver calibration), not the vehicle model.

p_max is the pressure at full input: UNKNOWN for this car; it must be set as a **calibration value** so that full pedal can lock the fronts on the provisional tyre (otherwise the sim car could never lock, which is wrong for a non-servo-limited race car). Record the chosen value in DECISIONS.md.

### 2.3 Pressure to torque

[THEORY] For a disc brake, the friction torque at capacity is
$$T_{b} = \mu_{pad}\; p\; A_{eff}\; r_{eff}$$

| Symbol | Meaning | Unit |
|---|---|---|
| T_b | brake torque capacity on one wheel | N·m |
| μ_pad | pad–disc friction coefficient (kinetic) | – |
| p | line pressure at the caliper | Pa |
| A_eff | effective area: total piston area pushing **one** pad × 2 friction faces | m² |
| r_eff | effective friction radius of the pad on the disc | m |

- Opposed (fixed) caliper with n pistons per side of diameters d_j: $A_{eff} = 2\sum_{j \in \text{one side}} \pi d_j^2/4$. Brembo 4-piston: 2 per side, often of two different diameters (UNKNOWN here).
- Floating single-piston caliper of diameter d: the piston pushes the inner pad and the reaction pulls the outer pad, so $A_{eff} = 2\cdot\pi d^2/4$.
- Effective radius for an annular pad between radii r_i and r_o:
  - uniform pressure (new pads): $r_{eff} = \tfrac{2}{3}\,\dfrac{r_o^3-r_i^3}{r_o^2-r_i^2}$
  - uniform wear (bedded pads): $r_{eff} = (r_o+r_i)/2$.
  The two differ by under 2 % for typical pad heights; use the mean-radius form (ASSUMED) and note it.
- Seal drag and pad knock-back are neglected (ASSUMED; second-order effects on torque at pressure).

Define the **brake gain** per wheel $K_{b,i} = \mu_{pad}\,A_{eff}\,r_{eff}$ [N·m/Pa], so $T_{b,i} = K_{b,i}\,p_i$.

[SIM] Store the physical parameters (piston diameters, r_eff, μ_pad) when known; until then store **K_b,f and K_b,r as ESTIMATED values** with a note. Only the products K_b·p_max (maximum torque) and K_b,f/K_b,r (bias) affect the dynamics; with no Cup data these are what calibration can identify (§6).

### 2.4 Front/rear distribution (bias)

At equal line pressure $p_f = p_r = p$:
$$\beta = \frac{2T_{b,f}}{2T_{b,f}+2T_{b,r}} = \frac{K_{b,f}}{K_{b,f}+K_{b,r}}$$
β is the front fraction of total brake torque (–). With EBD active the rear pressure is limited: $p_r = \min(p_{mc},\, p_{r,EBD})$, where $p_{r,EBD}$ comes from the ABS controller (§2.6).

[THEORY] Ideal distribution (both axles reach the friction limit together) for a rigid car in a straight line, decelerating at $z = -a_x/g$ (z > 0 when braking), neglecting aero and rolling resistance:
$$F_{z,f} = m g\,\frac{l_r + h z}{L},\qquad F_{z,r} = m g\,\frac{l_f - h z}{L},\qquad \beta^{*}(z) = \frac{l_r + h z}{L}$$

Maximum deceleration with a fixed bias β and tyre peak friction μ (same μ front and rear):
$$z_{f,lock} = \frac{\mu\, l_r}{\beta L - \mu h}, \qquad z_{r,lock} = \frac{\mu\, l_f}{(1-\beta)L + \mu h}, \qquad z_{max} = \min(z_{f,lock}, z_{r,lock}) \le \mu$$

| Symbol | Meaning | Unit |
|---|---|---|
| m | vehicle mass | kg |
| g | 9.80665 | m/s² |
| L | wheelbase | m |
| l_f, l_r | CG to front / rear axle (l_f + l_r = L) | m |
| h | CG height | m |
| z | deceleration in units of g | – |
| μ | tyre–road peak longitudinal friction | – |

The axle that locks first is the one with the smaller limit. Rear-first lock-up is unstable (yaw divergence); front-first is stable but loses steering. These formulas are the analytic baseline for test T-BRK-3. Aero downforce/drag and pitch dynamics are added by the full model and change the result slightly; the test compares like with like (§7).

### 2.5 Per-wheel line pressure

$$p_{FL}=p_{FR}=p_f,\qquad p_{RL}=p_{RR}=p_r$$
With ABS modelled, each of the four channels has its own pressure $p_i \le p_{mc}$ (4-channel, RR-005).

### 2.6 ABS / EBD (only if the director confirms the car uses it)

[DOC] Road ND2: 4-channel ABS with EBD (RR-005). Cup calibration: UNKNOWN.
[THEORY] A production ABS regulates wheel slip near the tyre's peak by cycling hold/dump/build valves, typically at a few Hz to ~15 Hz per channel; its exact logic is proprietary.
[SIM] proposal, only behind a switch:
- **Model level A (default if ABS is confirmed):** a generic per-channel slip controller with three states (build, hold, dump) acting on p_i, thresholds on wheel deceleration and slip ratio κ, and finite pressure rates dp/dt. All thresholds and rates are ASSUMED, documented, and labelled "generic ABS, not Mazda calibration".
- **EBD** as the rear-pressure limiter of the same controller: reduce p_r when rear slip exceeds front slip by a threshold.
- No "perfect ABS" (holding κ exactly at peak): that would make the sim car stop better than any real one.
- The module is isolated (`brakes/abs`), can be switched off, and its state (valve phase, timers) is part of the simulation state for determinism (PHYSICS_MODEL §2.6).

Validity: generic ABS only reproduces the *kind* of behaviour (no sustained lock, pedal-insensitive stopping at the limit, slight cycling); stopping distances with ABS are not validated against the Cup car.

---

## 3. Wheel rotational dynamics and lock-up

### 3.1 Equation

For each wheel i (spin Ω_i about +y_W, positive rolling forward):
$$I_{w,i}\,\dot\Omega_i = T_{d,i} - R_{e,i}\,F_{x,i} - T_{rr,i} - T_{b,i}^{\,applied}$$

| Symbol | Meaning | Unit |
|---|---|---|
| I_w,i | spin inertia of wheel + tyre + disc + hub (+ reflected driveline inertia on rear, from the powertrain model) | kg·m² |
| Ω_i | wheel spin rate | rad/s |
| T_d,i | drive torque from the differential (0 on fronts) | N·m |
| R_e,i | effective rolling radius | m |
| F_x,i | tyre longitudinal force (ISO, + forward) | N |
| T_rr,i | rolling-resistance moment (sign of Ω) | N·m |
| T_b,i^applied | brake friction torque actually transmitted, with 0 ≤ |T_b,i^applied| ≤ T_b,i | N·m |

Brake friction is **Coulomb friction**: it opposes relative motion between pad and disc, never drives the wheel, and is at most T_b,i. When the wheel is turning, $T_{b}^{applied} = T_b\,\mathrm{sgn}(\Omega)$. When the wheel is stopped, the brake supplies whatever torque (up to T_b) is needed to keep it stopped.

### 3.2 Discrete update (solves KL-003)

A naive explicit update makes a braked wheel at Ω ≈ 0 chatter, because sgn(Ω) flips each step. Proposed update inside the semi-implicit Euler step (PHYSICS_MODEL §2.2), forces evaluated at step k:

```
T_free  = T_d − R_e·F_x − T_rr              # all torques except the brake
Ω_free  = Ω_k + dt · T_free / I_w           # spin without the brake
ΔΩ_b    = dt · T_b / I_w                    # largest change the brake can make in one step
if |Ω_free| ≤ ΔΩ_b:   Ω_{k+1} = 0           # brake holds: wheel stopped (static friction)
else:                  Ω_{k+1} = Ω_free − sgn(Ω_free) · ΔΩ_b
```

- This is the implicit (projected) Coulomb update: it never reverses Ω through the brake, has no chatter, and converges to the continuous solution as dt → 0. It needs no tuning constant.
- The same projection is used for any other clutch-type friction element (handled by the powertrain engineer for the clutch and LSD).
- Rear wheels are coupled through the differential; the powertrain model must apply the projection to the coupled system (rear wheels + diff + driveline), not to each wheel in isolation. Interface item for `powertrain-engineer`.
- "Wheel locked" = Ω = 0 while |v_cx| > 0. Then κ = −1 (PHYSICS_MODEL §1.4) and the tyre model gives sliding friction; the low-speed slip singularity is owned by the tyre model (KL-001).

### 3.3 Lock-up onset

[THEORY] Quasi-static: a wheel locks when the brake torque exceeds what the tyre can return plus the wheel's own deceleration:
$$T_{b,i} > R_{e,i}\,|F_{x,i}|_{max} + I_{w,i}\,|\dot\Omega_i| \qquad |F_{x,i}|_{max} = \mu_{x,i}\,F_{N,i}$$
Combined slip: a cornering tyre has less longitudinal capacity (friction ellipse / combined-slip model, owner `tyre-engineer`), so lock-up comes earlier in a corner. This coupling is automatic because F_x comes from the combined-slip tyre model (MASTER_PROMPT §12 "brake system must interact with tyre load and combined slip").

### 3.4 Energy check

Over a stop, the brake friction work $W_b = \sum_i\int T^{applied}_{b,i}\,\Omega_i\,dt$ plus tyre slip work and aero/rolling losses equals the loss of translational and rotational kinetic energy. Used in T-BRK-6 as a consistency check on signs and integration.

---

## 4. Temperature

- **[DOC]** No disc mass, disc material spec, pad μ–temperature curve, or cooling data are published for this kit. PAGID publishes μ–T charts for its named compounds, but the Cup P/Ns (…-61, …-29) are not mapped to a compound name in any source found. Guessing the compound from the P/N suffix would be invention.
- **[SIM] Phase 4: no thermal model; μ_pad constant** (ASSUMED). This is a documented limitation (§9).
- **Phase 8 option (form only, no values):** lumped disc temperature per wheel
  $$m_d c_d\,\dot T_d = \eta_{d}\,T_b^{applied}\,|\Omega| - h_c(v)\,A_c\,(T_d - T_{amb}) - \varepsilon\sigma A_r (T_d^4 - T_{amb}^4)$$
  with $\mu_{pad} = \mu_{pad}(T_d)$. Symbols: m_d disc mass [kg], c_d specific heat [J/(kg·K)], T_d disc temperature [K], η_d fraction of friction heat into the disc [–], h_c convective coefficient [W/(m²·K)] (depends on speed and duct flow), A_c, A_r convective/radiating area [m²], ε emissivity [–], σ = 5.670374419×10⁻⁸ W/(m²·K⁴). All UNKNOWN for this car; only to be implemented with sourced data or a documented calibration against brake-temperature telemetry.

---

## 5. Assumptions

| # | Assumption | Effect if wrong |
|---|---|---|
| B-A1 | Rear calipers and discs are OEM ND2 | rear gain, bias wrong |
| B-A2 | Master cylinder, booster, pedal are OEM; their values are folded into p_max | none on dynamics once p_max is calibrated; affects pedal feel only |
| B-A3 | Normalised pedal → pressure is linear | modulation feel; driver can reshape in input calibration |
| B-A4 | μ_pad constant (no temperature, speed or pressure dependence) | no fade, no cold-brake effect |
| B-A5 | Hydraulic dynamics (line compliance, fluid delay) neglected; pressure follows input instantly (or with a first-order lag if needed for ABS stability) | sub-50 ms transients |
| B-A6 | Seal drag, pad knock-back, disc runout neglected | negligible for lap dynamics |
| B-A7 | Equal front left/right gain; equal rear left/right | — |
| B-A8 | ABS/EBD present per §6 decision | see §1.2 |

## 6. Validity range and recommendations

- Valid: straight-line and combined braking on dry asphalt, pressures up to the calibrated p_max, wheel speeds from locked to maximum, brakes at operating temperature (constant μ).
- Not valid: cold or overheated brakes, fade over a stint, wet-pad behaviour, judder, pedal feel (travel vs pressure).
- **Recommendation R-B1 (needs director decision): model ABS as present.** Evidence: stock-parts rule with no ABS delete (RR-002 p.3), Brembo piston sizing "works with the OEM ABS / variable proportioning" (RR-048, excerpt), ND1 Cup ABS retuned rather than removed (RR-049, other generation). Until confirmed, default **ABS on with generic logic**, tagged ASSUMED, plus an "ABS off" switch for sensitivity runs. Confirmation route: Mazda Motorsports/Flis tech line, or onboard video/data of a Cup car showing ABS cycling or a dash ABS lamp.
- **R-B2:** no bias adjuster in the model's setup menu (not legal). Bias is a fixed vehicle parameter (β from K_b,f, K_b,r) plus EBD.
- **R-B3:** calibrate p_max·K_b,f against the provisional tyre so that front lock-up is reachable at full pedal without ABS; record in DECISIONS.md.

## 7. Parameter table

| Parameter | Symbol | Value | Unit | Status | Source |
|---|---|---|---|---|---|
| Front disc outer diameter | D_f | 0.310 | m | PUBLISHED-INCOMPLETE (excerpt; re-verify) | RR-048 |
| Front disc thickness | – | 0.028 | m | PUBLISHED-INCOMPLETE (excerpt) | RR-048 |
| Front pistons per caliper | – | 4 (2 per side) | – | VERIFIED (4-piston) / ASSUMED (opposed 2+2) | RR-007, RR-048 |
| Front piston diameters | d_f,j | — | m | UNKNOWN | — |
| Front pad radial height / r_eff | r_eff,f | — | m | UNKNOWN (ESTIMATE route: D_f/2 minus half a typical pad height, to be registered) | — |
| Rear disc diameter | D_r | 0.2794 (11 in) | m | VERIFIED (road) / ASSUMED (Cup keeps OEM) | RR-005 |
| Rear caliper | – | OEM single-piston floating | – | ASSUMED | RR-002, RR-016 |
| Rear piston diameter | d_r | — | m | UNKNOWN | — |
| Pad friction F / R | μ_pad,f, μ_pad,r | — | – | UNKNOWN | — |
| Brake gain F / R | K_b,f, K_b,r | — | N·m/Pa | UNKNOWN → ESTIMATED by calibration | — |
| Bias (front torque fraction, equal pressure) | β | — | – | UNKNOWN; not adjustable (VERIFIED) | RR-002 p.3 |
| Max master-cylinder pressure at full input | p_max | — | Pa | UNKNOWN → ASSUMED calibration value | — |
| Pedal ratio, booster gain, MC area | i_p, G_bst, A_mc | — | –, –, m² | UNKNOWN (OEM) | RR-001 3.12.6 |
| ABS present | – | yes | – | ASSUMED (pending R-B1) | RR-002, RR-005, RR-048 |
| ABS calibration | – | — | – | UNKNOWN | — |
| Wheel spin inertia F / R | I_w | — | kg·m² | UNKNOWN (gap G-10, owner tyre/vehicle) | — |
| Disc mass, thermal properties | m_d, c_d … | — | kg, J/(kg·K) | UNKNOWN (not used in Phase 4) | — |

Required before any C++ brake code: β (or the two gains) and p_max, both as ESTIMATED/ASSUMED values with a DECISIONS.md entry (ADR-018: the sim must not run on UNKNOWN).

## 8. Test plan (DIRECTOR_BRIEF §6)

Each test is reported in TEST_RESULTS.md with: description, theory, inputs, expected output, simulated output, graph, error, interpretation, pass/fail, improvements. Tolerances below are proposals for `testing-engineer`.

| ID | Description | Theory / expected | Inputs | Pass criterion |
|---|---|---|---|---|
| T-BRK-1 | Torque vs pressure | T_b = K_b p, linear through zero | sweep p from 0 to p_max, wheel spinning | max relative error < 1e-9 (pure algebra) |
| T-BRK-2 | Bias split | front fraction = β at equal pressure; = K_f p_f /(K_f p_f + K_r p_r) with EBD limiting | fixed p, EBD off/on | exact within 1e-9; EBD case matches its rule |
| T-BRK-3 | Straight-line deceleration limit | z_max from §2.4 with the sim's l_f, l_r, h, μ; first-locking axle predicted | full-vehicle model, aero off, constant-μ test tyre, ramp pedal at 100 km/h, ABS off | measured peak z within 3 % of analytic; correct axle locks first |
| T-BRK-4 | Lock-up onset | lock when T_b > R_e μ F_N + I_w|Ω̇| | single wheel on rig with known F_N, ramp T_b | onset torque within 2 % (plus one-step resolution) |
| T-BRK-5 | Stiction / no reversal | wheel stays at Ω = 0 with T_b ≥ |T_free|; never changes sign through braking; no chatter | stopped car on 10 % slope with brake held; wheel braked from spin to stop | Ω exactly 0 after stop; no sign flips; car does not creep (for T_b above holding torque) |
| T-BRK-6 | Energy balance | KE loss = brake work + slip work + other losses | straight stop from 100 km/h | residual < 0.5 % of initial KE |
| T-BRK-7 | Timestep convergence | stopping distance converges first order | T-BRK-3 at dt, dt/2, dt/4, dt/8 | error ratio ≈ 2 per halving; distance at dt within 0.5 % of dt/8 |
| T-BRK-8 | Sign convention | braking gives κ < 0, F_x < 0, a_x < 0; locked wheel κ = −1 | as T-BRK-3 | exact signs (also covers T-SIGN-1) |
| T-BRK-9 | ABS (if enabled) | no wheel stays locked > one cycle above v_min; slip cycles around peak region; stopping distance ≤ locked-wheel distance on a tyre with falling μ(κ) | full pedal stops, dry, and split-μ | no sustained lock; distance ordering holds; deterministic replay identical |
| T-BRK-10 | Combined braking in a corner | lock-up earlier than in a straight line by the combined-slip reduction | constant-radius corner, ramp brake | onset load matches tyre model's combined-slip prediction within 3 % |
| T-BRK-11 | Repeatability | bit-identical state for repeated runs (incl. ABS state) | any above | identical |

Validation against the real car: **no Cup braking data is available** (deceleration, pressure, stopping distance). Until telemetry or a published figure exists, all brake tests are verification (does the code solve the stated model), not validation. A proposed validation item: peak longitudinal deceleration from any registered onboard data logger trace of an MX-5 Cup car.

## 9. Limitations

- Brake gains, bias and maximum torque are calibration values, not Mazda/Brembo data (UNKNOWN piston sizes, pad μ).
- Front disc size rests on a search excerpt of an unreachable page.
- ABS presence is an assumption; its logic is generic, not Mazda's.
- No thermal model: no fade, no cold brakes, no brake-temperature telemetry channel in Phase 4 (DIRECTOR_BRIEF §7 lists brake temperatures; channel reserved, filled in Phase 8 only with data).
- No hydraulic dynamics, no pedal-feel model, no booster run-out.
- Rear wheels' brake projection must be solved together with the differential (interface with powertrain).

## 10. Proposed register entries (for `technical-researcher`; not applied) *(Register ids assigned 2026-12-15 by technical-researcher; see `docs/RESEARCH_REGISTER.md`.)*

| Proposed id | Title | Organisation | URL | Date | Prim./sec. | Reliability | Claims |
|---|---|---|---|---|---|---|---|
| RR-016 | Mazda MX-5 Cup Car TSB #2022-12-21 #A — REQUIRED: Brembo Racing Brake Package and PAGID Brake Pads | Flis Performance | https://flisperformance.com/wp-content/uploads/2022/12/ND2-TSB-2022-12-21-A-Mazda-MX-5-Cup-Brembo-Brake-Package-and-Pagid-Brake-Pads-Required.pdf | 2022-12-21 | Primary | High | Kit 0000-03-5423 + PAGID F 0000-03-5106-61 / R 0000-03-5116-29 required from 2023 season; kit = front calipers, brackets, front rotors with hats, hardware; no rear hardware; torque specs |
| RR-048 | Parts Spotlight: Brembo MX-5 Cup Big Brake Package for ND-Chassis MX-5 | Mazda Motorsports | https://www.mazdamotorsports.com/2024/09/11/parts-spotlight-brembo-mx-5-cup-big-brake-package-for-nd-chassis-mx-5/ | 2024-09-11 | Primary (marketing) | Low until read directly (search excerpt only; host unreachable) | 310 × 28 mm two-piece full-floating slotted discs; forged Al 4-piston calipers; piston sizing works with OEM ABS / variable proportioning; $2,610 |
| RR-049 | The 2016 Global MX-5 Cup Car: Braking | Mazda Motorsports | https://www.mazdamotorsports.com/2015/09/28/the-2016-global-mazda-mx-5-cup-car-braking/ | 2015-09-28 | Primary (marketing) | Low (excerpt only; ND1 car) | ND1 Cup car kept ABS with improved programming — context only, not values (ADR-010) |
| RR-050 | Brembo parts catalogue, Mazda MX-5 IV (ND) 2.0 | Brembo | https://www.bremboparts.com/europe/en/catalogue/mazda-mx-5-iv-nd-2-0/000117572-1 | n/a | Secondary (aftermarket catalogue) | Low–medium | Road ND 2.0 front disc 280 × 22 mm ventilated — context only (Cup front is replaced) |

Additions to existing entries:
- **RR-001**: add claims Art. 3.11.2 (steering wheel free, quick release required), 3.12.6 (pedal mechanical functions as delivered), 3.12.13f (rack as supplied), 3.12.14 (brakes and ducts as homologated); and "no ABS, brake-bias or traction-control article in the 2026 TR".
- **RR-002**: add claims p.3 (all parts stock 2019+ ND2 unless listed; allowed-adjustments list, no brake bias), pp.10–12 (brake parts, superseded rotors/pads, SS lines, ducts), p.8 (steering column NA1J-32-100 / ND6N-32-100).

## 11. Proposed parameter changes (for `technical-researcher`, director approval; not applied)

1. VEHICLE_SPECIFICATION §6 "Front discs … diameter not published" → 0.310 m × 0.028 m, two-piece floating slotted, PUBLISHED-INCOMPLETE, RR-048 (flag "re-verify from page").
2. §6 "Rear brake: Mazda stock assumed" → keep ASSUMED, add RR-002 p.3 and RR-016 (kit has no rear parts) as supporting evidence.
3. §6 add row "Brake bias adjustment: not permitted" VERIFIED, RR-002 p.3.
4. §6 "ABS (road) … Cup use unknown" → "ABS hardware retained: ASSUMED (RR-002 p.3, RR-048); active in race trim: UNKNOWN".
5. G-07 strategy: replace "ABS off by default" with "ABS presence per director decision R-B1; generic ABS behind a switch".
6. New UNKNOWN rows for the parameter database (`brakes.*`): piston diameters F/R, pad μ F/R, r_eff F/R, p_max, MC/booster/pedal ratio, disc thermal properties.

## 12. Plain-language summary (for the owner)

When you press the brake pedal, a lever and a vacuum booster push a piston in the master cylinder, which pressurises brake fluid. That pressure pushes pistons in each caliper, which squeeze pads against the spinning disc. The friction force on the disc, times how far from the centre the pads sit, is the **brake torque**. Torque = pad friction coefficient × pressure × piston area × radius, so if you know those four numbers you know the braking. For the Cup car we know the parts by name (Brembo 4-piston front calipers, PAGID pads, a 310 mm front disc according to Mazda's sales text) but not the piston sizes or pad friction, so the simulator will use a calibrated "brake gain" instead and say so.

The front/rear split (bias) matters because braking moves weight onto the front wheels. Too much rear brake and the rear locks first and the car spins; too much front and the fronts lock and you cannot steer. The Cup rules do **not** let teams adjust bias, so in the sim it is a fixed property of the car, not a setup option. The evidence suggests the Cup car keeps Mazda's ABS, which is surprising for a race car; we are asking for confirmation before deciding.

Each wheel is modelled as a spinning disc: brake and tyre torques slow it, the engine speeds up the rears. A brake can stop a wheel but can never make it spin backwards, which is why the code uses a special "friction clamp" step instead of the obvious formula (the obvious one makes a stopped wheel vibrate). A wheel "locks" when the brake torque is more than the tyre can push back with; in a corner the tyre is already using grip sideways, so it locks earlier. Brake temperature and fade are left out until real data exists.
