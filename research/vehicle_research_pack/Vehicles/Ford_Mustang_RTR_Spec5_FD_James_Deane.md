---
type: vehicle-dossier
vehicle: "2026 Ford Mustang RTR Spec 5-FD — James Deane"
discipline: "Professional drift"
status: research-baseline
source_year: "2026 Formula Drift driver profile; this is a specific competition car, not a road Mustang RTR package."
tags: [simulator, vehicle, research]
---

# 2026 Ford Mustang RTR Spec 5-FD — James Deane

> **Purpose:** Engineering research dossier for the driving simulator. This is not a claim that every field is fully known. Unknown values must remain unknown until sourced or measured.

## 1. Identity and role

High-power front-engine, rear-wheel-drive V8 drift car. It is the most extreme of the listed drift references and should be implemented only after the drift physics and tyre model are stable.

- **Discipline:** Professional drift
- **Specification boundary:** 2026 Formula Drift driver profile; this is a specific competition car, not a road Mustang RTR package.
- **Implementation status:** Research baseline only; not yet validated in the game.
- **Primary principle:** Reproduce the selected real-world configuration, not a vague class stereotype.

## 2. Published technical baseline

| Parameter | Published value | Evidence / confidence |
|---|---|---|
| Car | 2026 O'Reilly Pennzoil Ford Mustang RTR Spec 5-FD | Formula Drift driver profile |
| Engine | Ford Racing/Wilkins Racing Engines RY45 455 CID V8 | Formula Drift driver profile |
| Power | 1,249 hp | Formula Drift driver profile |
| Fuel/induction support | Holley Performance nitrous system listed; exact usage strategy not specified | Formula Drift driver profile |
| ECU | MoTeC M150 | Formula Drift driver profile |
| Suspension | BC Racing ZR-Type custom coilovers; RTR billet components | Formula Drift driver profile |
| Tyres | Nitto | Formula Drift driver profile |
| Body | RTR Spec 5-FD carbon-fibre widebody panels and aero components | Formula Drift driver profile |

## 3. Vehicle physics implementation

Model the actual competition V8 with an RPM-dependent torque curve and realistic inertia, not a generic V8 sound/torque preset. Nitrous should be a distinct system with finite capacity and operating constraints if included. High power creates tyre and thermal loads; the car's mass distribution, steering system and differential must be sourced. Carbon body panels affect mass distribution only where actual masses are known.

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

The car's output is far beyond a beginner drift vehicle. The simulator should not make it automatically easier than lower-powered cars. High rear wheel torque can overwhelm tyre capacity; driver control depends on throttle precision, steering angle, differential, gear and tyre state.

The handling notes above are hypotheses to test, not permission to hard-code understeer, oversteer or a scripted driving style.

## 5. Setup and modification model

Engine map, nitrous system parameters if supported, gearbox/final drive, clutch, differential, steering lock, Ackermann, caster, suspension, alignment, rear tyre and cooling. Setup screen must show actual installed parts and permitted ranges.

Every setup control must include:
- Name, unit, installed component, current value, valid minimum/maximum and step size.
- Whether it is a driver adjustment, workshop adjustment, or component replacement.
- A plain-language explanation of the physical effect and likely trade-offs.
- Compatibility rules and a record of the source for its allowed range.

## 6. Telemetry channels

Engine RPM/torque, throttle, nitrous state, rear wheel slip, tyre force/temperature, boost if turbocharged (do not assume it is), steering angle, yaw rate, clutch, gear and transition timing.

All telemetry must be timestamped against the fixed physics timestep. Keep raw values and derived values separate. Document sign conventions and units.

## 7. Validation plan

Engine torque curve; drivetrain shock; sustained drift; transition; tyre overheating; cooling; steering range; setup reproducibility.

For every test, store: test ID, theory, vehicle configuration hash, track/surface version, inputs, expected result, actual result, graph, error, interpretation, pass/fail and limitations. Never mark this vehicle physics-validated because it merely drives or looks plausible.

## 8. Unknowns and research backlog

Detailed engine induction and torque curve, mass, wheelbase/track, CG/inertia, transmission, diff, steering geometry, tyre sizes/compound, brake dimensions, aero map and suspension geometry. Driver page lists components but is not a full engineering data sheet.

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

- https://www.formulad.com/drivers/james-deane

## 11. Research cautions

- A road-going model and a race-prepared version are not interchangeable.
- Championship Balance of Performance, event rules and year updates can change power, mass and permitted components.
- A public spec sheet rarely contains enough information to recreate suspension kinematics, tyre forces or aero maps.
- Do not copy missing data from another generation or trim without recording that it is an approximation.
