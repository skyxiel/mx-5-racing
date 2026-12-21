---
type: vehicle-dossier
vehicle: "Peugeot 208 T16 Pikes Peak"
discipline: "Hillclimb / point-to-point sprint"
status: research-baseline
source_year: "2013 Pikes Peak car; not a road-going 208 T16 or Rallycross variant."
tags: [simulator, vehicle, research]
---

# Peugeot 208 T16 Pikes Peak

> **Purpose:** Engineering research dossier for the driving simulator. This is not a claim that every field is fully known. Unknown values must remain unknown until sourced or measured.

## 1. Identity and role

Purpose-built, mid-rear-engine, four-wheel-drive hillclimb prototype with extreme power-to-weight ratio and large aerodynamic devices. This is a specialised sprint vehicle, not a general rally car.

- **Discipline:** Hillclimb / point-to-point sprint
- **Specification boundary:** 2013 Pikes Peak car; not a road-going 208 T16 or Rallycross variant.
- **Implementation status:** Research baseline only; not yet validated in the game.
- **Primary principle:** Reproduce the selected real-world configuration, not a vague class stereotype.

## 2. Published technical baseline

| Parameter | Published value | Evidence / confidence |
|---|---|---|
| Engine | 3.2 L twin-turbo V6, mid-rear mounted | 2013 technical specification |
| Power | 875 hp | 2013 technical specification |
| Torque | Approximately 90 mkg (about 883 Nm) | 2013 technical specification |
| Mass | 875 kg | 2013 technical specification |
| Drivetrain | Four-wheel drive; six-speed sequential paddle-shift | 2013 technical specification |
| Chassis | Tubular steel frame; carbon-fibre bodywork | 2013 technical specification |
| Suspension | Double wishbones with pushrod/rocker actuation at all four corners | 2013 technical specification |
| Brakes | Carbon discs; 380 mm front / 355 mm rear | 2013 technical specification |
| Dimensions | Wheelbase 2,695 mm; length 4,500 mm; width 2,000 mm | 2013 technical specification |

## 3. Vehicle physics implementation

This car needs a dedicated hillclimb setup: short sprint thermal window, extreme aero, AWD torque delivery, high boost and very low mass. Model altitude as changing air density and engine output; a turbocharger compensates only within its operating limits. Hillclimb elevation, gradient, braking zones and surface changes are part of the challenge. Aerodynamic downforce must vary with speed and ride height. Do not reuse Rally2 engine, suspension or tyre parameters.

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

Very high acceleration and aero sensitivity. At low speed the car cannot rely on downforce, so mechanical grip and torque distribution matter; at high speed aero dominates. Hillclimb stages require learning braking references, elevation transitions and risk-aware consistency.

The handling notes above are hypotheses to test, not permission to hard-code understeer, oversteer or a scripted driving style.

## 5. Setup and modification model

Wing angle, splitter/underfloor, ride height/rake, spring/damper, anti-roll bars, alignment, differential torque distribution, gear ratios, brake bias and altitude/engine calibration if permitted.

Every setup control must include:
- Name, unit, installed component, current value, valid minimum/maximum and step size.
- Whether it is a driver adjustment, workshop adjustment, or component replacement.
- A plain-language explanation of the physical effect and likely trade-offs.
- Compatibility rules and a record of the source for its allowed range.

## 6. Telemetry channels

Altitude, air density, boost, engine power estimate, aero load, suspension travel, front/rear torque, tyre temperature, brake temperature and stage sector times.

All telemetry must be timestamped against the fixed physics timestep. Keep raw values and derived values separate. Document sign conventions and units.

## 7. Validation plan

Power versus altitude; aero load versus speed; AWD launch; braking on gradient; crest/compression response; high-speed stability; tyre warm-up; stage repeatability.

For every test, store: test ID, theory, vehicle configuration hash, track/surface version, inputs, expected result, actual result, graph, error, interpretation, pass/fail and limitations. Never mark this vehicle physics-validated because it merely drives or looks plausible.

## 8. Unknowns and research backlog

Exact engine torque curve, turbo maps, gear ratios, front/rear torque split, differential hardware, aero maps, spring/damper data, tyre force data and inertia tensor.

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

- https://autorata.com/files/peugeot/KOTP_208T16PP_Tech.%20spec._23.04.2013-EN.pdf
- https://www.auto123.com/en/news/rally-technical-specifications-of-the-peugeot-208-t16-pikes-peak/35577/

## 11. Research cautions

- A road-going model and a race-prepared version are not interchangeable.
- Championship Balance of Performance, event rules and year updates can change power, mass and permitted components.
- A public spec sheet rarely contains enough information to recreate suspension kinematics, tyre forces or aero maps.
- Do not copy missing data from another generation or trim without recording that it is an approximation.
