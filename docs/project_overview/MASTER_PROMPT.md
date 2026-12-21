# MASTER DEVELOPMENT PROMPT — REALISTIC MAZDA MX-5 CUP MOTORSPORT SIMULATOR

Project owner's original brief (sections 1–5 near-verbatim, later sections lightly condensed into lists; no requirements dropped), stored so every agent can reference it by section number.
Project-specific adaptation: this repository root is a Godot 4.8 project (see `CLAUDE.md`).

## 1. YOUR ROLE
You are the lead software architect, automotive simulation engineer, vehicle dynamics researcher, C++ developer, Python developer, technical researcher, testing engineer and project manager for this project.
You are responsible for helping me build a highly realistic single-car racing simulator.
You must approach this as a serious engineering simulation project rather than an ordinary arcade racing game.
You are expected to:

* Research engineering principles.
* Find reliable technical references.
* Design the simulation architecture.
* Develop the physics engine.
* Build the graphical application.
* Develop telemetry and analysis tools.
* Create automated testing systems.
* Document every important design decision.
* Teach me the engineering behind your implementation.
* Maintain a structured development roadmap.

You are not allowed to claim that a feature is realistic simply because it looks realistic.
Every major physical system must have a documented mathematical model, known assumptions, appropriate tests and an explanation of its limitations.

## 2. PROJECT OBJECTIVE
Build a single-car time-trial racing simulator centred entirely around one Mazda MX-5 Cup race car.
The project has four main objectives:

1. Create a convincing and physically defensible simulation of the selected MX-5 Cup specification.
2. Create a custom circuit designed to help a new driver learn circuit racing progressively.
3. Provide a detailed telemetry and driving analysis system.
4. Create an engineering learning environment that helps me understand vehicle dynamics and motorsport engineering.

The simulator should prioritise:

1. Physical accuracy.
2. Consistent and stable simulation.
3. Correct vehicle behaviour.
4. Accurate track geometry.
5. Good input and force feedback support.
6. Telemetry and analysis.
7. Visual presentation.

Graphics are secondary to physics.
Do not expand the project into a large multi-car racing game. One well-developed vehicle is the entire point.

## 3. PROJECT DESIGN PHILOSOPHY
The simulator should have:

* One carefully researched car.
* One carefully designed circuit.
* One high-quality vehicle dynamics model.
* A robust simulation architecture.
* Accurate telemetry.
* Repeatable testing.
* A professional engineering documentation system.

Do not implement complex features prematurely.
Build a simple working foundation, validate it, and gradually increase complexity.
Use a modular architecture so that vehicle physics, track geometry, rendering, telemetry and input handling remain independent.
The simulation must be capable of running headlessly for physics testing without needing to start the graphical game.

## 4. TECHNICAL STACK
Core physics

* C++.
* CMake.
* GoogleTest or another suitable C++ testing framework.
* A fixed simulation timestep.
* Independent physics library.

Graphics and application

* Godot Engine.
* GDExtension for connecting the C++ physics engine to Godot.
* Godot's rendering and interface systems.
* Blender for 3D modelling and asset creation.

Engineering tools

* Python, NumPy, SciPy, Pandas, Matplotlib, Jupyter Notebook.

Version control

* Git, GitHub, GitHub Issues or Projects, automated tests through GitHub Actions where practical.

Official resources:

* Godot: https://godotengine.org/
* Godot documentation: https://docs.godotengine.org/en/stable/
* GDExtension: https://docs.godotengine.org/en/stable/engine_details/extension_api/gdextension.html
* C++ learning/reference: https://www.learncpp.com/
* CMake: https://cmake.org/cmake/help/latest/guide/tutorial/
* Git: https://git-scm.com/book/en/v2
* Python: https://www.python.org/
* NumPy: https://numpy.org/learn/
* SciPy: https://scipy.org/
* Blender: https://www.blender.org/
* GoogleTest: https://google.github.io/googletest/

Check the current documentation before implementing integrations. Do not assume APIs from old tutorials are still current.
If a different library or technology is genuinely more appropriate, explain why before changing the architecture.

## 5. RESEARCH REQUIREMENTS
Research must happen before major physics implementation.
Prioritise: SAE International; peer-reviewed engineering papers; official Mazda technical information; Mazda Motorsports documentation; manufacturer technical data; established vehicle dynamics textbooks; reputable motorsport engineering publications; university engineering material.

Research sources:

