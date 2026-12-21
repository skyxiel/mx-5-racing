# The MX-5 Driving Simulator — project bible

> The owner's master document, pasted in chat on 2026-12-21. Cite it as **BIB §part.section**.
>
> - **How it relates to the other briefs.** It sets the long-term scope: the 18-car roster, the disciplines, tracks, weather, audio, Obsidian and workflow. `PROJECT_BRIEF.md` (PB), `MODIFICATION_BRIEF.md` (MB) and `PHASE_2_BRIEF.md` (P2) stay binding for the current work.
> - **The vehicle selection.** The owner's later "vehicle selection and research additions" note is the binding selection. It is in `docs/VEHICLE_ROSTER_SELECTION.md`.
> - **The research pack.** The owner's research pack is in `research/vehicle_research_pack/`.
> - **Conflicts the director flagged for the owner (2026-12-21):**
>   - **Physics language.** BIB §2.1 says C++ physics; ADR-030 moved the physics to C# at the owner's request (PB), and the C# library works and is tested.
>   - **Real circuits.** The real circuits in BIB §11.1 need their licensing checked first; BIB says so itself.
>
> The full text follows.

---

# THE MX-5 DRIVING SIMULATOR
## Master Project Bible, Chief Engineer Brief, Development Roadmap and Vehicle Research Specification

**Project role:** Chief Engineer, Technical Director, Lead Developer, Research Manager, Test Engineer and Project Coordinator.

**Primary objective:** Build a highly realistic, engineering-led driving simulator, beginning with a modern Mazda MX-5 Cup car. Expand it into a multi-discipline driving simulator with circuit racing, rally, endurance, hillclimb, autocross and drifting.

**Development philosophy:** Build a technically credible simulator first. Expand the experience only when the underlying physics, testing systems and software architecture can support it.

---

# PART 1 — UNDERSTAND THE PROJECT

## 1.1 What we are actually building

This is not intended to be a conventional arcade racing game.

The goal is to create a realistic driving simulator in which vehicle behaviour emerges from the underlying engineering model. The player should be able to understand how a car behaves, learn to drive it quickly, experiment with modifications, compare setups, study telemetry and develop an understanding of vehicle dynamics.

The project should combine:

- Realistic vehicle dynamics.
- Realistic tyre behaviour.
- Detailed suspension modelling.
- Engine and drivetrain simulation.
- Accurate braking and steering behaviour.
- Realistic wet and dry conditions.
- Detailed vehicle setup and modifications.
- Engineering telemetry.
- Repeatable testing.
- Time trials and ghost comparisons.
- Multiple driving disciplines.
- High-quality but performance-conscious presentation.
- A development process that teaches the project owner engineering and programming.

The simulator should eventually support multiple vehicles, tracks, surfaces, weather conditions and disciplines through a common physics architecture.

**The most important rule: do not sacrifice physics quality to make development appear faster.**

If a vehicle is sliding, it should be because the physics produces that behaviour. If a vehicle is difficult to control, investigate why. Do not introduce arbitrary grip multipliers, scripted drift assistance or fake handling bonuses to make the game feel better.

A simplified model is acceptable during early development, but its limitations must be documented.

## 1.2 The development hierarchy

Work in this order:

1. Make the existing project understandable and reproducible.
2. Make one MX-5 Cup car drive reliably.
3. Make its physics technically credible.
4. Build a repeatable testing and telemetry system.
5. Create the complete MX-5 Cup time-trial experience.
6. Build a real vehicle setup and modification system.
7. Add rain and environmental physics.
8. Improve tracks, visuals, audio and presentation.
9. Add other vehicles and disciplines.
10. Expand the world and add advanced features.

Do not start building six disciplines simultaneously.

The MX-5 is the foundation for the entire project. Its physics architecture should be designed to support other vehicles, but the first implementation must remain focused.

---

# PART 2 — TECHNICAL ARCHITECTURE

## 2.1 Technology

The intended architecture is:

| Technology | Responsibility |
|---|---|
| Godot 4.8 | Game engine, rendering, input, camera, UI, audio and gameplay |
| C++ | Core vehicle physics and performance-critical simulation |
| Python | Engineering calculations, analysis, testing, telemetry and graphs |
| Obsidian | Project knowledge base, research, engineering decisions and task management |
| Git | Source control, branches, history and version management |

Do not assume that every component has already been implemented correctly. Audit the existing repository before changing its architecture.

### Godot responsibilities

Godot should handle:

- Rendering.
- Vehicle model presentation.
- Camera systems.
- Input devices.
- Steering wheel and controller support.
- UI.
- Menus.
- Track presentation.
- Audio playback.
- Weather visuals.
- Time-of-day visuals.
- Game modes.
- Lap timing.
- Ghost playback.
- Vehicle selection.
- Setup screens.
- Saving and loading.
- User-facing telemetry displays.

Godot should not become the source of truth for complicated vehicle dynamics if those calculations belong in the C++ physics engine.

### C++ responsibilities

The independent physics library should handle:

- Vehicle rigid-body dynamics.
- Suspension.
- Tyre forces.
- Wheel rotation.
- Engine behaviour.
- Gearbox behaviour.
- Differential behaviour.
- Brake forces.
- Steering geometry.
- Aerodynamics.
- Contact with the road.
- Weight transfer.
- Environmental physics.
- Vehicle temperatures where implemented.
- Physics integration.
- Vehicle state output.
- Physics diagnostics.

Keep the physics engine modular. Each subsystem should have clearly defined inputs, outputs, units and responsibilities.

### Python responsibilities

Use Python for:

- Vehicle specification calculations.
- Parameter conversion.
- Physics experiments.
- Analytical calculations.
- Test automation.
- Telemetry processing.
- Graph generation.
- Parameter fitting.
- Comparison between theoretical and simulated results.
- Regression testing.
- Engineering reports.
- Data visualisation.

Python should help us understand the physics rather than replace the real-time C++ engine.

---

# PART 3 — ENGINEERING RULES

These are mandatory throughout the project.

## 3.1 Units and coordinate systems

Use SI units internally.

