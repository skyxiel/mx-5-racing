# Suspension: four-corner spring–damper model and upgrade path

Owner: `suspension-engineer`. Status: **Phase 1 research draft v0.1 (2026-12-15)**. Brief: DIRECTOR_BRIEF §4.3 (suspension), §4.4 (weight transfer), §6 (validation), §12 T4; MASTER_PROMPT §10.
Companions: [`vehicle_dynamics.md`](vehicle_dynamics.md) (rigid body, load-transfer formulas, staging S1–S5), [`PHYSICS_MODEL.md`](../PHYSICS_MODEL.md) (conventions).

Status vocabulary (ADR-018): **VERIFIED · PUBLISHED-INCOMPLETE · ESTIMATED · ASSUMED · UNKNOWN**. RR-P-xx = proposed source (§11). Spring travel $z$ is **positive in bump (compression)** in this document: wheel moving up relative to the body. In ISO body axes this is $+z$ of the wheel relative to the body.

---

## 1. What is documented about the Cup suspension (Car)

| Item | What is known | Status | Ref |
|---|---|---|---|
| Architecture | front double wishbone, rear multi-link, Mazda arms retained | VERIFIED (road); Cup keeps arms | RR-005, RR-001 3.12.13 |
| Dampers | Penske, sealed, external compression and rebound adjustment | VERIFIED | RR-002, RR-001 3.12.15 |
| Front spring | "500 2.25 ID × 7″", P/N 0000-04-5500-07 | PUBLISHED-INCOMPLETE (unit not printed; lbf/in read gives 87 563 N/m) | RR-002 p.43 |
| Rear spring | "300 2.25 ID × 7″", P/N 0000-04-5300-07 | PUBLISHED-INCOMPLETE (52 538 N/m if lbf/in) | RR-002 p.43 |
| Helper springs | fitted, P/N 0000-04-9927; rate and length not printed | PUBLISHED-INCOMPLETE | RR-002 |
| Front ARB | Flis adjustable, P/N 0000-04-5606-FT, 1.25″ bushings | PUBLISHED-INCOMPLETE (bar OD, wall, lever lengths UNKNOWN) | RR-002 p.36, RR-007 |
| Rear ARB | stock Mazda | VERIFIED (part); dimensions UNKNOWN | RR-007 |
| Damper drawing | lengths R/F 19.51/19.350, shaft 4.93/4.470 (unit not printed) | PUBLISHED-INCOMPLETE (re-read needed) | RR-002 p.41 |
| Legal adjustments | perches (ride height/rake), toe F/R, camber F/R, caster, ARB links, damper clicks | VERIFIED | RR-002 §1 |
| Camber limits | −2.8° F / −3.8° R (Michelin) | VERIFIED | RR-004, RR-001 3.12.13d |
| Third springs, packers | prohibited | VERIFIED | RR-001 3.12.13e, 3.12.15c |
| Min ride height | 102 mm dry / 99 mm wet (measurement point per RR-001 3.4.7) | VERIFIED (limit) | RR-001 3.4.7 |
| Front coil-over mount | a secondary teardown describes the front coil-over as mounted **directly to the knuckle** ("1-to-1 motion ratio") and the front ARB link on a pivot at about 0.5:1 (ND road car) | ESTIMATED (single secondary source, article fetch blocked; snippet only) | RR-053 |

**Spring-unit plausibility (not verification).** Read as lbf/in, the rates give front and rear ride frequencies of about 2–3 Hz (§8). That is the usual range for a low-downforce race car on slicks. Read as N/mm or kgf/mm, they would give about 6.6 Hz or about 20 Hz, which no circuit car runs. This supports the lbf/in reading, but the tag stays PUBLISHED-INCOMPLETE until a Penske/Flis spring label or catalogue confirms it (VEHICLE_SPECIFICATION §9).

