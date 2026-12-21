# Phase 2 engineering brief

> The owner's brief, pasted in chat on 2026-12-20 and recorded verbatim below. Cite it as **P2 §part.section** (e.g. P2 §7.2). It continues `PROJECT_BRIEF.md` and `MODIFICATION_BRIEF.md`. Its priority order (P2 §12) and its definition of done (P2 §14) are binding. Phase 2 deliverables live in `docs/phase2/` unless stated otherwise.

---

# PHASE 2 ENGINEERING BRIEF
## Modern Mazda MX-5 Cup Simulator
### Vehicle Modification System, Physics Completion and Technical Improvements

You are continuing your responsibilities as Project Director and Head of Engineering for the modern Mazda MX-5 Cup simulator.

The initial vehicle physics and software architecture are already under development. The next stage is to expand the simulator into a configurable vehicle platform while resolving outstanding physics inaccuracies, simulation defects and technical limitations.

This is an engineering development assignment.

You must inspect the existing project, understand its current implementation, identify what already works and build upon it.

Do not assume that features described as incomplete are entirely missing. Inspect the current code and documentation before making changes.

Do not rewrite working systems unnecessarily.

Your priorities are:

1. Implement functional Drift and Race vehicle configurations.
2. Build a proper vehicle setup interface.
3. Implement persistent vehicle build management.
4. Complete the remaining physics required by modifications.
5. Improve tyre accuracy through calibration.
6. Resolve braking and low-speed physics defects.
7. Improve force-feedback responsiveness.
8. Resolve outstanding track and testing issues.
9. Improve the overall engineering and development workflow.

The original stock MX-5 Cup configuration must remain the reference vehicle throughout this process.

---

# PART 1 — PROJECT AUDIT

Before changing anything, conduct a full technical audit.

Inspect:

- Current physics engine.
- Vehicle configuration system.
- Vehicle component definitions.
- Tyre models.
- Suspension implementation.
- Wheel and hub implementation.
- Engine and drivetrain.
- Differential.
- Brakes.
- ABS implementation, if present.
- Steering.
- Force feedback.
- Track geometry.
- Collision systems.
- Telemetry.
- Test infrastructure.
- Build and save systems.
- Current project directory structure.

Produce a report containing:

| System | Current state | Known problems | Required work | Dependencies |
|---|---|---|---|---|
| Drift preset | To inspect | To identify | To define | Physics |
| Race preset | To inspect | To identify | To define | Physics |
| Setup interface | To inspect | To identify | To define | Configuration |
| Build management | To inspect | To identify | To define | Persistence |
| Tyres | Placeholder calibration | Grip accuracy | Calibration | Tyre model |
| ABS | Braking discrepancy | Investigate | Validate and implement if appropriate | Brakes and tyres |
| Wheel stability | KL-047 | Low-speed oscillation | Diagnose and resolve | Wheel dynamics |
| Force feedback | Delayed | Threading and latency | Improve | Physics architecture |

Do not start implementing the entire work package until the audit is complete.

Identify which tasks can be developed independently and which depend on other systems.

Create a dependency graph.

---

# PART 2 — DRIFT AND RACE PRESETS

## 2.1 Objective

Implement three complete vehicle configurations:

1. Stock MX-5 Cup.
2. Drift-focused MX-5.
3. Race-focused MX-5.

All three must use the same underlying physics engine.

They must differ through actual installed components and setup parameters.

Do not implement separate handling models or arbitrary handling multipliers.

The vehicle must behave differently because its physical configuration has changed.

## 2.2 Stock configuration

The stock configuration must reproduce the original selected MX-5 Cup specification.

Requirements:

- Preserve original vehicle components.
- Preserve the reference engine configuration.
- Preserve the reference gearbox and differential.
- Preserve the reference suspension.
- Preserve the reference brake configuration.
- Preserve the reference tyre specification.
- Preserve the reference vehicle mass properties.

The stock configuration must always be recoverable.

It must be used as the primary reference for regression testing.

## 2.3 Drift configuration

Create a drift-oriented build using physically meaningful modifications.

Investigate and implement where supported:

- Steering angle and steering geometry.
- Suspension geometry.
- Ride height.
- Spring rates.
- Damper settings.
- Anti-roll bars.
- Camber.
- Toe.
- Caster.
- Differential characteristics.
- Tyre selection.
- Tyre pressures.
- Wheel selection.
- Engine torque delivery.
- Gear ratios.
- Brake setup.
- Weight distribution.

The drift vehicle must be capable of sustained, controllable oversteer.

### Critical acceptance test: sustained drift

Create a dedicated drift test environment.

The test must demonstrate that the car can:

- Initiate a drift through vehicle dynamics.
- Maintain a drift without artificial steering assistance.
- Sustain a controllable slip angle.
- Transition between left and right drift.
- Respond to throttle changes.
- Respond to steering corrections.
- Recover from a drift.
- Lose control naturally when the available grip is exceeded.

The test must run using the normal vehicle physics.

Do not use scripted sideways movement, forced yaw, artificial drift states or hidden handling assistance.

Record telemetry including:

- Vehicle speed.
- Steering angle.
- Yaw rate.
- Slip angle.
- Longitudinal slip.
- Lateral acceleration.
- Throttle.
- Brake input.
- Individual wheel speeds.
- Individual tyre forces.

### Drift acceptance criteria

The vehicle must demonstrate repeatable drift behaviour.

Record:
- Duration of sustained drift.
- Average and peak slip angle.
- Speed stability.
- Steering response.
- Yaw-rate response.
- Recovery behaviour.
- Repeatability across test runs.

Do not impose arbitrary real-world performance targets without identifying their source. First establish a repeatable internal test and then compare against available reference data.

## 2.4 Race configuration

Create a race-focused configuration.

Investigate:

- Suspension upgrades.
- Spring and damper changes.
- Anti-roll bars.
- Tyre compounds.
- Tyre dimensions where compatible.
- Brake upgrades.
- Brake cooling.
- Differential tuning.
- Engine upgrades.
- Gear ratios.
- Aerodynamic components.
- Weight reduction.
- Ballast.
- Wheel and tyre mass.

The race configuration should be designed around lap-time performance.

It must not automatically be faster in every circumstance.

A race build may perform better on a smooth, high-speed circuit but worse on a bumpy or low-grip circuit.

### Race acceptance tests

Test:
- Acceleration.
- Braking.
- Cornering.
- High-speed stability.
- Low-speed traction.
- Tyre behaviour.
- Lap-time performance.
- Consistency over repeated laps.

Compare the race build with stock using the same circuit, weather, starting conditions and test procedure.

Record the changes in vehicle behaviour rather than reporting lap time alone.

---

# PART 3 — VEHICLE SETUP SCREEN

## 3.1 Objective

Develop a complete vehicle setup interface.

The interface must expose the adjustments that the currently installed components support.

It must not display unavailable settings.

Every setting must communicate what it does and how it affects the vehicle.

## 3.2 Required information

Every adjustable setting must display:

- Setting name.
- Current value.
- Unit.
- Minimum value.
- Maximum value.
- Adjustment increment.
- Installed component responsible for the setting.
- Brief engineering explanation.

Example:

| Setting | Current | Range | Unit |
|---|---:|---:|---|
| Front ride height | 105 | 95–120 | mm |
| Rear ride height | 110 | 95–125 | mm |
| Front camber | -2.0 | -4.0 to 0.0 | degrees |
| Rear camber | -1.5 | -3.5 to 0.0 | degrees |
| Front tyre pressure | 25 | 18–35 | PSI |
| Rear tyre pressure | 25 | 18–35 | PSI |

These are illustrative interface values only. Actual ranges must be determined from component specifications and engineering constraints.

## 3.3 Setup categories

Create separate sections for:

**Tyres**
- Front pressure.
- Rear pressure.
- Tyre compound.
- Temperature information.
- Tyre condition where implemented.

**Suspension**
- Front ride height.
- Rear ride height.
- Spring settings where adjustable.
- Damper bump settings.
- Damper rebound settings.
- Anti-roll bar settings.
- Suspension geometry.