- Distance: metres.
- Mass: kilograms.
- Time: seconds.
- Speed: metres per second.
- Force: newtons.
- Torque: newton-metres.
- Power: watts.
- Angles: radians internally.
- Angular velocity: radians per second.
- Temperature: degrees Celsius for presentation, with appropriate internal calculations.
- Pressure: pascals or clearly documented pressure units.

Document:

- Vehicle coordinate system.
- World coordinate system.
- Positive and negative axes.
- Rotation conventions.
- Wheel numbering.
- Suspension sign conventions.
- Steering sign conventions.
- Force application points.

Do not allow one subsystem to assume a different coordinate convention from another.

## 3.2 Research and accuracy

Every important parameter must have a source or an explicit uncertainty classification.

Use these categories:

**Verified:** Supported by a trustworthy source or direct measurement.

**Calculated:** Derived from known measurements using a documented equation.

**Estimated:** A reasonable engineering estimate, with its assumptions stated.

**Unknown:** Not currently established.

**Calibrated:** Adjusted using measured or trusted reference behaviour, with the calibration method documented.

Never present estimated data as manufacturer data.

Never fabricate a tyre coefficient, suspension rate, inertia value or engine torque curve just to complete a configuration file.

When exact specifications are unavailable:

1. Find the best available primary source.
2. Search technical documents and homologation information.
3. Record the source and its date.
4. Explain what is missing.
5. Use a clearly labelled provisional value only when necessary.
6. Design the parameter so it can be replaced later.

## 3.3 Preserve existing work

Before modifying the repository:

- Inspect the full project structure.
- Identify working systems.
- Identify unfinished systems.
- Identify duplicate implementations.
- Identify test coverage.
- Identify dependencies.
- Identify existing documentation.
- Identify the current physics implementation.
- Identify how Godot communicates with C++.

Do not delete the old C++ physics folder without explicit approval.

Do not rewrite working systems merely because a different architecture looks cleaner.

Prefer small, testable changes.

## 3.4 No fake completion

A feature is not complete because:

- Its menu exists.
- Its model exists.
- A placeholder calculation exists.
- It compiles.
- It looks visually convincing.
- Documentation has been written.

A feature is complete only when its acceptance criteria have been met and the relevant tests have passed.

Separate these statuses:

- Implemented.
- Compiles.
- Functionally working.
- Tested.
- Validated against engineering expectations.
- Ready for release.

---

# PART 4 — THE MAIN VEHICLE: MODERN MAZDA MX-5 CUP

## 4.1 The baseline car

The central development vehicle is the modern ND-generation Mazda MX-5 Cup.

The exact model year and specification must be frozen before the detailed vehicle model is considered final.

Do not mix road-car, older Cup-car and newer Cup-car specifications.

The initial reference is the modern 2.0-litre MX-5 Cup specification.

### Known reference information

| Component | Reference information |
|---|---|
| Base platform | Mazda ND-generation MX-5 |
| Engine | 2.0-litre SKYACTIV-G four-cylinder |
| Published engine output | 181 hp |
| Engine limit | 7,500 RPM |
| ECU | Bosch Motorsport race ECU |
| Gearbox | SADEV sequential six-speed |
| Differential | Sealed limited-slip differential |
| Front anti-roll bar | Adjustable Flis Performance |
| Rear anti-roll bar | Stock rear bar |
| Dampers | Penske Racing adjustable |
| Springs | Racing springs and helper springs |
| Tyres | Michelin 215/40 R17 |
| Wheels | Rays forged wheels |
| Front brakes | Brembo Racing four-piston calipers |
| Brake discs | Floating, ventilated racing discs |
| Brake lines | Goodridge |
| Data system | AIM |
| Safety | Racing roll cage, harnesses and window nets |

The published specification includes additional cooling, drivetrain and motorsport equipment. Research the full specification rather than treating this table as exhaustive.

Official starting sources:

- https://www.mx-5cup.com/about/mx5-car-info
- https://www.mx-5cup.com/about
- https://www.mazdamotorsports.com/get-started/mx-5-cup-car/
- https://www.flisperformance.com/

## 4.2 Build a complete vehicle parameter register

Create a central specification file containing every parameter used by the vehicle model.

Include:

### Chassis

- Total mass.
- Sprung mass.
- Unsprung mass at each corner.
- Wheelbase.
- Front track width.
- Rear track width.
- Centre-of-gravity height.
- Longitudinal centre-of-gravity position.
- Lateral centre-of-gravity position.
- Roll inertia.
- Pitch inertia.
- Yaw inertia.
- Chassis dimensions.
- Weight distribution.

### Engine

- Engine displacement.
- Cylinder configuration.
- Maximum RPM.
- Idle RPM.
- Torque curve.
- Power curve.
- Engine inertia.
- Throttle response.
- Engine braking.
- Friction losses.
- Cooling behaviour.
- Oil temperature where modelled.
- Intake and exhaust characteristics where relevant.

### Transmission

- Gear ratios.
- Final drive.
- Gearbox efficiency.
- Shift time.
- Rotational inertia.
- Clutch characteristics.
- Differential properties.

### Suspension

- Spring rates.
- Damper settings.
- Motion ratios.
- Anti-roll bar properties.
- Suspension travel.
- Bump-stop characteristics.
- Ride height.
- Camber.
- Toe.
- Caster.
- Roll centre geometry.
- Unsprung mass.

### Tyres

- Tyre manufacturer and model.
- Tyre size.
- Construction.
- Compound.
- Vertical stiffness.
- Lateral force characteristics.
- Longitudinal force characteristics.
- Slip-angle response.
- Slip-ratio response.
- Load sensitivity.
- Camber sensitivity.
- Combined-slip behaviour.
- Temperature sensitivity.
- Pressure sensitivity.
- Relaxation length.
- Aligning torque.

### Brakes

- Caliper configuration.
- Disc dimensions.
- Brake pad properties.
- Front/rear brake distribution.
- Pedal ratio.
- Master-cylinder characteristics.
- Brake cooling.
- Brake temperature model.

### Aerodynamics

