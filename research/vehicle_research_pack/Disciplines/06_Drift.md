# Drift — Discipline Design

## Three reference vehicles
- Nissan Silvia S15 — Ryan Litteral reference, RB26, listed around 900 hp.
- Toyota GR86 Drift Car '24 — GT7 describes a 3.4 L 2JZ-based 887.6 BHP D1GP car.
- 2026 Ford Mustang RTR Spec 5-FD — James Deane, listed at 1,249 hp.

## Core principle
Drift must emerge from the same tyre, suspension, steering, drivetrain and rigid-body physics as circuit driving. Do not implement a scripted drift mode, auto-countersteer, arbitrary rear-grip reduction or a score multiplier that changes vehicle dynamics.

## Scoring (later)
Score line, angle, speed, zone proximity and transitions only after basic vehicle dynamics are validated. Scoring must observe the car; it must not control the car. Clearly separate judging logic from physics.

## Required systems
Large steering angle, steering rack geometry, Ackermann, caster, front tyre self-aligning torque, rear tyre combined slip, differential locking, clutch, engine torque delivery, tyre temperature/wear and high-power cooling.

## Validation
Constant-radius sustained drift, left-right transition, throttle modulation, clutch input, differential comparison, tyre overheating, steering-angle limits and low-speed stability.
