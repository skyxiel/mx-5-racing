# Aerodynamics: drag, lift and air density

Owner: `vehicle-dynamics-researcher`. Status: **Phase 1 research draft v0.1 (2026-12-15)**. Brief: DIRECTOR_BRIEF §4 (Aero: "never invent downforce"; Environment), §6, §12 T4; MASTER_PROMPT §13; VEHICLE_SPECIFICATION gap **G-08**.
Conventions: [`PHYSICS_MODEL.md`](../PHYSICS_MODEL.md) §1 (ISO 8855, SI). Related: [`vehicle_dynamics.md`](vehicle_dynamics.md) (force assembly §2.2, load transfer §4).

Status vocabulary (ADR-018): **VERIFIED · PUBLISHED-INCOMPLETE · ESTIMATED · ASSUMED · UNKNOWN**. RR-P-xx = proposed source (§10).

---

## 1. What is known (Car)

| Item | Known | Status | Ref |
|---|---|---|---|
| Moveable or adjustable aero | prohibited | VERIFIED | RR-001 3.6.1 |
| Bodywork | as-delivered Cup components only | VERIFIED | RR-001 3.7.1 |
| Cup car $C_D$, $C_L$ (front/rear), frontal area | **not published** for the ND2 Cup car | UNKNOWN | — |
| ND road car $C_D$ | no Mazda primary figure found. Unsourced third-party numbers: 0.34 (spec site, no source given), 0.35 (catalogue, its own estimate), 0.37 RF / 0.39 soft top (forum post, no source) | not usable as data; at most a sensitivity range | RR-054 (low) |
| ND road car body width / height | 1.735 m / 1.234–1.240 m | VERIFIED (road) | RR-005 |
| Cup car top speed | no documented ND2 value found. A database figure of 201 km/h has no method stated. A 113.8 mph VIR peak is for the **ND1-era** 2016 Cup car, so it cannot be used (ADR-010) | UNKNOWN | SOUGHT (register 'not obtained' list) (rejected / sought) |

The NC-generation press release figure ($C_D$ 0.34 soft top, 2013) belongs to a different generation and is **not used** (ADR-010).

**What must stay UNKNOWN until real data appears:**
- the Cup car's $C_L$ and aero balance (front/rear lift split) — **no downforce value may be entered** (DB §4);
- $C_D$ and $A$ separately (only the product $C_DA$ is identifiable from straight-line data);
- side force and yaw moment coefficients;
- the height of the centre of pressure;
- ride-height and yaw sensitivity of all of the above.

---

## 2. Model choice

| Option | Captures | Data needed | Verdict |
|---|---|---|---|
| **A. Drag-only with constant $C_DA$; lift term present but 0** | straight-line top speed, coast-down, drag-induced pitch | $C_DA$; $h_D$ | **recommended for S2–S5** |
| B. A + constant front/rear lift coefficients | speed-dependent axle loads | $C_{L,f}A$, $C_{L,r}A$ | structure implemented in A; values stay 0 until data exists |
| C. Coefficient maps vs ride height, pitch, yaw | aero platform sensitivity | wind-tunnel or CFD data | rejected: no data, small car with no aero devices (MP §13) |
| D. Slipstream/draft model | drafting (large at Daytona) | multi-car data | out of scope (one car, no multiplayer: CLAUDE.md) |

---

## 3. Equations (model A/B)

### 3.1 Air-relative velocity
$$\mathbf v_{a,B}=\mathbf v_B-\mathbf R_{EB}^{\mathsf T}\,\mathbf w_E\quad[\mathrm{m/s}],\qquad u_a=v_{a,B,x}$$

where $\mathbf v_B$ is the CG velocity in body axes and $\mathbf w_E$ the wind velocity in the earth frame (environment input; default $\mathbf 0$, ASSUMED). Using only the longitudinal component $u_a$ ignores sideslip and yaw effects on drag (valid for $|\beta|\lesssim 10°$, ASSUMED).

