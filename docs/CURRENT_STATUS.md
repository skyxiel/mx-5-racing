# Current status and handover

**Read this first in a new session or on another PC.** It replaces chat history. Older detail: `PROGRESS.md`, `DEVELOPMENT_LOG.md`, `DECISIONS.md` (open only the part you need; several are over 50 KB).

- **Repo:** https://github.com/skyxiel/mx-5-racing (public). **Releases:** weekly alphas, version in `VERSION`.
- **Plan since 2027-01-02:** the owner's realism directive, in nine stages (ADR-290). Stage 1, the audit, is done: [PROJECT_AUDIT](PROJECT_AUDIT.md). Work packages, order and file ownership: [DEVELOPMENT_ROADMAP](DEVELOPMENT_ROADMAP.md). Models and effort: [AI_MODEL_ALLOCATION](AI_MODEL_ALLOCATION.md). One release per finished stage; small feel changes on the owner's PC while they drive.
- **Suspension movement and wheel lean (2027-01-02, package 2.4, ADR-324):** the wheels of all MX-5s lean, toe and move outward as they go up and down, and lean as they steer; roll centres, anti-dive and anti-lift follow from that; the tyres pull and grip by their lean; the road tyre was fitted again. Code: `sim/Model/WheelsOnPaths.cs`, `sim/Parameters/WheelMovement.cs`; tables from `tools/suspension/make_tables.py`; spec: PHYSICS_MODEL §7.20; tests: `SuspensionGeometryTests`. The step before is one setting away (`suspension_geometry` 0). Physics version 4. Not driven by a person yet (KL-324).
- **Wheels with mass on springy tyres (2027-01-02, package 2.3, ADR-323):** every car except the karts, rivals too. Code: `sim/Model/WheelMassModel.cs`, `sim/Tyres/ContactPatch.cs`; spec: PHYSICS_MODEL §7.16; tests: `WheelMassTests`. Flat-road figures hardly moved; kerb and bump loads did (`VALIDATION_RESULTS.md`). The circuits get kerb shapes with package 2.5. The old physics is two settings away (ADR-323 item 8). Not driven by a person yet (KL-323).
- **Before that:** the owner's overhaul brief, in 15 stages (ADR-043, `NEXT_TASKS.md`). Stage 1 is on `main`. Stages 2, 4, 5 and 6 are done on branch `unfinished2`, with eleven more visible parts (ADR-048), four tyres (ADR-049) and the rally stage (ADR-051). Also on that branch: rally car (ADR-052), sound, tyre temperature and pressure, weather (ADR-053), the Vale improvements (ADR-054), 13 British circuits with pit lanes and fuel (ADR-055, ADR-061), races against computer drivers (ADR-062), race series and four rally stages (ADR-063), drift mode (ADR-064), changing weather and tyre wear (ADR-065) and the Caterham Seven 420R (ADR-056). The Vale polish is done; the owner's list is empty except for stages 3 and 7 to 15. Crash damage was off the list until the owner asked for it on 2027-01-01 (ADR-190). Stage 3 waits for the owner to run the speed test on their PC. Caterham parts to the MX-5's level (ADR-058, KL-073). Pit lanes, fuel and race-day circuits (ADR-061, KL-074). Next in the owner's overnight order: racing AI, British series and more rally, drift mode, changing weather and tyres.
- **Newest on `unfinished2` (2026-12-28):** racing in the rain (ADR-067), slipstream and track limits (ADR-068), the computer's lap in your car (ADR-069), rivals' fuel, puddles and uneven tyre wear (ADR-070), race flags and penalties for collisions (ADR-071). **0.2.0-alpha.2 (2026-12-28)** (the first draft, 0.2.0-alpha, was not published: races with a road MX-5 failed, KL-096) combines pull requests 2 to 6: flags and penalties, Xbox controller, sound, nature in Vale, and the launcher. Finished later work goes into 0.2.1.
- **Computer drivers (2027-01-01, ADR-260):** sliders for aggression, patience and clean racing, skill numbers and rivals that match the player. Code: `DriverStyle.cs`, `PaceMeter.cs`, `RaceField.Adapt.cs`, `ai_choice.gd`, `ai_screen.gd`. Compare settings with `tools/race_bench`. Not raced by a person yet (KL-260).
- **Track builder (2026-12-29, ADR-140):** draw, save, drive and race your own circuits. To put one into the game, add its file as `track/player/<name>.mx5track`. Self-test part `builder`. Since 2027-01-01 it draws in 3D and has bridges (ADR-185, KL-185). Not tried on a real controller or the owner's PC (KL-140).
- **Race starts and pack driving (2026-12-28, ADR-086):** computer drivers go straight ahead off the grid until the first corner, and touch each other far less. Not raced against by the owner yet.
- **Xbox controller (2026-12-28, ADR-073):** every menu works with a pad alone, new button layout, speed-sensitive steering and vibration. Not tried on a real pad yet (KL-090).
- **Garage (2026-12-28, ADR-095, 096, 099, 121):** the player's cars in a hall, to place, look at, walk round, sit in, upgrade in steps and paint with own designs. Not tried on a real controller or graphics card yet (KL-105). Pictures: `-- --garage-shots=DIR`.
- **Upgrade and tune (2027-01-01, ADR-280):** full-screen menu with a camera that goes to the part being changed, and many more settings. Code: `tune_screen.gd`, `car_view.gd`; data from `tools/cars/build_cars.py`. Test: `test_pad_menus.gd`; pictures: `-- --garage-shots=DIR --designs --tune`. Not tried on a real controller or graphics card yet (KL-280).
- **FPV drone and photo mode (2026-12-28, ADR-098):** in the pause menu, over a recording of the last five minutes. Not flown with a real pad yet (KL-107).
- **The driver, and walking (2026-12-29, ADR-120):** a driver sits in every car and can get out and walk in first or third person. Code in `godot/character/` and `godot/scenes/drive/on_foot.gd`. Test: `--selftest --part=foot`; pictures: `--foot-shots=FOLDER`. Not tried on a real controller (KL-120).
- **Look:** an Art of Rally type look with more realistic cars (`STYLE_GUIDE.md`, ADR-092).
- **Menus and driving displays (2026-12-28, ADR-093):** side menu, a page of cards per way of driving, a setup page with explanations, pedal lines and a round dial. A new menu page starts with `page(here)`; a new place or mode goes into `godot/game/session.gd`. Not tried on a real controller yet (KL-102).
- **British hill climbs and rally stages (2026-12-28, ADR-084):** 11 courses on real roads, from A to B, in the menu "Rally and hill climb". Tested by a computer driver, not yet driven by a person (KL-098).
- **Motorsport events (2026-12-28, ADR-090):** time attack, sprint, autotest, drag racing, endurance and rallycross, from the "Events" button. List in `config/events/events.json`. Test one with `--selftest --part=event:<id>`. Not driven by hand yet (KL-100).
- **Crash physics (2027-01-01, ADR-240):** bodywork crumples, wheels bend, radiators leak, cars roll over, pits repair. `sim/Crash`, drawn by `CarDents` and `drive_crash.gd`. Nobody has driven it yet (KL-240).
- **Driving feel (2027-01-01, ADR-250):** standard dampers and toe of the Cup car, road tyres, 911, Escort, single-seater and Mini. Not driven by a person yet (KL-250).
- **Go-karts (2027-01-01, ADR-270):** the SR5 and the DMAX on Daytona Milton Keynes, under "Go-karts" in the menu (`kart_screen.gd`). Kart bodies in `kart_body.gd`, track from `tools/track/build_kart_tracks.py` (ids `kt_*`, list `kt_circuits.json`). Test: `--selftest --part=karts`. Not driven by a person yet (KL-270).
- **Force feedback (2027-01-01, ADR-180):** sign corrected, sent evenly, scaled to each car, with a direction check and an Auto button. Tests: `FfbFeelTests`. Not felt on a real wheel yet (KL-180).
- **Heat in the ground (2027-01-01, ADR-230):** the road warms and cools with sun, shade, cloud, rain and hour, and the tyres feel it. Code: `sim/Weather/RoadHeat.cs`, `ShadeMap.cs`, `TrackHeat.cs`, `drive_weather.gd`. Test: `RoadHeatTests`, `--selftest --part=drift`. Not driven by a person yet (KL-230).
- **Ghost cars and leaderboards (2027-01-01, ADR-170):** every driver's best laps are kept and can be raced, up to three at once. Code: `leaderboard.gd`, `ghost_store.gd`, `ghost_car.gd`, `leaderboard_screen.gd`. Test: `--selftest --part=ghosts`; pictures: `--ghost-shots=DIR`. Not driven by a person yet (KL-170).
- **Older MX-5s (2027-01-02, ADR-155):** NA, NB and NC with own bodies and cockpits, but the ND road car's physics for now, marked as such (KL-155). Shapes in `range_shapes.gd`; pictures: `car_preview.tscn -- --row=mx5_na,mx5_nb,mx5_nc --out=DIR`.
- **Model years and older Silvias (2027-01-02, ADR-156):** ten MX-5 road models by year, and the Silvia S13 and S14, with own shapes but the numbers of the 2019 ND and the S15 (KL-156). Data: `YEARS` in `tools/cars/car_data.py`; pictures: `car_preview.tscn -- --row=s13,s14,s14k --out=DIR` (`--row=2016,2019,2024` for the ND).
- **Cars for the other series (2026-12-29, ADR-150):** seven new cars with own bodies and cockpits, eighteen builds, three championships. Data from `tools/cars/car_data.py`, shapes in `godot/assets/car/range/range_shapes.gd`; pictures: `car_preview.tscn -- --out=DIR --looks --only=gt3`. The hill climb single-seater got its body (`single_body.gd`, `--only=single`) and the Mustang, 911 and single-seater their own engine sounds on 2027-01-01 (KL-150).
- **Midnight Docks (2026-12-28, ADR-110):** a dark drift circuit in a container dockyard, in the Drift menu. Not driven by a person yet (KL-110).
- **Street circuits (2026-12-28, ADR-115):** London, Monaco and Tokyo's bayside expressway, on real streets, by day or night (`st_*`, own group in the menus). Not driven by hand yet (KL-115).
- **Look:** clean low poly, "something like base game Assetto Corsa, but low poly".
- **Owner's PC:** RX 6600, Ryzen 5 PRO 5650GE, 1080p at 75 Hz, Thrustmaster TMX.
- **Look:** clean low poly, "something like base game Assetto Corsa, but low poly".
- **Owner's PC:** RX 6600, Ryzen 5 PRO 5650GE, 1080p at 75 Hz, Thrustmaster TMX. The PC they test-drive on since 2026-12-28 has a GTX 1060 3GB at 2560x1440 and an Xbox controller: graphics memory is tight there (ADR-080, KL-095).