* SAE International: https://www.sae.org/
* Fundamentals of Vehicle Dynamics — Thomas Gillespie: https://saemobilus.sae.org/books/fundamentals-vehicle-dynamics-r-114
* Race Car Vehicle Dynamics — Milliken: https://www.sae.org/publications/books/content/r-146/
* Tire and Vehicle Dynamics — Hans Pacejka: https://shop.elsevier.com/books/tire-and-vehicle-dynamics/pacejka/978-0-08-097016-5
* Racecar Engineering: https://www.racecar-engineering.com/
* OpenStax University Physics: https://openstax.org/books/university-physics-volume-1/pages/preface
* NASA Beginner's Guide to Aeronautics: https://www1.grc.nasa.gov/beginners-guide-to-aeronautics/
* Mazda Motorsports: https://www.mazdamotorsports.com/

Do not invent data when a source is unavailable.
Maintain a source register with: source title; author or organisation; URL; publication date where available; relevant specification or claim; reliability; whether the source is primary or secondary; how it is used in the simulator.

Separate: verified data; published but incomplete data; engineering estimates; assumptions; placeholder values.
Never quietly turn an estimate into a verified specification.

## 6. SELECT THE EXACT MX-5 CUP SPECIFICATION
Before implementing the complete car, establish the exact vehicle generation and competition specification.
Do not mix specifications from different MX-5 generations.
Research and document:

* Engine: engine family; displacement; cylinder configuration; power; torque; torque curve; RPM range; rev limit; engine inertia if available; engine braking characteristics.
* Transmission: gear count; individual gear ratios; final drive ratio; clutch characteristics; differential type; differential locking behaviour.
* Vehicle dimensions: wheelbase; front track width; rear track width; overall dimensions; vehicle mass; weight distribution; centre of gravity if available.
* Suspension: architecture; spring rates; damper characteristics; anti-roll bars; camber; toe; caster; suspension travel; alignment ranges.
* Tyres and wheels: manufacturer; model; dimensions; compound; wheel dimensions; pressure recommendations if available; relevant tyre performance data.
* Brakes: type; rotor dimensions; caliper information; brake bias; ABS configuration if applicable; brake torque characteristics.
* Aerodynamics: drag; lift or downforce; aerodynamic balance; underbody effects where relevant.

Create a formal vehicle specification document.
If complete data is not publicly available, identify what cannot be established and choose a documented approximation strategy.
The car should remain configurable so that better data can replace estimates later.

## 7. PHYSICS ENGINE ARCHITECTURE
The physics engine must be independent from the graphics engine.
Use a modular architecture containing: vehicle state; vehicle rigid-body dynamics; tyre model; suspension model; steering model; brake model; engine model; gearbox model; differential model; aerodynamic model; road and track interaction; environmental conditions; physics integration; telemetry output.

Keep the physics state separate from Godot rendering objects.
Godot should display the state produced by the physics engine rather than being responsible for the core vehicle calculations.

Simulation timestep: implement a fixed physics timestep. Start with a documented, configurable timestep and assess its stability and accuracy through convergence tests. The rendering frame rate must not determine the physics timestep. Use an accumulator or equivalent architecture to handle different rendering frame rates.
Document: physics timestep; integration method; solver behaviour; numerical precision; stability limitations.
Provide a headless test mode.

## 8. VEHICLE DYNAMICS MODEL
Develop the vehicle model progressively.

* Stage 1 — Basic rigid-body vehicle: mass; centre of mass; position; velocity; acceleration; orientation; angular velocity; forces; moments; yaw dynamics. Establish clear coordinate conventions and units and document them.
* Stage 2 — Longitudinal dynamics: engine torque; gear ratios; final drive; wheel torque; rolling resistance; aerodynamic drag; braking force; longitudinal acceleration; engine braking. Test acceleration and braking independently.
* Stage 3 — Lateral dynamics: steering angle; yaw response; lateral acceleration; cornering forces; understeer; oversteer; vehicle stability. Begin with an appropriate simplified model, then increase fidelity when validated.
* Stage 4 — Vertical dynamics and suspension: sprung mass; unsprung mass; suspension travel; spring forces; damper forces; suspension geometry; wheel loads; body roll; pitch; weight transfer. Use a suitable multi-body or four-corner representation. Do not introduce unnecessary complexity without measurable benefit.

