# Development log

## 2027-01-02: suspension movement and wheel lean (package 2.4, ADR-324)
- The MX-5s' wheels follow tables of camber, toe, track and carrier turn; roll centres, anti-dive and anti-lift come out of that by themselves. Tyres pull and grip by their lean. The road car got the springs of the 2.0 litre car and its tyre was fitted again. Physics version 4.
- Learned: with each wheel on its real way, one equation replaces four correction terms (roll centre, jacking, anti-dive, anti-squat), and a single test by hand for each shows that it is right.
- Learned: the published anti-lift changes braking in a bend more than anything else here. It keeps the inside rear wheel on the road, so the Cup car no longer swings round as it did.
- Learned: the estimates decide understeer, hardly grip or lap time. So the road car's understeer (0.2 to 1.2 °/g) is the figure to ask a driver about.
- Learned: a wheel that leans pulls sideways also when the car stands, and a parked car then creeps. Real tyres only pull as they roll.
- Learned: a linear law for lost grip (1 − p·λ²) goes negative on a drifting car's inner wheel; as a fraction it cannot.
- Learned: about 90 mistakes put into the model one at a time found @@GAPS@@ gaps in tests that had all passed. Energy over seconds hides a missing force of a kilowatt; energy over one step does not. Data that are the same front and rear cannot show a mix-up, so one test now makes them differ.
- Learned: the merge with the older MX-5s showed that a generated file can go stale without any conflict: the catalogue test found a part that changed something it did not list.

## 2027-01-02: wheels with mass on springy tyres (package 2.3, ADR-323)
- Each wheel moves with its own mass between suspension and tyre; tyres can read the road over their length; wheel speeds and lagged slips are taken at the middle of the step. Nothing refitted.
- T-NUM-11 passes for the first time since 2026-12-18.
- Learned: a wheel that slides straight up and down in the body lets side grip lift a leaning car (33 mm on the road MX-5), so the path needs its roll centre from the start.
- Learned: 15 tests changed. Most had hand sums for weightless wheels. Two had measured the wrong thing: the test of when the inside front wheel lifts, which passed while the car lay on its roof, and the garage's skid pad, which read a spinning car. Both now check that the car is still cornering.
- Learned: `State.Hash()` changes as soon as the state gets a new field, so `tools/physics_compare` now compares the old values one by one.
- The kerb load depends on a stiffness nobody has measured for these tyres; the range is stated instead of a single figure.
- Two independent reviews found no error in the equations or the car data, but 12 mistakes that no test would have noticed (data that never reaches the model, fuel, the wheel solve). Learned: a test that takes its expectations from the loaded car cannot see a loading mistake; one test now reads the cars' files itself.
- GitHub's race check failed with the new physics. The cause was an old fault of the computer drivers: with spinning wheels they changed up at walking pace, which the old, less exact wheel solve had missed by 1 % of the revs.
- Learned: writing a sum in another order changed the last digit of one length and with it every fingerprint of eight cars. The bench's fingerprints showed it at once; put back, only kerbs and three cars' laps differ.

## 2027-01-02: the vehicle model in parts (package 2.2, ADR-322)
- `Vehicle.cs` went from 1126 to 333 lines; eight parts and a shared work object took the rest. `CarSpec` and its reader are split the same way.
- Results bit-identical for every car; a substep takes 10 to 17 % less time.
- Learned: the bench does not touch damage, rain, fuel, four-wheel-drive options or test loads, so `tools/physics_compare` was added for those.

## 2027-01-02: measuring bench and physics version (package 2.1, ADR-321)
- `Mx5.Sim.Runner bench --write`: 13 cars in about 85 s, two runs identical. Road ND2 agrees with the hand-run figures of the audit.
- Laps and ghosts carry a physics version; older laps are kept and not ranked.
- No physics changed.