- Drag coefficient.
- Frontal area.
- Lift/downforce coefficients.
- Aerodynamic balance.
- Ride-height sensitivity where supported.

Any unknown values must remain clearly identified.

---

# PART 5 — THE PHYSICS ENGINE

The physics engine is the most important technical component of the entire project.

## 5.1 Vehicle rigid-body dynamics

The vehicle must eventually support six degrees of freedom:

- Longitudinal movement.
- Lateral movement.
- Vertical movement.
- Roll.
- Pitch.
- Yaw.

Model the vehicle's mass, centre of gravity and inertia correctly.

The physics should produce:

- Acceleration.
- Braking.
- Cornering.
- Weight transfer.
- Pitch under braking.
- Squat under acceleration.
- Body roll.
- Yaw response.
- Combined manoeuvres.

Avoid treating the vehicle as a simple point mass.

The chassis and wheel dynamics need to interact.

## 5.2 Tyre model

Tyres are one of the largest sources of realism in the project.

The tyre model must support:

- Vertical load.
- Slip angle.
- Slip ratio.
- Camber.
- Load sensitivity.
- Combined lateral and longitudinal slip.
- Lateral force.
- Longitudinal force.
- Aligning torque.
- Relaxation length.
- Pressure.
- Temperature.
- Wear.
- Surface interaction.

Start with a stable, documented tyre model.

Investigate the Pacejka Magic Formula and other established tyre models. Do not assume that obtaining the equation is equivalent to obtaining the correct coefficients.

A realistic tyre model requires suitable parameters and calibration data.

The tyre system must support different compounds and different vehicle categories without arbitrary handling bonuses.

## 5.3 Suspension

The suspension system must simulate all four corners independently.

Include:

- Springs.
- Dampers.
- Anti-roll bars.
- Suspension travel.
- Motion ratios.
- Bump stops.
- Helper springs.
- Ride height.
- Camber change.
- Toe change.
- Caster.
- Roll centres.
- Unsprung mass.
- Wheel movement.
- Suspension geometry.

Eventually support adjustable damper clicks, spring changes, anti-roll bar settings, ride height and alignment.

The suspension model must interact with tyre loads and chassis movement.

## 5.4 Weight transfer

Model:

- Longitudinal load transfer.
- Lateral load transfer.
- Pitch.
- Roll.
- Individual wheel loads.
- Suspension geometry effects.

Do not simply distribute a fixed amount of grip between the wheels.

Weight transfer must influence the tyres through their vertical loads and load-sensitive force response.

## 5.5 Engine and drivetrain

The engine model must include:

- RPM.
- Torque curve.
- Power curve.
- Throttle input.
- Engine inertia.
- Engine braking.
- Friction losses.
- Gear-dependent behaviour.
- Cooling and temperature where implemented.

The drivetrain must include:

- Clutch.
- Sequential six-speed gearbox.
- Gear ratios.
- Final drive.
- Gear changes.
- Shift time.
- Drivetrain efficiency.
- Differential.
- Rotational inertia.

The limited-slip differential needs to support realistic acceleration and deceleration behaviour.

Eventually model preload, locking behaviour, torque distribution and thermal behaviour.

## 5.6 Brakes

The braking model should include:

- Brake pedal input.
- Master cylinder.
- Pedal ratio.
- Hydraulic pressure.
- Caliper properties.
- Disc properties.
- Pad friction.
- Brake torque.
- Front/rear distribution.
- Brake temperature.
- Brake cooling.
- Wheel locking.

Do not add ABS to hide an incorrectly configured braking model.

The current braking test reports a 60–0 stopping distance approximately 33% longer than expected without ABS. Investigate the cause before changing brake force or adding assistance.

## 5.7 Wheel rotation

Each wheel must have its own angular velocity and rotational inertia.

Include:

- Drive torque.
- Brake torque.
- Tyre torque.
- Wheel angular acceleration.
- Wheel speed.
- Wheel locking.
- Wheelspin.
- Contact forces.

The wheel model must interact with suspension and tyre behaviour.

## 5.8 Aerodynamics

Include:

- Drag.
- Downforce or lift.
- Aerodynamic balance.
- Speed-dependent aerodynamic forces.
- Ride-height sensitivity where supported.

Do not invent a downforce value for the MX-5.

## 5.9 Road and track contact

Support:

- Track height.
- Surface normals.
- Elevation.
- Banking.
- Road camber.
- Kerbs.
- Roughness.
- Surface friction.
- Collision.
- Contact stability.

Road geometry and collision geometry must agree.

## 5.10 Environmental physics

Eventually support:

- Ambient temperature.
- Track temperature.
- Air density.
- Wind.
- Rainfall.
- Wetness.
- Surface water.
- Tyre temperature.
- Tyre pressure.
- Brake temperature.

Rain is the first major environmental priority because it will help test the tyre model.

## 5.11 Steering and force feedback

The steering system must support:

- Steering ratio.
- Rack behaviour.
- Ackermann geometry.
- Caster.
- Steering friction.
- Self-aligning torque.
- Tyre feedback.
- Steering-wheel rotation.
- Force feedback.

Force feedback must be generated from the simulated vehicle state.

Do not create artificial steering effects that contradict the physics.

Investigate the existing force-feedback delay. Measure latency, update frequency, thread scheduling and any communication delay between the physics engine and input device.

## 5.12 Numerical integration

Use a fixed physics timestep independent of rendering frame rate.

Begin with a stable fixed-step integration method, such as semi-implicit Euler, then compare suitable alternatives where necessary.

Investigate:

- Numerical stability.
- Solver accuracy.
- Contact stability.
- Low-speed behaviour.
- Timestep convergence.
- Precision.
- Threading.
- Repeatability.

Never change the physics timestep to hide an underlying bug without documenting the reason.

---

# PART 6 — EXISTING BUGS AND ENGINEERING INVESTIGATIONS

These are known problems from the existing project. Do not forget them or silently remove them from the task register.

