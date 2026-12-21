# Vehicle dynamics: rigid body, mass properties, weight transfer

Owner: `vehicle-dynamics-researcher`. Status: **Phase 1 research draft v0.1 (2026-12-15)**. Brief: DIRECTOR_BRIEF §4.1 (vehicle dynamics), §4.4 (weight transfer), §6 (validation), §12 T4; MASTER_PROMPT §8, §20.
Companion docs: [`suspension.md`](suspension.md) (elastic paths, roll stiffness), [`aerodynamics.md`](aerodynamics.md) (aero loads). Conventions are those of [`PHYSICS_MODEL.md`](../PHYSICS_MODEL.md) §1 (ISO 8855, SI, wheel order FL, FR, RL, RR) and are not repeated here.

Status vocabulary (ADR-018): **VERIFIED · PUBLISHED-INCOMPLETE · ESTIMATED · ASSUMED · UNKNOWN**. RR-xxx = registered source; **RR-P-xx** = source proposed in this doc for registration (§9), not yet in `RESEARCH_REGISTER.md`.

Four things are kept apart throughout:
- **Car:** what the real ND2 Cup car is documented to do.
- **Theory:** what the equations predict.
- **Sim:** what the code will do (nothing yet: no C++ exists).
- **Unverified:** everything else, labelled.

---

## 1. Summary of recommendations

1. **Equations of motion:** a single 6-DOF rigid body (Newton–Euler, unit quaternion) from stage 1, as PHYSICS_MODEL §3 already sets out. Linear momentum is integrated in the earth frame and angular momentum in the body frame.
2. **Support of the body:** from stage 1 the body rests on **four corner force elements**, each a spring–damper at the equivalent ride rate (suspension and tyre in series). Wheel loads then *come out of* the dynamics instead of being computed from an algebraic load-transfer formula. Why: a 6-DOF body needs a vertical, roll and pitch restoring mechanism anyway, and an algebraic transfer formula fed by the current acceleration creates an algebraic loop (§4.5). The algebraic formulas in §4 become **test oracles**, not the model.
3. **Mass properties:** total mass is the regulation minimum (RR-001). CG height and inertias are **ESTIMATED** from one registered empirical relation (Allen et al. 2003, RR-019) and cross-checked against a second, independent relation (the dynamic index, RR-028). Each is run with a sensitivity band (§3).
4. **Staging (§5):** S1 6-DOF body on four corner springs → S2 + wheel spin and longitudinal → S3 + lateral tyres and steering → S4 sprung/unsprung split (four-corner suspension, [`suspension.md`](suspension.md)) → S5 kinematic upgrades (roll centres, camber gain) only when a test shows they change a measurable result.

---

## 2. Rigid-body equations of motion (6-DOF Newton–Euler)

### 2.1 State and frames
Per PHYSICS_MODEL §3.1: $\mathbf p_E$ is the CG position (E frame, m), $\mathbf q_{EB}$ the unit quaternion body→earth, $\mathbf v_E$ the CG velocity (E frame, m/s) and $\boldsymbol\omega_B=(p,q,r)$ the angular velocity (B frame, rad/s). $\mathbf R_{EB}$ is the rotation matrix of $\mathbf q_{EB}$ ($\mathbf v_E=\mathbf R_{EB}\mathbf v_B$).

### 2.2 Equations

$$m\,\dot{\mathbf v}_E=\mathbf R_{EB}\,\mathbf F_B+m\,\mathbf g_E$$
$$\mathbf I_B\,\dot{\boldsymbol\omega}_B+\boldsymbol\omega_B\times(\mathbf I_B\,\boldsymbol\omega_B)=\mathbf M_B$$
$$\dot{\mathbf p}_E=\mathbf v_E,\qquad \dot{\mathbf q}_{EB}=\tfrac12\,\mathbf q_{EB}\otimes(0,\boldsymbol\omega_B)$$