**Not found (UNKNOWN):**
- motion ratios (rear entirely);
- helper-spring rate and travel;
- bump-stop length and rate;
- damper force–velocity curves per click;
- ARB dimensions and lever lengths;
- unsprung masses;
- hardpoints (roll centres, camber gain, bump steer);
- anti-dive and anti-squat;
- toe and caster ranges;
- wheel travel to droop and bump limits.

---

## 2. Model choice

| Option | Captures | Data needed | Verdict |
|---|---|---|---|
| A. Algebraic load transfer (no suspension states) | steady axle loads | $h$, $K_\phi$ split | test oracle only ([`vehicle_dynamics.md`](vehicle_dynamics.md) §4.5) |
| **B. Four-corner spring–damper with motion ratios, coil + helper + bump stop, ARB couplings, unsprung masses, tyre vertical spring** | ride, roll, pitch, wheel-load transients, wheel hop, bump-stop contact, wheel lift | rates, MRs, masses, damper curves | **recommended for S4** |
| C. B + fixed roll centres + linear camber gain + bump steer | geometric load transfer, camber change with travel | roll-centre heights, $d\gamma/dz$, $d\delta/dz$ | S5, only when a test shows it matters (§7) |
| D. Full multibody kinematics (hardpoints, link constraints) | everything kinematic | full ND hardpoint set (UNKNOWN) | rejected for now: no data to support it (DB §10.15) |

---

## 3. Corner model (S4)

### 3.1 States
Per corner $i$: unsprung vertical position $z_{u,i}$ and velocity $\dot z_{u,i}$ (2 states × 4). The sprung body is the 6-DOF body of [`vehicle_dynamics.md`](vehicle_dynamics.md) §2 with mass $m_s$. Wheel travel:

$$z_i=z_{u,i}-z_{b,i}+z_{i}^{0}\quad[\mathrm m]$$

where $z_{b,i}$ is the vertical position of the body's corner attachment point (from body pose) and $z_i^0$ the static offset. Unsprung wheels are constrained to move along the body $z$ axis: a vertical slider, which is the standard four-corner simplification.

### 3.2 Forces at the wheel (all referred to wheel travel)

**Motion ratio.** $MR=\dfrac{dx_s}{dz}$ = spring (or damper) travel per unit wheel travel, dimensionless. A spring of rate $k_s$ along the damper axis gives a wheel rate

$$k_w=k_s\,MR^2\quad[\mathrm{N/m}]$$

and a damper force $F_d(v_d)$ at damper velocity $v_d=MR\,\dot z$ gives a wheel force $MR\,F_d(MR\,\dot z)$. $MR$ includes the installation angle, $MR=MR_{lever}\cos\beta$ with $\beta$ the damper inclination in the plane of motion. It is treated as constant over travel in S4 (ASSUMED).

**Coil + helper (series, then main only).** The helper spring (rate $k_h$, closed after its free travel $s_h$) sits in series with the main spring (rate $k_m$):

$$k_s(x_s)=\begin{cases}\dfrac{k_m k_h}{k_m+k_h} & \text{helper not yet coil-bound (droop side)}\\[4pt] k_m & \text{helper coil-bound}\end{cases}$$

The transition is placed at the spring-travel point where the helper load $k_h\,s_h$ is reached. Its usual role is to keep the main spring seated in droop. At static ride height the helper is normally already coil-bound (ASSUMED until the helper rate is known), so the main rate governs the operating range. Implement as a piecewise-linear force function of spring length, not as a switched stiffness, so that force is continuous.

**Bump stop.** A force from wheel travel beyond the gap $g_{bs}$:

$$F_{bs}=\begin{cases}0 & z<g_{bs}\\ k_{bs}(z-g_{bs})^{n} & z\ge g_{bs}\end{cases}$$

$k_{bs}$, $n$ and $g_{bs}$ are UNKNOWN. Rubber/elastomer stops are progressive ($n>1$). Dev placeholder: $n=1$, $k_{bs}=10\,k_w$ (ASSUMED), with the timestep recheck noted in [`vehicle_dynamics.md`](vehicle_dynamics.md) §2.4. Packers are prohibited (RR-001), so there is no other spacer.

