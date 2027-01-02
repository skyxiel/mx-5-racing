# DECISIONS — architecture decision log

Owner of this file: `software-architect` (MASTER_PROMPT §25). Each entry is an ADR
(Architecture Decision Record): **context** (the problem), **decision**, **alternatives**
considered, **consequences** (what it costs and what it forces), **status**.

Status values: **Accepted** (in force), **Accepted — implemented** (already in the code),
**Proposed** (recommended, needs owner OK or a later phase), **Superseded by ADR-xxx**.

Never edit an accepted decision in place to change its meaning — add a new ADR that
supersedes it, so the reasoning history stays readable.

Coordinate frames, axis signs, units and the timestep value are **not** decided here: they
belong to `docs/PHYSICS_MODEL.md` (simulation-engineer). ADRs below refer to it as
"the conventions".

| # | Title | Status |
|---|---|---|
| 001 | Module boundaries and dependency direction | Accepted |
| 002 | GDExtension binding lives in `godot_ext/` | Accepted |
| 003 | Interface across the binding (controls in, state out) | Accepted |
| 004 | Fixed-step loop: core owns the accumulator, Godot drives it per frame | Superseded by ADR-013 |
| 005 | Build toolchain (CMake, MSVC, godot-cpp, GoogleTest, headless runner) | Accepted — tools not yet installed |
| 006 | Data formats: vehicle config, track, telemetry | Accepted (format only; schemas later); SI-only rule superseded by ADR-016 |
| 007 | Input map holds keyboard only; joypads/wheels read by explicit device + axis | Accepted — implemented |
| 008 | `config/` is `.gdignore`'d: dev-only loading via res://, exported builds need a plan | Proposed |
| 009 | Coordinate/unit conventions are owned by PHYSICS_MODEL.md | Accepted |
| 010 | Vehicle: ND2 Whelen Mazda MX-5 Cup car, 2026 IMSA spec (one car, no mixed generations) | Accepted |
| 011 | Physics axes ISO 8855; ISO→Godot rotation and double→float only in the binding | Accepted |
| 012 | Steering: sign flip only in the binding, scaling to an angle only in C++ | Accepted |
| 013 | Timestep dt = 1/960 s, integer substeps per Godot physics tick (supersedes ADR-004) | Accepted — dt is an ASSUMPTION pending T-NUM-2 |
| 014 | Godot physics ticks = 120 Hz | Proposed — `project.godot` not changed yet |
| 015 | Integrator: semi-implicit Euler, unit quaternion for orientation, deterministic build | Accepted |
| 016 | Config files may use published units; the loader converts (supersedes ADR-006 SI-only rule) | Accepted |
| 017 | Director brief adopted; keep current repo layout (numbered-folder proposal mapped, not applied) | Accepted |
| 018 | Status tags: VERIFIED · PUBLISHED-INCOMPLETE · ESTIMATED · ASSUMED · UNKNOWN (PLACEHOLDER folded into ASSUMED) | Accepted — docs to be migrated |
| 019 | Parameter database = `config/vehicle/*.json`; single source of truth; central approval for changes | Accepted |
| 020 | Registers in Markdown/CSV, not .xlsx | Accepted |
| 021 | Phase order follows the director brief; Godot work frozen at mock-state prototype until Phase 7 | Accepted |
| 022 | Reference build = 2025-MY Cup car, homologation v20, 2026 IMSA rules; tyre 20/61-17 | Accepted |
| 023 | SADEV ratios: input stage 22/19 reading adopted (ESTIMATED) | Accepted — confirm with onboard rpm/speed |
| 024 | ABS/EBD: OEM 2023 unit present; modelled as active, calibration UNKNOWN; brake bias fixed | Accepted — confirm with Flis |
| 025 | Body sits on four corner spring–dampers from stage 1; load-transfer formulas become test oracles | Accepted |
| 026 | Numerics: dt 1/960 s kept (fallback 1/1920 s); implicit per-wheel spin/slip update; stick/slip friction; penalty contact (amends ADR-013, ADR-015) | Accepted — pending convergence tests |
| 027 | Phase 1 model selections and estimates approved (tyre MX5-T1, torque curve, CG/inertias, CdA) | Accepted |
| 028 | Extra dev placeholders accepted as ASSUMED; stage-1 test-only anchor spring and external loads approved | Accepted |
| 029 | Vehicle definition v1 frozen (DB schema 1.1.0, 202 params); MSVC + CMake installed; stage-1 C++ unblocked | Accepted |
| 030 | Owner brief (PROJECT_BRIEF.md) adopted: Godot 4.8 .NET + C#, physics in `sim/` at 240 Hz; C++ library and GDExtension dropped | Accepted |
| 031 | Stage-1 review: 8 substeps per 240 Hz tick (1/1920 s); low-speed tread-deflection limit approved; stage-1 TEST-VALUEs accepted for development; two spec corrections | Accepted |
| 032 | Researched stage-1 values approved (steering geometry, suspension, dampers, ARBs, brakes, wheel inertia, Crr); road-test reference adopted; RR-059…RR-077, RR-091…RR-103 to be registered | Accepted |
| 033 | Garage first scope approved (5 tyres, ~10 adjustments, overlay layer); road base allowed for open mode; loose-surface model and `config/sim/surfaces.json` accepted; RR-110…133, RR-140…147 to be registered | Accepted |
| 034 | Modification architecture adopted (component builds, mass composition, capability gating, ADR-033 migration); open questions settled; aero drag in the stock car; implementation order | Accepted |
| 035 | Physics stays in C# (owner decision 2026-12-21); BIB §2.1 "C++" read as "the independent physics library", which is `sim/` in C# | Accepted |
| 036 | WP-2/3/4 findings: KL-047 fix F-1, EBD before ABS, T-NUM-9 split, T-STR-7 report-only, W-1..4 | Accepted |
| 037 | Tyre calibration: common reference load, chain rooted at the OE road tyre, free evidence only, Cup tyre stays ESTIMATED-low | Accepted |
| 038 | Refit road μ_x0 with drag in the car; road CdA 0.7 ASSUMED; R-047-1 must be shown to detect the defect | Accepted |

---

## ADR-001 — Module boundaries and dependency direction

**Context.** §7 and §26 require the physics to be independent of the graphics engine and
headless-testable; Godot must only *display* physics state. Without a hard boundary, it is
very easy for vehicle maths to creep into GDScript (e.g. "just compute speed here") and
then nobody can test it without launching the game.

**Decision.** Five modules, with dependencies pointing **one way only** (arrow = "may use"):

```
                 ┌──────────────────────┐
 Godot app  ───► │ godot_ext/ (binding) │ ───► physics/ (C++ core library)
 godot/          └──────────────────────┘          ▲
                                                   │ links
                       tools/headless runner ──────┘
                       tests/ (GoogleTest) ────────┘

 telemetry/  = file format + Python analysis; reads CSV written by the core.
 tools/ (Python) = offline analysis, plots, track generation. Reads/writes files only.
```

| Module | Folder | Language | May depend on | Must NOT depend on |
|---|---|---|---|---|
| Physics core | `physics/` | C++17 | C++ standard library, small header-only libs (e.g. JSON parser, ADR-006) | Godot, godot-cpp, any renderer, OS input |
| Binding | `godot_ext/` | C++17 + godot-cpp | physics core, godot-cpp | — (it is the only place both worlds meet) |
| Godot app | `godot/` | GDScript, scenes | binding classes, Godot | vehicle maths of any kind |
| Telemetry | `telemetry/` | core writes CSV (C++); analysis in Python | the CSV schema | Godot |
| Python tools | `tools/`, `track/analysis/` | Python | files (CSV/JSON) | the running game; C++ internals |

Rules that follow:
- Godot's own physics (Jolt) is used only for non-car things if ever needed (e.g. cones); it never touches the car.
- The core logs telemetry itself (it has every variable at every tick); Godot does not assemble telemetry rows.
- Python tools talk to the sim through **files**, not through bindings. If live data is ever needed it is a later ADR.

**Alternatives.**
- *Physics in GDScript or Godot's physics engine* — rejected: no headless unit tests, tied to the renderer's frame loop, and Jolt is a general rigid-body engine, not a tyre/suspension model.
- *Python bindings to the core (pybind11) for tools* — not now: adds a second binding to maintain. Files are enough for offline analysis. Revisit if a tool needs to call the model directly (e.g. tyre-curve plotting from the exact C++ code).

**Consequences.** Every physical quantity Godot shows must be exposed by the binding — slightly more plumbing, but the plumbing *is* the test boundary. Any PR that adds a Godot include under `physics/` is a boundary violation and is rejected.

**Status.** Accepted.

---

## ADR-002 — GDExtension binding lives in `godot_ext/`

**Context.** CLAUDE.md allows the binding in `physics/integration/` *or* `godot_ext/`. One must be chosen before any code exists.

**Decision.** **`godot_ext/`** at the repo root (with a `.gdignore`, like other non-Godot source folders). The built library and its `.gdextension` descriptor are *output* into `godot/bin/` (e.g. `godot/bin/mx5_physics.gdextension` + `godot/bin/windows/mx5_physics.dll`), because Godot can only load an extension from inside `res://`.

**Why not `physics/integration/`.** In §22, `physics/integration/` sits beside `tyres/`, `brakes/`, `suspension/` — in a physics library "integration" naturally means **numerical time integration** (the integrator: Euler, RK4…). Putting Godot code there would (1) collide with that meaning and (2) place Godot headers *inside* the tree that must contain none, so a simple rule like "nothing under `physics/` includes godot-cpp" could no longer be checked with one grep.

**Alternatives.** `physics/integration/` (rejected above); `godot/extensions/src/` (rejected: puts C++ sources in the Godot-scanned tree and mixes build inputs with project assets).

**Consequences.** `physics/integration/` stays reserved for the integrator. CLAUDE.md still mentions both options — its owner should reduce that line to `godot_ext/` (not changed here; this session only edits DECISIONS.md). `godot/bin/` holds build outputs; whether binaries are committed to git is decided when the repo is initialised (ADR-005).

**Status.** Accepted.

---

## ADR-003 — Interface across the binding (controls in, state out)

**Context.** §26 asks to keep five kinds of data separate: physical state, control inputs, parameters, rendering data, telemetry data. The binding is where control inputs enter and rendering data leaves; if this interface is fuzzy, Godot ends up poking at internal physics objects.

**Decision.** The core exposes plain C++ value types (no pointers into internals) and one façade class. Names are indicative; the cpp-developer finalises them.

*In — `ControlInputs` (one per simulation tick):*

| Field | Range | Meaning |
|---|---|---|
| `steering` | −1 … +1 | fraction of steering-wheel lock |
| `throttle` | 0 … 1 | pedal travel |
| `brake` | 0 … 1 | pedal travel (not force) |
| `clutch` | 0 … 1 | pedal travel; 1 = pressed = disengaged |
| `gear_up`, `gear_down` | bool | true on exactly one simulation tick per press |

These mirror `godot/input/vehicle_controls.gd` exactly. They are dimensionless, so no SI conversion applies. Two deliberate rules:
1. **Steering sign is converted in the binding, once.** Godot's `VehicleControls` uses +1 = clockwise / car turns right (driver's view). The core uses whatever sign the conventions (PHYSICS_MODEL.md) choose — if that is ISO 8855, positive steer is *left*. The binding does the flip in one function with a unit test; nothing else may flip signs.
2. **Gear pulses are latched as events.** Godot may produce a `gear_up` on a frame where zero or several sim ticks run (ADR-004). The binding stores "one pending shift" and hands it to the **first** sim tick that runs, then clears it. A press is never lost and never doubled.

*Out — `VehicleState` snapshot (read-only copy, after each tick):*
- time: sim time [s], tick index
- chassis pose: position [m], orientation (unit quaternion), linear and angular velocity — in the conventions' world frame
- per wheel (FL, FR, RL, RR): steer angle [rad], spin angle [rad] and speed [rad/s], suspension travel [m], contact flag
- driver displays: speed [m/s], engine speed [rad/s], gear (int, −1 = R, 0 = N), pedal/steer values as applied
- later (Phase 2+): steering-rack torque for force feedback

*Godot side:* a GDExtension class (e.g. `Mx5Vehicle`, a `Node`) with `set_controls(...)`, `get_state()` returning a typed object/Dictionary, `reset(...)`, and `load_config(path)`. The binding converts the conventions' frame to Godot's frame (Godot: Y up, −Z forward, right-handed) **in one place**; the HUD converts m/s → km/h and rad/s → rpm at display time only.

Rendering-only data (interpolated pose, ADR-004) is computed in the binding from two consecutive `VehicleState`s; it never feeds back into physics. Telemetry is written by the core, not read through this interface.

**Alternatives.**
- *Expose internal objects (tyre, engine…) to GDScript* — rejected: breaks the boundary and makes refactoring the core a Godot-breaking change.
- *Pass raw device input to the core* — rejected by §15 ("separate raw device inputs from simulated vehicle controls"); the input layer already normalises.
- *Steering in radians of road-wheel angle* — rejected: the wheel→road-wheel ratio and rack geometry are physics (steering model, §7), so the core should receive driver intent and compute the angle itself.

**Consequences.** Adding a HUD readout means adding a field to `VehicleState` (cheap, deliberate). The snapshot copy costs a few hundred bytes per tick — negligible.

**Status.** Accepted. Field list is a starting set; additions don't need a new ADR, changes of meaning or sign do.

---

## ADR-004 — Fixed-step loop: core owns the accumulator, Godot drives it per frame