| Symbol | Meaning | Unit |
|---|---|---|
| $m$ | total vehicle mass (stage S1–S3); sprung mass $m_s$ from S4 | kg |
| $\mathbf g_E$ | gravity, $(0,0,-g)$, $g=9.80665$ | m/s² |
| $\mathbf F_B$ | sum of external forces except gravity, in B | N |
| $\mathbf M_B$ | sum of external moments about the CG, in B | N·m |
| $\mathbf I_B$ | inertia tensor about the CG, body axes | kg·m² |
| $\otimes$ | quaternion product | — |

Force assembly (all vectors in B, $\mathbf r_i$ = point of application relative to the CG):

$$\mathbf F_B=\sum_{i=0}^{3}\mathbf F_{c,i}+\mathbf F_{aero},\qquad \mathbf M_B=\sum_{i=0}^{3}\mathbf r_i\times\mathbf F_{c,i}+\mathbf r_{aero}\times\mathbf F_{aero}+\mathbf M_{aero}$$

$\mathbf F_{c,i}$ is the total force passed into the body at corner $i$: the vertical corner-element force plus the tyre $F_x,F_y$ rotated from $W_i$ to B. Where tyre forces are applied matters (§4.3):
- **S1–S3:** apply tyre $F_x, F_y$ at the contact point and the vertical corner force at the corner. Then all lateral load transfer is "geometric through the ground plane". This equals a roll centre at ground level, and the corner springs carry the whole roll moment.
- **S5:** apply tyre lateral force at the roll-centre height. This reproduces the geometric (jacking) path.

Inertia tensor:

$$\mathbf I_B=\begin{pmatrix}I_{xx}&0&-I_{xz}\\0&I_{yy}&0\\-I_{xz}&0&I_{zz}\end{pmatrix}$$

Left/right symmetry makes $I_{xy}=I_{yz}=0$ (ASSUMED: the driver sits on the left and is not on the centreline, see §3.4). $I_{xz}$ is UNKNOWN and set to 0 (ASSUMED). It couples roll and yaw. For passenger cars it is usually reported as small relative to $I_{xx}$, $I_{zz}$, but no registered value exists for this car.

### 2.3 Assumptions and validity
- The body is rigid: no chassis torsional compliance. The Cup car has a welded-in cage; frame compliance is UNKNOWN and would only matter for LLTD fine-tuning.
- The mass is constant during a run. Fuel burn is about 0.75 kg/L × fuel used (fuel density ASSUMED). It is a later option (DB §4 "fuel mass").
- The earth is flat and non-rotating (KL-011).
- **Valid** for all speeds and attitudes, because the equations themselves have no small-angle or speed limit. The limits come from the force models (tyre slip at low speed, KL-001).

### 2.4 Integration notes (for `simulation-engineer`)
- The gyroscopic term $\boldsymbol\omega\times\mathbf I\boldsymbol\omega$ is small for a car: yaw rates under about 1.5 rad/s and $I_{xx}\ll I_{zz}$. It is still kept, because dropping it breaks the torque-free-spin test T-NUM-1.
- The stiffest coupled mode at S1 is the corner-element ride mode, about 2–3 Hz (§4 of [`suspension.md`](suspension.md)). From S4 it is wheel hop: $\omega=\sqrt{(k_w+k_t)/m_u}$. For any tyre rate $k_t\le 10^6$ N/m and $m_u\ge 25$ kg, $\omega\,\Delta t\le 0.22$ at $\Delta t=1/960$ s. That is well inside the symplectic-Euler stability limit $\omega\Delta t<2$. Bump stops can be stiffer, so they are rechecked in T-NUM-2 (KL-002).

---

## 3. Mass properties