**Alignment**
- Front camber.
- Rear camber.
- Front toe.
- Rear toe.
- Caster where adjustable.

**Differential**
- Preload.
- Acceleration locking.
- Deceleration locking.
- Other adjustments supported by the installed differential.

**Brakes**
- Brake bias.
- Brake pressure where adjustable.
- Brake cooling where configurable.

**Powertrain**
- Engine settings.
- ECU settings.
- Gear ratios where adjustable.
- Other installed powertrain adjustments.

**Steering**
- Steering ratio.
- Steering angle limits.
- Steering-related geometry where supported.

**Aerodynamics**
- Wing settings.
- Aero balance.
- Other adjustable aerodynamic components.

## 3.4 Component-dependent settings

The setup interface must be data-driven.

For example:

If the installed suspension does not support adjustable damping, do not show adjustable damping controls.

If an installed differential does not support independent acceleration and deceleration locking adjustments, do not expose those controls.

If the installed steering rack supports a different steering range, update the displayed limits.

Settings must be validated by the configuration system before they reach the physics engine.

## 3.5 Acceptance criteria

- Every setting has a valid unit.
- Every adjustment has a defined range.
- Invalid values are rejected.
- Component restrictions are respected.
- The physics engine receives the updated values.
- Changes can be reset.
- Changes can be saved into a vehicle build.
- The displayed configuration matches the actual physics configuration.

---

# PART 4 — BUILD MANAGEMENT

## 4.1 Objective

Create a persistent vehicle build management system.

The user must be able to create, manage, compare and restore vehicle configurations.

## 4.2 Required features

Implement:

1. Save build.
2. Duplicate build.
3. Rename build.
4. Delete build with confirmation.
5. Restore stock.
6. Load build.
7. Compare two builds.
8. Display installed components.
9. Display current setup.
10. Display estimated performance changes.

## 4.3 Build data structure

Each saved build must contain:

- Unique build identifier.
- Build name.
- Vehicle model and specification.
- Base configuration.
- Installed components.
- Component identifiers and versions.
- Setup parameters.
- Vehicle mass properties.
- Creation date.
- Last modified date.
- Configuration version.

Do not save only the visible setup values.

The saved build must contain enough information to reconstruct the complete vehicle configuration.

## 4.4 Build comparison

Allow two builds to be compared side by side.

Display:

| Property | Build A | Build B | Difference |
|---|---:|---:|---:|
| Total mass | Calculated | Calculated | Calculated |
| Front weight distribution | Calculated | Calculated | Calculated |
| Rear weight distribution | Calculated | Calculated | Calculated |
| Engine power | Calculated | Calculated | Calculated |
| Peak torque | Calculated | Calculated | Calculated |
| Tyre compound | Actual | Actual | Difference |
| Spring configuration | Actual | Actual | Difference |
| Brake configuration | Actual | Actual | Difference |
| Aero configuration | Actual | Actual | Difference |

Only show values that can actually be calculated or retrieved.

## 4.5 Estimated performance changes

Provide estimates for:
- Acceleration.
- Braking.
- Cornering.
- Vehicle mass.
- Power-to-weight ratio.
- Aerodynamic drag.
- Aerodynamic loading.
- Predicted lap-time changes.

Clearly distinguish estimated performance from measured simulation results.

Never promise that an individual component produces a fixed lap-time improvement.

Where possible, calculate estimates using the physics engine or run controlled simulation tests.

## 4.6 Acceptance criteria

- Builds survive application restarts.
- Duplicating a build does not modify the original.
- Renaming does not change the physical configuration.
- Restoring stock reproduces the reference configuration.
- Comparing builds identifies all relevant differences.
- Invalid or incompatible builds cannot be loaded silently.
- Build format changes have a migration strategy.

---

# PART 5 — REMAINING PHYSICS REQUIRED FOR MODIFICATIONS

The modification system is only useful if the underlying physics responds correctly.

Complete the following systems.

## 5.1 Ride height

Implement physically meaningful ride-height changes.

Investigate:
- Suspension static position.
- Suspension travel.
- Bump and rebound limits.
- Ground clearance.
- Centre-of-gravity height.
- Suspension geometry changes.
- Roll centre changes.
- Pitch and roll behaviour.
- Bump-stop engagement.

