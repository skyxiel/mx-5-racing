# Modification architecture: component-based vehicle configuration

> **Status: PROPOSED (design only), 2026-12-20.** Written by `software-architect` with `simulation-engineer` and `vehicle-dynamics-researcher`; the suspension, tyre, powertrain and brake/steering parts were written with those agents' scopes in mind. It is awaiting director review and needs an ADR before any code is written (proposed text in the session report).
> **Inputs:** `docs/MODIFICATION_BRIEF.md` (the owner's binding requirement, cited as **MB §x**), `PROJECT_BRIEF.md` Stage 4 (PB), ADR-018/019/029/031/032/033, `docs/GARAGE.md`, `PHYSICS_MODEL.md`, `KNOWN_LIMITATIONS.md` (KL), `docs/research/garage_tyres_and_mods.md` (GR), and the code in `sim/Parameters/CarSpec.cs`, `sim/Model/Vehicle.cs`, `sim/Tyres/Mx5T1.cs`, `sim/Powertrain/`, `sim/Garage/`, `config/garage/`.
> **Companion:** the physics extensions this design depends on are specified in `PHYSICS_MODEL.md` §7 (cited here as **PM §7.n**). The parts research `docs/research/mod_catalogue_drift_race.md` is **pending** (being written by another session). This document does not use any of its values.

---

## 0. Summary

1. **There is one car and one physics path.** Stock Cup, Drift and Race are **builds**. A build is the immutable stock Cup base plus a list of installed components plus setup values. The sim reads only the **derived `CarSpec`** computed from the build. No physics code branches on a build or preset name, and no handling multiplier exists anywhere (MB §A, §F).
2. **The ADR-033 garage is the foundation, not a parallel system.** Its overlay entries (`key / op / value / range / status / ref`) become a component's **parameter effects**. Its categories and options become **slots** and **components**. Its Cup-mode setup options (ARB hole, fuel, ballast) become **setup parameters** exposed by components. Its setup id keeps its algorithm, so existing ids are unchanged wherever the physics is unchanged (§9).
3. **Three new pieces are needed:**
   - **mass items**, with positions, composed by the parallel-axis theorem into mass, CG, inertia and the unsprung split (§4);
   - a **setup-parameter schema** (§7);
   - **capability gating**: a component can be offered only when every sim model it needs exists (§6.4). This is how MB §J's rule "do not build a large modification shop before the physics can respond" is enforced in code rather than by discipline.
4. **Restoring stock is exact by construction.** When the build is stock, the composer and the overlays are skipped and `CarSpec` comes from the same code path as `CarSpec.FromDatabase` on the untouched DB. A test proves the result is bit-identical after any number of modifications (MB §B, §I, §10).
5. **"Estimated performance changes" are always computed.** They come from the derived `CarSpec` by quasi-static calculations and headless runs, with uncertainty bands from the parameter ranges. A component file never contains a performance number (MB §D, §H; §11).

---

## 1. Requirements trace

| MB | Requirement | Where it is met |
|---|---|---|
| §A | base spec + components + config, physics computes mass, CG, distribution, inertia, suspension, tyres, torque, ratios, diff, brakes, steering, aero; no hardcoded presets | §2 pipeline, §4 mass, §5 category mapping, PM §7 |
| §B | accurate stock baseline, preserved, always restorable, used for validation | §2.1 base immutability, §10 identity guarantee; road-test checks run stock only (PB Stage 4 rule) |
| §C | drift catalogue; no "more lock + less rear grip" mode | §5 (steering geometry, LSD, tyres per axle, camber/toe), §12 Drift preset gated on PM §7.3–7.5, §7.9 |
| §D | race catalogue; gains from physics only | §5, §11, §12 Race preset gated on PM §7.7–7.8, §7.13 |
| §E | 17 categories; 12 fields per modification | §5 (categories), §6 (schema) |
| §F | each category changes the right model parameters; no unexplained multipliers | §5, §6.3 effect rules, PM §7 |
| §G | setup UI: units, ranges, current values, only what installed components support | §7 |
| §H | save/duplicate/rename/restore/compare/view; comparison set | §8, §11 |
| §I | tests per modification; listed verifications; stock reproducible after any number of changes | §13, PM §7 test rows |
| §J | stages 1–7, architecture first, physics before shop | §14 |

---

## 2. The configuration pipeline

```
 config/vehicle/mx5_cup_2026.json  (base DB, read-only, ADR-019)          ─┐
 config/garage/bases.json          (base ids, classes, legality rules)     │
 config/garage/components/**       (catalogue: components + setup params)  ├─► BuildResolver ──► BuildComposer ──► CarSpec (derived)
 Build (user file or built-in preset):                                     │        │                 │             + BuildManifest
   base id, class, installed components, setup values                     ─┘        │                 │             + setup id
                                                                                    ▼                 ▼
                                                                    legality / compatibility   mass composition,
                                                                    / capability checks        effects, setup → params,
                                                                    (refuse, never clamp)       validation
```

### 2.1 Layers (fixed order)

| # | Layer | Input | Output | Notes |
|---|---|---|---|---|
| L0 | **Base** | base DB file (+ TEST-VALUE overlay, which fills nulls only) | `ParameterDatabase` | Never written by the garage (ADR-033 item 3). Cup base = vehicle definition v1.1 (ADR-029, ADR-032). |
| L1 | **Resolve** | build | the active component per slot (defaults filled in), setup values with defaults filled in | Unknown ids, and slot or compatibility violations, are refused with one sentence per reason (as `GarageService.Check` does today). |
| L2 | **Parameter effects** | components' `effects` (today's overlay entries), sorted by layer, then slot, then id | an effective DB, through `ParameterDatabase.WithOverrides` | Unchanged ADR-033 semantics: `scale` / `add` / `set`, result tag = the weakest of (base, overlay), refuses UNKNOWN keys. **New:** `dimensions_mass.*` keys may not be written by effects (§4.6). |
| L3 | **Setup values → parameters** | setup values | DB keys or model inputs (§7.2) | A setup value is a user choice tagged `SETUP` (§7.3). The coefficients its effect depends on keep their own tags. |
| L4 | **Mass composition** | base mass properties + components' `mass_items` + geometry setup (ride height, tyre radius) | `MassProperties`: m, CG (x, y, z), I about the CG, per-corner unsprung mass, per-axle spin inertia, static corner loads | §4. **Skipped** when no active component has mass items and no geometry setup differs from default, so the result is identical to today's path. |
| L5 | **Assemble** | effective DB + `MassProperties` + geometry | `CarSpec` | `CarSpec.FromDatabase` is split into "read parameters" and "assemble from (parameters, mass properties)". The stock path passes the DB's own mass values verbatim (§10). |
| L6 | **Validate and legalise** | `CarSpec`, class rules | accept, or refuse with reasons | Existing checks (tyre E < 1, 0 < r < 1, ascending tables) plus: I positive-definite and satisfying the triangle inequalities, all static corner loads > 0, CG inside the wheelbase/track, Cup minimum mass 2475 lb (RR-001) in the Cup class, plus each component's own constraints (§6.5). |
| L7 | **Manifest** | everything above | setup id (§9), per-key change list with old/new/tag/RR id/file hash, weakest tag, estimate count, HUD badge and flag | Extends today's `GarageResult` and is unchanged for existing callers. |

### 2.2 Module boundaries (namespace `Mx5.Sim.Garage`, plain .NET, no Godot)

