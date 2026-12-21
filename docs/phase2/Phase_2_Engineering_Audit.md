# Phase 2 engineering audit (P2 Part 1 + Priority 0)

> **Who:** `testing-engineer` (independent reviewer), with the views of `software-architect`, `simulation-engineer`, `tyre-engineer`, `brake-steering-engineer`, `suspension-engineer`, `powertrain-engineer`. **Date:** 2026-12-20. **Scope:** inspect only. No code, config or DB file was changed.
> **Binding brief:** `docs/PHASE_2_BRIEF.md` (cited P2 §x). Also MB, MODIFICATION_ARCHITECTURE (MA), DECISIONS (ADR), KNOWN_LIMITATIONS (KL), PHYSICS_MODEL (PM).
> **Companion files (this folder):** `Physics_Defect_Register.xlsx` (PD ids), `Regression_Baseline.md`, `Old_Cpp_Folder_Deletion_Proposal.md`, `Task_Register.md`, `Risk_Register.md`, `Phase_2_Dependency_Graph.png`, generator `_generators/make_phase2_artifacts.py`.

**Line numbers.** They refer to the files as they were on 2026-12-20 between 21:15 and 21:30. Session `mod-build-core` was editing `sim/Model/Vehicle.cs`, `sim/Parameters/*`, `sim/Garage/*`, `config/garage/*` and `tests/*` during the audit. Its `Vehicle.cs` edit at 21:23 (per-axle tyres, Ackermann/toe `WheelAngles`, aero, handbrake, spool) was **outside the file list it was given** (Garage, Parameters, config/garage, tests). Line numbers in `Vehicle.cs` will move. The project is **not a git repository**, so there is no way to diff or roll back. See Risk R-01.

---

## 0. Test runs recorded by this audit

| Run | Command | Result |
|---|---|---|
| A, 21:19 | `dotnet test Mx5Racing.sln` (TRX log) | reported **161 tests, 155 pass, 6 fail**: T-NUM-11, T-NUM-9 stop, T-NUM-9 full lock, T-STR-7 car, TModCat1, TModCat2. **5 tests were missing from this run** (CT-2, T-NUM-6, T-NUM-9 slope, T-NUM-9 launch, T-NUM-2 braking). Run alone with the same DLL they give: CT-2 FAIL (67.91 m/s), the other 4 PASS. Most likely the test assembly was rebuilt by the concurrent session during discovery (PD-008, not proven). |
| B, ~21:25 | `dotnet test tests/Mx5.Sim.Tests` | **166 tests, 161 pass, 5 fail**: T-NUM-11, T-NUM-9 stop, T-NUM-9 full lock, T-STR-7 car, CT-2. TModCat1/2 now pass. Failing values identical to run A (5.687 mm, −11.59 %, ζ 0.2708, −18.844 N·m, 67.91 m/s). |
| Godot | `…console.exe --headless --path . --build-solutions --quit`, then `--headless --path . -- --selftest` | build exit 0; **SELFTEST PASSED, 111/111, 0 failures** |

Compared with TEST_RESULTS (2026-12-20, 148/153): the same 5 known failures, plus the new MB tests from `mod-build-core`. Per-test values are in `Regression_Baseline.md`.

---

## 1. P2 Part 1 audit table

Evidence is `file:line`. "Required work" is what P2 needs, not a design.

