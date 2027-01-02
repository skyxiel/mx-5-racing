# Development roadmap

The plan for turning the game into a serious simulator, from the owner's directive of 2027-01-02. It replaces `MASTER_ROADMAP.md`.
Why each item is here: [PROJECT_AUDIT](PROJECT_AUDIT.md). Models and effort: [AI_MODEL_ALLOCATION](AI_MODEL_ALLOCATION.md).

## 1. How the work runs

- **One release per finished stage**, or when the owner asks (owner, 2027-01-02). Packages merge into `unfinished2` without a release.
- **Small feel changes are made on the owner's PC while they drive.** Every package therefore keeps its estimated numbers in data files with a stated range, never in code.
- **Two lanes.** The *core lane* changes `sim/Model/Vehicle.cs`, `VehicleState.cs` or the order of the physics step. Only one core package runs at a time. *Free lane* packages own separate files and can run beside it.
- **At most two threads at once** unless the owner says otherwise. This keeps usage and merge clashes low.
- **A package is done when** its "done when" test passes, the full physics suite passes apart from known failures, the bench (2.1) has been run before and after, and its documents are updated. L3 and L4 packages also need a review by someone who did not write them.
- **Numbers are reserved** so that threads do not clash: package *s.n* uses ADR-3*sn* and KL-3*sn* (package 2.3 uses ADR-323 and KL-323). Register entries: stage 2 from RR-340, stage 3 from RR-370, stage 4 from RR-400, stage 5 from RR-420, stage 6 from RR-440.
- **Shared files:** `CarSpec*.cs`, the two car data files and `PHYSICS_MODEL.md` are touched by many packages. Each package edits only its own section. Package 2.2 splits the code for this.

**Size** is relative effort, judged from earlier work in this project: **S = 1** (like road temperature, PR 57), **M = 3** (like crash physics, PR 59), **L = 6** (like the go-karts, PR 65), 2 in between. They are judgements, not measurements.

**Level** is the directive's section 20.2: L1 routine, L2 standard, L3 advanced, L4 critical.

## 2. Overview

| Stage | Content | Packages | Size | Release after it |
|---|---|---|---|---|
| 1 | Audit and plan | this document | – | No |
| 2 | Core MX-5 physics | 2.1 to 2.10 | 32 | Yes |
| 3 | Environment and mechanical | 3.1 to 3.7 | 18 | Yes |
| 4 | Daytona Milton Keynes | 4.1 to 4.3 | 7 | Yes, or together with stage 5 |
| 5 | Karts | 5.1 to 5.3 | 8 | Yes |
| 6 | MX-5 modifications | 6.1 to 6.3 | 7 | Yes |
| 7 | Immersion and telemetry | 7.1 to 7.4 | 8 | Yes |
| 8 | Race systems and computer drivers | 8.1 to 8.3 | 12 | Yes |
| 9 | Validation and refinement | 9.1 to 9.3 | 7 | Yes |

The total is 99, for the MX-5, the karts and the shared systems. The other vehicles follow (section 14). Stage 2 is the most valuable part and a third of it. **If usage gets tight, packages 2.1 to 2.5 and 2.8 alone (22 points) give the largest gain in driving.** The owner agreed to start with these six on 2027-01-02. The rest is decided afterwards, except 4.1, which was asked for at the same time.

Package 4.1 (measuring Daytona) needs nothing from stage 2 and fits beside it as free-lane work. So does 7.1 (telemetry), which would also help judge the physics.

## 3. Stage 2: core MX-5 physics

Order: 2.1 and 2.8 side by side, then 2.2, then the core lane 2.3, 2.4, 2.6 in that order. Beside the core lane: 2.7 and 2.9 as soon as 2.2 is done, 2.5 once 2.3 is done. 2.10 closes the stage.

