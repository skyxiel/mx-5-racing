---
type: vehicle-dossier
vehicle: "Toyota GR86 Drift Car '24 (Team TOYO TIRES / D1GP reference)"
discipline: "Professional drift"
status: research-baseline
source_year: "The cited Gran Turismo page describes a 2024 D1GP drift car; this is a game database reference, not a full manufacturer homologation sheet."
tags: [simulator, vehicle, research]
---

# Toyota GR86 Drift Car '24 (Team TOYO TIRES / D1GP reference)

> **Purpose:** Engineering research dossier for the driving simulator. This is not a claim that every field is fully known. Unknown values must remain unknown until sourced or measured.

## 1. Identity and role

A purpose-built GR86-bodied drift car with a heavily modified Toyota 2JZ-based engine. It demonstrates how a modern coupe shell can be transformed into a high-power competition drift vehicle.

- **Discipline:** Professional drift
- **Specification boundary:** The cited Gran Turismo page describes a 2024 D1GP drift car; this is a game database reference, not a full manufacturer homologation sheet.
- **Implementation status:** Research baseline only; not yet validated in the game.
- **Primary principle:** Reproduce the selected real-world configuration, not a vague class stereotype.

## 2. Published technical baseline

| Parameter | Published value | Evidence / confidence |
|---|---|---|
| Engine | 3.4 L 2JZ-GTE-based turbocharged inline-six, HKS-developed internals | Gran Turismo 7 vehicle description |
| Power | 887.6 BHP at 7,500 rpm | Gran Turismo 7 vehicle data |
| Torque | 90.0 kgfm at 4,500 rpm (as listed by GT7) | Gran Turismo 7 vehicle data |
| Mass | 1,280 kg | Gran Turismo 7 vehicle data |
| Drivetrain | Front engine, rear-wheel drive | Gran Turismo 7 vehicle data |
| Turbo | GCG G40-1150 listed in GT7 description | Gran Turismo 7 vehicle description |

## 3. Vehicle physics implementation

Treat this as a distinct 2JZ-powered build, not as a standard FA24 GR86 with a power slider. Create an engine swap component with its own mass, inertia, torque curve, cooling and packaging effects. The heavier engine changes front axle load and yaw inertia. Implement steering lock and differential behaviour from verified hardware data; do not infer them from a game listing.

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

Very high output and rear-wheel drive create substantial traction-management demands. The car should be capable of wheelspin but remain controllable only through steering, throttle, clutch, differential and tyre forces. The mass and front-heavy conversion should influence transitions.

The handling notes above are hypotheses to test, not permission to hard-code understeer, oversteer or a scripted driving style.

## 5. Setup and modification model

Engine/boost map, cooling, gearbox/final drive, clutch, differential, steering angle/geometry, suspension, alignment, rear tyre and brake setup. Engine swap must affect vehicle mass properties.

Every setup control must include:
- Name, unit, installed component, current value, valid minimum/maximum and step size.
- Whether it is a driver adjustment, workshop adjustment, or component replacement.
- A plain-language explanation of the physical effect and likely trade-offs.
- Compatibility rules and a record of the source for its allowed range.

## 6. Telemetry channels

Boost, engine torque, rear wheel slip, clutch slip/temperature, steering angle, yaw rate, tyre temperatures, engine temperatures and transition metrics.

All telemetry must be timestamped against the fixed physics timestep. Keep raw values and derived values separate. Document sign conventions and units.

## 7. Validation plan

Engine swap mass-property comparison; power delivery; rear wheelspin; sustained drift; transition response; cooling under repeated runs; steering geometry.

For every test, store: test ID, theory, vehicle configuration hash, track/surface version, inputs, expected result, actual result, graph, error, interpretation, pass/fail and limitations. Never mark this vehicle physics-validated because it merely drives or looks plausible.

## 8. Unknowns and research backlog

Most detailed race hardware is not specified in GT7 source: chassis mass distribution, gear ratios, suspension, steering angle, diff, tyres, brakes, aero and exact engine torque curve. Mark these unknown rather than copying road GR86 data.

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

- https://www.gran-turismo.com/gb/gt7/carlist/id/car3658

## 11. Research cautions

- A road-going model and a race-prepared version are not interchangeable.
- Championship Balance of Performance, event rules and year updates can change power, mass and permitted components.
- A public spec sheet rarely contains enough information to recreate suspension kinematics, tyre forces or aero maps.
- Do not copy missing data from another generation or trim without recording that it is an approximation.