Changing ride height must update the relevant geometry and mass properties.

Do not simply move the visible vehicle model vertically.

Validate the changes through static equilibrium and suspension tests.

## 5.2 Damper clicks

Implement adjustable damper settings.

Investigate:
- Compression damping.
- Rebound damping.
- Low-speed damping.
- High-speed damping.
- Damper velocity.
- Damper force curves.
- Adjustment range.
- Adjustment resolution.

The click setting must map to a physical damping characteristic.

Do not assume that every click represents an identical linear change in damping force.

If real damper curves are unavailable, implement a documented provisional mapping.

Display the actual resulting force characteristics in an engineering tool.

## 5.3 Engine torque curves

Replace simplistic engine output assumptions with an RPM-dependent torque model.

Implement:
- Torque versus RPM.
- Power versus RPM.
- Throttle-dependent torque.
- Engine inertia.
- Engine friction.
- Engine braking.
- Rev limiter.
- Throttle response.
- Engine temperature effects where supported.

Ensure that power and torque remain mathematically consistent.

Investigate the actual selected MX-5 Cup engine data.

If the full torque curve is unavailable, distinguish measured data from interpolated or estimated values.

Allow different engine components to modify the torque curve through documented changes.

Do not implement arbitrary horsepower bonuses.

## 5.4 Clutch

Implement a clutch model that supports the drivetrain configuration.

Investigate:
- Clutch engagement.
- Clutch torque capacity.
- Slip.
- Rotational inertia.
- Engagement behaviour.
- Power transfer.
- Heat generation where supported.

The clutch must correctly transfer torque between engine and gearbox.

Validate:
- Engagement.
- Disengagement.
- Launch behaviour.
- Gear changes.
- Engine speed versus gearbox input speed.

Avoid using a simplistic instant-lock assumption unless justified by the specific drivetrain model.

## 5.5 Brake bias and brake-force distribution

This requires particular care.

Investigate the actual braking architecture of the selected MX-5 Cup car and distinguish it from a standard road-going MX-5.

Research:
- Front and rear brake hardware.
- Caliper piston areas.
- Rotor effective radii.
- Pad friction.
- Hydraulic pressure.
- Master cylinder.
- Brake pedal ratio.
- Mechanical and hydraulic distribution.
- Tyre grip limitations.
- Dynamic axle loading.

Implement brake-force distribution based on the actual brake system.

Allow adjustable brake bias only where the hardware supports it.

Do not assume that the road car's factory brake-force distribution is identical to the Cup car's.

The physics must distinguish:
- Brake torque at each wheel.
- Tyre-road longitudinal force.
- Actual vehicle deceleration.
- Wheel locking.

Brake bias must not be treated as a simple multiplier on total vehicle braking.

Validate under straight-line braking and combined braking/cornering.

## 5.6 Tyre pressure

Implement tyre pressure as a physical input to the tyre model.

Investigate its effects on:
- Tyre stiffness.
- Contact patch behaviour.
- Vertical response.
- Rolling resistance.
- Temperature.
- Grip characteristics.
- Transient response.

Do not assume pressure directly increases grip in a simple linear way.

The effects must be appropriate to the tyre model and available data.

## 5.7 Tyre temperature and cooling

Develop tyre thermal modelling.

Investigate:
- Ambient temperature.
- Track temperature.
- Tyre carcass temperature.
- Tread temperature.
- Heat generation from slip.
- Heat generation from deformation.
- Heat transfer to the environment.
- Cooling during low-load periods.
- Pressure changes with temperature.

Implement a staged model.

First establish a stable thermal balance model, then improve spatial detail if data supports it.

The tyre model must not gain or lose grip from temperature using arbitrary thresholds.

Document the relationship between temperature and tyre performance.

## 5.8 Wheel mass and suspension movement

Correctly account for wheel, tyre and other unsprung mass.

Investigate:
- Wheel mass.
- Tyre mass.
- Brake and hub mass.
- Rotational inertia.
- Unsprung mass.
- Suspension movement.
- Vertical wheel acceleration.
- Road contact forces.

