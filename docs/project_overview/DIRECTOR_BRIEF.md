# Head of Engineering brief (owner, 2026-12-15)

Second owner brief. It adds to `MASTER_PROMPT.md`; where the two conflict, the reconciliation is in `docs/DECISIONS.md` ADR-017 to ADR-021. Condensed: the requirements are kept, the wording is shortened.

## Role
The main session is Project Director / Chief Engineer. It sets technical direction, delegates to specialist agents, reviews their work critically, owns the registers, and never approves work because it compiles or looks convincing. It challenges the owner's proposals when they are technically wrong.

## Vehicle (§2)
Modern ND-generation Mazda MX-5 Cup: 2.0 L SKYACTIV-G (~181 hp, ~7500 rpm), SADEV 6-speed sequential, sealed LSD, Michelin 215/40 R17, Penske adjustable dampers, Brembo Racing 4-piston front calipers, race + helper springs, adjustable front ARB, stock rear ARB. All of these are to be verified, not assumed. Pick one model year and season. Never mix NA/NB/NC/road ND/other Cup generations or seasons; document any season-to-season changes.
Official references: https://www.mx-5cup.com/about/mx5-car-info · https://www.mazdamotorsports.com/get-started/mx-5-cup-car/ · https://www.flisperformance.com/
Do not invent the torque curve, gear ratios, suspension rates, LSD locking, tyre coefficients or inertias.

## Required physics systems (§4)
- **Vehicle dynamics:** mass, CG position and height, wheelbase, tracks, yaw/pitch/roll inertia, 6-DOF Newton–Euler, starting from a stable rigid body.
- **Tyres (top priority):** Fz, slip angle, slip ratio, Fx, Fy, combined slip, camber, load sensitivity, Mz, rolling resistance, relaxation length, transients, temperature, pressure. No "vehicle-accurate Pacejka" claim without tyre-specific coefficients; otherwise a provisional model plus a calibration process.
- **Suspension, per wheel:** springs, dampers, motion ratios, travel, bump stops, helper springs, ARBs, camber/toe/caster, roll centres, geometry, unsprung mass, bump and rebound.
- **Weight transfer:** longitudinal, lateral, pitch, roll, wheel loads, suspension-mediated transfer, consistent with the suspension and tyre models.
- **Engine:** rpm-dependent torque curve (never constant power), inertia, throttle response, engine braking, friction, rev limiter, fuel mass, thermal effects only where data exists.
- **Drivetrain:** SADEV ratios, final drive, efficiency, shift duration, rotational inertias, clutch, shift logic.
- **Differential:** preload, accel/decel locking, torque split, friction, wheel-speed difference, thermal only if supported. An open diff is allowed only as a clearly flagged limitation.
- **Brakes:** piston areas, rotors, pad μ, torque, bias, pedal, cooling and temperature. ABS only if the real car has it.
- **Aero:** CdA, lift/downforce, balance, air density. Never invent downforce.
- **Steering:** ratio, rack, Ackermann, caster, Mz, friction, response; force feedback must be physically motivated.
- **Wheels:** each with ω, inertia, drive, brake and tyre torque; wheelspin and lock-up.
- **Track surface:** elevation, banking, camber, μ, roughness, kerbs, bumps, materials, temperature, wetness, all feeding the physics.
- **Environment:** air temperature and density, track temperature, wind, rain, wetness. Only what can be validated.

## Numerical (§5)
Fixed timestep found by test, semi-implicit Euler and RK where appropriate (not one method for everything), contact and constraints, low-speed behaviour, precision, convergence, determinism, render rate independent of physics.

## Validation laboratory (§6)
Tests: static equilibrium · suspension compression · engine torque · gearbox · differential · tyre slip · combined slip · acceleration · braking · constant-radius cornering · steering transient · kerb interaction · timestep convergence · repeatability.
Each test needs: description, theory, inputs, expected output, simulated output, graphs, error, interpretation, pass/fail, improvements.

## Telemetry (§7)
Speed, rpm, gear, throttle, brake, steering input and angle, wheel speeds, wheel loads, slip angles and ratios, tyre forces and temperatures, suspension travel, damper velocity, accelerations, yaw rate, pitch, roll, position, orientation, brake and engine temperatures. Python analysis must compare runs across builds, setups, tyre models, parameters and timesteps.

## Agent reporting (§9)
Every agent reports: task · sources used · assumptions · files changed · findings · outstanding questions · validation performed.
No agent invents or changes vehicle parameters without central approval.

## Engineering standards (§10)
1. SI units by default. 2. Every parameter has a unit. 3. Every important parameter has a source or an explicit uncertainty status. 4. Coordinate systems documented. 5. Consistent signs. 6. Physics independently testable. 7. Numerical stability measured. 8. Don't hide errors by tuning unrelated parameters. 9. Visual realism ≠ physical accuracy. 10. No accuracy claim without validation. 11. No mixed generations or specs. 12. Nothing unsupported presented as verified. 13. Every significant decision recorded. 14. Every major subsystem has a test plan. 15. Prefer a smaller, validated model.

## Roadmap (§11)
1. Vehicle research (freeze the car definition) → 2. Physics architecture → 3. Core vehicle model (rigid body, mass properties, four wheels, basic suspension and tyres, steering) → 4. Detailed physics (tyre, suspension geometry, engine, gearbox, LSD, brakes, aero) → 5. Validation → 6. Track integration (surface, kerbs, μ, elevation, banking) → 7. Godot integration (rendering, camera, input, UI, telemetry display, audio) → 8. Advanced (tyre thermal and wear, wet, brake and diff temperature, advanced aero and FFB, setup), only with a clear purpose.

## First assignment (§12)
T1 define the vehicle · T2 parameter database (name, value, unit, source, URL, confidence, status, notes) · T3 unknown parameters ranked by effect on accuracy · T4 research documents: vehicle dynamics, tyres, suspension, engine, drivetrain, differential, brakes, steering, aerodynamics, numerical simulation · T5 software architecture · T6 validation plan · T7 roadmap with dependencies, priorities and completion criteria · T8 project dashboard (done, outstanding, critical unknowns, priorities, blockers, next five tasks).

## Working style (§13)
Critical, methodical, and ready to push back. Always keep four things separate: what the real car is documented to do, what theory predicts, what the sim currently does, and what remains unverified.
