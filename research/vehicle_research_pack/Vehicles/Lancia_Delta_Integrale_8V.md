---
type: vehicle-dossier
vehicle: "Lancia Delta HF Integrale 8V Group A"
discipline: "Historic rally"
status: research-baseline
source_year: "1988/1989 Group A rally car reference; do not conflate with road-going Integrale or later 16V/Evoluzione cars."
tags: [simulator, vehicle, research]
---

# Lancia Delta HF Integrale 8V Group A

> **Purpose:** Engineering research dossier for the driving simulator. This is not a claim that every field is fully known. Unknown values must remain unknown until sourced or measured.

## 1. Identity and role

A historic turbocharged four-wheel-drive Group A rally car. It represents older mechanical AWD rally behaviour, turbo response, period suspension and lower electronic intervention compared with modern Rally2 machinery.

- **Discipline:** Historic rally
- **Specification boundary:** 1988/1989 Group A rally car reference; do not conflate with road-going Integrale or later 16V/Evoluzione cars.
- **Implementation status:** Research baseline only; not yet validated in the game.
- **Primary principle:** Reproduce the selected real-world configuration, not a vague class stereotype.

## 2. Published technical baseline

| Parameter | Published value | Evidence / confidence |
|---|---|---|
| Engine | 2.0 L Lampredi turbocharged inline-four, 8-valve | WRC vehicle profile |
| Power | Approximately 300 bhp | WRC vehicle profile; period specification can vary |
| Transmission | Five-speed manual; permanent four-wheel drive | WRC vehicle profile |
| Chassis | Modified production steel monocoque, Group A | WRC vehicle profile |
| Suspension | Revised geometry and wider track relative to earlier HF 4WD; exact hard points not published on cited page | WRC vehicle profile |

## 3. Vehicle physics implementation

Represent period turbo lag and boost build-up, a five-speed manual drivetrain and permanent AWD with mechanically driven front/rear axles. Do not use modern electronic torque-vectoring. The exact centre differential architecture and locking characteristics must be researched for the chosen homologation/evolution. Model gravel, tarmac and mixed surfaces with distinct measured friction/roughness and tyre constructions. Historic tyres should have different carcass and tread behaviour from modern Rally2 tyres.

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

Expect a turbocharged, mechanically connected AWD experience with more pronounced boost delay and less electronic smoothing than modern cars. Driver technique includes managing boost, gear choice, weight transfer and loose-surface rotation. Avoid scripted handbrake rotation: it must emerge from rear brake input, driveline state and tyre forces.

The handling notes above are hypotheses to test, not permission to hard-code understeer, oversteer or a scripted driving style.

## 5. Setup and modification model

Period-correct spring/damper choices, ride height, bump travel, alignment, anti-roll bars, centre/front/rear differential settings only after verified hardware data, turbo/boost map only if period regulations and car spec support it, brake bias and surface-specific tyres.

Every setup control must include:
- Name, unit, installed component, current value, valid minimum/maximum and step size.
- Whether it is a driver adjustment, workshop adjustment, or component replacement.
- A plain-language explanation of the physical effect and likely trade-offs.
- Compatibility rules and a record of the source for its allowed range.

## 6. Telemetry channels

Add boost pressure, turbo speed or lag-state estimate, intake/exhaust temperatures if modelled, front/rear driveline torque, centre-diff state, handbrake input, wheel speeds and surface classification.

All telemetry must be timestamped against the fixed physics timestep. Keep raw values and derived values separate. Document sign conventions and units.

## 7. Validation plan

Turbo transient test; AWD launch on gravel/tarmac; split-mu braking; loose-surface constant-radius; weight-transfer and lift-off response; differential locking test; rough-road suspension travel.

For every test, store: test ID, theory, vehicle configuration hash, track/surface version, inputs, expected result, actual result, graph, error, interpretation, pass/fail and limitations. Never mark this vehicle physics-validated because it merely drives or looks plausible.

## 8. Unknowns and research backlog

Exact homologation specification, engine curve/boost, vehicle mass, dimensions, wheelbase/track, gear ratios, centre-differential type and torque split, suspension geometry, dampers/springs, brakes, tyre sizes and aero.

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

- https://www.wrc.com/en/misc/lancia-delta-integrale-8v

## 11. Research cautions

- A road-going model and a race-prepared version are not interchangeable.
- Championship Balance of Performance, event rules and year updates can change power, mass and permitted components.
- A public spec sheet rarely contains enough information to recreate suspension kinematics, tyre forces or aero maps.
- Do not copy missing data from another generation or trim without recording that it is an approximation.