| Issue | Required investigation |
|---|---|
| Cup tyre grip is still a placeholder | Replace with a properly documented and calibrated tyre model |
| Track tyre appears to have less grip than road tyre | Investigate the parameters and test conditions |
| 60–0 braking test is around 33% too long | Diagnose brake torque, tyre grip, mass, gearing, test setup and other possible causes |
| KL-047: driven wheels oscillate at very low speed | Investigate drivetrain, differential, tyre contact and numerical stability |
| Vehicle rolls backwards around 5.7 mm after stopping | Determine whether this is physical settling, drivetrain behaviour, numerical drift or a test-measurement issue |
| Wheel goes light test | Decide whether the result is physically plausible before classifying it as a bug |
| Force-feedback delay | Measure and investigate latency and update architecture |
| Steep patch at one junction | Inspect track geometry, elevation and surface continuity |
| Buildings have poor collision | Add suitable collision geometry |
| Trees have poor collision | Add efficient collision geometry |
| Kerbs appear flat or low resolution | Investigate mesh, UVs, materials, textures and normals |
| Track visibility is poor | Improve road visibility and environmental presentation |
| Time-trial reference is shared incorrectly | Separate records by car, setup, track and conditions |

Every issue must have:

1. A unique ID.
2. A clear description.
3. A reproduction procedure.
4. A hypothesis.
5. A test.
6. Measured results.
7. A diagnosis.
8. A proposed fix.
9. A regression test.
10. A final status.

Do not simply modify code until the issue disappears. Understand the cause.

---

# PART 7 — VEHICLE MODIFICATIONS AND SETUP SYSTEM

The MX-5 must support three initial configurations:

1. Stock MX-5 Cup.
2. Drift-focused MX-5.
3. Race-focused MX-5.

These must use the same underlying physics engine.

## 7.1 Stock Cup configuration

The stock configuration is the reference.

It must represent the selected real-world Cup specification.

The player should be able to restore it at any time.

## 7.2 Drift-focused MX-5

The drift build should be designed around actual mechanical changes.

Potential modification categories:

- Steering geometry.
- Steering angle.
- Suspension geometry.
- Spring rates.
- Damper settings.
- Ride height.
- Camber.
- Toe.
- Differential.
- Engine torque characteristics.
- Cooling.
- Tyres.
- Wheels.
- Brake setup.

The build must demonstrate drifting through the physics engine.

Do not add a drift mode that artificially increases slip angle or reduces grip.

Test sustained drifting, transitions, stability, steering response, throttle response and recovery.

## 7.3 Race-focused MX-5

The race build should prioritise circuit performance.

Potential categories:

- Suspension.
- Tyres.
- Brake pads.
- Brake cooling.
- Differential.
- Gear ratios.
- Engine performance where regulations allow.
- Aero.
- Weight.
- Ballast.
- Alignment.

Every modification must have physical consequences.

For example, changing a tyre should affect grip, temperature behaviour, wear and other relevant characteristics.

## 7.4 Setup interface

The setup screen must display:

- Setting name.
- Description.
- Units.
- Minimum value.
- Maximum value.
- Adjustment increment.
- Current value.
- Installed component.
- Available adjustment range.
- Engineering explanation.

Only display adjustments permitted by the installed components.

## 7.5 Build management

Support:

- Save.
- Load.
- Duplicate.
- Rename.
- Delete.
- Restore stock.
- Compare two builds.
- Display installed parts.
- Display changed settings.
- Display predicted performance effects.
- Display measured performance effects.

Do not confuse predicted performance with measured performance.

## 7.6 Component compatibility

Build a compatibility system that checks:

- Required components.
- Conflicting components.
- Vehicle restrictions.
- Installation requirements.
- Performance implications.
- Physical compatibility.

A component should have real properties rather than being a cosmetic unlock.

---

# PART 8 — GAME MODES AND DISCIPLINES

The game is primarily focused on time trials and learning to drive.

Each discipline should have its own rules, physics requirements, vehicle classes, tracks, scoring and progression.

Do not implement every mode at once.

## 8.1 Circuit time trial — FIRST PRIORITY

The MX-5 Cup circuit time trial is the first complete game mode.

Required features:

- Vehicle selection.
- Track selection.
- Setup selection.
- Practice session.
- Time-trial session.
- Lap timing.
- Sector timing.
- Personal best.
- Previous lap.
- Best session.
- Ghost comparison.
- Track-specific records.
- Setup-specific records.
- Weather selection when implemented.
- Small lap-result banner.

The player should be able to compare different setups fairly.

A record must store:

- Vehicle.
- Vehicle specification.
- Build.
- Setup.
- Track.
- Track layout.
- Track version.
- Weather.
- Surface condition.
- Simulation version.
- Lap time.
- Sector times.
- Date.
- Telemetry reference.

A different setup should not silently overwrite the record for the original setup.

## 8.2 Rally

Rally should eventually have three distinct car classes:

- Historic 1980s rally car.
- Slower modern rally car.
- Faster modern rally car.

The driving environment should include:

- Point-to-point stages.
- Gravel.
- Tarmac.
- Loose surfaces.
- Variable surface grip.
- Elevation changes.
- Jumps and uneven surfaces where appropriate.
- Different tyre choices.
- Stage timing.
- Penalties.
- Stage records.
- Ghosts or replay comparisons.

The physics requirements are different from circuit racing.

Investigate:

- Loose-surface tyre behaviour.
- Surface deformation only if technically justified.
- Wheel travel.
- Suspension impacts.
- Four-wheel-drive behaviour.
- Differential behaviour.
- Weight transfer on uneven ground.
- Braking on loose surfaces.
- Grip transitions between surfaces.

## 8.3 Ten-lap endurance time trial

This is not initially a full multiplayer endurance race.

It is a ten-lap challenge focused on consistency and vehicle management.

Include:

- Ten consecutive timed laps.
- Total time.
- Average lap time.
- Best lap.
- Worst lap.
- Lap-to-lap consistency.
- Tyre temperature.
- Tyre wear where implemented.
- Brake temperature.
- Fuel usage where implemented.
- Vehicle condition where implemented.

The player should learn that a fast first lap is not necessarily the best ten-lap performance.

## 8.4 Hillclimb