### 3.1 Total mass and longitudinal CG
| Parameter | Value | Unit | Status | Source / method |
|---|---|---|---|---|
| $m$ (race mass incl. driver, fuel, ballast) | 1122.6 | kg | ASSUMED (car at the 2475 lb minimum) | RR-001 3.13.1 |
| Front axle load fraction $W_f/W$ | 0.52 | — | ASSUMED (road car value; the Cup car with driver and ballast is UNKNOWN) | RR-005 |
| $a$ = CG to front axle $= L\,W_r/W$ | 1.109 | m | ESTIMATED (derived) | RR-001, RR-005 |
| $b$ = CG to rear axle $= L\,W_f/W$ | 1.201 | m | ESTIMATED (derived) | RR-001, RR-005 |
| $L$ wheelbase | 2.310 | m | VERIFIED (limit) | RR-001 3.4.4 |
| $t_f$, $t_r$ track | 1.495, 1.505 | m | VERIFIED (limits); real tracks depend on wheel offset and camber | RR-001 3.4.2–3 |

Cup cars are corner-weighted at the track, and teams' corner-weight sheets are the best possible source for $W_f/W$. **This is the single most valuable cheap measurement** if the owner can get access to a car or a team setup sheet (SOUGHT (register 'not obtained' list) placeholder).

### 3.2 CG height $h$
**Car:** not published. NHTSA does not rate the ND MX-5 for rollover (2016, 2017 and 2019 model years are all "Not Rated", RR-020), so no static stability factor exists to back out $h=t/(2\,SSF)$.

**Candidate methods**, from most to least preferred:
1. **Measurement (axle-lift method).** Raise the rear axle by angle $\theta$ and measure the front-axle load increase $\Delta W_f$:
   $$h=r_l+\frac{L\,\Delta W_f}{W\tan\theta}$$
   where $r_l$ is the loaded wheel radius (m), $W=mg$ (N) and $\theta$ is in rad. The suspension must be locked (a standard method, e.g. Gillespie 1992, RR-029). Needs a car.
2. **Registered regression (Allen et al. 2003, RR-019):** fitted to 407 NHTSA-measured vehicles (cars, vans, pickups, SUVs pooled):
   $$h\,[\mathrm{ft}]=0.3891\,H_r\,[\mathrm{ft}]+0.0113,\qquad R^2=0.83$$
   where $H_r$ is roof height. For $H_r$ = 1.15–1.235 m (road car 1.235 m, RR-005; the Cup car is lowered by an UNKNOWN amount, so 1.15 m is an ASSUMED lower end), this gives **$h$ = 0.451–0.484 m**.
3. **Lumped-mass build-up:** $h=\sum m_j z_j/\sum m_j$ over engine, gearbox, body, driver, fuel, cage, ballast and unsprung masses. Most component masses and heights are UNKNOWN, so today this would be guesswork. It is listed only as the method to use once component data exists.

**Recommendation:** $h$ = **0.45 m, ESTIMATED, low confidence**, from method 2 at the lowered-roof end. Run sensitivity at 0.40 / 0.45 / 0.50 m. Reasons the regression may read high for this car: the fleet is dominated by taller, softer vehicles; the Cup car has no interior trim, sits lower and carries ballast where the team puts it. Reasons it may read low: the cage. **Do not tune $h$ to make a handling result look right** (DB §10.8). It changes only if one of methods 1 or 3 gives data.

### 3.3 Moments of inertia
**Car:** no published values (G-02).

**Method A, registered regression (RR-019, Tables 2–4).** Base-10 logs, $\ell$ wheelbase [ft], $T_w$ mean track [ft], $H_r$ roof height [ft], $W_t$ weight [lb]:

$$\log I=k_1+k_2\log\ell+k_3\log T_w+k_4\log H_r+k_5\log W_t$$

| Axis | $k_1$ | $k_2$ | $k_3$ | $k_4$ | $k_5$ | $R^2$ | std. error (log₁₀) |
|---|---|---|---|---|---|---|---|
| Roll $I_{xx}$ | −2.1363 | −0.1596 | 1.9404 | 0.3629 | 0.9421 | 0.915 | 0.0489 (×/÷ 1.12) |
| Pitch $I_{yy}$ | −2.0024 | 1.5315 | 0.2526 | 0.1009 | 1.0206 | 0.957 | 0.0395 (×/÷ 1.10) |
| Yaw $I_{zz}$ | −1.7797 | 1.4316 | 0.3811 | 0.0188 | 0.9800 | 0.965 | 0.0340 (×/÷ 1.08) |

