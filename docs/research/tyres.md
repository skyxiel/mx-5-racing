# Tyre model — technical research document (T4)

Owner: `tyre-engineer`. Status: **Phase 1 research draft v0.1, 2026-12-15.** For DIRECTOR_BRIEF §4.2 and §12 T4; MASTER_PROMPT §9.
Conventions: [`PHYSICS_MODEL.md`](../PHYSICS_MODEL.md) §1 (ISO 8855, SI, slip definitions). Status tags follow ADR-018: **VERIFIED · PUBLISHED-INCOMPLETE · ESTIMATED · ASSUMED · UNKNOWN**. Source ids are `RR-xxx` (registered) or `NEW-x` (proposed in §12, not yet registered).

**Bottom line.** No force-and-moment data exists in the public domain for the Michelin tyre this car uses, and no openly licensed coefficient set exists for any comparable racing tyre. The recommendation is a **simplified Magic Formula whose coefficients are computed from a handful of physical targets** (peak friction, slip at peak, slip stiffness, sliding friction), with **normalised-slip combined slip**, **brush-theory aligning torque** and **first-order relaxation (contact-patch deflection) states** that also handle low speed and standstill. Every coefficient starts as ASSUMED (dev placeholder) or UNKNOWN. A staged calibration process replaces them. Nothing in this document is Michelin data.

---

## 1. The real tyre

| Item | Value | Status | Source |
|---|---|---|---|
| Product | Michelin Pilot Sport Competition, size 20/61-17, required from the 2024 season | VERIFIED | RR-003 |
| Dry compound | H (Hard), MSPN 58304, same tyre all four corners | VERIFIED | RR-003 |
| Wet tyre | 20/61-17 P2H, MSPN 18613 | VERIFIED | RR-003 |
| Name on Michelin's own sheet | "Pilot Sport Cup^T H1" (naming differs from RR-003; same size and use) | VERIFIED (naming conflict open) | RR-004 |
| Max load (static + dynamic) | 390 daN = 3900 N | VERIFIED | RR-004 |
| Max speed | 240 km/h = 66.7 m/s | VERIFIED | RR-004 |
| Rim | 7.5J17 (0.1905 m) | VERIFIED | RR-004 |
| Min cold pressure (dry) | 1.5 bar = 150 kPa | VERIFIED | RR-004 |
| Min hot pressure (non-banked) | ≥ 2.0 bar = 200 kPa | VERIFIED | RR-004 |
| Scrutineering pressure | 30.0 ± 0.5 psi = 206.8 ± 3.4 kPa | VERIFIED (inspection value) | RR-001 3.4.8 |
| Camber limits | −2.8° front (−0.04887 rad), −3.8° rear (−0.06632 rad) | VERIFIED | RR-004, RR-001 3.12.13d |
| Size meaning | "20/61-17" read as ~20 cm tread width / ~61 cm overall diameter / 17-in rim → unloaded radius R₀ ≈ 0.305 m | ASSUMED (Michelin racing-size convention; not confirmed for this tyre) | RR-003 |
| Brochure size "215/40 R17" | conflicts with RR-003; not used. The director brief's "215/40 R17" is from the same brochure-style source. | flagged | RR-007 |
| Construction (radial/bias, ply, belt) | not published | UNKNOWN | — |
| Mass, inertia | not published | UNKNOWN (gap G-10) | — |
| Vertical stiffness, loaded and effective radius | not published | UNKNOWN (gap G-10) | — |
| Force/moment curves, relaxation length | not published | UNKNOWN (gap G-01) | — |
| Price (context only) | US$395 per dry tyre, mounted at IMSA events | VERIFIED | RR-003 |

What the documents imply (inference, not data):
- The camber limits are set by Michelin, which says the tyre is run at large negative camber and camber matters to its performance. A model with zero camber sensitivity is therefore a known limitation, not a neutral choice.
- The minimum hot pressure of 2.0 bar and a 30 psi check pressure give the operating pressure band for any future pressure model.
- One compound on all four corners means front and rear tyres share one parameter set (only the loads and camber differ).
- A Cup tyre of this kind is a treaded-pattern or slick-like "DOT-free" racing tyre; whether it is a full slick is not documented (search 2026-12-15 found nothing). It is not a road "Pilot Sport Cup 2" and data for that road tyre must not be used.

Sources searched without result (2026-12-15): Michelin Motorsport product pages, Flis Performance documents beyond RR-003/RR-004, general web search for construction, weight or test data on the 20/61-17.

---

## 2. Public force-and-moment data