A point-to-point sprint up a hill.

Include:

- Elevation.
- Gradient.
- Surface changes.
- Tight corners.
- Faster sections.
- Braking zones.
- Split timing.
- Total time.
- Ghost comparison.
- Vehicle-specific records.

Hillclimb cars may have very different power, weight and aerodynamic characteristics.

## 8.5 Autocross

A short course made from cones.

Include:

- Slaloms.
- Tight turns.
- Direction changes.
- Acceleration zones.
- Braking zones.
- Penalties.
- Cone collisions.
- Course boundaries.
- Fast reset.
- Timed runs.
- Best run.
- Ghost comparison.

Prioritise vehicle responsiveness, low-speed handling and precision.

## 8.6 Drift

Drifting should become a dedicated discipline after the underlying tyre, steering, drivetrain and differential physics are reliable.

Include:

- Sustained drift.
- Drift angle.
- Speed.
- Line.
- Transitions.
- Proximity.
- Stability.
- Scoring.
- Practice areas.
- Drift-specific setups.

Do not use arbitrary score multipliers to make a poor drift model look convincing.

## 8.7 Parking challenges

Parking is a separate driving mini-game rather than a main motorsport discipline.

Include:

- Parallel parking.
- Reverse parking.
- Tight spaces.
- Cones.
- Precision.
- Penalties.
- Timed challenges.
- Quick resets.

Begin with one small parking area.

Use the same underlying steering, braking, low-speed drivetrain and collision systems.

---

# PART 9 — REAL-WORLD VEHICLE REFERENCE ROSTER

## Important instructions for all vehicle research

The following 18 cars are the initial reference roster.

They are not all immediate development tasks.

The first vehicle to implement and validate is the Mazda MX-5 Cup.

For every vehicle, Claude must eventually create a complete vehicle specification dossier.

Each dossier must contain:

1. Exact make, model and year.
2. Exact competition specification.
3. Engine architecture.
4. Engine displacement.
5. Published power.
6. Published torque.
7. RPM limit where known.
8. Gearbox.
9. Gear ratios where available.
10. Drivetrain.
11. Differential configuration.
12. Vehicle mass.
13. Weight distribution where available.
14. Wheelbase.
15. Track widths.
16. Suspension architecture.
17. Spring and damper specifications where available.
18. Steering system.
19. Brake configuration.
20. Tyre dimensions and compound.
21. Wheel dimensions.
22. Aerodynamic package.
23. Fuel capacity where relevant.
24. Cooling systems.
25. Motorsport safety equipment.
26. Competition history.
27. Intended driving characteristics.
28. Known setup adjustments.
29. Reliable source links.
30. Missing or uncertain information.

Where information is unavailable, say so.

Do not invent a complete specification simply because the simulator requires one.

The per-car reference entries (A1 Mazda MX-5 Cup; A2 Toyota GR86 Cup; A3 Porsche 718 Cayman GT4 Clubsport; B1 Lancia Delta Integrale; B2 Ford Fiesta Rally3; B3 Škoda Fabia RS Rally2; C1 MX-5 Cup endurance; C2 Porsche 911 GT3 R (992); C3 BMW M4 GT3 EVO; D1 Subaru WRX STI hillclimb build; D2 Peugeot 208 T16 Pikes Peak; D3 Volkswagen ID.R; E1 Mazda MX-5 ND; E2 Honda S2000; E3 Subaru BRZ tS; F1 Nissan Silvia S15 Formula Drift; F2 Toyota GR86 D1GP drift car; F3 2026 Ford Mustang RTR Spec 5-FD) each give the owner's published reference figures, the reason the car is included, its engineering priorities and starting sources.

> **Director note.** The full per-car text is kept in the owner's research pack, `research/vehicle_research_pack/Vehicles/*.md`, which follows the same structure. The **binding car choices** are those in the owner's later selection, `docs/VEHICLE_ROSTER_SELECTION.md`. That selection replaces the Fiesta Rally3 with the GR Yaris Rally2, the Delta 8V with the 1992 16V, the WRX STI with the 2024 F-150 Lightning SuperTruck, and the S2000 and BRZ tS with the 2024 BRZ and 2022 GR86 / 2022 MX-5 ND.

---

# PART 10 — VEHICLE ARCHITECTURE FOR ALL DISCIPLINES

The simulator must eventually support different vehicle architectures without creating a separate physics engine for every car.

Build a shared vehicle framework.

Each vehicle should define:

- Chassis.
- Mass properties.
- Engine.
- Drivetrain.
- Gearbox.
- Differential.
- Suspension.
- Steering.
- Tyres.
- Brakes.
- Aerodynamics.
- Cooling.
- Electronics where appropriate.

A vehicle configuration should be data-driven.

The same physics code should be capable of handling:

- Front-engine rear-wheel drive.
- Mid-engine rear-wheel drive.
- Rear-engine rear-wheel drive.
- Front-engine front-wheel drive.
- Four-wheel drive.
- Naturally aspirated engines.
- Turbocharged engines.
- Electric powertrains.
- Sequential gearboxes.
- Manual gearboxes.
- Dual-clutch gearboxes.

Do not create a huge generic system before it is needed. Build the architecture around the MX-5, then generalise it when the next vehicle genuinely requires additional capability.

## 10.1 Vehicle development order

1. MX-5 Cup.
2. MX-5 road-car comparison.
3. GR86 Cup.
4. Rally3 car.
5. Rally2 car.
6. Historic rally car.
7. Autocross vehicles.
8. Endurance GT cars.
9. Hillclimb vehicles.
10. Drift competition cars.
11. Electric hillclimb vehicle.

This is an indicative order, not permission to begin every vehicle immediately.

---

# PART 11 — TRACKS AND ENVIRONMENTS

## 11.1 Initial tracks

The following circuits are required as familiar reference locations:

1. Brands Hatch Indy.
2. Brands Hatch GP.
3. Silverstone.

Brands Hatch Indy and Brands Hatch GP must be separate layouts.

The track system should support:

- Multiple layouts.
- Track versions.
- Elevation.
- Banking.
- Surface type.
- Friction.
- Kerbs.
- Road geometry.
- Collision.
- Track limits.
- Start/finish lines.
- Sector timing.
- Driving lines.
- Pit areas where appropriate.
- Track-specific records.

Investigate available track data and licensing before using real-world assets.

Do not assume that a publicly visible track map, laser scan, photograph or 3D model is free to reuse.

## 11.2 Existing first test track

Improve the current test track before building lots of new environments.

Known improvements:

- Fix the steep patch at the junction.
- Improve vertical detail.
- Improve road visibility.
- Improve road edges.
- Improve road markings.
- Improve kerbs.
- Improve texture quality.
- Improve collision.
- Improve trees.
- Improve buildings.

## 11.3 Open-world environment

The open world already exists but needs substantial improvement.

Improve:

- Tree variety.
- Tree models.
- Foliage.
- Silhouettes.
- Materials.
- Building models.
- Building placement.
- Building collision.
- Road quality.
- Environmental detail.

Keep a coherent visual style.

The world should not become visually expensive without a clear benefit.

## 11.4 Full-screen map

The current minimap should remain.

Add a full-screen navigation map that works like an in-car sat-nav.

Include:

- Road layout.
- Player position.
- Vehicle direction.
- Route markers.
- Points of interest.
- Zoom.
- Toggle.
- Return-to-driving function.

---

# PART 12 — WEATHER AND DAY/NIGHT

## 12.1 Rain

Rain is the first weather feature to implement.

It must be both visual and physical.

Include:

- Rain intensity.
- Wet road appearance.
- Surface wetness.
- Reduced grip based on a documented surface model.
- Braking changes.
- Acceleration changes.
- Cornering changes.
- Tyre interaction.
- Spray.
- Wet reflections.
- Track temperature effects where supported.

The wet road must look consistent with its simulated physical condition.

Do not apply an arbitrary universal grip multiplier and call it a realistic wet-weather model.

Build controlled tests:

1. Dry.
2. Light rain.
3. Moderate rain.
4. Heavy rain.

Measure:

- Braking distance.
- Acceleration.
- Cornering response.
- Wheelspin.
- Slip angle.
- Tyre forces.
- Lap time.

## 12.2 Day/night

Eventually support:

- Day.
- Sunset.
- Night.
- Sunrise.
- Changing sunlight.
- Headlights.
- Track lights.
- Environmental lighting.
- Configurable time.

Keep this separate from the core vehicle physics work.

---

# PART 13 — USER INTERFACE AND CAMERA

## 13.1 First-person cockpit

The first-person camera must show the actual cockpit.

Include:

- Steering wheel.
- Dashboard.
- Interior.
- Appropriate camera movement.
- Correct driver position.

Remove unnecessary duplicate HUD information in cockpit mode.

In particular, do not show duplicate speed, pedals or driving indicators if they are already represented by the physical dashboard.

Other camera views can remain.

## 13.2 Lap results

Lap results should be a small banner at the top or side of the screen.

Display:

- Lap time.
- Personal-best status.
- Difference from personal best.
- Sector results where useful.

Do not use a giant full-screen popup after every lap.

## 13.3 UI improvements

Review the complete user interface.

Prioritise:

- Readability.
- Clear menus.
- Consistent design.
- Controller support.
- Steering wheel support.
- Clear setup information.
- Minimal driving HUD.
- Responsive menus.

Do not spend excessive time polishing menus while physics bugs remain unresolved.

---

# PART 14 — AUDIO

Add vehicle audio that responds to physical vehicle state.

Include:

- Engine idle.
- Acceleration.
- Deceleration.
- RPM response.
- Gear changes.
- Exhaust.
- Tyre noise.
- Tyre slip.
- Braking.
- Road surface.
- Suspension impacts.

Audio should respond to the simulated engine and vehicle state, not simply play a generic acceleration sound.

A music radio can be considered later.

If added, it should support:

- Stations.
- Playlists.
- Selection.
- Volume.
- On/off.
- Properly licensed or original music.

---

# PART 15 — TELEMETRY AND ENGINEERING TESTING

This is a major part of the project.

Build a proper engineering test environment.

## 15.1 Telemetry channels

Record as many relevant channels as the physics engine supports:

- Speed.
- RPM.
- Gear.
- Throttle.
- Brake.
- Steering.
- Individual wheel speeds.
- Tyre slip.
- Tyre forces.
- Suspension travel.
- Longitudinal acceleration.
- Lateral acceleration.
- Vertical acceleration.
- Yaw rate.
- Roll.
- Pitch.
- Vehicle position.
- Engine temperature.
- Tyre temperature.
- Brake temperature.
- Fuel usage.
- Environmental conditions.

## 15.2 Required tests

Each test must have:

- Theory.
- Equations.
- Initial conditions.
- Inputs.
- Expected output.
- Simulated output.
- Graphs.
- Error calculation.
- Interpretation.
- Pass/fail status.
- Limitations.

Required tests:

1. Static equilibrium.
2. Suspension compression.
3. Engine torque.
4. Gearbox ratios.
5. Differential behaviour.
6. Tyre slip.
7. Combined tyre slip.
8. Acceleration.
9. Braking.
10. Constant-radius cornering.
11. Steering transients.
12. Kerb interaction.
13. Timestep convergence.
14. Repeatability.
15. Wet braking.
16. Wet cornering.
17. Drift stability.
18. Wheel stability.
19. Force-feedback latency.

## 15.3 Engineering graphs

Use Python to generate graphs such as:

- Engine torque versus RPM.
- Power versus RPM.
- Tyre force versus slip angle.
- Tyre force versus slip ratio.
- Tyre load versus grip.
- Suspension travel versus time.
- Brake pressure versus deceleration.
- Speed versus time.
- Steering angle versus yaw rate.
- Lateral acceleration versus speed.
- Tyre temperature versus time.
- Lap-time comparison.
- Sector-time comparison.

Graphs should have labelled axes, units, legends and clear explanations.

---

# PART 16 — GHOSTS, TIME TRIALS AND RECORDS

