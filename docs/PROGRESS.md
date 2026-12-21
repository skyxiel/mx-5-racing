# Progress

Where the project stands against `docs/PROJECT_BRIEF.md`. Newest first. Detailed history: `DEVELOPMENT_LOG.md`.


## Menus, settings, garage UI, time-trial UI, QoL and polish (2026-12-20, sub-session ui-menus)
- [x] Game flow: main menu (Drive / Time Trial / Garage / Settings / Credits / Quit) → map select (Vale default, mini, custom) → loading screen with progress → drive; pause menu (resume, restart lap/session, reset car, teleport to named Vale places, garage, settings, main menu); FFB paused on every pause, menu and load
- [x] Settings saved to `user://` (controls profile + rebinding for wheel/pad/keyboard incl. wheel buttons, dead zones, live test bars; embedded FFB panel and graph; camera default/FOV/head movement; graphics; km/h or mph; HUD items; debug overlay off by default, F12)
- [x] Garage screen on `GarageService` (Cup/Open, every category, estimates flagged with ranges, legality errors, named setups, apply rebuilds the car only stopped in the bay or from menus); opened from menus and by stopping in the Vale garage bay; HUD "MODIFIED · n estimates"
- [x] Time-trial UI: start box, live delta, coloured sector splits, end-of-lap panel, optional ghost; Records screen (best lap, best sectors, theoretical best, all laps with date/setup/valid, delete)
- [x] QoL: restart lap, reset to nearest road facing the road, auto-pause on focus loss, quick camera key, screenshot key (F10), controls hint, Vale minimap, shift lights, toasts
- [x] Polish: one theme, no logos; sky/fog/sun; 1226 instanced trees + 991 hedge segments on Vale; `--shot` trap fixed; KL-040 resolved (vsync wait, see KNOWN_LIMITATIONS)
- [x] Self-test 111/111, dotnet 141/145 (4 known); 25 UI screenshots in `docs/screenshots/ui/`
- [ ] **Owner:** 10-minute menu test (script in the ui-menus report); rebind a real wheel; ghost/delta on a real lap

## Stage 3: Vale Proving Ground v1 drivable (2026-12-19)
- [x] Road data for all 171 design roads + one 1 m drive surface for the whole site (EA DTM OGL v3 + OSM ODbL only; attribution in `vale_pg_v1.json` and the HUD status line)
- [x] Drivable everywhere: roads, junctions, roundabouts, bowl (banking Option A), pad, terrain; `vale` is the default map, F2 → mini/custom
- [x] Time trial on the owner's custom circuit in place: S/F, 3 sectors, start box arms it, every lap saved to `user://time_trials.json` (valid/invalid, sectors, date, setup "base"); read API in `godot/scripts/track/time_trial.gd` (`TimeTrial.load_file/laps/best_lap/best_sectors`)
- [x] Garage placeholder with drive-in bay: `ValeWorld` signal `GarageEntered` / `GarageExited` (drive_test `_on_garage_entered` is the stub for the garage menu)
- [x] Ground surfaces (ADR-033) active on all road maps: Vale from the 1 m surface map, mini/custom road + grass verge; self-test 73/73
- [ ] **Owner:** test drive (script in the vale-pg report); J032 gore (KL-038); collisions/fences (KL-039)

## Car model and cameras (PB stages 2 and 5, first pass, 2026-12-19)
- [x] Procedural ND-shape car, our own work (`godot/assets/car/`, generator in GDScript, no Blender, no third-party files, no logos): published length/wheelbase/track/width, open arches, roll cage, mirrors, lights, number 42 livery; ~14.8k triangles, 0.65 ms/frame alone (RX 6600)
- [x] Wheels steer, spin and follow suspension travel from the sim's own corner points; discs and calipers visible; steering wheel turns at the sim's ratio (15.5); dash shows gear and km/h; brake lights
- [x] Cameras: Driver (eye point ESTIMATED, optional g-force head movement), Bonnet, Chase, FarChase, Replay; last camera remembered in `user://camera_settings.json`; FOV calculator wired (screen size and distance), 60 deg until given
- [x] Self-test 68/68 incl. every camera attached and drawn wheels on the sim wheels (0.00 mm)
- [ ] **Owner:** screen diagonal, aspect and eye-to-screen distance (FOV calculator); look at `docs/screenshots/camera_*.png` and `docs/screenshots/car/`
- [ ] Later stages: dashboard/roll-hoop/wheel cameras, look left/right, working mirrors, chase wall avoidance, LODs, the owner's blueprint model