The paper does not state the output unit explicitly. Its Table 6 labels inertia "ft lbs sec" (ft·lbf·s² = slug·ft²), which is consistent with the US inputs, so **slug·ft² is ASSUMED**. Multiply by 1.355818 to get kg·m².

Inputs: $\ell$ = 2.310 m, $T_w$ = 1.500 m, $W_t$ = 2475 lb, $H_r$ = 1.15–1.235 m.

| | Regression output (slug·ft²) | kg·m² | ±1 std. error band (kg·m²) |
|---|---|---|---|
| $I_{xx}$ | 297–305 | **403–413** | 360–462 |
| $I_{yy}$ | 1099–1107 | **1491–1501** | 1360–1645 |
| $I_{zz}$ | 1202–1203 | **1629–1632** | 1508–1763 |

**Method B, independent cross-check (dynamic index, RR-028):** $DI=k_z^2/(ab)$ with $I_{zz}=m\,k_z^2$. Milliken & Milliken report $DI\approx 1$ as typical for road cars (page to be confirmed on registration). $DI=1$ gives $I_{zz}=m\,a\,b$ = **1495 kg·m²**; $DI$ = 0.8–1.2 gives 1196–1794 kg·m².

The two methods agree within 9 %. That supports both the slug·ft² reading and the magnitude.

**Recommendation (ESTIMATED, low–medium confidence):** $I_{xx}$ = 410, $I_{yy}$ = 1500, $I_{zz}$ = 1600 kg·m² about the total-vehicle CG. Sensitivity runs use the ±1 std. error bands. They describe the whole vehicle including unsprung masses; S4 needs sprung-mass values (§3.5).

**Limitations of the regression:**
- The data are pooled across vehicle classes (no car-only fit exists in the paper) and come from NHTSA measurements up to about 1998.
- A light two-seat roadster with a cage and ballast lies near the edge of the dataset.
- The paper itself reports roll as the least reliable axis.

### 3.4 Driver offset
The driver (~75–100 kg, ASSUMED range) sits left of centre. The regulation minimum includes the driver, and ballast is often placed to the right. The lateral CG offset $y_{cg}$ is UNKNOWN and is ASSUMED to be 0 m; corner-weight data would fix it. A non-zero $y_{cg}$ gives left/right asymmetric cornering, which test T-VD-3 would detect.

### 3.5 Sprung / unsprung split (S4)
With unsprung mass $m_{u,i}$ at height $z_{u,i}$ (wheel centre ≈ loaded radius):

$$m_s=m-\sum m_{u,i},\qquad h_s=\frac{m\,h-\sum m_{u,i}z_{u,i}}{m_s}$$
$$I_{s,xx}=I_{xx}-\sum m_{u,i}\big[(y_i)^2+(z_{u,i}-h)^2\big]-m_s(h_s-h)^2$$

(parallel-axis theorem, unsprung masses treated as point masses; analogous expressions for $I_{s,yy}$ and $I_{s,zz}$). Unsprung masses are UNKNOWN (see [`suspension.md`](suspension.md) §6).

---

## 4. Weight transfer

### 4.1 Static loads
$$F_{N,f}^{0}=\frac{m g\,b}{2L},\qquad F_{N,r}^{0}=\frac{m g\,a}{2L}\qquad(\text{per wheel, symmetric car})$$

With the values above: 2862 N front and 2642 N rear per wheel. Both are under the tyre's 3900 N rating (RR-004). Dynamic loads in braking and cornering will exceed 3900 N on the loaded wheel; the Michelin figure is "static + dynamic", and the meaning of exceeding it is a tyre-engineer question.