## 2026-12-26: modification research (no game code changed)
- The owner's specification: research, document, validate, implement last. A Mods screen had been started that day; it was stopped before any code was written (plan kept in `research/modifications/notes/`).
- `research/modifications/`: 622 modifications for the NA, NB, NC and ND from 982 sources, stock specifications of all four generations, and the six deliverables. `tools/research/` checks and builds them.
- Checks: every published figure must be in a quote of its source; 2,364 quotes compared with the live pages, no mismatch; three independent reviews, 112 findings, all dealt with.
- Learned: copying was reliable (1 wrong in 221 sampled figures), the text around the figures was not. Shared sentences pasted over a group of parts were the main source of errors.
- Found in the current game: the garage turbo carries the figures of the 160 PS engine's kit. Not changed; see `VALIDATION_REPORT.md` section 5.
- Not run: `dotnet test` and the game self-test after this work, because no game file changed (both matched the known results before it).


## 2026-12-25: week 1 alpha (v0.1.0-alpha)
- World, car, reverse, wheel set-up and launcher: see `CURRENT_STATUS.md`.
- Ride smoothing first broke `ValeSurfaceMatchesRoadDataOnRoadCentreLines` (median 0.033 m): the road files still listed the design heights. They now list the built surface.
- Smoothing the road profiles did not remove the bumps; they came from blending overlapping roads on the 1 m grid, so the finished grid is smoothed instead.
- Tested at cb1eae6 in a clean clone: physics 256/258 (known failures T-NUM-11 and T-NUM-9 slow full lock), game self-test 0 failures, input layer 107/107.


## 2026-12-24: aero drag in the car (session phase2-fixes; director job 2, ADR-034 item 3)
- `Vehicle` step 6 applies F_D = −½ρCdA|v_x|v_x along x_B at the DB drag height (= CG, ASSUMED), with ρ from `SimSettings`. The force goes into the energy bookkeeping and into `StepDiagnostics.AeroDragN`. No lift.
- Road `aero.drag_area_CdA`: UNKNOWN → 0.7 ASSUMED (range 0.58–0.85; no published ND C_D or frontal area found).
- New `AeroDragTests` (AERO-1..5). CT-1/CT-2 hand calcs include drag. Isolation tests run with drag off. Two regression pins moved.
- `dotnet test` 222/218 pass (4 known or for decision); Godot build OK; `--selftest` PASSED (0 failures).
- Results: CT-2 now passes (64.10 m/s); RT-1 96.34 mph and RT-3 14.288 s both inside A1.
- Open: T-TC-13 road fails (60-0 33.76 m vs 34.14 ± 0.30); not refitted, for the director.
- The parked mod-build draft (`mb_stage3_parked`) was reviewed and its drag part reused (drag only, ρ from settings, not the spec copy). Its lift path and the other parked features were not taken.


## 2026-12-24: R-047-1 diagnosis after the tyre fit (session phase2-fixes; director job 1)
- Added the report-only test `R047_1_Diagnosis_ReportOnly`. It runs a μ_x sweep, a K sweep including open loop, substeps 8/16/32, and binned HP energy with throttle, clutch and LSD state.
- Finding: the 0.357 rad/s is a single throttle cut by the lagged-slip K = 10 test driver after a rear spin-up. It is not a car defect and not the clutch-locked mode.
- R-047-1 is left failing. Proposed guard change in KL-047; director to decide.


## 2026-12-21: Phase 2 Stage D, road-car ABS (session phase2-fixes; ADR-036.2)
- `Vehicle.cs`: each brake is capped at R_e |F_x0(κ_t)| with κ_t = 0.8 κ_peak (ASSUMED) above the 2 m/s cut-out. Gated by `brakes.abs_enabled`: road 1 (VERIFIED, RR-179), Cup 0 (ASSUMED off, race-trim status UNKNOWN). `StepDiagnostics.AbsLimited`.
- RT-4 is 39.86 m (ratio 1.169), 2.3 % over the ideal limiter. R-047-1 now runs on the κ′ driver (director). ADR-036 addendum recorded.
- Learned: the DB loader rejects a value on an UNKNOWN entry, so "Cup ABS off" is tagged ASSUMED and the notes keep the UNKNOWN status.