### 3.2 Forces (body axes)
$$F_{D}=-\tfrac12\,\rho\,C_DA\,|u_a|\,u_a\qquad\text{(along }x_B\text{; opposes motion through the air)}$$
$$F_{L,f}=\tfrac12\,\rho\,C_{L,f}A\,u_a^2,\qquad F_{L,r}=\tfrac12\,\rho\,C_{L,r}A\,u_a^2\qquad\text{(along }+z_B\text{; positive = lift, negative = downforce)}$$

| Symbol | Meaning | Unit |
|---|---|---|
| $\rho$ | air density (§4) | kg/m³ |
| $C_DA$ | drag area (drag coefficient × frontal area) | m² |
| $C_{L,f}A$, $C_{L,r}A$ | lift area at the front and rear axle (convention: lift is positive) | m² |
| $F_D$ | drag force | N |
| $F_{L,f}$, $F_{L,r}$ | lift forces applied at the front and rear axle lines | N |

**Application points (moments via [`vehicle_dynamics.md`](vehicle_dynamics.md) §2.2):**
- $F_D$ at $\mathbf r_D=(x_D,0,h_D-h)$ relative to the CG;
- $F_{L,f}$ at $(a,0,\cdot)$ and $F_{L,r}$ at $(-b,0,\cdot)$.

A drag force above the CG gives a nose-up pitch moment $M_y=F_D\,(h_D-h)$ in the ISO sign of PHYSICS_MODEL §1.4. $F_D<0$ at forward speed, so with $h_D>h$ this is $\theta$ decreasing, i.e. nose up. Defining lift at the axle lines makes the aero balance equal to $C_{L,f}/(C_{L,f}+C_{L,r})$, with no separate pitching-moment coefficient.

**Default values:** $h_D=h$ (no drag pitch moment, ASSUMED); $C_{L,f}A=C_{L,r}A=0$ (ASSUMED, **not** an estimate of the real car: road cars usually produce some lift, magnitude unknown here).

### 3.3 Energy and top speed (used for calibration and tests)
At constant top speed $v$ on level ground with no wind:

$$\eta_d\,P_e(\omega_e)=\Big(\tfrac12\rho\,C_DA\,v^2+C_{rr}\,m\,g\Big)v$$

| Symbol | Meaning | Unit |
|---|---|---|
| $P_e(\omega_e)$ | engine power at the engine speed set by $v$ and the 6th-gear overall ratio | W |
| $\eta_d$ | driveline efficiency | — |
| $C_{rr}$ | rolling-resistance coefficient | — |

$P_e$ and $\eta_d$ come from the powertrain doc, $C_{rr}$ from the tyre doc. **Only $C_DA$ can be identified from this equation, and only if the other three are known.** An error in $\eta_d$ or $C_{rr}$ goes straight into the fitted $C_DA$. That is why G-08 allows calibration only against a *documented* top speed, with these assumptions recorded in DECISIONS.md.

Gearing check (Theory): 6th-gear overall ratio 3.455 (ASSUMED reading, RR-002), limiter 785.4 rad/s, unloaded radius about 0.305 m (ASSUMED) give a gear-limited speed of about 69.3 m/s (250 km/h). A drag-limited top speed below this is expected.

### 3.4 Coast-down (preferred calibration data)
In neutral on level ground:

$$m_{eff}\,\dot v=-\big(\tfrac12\rho\,C_DA\,v^2+C_{rr}m g+F_{0}\big)$$

where $m_{eff}=m+\sum I_w/R_e^2$ (+ driveline inertia if coupled) and $F_0$ is the driveline drag force (N). Fitting $\dot v=-(A_0+B_0v^2)$ to logged speed separates $C_DA$ ($B_0$) from the rolling terms ($A_0$) far better than a single top-speed point. **Data source to seek:** any team's logged coast-down or a straight-line speed trace with weather data (SOUGHT (register 'not obtained' list)).

---

## 4. Air density

### 4.1 Dry air (ideal gas)
$$\rho_d=\frac{p}{R_d\,T}$$

| Symbol | Meaning | Value / unit | Status |
|---|---|---|---|
| $p$ | static air pressure | Pa | input |
| $T$ | air temperature | K | input |
| $R_d$ | specific gas constant of dry air | 287.05 J/(kg·K) | VERIFIED (standard; ISO 2533 uses 287.05287) |