Build a reliable ghost system.

Support:

- Personal best.
- Previous lap.
- Best session.
- Build-specific best.
- Setup-specific best.
- Track-specific best.
- Weather-specific best where appropriate.

Each ghost should be associated with the exact vehicle, build, setup, track version and conditions.

Do not compare two runs as though they were equivalent if the vehicle configurations are different.

Eventually support:

- Racing line comparison.
- Braking points.
- Turn-in points.
- Apex comparison.
- Exit speed.
- Sector analysis.

A ghost should be useful for learning, not just a moving car model.

---

# PART 17 — DEVELOPMENT AND TESTING WORKFLOW

## 17.1 First action: audit the existing project

Do not begin by rewriting the game.

First inspect:

- Full repository.
- Godot project.
- C++ physics library.
- Python scripts.
- Build system.
- Tests.
- Documentation.
- Assets.
- Current vehicle.
- Current track.
- Current input system.
- Existing bugs.

Produce an audit report.

It must distinguish:

- Working.
- Partially working.
- Broken.
- Placeholder.
- Missing.
- Unknown.

## 17.2 Establish a reproducible build

Document:

- Required software.
- Compiler.
- Build commands.
- Godot version.
- Python dependencies.
- Test commands.
- Expected outputs.
- Known warnings.

A new developer should be able to clone the repository and follow the instructions.

## 17.3 Development task format

Every substantial task must have:

**Task ID**

**Name**

**Purpose**

**Current state**

**Dependencies**

**Files affected**

**Engineering explanation**

**Implementation plan**

**Acceptance criteria**

**Tests**

**Expected outputs**

**Actual outputs**

**Known limitations**

**Next task**

## 17.4 Work in small stages

For each feature:

1. Explain the engineering problem.
2. Research it.
3. Identify the relevant equations.
4. Plan the implementation.
5. Make a small change.
6. Compile.
7. Run tests.
8. Analyse results.
9. Document the outcome.
10. Update the project roadmap.

Do not make huge unreviewable changes.

---

# PART 18 — OBSIDIAN KNOWLEDGE BASE

Obsidian is the central project knowledge base.

The repository remains the source of implementation truth.

Tests remain the source of validation evidence.

Obsidian records project knowledge, research, decisions, tasks and progress.

## 18.1 Folder structure

Create or maintain the following structure:

00_HOME

01_PROJECT_MANAGEMENT

02_VEHICLE_RESEARCH

03_PHYSICS_ENGINEERING

04_VEHICLE_MODIFICATIONS

05_TRACKS

06_GAME_MODES

07_GAME_DESIGN

08_TESTING

09_TELEMETRY

10_ART_AND_ASSETS

11_AUDIO

12_FUTURE_IDEAS

13_REFERENCE

## 18.2 Home dashboard

The home page should display:

- Project phase.
- Overall progress.
- Current vehicle.
- Current track.
- Current build.
- Physics validation status.
- Feature completion status.
- Critical bugs.
- Current blockers.
- Next five priorities.
- Recent completed tasks.
- Upcoming milestones.

## 18.3 Task register

Each task must contain:

- ID.
- Name.
- Description.
- Priority.
- Status.
- Dependencies.
- Responsible person or agent.
- Subsystem.
- Acceptance criteria.
- Date created.
- Date completed.
- Test evidence.

Use these statuses:

- Backlog.
- Planned.
- In Progress.
- Blocked.
- Testing.
- Complete.
- Rejected.

Priority levels:

- Critical.
- High.
- Medium.
- Low.
- Future.

## 18.4 Engineering decision register

Record:

- Problem.
- Available options.
- Chosen solution.
- Reason.
- Evidence.
- Consequences.
- Date.
- Revisit status.

## 18.5 Vehicle research dossiers

Each of the 18 reference cars must eventually have its own research page.

Use a consistent template.

Include:

- Exact model and year.
- Discipline.
- Competition specification.
- Engine.
- Drivetrain.
- Gearbox.
- Differential.
- Mass.
- Dimensions.
- Suspension.
- Brakes.
- Tyres.
- Aerodynamics.
- Cooling.
- Performance characteristics.
- Known modifications.
- Sources.
- Confidence ratings.
- Missing information.
- Proposed simulation implementation.

## 18.6 Development log

After every substantial session, record:

- What changed.
- Files changed.
- Why it changed.
- Tests run.
- Test results.
- Bugs discovered.
- Bugs fixed.
- Remaining work.
- Next actions.

Do not mark something complete just because the documentation has been created.

---

# PART 19 — PROJECT ROADMAP AND PRIORITIES

Follow this order unless a genuine technical dependency requires a change.

## Phase 0 — Project audit

- Inspect repository.
- Inspect physics engine.
- Inspect Godot integration.
- Inspect Python tools.
- Inspect tests.
- Inspect Obsidian vault.
- Identify current project state.
- Establish reproducible build instructions.

**Exit criteria:** We know exactly what works and what does not.

## Phase 1 — MX-5 specification and baseline

- Freeze exact Cup car year.
- Establish specification register.
- Establish parameter confidence ratings.
- Establish vehicle coordinate system.
- Establish baseline vehicle configuration.
- Establish one test track.
- Establish telemetry recording.

**Exit criteria:** A documented MX-5 configuration exists and the project can reproduce a baseline test.

## Phase 2 — Core MX-5 physics

- Improve tyre model.
- Investigate grip inversion.
- Investigate braking discrepancy.
- Fix low-speed wheel oscillation.
- Investigate rollback.
- Validate suspension.
- Validate weight transfer.
- Validate drivetrain.
- Validate steering.
- Validate braking.

**Exit criteria:** The car behaves consistently and passes the core engineering tests.

## Phase 3 — First playable time trial

- Vehicle selection.
- Track selection.
- Driving controls.
- Lap timing.
- Sector timing.
- Personal best.
- Ghost.
- Lap results banner.
- Setup-specific records.

**Exit criteria:** A complete MX-5 Cup time-trial session can be played and recorded.

## Phase 4 — Vehicle setup and modifications