| Dataset / source | What it contains | Relevance to this tyre | Licence / use terms | Usable here? |
|---|---|---|---|---|
| **Michelin data for the 20/61-17** | none public | exact tyre | proprietary; would need Michelin Motorsport or Mazda Motorsports to release | Only on request (§6 stage C3) |
| **FSAE Tire Test Consortium (TTC), Calspan** (RR-021) | Flat-belt test-machine data: Fx, Fy, Mz, Mx vs slip, load, camber, pressure, for FSAE-size tyres (10"/13" rims; Hoosier, Goodyear, Continental and others) | Racing-tyre *shapes*, load and camber trends; wrong size and compound | Membership by school (US$500/school). Members may use data for FSAE and "other school projects and related academic activities". **No commercial use; no giving or selling data to others; no posting online; publications must credit Calspan and the FSAE TTC.** (Milliken Research page; the agreement PDF itself was not text-readable here and must be read before use.) | Possibly, if the owner's university is a member: raw data stays local and out of any public repository; derived coefficients' status must be checked against the agreement |
| **Pacejka, *Tire and Vehicle Dynamics* (3rd ed., 2012)** (RR-027) | Full MF theory; example MF 5.2/6.1 coefficient sets for passenger-car tyres; brush model; relaxation theory | Passenger tyre: wrong construction and friction; good for structure and sanity of shapes | Copyrighted book; cite, don't reproduce tables wholesale | Structure and equations yes; coefficients only as an ESTIMATED shape reference, never as data for this car |
| **Milliken & Milliken, *Race Car Vehicle Dynamics* (1995), ch. 2** (RR-028) | Calspan racing-tyre plots, normalised tyre data, load sensitivity discussion | Older racing tyres; shapes and orders of magnitude | Copyrighted book | Qualitative/ranges only, with page cited when read |
| **Haney, *The Racing & High-Performance Tire* (2003)** (RR-030) | Racing-tyre behaviour, friction ranges, temperature/pressure effects | Racing tyres in general | Copyrighted book | Ranges for ESTIMATED values, with page cited |
| **Rill, TMeasy papers** (RR-031) | Data-light semi-physical tyre model; example parameter tables | Model reference | Papers under publisher copyright | Model structure only |
| **teasit/magic-formula-tyre-library** (RR-023) | MATLAB MF fitting / .tir import-export; examples are **obfuscated** TTC data | Tool, not data | **GPL-3.0** (repo archived 2026-03-06) | Tool reference only; GPL code must not be copied into this project's C++ without a licence decision |
| **MFeval (M. Furlan), MathWorks File Exchange** (RR-026) | MF 5.2/6.1/6.2 evaluator, useful as a reference implementation for testing | Tool | Licence on File Exchange page, not read here | As an independent cross-check in Python/MATLAB, if licence allows |
| **JyNing04 (BrianN92) Pacejka-tire-model** (RR-024) | Python MF scripts with .tir/.yaml files of unstated origin | Unknown tyre | Apache-2.0 (repo sidebar) | No: coefficient origin unknown, so values cannot be tagged |
| **TUMFTM sim_vehicle_dynamics** (RR-025) | Simulink vehicle model; MF 6.1 .tir under a "passenger vehicle" folder | Passenger tyre | LGPL-3.0 | No for coefficients; structure reference only |
| Commercial sample .tir files (Adams, MF-Tyre/MF-Swift, Simulink VDBS) | Example passenger/SUV tyres | Wrong tyre | Proprietary software licences | No |

**Conclusion.** The only racing-tyre measurements realistically reachable are TTC data (restricted, academic, wrong size). Everything else is either the wrong tyre or of unknown origin. This decides the model choice in §4: the model must run on a few physically meaningful targets, not on a 100-coefficient .tir file.

---

## 3. Candidate models compared

Inputs for all: F_N (normal load), κ, α, γ, V_cx (and later p, T). Outputs: F_x, F_y, M_z, rolling resistance moment M_y.

| Model | Fidelity | Data needed | Numerical behaviour | Cost per tyre per step | Verdict |
|---|---|---|---|---|---|
| **Linear** (F_y = C_α α, F_x = C_κ κ) | No saturation: wrong beyond ~2–3° slip; no limit handling | 2 stiffnesses | Trivial; unbounded forces | ~10 flops | Reject (fails MP §9 "force saturation") |
| **Linear + friction-circle clip** | Saturation as a sharp corner; no drop-off after peak | 2 stiffnesses + μ | Kink at the limit gives non-smooth Jacobian; fine with explicit Euler | ~30 flops | Reject as final; useful as test oracle |
| **Brush model** (parabolic pressure, Fiala-type) | Physically derived saturation, aligning torque and combined slip from 3 physical parameters (tread stiffness, contact length, μ); no post-peak drop unless μ_s < μ_k added; poor fit to measured race tyres in detail | c_p (or C_α), a, μ_static, μ_sliding | Smooth; closed form | ~50 flops | **Used for M_z trail and as theory check**, not for F_x/F_y |
| **TMeasy (Rill)** | Good shapes, built-in combined slip and low-speed handling; parameters physical (initial slope, peak, sliding) at two loads | ~6 per direction × 2 loads | Smooth, designed for real-time | ~100 flops | Strong alternative; not chosen because real .tir data, if ever obtained, would not drop in |
| **Simplified MF, physically parameterised (recommended)** | MF sine-arctan shapes, load-dependent peak and stiffness, camber terms; same shape family as full MF | Peak μ, slip at peak, slip stiffness, sliding ratio, load-sensitivity factors — ~6 per direction | Smooth, bounded by D; derivative continuous | ~80 flops + 4 `atan`/`sin` | **Recommended** |
| **MF 5.2 / 6.1 full** (with MF combined weighting functions, pressure terms in 6.1) | Industry standard; accurate within the measured range | ~100+ coefficients fitted to flat-track data | Smooth inside fitted range; load/camber polynomials extrapolate badly | ~300 flops | Upgrade path when real data exists (stage C3) |
| **Physical/thermal (FTire, TRT-type)** | Highest | Proprietary data and licences | Stiff, needs much smaller dt | very high | Out of scope |

Combined-slip methods compared:

| Method | Data needed beyond pure slip | Behaviour | Verdict |
|---|---|---|---|
| Friction circle/ellipse clip | none | Correct envelope, wrong path inside it; non-smooth | Test oracle only |
| **Normalised slip vector (similarity)** — force along the normalised-slip direction, magnitude from pure-slip curves at the combined normalised slip | none | Smooth; correct limits for pure slip; elliptical envelope with μ_x ≠ μ_y; physically motivated by the brush model | **Recommended for v1** |
| MF 5.2/6.1 weighting functions G_xα, G_yκ (cosine-arctan) | 4–8 extra coefficients from combined-slip tests | Best fit when combined data exists | Upgrade with C3 data |

---

