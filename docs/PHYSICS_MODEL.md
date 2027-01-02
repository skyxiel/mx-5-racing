# PHYSICS_MODEL.md — MX-5 Cup simulator physics specification

Owner: `simulation-engineer`. Status: **v0.2 (2026-12-15)**: conventions, unit strings, timestep and integrator (ADR-013/015 as amended by ADR-026), state outline, update order with corner elements from stage 1 (ADR-025), and the stage-1 model-to-code spec (§4.3). No vehicle, tyre or suspension parameters appear here: those come from `VEHICLE_SPECIFICATION.md` / `RESEARCH_REGISTER.md` and from the model choices of `vehicle-dynamics-researcher`.

Brief references: MASTER_PROMPT §7 (architecture, timestep), §8 (staged vehicle model), §20 (validation), §26 (SI units, separation of state/inputs/parameters). Limitations are numbered `KL-xxx` in [`KNOWN_LIMITATIONS.md`](KNOWN_LIMITATIONS.md).

Tags used for every numeric choice: **VERIFIED / PUBLISHED-INCOMPLETE / ESTIMATE / ASSUMPTION / PLACEHOLDER**, plus **EXACT** for unit-conversion factors that are exact by definition (no research id needed). Numbers in this file are EXACT, ASSUMPTION, or order-of-magnitude ESTIMATEs quoted from `docs/research/numerical_simulation.md` to justify numerical choices; no Mazda data appears here.

---

## 1. Conventions

Each rule is followed by **Why:**, the one-line reason.

### 1.1 Units

| Quantity | Internal unit | Notes |
|---|---|---|
| length, position, displacement | m | |
| time | s | simulation time = `step_count × dt` (integer counter, §2.6) |
| mass | kg | |
| force | N | |
| moment / torque | N·m | |
| linear velocity / acceleration | m/s, m/s² | |
| angle (all: steer, slip, camber, roll, pitch, yaw) | rad | |
| angular velocity (body, wheel, engine) | rad/s | engine speed is **not** stored in rpm |
| pressure | Pa | |
| power | W | |
| temperature | K | |
| stiffness / damping | N/m, N·s/m (linear); N·m/rad (torsional) | |
| inertia | kg·m² | |
| slip ratio, normalised controls | dimensionless | |

- **All C++ physics code uses SI only, as `double`.** Why: one unit system means no conversion can hide inside an equation, and `double` keeps rounding error far below model error.
- **Gravity: g = 9.80665 m/s² (standard gravity), ASSUMPTION.** Why: exact by definition, and the real local value (≈9.78 to 9.83 m/s²) differs by under 0.3 %, far less than other model uncertainty; revisit only if validating against data that is that precise.

### 1.2 Boundary conversions: the complete list

A "boundary" is the only place a non-SI number may exist. There are exactly four boundaries:

- **B1, config/data import** (C++ vehicle-config and track loaders): source data arrives in published units.
- **B2, GDExtension binding** (`physics/integration/` or `godot_ext/`): Godot ↔ C++ (axes, sign, float precision).
- **B3, Godot UI/HUD** (`godot/ui/`): numbers shown to the driver.
- **B4, Python tools** (`tools/`, dashboard): numbers shown in plots and reports.

Telemetry CSV files are **SI, ISO axes** (they are data, not display); B4 converts for plots.

| # | Conversion | Factor | Tag | Where | Why there |
|---|---|---|---|---|---|
| C1 | km/h → m/s | ÷ 3.6 | EXACT | B1 (published speeds) | read once, used as SI everywhere after |
| C2 | m/s → km/h | × 3.6 | EXACT | B3 speedometer, B4 plots | only humans want km/h |
| C3 | mph ↔ m/s | 1 mph = 0.44704 m/s | EXACT | B1, B3 (optional unit setting), B4 | US-series data and US drivers |
| C4 | rpm → rad/s | × 2π/60 | EXACT | B1 (torque curves, rev limit) | published engine data is in rpm |
| C5 | rad/s → rpm | × 60/(2π) | EXACT | B3 tachometer, shift lights; B4 | drivers read rpm |
| C6 | deg → rad | × π/180 | EXACT | B1 (camber, toe, caster, steering lock, steering-wheel rotation) | setup sheets are in degrees |
| C7 | rad → deg | × 180/π | EXACT | B3 (steering display, debug), B4 | humans read degrees |
| C8 | in → m | × 0.0254 | EXACT | B1 | US setup data (ride height, wheelbase in in) |
| C9 | lb → kg | × 0.45359237 | EXACT | B1 | US weights / minimum race weight |
| C10 | lbf → N | × 4.4482216152605 | EXACT | B1 | US forces |
| C11 | lbf/in → N/m | × 175.126835246 (= C10/C8) | EXACT (derived) | B1 | spring rates are often quoted in lbf/in |
| C12 | psi → Pa | × 6894.75729317 (= C10/C8²) | EXACT (derived) | B1 (tyre/brake pressure); B3 tyre-pressure display | |
| C13 | bar / kPa → Pa | × 10⁵ / × 10³ | EXACT | B1, B3 | |
| C14 | hp (mechanical) → W | × 745.69987158227 | EXACT | B1 | US power ratings |
| C15 | PS → W | × 735.49875 | EXACT | B1 | European/Japanese power ratings |
| C16 | kW → W | × 10³ | EXACT | B1 | |
| C17 | °C ↔ K | ± 273.15 | EXACT | B1, B3, B4 | temperatures quoted in °C |
| C18 | m/s² → g | ÷ 9.80665 | EXACT | B3 g-meter, B4 | "lateral g" is the usual display unit |
| C19 | ISO axes ↔ Godot axes | matrix **M** (§1.3.3) | EXACT | B2 only | Godot is Y-up, ISO is Z-up |
| C20 | `VehicleControls.steering` sign flip | × (−1) | EXACT | B2 only (§1.5) | input layer uses "+ = right", ISO uses "+ = left" |
| C21 | `double` → Godot `float`/`Vector3`/`Transform3D` (32-bit in standard builds) | cast | n/a | B2 only | render precision is enough; physics never sees float32 |
| C22 | seconds → `mm:ss.mmm` | formatting | n/a | B3, B4 | lap-time display |
| C23 | mm → m | × 10⁻³ | EXACT | B1 | metric drawings and setup sheets (ride height, travel, offsets) |
| C24 | lbf·ft → N·m | × 1.3558179483314004 (= C10 × 0.3048) | EXACT (derived) | B1 | US torque figures (engine, wheel-nut and diff torques) |

Rules:
- **Each conversion factor is defined once** (C++: one `units` header for B1/B2; GDScript: one units script for B3; Python: one module for B4). Why: a factor typed twice is a factor that can be typed wrong once.
- **Config files may carry a unit next to a value; the loader converts and rejects unknown units.** Why: a spring rate without a unit is ambiguous by a factor of 175 (C11).
- **The unit-conversion tests in §5 cover every row (C1–C18, C23, C24 by T-UNIT-1, C19 by T-AX-1..3).** Why: MASTER_PROMPT §20 lists unit conversions as a required mathematical test.

#### 1.2.1 Unit strings accepted by the config loader (B1)
The `unit` field of a config value (ADR-016) must be **exactly one of these strings** (ASCII, `*` for product, `^` for power, `/` once at most). Anything else is rejected with the parameter name in the error. Why: one spelling per unit means a typo is an error, not a silently different unit.

| `unit` string | Converts to (SI) | Factor | Row | Typical use |
|---|---|---|---|---|
| `m` | m | 1 | — | lengths, positions |
| `mm` | m | 10⁻³ | C23 | travel, ride height, offsets |
| `in` | m | 0.0254 | C8 | US dimensions |
| `m^2` | m² | 1 | — | frontal/piston areas, CdA |
| `m^3` | m³ | 1 | — | displacement, fluid volumes |
| `kg` | kg | 1 | — | masses |
| `lb` | kg | 0.45359237 | C9 | US weights |
| `kg*m^2` | kg·m² | 1 | — | inertias |
| `s` | s | 1 | — | times (shift time, delays) |
| `N` | N | 1 | — | forces |
| `N/m` | N/m | 1 | — | linear stiffness |
| `lbf/in` | N/m | 175.126835246 | C11 | US spring rates |
| `N*s/m` | N·s/m | 1 | — | linear damping |
| `N*m` | N·m | 1 | — | torques |
| `lbf*ft` | N·m | 1.3558179483314004 | C24 | US torques |
| `N*m/rad` | N·m/rad | 1 | — | torsional stiffness, roll stiffness |
| `N*m*s/rad` | N·m·s/rad | 1 | — | torsional damping |
| `rad` | rad | 1 | — | angles |
| `deg` | rad | π/180 | C6 | setup angles, steering lock |
| `rad/s` | rad/s | 1 | — | angular speeds |
| `rpm` | rad/s | 2π/60 | C4 | engine speeds |
| `m/s` | m/s | 1 | — | speeds |
| `km/h` | m/s | 1/3.6 | C1 | published speeds |
| `mph` | m/s | 0.44704 | C3 | US speeds |
| `m/s^2` | m/s² | 1 | — | accelerations |
| `Pa` | Pa | 1 | — | pressures |
| `kPa` | Pa | 10³ | C13 | pressures |
| `bar` | Pa | 10⁵ | C13 | pressures |
| `psi` | Pa | 6894.75729317 | C12 | tyre/brake pressures |
| `W` | W | 1 | — | power |
| `kW` | W | 10³ | C16 | power |
| `hp` | W | 745.69987158227 (mechanical hp) | C14 | US power ratings |
| `PS` | W | 735.49875 | C15 | European/Japanese ratings |
| `K` | K | 1 | — | temperatures |
| `degC` | K | + 273.15 (offset, not factor) | C17 | temperatures |
| `kg/m^3` | kg/m³ | 1 | — | air density |
| `none` | dimensionless | 1 | — | ratios, coefficients, fractions, counts |
| `teeth` | dimensionless count | 1 (value must be a positive integer) | — | gear tooth counts; ratios are formed in the loader |
| `text` | not a number | — | — | names, part numbers, enumerations; the value must be a string and is never used in arithmetic |

- **Where the config schema declares a dimension for a field, the loader also rejects a unit of the wrong dimension** (e.g. `lbf/in` on a torque). Why: an accepted unit on the wrong field is the same mistake as an unknown unit.
- `text` values are never converted; `teeth` values are checked to be integers. Why: a non-integer tooth count is a transcription error.

### 1.3 Axes and frames

#### 1.3.1 Standard: ISO 8855 (vehicle dynamics vocabulary)
- **The physics uses ISO 8855 axes: right-handed, x forward, y left, z up.** Why: it is the convention of most modern vehicle-dynamics literature and of Pacejka's *Tyre and Vehicle Dynamics*, so equations can be copied without re-deriving signs; z-up also means "up" is positive for loads and heights. (SAE J670 uses z down and y right; it is not used.)

Frames (all right-handed, ISO-oriented):

| Frame | Symbol | Origin | Axes |
|---|---|---|---|
| Earth-fixed (world) | E | track datum (defined by the track data) | X_E, Y_E horizontal, Z_E up (opposite to gravity) |
| Vehicle body | B | sprung-mass (stage 1: whole-vehicle) centre of mass | x_B forward along the body, y_B left, z_B up |
| Wheel *i* | W_i | contact point of wheel *i* | x_W: intersection of wheel plane and road plane, pointing forward; z_W: road normal, up; y_W = z_W × x_W (left) |

- **The earth is flat and non-rotating.** Why: Earth curvature and Coriolis effects are negligible over a ~km track (KL-011).
- **Wheel order is FL, FR, RL, RR (index 0..3); "left" means the +y side.** Why: a fixed order makes arrays, telemetry columns and tests unambiguous.

#### 1.3.2 Godot world axes
Godot 4 is right-handed with **+X right, +Y up, −Z forward** (a `Node3D` with identity basis faces −Z; `Vector3.FORWARD = (0, 0, −1)`).

#### 1.3.3 ISO → Godot transform (C19, applied only in B2)
Choose the identity orientation of the car in physics to coincide with Godot's "identity faces −Z", so the axes map as:

| ISO axis | Godot axis |
|---|---|
| +x (forward) | −Z |
| +y (left) | −X |
| +z (up) | +Y |

As a matrix acting on column vectors, `v_godot = M · v_iso`:

```
        [ 0  -1   0 ]          (x_g, y_g, z_g) = (-y_iso,  z_iso, -x_iso)
  M  =  [ 0   0   1 ]
        [-1   0   0 ]          (x_iso, y_iso, z_iso) = (-z_g, -x_g, y_g)     (M⁻¹ = Mᵀ)
```

- **det M = +1, so M is a pure rotation (no mirror).** Why: right-handed maps to right-handed, so cross products, angular velocities and moments transform with the same M as ordinary vectors, with no extra sign flips.
- **The same M is used for the earth frame (E → Godot world) and the body frame (B → car node).** Why: then one rule converts everything.
- Conversion rules in B2:
  - position: `p_g = M · p_E`
  - any vector (velocity, force, angular velocity, moment): `v_g = M · v_iso`
  - orientation: `R_g = M · R_EB · Mᵀ` (R_EB = body→earth rotation matrix from the quaternion, §3.1); a Godot `Basis` is built from `R_g`.
- **Track geometry for physics is stored in the E frame; any Y-up asset (glTF/Godot) is converted with Mᵀ in the track loader (B1).** Why: the physics library must never contain Godot's axis convention.

Useful consequences (checked by test T-AX-3, §5):
- **Yaw agrees in both systems:** a left turn is a positive rotation about ISO +z and about Godot +Y. Why: both are right-handed with the same "up", so `rotation.y` in Godot and ψ in physics have the same sign.
- **Wheel spin on screen:** forward rolling is +Ω about the wheel's +y (ISO), which is rotation about **−X** in Godot: the wheel mesh's rotation about X *decreases* when rolling forward.

### 1.4 Sign conventions

Angles about body axes follow the right-hand rule about the ISO axis named.

| Quantity | Symbol | Positive when… | Why this definition |
|---|---|---|---|
| Roll angle / rate | φ, p | right side goes down (rotation about +x) | right-hand rule about forward axis |
| Pitch angle / rate | θ, q | nose goes **down** (rotation about +y, which points left) | right-hand rule about +y; ISO consequence, easy to get wrong, hence tested |
| Yaw angle / rate | ψ, r | counter-clockwise seen from above = turning **left** | right-hand rule about +z (up) |
| Longitudinal / lateral / vertical force | F_x, F_y, F_z | along +x (forward) / +y (left) / +z (up) | follows axes; no special cases |
| Moments | M_x, M_y, M_z | right-hand rule about the axis | same rule as angles |
| Longitudinal / lateral acceleration | a_x, a_y | forward / to the left (a left-hand corner gives a_y > 0) | follows axes; the HUD may display magnitude or flip for "driver feel" at B3 only |
| Tyre normal load | F_N | always ≥ 0: magnitude of the road's push on the tyre along +z_W | avoids "is the load negative?" confusion; F_z,road-on-tyre = +F_N |
| Steering-wheel angle | δ_H | wheel turned **counter-clockwise** seen by the driver (left turn) | rotation about +z-ish column axis, consistent with yaw |
| Road-wheel steer angle | δ_i | wheel *i* turned to the **left** (rotation of x_W about +z) | a positive steer produces a positive (left) yaw rate at forward speed |
| Wheel spin | Ω_i | rolling forward (rotation about +y_W) | positive Ω for normal driving; v ≈ Ω·R_e |
| Engine speed | ω_e | normal running direction | engines run one way; stored in rad/s |
| Slip ratio | κ | wheel turning **faster** than free rolling (traction); −1 = locked wheel moving forward | drive gives κ > 0, braking κ < 0; matches Pacejka |
| Slip angle | α | contact-point velocity points to the **right** of the wheel heading (wheel "slides" right relative to its plane) | chosen so F_y and α have the **same sign** in the linear range (F_y ≈ C_α·α, C_α > 0), as in Pacejka's book; see note |
| Inclination angle (tyre model input) | γ_i | top of wheel leans to the **right** (rotation of the wheel plane about +x_W) | right-hand rule, same for every wheel; what a tyre model needs |
| Camber angle (setup) | c_i | top of wheel leans **outward** from the car; race cars run negative camber (top inward) | the conventional setup-sheet sign, identical for left and right |

Defining formulas (contact-point velocity components v_cx, v_cy expressed in W_i; R_e = effective rolling radius):

```
κ  = (Ω·R_e − v_cx) / |v_cx|
α  = atan2(−v_cy, |v_cx|)        (equivalently tan α = −v_cy / |v_cx|)
γ_FL = −c_FL,  γ_RL = −c_RL       (left wheels: "top outward" = top to the left = −γ)
γ_FR = +c_FR,  γ_RR = +c_RR       (right wheels: "top outward" = top to the right = +γ)
```

