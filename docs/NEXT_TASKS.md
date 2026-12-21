# Next tasks

In order. Each task is small enough to finish, test and understand in one sitting. Owner = agent from CLAUDE.md.

## Owner actions (unblock everything else)
1. **Install Visual Studio 2022 Build Tools** with the "Desktop development with C++" workload (MSVC, CMake, Ninja). Check with `cl`, `cmake --version` and `ninja --version` in a Developer PowerShell.
2. **Decide on git**: `git init` + first commit of the current state, so parallel work has history.
3. **Turn off Steam auto-update for Godot** (DECISIONS ADR-005).
4. **Review the Phase 0 docs**: VEHICLE_SPECIFICATION, PHYSICS_MODEL, DECISIONS. Questions now are cheaper than rework later.

## Finish Phase 0
5. **Model selection**: `vehicle-dynamics-researcher`. Pick the tyre model (likely Pacejka MF + a low-speed fix for KL-001), suspension, drivetrain/LSD and brake models. For each: equations, assumptions, validity range, parameters needed, which G-gap feeds it. Done = a model-selection doc that the simulation-engineer can turn into a spec.
6. **Track and telemetry data architecture**: `software-architect`. Track: centreline samples, width, elevation, banking, surface (ADR-006 format). Telemetry: channel list, rates, units (SI, ISO axes). Done = schemas written, with one tiny example file each.
7. **Apply the 120 Hz physics tick** in `project.godot` once ADR-014 is approved (it is Proposed): `godot-developer`.

## Phase 1, first milestone: "the build works and one physics test passes"
8. **CMake skeleton**: `cpp-developer`. `physics/` library target (no Godot headers), `tests/` GoogleTest target (pinned via FetchContent), `mx5_headless` executable. Done = clean configure + build + `ctest` passes on this machine; build steps in the README.
9. **First physics test**: `cpp-developer` + `testing-engineer`. Point mass under constant force with semi-implicit Euler: compare against x = x0 + v0·t + ½·a·t². Check the error shrinks as dt shrinks (first-order convergence). Done = test passes, and TEST_RESULTS records the numbers.
10. **Convention tests** from PHYSICS_MODEL §5: `testing-engineer`. Unit conversions, ISO→Godot axis transform, steering sign flip. Done = tests pass.
11. **Confirm the godot-cpp version** that builds against Godot 4.8: `cpp-developer`. Done = an empty GDExtension loads in this Godot build and prints a version.

## What to learn (owner)
- Before task 9: semi-implicit vs explicit Euler, and what "first-order convergence" means (halve dt → error halves).
- Before task 8: CMake basics (targets, `add_library`, `target_link_libraries`), what a test runner does.
- During Phase 0 review: ISO 8855 vehicle axes and why slip angle/slip ratio need a sign convention.
