# Physics integration (deliverable 4)

Which simulator parameters each modification should change, how, and why. Research only: **nothing here is implemented**, and this document changes no physics.

Status words: **acts** = the simulator uses this today; **stored** = in the database but the physics ignores it; **needs a model** = new physics must be built and tested first.

---

## 1. What the project already has (inspected 2026-12-26, code at v0.1.0-alpha)

| Part of the project | What it does | Where |
|---|---|---|
| Parameter database | Every number of the car with unit, status tag and source | `config/vehicle/mx5_cup_2026.json` (ND2 Cup), `config/vehicle/validation/nd2_road_club_6mt.json` (ND2 road) |
| Garage catalogue | Components in slots; each has effects (`scale`, `add`, `set` on a named parameter), mass items and model inputs, all with range, tag and source | `config/garage/`, `sim/Garage/GarageService.cs` |
| Mass composer | Adds or removes masses at a position; recalculates mass, centre of gravity and inertia (parallel-axis theorem) | `sim/Garage/MassComposer.cs` |
| Assembler | Turns parameters into the typed car the physics reads (`CarSpec`) | `sim/Parameters/CarSpecAssembler.cs` |
| Capability gate | A part is hidden and refused until the model it needs exists | `SimCapabilities` in `sim/Garage/GarageModels.cs` |
| Physics | Rigid body, four corner springs and dampers, tyre model, engine, gearbox, clutch, differential, brakes, drag; 240 Hz with 8 steps inside each | `sim/Model/Vehicle.cs` |
| Tests | Every component must change only what it says it changes, and removing it must give the original car bit for bit | `tests/Mx5.Sim.Tests/CatalogueTests.cs`, `ModificationTests.cs` |

**This is already the right architecture for the specification.** It has no power or handling percentages, checks dependencies (`requires`, `excludes`) and keeps the stock car untouched. New modifications should be new data files in it, not a second system.

**The largest gap: only the ND exists as a car.** Both bases are ND2. An NA, NB or NC part cannot be fitted to anything until that generation has its own vehicle file (masses, geometry, engine curve, gear ratios, tyres, brakes). The NA/NB also need their own suspension data: both have double wishbones at the rear, where the NC and ND have a multi-link. `data/baselines.json` collects what is published for those files.

### Models that exist today
Mass composition · different tyres front and rear · toe · steering geometry (lock, Ackermann, trail) · differential types (clutch pack with separate drive and coast locking, spool) · ride height · bilinear dampers · engine full-load curve as a ratio or a replacement table · gear sets and final drive · clutch capacity · handbrake · aerodynamic drag · EBD and an idealised ABS.

### Models that do not exist
Camber forces, and with them the effect of caster and kingpin angles on camber (switched off: no sourced coefficients, KL-058) · separate wheel mass, so unsprung mass has no effect of its own (KL-057) · downforce and lift (specified in PHYSICS_MODEL §7.7, but `Vehicle.cs` applies drag only; no coefficient is sourced, KL-046) · engine, brake, clutch, gearbox and tyre temperature · boost, spool and fuelling · oil pressure · wear and failure · bush compliance, roll centres, bump steer (no hard points) · body stiffness (rigid body) · tyre pressure · wet grip.

---

## 2. Rules for turning research into physics

1. **Change a physical quantity, never a score.** The accepted forms are: replace a value, replace a curve or table, add or remove a mass at a position, or change a geometry input. The driving result must follow from the equations.
2. **Curves over numbers.** An engine part is a new full-load torque curve. If a maker prints only "+15 hp", that is one point: keep the claim in the database and mark the curve unknown.
3. **Relative results stay relative.** Two tyres tested on the same car give a ratio between those two tyres. They never give an absolute grip value.
4. **Basis must match.** The simulator's engine curve is at the crank. A wheel-dyno figure includes tyre and driveline losses and may not be written into it without a stated conversion.
5. **A part whose main effect has no model is not offered.** Fitting an oil cooler that only adds weight would teach the wrong lesson.
6. **Both sides of the trade count.** A turbo that adds torque without heat, lag and mass is only half a turbo (KL-062). Record what is missing.
7. **Uncertainty travels with the value.** Every value keeps its range and tag, and the comparison screen shows a gain smaller than the uncertainty as "within uncertainty".

---

## 3. The specification's own examples

| Modification | Quantity that changes | Parameter | Today |
|---|---|---|---|
| Lightweight flywheel | Engine-side inertia: ΔI = I_new − I_stock. Needs both inertias; mass alone is not enough, because I depends on where the mass sits | `engine.rotating_inertia`, plus a mass item | acts; the ND's stock flywheel mass is unknown |
| Camshaft | Air per cycle against engine speed, so the whole torque curve | full-load torque curve (`engine.wot_torque_curve_*`), `engine.rev_limit` if the maker raises it | acts as a new curve; there is no airflow model |
| Turbocharger | Boost and torque against speed, delay, charge temperature, heat, mass | full-load curve acts; boost, spool and temperature are `NEW:` parameters | curve only |
| Coilovers | Spring force, damper force-speed curve, ride height, travel | `suspension.spring_rate_*`, damper curve, `NEW:suspension.ride_height_change`, `suspension.bump_stop_gap_from_static` | acts; most makers publish spring rates but no damper curve |
| Anti-roll bars | Roll stiffness of one axle | `suspension.arb_front_stiffness`, `arb_rear_stiffness` | acts |
| Lightweight wheels | Spin inertia, unsprung mass, total mass | `tyre.wheel_spin_inertia`, `NEW:mass_item_unsprung` | spin inertia and total mass act; the ride benefit needs the unsprung model |
| Limited-slip differential | Torque that can pass between the rear wheels: T_lock = T_p + k_a·max(T_c, 0) + k_d·max(−T_c, 0) | `transmission.lsd_preload`, `lsd_locking_coefficient_accel`, `lsd_locking_coefficient_decel` | acts; ramp angles alone do not give k |
| Brake pads | Friction against temperature | `brakes.pad_friction_front/rear`, `NEW:brakes.pad_friction_vs_temperature` | stored; needs torque built from hardware plus brake temperature |
| Rear wing | Downforce and drag at the rear, growing with speed squared, plus a mass high at the back | `aero.lift_area_ClA_rear`, `aero.drag_area_CdA`, mass item | drag acts; downforce needs the force added to the physics and sourced coefficients |
| Lightweight bonnet | Mass removed high and in front of the front axle or just behind it | mass item with a negative mass | acts once mass and position are known |

---

## 4. By category

### A. Engine
```
P = T·ω          T_wheel = T_engine · i_gear · i_final · η          T ∝ VE(ω) · ρ_intake · V_displacement
```
| Modification | Physical change | Simulator input | Needs |
|---|---|---|---|
| Intake, filter, exhaust, manifold, cat | Less pumping loss and different wave tuning | new full-load curve; mass item (exhaust: low, middle to rear) | a published curve |
| Individual throttle bodies | Wave tuning at high speed; part-throttle response | new curve; `NEW:engine.part_load_throttle_map` | part-load model |
| Cams, valve springs, porting | Breathing at high speed; springs only make a higher limit safe | new curve; `engine.rev_limit` | the reliability side is not modelled |
| Compression, pistons | Efficiency; knock margin | new curve | knock model for the limit |
| Rods, crank, balancing | Strength and friction; little or no power alone | `engine.rotating_inertia` where the change is published | wear/failure model |
| ECU | Ignition, fuelling, limits, throttle map | new curve, `engine.rev_limit`, `engine.limiter_hysteresis` | part-load map |
| Displacement | More air per cycle | new curve, closed-throttle drag (`engine.closed_throttle_c*`), inertia | none, if the curve is published |
| Turbo, supercharger, intercooler | Air density in the intake | new curve today; `NEW:engine.boost_curve`, `NEW:engine.turbo_spool_time`, `NEW:engine.coolant_temperature` | boost, spool, thermal |

A supercharger fits today's model better than a turbo: its boost follows engine speed, so a full-load curve describes it apart from heat and mass. A turbo's delay is a large part of how it drives and is missing.