**Droop / top-out.** At full extension $z=z_{droop}$ the damper tops out. Model as a stiff one-sided stop (ASSUMED). Wheel lift (tyre load zero) is handled by the tyre vertical model, not the suspension.

**Damper.** Bilinear in damper velocity, with separate bump and rebound branches and a knee:

$$F_d(v_d)=\begin{cases}c_{1}v_d & |v_d|\le v_k\\ c_1 v_k\,\mathrm{sgn}(v_d)+c_2\,(v_d-v_k\,\mathrm{sgn}(v_d)) & |v_d|>v_k\end{cases}$$

with separate $(c_1,c_2,v_k)$ for bump ($v_d>0$) and rebound ($v_d<0$). Units: $c$ in N·s/m, $v$ in m/s. All coefficients are UNKNOWN (no Penske curves published). Dev placeholders are sized to a damping ratio (§8.3), which is ASSUMED. A click setting maps to a coefficient set through a lookup table, empty until data exists.

**Tyre vertical spring.** $F_{N,i}=\max\!\big(0,\;k_t\,(r_0-r_{l,i})+c_t\,(-\dot r_{l,i})\big)$, with $k_t$, $c_t$ from the tyre doc (G-10). The $\max(0,\cdot)$ handles wheel lift.

### 3.3 Equations per corner (vertical, S4)

$$m_{u,i}\,\ddot z_{u,i}=F_{N,i}-F_{s,i}-F_{bs,i}-F_{ARB,i}-m_{u,i}\,g$$

where $F_{s,i}=k_w$-path force (springs, including preload, through MR) plus damper force, all as wheel-referred forces. The equal and opposite forces act on the body at corner attachment point $i$ and enter $\mathbf F_B$, $\mathbf M_B$.

### 3.4 Anti-roll bars
Bar torsional rate $k_\theta=G J/\ell_b$, with $J=\pi(d_o^4-d_i^4)/32$:

| Symbol | Meaning | Unit |
|---|---|---|
| $G$ | shear modulus (spring steel ~79 GPa, ASSUMED material) | Pa |
| $d_o$, $d_i$ | outer and inner bar diameter ($d_i=0$ for a solid bar) | m |
| $\ell_b$ | effective twisting length | m |
| $l_a$ | lever-arm length (adjustable link position) | m |
| $MR_a$ | link motion ratio (link travel per wheel travel) | — |

Wheel-referred: opposing wheel travel $z_L-z_R$ twists the bar by $\theta=MR_a(z_L-z_R)/l_a$, so

$$F_{ARB,L}=-F_{ARB,R}=k_{ARB}\,(z_L-z_R),\qquad k_{ARB}=k_\theta\Big(\frac{MR_a}{l_a}\Big)^2\quad[\mathrm{N/m}]$$

$$K_{\phi,ARB}=k_{ARB}\,t^2\quad[\mathrm{N\cdot m/rad}]$$

This simple torsion model ignores arm bending and bush compliance, which make real bars softer. The effective $k_{ARB}$ should be measured or taken from the bar maker when available (Flis, SOUGHT (register 'not obtained' list) to obtain).

The front bar's 1.25″ bushing gives $d_o$ = 31.75 mm *if* the bushing bore equals the bar OD (usual, but ASSUMED). A solid steel bar of that size has $GJ\approx 7.9\times10^3$ N·m². $\ell_b$, $l_a$ (per link hole), $MR_a$ and the wall thickness are UNKNOWN, so no number for $K_{\phi,ARB}$ is given.

