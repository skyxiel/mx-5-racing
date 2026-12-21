# Phase 2 risk register (P2 §13)

> Started 2026-12-20 by the Phase 2 audit. Owner: `project-manager`. L = likelihood, I = impact (H/M/L).

| id | Risk | L | I | Trigger / evidence | Mitigation | Owner |
|---|---|---|---|---|---|---|
| R-01 | **No version control**: stock behaviour cannot be restored or diffed after a bad change | H | H | Not a git repo; during the audit `Vehicle.cs` changed while it was being read | T-01 snapshot now; `git init` recommended; snapshot before every `Vehicle.cs` package | owner, project-manager |
| R-02 | **Concurrent writers in `sim/Model/Vehicle.cs`** (5+ packages need it; one session edited it outside its brief) | H | H | mod-build-core edit 21:23, outside its file list; that session later **failed** | One owner at a time for `Vehicle.cs`; serial order in audit §3.3; T-04 | director |
| R-03 | Half-finished MB stage-3 code from the failed `mod-build-core` session left in the stock path | M | H | Session status "failed"; aero/Ackermann/handbrake/spool code present; CT-2 still 67.91 m/s in run B | T-04: run the full suite + TModStock1/2 and compare with `Regression_Baseline.md` before any other code work | csharp-developer, testing-engineer |
| R-04 | Test counts unstable when sessions build at the same time (161 vs 166) | M | M | PD-008 | Expected-count check (T-02); one build at a time | testing-engineer |
| R-05 | Tyre data never obtainable (Michelin F&M data not public) | H | H | G-01, KL-018 | Provisional fit with an uncertainty register, labelled not calibrated (P2 §6.1); proxy datasets | tyre-engineer |
| R-06 | Fixing RT-4 by tuning (raising μ or brake torque) instead of finding the cause | M | H | P2 §7, KL-032 | T-10 matrix first; reference distance frozen | brake-steering-engineer |
| R-07 | KL-047 "fixed" by arbitrary wheel damping | M | M | P2 Part 8 forbids it | H1–H6 tested first; fix argued physically; regression across speeds | tyre-engineer |
| R-08 | ABS copied from the road car without confirming Cup use | M | M | ADR-024 open question to Flis | T-15 gated on confirmation; ASSUMED/UNKNOWN tags | technical-researcher |
| R-09 | Unsprung DOF destabilises numerics (new fast mode) | M | H | Wheel-hop modes ~10–15 Hz plus tyre vertical stiffness UNKNOWN | Spec with ω·dt check; T-NUM-8 sweep; T-NUM-2 convergence | simulation-engineer |
| R-10 | Physics thread introduces data races or breaks determinism | M | H | Part 10 | Snapshot double buffer, single writer; T-NUM-4 hash unchanged headless | software-architect |
| R-11 | FFB wheel input conflict (two SDLs) makes the wheel undrivable | M | H | KL-027 untested | Owner step 0 before threading work; fallback: read axes through our SDL | godot-developer |
| R-12 | Stock reference drifts through "small" intended changes (aero, Ackermann) without a re-baseline record | H | M | ADR-034 item 3 changes stock | Re-baseline section in Regression_Baseline.md, by ADR only | testing-engineer |
| R-13 | Presets built before their physics exist (drift on placeholder tyres) | M | M | MB §J | Capability gating (exists); presets after T-21 | director |
| R-14 | Deleting `physics/`/`build/` with no backup | L | M | No VCS | Archive + hash check first (proposal §7) | project-manager |
| R-15 | Owner time is the bottleneck for hardware checks (FFB, wheel buttons, latency) | H | M | PROGRESS hands-on list still open | Batch owner checks into one short session script | project-manager |
