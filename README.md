# MX-5 Racing

A Mazda MX-5 driving simulator for Windows, built in Godot 4.8 with its own physics engine in C#. Every number in the car has a source or is openly marked as an estimate, and every physics change is tested.

![The Parts and paint page, trying a rear wing on the road car](docs/screenshots/readme/mods.png)

**Status:** alpha, updated weekly. Newest version: 0.2.3-alpha, with a launcher and a normal Windows download, on the [Releases page](https://github.com/skyxiel/mx-5-racing/releases). What is new: [CHANGELOG.md](CHANGELOG.md). Which version is which: [VERSIONS.md](docs/VERSIONS.md).

> Picking this project up, person or AI? Read this page, then [docs/CURRENT_STATUS.md](docs/CURRENT_STATUS.md) for the live state and [docs/NEXT_TASKS.md](docs/NEXT_TASKS.md) for what comes next. This page is the overview; those two change more often.

## What you can do in it

- Drive the MX-5 Cup race car, an ND2 road car or a **Caterham Seven 420R** with a wheel, controller or keyboard.
- Feel the front tyres through the steering wheel (force feedback).
- Drive **13 British circuits**, from Silverstone to Knockhill, with their real layout, hills, woods, buildings and gravel traps. Every lap is timed and saved.
- Climb **5 British hills** and run **6 British rally stages** on real roads, from Shelsley Walsh to Kielder, on tarmac and gravel, one at a time against the clock.

- Drive the curved bankings of **Brooklands**, as it was before 1939.
- Explore the **Vale Proving Ground**, an open map with 173 roads: banked bowl, hill routes, town, skid pad, dirt and gravel trails.
- Run a time trial on a 5.3 km custom circuit, with sector splits, a live time gap, a ghost and saved laps.
- Race up to 19 computer drivers on 13 British circuits, with pit lanes, fuel, showers, rain tyres, slipstream and track limits.
- Puddles, fuel stops for everyone, and tyres that wear unevenly with your setup.
- Race the fastest lap the computer can do in your own car, with a braking line on the road.
- Run a 3.1 km rally stage on dirt trails, with a countdown and corner notes. A rally car is ready to use.
- Choose dry, damp or rain, and set tyre pressures. Tyres warm up, cool down and lose grip outside their range.
- Change parts and paint with the car in 3D as you do it, and the setup on its own page that explains each setting. Estimated parts are flagged, and race rules are checked.
- Switch between driver, bonnet, chase, far chase, replay and drone cameras.
- Fly an **FPV drone** round a replay of your last five minutes, in real time or slow motion, or stop a moment in **photo mode**.

## Screenshots

| | |
|---|---|
| ![Main menu](docs/screenshots/readme/menu.png) Main menu | ![Driving](docs/screenshots/readme/driving.png) Driving, with the HUD |
| ![Caterham Seven](docs/screenshots/readme/seven.png) Caterham Seven 420R | ![Seven cockpit](docs/screenshots/readme/seven_cockpit.png) Its cockpit |
| ![Paint](docs/screenshots/readme/paint.png) Paint | ![Setup](docs/screenshots/readme/setup.png) Vehicle setup |

All taken from the current version of the game.

## Where it stands

| Area | State |
|---|---|
| Physics | Working. Tyres, suspension, drivetrain, brakes, air drag, dirt and gravel |
| Road-car tyres | Fitted to published test figures |
| Cup-car tyres and drag | **Estimates.** No measured data found yet |
| Force feedback | Working on the wheel. It sometimes cut out; a fix is in, not yet tried on the wheel |
| Vale map, menus, Parts and paint page, setup page, time trial, rally stage | Working |
| Sound, weather, tyre temperature and pressure | Working; most tyre and weather figures are estimates |
| Handbrake, control presets, speed test | Working. Not yet tried on real hardware |
| Lap graphs, HUD layouts | Planned |
| Caterham Seven 420R | Working. Size, gears and power are published figures; grip and dampers are estimates. 53 parts to fit |
| British circuits | Real layouts and surroundings from open map data; not surveys |
| British hill climbs and rally stages | Real roads and hills from open map data; widths and start points are estimates |
| Opponents | Later |

**Last recorded test run** (28 December): 622 of 624 physics tests pass, and the game's own self-test has no failures. The two failures are known and written up: T-NUM-11 and T-NUM-9 at slow full lock (KL-020, KL-022).

### Simulated car against the real one

| Road car (ND2) | Simulator | Published tests |
|---|---|---|
| 0–60 mph | 5.94 s | 5.4–5.9 s |
| Quarter mile | 14.31 s at 96.3 mph | 14.2–14.5 s at 94–97 mph |
| 60–0 mph braking | 34.14 m | 34.14 m, used to fit the tyres |
| Cornering grip | 0.950 g | 0.95 g, used to fit the tyres |

The last two rows match because the tyres were fitted to them, so they prove nothing on their own. Several of the acceleration figures come from an aggregator site and still need checking at the source: see [road_test_reference.md](docs/research/road_test_reference.md).

The Cup car reaches 0–60 mph in 6.64 s, 64.1 m/s (143 mph) and 1.054 g in the simulator. There is nothing measured to compare those with yet.

## Progress

The full list is in [CHANGELOG.md](CHANGELOG.md).

### Since week 1 (v0.2.0-alpha)
- A launcher that installs the game and keeps it up to date
- 13 British circuits with pit lanes, races against up to 19 computer drivers, race series, flags and penalties
- Four rally stages, rally cars, and a drift mode
- A second car, the Caterham Seven 420R, with 53 parts
- Changing weather, tyre wear and temperature, fuel, day and night
- Sound, and the whole game usable with an Xbox controller, with vibration
- Mods screen with a live 3D car, paint, wheels, lowering and body parts, and 13 researched parts for the ND
- Ponds, rocks, wildflowers and new trees in Vale

### Week 1 (v0.1.0-alpha)
Built and passing the automated tests. Only partly tried on a real wheel so far.

- Graphics: cleaner low-poly look, new sky, ground and grass, about 12 times as many trees
- Roads: 0.6 m wider and smoother, with two short links so every road can be reached
- New start point: a car park in the middle of the map
- Trackside: 100 m and 50 m boards, stop signs and lines, tyre walls, gravel run-off
- Launcher that installs, updates and starts the game
- Reverse gear
- Set-up screen for every steering wheel button
- Better mirrors and cockpit
- Handling: toe angles, steering geometry, differential types, handbrake (no button for it yet)
- Parts: ride height, dampers, engine, gearbox, final drive and clutch options

### Before week 1
- Physics rewritten from C++ to C#, running 240 times a second with 8 smaller steps inside each
- Vale map built from open height and road data; solid trees, hedges and buildings
- Car model, cameras, menus, garage, time trials, force feedback
- Low-speed wheel wobble fixed; brake-force distribution and road-car ABS added; road tyres calibrated; air drag added

### Next
1. Speed measured on an older graphics card
2. Separate pages and a live view for control calibration
3. Fuller graphics settings, with presets for older graphics cards
4. New main menu, garage pages, and setup with number boxes
5. HUD layouts, lap graphs and session results

The working list is in [NEXT_TASKS.md](docs/NEXT_TASKS.md).

## Play it

Download `MX-5-Racing-Launcher.exe` from the newest version on the [Releases page](https://github.com/skyxiel/mx-5-racing/releases) and run it. It installs the game and updates it. Windows may warn about an unknown publisher, because the program is not signed. More: [installation.md](docs/installation.md).

## Run it

This is for running the game from its source code.

**You need:** Windows 11, [Godot 4.8 **.NET**](https://godotengine.org/download/windows/) and the [.NET 10 SDK](https://dotnet.microsoft.com/download).

1. Clone this repository.
2. Open `project.godot` in the Godot .NET editor.
3. Press Build, then Play.

**Do not use the Steam version of Godot.** It cannot run C#, and Steam can take over the controller or wheel.

Wheel settings, force-feedback settings and lap times are saved on each PC, not in this repository.

### Keys

| Key | Action | Key | Action |
|---|---|---|---|
| Esc / P | Pause menu | T | Test pad / time-trial start |
| V, 1–5 | Change camera | M | Minimap zoom |
| R | Reset to nearest road | F2 | Next map |
| Backspace | Restart lap | F3 | Force-feedback panel |
| G | Garage | F10 / F11 / F12 | Screenshot / frame-rate counter / debug overlay |

Driving keys, controller and wheel buttons are in Settings > Controls. Full list: [controls.md](docs/controls.md).

**Wheel safety:** if the wheel ever pushes hard or will not stop, press P, Alt-Tab away, or unplug it.

### Test it

```powershell
dotnet test tests/Mx5.Sim.Tests
```

For the game's own check, run the Godot .NET program with `--headless --path . -- --selftest`. Add `--part=drive`, `--part=vale`, `--part=rally`, `--part=race` or `--part=uk` for one part; they can run side by side.

## How it is built

| Folder | What is in it |
|---|---|
| `sim/` | The physics engine. Plain C#, no Godot, runs without graphics |
| `godot/` | The game: scenes, cameras, menus, input, car model |
| `config/vehicle/` | The car's numbers. One database, each value with its source and status |
| `config/garage/` | Parts and builds |
| `track/`, `tools/track/` | Map data and the scripts that generate it |
| `tests/` | Physics and game tests |
| `docs/`, `research/` | Decisions, research, results |

### Rules the project keeps

- **Never invent car or tyre data.** Each value is tagged VERIFIED, PUBLISHED-INCOMPLETE, ESTIMATED, ASSUMED or UNKNOWN. Of the 230 tagged values in the main database, 72 are verified and 29 are still unknown.
- **Never tune the physics to hit a target.** Fits to published data are recorded and are not counted as proof.
- **Never hide a failing test.** Results go in the test log as they are.
- **Big decisions are written down** with their reasons.

### Known gaps

- Cup-car tyre grip, air drag and downforce are estimated or missing.
- It is unknown whether the Cup car races with ABS, so it is off.
- The suspension has no separate wheel mass, because the data for it has not been found.
- The handbrake has no key or button yet, and camber is switched off.
- The full list is in [KNOWN_LIMITATIONS.md](docs/KNOWN_LIMITATIONS.md).

## Guides

[Installing](docs/installation.md) · [Controls](docs/controls.md) · [Graphics settings](docs/graphics-settings.md) · [Mods and setup](docs/vehicle-setup.md) · [Troubleshooting](docs/troubleshooting.md) · [All documents](docs/README.md)

## Where to look things up

| Question | File |
|---|---|
| What is going on right now? | [CURRENT_STATUS.md](docs/CURRENT_STATUS.md) |
| What is next? | [NEXT_TASKS.md](docs/NEXT_TASKS.md) |
| What was the original plan? | [PROJECT_BRIEF.md](docs/PROJECT_BRIEF.md), [PROJECT_BIBLE.md](docs/PROJECT_BIBLE.md) |
| Why was it done this way? | [DECISIONS.md](docs/DECISIONS.md) |
| How does the physics work? | [PHYSICS_MODEL.md](docs/PHYSICS_MODEL.md) |
| Where did a number come from? | [RESEARCH_REGISTER.md](docs/RESEARCH_REGISTER.md) |
| Does it work? | [TEST_RESULTS.md](docs/TEST_RESULTS.md) |
| How do parts and builds work? | [GARAGE.md](docs/GARAGE.md), [MODIFICATION_ARCHITECTURE.md](docs/MODIFICATION_ARCHITECTURE.md) |
| What are the working rules? | [CLAUDE.md](CLAUDE.md) |

## Contributing

Bug reports and ideas are welcome through [Issues](https://github.com/skyxiel/mx-5-racing/issues). For car or part figures, please say where the number comes from.

## Licence

No licence has been chosen yet, so all rights are reserved for now. The map data keeps its own licences, below.

## Credits

Map data: © OpenStreetMap contributors (ODbL 1.0) and Environment Agency heights (Open Government Licence v3.0). Full wording is in [CREDITS.md](CREDITS.md). No satellite imagery is used.

This is an independent project. It is not connected to or endorsed by Mazda.