## Set up on another PC
1. Get the `launcher` folder (USB, or download from GitHub while signed in) and run `launcher/MX-5 Racing.cmd`.
2. "Set up on this PC" installs Git, the .NET 10 SDK and Godot 4.8 .NET, then clones the game. Sign-ins happen in the browser.
3. Press Play. Wheel bindings, FFB settings and lap records live in `user://` on each PC and are **not** in the repo: run the wheel setup again there.

## Week 1 (v0.1.0-alpha, 2026-12-25)
- **Look:** about 12x the trees (15,150), new ground, grass, sky and road shaders, distant hills. 304 fps in the chase view and 123 fps in the heaviest view tested (1600x900, vsync off).
- **Map:** roads wider and smoother, clean junction lines, three sheds that blocked Workshop Lane removed, every road joined up.
- **Car:** mirrors attached, new cockpit with live dash, lights, grille and wheels. Mirror glass shows sky only.
- **Reverse gear:** shift down past neutral when nearly stopped (under 1 m/s). The ratio is a test value (= 1st gear); the real one is UNKNOWN.
- **Wheel:** Settings > Controls > "Set up wheel buttons" goes through every control in 30 steps, including menus and looking left, right and back.
- **Handling (Physics session):** static toe, steering geometry, diff types, handbrake (controls added 2026-12-27, ADR-046).
- **Launcher:** `launcher/`.