### 4.2 Longitudinal (steady $a_x$, rigid-body result)
Total load moved from rear to front axle (positive in braking, $a_x<0$):

$$\Delta F_{z,x}=-\frac{m\,a_x\,h}{L}\quad[\mathrm N]$$

About 2145 N per g at $h$ = 0.45 m. **This total does not depend on the suspension.** Anti-dive and anti-squat geometry only split it between the links (geometric) and the springs (elastic). That changes the pitch angle, not the steady axle loads. ND anti-geometry is UNKNOWN, so S1–S4 take it as 0 % (ASSUMED). The consequence is a pitch angle that is likely too large under braking; the axle loads are unaffected.

Aero drag applied above ground also adds a pitch moment $F_D h_D$ (see [`aerodynamics.md`](aerodynamics.md)).

### 4.3 Lateral (steady $a_y$)
Total (both axles), positive $a_y$ = left turn, load moves to the right (outer) wheels:

$$\Delta F_{z,f}t_f+\Delta F_{z,r}t_r=m\,a_y\,h\quad[\mathrm{N\cdot m}]$$

That is about 3300 N per g (averaged over a 1.50 m track) at $h$ = 0.45 m. Per axle, with sprung mass $m_s$ at height $h_s$, roll-centre heights $h_{rf}$, $h_{rr}$, roll-axis height under the sprung CG $h_{ra}=h_{rf}+(h_{rr}-h_{rf})\,a_s/L$, and $h'=h_s-h_{ra}$:

$$\phi=\frac{m_s\,a_y\,h'}{K_{\phi f}+K_{\phi r}-m_s\,g\,h'}\quad[\mathrm{rad}]$$

$$\Delta F_{z,f}=\frac{1}{t_f}\Big[\underbrace{K_{\phi f}\,\phi}_{\text{elastic}}+\underbrace{m_s a_y\frac{b_s}{L}h_{rf}}_{\text{geometric}}+\underbrace{m_{uf}\,a_y\,z_{uf}}_{\text{unsprung}}\Big]$$

$$\Delta F_{z,r}=\frac{1}{t_r}\Big[K_{\phi r}\,\phi+m_s a_y\frac{a_s}{L}h_{rr}+m_{ur}\,a_y\,z_{ur}\Big]$$

| Symbol | Meaning | Unit |
|---|---|---|
| $\Delta F_{z,f}$, $\Delta F_{z,r}$ | load added to the outer wheel (removed from the inner) on each axle | N |
| $K_{\phi f}$, $K_{\phi r}$ | axle roll stiffness (springs + ARB, tyre in series), [`suspension.md`](suspension.md) §4 | N·m/rad |
| $a_s$, $b_s$ | sprung-CG distances to front and rear axles | m |
| $m_{uf}$, $m_{ur}$ | unsprung mass per axle (both wheels) | kg |
| $z_{uf}$, $z_{ur}$ | unsprung CG height (≈ loaded radius) | m |
| $\phi$ | body roll angle, ISO sign (left turn ⇒ $\phi>0$, right side down) | rad |

Formulation after Milliken & Milliken (ride and roll rates chapter) and Gillespie (cornering chapter) (RR-028, RR-029; chapter and page to confirm on registration). The $-m_s g h'$ term is the gravity contribution from the sprung CG moving sideways as the body rolls.

**Lateral load-transfer distribution:** $LLTD=\Delta F_{z,f}/(\Delta F_{z,f}+\Delta F_{z,r})$. It is the main steady-state balance tuning lever (front ARB adjustable, RR-002).

**Consistency check (exact; used as test T-VD-5):** the three terms on both axles must add to $m\,a_y\,h$ when $\phi$ is small. This ties the suspension model to the rigid-body model: if they disagree, mass or heights are double-counted.

### 4.4 Transient
Under transient roll and pitch, the corner dampers add $c\,\dot z$ terms. The corner model produces them naturally (S1+), while the algebraic formulas above do not. Tests compare against the formulas in the steady state only.

