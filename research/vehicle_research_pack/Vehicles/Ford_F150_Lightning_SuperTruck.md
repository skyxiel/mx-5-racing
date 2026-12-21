# Ford F-150 Lightning SuperTruck (2024 Pikes Peak)

**Discipline:** Electric hillclimb / unlimited prototype  
**Specification:** 2024 Pikes Peak demonstrator; not a road-going F-150 Lightning.

## Published baseline
| Item | Value |
|---|---|
| Powertrain | Three STARD UHP 6-phase electric motors |
| Output | More than 1,600 hp |
| Battery | Ultra-high-performance lithium-polymer NMC cells |
| Downforce | Ford states 6,000 lb at 150 mph |
| Aero | Multi-element front wing, dive planes, side/rear diffusers and multi-element rear wing |
| Event | 2024 Pikes Peak International Hill Climb |

Source: Ford Performance announcement, 17 June 2024.

## Simulation identity
A purpose-built electric hillclimb demonstrator with three motors, extreme downforce and a custom competition chassis. It is not a production truck with a motor upgrade. Treat it as a prototype with its own mass properties and packaging.

## Physics implementation
Model three independent motor torque-speed maps and their inverter limits. Include battery voltage/current, state of charge, cell temperature, thermal derating and energy consumption. Torque allocation across the three motors must be a control-system layer that produces actual wheel torques. Regenerative braking must be constrained by battery acceptance and axle stability. The 6,000 lb downforce figure is tied to 150 mph; do not apply that load at all speeds. Build a speed/ride-height aero map and account for altitude and air density.

## Handling to test
At low speed, mechanical grip and torque distribution dominate. At high speed, aerodynamic load becomes enormous and can transform cornering and braking. Energy and temperature limits should influence repeatability across a stage. Avoid assuming the quoted peak downforce is constant.

## Setup
Motor torque allocation, regen map, brake blending, ride height, aero balance, suspension, alignment and thermal-management controls only where supported by the real car's control architecture.

## Telemetry and validation
Log each motor's speed/torque/current/temperature, battery SOC/voltage/current/temperature, regen power, wheel loads, aero load, ride height, tyre temperatures and stage energy. Validate motor response, torque allocation, energy use, thermal derating, downforce versus speed and braking on gradients.

## Unknowns
Exact motor torque curves, gear reductions, battery capacity/voltage, pack mass, vehicle mass, wheelbase/track, CG/inertia, suspension geometry, tyre specification, brake details and complete aero map. Keep these unknown.

## Source
- https://wwwdevac.fordracing.com/articles/enthusiasts/media-room/2024/6/ford-150-lightning-supertruck-ev-demonstrator-runs-pikes-peak
