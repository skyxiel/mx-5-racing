# Current status (2026-12-15)

**Phase 0 (research and specification): most deliverables are written, two are still missing, and nothing has been reviewed by the owner yet.**

## What exists
| Area | Files | State |
|---|---|---|
| Vehicle spec | `docs/VEHICLE_SPECIFICATION.md`, `docs/RESEARCH_REGISTER.md` (RR-001…RR-009) | ND2 Mazda MX-5 Cup (Whelen series), 2026 IMSA rules. Every value tagged. Gaps G-01…G-11 listed |
| Physics conventions | `docs/PHYSICS_MODEL.md`, `docs/KNOWN_LIMITATIONS.md` (KL-001…KL-015) | SI, ISO 8855 axes, sign conventions, ISO→Godot transform, dt = 1/960 s (unvalidated), semi-implicit Euler, update order |
| Architecture | `docs/DECISIONS.md` (ADR-001…ADR-016) | Module boundaries, binding in `godot_ext/`, controls-in/state-out interface, fixed-step loop, toolchain, data formats, input decisions, vehicle choice |
| Folder layout | repo root | `godot/{scenes,scripts,assets,ui,cameras,input}`; non-Godot folders with `.gdignore` |
| Input layer | `godot/input/`, `config/controls/default_controls.json`, `godot/scenes/input_debug.tscn` | Built and tested headless with keyboard only (see TEST_RESULTS) |
| Cameras / HUD | `godot/cameras/`, `godot/ui/`, `godot/scenes/hud_camera_test.tscn` | Being built by another session on mock state |
| C++ physics | none | Not started (Phase 1) |

## Blockers and risks
1. **No C++ toolchain**: no MSVC, CMake or Ninja on this machine. Installing Visual Studio 2022 Build Tools ("Desktop development with C++") covers all three. Owner action.
2. **Not a git repository.** Several sessions edit this folder in parallel with no history. Owner decision: `git init` + first commit.
3. **godot-cpp for Godot 4.8 is not confirmed** (DECISIONS ADR-005). Has to be checked before any binding code.
4. **Steam auto-updates Godot**, which could silently change the engine version under the binding. Recommendation: turn off auto-update for Godot in Steam.
5. **Proposed 120 Hz Godot physics tick** (DECISIONS ADR-014, PHYSICS_MODEL §2) is not applied in `project.godot` yet.
6. **Biggest data gap: tyre force data** (G-01), then CG/inertias (G-02), engine torque curve (G-03), suspension (G-04), LSD (G-05).

## Phase 0 still to do
- Model selection (vehicle-dynamics-researcher): which tyre, suspension, drivetrain and brake models, with equations and parameter needs (KL-014).
- Track data architecture and telemetry architecture (§28 items 10–11); ADR-006 fixes only the file formats.
- Owner review of all Phase 0 docs.
