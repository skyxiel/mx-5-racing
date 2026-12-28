# Old C++ physics folder: deletion proposal (P2 §11.4)

> **Done on 2026-12-28** (ADR-066). The files remain in the Git history.

> testing-engineer with software-architect, 2026-12-20. **Nothing has been deleted, moved or edited.** Deletion waits for the owner's explicit approval (P2 §11.4, ADR-030 item 5).

## 1. What and where

| Path | Contents | Size |
|---|---|---|
| `physics/` | Partial C++ stage-1 library (written 2026-12-15, before ADR-030). 47 files + `.gdignore`. | 291 KB |
| `build/` (whole folder) | CMake/MSVC output of `physics/`: `build/physics/` (Visual Studio projects, `CMakeCache.txt`, `Release/mx5_core.lib`, `Release/mx5_headless.exe`, `Release/mx5_tests.exe`, `Debug/mx5_core.pdb`, `_deps/` GoogleTest source and build 418 MB) and `configure.log`, `build_debug.log`, `build_release.log`, `.gdignore` | **537 MB** |
| `telemetry/stage1_drop_settle.csv`, `telemetry/stage1_pitch_roll_moment.csv` | Output of `mx5_headless.exe` (header: "MSVC 19.44 … scenario: physics/scenarios/…") | 5.6 MB |

`build/` was not in the request, but it is generated only from `physics/` (nothing else uses CMake), so it belongs with it.

### Files in `physics/`
- `CMakeLists.txt`; `apps/mx5_headless.cpp`
- `include/mx5/`: `brakes, component_params, drivetrain, engine, fp_env, math, parameter_db, runner, scenario, stage1_params, telemetry, tyre_mx5t1, units, vehicle, wheel_block` (.hpp)
- `src/`: the same 14 units (.cpp, no `math`)
- `scenarios/`: `stage1_drop_settle.json`, `stage1_pitch_roll_moment.json`, `stage1_refuse_unknown.json`
- `tests/` (GoogleTest): `test_body, test_brakes, test_convergence, test_determinism, test_drivetrain, test_engine, test_loader, test_perf, test_tyre, test_units, test_wheel_block` (.cpp), `test_helpers.hpp`

## 2. References found (search over the whole repo, excluding `physics/` itself)

| Kind | Where | What it does | Effect of deletion |
|---|---|---|---|
| **Build files** | `Mx5Racing.csproj:11-12` `<Compile Remove="…physics/**…">`, `<None Remove="…physics/**">` | *Excludes* the folder from the Godot C# project | None (an exclude of a missing folder is harmless); can be tidied later |
| `Mx5Racing.sln`, `sim/*.csproj`, `tests/*.csproj`, `tools/*.csproj`, `project.godot` | — | No reference | — |
| CMake | `physics/CMakeLists.txt` only; `build/physics/*` generated from it | Nothing else uses CMake | — |
| Code imports | No `.cs`, `.gd`, `.py`, `.json` outside `physics/` and `build/` references a C++ file | — | — |
| Data | `telemetry/stage1_*.csv` headers name `physics/scenarios/*.json` | Historical output | The CSVs lose their source; keep them or archive them together |
| Docs | CLAUDE.md (2 mentions: `.gdignore` list, "read-only reference … deleted once covered"); `.claude/agents/csharp-developer.md` (1, "don't build or extend"); DECISIONS (ADR-001/002/005/013/015/026/029/030, 54 lines mention C++/CMake); PHYSICS_MODEL (13); NEXT_TASKS (3, old task 8 "CMake skeleton"); CURRENT_STATUS, MASTER_ROADMAP (2 each); PROGRESS, DEVELOPMENT_LOG, TEST_RESULTS ("C++ physics: no tests yet"), PROJECT_BRIEF (1 each); research `tyres.md` (3), `brakes.md`, `steering.md`, `vehicle_dynamics.md` (1 each) | History and rules | Docs stay valid as history; CLAUDE.md, csharp-developer.md, PROGRESS and TEST_RESULTS need a one-line update after deletion (project-manager) |

## 3. Does anything compile or import it?
**No.** `dotnet build Mx5Racing.sln` and the Godot build never touch it: the csproj excludes it and the sln has no C++ project. The Godot editor skips it (`.gdignore`).

It **was** compiled once, outside the .NET build: on 2026-12-15 a trial CMake/MSVC build (ADR-029) produced `mx5_core.lib`, `mx5_headless.exe` and `mx5_tests.exe`, and the headless app wrote the two telemetry CSVs. No `ctest` result is recorded anywhere in the repo. Correction for the status docs: PROGRESS.md:91 and the ADR-030 context say "never built". It was built and run once, but never tested or used afterwards (PD-037).