## 2026-12-21: Phase 2 Stage C, test clean-up (session phase2-fixes; ADR-036.3–5)
**Done**
- T-NUM-9 stop split into 9a (numerical hold), 9b (pedal 1 no slip), 9c (pedal 0.5, promoted after EBD); rock-back unmasked with a derived limit.
- T-STR-7 3 % drop → report only; timing kept.
- `WheelLoadTests.cs`: W-1…W-4 with a roll/pitch-stiffness oracle; all pass.

**Learned / decided**
- The "+1 s" hold window in Physics_Test_Decisions §1.5 did not match the probe that produced its numbers (8 s → 30 s). At +1 s the spring-back is still settling.
- The sim's wheel loads match the geometry-free oracle to ≤ 2.3 % (steady) and ≤ 1.5 % (trail braking); lift a_y is −2.4 %.

**Next**: stop and report to the director before Stage D (ABS, road car) and E (unsprung DOF).


## 2026-12-21: Phase 2 Stage B, EBD (session phase2-fixes; ADR-036.2)
**Done**
- `Vehicle.cs`: EBD cap on each rear service brake, R_e |F_x0,rear(κ̄′_front)| above a 2 m/s cut-out (PHYSICS_MODEL §7.13a). `StepDiagnostics.EbdLimited`.
- DB (both bases): `brake_torque_max_rear_per_wheel` (670 N·m calibration) removed; the solver reads `brake_torque_hardware_rear_per_wheel` (1200). New `ebd_enabled` (Cup ASSUMED, road VERIFIED RR-179) and `ebd_cutout_speed` (ASSUMED). `abs_active` → "not modelled". RR-179 registered. KL-032 closed, KL-055 opened.
- Tests: R-BRK-1, EBD cut-out identity; surface locked-wheel test runs EBD off; RT-4 pin moved.

**Learned / decided**
- At pedal 0.3 the Cup already brakes at ≈ 0.56 g. There the hardware rear/front torque ratio (0.6) is above the rear/front load ratio (0.58), so EBD trims the rear slightly at almost every pedal.
- EBD alone does not shorten RT-4: without ABS the fronts lock, and the rears may only follow the locked fronts' slip.
- A second session runs `dotnet test` on the shared `bin/`; use `--artifacts-path build/...` to avoid the lock.

**Next**: Stage C (test clean-up).


## 2026-12-21: Phase 2 Stage A, KL-047 fix F-1 (session phase2-fixes; ADR-036.1)
**Done**
- `Mx5T1.cs`: the longitudinal low-speed damping (faded over 0–3 m/s) is replaced by a non-fading carcass damper F = c_xd(ΩR − V − |V|κ′) = c_xd σκ̇′; slopes into DFxDOmega and DFxDKappa. Lateral low-speed damping unchanged.
- New DB key `tyre.carcass_damping_ratio_long` 0.5 ASSUMED (both bases), with VEHICLE_SPECIFICATION and RESEARCH_REGISTER entries (technical-researcher role, approved by ADR-036.1).
- `Vehicle.cs` step 6a: the body uses the damper at the solved tread rate. Without it, the body speed update after the wheel block gave a first-order bias c_xd·a·dt (T-NUM-2 braking 0.21 %).
- Tests R-047-1/2/3/5; T-NUM-11 oracle re-derived; RT-4 pin moved.

**Learned / decided**
- The model part of KL-047 is fixed (no damping valley; sim = discrete oracle within 2 %). With an unfiltered wheel-speed slip driver a small 17.5 Hz residual remains, a controller effect (F-2).
- Measuring heavily damped modes needs a short fit window; the old 0.3 s window was dominated by the slow speed trend.

**Next**: Stage B (EBD).


