---
type: vehicle-dossier
vehicle: "Volkswagen ID.R"
discipline: "Electric hillclimb / time trial prototype"
status: research-baseline
source_year: "2018 record car; preserve its battery/motor specification as a specific version."
tags: [simulator, vehicle, research]
---

# Volkswagen ID.R

> **Purpose:** Engineering research dossier for the driving simulator. This is not a claim that every field is fully known. Unknown values must remain unknown until sourced or measured.

## 1. Identity and role

All-electric, four-wheel-drive prototype designed for hillclimb and record attempts. It is the project's reference for electric propulsion, regenerative braking, battery thermal behaviour and very high downforce.

- **Discipline:** Electric hillclimb / time trial prototype
- **Specification boundary:** 2018 record car; preserve its battery/motor specification as a specific version.
- **Implementation status:** Research baseline only; not yet validated in the game.
- **Primary principle:** Reproduce the selected real-world configuration, not a vague class stereotype.

## 2. Published technical baseline

| Parameter | Published value | Evidence / confidence |
|---|---|---|
| Powertrain | One electric motor on each axle; permanent AWD; no conventional gearbox | Volkswagen technical data |
| System power | 500 kW / 680 PS | Volkswagen technical data |
| Mass | Approximately 1,100 kg including driver | Volkswagen technical data |
| Top speed | Approximately 240 km/h | Volkswagen technical data |
| Acceleration | 0–100 km/h in approximately 2.25 s | Volkswagen technical data |
| Aero | Carbon-fibre chassis/body; downforce greater than vehicle weight at relevant speed, per Volkswagen description | Volkswagen technical data |

## 3. Vehicle physics implementation

Use electric motor torque-speed maps for front and rear motors, inverter efficiency, battery voltage/current limits, state of charge, temperature and thermal derating. Model front/rear torque independently and include AWD control logic. Regenerative braking blends with friction brakes subject to battery acceptance limits and axle stability. No gearbox means no conventional gearshift or clutch. Downforce is highly speed-dependent; low-speed grip must come from tyres/suspension, not aero.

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

Instant torque response, no shift interruption and strong AWD traction. Battery state and temperature should influence repeatability. Regeneration changes deceleration feel and brake balance. Do not give unlimited power regardless of battery or thermal state.

The handling notes above are hypotheses to test, not permission to hard-code understeer, oversteer or a scripted driving style.

## 5. Setup and modification model

Front/rear motor torque distribution, regen strength/maps, brake blending, ride height, aero angle, suspension, alignment, tyre pressure and thermal management settings only where the real control system permits.

Every setup control must include:
- Name, unit, installed component, current value, valid minimum/maximum and step size.
- Whether it is a driver adjustment, workshop adjustment, or component replacement.
- A plain-language explanation of the physical effect and likely trade-offs.
- Compatibility rules and a record of the source for its allowed range.

## 6. Telemetry channels

Front/rear motor RPM and torque, inverter temperatures, battery SOC/voltage/current/temperature, regen power, friction brake pressure, aero load and energy consumption per sector.

All telemetry must be timestamped against the fixed physics timestep. Keep raw values and derived values separate. Document sign conventions and units.

## 7. Validation plan

Motor torque-speed curve; front/rear torque allocation; battery discharge and thermal derating; regen/friction blending; energy use per stage; aero load; repeated hillclimb run consistency.

For every test, store: test ID, theory, vehicle configuration hash, track/surface version, inputs, expected result, actual result, graph, error, interpretation, pass/fail and limitations. Never mark this vehicle physics-validated because it merely drives or looks plausible.

## 8. Unknowns and research backlog

Battery capacity/chemistry, voltage, cell layout, motor torque curves, inverter limits, regen limits, gear reduction ratios, mass distribution, aero maps, tyre data and detailed suspension parameters.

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

- https://www.wwwatts.net/news/2018/04/img/2018-04-12_vwms_ppihc2018_technische-daten_idr-pp_en.pdf
- https://www.volkswagen-newsroom.com/en/publications/more/mission-maximum-180/download

## 11. Research cautions

- A road-going model and a race-prepared version are not interchangeable.
- Championship Balance of Performance, event rules and year updates can change power, mass and permitted components.
- A public spec sheet rarely contains enough information to recreate suspension kinematics, tyre forces or aero maps.
- Do not copy missing data from another generation or trim without recording that it is an approximation.