### 4.5 Why the formulas are not the model
If $F_N$ is computed from $a_x$ and $a_y$, and $a_x$ and $a_y$ depend on tyre forces that depend on $F_N$, step $k$ needs its own result. The common workarounds (use $a_{k-1}$, iterate, or low-pass filter) each add a lag or a tuning constant, and the low-pass filter is a hidden tuning constant (DB §10.8). The corner-element model has no loop: loads come from spring deflection, which is a state. That is why recommendation 2 (§1) uses it.

---

## 5. Staged plan (MASTER_PROMPT §8 mapped)

| Stage | Adds | Model | Pass gate (tests in §7) |
|---|---|---|---|
| **S1 rigid body** | 6-DOF body, gravity, four corner spring–dampers to a flat ground plane, no tyres (corners held laterally by an ASSUMED stiff "parking" constraint for the test only) | §2, corner rate = equivalent ride rate (suspension.md §4.2) | T-NUM-1..5, T-VD-1 (static loads), T-VD-2 (ride frequency) |
| **S2 longitudinal** | wheel spin $\Omega_i$, engine/driveline torque (powertrain doc), brakes, drag, rolling resistance, $F_x(\kappa,F_N)$ | tyre longitudinal model (tyre doc) | T-VD-4 (longitudinal transfer); acceleration and braking tests from the powertrain and brake docs |
| **S3 lateral** | steering, $F_y(\alpha,F_N)$, combined slip | tyre doc; steering doc | T-VD-3 (constant radius), T-VD-5 (LLTD consistency), steering transient |
| **S4 four-corner suspension** | sprung/unsprung split, per-corner travel, coil + helper + bump stop, dampers, ARBs, tyre vertical spring | [`suspension.md`](suspension.md) §3–§5 | T-SUS-1..8 |
| **S5 kinematics** | roll centres (tyre forces applied at RC height), linear camber gain, bump steer | suspension.md §7 | only if a sensitivity run shows a change larger than the uncertainty of the data it uses (DB §10.15) |

From S4 the "corner element" of S1 becomes suspension plus tyre in series. The S1 equivalent rate is the S4 series rate, so S1 results must be reproduced in S4 statics (test T-SUS-1).

---

## 6. Parameter table

| Parameter | Symbol | Value | Unit | Status | Ref |
|---|---|---|---|---|---|
| Mass | $m$ | 1122.6 | kg | ASSUMED | RR-001 |
| Front load fraction | $W_f/W$ | 0.52 | — | ASSUMED | RR-005 |
| Wheelbase | $L$ | 2.310 | m | VERIFIED (limit) | RR-001 |
| Tracks | $t_f, t_r$ | 1.495, 1.505 | m | VERIFIED (limit) | RR-001 |
| CG height | $h$ | 0.45 (sens. 0.40–0.50) | m | ESTIMATED, low | RR-019 |
| Lateral CG offset | $y_{cg}$ | 0 | m | ASSUMED | — |
| Roof height (Cup) | $H_r$ | 1.15–1.235 | m | ASSUMED (lower end); 1.235 VERIFIED road | RR-005 |
| Roll inertia | $I_{xx}$ | 410 (360–462) | kg·m² | ESTIMATED | RR-019 |
| Pitch inertia | $I_{yy}$ | 1500 (1360–1645) | kg·m² | ESTIMATED | RR-019 |
| Yaw inertia | $I_{zz}$ | 1600 (1500–1765) | kg·m² | ESTIMATED; cross-check DI | RR-019, RR-028 |
| Product of inertia | $I_{xz}$ | 0 | kg·m² | ASSUMED | — |
| Anti-dive / anti-squat | — | 0 | % | ASSUMED (UNKNOWN geometry) | — |
| Gravity | $g$ | 9.80665 | m/s² | ASSUMED (PHYSICS_MODEL §1.1) | — |

---

## 7. Test plan (DIRECTOR_BRIEF §6 format)