## 2026-12-20: Stage 1 road-test checks and standing-start diagnosis (sub-session stage1-roadtest)
**Done**
- Road-test harness in `sim/Headless/`: `RoadTest.cs` (optional `road_test` block in scenario files; launch driver that holds the launch rpm by clutch slip until lock-up; shift at an rpm or on the limiter; 1-ft rollout, trap speed, clutch heat, per-tick samples; a test-only diagnostic drag load), `RoadTestSuite.cs` (launch sweep, best run, base spec via the garage), `PointMassLaunch.cs` (independent M2 hand calc). The runner prints the sweep and writes traces when a scenario has a `road_test` block.
- Scenarios CT-1, CT-2, RT-1/RT-3, RT-2, RT-4 in `tools/scenarios/`. xUnit tests in `RoadTestValidationTests.cs` (9 tests). Plot `tools/plot_road_test.py`. Write-up `docs/research/road_test_results.md`.
- Results: CT-1 PASS (sim +1.5…2.0 % vs hand calc; Cup 0–60 6.50 s, 6.08 s with rollout). CT-2 **FAIL** (67.9 m/s > 65.3: no aero). RT-1 trap 102.5 mph PASS ±10 %, FAIL ±5 %. RT-3 14.56 s PASS. RT-2 6.47 s (6.12 s shifting on the limiter) and RT-4 45.4 m reported only.

**Learned / decided**
- The 7.0 s "slow standing start" was not a physics bug. It came from the auto-clutch driver aid (≈ 2 800 rpm launch, 0.7 s on the Cup), a 2→3 shift at 59.7 mph from the 7 450 rpm rule (0.35 s, road), road-tyre wheelspin on the placeholder tyre with a non-feathering driver (≈ 0.57 s more than the hand calc), and rotating inertia (0.3–0.6 s), which the reference note's estimate left out.
- A slip-limited (throttle-feathering) driver failed twice: below 3 m/s with the clutch slipping, the wheel/tyre mode oscillates at ≈ 15 Hz (KL-047). Dropped, reported.
- The sim has no aero (KL-046). That is the only reason CT-2 fails and RT-1 misses 5 %.

**Next**: director decisions on P-RT-1…7 (road_test_results.md §4); road tyre calibration and aero before RT-2 and RT-1 can meet 5 %.

## 2026-12-20: menus, settings, garage UI, time-trial UI, QoL, polish (sub-session ui-menus)
**Done**
- New `Game` autoload (`godot/game/game.gd`): screen stack, flow (menu → map → loading → drive), pause, persistent ForceFeedback node paused on every transition, toasts, screenshots, `--ui-shots=DIR` tour. Main menu scene is now the project's main scene; dev args (`--perf`, `--shot`, `--spawn`, `--tt`, ...) still go straight to driving.
- Screens under `godot/ui/menus/` (main, map select, loading, pause, teleport, settings with 6 tabs, garage, records, credits) on one theme (`godot/ui/ui_theme.gd`). Settings in `user://settings.json`, controls in `user://controls.json` + `user://keybinds.json`, setups in `user://garage_setups.json`, current car in `user://garage_current.json`.
- `GarageBridge.cs` wraps `GarageService` for GDScript. Adapter accessors (flagged "ui-menus" in `SimVehicleAdapter.cs`): `RevLimitRpm`, `UseSpec(CarSpec)` (rebuild the Vehicle, re-attach the same ground). `ValeWorld.Build` split into steps for the loading bar. No physics change.
- HUD rewritten: cluster with shift lights, timing panel with delta and sector cells, minimap, input bars, controls hint, end-of-lap panel; old dev text moved to the F12 debug overlay. Base viewport 1920×1080 (`canvas_items`).
- Vale scenery: `ValeScenery` places trees and hedges as MultiMesh chunks on grass only (surface map), fixed seed, toggle in Graphics.

**Learned / decided**
- KL-040 was the vsync wait: `TIME_PROCESS` contains the render-thread sync. Uncapped the frame is ~2.4 ms; our drive-scene `_process` is 0.11 ms.
- Yard road G001 is grass in the surface map, so "nearest road" skips grass samples.
- The heightfield file loads in ~0.03 s; the 4.5 s load is mesh building (now shown step by step).

## 2026-12-19: garage overlay backend and road ND2 base (ADR-033), sub-session garage-backend
**Done**
- technical-researcher: RR-110…133 and RR-140…147 registered (snippet-only sources "Not read — to verify"); gaps RR-104…109 and RR-134…139 marked unused. `config/vehicle/validation/nd2_road_club_6mt.json` rebuilt as a proper road base in the Cup DB schema (152 entries, every one tagged: 30 VERIFIED, 7 PUBLISHED-INCOMPLETE, 19 ESTIMATED, 81 ASSUMED, 15 UNKNOWN), reference results kept. Cup DB not touched.
- csharp-developer: `config/garage/` (bases, 5 tyres, 9 part/setup categories, 4 presets) and `sim/Garage/` (`GarageService`, `GarageModels`, `GarageSetupStore`); `ParameterDatabase.WithOverrides` (copy with replaced entries; the file is never written). 12 xUnit tests (`GarageTests.cs`). API documented in `docs/GARAGE.md`.