### 3.5 Alignment
| Parameter | Legal / documented | Default setup (G-11) | Status |
|---|---|---|---|
| Static camber F | ≥ −2.8° (i.e. no more negative) | −2.5° | limit VERIFIED (RR-004); default ASSUMED (setup choice) |
| Static camber R | ≥ −3.8° | −2.5° | limit VERIFIED; default ASSUMED |
| Toe F / R | adjustable, range UNKNOWN | 0 / 0 | ASSUMED |
| Caster | adjustable, range UNKNOWN | — (steering doc) | UNKNOWN |

The camber setup sign follows PHYSICS_MODEL §1.4 ($c_i$, top outward positive; negative = race camber). In S4, static camber and toe are constant. S5 adds the change with travel (§7).

---

## 4. Axle rates

### 4.1 Ride rate (tyre in series)
$$k_{ride}=\frac{k_w\,k_t}{k_w+k_t}\quad[\mathrm{N/m}]$$

### 4.2 Equivalent corner element for S1–S3
The single corner spring of [`vehicle_dynamics.md`](vehicle_dynamics.md) stage S1 uses $k_{ride}$ (with $k_t=\infty$ until the tyre doc gives $k_t$) and a damper $c_{ride}=c_{w}$ (wheel-referred, from §8.3). It also carries $k_{ARB}$ between left and right corners.

### 4.3 Axle roll stiffness
For one axle with equal left/right wheel rates:

$$K_{\phi}=\Big(\frac{k_w t^2}{2}+k_{ARB}t^2\Big)\ \text{in series with}\ \frac{k_t t^2}{2}\quad\Rightarrow\quad K_\phi=\frac{K_{\phi,s}\,K_{\phi,t}}{K_{\phi,s}+K_{\phi,t}}\quad[\mathrm{N\cdot m/rad}]$$

where $K_{\phi,s}=k_w t^2/2+k_{ARB}t^2$ and $K_{\phi,t}=k_t t^2/2$. Sources: RR-028, RR-029.

---

## 5. Weight transfer through the suspension
The geometric / elastic / unsprung split and the LLTD definition are in [`vehicle_dynamics.md`](vehicle_dynamics.md) §4.3 (one formula set, so the two docs cannot disagree).
- **S4:** tyre lateral forces act at the contact patch and the unsprung mass is a vertical slider. The whole sprung-mass transfer is therefore elastic (through springs and ARBs): effectively roll centres at ground level.
- **S5:** applying the lateral force at the roll-centre height moves part of the transfer to the geometric path, which reduces body roll for the same total transfer.
- **Check:** in every stage the total transfer must equal $m a_y h$ (T-VD-5, T-SUS-6).

---

## 6. Unsprung mass
UNKNOWN (G-02). Method when data exists: wheel + tyre + hub/upright + brake (rotor, caliper) + ½ × (arms, damper, spring, half-shaft for the rear).
- **Dev placeholder:** 35 kg per corner, ASSUMED, with sensitivity 25–45 kg.
- **Sources to seek:** Rays wheel mass (RR-002 part), Michelin tyre mass, Brembo kit mass (SOUGHT (register 'not obtained' list)).

---

## 7. Upgrade path (S5): roll centres, camber gain, bump steer
Each upgrade is added only when a sensitivity run shows it changes a measured output by more than that output's uncertainty (DB §10.15).

| Upgrade | Model | Parameter | Status | Measurable effect |
|---|---|---|---|---|
| Roll centres | tyre $F_y$ applied to the body at height $h_{rc}$ (front and rear) | $h_{rf}$, $h_{rr}$; later $h_{rc}(z)$ | UNKNOWN (ND hardpoints) | roll angle for a given $a_y$; LLTD split between paths (§5) |
| Camber gain | $\gamma_i=\gamma_i^0+\dfrac{d\gamma}{dz}z_i+\dfrac{d\gamma}{d\phi}$-equivalent | $d\gamma/dz$ [rad/m] per axle | UNKNOWN | outer-tyre camber in corners, so peak $F_y$ through the tyre's camber sensitivity |
| Bump steer | $\delta_i=\delta_i^{steer}+\dfrac{d\delta}{dz}z_i$ | $d\delta/dz$ [rad/m] | UNKNOWN | straight-line stability over bumps; roll steer |
| Anti-dive / anti-squat | split longitudinal transfer between links and springs | % anti per axle | UNKNOWN | pitch angle under braking and acceleration (not axle loads) |
| Kinematics from hardpoints | lookup tables from a kinematic solver (python-developer tool) | ND hardpoint coordinates | UNKNOWN | replaces the linear gains above |