## 4. Recommended model

Name: **MX5-T1** (simplified physically parameterised MF + normalised-slip combination + brush trail + relaxation states).

### 4.1 Symbols and units

| Symbol | Meaning | Unit |
|---|---|---|
| F_N | normal load on the tyre (≥ 0, along +z_W) | N |
| F_N0 | nominal load (reference for load sensitivity) | N |
| df_z | normalised load change (F_N − F_N0)/F_N0 | – |
| V_cx, V_cy | contact-point velocity in wheel frame W (§1.3.1 of PHYSICS_MODEL) | m/s |
| Ω | wheel spin, + rolling forward | rad/s |
| R_e | effective rolling radius | m |
| V_sx | longitudinal slip velocity V_cx − Ω R_e | m/s |
| κ | slip ratio (Ω R_e − V_cx)/\|V_cx\| = −V_sx/\|V_cx\| (steady state) | – |
| α | slip angle, tan α = −V_cy/\|V_cx\| (steady state) | rad |
| κ′, q′ | relaxation (transient) states: lagged slip ratio and lagged tan α | – |
| γ | inclination angle, + top of wheel leans right (PHYSICS_MODEL §1.4) | rad |
| μ_x, μ_y | peak friction coefficients at F_N | – |
| K_x | longitudinal slip stiffness ∂F_x/∂κ at κ = 0 | N (per unit slip) |
| K_y | cornering stiffness ∂F_y/∂α at α = 0 | N/rad |
| κ_m, α_m | slip ratio / slip angle at peak force | –, rad |
| r_x, r_y | sliding ratio: force at very large slip ÷ peak force | – |
| B, C, D, E | MF stiffness, shape, peak, curvature factors | 1/(unit slip), –, N, – |
| C_γ | camber stiffness ∂F_y/∂γ | N/rad |
| t, t₀ | pneumatic trail, at zero slip | m |
| a | contact-patch half-length | m |
| σ_κ, σ_α | longitudinal / lateral relaxation lengths | m |
| f_r | rolling-resistance coefficient | – |
| F_x, F_y | tyre forces on the wheel, in W | N |
| M_z | aligning moment about z_W at the contact point | N·m |
| M_y | rolling-resistance moment about y_W | N·m |

### 4.2 Sign conventions (ISO 8855 axes, project slip definitions)
- Forces act **on the tyre/wheel**, expressed in W (x_W forward in the wheel plane, y_W left, z_W up). Driving gives κ > 0, F_x > 0; braking κ < 0, F_x < 0.
- α > 0 when the contact point slides to the right; then **F_y > 0** (left). F_y and α have the same sign, so C, D, K_y > 0 in every formula below.
- The trail t > 0 places F_y behind the contact centre: **M_z = −t·F_y**. For α > 0 (F_y > 0) the moment is negative (clockwise from above), turning the wheel toward its velocity direction: the restoring "self-aligning" torque.
- γ > 0 = top leans right. A leaning tyre pushes toward the side it leans to, so **camber thrust = −C_γ·γ** (C_γ > 0).
- **Source conversion (KL-012).** TNO MF-Tyre / TYDEX .tir files are commonly written in ISO-W with tan α = V_cy/\|V_cx\|, the opposite sign to this project, so α_project = −α_source while F_y keeps its sign; their camber sign must also be checked. This must be confirmed for each source with test T-TY-02 before use, not assumed.

### 4.3 Load-dependent targets
```
df_z  = (F_N − F_N0) / F_N0
μ_x   = μ_x0 · (1 + p_μx · df_z)                          (p_μ < 0: degressive load sensitivity)
μ_y   = μ_y0 · (1 + p_μy · df_z) · (1 − p_γ · γ²)           (camber reduces peak lateral μ)
K_x   = F_N · k_x0 · (1 + p_Kx · df_z)                      (k_x0 = normalised slip stiffness, –)
K_y   = k_y0 · F_N0 · sin( 2·atan( F_N / (p_Ky · F_N0) ) )   (MF 5.2 form: saturating, peaks at F_N = p_Ky·F_N0)
C_γ   = c_γ0 · F_N                                          (N/rad)
```
F_N used here is clamped to [0, F_N,max,model] (§4.10); the clamp raises a telemetry flag, it is never silent.

### 4.4 Pure-slip curves (MF sine–arctan)
For each direction (x with slip s = κ, y with s = tan α):
```
D = μ · F_N
C = 2 − (2/π)·asin(r)                       (from the sliding ratio r = F(∞)/D, 0 < r < 1  →  1 < C < 2)
B = K / (C · D)                              (so that ∂F/∂s at s = 0 equals K)
E = (B·s_m − tan(π/(2C))) / (B·s_m − atan(B·s_m))      (so that the peak sits exactly at s_m)
F₀(s) = D · sin( C · atan( B·s − E·(B·s − atan(B·s)) ) )
```
Validity: the configuration loader **rejects** a parameter set with E ≥ 1 (the curve would lose its single peak) or with r outside (0, 1); it does not clamp silently. Check with the placeholder set of §5: C = 1.410, B = 14.19, E = −1.337 for s_m = 0.10 and K/F_N = 20; the numerically found peak is 1.000·D at s = 0.100 (verified 2026-12-15 by a short Python check).

Lateral with camber:
```
F_y0(q) = F₀_y(q) − C_γ · γ        with q = tan α (or the relaxation state q′, §4.7)
```
The camber term is a vertical shift; the combined-slip step (§4.5) then limits the total. Camber shifting the peak slip (MF S_Hy) is deferred.