- **Slip-angle note.** Standards and textbooks disagree on the sign of α (some give α and F_y opposite signs). This project defines α **by the formula above**, which is what code and tests use. Why: a formula cannot be misread, and the F_y-same-sign choice removes a minus sign from every tyre formula. Before any published tyre coefficients are used, the vehicle-dynamics researcher must confirm the source's sign convention and convert at B1 (KL-012).
- **Both κ and α divide by |v_cx|**, which goes to zero at standstill. Why noted here: the singularity is real physics of the steady-state slip definition, not a bug. The model therefore never evaluates these formulas as tyre inputs: from stage 2 the tyre uses the lagged slip states κ′, q′ (= lagged tan α) of §2.2.1, which need no division by |v_cx| (ADR-026, KL-001). The formulas above remain the **steady-state definitions** (telemetry, test oracles).

### 1.5 Steering input mapping

Chain from driver to road wheels:

```
device ──(input layer, Godot)──► VehicleControls.steering  s ∈ [−1, 1],  +1 = full lock clockwise (turn RIGHT)
        ──(B2 binding, C20)───► DriverInputs.steer_cmd     u = −s,  u ∈ [−1, 1],  +1 = full lock LEFT (ISO sign)
        ──(C++ steering model)─► δ_H = u · δ_H,lock          steering-wheel angle, rad, ISO sign
        ──(C++ steering model)─► δ_FL, δ_FR = f(δ_H)          road-wheel angles, rad (ratio / Ackermann: later stage)
```

- **The sign flip happens exactly once, in the GDExtension binding (B2), when `VehicleControls` is copied into the C++ `DriverInputs` struct.** Why: the input layer stays driver-oriented ("+ = right" is what a calibration screen shows), the physics stays ISO, and the binding is already the one place that knows both conventions.
- **The binding does only the sign flip; it does not scale to an angle.** Why: the lock angle δ_H,lock is a vehicle parameter (PLACEHOLDER until researched, B1 converts it from degrees) and belongs to the physics model, not to the binding; it also lets the headless runner feed `steer_cmd` directly with ISO signs.
- **Headless scenario files use the ISO sign (`steer_cmd`, + = left).** Why: they talk to the C++ library directly, with no Godot boundary in between.
- End-to-end check (test T-STEER-1): `s = +1` at forward speed → `u = −1` → δ < 0 → r < 0 (clockwise from above) → Godot `rotation.y` decreasing → heading rotates from −Z toward +X → **the car turns right on screen**.
- Open point: if the physical wheel's rotation range differs from the car's lock-to-lock, the input layer's normalisation decides whether the mapping is 1:1 in degrees. This is an input-layer/calibration matter (KL-013).

Other controls cross B2 unchanged (dimensionless, same meaning): `throttle`, `brake`, `clutch` ∈ [0, 1] (pedal travel, not force); `gear_up`/`gear_down` are edge events (§2.3).

---

## 2. Fixed timestep, integrator, interpolation, determinism

### 2.1 Two clocks
| Clock | Rate | Who runs it | Purpose |
|---|---|---|---|
| **Outer tick** | f_tick = Godot `physics/common/physics_ticks_per_second` | Godot's fixed-step loop (`_physics_process`) | sample controls, advance physics by N substeps, publish a snapshot |
| **Physics substep** | 1/dt | C++ library | integrate the vehicle |

- **dt = 1/960 s ≈ 1.042 ms. ASSUMPTION** (configurable; must be confirmed by the convergence test T-NUM-2; ADR-013 as amended by ADR-026). Why: (1) the estimated spring-like modes of this car have ω·dt ≤ 0.26 at 1/960 s, far inside the stability limit of 2, so dt is set by accuracy, and the stiff wheel/tyre states are handled by the integrator exceptions of §2.2.1 rather than by dt (§2.4; `docs/research/numerical_simulation.md` §4–5); (2) 960 is divisible by 60, 120, 240 and 480, so every common outer-tick rate gives a whole number of substeps.
- **Amended by ADR-031 (2026-12-18): the sim runs dt = 1/1920 s (8 substeps of the 240 Hz tick)**, the fallback below, because T-NUM-2 and T-NUM-11 were outside tolerance at 1/960 s.
- **Fallback: dt = 1/1920 s** (N = 16 at 120 Hz, 32 at 60 Hz) if T-NUM-2 shows the error at 1/960 s is above tolerance. Why: it halves the error of a first-order method at twice the cost, keeps N an integer, and needs no other change. The step-cost target (T-PERF-1, §5) is set so that the fallback still runs in real time.
- **N = dt_tick / dt must be an integer; the library rejects a configuration where it is not.** Why: a whole number of substeps per tick means each tick advances exactly the same simulated time, with no leftover fraction to accumulate, so the input timing is identical in Godot and in headless replays.
- **Proposed f_tick = 120 Hz (N = 8). ASSUMPTION; Godot's default is 60 Hz (N = 16), which also works.** Why: 120 Hz halves input-sampling latency (8.3 ms instead of 16.7 ms) at negligible cost; the project setting belongs to the godot-developer/architect (listed as a decision).
- **The outer loop is Godot's own fixed-step accumulator; Godot's `delta` is not passed to the physics, only N.** Why: Godot already decouples `_physics_process` from the render rate with an accumulator (MASTER_PROMPT §7 requirement), and passing an integer avoids float drift in elapsed time.
- **Simulation time is `step_count × dt` with `step_count` a 64-bit integer.** Why: adding dt a million times in floating point drifts; multiplying an integer does not.
- If rendering is so slow that Godot cannot run all ticks (`physics/common/max_physics_steps_per_frame`), simulated time runs slower than real time rather than taking bigger steps (KL-008). Why: a bigger dt could go unstable; a slower clock is only an inconvenience.

### 2.2 Integrator: semi-implicit (symplectic) Euler
Per substep, with all forces evaluated from the state at step k:

```
v_{k+1} = v_k + dt · a(x_k, v_k, controls)       (velocities first: linear, body angular, wheel spin, engine speed)
x_{k+1} = x_k + dt · v_{k+1}                     (then positions/orientation, using the NEW velocities)
```

- **Choice: semi-implicit Euler, first order. Why:**
  - It needs **one** evaluation of all forces per step. RK4 needs four, and tyre/suspension/drivetrain evaluation is the expensive part.
  - For an undamped spring-mass it keeps the oscillation amplitude bounded when ω·dt < 2, whereas explicit Euler makes every oscillation grow. Suspension and tyres are full of springs.
  - It copes with discontinuities (gear change, bump stop, friction limit, kerb) without the false confidence of a high-order method stepping across a jump.
  - First-order error is controlled by choosing dt small (it is ~1 ms) and **proven** by the convergence test, not assumed (KL-004).
- RK4 (or another higher-order method) is kept as a **test-only reference** for smooth cases (free rigid body, spring-mass), so the convergence test has an accurate baseline.
- **Orientation: unit quaternion q_EB (Hamilton convention, scalar-first (w, x, y, z), rotates body vectors into earth: v_E = q v_B q*).** Update with the exponential map, then renormalise:
  `q_{k+1} = normalize( q_k ⊗ exp(½ · ω_B,k+1 · dt) )`.
  Why: quaternions have no gimbal lock (Euler angles do at 90° pitch, e.g. a rolled car), the exponential map is exact for constant ω over a step, and renormalising stops rounding from turning the rotation into a scale.
- **Euler angles (ψ, θ, φ, ISO z–y′–x″ order) are output only** (telemetry, HUD). Why: they are what engineers read, but they are bad for integration.
- **Rotational dynamics use Euler's equations in the body frame**: `I_B · dω_B/dt = M_B − ω_B × (I_B · ω_B)`. Why: the inertia tensor is constant in the body frame, so it is never rotated; the gyroscopic term is kept so that rotations stay correct for any body shape.
- **Scope of plain semi-implicit Euler (ADR-026):** rigid body, suspension (corner elements, later unsprung masses), steering, and driveline torsion if modelled. The exceptions below apply to the states whose forces depend on the velocity being updated, where semi-implicit Euler is no better than explicit Euler (`numerical_simulation.md` §3).

#### 2.2.1 Integrator exceptions (ADR-026)
1. **Wheel spin and tyre slip states: linearly implicit, per block, taken at the middle of the step (θ = ½; ADR-323).** A *block* is one front wheel's spin Ω_i with its lagged slip states (κ′_i, q′_i) (κ′ from stage 2, q′ from stage 3). The **driven (rear) axle is one block**: both rear wheels with their slip states, coupled through the differential and LSD, **plus the engine speed ω_e whenever the clutch is STUCK** (item 2), because then all three speeds are kinematically or frictionally coupled (ADR-026 item 3). Size: 3 states per front block, up to 7 for the rear block. Update:
   ```
   f   = rhs_b(s_k)                 one tyre evaluation, everything outside the block (body velocity,
                                    F_N, steer angle, controls) taken from step k
   J   = ∂rhs_b/∂s_b at s_k         analytic, from the tyre model's slope and the driveline equations
   s_{k+1} = s_k + (I − θ·dt·J)⁻¹ · dt·f      solved by fixed-order Gaussian elimination (≤ 7×7)
   ```
   - **θ = ½** (setting `wheel_solve_theta`) makes the step second order. Until physics version 2 it was 1 (linearly implicit Euler): the wheels' own swing of 14 Hz against the tread came out 5 % too slow and 2 % too damped at 1/1920 s, twice that at 1/960 s (KL-020). Now 0.1 % and 0.25 %. The fastest rate of any car's block is 0.2/dt (0.4/dt at 1/960 s) at normal loads, and 0.42/dt (0.83/dt) with six times the load and up to 90 m/s, far from the 2/dt where θ = ½ would start to ring. The constraint torques of stuck pairs, the carcass damper's force on the body and the sideways slip q′ use the same θ. For q′ it matters most on karts, whose tyres are short: at 40 m/s the side force built up 2.5 percentage points wrong, now 0.004 (car tyre 1.3, now 0.006; T-TC-10).
   - Lagged slip states (tyre model MX5-T1, `docs/research/tyres.md` §4.7): `σ_κ·dκ′/dt + |V_cx|·κ′ = Ω·R_e − V_cx`, `σ_α·dq′/dt + |V_cx|·q′ = −V_cy`; constant σ in v1; a **documented low-speed damping** term below the blend speed v_low (ADR-026 item 4; KL-017).
   - **Pivot guard:** past the tyre force peak J has a positive (physically unstable) eigenvalue and I − θ·dt·J can approach singularity. If the smallest pivot is below ε_pivot, the positive-slope terms of J are set to zero for that step (explicit treatment of the unstable part) and the counter `implicit_pivot_guard` is incremented and logged. Why: lock-up and wheelspin are real instabilities the model must show, not hide; the counter lets tests (T-NUM-8) detect the guard firing where it should not.
   - The body receives the tyre forces evaluated at step k (state s_k). Why: keeps the §4 principle "all forces from the state at step k"; T-NUM-2 checks the resulting coupling error, which is first order like the rest.
   - Why this exception: with steady-state slip the wheel-spin update is unstable below v_crit ≈ 2–9 m/s at any practical dt, and even with lagged slip the margin is thin at short relaxation lengths and near the force peak. The implicit block is stable for any speed at the cost of one 2×2 to 5×5 solve per block (`numerical_simulation.md` §4.2–4.4, §5).
2. **Dry friction (brakes, clutch, LSD clutch packs): stick/slip, never tanh or linear smoothing.** For each friction pair with relative speed Δω, static capacity T_s and kinetic torque T_k, after the other torques of the step are known:
   ```
   T_stop = torque that makes Δω_{k+1} = 0 this step (from the pair's reduced inertia and the other torques)
   if pair is STUCK and |T_stop| ≤ T_s            → stays STUCK, friction torque = T_stop, Δω_{k+1} = 0
   if pair is SLIPPING and Δω would change sign   → becomes STUCK if |T_stop| ≤ T_s, else slips with −T_k·sign(Δω_k)
   otherwise                                        → SLIPPING, friction torque = −T_k·sign(Δω_k)
   ```
   The STUCK/SLIPPING flag of each pair is a discrete state (§3.1). Why: a smoothed friction law needs a transition width of 0.3–1.7 rad/s to be stable at 1/960 s, which lets a braked car creep on a slope (KL-003); the stick/slip treatment is exact at the stop and stable for any dt (Karnopp-type, `numerical_simulation.md` §4.7). Brake and wheel: the brake pair is between the wheel and the (fixed) upright, so it is applied inside the wheel block; the clutch pair decides whether ω_e joins the rear block, and the LSD pair's state decides whether the two rear wheels turn together (STUCK) or differ (SLIPPING) inside it (item 1). Order within a step: the friction-pair states are decided first from the step-k torques, then the blocks are solved with those states.
3. **Contact: penalty (compliant) force laws only, no constraint solver.** Corner elements, tyre vertical springs, bump stops, droop stops and any test-only anchoring are spring–dampers that push only (force clipped at ≥ 0 where unilateral), with force continuous at first touch. Suspension kinematics are algebraic in one travel coordinate per corner; linkages are never simulated as jointed rigid bodies. Why: every contact here is a physical spring (tyre, elastomer bump stop) and the estimated stiffest ones have ω·dt ≤ 0.2; a constraint solver would add cost, iteration-order sensitivity and determinism risk for no gain (`numerical_simulation.md` §7).
4. **No small inertia between two stiff elements.** The steering rack, pinion and EPS motor are lumped into one inertia with the steering column; the clutch disc, gearbox input shaft and differential gears are lumped with a neighbouring inertia. Why: a free small mass between stiff springs reaches ω·dt ≈ 1–1.9 at 1/960 s, at the stability limit and with no accuracy (`numerical_simulation.md` §4.5–4.6).
5. **No RK4 at run time.** RK4 remains a test-only reference for smooth cases. Why: its real-axis stability limit is only 1.4× that of Euler, at four force evaluations per step.

### 2.3 Sub-stepping and control hold
- **Controls are held constant across the N substeps of an outer tick (zero-order hold).** Why: Godot samples input once per tick, and holding it makes "same control sequence → same result" exact (KL-005 covers the latency; KL-010 the effect on force feedback).
- **Edge events (`gear_up`, `gear_down`) are delivered on the first substep of the tick and consumed once.** Why: the input layer guarantees one tick per press; applying them on every substep would shift N gears.
- After the N substeps, the library publishes one **snapshot** (pose, velocities, wheel angles/spins, suspension travel, engine speed, gear, telemetry channels). Godot reads only snapshots, never internal state. Why: separates physical state from rendering data (MASTER_PROMPT §26).

### 2.4 Stability and accuracy reasoning (why ~1 kHz, why convergence tests)
Full analysis, formulas and estimated inputs: `docs/research/numerical_simulation.md` §3–5 (estimates only; re-run when the parameter database has values). Summary:

1. **Spring-like modes** (ω_n = √(k/m)): semi-implicit Euler is stable for ω_n·dt < 2, or (ω_n·dt)² + 4ζ·ω_n·dt < 4 with damping, and accurate with ≥ 20 steps per period (ω_n·dt ≲ 0.3). Estimated for this car at 1/960 s: ride ≈ 2 Hz, wheel hop ≈ 14 Hz (27 Hz on the bump stop), steering and driveline torsion 10–40 Hz; largest ω_n·dt ≈ 0.26. **Stable with margin; dt is set by accuracy (T-NUM-2).**
2. **Velocity-dependent forces** (tyre slip, dampers, friction) behave as under explicit Euler, because the force depends on the velocity being updated: stable for dt < 2τ. The stiff case is **wheel spin with steady-state slip**, τ_κ = I_w·|v_cx| / (C_κ·R_e²), unstable below `v_crit = dt·C_κ·R_e²/(2·I_w)` ≈ 2–9 m/s at 1/960 s for estimated parameters, whatever dt (a smaller dt only lowers v_crit). Hence the lagged slip states and the implicit wheel blocks of §2.2.1, which remove this limit (ADR-026).
3. **Dry friction** smoothed to a continuous law is stiff in the same way; hence stick/slip (§2.2.1 item 2).
4. **Contact** stiffness is physical and bounded (§2.2.1 item 3); any new penalty element must keep ω·dt < 0.5 at its stiffest point, checked by the stability sweep T-NUM-8.

Required tests (in §5): convergence at dt, dt/2, dt/4, dt/8 (first-order error ratio ≈ 2 per halving), stability sweeps, energy checks, standstill tests.

