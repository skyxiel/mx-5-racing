---
type: vehicle-dossier
vehicle: "Toyota GR Cup GR86 race car (2024 brochure specification)"
discipline: "Circuit / one-make cup"
status: research-baseline
source_year: "2024 brochure specification; do not mix with later updates or road GR86."
tags: [simulator, vehicle, research]
---

# Toyota GR Cup GR86 race car (2024 brochure specification)

> **Purpose:** Engineering research dossier for the driving simulator. This is not a claim that every field is fully known. Unknown values must remain unknown until sourced or measured.

## 1. Identity and role

A useful second one-make circuit car. It is still front-engine/rear-drive and naturally aspirated, but larger/heavier and more powerful than the MX-5 Cup, with a different suspension layout and more electronic assistance.

- **Discipline:** Circuit / one-make cup
- **Specification boundary:** 2024 brochure specification; do not mix with later updates or road GR86.
- **Implementation status:** Research baseline only; not yet validated in the game.
- **Primary principle:** Reproduce the selected real-world configuration, not a vague class stereotype.

## 2. Published technical baseline

| Parameter | Published value | Evidence / confidence |
|---|---|---|
| Engine | 2.4 L FA24 horizontally opposed four-cylinder | 2024 Toyota GR Cup brochure |
| Output | 228 hp at 7,000 rpm | 2024 Toyota GR Cup brochure |
| Torque | 184 lb-ft at 4,550 rpm | 2024 Toyota GR Cup brochure |
| Mass | 1,225 kg / 2,700 lb | 2024 Toyota GR Cup brochure |
| Suspension | MacPherson strut front; multi-link rear; JRi dual-adjustable dampers with external reservoirs | 2024 Toyota GR Cup brochure |
| Transmission | SADEV six-speed sequential | 2024 Toyota GR Cup brochure |
| Differential | Torsen limited-slip differential | 2024 Toyota GR Cup brochure |
| Brakes | Alcon four-piston front / two-piston rear; 332 x 32 mm front and 280 x 32 mm rear floating discs | 2024 Toyota GR Cup brochure |
| Tyres | Continental 245/620R18 slicks | 2024 Toyota GR Cup brochure |
| Aero | Carbon/composite front splitter and carbon-fibre rear wing | 2024 Toyota GR Cup brochure |

## 3. Vehicle physics implementation

Model as a dedicated race conversion, not a road GR86 with a livery. The 2.4 L boxer engine requires its own torque curve and inertia. The Torsen is torque-biasing and should not be implemented as a fully locked spool or as a generic clutch-pack LSD. Include race slick thermal behaviour and the specified front/rear brake hardware. The brochure lists traction control and motorsport ABS; implement their intervention as separate systems with configurable thresholds, not as extra tyre grip.

### Required subsystem model
- Rigid body: mass, centre of gravity, full inertia tensor, coordinate/sign conventions.
- Four independent wheel states: angular velocity, effective radius, vertical load and contact state.
- Tyres: load sensitivity, slip angle, slip ratio, combined slip, aligning torque, relaxation, pressure, temperature and wear.
- Suspension: kinematics, spring/damper curves, bump stops, anti-roll bars, unsprung mass and travel limits.
- Drivetrain: engine map, rotational inertia, clutch, gear ratios, final drive, differential and losses.
- Brakes: hydraulic pressure, torque, thermal state, front/rear balance and wheel lock.
- Aero: drag and lift/downforce as functions of speed, ride height and configuration where relevant.
- Surface: geometry, friction, roughness, banking, elevation and wetness.

Do not use arbitrary grip multipliers to make this vehicle feel correct. Calibrate the tyre model and hardware parameters, then validate the resulting behaviour.

## 4. Expected driving character

Compared with the MX-5 Cup, expect greater mass, power and tyre capability. The front MacPherson geometry and rear multi-link geometry need separate kinematic curves. Its slicks and ABS/TC change braking and traction limits; ensure the driver can feel control intervention through wheel torque/brake pressure and telemetry.

The handling notes above are hypotheses to test, not permission to hard-code understeer, oversteer or a scripted driving style.

## 5. Setup and modification model

Damper bump/rebound, ride height, springs/anti-roll bars where permitted, alignment, tyre pressures, brake bias if adjustable, and permitted electronic ABS/traction-control maps. Do not expose arbitrary LSD ramp settings for a Torsen unless the actual unit supports them.

Every setup control must include:
- Name, unit, installed component, current value, valid minimum/maximum and step size.
- Whether it is a driver adjustment, workshop adjustment, or component replacement.
- A plain-language explanation of the physical effect and likely trade-offs.
- Compatibility rules and a record of the source for its allowed range.

## 6. Telemetry channels

Add ABS state, TC state, per-wheel brake pressure and intervention torque to the standard telemetry set. Record slick carcass/tread temperatures and pressure.

All telemetry must be timestamped against the fixed physics timestep. Keep raw values and derived values separate. Document sign conventions and units.

## 7. Validation plan

Compare ABS-on/off braking only where the vehicle configuration allows it; Torsen inside-wheel traction test; slick warm-up and degradation; high-speed aero balance; suspension kerb response; repeated-lap thermal stability.

For every test, store: test ID, theory, vehicle configuration hash, track/surface version, inputs, expected result, actual result, graph, error, interpretation, pass/fail and limitations. Never mark this vehicle physics-validated because it merely drives or looks plausible.

## 8. Unknowns and research backlog

Corner weights, CG/inertia, full gear/final-drive ratios, Torsen torque-bias ratio, spring rates, damper curves, alignment range, aero maps, engine torque curve and tyre force data.

Create a parameter-register row for each missing value:
`parameter | value | unit | source | source date | confidence | method | notes`.
Use confidence labels:
- **A — verified:** official technical document for this exact variant/year.
- **B — credible:** manufacturer/team/series source, but incomplete or year ambiguity remains.
- **C — estimated:** derived from credible secondary information; must be labelled as an estimate.
- **U — unknown:** do not silently fill it.

## 9. Game implementation requirements

1. Store this car as data/configuration, not a separate physics code path.
2. Share common physics systems with all other cars.
3. Use vehicle-specific engine, mass, geometry, tyre, suspension, brake, aero and drivetrain parameters.
4. Support save/load/duplicate/compare for setups.
5. Store time-trial records against car version, setup hash, track version, weather, sim build and physics parameter version.
6. Keep a stock/reference configuration immutable.
7. Expose debug telemetry and repeatable engineering tests.
8. Keep all values in SI internally; convert only at the UI boundary.

## 10. Sources

- https://s44460.pcdn.co/wp-content/themes/fs-theme/assets/images/2024_GR_Cup_Brochure.pdf

## 11. Research cautions

- A road-going model and a race-prepared version are not interchangeable.
- Championship Balance of Performance, event rules and year updates can change power, mass and permitted components.
- A public spec sheet rarely contains enough information to recreate suspension kinematics, tyre forces or aero maps.
- Do not copy missing data from another generation or trim without recording that it is an approximation.