### 2.1 Measuring bench and physics version
- **Goal:** one command that measures every car the same way and writes the tables in `VALIDATION_RESULTS.md`: skidpad, braking, acceleration, step steer, slow sine steer, kerb strike, camber sweep, coast down, three laps. Lap records and ghosts get a physics version, so old laps are kept but not ranked against new ones.
- **Owns:** `sim/Headless/Bench*.cs`, a `bench` command in `tools/Mx5.Sim.Runner`, `docs/VALIDATION_RESULTS.md`; in the game `leaderboard.gd`, `ghost_store.gd` and the lap record files.
- **Also check:** whether the installed game can take changed car numbers without a new build. If not, add an override file in the player's folder for the driving sessions.
- **Done when:** two runs give identical tables in under two minutes, and a record from 0.3.3 shows as "older physics".
- **Level 2, size 3 (M). Free lane. Needs:** nothing.

### 2.2 Divide the vehicle model
- **Goal:** the same physics in separate files: suspension, steering, tyres, brakes, powertrain, aero, each with its own part of the car specification.
- **Owns:** everything in `sim/Model`, `sim/Parameters/CarSpec*.cs`.
- **Done when:** every car gives **bit-identical** results to 0.3.3 in all bench runs, and no step is more than 3 % slower.
- **Level 3, size 3 (M). Core lane. Needs:** 2.1.

### 2.3 Wheel mass, tyre springiness and contact patch
- **Goal:** each wheel moves up and down with its own mass between the suspension and a springy tyre, and the tyre reads the road over its length instead of at one point.
- **Specification:** PHYSICS_MODEL §7.16 and the tests already listed in KL-057. Vertical stiffness is an estimate with a range (180 to 300 kN/m in `numerical_simulation.md`; find a source).
- **Owns:** `sim/Model` suspension files, a new `sim/Tyres/ContactPatch.cs`, tyre vertical keys in the car data.
- **Done when:** wheel hop and body frequencies match the hand calculation within 2 %, static ride height and loads are unchanged within 0.1 %, energy stays balanced, results converge at a finer timestep, and the player's car costs less than twice today's time. Rivals may keep the simple model.
- **Also:** KL-020 (test TNum11) is fixed or explained here.
- **Level 4, size 6 (L). Core lane. Needs:** 2.2, 2.8 for stiffness values.
- **Done 2027-01-02 (ADR-323, KL-323).** Rivals use it too. Kerbs are felt only once 2.5 gives the circuits kerb shapes: declare them with `IGround.HasDetail`, edges at least 10 mm wide (PHYSICS_MODEL §7.16.3). For 2.4: real wheel paths go where the constants κ stand now (§7.16.1); the road MX-5's wheels can hang 242 mm down, which is much too far; and a road read at one point should see a round wheel in a pitched car as well (§7.16.3, with a rule for it). For 2.5: read over the tyre's length, kerbs are felt by round wheels already. For 2.6: the new values are listed in §7.16.7; `AccelerationE` is not what a driver feels (§7.16.2).