## Stage 1: researched values in (ADR-032, 2026-12-18)
- [x] All stage-1 TEST-VALUEs replaced by researched DB values (DB 1.2.0); HUD shows 0 test values
- [x] dotnet 74/78 (known T-NUM-11, two T-NUM-9; new T-STR-7 car fail), Godot self-test 38/38
- [ ] Decide: T-STR-7 car criterion vs caster trail; FFB default scaling (clips from ~6 N·m at the rim)
- [ ] Obsidian vault sync for RR-059…RR-103 (obsidian-research)

## Stage 1: wheel and driving feel (force-feedback half, 2026-12-18)
- [x] Force feedback from the front tyres' aligning moment through the steering ratio, sent straight from each 240 Hz tick (PHYSICS_MODEL §4.5)
- [x] Settings for strength, damping, road detail, minimum force, torque cap, wheel rotation (F3, saved to `user://ffb_settings.json`); starts gentle (strength 0.25, cap 30 %)
- [x] Live force graph and CLIPPING warning on the HUD
- [x] Latency measured and logged (tick end → command; interval between commands): **not yet read on the wheel**
- [x] Wheel buttons: camera, reset, test pad, garage (placeholder), pause, FFB panel, set in `config/controls/default_controls.json`
- [x] Safety: ramp in, fade out on pause/reset/focus loss, off on quit/crash, watchdog, hard cap
- [ ] **Owner hands-on check** (below), one thing at a time
- [ ] Slow standing start, road-test match within 5 % (stage 1b, other session)

**Your hands-on check, in order (one at a time; stop and tell me if anything is wrong):**
0. *Setup.* Thrustmaster Control Panel: rotation 900°, auto-centre off or "by the game", other gains at their defaults. Start the drive test normally. The HUD's top-right graph says "open: Thrustmaster TMX…". Turn the wheel at rest: the steering bar must follow. **Report:** device line, and whether steering still works (if not: KL-027, switch the input).
1. *Direction.* Stationary, press F3, then "Test push RIGHT": the rim should move gently clockwise for about half a second. Then "Test push LEFT". If they go the wrong way, tick "Invert direction" and Save. **Report:** which way each went.
2. *Direction on the move.* At about 60 km/h, steer gently left and let go a little: the wheel should pull back toward centre, smoothly. **Report:** pulls to centre or away, and any kick when FFB ramps in (1 s after start/reset).
3. *Strength.* Raise strength in small steps (0.25 → 0.5 → 1.0) and the cap (0.3 → 0.6) only while the force feels too weak. Watch the CLIPPING warning in hard corners. **Report:** the strength and cap you liked, and whether CLIPPING showed.
4. *Smoothness.* On a straight at speed, hands light on the rim: no shaking (the brief's done criterion). Try road detail 1.0 vs 0.5, damping 0.1 vs 0.3. **Report:** any buzz, notch or oscillation, and at which settings.
5. *Going light.* Corner harder until the car runs wide: the wheel should get lighter just before. **Report:** did you feel it, and how early. (Expected to be mild: KL-030.)
6. *Lock.* Turn to the stop: the car's wheels reach 92.6 % of full lock at 450° (the car's lock is 486°). **Report:** whether the rim angle and the on-screen steering feel matched.
7. *Buttons.* Try D-pad right/down/left/up and buttons 9, 8 (camera, reset, test pad, garage, pause, FFB panel). **Report:** which physical button did what, so I can fix the numbers.
8. *Latency.* After a lap, quit with Esc and copy the "FFB latency at exit" line from the console (or the HUD status line).