Ways to get the data:
- measure a car (hardpoints by tape and plumb bob, or a 3-D scan);
- an ND road-car kinematic study, if one can be registered;
- a Flis/Mazda Motorsports setup guide.

None was found this session.

---

## 8. Hand-calculation targets
These are **Theory** values from the configured parameters. Tests check that the **Sim** reproduces them. They are *not* car data: they use PUBLISHED-INCOMPLETE spring rates (lbf/in reading), the ASSUMED 52/48 split and $m$ = 1122.6 kg. Corner masses (total, before the unsprung split): front 291.9 kg, rear 269.4 kg.

### 8.1 Wheel rate $k_w=k_s MR^2$ and ride frequency $f=\frac{1}{2\pi}\sqrt{k_{ride}/m_{s,c}}$ (rigid tyre, $k_t\to\infty$)
$m_{s,c}$ = sprung corner mass, shown for $m_u$ = 0 and 35 kg.

| MR | $k_{w,f}$ (N/m) | $f_f$ (Hz), $m_u$ 0 / 35 | $k_{w,r}$ (N/m) | $f_r$ (Hz), $m_u$ 0 / 35 |
|---|---|---|---|---|
| 1.00 | 87 563 | 2.76 / 2.94 | 52 538 | 2.22 / 2.38 |
| 0.95 | 79 026 | 2.62 / 2.79 | 47 416 | 2.11 / 2.26 |
| 0.90 | 70 926 | 2.48 / 2.64 | 42 556 | 2.00 / 2.14 |
| 0.80 | 56 041 | 2.21 / 2.35 | 33 624 | 1.78 / 1.91 |
| 0.70 | 42 906 | 1.93 / 2.06 | 25 744 | 1.56 / 1.67 |

- A finite $k_t$ lowers every value. With $k_t = 4k_w$, for example, $k_{ride}=0.8k_w$ and $f$ drops by 11 %.
- **The front MR is probably near 1** (RR-053: coil-over on the knuckle), giving roughly 2.5–2.9 Hz at the front. The rear MR is UNKNOWN, and the rear frequency is uncertain by about ±20 %.

### 8.2 Roll gradient and LLTD (springs only, no ARB, rigid tyres, roll centres at ground, $h$ = 0.40–0.45 m, $m_s=m$)

| MR front / rear | $K_{\phi f}$ (N·m/deg) | $K_{\phi r}$ (N·m/deg) | Elastic LLTD front | Roll gradient (deg/g) |
|---|---|---|---|---|
| 1.0 / 1.0 | 1708 | 1038 | 0.62 | 1.44–1.65 |
| 1.0 / 0.8 | 1708 | 665 | 0.72 | 1.67–1.92 |

Formulas: $K_{\phi}=k_w t^2/2$, $\phi/a_y$ from [`vehicle_dynamics.md`](vehicle_dynamics.md) §4.3.
- Adding the front ARB lowers the roll gradient and raises the front LLTD further.
- **Finding:** with springs alone the front already takes 62–72 % of the elastic transfer. The car's front-to-rear balance is therefore highly sensitive to the UNKNOWN rear MR and to the stock rear bar. These two are the most important suspension unknowns for handling (ranking proposed for `docs/UNKNOWN_PARAMETERS.md`).

### 8.3 Damping ratio
$$\zeta=\frac{c_w}{2\sqrt{k_{ride}\,m_{s,c}}},\qquad c_w=c_1 MR^2$$