### 4.2 Humid air (recommended model)
$$\rho=\frac{p-p_v}{R_d\,T}+\frac{p_v}{R_v\,T},\qquad p_v=\mathrm{RH}\cdot e_s(T)$$
$$e_s(T)=611.21\,\exp\!\Big[\Big(18.678-\frac{T_c}{234.5}\Big)\frac{T_c}{257.14+T_c}\Big]\ \mathrm{Pa},\qquad T_c=T-273.15$$

| Symbol | Meaning | Value / unit |
|---|---|---|
| $p_v$ | partial pressure of water vapour | Pa |
| $R_v$ | specific gas constant of water vapour | 461.495 J/(kg·K) |
| RH | relative humidity | 0–1 |
| $e_s$ | saturation vapour pressure over water (Buck equation, RR-046) | Pa |

Humid air is **lighter** than dry air at the same $p$ and $T$. Example (Theory): 30 °C, 100 kPa, 50 % RH gives $\rho$ = 1.1400 kg/m³ versus 1.1492 kg/m³ dry, 0.8 % lower.

The reference formulation is CIPM-2007 (Picard et al. 2008, RR-045). It adds a compressibility factor and an enhancement factor. Their effect is small compared with the uncertainty in $C_DA$; it is checked by T-AERO-1, not assumed.

### 4.3 Pressure from altitude (when only track elevation is known)
ISO 2533 standard-atmosphere troposphere (RR-047):

$$T(z)=T_0-L\,z,\qquad p(z)=p_0\Big(1-\frac{L\,z}{T_0}\Big)^{\frac{g\,M}{R^{*}L}}$$

| Symbol | Meaning | Value / unit |
|---|---|---|
| $z$ | geopotential altitude | m |
| $T_0$ | sea-level temperature | 288.15 K |
| $p_0$ | sea-level pressure | 101 325 Pa |
| $L$ | temperature lapse rate | 0.0065 K/m |
| $g M/(R^{*} L)$ | exponent | 5.25588 (–) |

The ISA sea-level density is 1.2250 kg/m³. For race conditions, measured local $p$ and $T$ (weather data) should replace the ISA profile. The profile is only a default.

**Validity:** −30 to +50 °C, 70–110 kPa (ASSUMED engineering range; the Buck equation is stated for liquid water at about −40 to +50 °C).

**Effect size (Theory):** density scales with $p/T$. A 25 K swing (10 → 35 °C) changes $\rho$, drag force and top-speed drag power by about 8–9 %. Density falls by about 0.11 kg/m³ (roughly 9–10 %) per 1000 m of elevation near sea level, so track elevation also matters.

---

## 5. Magnitudes (Theory, illustration only)
Suppose $C_DA$ = 0.70 m² (the dev placeholder of §6, **not** car data) and $\rho$ = 1.20 kg/m³:
- $F_D$ = 1050 N at 50 m/s (180 km/h), about 0.095 g of deceleration;
- $F_D$ = 270 N at 25 m/s;
- drag power at 50 m/s = 52.5 kW.

Drag is therefore a first-order effect on straights and top speed, and minor in slow corners. A lift area of even 0.1 m² at 50 m/s would be 150 N, about 1.4 % of the car's weight. This is why lift is a sensitivity case rather than a guess.

---

## 6. Parameter table

| Parameter | Symbol | Value | Unit | Status | Ref |
|---|---|---|---|---|---|
| Drag area | $C_DA$ | **0.70** dev placeholder (sens. 0.60–0.85) | m² | ASSUMED (dev placeholder); see note | — |
| Frontal area (only if needed separately) | $A$ | ≈1.80 (upper bound $W\cdot H$ = 2.14) | m² | ESTIMATED (method: $A\approx 0.84\,W H$ rule of thumb, unregistered, low; better: pixel-count a scaled front-view photo) | RR-005 (W, H) |
| Front / rear lift area | $C_{L,f}A$, $C_{L,r}A$ | 0 / 0 | m² | ASSUMED; true value UNKNOWN; **never enter downforce without data** | — |
| Drag application height | $h_D$ | $= h$ | m | ASSUMED | — |
| Side force, yaw-moment coefficients | — | 0 | — | ASSUMED (not modelled) | — |
| Dry-air gas constant | $R_d$ | 287.05 | J/(kg·K) | VERIFIED (physical constant) | RR-047 |
| Water-vapour gas constant | $R_v$ | 461.495 | J/(kg·K) | VERIFIED (physical constant) | RR-045 |
| Default ambient | $p, T$, RH | 101 325 Pa, 288.15 K, 0 | Pa, K, — | ASSUMED (ISA default) | RR-047 |
| Wind | $\mathbf w_E$ | 0 | m/s | ASSUMED | — |