Each test records: description · theory · inputs · expected · simulated · graph · error · interpretation · pass/fail · improvements. Tolerances below are proposals for `testing-engineer`.

| ID | Description | Theory / expected | Inputs | Tolerance |
|---|---|---|---|---|
| T-VD-1 | **Static equilibrium.** Car settles on flat ground, all inputs zero | $\sum F_N=mg$; $F_{N,f}^0$, $F_{N,r}^0$ from §4.1; $\phi=\theta=0$; settled roll/pitch rates < 1e-6 rad/s | §6 values; S1 and S4 | 0.1 % of $mg$; front fraction ±0.001 |
| T-VD-2 | **Heave and pitch free response.** Drop 10 mm, release | heave/pitch frequencies match the 2-DOF eigen-solution from corner rates, $m$ and $I_{yy}$ (computed by a Python reference) | S1 | 2 % on frequency |
| T-VD-3 | **Left/right symmetry.** Same constant-radius run turning left and right | mirrored $a_y$, $r$, $\phi$, $F_N$ (with $y_{cg}=0$) | S3 | 1e-9 relative (deterministic); any asymmetry is a sign bug |
| T-VD-4 | **Longitudinal transfer.** Steady $a_x$ (imposed by a constant body force in S1; by braking in S2) | $\Delta F_{z,x}=-m a_x h/L$ once pitch has settled | $a_x$ = ±0.5, ±1.0 g | 1 % |
| T-VD-5 | **Lateral transfer and LLTD.** Steady $a_y$ via constant lateral force (S1) or a skidpad (S3) | §4.3: $\sum\Delta F_z t=m a_y h$ exactly; per-axle split and $\phi$ match the formulas with the configured $K_\phi$ and roll centres | $a_y$ = 0.5, 1.0 g | sum 0.5 %; split 2 %; roll 2 % |
| T-VD-6 | **Inertia sensitivity.** Step-steer at 30 m/s with $I_{zz}$ at the band edges | yaw-rate rise time and overshoot vary in the expected direction; reported, no pass bound (DB §6 sensitivity) | §6 bands | report only |
| T-VD-7 | **Energy.** Undamped corner springs, no tyres, frictionless: rock the body | total energy (kinetic + spring + potential) bounded, no secular drift over 60 s (symplectic) | S1 | drift < 0.1 % |

Validation against **real car data is not currently possible**: no measured CG, inertia, corner weights or roll gradient exists for the ND2 Cup car (§10). This is stated so that a passing test is not read as validation.

---

## 8. Limitations
- CG height and inertias are regression estimates for a vehicle class the regression was not specific to; the realistic error is ±10–15 % on inertias and about ±0.05 m on $h$.
- Weight distribution is the road car's; the race car with driver and ballast may differ by several percent.
- The body is rigid; there is no frame compliance.
- $I_{xz}$, $y_{cg}$ and anti-geometry are all taken as zero.
- Constant mass (no fuel burn).
- The algebraic transfer formulas assume steady state and small roll angles.