If the wheel ever pushes hard or won't stop: press P (pause fades it), or Alt-Tab (focus loss fades it), or unplug.

## Now: Stage 0 (baseline) and the C# conversion

**Converting to C#** (ADR-030, 2026-12-18)
- [x] Brief stored, decision recorded, project rules and agents updated
- [x] Godot 4.8 .NET editor installed (`C:\Users\charl\Godot\`, SHA-512 checked); `Mx5Racing.sln` builds; Godot loads `sim/` at runtime; the drive-test self-test still passes
- [x] `sim/` C# library and xUnit test project, `dotnet test` passing headless (1 test)
- [x] `CarSpec` loader for the parameter database (refuses UNKNOWN values; stage-1 gaps filled from the TEST-VALUE file, 2026-12-18)
- [x] Stage-1 physics ported from the spec (PHYSICS_MODEL §4.3), with tests (2026-12-18; 4 of 64 tests fail honestly, see TEST_RESULTS / KL-020…022)
- [x] Drive test runs on `sim/` instead of the stand-in model (stand-in kept behind `use_sim_physics` until the owner confirms)
- [ ] GDScript input, cameras and HUD ported to C#

**Custom circuit v1** (owner's design, 2026-12-18)
- [x] Centre line traced from the racetrackdesigner.com map (`tools/track/trace_track_image.py`), 5,334 m vs 5,360 m designed (-0.5%)
- [x] Draped on Environment Agency 1 m LIDAR DTM (OGL v3.0): 79 m rise and fall, max grade 25% (`tools/track/build_custom_circuit.py`)
- [x] Road data file `track/geometry/custom_circuit_v1.csv/.json`; design sheet `research/track_design/custom_circuit_v1_design.png`
- [x] Gradient eased to 15% max by cut and fill (owner, 2026-12-18): max cut/fill 5.7 m, rise and fall 74 m
- [x] Ground mesh around the track (`tools/track/build_terrain.py`, blended to the road), and the physics reading road height from the road data file (2026-12-18)
- [ ] Drive it in Godot (autopilot lap on the sim passes headless, 2026-12-18; owner drive pending: F2 in the drive test)

**Stage 0 checklist**
- [ ] Project on GitHub
- [x] PC: AMD Ryzen 5 PRO 5650GE, Radeon RX 6600 (seen in Godot's log), .NET SDK 10.0.300
- [x] Wheel: Thrustmaster TMX (PC mode via Thrustmaster driver 2026_TTRS_1; Godot name "44F B67F"), axes recorded into the `wheel` controls profile, auto-selected when connected (2026-12-18)
- [ ] Screen size
- [ ] Five laps with the wheel, and feedback written down. Controller drive done 2026-12-15 (Xbox Series pad, stand-in physics)

## What exists

- Godot 4.8 project with a drivable test ground: a 675 m mini track, test pad, chase/cockpit/replay cameras, HUD and a controller input layer. All in GDScript, and the car runs on a **stand-in** model, not real physics.
- Research: 10 subsystem docs in `docs/research/`, `PHYSICS_MODEL.md` v0.2, and the parameter database `config/vehicle/mx5_cup_2026.json` (202 values, each tagged with its status; vehicle definition v1 frozen by ADR-029).
- `physics/`: a partial C++ stage-1 library, never built. Kept only as reference for the C# port.

## Known traps

- The Steam build of Godot cannot run C#.
- A Steam-launched Godot lets Steam Input grab the controller. Launch from the desktop shortcut **MX-5 Racing (Godot .NET)**; the Steam build cannot run C# at all.
- A game embedded in the editor's Game tab gets no pad input. Embedding is off for this project.


## Modification system: MB stages 1–2 + PM §7.2 (ADR-034, 2026-12-21)
Done: schema v2 / Build / MassComposer / capabilities / migration (setup ids preserved except the RF roof); catalogue with gating; per-axle tyres. Capabilities on: `mass_composition_v1`, `per_axle_tyres_v1`. Stopped by the Phase 2 brief before toe, camber, steering geometry, diff types/handbrake and aero. Tests 169/174 (baseline 5 failures).