| System | Current state (evidence) | Known problems | Required work | Dependencies |
|---|---|---|---|---|
| **Physics engine** | Own C# 6-DOF body on 4 massless corner spring–dampers (ADR-025). 240 Hz tick × 8 substeps = 1/1920 s (ADR-031, `sim/SimInfo.cs`). Semi-implicit Euler body; linearly implicit wheel/slip blocks with stick/slip pairs (`Vehicle.cs` `SolveWithStickSlip`, `SolveOnce`). Deterministic (T-NUM-4 0 mismatches, hash FC9C08F510B7450C). Cost 39 µs/substep Debug = 7.5 % of a core (T-PERF-1). | KL-020/PD-001 (T-NUM-11 +9.55 % ζ); KL-002, KL-004 first order; single-threaded (KL-015) | Keep. Decide T-NUM-11. Hold `Vehicle.cs` under **one owner** during Phase 2 (5 packages want it). | — |
| **Vehicle configuration** | Parameter DB `config/vehicle/mx5_cup_2026.json` schema 1.2.0 (vehicle definition v1.1, ADR-029/032), loaded by `sim/Parameters/ParameterDatabase.cs` + `CarSpec.cs`; UNKNOWN refused. Road base `config/vehicle/validation/nd2_road_club_6mt.json`. `CarSpecAssembler.cs` (new, MB stage 1) splits read/assemble. Sim settings `config/sim/sim_settings.json`. | KL-043 road base placeholders; PD-015 DB text "ABS modelled active" contradicts the code | Finish MB stage 1 (in progress). Fix the ABS text under ADR-019. | ADR-019 approvals |
| **Component definitions** | `config/garage/components/**` (47 files across 17 categories), `slots.json`, `setup/*.json` (7), `bases.json`; model `sim/Garage/GarageModels.cs`; capability gating `SimCapabilities` (`GarageModels.cs:241`, only `mass_composition_v1` listed at audit time). TModGate1 shows a spool listed but not offered without `diff_types_v1`. | **In progress** (mod-build-core). KL-042 first-order effects | MB stages 2–3 to finish; each component tested (TModCat1/2). | MB stage 1 |
| **Tyres** | MX5-T1 `sim/Tyres/Mx5T1.cs`: closed-form MF from targets; load sensitivity `:86-88`; combined slip by normalised slip `:160-182`; brush-trail Mz `:185-189`; low-speed damping `:192-204`; scale-back to max(μx,μy)F_N `:207`. Relaxation states in `Vehicle.cs`. Camber passed as **0.0** (`Vehicle.cs:304`). Per-axle tyre support now in `CarSpec.TyreRear` (`CarSpec.cs:161`). No pressure, temperature, wear. | KL-018/PD-010 all targets ASSUMED placeholders (μ 1.0); KL-041/PD-011 track tyres < road tyre on road base; KL-016 camber; PD-012 load normalisation; KL-012 sign | P2 §6: data search, uncertainty register, provisional fit, calibration tests and graphs. Answer in §2.1. | Data (research), then everything grip-related |
| **Suspension** | Corner element = spring (wheel rate k·MR²) + helper + bump stop + linear damper (bump/rebound per axle) + ARB, force along the ground normal (`Vehicle.cs` corner loop, `fn = max(0, fk + cd·δ̇ + arb)` `:281`). No geometry (KL-014). Static loads, heave/pitch/roll match their oracles exactly (T-VD-1, T-VD-2, T-NUM-10). | KL-031 linear damper; no roll centres, no anti-dive (DB 0 ASSUMED); no ride height input | P2 §5.1 ride height, §5.2 damper clicks (bilinear, PM 7.8) | Unsprung DOF for high-speed damping and wheel hop |
| **Wheel and hub** | Wheel = spin DOF only, inertia 0.96 kg·m² ESTIMATED. **No unsprung mass DOF**: `UnsprungMassKg` is "recorded only" (`CarSpec.cs:194-195`); wheels are a point on the body. | PD-018 (P2 §5.8 not met); KL-019 point contact | PM 7.16 unsprung DOF with bump/road-profile tests | Changes the corner force path in `Vehicle.cs`: serialise after KL-047 and EBD |
| **Engine and drivetrain** | `sim/Powertrain/EngineModel.cs`: WOT table (linear interp), closed-throttle friction c0+c1ω+c2ω², torque = T_ct + u(T_WOT − T_ct), idle P-controller, limiter with hysteresis (`Vehicle.cs` step 8). Throttle first-order lag. Gearbox: SADEV 6, timed shifts, auto-blip, dog engagement as plastic impact. Clutch: stick/slip friction pair, capacity × (1 − pedal), slipping torque = capacity·sign (`Vehicle.cs:325`, `:968`). Driveline inertias 0 ASSUMED; efficiency folded into torque. | KL-048 clutch heat; idle droops to ≈808 rpm (KL-023); curve below 4000 rpm ASSUMED (ADR-027) | P2 §5.3 curves from components (PM 7.10); §5.4 clutch validation tests, heat | KL-047 diagnosis first (clutch slip is involved) |
| **Differential** | Sealed LSD as one stick/slip pair between RL/RR: capacity = preload + accel/decel locking × carrier torque (`Vehicle.cs:339`). Spool branch added at 21:23 (`:354`). | Values ASSUMED; no ramp-angle model; diff types gated (`diff_types_v1`) | PM 7.9 diff types (plate 1-way/2-way, spool) | Drift preset |
| **Brakes** | Torque = pedal × per-wheel max (`Vehicle.cs:344`): front 2000 N·m ESTIMATED, rear **670 N·m ASSUMED calibration** (hardware ≈1200, ADR-032 item 3). Stick/slip pair with static = kinetic capacity. Bias fixed (ADR-024). Handbrake capacity added at 21:23. No hydraulics, pad μ, temperature. | KL-032/PD-016 EBD stand-in; RT-4 +33 % (PD-014); rollback PD-002 | P2 §5.5 torque from hardware + distribution (PM 7.13); EBD | Hardware data (most UNKNOWN in DB) |
| **ABS** | **None.** No ABS, EBD or slip control in `sim/` or `godot/` (grep: no hits). DB text says "modelled active … ASSUMED" (contradiction, PD-015). ADR-024: hardware present VERIFIED (RR-012); Cup calibration UNKNOWN. | RT-4 +33 % | P2 §7: investigate first (§2.2 below), then EBD, then ABS | EBD, tyre calibration, KL-047 (slip signal at low speed) |
| **Steering** | Kinematic steer, steer = cmd × road-wheel lock; stage 1 parallel steer → T-NUM-9 full lock −11.59 % (PD-004). `WheelAngles` (Ackermann, inner lock, toe) added at 21:23 (`Vehicle.cs:588`), not yet active for stock at run B. Rim torque from kingpin moments (Mz + caster trail 0.044 m ESTIMATED + scrub 0.015 m) through ratio 15.5 (`SteeringTorque.cs`). No rack inertia, friction or EPS (UNKNOWN). | KL-030/PD-005 T-STR-7; KL-013 lock mapping | PM 7.5 geometry; T-STR-7 decision (§2.4) | — |
| **Force feedback** | Torque = substep mean of rim torque (`Vehicle.cs:178`) → `SimVehicleAdapter.StepTick` (`SimVehicleAdapter.cs:376-399`) → `ForceFeedback.OnSimTick` (`ForceFeedback.cs:93-98`) → `FfbProcessor` (road-detail split; at default `road_detail` 1.0 no filtering, `FfbProcessor.cs:67-70`) → SDL3 constant effect (`WheelHaptics.cs`), watchdog thread 150 ms. All on Godot's main thread (§2.5). | KL-028/PD-020 bursts; PD-021 never measured on the wheel; KL-027 input with FFB unverified | P2 §10: measure the old architecture **first**, then physics thread | Owner with the wheel; architect design |
| **Track geometry** | Mini, custom circuit (spline road `sim/Road/RoadSurface.cs`), Vale (1 m bicubic heightfield `HeightfieldGround.cs`, built by `tools/track/build_vale_pg.py`). Surfaces from maps (`sim/Surface/*`). | KL-038 J032 steep gore; KL-037, KL-026, KL-025 | P2 §11.1 fix J032 in the builder; validate with a scripted pass | Independent |
| **Collision** | **Only ground contact** (penalty springs at 4 corner points). Buildings are `MeshInstance3D` boxes (`ValeWorld.cs:598`); 1226 trees, 991 hedges as MultiMesh; no collision shapes anywhere in `godot/` (grep). Jolt is in the project but not used for the car. | KL-039, KL-044 (PD-024) | P2 §11.2: collision proxies + a body-vs-static contact model in the sim (architect decision: own contact in `sim/` vs Jolt query) | `Vehicle.cs` owner; threading design (who owns the world query) |
| **Telemetry** | Headless CSV `sim/Headless/TelemetryWriter.cs` via `tools/Mx5.Sim.Runner` and scenarios `tools/scenarios/*.json`; per-substep `StepDiagnostics` (slip, forces, brake/clutch/LSD torques, loads). Game: no recorder; time trial stores 5 m traces in `user://tt_reference.json`. | PD-038 no in-game recorder | Headless covers all P2 test telemetry; in-game recorder with the physics-thread snapshot | — |
| **Test infrastructure** | xUnit `tests/Mx5.Sim.Tests` (166 tests); Godot self-test in `godot/scenes/drive_test.gd` (111 checks); GDScript input test; plots `tools/plot_road_test.py`. No CI, no git. | PD-008 count instability with concurrent sessions; PD-003 masked assertion; 5 known failures | Regression baseline (this folder); expected-count check; one build owner at a time | — |
| **Build and save** | `.NET` build via `Mx5Racing.sln`; Godot .NET editor. Saves in `user://`: `settings.json`, `controls.json`, `ffb_settings.json`, `camera_settings.json`, `garage_setups.json`, `garage_current.json`, `time_trials.json`, `tt_reference.json`. Saved setups: `sim/Garage/GarageSetupStore.cs` (name, selection, setup id). No exported build (config/track are `.gdignore`'d, ADR-008). | No build format version/migration beyond setup id; no build files yet (MA §8) | P2 Part 4 `BuildStore` (MA §8) with versioned schema and migration | MB stage 1 |
| **Directory structure** | As CLAUDE.md. Extra: `build/` = CMake output of the old C++ (537 MB), `physics/` old C++ (47 files), `research/`, `scripts/`. | `physics/` + `build/physics/` obsolete (see deletion proposal) | Approve deletion proposal | Owner approval |
| **Drift preset** | **Not present.** `config/garage/presets/` holds `cup_spec`, `cup_low_fuel_ballasted`, `road_stock`, `road_track_day`. Drift parts exist as data (`steering/angle_kit_65_analogue.json`, `differential/spool.json`, `plate_lsd_1way/2way.json`, `brakes/hydraulic_handbrake.json`) but are gated off. | Needs steer geometry, diff types, handbrake, per-axle tyres, camber; tyre placeholders make drift balance meaningless | Preset as a build (MA §12) + P2 §2.3 drift test environment and telemetry | MB 3, Cup tyre fit, KL-047 fix, clutch |
| **Race preset** | **Not present.** Parts data exist (`suspension/ohlins_70_40.json`, `fm_300_175`, `brakes/fm_little_big_brake_front`, `ecu/tune_n1_class`, `engine/bbr_turbo_stage1_class`, aero `cup_as_delivered`). | Needs aero, bilinear dampers, EBD, ride height, engine curve composition | Preset + P2 §2.4 comparison tests (same track, weather, procedure) | MB 3, EBD, damper, ride height, tyre fit |
| **Setup interface** | Garage screen `godot/ui/menus/garage_screen.gd` on `GarageBridge.cs` → `GarageService`: categories, options, estimates flagged with ranges, legality errors, named setups; Cup ARB/fuel/ballast only (ADR-033). No units/range/increment per setting, no component attribution, no per-category sections as P2 §3.3. Setup schema files `config/garage/setup/*.json` exist (MB stage 1), UI not wired. | P2 §3.2 fields missing | Data-driven setup screen from the setup schema; validation before physics; reset; save to build | MB stage 1 schema; capability gating |
| **Build management** | Named setups only (save/load/delete). No build id, duplicate, rename, compare, restore-stock button, or version/migration. Stock identity proven in code: TModStock1/2/3 bit-identical (214 CarSpec leaves). | P2 §4 features 2, 3, 7, 9, 10 missing | `BuildStore`, `BuildAnalyzer` (MA §8, §11) | MB stage 1 |

---

## 2. Specific questions

### 2.1 Why does the road tyre have more grip than the Cup tyre? (P2 §6.2)

**Short answer:** at the tyre-model level the two are almost identical; the inversion is a **reference problem in the garage ratios**, plus a car-dependent normalisation. Neither tyre has measured data.

Traced numbers (DB values, both files):

| Parameter | Cup slick (`mx5_cup_2026.json`) | Road OE (`nd2_road_club_6mt.json`) |
|---|---|---|
| μx0, μy0 | 1.0 / 1.0 **ASSUMED** | 1.0 / 1.0 **ASSUMED** |
| load sensitivity x/y | −0.1 / −0.1 ASSUMED | −0.1 / −0.1 ASSUMED |
| nominal load F_z0 | 2752 N ASSUMED (RR-001, = car static corner load) | 2790 N ASSUMED (RR-005, = car static corner load) |
| stiffness K_x/F_N, K_y/F_z0 | 20 / 20 ASSUMED | 20 / 20 ASSUMED |
| peak slip κ / α | 0.10 / 0.10 rad ASSUMED | same |
| sliding ratio | 0.8 / 0.8 ASSUMED | same |
| load clamp | 5850 N ASSUMED | 7355 N ASSUMED |
| width | 0.200 m ASSUMED | 0.205 m ESTIMATED (trail only) |

1. **The tyre model (MX5-T1).** μ(F_N) = μ0·(1 + p·(F_N − F_z0)/F_z0) (`Mx5T1.cs:86-88`). At the same load the road tyre is ahead by only (2790 − 2752)/2790 × 0.1 ≈ **+0.14 %** (F_N 2752 N: road 1.00136, Cup 1.00000; at 3500 N: 0.9746 vs 0.9728). Above 5850 N the Cup tyre clamps and the road tyre does not, which matters only at extreme load. Stiffness, peak slip, shape, combined slip and force limit are the same. So **"more grip" does not come from the force model**. It comes from the same placeholder μ = 1.0 given to two very different tyres. Their real order is the opposite (slick > road), but the project has no number for either.
2. **The garage ratios (the visible inversion, KL-041).** The R-compound and 200TW components scale the **base car's** μ by ratios measured against the Cup slick: R-comp ×0.96, 200TW ×0.92 (μy) / ×0.93 (μx), all ESTIMATED from lap-time ratios (RR-110…113) (`config/garage/components/tyres/r_compound.json`, `tw200.json`, `reference_base: cup_2026`). `oe_road_summer.json` has **no effects**, so on the road base it keeps the road DB's μ 1.0. On the road base a 200TW therefore gives 0.92, an R-compound 0.96 and the OE road tyre 1.00: track tyres rank below the road tyre. The ratios are applied to a base whose absolute μ was never put on the same scale as the slick's.
3. **Normalisation (P2 §6.2 "normalisation").** F_z0 is the car's static corner load, not a tyre property. The same tyre therefore has a different μ(F_N) on a different car, and mass changes (ballast, fuel) do not move F_z0 because it is a DB value (PD-012).
4. **Evidence of the absolute level (not a fix).** RT-4 (road base, μ 1.0, no ABS) stops in 45.37 m against the B1 reference of 34.1 m. RT-2 is wheelspin-limited. The road placeholder is not obviously *too high*. This supports, but does not prove, that the problem is the Cup slick's placeholder being too low, not the road tyre's being too high. Deciding that needs data (P2 §6.1). No value is proposed here.

**Required (P2 §6):** give every tyre its own F_z0, put OE road, 200TW, R-comp and slick on one scale from evidence (RR-059 skidpad/braking for OE; Cup C1/C2), and write an uncertainty register. Do not scale a single tyre to restore the order.

### 2.2 Does any ABS exist? And the 60–0 discrepancy (P2 Part 7)

- **No.** There is no ABS, EBD or slip control in the code (grep over `sim/`, `godot/`, `tools/`, `tests/`). The only mention is a test message (`RoadTestValidationTests.cs:163`, "no ABS in the sim"). The DB's `brakes.abs_active` text "modelled active, OEM-like four-channel logic" (ASSUMED) is **not true of the code** (PD-015). The hardware is VERIFIED present on 2025-MY Cup cars (RR-012, ADR-024); whether it is active in race trim, and with which calibration, is UNKNOWN (open question to Flis, ADR-024).
- **RT-4 as run:** road base, 26.82 m/s in 3rd, clutch down, brake pedal 1.0 with a 0.05 s ramp. Result 45.37 m in 3.31 s (mean 7.93 m/s² = 0.81 g) against 34.1 m (1.075 g mean). Ratio 1.330.
- **Hand check (hypothesis, to be confirmed by the P2 §7.1 matrix).** At 0.8 g, m = 1138 kg, h = 0.470 m, L = 2.309 m: load transfer ≈ 1830 N, so front ≈ 3800 N and rear ≈ 1760 N per wheel. The front capacity μF_N·r ≈ 1.0 × 3800 × 0.303 ≈ 1150 N·m is far below the 2000 N·m commanded, so the **fronts lock**. The rear capacity ≈ 530 N·m is below 670 N·m, so the **rears lock too**. With all four locked, MX5-T1 gives the sliding ratio 0.8 (ASSUMED) × μ. An all-locked stop from 26.82 m/s at ≈0.8 g is ≈ 45.9 m, which matches the 45.37 m measured. A perfect-slip stop at μ 1.0 would be ≈ 36.7 m (+0.05 s ramp ≈ +0.7 m).
  - **Likely split of the +33 %:** about **¾ from wheel lock with no ABS** (45.4 → ≈37 m) and about **¼ from the μ level** (≈37 → 34.1 m).
  - **Secondary contributors to check:** the sliding ratio 0.8 (ASSUMED), load sensitivity, the reference itself (B1 magazine test, tyre/temperature/surface unknown), and the rear calibration (KL-032).
  - **Numerical instability is unlikely:** T-NUM-2 braking converges (0.009 % at 1/1920 s) and T-NUM-12 shows no chatter.
- **Required order (P2 §7):** (1) ABS-off matrix with per-wheel lock flags, κ′, F_x, brake torque, deceleration (headless, telemetry already available in `StepDiagnostics`); (2) an "ideal slip" bound run (brake torque limited to tyre capacity, a test-only driver, not car physics); (3) EBD/distribution from hardware (PM 7.13); (4) ABS only after (1)–(3), and only as ASSUMED behaviour with UNKNOWN calibration, per ADR-024. Do not change the 34.1 m reference.

### 2.3 Where is KL-047 likely to come from? (hypotheses, ranked)

Observed (KL-047, road_test_results.md): below ≈3 m/s, with the clutch slipping (engine decoupled), driven-wheel spin oscillates at ≈15 Hz between ≈0 and 20 rad/s when the drive torque is modulated by the throttle-feathering driver.

| Rank | Hypothesis | Evidence for | Test that separates it |
|---|---|---|---|
| **H1** | **Damping valley of the wheel + tread torsional mode.** The lagged-slip equation σκ̇′ = ΩR_e − V_cx − \|V_cx\|κ′ gives a mode with ω_n = R_e√(K_x/(σI_w)) and ζ_relax = \|V\|/(2σω_n). T-NUM-11 measures exactly this: ω_n 134 rad/s, ζ 0.247 at 19.9 m/s. The low-speed damping adds ζ_ls = 0.5·(1 − smoothstep(V/3 m/s)) (`Mx5T1.cs:192-204`, DB `low_speed_damping_ratio` 0.5 and `low_speed_blend_speed` 3 m/s, both ASSUMED). Total ζ(V) ≈ V/(2·0.3·134) + 0.5(1 − smoothstep): **≈0.15 at 2 m/s, ≈0.07 at 2.5 m/s, ≈0.04 at 3 m/s, ≈0.05 at 4 m/s**. A lightly damped band appears right where the oscillation is seen. ω_n ≈ 20 Hz at static rear load, lower at lower load; the observed ≈15 Hz is in the same range. | Frequency and speed band match; with the clutch slipping the engine inertia is removed, so only the wheel inertia is left | Open-loop torque step and sine sweep at 0.5, 1, 2, 2.5, 3, 4, 5 m/s, clutch slipping vs locked; fit ζ(V) and compare with the formula |
| **H2** | **Driver-in-the-loop instability.** The feathering driver feeds back the slip signal with a delay, so the controller itself can make a limit cycle. | KL-047 was only seen with that driver; full-throttle launches are fine | Repeat with fixed open-loop throttle profiles; if the oscillation stops, H2 is at least partly the cause |
| **H3** | **Slipping-clutch torque is bang-bang.** The kinetic clutch torque is ±capacity with its sign fixed at the step start (`Vehicle.cs:968`); static = kinetic capacity. With modulated throttle, the engine speed crossing the gearbox speed flips the sign → torque pulses at the stick/slip switching rate | Clutch is slipping in all observed cases | Log clutch Stuck/Dir per substep; repeat with clutch locked (gear engaged, no slip) |
| **H4** | **Low-speed deflection clamp (KL-021).** \|κ′\| ≤ μF_N/(K_x w) is a hard clamp applied after each substep (`Vehicle.cs:496`): a non-smooth limit that can turn a resonance into a sawtooth | Acts only below v_low, where KL-047 lives | Toggle `tyre_low_speed_deflection_limit` in a test-only settings copy |
| **H5** | **LSD stick/slip between RL/RR.** Preload capacity is small at low torque, so the pair alternates stuck/slipping with an alternating sign | Rear axle only | Log LSD Stuck per substep; repeat with a test spool (now in code) |
| **H6** | **Rolling-resistance tanh slope left out of the implicit slope.** My = −f_r F_N R_0 tanh(ΩR_e/0.1) (`Mx5T1.cs:220`) has slope ≈30 N·m·s/rad, which is not in `DTauDx`. Explicit, but dt·k/I ≈ 0.016, so stable | Weak | Same open-loop runs near Ω = 0 |

The order is a judgement for the investigation, not a finding. All tests must log every substep (1920 Hz) as P2 §8.2 requires. Fixing H1 must not be done by "arbitrary wheel-speed damping" (P2 Part 8). The candidates are a physically argued low-speed tyre transient (tyre-engineer) or a smaller v_low, checked against T-NUM-9/11.

### 2.4 What the rollback and "wheel goes light" tests actually measure

**T-NUM-9 `TNum9_StopWithoutRollingBack`** (`tests/Mx5.Sim.Tests/NumericsTests.cs:297-327`):
- Conditions: stock Cup car, flat ground z = 0 (no slope), start at 15 m/s in **neutral** (gear 0), brake **step to 0.5** at t = 0 and held, 8 s (1920 ticks) at 240 Hz × 8, no throttle or steering.
- "Stop" instant = first tick when the CG velocity X ≤ 0. Because of pitch, this is not the moment the wheels stop.
- It measures (a) backward wheel rotation after that instant × R_e, (b) how far the ground point between the axles moves back, (c) where it rests, (d) the maximum speed in the last second.
- Asserts: rollback < 1 mm (**5.687 mm, FAIL**); speed in the last second < 1e-3 m/s (8.5e-10, pass); rock-back < 20 mm (**20.44 mm, would also FAIL**, masked by the first assert, PD-003).
- Physical reading: at 50 % pedal the rear holding torque is 0.5 × 670 = 335 N·m per wheel. 670 is the EBD stand-in calibration; the hardware is ≈1200. The brake pair uses static friction = kinetic friction. When pitch springs back and the stored tread deflection (κ′) releases, the reaction torque can exceed 335 N·m, and the rear brakes slip for a moment.
- So the result mixes **brake compliance/calibration**, **tyre deflection release** and a **measurement definition** issue. It is not evidently numerical drift: the final speed is 1e-9 and the drift after settling is zero.
- The decision (P2 §9.1) needs the expected spring-back torque computed against the holding torque and the instant redefined (all four brakes stuck). Proposed in `Task_Register.md` T-09.

**"Wheel goes light", T-STR-7 car** (`SteeringTorqueTests.cs` `TStr7_RimTorquePeaksBeforeFrontAxleForce`):
- **This is not a wheel-load test.** It is a steering-torque timing test: a steer ramp 0 → 0.30 over 8 s at ≈20 m/s, with a speed-holding throttle.
- Asserts: (1) the peak restoring rim torque comes before the front-axle F_y peak (passes: 3.98 s vs 4.47 s); (2) by the F_y peak the rim torque has fallen by more than 3 % (**fails: 0.7 %**).
- "Light" here means the *steering* goes light (falling aligning torque), the cue a driver feels before the front saturates. Since ADR-032 the caster trail of 0.044 m (ESTIMATED) dominates the pneumatic trail, so the drop is small. steering_geometry.md §5.2 predicted this.
- **P2 §9.2 describes it as a tyre-unloading test.** No test in the suite checks wheel unloading as a pass/fail criterion. The closest are `TVd7` ("contact lost: 0 corners") and the `d.Contact[i]` diagnostic.
- Recommendation: (a) the director decides the T-STR-7 criterion as a steering-feel question (whether the drop should exist at this trail, and how big), with brake-steering-engineer; (b) add a separate wheel-load test with a physically defined expectation (inside-front unloading in a steady turn and under combined braking/cornering, against a load-transfer oracle), as P2 §9.2 actually asks.

### 2.5 FFB threading and measured latency

- **Threading today.** One thread, Godot's main loop. Per rendered frame Godot runs `_physics_process` back-to-back ≈240/fps times (3.2 per frame at the owner's 75 fps vsync). Each call: `mapper.update(delta)` reads input (`drive_test.gd:293-301`) → `SimVehicleAdapter.StepTick` → `Vehicle.Tick` (8 substeps) → `ForceFeedback.OnSimTick` → `FfbProcessor.Step` → `WheelHaptics.Send` (SDL3 effect update, measured 0.018–0.023 ms per call in a scratch probe). The only other thread is the FFB watchdog (`WheelHaptics.cs`, 20 ms poll, zeroes the effects after 150 ms without an update).
- **Consequences:**
  - Commands leave in bursts of 3–4 within about a millisecond, then nothing for one frame (13.3 ms at 75 fps) (KL-028).
  - All ticks in one frame use **one input sample**, because Godot polls devices once per frame (PD-022).
  - A frame hitch stalls physics and FFB together.
