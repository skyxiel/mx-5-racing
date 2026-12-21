# Toyota GR Yaris Rally2

**Discipline:** Modern Rally / Rally2 AWD  
**Specification:** Initial homologated customer Rally2 car; exact later evolution packages must be tracked separately.

## Published baseline
| Item | Value |
|---|---|
| Engine | 1,618.2 cc turbocharged inline-three |
| Air restrictor | 32 mm, FIA regulation |
| Gearbox | Sadev five-speed sequential |
| Drivetrain | AWD with motorsport LSD |
| Suspension | MacPherson strut front and rear |
| Mass | 1,230 kg including one spare tyre, FIA basis |
| Length / width | 3,995 / 1,820 mm |
| Brakes | Gravel 300 mm; tarmac 355 mm front / 300 mm rear |
| Tyres | Tarmac 235/40 R18; gravel 205/65 R15 |

Source: Toyota Media Site and Toyota Gazoo Racing.

## Simulation identity
A modern Rally2 customer car with a compact turbocharged three-cylinder engine, sequential transmission, AWD and mechanical limited-slip differential. Its three-cylinder engine gives a distinct firing/torque-pulse character but the physics model must use the measured torque curve, not sound or cylinder count as a handling effect.

## Physics implementation
Use an engine torque map with boost/restrictor limits, turbo transient response and engine inertia. The sequential gearbox needs shift cut/torque interruption and clutch logic for launch/low-speed use. Model AWD through the actual front/rear driveline and differential hardware; the public overview says motorsport LSD but does not provide complete locking curves. Front and rear MacPherson suspension require separate kinematic data. Gravel and tarmac configurations must use distinct wheel, tyre, ride-height, brake and damper data.

## Driving character to test
Strong traction on loose surfaces, turbo response and mechanical differential behaviour should define the car. It must still understeer or rotate naturally as tyre loads and differential behaviour change. Do not script rotation or grant permanent AWD traction bonuses.

## Setup system
Surface-specific spring/damper packages, ride height, alignment, differential setup only within documented hardware limits, brake bias, tyre pressure/compound and gear/final drive if available. Parts and settings must validate against the selected surface package.

## Telemetry and validation
Log boost, RPM, gear, shift cut, front/rear wheel speeds, axle torque, differential slip, suspension travel, brake temperatures, tyre temperature and surface type. Test launch traction, sequential shifts, gravel braking, tarmac braking, split-mu response, rough-road suspension travel and repeatability.

## Unknowns
Exact engine torque curve, boost map, gear ratios, final drive, differential preload/locking, mass distribution, inertia, spring/damper curves, steering ratio, tyre force curves and aero map remain to be sourced. Do not fill them from the road GR Yaris.

## Sources
- https://media.toyota.co.uk/official-homologation-sets-the-new-gr-yaris-rally2-on-course-for-competition-in-2024/
- https://toyotagazooracing.com/rally2/cars/
