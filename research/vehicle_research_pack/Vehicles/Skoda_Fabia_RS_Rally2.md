---
type: vehicle-dossier
vehicle: "Škoda Fabia RS Rally2"
discipline: "Modern rally"
status: research-baseline
source_year: "Base RS Rally2; document Packet 25 upgrades as a separate variant rather than silently mixing them."
tags: [simulator, vehicle, research]
---

# Škoda Fabia RS Rally2

> **Purpose:** Engineering research dossier for the driving simulator. This is not a claim that every field is fully known. Unknown values must remain unknown until sourced or measured.

## 1. Identity and role

Modern FIA Rally2 benchmark: compact turbo AWD car with sequential gearbox and mechanical differentials. It is a strong contrast to the Delta because it has modern materials, safety systems, tyres, engine management and a much more developed chassis.

- **Discipline:** Modern rally
- **Specification boundary:** Base RS Rally2; document Packet 25 upgrades as a separate variant rather than silently mixing them.
- **Implementation status:** Research baseline only; not yet validated in the game.
- **Primary principle:** Reproduce the selected real-world configuration, not a vague class stereotype.

## 2. Published technical baseline

| Parameter | Published value | Evidence / confidence |
|---|---|---|
| Engine | 1,620 cc turbocharged direct-injection inline-four | Škoda Motorsport |
| Power | 216 kW (about 289 hp) | Current Škoda technical data |
| Torque | 432 Nm | Current Škoda technical data |
| Mass | 1,230 kg minimum | Škoda technical data / FIA basis |
| Drivetrain | 4x4; five-speed sequential gearbox; mechanical front and rear differentials | Škoda Motorsport |
| Suspension | MacPherson struts front and rear | Škoda Motorsport |
| Brakes | Tarmac: 355 mm front / 300 mm rear; gravel: 300 mm front / 300 mm rear (disc data varies by source/version) | Škoda technical data |
| Fuel tank | 82.5 L safety tank | Škoda Motorsport |
| Wheels | Tarmac 18 in; gravel 15 in | Škoda Motorsport |

## 3. Vehicle physics implementation

Build separate tarmac and gravel configurations with different wheels, tyres, brake hardware, ride height and suspension calibration. Sequential shifting should allow clutchless shifts under appropriate torque control; clutch remains for launch/low-speed manoeuvres. Implement front/rear mechanical differentials separately. Engine output is governed by FIA restrictor and homologation rules; do not model it as a generic unrestricted turbo engine. Include underbody protection and suspension durability only as later damage/robustness systems.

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

High traction and strong acceleration from AWD, but the car should still exhibit understeer/oversteer based on differential behaviour, tyre condition and surface. Gravel requires compliance and travel; tarmac requires a lower, stiffer configuration and larger brakes. The 2025 Packet 25 changes include engine/exhaust updates, gravel dampers and durability refinements; make these a distinct upgrade package.

The handling notes above are hypotheses to test, not permission to hard-code understeer, oversteer or a scripted driving style.

## 5. Setup and modification model

Tarmac/gravel ride height, spring/damper packages, alignment, anti-roll bars, differential locking/preload where supported, brake bias, tyre pressures and compound selection. Treat surface-specific parts as a compatibility constraint.

Every setup control must include:
- Name, unit, installed component, current value, valid minimum/maximum and step size.
- Whether it is a driver adjustment, workshop adjustment, or component replacement.
- A plain-language explanation of the physical effect and likely trade-offs.
- Compatibility rules and a record of the source for its allowed range.

## 6. Telemetry channels

Per-axle torque, front/rear diff slip, boost, gear shift cut, brake temperatures, suspension bottoming, tyre temperatures and gravel/tarmac surface state.

All telemetry must be timestamped against the fixed physics timestep. Keep raw values and derived values separate. Document sign conventions and units.

## 7. Validation plan

AWD launch; sequential shift torque trace; front/rear differential split; gravel braking and cornering; tarmac braking; suspension bottoming; roughness response; wet-stage repeatability.

For every test, store: test ID, theory, vehicle configuration hash, track/surface version, inputs, expected result, actual result, graph, error, interpretation, pass/fail and limitations. Never mark this vehicle physics-validated because it merely drives or looks plausible.

## 8. Unknowns and research backlog

Full gear ratios, final drive, exact diff locking maps, engine torque curve, turbo dynamics, suspension rates/damper curves, wheelbase/track by variant, CG/inertia, tyre force curves and detailed aero.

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

- https://www.skoda-motorsport.com/en/skoda-fabia-rs-rally2/
- https://www.skoda-motorsport.com/en/skoda-fabia-rs-rally2/basic-information/
- https://www.skoda-motorsport.com/en/skoda-fabia-rs-rally2/powertrain/

## 11. Research cautions

- A road-going model and a race-prepared version are not interchangeable.
- Championship Balance of Performance, event rules and year updates can change power, mass and permitted components.
- A public spec sheet rarely contains enough information to recreate suspension kinematics, tyre forces or aero maps.
- Do not copy missing data from another generation or trim without recording that it is an approximation.