- **Measured latency: none on hardware.** `LatencyStats` record "tick end → command issued" and "interval between commands", printed every 10 s and at exit (`ForceFeedback.cs:111-116, 139-145, 164`). They were never captured with the wheel connected: the wheel was unplugged in every session (TEST_RESULTS 2026-12-18; owner hands-on step 8 still open). No number exists in the repo. The tick-end → send path is in-call code, so it is expected to be sub-millisecond. The interval is expected to be ≈0 within a burst and ≈1 frame between bursts. These are **expectations, not measurements**.
- **Not to be "fixed":** the 0.3 m relaxation length adds a physical lag of σ/V (≈15 ms at 20 m/s), which belongs to the tyre.
- **P2 §10 order:** measure input → FFB latency, interval, jitter and missed updates on today's architecture with the TMX (owner), *then* design the physics thread (architect: snapshot double buffer, input sampling on the physics thread, FFB send on the physics thread), then measure again. The before/after rule (P2 §14) makes the first measurement a prerequisite.

---

## 3. Dependency graph

PNG: `Phase_2_Dependency_Graph.png` (same content). Arrow = "must come before".

```mermaid
flowchart LR
  subgraph P0[P0 audit and safety]
    BASE[Baseline snapshot + regression set]
    CPP[Old C++ deletion proposal]:::done
    MB12[MB stages 1-2 schema, MassComposer, catalogue]:::wip
  end
  subgraph P1[P1 core physical correctness]
    TYD[Tyre data search]:::res
    CUP[Cup tyre provisional fit + uncertainty]
    ROAD[Road tyre audit / comparable assumptions]
    K47D[KL-047 diagnosis]
    K47F[KL-047 fix + regression]
    BRKI[Braking investigation 60-0 matrix]
    EBD[Brake-force distribution / EBD]
    ABS[ABS model + tests]
    DEC[Test decisions: rollback, T-STR-7]
    USP[Unsprung DOF]
  end
  subgraph P2[P2 modification physics]
    MB3[MB stage 3 per-axle tyres, toe, Ackermann, aero]:::wip
    RH[Ride height]
    DMP[Damper clicks]
    ENG[Engine curves]
    CLU[Clutch + heat]
    DIFF[Diff types]
    TP[Tyre pressure]
    TT[Tyre temperature + cooling]
    CAM[Camber terms]
  end
  subgraph P3[P3 configurations]
    STK[Stock config]
    DRF[Drift preset]
    RAC[Race preset]
    DTE[Drift test environment]
    RCT[Race comparison tests]
  end
  subgraph P4[P4 user-facing]
    SET[Setup screen]
    BLD[Build management]
    EST[Performance estimates]
  end
  subgraph P5[P5 infrastructure]
    FFBM[FFB latency baseline on wheel]
    THR[Physics thread + FFB channel]
    TTR[TT reference per setup]
    J32[J032 junction fix]
    COL[Building/tree collision]
  end
  CMP[P6 compatibility, custom builds]
  BASE --> K47F & EBD & ABS & USP & MB3 & CUP & THR & DEC
  TYD --> CUP --> ROAD
  CUP --> ABS & TP & CAM & DRF & RAC
  K47D --> K47F --> CLU & ABS
  BRKI --> EBD --> ABS
  BRKI --> DEC
  MB12 --> MB3 & RH & STK & SET
  USP --> RH & DMP & TP
  TP --> TT
  MB3 --> DRF & RAC
  DIFF --> DRF
  CLU --> DRF
  CAM --> DRF
  ENG --> RAC
  EBD --> RAC
  DMP --> RAC
  RH --> RAC
  STK --> DRF & RAC & EST
  DRF --> DTE
  RAC --> RCT
  SET --> BLD --> EST
  BLD --> TTR
  FFBM --> THR --> COL
  BLD --> CMP
  SET --> CMP
  classDef done fill:#9ad19a
  classDef wip fill:#f6d36b
  classDef res fill:#e9c7f2
```