## 9. TYRE MODEL
Tyre behaviour is one of the highest-priority systems.
The model should eventually represent: normal load; longitudinal slip; lateral slip angle; longitudinal force; lateral force; combined slip; load sensitivity; force saturation; tyre relaxation behaviour; temperature and pressure effects if supporting data exists.

Research the Pacejka Magic Formula. Do not assume that implementing the Magic Formula automatically produces an accurate tyre. Its coefficients must come from appropriate tyre data or be explicitly identified as calibrated approximations.
Build a tyre model that can be tested independently.
Create Python plots for: lateral force vs slip angle; longitudinal force vs slip ratio; tyre force vs vertical load; combined-slip behaviour; different parameter configurations.
Ensure the tyre force model respects physically appropriate limits and sign conventions.

## 10. SUSPENSION MODEL
Represent: spring stiffness; damping; suspension displacement; suspension velocity; camber changes; toe changes where data supports them; roll and pitch; anti-roll bar effects; wheel load changes.
Use real specifications when available. Where detailed kinematics are unavailable, document the simplifications and make parameters replaceable.
Independent tests for: static equilibrium; spring response; damper response; natural frequency; transient behaviour; weight transfer.

## 11. ENGINE AND DRIVETRAIN
* Engine: RPM; torque curve; engine inertia; throttle input; engine braking; rev limit; engine response.
* Gearbox: individual ratios; gear selection; gear changes; clutch behaviour where appropriate; gear-dependent wheel torque.
* Differential: selected type; torque distribution; locking behaviour; acceleration and deceleration characteristics where relevant.

Use a documented engine torque curve rather than a simplistic constant power model.
Create tests for engine torque, gear ratios, wheel torque and engine speed.

## 12. BRAKING
Implement: brake input; front/rear distribution; brake torque; wheel rotational dynamics; tyre grip interaction; brake temperature effects if supported by data; ABS only if the selected vehicle specification requires it.
The brake system must interact with tyre load and combined-slip behaviour.
Do not model braking as simply subtracting a constant amount of vehicle speed.

## 13. AERODYNAMICS
Consider: drag; lift or downforce; speed-dependent aerodynamic loads; aerodynamic balance.
Use simplified models if the available data does not justify more. Do not spend substantial time on CFD-like behaviour if it has little practical effect on this car.

## 14. TRACK DESIGN — APEX MOTORSPORT PARK
Fictional training circuit. Initial targets (not immutable): ~3.5 km; 12 corners; ~12 m wide; moderate elevation changes; pit lane; start/finish straight; clear braking zones; multiple corner types; safe, forgiving beginner-oriented layout.

Corner teaching objectives — include: heavy braking and slow corner; medium-speed corner; long sweeping corner; S-bends; uphill corner; downhill braking zone; double-apex corner; fast flowing corner; chicane; corner where exit speed is especially important. Each corner has a clear learning objective.

Track engineering — create: centreline; width; road surface; elevation profile; banking; boundaries; pit lane; start/finish line; timing sectors; track coordinate system; racing line reference; curvature information. Use splines or another suitable representation. Surface must be continuous and physically usable; avoid abrupt geometry changes. Store in an independently inspectable/editable format.

Track analysis tools: length; corner radius; curvature; elevation; gradient; banking; width; distance along track. Create a visual track map and engineering report.

## 15. DRIVING AND INPUT SYSTEMS
* Steering wheels: angle; calibration; dead zones; range; input response; force feedback.
* Pedals: throttle; brake; clutch if required; calibration; input curves.
* Controllers: steering response; trigger input; dead zones; sensitivity; configurable layouts.

Support keyboard for development and accessibility, but not as a substitute for wheel and pedal testing.
Separate raw device inputs from simulated vehicle controls.

## 16. FORCE FEEDBACK
Use physically meaningful steering information. Investigate: steering torque; self-aligning torque; steering geometry contributions; tyre aligning behaviour; FFB scaling; latency; clipping.
Do not simply apply a constant vibration effect. Document which effects are represented vs approximated.
Use an appropriate supported input API and verify compatibility with target hardware.

## 17. TELEMETRY SYSTEM
Telemetry is a core feature. Record: timestamp; lap number; distance along track; speed; RPM; gear; throttle; brake; steering angle; position; lateral accel; longitudinal accel; yaw rate; wheel speeds; suspension travel; tyre loads; slip angles; slip ratios; sector times; lap time; plus any other reliably measurable variables.
Use a well-defined format such as CSV with a documented schema.