**Learned / decided**
- Tyre ratios need a reference: options can name a `reference_base`, so the R-compound and 200TW scale the Cup slick on either base and the winter tyre scales the OE tyre. That exposes KL-041 (road-base tyre order) rather than hiding it.
- Holding the damper c for every garage change (not only springs) is both what ADR-033 asks and what makes "only its intended fields change" true for ballast and roof.
- Sway-bar ratio: against the hollow 0.90 × 0.09 in stock bar the road base uses, the RB-class tube is ×3.32, not the note's ×1.91 (which assumed a 23 mm solid stock bar); 1.91–3.39 is kept as the range.
- The class name `Garage` clashes with namespace `Mx5.Sim.Garage`, so the entry point is `GarageService`.

## 2026-12-19: Vale Proving Ground v1 (Stage 3 testing ground), sub-session vale-pg-build
**Done**
- `tools/track/build_vale_pg.py` (python-developer): from `track/design/vale_pg_v0.json`, the EA 1 m DTM and OSM only, writes per-road data `track/geometry/vale_pg_v1_roads.csv` (171 roads, 14 036 samples: x, y, z with cut/fill, widths, bank, surface), the world file `vale_pg_v1.json` (junctions, bowl, pad, garage, spawn, time trial, attribution), the custom circuit in the Vale frame `vale_tt_custom_v1.csv/.json` (+ kerb column), ONE drive surface `track/terrain/vale_pg_v1_ground.f32` (1 m, 2195 × 2178, 19 MB) + surface ids + a PGM surface map for `GridSurfaceProvider`. ~11 s.
- Bowl banking Option A from the design report's speed table (lanes 40/50/60/75/100 mph → 3.7/5.8/8.2/12.5/21.3°), interpolated in tan(bank).
- Garage: placeholder "Vale Workshop" on the largest SE building footprint, drive-in bay, reached by "Workshop Lane" (G001, OSM yard roads to J070).
- `sim/Road/HeightfieldGround.cs` (new; `Ground.cs`, `RoadSurface.cs` unchanged) + 4 xUnit tests. `SimVehicleAdapter.UseHeightfield`, `FieldHeightAt`, `FieldSurfaceAt`, and the dirt-physics surface hook (KL-036, ADR-033) on all road maps: Vale from the surface map, mini/custom from the road CSV `surface` column + grass verge.
- `godot/scripts/track/ValeWorld.cs` (terrain chunks with LOD, road ribbons, bowl, pad, course with kerbs/gates, garage, OSM-sited boxes, signs, triggers, spawns) and `time_trial.gd` (every lap saved to `user://time_trials.json`, version 1, read API). drive_test: `vale` is the default map (F2 cycles vale → mini → custom), B = bowl, dev args `--spawn=`, `--perf`, `--shot-still=`, `--topcam=`.