where $c_w$ is the wheel-referred damping (N·s/m). Critical damping per front corner at MR = 1, $m_u$ = 35 kg: $c_{cr}=2\sqrt{87563\times256.9}$ = 9486 N·s/m.
- **Dev placeholder:** low-speed $\zeta$ = 0.5 bump / 0.7 rebound and high-speed $c_2=c_1/3$, ASSUMED. These are a common race-engineering design band, not registered and not Penske data.
- T-SUS-4 tests the damping the sim *produces* against the configured coefficient, not against the real car.

### 8.4 Static ride heights and perch
Spring preload is set so the static wheel load is reached at the chosen ride height. The legal minimum is 102 mm dry (RR-001), measured at the point the rule defines; this must be mapped to the model's body reference point (open question 3). The static sprung-mass sag is $\Delta z=m_{s,c}\,g/k_{ride}$: about 29–40 mm at the front for MR 1.0–0.9 with $m_u$ = 35 kg. This is a model-geometry number, not a measured car value.

---

## 9. Test plan (DIRECTOR_BRIEF §6)
Each test records: description · theory · inputs · expected · simulated · graph · error · interpretation · pass/fail · improvements.

| ID | Description | Expected (theory) | Inputs | Tolerance |
|---|---|---|---|---|
| T-SUS-1 | **Static equilibrium and ride heights.** Settle on flat ground | wheel loads = [`vehicle_dynamics.md`](vehicle_dynamics.md) §4.1; travel = preload solution; ride height at target; S4 loads equal S1 loads | §10 params | load 0.1 %; height 0.1 mm |
| T-SUS-2 | **Wheel rate.** Quasi-static push of one unsprung mass (body fixed), 0 → 40 mm | $F/z=k_s MR^2$ in the main-spring region; slope change at the helper and bump-stop points | one corner | slope 0.5 % |
| T-SUS-3 | **Natural frequency.** Single corner (quarter car), release from 10 mm, dampers off | body mode $f_1$ and wheel-hop mode $f_2$ match the 2-DOF eigenvalues (Python reference) | quarter-car | 1 % (dt-dependent; report at dt and dt/4) |
| T-SUS-4 | **Damping ratio.** As T-SUS-3 with linear dampers | logarithmic decrement gives $\zeta$ within tolerance of the configured value; bump/rebound asymmetry visible | $\zeta$ = 0.3, 0.7 | 3 % |
| T-SUS-5 | **Roll gradient.** Steady lateral body force (S1/S4), then skidpad (S3+S4) | $\phi/a_y$ from §8.2 with the configured $K_\phi$ (ARB included) | $a_y$ = 0.5, 1.0 g | 2 % |
| T-SUS-6 | **LLTD.** Same runs | per-axle $\Delta F_z$ and LLTD from the formulas; sum = $m a_y h$ | as T-SUS-5 | sum 0.5 %; LLTD ±0.01 |
| T-SUS-7 | **ARB isolation.** One wheel raised by a ramp, body held | opposite wheel load change = $k_{ARB}\,z$; zero with the ARB disconnected | ramp 20 mm | 1 % |
| T-SUS-8 | **Helper and bump-stop transitions.** Slow full-droop → full-bump sweep | force continuous (no step); slopes match the piecewise rates; no chatter or energy gain crossing each transition | sweep at 0.01 and 0.5 m/s | continuity to 1 N; energy non-increasing with dampers on |
| T-SUS-9 | **Wheel lift.** Heavy ARB, high $a_y$ | inner wheel $F_N\to0$ without negative load; transfer then saturates at the axle limit | config edge case | $F_N \ge 0$ always |
| T-SUS-10 | **Timestep convergence** of T-SUS-3 and T-SUS-8 at dt, dt/2, dt/4 | first-order convergence (KL-004); bump-stop contact stable | — | per T-NUM-2 |