### B. Transmission and drivetrain
```
Equivalent mass of the engine-side inertia at the wheels:  m_eq = I_e · (i_gear · i_final)² / R²
```
| Modification | Physical change | Simulator input | Needs |
|---|---|---|---|
| Clutch | Largest torque it can carry | `transmission.clutch_torque_capacity` | heat (KL-048) for abuse |
| Flywheel | Engine-side inertia. Most noticeable in 1st gear, because of the squared ratio | `engine.rotating_inertia` | none |
| Short shifter | Lever travel and effort | `transmission.shift_time_up/down` only if a source measured it | a driver effect, usually unknown |
| Gear sets, sequential, final drive | Wheel force against speed in each gear | `transmission.gear_ratios_1st_to_6th`, `ring_and_pinion`, `shift_time_*` | none |
| LSD | See section 3 | `transmission.lsd_*` | published breakaway torque, k or TBR |
| Driveshafts, stronger gearbox | Strength | `NEW:transmission.driveshaft_torque_limit`, `NEW:transmission.gearbox_torque_limit` | failure model; no effect on pace |

A **Torsen**-type unit is described by its torque bias ratio: TBR = (1 + k)/(1 − k), so k = (TBR − 1)/(TBR + 1). For a **plate** unit, k also depends on plate friction, plate count and radii, which makers rarely publish. The simulator's law and its limits are in `docs/research/differential.md`.

### C. Suspension
```
wheel rate k_w = k_spring · MR²       ride frequency f = (1/2π)·√(k_w / m_corner)       bar stiffness ∝ (D⁴ − d⁴)
```
| Modification | Simulator input | Needs |
|---|---|---|
| Lowering springs, coilovers | `suspension.spring_rate_front/rear`, ride height, bump-stop gap | motion ratio of each generation |
| Dampers | damper force-speed curve (`suspension.damper_fv_*`) | a published curve; click counts say nothing about force |
| Anti-roll bars | `suspension.arb_front_stiffness/rear` from bar and arm dimensions | arm length and motion ratio; a maker's "+35 %" is a claim relative to its own reference bar |
| Drop links | removes preload; no stiffness change | nothing to model |
| Bushes | `NEW:suspension.bush_compliance` | compliance model |
| Arms, top mounts, camber kits | toe acts; `suspension.static_camber_*` and `steering.caster_angle` are stored but have no effect yet | camber coefficients |
| Roll-centre and bump-steer parts, ball joints | `NEW:suspension.roll_centre_height`, `NEW:suspension.bump_steer` | suspension hard points of each generation |

Today lowering a car moves the centre of gravity and uses up bump travel, but the roll centre stays where it is, so the handling effect is incomplete (KL-060).

### D. Brakes
```
torque per wheel T_b = 2 · μ_pad · p_line · A_pistons · r_effective        temperature rise per stop ΔT ≈ ½·m·v²·share / (m_disc · c_p)
```
| Modification | Simulator input | Needs |
|---|---|---|
| Pads | `brakes.pad_friction_*` against temperature | torque from hardware, brake thermal model |
| Discs, big brake kits, calipers | `front_effective_radius`, piston area, disc heat capacity, unsprung mass | same, plus the unsprung model |
| Lines | pedal feel | nothing to model |
| Fluid, ducts | boiling point, cooling | brake thermal model |
| Master cylinder, bias valve | line pressure at each axle, `brakes.brake_bias_front_fraction` | torque from hardware |
| ABS | `brakes.abs_enabled`, `abs_target_slip_fraction` | the model is idealised (KL-056) |

**A bigger brake does not shorten one cold stop** if the original brakes can already lock the wheels: then the tyre sets the limit. Its real benefits are heat capacity, consistency and pedal effort. Today brake torque is one number per wheel, so nearly every item here waits for the "torque from hardware" and "brake temperature" models.

### E. Wheels and tyres
| Modification | Simulator input | Needs |
|---|---|---|
| Lighter wheel | `tyre.wheel_spin_inertia`, `tyre.wheel_mass` | mass distribution of the wheel is an assumption |
| Diameter | `tyre.radius_*`: gearing, ride height, inertia | none |
| Width | rim width decides which tyres fit | data on how the tyre reacts |
| Offset | `dimensions_mass.track_*`, `steering.scrub_radius` | none |
| Compound | `tyre.mu_*`, slip at peak, stiffness, load sensitivity | same-car test data for the ratio; absolute grip stays an estimate |
| Slicks, semi-slicks | as compound, plus working temperature | tyre temperature model |
| Wet tyres | `NEW:tyre.wet_grip` | wet surface |
| Pressure | `NEW:tyre.pressure` | pressure model |

A wheel's mass counts more than once in acceleration: m_eq = m + I/R².

### F. Chassis and weight
```
M' = M + Σm_k      r_cg' = (M·r_cg + Σ m_k·r_k)/M'      I' = I + (parallel-axis terms)
```
Weight reduction **acts today** and is the most honest category: it needs only a weighed mass and a position. Braces, seam welding and cages also change stiffness, which the rigid body cannot show. Until there is a compliance model they may only appear as mass, and the game has to say so.

### G. Aerodynamics
```
F_drag = ½·ρ·v²·CdA        F_down,axle = ½·ρ·v²·ClA_axle
```
Needed for each device: change in drag area and in downforce area **for each axle**, from the same test and car body. Drag acts today. Downforce is specified but **not applied** by the physics, and the two project documents use opposite signs (`docs/research/aerodynamics.md` counts lift as positive, PHYSICS_MODEL §7.7 counts downforce as positive): settle that before any number is entered. A splitter without a wing, or a wing without a splitter, moves the balance as speed rises. Roof up, roof down and hardtop are different cars to the air.

### H. Cooling
Cooling parts give no lap time until something overheats, and the simulator has nothing that can overheat. The whole category waits for an engine thermal model (coolant and oil as heat stores, heat input from engine power, heat rejection from airflow) and rules for what the ECU does when hot. Sump baffles need an oil-pressure model driven by cornering g.

---

## 5. Interactions

| Interaction | Today |
|---|---|
| More torque than the clutch can carry | **works:** the clutch slips; refused in Cup class, warning in open class |
| More torque against rear grip | **works:** wheelspin, differential behaviour |
| Final drive against engine curve and rev limit | **works** |
| Tyre grip against load transfer, roll and bump travel | **works** (stiffer springs and bars, bump stops) |
| Lower ride height against centre of gravity and bump travel | **works** |
| Lower ride height against camber, roll centre, bump steer | needs hard points |
| Lighter wheels: spin inertia | **works** |
| Bigger brakes or lighter wheels: unsprung mass | total mass only |
| Bigger brakes against wheel clearance | needs a compatibility rule (data in `UPGRADE_DEPENDENCIES.md`) |
| Aero balance against speed | not modelled (drag only) |
| Turbo against heat, knock, fuelling | not modelled |
| Boost or grip against gearbox, differential and driveshaft strength | not modelled |
| Wheel width against tyre width | needs a rim-width rule |

---

## 6. Order I recommend after the research is approved

1. **Mass changes** (category F, exhausts, batteries, seats, wheels): model exists, data is mostly weighed parts.
2. **Springs, bars, final drives, gear sets, clutches, differentials**: models exist, data is published for many parts.
3. **Engine curves.** Only two published curves were found, both BBR turbo kits for the ND (ENG-112 for the 160 PS engine, ENG-113 for the 1.5), and neither fits a car in the game yet: both bases are 184 PS cars. Everything else has peak figures only, so more dyno sheets are needed first.
4. **Vehicle files for the NA, NB and NC**, one at a time and each validated against published road tests. Parts for a generation come after its car.
5. **New models, each with tests before any part uses it:** brake torque from hardware and brake temperature; unsprung mass; engine temperature; downforce; camber.

Each step follows the project's rules: a decision record first, values with sources, tests, and the stock car bit-identical afterwards.

---

## 7. Every simulator parameter and the modifications that use it

"Acts today" refers to the ND cars.