### 4.5 Combined slip: normalised slip vector
```
s_x = κ / κ_m ,   s_y = q / tan α_m ,   s = sqrt(s_x² + s_y²)
g(s) = max(0, 1 − s)                                       (camber-thrust fade, see below)
if s < 1e-9:  F_x = K_x·κ ,  F_y = K_y·q − C_γ·γ            (linear limit, avoids 0/0)
else:
   F_x = F₀_x(s·κ_m)      · s_x / s
   F_y = F₀_y(s·tan α_m)  · s_y / s  − C_γ·γ · g(s)
```
- Each force points along its share of the normalised slip, with magnitude taken from its own pure curve at the *combined* normalised slip. Pure slip (s_x or s_y = 0) reproduces §4.4 exactly.
- Envelope: at large combined slip, F_x²/(r_xμ_xF_N)² + F_y²/(r_yμ_yF_N)² → 1 (ellipse); at the peak, the envelope is the μ_x/μ_y ellipse. Test T-TY-07 checks \|F\| never exceeds max(μ_x, μ_y)·F_N.
- Camber thrust: as a first version, camber thrust is **faded out linearly as s goes from 0 to 1** (g(s) = max(0, 1 − s)) and is included before the total-force check. Reason: the real camber contribution at the limit is unknown, and an unfaded constant shift would let F_y exceed μ_y·F_N. This is an ASSUMED modelling choice (dev), listed in §8.
- Upgrade: when combined-slip data exists, replace by MF 5.2 weighting functions G_xα, G_yκ (Pacejka 2012, ch. 4), keeping the pure curves.

### 4.6 Aligning moment (brush-theory trail)
```
α_sl = atan( 3·μ_y·F_N / K_y )                    (slip angle at full sliding, brush model)
t    = t₀ · max(0, 1 − |q| / tan α_sl)            (v1: linear decay of trail to zero at full sliding)
t₀   = a / 3                                       (brush model, parabolic pressure, small slip)
a    ≈ F_N / (2 · p_c · w_c)                       (contact half-length from load ÷ (mean contact pressure × contact width))
M_z  = −t · F_y · sgn(V_cx)                        (F_y after combined slip; sgn blended over 0.5 m/s of backward rolling)
```
- Basis: the brush model with parabolic pressure gives a trail of a/3 at small slip that falls to zero when the whole patch slides (Pacejka 2012, ch. 3). The linear decay is a simplification of the brush curve with the same end points; its exact shape is a candidate for refinement (ESTIMATED, §8).
- Mean contact pressure p_c ≈ inflation pressure is an ASSUMED first approximation (it ignores carcass stiffness). Example: F_N = 2752 N, p_c = 206.8 kPa, w_c = 0.20 m → a ≈ 0.033 m, t₀ ≈ 0.011 m (illustration only).
- Deferred: residual torque M_zr, the F_x·(lateral offset) term in combined slip, and camber moment. These matter for steering feel (force feedback) and are owned jointly with `brake-steering-engineer`.

### 4.7 Relaxation transient and low-speed treatment
Replace the steady-state slips by two states per wheel, the lagged slips κ′ and q′ (= lagged tan α), governed by the first-order contact-patch deflection equations (Pacejka 2012, ch. 7, "single contact point" transient model):
```
σ_κ · dκ′/dt + |V_cx| · κ′ = −V_sx = Ω·R_e − V_cx
σ_α · dq′/dt + |V_cx| · q′ = −V_cy
```
- In steady state these give κ′ = κ and q′ = tan α exactly, so all of §4.4–4.6 is evaluated with (κ′, q′) in place of (κ, tan α).
- **No division by V_cx.** At standstill the equations become dκ′/dt = −V_sx/σ_κ: the state is a tread deflection, so a stopped car on a slope is held by a "spring" force instead of producing infinite slip. This resolves KL-001 for the tyre.
- **Why this also fixes the wheel-spin stability limit (KL-002).** Without relaxation, an explicit wheel update is unstable below v_crit = dt·K_x·R_e²/(2I_w) (PHYSICS_MODEL §2.4); with illustrative values K_x = 20·2752 N, R_e = 0.30 m, I_w = 1.0 kg·m², dt = 1/960 s this is ≈ 2.6 m/s, i.e. the car could not launch cleanly. With relaxation, the wheel and the deflection form an oscillator of natural frequency
  `ω_n = R_e · sqrt( K_x / (σ_κ · I_w) )`
  which with the same numbers and σ_κ = 0.30 m is ≈ 128 rad/s (20 Hz), so ω_n·dt ≈ 0.13, far inside semi-implicit Euler's limit of 2 and ≈ 47 steps per period. These numbers only illustrate scale (I_w and σ_κ are UNKNOWN); T-TY-11/12 re-check with the calibrated values.
- **Low-speed damping.** The \|V_cx\|·κ′ term is the only damping, and it vanishes at standstill, leaving an undamped oscillation (wheel rocking). Add a slip-velocity damping force below a blend speed v_low:
  ```
  w(V) = 1 − smoothstep(0, v_low, |V_cx|)         (1 at standstill, 0 above v_low)
  F_x += −c_x · V_sx · w ,     c_x = 2·ζ_ls · ω_n · I_w / R_e²
  F_y += −c_y · V_cy · w ,     c_y = 2·ζ_ls · ω_ny · m_c ,  ω_ny = sqrt( K_y / (σ_α · m_c) )
  ```
  with ζ_ls the target damping ratio and m_c the mass share of that corner. c_x follows from linearising the wheel–deflection oscillator (derivation: σ_κ κ̈′ = −V̇_sx = −R_e²F_x/I_w with F_x = K_xκ′ + c_x σ_κ κ̇′). This is a **numerical** low-speed treatment, not tyre physics; it is recorded as a calibration in DECISIONS.md (ADR to be written by simulation-engineer) and the total force vector (MF + damping) is scaled back, if needed, to magnitude ≤ max(μ_x, μ_y)·F_N.