Validation against the real car is **not possible yet**: no measured ride frequency, roll gradient, damper curve or LLTD exists for the ND2 Cup car. Candidate data: onboard damper-potentiometer telemetry from a team, or a series setup guide.

---

## 10. Parameter table

| Parameter | Symbol | Value | Unit | Status | Ref |
|---|---|---|---|---|---|
| Front main spring | $k_{m,f}$ | 87 563 | N/m | PUBLISHED-INCOMPLETE (lbf/in read) | RR-002 |
| Rear main spring | $k_{m,r}$ | 52 538 | N/m | PUBLISHED-INCOMPLETE | RR-002 |
| Helper spring rate / free travel | $k_h$, $s_h$ | — | N/m, m | UNKNOWN | RR-002 (P/N only) |
| Front spring/damper MR | $MR_f$ | ≈1.0 (0.9–1.0) | — | ESTIMATED (secondary; installation angle UNKNOWN) | RR-053 |
| Rear spring/damper MR | $MR_r$ | — (sensitivity 0.7–1.0) | — | UNKNOWN | — |
| Front ARB link MR | $MR_{a,f}$ | ≈0.5 | — | ESTIMATED (secondary, road car) | RR-053 |
| Front ARB bar OD | $d_{o,f}$ | 0.03175 | m | ASSUMED (= bushing bore) | RR-002 |
| ARB lengths, lever arms, wall; rear bar | $\ell_b$, $l_a$, $d_i$ | — | m | UNKNOWN | — |
| Bar material shear modulus | $G$ | 79e9 | Pa | ASSUMED (spring steel) | — |
| Bump stop gap, rate, exponent | $g_{bs}$, $k_{bs}$, $n$ | — (dev: $n$=1, $10k_w$) | m, N/m, — | UNKNOWN (dev placeholder ASSUMED) | — |
| Damper coefficients | $c_1$, $c_2$, $v_k$ (bump, rebound) | — (dev: from $\zeta$ 0.5/0.7) | N·s/m, m/s | UNKNOWN (dev placeholder ASSUMED) | — |
| Damper stroke F / R | — | 0.1135 / 0.1252 if in | m | PUBLISHED-INCOMPLETE | RR-002 p.41 |
| Unsprung mass per corner | $m_u$ | — (dev 35; sens. 25–45) | kg | UNKNOWN (dev placeholder ASSUMED) | — |
| Tyre vertical rate / damping | $k_t$, $c_t$ | from tyre doc | N/m, N·s/m | UNKNOWN (G-10) | — |
| Camber limits F / R | — | −0.04887 / −0.06632 | rad | VERIFIED | RR-004 |
| Default static camber F / R | $c^0$ | −0.04363 / −0.04363 (−2.5°) | rad | ASSUMED (setup, G-11) | — |
| Default toe F / R | — | 0 / 0 | rad | ASSUMED | — |
| Roll-centre heights, camber gain, bump steer, anti % | — | 0 / not modelled until S5 | m, rad/m | UNKNOWN | — |

---

## 11. Proposed register entries (not applied) *(Register ids assigned 2026-12-15 by technical-researcher; see `docs/RESEARCH_REGISTER.md`.)*
| Proposed id | Source | Reliability | Used for |
|---|---|---|---|
| RR-028, RR-029 | Milliken & Milliken 1995; Gillespie 1992 (see [`vehicle_dynamics.md`](vehicle_dynamics.md) §9) | High | wheel rate, ride rate, roll stiffness, load transfer |
| RR-053 | Autoblog, "2020 Mazda MX-5 Miata Review" (suspension walkaround of the ND road car), https://www.autoblog.com/buy/2020-Mazda-MX_5+Miata/review/ . Only a search snippet was read (fetch returned HTTP 403): front coil-over mounted to the knuckle "for a 1-to-1 motion ratio"; front ARB link MR about 0.55:1 → 0.5:1 | Low (secondary, snippet only; road car, but Cup keeps Mazda arms) | front MR estimate. **Re-read the full article in the browser pane before relying on it.** |
| SOUGHT (register 'not obtained' list) | (to obtain) Flis Performance product pages for the adjustable front ARB (P/N 0000-04-5606-FT), helper spring 0000-04-9927, springs 0000-04-5500-07/5300-07 | — | bar dimensions, spring units, helper rate |
| SOUGHT (register 'not obtained' list) | (to obtain) Penske 8100-series damper dyno curves for the Cup homologated damper, or a team setup guide | — | damper curves per click |