<!-- generated:parameters -->
| Simulator parameter | Unit | Acts today | Modifications | Note |
|---|---|---|---|---|
| `NEW:aero.cooling_drag` | m^2 | no | AER-037, AER-038, AER-039, AER-040, AER-041, AER-043, COO-001, COO-002, COO-003, COO-004, COO-005, COO-006, COO-007, COO-008, COO-009, COO-010, COO-011, COO-022, COO-023, COO-024, COO-025, COO-026, COO-027, COO-028, COO-029, COO-030, COO-044, ENG-140, ENG-141, ENG-142, ENG-143, ENG-144, ENG-145 | No cooling flow |
| `NEW:aero.ride_height_sensitivity` | none | no | AER-001, AER-006, AER-025, AER-026, AER-027, AER-029, AER-030, AER-035, AER-036, AER-044, AER-045, AER-046, AER-047, AER-049, AER-050, AER-051, AER-052 | No ride-height effect on aero |
| `NEW:brakes.cooling_airflow` | kg/s | no | BRK-045, BRK-046, BRK-047, BRK-048, BRK-049, BRK-050 | No brake thermal model |
| `NEW:brakes.disc_thermal_capacity` | J/K | no | BRK-012, BRK-013, BRK-014, BRK-015, BRK-016, BRK-017, BRK-018, BRK-019, BRK-020, BRK-021, BRK-022, BRK-023, BRK-024, BRK-025, BRK-026, BRK-027, BRK-028 | No brake thermal model |
| `NEW:brakes.fluid_boiling_point` | K | no | BRK-021, BRK-040, BRK-041 | No brake thermal model |
| `NEW:brakes.line_compliance` | m^3/Pa | no | BRK-019, BRK-020, BRK-021, BRK-022, BRK-024, BRK-025, BRK-026, BRK-028, BRK-029, BRK-030, BRK-031, BRK-032, BRK-033, BRK-034, BRK-035, BRK-036, BRK-037, BRK-038, BRK-039 | Pedal feel not modelled |
| `NEW:brakes.pad_friction_vs_temperature` | none | no | BRK-001, BRK-002, BRK-003, BRK-004, BRK-005, BRK-006, BRK-007, BRK-008, BRK-009, BRK-010, BRK-011 | No brake thermal model (PM 7.15) |
| `NEW:chassis.torsional_stiffness` | N*m/deg | no | CHS-001, CHS-002, CHS-003, CHS-004, CHS-005, CHS-006, CHS-007, CHS-008, CHS-009, CHS-010, CHS-011, CHS-012, CHS-013, CHS-014, CHS-015, CHS-016, CHS-017, CHS-018, CHS-019, CHS-020, CHS-021, CHS-022, CHS-023, CHS-024, CHS-025, CHS-026, CHS-027, CHS-028, CHS-029, CHS-030, CHS-031, CHS-032, CHS-033, CHS-034, CHS-035, CHS-036, CHS-037, CHS-038, CHS-039, CHS-040, CHS-041, CHS-042, CHS-043, CHS-044, CHS-045, CHS-046, CHS-047, CHS-048, CHS-049, CHS-050, CHS-051, CHS-052 | Rigid body |
| `NEW:engine.boost_curve` | Pa | no | ENG-061, ENG-101, ENG-102, ENG-103, ENG-104, ENG-105, ENG-106, ENG-107, ENG-108, ENG-109, ENG-110, ENG-111, ENG-112, ENG-113, ENG-114, ENG-120, ENG-121, ENG-122, ENG-123, ENG-124, ENG-125, ENG-126, ENG-127, ENG-128, ENG-129, ENG-130, ENG-131, ENG-132, ENG-133, ENG-134, ENG-135, ENG-140, ENG-141, ENG-142, ENG-143, ENG-144, ENG-145, ENG-184, ENG-185, ENG-186, ENG-187, ENG-188, ENG-189 | Boost against speed and load; today a turbo is only a torque curve |
| `NEW:engine.coolant_temperature` | K | no | AER-037, AER-038, AER-039, AER-040, AER-041, AER-042, AER-043, COO-001, COO-002, COO-003, COO-004, COO-005, COO-006, COO-007, COO-008, COO-009, COO-010, COO-011, COO-012, COO-013, COO-014, COO-015, COO-016, COO-017, COO-018, COO-019, COO-020, COO-021, COO-048, COO-049, COO-050, COO-051, ENG-101, ENG-102, ENG-103, ENG-104, ENG-105, ENG-106, ENG-107, ENG-108, ENG-109, ENG-110, ENG-111, ENG-112, ENG-113, ENG-114, ENG-120, ENG-121, ENG-122, ENG-123, ENG-124, ENG-125, ENG-126, ENG-127, ENG-128, ENG-129, ENG-130, ENG-131, ENG-132, ENG-133, ENG-134, ENG-135 | No engine thermal model (PM 7.15) |
| `NEW:engine.fuel_flow_limit` | kg/s | no | ENG-114, ENG-132, ENG-133 | No fuelling model |
| `NEW:engine.knock_or_afr_limit` | none | no | COO-048, COO-049, COO-050, COO-051, ENG-101, ENG-102, ENG-103, ENG-104, ENG-105, ENG-106, ENG-107, ENG-108, ENG-109, ENG-110, ENG-111, ENG-112, ENG-113, ENG-114, ENG-120, ENG-121, ENG-122, ENG-123, ENG-124, ENG-125, ENG-126, ENG-127, ENG-128, ENG-129, ENG-130, ENG-131, ENG-132, ENG-133, ENG-134, ENG-135, ENG-140, ENG-141, ENG-142, ENG-143, ENG-144, ENG-145, ENG-150, ENG-151, ENG-152, ENG-153, ENG-154, ENG-155, ENG-156, ENG-157, ENG-158 | No combustion model |
| `NEW:engine.oil_pressure` | Pa | no | COO-022, COO-023, COO-024, COO-025, COO-026, COO-027, COO-028, COO-029, COO-030, COO-031, COO-032, COO-033, COO-034 | No oil system |
| `NEW:engine.oil_temperature` | K | no | COO-022, COO-023, COO-024, COO-025, COO-026, COO-027, COO-028, COO-029, COO-030, COO-034, ENG-101, ENG-102, ENG-103, ENG-104, ENG-105, ENG-106, ENG-107, ENG-108, ENG-109, ENG-110, ENG-111, ENG-112, ENG-113, ENG-114, ENG-120, ENG-121, ENG-122, ENG-123, ENG-124, ENG-125, ENG-126, ENG-127, ENG-128, ENG-129, ENG-130, ENG-131, ENG-132, ENG-133, ENG-134, ENG-135 | No engine thermal model (PM 7.15) |
| `NEW:engine.part_load_throttle_map` | none | no | ENG-017, ENG-018, ENG-019, ENG-020, ENG-021, ENG-023, ENG-024, ENG-025, ENG-180, ENG-181, ENG-182, ENG-183, ENG-189, ENG-197, ENG-198 | Part-load map is a simple ASSUMED map |
| `NEW:engine.reliability` | none | no | COO-001, COO-002, COO-003, COO-004, COO-005, COO-006, COO-007, COO-008, COO-009, COO-010, COO-011, COO-012, COO-013, COO-014, COO-015, COO-016, COO-017, COO-018, COO-019, COO-020, COO-021, COO-022, COO-023, COO-024, COO-025, COO-026, COO-027, COO-028, COO-029, COO-030, COO-031, COO-032, COO-033, COO-034, COO-035, COO-036, COO-037, COO-042, COO-043, COO-044, COO-045, COO-046, COO-047, COO-048, COO-049, COO-050, COO-051, ENG-038, ENG-042, ENG-043, ENG-044, ENG-045, ENG-101, ENG-102, ENG-103, ENG-104, ENG-105, ENG-106, ENG-107, ENG-108, ENG-109, ENG-110, ENG-111, ENG-112, ENG-113, ENG-114, ENG-120, ENG-121, ENG-122, ENG-123, ENG-124, ENG-125, ENG-126, ENG-127, ENG-128, ENG-129, ENG-130, ENG-131, ENG-132, ENG-133, ENG-134, ENG-135, ENG-150, ENG-151, ENG-152, ENG-153, ENG-154, ENG-155, ENG-156, ENG-157, ENG-158, ENG-160, ENG-161, ENG-162, ENG-163, ENG-164, ENG-165, ENG-170, ENG-171, ENG-172, ENG-190 | No wear or failure model |
| `NEW:engine.turbo_spool_time` | s | no | ENG-061, ENG-101, ENG-102, ENG-103, ENG-104, ENG-105, ENG-106, ENG-107, ENG-108, ENG-109, ENG-110, ENG-111, ENG-112, ENG-113, ENG-114 | No boost lag (KL-062) |
| `NEW:engine.volumetric_efficiency_curve` | none | no | ENG-001, ENG-002, ENG-003, ENG-004, ENG-005, ENG-006, ENG-007, ENG-008, ENG-009, ENG-014, ENG-015, ENG-016, ENG-017, ENG-018, ENG-019, ENG-021, ENG-022, ENG-023, ENG-024, ENG-025, ENG-026, ENG-027, ENG-028, ENG-029, ENG-030, ENG-031, ENG-032, ENG-033, ENG-034, ENG-035, ENG-036, ENG-037, ENG-038, ENG-039, ENG-040, ENG-041, ENG-046, ENG-047, ENG-048, ENG-049, ENG-050, ENG-051, ENG-052, ENG-053, ENG-054, ENG-055, ENG-056, ENG-057, ENG-058, ENG-059, ENG-060, ENG-061, ENG-062, ENG-063, ENG-064, ENG-065, ENG-066, ENG-067, ENG-068, ENG-069, ENG-070, ENG-071, ENG-072, ENG-073, ENG-074, ENG-075, ENG-076, ENG-077, ENG-078, ENG-079, ENG-080 | Air flow model; today only the full-load torque curve exists, so a cam or intake is a new torque curve |
| `NEW:mass_item` | kg | yes | AER-001, AER-002, AER-003, AER-004, AER-005, AER-007, AER-013, AER-014, AER-015, AER-017, AER-018, AER-019, AER-020, AER-021, AER-022, AER-023, AER-024, AER-026, AER-027, AER-029, AER-035, AER-036, AER-044, AER-045, AER-046, AER-047, CHS-001, CHS-002, CHS-003, CHS-004, CHS-005, CHS-006, CHS-007, CHS-008, CHS-009, CHS-010, CHS-011, CHS-012, CHS-013, CHS-014, CHS-015, CHS-016, CHS-017, CHS-018, CHS-019, CHS-020, CHS-021, CHS-022, CHS-023, CHS-024, CHS-025, CHS-026, CHS-027, CHS-028, CHS-030, CHS-031, CHS-033, CHS-035, CHS-036, CHS-037, CHS-038, CHS-039, CHS-040, CHS-041, CHS-042, CHS-043, CHS-044, CHS-045, CHS-046, CHS-047, CHS-048, CHS-049, CHS-050, CHS-051, CHS-052, CHS-053, CHS-054, CHS-055, CHS-056, CHS-057, CHS-058, CHS-059, CHS-060, CHS-061, CHS-062, CHS-063, CHS-064, CHS-065, CHS-066, CHS-067, CHS-068, CHS-069, CHS-070, CHS-071, CHS-072, CHS-073, CHS-074, CHS-075, CHS-076, CHS-077, CHS-078, CHS-079, CHS-080, COO-001, COO-002, COO-003, COO-004, COO-005, COO-006, COO-007, COO-008, COO-009, COO-010, COO-011, COO-012, COO-013, COO-014, COO-015, COO-016, COO-017, COO-022, COO-023, COO-024, COO-025, COO-026, COO-027, COO-028, COO-029, COO-030, COO-031, COO-032, COO-033, COO-034, COO-035, COO-036, COO-037, COO-042, COO-043, COO-044, COO-045, COO-046, COO-047, COO-048, COO-049, COO-050, COO-051, DRV-011, DRV-012, DRV-013, DRV-014, DRV-015, DRV-016, DRV-017, DRV-018, DRV-019, DRV-020, DRV-028, DRV-035, DRV-036, DRV-043, DRV-077, ENG-050, ENG-051, ENG-052, ENG-053, ENG-054, ENG-055, ENG-056, ENG-057, ENG-058, ENG-059, ENG-060, ENG-061, ENG-062, ENG-063, ENG-064, ENG-065, ENG-066, ENG-067, ENG-068, ENG-069, ENG-070, ENG-071, ENG-072, ENG-073, ENG-074, ENG-075, ENG-076, ENG-077, ENG-078, ENG-079, ENG-080, ENG-101, ENG-102, ENG-103, ENG-104, ENG-105, ENG-106, ENG-107, ENG-108, ENG-109, ENG-110, ENG-111, ENG-112, ENG-113, ENG-114, ENG-120, ENG-121, ENG-122, ENG-123, ENG-124, ENG-125, ENG-126, ENG-127, ENG-128, ENG-129, ENG-130, ENG-131, ENG-132, ENG-133, ENG-134, ENG-135, ENG-140, ENG-141, ENG-142, ENG-143, ENG-144, ENG-145, ENG-193, ENG-196 | Mass at a position: acts today through the garage's mass items (mass, CG, inertia) |
| `NEW:mass_item_unsprung` | kg | no | BRK-015, BRK-016, BRK-017, BRK-018, BRK-019, BRK-020, BRK-021, BRK-022, BRK-023, BRK-024, BRK-025, BRK-026, BRK-027, BRK-028, BRK-029, BRK-030, BRK-031, BRK-032, BRK-033, BRK-034, BRK-035, SUS-059, WHT-001, WHT-002, WHT-003, WHT-004, WHT-005, WHT-006, WHT-007, WHT-008, WHT-009, WHT-010, WHT-011, WHT-012, WHT-013, WHT-014, WHT-015, WHT-016, WHT-017, WHT-018, WHT-019, WHT-020, WHT-021, WHT-022, WHT-023, WHT-024, WHT-025, WHT-026, WHT-027, WHT-028, WHT-029, WHT-030, WHT-031, WHT-032, WHT-033, WHT-034, WHT-035, WHT-036, WHT-037, WHT-038, WHT-039, WHT-040, WHT-041, WHT-042, WHT-043, WHT-044, WHT-045, WHT-046, WHT-047, WHT-048, WHT-049, WHT-050, WHT-051, WHT-053, WHT-054, WHT-055, WHT-057, WHT-058, WHT-059, WHT-060, WHT-061, WHT-062, WHT-063, WHT-064 | As a mass item it acts on mass, CG and inertia; the wheels' own mass (ADR-323) does not take it yet |
| `NEW:none` | none | no | AER-031, AER-032, AER-033, COO-038, COO-039, COO-040, COO-041, DRV-076, ENG-010, ENG-011, ENG-012, ENG-013, SUS-047, SUS-048, SUS-049, SUS-050, SUS-051, SUS-076, SUS-077 | No effect the simulator should represent |
| `NEW:suspension.bump_steer` | deg/m | yes | SUS-078, SUS-079, SUS-081, SUS-082, SUS-083, SUS-084 | MX-5s: toe change in the movement tables (ADR-324), estimated. A part that changes it needs a table of its own |
| `NEW:suspension.bush_compliance` | N/m | no | CHS-029, CHS-030, CHS-031, CHS-032, CHS-033, CHS-034, SUS-052, SUS-053, SUS-054, SUS-055, SUS-056, SUS-057, SUS-058, SUS-059, SUS-062, SUS-069, SUS-070, SUS-072, SUS-073, SUS-078, SUS-083, SUS-084 | No bush compliance |
| `NEW:suspension.camber_gain` | deg/m | yes | SUS-001, SUS-002, SUS-003, SUS-004, SUS-005, SUS-006, SUS-007, SUS-008, SUS-009, SUS-010, SUS-015, SUS-016, SUS-017, SUS-018, SUS-019, SUS-020, SUS-021, SUS-022, SUS-023, SUS-024, SUS-025, SUS-026, SUS-027, SUS-028, SUS-029, SUS-030, SUS-031, SUS-079 | MX-5s: in the movement tables (ADR-324), from Mazda's manual. A part that changes it needs a table of its own |
| `NEW:suspension.friction` | N | no | SUS-052, SUS-053, SUS-054, SUS-055, SUS-056, SUS-057, SUS-058 | Not modelled |
| `NEW:suspension.ride_height_change` | m | yes | SUS-001, SUS-002, SUS-003, SUS-004, SUS-005, SUS-006, SUS-007, SUS-008, SUS-009, SUS-010, SUS-015, SUS-016, SUS-017, SUS-018, SUS-019, SUS-020, SUS-021, SUS-022, SUS-023, SUS-024, SUS-025, SUS-026, SUS-027, SUS-028, SUS-029, SUS-030, SUS-031, SUS-088, SUS-091 | Acts through the garage: CG, bump-stop gap and droop on every car, camber, toe, track and roll centre on the MX-5s (ADR-324); not the air (KL-060) |
| `NEW:suspension.roll_centre_height` | m | yes | SUS-001, SUS-002, SUS-003, SUS-004, SUS-005, SUS-006, SUS-007, SUS-008, SUS-009, SUS-010, SUS-015, SUS-016, SUS-017, SUS-018, SUS-019, SUS-020, SUS-021, SUS-022, SUS-023, SUS-024, SUS-025, SUS-026, SUS-027, SUS-028, SUS-029, SUS-030, SUS-031, SUS-061, SUS-079, SUS-080 | MX-5s: follows from the movement tables (ADR-324), estimated. Other parts of the suspension than the ND's need a table of their own |
| `NEW:transmission.clutch_temperature` | K | no | DRV-001, DRV-002, DRV-003, DRV-004, DRV-005, DRV-006, DRV-007, DRV-008, DRV-009, DRV-010 | No clutch heat (KL-048) |
| `NEW:transmission.differential_temperature` | K | no | COO-045, COO-046, COO-047 | No driveline thermal model |
| `NEW:transmission.driveshaft_torque_limit` | N*m | no | DRV-073, DRV-074, DRV-075 | No driveline strength |
| `NEW:transmission.gearbox_torque_limit` | N*m | no | DRV-027, DRV-028, DRV-029, DRV-030, DRV-031, DRV-032, DRV-034, ENG-112, ENG-113 | No driveline strength |
| `NEW:transmission.lsd_ramp_angles` | deg | no | DRV-056, DRV-058, DRV-059, DRV-061, DRV-065, DRV-066, DRV-067, DRV-068, DRV-069, DRV-070, DRV-071, DRV-072 | Must be turned into locking coefficients |
| `NEW:tyre.pressure` | Pa | no | WHT-027, WHT-028, WHT-029, WHT-030, WHT-031, WHT-032, WHT-033, WHT-034, WHT-035, WHT-036, WHT-037, WHT-038, WHT-039, WHT-040, WHT-041, WHT-042, WHT-043, WHT-044, WHT-045, WHT-046, WHT-047, WHT-048, WHT-049, WHT-050, WHT-051, WHT-057, WHT-059 | Pressure model planned (PM 7.14) |
| `NEW:tyre.temperature` | K | no | WHT-027, WHT-028, WHT-029, WHT-030, WHT-031, WHT-032, WHT-033, WHT-034, WHT-035, WHT-036, WHT-037, WHT-038, WHT-039, WHT-040, WHT-041, WHT-042, WHT-043, WHT-044, WHT-045, WHT-046, WHT-047, WHT-048, WHT-049, WHT-050, WHT-051, WHT-057, WHT-059 | No tyre thermal model |
| `NEW:tyre.wet_grip` | none | no | WHT-027, WHT-028, WHT-029, WHT-030, WHT-031, WHT-032, WHT-033, WHT-034, WHT-035, WHT-036, WHT-037, WHT-038, WHT-039, WHT-040, WHT-041, WHT-042, WHT-043, WHT-044, WHT-045, WHT-046, WHT-047, WHT-053, WHT-054, WHT-055, WHT-056 | No wet surface yet |
| `aero.drag_area_CdA` | m^2 | yes | AER-001, AER-002, AER-003, AER-004, AER-005, AER-006, AER-007, AER-008, AER-009, AER-010, AER-011, AER-012, AER-013, AER-014, AER-015, AER-016, AER-017, AER-018, AER-019, AER-020, AER-021, AER-022, AER-023, AER-024, AER-025, AER-026, AER-027, AER-028, AER-029, AER-030, AER-035, AER-036, AER-037, AER-038, AER-039, AER-040, AER-041, AER-042, AER-043, AER-044, AER-045, AER-046, AER-047, AER-048, AER-049, AER-050, AER-051, AER-052 |  |
| `aero.lift_area_ClA_front` | m^2 | no | AER-001, AER-002, AER-003, AER-004, AER-005, AER-006, AER-007, AER-008, AER-009, AER-010, AER-011, AER-012, AER-017, AER-018, AER-019, AER-025, AER-026, AER-027, AER-029, AER-030, AER-034, AER-035, AER-037, AER-038, AER-039, AER-040, AER-041, AER-042, AER-043, AER-044, AER-045, AER-046, AER-047, AER-048, AER-049, AER-050, AER-051, AER-052 | loaded into CarSpec but no force is applied: Vehicle.cs has drag only (PM 7.7, KL-046). Sign to settle first: aerodynamics.md counts lift positive, PM 7.7 counts downforce positive |
| `aero.lift_area_ClA_rear` | m^2 | no | AER-006, AER-013, AER-014, AER-015, AER-016, AER-017, AER-018, AER-019, AER-020, AER-021, AER-022, AER-023, AER-024, AER-025, AER-026, AER-027, AER-028, AER-029, AER-030, AER-034, AER-035, AER-044, AER-045, AER-046, AER-047, AER-048, AER-049, AER-050, AER-051, AER-052 | as the front: loaded, no force applied |
| `brakes.abs_enabled` | none | yes | BRK-052, BRK-053, BRK-054 |  |
| `brakes.abs_target_slip_fraction` | none | yes | BRK-052, BRK-053 |  |
| `brakes.brake_bias_front_fraction` | none | stored only | BRK-030, BRK-051, BRK-054 | kept in the database, not read by the physics |
| `brakes.brake_torque_hardware_rear_per_wheel` | N*m | yes | BRK-016, BRK-017, BRK-020, BRK-025, BRK-026, BRK-028, BRK-030, BRK-032, BRK-035, BRK-051 |  |
| `brakes.brake_torque_max_front_per_wheel` | N*m | yes | BRK-001, BRK-002, BRK-003, BRK-004, BRK-005, BRK-006, BRK-007, BRK-008, BRK-009, BRK-010, BRK-011, BRK-016, BRK-017, BRK-018, BRK-019, BRK-020, BRK-021, BRK-022, BRK-023, BRK-024, BRK-025, BRK-026, BRK-027, BRK-029, BRK-031, BRK-033, BRK-034, BRK-035 |  |
| `brakes.ebd_enabled` | none | yes | BRK-052, BRK-054 |  |
| `brakes.front_disc_diameter` | m | stored only | BRK-012, BRK-013, BRK-014, BRK-016, BRK-017, BRK-018, BRK-019, BRK-020, BRK-021, BRK-022, BRK-023, BRK-024, BRK-025, BRK-026, BRK-027 | kept in the database, not read by the physics |
| `brakes.front_disc_thickness` | m | stored only | BRK-012, BRK-014, BRK-015, BRK-017, BRK-019, BRK-021, BRK-022, BRK-024, BRK-027 | kept in the database, not read by the physics |
| `brakes.front_effective_radius` | m | stored only | BRK-016, BRK-017, BRK-018, BRK-019, BRK-020, BRK-021, BRK-022, BRK-023, BRK-024, BRK-025, BRK-026, BRK-027 | kept in the database, not read by the physics |
| `brakes.front_piston_diameters` | m | stored only | BRK-019, BRK-020, BRK-021, BRK-022, BRK-023, BRK-024, BRK-025, BRK-026, BRK-027, BRK-029, BRK-031, BRK-033, BRK-034, BRK-035 | kept in the database, not read by the physics |
| `brakes.handbrake_torque_max_per_wheel` | N*m | yes | BRK-020, BRK-025, BRK-026, BRK-030, BRK-032, BRK-035 |  |
| `brakes.max_line_pressure` | Pa | stored only | BRK-042, BRK-043, BRK-044, BRK-051 | kept in the database, not read by the physics |
| `brakes.pad_friction_front` | none | stored only | BRK-001, BRK-002, BRK-003, BRK-004, BRK-005, BRK-006, BRK-007, BRK-008, BRK-009, BRK-010, BRK-011, BRK-019, BRK-020, BRK-021, BRK-022, BRK-023, BRK-024, BRK-025, BRK-026, BRK-027, BRK-029, BRK-031, BRK-033, BRK-034, BRK-035 | kept in the database, not read by the physics |
| `brakes.pad_friction_rear` | none | stored only | BRK-007, BRK-020, BRK-021, BRK-025, BRK-026, BRK-028, BRK-030, BRK-032, BRK-035 | kept in the database, not read by the physics |
| `brakes.rear_disc_diameter` | in | stored only | BRK-016, BRK-017, BRK-028, BRK-032 | kept in the database, not read by the physics |
| `brakes.rear_effective_radius` | m | stored only | BRK-017, BRK-028, BRK-032 | kept in the database, not read by the physics |
| `brakes.rear_piston_diameter` | m | stored only | BRK-020, BRK-025, BRK-028, BRK-030, BRK-032, BRK-035 | kept in the database, not read by the physics |
| `dimensions_mass.anti_dive_anti_squat` | none | stored only | SUS-084 | a placeholder of 0 in the other cars' files, not read; on the MX-5s the movement tables give anti-dive and anti-squat (ADR-324) |
| `dimensions_mass.track_front_max` | m | yes | SUS-061, SUS-085, WHT-001, WHT-002, WHT-003, WHT-004, WHT-005, WHT-006, WHT-007, WHT-008, WHT-009, WHT-010, WHT-012, WHT-013, WHT-014, WHT-015, WHT-016, WHT-017, WHT-018, WHT-019, WHT-020, WHT-021, WHT-022, WHT-024, WHT-025, WHT-026 |  |
| `dimensions_mass.track_rear_max` | m | yes | WHT-001, WHT-002, WHT-003, WHT-004, WHT-005, WHT-006, WHT-007, WHT-008, WHT-009, WHT-010, WHT-012, WHT-013, WHT-014, WHT-015, WHT-016, WHT-017, WHT-018, WHT-019, WHT-020, WHT-021, WHT-022, WHT-024, WHT-025, WHT-026 |  |
| `engine.closed_throttle_c0` | N*m | yes | ENG-042, ENG-043, ENG-044, ENG-045 |  |
| `engine.compression_ratio` | none | stored only | ENG-046, ENG-047, ENG-048, ENG-049, ENG-150, ENG-151, ENG-152, ENG-153, ENG-154, ENG-155, ENG-156, ENG-157, ENG-158, ENG-193 | kept in the database, not read by the physics |
| `engine.displacement` | m^3 | stored only | ENG-150, ENG-151, ENG-193, ENG-195, ENG-196 | kept in the database, not read by the physics |
| `engine.rev_limit` | rpm | yes | ENG-025, ENG-035, ENG-038, ENG-040, ENG-041, ENG-042, ENG-043, ENG-044, ENG-045, ENG-107, ENG-109, ENG-112, ENG-113, ENG-114, ENG-128, ENG-132, ENG-160, ENG-161, ENG-162, ENG-163, ENG-164, ENG-165, ENG-170, ENG-180, ENG-181, ENG-182, ENG-183, ENG-184, ENG-185, ENG-186, ENG-187, ENG-188, ENG-189, ENG-190, ENG-191, ENG-192, ENG-197, ENG-198 |  |
| `engine.rotating_inertia` | kg*m^2 | yes | DRV-003, DRV-011, DRV-012, DRV-013, DRV-014, DRV-015, DRV-016, DRV-017, DRV-018, DRV-019, DRV-020, ENG-120, ENG-121, ENG-122, ENG-123, ENG-124, ENG-125, ENG-126, ENG-127, ENG-128, ENG-129, ENG-130, ENG-131, ENG-132, ENG-133, ENG-134, ENG-135, ENG-160, ENG-161, ENG-162, ENG-163, ENG-164, ENG-165, ENG-170, ENG-171, ENG-172, ENG-193, ENG-195 |  |
| `engine.stroke` | m | stored only | ENG-195 | kept in the database, not read by the physics |
| `engine.throttle_time_constant` | s | yes | ENG-021, ENG-022, ENG-023, ENG-024, ENG-025 |  |
| `engine.wot_torque_curve_4000_7500` | table[rpm, N*m] | yes | ENG-001, ENG-002, ENG-003, ENG-004, ENG-005, ENG-006, ENG-007, ENG-008, ENG-009, ENG-014, ENG-015, ENG-016, ENG-017, ENG-018, ENG-019, ENG-020, ENG-021, ENG-022, ENG-023, ENG-024, ENG-025, ENG-026, ENG-027, ENG-028, ENG-029, ENG-030, ENG-031, ENG-032, ENG-033, ENG-034, ENG-035, ENG-036, ENG-037, ENG-038, ENG-039, ENG-040, ENG-041, ENG-046, ENG-047, ENG-048, ENG-049, ENG-050, ENG-051, ENG-052, ENG-053, ENG-054, ENG-055, ENG-056, ENG-057, ENG-058, ENG-059, ENG-060, ENG-061, ENG-062, ENG-063, ENG-064, ENG-065, ENG-066, ENG-067, ENG-068, ENG-069, ENG-070, ENG-071, ENG-072, ENG-073, ENG-074, ENG-075, ENG-076, ENG-077, ENG-078, ENG-079, ENG-080, ENG-101, ENG-102, ENG-103, ENG-104, ENG-105, ENG-106, ENG-107, ENG-108, ENG-109, ENG-110, ENG-111, ENG-112, ENG-113, ENG-114, ENG-120, ENG-121, ENG-122, ENG-123, ENG-124, ENG-125, ENG-126, ENG-127, ENG-128, ENG-129, ENG-130, ENG-131, ENG-132, ENG-133, ENG-134, ENG-135, ENG-140, ENG-141, ENG-142, ENG-143, ENG-144, ENG-145, ENG-150, ENG-151, ENG-152, ENG-153, ENG-154, ENG-155, ENG-156, ENG-157, ENG-158, ENG-180, ENG-181, ENG-182, ENG-183, ENG-184, ENG-185, ENG-186, ENG-187, ENG-188, ENG-189, ENG-190, ENG-191, ENG-192, ENG-193, ENG-194, ENG-195, ENG-196, ENG-197, ENG-198 |  |
| `engine.wot_torque_curve_below_4000` | table[rpm, N*m] | yes | ENG-001, ENG-002, ENG-003, ENG-004, ENG-005, ENG-006, ENG-007, ENG-008, ENG-009, ENG-014, ENG-015, ENG-016, ENG-017, ENG-018, ENG-019, ENG-021, ENG-022, ENG-023, ENG-024, ENG-025, ENG-026, ENG-027, ENG-028, ENG-029, ENG-030, ENG-031, ENG-032, ENG-033, ENG-034, ENG-035, ENG-036, ENG-037, ENG-038, ENG-039, ENG-040, ENG-041, ENG-046, ENG-047, ENG-048, ENG-049, ENG-050, ENG-051, ENG-052, ENG-053, ENG-054, ENG-055, ENG-056, ENG-057, ENG-058, ENG-059, ENG-060, ENG-061, ENG-062, ENG-063, ENG-064, ENG-065, ENG-066, ENG-067, ENG-068, ENG-069, ENG-070, ENG-071, ENG-072, ENG-073, ENG-074, ENG-075, ENG-076, ENG-077, ENG-078, ENG-079, ENG-080, ENG-101, ENG-102, ENG-103, ENG-104, ENG-105, ENG-106, ENG-107, ENG-108, ENG-109, ENG-110, ENG-111, ENG-112, ENG-113, ENG-114, ENG-120, ENG-121, ENG-122, ENG-123, ENG-124, ENG-125, ENG-126, ENG-127, ENG-128, ENG-129, ENG-130, ENG-131, ENG-132, ENG-133, ENG-134, ENG-135, ENG-180, ENG-181, ENG-182, ENG-183, ENG-193, ENG-194, ENG-195, ENG-196, ENG-197, ENG-198 |  |
| `steering.caster_angle` | deg | yes | SUS-068, SUS-073, SUS-074, SUS-075, SUS-086, SUS-087, SUS-089 | leans the wheels as they steer (ADR-324); trail acts through steering.mechanical_trail |
| `steering.max_wheel_angle_inner` | deg | yes | SUS-061, SUS-079 |  |
| `steering.mechanical_trail` | m | yes | SUS-073, SUS-074, SUS-075, SUS-086, SUS-087, SUS-089 |  |
| `steering.scrub_radius` | m | yes | WHT-001, WHT-002, WHT-003, WHT-004, WHT-005, WHT-006, WHT-007, WHT-008, WHT-009, WHT-010, WHT-012, WHT-013, WHT-014, WHT-015, WHT-016, WHT-017, WHT-018, WHT-019, WHT-020, WHT-021, WHT-022, WHT-024, WHT-025, WHT-026 |  |
| `suspension.arb_front_stiffness` | N*m/rad | yes | SUS-032, SUS-033, SUS-034, SUS-036, SUS-037, SUS-038, SUS-040, SUS-041, SUS-042, SUS-043, SUS-044, SUS-045, SUS-088, SUS-089, SUS-090, SUS-091 |  |
| `suspension.arb_rear_stiffness` | N*m/rad | yes | SUS-032, SUS-033, SUS-035, SUS-036, SUS-039, SUS-040, SUS-041, SUS-042, SUS-043, SUS-044, SUS-045, SUS-046, SUS-089, SUS-090, SUS-091 |  |
| `suspension.bump_stop_gap_from_static` | m | yes | SUS-001, SUS-002, SUS-003, SUS-004, SUS-005, SUS-006, SUS-007, SUS-008, SUS-009, SUS-010, SUS-015, SUS-016, SUS-017, SUS-018, SUS-019, SUS-020, SUS-021, SUS-022, SUS-023, SUS-024, SUS-025, SUS-026, SUS-027, SUS-028, SUS-029, SUS-030, SUS-031, SUS-063, SUS-064, SUS-065, SUS-066, SUS-067 |  |
| `suspension.damper_fv_front_typical` | table[m/s, N] | yes | SUS-011, SUS-012, SUS-013, SUS-014, SUS-015, SUS-016, SUS-017, SUS-018, SUS-019, SUS-020, SUS-021, SUS-022, SUS-023, SUS-024, SUS-025, SUS-026, SUS-027, SUS-028, SUS-029, SUS-030, SUS-031, SUS-089, SUS-090, SUS-091 | acts when a damper setting is chosen in the garage; the stock car uses the linear damping ratios |
| `suspension.damper_fv_rear_typical` | table[m/s, N] | yes | SUS-011, SUS-012, SUS-013, SUS-014, SUS-015, SUS-016, SUS-017, SUS-018, SUS-019, SUS-020, SUS-021, SUS-022, SUS-023, SUS-024, SUS-025, SUS-026, SUS-027, SUS-028, SUS-029, SUS-030, SUS-031, SUS-089, SUS-090, SUS-091 | acts when a damper setting is chosen in the garage; the stock car uses the linear damping ratios |
| `suspension.damping_ratio_rebound_front` | none | yes | SUS-011, SUS-012, SUS-013, SUS-014 |  |
| `suspension.damping_ratio_rebound_rear` | none | yes | SUS-011, SUS-012, SUS-013, SUS-014 |  |
| `suspension.motion_ratio_front` | none | yes | WHT-001, WHT-002, WHT-003, WHT-004, WHT-005, WHT-006, WHT-007, WHT-008, WHT-009, WHT-010, WHT-012, WHT-013, WHT-014, WHT-015, WHT-016, WHT-017, WHT-018, WHT-019, WHT-020, WHT-021, WHT-022, WHT-024, WHT-025, WHT-026 |  |
| `suspension.spring_rate_front` | lbf/in | yes | SUS-001, SUS-002, SUS-003, SUS-004, SUS-005, SUS-006, SUS-007, SUS-008, SUS-009, SUS-010, SUS-015, SUS-016, SUS-017, SUS-018, SUS-019, SUS-020, SUS-021, SUS-022, SUS-023, SUS-024, SUS-025, SUS-026, SUS-027, SUS-028, SUS-029, SUS-030, SUS-031, SUS-089, SUS-090, SUS-091 |  |
| `suspension.spring_rate_rear` | lbf/in | yes | SUS-001, SUS-002, SUS-003, SUS-004, SUS-005, SUS-006, SUS-007, SUS-008, SUS-009, SUS-010, SUS-015, SUS-016, SUS-017, SUS-018, SUS-019, SUS-020, SUS-021, SUS-022, SUS-023, SUS-024, SUS-025, SUS-026, SUS-027, SUS-028, SUS-029, SUS-030, SUS-031, SUS-089, SUS-090, SUS-091 |  |
| `suspension.static_camber_front` | deg | yes | SUS-057, SUS-059, SUS-061, SUS-068, SUS-069, SUS-070, SUS-071, SUS-072, SUS-073, SUS-075, SUS-080, SUS-085, SUS-086, SUS-087, SUS-088, SUS-089 | MX-5s since ADR-324 |
| `suspension.static_camber_rear` | deg | yes | SUS-060, SUS-062, SUS-068, SUS-073, SUS-086, SUS-087, SUS-088, SUS-089 | MX-5s since ADR-324 |
| `suspension.static_toe_front_rear` | deg | stored only | SUS-078, SUS-083, SUS-086, SUS-087, SUS-089 | kept in the database, not read by the physics |
| `suspension.toe_baseline_cup_front` | mm | stored only | SUS-088 | the toe setting acts through the garage setup file, not this key |
| `suspension.toe_baseline_cup_rear` | mm | stored only | SUS-088 | as the front |
| `transmission.clutch_torque_capacity` | N*m | yes | DRV-001, DRV-002, DRV-003, DRV-004, DRV-005, DRV-006, DRV-007, DRV-008, DRV-009, DRV-010, DRV-028, DRV-031, ENG-109, ENG-110 |  |
| `transmission.driveline_inertias` | kg*m^2 | stored only | DRV-077 | kept in the database, not read by the physics |
| `transmission.efficiency_per_gear_mesh` | none | yes | DRV-035, DRV-036 |  |
| `transmission.gear_ratios_1st_to_6th` | none | yes | DRV-028, DRV-031, DRV-033, DRV-034, DRV-035, DRV-036, DRV-037, DRV-038, DRV-039, DRV-040 |  |
| `transmission.lsd_locking_coefficient_accel` | none | yes | DRV-051, DRV-052, DRV-053, DRV-054, DRV-055, DRV-056, DRV-057, DRV-058, DRV-059, DRV-060, DRV-061, DRV-062, DRV-063, DRV-064, DRV-065, DRV-066, DRV-067, DRV-068, DRV-069, DRV-070, DRV-071, DRV-072 |  |
| `transmission.lsd_locking_coefficient_decel` | none | yes | DRV-051, DRV-052, DRV-053, DRV-054, DRV-055, DRV-056, DRV-057, DRV-058, DRV-059, DRV-060, DRV-061, DRV-062, DRV-063, DRV-064, DRV-065, DRV-066, DRV-067, DRV-068, DRV-069, DRV-070, DRV-071, DRV-072 |  |
| `transmission.lsd_preload` | N*m | yes | DRV-050, DRV-051, DRV-052, DRV-053, DRV-054, DRV-055, DRV-056, DRV-057, DRV-058, DRV-059, DRV-060, DRV-061, DRV-062, DRV-063, DRV-064, DRV-065, DRV-066, DRV-067, DRV-068, DRV-069, DRV-070, DRV-071, DRV-072 |  |
| `transmission.ring_and_pinion` | none | yes | DRV-031, DRV-037, DRV-038, DRV-039, DRV-040, DRV-041, DRV-042, DRV-043, DRV-044, DRV-045, DRV-046, DRV-047, DRV-048, DRV-049 |  |
| `transmission.shift_time_down` | s | yes | DRV-021, DRV-022, DRV-023, DRV-024, DRV-025, DRV-026, DRV-035, DRV-036, DRV-037 |  |
| `transmission.shift_time_up` | s | yes | DRV-021, DRV-022, DRV-023, DRV-024, DRV-025, DRV-026, DRV-034, DRV-035, DRV-036, DRV-037 |  |
| `tyre.cornering_stiffness_y_normalised` | 1/rad | yes | WHT-015, WHT-016, WHT-017, WHT-018, WHT-019, WHT-027, WHT-028, WHT-029, WHT-030, WHT-031, WHT-032, WHT-033, WHT-034, WHT-035, WHT-036, WHT-037, WHT-038, WHT-039, WHT-040, WHT-041, WHT-042, WHT-043, WHT-044, WHT-045, WHT-046, WHT-047, WHT-048, WHT-049, WHT-050, WHT-051, WHT-057, WHT-058, WHT-059, WHT-060, WHT-061, WHT-062, WHT-063, WHT-064 |  |
| `tyre.load_max` | N | stored only | WHT-023, WHT-027, WHT-028, WHT-029, WHT-030, WHT-031, WHT-032, WHT-033, WHT-034, WHT-035, WHT-036, WHT-037, WHT-038, WHT-039, WHT-040, WHT-041, WHT-042, WHT-043, WHT-044, WHT-045, WHT-046, WHT-047, WHT-048, WHT-049, WHT-050, WHT-051, WHT-053, WHT-054, WHT-055, WHT-057, WHT-058, WHT-059, WHT-060, WHT-061, WHT-062, WHT-063, WHT-064 | kept for reference; the model uses tyre.load_clamp_model |
| `tyre.mu_load_sensitivity_y` | none | yes | WHT-027, WHT-028, WHT-029, WHT-030, WHT-031, WHT-032, WHT-033, WHT-034, WHT-035, WHT-036, WHT-037, WHT-038, WHT-039, WHT-040, WHT-041, WHT-042, WHT-043, WHT-044, WHT-045, WHT-046, WHT-047, WHT-048, WHT-049, WHT-050, WHT-051, WHT-057, WHT-059, WHT-060, WHT-061, WHT-062, WHT-063, WHT-064 |  |
| `tyre.mu_x_peak_nominal` | none | yes | WHT-027, WHT-028, WHT-029, WHT-030, WHT-031, WHT-032, WHT-033, WHT-034, WHT-035, WHT-036, WHT-037, WHT-038, WHT-039, WHT-040, WHT-041, WHT-042, WHT-043, WHT-044, WHT-045, WHT-046, WHT-047, WHT-048, WHT-049, WHT-050, WHT-051, WHT-057, WHT-059 |  |
| `tyre.mu_y_peak_nominal` | none | yes | WHT-027, WHT-028, WHT-029, WHT-030, WHT-031, WHT-032, WHT-033, WHT-034, WHT-035, WHT-036, WHT-037, WHT-038, WHT-039, WHT-040, WHT-041, WHT-042, WHT-043, WHT-044, WHT-045, WHT-046, WHT-047, WHT-048, WHT-049, WHT-050, WHT-051, WHT-052, WHT-057, WHT-059 |  |
| `tyre.radius_effective_rolling` | m | yes | WHT-020, WHT-021, WHT-022, WHT-023, WHT-027, WHT-028, WHT-029, WHT-030, WHT-031, WHT-032, WHT-033, WHT-034, WHT-035, WHT-036, WHT-037, WHT-038, WHT-039, WHT-040, WHT-041, WHT-042, WHT-043, WHT-044, WHT-045, WHT-046, WHT-047, WHT-048, WHT-049, WHT-050, WHT-051, WHT-053, WHT-054, WHT-055, WHT-057, WHT-058, WHT-059, WHT-060, WHT-061, WHT-062, WHT-063, WHT-064 |  |
| `tyre.radius_unloaded` | m | yes | WHT-020, WHT-021, WHT-022, WHT-023, WHT-027, WHT-028, WHT-029, WHT-030, WHT-031, WHT-032, WHT-033, WHT-034, WHT-035, WHT-036, WHT-037, WHT-038, WHT-039, WHT-040, WHT-041, WHT-042, WHT-043, WHT-044, WHT-045, WHT-046, WHT-047, WHT-048, WHT-049, WHT-050, WHT-051, WHT-052, WHT-053, WHT-054, WHT-055, WHT-056, WHT-057, WHT-058, WHT-059, WHT-060, WHT-061, WHT-062, WHT-063, WHT-064 |  |
| `tyre.relaxation_length_lat` | m | yes | WHT-057, WHT-059 |  |
| `tyre.slip_angle_at_peak` | rad | yes | WHT-057 |  |
| `tyre.vertical_stiffness` | N/m | yes | WHT-058 | springy tyres (ADR-323) |
| `tyre.wheel_mass` | kg | no | WHT-001, WHT-002, WHT-003, WHT-004, WHT-005, WHT-006, WHT-007, WHT-008, WHT-009, WHT-010, WHT-011, WHT-012, WHT-013, WHT-014, WHT-015, WHT-016, WHT-017, WHT-018, WHT-019, WHT-020, WHT-021, WHT-022, WHT-023, WHT-024, WHT-026 | recorded only (KL-057); its spin inertia acts |
| `tyre.wheel_spin_inertia` | kg*m^2 | yes | BRK-015, BRK-019, BRK-021, BRK-022, BRK-024, WHT-001, WHT-002, WHT-003, WHT-004, WHT-005, WHT-006, WHT-007, WHT-008, WHT-009, WHT-010, WHT-011, WHT-012, WHT-013, WHT-014, WHT-015, WHT-016, WHT-017, WHT-018, WHT-019, WHT-020, WHT-021, WHT-022, WHT-023, WHT-024, WHT-026, WHT-027, WHT-028, WHT-029, WHT-030, WHT-031, WHT-032, WHT-033, WHT-034, WHT-035, WHT-036, WHT-037, WHT-038, WHT-039, WHT-040, WHT-041, WHT-042, WHT-043, WHT-044, WHT-045, WHT-046, WHT-047, WHT-048, WHT-049, WHT-050, WHT-051, WHT-053, WHT-054, WHT-055, WHT-057, WHT-058, WHT-059, WHT-060, WHT-061, WHT-062, WHT-063, WHT-064 |  |
| `tyre.width` | m | yes | WHT-023, WHT-027, WHT-028, WHT-029, WHT-030, WHT-031, WHT-032, WHT-033, WHT-034, WHT-035, WHT-036, WHT-037, WHT-038, WHT-039, WHT-040, WHT-041, WHT-042, WHT-043, WHT-044, WHT-045, WHT-046, WHT-047, WHT-048, WHT-049, WHT-050, WHT-051, WHT-053, WHT-054, WHT-055, WHT-057, WHT-058, WHT-059, WHT-060, WHT-061, WHT-062, WHT-063, WHT-064 |  |
| `tyres_wheels.rim_width` | in | stored only | WHT-001, WHT-002, WHT-003, WHT-004, WHT-005, WHT-006, WHT-007, WHT-008, WHT-009, WHT-010, WHT-012, WHT-013, WHT-014, WHT-015, WHT-016, WHT-017, WHT-018, WHT-019, WHT-020, WHT-021, WHT-022, WHT-024, WHT-026 | kept in the database, not read by the physics |
| `tyres_wheels.wheel_offset` | m | stored only | WHT-001, WHT-002, WHT-003, WHT-004, WHT-005, WHT-006, WHT-007, WHT-008, WHT-009, WHT-010, WHT-012, WHT-013, WHT-014, WHT-015, WHT-016, WHT-017, WHT-018, WHT-019, WHT-020, WHT-021, WHT-022, WHT-024, WHT-025, WHT-026 | kept in the database, not read by the physics |
<!-- /generated:parameters -->