### 2.5 Render interpolation
- Godot renders at its own rate, between outer ticks. The car is drawn at the **interpolated pose between the previous and the current snapshot**, using `f = Engine.get_physics_interpolation_fraction()` ∈ [0, 1): position `lerp(p_prev, p_curr, f)`, orientation `slerp(q_prev, q_curr, f)` (wheel spin, steer and suspension travel likewise). Why: without it, at 120 Hz physics and 144 Hz rendering the car would visibly stutter (some frames repeat a pose).
- Godot's built-in 3D physics interpolation (`physics/common/physics_interpolation`) does exactly this for nodes whose transforms are set in `_physics_process`, and may be used instead of hand-written lerp; either way **the interpolation is display-only and never fed back into physics**. Why: the physics must not depend on the render rate.
- Cost: the displayed car lags the newest physics state by up to one outer tick (KL-006).

### 2.6 Determinism, repeatability, precision
- **Requirement: same library binary + same parameters + same initial state + same per-tick control sequence ⇒ bit-identical state after any number of steps.** Why: repeatable runs make regression tests, replays and A/B setup comparisons meaningful (MASTER_PROMPT §20 "repeatability").
- To achieve it:
  - no wall-clock time, frame time or Godot `delta` inside the physics (only `step_count`, dt, N);
  - any randomness (e.g. future road noise) uses a seeded generator whose state is part of the simulation state;
  - fixed iteration order (wheels 0..3), no data races; no multithreading inside a step until a deterministic scheme is specified;
  - compiler settings that keep IEEE-754 semantics: no `-ffast-math`, MSVC `/fp:precise` (not `/fp:fast`); flags are recorded with test results;
  - **floating-point contraction (fused multiply–add) explicitly off** (ADR-026 item 8): GCC/Clang `-ffp-contract=off`; MSVC without `/fp:contract` (its default under `/fp:precise` is to be checked against the pinned compiler's documentation and recorded in TEST_RESULTS). Why: whether a·b + c is rounded once or twice depends on the compiler's choice to fuse, and GCC and Clang fuse by default;
  - **compiler and C-runtime versions pinned** and recorded with test results. Why: `sin`, `atan`, `exp`, `tanh` come from the runtime and may differ between versions;
  - **floating-point control state asserted at step entry** (debug builds): round-to-nearest, flush-to-zero and denormals-are-zero off, SSE2 (no x87). Why: a host process or driver can change it, and it alters near-zero results, i.e. exactly the low-speed region;
  - no order-dependent containers (e.g. `std::unordered_map` iteration) and no uninitialised memory in the step;
  - snapshots/save states hold the **complete** state, including lagged slip states, stick/slip flags, RNG state and the `implicit_pivot_guard` counter (T-NUM-4b).
- **Bit-identical results are only promised on the same platform/compiler build;** across compilers or CPUs, results are compared with a documented tolerance (KL-007). Why: different compilers may legally reorder or fuse floating-point operations.
- **Precision:** physics state is `double` (≈16 significant digits). The binding converts to Godot's 32-bit floats for rendering only: at 2 km from the origin a float32 resolves ≈ 0.2 mm, which is invisible (KL-009).
  - The tyre path must stay in `double`: the slip velocity Ω·R_e − v_cx subtracts two ≈ 50 m/s numbers to get ≈ 0.01 m/s, a relative rounding error of ≈ 5×10⁻¹³ in double but ≈ 5×10⁻⁴ in float32.
  - Wheel rotation angles (for rendering) are wrapped to (−π, π] every step. Why: unwrapped they grow by ≈ 7×10⁵ rad per hour and lose resolution.

### 2.7 Headless mode
- The C++ library builds and runs **without Godot**: a headless runner loads a vehicle config and a scenario (initial state, control time series in ISO signs, duration), calls the **same `step` function** with the same N-substep rule, and writes telemetry CSV (SI, ISO axes). Why: tests and batch validation must not need a GPU or the editor, and using the same `step` guarantees headless and in-game results are identical (MASTER_PROMPT §7).
- A run recorded in Godot (per-tick `DriverInputs` log after B2) can be replayed headlessly and must reproduce the same state (test T-NUM-4).

---

## 3. State, inputs, parameters

Kept as **separate** structures (MASTER_PROMPT §26). Why: parameters never change during a run, controls come from outside, only the state is integrated; mixing them is how hidden coupling bugs start.

### 3.1 State vector outline (by model stage, MASTER_PROMPT §8)
High-level only; exact contents are fixed when each stage's model is chosen.

| Group | Variables | Frame / unit | Stage | Integration |
|---|---|---|---|---|
| Time | `step_count` (int64) | — | 1 | counter |
| Rigid body position | p_E: centre-of-mass position | E, m | 1 | semi-implicit |
| Rigid body orientation | q_EB: unit quaternion body→earth | — | 1 | exp map + normalise |
| Linear velocity | v_E: CoM velocity | **E**, m/s | 1 | semi-implicit |
| Angular velocity | ω_B = (p, q, r) | **B**, rad/s | 1 | semi-implicit |
| Corner elements | none (massless spring–dampers; deflection is computed from the body pose, §4.3). Karts only, since ADR-323 | — | 1–3 | — |
| Wheel spin | Ω_i, i = 0..3 | rad/s | 2 | implicit block (§2.2.1) |
| Tyre transients | lagged slip κ′_i (stage 2), q′_i = lagged tan α (stage 3), per wheel | — (dimensionless) | 2 / 3 | implicit block (§2.2.1) |
| Engine / drivetrain | ω_e engine speed; gear index (discrete); shift timer | rad/s; — | 2 | ω_e: in the rear block when the clutch is STUCK, else semi-implicit |
| Friction pairs | STUCK/SLIPPING flag per brake (4), clutch (1), LSD (1) | — | 2 | stick/slip (§2.2.1) |
| Brakes | (thermal/pressure states only if a later model needs them) | — | 2+ | — |
| Steering | none in the kinematic model (δ algebraic from input); one lumped steering angle and rate (column + rack + EPS motor) if a dynamic/FFB model is added | rad, rad/s | 3 | semi-implicit |
| Suspension | per-corner unsprung-mass travel and rate (§7.16); the travel also says where the wheel is and how it leans and points (§7.20) | m, m/s | 4 | semi-implicit |
| Discrete/event | contact flags, `implicit_pivot_guard` counter, RNG state | — | as needed | — |

- **Linear velocity is stored in the earth frame, angular velocity in the body frame.** Why: in the earth frame Newton's law is simply dv/dt = F/m (no rotating-frame ω × v term to get wrong); the body-frame ω keeps the inertia tensor constant. Body-frame velocities (u, v, w), needed for slip, are computed each step as R_EBᵀ · v_E.
- **From stage 1 the body rests on four corner spring–dampers (ADR-025).** Stages 1–3 use one massless corner element per wheel at the equivalent ride rate (suspension and tyre in series); stage 4 splits sprung and unsprung masses and the element becomes suspension + unsprung mass + tyre vertical spring. Why: wheel loads then come out of the dynamics; computing them from a load-transfer formula needs the current step's acceleration, which is circular.
- **Tyre transients start in stage 2** (moved from stage 3 to apply ADR-026 items 3–4; `numerical_simulation.md` §11): they are needed as soon as wheel spin is integrated.

### 3.2 Inputs (`DriverInputs`, after B2)
`steer_cmd` ∈ [−1, 1] (ISO, + = left), `throttle`, `brake`, `clutch` ∈ [0, 1], `gear_up`, `gear_down` (events). Environment inputs (later): road surface under each wheel from the track model, air density, wind.

### 3.3 Parameters
Vehicle config (mass, inertia, geometry, steering lock/ratio, tyre, suspension, engine, drivetrain, brakes, aero) loaded once at B1, each value carrying its research tag and RESEARCH_REGISTER id. None are defined in this document.

---

## 4. Subsystem update order (one substep)

**Principle: every force in step k is computed from the state at step k; nothing is integrated until all forces are known.** The order below is the order of *data dependency* (later blocks use earlier blocks' outputs), not a sequence of partial state updates. Why: if, say, the wheels were integrated before the body forces were computed, the result would depend on code order instead of physics. The only exceptions are the local implicit solves and stick/slip decisions of §2.2.1, which use step-k inputs from outside their block.

```
0. Controls      (once per outer tick) latch DriverInputs; queue gear events for substep 1
1. Kinematics    R_EB from q; body velocities; corner-point positions & velocities;
                 road contact query (surface height/normal/friction under each corner)        [flat plane in stage 1]
                 steer angles δ_i from steer_cmd (steering model)                             [stage 3]
                 first of all: place, spin axis and heading of each wheel from its travel (§7.20.2)
2. Aerodynamics  forces/moments from air-relative velocity (drag, lift)                       [stage 2+]
3. Corner elements → wheel loads F_N,i, from the corner deflection (a state, not a formula):
                 stages 1–3: massless element body-to-ground, equivalent ride rate (spring + helper +
                             bump stop piecewise-linear, force continuous), damper, ARB coupling; unilateral (≥ 0)
                 stage 4:    spring/helper/bump stop/damper/ARB between body and unsprung mass;
                             tyre vertical penalty spring–damper between unsprung mass and road (≥ 0)
                 Steady-state load-transfer formulas are NOT used here; they are test oracles (§5).
4. Tyres         lagged slips κ′_i, q′_i (state k), F_N,i  →  F_x, F_y, M_z per wheel in W_i  →  rotate to B;
                 tyre slope ∂F/∂(κ′, q′) for the implicit blocks                             [stage 2+]
5. Drivetrain & brakes   engine torque(ω_e, throttle) → clutch → gearbox → differential;
                 brake torque capacity per wheel (pedal, bias, ABS logic); apply gear events;
                 decide STUCK/SLIPPING for each friction pair from the step-k torques           [stage 2+]
6. Assemble      body: Σ corner forces + Σ tyre forces at contact points + aero + gravity (+ test forces) → F_E, M_B;
                 block right-hand sides and Jacobians: wheels I_w dΩ_i/dt = T_drive,i − T_brake,i − R_e·F_x,i,
                 lagged-slip equations, engine/clutch/LSD coupling
7. Integrate     a) semi-implicit Euler: velocities v_E, ω_B (and steering, suspension, driveline-torsion rates),
                    then positions p_E, q_EB (exp map + normalise) and travels, using the NEW velocities
                 b) implicit blocks: front wheels (Ω, κ′, q′) each; rear axle (Ω_L, Ω_R, κ′, q′ ×2, + ω_e if clutch STUCK)
                 c) stick/slip projection: a pair that reached Δω = 0 within its capacity is set STUCK with Δω = 0
                 d) ω_e semi-implicit when the clutch is SLIPPING; wheel angles advanced and wrapped to (−π, π]
8. Post-step     discrete events (gear engaged, limiter), step_count += 1;
                 after the N-th substep: publish snapshot + telemetry sample
```

- Brake torque is friction: it opposes wheel spin and cannot reverse it. It is handled by the stick/slip rule (§2.2.1 item 2), which fixes the chatter of a naive explicit update at Ω ≈ 0 (KL-003).
- 7a and 7b use the same step-k forces, so their order in code does not change the result.

### 4.1 Load transfer: test oracles, not model equations (ADR-025)
The steady-state formulas for longitudinal and lateral load transfer (`docs/research/vehicle_dynamics.md` §4, Milliken/Gillespie) give the **expected** wheel loads for a given steady acceleration. Tests compare the simulated corner loads with them **in the steady state only** (dampers add transient terms the formulas do not have). They never feed back into the model. Why: used as model equations they need the current step's acceleration, which depends on the loads (an algebraic loop), and the usual workarounds (previous-step acceleration, iteration, filtering) add lag or hidden tuning constants.

### 4.2 Contact (ADR-026)
All contacts are compliant force laws (§2.2.1 item 3). Stage 1 has only the corner elements against a flat ground plane. A single road query per corner per substep: at 57 m/s the car moves ≈ 6 cm per substep, so road features shorter than ≈ 12 cm are under-sampled, and a single point does not envelop sharp edges (KL-019). Since ADR-323 cars with wheel mass read such a road over the tyre's length (§7.16.3).

### 4.3 Model-to-code spec: Phase 3, stage 1 (6-DOF body on four corner elements)
Scope: the smallest model that runs T-NUM-1 to T-NUM-5, T-NUM-7 and the stage-1 vehicle tests (`vehicle_dynamics.md` T-VD-1, T-VD-2, T-VD-7). **No tyre horizontal forces, no wheels, no drivetrain, no aero.**

**State** (`VehicleState`, all `double` except the counter):

| Name | Meaning | Unit / frame |
|---|---|---|
| `step_count` | substeps since start | int64 |
| `p_E[3]` | CG position | m, E |
| `q_EB[4]` | orientation, Hamilton, scalar-first (w, x, y, z), body→earth | — |
| `v_E[3]` | CG velocity | m/s, E |
| `w_B[3]` | angular velocity (p, q, r) | rad/s, B |
| `contact[4]` | corner in contact (diagnostic; recomputed every step) | bool |

**Inputs**
- `DriverInputs` (§3.2): accepted and latched as specified, **unused** in stage 1. Why: the interface is fixed now so the binding and the headless runner do not change in stage 2.
- Headless-only `TestLoads` (scenario files, never from Godot): an external force `F_ext_E` (N, E) applied at the CG and a moment `M_ext_B` (N·m, B), held per tick like controls; and `anchor_enabled` (bool). Why: T-NUM-1 needs a = F/m with a known force, and T-VD-1/2 need the body held horizontally without tyres.

**Parameters** (loaded at B1; SI after conversion; tags as in the database)

| Name | Meaning | Unit | Notes |
|---|---|---|---|
| `m` | total mass | kg | database `dimensions_mass.sim_total_mass` |
| `I_B` | inertia tensor about the CG, body axes | kg·m² | diagonal `I_xx, I_yy, I_zz` in v1 (ADR-027 estimates); products of inertia 0 unless sourced |
| `g` | gravity | m/s² | 9.80665 (§1.1) |
| `r_i` | corner points, body frame, i = FL, FR, RL, RR | m, B | x = +a (front) or −b (rear); y = ±t_f/2, ±t_r/2 (+ = left); z = −h_cg (ground level at design ride height) |
| `f_k,i(δ)` | corner spring force vs compression, wheel-referred equivalent ride rate: helper + main spring + bump stop, piecewise-linear, continuous, 0 for δ ≤ 0 | N vs m | per `suspension.md` §3–4; tyre in series once k_t is known |
| `c_bump,i`, `c_reb,i` | corner damping, wheel-referred, compression / extension | N·s/m | bilinear in v1 |
| `k_ARB,f`, `k_ARB,r` | anti-roll bar, wheel-referred, between left and right corner of the axle | N/m | |
| `δ_0,i` | corner compression at the design pose (derived) | m | solved at load so that `f_k,i(δ_0,i)` equals the static corner load from m, a, b and `cg_lateral_offset`. This fixes only the free lengths; the equilibrium the simulation then reaches is what T-VD-1 checks. |
| `z_g` | ground height (flat plane, normal +Z_E) | m | scenario parameter, default 0 |
| `k_anc`, `c_anc` | horizontal anchor spring–damper per corner (test only) | N/m, N·s/m | ASSUMPTION; chosen so ω·dt < 0.5; active only if `anchor_enabled` |
| `dt`, `N` | substep, substeps per tick | s, — | §2.1; N·dt must equal the tick period exactly |

**Per-substep sequence** (one call of `step_substep`; `step(N)` calls it N times, then publishes the snapshot)
```
1. R = R(q_EB)                                       rotation matrix body→earth
2. for each corner i (fixed order FL, FR, RL, RR):
       P_i  = p_E + R·r_i                            corner point, E
       vP_i = v_E + R·(w_B × r_i)                    corner-point velocity, E
       δ_i  = δ_0,i + (z_g − P_i.z)                  compression, + = compressed
       δ̇_i  = −vP_i.z
3. ARB:  for axle (L, R):  A_L = k_ARB·(δ_L − δ_R),  A_R = −A_L
4. for each corner:
       if δ_i ≤ 0:  F_N,i = 0, contact_i = false
       else:        F_N,i = max(0, f_k,i(δ_i) + c_i·δ̇_i + A_i),  contact_i = (F_N,i > 0)
                    (c_i = c_bump,i if δ̇_i > 0 else c_reb,i)
       F_i = F_N,i·Z_E   (+ if anchor_enabled: −k_anc·(P_i − P_i,0)_xy − c_anc·(vP_i)_xy, horizontal only)
5. F_E = m·(0, 0, −g) + Σ F_i + F_ext_E
   M_B = Σ r_i × (Rᵀ·F_i) + M_ext_B
6. v_E ← v_E + dt·F_E/m
   w_B ← w_B + dt·I_B⁻¹·(M_B − w_B × (I_B·w_B))
7. p_E ← p_E + dt·v_E                                 (new v_E)
   q_EB ← normalize(q_EB ⊗ exp(½·w_B·dt))             (new w_B; exp of the pure quaternion (0, ½·w_B·dt))
8. step_count ← step_count + 1
```
- `P_i,0` is the corner point's horizontal position when the anchor is enabled.
- Simplification (stages 1–3): the corner force acts along the ground normal at the moving corner point, not along a suspension axis. Why: with no kinematics yet this is the smallest consistent choice; stage 4 replaces it.
- **Snapshot** (after N substeps): `step_count`, sim time, p_E, q_EB, v_E, w_B, Euler angles (ψ, θ, φ) for display, a_E = F_E/m and M_B from the last substep, and per corner δ_i, δ̇_i, F_N,i, contact_i. Headless telemetry can log every substep (`numerical_simulation.md` §9).
- **Checks the code must make:** unit quaternion |q| − 1 < 1e-12 after normalising; N·dt equal to the tick period (rejected at configuration otherwise); a parameter that is still `null` (UNKNOWN) in the database stops the load with its name, unless the scenario supplies a test value explicitly marked as such.
- **Stage-1 tests:** T-NUM-1 (free fall with the ground lowered out of reach; a = F/m with `F_ext_E`; torque-free spin against RK4), T-NUM-3 and T-VD-7 (energy, undamped corners), T-NUM-4 (repeatability), T-NUM-5 (quaternion norm), T-NUM-7 (drop and settle), T-VD-1 (static corner loads against the oracle), T-VD-2 (heave/pitch frequencies against the 2-DOF eigen-solution, whose pitch stiffness includes −m·g·h, ADR-031), T-SIGN-3 (pitch and roll signs under `M_ext_B`).

---

### 4.4 Road surface and ground contact (added 2026-12-18 by csharp-developer acting as simulation-engineer; director review pending)
Replaces the flat `ground_height` of §4.3. Code: `sim/Road/` (`IGround`, `FlatGround`, `RoadSurface`).

- **Interface.** `Sample(x_E, y_E) → (h, n̂, surface id, s, e)`: road height h [m], unit normal n̂ (earth frame, n̂_z > 0), surface id (0 road, 1 off-road), station s and lateral offset e (+ = left). Pure function of (x, y); a per-wheel search hint only speeds up the search.
- **Flat plane** (`FlatGround`): h = const, n̂ = e_z. Reproduces §4.3 bit for bit (test `FlatRoadFileReproducesFlatPlane`).
- **Road from the track data file** (`RoadSurface`, the same `track/geometry/*.csv` + `.json` the Godot road mesh is built from; the sim never reads the mesh). Closed loops only. x(s), y(s), z(s) and tan β(s) are periodic cubic splines through the samples, so height, slope and vertical curvature are continuous everywhere, including across S/F (C2 along s). Projection: s minimises |q − C(s)| in plan view (Newton from the nearest sample); e = (q − C(s))·n̂_left. Height h = z(s) + e·tan β(s), bank β + = left edge higher. Normal = (−∇h, 1)/|·| with ∇h = (z′ + e·(tan β)′)·∂s/∂q + tan β·n̂_left and ∂s/∂q = C′/(|C′|² − (q − C)·C″) (exact gradient of that surface).
- **Curved banking** (optional column `bowl_m` = R, ADR-085): with u = (distance from the low edge)/(road width), the surface rises |R|·u² for 0 ≤ u ≤ 1, stays level below the low edge and goes straight on beyond the high one. z(s) stays the centre-line height. The slope is in n̂ as well. R is a periodic spline like the others; without the column nothing changes.
- **Off road** (|e| beyond the half width on that side): the same cross-section continues (fallback, KL-025); surface id 1. Stage 1 has one grip level, so the id is reported only.
- **Contact** (per corner i, per substep): G_i = Sample(P_i). Compression measured along the normal: δ_i = δ_i,0 + n̂_z·(h_i − P_i,z), δ̇_i = −v_P,i·n̂. Normal force F_N,i along n̂. Wheel frame: x_W = heading projected on the tangent plane, y_W = n̂ × x_W; tyre F_x, F_y along them and M_z about n̂. One point per wheel, or the tyre's length (§7.16.3).
- **Reset** on a slope: body z along n̂ at the start point, body x in the vertical plane of the heading.
- **Tests** (`RoadTests`): parked on 15 % grade (plane and road file): ΣF_N = m g cos θ, axle split vs rigid-car hand calc, along-slope force held by the brakes; 10° bank: ΣF_N, lateral force; crest/dip: ΣF_N = m(g cos θ + v² κ_v); custom circuit: no step or kink in height/slope, including across S/F.

### 4.5 Steering torque for force feedback (added 2026-12-18 by csharp-developer acting as simulation-engineer; director-approved scope)
Code: `sim/Model/SteeringTorque.cs`, `SteeringModel.cs`, `Vehicle.Tick`; device side `sim/Ffb/`, `godot/scripts/ffb/`. Source: `docs/research/steering.md` §3–4.

- **Per substep, after the tyres (step 4b):** kingpin moment of each front wheel, small-angle form (steering.md §3.2):
  M_k,i = M_z,i − t_m·F_y,i − s_i·r_s·F_x,i, with s = +1 FL, −1 FR; M_z, F_x, F_y from the tyre in the wheel frame.
  Weight jacking (KPI/caster moment of F_N) is **not** included: axis geometry UNKNOWN (KL-030).
- **Rim torque** by virtual work, constant ratio, A_k = 0: T_sw = (M_k,FL + M_k,FR) / i_s [N·m], ISO + = counter-clockwise. It is the torque the tyres put on the car's steering wheel with no assist; negative in a steady left turn (restoring). `StepDiagnostics.KingpinMoment[2]`, `SteeringWheelTorqueNm`.
- **Per tick:** `Vehicle.SteeringWheelTorqueTickMeanNm` = mean of the N substep values (anti-alias, steering.md §4.3). Zeroed on reset.
- **Parameters:** i_s = `steering.steering_ratio` 15.5 (ASSUMED, road ND2, RR-005); δ_H,lock = `steering.steering_wheel_lock_each_side` 486° (ASSUMED); t_m = `steering.mechanical_trail` and r_s = `steering.scrub_radius`: UNKNOWN in the DB, **0 TEST-VALUE** (= not modelled; their code path is tested with the tests' own values). With t_m = 0 all of the steering torque comes from the tyre's pneumatic trail.
- **Not in the physics** (device side, labelled as approximations, steering.md §4.2): EPS assist (folded into the driver's strength setting), column friction/damping (device damper effect, comfort setting), rack end stop (beyond the car's lock, only reachable when the wheel rotates further than 972°), the road-detail split (a gain on the physics torque above f_split, no added signal). There are no canned effects.
- **Device mapping** (`FfbProcessor`, ADR-180): x = −T'/T_car·strength (+ = push the rim clockwise), T' = LP + road_detail·(T − LP), T_car = the car's estimated or measured peak; lighter when parked; response curve; drag −c·v²·(rim speed), capped; end stop; minimum force; hard cap (clip flag); safety gain ramp. Output → `FfbPlayout` → SDL constant force every 4 ms. SDL's positive level pushes LEFT, so `WheelHaptics` turns the sign.
- **Steering-wheel angle mapping** (wheel profile only, KL-013): rim angle θ = s·rotation/2, steer_cmd = −clamp(θ/δ_H,lock, −1, 1): 1:1 in angle. A 900° wheel reaches 450/486 = 92.6 % of the car's lock. Keyboard and pad keep s = full lock.
- **Tests:** `SteeringTorqueTests` (T-STR-4, 5, 7 tyre and car level, 8, straight line = 0), `FfbProcessorTests`, drive-test self-test T-STR-9 (headless sign and magnitude).

### 4.6 Ground surfaces: gravel, dirt, mud, grass (added 2026-12-19 by tyre-engineer / simulation-engineer, sub-session dirt-physics; director review pending)
Code: `sim/Surface/` (`SurfaceTable`, `SurfaceMix`, `ISurfaceProvider` + `UniformSurfaceProvider`, `GridSurfaceProvider`, `RoadSurfaceProvider`, `Roughness`, `SurfaceLayer`); tyre hook `TyreSurface` in `sim/Tyres/Mx5T1.cs`; data `config/sim/surfaces.json`. Research and every value's tag: `docs/research/loose_surfaces.md`.

#### 4.6.1 Model
One set of factors per surface on the unchanged MX5-T1 tyre (tyres.md §4). The factors act on the targets of §4.3–4.4, so load sensitivity, combined slip, relaxation, M_z trail, low-speed treatment and scale-back keep working unchanged:
```
μ_x, μ_y   ← μ_x, μ_y · k_μ                  (peak friction)
K_x, K_y   ← K_x, K_y · k_K                  (slip / cornering stiffness)
κ_m, tan α_m ← κ_m, tan α_m · k_s            (slip at the peak; also the combined-slip normalisation of §4.5)
r_x, r_y   ← r_surface if given, else the tyre's   (sliding ratio → shape factor C; 0 < r < 1)
f_r        ← f_r,tyre + Δf_r,surface          (rolling resistance, §4.8)
```
B, C, E follow from these exactly as in tyres.md §4.4. A loose surface has r ≈ 1 (flat after the peak: the bulldozed wedge of material) and k_s ≫ 1, so the force keeps rising up to a locked wheel. The relaxation lengths σ_κ, σ_α are not changed (no data, KL-033).

**Reference path.** The first table entry (asphalt) is the identity: k = 1, no r override, Δf_r = 0, no roughness. Every factor enters as a product x·1.0 or a sum x + 0.0, which IEEE arithmetic leaves exact, and `Vehicle.Surfaces = null` skips the layer altogether. Asphalt is therefore bit-identical to the pre-surface sim, which is tested at tyre level and for a whole 12 s run.

**Validity.** The loader rejects r outside (0, 1). `SurfaceTable.ValidateAgainst(tyre)` rejects a table if E ≥ 1, checking every surface and every pairwise blend (11 weights) at loads 0.1–2.1 F_N0. Nothing is clamped.

#### 4.6.2 Surfaces (config/sim/surfaces.json)
asphalt (reference), concrete, gravel, dirt, mud, grass, grass_wet. The values and tags are in loose_surfaces.md §6, the factor table. An unknown name maps to the reference surface, and the grid loader reports it as a warning.

#### 4.6.3 Blending (forces never jump)
- A provider returns a `SurfaceMix`: up to 4 surface ids with weights summing to 1.
- The tyre factors of a mix are the weighted means of k_μ, k_K, k_s, r and Δf_r. Where one side of a blend has no r override, the tyre's own r is used for that side.
- Each weight is a smoothstep of the signed distance d to the boundary, over a transition width w (`transition_width`, 0.3 m, ASSUMED ≈ contact-patch length plus margin): W(d) = smoothstep((d/w) + ½). Its largest slope is 1.5/w, so every factor is Lipschitz-continuous in (x, y), with |Δk| ≤ 1.5·|k_a − k_b|·|Δx|/w.
- Grid maps blend bilinearly between cell centres, so the blend width is one cell.
- A pure mix (one surface) returns the table entry unchanged.

#### 4.6.4 Roughness (road-height layer)
- Each surface may add a deterministic height field h_r(x, y): 8 plane waves, wavelengths log-spaced over [λ_min, λ_max] (1–10 m), directions spread by the golden angle, fixed phases.
- The amplitudes follow the ISO 8608 n⁻² slope (variance ∝ λ per wave) and are scaled so that RMS(h_r) is the table value (gravel, dirt 4.8 mm; mud, grass 9.6 mm).
- h_r is a pure function of (x, y): repeatable, with no state. In a blend the height is Σ w_j·h_r,j.
- Applied per corner after the ground sample (§4.4):
```
h ← h + h_r ;   ∇h ← ∇h_ground + ∇h_r ;   n̂ = (−∇h, 1)/|·|      (∇h_ground = −(n_x, n_y)/n_z, exact for a heightfield)
```
- Wavelengths under 1 m are left out, because the tyre envelopes them and point contact (KL-019) would overstate them. `Vehicle.Reset` and `MechanicalEnergyJ` sample the ground without roughness.

#### 4.6.5 Surface lookup (who says which surface is where)
Interface `ISurfaceProvider.Sample(x, y, in GroundSample g) → SurfaceMix`: a pure function of (x, y), which may reuse g.StationM and g.LateralM.
- `UniformSurfaceProvider(id)`: one surface everywhere (tests, scenarios, test pads).
- `RoadSurfaceProvider(road, offRoad, w, segments)`:
  - **On the road:** the surface of the station segment [s_k, s_k+1). Segments are blended over w, centred on each segment start, and wrap at S/F.
  - **Across the edge:** d = e − w_l (left) or −e − w_r (right). It is blended into `offRoad` over w, centred on the edge.
  - **No road station** (NaN): `offRoad` alone.
  - Uses only the read-only public API of `RoadSurface` (`HalfWidthsAt`, `LengthM`).
- `GridSurfaceProvider`: a terrain surface map, an 8-bit PGM (P5) plus a JSON sidecar (`image`, `origin_x_m`, `origin_y_m` = ISO x, y of the image's lower-left corner, `cell_m`, `legend` {pixel value → surface name}, `outside`). Image row 0 = the largest y (north up).
- `SurfaceLayer(table, provider)` is what `Vehicle.Surfaces` holds. Per corner per substep (§4.4 contact step), the vehicle:
  1. takes G_i = Ground.Sample(P_i), then C_i = Surfaces.Query(P_i, G_i);
  2. applies the roughness to G_i;
  3. passes C_i.Tyre to `Mx5T1.Evaluate` and `LowSpeedDeflectionLimits`.
- `StepDiagnostics.SurfaceMain[i]` (largest-weight id) and `SurfaceMuScale[i]` go to telemetry and the HUD. `GroundSample.Surface` (road/off-road, §4.4) is unchanged.

#### 4.6.6 Tests (`SurfaceTests`, all print what they measure)
- Asphalt is bit-identical: 720 tyre states, and a whole 12 s car run, state hash compared every tick.
- E < 1 for all surfaces and blends.
- The gravel peak is below asphalt, with no fall-off up to lock (curves printed for all surfaces).
- Locked-wheel braking from 20 m/s on each surface vs the hand calc d = v₀²/(2gμ_lock): within 5 %.
- Coast-down Δv from Δf_r vs the hand calc Δa = Δf_r·m g·(R₀/R_e)/(m + 4I_w/R_e²): within 5 %.
- Provider continuity across the road edge and along the station, against the 1.5/w bound.
- No force jump crossing a boundary: blended vs hard switch, at 1/1920 s.
- Roughness RMS and gradient.
- A gravel drive with roughness: stable and repeatable.
- The PGM map loader.

#### 4.6.7 Worn trails (`TrailWear`, ADR-054, RR-241)
Adds two wheel ruts and patchy grip to surfaces marked "dirt", as a fixed function of position. All numbers ASSUMED (`trail_wear` in `config/sim/surfaces.json`).
- **Rut shape:** r = exp(−z²/2)·deep·ends, with z = (d − 0.75 m)/0.16 m and d the distance to the centre line. `deep` varies along the trail between 0.25 and 1; `ends` fades the ruts out over 8 m where trails meet.
- **Height:** −0.025 m · r, with its slope added to the ground normal (the slope of the end fade is left out).
- **Grip:** ×(1 + 0.10·patch + 0.05·r − 0.03·(1 − r)); `patch` is a smooth wave of 12 to 60 m, from −1 to 1.
- Weighted by the dirt share of the contact, so asphalt stays bit-identical.

## 5. Required tests for this document (for `testing-engineer`)

Detailed scenarios and proposed thresholds: `docs/research/numerical_simulation.md` §9 (thresholds marked *proposed* need director approval).

| ID | Test | Expected |
|---|---|---|
| T-UNIT-1 | Every conversion C1–C18, C23, C24 forwards and back; every unit string of §1.2.1 accepted, a misspelt one (e.g. `lbf-ft`) rejected; a unit of the wrong dimension rejected where the schema declares one | round trip within 1e-12 relative; spot values (100 km/h = 27.7778 m/s, 6000 rpm = 628.319 rad/s, 1 in = 0.0254 m, 1 lbf·ft = 1.35582 N·m) |
| T-AX-1 | M · Mᵀ = I and det M = +1 | exact |
| T-AX-2 | ISO→Godot→ISO round trip of a random pose and vector | identity within 1e-12 |
| T-AX-3 | Physics yaw +0.1 rad → Godot `rotation.y` +0.1 rad; ISO +x → Godot −Z; forward wheel spin → Godot rotation about −X | exact signs |
| T-STEER-1 | `VehicleControls.steering = +1` at constant forward speed | yaw rate r < 0, car turns right on screen (§1.5) |
| T-SIGN-1 | Pure drive torque on a rolling wheel / braking | κ > 0 / κ < 0; locked wheel κ = −1 |
| T-SIGN-2 | Contact velocity to the right of the wheel heading | α > 0 and F_y > 0 (with any tyre model satisfying C_α > 0) |
| T-SIGN-3 | Nose-down pitch, right-side-down roll | θ > 0, φ > 0 |
| T-NUM-1 | Free fall, a = F/m, torque-free spin (with RK4 reference) | analytic results within tolerance |
| T-NUM-2 | Convergence: same scenario at dt, dt/2, dt/4, dt/8 (smooth scenarios for the order, non-smooth for the error at dt) | error halves per halving (first order); final dt (1/960 or fallback 1/1920 s) recorded in DECISIONS.md |
| T-NUM-3 | Undamped spring-mass for many periods | amplitude bounded (no growth), no secular energy drift; relative energy excursion ≤ ωh/(2−ωh) (exact for semi-implicit Euler; ADR-031 corrects the earlier "≤ ωh") |
| T-NUM-4 | Repeatability: same run twice; save/restore mid-run; Release vs Debug; Godot-recorded run replayed headless; 60 Hz×16 vs 120 Hz×8 | bit-identical state (same build) |
| T-NUM-5 | Quaternion norm after 10⁶ steps of rotation | |q| − 1 < 1e-12 |
| T-NUM-6 | Energy bookkeeping of the full car | residual shrinks ∝ dt |
| T-NUM-7 | Drop 0.3 m, no inputs, settle | energy never rises; static loads match the oracle |
| T-NUM-8 | Stability sweep over dt, speed (0–67 m/s), parameter corners and events | no NaN, no dt-dependent oscillation, `implicit_pivot_guard` = 0 outside deliberate lock-up/wheelspin |
| T-NUM-9 | Standstill and low speed: parked, slope with brakes, stop, launch | no drift/creep/chatter (KL-001, KL-003) |
| T-NUM-10 | Quarter-car / corner free vibration | frequencies match the eigen-solution (roll/pitch oracles include the gravity stiffness −m·g·h, because the corner forces act at the ground, h below the CG; ADR-031) |
| T-NUM-11 | Wheel + lagged slip step response, body held as on a drum rig | matches the linear analytic solution within 1 % at 1/1920 and 1/960 s, second order in the step |
| T-NUM-12 | Stick/slip brake stop | stops at t = I_w·Ω₀/T_b within one step, then no chatter |
| T-PERF-1 | Cost of one substep | within the budget that keeps the 1/1920 s fallback real-time |

---

## 6. Change log
- v0.1, 2026-12-15: first draft. Conventions, boundary list, timestep/integrator, state outline, update order.
- v0.2, 2026-12-15: ADR-025 and ADR-026 applied. Unit strings accepted by the loader (§1.2.1, adds C23 mm, C24 lbf·ft); dt fallback 1/1920 s; integrator exceptions (§2.2.1: implicit wheel/slip blocks, stick/slip friction, penalty contact, lumped small inertias, no run-time RK4); §2.4 rewritten from `numerical_simulation.md`; determinism additions (FMA contraction off, pinned toolchain, FP-state assert); state table with corner elements from stage 1 and tyre transients from stage 2; revised update order; load-transfer formulas as test oracles (§4.1); stage-1 model-to-code spec (§4.3); tests T-NUM-6..12, T-PERF-1.
- 2026-12-18 (csharp-developer acting as simulation-engineer): §4.5 steering torque for force feedback; steering.md §4.1 sign of T_ffb,phys corrected (+T_sw).
- 2026-12-19 (tyre-engineer / simulation-engineer, sub-session dirt-physics): §4.6 ground surfaces (loose-surface tyre factors, blending, roughness layer, surface lookup interface).
- 2027-01-02 (package 2.3, ADR-323): §7.16 wheels with their own mass on springy tyres and the contact patch; §2.2.1 wheel blocks at the middle of the step.
- 2027-01-02 (package 2.4, ADR-324): §7.20 wheels led by their suspension and the lean of the tyre; §7.3, 7.5, 7.6 and 7.16 point to it.
- 2026-12-20 (software-architect / simulation-engineer / vehicle-dynamics-researcher, sub-session modification architecture): §7 physics extensions for the modification system (PROPOSED, director review pending). Companion: `docs/MODIFICATION_ARCHITECTURE.md`.

---

## 7. Physics extensions for the modification system (PROPOSED 2026-12-20, director review pending)

Why this section exists: `docs/MODIFICATION_BRIEF.md` (MB) requires every modification to change the physics, and MB §J says the physics must be able to respond before the shop is built. Each item below is a model that must exist before a class of components can be offered. The architecture enforces this with **capability gating** (`MODIFICATION_ARCHITECTURE.md` §6.4). Each heading's id (for example `camber_v1`) is the capability flag the item turns on.

**Rules for every item:**
- Use the smallest model the data supports (CLAUDE.md).
- Conventions are those of §1. Every symbol is in SI.
- A stock car with default setup must reproduce today's `CarSpec` and behaviour **bitwise**. Each item says how it does that, usually because the new term is exactly zero at the stock values or the code path is skipped.
- Tags follow ADR-018. "Data" names what exists. UNKNOWN items are never filled by invention: they either stay at a value that switches the effect off, or the component that needs them is not offered.

**Effort** (implementation + tests, one developer): S ≈ ≤ 1 day, M ≈ 2–4 days, L ≈ 1–2 weeks. The order below is the recommended build order (`MODIFICATION_ARCHITECTURE.md` §14).

### 7.1 Composed mass properties (`mass_composition_v1`) — S/M
- **Model:** `MODIFICATION_ARCHITECTURE.md` §4.3. M = Σm_j; r_cg = Σm_j r_j / M; I_cg = Σ[I_j + m_j(|d_j|²E − d_j d_jᵀ)], d_j = r_j − r_cg. The base is one item (m₀, r₀, I₀ about its CG). Removals are negative-mass items. Ride height and tyre-radius offsets move the sprung items first (§4.5 there).
- **Into CarSpec:** `MassKg`, `InertiaB` (now with products I_xy and I_xz where items are off-axis, so the full symmetric tensor is used; `Vehicle` already uses the full `Mat3`), `CgHeightM`, a and b, the lateral offset in the corner points, and the static loads, design compressions and bump-stop starts per corner (the formulas of §4.3 are unchanged). It also records per-corner unsprung mass and per-axle spin inertia (7.2).
- **Stock identity:** the composer is not called when no composed mass item is active. `CarSpec.FromDatabase` takes the DB values verbatim.
- **Data:** base m (ASSUMED, the rule minimum), CG height and I_xx/I_yy/I_zz (ESTIMATED, RR-019), I_xz (ASSUMED 0), front fraction (ASSUMED 0.52), unsprung 35 kg per corner (ASSUMED). Component masses and positions come per component. An UNKNOWN position means the item sits at the current CG (mass only).
- **Validity checks:** M > 0; I symmetric positive-definite and satisfying the triangle inequalities; CG inside the wheelbase and track; all static corner loads > 0.
- **Tests:** T-MOD-MASS-1…4 and T-MOD-STOCK-1…3 (architecture §13). Also T-VD-1 re-run on two composed builds, because the static loads must match the oracle with the composed a, b and y_cg.

### 7.2 Per-axle tyres and wheels (`per_axle_tyres_v1`) — M
- **Model:** `TyreSpec` becomes `TyreFront` and `TyreRear`, and `Vehicle` holds one `Mx5T1` per axle. The wheel spin inertia I_w, the radii R₀ and R_e, the width and the load clamp also become per axle. Gear-ratio-to-road-speed uses the rear R_e. The rolling-radius difference front to rear shows up as different wheel speeds, which is physical.
- **Why:** MB §C/§D tyre choice per axle (drift: front grip ≥ rear), and wheel width and diameter per axle. Load sensitivity is already a per-tyre parameter (`MuLoadSensX/Y`), so a tyre component carries its own (MB §F). There is **no per-tyre data today** (GR §1.4: "not scaled", ASSUMED). A tyre component that changes load sensitivity needs an RR-sourced value.
- **Wheel spin inertia from parts:** I_w = I_tyre + I_wheel + I_rotor+hub. Annulus approximation I = m(r_i² + r_o²)/2 per part (RR-099 method). This is ESTIMATED when the masses are sourced.
- **Stock identity:** both axles are built from the same `tyre.*` keys, so the two `Mx5T1` instances are identical to today's single one.
- **Tests:** T-MOD-TYRE-1/2; the existing tyre tests run per axle; the energy test T-NUM-6 with different front and rear I_w.

### 7.3 Static camber, camber with roll, camber thrust and μ loss (`camber_v1`) — M
**In the physics since ADR-324, differently from this proposal: see §7.20.** The lean comes from the wheel's own spin axis, so roll, travel and steering are all in it and no factor ε is needed; the tyre law is §7.20.4. T-CAM-1 to 4 pass. The garage's camber setting stays closed (`camber_v1`) until package 6.1. What follows is the proposal of 2026-12-20.
- **The model already has the terms** (`Mx5T1.Coefficients`: μ_y·(1 − c_μγ·γ²); F_y −= c_γ·F_N·γ). `Vehicle` passes γ = 0 today. The new work is to pass the real inclination angle:
  γ_i = γ_0,i + ε_axle · φ_rel,     with γ_0,i from the setup camber c_i by §1.4 (γ_FL = −c_FL, γ_FR = +c_FR, and so on).
  Here φ_rel is the body roll angle relative to the local road normal. ε is the fraction of body roll that reaches the wheel: ε = 1 when the wheel stays perpendicular to the body, which is exactly the S4 corner model with no camber gain (`suspension.md` §6). The real double-wishbone and multilink camber gain needs hard points (**UNKNOWN**), so ε = 1 is **ASSUMED**. It is a DB key (`suspension.camber_roll_factor_{front,rear}`, proposed), so a sourced value can replace it.
- **Camber with steer** (front only): added once 7.5 exists (see 7.5).
- **Data:** static camber in the Cup baseline is −2.8° F / −3.0° R (PUBLISHED-INCOMPLETE, RR-073/RR-116; the DB still holds −2.5° ASSUMED, and a correction is proposed). The legal limits −2.8° F / −3.8° R are VERIFIED (RR-004). **The tyre coefficients c_γ (`camber_stiffness`) and c_μγ (`camber_mu_loss`) are 0, ASSUMED**: no Michelin data exists. tyre-engineer must propose a literature-based ESTIMATED range (brush/MF theory for radial race tyres) with RR ids before the capability turns on. Without them the camber setup would have no effect, which is honest but useless, so `camber_v1` stays off until then.
- **Known limitation, to be stated in the KL:** the model has camber thrust and a symmetric quadratic μ loss about γ = 0. A real race tyre's best camber is negative and asymmetric. That would need an offset γ_opt, which is one more parameter and has no data. The benefit of negative static camber still emerges, because it offsets the roll-induced positive camber on the loaded outer wheel. That is the main physical mechanism.
- **Stock identity:** with c_γ = c_μγ = 0 the forces are unchanged bitwise for any γ. Once the coefficients are non-zero, the stock car changes too. That is a definition-version bump (ADR-029), and its baseline is re-run.
- **Tests:** T-CAM-1, the sign: at γ < 0 (top left) and α = 0, F_y > 0. T-CAM-2: μ_y(γ) = μ_y0(1 − c_μγ γ²) at the oracle. T-CAM-3: γ_i follows φ_rel in a steady corner (headless). T-CAM-4: a skid-pad sweep of static camber gives a maximum lateral a_y at a negative camber (direction check, not a value).

### 7.4 Static toe per wheel (`toe_v1`) — S
**Standard on the Cup car since ADR-250** (DB keys `suspension.toe_front`, `toe_rear`; absent = 0).
- **Model:** the road-wheel angle of each wheel gets a constant offset. With setup toe τ_i positive = **toe-in** (wheel front toward the centreline):
  δ_i = δ_steer,i + s_i·τ_i,   s = +1 for right wheels, −1 for left wheels (§1.4: a left wheel toed in points right, δ < 0).
  Rear wheels get δ_RL = −τ_RL and δ_RR = +τ_RR. Today `Vehicle` sets the rear angle to 0 and the front to one shared angle. Both become per-wheel `δ_i`. The steering-torque path (§4.5) uses the per-wheel angles unchanged.
- **Conversion from setup-sheet millimetres:** τ = asin(Δ / D_ref), with Δ the toe per wheel measured across the reference diameter D_ref. **D_ref is UNKNOWN** for the Cup guide (RR-073: "measurement diameter not stated"). Rim diameter (0.432 m) against tyre OD (≈ 0.61 m) gives a ×1.4 spread in angle. technical-researcher must settle it. Until then the UI may show degrees only, with the mm baseline converted at both diameters as the stated range.
- **Data:** Cup start is 1.5 mm out F, 1 mm in R per wheel (PUBLISHED-INCOMPLETE, RR-073/RR-116). DB `static_toe_front_rear` = 0 ASSUMED.
- **Stock identity:** τ = 0 gives δ_i equal to today's angles bitwise (x + 0.0 = x).
- **Tests:** T-TOE-1: a straight line at τ_F = 1° in gives equal and opposite F_y, no net yaw moment and a measurable drag increase (rolling-resistance hand calc with F_y·sin δ). T-TOE-2: the sign at each wheel. T-TOE-3: rear toe-in increases the linear-range understeer gradient in a headless step-steer (direction check).

### 7.5 Steering geometry: per-wheel lock, Ackermann, caster/KPI → trail, scrub, camber with steer (`steer_geometry_v1`) — M
**Camber with steer acts since ADR-324 (§7.20.2), by turning the spin axis about the steering axis.** The small-angle formula below is its check (T-STG-3, within 0.2° at full lock).
- **Rack → reference angle:** δ_ref = δ_H / i_s (the constant ratio, as today). A rack component sets i_s and the rack-travel limit. Given rack travel per pinion revolution c_r and steering-arm length l_a, then i_s ≈ 2π l_a / c_r in the small-angle limit (`steering.md` §2). **c_r and l_a are UNKNOWN**, so rack components give the published ratio and lock-to-lock directly.
- **Ackermann** (fraction A, DB `steering.ackermann_fraction`, today ASSUMED 0). For a reference angle δ_ref, take the 100 % Ackermann angles from the turn centre on the rear axle line, R = L / tan|δ_ref|:
  δ_in = atan(L / (R − t_k/2)),  δ_out = atan(L / (R + t_k/2)),  δ_i = δ_ref + A·(δ_Ack,i − δ_ref)   (signed, inner/outer by the sign of δ_ref).
  Here t_k = kingpin track (1.465 m ESTIMATED), L = wheelbase (VERIFIED). A = 0 is parallel steer, A = 1 is full Ackermann, and A < 0 is anti-Ackermann (some drift setups). The formula is used at δ_ref = 0 only in the limit δ_i → δ_ref, so the code must branch on |δ_ref| < ε. Then δ_i = δ_ref exactly, which keeps stock identity on centre.
  **Data note:** the road ND1 manual gives inner/outer lock 37°42′ / 32°06′ ±3° (PUBLISHED-INCOMPLETE, RR-072). With L and t_k as above, 100 % Ackermann at 37.7° inner would give 27.4° outer. That implies **A ≈ 0.54 at full lock**, with a wide band from the ±3° tolerance. brake-steering-engineer should propose this as an ESTIMATED value. It would also address the KL-022 full-lock circle error. This is a proposal only: the DB's mean lock (31.4°) and these angles must be reconciled first.
- **Lock per side:** δ_i is limited at |δ_inner| ≤ δ_lock,inner (component). An angle kit changes it. Tyre-to-body clearance at lock is **UNKNOWN**, so the component's caveat says so (architecture §6.5).
- **Trail and scrub from geometry** (steering_geometry.md §3.2): t_m = R_l tan ν + e_c (e_c caster offset, UNKNOWN, 0). The scrub radius r_s changes with wheel offset: Δr_s = −ΔET (a larger ET moves the wheel inboard), and the track changes by Δt = −2ΔET. Caster ν is a setup parameter where a caster-plate component is fitted (Cup: legal, range not found → UNKNOWN, so not offered in the Cup class until sourced).
- **Camber with steer** (feeds 7.3), in setup sign c (top outward +), wheel side s (+1 right, −1 left):
  Δc_i = −s_i·sin ν·sin δ_i + sin σ·(1 − cos δ_i).
  Caster gives the outer wheel negative camber and the inner wheel positive; KPI σ gives both wheels positive camber growing with lock. This small-angle form is the **test oracle**. The code rotates the wheel's spin axis about the steering-axis unit vector (ν, σ), which is exact for the rigid knuckle. It matters for drift (large lock, MB §C), where it limits useful lock through the inner wheel's camber.
- **Not included:** the weight-jacking moment of the steering axis (KL-030). Toe with travel came with §7.20.
- **Data:** caster 8.3° ESTIMATED (RR-072/011), KPI 13.88° PUBLISHED-INCOMPLETE (RR-072), ratio 15.5 PUBLISHED-INCOMPLETE, kingpin track ESTIMATED.
- **Stock identity:** with A = 0 (the DB value), δ_i = δ_ref, as today. Camber with steer is zero only when ν = σ = 0, which they are not. So turning it on changes stock behaviour once `camber_v1` has non-zero coefficients. That is a definition-version bump, the same as 7.3.
- **Tests:** T-STG-1: the Ackermann angles against the geometric oracle (A = 0, 0.5, 1, −0.5). T-STG-2: the full-lock turning circle against RR-076 10.4 m (report, ±tolerance) and KL-022 re-check. T-STG-3: the camber-with-steer oracle. T-STG-4: trail and scrub from ν and ET against hand calcs. T-STR-* (FFB) re-run with per-wheel angles.

### 7.6 Ride height (`ride_height_v1`) — S
- **Status:** built 2026-12-25 (`sim/Garage/SuspensionSetup.cs`). The CG moves with the sprung share only; the Cup minimum is checked on the lower axle (ADR-039).
- **Model:** the setup gives the per-axle ride-height change Δz_f and Δz_r (perch). The composer raises the sprung items (architecture §4.5). In the corner element the bump-stop start moves with the gap: BumpStopStart_i = δ₀,i + gap₀ + Δz_axle. This assumes the gap key is wheel-referred, as `CarSpec` uses it, and simulation-engineer confirms that against the DB note. The static compression δ₀ is unchanged for an unchanged load, because only the spring's seat moves. The corner points follow from the new CG height automatically (they stay "ground at design pose").
- **Since ADR-324** the height also moves the MX-5s along their tables (§7.20.1): other roll centres, anti angles and camber gain, and Δz less droop. Static camber and toe stay as they are set, as if the car were aligned again. A height at which the wheels would hang on their stops is refused.
- **What it cannot do:** the same on cars without a table, and aero ride-height sensitivity (no data).
- **Rules:** Cup minimum 4.0 in dry / 3.875 in wet (VERIFIED, RR-001), checked on the composed static ride height. The **base static ride height is needed**: the Cup recommendation is 4-3/8 in at the lowest point (RR-116, PUBLISHED-INCOMPLETE). It must enter the DB (proposed) so that Δz can be shown as an absolute height.
- **Stock identity:** Δz = 0 skips the composer.
- **Tests:** T-MOD-SUSP-2; a bump-stop contact test (a stiffer response starts Δz later in compression).

### 7.7 Aerodynamics (`aero_v1`) — M
- **Model** (PM §4 block 2, "stage 2+"): air-relative velocity v_a = v_CG,B (no wind; wind is PB Stage 6.5).
  F_D = ½ ρ CdA |v_ax| v_ax along −x_B, applied at height h_D (DB `drag_application_height` = CG height, ASSUMED).
  F_L,f = ½ ρ ClA_f v_ax², F_L,r = ½ ρ ClA_r v_ax², downward (−z_B), applied at the front and rear axle x positions. Centre of pressure: x_cp = (ClA_f·x_f + ClA_r·x_r)/(ClA_f + ClA_r), the aero balance = ClA_f/(ClA_f + ClA_r).
  ρ = 1.225 kg/m³ (ISA, DB `environment_default`, ASSUMED). The forces are added in §4 step 6 (assemble) at body points, so they change the corner loads through the existing elements with no special path.
- **Component aero:** a component adds ΔCdA, ΔClA_f, ΔClA_r directly (when it gives them, for example from a published coast-down or wind-tunnel delta), or declares a **wing**:
  span b, chord c, S = b·c, AR = b²/S, angle α. Section C_L(α) and C_d0(α) come from a published airfoil table (RR-sourced). The finite-wing correction is the lifting line: C_L,3D = C_L,2D·AR/(AR + 2), C_D = C_d0 + C_L,3D²/(π e AR), e ASSUMED 0.9 (flagged). Body interference is **UNKNOWN**, factor 1, stated in the caveat.
  The wing's lift is shared between the axles by lever: ΔClA_f = C_L S·(x_w − x_r)/L and ΔClA_r = C_L S·(x_f − x_w)/L, with x the positions in V, plus the pitching moment of drag at the wing height. This is the "check my hand calc" model of PB 4a: it is a closed-form hand calculation, so the owner's result and the sim's must agree to 1e-9.
- **Data:** base CdA 0.7 **ASSUMED** (RR-054 unread; a road-car Cd claim), ClA_f = ClA_r = 0 ASSUMED, frontal area UNKNOWN. Vendor aero claims are ASSUMED (RR-130). Cup bodywork is as-delivered (VERIFIED), so no aero components exist in the Cup class.
- **Implemented 2026-12-24 (drag only, both cars; ADR-034 item 3):** `Vehicle` adds F_D = −½ρ·CdA·|v_x|v_x along x_B (v_x = body-axis CG velocity, no wind) in step 6, at h_D = `AeroSpec.DragHeightAboveCgM` above the CG. This is 0 from DB `drag_application_height` "= cg_height" (ASSUMED), so the drag gives no pitch moment.
  - ρ comes from `SimSettings.AirDensityKgM3` (default 1.225).
  - The drag power F_D·(v + ω×r_D) goes into the non-conservative power (T-NUM-6). The force is reported in `StepDiagnostics.AeroDragN`.
  - Lift/downforce is **not** applied: ClA 0 ASSUMED, no source.
  - CdA: Cup 0.7 ASSUMED; road 0.7 ASSUMED, range 0.58–0.85 (RR-054, no published ND/ND2 C_D or frontal area found).
  - Stock outputs moved: see TEST_RESULTS 2026-12-24 (aero).
- **Tests (drag, `AeroDragTests`):** AERO-1 coast-down v(t), x(t) vs the analytic 1/(1 + k v₀ t/m) solution; AERO-2 terminal speed √(F/k) and the tanh approach; AERO-3 kinetic energy lost = drag work; AERO-4 zero at rest, sign, ρ from settings; AERO-5 (report) road CdA sensitivity; CT-2 on-ground equilibrium vs M2 with drag. Still to come with components: T-MOD-AERO-1 (∝ v², balance, x_cp); T-AERO-2: coast-down deceleration a = F_D/m_eq against the hand calc; T-AERO-3: the PB 4a wing hand calc; T-AERO-4: the headless top speed matches F_tractive = F_D + F_rr within 1 %.

### 7.8 Bilinear damper with click map (`damper_bilinear_v1`) — M
**Standard on the Cup car since ADR-250** (`suspension.damper_curve_on`). Other cars may give `damper_knee_speed_*` (at the wheel) and `damper_high_speed_ratio_*`; absent = straight line.
- **Status:** built 2026-12-25 as a setup option; the stock car keeps the linear damper. Three published points per direction give (c₁, c₂, v_k) with nothing tuned. Click force is ESTIMATED for front rebound and ASSUMED for the other three adjusters (ADR-039, KL-061).
- **Model** (per corner, per direction, wheel-referred, v = δ̇ > 0 in bump):
  F_d(v) = c₁ v for |v| ≤ v_k; F_d(v) = sgn(v)·[c₁ v_k + c₂(|v| − v_k)] beyond. The bump and rebound each have (c₁, c₂, v_k). The function is continuous, and its derivative jumps at the knee. The semi-implicit force is evaluated at step k (§4) with no solver change. Wheel-referred c = c_damper·MR².
- **Click map:** a table n → (c₁, c₂, v_k) per direction from the damper maker's per-click dyno curves, interpolated linearly between measured clicks. The HS lever selects c₂ from a set.
- **Data:** the Penske Cup "typical" curve at −6 clicks (RR-097) gives **one** curve per direction. Fitting (c₁, c₂, v_k) to it is ESTIMATED and closes KL-031 for the stock click. **Per-click curves are UNKNOWN** (GR §2a). So the click setup parameters are **not offered** until data exists, or (director's choice, ADR-033 item 2 precedent) are offered with an ASSUMED map, flagged, with a mandatory sweep.
- **Spring changes and damping:** ADR-033 item 3 holds c fixed unless a damper component is fitted. It stays as the stock-damper rule. A damper component sets its own curves.
- **Stock identity:** today's linear damper is the special case c₂ = c₁, v_k = ∞. The stock path keeps the linear coefficients until the definition-version bump that adopts the fitted bilinear stock curve.
- **Tests:** T-DMP-1: force continuity at the knee and against the dyno points; T-DMP-2: a kerb-strike peak load lower than with the linear model (KL-031 direction); T-DMP-3: click monotonicity (more clicks → more force).

### 7.9 Differential types (`diff_types_v1`) — S/M
The existing friction-pair law is the right core: `differential.md` L1–L5, T_lock = T_p + k_a max(T_c, 0) + k_d max(−T_c, 0), with stick/slip handled by the pair solver (§2.2.1). The types become **parameter sets plus two limiting cases**, not new code paths:

| Type | Parameters | T_lock | Source of parameters |
|---|---|---|---|
| open | — | 0 (pair always slipping, T_x = 0) | exact |
| clutch-pack, ramp (1-, 1.5-, 2-way) | T_p, ramp angles α_a and α_d, n_f, μ_p, r_f, r_r | T_p + k·\|T_c\| per flank, k = n_f μ r_f cot α_v / r_r (`differential.md`, the clutch-pack ramp relation) | ramp angles are published for some units; n_f, μ, r_f and r_r mostly UNKNOWN. When a vendor gives the **breakaway torque** and **TBR**, use those directly (k from L3) |
| Torsen / helical (T-1) | TBR_a, TBR_d | k·\|T_c\|, k = (TBR − 1)/(TBR + 1) (L3); T_p = 0 | published TBR when available |
| OEM Cup LSD | T_p, k_a, k_d | as today | ASSUMED 50 N·m / 0.333 (DB) |
| welded / spool | — | +∞: the pair is permanently STUCK (Ω_RL = Ω_RR), a rigid constraint in the rear-axle implicit block | exact |

- **Spool implementation:** a pair with infinite capacity never slips. It must start STUCK at `Reset` (as `LsdStuck = true` already does) and stay stuck, so the solver's T_x* is always accepted. Check that the rear-axle block stays well-conditioned with no cap (the T-NUM-8 pivot guard).
- **Drift relevance (MB §C):** the spool and the 2-way LSD give the axle yaw moment M_z = (t_r/2)(T_x/R_e) (`differential.md`) that keeps the rear wheels sliding together. That is the physical mechanism, with no grip reduction.
- **Stock identity:** OEM parameters unchanged, and the same code.
- **Tests:** T-MOD-DIFF-1 (architecture §13). T-DIF-2 (preload breakaway) per type. Spool: |ΔΩ| = 0 through a full-lock turn, with the tyre scrub torque visible in the yaw moment. Open: equal torques, and the inside wheel spins up on a lifted-wheel test.

### 7.10 Engine torque curve from components (`engine_curve_mods_v1`) — S (curve composition); L (forced induction, later)
- **Status:** built 2026-12-25 (`sim/Garage/PowertrainParts.cs`): ratio curves and replacement tables. Boost lag is not modelled (KL-062).
- **Model:** the full-load table after components is
  T_WOT(ω) = T_base(ω) · Π_k g_k(ω),
  where g_k is a component's torque ratio curve on its own ω knots, interpolated linearly onto the union of knots. Ratios multiply; order does not matter, but the knot set is sorted. An **engine swap** replaces T_base, the inertia, the closed-throttle c₀–c₂, idle/stall/rev limit and the mass item (with its own inertia) together. A swap and a ratio-curve component for a different engine exclude each other (compatibility rule).
- **Honest sourcing rule:** g_k is accepted only as
  (a) a ratio from **same-car before/after dyno runs** (wheel torque ratio = crank torque ratio when the drivetrain efficiency is unchanged; status by source); or
  (b) a **uniform** ratio from a vendor peak claim, ASSUMED and flagged (today's ECU precedent, ADR-033 item 2).
  An intake or exhaust with no number is **not offered** (GR §2b: UNKNOWN). The rev limit from an ECU component is a `set` effect.
- **Forced induction (later, L):** a boost model with a first-order lag τ(ω) and a WOT table at full boost. It needs independent dyno curves (GR: deferred).
- **Engine braking and sound** (PB 4b): the closed-throttle coefficients come with the swap. Sound is a Godot-side item.
- **Stock identity:** no component means no product. The table is the DB table, bitwise.
- **Tests:** T-MOD-ENG-1. T-ENG-2: a headless 4th-gear WOT pull logs T_e(ω) equal to the composed table at the knots (engine dyno test). T-ENG-3: a swap changes M and the front fraction according to 7.1.

### 7.11 Gear ratio sets and final drive (`gearsets_v1`) — S
- **Status:** built 2026-12-25: ratios, shift times and final drive are copied from the other base car, never retyped.
- **Model:** a component replaces `GearRatios[]`, `FinalDriveRatio` and the shift times. No new physics is needed.
- **Checks:** ratios strictly decreasing; overall ratio × rev limit gives a top-speed-in-gear that is reported, not refused.
- **Tests:** T-GEAR-1: v_max,gear = ω_lim R_e/(i_g i_f) in a headless pull; T-GEAR-2: the 0–100 time changes in the direction of the tractive-envelope hand calc.

### 7.12 Clutch and flywheel (`clutch_v1`) — S
- **Status:** built 2026-12-25: capacity parts and the shortfall check (refused in Cup, a warning in open class). No flywheel is offered: the stock mass is UNKNOWN. The locked clutch is now compared with its rating before gearbox losses (ADR-039 item 4).
- **Model:** a component sets `ClutchCapacityNm` and adds ΔI to the engine-side inertia (`Engine.InertiaKgM2` + ΔI_flywheel). Its mass item composes as in 7.1.
- **Derived check:** capacity vs the engine's peak torque (architecture §6.5).
- **Data:** the Cup values are ASSUMED (engine inertia 0.15). Products are UNKNOWN until researched.
- **Tests:** T-CLU-1: a lighter flywheel gives a faster free-rev rate dω/dt = T_e/I_e (hand calc); T-CLU-2: under-capacity slips at full torque in a high-gear pull.

### 7.13 Brakes: torque from hardware, bias, handbrake (`brake_bias_v1`, `handbrake_v1`) — M
- **Smallest hardware model:** per axle, T_max = p_max·A_p·2·μ_pad·r_eff (A_p the piston area per caliper side, two pad faces, r_eff the effective pad radius).
- **The data does not support the absolute form:** piston sizes, line pressure and pad μ are all UNKNOWN (DB). So a brake component uses **ratios against the base hardware**: T_max,new = T_max,base·(r_eff,new / r_eff,base)·(A_p,new / A_p,base)·(μ_new / μ_base). Each ratio is used only when it is sourced; an unsourced ratio is 1 and flagged. GR §2b's note stays: in a cold, μ-limited stop a bigger brake changes the peak deceleration very little. Its benefit is thermal (7.15) and pedal feel, which is honest and shown in the analysis.
- **Bias:** a bias-valve or balance-bar component exposes the setup parameter β = front share of the total torque at full pedal. Then T_max,F = β·T_tot and T_max,R = (1 − β)·T_tot, with T_tot = the sum of the two axles' hardware capacities, capped per axle at its hardware capacity. **Blocked for the Cup base by KL-032**: the rear value is an EBD calibration (ADR-032 item 3), so no rear-brake or bias component is allowed until EBD (ABS unit proportioning) is modelled. Cup bias is not adjustable (VERIFIED).
- **Handbrake (drift):** a new driver input `Handbrake` ∈ [0, 1] (adapter, input map) adds rear brake capacity T_hb = u_hb·T_hb,max through the existing friction pairs. A hydraulic handbrake component sets T_hb,max (vendor data; otherwise ASSUMED). The stock car has the mechanical handbrake. It is not modelled until a value exists: T_hb,max = 0, so it is identity.
- **Tests:** T-BRK-1: the bias share at full pedal; T-BRK-2: the front/rear lock order changes with β (headless straight stop); T-BRK-3: the handbrake locks the rears at speed with fronts rolling; T-NUM-12 (stick/slip) with handbrake + LSD.

### 7.13a EBD (ADR-036.2, implemented 2026-12-21)
- Rear service brake per wheel: Cap = min(p T_hw,r, R_e max(0, −sgn(V_cx) F_x0,r(κ̄′_f, F_N))) when `brakes.ebd_enabled` and |V_cx| > `brakes.ebd_cutout_speed`; otherwise p T_hw,r. κ̄′_f = mean front lagged slip at step k; F_x0,r = the rear tyre's pure-slip curve at its own load and surface.
- Meaning: the rear may not slip more than the front (steady state). It is an idealised slip-matching EBD (no threshold, no valve dynamics); behaviour ASSUMED, calibration UNKNOWN (KL-055). The rear lags the front's slip build-up by the relaxation time.
- Retires the 670 N·m rear calibration (KL-032). Diagnostic `StepDiagnostics.EbdLimited[i]`.

### 7.13b ABS (ADR-036.2 stage D, implemented 2026-12-21)
- Per wheel, after EBD: Cap = min(Cap, R_e |F_x0(κ_t, F_N)|·min(1, κ_rel/|κ′|)), κ_t = min(`brakes.abs_target_slip_fraction` × κ_peak(surface), `brakes.abs_target_slip_max`), when `brakes.abs_enabled` and |V_cx| > `brakes.ebd_cutout_speed`. κ_peak(surface) is the peak slip of this tyre on this ground; κ_rel = κ_t / fraction (the peak itself while the limit is not reached): beyond it the wheel is let go, otherwise it runs on to lock-up. The limit 0.30 is calibrated to RR-142 (gravel stops 27 % longer than locked) and is never reached on a sealed surface (ADR-051).
- An idealised slip regulator below the force peak (stable: dF/dκ > 0 there). No valve cycling. Road car on, Cup off (KL-056). Diagnostic `StepDiagnostics.AbsLimited[i]`.

### 7.14 Tyre pressure (`tyre_pressure_v1`) — M (needs PB Stage 6.1)
- **Model** (MF 6.1-style; tyres.md §8): dp = (p − p_nom)/p_nom.
  - K_y scale (1 + p_Ky·dp);
  - μ scale (1 + p_μ1·dp + p_μ2·dp²);
  - K_x similarly;
  - the contact-patch length (trail) as now.
- **Hot pressure** follows from the cold setting by the ideal gas law p_hot = p_cold·T_hot/T_cold (absolute), which needs tyre temperature. So pressure becomes physical together with the PB Stage 6.1 tyre thermal model, not before.
- **Data:** the pressure coefficients for the Cup tyre are UNKNOWN. The legal limits are VERIFIED (RR-004, RR-001).
- **Until then:** the pressure setup parameter is shown with its current (trail-only) effect stated, or hidden (director's choice).
- **Tests:** T-PRS-1: the coefficient oracle; T-PRS-2: the cold → hot relation once temperatures exist.

### 7.15 Thermal: brakes and engine cooling (`brake_thermal_v1`, `engine_thermal_v1`) — L (PB Stage 6.3)
- **Brakes:** a lumped disc temperature, m_d c_d dT/dt = f·P_brake,i − h(v)·A·(T − T_amb), with P_brake,i = T_b,i·|Ω_i| (already computed by the friction pairs) and f the share entering the disc. The pad μ(T) comes from a table. Duct components raise h(v).
- **Engine:** coolant/oil temperature with heat rejection UA from cooling components, plus a derate map. There is **no data**: the derate law and the UA values are UNKNOWN.
- **Until this exists:** **cooling components are not offered** (architecture §5, row 4), and brake kits show "thermal effect not modelled". The data for the disc mass and specific heat is UNKNOWN (DB `disc_mass_thermal_properties`).
- **Tests:** T-THM-1: an energy balance (∫P_brake dt = ΔU + ∫losses); T-THM-2: repeated stops give rising temperature and, with μ(T), falling deceleration (direction).

### 7.17 Tyre condition and wet road (`TyreConditions`, ADR-053)
Optional. `Vehicle.Conditions = null` gives the model without it. It changes `TyreSurface` after the surface lookup (§4.6) and before the tyre, by factors f (grip) and k (stiffness):
MuScale·f, StiffnessScale·k, PeakSlipScale·f/k, RollingResistanceExtra + c_rr(r − 1).
- **Two temperatures per tyre.** Surface: C_s dT_s/dt = share·(|F_x v_sx| + |F_y v_sy|) − h_road(T_s − T_air) − h_air(T_s − T_air) − h_sc(T_s − T_c). Core: C_c dT_c/dt = 0.9·c_rr F_N v + h_sc(T_s − T_c) − 0.15 h_air(T_c − T_air). Stepped once per tick (240 Hz) from the last substep.
- **Grip by temperature:** 1 inside the tyre's range, 1 − loss·(ΔT/30)² outside, at least 0.6. Not applied on loose ground.
- **Pressure:** p_abs ∝ T_core; the setting is the pressure at the tyre's warm temperature. Within 6 % of the tyre's standard pressure (30 psi; 24 psi for the Seven's 15-inch tyres, 29 psi for its 13-inch ones) nothing changes. Beyond that grip falls with the square of the distance, stiffness ∝ p^0.25, rolling resistance ∝ p^−0.4. On loose ground lower pressure grips slightly better.
- **Wet sealed road:** f = max(0.45, 0.706 − 0.004(v − 14))·(tyre's wet factor), blended by wetness. Dirt → mud, dry grass → wet grass, gravel × 0.92 (`SurfaceTable.Wet`).
- **Wear** W per tyre (ADR-065): dW/dt = rate·(1 − loose)·(|F_x v_sx| + |F_y v_sy|)·(1 + 2·max(0, T_s − T_high)/30) / (12 MJ·life). Grip × (1 − 0.12 W²); the wet factor × (1 − 0.25 min(W, 1)), never below the 0.45 floor, which slicks are already at. W stops at 1.5.
Tyre lift: an "add" on the unloaded radius raises the body by the same amount (§7.6, ADR-052).

### 7.16 Wheels with their own mass on springy tyres, and the contact patch (ADR-323)
Code: `sim/Model/WheelMassModel.cs`, `sim/Tyres/ContactPatch.cs`. It replaces steps 3–4 and the body's part of steps 5–6 of §4.3 for every car whose data has both unsprung masses and the tyre's vertical stiffness. Cars without them (the karts, KL-270) keep the massless corner of §4.3, and so does every car with the setting `wheel_mass_model` = 0. With `wheel_solve_theta` = 1 as well, the results are bit-identical to physics version 2.

**7.16.1 States and forces.** Two states per wheel: travel s_i [m], + = the wheel moves up towards the body, 0 at rest, and its rate ṡ_i. The position and speed of the car stay those of O, its centre of gravity at rest, a point fixed in the body. Body axes, index i left out; F_0 is the resting load of the corner.

| Quantity | Law |
|---|---|
| Wheel's mass | m at (x, y, z_c + s), a point mass on a slider along body z. z_c: unloaded tyre radius less the squash at rest, above the road |
| Contact point in the body | P_B = (x, y + ½κs², −h + s), κ = ∓2/t (left −, right +), t = track |
| Tyre squash | δ_t = F_0/k_t + n_z(h_road − P_z), measured along the road's normal n; its rate δ̇_t = −v_P·n |
| Load | F_N = max(0, k_t′δ_t + c_t δ̇_t) where δ_t > 0, else 0. k_t′ = k_t(1 + g(p/p_0 − 1)), gauge pressures as in §7.17 |
| Spring and stops | F_sp(s) = F_0 − mg + k_w s, plus k_b(s − s_b) above the bump stop's start s_b (the same travel as before). Where the spring would be free (F_sp < 0) the wheel hangs on a droop stop of rate k_b |
| Force between wheel and body | N = F_sp(s) + damper(ṡ) + k_arb(s − s_other side) |

- **At rest nothing changes:** s = 0, δ_t = F_0/k_t, N = F_0 − mg. Ride height and wheel loads are those of the massless model exactly.
- **The suspension's own rate is k_w** (spring × motion ratio²). The tyre is now in series with it, so cars ride a little softer than before: the old model left the tyre's spring out.
- **Where the road forces act.** At the foot of the perpendicular from P on the road plane, P + n·n_z(h_road − P_z), not at a point fixed in the body. With a fixed point a rolling car's side force would act below the road on one side and above it on the other. Where the tyre reads the road over its length, P is not the point fixed in the body but the one of the round wheel (§7.16.3).
- **Why the path bends (κ).** With a wheel that slides exactly along body z, side grip would lift a rolled car: about 13 % of the road car's weight, 33 mm, at 0.95 g. A real wheel moves round its roll centre. The bend keeps the roll centre where it is in the body, on the road under the middle of the car, which is what the massless model had as well (ASSUMED, `suspension.md` §5). Along the car the path is straight: no anti-dive or anti-squat. So the links carry −κs f_y of the side force into the body, and the contact point moves with (0, κs, 1)ṡ. Since ADR-324 this is the path of cars whose suspension is not known; the MX-5s have tables (§7.20).

**7.16.2 Equations of motion.** Rigid body plus four point masses that slide along body z. With f the forces on the whole car (gravity, road, air), M_O their moment about O, S = Σ m_i s_i, r_i the place of mass i, e = body z:
```
each wheel      m_i [ s̈_i + e·(a_O + ω̇×r_i + ω×(ω×r_i)) ] = f_z,i + m_i g_z − (N_i − κ_i s_i f_y,i)
whole car       M a_O + ω̇×(S e) + ω×(ω×(S e)) + 2 ω×(Ṡ e) + S̈ e = f
about O         J(s) ω̇ + ω×J(s)ω + (S e)×a_O + Σ r_i×(m_i s̈_i e + 2 m_i ω×(ṡ_i e)) = M_O,   J(s) = I_B − Σ [m_i at s = 0] + Σ [m_i at s_i]
```
The ten accelerations are solved exactly: first s̈, then a_O, then three equations for ω̇. Then semi-implicit Euler as in §2.2. The centre of gravity of the whole car moves in the body by S/M; position and speed in the outputs keep reporting O. `AccelerationE` is f/M, the acceleration of the whole car's centre of gravity, wheels included: over a 50 mm kerb at 30 m/s it peaks at 10.3 m/s² up or down on the Cup car and O itself at 4.3. What a driver or a sensor in the body feels follows from O. Roll, pitch and yaw inertia stay those of the whole car at rest. Fuel (§7.18) counts as mass at O.

**7.16.3 The contact patch.** A tyre touches a kerb before the wheel's centre is over it and bridges what is shorter than itself. Model: tandem cams (RR-364, RR-365). Two circles of the unloaded tyre's radius R roll over the road, one behind the other, l_s = 0.8 × the length of the contact patch at rest apart (0.8 is the standard value without a tyre test, RR-364). Each rests at height z_f, z_r. Then
```
height = ½(z_f + z_r),   slope along the wheel = (z_f − z_r)/l_s,   across the wheel: the slope under its middle
```
- The road is read every 10 mm (setting) with straight lines between, up to 0.8 R from each cam's middle, the way the wheel points. The cams stand upright on a level line, L = R − F_0/k_t below the wheel's centre, whichever way the car is pitched.
- **A wheel is round.** With h the height above, counted from that line, the squash is δ_t = F_0/k_t + n_z h, n the normal of the plane with the two slopes. The force acts at the point of a circle of radius L, in the plane of the wheel, that is nearest to a road with that normal, moved along n to the road: seen from the side, the road always pushes through the wheel's centre. On a level road that is exact in any pitch; on a plain slope s the squash at rest comes out larger by the share s²/2, 0.06 mm at 10 %, because the cams are those of the unloaded tyre.
- **One point** (every road without short shapes) is read at P, fixed in the body. In a car pitched by θ against the road it lies L(1 − cos θ) higher than a round wheel's lowest point, so the car stands that much too low: 0.18 mm at 2°, 1.1 mm at 5°, 4.4 mm at 10°. And it lies L sin θ, 5 mm per degree, from below the wheel's centre. **Since ADR-324 the wheels are round on these roads too:** they take how the road lies from their own travel (§7.20.2), because the normal of a road made of plane pieces jumps at every joint and the round wheel's point would jump with it: 0.4 mm, about 80 N, where the slope changes by 5 %.
- **Only where the road says that it has something short** (`IGround.HasDetail`). Elsewhere one point gives the same answer but for the pitch above: over the shortest waves of our roads (1 m) the difference is 1.3 % of their height. No circuit has such shapes yet; the kerbs of package 2.5 will bring them. Until then only the bench's kerb and the tests use it.
- **Rule for road shapes (package 2.5):** edges at least one sample step (10 mm) wide, or the corner gets cut by up to ¼·step·(change of slope). Kerb heights up to 0.4 R; higher steps hit the face of the tyre, which the model does not describe.
- Accuracy of the method itself against a full ring model, 46 tyres: about 84 % for vertical and 71 % for longitudinal forces (RR-366, from the summary).

**7.16.4 Numbers.** k_t, c_t, g, the unsprung masses and the unloaded radius are in the car data, every one with its tag and range (RR-341 to RR-346, RR-362). MX-5 Cup: k_t 235 kN/m [200–290], c_t 200 N·s/m [50–500], m 35 kg [30–40], g 0.75 [0.6–0.9]. Hop: 12 to 18 Hz on spring and tyre, 13 Hz on the road car; on the bump stops up to 40 Hz (the single-seater), which is ω·dt = 0.13 at 1/1920 s and 0.26 at 1/960 s.

**7.16.5 What the estimates decide** (both MX-5s on the whole bench at both ends of every range): cornering, braking, acceleration and lap times within 0.1 %; understeer ±2 %, body roll ±4 %; **peak load on a 50 mm kerb −11 % to +17 %**, mostly the stiffness.

**7.16.6 Tests** (`WheelMassTests`, `WheelLoadTests`, `WheelSolverTests`): Newton's laws for every single mass in 200 random states per car, with any amount of fuel, also on a kerb with the car pitched by up to 10°; rest; hop and body frequencies by eigenvalues within 2 % (measured 0.2 %); hop damping; flight; a step in the road against a two-mass corner; energy; kerbs at 1 to 65 m/s with 4 and 8 substeps; the patch against exact circles; the steady turn of W-1 by hand with the tyres in series with each axle (0.3 %, the massless model 2.2 %); the numbers of every car's own file at the right wheels; each axle by its own tyre pressure; each wheel the way it points and over its own patch; the wheel solve on its own of second order. Mistakes put in on purpose, one at a time: 14 in the equations, and the 12 in car data, fuel, patch, outputs and wheel solve that the two reviews had found uncaught. All are caught now.

**7.16.7 For the steering force (package 2.6)**, per wheel in `StepDiagnostics`: `NormalLoad`, `TyreSquash`, `SuspensionLoad` (force between wheel and body), `WheelTravel`, `WheelTravelRate`, `ContactPatchLength`. Today's steering torque uses the new loads through the tyre forces already.

**Not modelled** in this section: camber, toe and roll centre with travel, brake and drive torque reacting through the links, and the real droop limit (all in §7.20); the tyre's width, its belt and its sideways and fore-and-aft give above the slip model; the rim hitting the kerb; a rolling radius that changes with the squash; the wheel's gyroscopic moment. KL-323.

### 7.18 Fuel (`FuelTank`, ADR-061)
Optional. `Vehicle.Fuel = null` gives the model without it. Once per tick: dV/dt = max(T_engine − T_closed throttle, 0)·ω / (η_i·H_u·ρ), with η_i = 0.37, H_u = 43 MJ/kg, ρ = 0.745 kg/L, all ASSUMED. Mass change (V − V_ref)·ρ at the CG, where V_ref is the level the listed weight belongs to. Empty: closed-throttle torque only.

### 7.19 Karts (ADR-270)
All off for other cars, which stay bitwise the same.
- **Solid rear axle** (`transmission.solid_axle`): both rear wheels turn together (`DiffType.Spool`), so they drag in a corner.
- **Steering jacking** (`SteerJackingArmM` a = kingpin offset × sin caster): front wheel contact moves by ±a·sin δ. The inner front wheel pushes down and the outer one lifts, which takes load off the inner rear wheel and lets the solid axle turn. Arm ASSUMED (0.09 m × sin caster).
- **Centrifugal clutch:** open share = 1 − clamp((ω − ω_start)/(ω_full − ω_start), 0, 1), from engine speed alone; no pedal. SR5 1900 to 2700 rpm, DMAX 3600 to 5800 rpm, both ASSUMED.
- **Springs:** the frame, as stiff springs at 5 to 5.6 Hz with little damping; the tyres do most of the work. Frame twist is not modelled (KL-270).

### 7.20 Wheels led by their suspension, and the lean of the tyre (ADR-324)
Code: `sim/Model/WheelsOnPaths.cs`, `sim/Parameters/WheelMovement.cs`, `sim/Tyres/Mx5T1.cs`. Tables: `config/vehicle/suspension/mx5_nd.json`, made by `tools/suspension/make_tables.py`. This replaces where a wheel is (§7.16.1) and how it moves (§7.16.2) for every car with wheel mass. Spring, damper, tyre spring, load and contact patch stay those of §7.16. Cars without a table (all but the MX-5s) keep a straight path with the bend κ. With the setting `suspension_geometry` = 0 the code is bit-identical to physics version 3.

**7.20.1 The tables.** One for each axle in three cases (low, middle, high), a row every 20 mm of ride height from 440 to 240 mm: way of the wheel's centre outward and forward, camber, toe-in, and the nose-down turn of its hub carrier. Height is measured as Mazda does, from the edge of the wing down to the wheel's centre. A cubic spline runs through the rows, so slopes and bends have no jumps; beyond the ends the path goes straight on. Each car's data say at which height it stands (road car 360 mm with its driver, Cup car 340 mm) and which case it uses (`suspension.geometry_case`, standard: middle).

| Input | Front | Rear | Status |
|---|---|---|---|
| Camber at 354, 363, 372, 381, 390 mm | −30, −18, −7, +2, +8 minutes | −83, −69, −57, −46, −37 minutes | VERIFIED, workshop manual (RR-072, RR-380) |
| Way of the foot under braking | 3.7° (anti-dive) | 22.2° (anti-lift) | PUBLISHED for the 1.5 (RR-340) |
| Roll centre above the road at 360 mm | 40 mm [20–60] | 110 mm [70–120] | ESTIMATED, low (RR-340, 347, 348, 384) |
| Turn of the carrier per metre up | −0.433 rad/m = 1/wheelbase | follows from the rows above and below | ESTIMATED: Mazda lists caster by the height of the rear alone (RR-072) |
| Way of the centre forward per metre up | follows | −0.2 [−0.1 to −0.3] | ASSUMED |
| Toe-in per metre up | −5° [0 to −10] | +2° [0 to +4] | ASSUMED (RR-385) |
| Arms seen from the front, and their joints | 350 mm | 400 mm | ASSUMED. ±50 mm moves camber by 0.1° at most up to 100 mm of travel, the roll centre by 3 mm at 20 mm of travel |

Seen from the front, the tool hangs each wheel on two arms. It finds the length of the upper arm and the angles of both so that the camber follows Mazda's table (within 0.4 minutes) and the roll centre stands at the given height. Seen from the side, the carrier turns about one fixed point, which follows from the two slopes. These are stand-ins that move alike. **Mazda's hard points stay UNKNOWN.**

**7.20.2 Where a wheel is.** o = +1 left, −1 right; s = travel up from rest; body axes; ′ = per metre of travel with the steering wheel held.
```
centre          C = C_0 + (Fwd(s), o·Out(s), s),      e = C′,   e′ = C″
heading         δ = δ_steer − o·ToeIn(s)               (δ_steer with the static toe, §7.4)
spin axis       a = (−sin δ cos γ, cos δ cos γ, sin γ),   γ + = top to the right
   rear         γ = −o·(static camber + Camber(s))
   front        a·k = a_s·k,  k ∝ (−tan ν, −o·tan σ, 1) the steering axis, a_s the spin axis with the wheels straight; solved for γ
lowest point    P = C − L·û(n̂),   û(n) = (n − (a·n)a)/|n − (a·n)a|,   L = R_0 − F_0/k_t
carrier's turn  T = a × a′, and about a itself θ′ from the table (top forward +)
way of the foot Q = e + T × (P − C)
```
- At rest P is where the car's data have the wheel (wheelbase, track, height), and the wheel leans about that point.
- **Steering leans the front wheels**, because they turn about the steering axis: caster leans the outer wheel in and the inner one out, kingpin inclination leans both out. At full lock on the road car: outer −2.6°, inner +6.1°.
- **How the road lies** is taken from the wheels themselves: n̂ ∝ (−[(z_FL − z_RR) + (z_FR − z_RL)]/2L_wb, [(z_FR − z_RL) − (z_FL − z_RR)]/(t_f + t_r), 1), the plane through the four points they stand on, z the travels. The road is then read at the lowest point of a round wheel on that plane. Unlike the slope under one wheel it has no steps where two pieces of road meet. This settles the open point of §7.16.3: on any plane and in any pose the load is right within 0.3 N. Left out: that one tyre is squashed more than another. Roads with short shapes are read over the tyre's length as before and need no such plane.

**7.20.3 Motion.** f is the force of the road on a wheel, acting at the contact point P_c; M_z the twist of the tyre about the road's normal n; T_b the brake's torque on the wheel; r the wheel's centre from O; N spring, stops, damper and bar.
```
each wheel      m e·[a_O + ω̇×r + ω×(ω×r) + ṡ²e′ + s̈e] = m g·e + f·e + ((P_c − C)×f)·T + M_z n·T − T_b θ′ − N
whole car       M a_O + ω̇×S + ω×(ω×S) + Σ m(2ṡ ω×e + ṡ²e′ + s̈e) = all forces,             S = Σ m (C − C_0)
about O         J ω̇ + ω×Jω + S×a_O + Σ r×m(2ṡ ω×e + ṡ²e′ + s̈e) = all moments, weight at its true places
spring at rest  N_0 = F_0 Q_z − m g,   so the car rests at s = 0 with its known loads, whatever the table
```
The four travels are eliminated first, then O, which leaves three equations for the turning. Nothing is added for roll centres, anti-dive, anti-lift or anti-squat: they are what a path that is not vertical does with the forces. By hand, for the tests:
- Roll centre: h_rc = (t/2 + Out − L·Camber)(Out′ − L·Camber′). Its side force times h_rc goes straight through the links; the rest rolls the body.
- Braking: the links carry tan 3.7° of the front axle's braking force and tan 22.2° of the rear's. The brake holds on to the carrier, so it is the way of the foot that counts. Driving: the slope of the centre's way, 0.2, because the differential sits on the body.
- These angles belong to 360 mm. The Cup car stands 20 mm lower, where the carrier has turned: 3.2° and 21.5°.

**7.20.4 The tyre.** λ = sine of the angle between wheel and road, + = top to the right; q, κ, s_x, s_y, s and F_0y as in `research/tyres.md` §4.5; K_y cornering stiffness.
```
pull    C = c_γ λ F_N · smoothstep(|v_cx|/v_low)
grip    μ_y = μ_y(load)/(1 + p_γ λ²)
slip    s_y = (q − (1 − p) C/K_y)/tan α_m
force   F_y = F_0y(s) s_y/s − p C/(1 + s_x²)
twist   M_z = −trail × the part of F_y that comes from q
limit   |F| ≤ max(μ_x F_N, μ_y F_N, μ_y F_N + p|C|)
```
- **Without slip a leaning tyre pulls with c_γ λ F_N** to the side it leans to. At the limit of grip only the share p of that is left and adds to the grip. So leaning into the turn helps up to λ = p c_γ/(2 μ p_γ), 1.8° on the Cup tyre and 2.1° on the road tyre, by 0.7 and 0.9 %. Beyond that the lost grip wins.
- **Only a rolling tyre pulls.** The pull fades out below v_low = 3 m/s. Without that a parked car crept 20 mm a minute, because its toed wheels pushed it along (numerical).
- A locked wheel that slides is pushed against its motion only, hence 1 + s_x². The pull acts at the middle of the patch and does not twist the wheel (RR-389).
- On a slippery surface the share p·C shrinks with the grip.
- μ_y as a fraction, not as 1 − p_γλ²: the same for small lean, and it stays positive on a drifting car's inner wheel.

| Number | Value | Status |
|---|---|---|
| c_γ, `tyre.camber_stiffness` | 1.4 /rad [0.55–2.0] | ESTIMATED: one road-tyre set gives 0.55, rules for radials 0.57 and 1.0 to 2.0 (RR-354, 345, 386, 389) |
| p_γ, `tyre.camber_mu_loss` | 7 /rad² [4–13] | ESTIMATED: two racing tyres 4.6 and 9.7 (RR-387, 388) |
| p, `tyre.camber_thrust_at_peak` | 0.4 [0–1] | ESTIMATED: 0.02, 0.32 and above 1 in three published sets (RR-386 to 388) |

None of them is measured on these tyres.

**7.20.5 What the estimates decide** (bench, table "Suspension cases"). Low, middle and high case change the road car's quick skidpad from 0.873 to 0.887 g, its understeer from 0.22 to **1.20 °/g** (middle 0.72) and its lap by 0.09 s; the Cup car's understeer from 0.20 to 0.50 °/g (0.35), its skidpad by 0.002 g and its lap by 0.03 s. Braking stays the same. So the estimates mainly decide how much the cars understeer. The fitted grip of the road tyre moves with every camber number: see its range in the car's file.

**7.20.6 Tests** (`SuspensionGeometryTests`). Newton's laws for every mass in 200 random states per car, all cases, sloping roads, brakes, steering to the lock, any fuel, also on a kerb, with each wheel drawn a second time from its table without the model's equations; load transfer and roll in a steady turn by hand with roll centres (loads within 1 %, roll within 2 %; with roll centres on the road the front would be 5 to 10 % off); anti-dive, anti-lift and driving slope as angles; rest; droop; camber with steering against the drawing and against the formula of §7.5; the tyre law; T-CAM-4, the best skidpad camber (−2 to −3°, −1° in the road car's high case); mirror image; energy, over three seconds and from one moment to the next (within 0.02 W while brakes and tyres take up to 800 kW); finer steps; one-point roads in 100 poses; the tables and Mazda's camber straight from the files.

**7.20.7 For the steering force (package 2.6).** `StepDiagnostics.SteerAngle` now contains the toe that comes with travel; `Camber` is new. Not there yet: the wheel's centre and foot move as the wheel steers (scrub, trail and the lifting of the car), the steering axis turns with travel, and the speed of steering is not in the foot's speed. Mazda writes of a negative kingpin offset (RR-352), our data have +15 mm of scrub: look at that first.

**Not modelled:** KL-324.

### 7.17 Not modelled (stated so the shop never implies otherwise)
- Chassis torsional stiffness: the body is rigid, so bracing is mass only.
- Roll centres, anti-dive, camber gain and bump steer of the cars without a table of wheel movement: all but the MX-5s (§7.20).
- Aero ride-height and yaw sensitivity.
- Uneven tyre wear, graining and flat spots (KL-076).
- Weight jacking of the steering axis: KL-030.

Each one becomes a KL entry when the first component touching it is catalogued.

## 9. Racing (ADR-062)
Code in `sim/Race/`, step 240 Hz. Everything here acts through `DriverInputs` or, for contact, on the state after the tick.

- **Line:** offset n(s) from the centre line, moved point by point so that curvature varies linearly between neighbours (K1999, Coulom 2002), kept a car's width inside the edges.
- **Plan:** cornering speed from v^2 |k| = mu g_eff p, with g_eff = g cos(grade) + v^2 k_vertical and p the driver's pace; then a backward pass for braking with a_x = 0.88 a_max (1 - (a_y/a_max)^1.6) and a forward pass for engine force less drag. p is ASSUMED per level.
- **Steering:** aim point ahead on the line (distance grows with speed), curvature to steer angle through wheelbase and understeer, front wheels pointed along the car's motion when it slides.
- **Contact:** separating-axis test of two rectangles in plan; impulse j = -(1+e) v_n / (1/m_a + 1/m_b + (r_a x n)^2/I_a + (r_b x n)^2/I_b), Coulomb friction along the side, positions parted by the overlap. Momentum is kept (test `ContactKeepsMomentumAndPartsTheCars`).
- **Beside the line:** a driver off the racing line takes its speed from the curvature of its own path (three points 10 m apart), with braking for the bends ahead.
- **Gears (ADR-323):** a change up needs 96.5 % of the limiter's speed and a road speed of at least 60 % of what the gear is good for (ASSUMED), so wheels that only spin do not count. Without that a driver changed into second at walking pace and back, and lost 0.2 to 0.75 s over the first 60 m.
- **Start (ADR-086):** from the grid the aim point keeps the car's own offset from the centre line instead of n(s), until the first corner. Next to another car the offset is held inside the free strip of road, and the speed comes from that path.
- **Slipstream (ADR-068):** drag times 1 - 0.30 e^(-gap/(4 L)) b, with L the front car's length and b = clamp(1.5 - |side|/w, 0, 1), w its width growing by 12 % per length of gap. RR-265 for the size, the rest ASSUMED.
- **Puddles (ADR-070):** depth d = D (1 - (ds/L)^2 - (do/W)^2) f, f = (wetness - 0.55)/0.45. Water a tyre clears: 4 mm (wet value - 0.62)/0.38 (1 - 0.7 wear). Share s = (d - cleared)/3 mm, within 0..1. Contact left: 1 - s min((v/Vp)^2, 1), at least 0.08, Vp = 6.35 sqrt(p [kPa]) km/h. It scales friction and stiffness alike. Rolling coefficient + 38 d v^2 / 1000 (d in m).
- **Wear across the tread (ADR-070):** shares of the sliding work 1/3 (1 - t - p/2), 1/3 (1 + p), 1/3 (1 + t - p/2) for inner edge, middle, outer edge; t = 0.35 outward Fy/Fz + 0.12 camber [deg, top out +], p = 0.5 (pressure ratio - 1)/0.3, both within 0.6. Grip uses the root mean square of the three.
- **Fuel stops (ADR-070):** need = use per lap (laps to go + 0.2) - level; in when the level is below one lap and 600 m.
- **Fastest lap (ADR-069):** speeds per 60 m learnt lap by lap; steps start at 3 % and halve where the car missed its line.

## 10. Changing weather (ADR-065)
Code in `sim/Weather/WeatherCycle.cs`. Dry spells and showers follow each other with random lengths from a seed. Rain R moves to the shower's strength in 20 s, cloud arrives 45 s earlier. Wetness w: rises by R/100 s up to min(1, 1.25 R), falls by 1.5 (0.4 + 0.6 w)/330 s. All ASSUMED. w is the wetness of §7.17; loose ground follows in steps of 5 %, each checked against the tyre.

**In a race of about T seconds (ADR-160)** the first change comes at 0.20 to 0.45 T from dry, 0.06 to 0.18 T from wet; later spells are times max(1, T / 1200 s); rain strength 0.65 to 1. All ASSUMED.

**Drying line (ADR-067).** The racing line has its own wetness w_L <= w, which rises alike and falls 2.5 times as fast (ASSUMED). A tyre d metres from the line feels w + s(d)(w_L - w), with s = 1 up to 1.3 m, 0 from 2.8 m, smooth between. The distance is taken at each wheel, once a tick.

**Other tyres on the same car.** `TyreConditions.Fit` swaps the compound and multiplies the grip by the new tyre's dry peak over the old one's.

## 11. Heat in the ground (ADR-230)
Code in `sim/Weather/RoadHeat.cs` and `ShadeMap.cs`, numbers in `config/sim/road_heat.json`. Two states (sun, shade) of two layers each, 2 cm and 15 cm:
- Top: C d1 dT/dt = a G + e s (T_sky^4 - T^4) - (h + h_rain)(T - T_air) - E - k (T - T_low) / ((d1 + d2)/2). Lower: gains that flow, loses k (T_low - T_deep) / (2 d2).
- Sun (RR-320, RR-321): G = 1098 sin(el) exp(-0.059 / sin(el)) (1 - 0.75 N^3.4), N the cloud. Shade gets 15 % of it.
- Sky: T_sky = 0.0552 T_air^1.5 (clear, textbook form, source not read), towards T_air with cloud. Wind: h = 5.7 + 3.8 v, v = 2.5 m/s. Drying: E = w h / 66 (p(T) - 0.7 p(T_air)). Rain: 12 mm/h of water at air temperature.
- Air over the day: +-5 K about a peak at 15:00 (less under cloud), fixed to the weather's figure at 13:00.
- Start: two days of this weather run in advance. Clock standing still: the rates of the start are taken off, so the road holds its temperature until cloud, rain or wetness change.
- At a wheel: T = T_shade + lit (n.s / s_z)(T_sun - T_shade); other ground T_air + share (T - T_air). lit = 0 behind a building or under a roof, x 0.25 per tree. Looked up 20 times a second, one wheel at a time.
- In §7.17 T_road replaces T_air in the road term, and T_air follows the hour.

## 12. Crashes (ADR-240)
Once per tick, after the tyres, for cars with `Vehicle.Damage` set. In plan, the crumpled outlines are tested with separating directions (the car's two axes, the other thing's two axes, or the line to a round trunk). The overlap left is depth x.
- Crush force over contact width w: F = (A + B·C)·w, times the strength of the side struck and the square of the share of the push that goes into it. While the closing energy is more than the body springs back from (A²·w/2B), the impulse per tick is F·Δt and the crush C grows by x.
- After that the impulse brings the cars to a parting speed of 2.2 m/s, spread over ticks by at most 2F. Blows that crush nothing bounce by the old coefficient of restitution.
- Coulomb friction across. The impulse acts 0.42 m above the ground, with the full inertia tensor.
- Sides and roof on the ground: `BodyGroundContact` with twenty points, only when the car leans more than 40 degrees.
- Effects: per wheel bend 0..1 from the crush beside it gives toe (5° at most), grip loss (40 %) and rolling resistance (0.10); a leak from the middle front piece beyond 0.12 m; all times the chosen amount of damage. Numbers: `config/sim/crash.json`.
