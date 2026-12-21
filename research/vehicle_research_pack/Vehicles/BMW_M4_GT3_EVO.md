---
type: vehicle-dossier
vehicle: "BMW M4 GT3 EVO"
discipline: "GT endurance / GT3 circuit"
status: research-baseline
source_year: "EVO specification introduced for 2025; preserve EVO-specific changes and do not use old M4 GT3 data as if identical."
tags: [simulator, vehicle, research]
---

# BMW M4 GT3 EVO

> **Purpose:** Engineering research dossier for the driving simulator. This is not a claim that every field is fully known. Unknown values must remain unknown until sourced or measured.

## 1. Identity and role

Front-engine, rear-wheel-drive GT3 car with a turbocharged inline-six, large footprint and sophisticated aero. A second GT3 car allows meaningful comparison of engine placement, wheelbase, aero balance and tyre management.

- **Discipline:** GT endurance / GT3 circuit
- **Specification boundary:** EVO specification introduced for 2025; preserve EVO-specific changes and do not use old M4 GT3 data as if identical.
- **Implementation status:** Research baseline only; not yet validated in the game.
- **Primary principle:** Reproduce the selected real-world configuration, not a vague class stereotype.

## 2. Published technical baseline

| Parameter | Published value | Evidence / confidence |
|---|---|---|
| Engine | P58 2,993 cc 3.0 L turbocharged inline-six | BMW M Motorsport |
| Output | Up to 590 hp; actual output varies with BoP | BMW M Motorsport |
| Transmission | Xtrac six-speed gearbox | BMW Group technical announcement |
| Dimensions | 5,020 mm long; 2,040 mm wide; 2,917 mm wheelbase | BMW M Motorsport |
| Wheels | 12.5 x 18 in front; 13 x 18 in rear | BMW M Motorsport |
| Brakes | 390 mm front discs with six-piston calipers; 380 mm rear discs with four-piston calipers | BMW technical announcement |
| Clutch | Electro-hydraulic | BMW technical announcement |

## 3. Vehicle physics implementation

Front-engine GT3 layout, turbo torque delivery, Xtrac transmission and GT3 aero must each be independently parameterised. BMW highlights EVO refinements aimed at tyre and brake gentleness over long runs; this should be represented by actual tyre/brake load and thermal behaviour rather than a vague endurance bonus. Include BoP as event-level configuration. Exact mass is not stated in the cited page and should remain unknown until a reliable technical document is sourced.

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

Long wheelbase and front-engine architecture should produce a distinct transient response from the rear-engine 911. Turbo torque and rear tyre load determine traction; aero platform and tyre degradation should affect balance through a stint.

The handling notes above are hypotheses to test, not permission to hard-code understeer, oversteer or a scripted driving style.

## 5. Setup and modification model

Ride heights, rake, wing/aero elements, spring/damper, anti-roll bars, alignment, differential, brake bias, tyre pressure, engine maps and permitted traction/ABS maps.

Every setup control must include:
- Name, unit, installed component, current value, valid minimum/maximum and step size.
- Whether it is a driver adjustment, workshop adjustment, or component replacement.
- A plain-language explanation of the physical effect and likely trade-offs.
- Compatibility rules and a record of the source for its allowed range.

## 6. Telemetry channels

Boost, throttle/torque request, gear, rear wheel slip, aero ride height, brake temperatures, tyre degradation, ABS/TC, fuel mass and long-run pace.

All telemetry must be timestamped against the fixed physics timestep. Keep raw values and derived values separate. Document sign conventions and units.

## 7. Validation plan

Turbo torque delivery; aero map; tyre degradation versus stint length; brake temperature/fade; differential traction; high-speed yaw stability; BoP configuration repeatability.

For every test, store: test ID, theory, vehicle configuration hash, track/surface version, inputs, expected result, actual result, graph, error, interpretation, pass/fail and limitations. Never mark this vehicle physics-validated because it merely drives or looks plausible.

## 8. Unknowns and research backlog

Exact mass and corner weights, CG/inertia, full gear ratios, torque curve, aero maps, suspension geometry/rates, tyre specification, diff data and brake cooling characteristics.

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

- https://www.bmw-m.com/en/fastlane/motorsport/race-cars/bmw-m4-gt3-evo.html
- https://newsroom.bmwgroup.com/global/presentation-of-the-bmw-m4-gt3-evo-at-the-nurburgring-bmw-motorsport-makes-the-successful-model-even-better/

## 11. Research cautions

- A road-going model and a race-prepared version are not interchangeable.
- Championship Balance of Performance, event rules and year updates can change power, mass and permitted components.
- A public spec sheet rarely contains enough information to recreate suspension kinematics, tyre forces or aero maps.
- Do not copy missing data from another generation or trim without recording that it is an approximation.
