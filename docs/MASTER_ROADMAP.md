# Master roadmap (replaced)

> **Replaced on 2027-01-02 by [DEVELOPMENT_ROADMAP](DEVELOPMENT_ROADMAP.md).** This is the first plan from December 2026, for a C++ version that no longer exists. Its status column is not correct. Kept as history only.

Phases from MASTER_PROMPT §21. A phase is **done** only when its exit criteria are met and tested (§26).
Status values: NOT STARTED / IN PROGRESS / DONE / BLOCKED.

| Phase | Goal | Status | Exit criteria |
|---|---|---|---|
| 0 | Research and specification | IN PROGRESS (most deliverables written 2026-12-15) | Vehicle spec, source register, physics conventions, architecture decisions, **model selection**, track and telemetry data architecture, project plan, all reviewed by the owner |
| 1 | Development foundation | NOT STARTED, BLOCKED on toolchain | CMake C++ library + GoogleTest + `mx5_headless` build from a clean checkout; first tests pass; build instructions documented; git repo |
| 2 | Basic physics | NOT STARTED | Rigid-body state, forces/moments, integrator; analytic tests pass; timestep convergence shown; Python plots |
| 3 | Vehicle systems | NOT STARTED | Tyre, suspension, steering, engine, gearbox, differential, brakes, aero: each tested alone |
| 4 | Complete vehicle | NOT STARTED | Integrated car stable; straight-line, cornering, braking tests vs reference data; validation report |
| 5 | Track | NOT STARTED | Circuit geometry, elevation, surface, timing; analysis report |
| 6 | Godot integration | STARTED EARLY (see note) | GDExtension binding; Godot shows physics state; cameras, HUD, input; playable prototype |
| 7 | Hardware and force feedback | STARTED EARLY (input calibration only) | Wheel/pedals/controller working and calibrated on real hardware; FFB; latency measured |
| 8 | Telemetry and training | NOT STARTED | Recording, dashboard, lap comparison, ghost laps, coaching |
| 9 | Validation and polish | NOT STARTED | Full validation, assumptions reviewed, profiling, demo build |

## Note on work done out of order
Two pieces of Phase 6/7 Godot work were built during Phase 0, because they need no vehicle physics:
- The input layer (`godot/input/`): raw devices → normalised `VehicleControls`, with calibration from JSON.
- Cameras and HUD (`godot/cameras/`, `godot/ui/`), driven by a mock vehicle state.
Neither computes vehicle dynamics. Both will be wired to the C++ library through the binding (DECISIONS ADR-003) in Phase 6.

## Critical path
Phase 0 model selection → toolchain installed → Phase 1 skeleton → Phase 2 rigid body + convergence test (validates dt, KL-002) → Phase 3 tyre model (biggest data gap, VEHICLE_SPECIFICATION G-01) → Phase 4 → Phase 6 binding.