### 2.4 Suspension movement and camber
- **Goal:** camber, toe, track and roll-centre height change with wheel travel per axle; anti-dive and anti-squat; camber changes tyre force and best grip; caster gives camber with steering; real droop limits.
- **Specification:** PHYSICS_MODEL §7.3 and §7.5, KL-058. Tables from estimated ND geometry, with a low, middle and high case.
- **Owns:** `sim/Model` suspension and tyre files, `sim/Tyres/Mx5T1.cs`, `tools/suspension/` (new table maker), suspension keys.
- **Then refit:** the road tyre is fitted again to its two published figures, because it currently hides the camber effect. Say so in the decision record.
- **Springs of the road car:** run the bench with both sets, 23.5 / 11.8 N/mm (today's data) and 27.3 / 17.5 N/mm (`docs/research/stage2_missing_numbers.md` section 3), then choose one before the refit and give the reason in the decision record.
- **Done when:** the best skidpad camber is negative and moderate, load transfer matches a hand calculation with roll centres, and the bench shows each of the three cases.
- **Level 4, size 6 (L). Core lane. Needs:** 2.3, 2.8.
- **Done 2027-01-02 (ADR-324, KL-324), for the MX-5s.** Spec: PHYSICS_MODEL §7.20. Tables: `config/vehicle/suspension/mx5_nd.json`, made by `tools/suspension/make_tables.py`; another car gets its movement by a table of its own and the keys `suspension.geometry`, `rest_height_*` and `droop_from_rest_*`. Left for others:
  - **2.5:** every wheel is round now, also on a road read at one point, and the kerb tests pass with leaning wheels. Nothing else changes for kerbs.
  - **2.6:** let the wheel swing about its kingpin (it still turns about its own centre) and check the scrub radius: Mazda writes of a negative kingpin offset, the data hold +15 mm (RR-352). The caster's lean is in already, its jacking is not. KL-022 stands at −9.8 %.
  - **3.2:** heat and wear across the tread can read each wheel's real lean from `Diag.Camber`.
  - **3.5:** a bent arm can change camber and toe of one wheel through `StaticCamberRad` and `ToeRad`.
  - **5.2:** the kart keeps its own frame model; its tyres have no camber numbers.
  - **6.1:** a camber dial only needs its garage file, the physics takes it. Caster too, but its trail is a number of its own.
  - **7.x or the next look at the cars:** draw the lean. `SimVehicleAdapter.cs` passes travel and steering only.

### 2.5 Kerbs and asphalt that you can feel
- **Goal:** kerbs with a real profile, height and paint grip, and asphalt with measured-type roughness by age, in the physics and in the picture.
- **Owns:** `sim/Road/KerbLayer.cs` (new), `sim/Surface`, `config/sim/surfaces.json`, kerb drawing in `track_builder.gd`, kerb data per circuit.
- **Done when:** the drawn kerb and the physical kerb agree to 5 mm, smooth-road tests are unchanged with kerbs off, rivals still finish on every circuit, and no kerb throws the car in a way the bench shows to be a numerical fault.
- **Level 3, size 3 (M). Free lane. Needs:** 2.3.

### 2.6 Steering feel
- **Goal:** Ackermann from the published lock angles, rack and column friction, a simple power steering model, flexibility between wheel and tyre, weight jacking. Replace the speed-dependent drag in the force feedback.
- **Owns:** `sim/Model` steering files, `sim/Ffb`.
- **First:** the owner tries today's force feedback on the wheel (see section 11). Do not build on an unfelt base.
- **Done when:** parking, on-centre and cornering torque follow the expected shape, TNum9 (KL-022) passes or is explained, and the force never oscillates hands-off.
- **Level 3, size 3 (M). Core lane. Needs:** 2.4, owner's wheel test.

### 2.7 Brakes with pressure and heat
- **Goal:** pedal to pressure to torque, disc temperatures, pad friction by temperature, fade, pad wear, adjustable balance where a car has it, and a pulsing ABS.
- **Specification:** PHYSICS_MODEL §7.13 and §7.15.
- **Owns:** `sim/Brakes/` (new), brake keys.
- **Done when:** heat in equals heat out within 1 % over ten stops, repeated stops fade and recover, and one cold stop still matches the published 34.1 m.
- **Level 3, size 3 (M). Free lane after 2.2.**

### 2.8 Find the missing numbers
- **Goal:** sourced values or ranges for tyre vertical and camber stiffness, ND suspension geometry, spring rates, brake parts, drag and lift, inertia, engine part throttle. Research only.
- **Owns:** `docs/research/`, proposals for RESEARCH_REGISTER and the car data.
- **Done when:** every item has a value with a source, or a labelled estimate with a range and the reasoning.
- **Result:** `docs/research/stage2_missing_numbers.md` (2027-01-02). Values are proposals; the package that uses a row enters it in the car data.
- **Level 3, size 1 (S). Free lane. Needs:** nothing, start early.

### 2.9 Engine, clutch and manual gearbox
- **Goal:** throttle map by rpm, clutch heat and slip, springy driveshafts, and a true manual gearbox for the road car (gate, clutch, missed shifts, rev matching), with today's automatic help as an option.
- **Owns:** `sim/Powertrain`, clutch and gearbox keys, gear input in `godot/input`.
- **Done when:** the quarter mile stays inside the published band, an abused clutch overheats, and the Cup car's sequential shifting is unchanged.
- **Level 3, size 3 (M). Free lane after 2.2.**

### 2.10 Close the stage
- **Goal:** full bench for every car, rivals re-measured with `tools/race_bench`, one driving session with the owner, numbers adjusted inside their ranges, one release.
- **Done when:** the owner has driven the Cup car and the road car and the release is ready to publish.
- **Level 2, size 1 (S). Needs:** all of the above.

## 4. Stage 3: environment and mechanical

| Id | Goal | Owns | Needs | Done when | Level | Size |
|---|---|---|---|---|---|---|
| 3.1 | **Air:** temperature, pressure, humidity and wind in one place; density changes power and drag; wind and side force act on the car | `sim/Weather/Atmosphere.cs`, aero files | 2.10 | Density matches the standard atmosphere; power follows the published SAE correction; a side wind pushes the car the right way | L3 | 3 |
| 3.2 | **Tyre heat across the tread:** inner, middle and outer; dirt picked up off track; flat spots; heat changes stiffness | `sim/Tyres/TyreConditions*.cs`, tyre data | 2.4 | Too much camber heats the inside, too much pressure the middle; energy balances | L3 | 3 |
| 3.3 | **Engine heat:** coolant, oil, radiator, loss of power, damage when ignored | `sim/Powertrain/EngineHeat.cs` | 2.9, 3.1 | A normal race settles; a blocked radiator overheats | L3 | 3 |
| 3.4 | **A living track:** rubber, dust and water moved by cars, on a grid | `sim/Surface/TrackState.cs` | 2.5 | The dry line forms only where cars drive; cost stays under 5 % with 20 cars | L3 | 3 |
| 3.5 | **Damage that bends real parts:** suspension arms, steering, brakes, lost wheels; fuel moves the balance | `sim/Crash`, `FuelTank.cs` | 2.4, 2.7 | A bent arm changes camber and toe at that wheel only | L3 | 3 |
| 3.6 | **Gauges and warnings:** coolant, oil, fuel, brakes, ABS, lamps in the cockpit | `car_cockpit.gd`, HUD panels | 3.3, 2.7 | Every gauge shows the physics value | L2 | 1 |
| 3.7 | **Close the stage:** bench, long race test, driving session, release | documents only | all above | A 30-minute race runs without errors | L2 | 2 |

Only 3.1 is core lane. 3.2 to 3.5 own separate files and can run two at a time.

## 5. Stage 4: Daytona Milton Keynes

| Id | Goal | Owns | Needs | Done when | Level | Size |
|---|---|---|---|---|---|---|
| 4.1 | **Measure it:** settle 1158 m against 1360 m, direction, 11 corners, widths, heights from open 1 m laser data, kerbs and pit lane from aerial pictures and the venue's own pages | `docs/MK_DAYTONA_RESEARCH.md` | nothing, can start now | Length within 2 % of a sourced figure, or the difference explained; each value has a source and a confidence | L2 | 1 |
| 4.2 | **Rebuild it** (done without kerbs and banking, ADR-342): line, banking, heights, kerbs, run-off, tyre walls, pit lane, buildings, floodlights | `tools/track/build_kart_tracks.py`, `track/geometry/kt_*` | 4.1, 2.5 | Checks against 4.1 pass; frame rate within the project's limits | L2 | 3 |
| 4.3 | **The same laser heights for the British circuits:** banking and cross-slope | `tools/track/build_uk_circuits.py`, `track/geometry/uk_*` | 4.1, 2.5 | Known banked or cambered corners show the right sign; rivals finish everywhere | L2 | 3 |

## 6. Stage 5: karts

| Id | Goal | Owns | Needs | Done when | Level | Size |
|---|---|---|---|---|---|---|
| 5.1 | **Kart data:** SR5 after its upgrade (10 hp, Heidenau tyres), DMAX engine curve, weights, gearing, seat position, tyre sizes | `docs/research/karts.md`, kart part of `tools/cars/car_data.py` | nothing | Every value sourced or labelled | L2 | 1 |
| 5.2 | **The frame as a spring:** twist between the axles, seat and driver weight, caster lifting the inner rear, clutch and engine heat | `sim/Model` kart file, kart keys | 2.4, 5.1 | The inner rear lifts from caster and twist without the present substitute; twist matches a hand calculation; cars stay bit-identical | L4 | 6 |
| 5.3 | **Set the grip again** from tyre ranges, on the corrected track, and compare with the record of 71.6 s. No lap-time fitting hidden in the grip | kart tyre keys, `docs/KART_PHYSICS.md` | 4.2, 5.2 | The difference from the record is stated and explained; the owner has driven both karts | L3 | 1 |

5.2 is core lane.

**Asked by the owner, 2027-01-02, for this stage:** a driver weight setting in kg for the karts (driver and gear, plus any ballast), so the kart is as heavy as the person driving it. Build it with 5.2, which already carries driver weight. The venue's class weights are in `MK_DAYTONA_RESEARCH.md` section 12.

## 7. Stage 6: MX-5 modifications

| Id | Goal | Owns | Needs | Done when | Level | Size |
|---|---|---|---|---|---|---|
| 6.1 | **New settings that now matter:** camber, caster, single gears, brake pads, ducts, balance, cooling | `config/garage/setup`, `tools/cars/build_cars.py`, `setup_help.gd` | stages 2, 3 | Each setting changes the bench in the expected direction | L2 | 3 |
| 6.2 | **Use the sourced research:** connect `research/modifications/` to garage parts with its sources and uncertainty | `config/garage/components`, `tools/research` | 6.1 | Every connected part names its source; conflicts are listed | L2 | 3 |
| 6.3 | **Turbo and breathing:** lag, intake, exhaust, tune | `sim/Powertrain` | 3.3 | Boost builds over time; power matches the published kit figure | L3 | 1 |

## 8. Stage 7: immersion and telemetry

| Id | Goal | Owns | Needs | Done when | Level | Size |
|---|---|---|---|---|---|---|
| 7.1 | **Telemetry in the game:** record laps, graphs, compare two laps by distance, export. Reuse the tested part of branch `claude/project-thread-fvaaoc` | `sim/Telemetry/` (new), `godot/ui/menus/telemetry_*` | nothing, can start now | Two laps of one file compare as identical; recording costs under 1 % | L2 | 3 |
| 7.2 | **Seat and view:** field of view from screen size and distance, seat position, head movement from real forces, mirrors | `godot/cameras`, `drive_seat.gd` | nothing | Field of view agrees with geometry; frame rate stays within limits | L2 | 2 |
| 7.3 | **Sound from the new physics:** gearbox, brakes, clutch, suspension knocks, limiter | `CarSoundSynth.cs` | stages 2, 3 | Each sound follows its signal | L2 | 2 |
| 7.4 | **Force feedback details:** kerbs, flat spots, loss of grip, from forces and not effects | `sim/Ffb` | 2.6, 3.2 | Felt and approved by the owner | L3 | 1 |

## 9. Stage 8: race systems and computer drivers

| Id | Goal | Owns | Needs | Done when | Level | Size |
|---|---|---|---|---|---|---|
| 8.1 | **Race weekend:** practice, qualifying, grid from times, formation lap, rolling start, kart sessions by time | `sim/Race/Session*.cs`, `race_session.gd`, session pages | 7.1 | A weekend runs from practice to results and can be saved | L2 | 3 |
| 8.2 | **Rules:** yellow flags enforced, slow zones or safety car, driver changes for endurance | `RaceField.Rules.cs` | 8.1 | Each rule has a test race | L2 | 3 |
| 8.3 | **Better drivers:** own tyre heat, mistakes under pressure, weather planning, more overtaking | `RaceDriver.cs`, `DriverStyle.cs`, `RaceLine.cs` | stages 2, 3 | `race_bench` shows more clean passes and no more contact than before | L3 | 6 |

## 10. Stage 9: validation and refinement

| Id | Goal | Owns | Needs | Done when | Level | Size |
|---|---|---|---|---|---|---|
| 9.1 | **Independent comparison** with the owner's iRacing recordings, from branch `claude/project-thread-1ve63t`. iRacing is another simulator, so agreement is useful but not proof | `sim/Compare` | 2.10, recordings | Same inputs, both cars, differences listed | L3 | 3 |
| 9.2 | **Speed on the owner's PC** with everything on | settings and budgets | all | 20 cars at the project's target frame rate | L2 | 1 |
| 9.3 | **Final review:** every ESTIMATED value with its range and its effect on lap time; long races; open faults | documents, tests | all | Review by a model that wrote none of it | L4 | 3 |

## 11. What only the owner can provide

| What | For | Effort for the owner |
|---|---|---|
| Try the force feedback on the Thrustmaster, starting with "Check direction" | 2.6 | 10 minutes |
| Drive the Cup car and the road car, and say what feels wrong | 2.10 and the end of every stage | 20 minutes |
| A few clean laps in iRacing's MX-5 Cup, recorded as telemetry files | 9.1 | 30 minutes |
| After a visit to Daytona: onboard video, lap times, which kart, a walk-round photo of a kart | 4.1, 5.3 | On a normal visit |

None of these stops work from starting.

## 12. Paused work

| Branch | What it holds | Plan |
|---|---|---|
| `claude/project-thread-1ve63t` iRacing match | File reader and car comparison, tested; page not tried | Used in 9.1. Its `Vehicle.cs` and car data changes are dropped |
| `claude/project-thread-fvaaoc` driving line | Coach calculations tested; game side never run | Calculations used in 7.1. The line itself stays optional |
| `claude/project-thread-0tl3px` off-road | Suspension recorder, map, never built | Wait for 2.3, which makes off-road suspension real |
| `claude/project-thread-c56iz2` co-driver | 77 voice clips, not connected | Independent of the plan. Any time the owner asks |

## 13. Risks

| Risk | What limits it |
|---|---|
| Estimated numbers look like facts | Every value keeps its tag and range; VALIDATION_RESULTS shows what is fitted |
| A new model makes driving worse | Bench before and after; old behaviour stays selectable inside a stage until the owner has driven it |
| Rivals crash after every change | `race_bench` at the end of each stage; rivals may keep the simple wheel model |
| Too slow with 20 cars | Time limit per package; fewer details for rivals |
| Usage limit stops work halfway | Small packages, each merged when done; commits pushed as they are made |

## 14. The same detail for every vehicle

Owner, 2027-01-02: every new and existing vehicle should eventually get this much detail. The MX-5 goes first, because the other cars use the same physics and gain from stage 2 as soon as it is done. What each of them then still needs is its own data.

**Every vehicle gets the same five things:**
1. Its exact version and year, and a specification table with a source or a label for every value.
2. Its own suspension, tyre, brake, engine and gearbox numbers, instead of ones borrowed from another car.
3. A run on the measuring bench (2.1), with its own table in `VALIDATION_RESULTS.md` against published tests.
4. A list of what is unknown or estimated, with the effect of the range.
5. A drive by the owner.

| Group | Vehicles | When |
|---|---|---|
| MX-5 | Cup 2026, road ND2 | Stages 2 and 3 |
| Karts | Sodi SR5, DMAX | Stage 5 |
| Road and race cars | Caterham Seven 420R, Mini, 205 GTI, Escort, Evo, Silvia S15, Mustang, 911 Cup | After stage 3, one package per car. Order is the owner's choice |
| Single-seater | Hill climb car | Last of the existing ones; needs wing and floor data |
| New vehicles | any | Do not count as finished until the five points are done |

These packages are **not** in the total of 99. Expect about 1 to 3 points per car, more where the car needs physics that the MX-5 does not have. Data: L2, Sonnet 5.6, medium. New physics: as the matching stage 2 package.