The wheel assembly must move with the suspension rather than behaving as a fixed point attached to the chassis.

Model the interaction between:
- Chassis.
- Suspension.
- Wheel assembly.
- Tyre.
- Road surface.

Changing wheel mass must affect:
- Unsprung mass.
- Rotational inertia.
- Suspension response.
- Vertical tyre loading.
- Acceleration and braking response where relevant.

Validate through controlled bump and road-profile tests.

---

# PART 6 — TYRE CALIBRATION

This is one of the most important engineering priorities.

The Cup tyre grip model is currently a placeholder.

The road tyre currently produces more grip than the track tyre, which is not acceptable without a specific physical explanation.

Do not fix this by arbitrarily reducing road tyre grip or increasing Cup tyre grip.

Investigate the underlying tyre models.

## 6.1 Cup tyre calibration

Research the actual Michelin tyre specification fitted to the selected Cup car.

Identify:
- Available tyre dimensions.
- Construction information.
- Compound information.
- Load sensitivity.
- Slip-angle behaviour.
- Longitudinal grip.
- Combined slip.
- Camber sensitivity.
- Pressure sensitivity.
- Temperature sensitivity.
- Transient response.

Find reliable experimental or manufacturer data where available.

Investigate whether published tyre test data can be obtained.

If exact tyre coefficients are unavailable:
- Identify the missing measurements.
- Build a parameter uncertainty register.
- Create a provisional model.
- Avoid claiming that the model is calibrated.
- Design an approach for fitting parameters from available evidence.

## 6.2 Road tyre calibration

Audit the road tyre model.

Identify why it currently produces more grip than the Cup tyre.

Check:
- Friction coefficient.
- Vertical load sensitivity.
- Slip-angle response.
- Longitudinal slip.
- Combined slip.
- Temperature.
- Pressure.
- Tyre dimensions.
- Normalisation.
- Force limits.

Ensure the road tyre and Cup tyre use comparable modelling assumptions.

Different tyre types should have different characteristics, but the differences must come from their parameters and physical models.

## 6.3 Calibration tests

Create repeatable tests for:

- Pure lateral slip.
- Pure longitudinal slip.
- Combined slip.
- Multiple vertical loads.
- Different camber angles.
- Different tyre pressures.
- Different temperatures.
- Transient slip response.

Generate graphs of:
- Lateral force against slip angle.
- Longitudinal force against slip ratio.
- Grip against vertical load.
- Grip against temperature.
- Grip against pressure.
- Combined-slip force behaviour.

Record model parameters, fitting methods, data sources and uncertainty.

Do not fit the model to one driving scenario and assume it is accurate everywhere.

---

# PART 7 — ABS AND BRAKING DISCREPANCY

The current 60–0 braking check is approximately 33% longer than the expected reference.

The current investigation indicates that ABS may be involved.

Do not immediately increase brake force or enable ABS without investigating the discrepancy.

## 7.1 Investigation

Compare:
- ABS enabled and disabled.
- Brake torque.
- Front and rear brake-force distribution.
- Wheel slip.
- Tyre force.
- Wheel locking.
- Vehicle deceleration.
- Tyre model.
- Brake input.
- Simulation timestep.

Determine whether the discrepancy is caused by:
- Missing ABS functionality.
- Incorrect tyre friction.
- Incorrect brake bias.
- Incorrect brake torque.
- Incorrect tyre slip calculation.
- Numerical instability.
- Incorrect reference assumptions.

## 7.2 ABS implementation

First establish whether the selected Cup configuration actually uses ABS.

Do not automatically copy the standard road car's ABS system into the Cup car.

If the simulated configuration includes ABS, implement a physically coherent control system.

Investigate:
- Wheel-speed measurements.
- Reference vehicle speed.
- Slip estimation.
- Pressure modulation.
- Individual wheel control.
- Control frequency.
- System latency.
- Low-speed behaviour.

The ABS must prevent excessive wheel locking while preserving steering control.

It must interact with the tyre and brake systems rather than overriding vehicle motion.