- **Update order** (fits PHYSICS_MODEL §4/§2.2): tyre forces at step k use (κ′_k, q′_k); in step 7 velocities (including Ω) are integrated first, then κ′, q′ using the new Ω and contact velocities (semi-implicit; since ADR-323 both at the middle of the step, PHYSICS_MODEL §2.2.1). The states belong to the "tyre transients" row of the state table (§3.1, stage 3).
- Relaxation length vs load: σ ∝ K/(lateral carcass stiffness) in theory, so σ grows with load. v1 keeps σ_κ, σ_α constant (ESTIMATED); load dependence is deferred until any data exists.

### 4.8 Rolling resistance
```
M_y = −f_r · F_N · R_l · tanh(Ω·R_e / v_rr)        (opposes rolling; tanh smooths the sign at standstill)
```
Applied to the wheel spin equation, not as a body force. v_rr is a small smoothing speed (numerical, ASSUMED).

### 4.9 Radii
- Loaded radius R_l = R₀ − F_N / k_z (k_z vertical stiffness: ESTIMATED since ADR-323, `stage2_missing_numbers.md` §2; used for the wheel's own movement, PHYSICS_MODEL §7.16).
- Effective rolling radius: R_e = R₀ − (R₀ − R_l)/3, the common radial-tyre approximation (Pacejka 2012, ch. 7/9). ESTIMATED.

### 4.10 Limits and guards
- F_N ≤ 0 (wheel airborne): all forces and moments are zero; relaxation states decay with their own equations (no reset), so landing does not produce a jump.
- F_N above F_N,max,model = 1.5 × 3900 N (ASSUMED; RR-004 max load × margin for transient spikes): coefficients are evaluated at the clamped load and a flag is logged, because MF load terms extrapolate badly.
- Reversing (V_cx < 0): the definitions use \|V_cx\|; symmetry is tested (T-TY-10), but reversing is not a validated regime.

---

## 5. Parameters

ADR-018 tags. "Dev placeholder" values are ASSUMED round numbers chosen **only to exercise code paths and tests**; they are not estimates of the Michelin tyre and the sim must not be used for handling conclusions until calibration stage C1 replaces them (§6). Physical values with no value at all are UNKNOWN.

| Parameter | Symbol | Unit | Proposed starting value | Origin | Status | Ref |
|---|---|---|---|---|---|---|
| Nominal load | F_N0 | N | 2752 | (1122.6 kg × 9.80665)/4: definition choice, static corner load at min weight | ASSUMED (definition) | RR-001 |
| Max rated load | F_N,max | N | 3900 | Michelin sheet | VERIFIED | RR-004 |
| Model load clamp | F_N,max,model | N | 5850 | 1.5 × F_N,max | ASSUMED | RR-004 |
| Unloaded radius | R₀ | m | 0.305 | size reading 61 cm / 2 | ASSUMED | RR-003 |
| Tread width | w_c | m | 0.20 | size reading 20 cm | ASSUMED | RR-003 |
| Contact pressure | p_c | Pa | 206 800 | = scrutineering inflation pressure | ASSUMED | RR-001 |
| Peak long. μ at F_N0 | μ_x0 | – | 1.0 | dev placeholder | ASSUMED (dev) | — |
| Peak lat. μ at F_N0 | μ_y0 | – | 1.0 | dev placeholder | ASSUMED (dev) | — |
| Load sensitivity of μ | p_μx, p_μy | – | −0.10 | dev placeholder, non-zero so the code path is exercised | ASSUMED (dev) | — |
| Normalised long. slip stiffness | k_x0 | – | 20 | dev placeholder | ASSUMED (dev) | — |
| Normalised cornering stiffness | k_y0 | 1/rad | 20 | dev placeholder | ASSUMED (dev) | — |
| Load of max cornering stiffness | p_Ky | – | 2.0 | dev placeholder (max K_y at 2·F_N0) | ASSUMED (dev) | — |
| Long. stiffness load factor | p_Kx | – | 0 | dev placeholder | ASSUMED (dev) | — |
| Slip ratio at peak | κ_m | – | 0.10 | dev placeholder | ASSUMED (dev) | — |
| Slip angle at peak | α_m | rad | 0.10 | dev placeholder | ASSUMED (dev) | — |
| Sliding ratios | r_x, r_y | – | 0.80 | dev placeholder | ASSUMED (dev) | — |
| Camber μ loss | p_γ | 1/rad² | 0 | no data | UNKNOWN → ASSUMED 0 (dev) | — |
| Camber stiffness | c_γ0 | 1/rad | 0 | no data; camber ignored in v1 (KL proposed, §8) | UNKNOWN → ASSUMED 0 (dev) | — |
| Relaxation lengths | σ_κ, σ_α | m | 0.30 | Pacejka rule of thumb: σ ≈ wheel radius at nominal load | ESTIMATED (passenger-tyre rule; race tyres likely shorter) | RR-027, RR-022 |
| Low-speed blend speed | v_low | m/s | 3 | numerical, chosen above v_crit (§4.7) | ASSUMED (numerical) | — |
| Low-speed damping ratio | ζ_ls | – | 0.5 | numerical | ASSUMED (numerical) | — |
| Rolling-resistance coefficient | f_r | – | UNKNOWN; range to be taken from RR-029 | literature range for car tyres | UNKNOWN | RR-029 |
| Rolling-resistance smoothing speed | v_rr | m/s | 0.1 | numerical | ASSUMED (numerical) | — |
| Vertical stiffness | k_z | N/m | UNKNOWN | gap G-10 | UNKNOWN | — |
| Tyre + wheel mass, spin inertia | m_w, I_w | kg, kg·m² | UNKNOWN | gap G-10 (with suspension/powertrain) | UNKNOWN | — |
| Wet-tyre parameters | — | — | not modelled | deferred | — | RR-003 |

Derived (not stored): B, C, D, E per direction (§4.4), t₀ and α_sl (§4.6), c_x, c_y (§4.7), R_l, R_e (§4.9).

Note: k_z, I_w and f_r are UNKNOWN, which under ADR-018 blocks running the sim; they need ESTIMATED values (from RR-028/4/11 with page references, or a registered measurement method) before Phase 3.

---

## 6. Calibration process while real coefficients are missing

Principle: **calibrate targets, not coefficients.** Every stored value is a physical target (μ, slip at peak, stiffness, sliding ratio); MF factors are always derived. Each stage replaces the previous stage's values and records the change and its source in DECISIONS.md; no stage may compensate a wrong subsystem elsewhere (DB §10.8).

| Stage | Values come from | Tag | Gate before use |
|---|---|---|---|
| **C0 — dev placeholders** (§5) | round numbers | ASSUMED (dev) | Code and tests only; no handling statements |
| **C1 — literature ranges** | Racing-tyre ranges for μ, κ_m, α_m, normalised stiffnesses, load sensitivity, relaxation length, f_r, from RR-027/3/4/5/11, each with page number; pick the mid-range value and keep the range | ESTIMATED | Range and page in the register; sensitivity sweep across the range (T-TY-14) |
| **C2 — vehicle-level calibration** | Cup-car measurements: steady-state lateral acceleration, braking deceleration from speed, launch acceleration, from logged data (AiM/MoTeC data from a team or Mazda Motorsports driver programme, or published series data) — none registered yet | ESTIMATED (calibrated) | Only μ-level and load sensitivity are fitted here, because these vehicle tests cannot separate tyre shape from suspension; each fit recorded as a calibration ADR |
| **C3 — tyre data** | Michelin data on request, or TTC data (if a member school; local only; proxy for shapes/trends) | ESTIMATED (TTC proxy) or VERIFIED (Michelin) | Licence checked; sign convention converted (KL-012); switch to full MF 5.2/6.1 if the data supports it |

Python fit (owner: `python-developer`, tool proposed at `tools/tyre/`):
1. `tyre_model.py` — reference implementation of §4 in NumPy (pure function, same equations as C++; used as the test oracle in T-TY-01…10).
2. `fit_targets.py` — C1: converts a target table (with ranges) to MF factors, checks E < 1 and 0 < r < 1, plots curves at 0.5, 1.0, 1.5 × F_N0 (MP §9 plots).
3. `fit_vehicle.py` — C2: runs the headless sim through steady-state cornering and braking scenarios and fits μ_y0, μ_x0, p_μ with `scipy.optimize.least_squares` to measured accelerations, with bounds from the C1 ranges. Reports residuals and parameter correlation; a fit that hits a bound is reported, not accepted.
4. `fit_data.py` — C3: least-squares fit of MF factors to force/slip data per load, then of the load-dependence factors; residual plots per load and camber.

Sensitivity first: before C2, a one-at-a-time sweep (±range) of each tyre target on lap-independent metrics (steady-state a_y, understeer gradient, braking distance) ranks which tyre values matter most; this feeds T3 (unknowns ranked by effect).

---

## 7. Tyre test plan

All tests run on the isolated tyre function (no vehicle) unless stated; the Python reference (§6.1) gives the expected values. Owner: `testing-engineer`. Tolerances are on the C++ vs Python reference (1e-9 relative) unless a physical tolerance is given.

| Id | Test | Inputs | Expected behaviour | Pass criteria |
|---|---|---|---|---|
| T-TY-01 | Pure lateral curve | α ∈ [−0.5, 0.5] rad, κ = 0, γ = 0, F_N = F_N0 | odd function; slope K_y at 0; peak μ_y·F_N at α = atan(tan α_m); tends to r_y·D | peak within 0.5 % in value and slip; slope within 0.5 %; F_y(−α) = −F_y(α) to 1e-12 |
| T-TY-02 | Sign (with T-SIGN-2) | contact velocity to the right of heading | α > 0, F_y > 0, M_z < 0 | exact signs |
| T-TY-03 | Pure longitudinal curve | κ ∈ [−1, 1], α = 0 | odd; slope K_x; peak μ_x·F_N at κ_m; κ = −1 (locked) gives ≈ −r_x·μ_x·F_N | as T-TY-01 |
| T-TY-04 | Load sensitivity | F_N ∈ {0.25, 0.5, 1, 1.5, 2} × F_N0 | peak/F_N falls with load (p_μ < 0); K_y follows the sin-atan law; F_y peak still rises with load | each value within 0.5 % of formula; F_y,peak monotonic in F_N |
| T-TY-05 | Zero / negative load | F_N = 0, −100 N | all outputs 0, no NaN | exact 0 |
| T-TY-06 | Overload clamp | F_N = 1.2 × F_N,max,model | evaluated at clamp, flag set | flag true, finite outputs |
| T-TY-07 | Combined slip envelope | grid κ ∈ [−1, 1] × α ∈ [−0.5, 0.5] | \|F\| ≤ max(μ_x, μ_y)·F_N everywhere, also below v_low with the damping term (it is clamped, §4.7); pure-slip edges equal T-TY-01/03; F_x falls when α added at fixed κ and vice versa | bound holds to 1e-9; edges equal to 1e-12; monotonic reduction |
| T-TY-08 | Combined-slip quadrant symmetry | (κ, α) → (κ, −α) and (−κ, α) | F_y odd in α, F_x odd in κ | 1e-12 |
| T-TY-09 | Camber (when c_γ0 ≠ 0) | γ = ±0.05 rad at α = 0 | F_y = −C_γ·γ, faded to 0 at s ≥ 1 | exact sign and value |
| T-TY-10 | Aligning torque | α sweep | M_z = −t·F_y; t = a/3 at α → 0; M_z = 0 at and beyond α_sl; sign opposite to F_y | 0.5 % / exact sign |
| T-TY-11 | Relaxation step response | V_cx = 20 m/s, step in V_cy | q′ rises as 1 − exp(−V_cx t / σ_α); 63 % after distance σ_α | 63 % point within 1 % of σ_α travelled (at dt and dt/4) |
| T-TY-12 | Standstill hold | car on a 5 % slope, brakes on, V = 0 | no creep beyond deflection; no growing oscillation; velocity decays below 1e-3 m/s within 2 s | max displacement < 0.01 m; energy non-increasing after 0.5 s |
| T-TY-13 | Launch from rest (vehicle) | full throttle from V = 0 | no NaN, no sign flip of κ′ chatter; v_crit (§4.7) below v_low | κ′ changes sign at most once; repeat at dt/2, dt/4 converges (T-NUM-2) |
| T-TY-14 | Parameter sensitivity sweep | each C1 target at min/mid/max | monotonic, finite results; ranking table produced | report generated; no NaN |
| T-TY-15 | Rolling resistance | coast-down at constant F_N, no drive | decel from M_y only = f_r·g·(F_N/m-share) at speed; no reversal at stop | within 1 %; Ω does not change sign |
| T-TY-16 | Timestep independence of tyre transient | T-TY-11 at dt, dt/2, dt/4, dt/8 | first-order convergence | error ratio 1.8–2.2 per halving |

Plots required by MP §9 come from the same runs: F_y–α and F_x–κ at several loads, peak force vs load, combined-slip envelopes (F_x–F_y for constant α, constant κ), and a placeholder-vs-calibrated comparison.

Validation against the real car (DB §6 "tyre slip", "combined slip") is **not possible** at present: there is no measured data for this tyre. TEST_RESULTS must say so rather than report a pass.

---

## 8. Limitations and deferred items

| Item | Status | Why | Re-open when |
|---|---|---|---|
| All tyre coefficients are dev placeholders | OPEN | no data (G-01) | C1 / C2 / C3 |
| Camber ignored in v1 (c_γ0 = p_γ = 0) | OPEN (proposed KL) | no camber data; yet Michelin's camber limits show it matters | TTC proxy trends or Michelin data |
| Camber thrust faded with combined slip (g(s)) | ASSUMED | keeps F_y within μ_y·F_N; true behaviour unknown | camber data |
| Combined slip by normalised slip, not MF weighting functions | ACCEPTED | no combined data | combined-slip data |
| Linear trail decay; no residual torque, no F_x lateral-offset term | OPEN | limits force-feedback fidelity | with brake-steering engineer, FFB work |
| Constant relaxation lengths | OPEN | no data | data or literature load law |
| Low-speed damping is numerical | ACCEPTED (to be recorded in DECISIONS) | standstill stability | — |
| **Temperature** (grip vs carcass/tread temperature, warm-up) | DEFERRED (DB roadmap stage 8) | no thermal data for this compound; a thermal model with invented coefficients would add error, not realism | thermal data, or a registered generic model plus validation data |
| **Pressure** (stiffness and μ vs pressure; MF 6.1 has terms) | DEFERRED | no data; only the legal band (RR-004, RR-001) is known | pressure-sweep data |
| **Wear / degradation** | DEFERRED | no data | stint data |
| Wet tyre and wet track | DEFERRED | no data; one surface first | — |
| Speed dependence of μ, surface texture | DEFERRED | track model and data needed | — |
| Vertical tyre model (stiffness, damping, footprint over kerbs) | OPEN | k_z UNKNOWN; single-point contact | suspension stage 4 |
| Reversing | not validated | — | — |

---

## 9. Plain-language summary (for the owner)

A tyre makes force only by **slipping a little**. Steer the wheel and the rubber in the contact patch is dragged sideways relative to where the wheel points: that angle is the *slip angle*. Spin the wheel faster or slower than the car is moving: that is the *slip ratio*. At small slip, force grows in a straight line (the slope is the *stiffness*). As slip grows, more of the patch starts sliding, the force levels off at a peak (set by the friction coefficient μ times the load on the tyre), then drops a little once everything is sliding. Plot it and you get the familiar hump-shaped curve.

The **Magic Formula** is a curve-fitting equation, `D·sin(C·atan(B·x − …))`, that draws that hump very well. It is not physics by itself: its numbers have to come from testing the actual tyre on a machine. Michelin has never published such numbers for the MX-5 Cup tyre, and the only racing-tyre test data we could find (the Formula SAE consortium's) is for much smaller tyres and may only be used for academic projects. So instead of pretending, we describe the curve with numbers an engineer can reason about — peak grip, the slip where the peak happens, the initial slope, how much grip remains when sliding — and the code turns them into the Magic Formula's B, C, D, E. Today those numbers are labelled placeholders; they will be replaced step by step from books, from real Cup-car data logs, and from tyre data if we can get it.

Three other ideas in the model:
- **Load sensitivity:** doubling the load on a tyre does *not* double its grip; the grip per newton falls. That is why weight transfer in a corner costs total grip, and why anti-roll bars change the balance.
- **Combined slip:** a tyre that is braking hard has less sideways grip left (the "friction circle"). We share the available grip according to how far along each slip the tyre is.
- **Relaxation length:** after a sudden steering input, the tyre needs to roll some distance (tens of centimetres) before the force builds up, because the rubber has to deflect first. We model that deflection as a small spring-like state. Bonus: it also solves a nasty numerical problem — the slip formulas divide by the car's speed, which is zero when parked — so the parked car is now held by the "spring" of the rubber instead of blowing up.

What is deliberately left out: tyre temperature, pressure and wear. Real Cup tyres change a lot with heat, but without data any formula would just be a guess dressed up as realism.

---

## 10. Proposed register entries (for `technical-researcher`; not applied) *(Register ids assigned 2026-12-15 by technical-researcher; see `docs/RESEARCH_REGISTER.md`.)*

| Id (proposed) | Title | Author / org | URL | Primary/secondary | Reliability | Use |
|---|---|---|---|---|---|---|
| RR-021 | FSAE Tire Test Consortium (data and participant agreement) | Calspan / FSAE TTC (E. M. Kasprzak, agreement PDF 2018-06-07) | https://millikenresearch.com/fsaettc.html ; https://calspan.com/automotive/fsae-ttc | Primary (data) | High for FSAE tyres; proxy only here | C3 proxy; licence terms (no commercial use, no redistribution, credit) |
| RR-027 | Tire and Vehicle Dynamics, 3rd ed. | H. B. Pacejka (Butterworth-Heinemann, 2012) | — (book) | Secondary (textbook) | High (theory) | MF equations, brush model, relaxation equations, R_e approximation |
| RR-028 | Race Car Vehicle Dynamics | W. F. Milliken, D. L. Milliken (SAE, 1995) | — (book) | Secondary | Medium-high | C1 ranges (with page numbers when read) |
| RR-030 | The Racing & High-Performance Tire | P. Haney (TV Motorsports/SAE, 2003) | — (book) | Secondary | Medium | C1 ranges; temperature/pressure background |
| RR-031 | TMeasy tyre model papers | G. Rill | to be located | Secondary | Medium-high | Alternative model; data-light parameterisation |
| RR-023 | Magic Formula Tyre Library | T. Teasdale (GitHub teasit) | https://github.com/teasit/magic-formula-tyre-library | Tool | — | GPL-3.0; reference only |
| RR-026 | MFeval | M. Furlan (MathWorks File Exchange 63618) | https://www.mathworks.com/matlabcentral/fileexchange/63618-mfeval | Tool | — | Independent MF reference evaluator; licence to read |
| RR-024 | Pacejka-tire-model (rejected source) | JyNing04 / BrianN92 (GitHub) | https://github.com/JyNing04/Pacejka-tire-model | Tool | Low (coefficients of unknown origin) | Not used; recorded so it is not picked up later |
| RR-025 | sim_vehicle_dynamics | TUM FTM (GitHub) | https://github.com/TUMFTM/sim_vehicle_dynamics | Tool | — | LGPL-3.0; passenger tyre; not used for values |
| RR-022 | "Relaxation length" (rule of thumb σ ≈ wheel radius; reported 0.12–0.45 m) | Wikipedia, citing Pacejka | https://en.wikipedia.org/wiki/Relaxation_length | Tertiary | Low | Only until RR-027 page is cited directly |
| RR-029 | Fundamentals of Vehicle Dynamics (rolling resistance chapter) | T. D. Gillespie (SAE, 1992) | — (book) | Secondary | Medium-high | f_r range (to be read; no value taken yet) |

Sources sought, not found: any Michelin or Mazda Motorsports force/moment, mass, stiffness or construction data for the 20/61-17; any open racing-slick .tir file with known origin.

## 11. Proposed parameter changes (for `config/vehicle/mx5_cup_2026.json`; not applied)

Add a `tyre` block with the parameters of §5 (value, unit, status, ref, confidence, notes), one shared set for all four corners (RR-003: same tyre all round). Specifically:
- VERIFIED: `tyre.load_max = 3900 N` (RR-004); pressures and camber limits already in VEHICLE_SPECIFICATION §5.
- ASSUMED (definition): `tyre.load_nominal = 2752 N` (RR-001 mass / 4).
- ASSUMED: `tyre.radius_unloaded = 0.305 m`, `tyre.width = 0.20 m` (size reading, RR-003); already listed as ASSUMPTION in VEHICLE_SPECIFICATION.
- ASSUMED (dev placeholder): all MF target values of §5, with `notes: "dev placeholder, not Michelin data, replace in calibration C1"`.
- ESTIMATED: `tyre.relaxation_length_long = tyre.relaxation_length_lat = 0.30 m` (RR-027 rule of thumb, via RR-022 until the book page is cited).
- UNKNOWN (must be filled before Phase 3): `tyre.vertical_stiffness`, `tyre.rolling_resistance_coeff`, `wheel.mass`, `wheel.spin_inertia`.
- Proposed new KNOWN_LIMITATIONS entries (for `simulation-engineer`): "Camber has no effect on tyre forces in v1"; "Low-speed tyre damping is a numerical treatment" (closes KL-001 for the tyre once tested); "Tyre coefficients are dev placeholders".

## 12. Outstanding questions
1. Is the owner's university a FSAE TTC member? If so, the TTC agreement PDF must be read to decide whether coefficients *derived* from TTC data may be stored in this repository.
2. Can Mazda Motorsports / Flis / Michelin Motorsport supply force-and-moment data, or at least tyre mass, inertia, loaded radius and vertical stiffness, for the 20/61-17 H?
3. Is any Cup-car data log (lateral g in steady corners, braking from a known speed) obtainable for calibration stage C2?
4. Naming conflict "Pilot Sport Competition" (RR-003) vs "Pilot Sport Cup^T H1" (RR-004): same product? (technical-researcher)
5. Is the tyre a full slick or patterned? Affects which literature ranges apply in C1.