| Type | Role | Status |
|---|---|---|
| `GarageService` | catalogue loading, `Check`, `Apply` | exists. It is extended to load components and setup parameters and to call `BuildComposer`. |
| `Build` (immutable record) | base id, class, `Slot → ComponentId`, `ParamId → value` | **new.** It replaces `GarageSelection`, which becomes a thin adapter so existing callers compile. |
| `Component`, `MassItem`, `SetupParameter` | the catalogue model (§6, §7) | **new.** `GarageOption` maps onto `Component`. |
| `MassComposer` | L4, pure function | **new** (PM §7.1) |
| `CarSpecAssembler` | L5 | **new.** It is the split-out body of `CarSpec.FromDatabase`, which keeps its signature and becomes "load → assemble(stock mass)". |
| `SimCapabilities` | the list of model features the running sim implements (`camber_v1`, `toe_v1`, `aero_v1`, …) | **new** (§6.4) |
| `BuildStore` | user build files (§8) | **new.** It supersedes `GarageSetupStore`, which keeps a read-only migration path. |
| `BuildAnalyzer` | performance estimates and comparison (§11) | **new.** It uses `sim/Headless`. |

The Godot side (`godot/scripts/garage/GarageBridge.cs` and the garage screen) calls only these types. The sim never knows about Godot paths, and the game passes globalised `user://` paths (GARAGE.md §2).

**No live part swap** (GARAGE.md §2): a changed build needs a new `Vehicle` built from the new `CarSpec`. This stays. In-session setup changes (for example brake bias) are a later item and would need a separate ADR.

---

## 3. The base specification

- **Cup base `cup_2026`** = `config/vehicle/mx5_cup_2026.json`, schema 1.2.0, vehicle definition v1.1. It is the reference vehicle of MB §B. All validation (road tests, T-VD, T-NUM, CT-1/2) runs on it with **no components** (PB Stage 4: "road-test checks always use a car with no parts fitted").
- **Road base `road_nd2_club`** (ADR-033 item 4) stays a second base for open-class road builds. MB §A calls for builds that "share the same base vehicle", so **Drift and Race builds start from `cup_2026`**. The road base remains for road-car parts and the RT checks.
- **Classes** (they replace ADR-033 "modes" and keep the same meaning). Today `GarageMode` is `cup | open` and the badges are `CUP-SPEC` and `CUP SETUP`, which stay.
  - `cup`: Cup-legal components and setup values only, checked against `config/garage/rules/cup_2026_legal.json` (the GR §3.1 file, to be written). The 2475 lb minimum is enforced.
  - `open`: anything compatible. Every change is logged, and the HUD shows `OPEN · n estimates`.
  - Drift and Race builds are `open`.

---

## 4. Mass properties: composition from components

### 4.1 What base data we have (tags as in the DB)

| Quantity | Value | Tag | RR | Note |
|---|---|---|---|---|
| total mass `sim_total_mass` | 2475 lb = 1122.6 kg | ASSUMED (rule minimum used as mass) | RR-001 | includes driver, fuel and ballast at the minimum |
| front weight fraction (Cup) | 0.52 | ASSUMED (road value carried over) | RR-005 | |
| CG height | 0.45 m | ESTIMATED | RR-019 | Allen et al. regression |
| CG lateral offset | 0 | ASSUMED | — | the real car has the driver at left. The DB value is 0. |
| I_xx, I_yy, I_zz | 410 / 1500 / 1600 kg·m² (bands 360–462, 1360–1645, 1500–1765) | ESTIMATED | RR-019 (Izz cross-check RR-028) | about the CG, whole car |
| I_xz | 0 | ASSUMED | — | |
| unsprung mass F / R | 35 / 35 kg per corner | ESTIMATED | RR-362 | moves with the wheels since ADR-323 (see §4.4) |
| wheel spin inertia | 0.96 kg·m² | ESTIMATED | RR-003/048/099 | one value for all four wheels |
| wheel mass | 16.5 kg | ESTIMATED | — | recorded only; part of the unsprung mass |

**Consequence.** The composed values are only as good as this base: they inherit the **weakest** tag of the base value and of the component items (ADR-018 order). A composed CG height can never be better than ESTIMATED. The *differences* between two builds are better known than either absolute value when both the component masses and their positions are sourced. §11 therefore reports builds relative to stock.

### 4.2 Frames

- **Vehicle reference frame V.** Fixed to the body, with ISO 8855 axes like B (x forward, y left, z up). The origin is on the ground plane at **design ride height**, on the centreline, **under the front axle**. Positions of components are given in V, because the CG (the origin of B) moves when components change. At assembly: r_B = r_V − r_cg,V.
- Base CG in V: x = −a, y = y_cg, z = h, with a = (1 − front fraction)·L, as in `CarSpec.FromDatabase` (b = frontFrac·L, a = L − b).
- Units are SI and conversions happen only at file boundaries (§6.2).

### 4.3 Composition (L4)

The base is one mass item B₀ = (m₀, r₀, I₀), with I₀ the base inertia about the base CG. Every active component adds mass items k = 1…n: (m_k, r_k, I_k), where I_k is the item's own inertia about its own CG in V axes. The default is 0, a point mass. Removing a stock part is an item with **negative** mass at the stock part's position (and a negative own inertia, if it has one). The base car does not have to be broken into parts first.

```
M      = m₀ + Σ m_k
r_cg   = (m₀ r₀ + Σ m_k r_k) / M
I_cg   = Σ_{j ∈ {0..n}} [ I_j + m_j ( |d_j|² E₃ − d_j d_jᵀ ),  d_j = r_j − r_cg ]      (parallel-axis theorem)
```

Derived from these:
- a = −x_cg, b = L − a, front weight fraction = b/L;
- the lateral offset y_cg (ballast on the right gives cross weight physically);
- the CG height h = z_cg;
- the static corner loads from (M, a, b, y_cg), exactly as `FromDatabase` computes them today;
- the design compressions δ₀ and bump-stop starts, recomputed from the new static loads.

Corner points stay at the axles and tracks, which components do not move: r_i,B = (x_axle − x_cg, ±t/2 − y_cg, −h).

**Refusals** (L6), never clamps:
- M ≤ 0;
- I_cg not symmetric positive-definite, or failing I_xx + I_yy ≥ I_zz and the other two triangle inequalities (with a 1e-9 relative tolerance);
- x_cg outside (−L, 0), or |y_cg| ≥ min(t)/2;
- any static corner load ≤ 0.

Negative-mass items make these checks necessary.