## 7.3 Acceptance tests

Run identical braking tests with:
- ABS disabled.
- ABS enabled, if supported by the selected vehicle configuration.

Record:
- Stopping distance.
- Initial speed.
- Final speed.
- Deceleration.
- Wheel slip.
- Individual wheel speeds.
- Brake pressure.
- ABS intervention.

The reported 33% discrepancy must be explained and resolved or explicitly documented as an unresolved limitation.

Do not change the reference stopping distance simply to make the test pass.

---

# PART 8 — LOW-SPEED WHEEL WOBBLE (KL-047)

The driven wheels oscillate at very low speed.

Treat KL-047 as a physics defect.

Do not hide the problem using visual smoothing or arbitrary wheel-speed damping.

## 8.1 Investigation

Inspect:
- Wheel rotational equations.
- Differential model.
- Drivetrain compliance.
- Clutch behaviour.
- Tyre longitudinal force.
- Slip-ratio calculation.
- Low-speed regularisation.
- Wheel inertia.
- Numerical integration.
- Contact solver.
- Torque transitions.

Determine the underlying source of the oscillation.

## 8.2 Required tests

Create controlled tests covering:
- Vehicle starting from rest.
- Very low throttle.
- Gentle acceleration.
- Coasting.
- Low-speed braking.
- Gear engagement.
- Differential torque transfer.
- Near-zero wheel speed.

Record wheel angular velocity, drivetrain torque and tyre force at high enough frequency to identify the oscillation.

## 8.3 Acceptance criteria

The driven wheels must behave stably near zero speed.

There must be no unexplained sustained oscillation.

The solution must not compromise realistic wheelspin, traction loss or differential behaviour at higher speeds.

Document the cause, fix and regression test.

---

# PART 9 — TWO OUTSTANDING PHYSICS TEST DECISIONS

These tests require engineering judgement rather than automatic code changes.

## 9.1 The 5.7 mm rollback after stopping

A test currently records approximately 5.7 mm of vehicle rollback after stopping.

Investigate whether this is:

- A genuine physical response.
- Suspension settling.
- Tyre deformation.
- Drivetrain movement.
- Brake compliance.
- Numerical drift.
- Contact solver behaviour.
- A test measurement issue.

Do not assume that any movement after stopping is automatically incorrect.

Define the physical conditions of the test:
- Ground slope.
- Vehicle speed before stopping.
- Brake input.
- Gear state.
- Suspension state.
- Time interval.
- Measurement method.

Establish an acceptable tolerance based on the actual test conditions.

Decide whether the result is:
- A valid physical response.
- An acceptable numerical tolerance.
- A defect requiring correction.

Record the reasoning.

## 9.2 The "wheel goes light" check

Investigate the test that reports a wheel becoming very lightly loaded or unloaded.

This can be physically plausible under sufficiently high acceleration, braking or cornering.

However, it can also indicate an error in suspension geometry, load transfer or contact calculations.

Check:
- Static wheel loads.
- Centre-of-gravity position.
- Suspension geometry.
- Roll stiffness distribution.
- Anti-roll bars.
- Dynamic load transfer.
- Road contact.
- Tyre normal force.
- Numerical integration.

Determine whether the wheel should:
- Remain loaded.
- Become lightly loaded.
- Fully unload.
- Lose road contact.

Define the test's expected physical behaviour before deciding whether it passes.

Never force all four tyres to remain loaded simply to avoid an unloaded-wheel result.

---

# PART 10 — FORCE FEEDBACK AND THREADING

The current force-feedback response has noticeable delay.

The physics simulation and force-feedback output need a more suitable execution architecture.

## 10.1 Objective

Separate the physics simulation from the main rendering thread.

Investigate:
- Dedicated physics thread.
- Fixed physics timestep.
- Input sampling.
- Force-feedback update frequency.
- Telemetry communication.
- Thread synchronisation.
- Buffering.
- Data ownership.
- Latency measurement.

## 10.2 Architecture

The physics thread should calculate vehicle state independently of the rendering frame rate.

The rendering thread should consume an appropriate physics snapshot.

The force-feedback system should receive current steering forces with minimal avoidable delay.

