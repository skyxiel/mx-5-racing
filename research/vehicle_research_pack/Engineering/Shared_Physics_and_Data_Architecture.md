# Shared Vehicle Physics and Data Architecture

## 1. One physics engine, many data configurations
All cars use the same physics implementation. Each vehicle is a data package containing geometry, mass properties, powertrain, suspension, tyres, brakes, aero, electronics and permitted setup ranges. Avoid per-car special-case code unless a real hardware architecture requires a distinct subsystem (for example, electric motors versus an ICE).

## 2. Coordinate system and units
Use SI internally: metres, kilograms, seconds, newtons, pascals, radians, kg·m², joules and watts. Define vehicle axes once (for example +X forward, +Y left, +Z up) and document all signs. Convert to degrees, km/h, psi, rpm and display units only in UI/reporting layers.

## 3. Data schema
Each parameter should carry:
- stable key and human-readable name
- value and unit
- source URL/document and exact page/section
- variant/model year
- confidence (A/B/C/U)
- uncertainty/range where known
- date collected
- notes and dependencies

Do not replace unknown values with plausible-looking constants. If a temporary placeholder is essential to get a prototype running, label it `PLACEHOLDER_NOT_VALIDATED`, isolate it, and prevent it from being presented as real data.

## 4. Core components
- Rigid body and mass properties: mass, CG, inertia tensor.
- Suspension: four corner models, kinematics, spring/damper, anti-roll bar, bump stops, unsprung mass.
- Tyres: normal load, slip angle, slip ratio, combined slip, aligning moment, relaxation, thermal and wear state.
- Powertrain: ICE torque map or electric motor map, rotational inertia, throttle, clutch, gearbox, final drive, differential and losses.
- Brakes: hydraulic model, torque, bias, ABS if equipped, thermal state.
- Aero: drag/downforce and balance versus speed, ride height and configuration.
- Contact/track: road geometry, normals, friction, roughness, elevation, banking, kerbs and wetness.
- Environment: air density, temperature, wind, rain and lighting.

## 5. Fixed-step simulation
Physics must run at a fixed timestep independent of render FPS. Record the timestep and solver configuration with every test. Run timestep-convergence tests before changing integration settings. Use stable integration and explicit contact handling; don't hide instability with extra damping or visual smoothing.

## 6. Test evidence
Every engineering test must contain a theory, initial conditions, inputs, expected response, measured output, graph, error metric, interpretation and pass/fail. Keep raw telemetry immutable. A code change that affects physics should rerun relevant regression tests.

## 7. Build and setup identity
A build is a set of installed components. A setup is the adjustment state of those components. Save both separately. Each lap record stores build ID, setup hash, track/layout version, weather, tyre state, sim version and physics-data version.

## 8. First implementation gate
Do not begin implementing all thirteen cars. Complete the MX-5 Cup baseline, make its test track repeatable, validate the core tyre/vehicle model, and only then add the GR86 Cup as a comparison vehicle.