**Learned / decided**
- One heightfield for the whole site instead of per-road `RoadSurface`: junctions, roundabouts, pad and off-road all come out of one C1 surface, and the meshes drape on the same grid, so sim and mesh agree (< 0.1 m incl. display lift).
- The custom circuit wins where it overlaps design roads (its heights are the owner's); design roads are re-pinned with soft zones and ramps. See KL-038 and the overlap plot.
- Godot's front faces are clockwise: generated grids pick the winding from their normals, else the back face is lit and looks dark.

## 2026-12-19: car model and cameras, sub-session godot-developer
**Done**
- `godot/assets/car/`: `car_mesh_kit.gd` (lofts, lathes, tubes, boxes into one mesh per material), `mx5_car.gd` (`Mx5Car extends VehicleVisual`), `livery.gdshader`, `mx5_car.tscn`, `car_preview.tscn` (turnaround + triangle count + frame time). drive_test instances the car scene.
- `SimVehicleAdapter`: read-only `CornerPointsVisual()`, `WheelCentres()`, `UnloadedRadiusM`, `SteeringRatio`.
- Cameras: `camera_rig.gd` (persist, per-camera FOV, FOV calculator), `cockpit_camera.gd` (mount point from the car, head movement), `chase_camera.gd` (exact position, critically damped heading and height springs). drive_test edits are in blocks marked "car model + cameras".

**Learned / decided**
- The old chase camera lerped its absolute position, so it trailed by speed/rate (10 m at 50 m/s). Now only the heading is smoothed: the car's roll, pitch and slides stay visible.
- Body section heights, overhang split, seat, dash and cage positions are ASSUMED (visual only); the driver eye point is ESTIMATED from ergonomics. None feed the physics.
- Vale spawn + `--shot` drives into a building after 4 s; camera screenshots use `--circuit=mini`.

## 2026-12-19: dirt physics (ground surfaces), sub-session dirt-physics
**Done**
- Research `docs/research/loose_surfaces.md`: friction ratios, curve shape on loose ground (rising to lock), rolling resistance, ISO 8608 roughness. All sources secondary; proposed RR-140…147 (not applied).
- PHYSICS_MODEL §4.6: per-surface factors on MX5-T1 (μ, stiffness, peak slip, sliding ratio, Δf_r), smoothstep blending at boundaries, roughness height layer, surface lookup interface.
- Code `sim/Surface/` + `TyreSurface` hook in `Mx5T1` + `Vehicle.Surfaces` (null = unchanged). Data `config/sim/surfaces.json` (asphalt, concrete, gravel, dirt, mud, grass, grass_wet). 11 tests, asphalt proven bit-identical.

**Learned / decided**
- On gravel the force must keep rising to lock (NHTSA: ABS stops 27 % longer on loose gravel). With MF this means r → 1 and a peak slip far out; r = 0.99 keeps E < 1.
- Surface sliding ratio replaces the tyre's (the ground sets the shape), the other factors scale.
- Not wired into the game yet (KL-036): the map session adds the hook.

## 2026-12-18 (stage 1): ADR-032 applied (researched values replace test values)
**Done**
- DB `mx5_cup_2026.json` 1.1.0 → 1.2.0 (definition v1.1, change_log): motion ratio front, ARB K_φ, per-axle damping ratios, damper curves/lengths, bump stop, steering geometry (caster, KPI, trail 0.044 m, scrub 0.015 m, lock angles, turning circles), wheel inertia, C_rr, brake torque caps (rear is a calibration, KL-032). 202 → 219 parameters; UNKNOWN 39 → 29.
- Register RR-059…RR-077 and RR-091…RR-103; VEHICLE_SPECIFICATION and UNKNOWN_PARAMETERS updated. `stage1_test_values.json` now empty (history kept). Road-test car stub `config/vehicle/validation/nd2_road_club_6mt.json` (test-only, no loader).
- `CarSpec.FromDatabase(db, settings)`: per-axle bump/rebound ratios; idle band and max throttle from `config/sim/sim_settings.json`.
- Two test oracles completed (ARB in roll stiffness, rolling resistance on the slope); bounds unchanged.

**Learned / decided**
- With real caster trail the rim torque is ~5× larger and no longer drops before the grip peak in a ramp (T-STR-7 car now fails) and the FFB defaults clip from ~2.5 m/s². Both left for the director.
- Stop roll-back got worse (5.7 mm) with the real values; the T-NUM-9 cause is still open.

## 2026-12-18 (stage 1): force feedback from the tyres, wheel buttons
**Done**
- Checked whether a second SDL can run next to Godot's built-in one (SDL's DirectInput code claims force-feedback wheels exclusively). On the TMX it can, in the same process. Chosen: ppy.SDL3-CS (MIT) for haptics only, input stays with Godot (director accepted; fallback in KL-027).
- `sim/`: steering-axis moments and rim torque from the front tyres (PHYSICS_MODEL §4.5), substep-averaged per tick. Mechanical trail and scrub radius are 0 TEST-VALUEs (UNKNOWN in the DB).
- `sim/Ffb/`: device-independent processing (road-detail split, scaling, end stop, minimum force, hard cap with clip flag, ramp in / fade out, NaN guard) and latency statistics. Kept in `sim/` for now; architect review requested.
- `godot/scripts/ffb/`: `WheelHaptics` (SDL constant force + damper, watchdog thread that zeroes after 150 ms without updates, closes on exit and crash, reopens after unplugging) and `ForceFeedback` (settings, safety states, history, latency log). Sent from the adapter right after each 240 Hz tick.
- Settings in `config/ffb/ffb_defaults.json`, the driver's copy in `user://ffb_settings.json`; F3 panel with a gentle test push. Defaults start low (strength 0.25, cap 30 %).
- HUD force graph (4 s) with CLIPPING warning. Pause (P), garage placeholder (G).
- Game commands per profile in the controls config, so wheel buttons no longer fire the pad's View/Menu/Y actions. 1:1 steering-angle mapping for the wheel.
- steering.md §4.1 sign of the FFB torque corrected (acting as simulation-engineer).