## 12. Proposed parameter changes (director approval; not applied)
- `front_motion_ratio` 1.0, ESTIMATED, RR-053, confidence low, note "secondary source; installation angle not included".
- `rear_motion_ratio`: no value proposed (UNKNOWN). The sim needs an ASSUMED dev placeholder: **0.9**, with a mandatory sensitivity sweep 0.7–1.0. Director to approve or replace.
- `unsprung_mass_*` 35 kg ASSUMED (dev placeholder); `bump_stop_*`, `damper_*` dev placeholders as §10; `static_camber_*` −2.5° ASSUMED (setup).
- Keep the spring rates PUBLISHED-INCOMPLETE; add the note "lbf/in reading supported by ride-frequency plausibility (suspension.md §1), unit not confirmed".

## 13. Limitations
- Vertical-slider corners: no wheel recession, no track or camber change with travel until S5.
- Constant motion ratios: real MRs change with travel and are rising-rate on many layouts.
- The ARB is a pure torsion spring (stiffer than reality).
- The damper is bilinear: no hysteresis, gas-force preload or temperature fade.
- Bump stops, helper rate and dampers are dev placeholders. All handling balance results are provisional until the rear MR and the ARB rates are known (§8.2 finding).

## 14. Outstanding questions
1. Can a Flis/Penske catalogue or a team confirm the spring unit, helper rate and front-bar dimensions?
2. Does a series setup guide (baseline ride heights, bar setting, clicks) exist that can be registered? It would replace the G-11 ASSUMED setup.
3. Where exactly does RR-001 3.4.7 measure ride height, so the model reference point matches?
4. Rear MR: is a measurement from an ND road car acceptable (Cup keeps the arms)? If yes, owner/forum photos are not enough; a tape measurement on a real car is needed.

---

## 15. Plain-language section (for the owner)

**What the suspension model does.** Each corner of the car gets a small mass (the wheel, tyre, brake and upright: the *unsprung* mass) joined to the body by a spring and a damper, and joined to the road by the tyre, which is itself a stiff spring. Push the body down and the springs push back; the dampers stop it bouncing forever.

**Motion ratio.** The spring isn't at the wheel. It sits somewhere along the suspension arm, so it moves less than the wheel does. If it moves 0.8 mm for every 1 mm of wheel movement, its effect at the wheel is reduced by 0.8 *squared* (0.64): once because it is compressed less, once because of the lever. That is why the motion ratio matters so much and why not knowing the rear one is our biggest suspension gap.

**Helper springs and bump stops.** A helper is a very soft little spring that just keeps the main spring from rattling loose when the wheel hangs down; around normal ride height it is squashed flat and does nothing. A bump stop is a rubber block that stops the suspension hitting metal at full compression; once touched it stiffens the corner sharply.

**Anti-roll bars.** A torsion bar connects the left and right wheels. When both rise together (a bump), it does nothing; when one rises and the other drops (cornering roll), it twists and resists. Stiffening the front bar sends more of the cornering weight transfer to the front tyres, which makes the car understeer more. It is the main balance tool Cup drivers can adjust.

**Hand calculations.** Before trusting the code we predict on paper what it must do: how stiff each wheel feels, how fast the car bounces (about 2–3 times a second), how many degrees it rolls per g. The tests then check the code gets the same numbers. Agreement proves the code matches the equations; it does **not** prove the equations match the real car, because many inputs are still estimates.