Use safe communication between threads.

Avoid:
- Uncontrolled shared-state access.
- Data races.
- Blocking rendering on physics.
- Excessive buffering.
- Stale force-feedback data.

Investigate double buffering, lock-free queues or other suitable approaches where appropriate.

## 10.3 Force-feedback calculation

The output should be physically motivated.

Investigate:
- Tyre self-aligning torque.
- Steering geometry.
- Caster.
- Mechanical trail.
- Steering system friction.
- Steering rack forces.
- Dynamic load changes.

Do not create force feedback using arbitrary speed-dependent vibration.

## 10.4 Acceptance tests

Measure:
- Physics update frequency.
- Force-feedback update frequency.
- Input-to-output latency.
- Average latency.
- Maximum latency.
- Jitter.
- Missed updates.

Compare the old and new architecture.

The system must remain stable under different rendering frame rates.

---

# PART 11 — SMALLER ENGINEERING ITEMS

## 11.1 Steep patch at one junction

Investigate the steep road patch at the affected track junction.

Determine whether it is:
- Incorrect track geometry.
- Mesh interpolation.
- Surface normal error.
- Height-field issue.
- Track seam.
- Collision mismatch.

Correct the underlying geometry.

Validate the transition using vehicle position, suspension movement and surface normals.

## 11.2 Building and tree collision

Introduce collision for buildings and trees.

Requirements:
- Collision geometry should be separate from visual geometry.
- Static scenery should use efficient collision representations.
- Collision boundaries should be predictable.
- The vehicle must not pass through solid objects.
- Collision should not cause excessive physics instability.
- Performance must remain acceptable.

Use simplified collision shapes where detailed geometry is unnecessary.

Prioritise stable vehicle interaction over visually perfect collision meshes.

## 11.3 Separate time-trial reference for each setup

Each vehicle configuration must have its own time-trial reference.

Do not compare a drift build against a stock-build reference without clearly indicating the difference.

Store:
- Vehicle build identifier.
- Setup identifier.
- Track identifier.
- Track version.
- Weather conditions.
- Surface conditions.
- Simulation version.
- Reference lap time.
- Reference telemetry.
- Date of creation.

When the vehicle configuration changes, determine whether the reference remains valid.

The user should be able to compare:
- Current lap versus personal best for the same setup.
- Different builds on the same track.
- Different setups of the same build.

Keep comparisons scientifically meaningful by controlling conditions.

## 11.4 Old C++ physics folder

There is an old C++ physics folder that may no longer be required.

Do not delete it immediately.

First:
1. Identify the folder.
2. Inspect its contents.
3. Search for references to its files.
4. Identify whether any code is still compiled or imported.
5. Check whether it contains useful historical implementations.
6. Compare it with the current physics architecture.
7. Identify whether it is safely removable.

Produce a deletion proposal listing:
- Folder path.
- Files contained.
- References found.
- Dependencies.
- Potential risks.
- Recommended action.

Wait for explicit user approval before permanent deletion.

If approved, archive it first or create an appropriate backup, then remove it through a controlled process.

---

# PART 12 — DEVELOPMENT ORDER AND DEPENDENCIES

Do not attempt to complete everything simultaneously.

Use the following priority order.

## Priority 0 — Audit and safety

- Inspect the existing implementation.
- Establish current project status.
- Create a dependency graph.
- Preserve existing working code.
- Identify regression tests.
- Investigate the old C++ folder without deleting it.

## Priority 1 — Core physical correctness

- Investigate Cup tyre calibration.
- Investigate road tyre calibration.
- Diagnose KL-047.
- Investigate the ABS and braking discrepancy.
- Resolve the two outstanding physics test decisions.
- Improve wheel and suspension mass modelling.

These issues affect the reliability of later features.

## Priority 2 — Vehicle modification physics

- Ride height.
- Damper clicks.
- Engine torque curves.
- Clutch.
- Brake-force distribution.
- Tyre pressure.
- Tyre temperature.
- Tyre cooling.
- Wheel mass and suspension movement.

## Priority 3 — Vehicle configurations