**Point masses and own inertia.** Small items such as ballast plates, a battery or a seat are point masses (own inertia 0; the parallel-axis term dominates when |d| ≫ the item's size). An item larger than about 0.3 m whose own inertia matters (an engine, a wing, a roof) gives either `own_inertia` (sourced) or a `box` (dimensions). The box gives a uniform-cuboid own inertia, I = m/12·(b²+c²) and so on, which is ESTIMATED (model). The tag of the result follows from the tags of its inputs.

### 4.4 Sprung, unsprung and rotating mass

Every mass item has a `mass_class`:

| Class | Meaning | Used for |
|---|---|---|
| `sprung` | rides on the springs (body, engine, seats, ballast, aero) | M, CG, I; moves with ride height (§4.5) |
| `unsprung` + corner (FL/FR/RL/RR) or axle (F/R, split equally) | wheel, tyre, hub, upright, brake caliper, part of the links | M, CG, I; per-corner unsprung mass m_u,i; does **not** move with ride height (its z follows the tyre radius) |
| `rotating` + axle | adds to the wheel spin inertia of that axle; it is also `unsprung` | per-axle I_w (CarSpec today has one value; PM §7.2 splits it per axle) |

**Since ADR-323 (2027-01-02)** the unsprung mass of every car except the karts has its own movement (PHYSICS_MODEL §7.16), so lighter wheels and brakes ride bumps and kerbs better. The composer takes a part's unsprung items off or onto the wheels they belong to, also for parts that only change mass. The first point below is the state before:
- Stages 1–3 (PHYSICS_MODEL §4.3) use a **massless corner element**. The body carries all the mass, so unsprung mass changes M, CG and I like any other mass. Its *separate* dynamic effect (wheel hop, the tyre's vertical response) does **not** exist until the unsprung DOF (PHYSICS_MODEL §4 stage 4, PM §7.16). The composer still records m_u,i per corner. That data is ready then, and the UI says "unsprung effect not modelled yet" (a new KL entry is proposed).
- Spin inertia (`rotating`) does act today (wheel dynamics, gearing).
- `Vehicle._cornerMassKg` (the static mass share used by the tyre's low-speed damping) is computed from the new static loads automatically.

### 4.5 Ride height and tyre radius move the sprung items

Ride height is a setup parameter (spring perch, §7), given per axle as Δz_f and Δz_r from the design ride height (positive = higher). It is applied to **sprung** items before composition. The body is rigid, so an item at x is raised by Δz(x) = Δz_f + (Δz_r − Δz_f)·(−x)/L. The small rake rotation of the inertia is neglected; it is second order and noted in the KL.

A tyre or wheel of a different loaded radius raises the whole body by ΔR on that axle at unchanged spring compression. The composer adds ΔR_axle to Δz of that axle, and the unsprung items' z = R_loaded of their axle.

So a lowered car gets its lower CG from the physics, with only the sprung fraction moving, and not from a "lower CG" bonus. The bump-stop gap changes by −Δz (PM §7.6). On the MX-5s it also stands lower in the movement tables of its suspension (PM §7.20), so roll centres, camber gain and the droop left change with it. On cars without tables the roll centre stays on the road.

### 4.6 One source of truth for mass

After migration, the effects layer (L2) **may not write** `dimensions_mass.sim_total_mass`, `front_weight_fraction_*`, `cg_height`, `cg_lateral_offset` or `inertia_*`. Mass changes are mass items only. Today's ADR-033 entries that write `sim_total_mass` (fuel, ballast, roof) migrate to mass items (§9.2). This removes the KL-042 gap "ballast, fuel and roof mass do not move the CG or inertia".

**Unknown position.** If a mass item's position is UNKNOWN (for example the Cup ballast box: GR §2a, "position UNKNOWN"), the item is placed **at the current composed CG**. That changes M only, with no CG or inertia change, which is exactly today's behaviour. It is flagged "position UNKNOWN: mass only", and its tag is UNKNOWN for CG and inertia. When a position is researched, only the data changes.

---

## 5. Category → physical model mapping (MB §E, §F)

"Effect today" = what `CarSpec` and the sim can represent now. "Needs" = the PM §7 model that must exist before the component is offered (capability gating, §6.4). "Data" = the availability as known today. The parts research (pending) will fill in values.

| # | Category (MB §E) | Example components | Physical parameters the component sets | Model parameters (CarSpec) | Effect today | Needs (PM §7) | Data status |
|---|---|---|---|---|---|---|---|
| 1 | **Engine** | stock SKYACTIV-G 2.0; swaps (PB 4b: V6, V8) | full-load torque table T(ω), engine inertia, closed-throttle c₀/c₁/c₂, idle/stall/rev limit, mass item (+ own inertia/box) at the engine position, minus the stock engine item | `Engine.*`; mass items | full replacement of `EngineSpec` is possible now; mass composition needs 7.1 | 7.1, 7.10 | stock: DB. Swaps: each needs a **published** dyno curve and masses. Most is UNKNOWN; the parts research is pending. |
| 2 | **Intake and exhaust** | intake, header, cat-back | a torque **delta curve** ΔT(ω) or ratio k(ω) from same-car before/after dyno runs; mass deltas | `Engine.WotTorqueNm` (composed, PM §7.10) | uniform scale (ADR-033 ECU precedent) | 7.10 | GR §2b: intake/header alone UNKNOWN; cat-back+tune is a vendor claim (ASSUMED) |
| 3 | **ECU** | tune | k(ω) on torque; rev limit; limiter hysteresis; throttle map (later) | `Engine.WotTorqueNm`, `RevLimitRadS` | uniform scale ×1.04–1.065 (ADR-033, ASSUMED) | 7.10 | vendor claims only (RR-122) |
| 4 | **Cooling** | radiator, oil cooler, brake ducts | heat rejection (UA), duct mass flow | none: **no thermal model** | mass only | 7.15 (engine/brake thermal, PB Stage 6.3) | UNKNOWN. **Not offered** until 7.15 exists (§6.4); only the mass would act, and the effect the user buys it for would be missing |
| 5 | **Gearbox** | SADEV stock set; alternative ratio sets | gear ratios, shift times, mass item | `Drivetrain.GearRatios`, `ShiftTime*` | yes (arrays) | 7.11 (checks only) | Cup: one homologated set (RR-011). Alternatives: vendor data, pending |
| 5b | Final drive (in Gearbox) | ring-and-pinion | ratio | `FinalDriveRatio` | yes | 7.11 | 3.455 Cup; 2.866 road VERIFIED (RR-005) |
| 6 | **Clutch** | lightweight clutch/flywheel | torque capacity; rotating inertia Δ on the engine side; mass | `ClutchCapacityNm`, `Engine.InertiaKgM2` (+Δ) | yes | 7.12 | UNKNOWN per product |
| 7 | **Differential** | OEM LSD; clutch-pack 1/1.5/2-way; Torsen; welded/spool; open | type; preload [N·m]; locking coefficients accel/decel or ramp angles + plate data; TBR | `LsdPreloadNm`, `LsdLockingAccel/Decel` + new `DiffType` | the clutch-pack law exists (Vehicle.cs: T_lock = T_pre + k_a·max(T_c,0) + k_d·max(−T_c,0)) | 7.9 (types, spool, ramp → k) | Cup LSD: ASSUMED 50 N·m / 0.333. Aftermarket: GR §2b "cannot be converted" without breakaway/TBR data |
| 8 | **Suspension** | Cup Penske/Eibach; coilovers; springs; ARBs; bump stops | spring rate + motion ratio → wheel rate; helper; bump-stop gap/rate; damper law (bilinear, clicks); ARB rate (geometry); ride-height range; camber/caster plates (they expose setup) | `Corners[i].*`, `Arb*` | springs, ARBs: yes (ADR-033); dampers: linear only, c held (ADR-033 item 3) | 7.6 (ride height), 7.8 (damper), 7.1 | Cup springs VERIFIED (RR-011). Damper clicks: Penske per-click UNKNOWN (GR §2a) |
| 9 | **Steering** | rack (ratio), angle kit (knuckles/arms), caster plates | ratio; road-wheel lock per side; Ackermann fraction or tie-rod geometry; caster/KPI → trail, scrub, camber-with-steer | `SteeringRatio`, `RoadWheelLockRad` → per-wheel lock, `MechanicalTrailM`, `ScrubRadiusM` + new Ackermann | ratio, lock, trail, scrub: yes; same angle on both wheels (KL-022: circle 11 % wide) | 7.5 | Cup: ratio PUBLISHED-INCOMPLETE, caster ESTIMATED, KPI PUBLISHED-INCOMPLETE, Ackermann ASSUMED 0. Angle kits: vendor, pending |
| 10 | **Tyres** | Cup slick (base), R-compound, 200TW, OE summer, winter; drift tyre classes | per **axle**: MX5-T1 targets (μ_x0, μ_y0, load sensitivity, K_x, K_y, peak slips, sliding ratios, relaxation lengths), camber coefficients, pressure coefficients, radii, width, load max, mass | `Tyre` → `TyreFront`, `TyreRear` | one tyre for all four, μ and peak-slip ratios (GR §1.4) | 7.2 (per axle), 7.3 (camber), 7.14 (pressure) | GR §1: ratios ESTIMATED on an ASSUMED base μ. **Load sensitivity per tyre: no data** ("not scaled", ASSUMED) |
| 11 | **Wheels** | OEM, TE37, 6UL; width/diameter | mass (unsprung, rotating) → spin inertia (annulus method, RR-099); rim width (tyre-fit constraint); offset → scrub radius, track (Δt) | `Tyre.WheelSpinInertiaKgM2` (per axle), `ScrubRadiusM`, track | spin inertia: yes (ADR-033) | 7.1, 7.2; track change needs a geometry check (7.5) | GR §2b masses PUBLISHED-INCOMPLETE/vendor |
| 12 | **Brakes** | Brembo Cup kit (base); BBK; pads; bias valve; hydraulic handbrake | per axle: max torque = f(line pressure, piston area, pad μ, effective radius); bias; handbrake on the rear; disc thermal mass | `BrakeTorqueMaxNm` + new bias + handbrake | per-wheel caps: yes | 7.13; 7.15 for fade | Cup: front ESTIMATED; **rear 670 N·m is an EBD calibration (ADR-032 item 3, KL-032)**. A rear-brake component is refused until EBD is modelled (§6.5). Pad μ, pistons, line pressure UNKNOWN |
| 13 | **Aerodynamics** | splitter, wing (span, chord, angle), diffuser, flat floor | ΔCdA, ΔClA_f, ΔClA_r, or a wing model (area, aspect ratio, section C_L(α), C_D) at a position → centre of pressure; mass items | new `AeroSpec` (CdA, ClA_f, ClA_r, x_cp, h_drag) | **none**: CarSpec has no aero (DB CdA 0.7 ASSUMED, not wired) | 7.7 | base CdA ASSUMED (RR-054 unread); part data vendor-only (RR-130). Cup rules: as-delivered bodywork (VERIFIED) |
| 14 | **Chassis** | roll cage, seam welding, bracing, hardtop | mass items (cage: own inertia/box); torsional stiffness | mass items only | mass via sim_total_mass today (roof) | 7.1; stiffness: **no compliant chassis model** | stiffness UNKNOWN. Bracing is offered only as mass, labelled "rigid-body model: stiffness has no effect" (KL) |
| 15 | **Weight reduction** | lightweight seat, battery, glass, removed trim | **negative** mass items at the removed parts' positions; added replacement items | mass items | not possible today | 7.1 | stock part masses mostly UNKNOWN (GR: battery delta UNKNOWN). An item is offered only with a sourced or ESTIMATED mass |
| 16 | **Ballast** | Cup ballast box + 10 lb plates; movable ballast (open) | mass item(s) at the box position; plate count (setup); open class: position as setup (x, y within a declared zone) | mass items | mass only (ADR-033) | 7.1 | Cup box position UNKNOWN → "mass only" (§4.6) until sourced |
| 17 | **Setup and alignment** | (not hardware) camber, toe, caster, ride height, pressures, clicks, ARB hole, bias, diff preload | **setup parameters** exposed by installed components (§7), not components | §7.2 mapping | ARB hole, fuel, ballast: yes | 7.3, 7.4, 7.5, 7.6, 7.8, 7.14 | Cup legal ranges VERIFIED (RR-011, RR-004, RR-001, RR-116) |

**Fuel.** Fuel is a sprung mass item at the tank position. Its amount is a setup parameter exposed by the tank component (`fuel_tank.stock`). Burn-off during a run is PB Stage 6.4 and out of scope here. The Cup tank capacity is UNKNOWN (DB `fuel_capacity_cup`), so the range stays relative to the base, as ADR-033 has it (−30…+20 L).

---

## 6. Component schema (MB §E)

### 6.1 Files

```
config/garage/
  bases.json                         # bases, classes, minimum-mass rules (exists; gains "classes")
  rules/cup_2026_legal.json          # Cup whitelist: slots, components, setup-parameter ranges with rule refs (new)
  slots.json                         # slot definitions: id, category, exclusive|stackable, per-axle?, default per base (new)
  components/<category>/<id>.json    # one component per file (new layout; migrated from tyres/ and parts/)
  presets/<id>.json                  # built-in read-only builds: cup_spec (= stock), drift_*, race_* (exists; format §8)
```

One file per component keeps diffs small and gives every component its own content hash. The old `tyres/` and `parts/<category>.json` files are migrated (§9), not kept alongside the new ones.

### 6.2 Component file

```jsonc
{
  "schema": "mx5-component/2",
  "id": "steering.angle_kit_example",            // unique, stable; "<category>.<name>"
  "name": "Angle kit (example)",                  // MB §E name
  "description": "Replacement knuckles/arms ...", // MB §E description (shown in the shop)
  "category": "steering",                         // one of the 17 MB §E categories
  "slot": "steering_knuckles",                    // exclusive slot it occupies (slots.json)
  "compatible": {                                 // MB §E compatible vehicles
    "bases": ["cup_2026"],
    "classes": ["open"]                            // "cup" only if in rules/cup_2026_legal.json
  },
  "requires": ["suspension.coilover_*"],          // MB §E compatible components: all must be installed (glob on ids)
  "requires_any": [],                              // at least one of
  "excludes": ["diff.open"],                       // may not be installed together
  "provides": ["adjustable_ackermann"],            // capability tags other components/setup params may require
  "model_requirements": ["steer_geometry_v1"],     // sim models that must exist (SimCapabilities, §6.4)
  "effects": [                                      // physical parameters: today's ADR-033 overlay entries, unchanged shape
    { "key": "steering.mean_road_wheel_lock", "op": "set", "value": 50, "unit": "deg",
      "range": [45, 55], "status": "PUBLISHED-INCOMPLETE", "ref": "RR-xxx", "confidence": "low",
      "notes": "vendor figure; physical clearance not checked" }
  ],
  "mass_items": [                                   // MB §E mass + position (§4)
    { "name": "knuckle pair, net of stock", "mass": 0.8, "mass_unit": "kg", "mass_class": "unsprung", "corner": "F",
      "position": [0.0, 0.0, 0.31], "position_unit": "m",  // V frame; null = UNKNOWN → mass only (§4.6)
      "own_inertia": null, "box": null,
      "status": "ESTIMATED", "position_status": "ESTIMATED", "ref": "RR-xxx" }
  ],
  "setup_parameters": ["steering.ackermann_fraction"],   // setup params this component exposes (§7)
  "constraints": [                                  // checked at L6 on the derived spec (§6.5)
    { "check": "tyre_body_clearance_at_lock", "status": "UNKNOWN", "on_unknown": "warn" }
  ],
  "cost": { "value": 0, "currency": "USD", "status": "UNKNOWN", "ref": null },   // MB §E cost (game currency later)
  "installation": {                                 // MB §E installation requirements
    "requires_alignment": true, "labour_hours": null, "notes": "re-set toe and Ackermann after fitting"
  },
  "performance_implications": {                     // MB §E: TEXT + affected model parameters, NEVER numbers
    "text": "More lock and changed Ackermann; caster/KPI geometry changes camber with steer and trail.",
    "affects": ["RoadWheelLockRad", "Ackermann", "MechanicalTrailM", "camber_with_steer"]
  },
  "caveat": "Lock beyond ~45° not checked against tyre/body clearance.",
  "metadata": {}                                    // text only, never read by the physics
}
```

Field rules:
- **Every number that reaches the physics** is either an `effects` entry or a `mass_items` field. Each has a unit, a range, an ADR-018 status and an RR id. The loader refuses an entry without them, as it does today (GARAGE.md §1). Text fields never reach the physics.
- **Units:** published units are converted by `Units` at load time (PHYSICS_MODEL §1.2). Positions use `m`, `mm` or `in`; masses use `kg` or `lb`.
- **Performance implications are text plus the list of affected parameters.** The numbers shown to the user come from §11, so a component file cannot claim "+0.3 s/lap".
- **Cost** is metadata, not physics. UNKNOWN is allowed.
- `default_on` (ADR-033) becomes the slot's `default` per base in `slots.json`, the as-delivered component. A default component has no effects (that rule is kept). It may have mass items only when they describe the **base car's own** parts for reference: they are flagged `reference: true` and **not** composed, because the base mass already contains them. Negative-mass removals of other components refer to these reference items for their position.

### 6.3 Effect rules (the "no multipliers" guarantee)

1. An effect may target only a **named physical parameter** (a DB key) or, through §7, a setup parameter. There is no `grip_bonus`, `handling_factor` or `drift_factor`, and the key whitelist in the loader refuses unknown keys, as today.
2. `scale` is allowed only where the scaled quantity has a stated physical basis in the entry's notes and RR id. Examples: a tyre μ ratio from same-car tests (GR §1.3); an ARB torsion ratio (D⁴ − d⁴)/D⁴. A scale on a parameter with no stated basis is refused at review (checklist §13.3), and the loader cannot tell. This is why every component needs an RR id.
3. Two components may not both `set` the same key (conflict refused). `scale` and `add` stack in layer order.
4. Mass, CG and inertia are written only by mass items (§4.6).

### 6.4 Capability gating (MB §J)

`SimCapabilities` is a static list compiled into `sim/`, such as `mass_composition_v1`, `per_axle_tyres_v1`, `camber_v1`, `toe_v1`, `steer_geometry_v1`, `ride_height_v1`, `aero_v1`, `damper_bilinear_v1`, `diff_types_v1`, `engine_curve_mods_v1`, `brake_bias_v1` and `handbrake_v1`. These names are the PM §7 section ids.

- A component whose `model_requirements` are not all present is **loaded** (so the catalogue can be reviewed) but **not offered**: `CategoriesFor` hides it and `Check` refuses it with "needs the <x> model (not built yet)".
- This replaces the honour-system "deferred" list of GR §4 with a mechanical rule. The shop can only ever show parts whose effect the physics represents.

### 6.5 Compatibility and requirement rules

Checked at L1 (structure) and L6 (on the derived spec). Each failure gives one plain sentence.

| Rule | Example |
|---|---|
| **Exclusive slots** (PB: "only one engine, gear set, suspension kit and tyre type at a time") | `engine`, `gearbox`, `final_drive`, `differential`, `tyre_front`, `tyre_rear`, `wheel_front`, `wheel_rear`, `spring_front/rear`, `damper_front/rear`, `arb_front/rear`, `steering_rack`, `steering_knuckles`, `brake_front/rear`, `ecu`, `intake`, `exhaust`, `fuel_tank`, `ballast_box`, `roof` |
| **Stackable slots** ("other parts add together") | `aero_front`, `aero_rear`, `aero_underbody` (one each, but they stack with one another), `weight_reduction.*` (each item its own slot), `chassis.*` |
| `requires` / `requires_any` / `excludes` | a damper-click setup parameter requires an adjustable damper; a bias valve requires `brake_bias_v1`; a big engine requires a clutch whose capacity ≥ peak engine torque × margin (a derived check, below) |
| **Derived physical checks** (L6) | clutch capacity ≥ max(T_e) (refused, or a warning in open class with "clutch slips at full torque", which is physically what would happen; director's choice, §15 Q3); tyre width within the rim's approved width range (ETRTO table, VERIFIED once read); tyre load index ≥ max static corner load × factor; steering lock within the component's declared clearance (UNKNOWN → warn); ride height ≥ the class minimum (Cup: 4.0 in dry, RR-001); Cup minimum mass; static loads > 0; I positive-definite |
| **Class legality** (`cup`) | only components and setup values listed in `rules/cup_2026_legal.json`, with rule refs (RR-011 homologation, RR-001 TR, RR-004 Michelin limits) |
| **KL-032 guard** | no component may change rear brake torque while the rear value is the EBD calibration (ADR-032 item 3). Refused with "rear brakes are an EBD stand-in until EBD is modelled" |

---

## 7. Setup parameters (MB §G)

### 7.1 Schema

```jsonc
{
  "id": "alignment.camber_front",
  "label": "Front camber",
  "category": "setup",                     // MB §E #17
  "exposed_by": ["suspension.cup_penske_eibach", "suspension.coilover_*"],   // installed component(s) that make it available
  "requires_capability": "camber_v1",
  "unit_si": "rad", "unit_display": "deg", // stored SI; shown in the display unit (conversion at the UI boundary)
  "min": -3.5, "max": 0.0, "step": 0.1, "default": -2.8,   // in unit_display
  "class_limits": { "cup": { "min": -2.8, "ref": "RR-004, RR-001 TR 3.12.13d" } },
  "discrete": null,                         // or [{ "id": "soft", "label": "Soft (outer hole)" }, ...] for holes/clicks
  "maps_to": [ { "key": "suspension.static_camber_front", "op": "set" } ],   // or a model input (§7.2)
  "default_ref": "RR-116 p.25 (Cup baseline −2.8° F)",
  "range_basis": "Cup: Michelin/TR limit; open: component's adjustment range (RR-xxx)",
  "notes": ""
}
```

- **Shown:** only parameters whose `exposed_by` component is installed **and** whose capability exists (MB §G: "Only expose adjustments that are supported by the installed components"). Each shows its unit, range, step, current value, default and source.
- **Range source.** The open range is the component's physical adjustment range (for example the camber-plate range). The `cup` range is the legal limit. The narrower of the two applies. Neither is invented: an UNKNOWN range means the parameter is not offered.
- **Discrete parameters** (ARB holes, damper clicks, ballast plates) list their options. Each option may carry its own `effects`. That is exactly the ADR-033 option format, which is how the Cup ARB holes migrate (§9).

### 7.2 Mapping to the model (L3)

| Setup parameter | Exposed by | Maps to | PM §7 |
|---|---|---|---|
| Tyre pressure, cold, per axle | tyre component | contact pressure (trail) today; grip and stiffness with 7.14 | 7.14 |
| Camber per axle (per side in open class) | suspension (camber plates/arms) | static camber γ₀,i | 7.3 |
| Toe per axle | suspension (tie rods) | static toe δ_toe,i | 7.4 |
| Caster | suspension (caster plates) | caster ν → trail, camber with steer | 7.5 |
| Ride height F/R | springs/coilovers (perches) | Δz_f, Δz_r → composer (§4.5) and bump-stop gap | 7.6 |
| Spring rate | adjustable kits only (Cup springs are fixed, RR-011) | `suspension.spring_rate_*` | existing |
| Damper LS bump/rebound clicks, HS lever | adjustable damper | click map → bilinear damper | 7.8 |
| ARB hole / disconnect | ARB component | ARB rate | existing (ADR-033) |
| Diff preload, ramp choice | adjustable LSD | `transmission.lsd_*`, ramp → k | 7.9 |
| Brake bias | bias valve / balance bar | front torque share | 7.13 |
| Steering: Ackermann setting, lock limiter | rack / knuckles | Ackermann fraction, lock | 7.5 |
| Gear ratios, final drive (where adjustable) | gearbox with alternative sets | ratio arrays | 7.11 |
| Fuel load | fuel tank | mass item amount | 7.1 |
| Ballast plates; ballast position (open) | ballast box | mass item count / position | 7.1 |

### 7.3 Tags for setup values

A setup value is the user's choice, not a claim about the real car. It is tagged **`SETUP`**, a non-data tag like the existing `SIM-SETTING` (ADR-032 item 5). It does not weaken the weakest-tag computation. The *coefficients* that turn it into force (camber stiffness, click map, pressure sensitivity) keep their own tags, and those are what the HUD flag counts. The tag needs an ADR line (proposed ADR, item 6).

### 7.4 Removing a component keeps the user's settings

PB Stage 4 says: "Removing a part puts the car back exactly as it was and keeps my own slider changes." Setup values are stored in the build by parameter id. When the exposing component is removed, its values become **dormant**: they stay in the build file, are not applied, are not hashed, and are shown greyed out. If the component is refitted, they are applied again. The car "as it was" is therefore exact, because dormant values do not enter the setup id or the `CarSpec`.

---

## 8. Builds (MB §H)

### 8.1 Build file (user data, `user://builds/<build_id>.json`)

```jsonc
{
  "schema": "mx5-build/1",
  "build_id": "b-6f1c…",                 // random, stable for the life of the build (rename does not change it)
  "name": "Drift practice",
  "base": "cup_2026",
  "class": "open",
  "from_preset": "drift_entry",           // provenance, optional
  "components": { "tyre_rear": "tyres.tw200", "differential": "diff.spool", "…": "…" },   // non-default slots only
  "setup": { "alignment.camber_front": -3.5, "…": "…" },   // non-default values; dormant ones kept (§7.4)
  "setup_id_when_saved": "cup_2026-…",    // as GarageSetupStore does today
  "created": "2026-12-20T…Z", "modified": "…", "notes": ""
}
```

| Operation (MB §H) | Behaviour |
|---|---|
| Save | Refuses an illegal build (as `GarageSetupStore.Save` does). Writes one file atomically (temporary file, then rename). |
| Duplicate | Copies with a new `build_id` and name "… (copy)". The setup id is unchanged because the physics is the same. |
| Rename | Changes `name` only. The id and setup id are unchanged. |
| Restore stock | Selects the built-in **Stock Cup** build, `presets/cup_spec.json` (base, no components, default setup). That build is never stored in a user file and cannot be edited, so it cannot drift (§10). "Reset this build to stock" is a separate action that clears the components and setup of a user build after confirmation. |
| View installed components | The list of slots → components, with tags, caveats and mass items |
| View specifications | the derived `CarSpec` in display units, every value with its tag and source (from the manifest) |
| Compare two | §11.2 |
| Estimated performance | §11.1 |

When the data behind a build has changed since it was saved, the build is still loaded and flagged with "data changed since saved; laps not comparable". This is the existing `SetupIdWhenSaved` rule (GARAGE.md §2).

### 8.2 Presets

Presets are built-in, read-only builds in `config/garage/presets/`, in the same format with `"preset": true`. **A preset is only a list of components and setup values.** It contains no physics numbers of its own, so "Drift" and "Race" are not handling presets (MB §A "avoid hardcoded handling presets"). §12 says what each needs.

---

## 9. Migration of the ADR-033 garage (no parallel system)

### 9.1 Mapping

| ADR-033 (today) | Becomes | Physics change? |
|---|---|---|
| category file `parts/<cat>.json` with `options[]` | slot `<cat>` in `slots.json` + one component file per option | no |
| option `entries[]` | component `effects[]`, byte-identical content | no |
| `bases`, `modes` | `compatible.bases`, `compatible.classes` | no |
| `default_on` | slot default per base | no |
| `tyres/<id>.json` | `components/tyres/<id>.json`; for now the slot `tyre` covers both axles (slot `tyre_front` = `tyre_rear` until PM §7.2) | no |
| Cup `front_arb` (soft/medium/stiff/disconnected), `rear_arb` | component `arb.cup_front` (default) exposing the **discrete** setup parameter `arb_front.hole` with the same four options and the same entries; same for the rear | no |
| `fuel` (−30…+20 L as mass adds) | component `fuel_tank.stock` exposing `fuel.load_delta` (L); the mass item is at the tank position (UNKNOWN → at the CG, §4.6) | **no** while the position is UNKNOWN (mass only, as today) |
| `ballast` (0–15 plates as mass adds) | component `ballast_box.cup` exposing `ballast.plates`; the mass item at the box position (UNKNOWN → at the CG) | **no** while the position is UNKNOWN |
| open `springs`, `sway_bars`, `wheels`, `ecu` | components in their slots, the same effects | no |
| open `roof` (RF: +113 lb, front fraction 0.51, CG +1.0 in, written as DB-key effects) | component `chassis.roof_rf` with a **mass item**: the 113 lb at a position solved so that the composed front fraction is 0.51 and Δh = +1.0 in (the same published facts, RR-129); the own inertia stays a point mass (ASSUMED) | **yes**: inertia now changes (parallel axis). The setup id changes, which is correct |
| damper rule (c held unless `damping_ratio_*` is set) | kept unchanged as the default damper behaviour; it becomes "the stock damper component stays installed", and a damper component replaces c explicitly (PM §7.8) | no |
| `GarageSelection` | `Build` (`GarageSelection` stays as an adapter) | no |
| `GarageSetupStore` saved setups | converted on first load: each `SavedSetup` → a build file with the same name, its selection mapped by the table above, and `setup_id_when_saved` copied | no |
| presets `cup_spec`, `cup_low_fuel_ballasted`, `road_stock`, `road_track_day` | the same ids, in build format | no |
| T-GAR-1…12 | kept as they are (they become regression tests of the migration) | — |

### 9.2 Setup ids carry over

The setup id algorithm (`GarageService.ComputeSetupId`) is kept, and its payload is **extended only by lines that are absent for migrated content**:

```
mx5-garage-setup/1
base=<id>;schema=<db schema>;definition=<definition version>
<slot>=<component id>:<effects hash>            # one line per non-default component, as today (category → slot, same names)
mass:<component id>=<mass items hash>           # NEW, only for components with composed (non-reference) mass items
setup:<param id>=<value, invariant "R">         # NEW, only for non-default, non-dormant continuous setup values
```

Discrete setup parameters whose options carry `effects` (the Cup ARB holes) are hashed exactly as the old options: `front_arb=soft:<entries hash>`, with the slot name kept as the old category id. As a result:
- **Every existing Cup setup id is unchanged:** tyres, ARB holes, and fuel/ballast while their positions are UNKNOWN. Fuel and ballast need care: their mass-only items at the CG are hashed in the old way, as their mass-add entries. The migration test asserts the equal ids (T-MIG-1).
- **Open-mode ids are unchanged** for springs, sway bars, wheels and ECU.
- **Roof RF ids change**, because the physics changed (inertia). Saved setups and time-trial laps with the old id are then flagged "data changed since saved". This is the intended ADR-033 behaviour: no laps are mixed across physics changes.
- Later, when a ballast or fuel position becomes known, its ids change for the same reason.

Time-trial saves and telemetry keep using `setup_id` as the comparability key (KL-045 and GARAGE.md §2 notes).

---

## 10. Stock identity guarantee (MB §B, §I)

1. **Structural.** The stock build (`cup_spec`: no non-default components, default setup) takes the path L0 → L5 with the **effects, setup and composer layers skipped**. L5 receives the DB's own mass properties and geometry, unchanged. `CarSpec.FromDatabase(db, settings)` stays a public function that does exactly this. There is therefore no floating-point round trip such as (m·x)/m that could change a bit.
2. **Immutability.** Base files are never written by the garage, and the loader opens them read-only. Presets are read-only. The stock build is not a user file.
3. **No hidden state.** `GarageService` caches the base `CarSpec` (`BaseSpec`). The cache is an immutable record, and every `Apply` builds new records; nothing mutates a shared array. A review item: `CornerSpec[]`, `double[]` arrays and `TyreSpec` are reference types inside records, so the composer must copy and never write into the cached base arrays. Test T-MOD-STOCK-2 catches this.
4. **Tests** (§13): T-MOD-STOCK-1 compares the stock `CarSpec` with `CarSpec.LoadDefault()` field by field, bitwise, on every double, through reflection over the record graph. T-MOD-STOCK-2 applies 1 000 random legal builds (seeded), then restores stock, then repeats test 1, and also compares `SetupId` and a 20 s scripted headless run's final `VehicleState` hash (T-NUM-4 style). T-MOD-STOCK-3 takes a build plus a component and then removes that component; the result equals the build bitwise (PB: "removing a part puts the car back exactly as it was").

---

## 11. Estimated performance and comparison (MB §H)

### 11.1 How estimates are computed (`BuildAnalyzer`)

Every figure comes from the derived `CarSpec`, through code the sim already has or a documented hand calculation. None is read from a component file. Each figure is reported as **stock → build (Δ)** with a band and the weakest tag of its inputs.

| Figure (MB §H comparison set) | Method | Exists? |
|---|---|---|
| Total mass, front/rear split, cross weight, CG height, I_zz | direct from `MassProperties` | with PM §7.1 |
| Engine output: peak power and torque, curve | `EngineSpec` table; P = T·ω | yes |
| Torque delivery: wheel torque vs road speed per gear, tractive-force envelope | T_e·i_g·i_f·η / R_e vs v = ω_e R_e/(i_g i_f) | yes (data) |
| Top speed | solve F_tractive(v) = F_drag(v) + F_rr; **headless** CT-2-style run as the reference | hand calc needs aero (7.7); the headless run already exists (RoadTest) |
| 0–100 km/h, ¼ mile | headless `RoadTest` (CT-1/RT-1 machinery) | yes |
| Tyre characteristics | MX5-T1 curves: F_y(α), F_x(κ) at the static loads per axle, peak μ vs load (load sensitivity), cornering stiffness | yes (oracle functions `PeakMuAt`, `CorneringStiffness`) |
| Suspension | wheel rates, ride frequencies f = (1/2π)√(k_w/m_c), roll stiffness split K_φf/(K_φf+K_φr), roll gradient (S4 elastic: m·h·g/(K_φ − m g h)), bump-stop gaps, damping ratios | yes (formulas = ADR-025 oracles, used for reporting only) |
| Steady-state lateral grip, understeer gradient | quasi-static: the four-wheel load-transfer oracle (§4.1) + tyre curves → max a_y and balance at a given speed. Then a **headless** skid pad (constant radius, increasing speed) as the reference | quasi-static: new, small. Headless skid pad: new scenario |
| Braking: 100–0 distance, front lock margin | headless straight-line stop (RT-4 machinery) + T_brake vs μ·F_N per axle | yes |
| Aero: drag and downforce at 100/150/200 km/h, balance (% front), L/D | ½ρv²·(CdA, ClA_f, ClA_r) | with 7.7 |
| Lap time | autopilot lap (PB Stage 4 comparison page) | **not yet**: needs the autopilot (a separate task). Shown "n/a" until then |

**Bands.** Each figure is run at the stock values and at the range end-points of the build's ESTIMATED and ASSUMED inputs, one at a time (a tornado), as GR §1.4 requires for tyre statements. A Δ smaller than its band is shown as "within uncertainty", not as a gain. The headless runs take seconds, so they run on demand ("Compute") and are cached by setup id.

### 11.2 Comparison

`BuildAnalyzer.Compare(buildA, buildB)` produces the §11.1 table for both builds side by side, plus a per-key diff of the two manifests (key, A value, B value, tags) and of their mass items. This covers MB §H's comparison set: mass, distribution, engine output, torque delivery, tyres, suspension, brakes and aero. Plots (torque curves, tyre curves, tractive envelope) come from the same data. The Python tools may plot from a JSON export of the analysis (python-developer, later).

---

## 12. Stock, Drift and Race builds (MB §B–D, §J stage 4)

A build is offered only when every component in it passes capability gating (§6.4). So the Drift and Race presets **cannot exist until their physics does**. That is the intent of MB §J.

| Preset | Components (indicative; values from the pending parts research) | Physics that must exist first |
|---|---|---|
| **Stock Cup** (`cup_spec`) | none: the base | none (exists) |
| **Drift** (`drift_*`) | steering angle kit (lock, Ackermann, caster); spool or 2-way LSD; per-axle tyres (front grip ≥ rear); camber/toe setup; stiffer front ARB; hydraulic handbrake; power upgrade if the data allows; possibly weight distribution via ballast or relocated mass | 7.1 mass, 7.2 per-axle tyres, 7.3 camber (with camber-with-steer), 7.4 toe, 7.5 steering geometry (per-wheel lock, Ackermann), 7.9 diff types, 7.13 handbrake |
| **Race** (`race_*`) | adjustable dampers, springs, ARBs; slick or semi-slick tyres; camber/toe; BBK and pads (thermal later); gear ratios; aero (splitter, wing); weight reduction and ballast position | 7.1, 7.2, 7.3, 7.4, 7.6 ride height, 7.7 aero, 7.8 dampers; 7.13 brakes (bias); 7.14 pressures and 7.15 thermal for brake/tyre consistency (PB Stage 6) |

MB §C forbids "simply increase steering angle or reduce rear grip". The Drift build therefore earns its behaviour from:
- the lock and Ackermann geometry (7.5);
- camber with steer from caster and KPI (7.5);
- the axle torque split of a locked diff (7.9);
- the rear tyre's own load sensitivity and μ (7.2);
- static toe (7.4).

Each of these is testable on its own (§13).

---

## 13. Validation (MB §I)

### 13.1 Tests: MB §I mapped to concrete tests (`tests/Mx5.Sim.Tests/`, testing-engineer)

| MB §I | Test id | Concrete check |
|---|---|---|
| heavier component changes mass correctly | T-MOD-MASS-1 | add an item of Δm at r: M = m₀ + Δm exactly; r_cg = (m₀r₀ + Δm r)/M within 1e-12; I_cg against a hand-computed parallel-axis tensor within 1e-9 relative |
| moving a component changes the distribution | T-MOD-MASS-2 | the same item moved by Δx: the front fraction changes by Δm·Δx/(M·L); static corner loads match the oracle; I_zz changes by Δm(d₂² − d₁²) |
| | T-MOD-MASS-3 | a lateral item → cross weight (RF+LR)/total against the hand calc; negative-mass removal round trip (add then remove = base bitwise; T-MOD-STOCK-3) |
| | T-MOD-MASS-4 | refusals: M ≤ 0, inertia not PD, CG outside the wheelbase |
| changing springs changes suspension response | T-MOD-SUSP-1 | a spring component: wheel rate k_w = k_s·MR²; the heave frequency from a headless drop matches √(k/m) (T-NUM-10 style); c held (ADR-033 item 3) unless a damper is installed |
| | T-MOD-SUSP-2 | ride height setup: Δh_cg = Δz × (sprung share at those x); bump-stop start shifts by −Δz |
| changing tyres changes available tyre forces | T-MOD-TYRE-1 | per-axle tyre: `PeakMuAt(F_N)` and the F_y(α) curve of that axle equal the component's targets; the other axle is unchanged; a skid-pad a_y moves in the expected direction |
| | T-MOD-TYRE-2 | load sensitivity: μ(F_N) slope equals the component's value |
| changing the differential changes wheel torque distribution | T-MOD-DIFF-1 | split-μ launch or one wheel lifted: open → T_L = T_R (lim. by the low-μ side); clutch-pack → \|T_R − T_L\| ≤ T_pre + k\|T_c\|; spool → equal speeds, \|ΔT\| unbounded; Torsen → T_high/T_low ≤ TBR |
| changing aero affects forces with speed | T-MOD-AERO-1 | F_drag and F_z,f/r at 3 speeds ∝ v² within 1e-12; the corner load change equals the hand calc from x_cp; the owner's wing hand calc (PB 4a) against `BuildAnalyzer` |
| changing engine components affects the torque curve | T-MOD-ENG-1 | the composed WOT table = base × k(ω) at every knot; no change outside the stated rpm band; headless 0–100 is consistent with the tractive envelope |
| returning to stock reproduces the baseline | T-MOD-STOCK-1/2/3 | §10 |
| every modification has tests | T-MOD-CAT-1 | a data-driven test over **every** component file: load; fit to its compatible bases; only the parameters in its `affects` list change (generalises T-GAR-3); remove → base bitwise; one 10 s headless drive on asphalt and on the ice surface stays finite and stable (PB Stage 4 "done when") |
| | T-MOD-CAT-2 | direction check per component: the declared `performance_implications.affects` move in the direction stated by the engineer in the component's test row (PB: "moves the results in the direction an engineer would expect") |
| migration | T-MIG-1/2 | setup ids of every ADR-033 option and preset unchanged (except roof RF); converted saved setups → builds give the same `CarSpec` bitwise |
| gating | T-MOD-GATE-1 | a component with a missing capability is listed but not offered, and `Check` refuses it with the reason |

### 13.2 Validation runs

Road-test checks (CT/RT) use stock only. A build with any ASSUMED force-determining input is never used for validation (GR §3.4, DB §6). TEST_RESULTS rows state the build's setup id.

### 13.3 Review checklist for a new component (technical-researcher → architect)

Before a component is accepted:
- every effect has a physical basis and an RR id;
- no effect targets a mass key;
- mass items have positions or are explicitly UNKNOWN;
- `model_requirements` are complete;
- the T-MOD-CAT row lists the expected direction.

---

## 14. Staged plan (MB §J)

"Done" means tested; it does not mean written.

| MB stage | Already done | Delivers | Tests | Depends on |
|---|---|---|---|---|
| **1. Data-driven vehicle configuration** | ADR-033 garage backend: base + overlays → `CarSpec`, setup id, tags, Cup legality, saved setups (T-GAR-1…12); garage screen and menus (GarageBridge) | `Build`, schema v2 (components, slots, mass items, setup parameters), `MassComposer` (PM §7.1), the `CarSpecAssembler` split, `SimCapabilities`, migration of all ADR-033 files (§9), per-axle tyre/spin-inertia fields (PM §7.2) | T-MOD-MASS-1…4, T-MOD-STOCK-1…3, T-MIG-1/2, T-MOD-GATE-1, T-GAR still green | ADR (this design) |
| **2. Component catalogue** | 5 tyres + 9 part categories exist as ADR-033 options | catalogue files for the 17 categories, **only** components with data (pending: `docs/research/mod_catalogue_drift_race.md`); each with mass items, tags, RR ids; gated components loaded but hidden | T-MOD-CAT-1/2 over every file | parts research (pending); technical-researcher for register entries (ADR-019) |
| **3. Physical parameter integration** | springs, ARBs, μ ratios, wheel inertia, torque scale, mass | PM §7.3…7.13 in priority order (§7 order); each one turns on its capability flag | the PM §7 test rows | the specialist research per item; DB keys added by technical-researcher |
| **4. Stock, drift and race presets** | `cup_spec` and road presets exist | `drift_*` and `race_*` as component lists, offered once their capabilities exist (§12) | each preset: T-MOD-CAT-1 drive stability + §11 analysis "moves in the expected direction"; the drift preset holds a steady-state drift in a headless scenario with a scripted controller (sustained β, criteria from vehicle-dynamics-researcher) | stage 3 items for each |
| **5. Vehicle setup interface** | garage screen with categories/options | setup-parameter panel: units, ranges, step, current, default, source, Cup limits; only exposed parameters (§7) | UI tests by godot-developer; backend: T-MOD-SETUP-1 (exposure follows installed components; dormant values §7.4) | stage 1 schema |
| **6. Build saving and comparison** | `GarageSetupStore` | `BuildStore` (save/duplicate/rename/restore/reset), migration of saved setups, `BuildAnalyzer` (§11) and the comparison page | T-MOD-BUILD-1 (file round trip, atomic save, rename keeps the ids), T-MOD-AN-1 (analyzer figures equal the hand calcs on stock) | stage 1; lap time needs the autopilot (separate) |
| **7. Advanced compatibility and custom builds** | — | derived checks (clutch vs torque, tyre/rim, load index, lock clearance), open-class ballast position, engine swaps with full data, custom builds from scratch | T-MOD-COMPAT-1… | parts research; engine data |

**Recommended order of the physics items** (most user value per data available; details in PM §7): 7.1 mass → 7.2 per-axle tyres → 7.4 toe → 7.3 camber → 7.5 steering geometry → 7.9 diff types → 7.6 ride height → 7.11 ratios (checks) → 7.12 clutch → 7.10 engine curves → 7.8 dampers → 7.7 aero → 7.13 brakes/bias/handbrake → 7.14 pressure → 7.15 thermal → 7.16 unsprung DOF. Drift becomes possible after 7.9 plus handbrake; Race after 7.7 and 7.8.

---

## 15. Open questions (for the director)

1. **Drift and Race base.** This design puts both on `cup_2026` (MB "share the same base vehicle"). Do road-car parts (OE tyre, road gearing) stay on the road base only, or may they be fitted to the Cup base in open class?
2. **`SETUP` tag** for user setup values (§7.3): accept it as a non-data tag like SIM-SETTING?
3. **Clutch under-capacity** (engine torque > clutch capacity): refuse the build, or allow it in open class with a warning (the clutch slips, which is the physics)?
4. **Roof RF migration** changes its setup id (inertia now composed). Accept, or keep the old DB-key behaviour until the roof's mass position is researched?
5. ~~**Unsprung mass** has no separate dynamic effect until the unsprung DOF (PM §7.16). Offer light wheels now (spin inertia and mass act) with the caveat, or hold them?~~ Settled by ADR-323: it has.
6. **Engine swaps (PB 4b)** need published full-load curves, masses and positions. If the parts research finds none for a V6/V8 that fits, may a swap be offered with ASSUMED data, flagged as ADR-033 item 2 allows, or not at all?
7. **Cost/currency:** is there an in-game economy, or is cost display-only (USD as published, UNKNOWN allowed)?