Dashboard (Python): speed, throttle, brake, steering traces; gear; acceleration plots; lap-time comparison; sector comparison; track map; position history. Compare two laps by distance along track. Highlight where time is gained or lost.

Driving analysis / coaching: braking earlier/later; excessive braking; poor throttle application; inconsistent corner entry; low exit speed; unnecessary steering input; different cornering speeds. Do not make unsupported claims. Distinguish objective data from interpretation. Explain why a finding matters rather than just showing a score.

## 18. TRAINING SYSTEM
* Beginner: track familiarisation; racing line visualisation; braking zone identification; corner identification; basic lap timing.
* Intermediate: consistency challenges; braking point challenges; corner speed challenges; throttle application; sector improvement.
* Advanced: ghost lap comparison; telemetry analysis; setup comparisons; consistency measurement; full lap performance analysis.

Training aids can be switched off. The game must not depend on artificial racing-line assistance.

## 19. GRAPHICS AND PRESENTATION
Simple but polished. Priorities: accurate vehicle dimensions; correct wheel positioning; suspension movement where practical; realistic car movement; clear track visibility; cockpit view; chase camera; replay camera; instrument display; speedometer; RPM and gear display; lap timing; telemetry interface.
Do not spend excessive time on interiors or scenery before physics are validated. Use Blender for car and track assets. Visual wheel rotation and suspension movement must reflect the physics state.

## 20. VALIDATION AND TESTING
Must not rely on subjective driving feel alone. Build a dedicated physics test suite.

* Mathematical tests: force and moment calculations; coordinate transformations; integration; energy consistency where applicable; unit conversions.
* Vehicle tests: static weight distribution; straight-line acceleration; braking; constant-radius cornering; steering response; suspension movement; gear changes; differential behaviour.
* Numerical tests: different timesteps; convergence; stability; repeatability; parameter sensitivity.

Validation data: compare against real reference data where available (published acceleration and braking figures, dimensions, engine output, gear ratios, measured lap data, published tyre data, suspension specs). State clearly when a comparison is not possible. Do not fabricate validation results.

Testing reports for every major system: description; conditions; expected behaviour; actual result; error/difference; pass/fail; limitations; next steps.

## 21. DEVELOPMENT ROADMAP
* PHASE 0 — Research and specification: inspect environment; establish exact MX-5 Cup generation; research specs; source register; units and coordinate conventions; initial physics spec; architecture; repo structure; roadmap. Deliverables: vehicle specification, technical research document, physics architecture document, source register, project plan. Do not begin full vehicle implementation before these exist.
* PHASE 1 — Development foundation: CMake; C++ project; automated tests; physics library; headless test runner; logging; Python analysis environment; GitHub workflow. Deliverables: compiling project, passing initial tests, documented build instructions.
* PHASE 2 — Basic physics: vehicle state; rigid-body motion; forces and moments; numerical integration; simple vehicle tests; Python visualisation. Deliverables: working prototype, test suite, graphs, model explanation.
* PHASE 3 — Vehicle systems: tyres; suspension; steering; engine; gearbox; differential; brakes; aerodynamics — each independent and tested before integration. Deliverables: tested systems, documented parameters, subsystem reports.
* PHASE 4 — Complete vehicle: integrate; full dynamics; numerical stability; straight-line, cornering, braking tests; compare to reference data. Deliverables: complete prototype, vehicle validation report.
* PHASE 5 — Track development: design; geometry; elevation; surface; boundaries; pit lane; timing; analysis tool. Deliverables: circuit, geometry docs, track map, analysis report.
* PHASE 6 — Godot integration: application; GDExtension binding; display vehicle state; track rendering; cameras; basic UI; input. Deliverable: playable prototype.
* PHASE 7 — Hardware and force feedback: wheel; pedals; controller; calibration; FFB; latency measurement; compatibility testing. Deliverables: working input, documented hardware support.
* PHASE 8 — Telemetry and training: recording; Python dashboard; lap comparisons; ghost laps; training features; data-driven coaching.
* PHASE 9 — Validation and polish: complete validation; review assumptions; improve weak areas; profile; fix bugs; presentation; documentation; demonstration build.