**Note on the $C_DA$ placeholder.** 0.70 m² is the product of the upper unsourced road-car $C_D$ (0.39) and the estimated frontal area (1.80 m²). The higher road figure was picked because a caged car with race mirrors, open windows (UNKNOWN whether run with windows or nets) and wide 7.5J wheels is unlikely to be slipperier than the road car. That is reasoning, not data; hence ASSUMED.

**Replace it by calibration** (§3.3–3.4) once a documented top speed or coast-down trace for the ND2 Cup car exists, and record the calibration in DECISIONS.md (G-08).

---

## 7. Test plan (DIRECTOR_BRIEF §6)

| ID | Description | Expected (theory) | Inputs | Tolerance |
|---|---|---|---|---|
| T-AERO-1 | **Air density.** Function vs reference values | ISA: 1.2250 kg/m³ at 288.15 K / 101 325 Pa (dry); humid cases vs an independent CIPM-2007 implementation in `tools/` (python-developer) | grid T = 263–323 K, p = 70–110 kPa, RH = 0–1 | ISA 1e-4 relative; CIPM: report the difference and accept < 0.2 % |
| T-AERO-2 | **Drag force.** Constant-speed body, no tyres | $F_D=-\frac12\rho C_DA u^2$; sign reverses when reversing | u = ±10, 30, 50 m/s | 1e-9 relative |
| T-AERO-3 | **Drag-only coast-down.** No rolling resistance, frictionless | $v(t)=v_0/(1+k v_0 t)$, $k=\rho C_DA/(2m)$ | $v_0$ = 50 m/s, 60 s | 0.1 % (first-order dt error; also run at dt/4) |
| T-AERO-4 | **Top-speed balance.** Full throttle in 6th to steady state (S2) | $v$ equals the root of §3.3 for the configured torque curve, $\eta_d$, $C_{rr}$, $C_DA$, $\rho$ | ISA and 35 °C | 0.5 % |
| T-AERO-5 | **Lift split.** Test input $C_{L,f}A$ = 0.1, $C_{L,r}A$ = 0 m² (**test value, not an estimate**) at constant speed | front axle load drops by exactly $F_{L,f}$; rear unchanged; zero change when both are 0 | 50 m/s | 0.5 % |
| T-AERO-6 | **Wind.** 10 m/s headwind at 40 m/s ground speed | drag equals the no-wind drag at 50 m/s | — | 1e-9 relative |
| T-AERO-7 | **Drag pitch moment.** $h_D=h+0.2$ m (test value) at constant speed | pitch moment $F_D\cdot0.2$; nose-up sign per §3.2; front load decreases by $|F_D|\cdot 0.2/L$ | 50 m/s | 0.5 % |
| T-AERO-8 | **Sensitivity.** Lap or straight-line time at $C_DA$ 0.60 / 0.70 / 0.85 and at $\rho$ for 10 °C and 35 °C | report only | — | — |

Validation against the real car: **not possible yet.** It needs a documented ND2 Cup top speed or coast-down trace with ambient conditions.

---

## 8. Limitations
- The single $C_DA$ is unvalidated, and $C_D$ and $A$ are not separately identifiable.
- Lift is 0 by assumption: likely wrong in sign and size for a road-derived body, but no data exists to do better without inventing it.
- No yaw, ride-height or pitch sensitivity of the coefficients.
- No slipstream or draft (large at Daytona; out of scope).
- No cooling-drag change, and no window or net configuration effect.
- Density uses a simplified humid-air formula (checked against CIPM-2007 in T-AERO-1).