## Modification research (2026-12-26)
- **Owner's order: research first, document second, validate third, implement last.** Approved 2026-12-26 for the ND parts: 13 parts added and the garage turbo corrected (ADR-040). The Mods screen is built (ADR-041) with the live 3D car, colours, lowering and body parts (ADR-042), branch `unfinished2`.
- **Where:** `research/modifications/` (start with `README.md`, then `VALIDATION_REPORT.md`). All four generations, eight categories, every figure with a quoted source. Research only: the game does not read it.
- **Build and check:** `python tools/research/build_mod_database.py`; `verify_quotes.py` compares quotes with the live pages.
- **Waiting for the owner:** the findings about the current game in `VALIDATION_REPORT.md` section 5 (road springs may be too soft).

## Owner decisions
- No new roads, except two short links that join the cut-off pieces: Trail Link L001 (27 m dirt, about 14 %, opens the garage lane and 14 trails) and Round Pad Link L002 (80 m tarmac, about 10 %). All 173 roads can be driven to from the car park. Roads are 0.6 m wider and the finished surface is smoothed (`build_vale_pg.py`).
- Free drive starts in the car park in the middle of the map.
- Match agent and effort to the task: small or mechanical = cheaper model or medium effort; physics = high.

## Open
- **Not uploaded.** Order set by the owner: checks, then the owner drives, then push and release. The unpushed commits carry the owner's real email; Head Engineer replaces it before any push.
- The two links have not been driven.
- Time-trial laps from before week 1 were on a narrower, bumpier course: only roughly comparable.
- Launcher: installs, GitHub sign-in and a second PC are untested.
- R161 (joins the bowl) has a slightly sharper bump than before.
- **Wheel buttons are untested on the real TMX.** Run the set-up screen once. The D-pad arrives as buttons 11-14, so a physical button with one of those numbers would clash.
- Start the game from the launcher or the .NET editor, never Steam's Godot (no C#, and Steam Input can grab the wheel).
- In reverse, part of the self-aligning torque (pneumatic trail) has the wrong sign, so force feedback is not right going backwards. Found by reading the code, not measured.
- Real reverse ratios for the Cup and road gearboxes still need a source.
- `docs/research/drivetrain.md` still says reverse is not modelled.

## Test without disturbing a running game
After new scripts arrive, run `Godot --headless --path . --import` once (the launcher does this; the editor does it when it rescans). Otherwise Godot reports classes such as `AxisCapture` as not declared.

`dotnet test tests/Mx5.Sim.Tests` for physics; `Godot --headless --path . -- --selftest` for the game. The map is built by `python tools/track/build_vale_pg.py` (under a minute, repeatable byte for byte).