**Learned / decided**
- The pneumatic trail alone makes the wheel go light only mildly at the grip peak (−8 % rim torque in a ramp). Caster trail is the most important missing number for feel (KL-030).
- Godot's physics ticks bunch up per rendered frame, so FFB arrives at about the frame rate (KL-028).
- No force was ever sent to the wheel unattended; the self-test and headless runs never open it.

## 2026-12-18 (later): ADR-031 applied; custom circuit drivable on the sim
**Done**
- dt = 1/1920 s (8 substeps). T-NUM-2 now passes; T-NUM-11 still fails (ζ +10.4 %). Spec corrections (T-NUM-3 bound, −m·g·h oracle term) written into PHYSICS_MODEL.md and the tests.
- Road surface in `sim/Road/`: `IGround` with a flat plane (bit-identical to before) and `RoadSurface` from the track CSV (periodic cubic splines, so height and slope are smooth everywhere, including across S/F). Contact uses the local normal. New PHYSICS_MODEL §4.4, written by csharp-developer acting as simulation-engineer.
- `tools/track/build_terrain.py`: ground heightfield from the EA DTM, blended to the road (road wins to edge + 2 m). `TerrainBuilder.cs` builds the mesh. The drive test can load the custom circuit (F2, or `-- --circuit=custom`), and the sim reads the same CSV as the road mesh.
- Self-test: autopilot lap of the custom circuit, headless.

**Learned / decided**
- The custom circuit's sections are never closer than 23 m, so the road projection is never ambiguous. The terrain blend is narrowed near other sections so that blends never overlap.
- The road mesh is coarser than the sim road and differs by up to 5.5 cm (KL-026).
- The TEST-VALUE count is 13, not 12.

## 2026-12-18: Stage-1 physics in C# (`sim/`), drive test on the sim
**Done**
- `CarSpec` loads the parameter database with the PHYSICS_MODEL §1.2.1 unit conversions and refuses UNKNOWN values the model needs, naming them. Missing stage-1 values come from a separate, clearly marked TEST-VALUE file (`config/vehicle/stage1_test_values.json`); the database is untouched.
- Stage-1 model (PHYSICS_MODEL §4.3): rigid body (semi-implicit Euler, quaternion), four corner spring-dampers with bump stops, MX5-T1 tyre with lagged slip, engine table + closed-throttle torque + idle controller + limiter, SADEV sequential with shift time and dog engagement, final drive, LSD, brakes; stick/slip for brakes, clutch and LSD; implicit wheel blocks; 240 Hz × 4 substeps.
- Headless runner `tools/Mx5.Sim.Runner` writes telemetry CSV from scenario files (`tools/scenarios/`).
- xUnit: CarSpec, rigid body, tyre/drivetrain, numerics (T-NUM-1…12, T-VD, T-SIGN, T-PERF-1); results in TEST_RESULTS.md. 4 of 64 fail honestly (T-NUM-11, T-NUM-2 lateral, two T-NUM-9 parts), none tuned away.
- Godot: `godot/scripts/SimVehicleAdapter.cs` (only place where ISO meets Godot axes and doubles meet floats); Godot physics at 240 Hz; drive test runs on the sim by default, the stand-in stays behind `use_sim_physics`. Self-test passes in both modes.