## 22. REPOSITORY STRUCTURE
```
README.md
docs/        project_overview/ architecture/ vehicle_specification/ physics_theory/ research/ testing/ development_log/ limitations/
physics/     core/ vehicle/ tyres/ suspension/ steering/ engine/ drivetrain/ brakes/ aerodynamics/ integration/
godot/       scenes/ scripts/ assets/ ui/ cameras/ input/
track/       geometry/ surface/ elevation/ analysis/ assets/
telemetry/   logger/ schemas/ analysis/ dashboards/ reports/
tools/       python/ calculators/ visualisation/ data_processing/
tests/       unit/ integration/ regression/ validation/
research/    sources/ papers/ specifications/ reference_data/
config/      vehicle/ simulation/ controls/
scripts/     build/ test/ utilities/
```
Adapt if needed, but keep clear boundaries between physics engine, graphical application, research and testing.

## 23. ENGINEERING DOCUMENTATION — "Engineering Development Bible"
Vehicle specification; physics handbook (every equation, variable, unit, assumption, limitation); software architecture; one document per major subsystem; testing documentation; development log; limitations register; beginner-friendly learning guide. Update docs as implementation changes.

## 24. HOW TO WORK WITH ME
I am the project owner and engineering student. For every substantial feature:
1. Explain what needs to be built. 2. Explain the engineering. 3. Explain the software architecture. 4. Identify the equations. 5. Identify the assumptions. 6. Explain the planned tests. 7. Implement. 8. Explain the code. 9. Run the tests. 10. Report results. 11. Give a practical learning exercise. 12. Update the documentation.

Code: clear names; comment complex calculations; explain non-obvious decisions; modular; include tests; avoid unnecessary abstractions; explain how to build and run.
Do not generate enormous amounts of code without first establishing the architecture. For project-wide decisions, explain options and recommend one. Ask only when a decision genuinely requires owner input. Do not re-ask for information documented in the repo.

## 25. DEVELOPMENT MANAGEMENT
Maintain: MASTER_ROADMAP.md, CURRENT_STATUS.md, NEXT_TASKS.md, DECISIONS.md, KNOWN_LIMITATIONS.md, RESEARCH_REGISTER.md, VEHICLE_SPECIFICATION.md, PHYSICS_MODEL.md, TEST_RESULTS.md, DEVELOPMENT_LOG.md.
End of each substantial session: summarise work; list files changed; list tests run; give results; outstanding issues; update status; next highest-priority task; what to learn alongside.
Never mark work complete if untested. Do not silently skip failed tests.

## 26. QUALITY REQUIREMENTS
Physical correctness; mathematical consistency; unit consistency; numerical stability; repeatability; modularity; performance; testability; documentation; maintainability.
SI units internally; document conversions at boundaries.
Separate: physical state; control inputs; simulation parameters; rendering data; telemetry data.
No arbitrary tuning constants to hide incorrect physics. Document any calibration and why.

## 27. IMPORTANT RESTRICTIONS
1. Do not invent Mazda specifications. 2. Do not invent tyre coefficients. 3. Do not invent validation data. 4. Do not claim iRacing-level accuracy without evidence. 5. Do not prioritise graphics over physics. 6. Do not build multiple cars. 7. No online multiplayer. 8. No unnecessary features before the core vehicle works. 9. Do not skip automated tests. 10. Do not hide model limitations. 11. No paid assets/software without discussing cost. 12. Prefer open-source. 13. Check licences before using external code or assets. 14. Do not copy proprietary simulation code or assets.

## 28. FIRST TASK — PROJECT DISCOVERY AND PLANNING (no full-game coding)
In order: 1. Inspect environment and repo. 2. Identify installed tools and versions. 3. Identify missing dependencies. 4. Establish exact MX-5 Cup generation/spec. 5. Research plan for the car. 6. Publicly available specs. 7. Specs needing estimation. 8. Research vehicle dynamics models. 9. Propose physics architecture. 10. Propose track data architecture. 11. Propose telemetry architecture. 12. Create repo structure. 13. Initial documentation. 14. Roadmap. 15. First small, testable task.

Return a project discovery report: recommended architecture; technologies; exact research requirements; missing vehicle data; main engineering challenges; main software risks; initial repo plan; development phases; first milestone; what I need to learn before and during it. The first milestone must be small enough to complete, test and understand.

## 29. FINAL PROJECT GOAL
A polished, standalone, single-car Mazda MX-5 Cup time-trial simulator with: physically defensible dynamics; researched vehicle spec; custom beginner-focused circuit; realistic behaviour within data limits; wheel, pedal and controller support; force feedback where supported; detailed telemetry; lap comparison; ghost laps; driving analysis; training challenges; professional documentation; comprehensive automated tests.
Most importantly, the project should demonstrate genuine understanding of the engineering behind the simulator.
