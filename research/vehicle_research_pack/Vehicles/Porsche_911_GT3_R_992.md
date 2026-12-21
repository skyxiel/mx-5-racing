---
type: vehicle-dossier
vehicle: "Porsche 911 GT3 R (992, 2023 specification)"
discipline: "GT endurance / GT3 circuit"
status: research-baseline
source_year: "2023 992-generation technical specification from Porsche Newsroom; later Evo/BoP changes require a separate revision."
tags: [simulator, vehicle, research]
---

# Porsche 911 GT3 R (992, 2023 specification)

> **Purpose:** Engineering research dossier for the driving simulator. This is not a claim that every field is fully known. Unknown values must remain unknown until sourced or measured.

## 1. Identity and role

Rear-engine, rear-wheel-drive GT3 customer race car. Use it to model endurance racing, aerodynamic balance, high-performance tyres, long-stint thermal behaviour and Balance of Performance.

- **Discipline:** GT endurance / GT3 circuit
- **Specification boundary:** 2023 992-generation technical specification from Porsche Newsroom; later Evo/BoP changes require a separate revision.
- **Implementation status:** Research baseline only; not yet validated in the game.
- **Primary principle:** Reproduce the selected real-world configuration, not a vague class stereotype.

## 2. Published technical baseline

| Parameter | Published value | Evidence / confidence |
|---|---|---|
| Engine | 4,194 cc water-cooled rear-mounted flat-six | Porsche Newsroom 2023 data |
| Power | Approximately 416 kW / 565 PS, subject to BoP | Porsche Newsroom |
| Maximum rpm | 9,250 rpm | Porsche Newsroom |
| Mass | Base weight approx. 1,250 kg, depending on BoP | Porsche Newsroom |
| Wheelbase | 2,507 mm | Porsche Newsroom |
| Transmission | Six-speed sequential constant-mesh; paddle shift; electronic actuator | Porsche Newsroom |
| Differential | Mechanical limited-slip with adjustable preload | Porsche Newsroom |
| Clutch | Three-plate carbon race clutch | Porsche Newsroom |

## 3. Vehicle physics implementation

Rear-engine architecture changes rear axle static load, yaw inertia and traction. Keep engine location, gearbox, differential and rear suspension mass as separate components. GT3 requires aerodynamic load that varies with speed and ride height; use aero maps from wind-tunnel/technical sources rather than a single downforce number. BoP must be a championship rules layer that can adjust allowed parameters, not a hidden handling multiplier. Endurance mode needs tyre and brake degradation, fuel mass, thermal soak, driver consistency and setup-specific records.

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

High rear axle traction under acceleration, with balance influenced by rear-engine inertia, aero platform and tyre condition. Do not exaggerate the classic rear-engine stereotype. Model lift-off and trail-braking response from the actual mass/inertia and suspension data.

The handling notes above are hypotheses to test, not permission to hard-code understeer, oversteer or a scripted driving style.

## 5. Setup and modification model

Ride heights/rake, wing angle, splitter/underfloor configuration, spring/damper, anti-roll bars, alignment, brake bias, differential preload, tyre pressures and permitted engine maps. Add BoP as a separately logged event configuration.

Every setup control must include:
- Name, unit, installed component, current value, valid minimum/maximum and step size.
- Whether it is a driver adjustment, workshop adjustment, or component replacement.
- A plain-language explanation of the physical effect and likely trade-offs.
- Compatibility rules and a record of the source for its allowed range.

## 6. Telemetry channels

Aero ride height at each axle, downforce estimates, tyre carcass/surface temperatures, brake temperatures, fuel mass, engine oil/coolant, diff/gearbox temperatures, ABS/TC interventions and stint lap-time trends.

All telemetry must be timestamped against the fixed physics timestep. Keep raw values and derived values separate. Document sign conventions and units.

## 7. Validation plan

Aero map versus speed/ride height; fuel-load balance change; rear-engine yaw response; long-run tyre degradation; brake fade; ABS/TC; pit-out tyre warm-up; BoP reproducibility.

For every test, store: test ID, theory, vehicle configuration hash, track/surface version, inputs, expected result, actual result, graph, error, interpretation, pass/fail and limitations. Never mark this vehicle physics-validated because it merely drives or looks plausible.

## 8. Unknowns and research backlog

Full aero maps, suspension kinematics/rates, brake dimensions, tyre sizes/compound, gear ratios, engine torque curve, inertia tensor, CG, diff ramp data and exact BoP state.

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

- https://newsroom.porsche.com/en/2022/motorsports/porsche-911-gt3-r-generation-992-customer-racing-car-premiere-29201.html

## 11. Research cautions

- A road-going model and a race-prepared version are not interchangeable.
- Championship Balance of Performance, event rules and year updates can change power, mass and permitted components.
- A public spec sheet rarely contains enough information to recreate suspension kinematics, tyre forces or aero maps.
- Do not copy missing data from another generation or trim without recording that it is an approximation.