### 3.1 Independent vs dependent tasks

**Independent (can start now, disjoint files):**
- Baseline snapshot and regression script
- Tyre data search (research only)
- KL-047 diagnosis tests (new test file + scenarios; reads the sim, changes nothing)
- Braking investigation matrix (new test file; reads the sim)
- Test-decision write-ups (docs)
- FFB latency baseline (owner + wheel; no code)
- J032 junction fix (track tools/data)
- C++ deletion (approval only)
- Time-trial reference per setup (Godot time-trial files only; needs only the existing setup id)

**Dependent:**
- Cup fit ← data
- KL-047 fix ← diagnosis
- EBD ← braking matrix
- ABS ← EBD + tyre fit + KL-047 fix
- Unsprung DOF ← baseline; serialised in `Vehicle.cs` after KL-047 and EBD
- Ride height / damper clicks / tyre pressure ← unsprung DOF (dampers and pressure need vertical wheel dynamics; static ride height needs only MB stage 1)
- Presets ← MB 3 + the physics they need
- Setup screen ← setup schema
- Build management ← setup screen schema + build store
- Estimates ← build management + stock
- Physics thread ← FFB baseline
- Collision ← thread design (who owns world queries) + `Vehicle.cs`

**Hotspot:** `sim/Model/Vehicle.cs` is needed by KL-047 fix, EBD/ABS, unsprung DOF, MB stage 3, collision and the physics thread. These **cannot run in parallel**.

