---
type: vehicle-dossier
vehicle: "Mazda MX-5 Cup (ND generation)"
discipline: "Circuit / spec-series time trial"
status: research-baseline
source_year: "Freeze the exact Cup model year before implementation; source page includes multiple production years."
tags: [simulator, vehicle, research]
---

# Mazda MX-5 Cup (ND generation)

> **Purpose:** Engineering research dossier for the driving simulator. This is not a claim that every field is fully known. Unknown values must remain unknown until sourced or measured.

## 1. Identity and role

The project's primary reference vehicle: a production-based, front-engine, rear-wheel-drive, lightweight one-make race car. It should be the first complete vehicle model and the baseline for the physics engine.

- **Discipline:** Circuit / spec-series time trial
- **Specification boundary:** Freeze the exact Cup model year before implementation; source page includes multiple production years.
- **Implementation status:** Research baseline only; not yet validated in the game.
- **Primary principle:** Reproduce the selected real-world configuration, not a vague class stereotype.

## 2. Published technical baseline

| Parameter | Published value | Evidence / confidence |
|---|---|---|
| Engine | 2.0 L SKYACTIV-G inline-four, naturally aspirated | Official MX-5 Cup page; exact Cup year-specific calibration to verify |
| Output | 181 bhp / 135 kW; 7,500 rpm limit | Global Mazda MX-5 Cup manual; verify against selected year |
| Torque | 151 lb-ft / 204 Nm | Global Mazda MX-5 Cup manual |
| Tyres | Michelin 215/40 R17 | Official MX-5 Cup car information |
| Suspension | Adjustable front stabiliser; stock rear stabiliser; Penske adjustable dampers; race and helper springs | Official MX-5 Cup page |
| Brakes | Brembo Racing four-piston front calipers; floating vented rotors; racing pads | Official MX-5 Cup page |
| Wheels | Rays forged wheels | Official MX-5 Cup page |
| Differential / gearbox | SADEV six-speed sequential gearbox; sealed LSD with pump/cooler/thermal control in current Cup specification | Mazda Motorsports / MX-5 Cup technical information; verify model year |

## 3. Vehicle physics implementation

Front-engine/rear-drive weight distribution must be measured or sourced for the exact Cup year, not copied from a road car. Model independent front double-wishbone and rear multi-link geometry. The car's low mass and modest power make tyre load sensitivity, momentum conservation, brake release, differential behaviour and kerb response especially visible. Implement engine torque as a measured RPM curve rather than a constant peak. Use individual wheel angular speeds, clutch/gearbox inertia, differential torque transfer, brake temperatures and suspension travel. Treat tyre data as a major calibration dependency: do not invent Pacejka coefficients and call them measured.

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

Expected to reward momentum, smooth steering, accurate trail braking and maintaining minimum corner speed. It should be comparatively approachable but not artificially forgiving. The driver should feel front push when front tyres saturate, rear rotation under lift/braking or power depending on setup, and inside-wheel unloading over kerbs.

The handling notes above are hypotheses to test, not permission to hard-code understeer, oversteer or a scripted driving style.

## 5. Setup and modification model

Expose only real/justified adjustments: tyre pressures and temperatures, ride height, spring rates, damper bump/rebound, front anti-roll-bar setting, alignment (camber/toe/caster where adjustable), brake bias if adjustable, differential settings only if the installed unit permits them, and gear/final-drive options only where supported by the selected car. Distinguish setup adjustment from component replacement.

Every setup control must include:
- Name, unit, installed component, current value, valid minimum/maximum and step size.
- Whether it is a driver adjustment, workshop adjustment, or component replacement.
- A plain-language explanation of the physical effect and likely trade-offs.
- Compatibility rules and a record of the source for its allowed range.

## 6. Telemetry channels

Log four tyre loads, slip angles/ratios, tyre forces, wheel speeds, steering angle, rack angle, throttle, brake pressure, gear, RPM, yaw rate, lateral/longitudinal acceleration, suspension travel, damper velocity, tyre temperature/pressure, brake temperature, engine/oil/coolant temperatures and lap sectors.

All telemetry must be timestamped against the fixed physics timestep. Keep raw values and derived values separate. Document sign conventions and units.

## 7. Validation plan

Static corner weights; engine dyno curve; gear ratio and shift timing; skidpad lateral acceleration; constant-radius understeer gradient; step steer/yaw response; 100–0 and 60–0 braking; kerb strike; coast-down; tyre warm-up; repeated-lap consistency; timestep convergence.

For every test, store: test ID, theory, vehicle configuration hash, track/surface version, inputs, expected result, actual result, graph, error, interpretation, pass/fail and limitations. Never mark this vehicle physics-validated because it merely drives or looks plausible.

## 8. Unknowns and research backlog

Exact model year, curb/race mass and corner weights, CG height, yaw/pitch/roll inertia, suspension hard points, motion ratios, spring/damper curves, gear ratios/final drive, LSD ramp/preload/locking data, brake piston/rotor details, engine torque curve, aero coefficients and tyre force/thermal data. Record source, date and confidence for every value.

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

- https://www.mx-5cup.com/about/mx5-car-info
- https://www.mazdamotorsports.com/get-started/mx-5-cup-car/
- https://s100.iracing.com/wp-content/uploads/2025/02/Global-Mazda-MX5_Manual_V2.pdf

## 11. Research cautions

- A road-going model and a race-prepared version are not interchangeable.
- Championship Balance of Performance, event rules and year updates can change power, mass and permitted components.
- A public spec sheet rarely contains enough information to recreate suspension kinematics, tyre forces or aero maps.
- Do not copy missing data from another generation or trim without recording that it is an approximation.
