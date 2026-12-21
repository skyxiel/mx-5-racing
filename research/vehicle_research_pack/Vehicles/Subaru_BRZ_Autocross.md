---
type: vehicle-dossier
vehicle: "Subaru BRZ (2025 road-car reference for autocross)"
discipline: "Autocross / cone course"
status: research-baseline
source_year: "2025 BRZ specification; choose a trim (base, Limited or tS) and do not blend brake/damper hardware across trims."
tags: [simulator, vehicle, research]
---

# Subaru BRZ (2025 road-car reference for autocross)

> **Purpose:** Engineering research dossier for the driving simulator. This is not a claim that every field is fully known. Unknown values must remain unknown until sourced or measured.

## 1. Identity and role

A compact front-engine, rear-wheel-drive sports coupe used here as a representative autocross platform. Unlike a dedicated race car, the baseline should retain road-car response and then allow class-legal modifications.

- **Discipline:** Autocross / cone course
- **Specification boundary:** 2025 BRZ specification; choose a trim (base, Limited or tS) and do not blend brake/damper hardware across trims.
- **Implementation status:** Research baseline only; not yet validated in the game.
- **Primary principle:** Reproduce the selected real-world configuration, not a vague class stereotype.

## 2. Published technical baseline

| Parameter | Published value | Evidence / confidence |
|---|---|---|
| Engine | 2,387 cc FA24 naturally aspirated flat-four | Subaru 2025 specification |
| Power | 228 hp at 7,000 rpm | Subaru official |
| Torque | 184 lb-ft at 3,700 rpm | Subaru official |
| Suspension | MacPherson strut front; multi-link rear | Subaru official |
| Layout | Front engine, rear-wheel drive | Subaru model architecture |
| Brakes/tyres | Trim-dependent; source exact chosen trim before implementing | Subaru trim specification required |

## 3. Vehicle physics implementation

Autocross is a short, low-to-medium speed precision discipline. Course geometry, cone penalties, start/finish timing and rapid reset are as important as vehicle physics. The BRZ should retain street tyre characteristics and road-car compliance in its base configuration. Add class-legal tyres, alignment, dampers and brakes as optional packages. Cone contact needs collision detection and a penalty system, not invisible track barriers.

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

Tight slaloms expose yaw response, steering ratio, transient tyre behaviour and weight transfer. Short runs mean tyres may start cold and do not necessarily reach steady-state temperatures. A car that is fast on a long circuit may not be fastest in autocross due to turn-in, rotation, gearing and tyre warm-up.

The handling notes above are hypotheses to test, not permission to hard-code understeer, oversteer or a scripted driving style.

## 5. Setup and modification model

Tyre compound/pressure, alignment, dampers, springs, anti-roll bars, ride height and permitted wheel sizes. Create rulesets (street/modified/prepared) that validate legal parts; never imply every modification is legal in every class.

Every setup control must include:
- Name, unit, installed component, current value, valid minimum/maximum and step size.
- Whether it is a driver adjustment, workshop adjustment, or component replacement.
- A plain-language explanation of the physical effect and likely trade-offs.
- Compatibility rules and a record of the source for its allowed range.

## 6. Telemetry channels

Steering rate, yaw rate, lateral acceleration, cone proximity/contact, sector splits, tyre temperature evolution, wheel slip, run penalties and course version.

All telemetry must be timestamped against the fixed physics timestep. Keep raw values and derived values separate. Document sign conventions and units.

## 7. Validation plan

Slalom response; 180-degree turnaround; constant-radius skidpad; cold-tyre first run; cone collision/penalty; timing accuracy; reset reproducibility.

For every test, store: test ID, theory, vehicle configuration hash, track/surface version, inputs, expected result, actual result, graph, error, interpretation, pass/fail and limitations. Never mark this vehicle physics-validated because it merely drives or looks plausible.

## 8. Unknowns and research backlog

Chosen trim, curb mass, wheelbase/track, CG/inertia, steering ratio, gear ratios, brake package, tyre sizes, alignment ranges and class rules. SCCA rules change annually; pin a specific rulebook version.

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

- https://www.subaru.com/vehicles/brz/2025/features.html
- https://s3.amazonaws.com/subarumedia.iconicweb.com/mediasite/attachments/2025_BRZ_Specs_-_FINAL.pdf
- https://www.scca.com/wp-content/uploads/2026/08/Autocross_Rulebook.pdf

## 11. Research cautions

- A road-going model and a race-prepared version are not interchangeable.
- Championship Balance of Performance, event rules and year updates can change power, mass and permitted components.
- A public spec sheet rarely contains enough information to recreate suspension kinematics, tyre forces or aero maps.
- Do not copy missing data from another generation or trim without recording that it is an approximation.