### 3.2 Proposed work order (changes to P2 §12, each justified)

| # | Change | Justification |
|---|---|---|
| 1 | **Add to P0: a snapshot of the stock baseline before any further physics change** (zip or `git init` + first commit, owner's choice), and the regression set in `Regression_Baseline.md` | Not a git repo. `mod-build-core` was changing stock-path physics (aero, Ackermann) during this audit. Without a snapshot, "stock must remain the reference" (P2 §2.2) cannot be proven afterwards. |
| 2 | **Move brake-force distribution / EBD (P2 §5.5) from P2 into P1**, before ABS | ADR-034 item 4 already makes EBD a prerequisite. The 60–0 and rollback questions both depend on the rear-torque calibration (KL-032). |
| 3 | **Move the FFB latency *measurement* into P1** (owner session); the threading *implementation* stays P5 | P2 §10.4 and §14 need before/after numbers. "Before" must be measured on today's architecture before anything changes it. It costs an owner session, no code. |
| 4 | **Unsprung DOF: specify in P1, implement after KL-047 fix and EBD** | It rewrites the corner force path in the same `Vehicle.cs` substep; the KL-047 and braking investigations need a stable model to measure against. |
| 5 | **Start tyre data research immediately, in parallel with everything** | It is the long pole (external data) and gates ABS validation, presets and estimates. Research touches no code. |
| 6 | **Allow J032 and TT-per-setup any time** (from P5) | Disjoint files (track tools, Godot time-trial). TT-per-setup only needs the setup id that already exists. |
| 7 | **Let MB stages 1–3 (in progress) finish before P1 code lands in `Vehicle.cs`**, then freeze `Vehicle.cs` to one owner per package | Avoids two writers in one file (CLAUDE.md session rule); MB 3 is already half-done there. |

### 3.3 Parallel work packages (disjoint files)

| WP | Content | Owner agents | Files it may touch | Can run with |
|---|---|---|---|---|
| WP-0 | Baseline snapshot, regression script, expected-count check | testing-engineer | `docs/phase2/`, new `tests/Mx5.Sim.Tests/RegressionBaselineTests.cs`, snapshot outside the repo | all |
| WP-1 | Tyre data search, uncertainty register, fitting approach (no sim change) | tyre-engineer, technical-researcher, obsidian-research | `docs/research/`, `docs/phase2/Tyre_Calibration_Report.md`, `tools/tyre_fit/` (new) | all |
| WP-2 | KL-047 diagnosis: open-loop low-speed tests and plots | tyre-engineer, simulation-engineer, testing-engineer | new `tests/Mx5.Sim.Tests/LowSpeedStabilityTests.cs`, `tools/scenarios/kl047_*.json`, `docs/phase2/KL-047_Investigation.md`, `docs/phase2/Low_Speed_Stability_Tests/` | all (read-only on `sim/`) |
| WP-3 | Braking investigation matrix | brake-steering-engineer, testing-engineer | new `tests/Mx5.Sim.Tests/BrakingInvestigationTests.cs`, `tools/scenarios/brk_*.json`, `docs/phase2/ABS_and_Braking_Investigation.md`, `Braking_Test_Results/` | all (read-only on `sim/`) |
| WP-4 | Test decisions write-up (rollback, T-STR-7, wheel-load test spec) | testing-engineer, suspension-engineer, brake-steering-engineer | `docs/phase2/Physics_Test_Decisions.md` only, until the director decides | all |
| WP-5 | FFB latency baseline + threading design | software-architect, godot-developer (+ owner) | `docs/phase2/Force_Feedback_Threading_Design.md`, `Force_Feedback_Latency_Results/`; code later: `godot/scripts/ffb/*`, `SimVehicleAdapter.cs`, the tick loop in `drive_test.gd` | all |
| WP-6 | J032 fix + collision proxies (visual side) | godot-developer, python-developer | `tools/track/build_vale_pg.py`, `track/terrain/*`, `godot/scripts/track/ValeWorld.cs`, `docs/phase2/Track_Collision_Improvements.md` | all except the sim-side collision |
| WP-7 | TT reference per setup | godot-developer | `godot/scripts/track/time_trial.gd`, TT parts of `drive_test.gd` (coordinate with WP-5 on `drive_test.gd`) | WP-5 by agreement |
| WP-8 | MB stages 1–3 (in progress) | mod-build-core | `sim/Garage`, `sim/Parameters`, `config/garage`, MB tests, **currently `Vehicle.cs`** | WP-0…6 |
| Serial in `Vehicle.cs` after WP-8 | KL-047 fix → EBD → ABS → unsprung DOF → ride height/dampers/pressure → collision contact | csharp-developer (single owner) | `sim/Model/*`, `sim/Tyres/*` | — |

---

## 4. Priority 0 checklist (P2 §12)

| Item | State |
|---|---|
| Inspect the existing implementation | Done (this document) |
| Establish current status | Done: §0 test runs, §1 table, PD register |
| Dependency graph | Done (§3, PNG) |
| Preserve existing working code | **Not met yet**: no VCS, no snapshot (Risk R-01). Recommended first action. |
| Identify regression tests | Done: `Regression_Baseline.md` |
| Investigate the old C++ folder without deleting | Done: `Old_Cpp_Folder_Deletion_Proposal.md`; nothing deleted or moved |
