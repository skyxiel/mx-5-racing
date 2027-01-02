# MX-5 Cup Motorsport Simulator — project rules

**Start here: `docs/CURRENT_STATUS.md`** (handover: state, owner decisions, open points) and `docs/NEXT_TASKS.md`. Open the long docs only for the section you need.

**Plan since 2027-01-02: `docs/DEVELOPMENT_ROADMAP.md`** (the owner's realism directive, ADR-290), with `docs/PROJECT_AUDIT.md` and `docs/AI_MODEL_ALLOCATION.md`. Where it differs from the briefs below, it wins.

**Main brief: `docs/PROJECT_BRIEF.md`** (the owner's staged plan; cite as PB). Progress: `docs/PROGRESS.md`. Earlier briefs `docs/project_overview/MASTER_PROMPT.md` (MP §n) and `DIRECTOR_BRIEF.md` (DB §n) still apply where PB is silent (ADR-030).

**Chain of command:** the main session is the Project Director / Chief Engineer. It assigns work, reviews it and approves parameter changes. Sub-sessions report back to it and **do not start further sessions**.

## Layout
- The repo root **is** the Godot 4.8 **.NET** project (`project.godot`, Forward+, Jolt; Jolt is NOT used for the car). Language: C# (ADR-030). The Steam build of Godot cannot run C#; use the .NET editor.
- Godot-facing content lives under `godot/` (scenes, scripts, ui, cameras, input, assets) → `res://godot/...`.
- Non-Godot folders (`sim/`, `tests/`, `tools/`, `telemetry/`, `research/`, `build/`) get an empty `.gdignore` so the editor doesn't scan them.
- Physics library `sim/`: plain .NET, no Godot references, `double`, 240 Hz tick with 8 internal substeps (ADR-031); builds and tests headless with `dotnet test`. A thin C# adapter under `godot/` drives it and converts axes and floats. The old C++ version was removed on 2026-12-28 (ADR-066); it is in the Git history.
- Numbers live in data files and `CarSpec` (loaded from the parameter DB), never buried in code.
- Status/management docs (§25) live in `docs/` root: MASTER_ROADMAP, CURRENT_STATUS, NEXT_TASKS, DECISIONS, KNOWN_LIMITATIONS, RESEARCH_REGISTER, VEHICLE_SPECIFICATION, PHYSICS_MODEL, TEST_RESULTS, DEVELOPMENT_LOG.

## Non-negotiables (§26–27)
- SI units internally; conversions only at boundaries, documented.
- Never invent Mazda specs, tyre coefficients or validation data. Tag every value **VERIFIED / PUBLISHED-INCOMPLETE / ESTIMATED / ASSUMED / UNKNOWN** (ADR-018) and give its RESEARCH_REGISTER id.
- **Parameter database** `config/vehicle/mx5_cup_2026.json` is the single source of truth. Only `technical-researcher` edits it, and only with director approval (ADR-019). Everyone else proposes changes in their report. The same applies to `RESEARCH_REGISTER.md`.
- Keep four things separate: what the real car is documented to do / what theory predicts / what the sim does / what is unverified.
- Prefer the smallest model that available data can support and tests can validate.
- Fixed physics timestep, decoupled from render rate. Headless mode always works.
- No tuning constants hiding wrong physics; calibrations are documented in DECISIONS.md.
- Never mark work done untested; never skip failing tests silently.
- Follow PB's stage order: finish one drivable slice before the next. No multiplayer.

## Agents (`.claude/agents/`)
| Agent | Owns |
|---|---|
| `project-manager` | Roadmap, status files, task breakdown, session summaries |
| `software-architect` | Module boundaries, interfaces, repo structure, DECISIONS.md |
| `technical-researcher` | Mazda/MX-5 Cup data, sources, RESEARCH_REGISTER, VEHICLE_SPECIFICATION |
| `obsidian-research` | Research notes in the owner's Obsidian vault (path in `MX5_VAULT`), kept in sync with RESEARCH_REGISTER |
| `vehicle-dynamics-researcher` | Vehicle dynamics engineer: rigid body/6-DOF, weight transfer, aero, overall physical consistency |
| `tyre-engineer` | Tyre research, force model, calibration process, tyre validation |
| `suspension-engineer` | Suspension geometry, springs/dampers/ARBs, suspension-mediated load transfer |
| `powertrain-engineer` | Engine, SADEV gearbox, final drive, LSD, drivetrain inertia |
| `brake-steering-engineer` | Brakes, steering system, self-aligning torque → force feedback |
| `simulation-engineer` | PHYSICS_MODEL.md, conventions, integrator/timestep, model-to-code spec |
| `csharp-developer` | C# physics library `sim/`, CarSpec, headless runner, xUnit, Godot adapter |
| `godot-developer` | Scenes, C# game scripts (porting old GDScript), cameras, HUD, input mapping, rendering physics state |
| `python-developer` | Analysis tools, plots, telemetry dashboard, track tools |
| `ui-developer` | Menus, settings, HUD and telemetry screens, the shared theme |
| `release-engineer` | Builds, packaging, GitHub Actions, versions, changelog, launcher |
| `test-runner` | Runs the existing checks and reports only results; edits nothing |
| `testing-engineer` | QA and validation: independent review, xUnit, validation lab (DB §6), TEST_RESULTS.md |

Hand-offs: researcher → dynamics researcher → simulation-engineer (spec) → csharp-developer (code) → testing-engineer (verify) → project-manager (status). Godot adapter (csharp-developer) → godot-developer (display, input, UI). Architect reviews any cross-module change.

**Cost rules (owner, 2026-12-27).** Each agent file sets its own model and effort: haiku/low for running checks and status notes, sonnet/medium for screens, tools and builds, opus/high only for physics. Reuse a running agent with a follow-up message before starting another. Give it file paths and the finished-when test, not background. Small edits stay in the main session: starting an agent costs more than it saves.

## Agent report format (DB §9)
Every agent ends with: **Task** · **Sources used** · **Assumptions** · **Files changed** · **Findings** · **Proposed parameter changes / register entries** (never applied directly) · **Outstanding questions** · **Validation performed**.
