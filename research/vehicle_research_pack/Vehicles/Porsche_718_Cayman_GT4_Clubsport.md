---
type: vehicle-dossier
vehicle: "Porsche 718 Cayman GT4 Clubsport (Type 982)"
discipline: "Circuit / GT4-style club racing"
status: research-baseline
source_year: "Use the 3.8-litre, 425 hp Clubsport specification described by Porsche; distinguish it from GT4 RS Clubsport and road GT4."
tags: [simulator, vehicle, research]
---

# Porsche 718 Cayman GT4 Clubsport (Type 982)

> **Purpose:** Engineering research dossier for the driving simulator. This is not a claim that every field is fully known. Unknown values must remain unknown until sourced or measured.

## 1. Identity and role

A mid-engine, rear-wheel-drive customer race car. It is an important contrast to the front-engine MX-5 and GR86 because the powertrain sits ahead of the rear axle and changes yaw inertia, axle loading and transient response.

- **Discipline:** Circuit / GT4-style club racing
- **Specification boundary:** Use the 3.8-litre, 425 hp Clubsport specification described by Porsche; distinguish it from GT4 RS Clubsport and road GT4.
- **Implementation status:** Research baseline only; not yet validated in the game.
- **Primary principle:** Reproduce the selected real-world configuration, not a vague class stereotype.

## 2. Published technical baseline

| Parameter | Published value | Evidence / confidence |
|---|---|---|
| Engine | 3.8 L naturally aspirated six-cylinder boxer, mid-mounted | Porsche Motorsport |
| Power | 425 hp / 313 kW at 7,500 rpm | Porsche Motorsport |
| Torque | 425 Nm at 6,600 rpm | Porsche technical description |
| Maximum rpm | 7,800 rpm | Porsche technical description |
| Transmission | Six-speed PDK dual-clutch, rear-wheel drive | Porsche Motorsport |
| Mass | 1,320 kg | Porsche Motorsport page |
| Lubrication | Integrated dry-sump lubrication | Porsche technical description |
| Cooling | Race-optimised water cooling and engine/gearbox thermal management | Porsche technical description |

## 3. Vehicle physics implementation

Use a mid-engine mass distribution and independently measured inertia; do not reuse MX-5 values. PDK requires two clutch states, preselection, torque interruption/overlap logic and gearshift heat/limits rather than a manual sequential shift model. Dry-sump oiling and thermal systems can initially be represented by temperature states and limits, then refined. Porsche's public page does not provide every suspension, brake or tyre parameter; leave those fields unresolved until a correct year-specific technical sheet is obtained.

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

The mid-engine layout should produce a different yaw response from front-engine cars. Do not encode a simplistic claim that it is always oversteery: response depends on tyre state, alignment, differential, aero, load transfer and driver inputs. The simulation should reveal its balance through measured inertia and axle loads.

The handling notes above are hypotheses to test, not permission to hard-code understeer, oversteer or a scripted driving style.

## 5. Setup and modification model

Model verified suspension and brake adjustments only after obtaining the correct technical manual. Candidate setup controls include ride height, spring/damper, anti-roll bars, alignment, tyre pressure, brake bias and PDK shift strategy if exposed to the driver.

Every setup control must include:
- Name, unit, installed component, current value, valid minimum/maximum and step size.
- Whether it is a driver adjustment, workshop adjustment, or component replacement.
- A plain-language explanation of the physical effect and likely trade-offs.
- Compatibility rules and a record of the source for its allowed range.

## 6. Telemetry channels

Include clutch temperatures/slip, gear preselection, shift request/actual shift time, engine and gearbox oil temperatures, and mid-engine-specific axle load distribution.

All telemetry must be timestamped against the fixed physics timestep. Keep raw values and derived values separate. Document sign conventions and units.

## 7. Validation plan

Mid-engine yaw inertia validation; PDK upshift/downshift torque trace; brake stability; constant-radius balance; high-speed aero sensitivity; thermal consistency across repeated laps.

For every test, store: test ID, theory, vehicle configuration hash, track/surface version, inputs, expected result, actual result, graph, error, interpretation, pass/fail and limitations. Never mark this vehicle physics-validated because it merely drives or looks plausible.

## 8. Unknowns and research backlog

Exact suspension geometry/rates, brake sizes/calipers, tyre sizes/compound, aero coefficients, gear ratios, final drive, differential type/settings, CG and inertia tensor.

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

- https://racing.porsche.com/en-GB/cars/718-cayman-gt4-clubsport
- https://newsroom.porsche.com/en_CA/products/motorsports/porsche-world-premiere-new-718-cayman-gt4-clubsport-20068.html

## 11. Research cautions

- A road-going model and a race-prepared version are not interchangeable.
- Championship Balance of Performance, event rules and year updates can change power, mass and permitted components.
- A public spec sheet rarely contains enough information to recreate suspension kinematics, tyre forces or aero maps.
- Do not copy missing data from another generation or trim without recording that it is an approximation.