## 9. Proposed register entries (for `technical-researcher`; not applied) *(Register ids assigned 2026-12-15 by technical-researcher; see `docs/RESEARCH_REGISTER.md`.)*
| Proposed id | Source | Reliability | Used for |
|---|---|---|---|
| RR-019 | Allen, R.W., Klyde, D.H., Rosenthal, T.J., Smith, D.M., "Estimation of Passenger Vehicle Inertial Properties and Their Effect on Stability and Handling", SAE 2003-01-0966 (2003). Read via a third-party copy: https://www.slideshare.net/MikeSantosLousath/estimation-of-passenger-vehicle-r-wadeallen ; SAE record https://saemobilus.sae.org/content/2003-01-0966 | Medium (peer-reviewed SAE paper; secondary copy; inertia output unit not stated in text, ASSUMED slug·ft²) | CG height and $I_{xx}, I_{yy}, I_{zz}$ regressions |
| RR-033 | Heydinger, G.J. et al., "Measured Vehicle Inertial Parameters — NHTSA's Data Through November 1998", SAE 1999-01-1336 (dataset behind RR-019; not read) | High for method, not read | dataset provenance; possible future lookup of a comparable roadster |
| RR-028 | Milliken, W.F., Milliken, D.L., *Race Car Vehicle Dynamics*, SAE R-146 (1995): load-transfer and roll-rate equations, dynamic index (chapters and pages to confirm) | High (textbook; page numbers to confirm on registration) | §4 formulas; DI cross-check |
| RR-029 | Gillespie, T.D., *Fundamentals of Vehicle Dynamics*, SAE R-114 (1992): CG-height measurement, cornering load transfer (chapters and pages to confirm) | High (textbook; pages to confirm) | §3.2 method 1; §4 |
| RR-020 | NHTSA SafetyRatings API, MX-5 model years 2016 (VehicleId 10771), 2017 (11653), 2019 (13150): rollover "Not Rated", queried 2026-12-15. https://api.nhtsa.gov/SafetyRatings/VehicleId/13150 | High (negative finding) | documents that no SSF-derived CG height exists |
| SOUGHT (register 'not obtained' list) | (to obtain) Any team or series corner-weight sheet for a 2026-spec car | — | $W_f/W$, $y_{cg}$ |

## 10. Proposed parameter changes (for director approval; not applied)
Add to `config/vehicle/mx5_cup_2026.json`:
- `cg_height` 0.45 m, ESTIMATED, RR-019, confidence low, note "regression; sensitivity 0.40–0.50".
- `inertia_xx`, `inertia_yy`, `inertia_zz` = 410, 1500, 1600 kg·m², ESTIMATED, RR-019 (+RR-028 for zz), confidence low/medium, notes with the bands of §3.3.
- `inertia_xz` = 0, `cg_lateral_offset` = 0, `anti_dive`/`anti_squat` = 0: ASSUMED, dev placeholders.

## 11. Outstanding questions
1. Can the owner obtain a corner-weight sheet or a measured CG height for any ND2 Cup car? Either would turn ESTIMATED values into VERIFIED ones.
2. Simulation-engineer: accept "body on corner elements from S1" (§1.2) in place of algebraic load transfer? This touches PHYSICS_MODEL §4 step 3.
3. Typical race-day fuel load: it sets where the regulation minimum mass actually sits.

---

## 12. Plain-language section (for the owner)

**What the model is.** The car is treated as one solid lump that can move in three directions and rotate about three axes: six "degrees of freedom". Newton's second law ($F=ma$) moves it; its rotational twin ($M=I\dot\omega$ plus a gyroscopic correction) turns it. Every force (tyres, springs, gravity, air) is added up each millisecond and the lump moves a tiny bit.

**What the inertias are.** A moment of inertia is "how hard it is to spin something about an axis". A heavy engine far from the middle raises it. Yaw inertia decides how quickly the car can change direction. We can't weigh or swing the real car, so we use a formula fitted by researchers to 400 measured cars. It is a good average, but our car is unusual (small, caged, ballasted), so we test with the value ±10 %.

**What weight transfer is.** When you brake, the car's mass wants to keep going. Because the centre of mass sits about 0.45 m above the road, that creates a turning moment that presses the front tyres down and lifts the rears. How much moves in total depends only on mass, height and wheelbase; the springs only decide how much the body pitches while it happens. In corners the same happens sideways. The springs and anti-roll bars decide **which axle** takes more of the transfer, and that is the main way race engineers tune understeer and oversteer.

**Why springs from day one.** A lump that can roll needs something to stop it rolling over. Four spring–damper "legs" do that and make the wheel loads come out naturally, instead of being computed from a formula that needs the answer it is trying to find.

**What we don't know.** The real CG height, inertias, exact weight split and roll behaviour of the Cup car. These are labelled ESTIMATED or ASSUMED, are adjustable, and will be swapped for data the moment we find any.
