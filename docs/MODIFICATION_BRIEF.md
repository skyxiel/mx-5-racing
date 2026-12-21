# Additional master requirement — modular vehicle modification and build system

> The owner's requirement, pasted in chat on 2026-12-20 and recorded verbatim below. Cite it as **MB §letter** (e.g. MB §F). It sits alongside `PROJECT_BRIEF.md`, and its staged order (MB §J) is binding. It extends the garage first scope in ADR-033: it does not replace that scope; it absorbs it.

---

ADDITIONAL MASTER REQUIREMENT — MODULAR VEHICLE MODIFICATION AND BUILD SYSTEM
You are responsible for expanding the MX-5 Cup simulator into a modular vehicle modification and configuration platform.
The original modern Mazda MX-5 Cup must remain the definitive baseline vehicle.
However, the simulator must support substantial vehicle modifications, allowing the user to create different builds for different motorsport disciplines.
The three initial configurations must be:

1. Stock MX-5 Cup.
2. Drift-focused MX-5.
3. Race-focused MX-5.

These are not separate vehicles with unrelated physics implementations. They must all use the same underlying vehicle physics architecture and share the same base vehicle.

## A. Vehicle configuration architecture
Design a modular component system.
Each vehicle should be assembled from individual components and configuration parameters.
The vehicle should have a base specification, with modifications applied through a configuration system.
The physics engine must calculate the resulting vehicle properties from the installed components.
Examples include:

* Total vehicle mass.
* Centre of gravity.
* Weight distribution.
* Rotational inertia.
* Suspension characteristics.
* Tyre characteristics.
* Engine torque.
* Gear ratios.
* Differential behaviour.
* Brake performance.
* Steering geometry.
* Aerodynamic forces.

Changing a component must update the relevant physical calculations.
Avoid hardcoded handling presets.

## B. Stock configuration
Create an accurate baseline configuration using the verified modern MX-5 Cup specification.
This configuration must be preserved as the reference vehicle.
It must always be possible to restore the original specification.
The stock vehicle must be used for initial physics validation.

## C. Drift configuration
Develop a drift-oriented modification catalogue.
Investigate:

* Adjustable steering geometry.
* Increased steering lock where appropriate.
* Steering rack modifications.
* Suspension geometry.
* Spring and damper adjustments.
* Adjustable ride height.
* Camber and toe adjustments.
* Differential modifications.
* Drift-oriented tyres.
* Wheel width and diameter.
* Engine upgrades.
* Cooling upgrades.
* Brake adjustments.
* Weight distribution.

The drift configuration should allow the user to develop a car that can sustain controlled oversteer and transition between directions.
Do not simply increase steering angle or reduce rear grip to create a drift mode.
Model the underlying physical consequences of every modification.

## D. Race configuration
Develop a race-oriented modification catalogue.
Investigate:

* Race suspension.
* Adjustable dampers.
* Spring rates.
* Anti-roll bars.
* Suspension geometry.
* Slick and semi-slick tyres.
* Brake upgrades.
* Brake cooling.
* Differential tuning.
* Engine performance upgrades.
* Gear ratios.
* Aerodynamic components.
* Weight reduction.
* Ballast positioning.
* Cooling improvements.

The objective is improved lap-time performance, braking consistency, cornering capability and vehicle stability.
All performance gains must emerge from the physics model rather than arbitrary bonuses.

## E. Modification categories
Build a modular catalogue covering:

1. Engine.
2. Intake and exhaust.
3. ECU.
4. Cooling.
5. Gearbox.
6. Clutch.
7. Differential.
8. Suspension.
9. Steering.
10. Tyres.
11. Wheels.
12. Brakes.
13. Aerodynamics.
14. Chassis.
15. Weight reduction.
16. Ballast.
17. Vehicle setup and alignment.

Each modification must have:

* Unique identifier.
* Name.
* Description.
* Category.
* Compatible vehicles.
* Compatible components.
* Physical parameters.
* Mass.
* Position.
* Cost.
* Installation requirements.
* Performance implications.

## F. Physical modelling requirements
The modification system must interact with the physics engine.
Examples:
A different tyre must change the tyre model parameters, including grip characteristics and load sensitivity.
A different spring must change the suspension force response.
A different differential must change torque distribution.
A different steering rack must change the steering relationship and geometry.
A different engine must change the torque curve and engine characteristics.
A different aerodynamic component must change drag and aerodynamic loading.
Weight reduction must change mass, centre of gravity and inertia where appropriate.
A component that moves mass must affect vehicle mass properties.
Do not introduce unexplained handling multipliers.

## G. Vehicle setup interface
Create a setup interface that allows adjustment of appropriate parameters.
Potential adjustments:

* Tyre pressures.
* Camber.
* Toe.
* Caster.
* Ride height.
* Spring rates.
* Damper settings.
* Anti-roll bars.
* Differential preload and locking characteristics.
* Brake bias.
* Steering settings.
* Gear ratios where adjustable.

The interface must show units, sensible adjustment ranges and the current values.
Only expose adjustments that are supported by the installed components.

## H. Build management
Allow users to:

* Save builds.
* Duplicate builds.
* Rename builds.
* Restore the stock vehicle.
* Compare two configurations.
* View installed components.
* View vehicle specifications.
* View estimated performance changes.

Include a comparison system for:

* Total mass.
* Weight distribution.
* Engine output.
* Torque delivery.
* Tyre characteristics.
* Suspension settings.
* Brake configuration.
* Aerodynamic configuration.

## I. Validation
Every modification must have tests.
Verify that:

* Installing a heavier component changes mass correctly.
* Moving a component changes mass distribution.
* Changing springs changes suspension response.
* Changing tyres changes available tyre forces.
* Changing the differential changes wheel torque distribution.
* Changing aero affects forces with speed.
* Changing engine components affects the torque curve.
* Returning to stock reproduces the original baseline configuration.

The stock vehicle must remain reproducible after any number of modifications.

## J. Development priority
Implement this system in stages.
Stage 1: Data-driven vehicle configuration.
Stage 2: Component catalogue.
Stage 3: Physical parameter integration.
Stage 4: Stock, drift and race presets.
Stage 5: Vehicle setup interface.
Stage 6: Build saving and comparison.
Stage 7: Advanced component compatibility and custom builds.
Do not build a large modification shop before the underlying physics systems can correctly respond to component changes.
The modification architecture must be designed early, even if the user interface is implemented later.
Final objective: Create a technically credible MX-5 Cup platform that can evolve from its original specification into radically different drift and racing builds, with every modification represented by genuine physical changes.
