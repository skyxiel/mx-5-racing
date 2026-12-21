---
type: vehicle-dossier
vehicle: "Nissan Silvia S15 drift car — Ryan Litteral reference"
discipline: "Professional drift"
status: research-baseline
source_year: "Formula Drift driver page lists a 1999 S15 and approximately 900 hp; verify current season configuration before locking."
tags: [simulator, vehicle, research]
---

# Nissan Silvia S15 drift car — Ryan Litteral reference

> **Purpose:** Engineering research dossier for the driving simulator. This is not a claim that every field is fully known. Unknown values must remain unknown until sourced or measured.

## 1. Identity and role

A highly modified front-engine, rear-wheel-drive drift competition car using an RB26 engine platform. It is not representative of a stock S15; the game should model it as a competition build with extensive steering and drivetrain changes.

- **Discipline:** Professional drift
- **Specification boundary:** Formula Drift driver page lists a 1999 S15 and approximately 900 hp; verify current season configuration before locking.
- **Implementation status:** Research baseline only; not yet validated in the game.
- **Primary principle:** Reproduce the selected real-world configuration, not a vague class stereotype.

## 2. Published technical baseline

| Parameter | Published value | Evidence / confidence |
|---|---|---|
| Base model/year | Nissan Silvia S15, listed as 1999 by Formula Drift profile | Formula Drift driver page; confirm exact chassis identity |
| Power | Approximately 900 hp | Formula Drift driver page |
| Engine | Nissan RB26 | Formula Drift driver page |
| Tyres | Kumho | Formula Drift driver page |
| Suspension | ST Suspension; Wisefab steering components listed | Formula Drift driver page |
| ECU | MoTeC | Formula Drift driver page |

## 3. Vehicle physics implementation

Model drift as a vehicle state emerging from rear tyre slip angle, longitudinal slip, steering angle, yaw rate and throttle. Do not create a drift mode that adds grip or automatically holds angle. Large steering angle requires steering-rack geometry, front wheel angle limits, Ackermann changes and steering stops. High power needs engine torque curve, boost, drivetrain strength and rear tyre thermal/wear behaviour. Include competition tyres and event-specific tyre rules only after researching the exact series.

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

The car should be capable of sustaining high rear slip angles while the front axle retains enough lateral force for countersteer control. Transitions depend on yaw inertia, steering response, throttle, clutch, differential and tyre load. High power alone must not guarantee score or stability.

The handling notes above are hypotheses to test, not permission to hard-code understeer, oversteer or a scripted driving style.

## 5. Setup and modification model

Steering lock/geometry, Ackermann, caster, front/rear camber/toe, ride height, spring/damper, anti-roll bars, differential locking/preload, final drive, boost/engine map, clutch and rear tyre specification. Provide compatibility checks.

Every setup control must include:
- Name, unit, installed component, current value, valid minimum/maximum and step size.
- Whether it is a driver adjustment, workshop adjustment, or component replacement.
- A plain-language explanation of the physical effect and likely trade-offs.
- Compatibility rules and a record of the source for its allowed range.

## 6. Telemetry channels

Front steering angle, rear slip angle, yaw rate, yaw acceleration, throttle, clutch, gear, boost, rear wheel speed, tyre force/temperature, transition timing and steering correction rate.

All telemetry must be timestamped against the fixed physics timestep. Keep raw values and derived values separate. Document sign conventions and units.

## 7. Validation plan

Sustained drift on constant-radius course; transition left-right; throttle modulation; clutch kick response; differential lock comparison; tyre heat/fade; steering limit and Ackermann validation.

For every test, store: test ID, theory, vehicle configuration hash, track/surface version, inputs, expected result, actual result, graph, error, interpretation, pass/fail and limitations. Never mark this vehicle physics-validated because it merely drives or looks plausible.

## 8. Unknowns and research backlog

Exact engine build, turbo, torque curve, mass/corner weights, wheelbase/track, steering angle, diff, gear ratios, suspension hard points, spring/damper rates and competition tyre model.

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

- https://www.formulad.com/drivers/ryan-litteral

## 11. Research cautions

- A road-going model and a race-prepared version are not interchangeable.
- Championship Balance of Performance, event rules and year updates can change power, mass and permitted components.
- A public spec sheet rarely contains enough information to recreate suspension kinematics, tyre forces or aero maps.
- Do not copy missing data from another generation or trim without recording that it is an approximation.