## 4. Useful historical content

| Item | Value now | Covered in `sim/`? |
|---|---|---|
| `tyre_mx5t1.cpp` / `wheel_block.cpp` | First implementation of MX5-T1 and the implicit wheel block | Yes: `sim/Tyres/Mx5T1.cs`, `Vehicle.cs` blocks, with more features (surfaces, stick/slip, low-speed limits) and tests (T-NUM-11/12, TyreDrivetrainTests) |
| `vehicle.cpp`, `stage1_params.cpp` | Stage-1 body on corner elements | Yes: `Vehicle.cs`, `CarSpec.cs`; RigidBodyTests cover T-NUM-1/3/5/7, T-VD-1/2/7 |
| `parameter_db.cpp`, `units.cpp`, `component_params.cpp` | Loader with unit conversion, UNKNOWN refusal | Yes: `ParameterDatabase.cs`, `Units.cs`, CarSpecTests (26) |
| `engine.cpp`, `drivetrain.cpp`, `brakes.cpp` | Torque maps, gearbox, brake torque | Yes: `EngineModel.cs`, drivetrain in `Vehicle.cs` |
| `fp_env.cpp` | Floating-point environment pinning (`/fp:precise`, no contraction) for determinism (ADR-026 item 8) | Not needed in .NET; T-NUM-4 proves determinism |
| `tests/test_*.cpp` | GoogleTest versions of T-NUM/T-VD tests | xUnit equivalents exist for every one listed in TEST_RESULTS 2026-12-18 |
| `scenarios/*.json` | Three stage-1 scenarios | `tools/scenarios/drop_settle.json`, `anchored_pitch_roll.json` are the C# equivalents; "refuse unknown" is a CarSpec test |

No algorithm in `physics/` is missing from `sim/`. The C# version is newer and better tested. The only content without a C# twin is the FP-environment code, which .NET does not need.

## 5. Comparison with the current architecture
ADR-030 replaced the GDExtension/C++ plan with a plain .NET library (`sim/`) and a C# adapter. The C++ library has a different module layout (ADR-001/002), was never bound to Godot, and lacks everything after 2026-12-15: roads, surfaces, garage, steering torque, FFB, road tests, MB stages. Keeping it as "reference for the port" (ADR-030 item 5) no longer has a purpose, because the port is complete and the C# tests cover the same ground. That was ADR-030's own condition for deletion.

## 6. Risks

| Risk | Likelihood | Mitigation |
|---|---|---|
| Losing history someone wants later (portfolio: "we started in C++") | Low–medium | Archive first (zip with SHA-256), store outside the repo or as a release asset |
| A doc or agent rule still points to `physics/` | Certain (§2) | project-manager updates CLAUDE.md, csharp-developer.md, PROGRESS, TEST_RESULTS in the same change |
| The csproj exclude pattern becomes stale | Certain, harmless | Leave it, or remove it in a later tidy-up (architect) |
| `telemetry/stage1_*.csv` lose their provenance | Low | Archive them with `physics/`, or keep them and add a note |
| Deleting `build/` removes MSVC/GoogleTest caches | None for the .NET build | Rebuildable from the archive if ever needed |
| No git, so deletion is unrecoverable without the archive | Medium | Verify the archive (open it, compare hashes) before deleting |

## 7. Recommended action
1. **Owner approves** (this document). Until then nothing happens.
2. Archive `physics/`, `build/` and `telemetry/stage1_*.csv` into `mx5_cpp_physics_archive_2026-12-15.zip` outside the repo (for example `%USERPROFILE%\Archive\`). Record the file list and SHA-256 in `docs/DEVELOPMENT_LOG.md`.
3. Check the archive opens and matches the hash list.
4. Delete `physics/`, `build/` and the two CSVs. Use the Recycle Bin, not a permanent delete, until one successful `dotnet test` + Godot self-test cycle has passed afterwards.
5. Update CLAUDE.md, `.claude/agents/csharp-developer.md`, PROGRESS.md, TEST_RESULTS.md (project-manager) and record an ADR line ("ADR-030 item 5 executed").
6. Re-run `dotnet test` and the Godot self-test. Expect no change: the counts and values in `Regression_Baseline.md` should be identical.

**Recommendation:** safe to remove after archiving. Expected gain: 537 MB of disk and the removal of a misleading second "physics" implementation.
