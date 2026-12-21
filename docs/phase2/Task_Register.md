# Phase 2 task register (P2 §13)

> Started 2026-12-20 by the Phase 2 audit (testing-engineer). Owner of this file: `project-manager`. Status values: NOT STARTED · IN PROGRESS · BLOCKED · DONE (only per P2 §14: implemented, integrated, tested, documented, limitations recorded, no regression, tests pass, builds). WP = work package in the audit §3.3.

| id | Task | P2 ref | Prio | WP | Owner agents | Depends on | Status | Done when |
|---|---|---|---|---|---|---|---|---|
| T-01 | Snapshot the stock code and data (zip with SHA-256, or `git init` + first commit, owner's choice) | §12 P0, §2.2 | P0 | WP-0 | owner + project-manager | — | NOT STARTED | Snapshot exists, hash list logged in DEVELOPMENT_LOG |
| T-02 | `RegressionBaselineTests` (exact hashes, tolerances, expected test count) | §12 P0 | P0 | WP-0 | testing-engineer | T-01 | NOT STARTED | Passes on the baseline; fails on a deliberate perturbation |
| T-03 | Phase 2 audit, defect register, deletion proposal, baseline, registers | Part 1, §11.4, §13 | P0 | — | testing-engineer | — | DONE (docs; director review pending) | Director accepts |
| T-04 | Verify the state of `mod-build-core` (session failed during the audit; `Vehicle.cs` edited outside its brief) and re-run the full suite | §12 P0 | P0 | WP-8 | director → csharp-developer | — | NOT STARTED. **2026-12-21 check: `dotnet build Mx5Racing.sln` FAILS**: `tests/Mx5.Sim.Tests/PhysicsExtensionTests.cs:293-295` CS0246 `GroundSample` not found and CS0535 `ISurfaceProvider.Sample(double,double,in GroundSample)` not implemented; `Vehicle.cs` modified again 2026-12-21 12:49 | Its changes are either completed and tested, or reverted against T-01; stock baseline unchanged or re-baselined by decision |
| T-05 | Delete the old C++ folder per the proposal (archive first) | §11.4 | P0 | — | project-manager | owner approval | BLOCKED (approval) | Archive verified, folder gone, docs updated, tests unchanged |
| T-06 | Tyre data search: Michelin 20/61-17 H data, proxies, test datasets; missing-measurement list; uncertainty register | §6.1 | P1 | WP-1 | tyre-engineer, technical-researcher, obsidian-research | — | NOT STARTED | Tyre_Calibration_Report §1–3 written, RR entries proposed |
| T-07 | Road vs Cup tyre: per-tyre F_z0, common scale, fitting approach (no value change without data) | §6.2 | P1 | WP-1 | tyre-engineer | T-06 | NOT STARTED | Report explains KL-041 and proposes evidence-based targets |
| T-08 | KL-047 diagnosis: open-loop torque steps and sine sweeps 0.5–5 m/s, clutch slipping/locked, logged at 1920 Hz; test H1–H6 | Part 8 | P1 | WP-2 | tyre-engineer, simulation-engineer, testing-engineer | — | NOT STARTED | KL-047_Investigation names the cause with evidence |
| T-09 | Rollback test decision: define conditions, compute spring-back vs holding torque, propose a tolerance | §9.1 | P1 | WP-4 | testing-engineer, brake-steering-engineer | T-10 helps | NOT STARTED | Director decision recorded in Physics_Test_Decisions |
| T-10 | Braking investigation: RT-4 ABS-off matrix, per-wheel lock, ideal-slip bound, dt check | §7.1 | P1 | WP-3 | brake-steering-engineer, testing-engineer | — | NOT STARTED | The +33 % split into causes with runs |
| T-11 | T-STR-7 criterion decision + new wheel-load test spec | §9.2 | P1 | WP-4 | brake-steering-engineer, suspension-engineer | — | NOT STARTED | Director decision; new test specified |
| T-12 | FFB latency baseline on the TMX (old architecture) | §10.4 | P1 (moved) | WP-5 | owner, godot-developer | owner time | NOT STARTED | Numbers in Force_Feedback_Latency_Results/ |
| T-13 | KL-047 fix + regression test | Part 8 | P1 | serial | csharp-developer | T-08, T-04 | NOT STARTED | No sustained oscillation; higher-speed tests unchanged |
| T-14 | EBD / brake-force distribution from hardware (PM 7.13); remove KL-032 calibration | §5.5 | P1 (moved) | serial | brake-steering-engineer, csharp-developer | T-10, T-13 | NOT STARTED | Bias from hardware; KL-032 closed |
| T-15 | ABS (only if confirmed for the Cup configuration; ASSUMED logic, UNKNOWN calibration) | §7.2–7.3 | P1 | serial | brake-steering-engineer, csharp-developer | T-14, T-07, T-13 | NOT STARTED | ABS on/off tests; discrepancy explained or documented |
| T-16 | Unsprung DOF spec, then implementation with bump/road-profile tests | §5.8 | P1 spec / P2 impl | serial | suspension-engineer, simulation-engineer, csharp-developer | T-13, T-14 | **BLOCKED** (2026-12-21, director): needs sourced tyre k_t, c_t and wheel/unsprung mass; see KNOWN_LIMITATIONS KL-057 | Wheel mass changes vertical response; tests pass |
| T-17 | J032 junction geometry fix + validation pass | §11.1 | P5 (any time) | WP-6 | python-developer, godot-developer | — | NOT STARTED | Normals/suspension trace smooth through J032 |
| T-18 | Time-trial reference keyed by build/setup/track version | §11.3 | P5 (any time) | WP-7 | godot-developer | — | NOT STARTED | Separate references per setup |
| T-19 | Physics thread + FFB channel (design, then code) | Part 10 | P5 | WP-5 | software-architect, godot-developer | T-12 | NOT STARTED | Before/after numbers; stable at several frame rates |
| T-20 | Collision proxies + body-vs-static contact | §11.2 | P5 | WP-6 + serial | architect, godot-developer, csharp-developer | T-19 design | NOT STARTED | No pass-through; stable |
| T-21 | P2 modification physics (ride height, dampers, engine curves, clutch, pressure, thermal) | Part 5 | P2 | serial | per MA §14 | T-16, T-06 | NOT STARTED | Per-item tests |
| T-22 | Stock/Drift/Race builds, drift test environment, race comparison | Part 2 | P3 | — | per MA §12 | T-21, MB 3 | NOT STARTED | Acceptance tests in P2 §2.3/2.4 |
| T-23 | Setup screen, build management, estimates | Parts 3–4 | P4 | — | godot-developer, csharp-developer | MB 1, T-22 | NOT STARTED | P2 §3.5, §4.6 criteria |
| T-24 | Fix status-doc drift found by the audit: DB ABS text (ADR-019), "C++ never built", masked T-NUM-9 assert | — | P0 | — | technical-researcher, project-manager, testing-engineer | — | NOT STARTED | Docs/DB match code |

## Next five tasks
1. **T-04**: find out what `mod-build-core` left in `Vehicle.cs` and the tests (it failed mid-edit), and get the suite back to the known 5 failures or a decided re-baseline.
2. **T-01**: snapshot the stock baseline (no VCS today). This should happen together with T-04, ideally before anyone edits `Vehicle.cs` again.
3. **T-08**: KL-047 diagnosis (read-only on `sim/`, new test file).
4. **T-10**: braking investigation matrix (read-only on `sim/`, new test file).
5. **T-06**: tyre data search (research, long lead time).

T-09/T-11 (decisions) and T-12 (owner measurement) can run alongside at no code risk.