## 9. Outstanding questions
1. Are Cup cars run with windows up, down or with a net at the race the sim targets? This affects $C_DA$.
2. Can a team or the series provide a straight-line speed trace (top speed with GPS and weather) or coast-down log? It is the only path to a non-ASSUMED $C_DA$.
3. Does the Mazda/Flis Cup bodywork include a front splitter or rear spoiler that changes lift? It is not documented in RR-001/RR-002 as read so far. **Do not infer downforce from photos.**
4. Track elevation and typical race-day weather for Apex Motorsport Park (MP §14) are needed for the default ambient.

## 10. Proposed register entries (not applied) *(Register ids assigned 2026-12-15 by technical-researcher; see `docs/RESEARCH_REGISTER.md`.)*
| Proposed id | Source | Reliability | Used for |
|---|---|---|---|
| RR-054 | ND road-car $C_D$ claims: mazda-specs.com 2016-present body specs (https://mazda-specs.com/mx-5-miata/2016-present/body/specs/), automobile-catalog.com 2016 MX-5 Sport (its own estimate), forum.miata.net thread t=619502 | Low (no primary source) | record only; sensitivity range; **not a parameter source** |
| SOUGHT (register 'not obtained' list) | Sought, not obtained: documented ND2 Cup top speed or coast-down; IMSA timing "top speed" columns, if published per car, would be a candidate. Rejected: 2016 (ND1) Cup Lightning Lap VIR peak 113.8 mph (wrong generation, ADR-010); lapmeta 201 km/h (no method) | — | $C_DA$ calibration |
| RR-045 | Picard, A., Davis, R.S., Gläser, M., Fujii, K., "Revised formula for the density of moist air (CIPM-2007)", *Metrologia* 45 (2008) 149–155 | High | reference density for T-AERO-1; $R_v$ |
| RR-046 | Buck, A.L., "New equations for computing vapor pressure and enhancement factor", *J. Appl. Meteorol.* 20 (1981) 1527–1532 (the constants 18.678/234.5/257.14 are Buck's later revision; confirm on registration) | High | $e_s(T)$ |
| RR-047 | ISO 2533:1975, *Standard Atmosphere* | High | ISA defaults, $R_d$, altitude profile |

## 11. Proposed parameter changes (director approval; not applied)
- `aero.cda` 0.70 m², **ASSUMED (dev placeholder)**, note "unsourced road-car Cd 0.39 × estimated A 1.80; sensitivity 0.60–0.85; replace by calibration (G-08)".
- `aero.cla_front`, `aero.cla_rear` = 0, ASSUMED, note "true value UNKNOWN; do not enter downforce without data".
- `aero.drag_height` = CG height, ASSUMED.
- `environment.default` = ISA sea level, dry, no wind, ASSUMED.

---

## 12. Plain-language section (for the owner)

**Drag.** The air pushes back on the car, and the push grows with the *square* of speed: twice as fast means four times the drag, and eight times the power needed to overcome it. That is why top speed is so hard to raise. Everything about the car's shape is rolled into one number, $C_DA$ (the "drag area"). We don't have it for the Cup car, so we use a reasoned placeholder and will correct it once we find a real top-speed or coast-down measurement.

**Lift and downforce.** Air flowing over a car can also push it up (lift) or down (downforce). Downforce gives grip, so inventing it would make the sim car faster than the real one for no reason. The Cup car has no wings and moveable aero is banned. We set lift to zero and say plainly that this is an assumption, not a measurement.

**Air density.** Hot, humid or high-altitude air is thinner, so drag is lower (and the engine also makes a bit less power, which is the powertrain doc's job). The formula is the ideal-gas law, with a correction for water vapour, which is lighter than air. A hot summer day versus a cool morning changes drag by roughly 8 %.

**Why so little aero?** For a 180 hp car with no wings, aerodynamics mainly decides top speed and how hard the car pulls at the end of a straight. The tyres and suspension decide almost everything in the corners, so that is where the modelling effort goes.