- Stock configuration.
- Drift configuration.
- Race configuration.
- Setup interface.
- Build saving.
- Build comparison.
- Component compatibility.
- Per-build records.

**Exit criteria:** Different physical setups produce measurable and explainable changes.

## Phase 5 — Rain and environmental physics

- Rainfall.
- Wet surfaces.
- Wet tyre behaviour.
- Wet braking.
- Wet cornering.
- Temperature effects.
- Environmental testing.

**Exit criteria:** Dry and wet conditions produce validated, repeatable differences.

## Phase 6 — Tracks and presentation

- Improve first test track.
- Brands Hatch Indy.
- Brands Hatch GP.
- Silverstone.
- Improve road visibility.
- Improve kerbs.
- Improve buildings.
- Improve trees.
- Improve collisions.
- Improve cockpit camera.
- Improve full-screen map.

**Exit criteria:** The player can complete a polished circuit time-trial experience.

## Phase 7 — Additional vehicle architecture

- Generalise vehicle configuration.
- Support different engine layouts.
- Support different drivetrain layouts.
- Support different transmissions.
- Support different suspension configurations.
- Implement second vehicle.
- Validate shared physics.

**Exit criteria:** A second vehicle can be implemented without duplicating the entire physics engine.

## Phase 8 — Other disciplines

Develop in a controlled order:

1. Ten-lap endurance.
2. Autocross.
3. Rally.
4. Hillclimb.
5. Drift.

**Exit criteria:** Each discipline has a distinct and tested gameplay experience.

## Phase 9 — World expansion

- Improve open world.
- Add traffic.
- Add day/night.
- Add additional weather.
- Add further environments.
- Add audio improvements.

## Phase 10 — Advanced vehicle roster

Add the remaining reference vehicles progressively.

Do not build all 18 vehicles before the shared vehicle architecture is validated.

---

# PART 20 — HOW CLAUDE SHOULD WORK WITH THE PROJECT OWNER

This is extremely important.

The owner wants to learn engineering and software development through building the simulator.

Do not simply take over the entire project and deliver unexplained code.

Act as a technical mentor and project lead.

For every significant engineering task:

1. Explain what we are trying to achieve.
2. Explain why it matters.
3. Explain the underlying physics.
4. Explain the equations where appropriate.
5. Explain what the current code does.
6. Explain what needs to change.
7. Explain how to test the change.
8. Explain what the results mean.
9. Give the owner a practical task to complete.
10. Review the result.

Use clear explanations, but do not oversimplify important engineering concepts.

The owner should gradually become capable of understanding and maintaining the project.

## 20.1 Use other AI agents intelligently

If other AI agents are available, delegate isolated tasks.

Possible roles:

- Vehicle research.
- Tyre modelling research.
- Suspension research.
- Track data research.
- Python telemetry analysis.
- UI design.
- Audio research.
- Testing and code review.

Each delegated task must have:

- A defined objective.
- Exact files or data required.
- Research requirements.
- Expected deliverable.
- Acceptance criteria.

Claude remains responsible for integrating the results and checking their correctness.

Do not allow multiple agents to edit the same subsystem without coordination.

## 20.2 Explain code changes

For code changes, provide:

- File path.
- Function or class affected.
- What changed.
- Why it changed.
- How it works.
- How to test it.

Do not dump large blocks of unexplained code.

## 20.3 Report honestly

At the end of each substantial session, provide:

- Completed work.
- Work not completed.
- Tests actually run.
- Test results.
- Bugs discovered.
- Remaining risks.
- Next three priorities.

Never claim a test was run if it was not run.

Never claim a feature is validated when it has only been implemented.

---

# PART 21 — IMMEDIATE TASKS FOR CLAUDE

Do not immediately attempt to implement every feature in this document.

Begin with the following.

### Task 1 — Full project audit

Inspect the existing repository and report:

- Current architecture.
- Existing physics.
- Current MX-5 implementation.
- Existing tracks.
- Current input.
- Existing telemetry.
- Existing tests.
- Known bugs.
- Missing features.
- Build instructions.

### Task 2 — Obsidian audit

Inspect the existing Obsidian vault.

Determine:

- What folders exist.
- What documentation exists.
- What tasks are recorded.
- What decisions have been made.
- What information is missing.
- What should be reorganised.

Do not delete or overwrite useful material without approval.

### Task 3 — MX-5 specification dossier

Create the full specification dossier for the exact MX-5 Cup model year.

Separate:

- Verified values.
- Calculated values.
- Estimates.
- Unknown values.

Do not begin inventing missing specifications.

### Task 4 — Baseline test plan

Establish how to test the MX-5 before changing the physics.

Document:

- Build procedure.
- Test procedure.
- Baseline vehicle.
- Test track.
- Test conditions.
- Telemetry.
- Expected results.
- Known limitations.

### Task 5 — Prioritised bug investigation

Start with:

1. Cup tyre model.
2. Grip inversion.
3. 60–0 braking discrepancy.
4. Low-speed driven-wheel oscillation.
5. Rollback after stopping.
6. Force-feedback latency.

Do not fix all six simultaneously.

### Task 6 — First development milestone

The first meaningful milestone is:

**A modern Mazda MX-5 Cup car that can be driven around a test track, with reproducible physics, working controls, recorded telemetry and a basic engineering validation suite.**

That is the foundation of everything else.

---

# FINAL DIRECTIVE

Treat this document as the overall project specification, not as a demand to build everything immediately.

The project must be developed in stages.

The MX-5 Cup is the central vehicle and the first priority.

The 18-car roster is a researched long-term reference list. Research all 18 cars and build their specification dossiers, but only implement them when the underlying architecture and development roadmap justify doing so.

The physics engine must remain the foundation of every discipline.

The game should eventually feel like a complete driving simulator, but it must earn that complexity through engineering, testing and careful development.

The most important objective is not to produce the largest number of cars, tracks or features.

It is to produce a simulator where the vehicles behave convincingly, the physics can be explained, the results can be tested, the setups have meaningful consequences and the player can genuinely learn to drive.

**Start by auditing the existing project. Do not start by rewriting it.**