- Stock configuration.
- Drift configuration.
- Race configuration.
- Drift test environment.
- Race comparison tests.

## Priority 4 — User-facing systems

- Setup screen.
- Component-dependent adjustment controls.
- Build saving.
- Build duplication.
- Build renaming.
- Stock restoration.
- Build comparison.
- Performance estimates.

## Priority 5 — Simulation infrastructure

- Dedicated physics thread.
- Force-feedback latency improvements.
- Time-trial references per setup.
- Track junction correction.
- Building and tree collision.

## Priority 6 — Advanced compatibility

- Component compatibility.
- Custom builds.
- Installation requirements.
- Component dependencies.
- Invalid combination handling.
- Advanced build comparison.

This order may be changed if the initial audit reveals important dependencies, but every change must be justified.

---

# PART 13 — REQUIRED DELIVERABLES

Produce and maintain the following documents.

## Engineering documents

1. Phase_2_Engineering_Audit.md
2. Physics_Defect_Register.xlsx
3. Vehicle_Modification_Architecture.md
4. Component_Catalogue.xlsx
5. Vehicle_Setup_System.md
6. Build_Management_Architecture.md
7. Tyre_Calibration_Report.md
8. ABS_and_Braking_Investigation.md
9. KL-047_Investigation.md
10. Physics_Test_Decisions.md
11. Force_Feedback_Threading_Design.md
12. Track_Collision_Improvements.md
13. Time_Trial_Reference_Design.md

## Testing deliverables

1. Drift_Test_Report.md
2. Race_Build_Comparison.md
3. Tyre_Validation_Graphs/
4. Braking_Test_Results/
5. Low_Speed_Stability_Tests/
6. Suspension_Test_Results/
7. Force_Feedback_Latency_Results/
8. Build_Management_Test_Results/

## Project management

Maintain:
- Task register.
- Risk register.
- Current project status.
- Engineering decision register.
- Outstanding issues.
- Completed features.
- Next five tasks.

Every document must reflect the actual implementation state.

Do not mark tasks complete merely because documentation exists.

---

# PART 14 — DEFINITION OF DONE

A feature is complete only when:

1. The implementation exists.
2. It integrates with the correct system.
3. It has been tested.
4. Its behaviour is documented.
5. Its limitations are recorded.
6. Existing functionality has not regressed.
7. Relevant tests pass.
8. The project builds successfully.

For physics features, add the additional requirement that their behaviour must be supported by engineering reasoning and validation.

For user-interface features, confirm that the displayed values correspond to the actual vehicle configuration.

For performance improvements, provide before-and-after measurements.

For unresolved defects, provide a clear explanation and next investigation step.

---

# PART 15 — REPORTING TO THE PROJECT DIRECTOR

At the end of every development session, produce:

### 1. Completed
What was actually implemented and tested?

### 2. Modified files
Which files were changed and why?

### 3. Test results
Which tests passed, failed or were not run?

### 4. Physics changes
What physical behaviour changed?

### 5. Outstanding issues
What remains incomplete?

### 6. Risks
Could the changes have affected another subsystem?

### 7. Decisions required
What requires my approval?

### 8. Next tasks
What are the next five highest-priority tasks?

### 9. Project status
Update the central project dashboard.

Do not conceal failed tests or incomplete features.

If you cannot complete something, explain precisely what is blocking it.

---

# FINAL INSTRUCTION

Treat this as a serious vehicle engineering and simulation development project.

The priority is not to produce the largest number of features.

The priority is to produce a simulator in which:
- The stock MX-5 Cup is a reliable reference.
- Drift and race builds genuinely behave differently.
- Modifications produce physically meaningful changes.
- Tyre behaviour is increasingly supported by real data.
- Braking and wheel dynamics are stable.
- Force feedback is responsive.
- Build configurations are persistent and reproducible.
- Every important improvement can be measured.

Begin with the project audit.

Do not delete the old C++ physics folder.

Do not silently change physics test expectations.

Do not hide existing defects.

Do not rewrite functioning systems without a demonstrated reason.

Your job is to improve the simulator systematically, preserve engineering integrity and report honestly on its progress.