**Context.** §7: fixed physics timestep, independent of render frame rate, with an accumulator, and a headless mode. Vehicle models with stiff tyres/suspension typically need a much smaller step than 60 Hz (the value is the simulation-engineer's call, via convergence tests). Someone has to decide *who counts time*.

**Decision.**
- The core provides `step(controls)` (advances exactly one fixed `dt`) **and** a small engine-independent `FixedStepRunner`: `advance(real_elapsed_s)` adds to an accumulator and runs `floor(acc / dt)` ticks, returning the interpolation factor α = leftover/dt.
- **Godot calls `advance(delta)` once per rendered frame** from the binding's `_process`. The binding draws the car at `lerp(previous_state, current_state, α)`, so motion is smooth even when frame rate and sim rate don't divide evenly.
- Controls are sampled once per frame and held for all ticks of that frame (gear pulses: first tick only, ADR-003).
- A **max ticks per frame** cap prevents the "spiral of death" (a slow frame causing more ticks, causing a slower frame…). If hit, the sim runs slower than real time and a warning counter is shown in the debug HUD — it never silently changes `dt`.
- The headless runner uses the same `FixedStepRunner` (or calls `step` in a plain loop as fast as possible), so dev and test runs execute identical code.
- Single-threaded for now.

**Alternatives.**
- *Use Godot's `_physics_process` and set `physics_ticks_per_second` to the sim rate* — rejected: couples the sim to engine settings, also runs Jolt/other physics at that rate, Godot caps steps per frame on its own terms, and the headless C++ tests would not exercise the same loop.
- *Sim on its own thread at a fixed real-time rate* — deferred: needed only if force feedback demands a steady high rate (§16) independent of rendering. Adds locking/double-buffering complexity. Revisit in the FFB phase; the snapshot interface (ADR-003) is already thread-friendly.

**Consequences.** The input layer currently refreshes `VehicleControls` in `_physics_process` (Godot's tick, 60 Hz by default). That is fine for analog values; gear pulses are safe because of the latch. Input latency is at most one render frame — acceptable for now, revisit with FFB.

**Status.** Superseded by ADR-013 (the outer loop is Godot's `_physics_process`, not `_process`). The step cap, display-only interpolation and gear-pulse latch survive in ADR-013.

---

## ADR-005 — Build toolchain

**Context.** §4 names C++, CMake, GoogleTest, GDExtension. godot-cpp (the official C++ bindings for GDExtension) must match the engine's API. Checked on this machine on 2026-12-15 (see "Missing tools" below).

**Decision.**

| Item | Choice | Reason |
|---|---|---|
| Build system | **CMake** (current 3.x/4.x release, minimum set by the chosen godot-cpp tag) + **Ninja** generator | §4; one build for core, tests, runner and binding. godot-cpp supports CMake officially, though its docs call it secondary to SCons — if the CMake path fails for the binding, fall back to SCons for `godot_ext/` only (core and tests stay CMake). |
| Compiler | **MSVC** (Visual Studio 2022 Build Tools or Community, workload "Desktop development with C++") | Same compiler family as official Godot Windows builds and godot-cpp's primary Windows target; ships with its own CMake + Ninja. clang-cl is an acceptable second compiler later (good for extra warnings). MinGW rejected: ABI/CRT mixing headaches with MSVC-built engines. |
| Language | **C++17** for core and binding | godot-cpp requires C++17; one standard for both avoids surprises. Bump only with a reason. |
| godot-cpp | **Pinned tag/commit**, bindings generated from *this exact engine's* API: run `godot --dump-extension-api` with the 4.8 binary and point godot-cpp's custom-API-file option at the result; `.gdextension` gets `compatibility_minimum = "4.8"` | godot-cpp changed versioning (v10.x on master, in beta, targets 4.3+ via `api_version`; per-version branches stopped at 4.5). No confirmed 4.8 branch found (sources below). Generating from the installed engine removes guesswork. **Action for cpp-developer:** confirm the newest godot-cpp tag that builds against the 4.8 API dump before writing code, and record the commit here. |
| Tests | **GoogleTest**, pulled with CMake `FetchContent` at a pinned release tag | §4; no system install needed. CTest runs it. |
| Headless runner | Executable `mx5_headless` (in `tools/` or `physics/apps/`), links the core only: reads vehicle config + scripted control CSV, writes telemetry CSV | §7 headless mode; enables regression/convergence tests and CI with no GPU. Godot's own `--headless` flag is used separately for scene smoke tests. |
| Engine binary | Godot **4.8.stable.steam.6b1d9928d** at `C:\Program Files (x86)\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe` | Steam auto-updates could silently move the engine to 4.9 and break the API match. Disable auto-update for Godot in Steam, or keep a copy of the exact 4.8 build for builds and CI. |
| Python | 3.12 (installed) with a project virtual environment and a `requirements.txt` | §4 tools; a venv keeps project packages separate from the system. |
| Version control | Git (installed) — **project is not yet a git repo** | §4 requires Git/GitHub/Actions. Initialising the repo is the owner's call; until then, sessions share one folder with no history or rollback. |

**Alternatives.** SCons-only (Godot's native system; rejected as the main build because the core and tests are plain CMake and §4 names CMake); Catch2/doctest instead of GoogleTest (fine libraries, but §4 names GoogleTest and it integrates with CTest/CI well).

**Consequences.** Nothing C++ can be built on this machine until a compiler and CMake are installed (below). CI (GitHub Actions, Windows runner) must use the same pinned godot-cpp and API dump.

### Missing tools (checked 2026-12-15)

| Tool | Status | Needed for |
|---|---|---|
| C++ compiler (MSVC `cl` / clang / g++) | **MISSING** — none found, no Visual Studio install detected (`vswhere` absent) | everything C++ |
| CMake | **MISSING** (VS Build Tools include one, or install standalone) | build |
| Ninja | **MISSING** (included with VS C++ workload) | build |
| SciPy, pandas, Jupyter, pytest | **MISSING** (Python packages) | §4 analysis tools, notebooks, Python tests |
| SCons | missing — only needed if the CMake fallback above is triggered | binding fallback |
| Python 3.12.10, NumPy, Matplotlib | present | — |
| Git 2.55, GitHub CLI (`gh`) | present (folder not a repo yet) | — |
| Godot 4.8.stable.steam | present (not on PATH) | — |
| Blender | not checked | assets (§4), not needed before Phase 3 |

Minimal install to unblock Phase 1: **Visual Studio 2022 Build Tools with "Desktop development with C++"** (gives MSVC, CMake, Ninja), then `pip install scipy pandas jupyter pytest` in a venv. All free/open or free-to-use (§27.11).

**Status.** Accepted — tools not yet installed.

---

## ADR-006 — Data formats (choice only; schemas come later)

**Context.** §26/§27 demand every vehicle value carry a source tag and units; §17 asks for a documented telemetry format; the track (§14) must be inspectable and editable. Three readers exist: the C++ core, Godot, and Python.

**Decision.**

| Data | Format | Notes |
|---|---|---|
| Vehicle config | **JSON**, `config/vehicle/*.json` | Every parameter is an object, not a bare number: `{"value": 1.2, "unit": "m", "tag": "ESTIMATE", "ref": "RR-012"}`. Values stored **in SI only**; the loader checks the `unit` string and refuses mismatches (no silent conversion). Tags as in CLAUDE.md; `ref` = RESEARCH_REGISTER id. C++ parses with a small header-only library (e.g. nlohmann/json, MIT — licence to be confirmed per §27.13). |
| Simulation settings | JSON, `config/simulation/*.json` | timestep, max ticks/frame, log rate… |
| Controls | JSON, `config/controls/default_controls.json` | already in use (ADR-007). |
| Track geometry | **CSV** of centreline samples by distance + a **JSON** metadata file, under `track/geometry/` | CSV columns roughly `s, x, y, z, width_left, width_right, bank` (exact schema later, in the conventions' frame). JSON holds name, closed-loop flag, sector/start-line distances, source/tags. A Python tool generates the visual mesh as **glTF 2.0** for Godot/Blender; the physics queries the road from the same source data, so visuals and physics cannot disagree about where the road is. |
| Telemetry | **CSV** (one row per logged sample, header names carry units, e.g. `speed_mps`, `yaw_rate_radps`) + **JSON sidecar** per session | Sidecar: schema version, sim `dt`, log rate, vehicle-config hash, build id, track id. CSV opens in Excel, pandas, anything — matches §17 "CSV with a documented schema". Schema lives in `telemetry/schemas/`. |

**Why JSON over TOML/YAML.** JSON is read natively by Godot (`JSON`), Python (`json`) and one small C++ header; TOML/YAML need extra parsers in at least two of the three. JSON's lack of comments is covered by the `tag`/`ref` fields, which are better than comments because the loader can check them.

**Alternatives.** Binary telemetry (Parquet/HDF5/MoTeC `.ld`) — faster and smaller but not human-inspectable; MoTeC's format is proprietary. Revisit only if CSV size or write speed becomes a measured problem. Track as a mesh only (rejected: not analysable for curvature/elevation, §14).

**Consequences.** Config files are verbose (an object per number) — accepted, because traceability is a project non-negotiable. A schema-version field in every file lets formats evolve without breaking old telemetry.

**Status.** Accepted (format choice). The "SI only, refuse mismatches" rule for vehicle config is superseded by ADR-016. Full schemas: architect + simulation-engineer, Phase 1.

---

## ADR-007 — Input map holds keyboard only; joypads/wheels read by explicit device + axis

*(Decided and implemented by the input session; recorded here.)*

**Context.** Godot's Input Map lets an action listen to a joypad axis with device **−1 = "any device"**. With a wheel and a separate pedal set (or a gamepad also plugged in), an "any device" axis event matches **every** connected joypad. Many pedal sets also report a released pedal as **−1 or +1** (not 0), so a mapping that assumes 0 = released reads a resting pedal as full throttle or full brake.

**Decision.** `project.godot`'s input map contains **keyboard bindings only** (steer, throttle, brake, clutch, gears, debug keys). All joypad/wheel/pedal input is read directly by `godot/input/` with an **explicit device index and axis number** from `config/controls/default_controls.json`, then passed through per-axis calibration (range, rest value, dead zone, inversion) before becoming `VehicleControls`.

**Alternatives.** Input-map joypad events per device (rejected: device indices can change between sessions and the input map has no calibration/rest-value concept); a third-party input plugin (unneeded so far).

**Consequences.** Calibration and device selection live in one JSON file that the player/owner can edit. Wheel profile axis/button numbers are **PLACEHOLDER** until tested on real hardware. A future in-game "detect axis" screen writes to the same JSON.

**Status.** Accepted — implemented.

---

## ADR-008 — `config/` is `.gdignore`'d: dev-only loading via res://, exported builds need a plan

**Context.** `config/` carries a `.gdignore` (per CLAUDE.md, non-Godot folders are hidden from the editor). The controls JSON loads fine in editor/dev runs because the file physically exists in the project folder, but Godot **excludes `.gdignore`'d folders from exported builds**, so an exported game would start with no controls config. The C++ core has the same need for `config/vehicle/` — and it cannot read `res://` paths at all, because it has no Godot (ADR-001).

**Options.**
1. **Remove `.gdignore` from `config/` and add `config/*.json` to the export's "non-resource files" filter.** Simple; but files end up inside the `.pck` (read-only, and still unreadable by the C++ core without passing bytes through the binding).
2. **Ship `config/` next to the executable and resolve paths at runtime**: in dev, `ProjectSettings.globalize_path("res://config/...")`; in an export, `OS.get_executable_path().get_base_dir() + "/config/..."`; user overrides (e.g. recalibrated wheel) saved to `user://`. One small path-resolver function used by GDScript and passed to the C++ core as a real filesystem path.
3. **Move controls JSON under `godot/`** — fixes only controls, not vehicle/simulation config, and blurs ADR-001.

**Decision (proposed).** **Option 2.** It gives both Godot and the C++ core a normal file path, keeps configs human-editable after export (useful for a sim), and keeps `config/` out of the editor scan. Nothing needs to change now: dev runs already work. Implement the resolver when the first export is attempted (not before Phase 3), plus an export step that copies `config/` beside the `.exe`.

**Consequences.** Until then, **exported builds will not find their config** — any export test must expect this. Code should already load config through one helper function so the switch is a one-line change.

**Status.** Proposed — owner to confirm; no work needed in Phase 0–1.

---

## ADR-009 — Coordinate/unit conventions are owned by PHYSICS_MODEL.md

**Context.** Axis directions, sign of steer/yaw, wheel ordering and units must be one single source of truth; deciding them in two documents invites contradictions.

**Decision.** The simulation-engineer defines them in `docs/PHYSICS_MODEL.md`. This log only fixes *where conversions happen*: (a) device → normalised controls in `godot/input/`; (b) normalised steering sign and physics frame ↔ Godot frame in `godot_ext/` only (ADR-003); (c) SI → display units in the HUD only. Any conflict between this file and PHYSICS_MODEL.md on a convention is resolved in favour of PHYSICS_MODEL.md.

**Status.** Accepted.


---

## ADR-010 — Vehicle generation and competition specification

*(Recorded by the Phase 0 research session; vault mirror: `01 Vehicle/MX-5 Cup Spec Decision.md`. Source ids refer to `docs/RESEARCH_REGISTER.md`.)*

**Context.** MASTER_PROMPT §6 requires one exact MX-5 Cup generation and competition spec before physics work, with no mixing of generations. "MX-5 Cup" has covered several cars and rulebooks since 1990.

**Decision.** Model the **ND2-generation Whelen Mazda MX-5 Cup car to the 2026 IMSA rules**: a 2019-or-newer-built ND2 Cup car defined by the IMSA 2026 MX-5 Cup Technical Regulations rev. 2026-01-14 (RR-001); the 2025 ND.2 Mazda MX-5 Cup Homologation Document v18, 2025-01-15, and its TSBs (RR-002); dry tyre Michelin Pilot Sport Competition 20/61-17 compound H (RR-003, RR-004); SADEV 6-speed sequential gearbox and sealed LSD (RR-002, RR-007); sealed SKYACTIV-G 2.0 with series-controlled Bosch ECU (RR-001, RR-007).

**Reasoning.** (1) It is the current car of the main series and the only MX-5 Cup variant with a current public rulebook *and* homologation document, so values trace to primary sources. (2) ND1 (2016–2018) and ND2 engines differ in power and redline (RR-006), so only ND2 data is used; NA/NB/NC data is excluded. (3) Road-car data comes only from the 2019 ND2 road car (RR-005) and only for parts the Cup rules keep as Mazda stock; each use is tagged. (4) ND1 cars upgraded to ND2 are also legal (RR-001 Art. 3.5.1); we model a 2019+ built car to avoid that mix. (5) The tyre changed from BFGoodrich to Michelin for 2024 (RR-003, RR-009); BFGoodrich-era data is excluded.

**Alternatives.** BRSCC MX-5 SuperCup (UK), KNAF MX-5 Cup (NL), Miata Canada Cup, Spec Miata / Spec MX-5 — rejected: different rulebooks, parts and generations, and less primary documentation.

**Consequences.** `docs/VEHICLE_SPECIFICATION.md` holds this one car; values from other generations or series are rejected. Physics-critical data that is not public (tyre forces, CG, inertias, aero, damper curves, LSD locking, confirmed gear ratios) is listed there as GAPs G-01…G-11 with approximation strategies and must stay configurable (fits ADR-006 vehicle config). Re-check for a newer (2026) homologation version before freezing values.

**Status.** Accepted.

---

## ADR-011 — Physics axes ISO 8855; ISO→Godot rotation and double→float only in the binding

*(Decided by the conventions session in `docs/PHYSICS_MODEL.md` §1.3, §2.6; recorded here per ADR-009.)*

**Context.** The physics needs one axis convention, and Godot has its own (Y up, −Z forward). Mixing them inside the physics is the classic source of sign bugs.

**Decision.** The physics uses **ISO 8855**: right-handed, x forward, y left, z up; wheel order FL, FR, RL, RR. The fixed rotation matrix **M** (ISO +x → Godot −Z, +y → −X, +z → +Y; det M = +1, a pure rotation) is applied **only in the binding** (`godot_ext/`), to positions, vectors and orientations alike. Physics state is `double`; the cast to Godot's 32-bit floats also happens only in the binding.

**Why.** ISO 8855 is the convention of most vehicle-dynamics literature (Pacejka included), so equations can be copied without re-deriving signs. Because M is a rotation and not a mirror, cross products (angular velocity, moments) convert with the same M — no special cases. Yaw even keeps its sign in both systems.

**Alternatives.** SAE J670 (z down, y right) — rejected, less common in modern tyre literature. Doing physics directly in Godot's axes — rejected: every textbook equation would need re-signing, and the library would carry Godot's convention (breaks ADR-001).

**Consequences.** Track geometry for physics is stored in the ISO earth frame; Y-up assets are converted with Mᵀ in the C++ track loader. Tests T-AX-1..3 check M. PHYSICS_MODEL.md still names the binding folder as "`physics/integration/` or `godot_ext/`"; per ADR-002 it is `godot_ext/` (for the simulation-engineer to tidy).

**Status.** Accepted.

---

## ADR-012 — Steering: sign flip only in the binding, scaling to an angle only in C++

*(PHYSICS_MODEL.md §1.5.)*

**Decision.** `VehicleControls.steering` (+1 = right) becomes `DriverInputs.steer_cmd = −steering` (ISO, +1 = left) in the binding, and nothing else happens there. The C++ steering model turns `steer_cmd` into a steering-wheel angle using the lock angle (a vehicle parameter) and then into road-wheel angles. Headless scenario files use the ISO sign directly.

**Why.** The input layer stays driver-oriented (what a calibration screen shows), the physics stays ISO, and the lock angle is vehicle data that belongs with the physics, not with the glue code. This confirms and sharpens ADR-003 rule 1.

**Consequences.** End-to-end check T-STEER-1 (s = +1 → car turns right on screen). If a real wheel's rotation range differs from the car's lock-to-lock, the input layer's normalisation decides the mapping (KL-013).

**Status.** Accepted.

---

## ADR-013 — Timestep dt = 1/960 s, integer substeps per Godot physics tick (supersedes ADR-004)

*(PHYSICS_MODEL.md §2.1, §2.3, §2.5, §2.6.)*

**Context.** ADR-004 had the C++ core run its own accumulator from Godot's per-frame `_process(delta)`. The conventions work showed a simpler, more deterministic option.

**Decision.**
- **dt = 1/960 s ≈ 1.04 ms — ASSUMPTION**, configurable, to be confirmed by convergence test T-NUM-2 (result recorded here when run).
- **The outer loop is Godot's own fixed-step `_physics_process`.** Each Godot physics tick the binding passes the held controls and an **integer N = dt_tick / dt**; the library runs N substeps and publishes one snapshot. Godot's float `delta` is never passed to the physics.
- **The library rejects a configuration where dt_tick / dt is not a whole number.** 960 divides by 60, 120, 240 and 480, so every common tick rate works.
- Sim time = `step_count × dt`, with `step_count` a 64-bit integer.
- Controls are held for all N substeps; `gear_up`/`gear_down` are applied on the first substep only (ADR-003 latch).
- If rendering is too slow, Godot's `max_physics_steps_per_frame` limits ticks and sim time runs slower than real time; dt never grows.
- Rendering interpolates between the previous and current snapshot (Godot's built-in physics interpolation or a manual lerp/slerp using `Engine.get_physics_interpolation_fraction()`), display-only.

**Why this replaces ADR-004.** Godot's `_physics_process` *already is* a fixed-step accumulator decoupled from the render rate (the §7 requirement), so a second accumulator in C++ duplicated it. Integer N means every tick advances exactly the same simulated time with no leftover fraction, so a run recorded in Godot replays bit-identically in the headless runner (T-NUM-4). It also lines up with the input layer, which already updates `VehicleControls` once per physics tick. ADR-004's objection ("would run Godot's physics at the sim rate") does not apply: Godot ticks at 60–120 Hz, and the 960 Hz substeps happen inside the C++ library.

**Consequences.** The headless runner calls the same `step` with the same N rule. The displayed car lags the newest physics state by up to one tick (KL-006). Input latency is one tick (8.3 ms at 120 Hz, ADR-014).

**Status.** Accepted — dt value is an ASSUMPTION until T-NUM-2 passes.

---

## ADR-014 — Godot physics ticks = 120 Hz

*(PHYSICS_MODEL.md §2.1.)*

**Decision (proposed).** Set `physics/common/physics_ticks_per_second = 120` in `project.godot` (N = 8 substeps). Godot's default 60 Hz (N = 16) also works.

**Why.** Halves input-sampling latency (8.3 ms instead of 16.7 ms) at negligible CPU cost, since the expensive work is the 960 Hz substeps, which are the same either way. Matters most for force feedback later.

**Consequences.** Raises the default `max_physics_steps_per_frame` stakes slightly (more ticks per slow frame); keep the default cap and watch the slow-motion counter. Godot-side scripts in `_physics_process` (input layer) run twice as often — trivial cost.

**Status.** Proposed — the `project.godot` change is **not made yet**; owner of the change: godot-developer.

---

## ADR-015 — Integrator: semi-implicit Euler, unit quaternion for orientation, deterministic build

*(PHYSICS_MODEL.md §2.2, §2.6.)*

**Decision.**
- **Semi-implicit (symplectic) Euler**: update velocities from forces, then positions from the *new* velocities. RK4 is kept only as a test-time reference for smooth cases.
- **Orientation as a unit quaternion** (Hamilton, scalar-first), updated with the exponential map and renormalised each step; Euler angles are output only (telemetry/HUD). Rotational dynamics use Euler's equations in the body frame.
- **Determinism:** no wall-clock or Godot `delta` in the physics, fixed iteration order, seeded randomness only, no threads inside a step; MSVC `/fp:precise` (never `/fp:fast`), flags recorded with test results. Bit-identical results are promised only for the same build on the same platform.

**Why.** One force evaluation per step (RK4 needs four, and tyre/suspension evaluation is the expensive part); bounded oscillation for springs where explicit Euler blows up; honest behaviour at discontinuities (gear change, bump stop). Accuracy is controlled by the small dt and proven by T-NUM-2, not assumed. Quaternions have no gimbal lock.

**Consequences.** Adds `/fp:precise` to ADR-005's compiler settings. The low-speed wheel-spin instability is handled in the tyre model, not by shrinking dt (PHYSICS_MODEL §2.4, KL-001/002).

**Status.** Accepted.

---

## ADR-016 — Config files may use published units; the loader converts (supersedes ADR-006 SI-only rule)

*(PHYSICS_MODEL.md §1.2, boundary B1.)*

**Context.** ADR-006 said vehicle config stores SI values only and the loader rejects any other unit. PHYSICS_MODEL.md defines the config loader as boundary B1, where published units (deg, rpm, lbf/in, psi…) are converted.

**Decision.** A config value may carry its published unit (`{"value": 450, "unit": "lbf/in", ...}`); the C++ loader converts it to SI using one shared units header (conversion table C1–C18) and **rejects unknown units**. Inside the library everything is SI. Telemetry CSV stays SI with ISO axes.

**Why.** Copying a number exactly as the source prints it, with its unit, keeps the transcription checkable against RESEARCH_REGISTER — hand-converting first is where typos hide. The safety ADR-006 wanted (no silent unit mistakes) is kept by the mandatory `unit` field and the unknown-unit rejection. Conventions win on unit questions (ADR-009).

**Consequences.** Unit-conversion test T-UNIT-1 covers every row of the table. Each factor is defined once per language (C++, GDScript, Python).

**Status.** Accepted.

---

### Sources consulted (2026-12-15)
- godot-cpp README (master, v10.x beta, `api_version`, branches up to 4.5): https://cdn.jsdelivr.net/gh/godotengine/godot-cpp@master/README.md
- Godot docs, CMake build system for godot-cpp (CMake secondary to SCons): https://docs.godotengine.org/en/stable/tutorials/scripting/cpp/build_system/cmake.html
- Forum, godot-cpp versioning after 4.5: https://forum.godotengine.org/t/gdextension-godot-cpp-versioning-after-4-5/145070
- Local check: `godot --version` → 4.8.stable.steam.6b1d9928d; tool presence via PowerShell `Get-Command`.


---

## ADR-017 — Director brief adopted; current layout kept

**Context.** The owner issued a second brief (`docs/project_overview/DIRECTOR_BRIEF.md`). It proposes a numbered layout (`00_PROJECT_MANAGEMENT/` … `08_RELEASES/`) with the Godot project in `06_GAME/Godot_Project/`.

**Decision.** Adopt the brief's requirements, roles, standards and phase order. Keep the current layout: the repo root is the Godot project, so moving it would break every `res://` path and the binding plan (ADR-002), and would gain nothing. Mapping: 00 → `docs/` (management files); 01 → `docs/VEHICLE_SPECIFICATION.md`, `docs/RESEARCH_REGISTER.md`, `config/vehicle/`; 02 → `docs/research/`; 03 → `physics/`; 04 → `tests/`, `docs/TEST_RESULTS.md`; 05 → `tools/`; 06 → `godot/`; 07 → `docs/`; 08 → `builds/` (later).

**Alternatives.** Re-layout to numbered folders (rejected: churn, and Godot must own the root or live in a subfolder with a second project file).

**Status.** Accepted.

---

## ADR-018 — One status vocabulary

**Context.** MASTER_PROMPT used VERIFIED / PUBLISHED-INCOMPLETE / ESTIMATE / ASSUMPTION / PLACEHOLDER. The director brief uses VERIFIED / ESTIMATED / UNKNOWN / ASSUMED.

**Decision.** Use **VERIFIED · PUBLISHED-INCOMPLETE · ESTIMATED · ASSUMED · UNKNOWN**.
- PUBLISHED-INCOMPLETE is kept: "published, but units or conditions are missing" is a real and common case (for example "sealed 181 hp").
- PLACEHOLDER is folded into ASSUMED with the note "dev placeholder".
- UNKNOWN marks a gap that has no value yet. The sim must not run on an UNKNOWN value; it must be replaced by an ESTIMATED or ASSUMED value first.

**Consequences.** VEHICLE_SPECIFICATION, the vault and the GDScript placeholders are renamed by the parameter owner (technical-researcher). Old tags are read as: ESTIMATE = ESTIMATED, ASSUMPTION = ASSUMED, PLACEHOLDER = ASSUMED.

**Status.** Accepted; migration pending.

---

## ADR-019 — Parameter database and central approval

**Decision.** The parameter database is `config/vehicle/mx5_cup_2026.json`, in ADR-006/016 format. Each parameter has `value`, `unit`, `status`, `ref` (RR id), `url`, `confidence` (high/medium/low), and `notes`. It is the single source of truth: the C++ loader reads it, and `VEHICLE_SPECIFICATION.md` is the human-readable view and must match it.
**Only `technical-researcher` edits it**, and only after the director approves. Specialist agents propose changes in their report under "Proposed parameter changes", with a source; they never edit the file themselves. The same applies to `RESEARCH_REGISTER.md`: agents list "Proposed register entries" and the parameter owner merges them.

**Why.** Brief §9 says no agent may change vehicle parameters on its own. Parallel agents writing to one register would also overwrite each other's edits.

**Status.** Accepted.

---

## ADR-020 — Registers in Markdown/CSV, not .xlsx

**Context.** The brief lists `.xlsx` registers (task, risk, spec, source, unknowns).

**Decision.** Use Markdown tables, or CSV where a tool reads them. They can be diffed, read by agents and scripts, and edited in any text editor or in Obsidian. Excel opens CSV directly if the owner prefers it. New files: `docs/RISK_REGISTER.md`, `docs/TASK_REGISTER.md` and `docs/UNKNOWN_PARAMETERS.md` (ranked).

**Status.** Accepted.

---

## ADR-021 — Phase order and Godot freeze

**Decision.** Follow brief §11: 1 Research → 2 Architecture → 3 Core model → 4 Detailed physics → 5 Validation → 6 Track → 7 Godot → 8 Advanced. The input layer and the camera/HUD prototype (built on mock state) are kept as they are; no further Godot work until Phase 7, apart from bug fixes. The Apex Motorsport Park circuit from MASTER_PROMPT §14 is still in scope as the Phase 6 track.
The vehicle definition (ADR-010, ND2 Cup, 2026 IMSA rules) is **frozen when T2 and T3 are reviewed by the owner**. Until then, no C++ vehicle code.

**Status.** Accepted.


---

## ADR-022 — Reference build

**Context.** The 2026 grid mixes ND1 cars that have the upgrade kit, 2019–2024 ND2 cars, and 2025-MY ND2 cars. The steering engineer could not fix a steering ratio without knowing the body year. The brief says the tyre is 215/40 R17.

**Decision.** Simulate **one 2025-model-year ND2 Cup car**, built to homologation v20 (RR-011) under the 2026 IMSA rules (RR-001). That build requires the Mazda **2023** OEM ABS unit, wheel-speed sensors, steering rack (NA1J-32-110F) and ECU (RR-012). So the 2019–2023 road rack applies, not the 2024+ rack. Tyre size is **20/61-17**, as printed in the homologation, the TSB and the Michelin price sheet (RR-002/011, RR-003, RR-004). "215/40 R17" appears only in marketing copy and the owner's brief, so it is rejected as the spec value and recorded as a naming discrepancy. Product name (Pilot Sport Competition vs Pilot Sport Cup^T H1): still open.

**Status.** Accepted. This answers the steering doc's S-A1 and the "which body year" question.

---

## ADR-023 — SADEV ratio reading

**Context.** The homologation prints tooth pairs plus a "19/22" pair. The earlier spec table left out the input stage in the gearbox column but included it in the overall column. Reading the pair the other way changes the overall ratios by about 34 %.

**Decision.** Adopt the powertrain engineer's reading (`docs/research/drivetrain.md`). The 19/22 pair is the input stage (22/19 step-down), so the gearbox ratios are 2.3985, 1.8390, 1.4887, 1.2682, 1.1116 and 1.0000, and the overall ratios with the 3.455 ring and pinion are 8.287 down to 3.455. Status **ESTIMATED, medium confidence**. Director check: at 7500 rpm with r = 0.300 m, the speeds per gear are 102 / 134 / 165 / 194 / 221 / 245 km/h. The alternative reading gives about 329 km/h in 6th, which is implausible for a car this size and power. The tyre's speed rating supports this but is not proof.

**Consequences.** Fix the gearbox column in the spec. Confirmation test: engine rpm against road speed in any two gears from onboard data. Gear-to-gear ratios don't depend on the tyre radius.

**Status.** Accepted. Upgrade to VERIFIED only with onboard data or written confirmation from SADEV/Flis.

---

## ADR-024 — ABS/EBD and brake bias

**Context.** The G-07 strategy said "ABS off by default". The brakes engineer found no ABS removal part, OEM parts required throughout, and Mazda sizing the Brembo pistons to work with the factory ABS. The parameter owner separately found that 2025-MY cars *require* the 2023 OEM ABS unit (RR-012).

**Decision.**
- ABS/EBD hardware is **present (VERIFIED, RR-012)**.
- It is modelled as **active** with an OEM-like four-channel logic, as an **ASSUMED** behaviour. Its Cup calibration is **UNKNOWN**.
- An "ABS off" switch is kept for testing only.
- Brake bias is a **fixed vehicle property**, not a setup option: the homologation lists no bias adjuster, and anything not listed is banned (brakes doc finding 1).
- The 310 mm front-disc figure comes from a search snippet and is **not approved**. It stays UNKNOWN until the page itself is read.

**Status.** Accepted. Open question for Flis: is ABS active in race trim, and with which calibration?

---

## ADR-025 — Corner spring–dampers from stage 1

**Context.** The vehicle dynamics doc points out that computing wheel loads from a load-transfer formula needs the current step's acceleration, which is circular.

**Decision.** From stage 1, the 6-DOF body sits on four corner spring–dampers (wheel rate = k·MR², helper spring, bump stop). Wheel loads come out of the suspension. The steady-state load-transfer formulas (Milliken/Gillespie) are **test oracles**: expected values the tests check against, not model equations. PHYSICS_MODEL §4 (update order, step 3) is to be revised by `simulation-engineer`.

**Status.** Accepted.

---

## ADR-026 — Numerical scheme (amends ADR-013, ADR-015)

**Context.** `docs/research/numerical_simulation.md` shows:
- the spring-like modes are well inside the stability limit at 1/960 s (largest ω·dt ≈ 0.26);
- wheel spin with steady-state slip goes unstable below about 5 m/s whatever the dt;
- a tanh smoothing of dry friction would let the car creep on a hill with the brakes on.

**Decision.**
1. Keep dt = 1/960 s. If the convergence test T-NUM fails, fall back to 1/1920 s.
2. Semi-implicit Euler for the body, suspension, steering and driveline.
3. A **linearly implicit update for each wheel's spin and slip states**. The rear axle's two wheels and the engine are coupled whenever the clutch or LSD is locked.
4. **Transient (relaxation-length) slip** with a documented low-speed damping term. This also resolves KL-001/002.
5. **Stick/slip** friction for brakes, clutch and LSD; no tanh smoothing.
6. All contact (tyre, bump stops) as penalty springs; no constraint solver.
7. The rack is lumped with the steering column, and the clutch disc with a neighbouring inertia.
8. Floating-point contraction explicitly off, and the compiler and C runtime pinned for determinism.

**Status.** Accepted, pending tests T-NUM-1 to T-NUM-n. The literature references were cited from memory and must be verified before they enter the register.

---

## ADR-027 — Phase 1 model selections and estimates

**Decision.** These are approved for entry into the parameter database by `technical-researcher`, each with its tag and source:
- **Tyre model MX5-T1** (`docs/research/tyres.md`): a simplified Magic Formula derived in closed form from physical targets (peak μ, slip at peak, normalised stiffness, sliding ratio, load sensitivity); normalised-slip combined slip; brush-trail Mz; relaxation states. **Every target is ASSUMED dev placeholder** (μ = 1.0, etc.) until calibration data exists. Camber is off in v1; temperature, pressure and wear are deferred.
- **Torque curve** (`docs/research/engine.md`): peak 204.73 N·m at 4000 rpm. Above 4000 rpm it falls as T = T_pk − k(ω−ω₄)^n with n ≈ 3.83. Director check: n follows from requiring peak power at 7000 rpm, giving 3.82 ✓. Status **ESTIMATED** from 4000 to 7500 rpm and **ASSUMED** below 4000 rpm. It uses road ND2 figures for the sealed engine, which the series rates at the same 181 hp.
- **Mass properties** (`docs/research/vehicle_dynamics.md`): CG height 0.45 m (sensitivity range 0.40–0.50 m) and inertias I_xx ≈ 410, I_yy ≈ 1500, I_zz ≈ 1600 kg·m², all **ESTIMATED** from regressions. Mass at the 1122.6 kg minimum with a 52/48 split is **ASSUMED**.
- **Aero:** CdA 0.70 m², **ASSUMED** placeholder. Lift 0 (ASSUMED). **No downforce is entered.**
- **Springs:** keep the lbf/in reading as PUBLISHED-INCOMPLETE. Ride frequencies of 2–3 Hz support it; reading them as N/mm gives an implausible 6.6 Hz.
- **Steering ratio:** 15.5 (ASSUMED for the Cup car, using the 2019–2023 rack per ADR-022).
- **Tyre radius:** unloaded R₀ = 0.305 m and effective rolling radius 0.300 m, both **ESTIMATED** from the size designation.

**Not approved:** any value sourced only from a search snippet or a 403'd page (310 mm disc, Autoblog motion ratio) until the source itself is read. Literature citations not re-checked this session (Milliken/Gillespie page numbers, the numerical-methods references) go in as "to verify".

**Status.** Accepted.


---

## ADR-028 — Extra dev placeholders; stage-1 test inputs

**Context.** (1) The parameter owner entered 34 development values from the research docs that ADR-027 neither approved nor rejected (throttle lag, idle and stall speed, shift times, default alignment, lumped driveline inertia, …). (2) The PHYSICS_MODEL v0.2 stage-1 spec adds two inputs that exist only in tests: a horizontal anchor spring–damper at each corner, and an external force and moment.

**Decision.** (1) Accepted as **ASSUMED**. ADR-018 requires the sim to run on ASSUMED or ESTIMATED values rather than UNKNOWN ones. Each of these has a note saying it has no source, and each stays in UNKNOWN_PARAMETERS for replacement. The director audit (2026-12-15) found 70 ASSUMED values in total, and all of them carry such a note. (2) Approved. They are available only in headless scenario files and are never set by the game or the binding. The anchor is a spring because ADR-026 rules out constraints. Telemetry must record when either is active.

**Status.** Accepted.

## ADR-029 — Vehicle definition v1 frozen; toolchain in place

**Context.** ADR-021 holds the stage-1 C++ work until the owner has reviewed the T2/T3 outputs and the vehicle definition is frozen. On 2026-12-15 the owner asked for the research to be implemented in the physics model, and Visual Studio 2022 Build Tools (MSVC 19.44) and CMake 4.4.4 were installed. A trial CMake build and run passed.

**Decision.** The owner's request is taken as the go-ahead to freeze the vehicle definition. `config/vehicle/mx5_cup_2026.json` schema 1.1.0, with its 202 parameters, becomes **vehicle definition v1**, the baseline for stage 1. Freezing changes no status tag: ASSUMED and UNKNOWN values stay labelled and stay in UNKNOWN_PARAMETERS. Changes after the freeze still follow ADR-019, and each one bumps the definition version and is logged here. The Phase 3 stage-1 build (PHYSICS_MODEL §4.3) is unblocked.

**Notes.** MSVC reports `__cplusplus` as 199711 unless `/Zc:__cplusplus` is set, so CMake targets must set it (or test `_MSVC_LANG`). CMake is at `C:\Program Files\CMake\bin` and MSVC under `C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools`.

**Status.** Accepted.

## ADR-030 — Switch to Godot .NET and C#; owner brief adopted

**Context.** On 2026-12-18 the owner gave a new master brief (`docs/PROJECT_BRIEF.md`) and asked for this project to be converted to C# instead of restarted. The brief fixes several choices: Godot 4.8 .NET and C#; our own physics in `sim/` at 240 updates a second, with no `VehicleBody3D`; SDL3 for wheel input and force feedback; and ten stages, each of which leaves a drivable game. When this decision was taken, the C++ stage-1 library in `physics/` had been written in part (47 files) but never built or tested.

**Decision.**
1. **Language and engine.** Godot 4.8 .NET with C#. `sim/` is a plain .NET class library with no reference to Godot, so it builds and its tests run headless with `dotnet test`. The Godot project references it, and a thin C# adapter under `godot/` plays the part that ADR-002/003 gave the GDExtension binding. ADR-002, ADR-005 (C++ toolchain) and the C++ parts of ADR-001/003 are superseded. Their intent stays: engine-independent core, controls in, state out, and headless mode always works.
2. **Timestep.** The sim runs at 240 Hz, the rate the brief fixes, and the Godot physics tick is set to 240 Hz. ADR-026 found that wheel spin and tyre relaxation need about 1/960 s, so the sim takes 4 internal substeps per tick, pending the T-NUM convergence tests. This amends ADR-013, ADR-014 and ADR-026. The sim uses doubles; the adapter converts to float and between ISO 8855 and Godot axes, as ADR-011/012 already require.
3. **Kept unchanged.** The parameter database and its ownership (ADR-019), the status tags (ADR-018), vehicle definition v1 (ADR-029), PHYSICS_MODEL.md as the spec, the research docs and RESEARCH_REGISTER. The brief's `CarSpec` is the C# type loaded from `config/vehicle/mx5_cup_2026.json`, so numbers stay in the data file.
4. **Superseded.** ADR-021: the Godot freeze and the "one car, one track" phase order give way to the brief's stage order. The stand-in drive test stays only until `sim/` drives the car.
5. **Existing code.** The GDScript input, camera and HUD code is ported to C# a piece at a time; Godot .NET runs both languages side by side meanwhile. The C++ files in `physics/` stay read-only as a reference for the port and are deleted, with the owner's OK, once the C# tests cover the same ground. Visual Studio Build Tools and CMake stay installed; .NET builds also use MSBuild.

**Consequences.** The Steam build of Godot cannot run C#, so the Godot 4.8 .NET editor is needed. Agent `cpp-developer` becomes `csharp-developer`.

**Status.** Accepted.

## ADR-031 — Stage-1 C# review decisions

**Context.** The C# stage-1 port (2026-12-18) passes 60 of 64 sim tests, and the drive-test self-test passes 19/19 on the sim. The director re-ran both. The port raised decisions in KL-020 to KL-024.

**Decision.**
1. **Timestep.** The sim takes 8 substeps per 240 Hz tick, so dt = 1/1920 s, the ADR-026 fallback. The two convergence failures (T-NUM-2 and T-NUM-11) show the expected first-order error, so halving dt halves the error. Measured cost is 29 µs per substep in Debug, about 5.6% of one core at 1/1920 s, which is affordable. The test bounds stay as they are. Anything that still fails at 1/1920 s is reported, not loosened.
2. **KL-021, low-speed tread-deflection limit: approved.** Below the low-speed blend speed, the lagged slips are capped so that the tread spring never holds more than the friction force. This is a physical limit, not a tuning constant. It remains a setting (`tyre_low_speed_deflection_limit`), and tyre-engineer folds it into `docs/research/tyres.md` §4.7.
3. **KL-024: the 12 TEST-VALUEs in `config/vehicle/stage1_test_values.json` are accepted for development only.** They stay flagged in telemetry headers and on the HUD. technical-researcher is to research them and propose register entries or database values under ADR-019. They are not vehicle data.
4. **Spec corrections approved** (simulation-engineer applies them to PHYSICS_MODEL.md). The T-NUM-3 bound becomes excursion ≤ ωh/(2−ωh). The roll and pitch frequency oracles gain the −m·g·h term.
5. **KL-022: accepted as stage-1 limitations.** These are the 3.7 mm roll-back after a 50% brake stop on test-value brakes, and the full-lock circle being 11% wide without Ackermann. Ackermann geometry belongs in the steering stage. The roll-back is re-checked once the brake values are researched.

**Status.** Accepted.

## ADR-032 — Researched stage-1 values approved

**Context.** Three research notes, dated 2026-12-18, propose values to replace the stage-1 TEST-VALUEs (ADR-031 item 3) and the steering placeholders, and set up the road-test reference: `docs/research/stage1_test_values_research.md`, `docs/research/steering_geometry.md` and `docs/research/road_test_reference.md`.

**Decision.** technical-researcher applies the following to the parameter DB and the register (ADR-019). Each value carries the status tag and source given in its note. Each entry leaves `config/vehicle/stage1_test_values.json` once it is in the DB.
1. **Steering:** mechanical trail 0.044 m (ESTIMATED, from 8.3° caster); scrub radius +0.015 m (ESTIMATED); steering ratio stays 15.5, retagged PUBLISHED-INCOMPLETE (Mazda 2016 spec sheet). KPI, caster, lock angles and turning circles are added as their own rows. The sim keeps outputting unassisted rim torque; the EPS calibration is UNKNOWN, and the FFB strength setting does the scaling.
2. **Suspension:** front motion ratio 0.67 (ESTIMATED; replaces 1.0, which rested on an unread snippet, RR-053). Damping uses Penske's low-speed values: ζ ≈ 0.80/0.85 front and 1.10/1.00 rear (bump/rebound). The linear damper over-damps kerbs above the knee; a new KL entry records this until a two-slope damper is specified. ARB front 47,000 N·m/rad (low confidence, range 30,000–70,000), rear 7,800 N·m/rad. Front damper length 19.050 in, from Penske's drawing (primary), replacing 19.35 in.
3. **Brakes:** front 2,000 N·m per wheel. Rear 670 N·m per wheel, as a **documented calibration standing in for the road car's EBD**: the hardware could give about 1,200 N·m, but EBD is not modelled. This calibration is removed when EBD is modelled (ADR-024).
4. **Wheels and tyres:** wheel spin inertia 0.96 kg·m² (ESTIMATED); rolling resistance 0.012 (ESTIMATED).
5. **Idle controller:** `engine.idle_controller_band` and `engine.idle_throttle_max` are controller settings, not car data. They move to `config/sim/sim_settings.json`. The idle target conflict (DB 900 rpm vs KL-023 850 rpm) goes back to technical-researcher; the DB keeps 900 until a source settles it.
6. **Road tests:** `road_test_reference.md` is adopted. The stage-1 checks are CT-1 (Cup 0–60 vs hand calc), RT-1 (road-car ¼-mile trap), CT-2 (Cup solo top speed ≤ 65.3 m/s), RT-3/RT-2 (road-car ¼-mile time and 0–60), and RT-4 (60–0, report only). A test-only road-car file `config/vehicle/validation/nd2_road_club_6mt.json` is allowed for the RT checks. It is never used by the game.
7. **Register:** RR-059…RR-077 and RR-091…RR-103 are registered as proposed. Snippet-only sources stay "Not read — to verify".

After applying, csharp-developer re-runs every test and the KL-022 checks on the new values and reports changes in behaviour. No test bound is loosened.

**Status.** Accepted.

**Applied 2026-12-18 (technical-researcher, ADR-029 version log).** `config/vehicle/mx5_cup_2026.json` schema 1.1.0 → **1.2.0 = vehicle definition v1.1** (219 parameters; change log in `vehicle.change_log`). Items 1–4 entered as tagged in the notes. New keys: per-axle `suspension.damping_ratio_{bump,rebound}_{front,rear}` (replacing the single TEST-VALUE pair), `damper_fv_{front,rear}_typical`, `bump_stop_part`, `bump_stop_gap_from_static` and `bump_stop_rate_factor` (ASSUMED), `brakes.brake_torque_max_{front,rear}_per_wheel` and `brake_torque_hardware_rear_per_wheel`, steering lock angles, turning circles and `eps_type`. Brake piston sizes stay UNKNOWN in the DB (excerpt only, ADR-027); they appear only in the derivation notes. `motion_ratio_rear` stays 0.9 ASSUMED (0.88 was proposed but is not in this ADR). Item 5: idle settings now in `config/sim/sim_settings.json` (status SIM-SETTING). `stage1_test_values.json` is empty. Item 6: stub `config/vehicle/validation/nd2_road_club_6mt.json`. Item 7: register RR-059…RR-077, RR-091…RR-103, amendments to RR-048, RR-053, RR-055.

## ADR-033 — Garage first scope, road base and loose surfaces

**Context.** `docs/research/garage_tyres_and_mods.md` (garage research) and `docs/research/loose_surfaces.md` with PHYSICS_MODEL §4.6 (dirt physics), both 2026-12-19. The owner asked for a garage with tyre types and mods, and for dirt physics.

**Decision.**
1. **Garage first scope**, as in §4 of the research note: 5 tyres (Cup slick base, R-compound class, 200TW class, OE road summer and winter dry-only on the road base). Adjustments:
   - Cup mode: front ARB Soft/Medium/Stiff and disconnect, rear ARB connect/disconnect, fuel, ballast with the legal minimum enforced (the TR's 2475 lb governs).
   - Open mode: spring sets, sway-bar sets, wheels, ECU tune, roof.
   Everything listed as deferred stays deferred.
2. **ASSUMED setup steps may be offered**, each flagged "estimate" in the garage UI and in telemetry, with its range. Examples: front ARB Soft/Stiff at ×0.8/×1.25 of Medium, and vendor-claim ECU gains. They are never shown as data.
3. **Garage overlay layer.** It sits on top of the base DB and is separate from TEST-VALUEs. Files live in `config/garage/` (tyres, parts, presets) using the §3 format. The base DB is never edited by the garage. A spring part keeps the damper coefficient c fixed, not ζ. Every combination gets a stable setup id, which is used in time-trial saves. The HUD shows "MODIFIED · n estimates" when any non-base item is active.
4. **Road base (P3) approved** for open mode and road tyres: `config/vehicle/validation/nd2_road_club_6mt.json` becomes a proper road ND2 base, sourced from road_test_reference.md, with every value tagged. Calibrating the OE road tyre against 0.95 g / 112 ft needs its own ADR, after a validation run.
5. **Loose surfaces:** the model in PHYSICS_MODEL §4.6 is accepted. `config/sim/surfaces.json` is its home, as sim data rather than car data. All surface values stay at their current tags (no VERIFIED value), recorded as KL-033…036. The drive-test hook goes in through the map build.
6. **Register:** RR-110…133 and RR-140…147 are registered as proposed. Snippet-only sources are marked "Not read — to verify".

**Status.** Accepted.

## ADR-034 — Modular vehicle modification architecture

**Context.** The owner's binding requirement is `docs/MODIFICATION_BRIEF.md` (MB). The design is `docs/MODIFICATION_ARCHITECTURE.md` plus PHYSICS_MODEL §7.1–7.17. The parts data is `docs/research/mod_catalogue_drift_race.md`. The road-test results are `docs/research/road_test_results.md`. All dated 2026-12-20.

**Decision.**
1. **The architecture is adopted.** A build is the immutable base DB, plus installed components (with mass items and positions), plus setup values, which together give the derived `CarSpec`.
   - Mass, CG and inertia are composed from the components (parallel-axis).
   - Components are gated by capability: a part is offered only when the sim models what it changes.
   - Stock restore is bit-identical by construction.
   - Performance estimates are always computed, never stored as bonuses.
   - The ADR-033 garage migrates into this system; there is no parallel system.
2. **The open questions (architecture §15) are settled:**
   1. Drift and Race builds use the `cup_2026` base. Road-car parts stay on the road base.
   2. The `SETUP` tag is accepted as a non-data tag, like SIM-SETTING.
   3. Clutch under-capacity is refused in Cup mode. In open class it is allowed with a warning, and the clutch slips.
   4. The RF roof's setup id changes; that is accepted.
   5. Light wheels are offered with an "unsprung DOF not modelled" caveat.
   6. Engine swaps are offered only with published full-load curves, masses and positions. They are never offered with ASSUMED curves, which would be invented data.
   7. Cost is display only, as published (currency and date). There is no in-game economy for now.
3. **Aero drag in the stock car.** PM §7.7 drag goes into the stock car, using the DB's CdA, which keeps its existing tag. Lift stays 0 until a ClA value is sourced. The stock car's behaviour changes (CT-1 and CT-2 are re-run); this is accepted, because missing drag is the wrong physics (CT-2 was failing).
4. **EBD.** A rear-brake bias and EBD model (PM §7.13) is a prerequisite for any brake or bias component. KL-032 is closed when that model lands.
5. **Camber and toe.** tyre-engineer sources a camber coefficient range before camber settings are offered. Toe uses the Cup guide's mm values, converted at the rim diameter (ASSUMED), with the ×1.4 alternative recorded in KL.
6. **Implementation order**, following architecture §14:
   - MB stage 1: schema v2, MassComposer, CarSpecAssembler, capabilities, migration.
   - MB stage 2: catalogue with data only.
   - MB stage 3, in this order: 7.1, 7.2, 7.4, 7.3, 7.5, 7.9 plus handbrake, 7.7, then the rest.
   - Then the presets, setup UI and build management (MB stages 4–6).
7. **Register:** RR-150…178 are registered as proposed in the catalogue note. The architecture report's DB proposals (static camber, etc.) are applied by technical-researcher where they are sourced.
8. **Road-test results are accepted.**
   - CT-1 passes. RT-1 passes at ±10%. RT-3 passes.
   - The slow standing start comes from the test method, road-tyre wheelspin and real inertia; no physics bug was found.
   - RT-4 is +33% because there is no ABS model. ABS is a later stage, and the Cup car uses the road ABS (KL).
   - KL-047 (low-speed driven-wheel oscillation) goes to tyre-engineer.

**Status.** Accepted.

## ADR-035 — Physics stays in C#

**Context.** BIB §2.1 (2026-12-21) names C++ as the physics language. ADR-030 had already moved the physics to C# at the owner's request. The C# library `sim/` works, is tested, and is what the game, garage and FFB run on. BIB §3.3 itself says not to rewrite working systems merely for a cleaner-looking architecture.

**Decision.** The owner confirmed on 2026-12-21: keep C#. Wherever BIB says "C++ physics engine/library", read it as the independent physics library `sim/`, in C#, with no Godot references. `physics/` stays read-only reference until its deletion proposal (`docs/phase2/Old_Cpp_Folder_Deletion_Proposal.md`) is approved.

**Status.** Accepted.

## ADR-036 — WP-2/3/4 findings accepted (2026-12-21)

**Context.** These are the Phase 2 defect investigations: `docs/phase2/KL-047_Investigation.md`, `ABS_and_Braking_Investigation.md` and `Physics_Test_Decisions.md`.

**Decision.**
1. **KL-047:** fix F-1 is approved. Tread damping no longer fades at low speed and acts on the tread deflection rate. Its damping ratio is tagged ASSUMED with a register entry, and its source is still needed. The fix comes with a regression test.
2. **Brakes:** EBD is implemented first. The 670 N·m rear stand-in is retired once EBD exists. ABS is modelled for the road car (VERIFIED). For the Cup car it stays off, with status UNKNOWN, until race-trim evidence turns up. The DB text for `abs_active` is corrected to "not modelled" through technical-researcher.
3. **T-NUM-9:** split it into a numerical part (the drift assertion), a physical part (the rollback, with the conditions defined) and a report-only part. The rock-back check is unmasked, with a limit derived in the decisions doc.
4. **T-STR-7:** the 3% check becomes report-only until a source exists.
5. **Wheel-load tests W-1…W-4:** approved.
6. **`telemetry/phase2/`:** gitignored, since it can be regenerated.

**Status.** Accepted. Implementation is serial, one session in `sim/` at a time.

**Addendum (2026-12-21, director review of stages A–C).**
- **(a) Body coupling of the carcass damper is ratified** (Vehicle.cs step 6a). The body receives the damper force at the solved tread rate, c_xd σ(κ′_{k+1} − κ′_k)/dt, not the start-of-substep value. Without it the body-after-wheels splitting adds a first-order bias c_xd·a·dt: T-NUM-2 braking went 0.009 % → 0.21 %. With it, T-NUM-2 is 0.009 % and T-NUM-6 0.04 %.
- **(b) R-047-1 runs on the lagged-slip (κ′) driver** with the 0.25 rad/s bound. The raw wheel-speed driver run is report-only (residual 0.27 rad/s from the test driver's loop).
- **(c) RT-2 +0.54 % from F-1 is accepted** (6.469 → 6.504 s).
- **(d) EBD on the Cup car stays ASSUMED** (KL-055).

## ADR-037 — Tyre calibration approach (2026-12-24)

**Context.** `docs/phase2/Tyre_Calibration_Report.md` (WP-1) left decisions D-1 to D-3 open. The owner approved starting the calibration on 2026-12-24.

**Decision.**
1. **D-1, option A:** F1–F4 adopted. One reference load of 2750 N for every tyre, behaviour-neutral. The evidence chain is rooted at the OE road tyre. If Cup-car logged data turns up, it replaces the chain (option B).
2. **D-2:** `range` and `ref` metadata approved for every MX5-T1 force target.
3. **D-3:** free published evidence only. No TTC purchase or paid Calspan test unless the owner decides to buy one.
4. **DB changes P-1 to P-5 and P-7** approved for technical-researcher to apply with register entries RR-180 onwards (skip ids already used). **P-6** (Cup load sensitivity −0.18) only if RR-028 is actually read; otherwise the value stays equal to the road tyre's.
5. **Fits are bands, not points.** A fit that ends on a bound is reported, not accepted. The μ_x fit depends on the idealised ABS, so that dependence is stated with the value.
6. **Evidence used in a fit is no longer validation.** Once 0.95 g and 112 ft are fitted, RT-4 and the skidpad count as calibration checks and are labelled so.
7. The Cup tyre is ESTIMATED (low) and is never described as calibrated.

**Status.** Accepted.

**Addendum a (2026-12-24, stage 3 calibration record, road OE tyre; P-2..P-4 applied by technical-researcher under this ADR).**
- P-2: every MX5-T1 force target in both DBs has `range` [lo, hi] (null = UNKNOWN or not independent) and `range_ref`. No value changed.
- Fit (C2): `TyreCalibrationTests.TTC_FitRoadTyre` (`MX5_TTC_FIT=1`), output `docs/phase2/Tyre_Validation_Graphs/road_fit.csv`.
  - μ_y0 and μ_x0 are solved jointly in two Gauss-Seidel passes against the quasi-steady 200 ft skidpad (0.95 g) and the 60-0 stop with the idealised ABS (112 ft = 34.14 m), both RR-059.
  - Stored at the current load sensitivities (p ≈ −0.098; no p change approved): **μ_y0 = 1.1013, μ_x0 = 1.1960** at 2750 N. ESTIMATED, confidence medium.
  - Residuals: −0.0001 g, +0.003 m.
- Bands, in the DB `range`:
  - μ_y0 1.058–1.196 over p_μy −0.05…−0.20.
  - μ_x0 1.159–1.337: p_μx 0…−0.15 moves it 1.159–1.221; the ABS target fraction 0.6…1.0 moves it 1.164–1.337.
  - So the μ_x value is conditional on the idealised ABS (target 0.8 κ_m). A less efficient real ABS means a higher true μ_x.
  - No case ended on a search bound.
- Correlation (Jacobian at the stored point): d a_y/dμ_y0 0.852 g, d a_y/dμ_x0 −0.045 g, d stop/dμ_y0 0.00 m, d stop/dμ_x0 −22.1 m. The two parameters are nearly decoupled.
  - μ_y0 is strongly correlated with p_μy (13 % across its range) and with α_m (T-TC-14).
  - These cannot be separated with one steady skidpad number.
- Measurement note: the skidpad must be quasi-steady. A 0.15 m/s² speed ramp reads 0.018 g low; 0.025 m/s² is within 0.001 g of 0.006 m/s².
- RT-4 and the T-TC-12 skidpad are calibration checks from now on (labels changed). They no longer count as validation.
- **Side effect found, not resolved:** the road feather-launch oscillation guard R-047-1 (HP rms < 0.25 rad/s) fails at the fitted μ_x: 0.357.
  - HP rms is non-monotonic in μ_x: 0.129 at 1.00, 0.095 at 1.10, 0.541 at 1.15, 0.357 at 1.196, 0.177 at 1.26, 0.043 at 1.34.
  - So its pass depended on the placeholder μ. Reported to the director; not tuned.

**Addendum b (2026-12-24, stage 4: P-5, P-7; P-6 not met).**
- **Cup μ (P-5):** μ_y0 = 1.1013 × 1.13595 = **1.2510** and μ_x0 = 1.1960 × 1.13595 = **1.3586**.
  - Factor: M-03 1.0 (ASSUMED) × 1/0.917 (RR-110) × 1/0.96 (RR-111/112).
  - ESTIMATED, confidence low; range root × 1.03–1.36. **Not calibrated.**
- **Cup load sensitivity:** p_μx = p_μy = the road value (−0.0984), because RR-028 was not read, so P-6 does not apply.
- **P-7:** `tyres.r_compound` and `tyres.tw200` now take `reference_base` road_nd2_club.
  - Their μ ratio is the old ratio to the Cup slick × 1.13595, at full precision, so the research-note ratios to the slick still hold exactly (TGar6).
  - The peak-slip ratios keep their values; both bases have α_m = κ_m = 0.1.
  - `oe_road_summer` and `cup_slick_h` carry `metadata.mu_chain` (ratio to root 1.0 / 1.13595). An effect would break the "default component has no effects" rule.
- **Result:** one tyre gives the same μ on both bases, and T-TC-15 holds on both: Cup > R > 200TW > OE > winter. This resolves the KL-041 grip inversion by evidence, not by a gain.
- **Consequences:**
  - The two tyre components' content changed, so their setup ids change and so does the road_track_day preset id (TMig1).
  - Stock ids are unchanged: setup ids hash components plus schema/definition versions, not DB values.

## ADR-038 — Refit after drag, and the R-047-1 guard (2026-12-24)

**Context.** Air drag (326a58c) shortened the road car's fitted 60–0 stop from 34.14 m to 33.76 m. R-047-1 fails because of its test driver, not the car (17c8aad).

**Decision.**
1. **Road μ_x0 is refitted with drag in the car,** using the ADR-037 method. The first fit left out a real force and put its effect into the tyre. The Cup μ_x0 follows through the chain. μ_y0 is rechecked and refitted only if the skidpad residual exceeds the fit tolerance. RT-1 to RT-3 are never used in the fit.
2. **Road CdA 0.7 m²** accepted as ASSUMED, range 0.58–0.85. The ¼-mile agreement is encouraging but does not verify it.
3. **R-047-1** asserts on a run that can be shown to detect the defect: it must fail with fix F-1 switched off and pass with it on. The open-loop launch is preferred; the raw wheel-speed driver is the fallback. The 0.25 rad/s bound stays. All other driver runs are report-only. This replaces the lagged-slip driver chosen in the ADR-036 addendum, which was a director error: that driver's own throttle cut dominates the metric.

**Status.** Accepted.

## ADR-039 — Ride height, damper clicks and powertrain parts (2026-12-25, Physics session; for Head Engineer review)
1. **Ride height** is a per-axle setup choice from the published 4-3/8 in baseline. The upper end and the open-class lower end are ASSUMED (no perch range is published).
2. **Damper clicks are offered with an ASSUMED force map** (PM §7.8 left this to the director). Penske publishes a click spread for front rebound only (85/110/120 lbf at 1 in/s, 310/325/340 at 9.8 in/s, RR-097); the other three adjusters borrow it and are flagged. Any damper choice puts the published Penske curve on all four corners. The stock car keeps the linear damper until a definition-version bump.
3. **Turbo kit (open class):** the two published peaks joined by straight lines, taken as crank values, no boost lag. ASSUMED throughout. The cat-back is a uniform vendor ratio (rule b of PM §7.10).
4. **Defect fixed, stock car affected:** a locked clutch was compared with its rating after gearbox losses, so it held about 6 % more than rated. This changes only when the clutch locks during a launch or shift; the stock drive hash moves from 6101462B003C43FA to E1F1BE1DEFFBCA80 (TModTyre1). All road-test checks still pass, with no expectation changed.
5. Rejected: a lighter flywheel (no stock mass, so no inertia change can be computed) and the automatic's 3.583/3.586 final drive (two conflicting listings).

## ADR-040 — First ND parts from the modification research (2026-12-26)
1. The owner approved the research and asked for the ND parts first. Added to the road car (open class): six coilover kits, one anti-roll bar set, two wheels, a battery, a propshaft, a silencer and a clutch (RR-192...204). New slot `propshaft`.
2. **Garage turbo corrected.** It carried the 160 PS engine's figures. It now has BBR's 184 PS kit: 222 lb-ft at 4900 rpm, 254 bhp at 7000 rpm, limiter 7000 rpm (RR-205). The part id is kept, so saved builds load and are flagged "data changed". At 301 N m the stock clutch (307 N m, ASSUMED) no longer slips, which agrees with BBR's 240 lb-ft for the standard ND clutch.
3. **Left out of the 24 candidates:** ENG-076, 112, 113 (other engines); ENG-192 (no torque curve); SUS-009, SUS-027 (already in the garage); SUS-044, 045 (front bar wall thickness not published); WHT-006 (needs a 16 in tyre); WHT-025 (spacers need their own slot and scrub model); DRV-040 (the garage cannot set a new list of gear ratios yet).
4. The hand-calculation launch model now shifts 50 rpm below the car's own limit when that is lower than 7450 rpm. Stock results are unchanged.

## ADR-051 — Rally stage and ABS on loose ground (2026-12-27)
1. The owner asked for a rally stage on the existing trails. `tools/track/build_vale_rally.py` joins 24 dirt trails into 3,075 m; no road was added or changed, and the self-test checks that the whole line is on dirt. The first 135 m of the first trail are left out: a 30 % climb is too steep for a standing start.
2. **Timing** is `StageTimer`, a `LapTimer` for one run from a standing start, so saved times, splits, the ghost and the records screen are the time trial's. `courses.gd` lists the timed courses. Course ids never change, because saved times use them.
3. **Rules are our own**, not a championship's: the car is held until GO, running wide only costs time, being put back on the stage costs 10 s, and skipping more than 30 m makes the run invalid.
4. **Corner notes** (1 tight to 6 nearly straight, or hairpin) come from the shape of the line. The radius limits are ASSUMED. There is no voice.
5. Arches, boards and tape are looks only: the car drives through them.
6. **ABS (KL-063):** the slip target now follows the ground's own peak, up to 0.30, and lets go of a wheel that has passed the peak. 0.30 is calibrated to one figure: ABS stops 27 % longer than locked wheels on loose gravel (RR-142, seen in a citing text). On asphalt the limit is never reached; a test checks a braking turn there bit for bit with and without it.
7. The best run's trace was cleared one step before it was saved, in the time trial too, so the ghost and live gap had never worked. Fixed and tested.

## ADR-050 — Speed test (2026-12-27)
1. Settings > Graphics runs a fixed 60 s camera route over four places on Vale with the player's own settings and reports what was measured: frame times, 1 % low, graphics and processor time, video memory. Nothing is estimated; a missing value says so.
2. It is the measurement for stage 3, and the before-and-after for stages 8 and 15. `-- --speed-test` runs it from the command line.
3. `drive_test.gd` was split into parts under `godot/scenes/drive/`, with the same checks passing before and after.

## ADR-049 — Tyre compounds that trade one thing for another (2026-12-27)
1. Four tyres added: touring all-season, drift street, soft autocross, gravel rally (RR-230...236). Each differs in peak grip, stiffness, slip at the peak, how much grip it keeps when sliding, rolling resistance, and grip on loose ground.
2. The tyre model gained two factors for loose ground, 1 by default. Existing tyres and the stock cars are bit-identical.
3. Older tyres keep their figures (KL-064). Temperature and wear are not started: no source gives the curves, so everything would be ASSUMED.

## ADR-047 — The new look, and the workshop (2026-12-27)
1. Charcoal with red-orange for the main action, the selected item and nothing else. Yellow means an estimate or a warning. The owner chose the accent and asked not to wait for a sample screen; no reference screenshots had been supplied.
2. All colours, sizes and shared controls are in `ui_theme.gd` and `ui_style.gd`. Settings is one file per page. Anything that cannot be undone asks first, with Cancel selected.
3. The car stands in a workshop built from simple shapes (`car_workshop.gd`), shared by the main menu and Mods. No image files, one shadow light, and a reflection capture drawn once.
4. A control already in use asks: replace, keep both or cancel. Pause can never be left without a control.

## ADR-048 — Eleven more visible parts (2026-12-27)
1. Canards, side skirts, rear diffuser, ducktail, twin exhaust tip, front tow hook, big brake kit, bucket seat, harness and two wheels (RR-212...222), each drawn as our own shape in the style of the real part.
2. **Looks only, except the Evolver wheel**, which has a published weight. The big brake kit does not brake harder: no torque, fade or weight figure is published. Each part says so.
3. The bucket seat's weight is published but the standard seat's is not, so no weight change is claimed.

## ADR-046 — Handbrake control and control presets (2026-12-27)
1. The handbrake is a normal analogue channel, 0 to 1, from a key, a button or a lever on its own axis or device. It only feeds the existing physics input (PM §7.13): torque on the rear wheels, past ABS and brake distribution. The game adds no steering, slowing or slide of its own.
2. Fitted only by the hydraulic handbrake part. **The road car can now have it.** Its strength, 1200 N·m per rear wheel, is ESTIMATED from the Cup rear brake (RR-099, RR-005), the same figure the road car's data already uses for its rear brake. The stock mechanical handbrake stays unmodelled because no capacity is published; the HUD says so if the control is used without the part. `handbrake_torque_max_per_wheel` = 0 (identity) was added to the road car's data to allow this.
3. Keyboard and button travel take 0.125 s to full (ASSUMED). Hold is the default; toggle is a choice. A lever is never latched.
4. Controls files from before this get the default key, and the pad button only if the player has not used it for something else.
5. An axis that drops out reads "released", and stays so after it comes back until it moves. Losing a controller while driving pauses the game.
6. Automatic profile choice looks for the wheel named in the player's own wheel profile, not only the TMX.
7. Control presets hold all bindings, in one file (`user://control_presets.json`). The defaults cannot be overwritten.

## ADR-045 — Safe saves (2026-12-27)
1. Every player file goes through `SaveStore`: write to a temporary file, keep the last good one as `.bak`, then swap. The C# writers do the same.
2. A file that cannot be read is renamed `.damaged` and the backup is used. The player is told. Nothing is deleted or silently reset.

## ADR-044 — Packaged builds: data beside the program (2026-12-27)
1. `config/` and `track/` stay hidden from Godot (`.gdignore`) and are read as ordinary files. A packaged game has them in `data/` beside the program. `DataPaths.cs` and `data_path.gd` are the only places that know where; the self-test checks that they agree. New code must use them for any `res://config` or `res://track` file.
2. `tools/release/data_files.txt` lists what ships. Map source material (`track/source`, 52 MB) does not.
3. `tools/release/package.py` exports, adds data and licence texts, and zips. The Windows package is unzipped on a Windows machine on GitHub and must pass the full self-test there.
4. A new `VERSION` on `main` makes a **draft** pre-release. The owner publishes it, and only then does GitHub create the tag. An existing release is never overwritten.
5. The two known failing tests are in `tests/known_failures.txt`. The check fails if any other test fails, if one is skipped, or if a listed one starts passing.
6. Saves are not affected: `user://` is the same folder for the packaged and the project version.

## ADR-043 — Staged overhaul; agents by cost (2026-12-27)
1. The owner's overhaul brief has two phase orders. They are combined into 15 stages (`NEXT_TASKS.md`), each ending with a report and the owner's approval. Real builds come early because the launcher depends on them; a measurement on the owner's older graphics card comes before the graphics presets.
2. Controls for things that do not exist (sound, temperatures, tyre pressure, damage, weather, traction control) are left out until they do.
3. Three agents added: `ui-developer`, `release-engineer`, `test-runner`. Every agent now has a set model and effort: cheap for running checks, high only for physics.
4. The repository is public. Personal details and machine paths are removed from the current files; the Git history is not rewritten.
5. No Git LFS: the largest file is 38 MB against GitHub's 100 MB limit, and moving existing files would mean rewriting history.

## ADR-042 — The car looks like its build; lowering; body parts (2026-12-27)
1. The owner asked for a proper road car, distinct wheels, visible lowering, body parts and the live car in the Mods screen. `Mx5Car.set_look()` draws whatever `GarageBridge.Look()` reports, in the menus, on track and for the ghost.
2. **Colours are not part of a setup.** They are saved in `user://car_colours.json`, one set per car, so they never change a setup id or lap comparison.
3. **Lowering:** Tein 40 / 35 mm (RR-197); Koni at its highest published setting, 20 / 20 mm (RR-194). Other kits publish no usable drop, so they fit at standard height. A new "Coilover height" setting (+10 to -30 mm, ASSUMED steps) lowers any of them. Simulated: centre of gravity and bump travel. **Not simulated:** camber, toe and roll-centre change. A car that would rest on its bump stops is refused.
4. **Body parts are looks only** (RR-206...211): no downforce model exists. Lip, splitter and boot spoiler have no published weight and change nothing. Wing (+4.08 kg), roll bar (+12.05 kg) and bonnet (-3.0 kg) change weight only, tagged ASSUMED because the figures come from excerpts.
5. The tests now require a "Looks only" part with no weight to leave the physics unchanged, instead of requiring a change.
6. Wheel designs are our own shapes in the style of each type; widths are published. The road car still has the race cockpit (dash, wheel, driver's seat), which the owner did not ask to change.

## ADR-041 — Mods screen replaces the garage screen; one look for all menus (2026-12-27)
1. The owner asked for a Mods screen and a better UI. One screen, `ModsScreen` (Parts, Setup, Builds, Compare), replaces the garage screen: two screens editing the same car would confuse. The backend, the rules and saved setups are the same; old saved setups load.
2. Part states come from `GarageService.CatalogueFor`; reasons are written for the player. Tags, ranges and RR ids are under "Engineering detail".
3. Figures come from `BuildAnalyzer`: hand calculations, plus test drives with the same `Vehicle` as the game. **Not built:** uncertainty bands on the figures (architecture §11.1), so a small difference may be within the error of an estimated part.
4. Three ready-made builds added: Fast road ND2, Open-class race car, Drift starter. The drift build has not been shown to hold a drift.

## ADR-052 Rally car (2026-12-27)
Owner: "focus on making a rally car then and doing everything for that". Two ready-made builds on the Cup car in open class (`rally_car`, `rally_car_turbo`), because it already has the cage and sequential gearbox a real two-wheel-drive rally car has. Reference idea: Abarth 124 Rally (same platform); its figures were only seen in search excerpts, so none are used.
1. New parts: long-travel suspension (RR-237), 15-inch gravel wheels, sump guard (RR-238), light pod, mud flaps, hardtop. The last three are looks only and say so.
2. **Taller tyre:** an "add" on `tyre.radius_unloaded` lifts the body and centre of gravity by the same amount, without changing bump travel (`SuspensionSetup.TyreLift`). No older part changes the radius, so no older build changes.
3. Damping for this kit is ASSUMED (0.40 bump, 0.65 rebound).
4. The Rally stage screen can put either build in use. An unsaved car is first saved as "My build", so nothing is lost.
5. Paint has a design choice (standard, plain, stripes, rally). Our own artwork.
6. Not done: slick tyres still grip dirt about as well as gravel tyres (KL-064). Correcting that changes saved builds, so it waits for the owner.

## ADR-053 Sound, tyre temperature and pressure, weather (2026-12-27)
Owner: "sound and focus on weather and tire pressures and stuff like that".
1. **Sound** is generated while driving from the car's state (`godot/scripts/audio/CarSoundSynth.cs`, no Godot types, measured by `CarSoundTests`). No recordings and no new dependency. The pitch is exact (two firings per crank turn); tone and balance are our judgement, not a recording of an MX-5. It reads the physics and never writes to it.
2. **Tyre condition** (`sim/Tyres/TyreConditions.cs`, PHYSICS_MODEL §7.17) only changes the ground factors a tyre is given, so MX5-T1 is untouched. A car without it, or with warm tyres at 30 psi on a dry road, is **bit-identical** to before (tested for both cars).
3. Numbers are in `config/sim/tyre_conditions.json`, tagged; nearly all ASSUMED. They are simulation data like `surfaces.json`, so the vehicle database is unchanged.
4. **Pressure** is a garage setup per axle, 22 to 36 psi warm, open class only. Its default leaves every saved build and setup id as it was. The Compare figures do not include it.
5. **Weather**: dry, damp road, rain, chosen before a drive. Sealed roads lose grip per tyre, dirt goes to the existing mud values, grass to wet grass.
6. **Times** in damp and rain are saved under their own course name (`<course>@rain`), so older dry times stay valid. Tyre temperature choices share one table.
7. The self-test and the speed test's driving route keep the plain dry car; one self-test block switches the new parts on.

**Sound, second pass (2026-12-28).** Owner: "just try and improve audio". Still generated, still by judgement, still read-only.
1. **Engine:** unequal manifold pipes, suction behind each pulse, intake roar from the seat, burble on the overrun, echoes that differ between the ears. Turbo cars blow off when the throttle closes.
2. **Tyres** howl per axle (rear lower than front) and on their own side, and scrub before they howl, so the limit can be heard coming.
3. **Kerbs** come from where they are drawn on circuits and from the surface map in Vale. The physics kerbs stay flat; the ridge spacing is made up.
4. **Hits** are read from what they do to the car: a jump in its ground speed beyond 25 m/s² plus 0.25 m/s. This covers walls, trees and cars alike without the physics reporting them. Scraping uses the obstacle contact count.
5. **Rivals** use two loops made by the player's own engine sound, pulling and coasting, in step and faded with their throttle.
6. **Faults fixed:** exhaust pops could never fire (they waited for the throttle to shut within one frame); cars running alongside were pitched as if the listener stood still; a full grid clipped the output, which now has a limiter.

## ADR-054 Vale: buildings, day and night, dust, tyre marks, worn trails (2026-12-27)
Owner: improve the current map, more building detail, more trees and bushes, a day and night cycle, tyre marks. Damage is off the list. **Status:** built and polished. Judge colours only in the Forward+ renderer: the simpler one used for quick pictures draws dark browns nearly black.
1. **Worn trails** (`sim/Surface/TrailWear.cs`, `trail_wear` in `config/sim/surfaces.json`, RR-241) give loose trails shallow ruts and patchy grip in the physics itself. All ASSUMED. Asphalt is bit-identical. Saved rally times are kept: the scripted runs moved by at most 0.3 s in 330.
2. **Day and night** is display only. Time can stand still or pass; headlights are automatic or on key L.
3. **Dust, spray, smoke and tyre marks** read the wheels' slip and ground and never write to the physics.
4. The test pad on the mini track now drives like tarmac (KL-068). Rally arches and boards are solid; the tape is not.

## ADR-055 British circuits as first sketches (2026-12-27)
Owner: 12 real circuits, with Castle Combe and Goodwood, plus the Top Gear test track; "keep it bare bones and we can improve it later".
1. **13 circuits** made by one tool, `tools/track/build_uk_circuits.py`, from OpenStreetMap race-track pieces (ODbL) and open height tiles. The tool picks the clockwise lap nearest to the published length. Same input, same files. `track/source/osm/uk_circuits_osm.json` is the derived map data and stays under the ODbL.
2. **Sketch means:** layout, corner names, start line and hills are real data. Road width, flat cross-section, kerbs and barriers are ASSUMED. Pit lanes, buildings, trees and run-off areas are missing (KL-071).
3. **Barriers** stand 9 m from the road, or halfway where another stretch is close, because off the road the physics extends the nearest road section. Dunsfold is an airfield and has none.
4. The menu reads `track/geometry/uk_circuits.json`; a new circuit needs no code. Vale stays the default map.
5. **Names:** the circuits' names are used to say what the sketch is of. No logos, and the loading screen says it is not connected with the circuit. A paid or official release needs the circuits' permission first.
6. Alternative rejected: laser height data (1 m) for all 13. Better hills, but hundreds of MB to fetch and Knockhill and Anglesey need other sources. Good next step per circuit.
7. The circuit ground was lit from below, on the custom circuit too. Fixed, with a darker grass colour.

## ADR-056 Caterham Seven 420R as a third car (2026-12-27)
Owner: "start modeling a Caterham 7" and "make sure that is the same level detail as the MX5". This lifts ADR-010's one-car limit.
1. **Version:** Seven 420R, S3 chassis, five-speed. It has the most published figures (maker's handbook, RR-245) and a race version. Data: `config/vehicle/caterham/seven_420r.json`, 36 VERIFIED, 6 PUBLISHED-INCOMPLETE, 15 ESTIMATED, 81 ASSUMED, 13 UNKNOWN. The MX-5 database is untouched.
2. **Same physics code.** The car is only data, as a garage base (`caterham_420r`) with its own tyres, springs, wheels, gearbox, screens, cage and three ready-made builds. MX-5 parts do not fit it and its parts do not fit the MX-5.
3. **Not tuned to the claims.** Drag is derived from the maker's top speed, so top speed proves nothing. 0-60 mph is a real check: 3.84 s simulated, 3.8 s claimed.
4. **Garage data:** an overlay entry can now `set` a list (`values`), needed for gear ratios. A tyre may name its own standard pressure (24 psi for the Seven's).
5. **Model:** `Mx5Car` stays the one car node; `seven/seven_body.gd` and `seven/seven_cockpit.gd` hold the Seven's shapes. Cameras, lamps, ghost, menus and tests therefore work for both. Overall sizes are the maker's; shapes between them are by eye. Right-hand drive is ASSUMED.
6. **Moving parts:** front wings steer and rise with the wheels, wishbones, dampers and de Dion tube follow them, dials and gear lever are live. The four small dials stay at rest because oil, water, fuel and battery are not simulated.
7. **Collision size** and **sound** follow the car: shorter, sharper exhaust echo, louder engine and more wind in the open cockpit. By judgement, not from a recording.
8. **Names:** the car is named to say what it represents. No badges or logos. A paid or official release needs the maker's permission first.

## ADR-057 British circuits brought up to Vale's level (2026-12-27)
Owner: "Now improve all tracks to the same level as Valley."
1. **Real surroundings, not invented ones.** `tools/track/uk_scenery.py` takes woods, buildings, stands, hedges, fences, water, other tarmac, gravel traps and bridges from OpenStreetMap (derived data `track/source/osm/uk_scenery_osm.json.gz`, ODbL). Where the map has nothing, nothing is claimed; see KL-071.
2. **One ground map per circuit** (`uk_*_cover.bin`, signed distances at 2 m) is used three times: the ground shader paints from it, the scenery plants by it, and the sim reads gravel and tarmac beside the road from it. So a gravel trap that is drawn is a gravel trap for the car.
3. **Barriers** stand past the run-off (12 m by default, up to 48 m) and never closer than another road or building allows. The land is level out to them, as the physics has it.
4. **Road files are unchanged**, so lengths, lines and driving on the road are as before. Off the road it differs where there is gravel or tarmac.
5. **Vale's own parts are reused:** trees, bushes, hedges, grass, building details and lamps. New: `CircuitBuildings`, `CircuitScenery`, `circuit_ground.gdshader`.
6. **No sponsors or logos.** Stands appear here because the real places have them; Vale stays without.
7. **Cost:** 945 to 1,064 draw calls and 1.7 to 2.5 million primitives in the pictures measured, against 1,344 and 3.1 million on Vale.

## ADR-058 Caterham parts to the MX-5's level (2026-12-27)
Owner: the Caterham should be "at the same level of modification as the MX-5 has".
1. **Which parts:** mostly Caterham's own options, from its UK price lists and handbook (RR-245, RR-248, RR-252 to RR-255). The gaps (roller barrel throttles, final drives, quick rack, battery, rear wing) rest on search excerpts and say so (RR-256 to RR-261). 53 parts in 13 shelves. No cooling shelf: there is no heat model, as on the MX-5.
2. **Numbers:** peak power, torque, rev limits, gear ratios, tyre sizes and pressures are the maker's. The shape of each engine curve is scaled from the 420's. Grip, damper steps, wheel inertia, flywheel, front brake and plate differential figures are ASSUMED or ESTIMATED and tagged. A part without a figure is marked "Looks only" and does not touch the physics; no downforce is claimed for the wing.
3. **Supercharged engine:** carries the 50 kg the maker gives the 620 over the 420, for the whole car. The 620 style build does 0-60 mph in 3.23 s against the maker's 2.79 s. Not tuned to match.
4. **Wide rear tyres:** a rear-axle part may now change its tyre's radius. `SuspensionSetup.TyreLift` returns front and rear; the centre of gravity rises by the share at its own position. Cars without such a part are unchanged.
5. **Race suspension** now means springs and matched dampers (same share of critical damping), because the maker sells it as a set with ten damper settings. Before, the standard dampers were kept.
6. **New slots:** brake balance, wings, nosecone, floor, steering wheel, suspension arms. New setup pages for the Seven: dampers, ride height, fuel, brake balance, 13-inch tyre pressures. Camber and toe are not offered: camber has no effect in the tyre model yet, and no toe setting for the Seven was found.
7. **Refusals name the part:** "Avon ZZR 185/55 R13 needs Apollo 13 in, 6 in wide."

## ADR-059 Timed laps on the British circuits (2026-12-28)
1. **Always timed:** a British circuit has no separate free drive. The time trial is armed from the start (`TimeTrial.always`), needs no start box, and a reset only ends the lap in progress. Same log, records screen, splits and ghost as the Vale time trial.
2. **Ids** are `<circuit>_v1` (`Courses.for_circuit`). If a circuit's road changes enough that old times no longer compare, the number goes up and old times stay in the log.
3. **Leaving the circuit** by more than 8 m now always voids the lap and the clock runs on. Before, the clock stopped out there, on Vale's course too.
4. (Replaced by ADR-060.) One list per circuit and weather for all cars, as on Vale; each lap names its setup. The ghost is drawn as the car now in use.

## ADR-060 Best times per car (2026-12-28)
Owner's choice. The best lap, best splits, delta and ghost now belong to the car: race car, road car (rally builds included) or Caterham. On every timed course: Vale, the rally stage and the British circuits.
1. **No new file format.** Each lap already names its setup, and a setup id starts with the car, so old laps sort themselves (`TimeTrial.car_of`). Nothing saved is changed or lost.
2. **Ghosts** are kept per car from now on. An older ghost is used for the car that drove it; the other cars get one with their next best lap.
3. **Changing car while driving** ends the lap in progress under the old car, then loads the new car's best and ghost.
4. Parts do not split the times: a tuned car and a standard one of the same kind share a best. Each lap still shows its setup.
5. Menus show the times of the car in use. Records can show one car or all.

## ADR-061 Fuel, pit lanes and race-day circuits (2026-12-28)
Owner's order: more realistic tracks, pit lanes that work, fuel.
1. **Fuel burns from engine work**, not from a made-up litres-per-lap figure: work on the pistons / (efficiency x heating value). The numbers are ASSUMED (`config/sim/fuel.json`); only the road and Caterham tank sizes have a source. The car's listed weight belongs to a half-full tank, so a car without a `FuelTank` is unchanged to the last bit.
2. **Pit lanes** follow the lane in OpenStreetMap, squeezed between road and garages. Silverstone's ramps and Brands Hatch's entry are shortened, Anglesey's entry ramp and all of Dunsfold are made up. Widths, box places and the 60 km/h limit are ASSUMED everywhere.
3. **A pit stop:** stand still in a box, the menu opens; refuel, or change parts and setup. A limiter holds the speed (can be switched off). A lap through the pits is saved but does not count.
4. **Race-day dressing is made up** and says so in the data (`made_up`): up to six extra stands, spectators, parked cars and tents, boards with invented firms, flags, cones, and something typical of each place. The map only says where there is room.
5. A long bent pit building is stored as one box; what would stick out over the pit lane is cut off its front.

## ADR-062 Racing against the computer (2026-12-28)
Owner's order: "start making racing ai and everything to do with that".
1. **Rivals are real cars.** Each is a full `Vehicle` on the same road with the same parts data as the player's: no extra grip, power or pull towards the line. They press pedals and turn the wheel (`DriverInputs`), nothing else.
2. **They run 4 inner steps per tick instead of 8** (`RaceGrid.RivalSubsteps`). Lap times agree to a hundredth or so; twelve cars cost about 0.6 ms of the 4.2 ms tick on four cores. The player's car is unchanged.
3. **Racing line** (`RaceLine`): smoothed for the least bend between the road's edges (after Coulom's K1999), then a speed plan from the car's own grip, power and brakes, with hills and crests. A driver that runs wide lowers its plan there by 4.5 %.
4. **How good they are** is the share of the grip they plan with (0.70 / 0.80 / 0.88 / 0.94), the slip they accept and the gap they keep. ASSUMED, `config/race/ai.json`. Names are invented.
5. **Traffic:** a car next to another keeps to its own strip of road; behind one it brakes for it or picks the freer side.
6. **Car against car** is a flat rectangle contact with an impulse (`CarContact`): restitution 0.15 and friction 0.35, ASSUMED. No damage.
7. **Race:** five lights, standing start on the painted 20-place grid, the flag falls when the first car is done and the others finish on their next crossing. A car stuck for five seconds is put back on the road when nobody is near.
8. Results are kept in `user://race_results.json`. A race lap is also saved to the lap records, like any other lap.

## ADR-063 Race series, more rally stages and cars (2026-12-28)
Owner's order: "making other british racing series and adding more to the rally areas so more range of cars and tracks for that".
1. **Four series** in `config/race/series.json`: an MX-5 cup on the seven SuperCup venues of 2026, a Caterham newcomers' series on the five Academy venues, a Caterham 420 series and a road car trophy (both made-up calendars). Our own names: no series, team or driver is copied, and each says on screen where its calendar comes from.
2. **Points** are Caterham Academy's published table for all four, with 1 for the fastest lap. No dropped rounds.
3. **Grid:** middle for the player in round one, then by points. There is no qualifying. Progress is in `user://series.json`; a round counts once.
4. **Three more stages** on roads that are already there: the first stage backwards (3.2 km), a 1.4 km sprint and a 2.3 km tarmac stage over Beacon Hill. Stage 1 and its saved times are unchanged.
5. **Two more rally cars** from existing parts: a clubman road car and a tarmac car.

## ADR-064 Drift mode (2026-12-28)
Owner's order: "start building a drift mode".
1. **No change to the physics.** A scripted driver was used first to ask whether the car can hold a drift at all: the turbo drift car holds 20, 30 and 40 degrees for as long as asked; a standard road car holds about 20 to 26 degrees and loses it at 40, because it has 31 degrees of lock instead of 65. That is what theory predicts; there is no measured drift to compare with.
2. **Score** (`sim/Drift/DriftScore.cs`): angle x speed x time, a multiplier that grows with time and with each change of side, points safe after 1.2 s straight, lost by a spin, a touch or leaving the tarmac. All numbers are game rules, ASSUMED.
3. **Where:** Vale's round pad (90 s, with cones to slide round) and every British circuit (150 s). The clock starts with the first drift.
4. **Cars:** the turbo drift car and a new one with the standard engine, both on the race car: the two-way differential and the angle kit are not offered for the road car. (The first version of the second car was built on the road car and was refused by the garage; corrected the same day.)
5. The ten best runs per place, weather and kind of car are in `user://drift_scores.json`.

## ADR-065 Changing weather and tyre wear (2026-12-28)
Owner's order: "start by making dynamic weather and improving tyre physics".
1. **Two new weathers,** "Changing: showers" and "Changing: after rain". One state for the whole map: cloud, rain, wetness (`sim/Weather/WeatherCycle.cs`). The same seed gives the same weather; a restart begins it again. Times and rates are ASSUMED and compressed, so that a short race sees a change. Dry, damp and rain are unchanged.
2. **Everything follows the same number:** the grip of every car, grass and dirt, the look of the road, sky, haze, rain, spray, sound and headlights. The rivals plan their lap again when their grip moves by 2 %.
3. **Tyre wear** from the work done sliding on sealed ground, faster above the working temperature. Grip falls with the square of wear, 12 % at the end of the tyre's life; tyres with tread lose 25 % more in the wet. All ASSUMED: no measured wear was found. The life is set so that slicks last about an hour of racing.
4. **A setting** (Off, Real, 3 or 6 times) like fuel use, Real by default. With "Tyre temperature: Off" there is no wear. Without the condition model the car is bit-identical to before.
5. **New tyres in the pits:** 12 s, at the same time as the fuel. Putting the car back on the road keeps the worn tyres.

## ADR-066 Clean-up and a faster physics step (2026-12-28)
Owner's order: "if there is any un needed folders or something remove it" and "start optimising".
1. **Removed:** `physics/` (the old C++ version; ADR-030 item 5, checked in `docs/phase2/Old_Cpp_Folder_Deletion_Proposal.md`), the empty `scripts/`, and the two telemetry files that version wrote. All remain in the Git history.
2. **Physics step:** work arrays are kept and reused (`sim/Scratch.cs`) instead of made anew in every substep. The arithmetic and its order are unchanged: 17 garage cars on two surfaces, 25 s each, give bit-identical states before and after.
   Consequence: the garbage collector now hardly runs, so script objects handed to C# every tick must be let go by hand (`SimVehicleAdapter.StepTick`, `FillState`). Without that they piled up and the game sometimes crashed while closing.
3. **Optimised builds always,** also for the Debug build that the editor and the launcher run.
4. Kept: the older screenshots in `docs/screenshots`, which the status documents point to as evidence.

## ADR-067 Racing in the rain: rain tyre, drying line, pit stops of the computer drivers (2026-12-28)
Owner's order: "do the rain racing improvements".
1. **Rain tyre:** `tyres.cup_wet_p2h`, the Michelin P2H of the Cup rules (MSPN 18613, RR-003). The tyre is documented, its behaviour is not: dry grip 0.90 of the slick, wet factor 1.15, half the life are ASSUMED. For the other cars no rain tyre was found; they change to the best wet-road tyre in the catalogue that fits their wheels (`config/race/ai.json`, "race_tyres"). A Seven on its road tyre has nothing better.
2. **Tyres are changed without rebuilding the car** (`TyreConditions.Fit`): compound, plus a factor for its dry grip against the tyres in the car's description. Peak slip follows grip as for temperature. Only offered in a race; elsewhere the garage does it.
3. **Drying line:** a second wetness, 2.5 times quicker to dry (ASSUMED), within 1.3 m of the racing line, fading out at 2.8 m. Each tyre feels the wetness under it. Only on circuits, only with changing weather. It dries with time, not with the number of cars.
4. **Pit stops:** 300 m before the pit entry each driver compares the laps left on its tyres with the same laps on each set it could take, less the time of a stop. It knows the road as it is, not the forecast. 12 s for four wheels, as for the player. Cars in the lane and on the road ignore each other. No fuel for rivals yet.
5. **Everyone starts a race on the tyres that suit the road,** the player too, with a message.
6. **Beside the racing line a driver plans for its own path,** not for the racing line's bends. On four circuits with eight cars, wet and dry, this took trips wide from 75 to 18 in two laps each; a lap alone is unchanged.
7. **Fault fixed:** waiting for the lights counted as being stuck, so a car with nobody near was put on the racing line as the race began.

## ADR-068 Slipstream, track limits and rivals' spray (2026-12-28)
Owner's order: "keep improving everything".
1. **Slipstream** (`sim/Race/Slipstream.cs`): a car behind another has up to 30 % less drag, fading with e^(-gap / 4 car lengths) and to nothing one and a half car widths to the side. The size close up is in line with wind-tunnel platoons (RR-265); the fading is ASSUMED. Races only; one factor of 1 on the drag otherwise, so all garage cars stay bit-identical.
2. **Track limits** (game rules): with the whole car beyond the edge a driver has to lose time against the planned speed. Trips that do not are cuts: three warnings, then 5 s each. Too fast in the pits: 5 s. Penalties count in the result, for the computer drivers too.
3. **Rivals' wheels throw up spray, dust and smoke** within 90 m of the player. Puffs stand on the road and are lit once per puff: no more hard edges.

## ADR-069 The computer's fastest lap in the player's own car (2026-12-28)
Owner's wish of 2025-12-25 ("Optimised AI lap"). `sim/Race/FastLap.cs`: a computer driver laps with the same pedals and wheel as the player. After each of 14 laps every 60 m it got through cleanly is planned faster, and a piece where it ran wide slower. Same car, same result.
- In the game: pause menu on a British circuit in steady weather. It works beside the game for about ten seconds, then the lap is the ghost, the time to beat and a line on the road (green throttle, amber neither, red brake; can be switched off). Kept per circuit, weather, setup and game version.
- It is a good lap, not the best possible one: the line on the road is fixed beforehand and only the speeds are learnt.

## ADR-070 Rivals' fuel, puddles and uneven tyre wear (2026-12-28)
Owner's order: "do the rivals fuel, puddles and uneven tyre wear".
1. **Rivals' fuel.** Rivals have the player's tank, starting level and fuel-use setting. 300 m before the pit entry a driver compares its use per lap with what the race still needs, and comes in when the fuel will not last another lap. It takes enough for the rest of the race plus a fifth of a lap. A fuel stop and a tyre stop are combined: once a stop has to come, new tyres cost only the extra time. A car that runs dry gets 4 L, as the player does.
2. **Puddles** (`sim/Race/Puddles.cs`), British circuits only, from 55 % wet. They stand in the low points of the road and at the flattest place of every 450 m, always the same for a circuit. The places are worked out from the height along the road, not surveyed. The road's shader draws the same ovals the tyres feel.
3. **Aquaplaning.** A tyre clears some water (none for slicks, more for rain tyres, less when worn). What is left lifts it with the square of speed, fully at Horne's speed (RR-266, about 91 km/h at 30 psi). Lifted share = less grip and less stiffness alike. Water also drags on the wheel, so one side in a puddle pulls the car that way. Drivers go round a puddle where there is room, else slow to what the bend needs.
4. **Uneven wear.** Wear is kept for the inner edge, middle and outer edge. Side force and positive camber wear the outer edge, negative camber the inner one, too much pressure the middle, too little both edges. Total wear is as before; grip follows the root mean square, so an uneven tyre is worse. Shown as three bars per tyre, with advice in the pit menu.
All sizes except Horne's speed are ASSUMED. With wear off and no puddles the cars are bit-identical to before.

## ADR-071 Race flags, blame for contacts and the red flag (2026-12-28)
Owner's order: "create all the red flags and the checkered flag and stuff like that" and "add penalties for corner cutting and if you cause like an accident". Rules in `sim/Race/RaceField.Rules.cs`; every size is a game rule (ASSUMED), not a championship's regulation. Meanings of the flags follow the FIA International Sporting Code, Appendix H (from memory, not checked against the current text).
1. **Flags.** Green, yellow, double yellow, white, blue, yellow-red stripes, black and white, red, chequered. Shown to the player at the top of the screen, and held out by the starter and by a marshal at every post. Yellow: a car stopped within 400 m ahead, double when it is on the road.
2. **Contacts.** At a closing speed of 2.5 m/s or more the stewards look for the driver who brought along at least 75 % of it, along the line between the cars. First time a warning, then 5 s; 10 s at once above 8 m/s. Nobody is blamed when both moved over, when the other car stood still or had just moved across, or when the driver was pushed. Computer drivers are judged by the same rules.
3. **Corner cutting.** As in ADR-068 (three warnings, then 5 s each), but a cut that gains more than 2 s costs 5 s plus the gain at once.
4. **Red flag.** Three cars standing within 100 m on the road, or a car left on the road by a crash of 15 m/s or more. The clock stops, everybody slows down, and 8 s later the race starts again from the grid in the order it had, on the interrupted lap. At most twice a race and never once somebody has finished.
5. **An invalid lap** is now one small line at the top of the screen (owner's order), in place of the large panel in the middle.

## ADR-072 A launcher for players (2026-12-28)
Owner: "The launcher needs to be able to kind of run like how every other game. You can just update it whenever a new update comes out." The existing launcher needs Git, Godot and .NET and shows build steps, so it stays as the developer's launcher.
1. **What it is.** `launcher/app/`, one WPF program of about 0.2 MB. It uses .NET Framework 4.8 because Windows 10 and 11 already have it; the .NET 10 the game uses would add over 60 MB or an extra installation.
2. **Where updates come from.** The newest published GitHub release with a Windows zip, alphas included. Nothing reaches players until the owner publishes a draft, as before.
3. **Safe updates.** SHA-256 is checked before unpacking. Each version has its own folder and gets its final name only when complete; the old one goes after that, and stays while it is being played. Saves are never touched.
4. **The launcher updates itself** from the same release. It carries the game's version number.
5. **Automatic by default,** with a tick box to turn it off.
Not done: code signing (Windows warns the first time), choosing another folder, an uninstaller.

## ADR-073 Xbox controller: menus, steering and vibration (2026-12-28)
Owner's order: the whole game must work with the controller, drive better with it, and vibrate.
1. **Menus.** `PadMenus` does what all screens share: LB / RB tabs, repeat while held, right-stick scrolling, an on-screen keyboard, never losing the focus, and a strip with the buttons. `tests/godot/test_pad_menus.gd` walks every screen with the D-pad and fails if a control cannot be reached; it is part of the checks.
2. **Pad layout 2.** Pause moves from D-pad down to Start. Saved controls move over once, only if the player had not changed the pad's game buttons, and never take a button in use (`pad_layout` in the file).
3. **Automatic profile** follows the controller touched last, only at a standstill or paused. While the pad drives, the wheel gets no force: nobody is holding it. The pad profile no longer reads a wheel that happens to be the first device.
4. **Steering.** Full stick asks for the road-wheel angle the corner needs at the tyres' grip plus 1.25 times the slip angle of peak grip (from the car's own tyre data), and opens up on the side the front axle slides to. It limits, it never steers. From 30 m/s in the Cup car, full stick now moves the car 17 m sideways in 2 s; full lock 14 m. Pad only: wheel and keyboard are unchanged.
5. **Vibration** is read from the physics and never written to it. Never sent to a wheel. Every command ends after 0.15 s by itself.
The factor 1.25, the stick rates and the vibration amounts are comfort values (ASSUMED), not car data.

## ADR-074 Road surface with one small picture (2026-12-28)
Owner's order: "improve the road textures as they look very flat", with "an Art of Rally type look".
1. **One repeating picture,** `godot/assets/track/road_detail.png` (512 px, made by `tools/track/build_road_texture.py`), replaces most of the noise worked out per pixel in `world_surface.gdshader`. It is laid flat over the world, so roads that lie over each other at a junction match.
2. **What it draws:** large areas of older and newer tarmac, small stones close to the car that catch the light, and a few sealed cracks in the oldest parts. Concrete gets 5 m slabs; dirt gets coarser stones. Paddocks and run-off on the British circuits use the same surface.
3. **Along each road** also square repairs, a middle joint, dusty edges and, on Vale, worn wheel tracks. The meshes say how far the edges are (UV2); at junctions these fade out (COLOR.a).
4. **Display only.** The physics does not know about repairs, cracks or stones: they are made up and do not change grip. Base colours are unchanged.

## ADR-075 More nature in Vale (2026-12-28)
Owner: "adding more different types of nature features ... to make the world look more interesting", "add rocks into Vale", with Art of Rally as the target look. Code: `godot/scripts/track/nature_features.gd`, called by `ValeScenery`.
1. **New:** 14 ponds with reeds, water lilies and willows; wildflower drifts and verge flowers; bluebells and ferns in the woods; tall rocks and boulders; fallen logs and stumps; oaks, hawthorn in white or pink blossom, dead trees. Which plant stands where is made up.
2. **Ponds stand in natural hollows** of the height data, found by `tools/track/find_vale_ponds.py` and kept in `track/geometry/vale_ponds.json`: level water, under 0.8 m deep, 9 m or more from roads and buildings.
3. **Cheap by design**, because the owner's graphics card is the limit. Small plants are drawn within 55 to 130 m only; beyond that a drift is a colour on the ground. Single trees and rocks have one simple mesh. Measured at 18 places: 1.6 to 4 % more primitives and 34 to 119 more draw calls. The foliage setting thins it out; "low" has no flowers or ferns.
4. Trunks, rocks, logs and stumps are solid. Ponds are looks only (KL-085). Existing woods keep their pattern, but single trees moved a little, because nothing is planted in the ponds.

## ADR-079 The drawn car no longer sinks into the road, banks and walls (2026-12-28)
Owner's order: "reduce the clipping": "car going into walls and the road". Three separate causes, measured first.
1. **Tyres in the road.** Roads are drawn 2 to 5.5 cm above the ground the tyres stand on (kerbs on the Vale course up to 11 cm), so that the land does not show through. The car was drawn at the physics height and so was buried by that much. `DriveSeat` now raises the drawn car and each wheel by the lift of the surface under it. Display only: the physics is unchanged. Rivals and the ghost use one height per car.
2. **Nose in banks.** Only the wheels touched the ground. `sim/Model/BodyGroundContact.cs` adds points on the underside with a plain contact impulse (no bounce, the wall friction of 0.4, ASSUMED). Over 40 drives across rough land the worst depth fell from 126 mm to 6 mm. While the body is clear of the ground the states are bit-identical. Player's car only.
3. **Nose in walls.** The outline used for walls was the regulation length centred between the axles; the drawn nose is 5 cm longer, and the Seven's tail 42 cm. The outline now comes from the drawn car with its parts (`Mx5Car.body_shape`), and mirrors touch tall things (buildings, walls, fences). Contact between cars still uses the database size.
4. **Solid now:** walls, fences, marshal huts and sign posts on the British circuits, and whole rows of tyres instead of every other stack. This showed a braking board in the middle of the road at Dunsfold and one in Donington's pit lane; boards that would stand on the lap or the pit lane are left out.
5. In a race, walls are resolved after contact between cars, so a car that is pushed does not end up in the wall.

## ADR-076 New MX-5 body and two cockpits (2026-12-28)
Owner's order: a more realistic MX-5 and cockpit; later that day "make the cars look more realistic than the game Art of Rally" and no blacked-out windows.
1. **Still our own procedural mesh**: no downloaded model, no badge, no texture files. Length, width, wheelbase and wheel positions are as before; every other shape is ASSUMED and judged by eye. The physics does not read any of it.
2. **Body** (`car_shell.gd`): one smooth skin with holes cut exactly along outlines (`CarMeshKit.cut`), which gives crisp arches, lamps, grille and real 6 mm shut lines. Both tail pipes are on the right. Glass stays clear.
3. **Two cockpits** (`car_cockpit.gd`): the road car has three dials that work, a leather wheel, seats (`car_seat.gd`), climate dials and door tops in body colour; the race car has the display, a switch panel, carbon and always its bucket seat and belts. The centre screen, switches and climate dials are decoration.
4. **More shape and race stickers** (Charlie, same day: "it looks very flat over the bonnet and the sides", "add decals"): the bonnet has a raised middle between two creases and a valley to each wing, the doors are cut in under a crease that falls from the front wheel and rises into the rear haunch, and the sills turn out. Shape and livery were then compared with the eight photographs of the 2016 Cup car that Charlie linked (evo.co.uk/14666): red paint, a flash over each front wing and rear haunch, black lower body, screen frame, mirrors and wheels, white cage, a windscreen strip and tyre lettering, and a mouth that is widest near its top. The stickers (`car_decals.gd`) are triangles laid on the skin, without textures. The drawing is our own, and the sponsors (Quillmoor, Tarnbeck, Pipkin) are made up; no real company's logo is used. On light paint the flash turns blue and the names dark. The rally livery stays white.
5. **Cost:** cars share one mesh per part and Godot draws coarser versions at a distance; small stickers are not drawn beyond 50 m and cast no shadow. Car preview (race car), whole frame with shadows, before this work and now: 141,000 and 215,000 triangles close up, 87,000 and 114,000 at 25 m, 87,000 and 84,000 at 60 m. Building a second car takes about 21 ms instead of 50.

## ADR-078 New models beside the track (2026-12-28)
Owner's order: "improve all the other models in the game", in the look of Art of Rally, with cars more realistic than there and no blacked-out windows.
1. **All made in code**, as before: no model files, no real makes. `PropMesh` adds tapered, rounded and lofted shapes and a material code per face to `TrackMesh`; `TracksideVehicles` holds the vehicles, `TracksideModels` the rest. `trackside_preview.tscn` takes a picture of every model.
2. **Cars:** three kinds (hatchback, saloon, tall estate) from one table of body sections each, with wheel arches, lamps, plates, clear windows, seats and a steering wheel. Vans, race lorries, campers and tents likewise.
3. **People:** one mesh each for sitting, standing and waving. The shader picks trousers, skin and hair per copy. Before, a person's face was tinted by the shirt's colour, and a car's lamps and glass by its paint.
4. **Two levels of detail**, switched per 50 m square: the detailed model near (70 to 130 m from the square's middle), a plain one beyond it without a shadow.
5. **Also new:** aeroplanes, airliner, wind turbine, sheep, bales, pit wall stands with timing screens, tyres on rims, tool chests, fuel drum, marshal posts and marshals, and Vale's containers, skips, drums and bins. The solid shapes the car hits are unchanged. Buildings, barriers and the Caterham were looked at and left as they are.

## ADR-094 Rally seasons (2026-12-28)
The rally column of the career: Club (clubman car, Vale's stages), National (rally car, forest gravel) and British (turbo on gravel, tarmac rally car on tarmac).
1. **A round is a rally** of three or four stages. The lowest total wins; 10 s for each time the car is put back. Times count to a tenth. A cut run does not count and is driven again. The first finished run of a stage stands, and a rally can be left and gone on with later.
2. **Points:** 25, 18, 15, 12, 10, 8, 6, 4, 2, 1, as the 2026 British Rally Championship (Wikipedia; a RESEARCH_REGISTER entry is proposed)..
3. **Rivals are times, not cars.** `config/race/rally_times.json` holds what the computer needs for each stage in each car on a dry, damp and wet road; `rally` in `series.json` turns that into times per rival (level, spread, luck, all ASSUMED). Changing weather takes the middle of dry and wet.
4. **How the computer drives from A to B:** `OpenRoad` closes the road with an imaginary way back, so `RaceLine`, `RaceDriver` and `FastLap` work as they are. New in `FastLap.Run`: how far past the edge the car may go (2.5 m on a stage), and being put back for 10 s, so that one mistake does not end a try. Laps and sprints are unchanged.
5. **Run `godot/scripts/dev/make_rally_times.gd` again** when the driving, a rally car or a stage changes.
6. **Class:** a car fits a round when its base and engine are those of the round's car. Tyres, suspension and settings are free.

## ADR-097 Street racing in the career (2026-12-28)
Owner: "a street racing series as well", on Tokyo, Monaco and London street tracks (built separately).
1. **A fifth division, three seasons:** London street nights (London), Two cities cup (London, Monaco), World street tour (all three). The rule for moving up and the points are the same as in the other divisions. No traffic, police or money: the streets are closed.
2. **Each round has its own time of day** (`times` in `series.json`), mostly night. It replaces the player's choice for that race and time stands still. Weather stays the player's choice.
3. **Races are set by distance** (`race_km`), so the laps follow from the length of each track.
4. **A season is hidden until all its circuits are in the game** (`RaceSeries.all`); the career card then shows its plan. The ids are `st_london`, `st_monaco` and `st_tokyo`.
5. **Cars** (changed 2026-12-29, when the new cars arrived): street Peugeot 205 GTI in London, street Silvia S15 in the Two cities cup, Lancer Evo VI against Evos and Mustangs on the World street tour. Before that all three used road MX-5s. The build "Street racer, turbo" stays in the garage.

## ADR-092 The Art of Rally look (2026-12-28)
Owner: "if we could go for an Art of Rally type look, that would be good", with cars more realistic than in that game and no full black windows. The rules are in `docs/STYLE_GUIDE.md`. This replaces "something like base game Assetto Corsa, but low poly" as the target look.
1. **Light:** a warmer sun at 33 degrees instead of 45, cool blue shade, haze in the colour of the horizon, a teal sky with a few flat clouds.
2. **Colour:** a 1D colour grade (cool darks, warm lights), warmer and lighter greens, about one round tree or birch in ten in gold or copper (the crown only: `foliage.gdshader` leaves bark alone). The colour comes from the tree's place, so no trunk moved.
3. **Cost:** no new passes, textures or render targets. The sky needs 5 noise calls per pixel instead of 10, the ground one fewer. The lower sun puts more in the shadow maps: 2.5 to 4 % more triangles and 2 to 10 % more objects at three places in Vale. Timed on the owner's GTX 1060 at 2560x1440 (Vale, fresh starts, two runs each): 91 and 87 fps against 89 and 84 before, which is equal within the 4 fps between identical runs.
4. **Not covered:** with time passing, the sun follows the real height for the hour, so 13:00 is higher than the still "Day" picture. The workshop behind the menus keeps its own light.

## ADR-091 Less graphics memory and fewer shadow triangles (2026-12-28)
Owner's order: "start optimizing the game". Their speed test on a GTX 1060 3GB at 2560x1440 gave 23 fps.
1. **Measured on that PC, fresh start, same settings: 88 fps** (11.0 ms on the graphics card: opaque 4.7, shadows 1.6, glow 1.2, depth 1.0, SSAO 0.9, tonemap 0.8, sky 0.6). The settings do not explain 23 fps; see KL-095.
2. **Reflection atlas:** `reflection_count` 64 -> 2. The main menu's workshop has one reflection probe. The engine reserved room for 64, about 460 MB, and kept it for as long as the game ran. Each view has its own atlas, so 2 is enough; **raise it before adding a third probe to one view**.
3. **No shadows from what lies flat on the ground:** roads, paint, kerbs, verges and the car park on Vale, the road strips on the circuits.
4. **The ground of a circuit is built in squares** of 64 cells, so parts behind the camera and out of reach of the shadows are skipped.
5. The picture is unchanged: Brands Hatch and the main menu are identical pixel for pixel, and 0.07 % of the pixels differ visibly on Vale.
6. Tools: `--speed-costs[=quick]` (what each part of the picture costs), `--race --race-perf` (what a race costs), `--soak=` (memory over many maps).

| Counted | Before | After |
|---|---|---|
| Video memory in the menu, 320x180 | 577 MB | 112 MB |
| Triangles, Vale car park | 2.84 M | 2.13 M |
| Triangles, Vale woodland | 3.05 M | 2.08 M |
| Triangles, 12-car race at Brands Hatch | 3.01 M | 2.43 M |

7. **Timed on the GTX 1060 at 2560x1440** (full speed tests; the new build also holds the other 0.2.0 work, such as more nature):

| | Before (0d197b1, 2 runs) | After (7db0047, 2 runs) |
|---|---|---|
| Average fps | 81.8 and 88.1 | 85.0 and 84.1 |
| 1 % low fps | 47.8 and 57.8 | 72.4 and 69.7 |
| Game's video memory | 1549 MB | 1204 MB |

So the average is unchanged within the spread, and the slow moments are better. A 12-minute session of races ended at 85 fps.

## ADR-080 Career: tiers and the circuit racing division (2026-12-28)
Owner's order: a championship progression with rally, drifting, hill climb and circuit racing as divisions; "let's just make it all free for now, and you only unlock the next championship if you get top three". Numbers 076 to 079 are left for work under way elsewhere.
1. **Four divisions, three tiers each** (Club, National, British) in `config/race/career.json`. Only circuit racing has seasons; the others show what is planned and a way to practise. Tiers name seasons in `series.json`, so a new season needs no code.
2. **A top-three season opens the next tier** for good. Club is always open. A worse season later takes nothing away. All parts and cars stay free, and there is no money.
3. **British titles:** a division's highest tier won. All four make the all-rounder; one can be won so far.
4. **Best results** are in `user://career.json`, written when a season ends, because starting a new season clears the points. Seasons started or finished before this change stay open and count.
5. **The career replaces "Race series" in the main menu.** Free races, stages and drifting are unchanged. The season for road cars now has easy rivals (it was medium), as it is a first tier.
6. After a race "Back to the career" now opens the season. Before, the main menu opened on top of it.
Tiers and the top three are game rules, not a real championship's.

## ADR-081 Debug menu (2026-12-28)
The owner asked for a way to check things without playing up to them.
1. **Where:** main menu and pause menu, by pad, keyboard or mouse. On by default while the game is an alpha; Settings > Gameplay turns it off.
2. **What:** any track, mode, car, weather and time; every flag, penalty, breakdown and pit stop; skip laps (the computer drives); finish in a chosen place; any round or final place of a championship.
3. **Real code, not pictures of it:** penalties go through the stewards' own counting, a season is filled in with `RaceSeries.add_result`, laps are skipped by running the race. Only the flags are shown without a cause; "Car ahead breaks down" gives the real yellow.
4. **Nothing real is lost:** a changed drive is not saved in the records, a debug car is not saved, and championship progress is copied first and can be put back.
5. **To add a check:** a button in `debug_menu.gd` and what it does in `DebugTools` or `DebugCareer`. Self-test part `debug`.

**Found with it:** the road MX-5's file has no outside length and width. Races with that car failed, and it drove through walls. It now takes the Cup car's (KL-096).

## ADR-084 British hill climbs and rally stages on real roads (2026-12-28)
Owner: "Start out by building more rally tracks and hill climb tracks that are in the UK."
1. **Eleven courses.** Hill climbs: Shelsley Walsh, Craigantlet, Cairncastle, Rest and Be Thankful, Goodwood. Rally stages: Great Orme and Mishnish Lochs (tarmac), Myherin, Sweet Lamb, Grizedale and Kielder (gravel). 46 km in all.
2. **What is real:** the line of the road, the hills, woods, walls, buildings and water (OpenStreetMap through Overture Maps; Terrain Tiles heights). The hill climbs and Great Orme have the published length. **What is ours:** the exact start (and so the finish), road widths, no camber, what stands along the edge, and the route of the four forest stages, which are not past stages. Each course says so in `basis` in its json.
3. **Heights.** The map's heights beside a cliff or a cutting are not the road's. The road is smoothed and never steeper than 1 in 6.24, the published steepest part of Shelsley (ASSUMED for the others). Shelsley then climbs 99 m (published 100 m) and Rest and Be Thankful 118 m (published "over 400 ft", 122 m).
4. **Roads from A to B.** `RoadSurface` reads `"closed": false`: natural splines, no wrap, straight on past the ends. Closed roads are calculated as before.
5. **A solid edge all the way.** The physics keeps the road's height beside the road, so there is a level verge and then a bank, wall, hedge or straw bales, one kind for each course (`stage_dressing.gd`). Side roads are closed with red and white blocks.
6. **Same rules as Vale's stages** (ADR-051): countdown, pace notes, two splits, ghost, 10 s for being put back. The menu entry is now "Rally and hill climb".
7. **Cheap to draw.** The land is drawn in squares and throws no shadow on the stages, and woods thin out with distance. Myherin and Kielder went from 4.4 to about 1.1 to 1.2 million primitives.
8. **Found on the way:** cars built on the road MX-5 (road car, drift starter, three rally cars) went through every barrier, tree and building, because the road car's data has no outside size and the contact switched itself off. They now use the Cup car's size, the same ND body (ASSUMED).

Files: `tools/track/uk_stage_source.py` (map extract), `tools/track/build_uk_stages.py`, `godot/scripts/track/uk_stages.gd`, `stage_dressing.gd`, `stage_scenery.gd`. Test: `--selftest --part=stages`.

## ADR-085 Brooklands and curved bankings (2026-12-28)
Owner: "add that then as only the one only oval racetrack"; "for now we'll just use MX5s". So there is no oval racing type and no historic class: Brooklands is a 14th circuit in the same list, with time trials, races and pit stops like the others.
1. **Shape.** The Outer Circuit as it was before 1939, from published dimensions (RR-270): 2 miles 1,350 yards, 100 ft wide, Members' Banking 1,000 ft inner radius and 28 ft 8 in high, Byfleet Banking 1,500 ft and about 21 ft. `tools/track/trace_brooklands.py` lays that shape over the bankings that still show in open height data, which gives the straights and ground levels the sources do not (best fit misses the ridges by 1.7 and 2.2 m, RMS). `tools/track/build_brooklands.py` makes the files.
2. **Curved cross-section.** The road file may have a column `bowl_m`: how far the high edge rises above the low one (+ = left edge high), along a parabola that starts level. Any speed up to the lip's then has a height on the banking where the car needs no steering. A file without the column runs through the same maths as before.
3. **Check.** The speeds that need no side force come out within 0.3 mph of the table the track was designed to (97, 120, 144 and 93, 120, 146 mph).
4. **Computer drivers** know the slope under each lane when they plan speeds, brake and steer. Their laps on Brands Hatch, Cadwell, Knockhill and Silverstone are the same to 0.01 s as before.
5. **Look.** Bare concrete in bays with tar joints and the dotted 50 ft line; no kerbs. The Finishing Straight and Members' Bridge are drawn; the Finishing Straight is not part of the lap.
What is guessed is listed in KL-099.

## ADR-090 Six motorsport events (2026-12-28)
Owner's order: autotest, sprints, rallycross, time attack, endurance ("add all of them"), then drag racing; no oval racing. (076 to 089 were left free for work going on at the same time.)

1. **One list, one result.** Events are rows in `config/events/events.json`; adding one needs no code. `MotorEvents.start(id, extra)` starts one and `Game.event_finished(result)` gives the table back, in the same form for every type, so a career can use them. Results are kept in `user://event_results.json`, per weather and kind of car.
2. **Time attack** (13 circuits, out lap and three laps) and **sprint** (6 circuits on old airfields, cut open, standing start, two runs). The others' times come from the computer's own lap or run in the player's car (ADR-069) times a factor per level. ASSUMED factors.
3. **Autotest** (3 courses on Vale's round pad): gates in order, 5 s per cone, 5 s for rolling past the line. The penalties are those of two British club regulations (Oxford Motor Club 2026, Autotest Drivers Club 2026). The others' times start from a scripted driver's time in each kind of car, measured with the self-test.
4. **Drag racing** (quarter and eighth of a mile on Vale's Long Mile): eight drivers, three rounds, amber lights half a second apart. The rival is a real car on the same physics; its run is driven once while loading, which also decides the pairs the player does not see.
5. **Endurance** (12 min, 25 min, 1 hour) is `RaceField` over time: the count of laps is estimated again at each crossing of the leader, and the race ends at the leader's first crossing with the time up. The event sets fuel use and tyre wear (2 to 6 times real) so that stops are needed in a short race. A game rule.
6. **Rallycross** (2 circuits of our own, 0.9 and 1.1 km, 42 and 45 % dirt, `tools/track/build_rallycross.py`): six cars, 5 or 10 laps. The computer driver reads the ground under its line and its tyres' loose-ground factors, plans the lap for that grip and lets the tyres slide further there (`RaceDriver.ReadGround`). On a circuit sealed all round nothing changes; a test checks it.

## ADR-115 Street circuits (2026-12-28)
Owner: a Tokyo Wangan, a Monaco Grand Prix circuit "and then also create a cool London type racetrack". London first.
1. **One tool, one list.** `tools/track/build_street_circuits.py` lays a lap over real streets (OpenStreetMap through Overture Maps, extract by `street_source.py`) and writes the same files as the British circuits. Ids are `st_<city>`, listed in `track/geometry/st_circuits.json`; `UkCircuits.ids()` returns them after the British ones, so time trial, race and drift work without more code. No pit lanes.
2. **London (3.9 km, anticlockwise)** is our own lap: the streets are real, the choice of streets is ours. **What is real:** street lines, building outlines, river, parks, trees. **What is ours (ASSUMED):** road width (11 m), walls, kerbs, lamps, corner shapes, building looks, and heights by the river, which the height map gets wrong. Buildings without a height on the map get a guessed one.
   **Monaco (3.2 km, clockwise)** follows the streets the Grand Prix uses, as the map has them today: 3,230 m against 3,337 m published. Road width (10 m) is ASSUMED and **the heights are ESTIMATED by hand**: the public height map is too coarse for a cliff town. The temporary parts of the real circuit are not on the map, so the harbour part is approximate. Corner names are plain words of our own.
   **Tokyo (11.0 km, clockwise)** drives both carriageways of the bayside expressway, joined into a lap by two turns of our own. The road line, water and buildings are map data. Three lanes (12.6 m), the ramps' slopes and the depth of the tunnels are ASSUMED; both long tunnels (1.3 km each) are under the harbour, where the road has one. The harbour bridge and the red tower stand nearer the road than the real ones, so that they can be seen. Signs carry no real place names.
3. **Landmarks are kinds of building** (a clock tower, a wheel, a column, a gate), simple models of our own without names. Nothing refers to an event, a team or a sponsor.
4. **Walls close to the road.** Beyond 1.8 m of pavement stands a solid wall all the way round, so a mistake costs. The computer's lap keeps clear of it.
5. **Built for speed** (`performance-rules.md`): only buildings that can be seen from the road (588 of 1,572 in London) and only their visible walls; windows and shops are drawn by a shader without textures; everything in pieces of 180 to 240 m; lamps, trees, people and vehicles as copies. London alone: at most 0.74 M triangles, 219 MB at the test window size.
6. **Night.** Windows, shops, lamp heads and clock faces follow the global value `night`; the nearest lamps become real lights through `LampPoints`.

Files: `city_dressing.gd`, `city_works.gd`, `city_scenery.gd`, `CityBuildings.cs`, `city_*.gdshader`. Test: `--selftest --part=street` or `street:london`.

## ADR-086 Race starts and driving in a pack (2026-12-28)
Owner: "they always take the driving line [at the start] as that's incorrect, as you would normally go straight ahead at the start. So fix that for lap one of the race", "and overall improve AI". Code: `sim/Race/RaceDriver.cs`.
1. **Straight ahead off the grid.** From a grid (also after a red flag) a driver keeps its own distance from the middle of the road until the turn-in to the first corner that a car from a standstill has to slow for. It leaves that way only to pass a car it catches by more than 2.5 m/s, or to make room. Then it moves over to the racing line, if there is room.
2. **Reaction:** each driver leaves 0.18 to 0.35 s after the lights, from the race's seed. ASSUMED.
3. **Side by side:** a driver plans its speed for the strip of road it really has, not for the racing line, and leaves a car on its outside the width it needs before the edge.
4. **Moving across the road** starts and ends gently (5 m/s2), and more slowly while the racing line crosses the road the same way. A driver carried more than 2 m off its way goes on from there instead of cutting back.
5. **Moving in behind another car:** it brakes when its path will meet the car, not when the two already overlap. It pulls out to pass only when it is close and faster at the place where the other car is, not because everybody bunches up under braking.
6. **Tow:** in another car's tow a driver may go faster on a straight than its own plan, as far as the brakes allow.
7. **Measured** (Cup cars, pace 0.88, 12 cars, 8 circuits, 3 seeds, first 60 s): contacts 117 before, 34 after; harder than 2.5 m/s 74 and 16; time off the road 23 s and 4.5 s. No extra grip or power for anybody. The numbers in the code are ASSUMED, chosen with these races.
8. **A pass begins** on a straight or under braking, not in a bend, where leaving the line only loses time. Passing on a clear lap is still weak: KL-103.

## ADR-121 On foot in the garage (2026-12-29)
Owner: look around the garage; leaving the car to walk (ADR-120).
1. **The same `Walker` as in the drive scene**, started with the left stick's click or from a car's menu. `GarageScreen` reads the buttons (A sits inside, X opens the car's menu, Y changes the view, B stops), and comes back to walking after the menu, a move or sitting inside.
2. **`GarageFloor` stops the walker** at walls, furniture and cars, with the footprints `GaragePlan` already has. Through a gap narrower than a person there is no way.
3. **Cost:** the lamps' shadows are drawn again whenever something in their light moves, which would be every frame here. So the driver throws none (`DriverFigure.shadows`) and gets a soft spot on the floor.

## ADR-099 The player's own designs on the car (2026-12-29)
Owner: a livery editor with colours, decals and numbers, opened from the garage.
1. **A design is a list of up to 16 pieces** (`CarDesign`): a shape, stripe, text or number with place, size, turn and colour, in metres in the car's own frame. It is saved with the car's colours as `design`, so older saves simply have none.
2. **`livery.gdshader` draws the pieces on the paint**, so there is no picture per car and no extra draw call. Texts of all cars share one small picture (`DecalText`). A car without a design skips the work. Any body painted with that shader can wear a design.
3. While a car wears a design, its factory names and numbers are hidden. The Seven's cycle wings carry none.
4. The shapes and the suggested names are our own; the repository is public.
Not measured: the cost on the owner's graphics card (KL-105).

## ADR-096 Upgrades in steps (2026-12-28)
Owner: "a garage where you tune and upgrade your cars"; everything is free for now. `UpgradeScreen` sets one area of the car at a time to a step from `config/garage/upgrades.json`, or every area to Street (first step) or Track (last step). A step only names existing parts, so no figure is new and all checks stay with `GarageBridge`. "Parts and paint" still offers every single part, "Setup" the fine adjustment. A race car leaves the Cup rules while an upgrade is on it and returns to them without. A new kind of car gets the page once it has lines in that file (since 2027-01-01 also the cars of ADR-150, except the 911 GT3 Cup, which has nothing to upgrade). Not included: brakes and wings change the calculated figures only as far as the parts' data do.

## ADR-095 The player's garage (2026-12-28)
Owner: "could we get a garage editor so we can place cars that we make in there? And look around."
1. **A scene of its own** (`godot/scenes/garage/`): `GarageHall` (room), `GarageRoom` (cars and camera), `GaragePlan` (what fits on the floor), with `GarageScreen` for the buttons. Opened with `Game.open_my_garage()`.
2. **Each car owns its parts and colours** (`MyGarage`, `user://my_garage.json`), so two of one model can differ. "Parts and paint" and "Setup" still work on the car in use, so a car becomes that first, and what was changed comes back to it.
3. **New cars need nothing here.** The list to add from is `CarPicker`; the floor space comes from `Mx5Car.body_shape()`.
4. **Cost:** 12 cars at most, as in a race. The room is one mesh per material; two lamps cast shadows, which are drawn again only when a car moves; the room is not drawn behind a full page. Measured with 8 cars at 1600x900 without a graphics card: 330 to 990 draw calls, 157 MB of graphics memory. Frame rate on the owner's PC: not measured (KL-105).
5. **Everything is free** (owner, 2026-12-28): no money.

## ADR-093 Menus with cards, a setup page and new driving displays (2026-12-28)
Owner: "You use the images I sent to improve the UI", with six screenshots of a well-known racing simulator. Only layout ideas were taken: no name, logo, artwork or track logo of that game, and nothing that belongs to online play or buying. Colours stay ours (`STYLE_GUIDE.md`).
1. **One frame.** `MenuScreen.page(here, width)` puts the side menu (`SideNav`) on every page. Pages after or during a drive use plain `Ui.screen`.
2. **One page per way of driving.** `SessionScreen(mode)` replaces `race_setup.gd`, `drift_setup.gd` and `map_select.gd`: cards (`PickTile`) for car, place and weather open a picker and come back. `Session` holds the list of places and what was chosen last; `Session.choose(mode, id)` and `Session.start(mode)` start a drive from code.
3. **Setup has its own page** (`SetupScreen`), opened from the menu, a pause or the pits. Values, limits and rules still come from `GarageBridge` alone. The explanations in `setup_help.gd` say what vehicle dynamics predicts, not what was measured in this game (KL-102).
4. **Pictures cost no graphics memory while driving.** Icons are small SVG lines made when needed. Car pictures are drawn once by one hidden view; skies and track shapes are drawn as lines.
5. **Driving displays.** One strip at the bottom: shift lights, pedal lines over 5 s (30 samples a second, on the simulation clock), pedal bars, and a round dial that is drawn again only when it has moved visibly. The HUD switches in Settings work as before.
6. **Font:** Barlow (SIL Open Font License), so every PC shows the same.

## ADR-110 Midnight Docks, a dark drift circuit (2026-12-28)
Owner: "could we get a late night dark drift map as well?" The place and layout are Claude's choice.
1. **Place.** An invented container dockyard: a flat closed loop, 1.25 km long and 14 m wide, with bends of 25 to 60 m radius that swap sides, so that drifts can be linked. Barriers 4.5 m outside the road, tarmac all the way to them. All sizes ASSUMED. Made by `tools/track/build_drift_docks.py`, drawn by `godot/scripts/track/dock_dressing.gd`.
2. **Dark by data.** `"night": "dark"` in a track's json always gives a late night there, whatever time the player picked: 30 % of the ordinary night's ambient light, 22 % of its moon, 42 % of its sky and haze (chosen by eye). `"lamp_colour"` colours its lamps. Any road can use both.
3. **Clipping points.** `"clips"` in the json: within 9 m of the inside edge there, points are worth 1.5 times, as close to the cones on Vale's pad. Striped boxes and lit posts mark them.
4. **Cheap to draw** for the owner's GTX 1060 3GB: no shadows at all, lamps as shadowless spot lights that fade out by 115 m (at most 14 masts at once, all round the car) with a pool of light painted on the ground beyond that, 2,754 containers as MultiMeshes in 50 m squares with a plain box beyond 70 m, no trees or grass, no new textures or screen effects. Windows, ship and crane lamps, reflectors and the town across the water are colours, not lights. Heaviest place by the budget tool: 0.15 million triangles, 191 draw calls, 199 MB graphics memory at 320x180.
5. **Places of our own** are found by the start of their id (`UkCircuits.OWN`): `rx_` rallycross, `dr_` drift.

Test: `--selftest --part=docks`. Limits: KL-110.

## ADR-098 FPV drone, replay and photo mode (2026-12-28)
Owner: "I want to start making FPV drones in the game. So then I can do cool drift shots with them"; later yes to "a photo mode to go with the drone".
1. **Fly round a replay.** Nobody can drive and fly at once, so the drone films a recording. There was none ("Replay" was a live trackside camera), so `ReplayTape` keeps the last 300 s in memory at 60 moments a second: pose, wheels, what the tyres throw up, tyre marks and sound, and the poses of the other cars in a race. It only reads the physics.
2. **The drive waits.** `DriveScene.replay` is not null while the drone or photo mode is on: no physics tick, no driving command, HUD hidden. Leaving goes back to the pause menu and the same moment.
3. **Two ways to fly** (`DroneFlight`). Real FPV: the sticks set turning rates (Betaflight's "Actual" rates formula), thrust along the drone's own axis, drag. Easy: the sticks set speeds, and locked on the car it travels along and aims by itself. The middle of the throttle stick is hover thrust, because a pad's stick springs back.
4. **All drone figures are ASSUMED**, chosen for a pad and for filming. The drone is a camera; it does not touch the car's physics.
5. **Cheap to draw.** The drone adds no models. Background blur and photo looks are on in photo mode only.
6. **A sixth camera, "Drone",** follows the way the car goes, not its nose, so a slide is seen from its side.

Files: `godot/scripts/replay/ReplayTape.cs`, `godot/cameras/drone_flight.gd`, `drone_chase_camera.gd`, `godot/scenes/drive/drone_replay.gd`, `godot/ui/drone_panel.gd`. Test: `--selftest --part=replay` (`--drone-shots=FOLDER` saves pictures).

## ADR-120 The driver, and getting out to walk (2026-12-29)
Owner: "could we get an option to leave the car and walk around? So create a full first and third person option", and "you should also be able to see the character when driving, so arms when you're in first person view, touching the steering wheel, and all the animations for that".
1. **One person everywhere.** `DriverMesh` makes one weighted mesh in code (about 5,500 triangles, one draw for the body, one for the head or helmet; no files, no real person or maker). `DriverFigure` draws it from a `DriverPose`: where body, hands and feet are. Elbows and knees are worked out from that, so walking, driving and climbing can be mixed freely.
2. **At the wheel** (`DriverSeated`): hands at a quarter to three go round with the rim for 95 degrees, then take a new hold one at a time. A hand goes to the gear lever and the handbrake; in the race car the fingers pull the paddles. Feet follow the pedals. A car says where things are in `driver_fit()` (Mx5Car). Display only: nothing here reaches the physics.
3. **On foot** (`Walker`): 1.6 m/s, or 4.8 m/s running. Not through walls, trees or cars, nor up banks steeper than 49 degrees. It knows nothing about driving, so the garage can use it too. `OnFoot` is the part that knows the car.
4. **Where:** free drive, time trials and drift mode, with the car standing still. Not in races, rally stages and events, where the clock or other cars go on. The car stays braked where it was left, and any restart, reset or teleport brings the driver back.
5. **Buttons:** left stick click or F gets out; the click does nothing while the car moves. On foot: A in, Y view, right trigger run, View straight back to the car. Saved controls get the new button if it is free.
6. **Over the door** in open cars. With a roof or a cage the picture fades instead, because the doors are part of the body and do not open.

## ADR-130 Touge: a mountain pass and one-on-one battles (2026-12-29)
Owner: "Could we also add some Toge?" The road and the rules below are the director's choice.
1. **Road.** Part of the Omote-Rokko road (Hyogo prefectural road 16) above Kobe, from open map data with the tool of the British stages (`tools/track/build_touge.py`): downhill 3760 m and 324 m lower, uphill 3900 m and 340 m higher. Shape and hills come from map data; the width (7 m), the start and finish and everything beside the road are ASSUMED or our own (KL-130). It is a public road; the game is not connected with its owner.
2. **Battle.** Two runs against one rival, one with each car in front. The time between the cars at the finish counts, contact penalties included, with 10 s as the most for one run; the better total wins, and less than 0.05 s is a dead heat. Rivals, names and paint are invented (`config/race/touge.json`).
3. **One road model.** `sim/Race/OpenRoad` closes the road far away from the driven part, so the race code for circuits runs on it unchanged; `RaceEntry.Slot`, `FinishM` and `StopM` add the start order, the finish and stopping behind it.
4. **Pace.** The fastest rival drives at 0.86. At 0.90 and more the computer left the road by over 1.2 m, where the guard rail stands at 0.9 m (`TougeTests`).
5. **Also for drift and rally.** The same roads are places for a drift run and a run against the clock. Night is the dark setting of ADR-097.
6. **Cheap to draw** (ADR-100): rails, walls and lines are cut into pieces of 240 m, the city below is one mesh of lights, and there is one lamp with a real light at a hairpin. Heaviest place 0.5 M triangles and about 750 draw calls (`--budget`).

## ADR-100 Speed rules, and simple rivals at a distance (2026-12-29)
Owner: optimise the game further, and "remember to do this before while making any new tracks and cars".
1. **Rules with limits** for new tracks and cars: `docs/performance-rules.md`. `--circuit=NAME [--race] --budget` checks a map against them without a graphics card.
2. **Measured first.** At the start of a 12-car race at Brands Hatch in 0.2.1 the 11 rivals were 2.8 of 4.1 M triangles and 4,300 of 5,450 draw calls. The scenery was not the problem.
3. **Rivals further than 22 m** (at 65 degrees of view) are drawn as one mesh with at most four surfaces, made from the car's own parts when the race loads (`CarFar`). Paint and brake lights stay the car's own; clear glass, interior details and turning wheels are left out. The same mesh throws every rival's shadow, near and far. New car models get this without any work.
4. **Equal parts share one mesh** (`CarMeshKit.node`), with coarser versions that Godot picks by size on screen. Before, every wheel and every built part had a mesh of its own at full detail.
5. Result at the same place: 1.3 M triangles and 1,040 draw calls. Counted on a server; not yet timed on the owner's PC.
6. Barriers, fences and verges of the British circuits are cut into 240 m pieces, and from 200 m the barriers are a plain board without a shadow (added for the version after 0.2.4). Heaviest view at Brands Hatch with a race: 1.64 to 1.32 M triangles.
7. **The game watches for KL-101 itself** (`SlowWatch`): 20 s below 40 fps while driving writes an entry to `user://slowdowns.json`, with the whole graphics card's memory, clocks, temperature and throttle reasons from `nvidia-smi`, plus one good moment per run to compare with. The speed test's report has the same reading. Nothing leaves the PC. If the card's memory is full, the player is told.

## ADR-140 Track builder (2026-12-29)
Owner: "Can we also add a track builder?", with tracks that can be saved and put into the game, and "the track builder should mainly focus on just the actual track. And then you should do all the scenery."
1. **The player draws only the road:** 4 to 80 points, each with place, height, width and dirt or tarmac, plus one choice for the space beside the road. No scenery tools. The game places barriers, gravel traps, trees, hedges and a few buildings itself; a track chosen for the game gets scenery made by hand later.
2. **One small file per track.** `sim/Road/TrackPlan.cs` (no Godot) turns the points into the same road, terrain and scenery files the British circuits use, so driving, timing, rivals and flags need no new code. The result is kept in `user://track_cache` under a key made from the drawing and `TrackPlan.Version`: raise that number when the maker changes.
3. **Rules are checked while drawing** and shown on the map: 400 m to 8 km, 7 to 18 m wide, no climb over 18 %, no corner tighter than the width allows, no road through or too near another stretch. A broken drawing can be saved but not driven. The limits are ASSUMED, chosen for what the game can build and rivals can drive.
4. **Putting a track into the game:** "Save as a file" writes a `.mx5track` to Downloads. Copy it to `track/player/<name>.mx5track` in the repository; it then appears for everyone as `own_<name>`. There is no online sharing.
5. **A changed layout starts new lap records;** a new name does not.
6. **Cost to draw** is that of a British circuit: see `TEST_RESULTS.md`.

## ADR-105 Cutscenes: an opening and an intro for every map (2026-12-29)
Owner: "Could we do a entry cutscene?" and "Can we do a cutscene for each map?". How to use it: `docs/CUTSCENES.md`.
1. **Played live**, not as a video: `Cutscene` moves its own camera through a list of shots and gives the old camera back. Any pad, wheel, mouse or key press ends it, and that press does nothing else.
2. **Opening** (`Opening`) plays in the main menu's scene and ends on the menu's own picture. Its road is built one part per frame behind black (about 0.55 s of work, measured headless in the cloud), so the menu itself loads as before and a skip works at once. The road is freed afterwards.
3. **Map intro** (`MapIntro`): shots worked out from the road data, so a new map needs nothing. Hand-placed shots can be added in `track/geometry/intro_shots.json`. The physics, clocks and start lights stand still meanwhile. Not after a restart.
4. The car on the opening's road is moved along it for looks (`CarPuppet`); no physics is behind it.
5. The music is our own, made by `tools/audio/make_cutscene_music.py`.

## ADR-150 Cars for the other series (2026-12-29)
Owner: "adding cars for each spec series and adding everything for each series. Have a bit of range"; "make them realistic".
1. **Eight cars, nineteen ready-made builds:** Mini Cooper S, Peugeot 205 GTI, Ford Escort RS1800, Lancer Evolution VI, Nissan Silvia S15, Ford Mustang GT, Porsche 911 GT3 Cup, and a hill climb single-seater (body added 2027-01-01: `SingleBody`, a RangeBody with its own open-wheeled shape; its suspension tubes lean with each wheel's travel). Engine sounds: `EngineKind` in `CarSoundSynth` gives the Mustang a V8 that fires unevenly per bank, the 911 a flat six and the single-seater a racing V8; pitch is exact, loudness per cylinder and resonances are ASSUMED. Chosen so that front-, rear- and four-wheel drive, and front, mid and rear engines, are all there.
2. **One table makes the data.** `tools/cars/car_data.py` holds the figures with their sources; `python3 tools/cars/build_cars.py` writes `config/vehicle/cars/`, the garage parts and the builds. Change the table, not the output. The MX-5's own database is untouched.
3. **Physics added:** front- and four-wheel drive with a centre coupling, a second LSD at the front, downforce that grows with speed, and rear tyres of another size (`tyre_rear.*`, size only: the compound is the front's). The MX-5 and the Caterham give the same results as before, except where the tests are named in TEST_RESULTS.
4. **Published figures go in; behaviour is checked against others that did not.** 0 to 60 mph and top speed were compared with road tests, in wide bands (`CarRangeTests`). Grip is one estimated class per kind of tyre, not a fit per car.
5. **Smallest anti-roll bar:** 15 % of the springs' roll stiffness where no source gives one, so that the bar settings do something. ASSUMED.
6. **Idle control** may open the throttle to 35 % on these cars (15 % on the MX-5): with less the Mini's engine died away.
7. **One body builder** (`godot/assets/car/range/`): a table of sizes per car (`RangeShapes`) and shared code for panels, glass, lamps, cockpit and cage. Published length, width, height, wheelbase and track; the rest by eye. No makers' badges, logos or files; numbers and sponsors are made up. A new closed car needs a table entry only.
8. **Within the speed rules** (ADR-100): about 50,000 triangles and 60 surfaces close up, shared meshes, `CarFar` beyond 22 m, no new textures.
9. **Three championships** in the circuit division: Small saloon trophy (Minis), Hot hatch cup (205s), GT cup (911s). Game rules and venues, not a real series.

## ADR-160 Weather that changes within the race (2027-01-01)
Owner said yes to weather that changes mid-race. ADR-065 and ADR-067 already had the rain, grip, drying line and rivals' stops, but the first shower came after 70 to 240 s whatever the race, so a short one could stay dry, and the driver was told nothing in advance.
1. **Planned for the race.** `WeatherCycle.PlanFor` gets the expected race time (laps times the planned lap, or the time of a timed race). The first change falls at 20 to 45 % of it from dry, 6 to 18 % from wet. Above 20 minutes the later spells grow with the race. Rain in a race has at least 0.65 of full strength. All ASSUMED game rules. Outside races nothing changes.
2. **"Changing: surprise":** the seed picks a wet or dry start, and there is no forecast, only the clouds.
3. **Weather box** under the minimap, only with changing weather: sky, wetness of the racing line, the next change up to 4 minutes ahead, and "Pit for rain tyres" when `RaceField.WorthAStop` finds that a stop now would pay. That is the sum the computer drivers do (`PitStrategy.Decide`), every 4 s and not per frame.
4. No new drawing cost: the same rain, sky and road shader as before, plus one small panel.

## ADR-170 Ghost cars and leaderboards (2027-01-01)
Owner: yes to ghost cars with time trial leaderboards. Read as on this PC: no online service was asked for.
1. **One row per driver and car** on each course and weather (`Leaderboard`), from the lap log, plus the computer's laps (ADR-069). A lap now carries the driver's name; laps from before there were names belong to the first name given.
2. **One small file per ghost lap** (`GhostStore`, `user://time_trials_ghosts/<course>/`), so saving at the finish line costs the same however many there are. Each driver's best three laps per car are kept. The one best lap per car of earlier versions is brought in; its old file is left alone.
3. **Not the replay recorder** (ADR-098): that keeps the last five minutes of everything in memory, a ghost needs one lap's path on disk, 10 times a second.
4. **Cheap to draw** (ADR-100): a ghost is the car's simple shape (`CarFar`) as one mesh without a shadow, drawn twice (depth first, so that only its outside shows). Before, it was the full car, see-through. Shapes are made while the map loads.
5. **Race against** (setting `gameplay/against`): best in this car, fastest, three fastest, computer; or one lap picked on the leaderboard, until another choice or the game closes. The live time gap is to the first of them. Events keep the best lap in the car.
6. **Setup ids** are `<base>-<hash>`: `TimeTrial.car_of` now cuts the hash off, because the new cars' laps (ADR-150) were filed under the Cup car.

## ADR-180 Force feedback made like iRacing's (2027-01-01)
Owner: the force feels clunky, "it like snaps to one side", take iRacing as the example. Found on the owner's PC (log and settings of 2026-12-30, TMX): strength 1.2 of 20 N m with a 0.4 cap, and the command often at exactly +0.40 or -0.40.
1. **The sign was wrong.** SDL and DirectInput name the side a force comes FROM, so a positive level pushes the rim left; our code took it as right. The hands-on direction check planned in December was never recorded. `WheelHaptics` now turns the sign. Evidence: SDL's `SDL_haptic.h` and its Linux code (steering axis = 0x4000, "left"), and the soft lock in ikt32/GTAVManualTransmission. Not seen on the wheel itself yet, so:
2. **Direction check** in the settings: hands off, a growing push until the rim moves 6 degrees, then "invert" is set to match. Until it is done the force is halved.
3. **Even output.** The 240 ticks a second come in one bunch per drawn frame (KL-028). `FfbPlayout` queues them and a thread sends the force every 4 ms, about one frame late. That is the idea of iRacing's 360 Hz mode. The wheel angle, read once per frame, is shared out over the frame's ticks (`SteerSmoother`).
4. **Scale per car**, as iRacing's strength is: `SteeringTorque.PeakEstimate` says what the car's hardest cornering gives (Cup car 30 N m), strength 1 fills the wheel there. The Auto button replaces the estimate by what was driven (99.8 % of the time at speed, at least 60 s).
5. **Non-linear by default**, minimum force 4 %, lighter when parked: iRacing offers the same for belt and gear wheels. The shape of iRacing's own curve is not published; ours is by feel.
6. **Steadiness:** drag on the rim that grows with the square of road speed. With the right sign and no drag, a wheel let go at 25 m/s swings wider and wider (simulated wheel). A real column and servo have drag, the model has none (steering.md 3.4). It is added on the device side only; the car's physics is unchanged.
7. **No invented effects.** As in iRacing, everything else felt comes from the front tyres.
8. **Old settings are dropped** except on/off and the wheel's rotation: they were chosen against a force of the wrong sign.
All comfort values are ASSUMED. Sources: iRacing support article 31000133335, irFFB's wiki (60 and 360 Hz), driver61's guide.

## ADR-185 Track builder in 3D, with bridges (2027-01-01)
Owner: "So for the 3D track builder, we need to work on that. Seeing as it's only 2D. So we need to be able to see the map before loading in as a 3D model. We also need to be able to add bridge options for overhead racing."
1. **The model is the drawing.** `track_canvas.gd` works out where a point falls in the picture itself (`to_px`, `to_m`), for both views, so picking, moving and the pad work the same in 3D. `TrackModel` draws the picture with a matching camera, without textures, only when something changes. The road follows at once; the land comes from `TrackPlan.Preview` on a thread a quarter of a second after the last change.
2. **Bridges are found, not stored.** Where the road crosses itself with at least 5.5 m between the levels there is a bridge; otherwise the builder asks for one. "Make a bridge" only changes the heights of points (6.5 m, sloping over up to 140 m). Old track files still load. Limits, all ASSUMED: crossing at 30 degrees or more, 200 m of lap between the two levels, not near the start, 75 m between bridges.
3. **Two levels in the game:** the road under a car is searched near its last place along the lap, so cars keep to their level. On tracks with bridges, searches from nothing also weigh the height, barriers only work on their own level (`ObstacleField.AddBarrier`), a reset never lands on or under a bridge, and the bodywork touches the ground its wheels are on. Tracks without bridges use the old code.
4. **The look of the bridge is only a look.** It does not change lap records.

## ADR-190 The game offers its own updates (2027-01-01)
Owner: "allow updates ... it should update directly from GitHub. The newest version."
1. **The launcher still does the updating** (ADR-072): a running program cannot replace itself, and the safe download is already there. The game looks once per start for a newer published version and shows it in the main menu. "Update" starts the launcher and closes the game.
2. **No launcher on the PC:** the game fetches it (0.2 MB) to the folder where the launcher keeps itself, and only keeps it if it matches the checksum GitHub gives.
3. **Nothing by itself:** nothing is downloaded until the player presses Update. Settings > Gameplay turns the look-up off. It sends nothing about the player.
4. Same rules for "newest" as the launcher's `ReleaseFeed.cs` and `GameVersion.cs`; `updates.gd` repeats them because the game cannot load the launcher's code. Tested in `test_pad_menus.gd`.

## ADR-260 Sliders for the computer drivers, skill numbers and adaptive AI (2027-01-01)
Owner: "AI sliders for more aggression, patience, clean racing, adaptive and adaptive AI. So you know how good they are, like iRacing has."
1. **Three sliders, 0 to 100** (`DriverStyle`), for every race including the career. Aggression: passes on a smaller advantage and under braking, follows closer, covers the inside once per straight. Patience: 3 to 75 s behind a car before it pushes. Clean racing: room beside and behind, giving way, letting a leader by under a blue flag. Each name adds up to 15 points of its own either way, the same every time. No slider changes the car or its grip.
2. **One skill number for everybody** (`Skill`): a driver's pace (share of the tyres' grip it uses), stretched to 0..100. Easy is 27, Medium 54, Hard 76, Expert 92. Shown in the race order and the result.
3. **The player is measured** (`PaceMeter`) against what computer drivers of ten paces plan for the same car, stretch by stretch. Stretches with a mistake, contact or yellow flag do not count; one behind another car counts only when it was quicker than expected. A race needs 8 stretches to change the player's own number (`user://driver_skill.json`).
4. **"Match my pace":** rivals start at the player's number and move to the measured pace, at most 0.015 at a time, one driver each half second. The challenge (low, medium, high, as iRacing offers) shifts them by -0.035, 0 or +0.02. The field keeps its order of talent. Not in the career (a season has its level) or touge (the rival has one).
5. **Measured** (`tools/race_bench`, 12 Cup cars, 8 circuits, 90 s each; aggression/patience/clean):

| Sliders | Passes | Contacts | Harder than 2.5 m/s |
|---|---|---|---|
| 50/50/50 | 51 | 15 | 4 |
| 20/80/90 Gentle | 28 | 9 | 7 |
| 85/30/75 Hard but fair | 75 | 16.5 | 14 |
| 100/0/10 No mercy | 86 | 35 | 10 |

One race per circuit, so small differences mean nothing. A computer driver's own pace was measured to within 0.03. All sizes in the code are ASSUMED.

## ADR-230 Heat in the ground (2027-01-01)
Owner: "add heat to the ground and how that affects tires". Until now the road was as warm as the air, all day.
1. **Energy balance, not a table** (`RoadHeat`, PHYSICS_MODEL §11): sun, cloud, sky, wind, drying, rain and a lower layer, for level asphalt in the sun and in the shade. Nothing was tuned to fit: checked against the one measured race day found (RR-323) it gave 43 to 46 °C in the sun, measured 38 to 44 °C, with the cloud of that day unknown.
2. **A place lies between sun and shade** by what stands between it and the sun (`ShadeMap`: trees, buildings, tunnel roofs) and by its slope. Other surfaces are a share of asphalt's warmth above the air, ASSUMED.
3. **It acts through the existing tyre model only** (§7.17): the road term of the tread's heat balance uses the ground's temperature, the air terms the hour's. No extra grip factor for a hot road. Without `Heat` the old results are bit-identical.
4. **With the clock standing still the road keeps its temperature** until the weather changes, so that laps can be compared. With passing time it follows the sun.
5. **"Warmth"** moves the day's air by -10, 0 or +12 K. ASSUMED game choice. Lap records are not kept apart by it, nor by the time of day, as with the tyre temperature setting.
6. **Left out because it is small:** heat the cars put into the road, worked out at well under 1 K per pass of a rolling tyre.

## ADR-240 Crash physics (2027-01-01)
Owner: "Start making crash physics." Until now a car was a rigid box that stopped at a wall unharmed.
1. **Own small model, not soft bodies.** Twelve pieces of the outline (three per side of the car) each have a depth. The force per metre of width is A + B · depth, the usual model of accident reconstruction; A and B are the class average for cars of about 1.1 t (RR-310). A crash from 15 m/s takes about 0.1 s and 0.5 m, so its deceleration is of a real size instead of one blow. Parting speed is 2.2 m/s (RR-311).
2. **In `sim/`, without Godot** (`Crash/`): `CrashContact` finds the contact on the crumpled outline, pushes in three dimensions at 0.42 m above the ground, and works for walls, trees and cars. `Vehicle.Damage` null = every result bit-identical to before. The garage, rivals, self-tests and physics tests that do not ask for it run without.
3. **What it does to the car:** a bent wheel points elsewhere, grips less and drags; a broken radiator runs dry in a minute or more and the engine loses power; a crushed nose costs air drag and front downforce. "Normal" gives half of that, "full" all of it with an engine that can break, "only looks" none. Setting `gameplay/damage`, standard "normal".
4. **Rolling over:** twenty points on sides, bonnet, boot and roof meet the ground, tested only beyond 40 degrees of lean.
5. **Dents** (`CarDents`) move the points of the car's own meshes to the depths of the physics. The meshes are read once while loading; after a crash the new points are worked out on another thread and handed to the graphics card, as a copy that belongs to that car. An undamaged car costs nothing and shares its meshes as before. The simple far-away car (ADR-100) and its shadow are bent too.
6. **Repairs:** a pit stop (4 s and 10 s per metre of dents, at most 30), every fresh start, and a reset in free drive. A reset in a race, event or stage only bends it back by 40 %. Rivals stop when a wheel or the engine needs it.
7. **Bits** are one MultiMesh of at most 120, taken away after 20 s. Steam uses the puffs of `WheelEffects`.
The side and tail strength, depth limits and all effects on driving are ASSUMED (`config/sim/crash.json`).

## ADR-250 Cars that feel better to drive (2027-01-01)
Owner: "focus on improving the general physics and the feel of the car, as a general improvement". No single complaint, so all eleven cars were measured with the same scripted runs (slow ramp of steering at 25 m/s, step steer, lift, brake and full throttle near the limit, a row of 40 mm kerbs at 30 m/s) and the worst results were fixed.
1. **Cup car: the published Penske damper curve is standard** (`suspension.damper_curve_on`, was an option). The straight-line damper was known to be 3 to 6 times too stiff over kerbs. Over the kerbs: left front off the ground 387 -> 100 ms of 470, highest wheel load 31.4 -> 10.1 kN, highest vertical acceleration 4.7 -> 0.7 g. "Straight-line damper" stays as a choice.
2. **Cup car: the Cup guide's toe is standard** (`suspension.toe_front` -1.5 mm, `toe_rear` +1 mm, RR-116; was zero). Yaw rate reaches 90 % of its final value in 267 ms instead of 296.
3. **Digressive dampers for the Escort, 911 and single-seater:** new keys `damper_knee_speed_*` (0.06 m/s at the wheel) and `damper_high_speed_ratio_*` (0.25), ASSUMED after the shape of the Penske curve. 911: 3.9 -> 0.9 g over the same kerbs.
4. **Road tyres slide more gradually:** peak slip angle 0.12 rad (MX-5 road car, Evo, Silvia), 0.14 (Mini, 205: tall sidewalls), 0.11 (Mustang: low profile); it was 0.10 for every car, the racing tyre's placeholder. Published range for production tyres 6 to 10 deg (RR-183). ASSUMED within it. Peak grip is unchanged: the road MX-5 still gives its published 0.95 g and 34.1 m stop. Track tyres, whose ratio is to the road tyre, keep their own absolute value. 0.14 on the slip ratio too was tried and dropped: it undid the braking fit and the gravel figures.
5. **Classic Mini:** CG height 0.49 -> 0.47 m and front share of roll 0.52 -> 0.60, both ASSUMED and inside the stated range. Before, it leaned 10 deg and then spun or fell over on dry tarmac at a steady throttle. Now it runs wide at 0.97 g, as a front-drive car should.
Hand-calculation tests that assume straight-line dampers or straight wheels use `TestCar.Plain`. The road tyres in the tyre golden file were recorded again.

## ADR-270 Go-karts and Daytona Milton Keynes (2027-01-01)
Owner: a go-kart based on the Sodis and DMAXes at Daytona Milton Keynes, each researched, then the track, all under a go-kart heading.
1. **Two karts through the same car system** (`tools/cars/car_data.py`, ADR-150): `kart_sr5` (Honda GX270, 9 hp, 50 mph) and `kart_dmax` (Rotax Junior MAX, 23 hp, 70 mph). Published figures: RR-330, RR-331. What no source gives (tyres, final drive, drag area, centre of gravity, clutch speeds) is ESTIMATED or ASSUMED in the data.
2. **What a kart needs from the physics** (PHYSICS_MODEL §7.19): a solid rear axle, front wheels that move up and down with the steering so that the inner rear wheel gets light, a centrifugal clutch, rear brakes only, and the frame as the only spring. All are zero or off for every other car.
3. **Grip checked against a real lap.** The SR5's lap record there is 71.6 s (RR-333), set by a light driver. With the first guess (peak friction 1.24) the computer's best lap was 83.7 s. Raised to 1.45: 78.4 s. Not raised further to force a match, because driver weight, line width and track length are uncertain too. The DMAX got the same rise (1.66 to 1.85, 65.8 s); no real DMAX time was found to check it.
4. **Gamepad:** a kart has no understeer, so the usual full-stick angle spun it. Karts get 0.7 of the corner's angle plus 0.2 of the peak slip angle (test `Kart_TakesFullStick`, 8 to 22 m/s).
5. **Track from OpenStreetMap** (way 160481719, RR-332) by `tools/track/build_kart_tracks.py`, direction from a corner guide. The mapped line cuts the corners, so they are widened by up to 1.9 m. 1158 m; the venue says 1360 m (KL-270).
6. **Names, no badges:** the karts and the track carry their names in text only, with made-up sponsors, as for the other cars and circuits.
7. **Menu:** own heading "Go-karts" with one page (`kart_screen.gd`). The car used before comes back when another way of driving is opened.

## ADR-280 Upgrade and tune (2027-01-01)
Owner: "expand the mod menu with more options to change stuff", with the camera zooming to the part it affects, "and then that should feel seamless".
1. **One screen** (`TuneScreen`) for parts and settings, by area of the car. Areas open in place; only the camera moves. It replaces the Upgrades page (its steps live on in `UpgradeSteps` as the "Whole car" line). Parts list, paint, builds and compare stay in `ModsScreen`; `SetupScreen` stays in the pause and pit menus.
2. **Camera** (`CarView`): a critically damped spring. On a long way it pulls back, goes round the car and comes in again. It starts where the garage camera was. A test samples the way between views on all cars: it never enters the car. What is behind the full-screen car is not drawn.
3. **More settings:** `config/garage/setup/tune_*.json`, written by `tools/cars/build_cars.py`. All steps are round ASSUMED figures (RR-309) on values the cars already have, and only without race rules. Standard is always "no change", so standard cars and saved builds give the same results.
4. **Toe as an angle:** model inputs `toe_front` and `toe_rear` (degrees per wheel, + = in), because the new cars have no toe measuring diameter.
5. **Tall wing and street kit** now have assumed downforce and drag instead of "looks only". Builds with those parts drive differently from before.

## ADR-290 The realism directive, and how it is carried out (2027-01-02)
Owner: the game becomes a serious simulator, in nine stages, starting with an audit and without major rewrites before it. Audit: `PROJECT_AUDIT.md`. Plan: `DEVELOPMENT_ROADMAP.md`.
1. **The physics architecture stays:** own C# library, 240 Hz with 8 substeps, Godot 4.8 for display. It is extended, not replaced (audit section 2).
2. **Reference cars:** the 2026 Cup car for racing, the road ND2 for checking, because only the road car has independent published test figures.
3. **Wheel mass and camber may be built with estimates** once this record is approved (by merging its pull request). KL-057 and KL-058 held them until measured data appears, and it is not public. In exchange every estimate is tagged, has a range, and is tested at both ends of it.
4. **Fitted figures are not validation.** `VALIDATION_RESULTS.md` marks every figure the game was adjusted to. Kart grip must not be fitted to lap times.
5. **One core package at a time**, each with its own files and reserved numbers. Level 3 and 4 packages get a review by someone who did not write them.
6. **One release per finished stage** (owner, 2027-01-02). Small feel changes are made on the owner's PC while they drive.
7. **Documents:** the directive's names map to existing files (`docs/README.md`), so nothing is kept twice.

## ADR-300 Car, model, configuration (2027-01-02)
Owner: "make it so you have a set car like the mx-5 and you then select which model and then which configuration of the model".
1. `CarPicker` has three steps. Cars and models are listed in `config/garage/cars.json` (menus only); a configuration is a ready-made or saved build on the model's base, so nothing in the saves changed and old ones appear under their model. Cars with one model skip step 2.
2. The same page serves the garage, "Change car" and the race pages. The go-kart page still shows all karts at once.
3. A car in the garage can switch model or configuration in its place (`GarageScreen._swap`). Parts without a name are saved first. Paint stays with the same model.
4. **More generations:** the owner wants the MX-5 NA, NB and NC later. Each needs its own base, then a line with its `generation`; headings per generation appear by themselves.

## ADR-321 Measuring bench and physics version (package 2.1, 2027-01-02)
1. **One command** (`Mx5.Sim.Runner bench --write`) measures every garage car as it comes on a flat dry reference surface and writes its tables into `VALIDATION_RESULTS.md` between two marker lines. Procedure numbers and published targets are in `config/sim/bench.json`.
2. **Fingerprints:** each run's result is hashed, so package 2.2 can show that a refactor is bit-identical (on the same machine and .NET version).
3. **Physics version** is one number in `config/sim/physics_version.json`, read by the game and the bench. Laps without it are version 1 (up to 0.3.3). Set to 2, so stage 2's release ranks its laps apart. Raise it when a change alters lap times.
4. **Old laps** are kept, listed below the current ones and marked "older physics". They give no best time, rival or place. Their ghosts are kept and can still be picked. The computer's laps are worked out again.
5. **Changing car numbers without a new build** needs no override file: the installed game reads `config/` from the `data` folder beside the program (ADR-044). An update replaces that folder, so numbers to keep must go into the repository.

## ADR-322 The vehicle model in parts (package 2.2, 2027-01-02)
1. **Same physics, separate files.** `Vehicle.cs` keeps the state, the order of a substep and the motion of the body. Each part has its own file in `sim/Model`: `GroundContact`, `SteeringModel`, `SuspensionModel`, `TyreModel`, `BrakeModel`, `DrivetrainModel`, `AeroModel`, and `WheelSolver` for wheel and engine speeds with their friction pairs.
2. **Parts talk through `StepWork`**, one object with the values of the current substep. Each part writes its own fields and reads the others'. State that lasts stays in `VehicleState`.
3. **The car specification is one record in several files:** `CarSpec.Suspension/Steering/Tyres/Brakes/Powertrain/Aero.cs`. Each holds the values of its part and the code that reads them from the database. Names did not change, so the garage, the game and the tests did not either. Nested records for suspension, steering and brakes were not made: about 180 places would change for no gain in separation.
4. **Proof:** all 117 bench fingerprints are unchanged, and `tools/physics_compare/compare.sh` finds 117 runs of random driving and every car value identical to the version before. A substep takes 10 to 17 % less time. Use that script for later packages that must not change something, and for their cost.

## ADR-323 Wheels with their own mass on springy tyres, and the contact patch (package 2.3, 2027-01-02)
Equations, numbers and tests: PHYSICS_MODEL §7.16. Estimated numbers as ADR-290 item 3 allows.
1. **All eleven cars, for the player and the rivals.** Each wheel moves up and down with its own mass between its suspension and a springy tyre. Rivals could have kept the simple corner, but the new one costs only 5 to 12 % more, is stable with their 4 substeps, and one model means lap times that can be compared. The karts keep the simple corner until their frame is built (package 5.2).
2. **Nothing changes at rest:** same ride height, same wheel loads. So no setup, spring or ride height was touched.
3. **The tyre's spring is a straight line** that only pushes and gets stiffer with pressure. The sources give one rate per tyre and no curve (RR-341 to RR-346).
4. **The roll centre stays on the road under the middle of the car** (ASSUMED). The old model had it there without saying so. Wheels that slide exactly along the body's up axis would let side grip lift the road car by 33 mm in a corner. Package 2.4 puts real wheel paths in its place.
5. **Contact patch: two cams of the tyre's own radius** (RR-364, RR-365), because they need no number that we do not have. Used only where a road says that it has short shapes; on the rest one point gives the same answer for less. **No circuit has such shapes before package 2.5**, so on today's tracks the patch does nothing yet.
6. **Wheel speeds and lagged slips are taken at the middle of the step** (`wheel_solve_theta` ½, was 1). That fixes T-NUM-11, which had failed since 2026-12-18 (KL-020), at no cost. Part of that failure was the test's own: its reference holds for a car that cannot move, and its car could.
7. **Nothing was refitted.** The road car's two fitted figures still hold (0.949 g, 34.0 m). Road springs and the refit of its tyre belong to 2.4.
8. **The old physics stays selectable** until the owner has driven the new: `wheel_mass_model` 0 and `wheel_solve_theta` 1 in `config/sim/sim_settings.json` give physics version 2 bit for bit, except for the Cup car's tyre radius (item 9).
9. **Car data:** Cup v1.3, road car v1.1, Caterham v1.1 and the generated cars. New: vertical stiffness, its change with pressure, vertical damping, mass of wheel and tyre, ranges for the unsprung masses. Changed: the Cup tyre's unloaded radius, 0.305 to 0.3035 m (published size, RR-344). Laps and setups made with the old data show as "(older data)". Physics version 3.
10. **A wheel is round** (after review 1). Where a tyre reads the road over its length, the road pushes through the wheel's centre, whichever way the car is pitched. Roads read at one point keep a small error there (1.1 mm at 5° of pitch, laps within 0.03 s): putting it right needs a rule for roads whose slope jumps, and that belongs with the wheel paths of 2.4 (PHYSICS_MODEL §7.16.3).
11. **Computer drivers change up only when the road, not just the spinning wheels, turns the engine at 60 % of its limit** (ASSUMED). An old fault: at the start they changed into second at walking pace and back, and lost 0.2 to 0.75 s over the first 60 m (Mini, Caterham, Mustang, and most cars on gravel). The old wheel solve had missed the limit by 1 % of the revs in one of them; the more exact one meets it.
12. **The game's race check measures the player's pace on an empty road.** In a race it counts nothing while the car is held up, so the check had hung on an early overtake and failed by chance, with the old physics as well.

## ADR-324 Wheels led by their suspension, and the lean of the tyre (package 2.4, 2027-01-02)
Equations, numbers and tests: PHYSICS_MODEL §7.20. Estimated numbers as ADR-290 item 3 allows.
1. **Both MX-5s get the movement of the ND's suspension:** as a wheel goes up and down it leans, toes, moves outward and forward, and its hub carrier turns. The older MX-5s and the model years copy the ND's numbers (ADR-155, ADR-156), so they have it too. The other cars keep a straight path until their suspension is known; their wheels lean as they steer, but their tyres have no camber numbers yet.
2. **Nothing is added for roll centres, anti-dive, anti-lift or anti-squat.** They come out by themselves once a wheel moves on its real way. That is less to get wrong than four extra terms, and one test by hand for each shows that they are there.
3. **What is published is met:** Mazda's camber at five ride heights, front and rear (RR-072, RR-380, within one minute), and its anti-dive and anti-lift angles (RR-340). Roll centres, toe with travel and the driving slope are estimates with a low, middle and high case. The middle one is standard; `suspension.geometry_case` in the car's file changes it. Mazda's hard points stay unknown: the arms in the table maker are stand-ins.
4. **A leaning tyre pulls to the side it leans to and grips a little less.** A share of the pull is left at the limit of grip, so the best lean is not upright but 2° into the turn. The three numbers are estimates from other tyres. On the skidpad the best static camber is now −2 to −3° (−1° in the road car's high case); before, every camber gave the same grip.
5. **Road car springs: 27.3 and 17.5 N/mm** (were 23.5 and 11.8). Two weak sources that do not copy each other (RR-353, RR-363) put the 2.0 litre cars near the stiffer set and the 1.5 near the softer, and the road test that the tyre is fitted to drove a 2.0 Club. On the bench, before anything else changed, the stiffer set gave 0.980 instead of 0.949 g, 3.1 instead of 3.6° of roll and the same laps within 0.04 s; its body frequencies, 1.09 and 1.23 Hz, are more usual than 1.01 and 1.01. Chosen before the refit, as the roadmap asks.
6. **The road tyre was fitted again** to the same two published figures, 0.95 g and 34.1 m (RR-059). Its old grip hid what camber does: it had been fitted with upright wheels. Now μ_y 1.1257 (was 1.0991) and μ_x 1.1639 (was 1.179). The fit was done for 16 combinations of the estimates; all meet both figures, and their spread is the new range. As before this is a fit, so the two figures prove nothing.
7. **The Cup tyre follows by the same chain as before** (×1.136, ADR-037). With that and its well leaned wheels the Cup car corners 2.9 % harder and laps 0.7 s faster. No measurement of a Cup car stands behind that, before or after.
8. **Static camber and toe of the road car are Mazda's** (−0.37 and −1.23°, 0.8 and 1.5 mm in per wheel). The Cup car had its own already.
9. **The wheels hang on real stops:** 50 mm below rest at the front and 64 at the rear on the road car (it was 242 and 245), 60 and 55 on the Cup car. Range 40 to 90 mm (RR-350, RR-392, RR-393).
10. **Garage:** ride height, coilovers and lowering kits move the MX-5s along their tables. Static camber and toe stay as set, as if the car were aligned again. The rally kit brings 50 mm more droop (ASSUMED, RR-237), or its wheels would hang on the stops. **The camber setting stays closed** until package 6.1; the physics is ready for it.
11. **Other cars keep their tyres' grip** (`ROAD` 1.0991 in `tools/cars/car_data.py`). It was chosen for a model without camber, and that is what they still have.
12. **Wheels are round on every road,** also where it is read at one point. They take how the road lies from the travel of the four wheels. That settles ADR-323 item 10 and the first reviewer's finding: over 480 cases of braking in a turn the point reading had turned the Cup car by up to 5.8° too far, now by 0.1° at most (road car 2.3 and 1.0°).
13. **A standing tyre does not pull.** The pull fades out below 3 m/s. Without that, a parked car crept 20 mm a minute.
14. **The step before stays selectable** until the owner has driven this: `suspension_geometry` 0 in `config/sim/sim_settings.json` gives the code of physics version 3, bit for bit (117 of 117 runs, with the old car data). With today's data it corners within 1 % of the new one. Physics version 4; Cup data v1.4, road car v1.2.
15. **Found for package 2.6:** Mazda writes of a negative kingpin offset (RR-352), our data have +15 mm. Not changed here, because only the steering force depends on it.
16. **The bench leaves out cars that drive on another car's numbers** (now twelve: the older MX-5s, the other model years and the older Silvias). Their rows say nothing about those cars and would double its time. Named on the command line they still run.

## ADR-341 Daytona Milton Keynes is built to the measured length (2027-01-02)
Aerial pictures give 1129 m along the middle of the tarmac, OpenStreetMap 1121 m and two GPS logs about 1080 to 1090 m driven; the venue says 1360 m. Owner: "build whatever the daytona map data tells you", and after hearing how sure we are, "build whatever you believe is correct then".
1. Package 4.2 builds about **1130 m**, about **6.5 m** wide. The venue's 1360 m is recorded, not used.
2. Measurements and what stays unknown: `MK_DAYTONA_RESEARCH.md`.

## ADR-342 Daytona Milton Keynes rebuilt (package 4.2, 2027-01-02)
1. Built by `tools/track/build_kart_tracks.py` from the OpenStreetMap line: 1129 m, 6.5 m wide. The drawn line is pushed out 0.65 m at most in corners.
2. 13 corners, numbered as in `MK_DAYTONA_RESEARCH.md` (a bend now needs 35 degrees, so a kink in the drawing is not a corner).
3. Pit lane (203 m): it leaves the outside of the final turn, led by a white line on the road (owner, with a picture, 2027-01-02), goes round the north loop (OSM way 333967037), past the pit building (our estimate) and rejoins after turn 1 (confirmed by the owner). It is a lane of its own in the track data (`lane`), not the circuits' `PitLane`. No speed limiter or stops: the real limit (2 mph) is shown by lines and signs. This replaces the reading in `MK_DAYTONA_RESEARCH.md` section 6 that it starts at the end of the railway straight.
4. A "PIT LANE" board and loose tyre stacks stand by the mouth, without any real branding.
5. Kerbs and coloured concrete are kept as data (`kerbs`); their shape waits for the kerb physics (2.5). So 4.2 went ahead of 2.5.
6. The aerial pictures and the traces of them stay out of the repository.

## ADR-155 The older MX-5s: bodies now, physics later (2027-01-02)
Owner: "just make models for the mx-5", with no work on their physics yet.
1. NA, NB and NC are three cars of their own (`mx5_na`, `mx5_nb`, `mx5_nc`), drawn by `RangeBody`, which can now be an open car: windscreen and its frame, folded soft top, no roof (`cab.open`). The NA's headlamps rise when the lights are on (`popups`).
2. **Their databases are provisional.** Wheelbase, tracks, height and tyre size are published (RR-315 to RR-317). Everything else is copied from the ND road car by `tools/cars/build_cars.py`, so a change to the ND reaches them on its next run. `vehicle.physics_from` and `final: false` say so in the file; the car menu, the base's title and the build's note say so on screen.
3. Because the smaller tyres of the NA and NB keep the ND's gearing, those two pull a little harder in each gear than the ND. That is a result of the mixture, not a claim about the real cars.
4. They offer the parts and settings every car shares. Parts shaped for the ND's body are not offered, nor a roll cage.
5. They replace these databases when each gets its own sourced figures; the bodies stay.

## ADR-156 Model years of the MX-5, and the Silvia S13 and S14 (2027-01-02)
Owner: "add set years to the mx5, build out another cars set of 3d models". The Silvia is our choice; models only, as in ADR-155.
1. **A year is a model of its own** in the car menu, under its generation: NA 1989 and 1994, NB 1998 and 2001, NC 2005, 2009 and 2013, ND 2016, 2019 and 2024. Only years in which the car changed (RR-318 to RR-322). The Silvia gets the S13, the S14 and the S14 of 1996 (RR-323 to RR-325).
2. Each has its own base and database (`YEARS` in `tools/cars/car_data.py`), copied from the ND road car or the S15 with its own published sizes. That leaves room for its own engine and weight later. Not final, and the menu says so.
3. **`parts_of` in `bases.json`:** a base can share the parts, settings and defaults of another one. The garage adds it wherever that one is named, so no part file lists the years.
4. A year's shape is the earlier table with only what differs (`RangeShapes._like`). The ND keeps one body; `year` in the look picks lamps and factory wheels.
5. **The 2016 and 2019 ND lost the strip of light in the headlamps.** Their running lights sit in the bumper; the strip came in 2024.

## ADR-343 Daytona: kart-sized grid, kerbs and surroundings (2027-01-02)
- The owner asked for realism first, looks second.
- A kart track carries its own grid in its json (`grid`): first box 2.5 m behind the line, 2.5 m per place, two staggered columns. Cars keep 8.1 m and 8.0 m. `RaceField.FirstM` and `GapM` are now settable.
- Painted kerbs are 0.5 m wide. Their real slope and height (`kerb_profile`, ASSUMED from pictures) are stored but not built: a raised kerb that is drawn and not driven would be wrong. The felt kerb belongs to package 2.5.
- Added where the pictures show them: outer steel barrier, tyres on the walls and in stacks, banners with made-up names, floodlights, parked karts, containers, hedge and tree lines.
- The far terrain reaches 720 m instead of 2560 m.
- On a kart track every tree and bush uses the simple mesh: all stand 10 m or more from the road, and the detailed ones cost 1.4 M triangles.

## ADR-344 Daytona's ground and bushes (2027-01-02)
- Worn grey tarmac with visible stone, dry straw-coloured grass and low bushes inside the lap, as the owner's pictures show. All are the existing shaders with the track's own colours (`look` in its json); no texture files were added.