**Learned / decided**
- A locked wheel that stops with κ′ = −1 stored pushed the car backwards: added a low-speed tread-deflection limit (KL-021, awaiting approval).
- The T-NUM-3 bound "excursion ≤ ωh" is wrong; the exact value for an undamped oscillator is ωh/(2−ωh).
- The roll/pitch frequency oracles need the gravity term −m g h because tyre forces act at the ground.
- T-NUM-11: the implicit wheel update over-damps by ≈ 22 % at 1/960 s (KL-020).

**Next**: director decisions on KL-020/021, approved values for the test parameters, then stage 2.

## 2026-12-15: Phase 0 kickoff (several parallel sessions)
**Done**
- Folder layout created (MASTER_PROMPT §22), with `.gdignore` on non-Godot folders.
- Input layer: raw devices are kept separate from normalised `VehicleControls`. Calibration (min/max/invert, dead zone, curve) comes from `config/controls/default_controls.json`. There is a debug scene and a headless self-test (56 checks pass).
- Car chosen: ND2 Mazda MX-5 Cup (Whelen series), 2026 IMSA rules. Spec and source register written, every value tagged. Gaps G-01…G-11 listed.
- Physics conventions: SI units, ISO 8855 axes, sign conventions, ISO→Godot transform, dt = 1/960 s (to be validated), semi-implicit Euler.
- Architecture decision log: module boundaries, binding in `godot_ext/`, interface, fixed-step loop, toolchain, data formats.
- Cameras/HUD on mock state: in progress in a separate session.

**Learned / decided**
- The input map holds keyboard only. Pedals that rest at ±1 would read as full throttle if every joypad were matched (ADR-007).
- The steering sign is flipped in exactly one place, the binding: input +1 = right, physics +1 = left (ISO).
- A smaller dt cannot fix low-speed tyre instability. That has to be handled in the tyre model (KL-001).

**Blocked**
- No C++ compiler, CMake or Ninja. No git repo. godot-cpp for 4.8 not confirmed.

**Next**: see NEXT_TASKS.md.


## 2026-12-21 — ADR-034 modification system: MB stages 1–2, PM §7.1/§7.2
- **Step 0** (as technical-researcher, ADR-034 approval):
  - RR-150…178 registered.
  - DB 1.3.0 / v1.2:
    - static camber −2.8/−3.0° (PUBLISHED-INCOMPLETE);
    - Cup baseline toe keys;
    - toe measurement diameter (ASSUMED);
    - camber roll factors (ASSUMED);
    - Cup ride height;
    - handbrake 0 (identity).
  - `air_density` added to the sim settings.
- **Stage 1:**
  - `Build`, schema v2 (slots, components with mass items, setup parameters), `MassComposer` (PM §7.1), `CarSpecAssembler` split, `SimCapabilities`.
  - `GarageService` rewritten for `config/garage/{slots.json,components/**,setup/,presets/}`.
  - All ADR-033 files migrated; the originals are kept as test fixtures in `tests/Mx5.Sim.Tests/Fixtures/garage_adr033`.
- **Stage 2:** catalogue of 44 components in 17 categories. Gated ones are loaded but hidden. Each component has `affects` (CarSpec paths) and `direction`.
- **PM §7.2 per-axle tyres:** `Vehicle` has one `Mx5T1` per axle, with per-wheel R_e, I_w and relaxation lengths; gear speed uses the rear R_e. Capability `per_axle_tyres_v1` is on.
- **Stopped by the Phase 2 brief** (director, 2026-12-21): PM §7.4 toe, §7.3 camber, §7.5 steering geometry, §7.9 diff types + handbrake, §7.7 aero. Draft code and tests were written for 7.4/7.5/7.9/7.13/7.7 but never run. They were removed from `Vehicle.cs` and parked outside the repo (hand-over note).
- **Stock car behaviour:** unchanged (bitwise; T-MOD-STOCK-1/2).
