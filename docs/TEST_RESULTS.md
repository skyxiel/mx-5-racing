# Test results

Honest record of what was run, on what, and the result. Untested work is listed as untested.

## 2027-01-02: suspension movement and wheel lean (package 2.4, ADR-324)
- **Full physics tests: @@SUITE@@.** The one failure is known (T-NUM-9 slow full lock, KL-022, now −9.8 %).
- **Done-when list of the roadmap:**

| Asked | Measured |
|---|---|
| Best skidpad camber negative and moderate | Cup −2° in all three cases (1.09 g), road car −3, −3 and −1° (low, middle, high case: 0.93, 0.94, 0.96 g). On the bench upright wheels hold 0.7 to 0.8 % less than the best and −6° 2.4 to 2.9 % less. Before, every camber gave the same grip |
| Load transfer matches a hand calculation with roll centres | Both cars, all three cases: loads within 1 %, roll within 2 %. With roll centres on the road the front would be 5 to 10 % off |
| The bench shows each of the three cases | Table "Suspension cases" in `VALIDATION_RESULTS.md` |

- **Load transfer by hand** (front and rear in N, roll in degrees; hand figure in brackets), steady turn at 0.29 g:

| Car, case | Front | Rear | Roll |
|---|---|---|---|
| Road, low | 542 (548) | 569 (567) | 1.971 (1.968) |
| Road, middle | 465 (470) | 503 (500) | 1.621 (1.625) |
| Road, high | 420 (424) | 445 (443) | 1.406 (1.411) |
| Cup, low | 558 (561) | 423 (422) | 0.713 (0.700) |
| Cup, middle | 523 (526) | 416 (415) | 0.650 (0.638) |
| Cup, high | 505 (508) | 398 (398) | 0.611 (0.600) |

- **Anti-dive and anti-lift** as angles: road car 3.6 to 3.8° and 22.0 to 22.5° (Mazda 3.7 and 22.2), Cup 3.3 and 21.4 to 21.8° at its lower height. The nose dips 1.2° instead of 2.1 (road), 0.45 instead of 0.74 (Cup).
- **Newton's laws** for every mass, 200 random states per car and case: wheel within 0.006 N, whole car 0.07 N, turning 1.1 N·m, also on a kerb. The tests draw each wheel a second time from its table, without the model's equations.
- **Energy:** 0.04 % (Cup) and 0.06 % (road car) unaccounted over three seconds of steering and braking on a wavy road at 1/1920 s, half of it with half the step. From one moment to the next within 0.02 W, while brakes and tyres take up to 800 kW.
- **Finer steps:** two seconds of braking late into a turn end within 8, 3 and 2 mm and 0.19, 0.08 and 0.06° of 64 substeps with 4, 8 and 16.
- **Braking in a turn** (the first review of 2.3): 480 cases, two cars, three speeds, ten pedals, eight steering angles, 1.5 s. A road read at one point against a round wheel, largest difference: Cup 5.8° before, 0.12° now; road car 2.3° before, 1.0° now. More than 1° apart in 30 cases before, in none now.
- **The same manoeuvre, before and after the package** (pedal 0.5, steering 0.15, 30 m/s): the Cup car turns 30° in 1.5 s instead of 53°. With anti-dive and anti-lift taken out it is 47°; no other part of the change matters much. The inside rear wheel keeps 0.2 kN on the road and no longer locks. Road car 43° instead of 39°.
- **Could the tests pass with a wrong model?** @@MUT@@
- **Switched off** (`suspension_geometry` 0, old car data): 117 of 117 runs of `tools/physics_compare` bit-identical to physics version 3.
- **Cost:** about 1 µs more per substep and car (Cup 2.9 to 3.9 µs on a flat road, 3.8 to 4.9 with everything on; one core of a cloud machine, old and new in turn).
- **Refit of the road tyre:** 0.95 g and 34.1 m again, in 16 of 16 combinations of the estimates. That is the fit, not a proof.
- **Changed tests:** 7. One showed a real fault: a parked car crept 20 mm a minute, because standing tyres pulled. The other six had limits or hand sums for upright wheels or the old springs; the 36 golden tyre values were recorded again for the same tyres.
- **Game:** @@GAME@@
- **Not tested:** nobody has driven it, and the force feedback has not been felt on a wheel.

## 2027-01-02: MX-5 model years, Silvia S13 and S14 (ADR-156)
- **Full physics tests: 3381 of 3382 passed.** The one failure is known (T-NUM-9 slow full lock, KL-022). New: nine cases that compare each new car with the one it is like (sizes its own, mass, engine, gears, grip and parts on offer the same); every new build also runs in the existing car tests.
- **Game self-test, part main: 0 failures. Pad menus: 279 checks, 0 failed.** The other self-test parts run on GitHub.
- `build_cars.py` run again changes nothing. Pictures of all nine cars and of the model page looked at.
- **Not tested:** driven by a person, frame rate on a real graphics card.

## 2027-01-02: wheels with mass on springy tyres (package 2.3, ADR-323)
- **Full physics tests: 1993 of 1994 passed**, after the two reviews. The one failure is known (T-NUM-9 slow full lock, KL-022). T-NUM-11 (KL-020) passes now and is off the list of known failures.
- **Done-when list of the roadmap:**

| Asked | Measured |
|---|---|
| Hop and body frequencies within 2 % of hand calculation | 0.2 % (both MX-5s, front and rear) |
| Ride height and loads at rest within 0.1 % | 0.000 % |
| Energy balanced | 0.037 % unaccounted at 1/1920 s, half of it with half the step (limit 0.1 %) |
| Results converge | Order 1.000; step steer 1.4 cm sideways at 1/1920 s (limit 2); 50 mm kerb at 30 m/s: peak within 0.3 % and time in the air within 1 ms of 64 substeps, at 4, 8 and 16; all eleven cars at 20 to 65 m/s: peak within 2.4 % with 4 and 1.1 % with 8 (review 2) |
| Player's car under twice the time | Cup 5.5 to 5.7 µs per substep before, 5.8 to 6.1 after, with everything on; on a flat road 7 to 12 % more |

- **Against hand calculations** (`WheelLoadTests`): load transfer in a steady turn 0.05 to 0.28 % off (0.15 to 2.2 % before), wheel loads while braking in a turn 1.8 % at worst (3.0), the cornering force that lifts the inside front wheel 1.8 % (3.7). The hand sums now count the wheels' own mass and the tyres in series with the springs.
- **Could the tests pass with a wrong model?** 14 mistakes were put into the equations one at a time (signs, missing terms, wrong lever arms); every one was caught. The two reviews then found 12 that were not, in car data, fuel, patch, outputs and wheel solve, such as front and rear tyre stiffness swapped. New tests catch those 12 too, each put in again.
- **Ranges:** both MX-5s through the whole bench at both ends of every estimate: cornering, braking, acceleration and laps within 0.1 %, understeer ±2 %, lean ±4 %, 50 mm kerb peak −11 to +17 %.
- **Stability** (T-NUM-8): 12 speeds, 4 manoeuvres, 3 step sizes, 144 runs without a failure. Kerbs at 1 to 65 m/s on every car, with its own figures and with the quickest and slowest wheels its estimates allow: all settle, and the peaks with 4 and 8 substeps lie within 2.0 % of each other.
- **Switched off** (`wheel_mass_model` 0, `wheel_solve_theta` 1): 109 of 117 runs of `tools/physics_compare` bit-identical to the version before, checked again after the reviews. The other 8 are the Cup car, whose tyre radius changed on purpose. Computer drivers keep their new rule for gears.
- **Force feedback:** wheel held still, the torque changes by 0.00013 N·m per tick at most in a bend; hands off and straight, no shaking from 0 to 55 m/s.
- **Changed tests:** 15. Thirteen had hand sums or limits for weightless wheels. W-3 (when the inside front wheel lifts) had passed while the car lay on its roof, and the garage's skid pad had read a spinning car; both now check that the car is still cornering. T-NUM-11 holds the car still, because its reference is only right then.
- **Loose ground**, 25 m/s on gravel, front left load rms of its resting load, before and after: road MX-5 8.4 and 24.4 %, Escort 14.7 and 20.9 %, Cup 21.6 and 21.5 %; dirt 6.7 and 18.8, 14.0 and 15.5, 19.4 and 21.0 %. The same with 4, 8 and 16 substeps.
- **Computer drivers** (ADR-323 item 11), standing start over 60 m: Mini 6.79 to 6.07 s, Caterham 5.61 to 5.15 s, Mustang 5.92 to 5.42 s. Twelve two-lap races at Knockhill with a mixed grid, old and new physics: 14 and 33 contacts before the rule, 20 and 16 with it; mean finish 134.8 and 134.4 s.
- **The game's self-test without a screen:** all 23 parts that GitHub runs, 0 failures (main, uk, street, stages, race, touge, drift, docks, replay, ghosts, foot, debug, crash, cinema, builder, karts, seven events); input layer 159 checks and pad menus 243 checks, 0 failed. The first try on GitHub had failed in part race; that was the gear change above. The part now measures the player's car on an empty road, with the same limits as before.
- **Not tested:** nobody has driven it, the force feedback has not been felt on a wheel, and no circuit has shaped kerbs yet.

## 2027-01-02: Daytona Milton Keynes rebuilt (ADR-342)
- Self-test part karts: 0 failures. Autopilot lap 98.1 s, no wheel off the road; the pit lane is clear, tarmac and within 0.07 m of the height the physics uses.
- Physics tests FastLap, CarRange and Race: 95 of 95. Best computer laps: SR5 77.8 s (record 71.6), DMAX 66.2 s (best seen 64.2). Karts not retuned.
- `--budget`: 0.88 M triangles, 744 draws (before 0.78 M, 689); with a race 0.87 M, 671. Limits 2.5 M and 1500. Software drawing, 320x180.
- **Not tested:** a person driving it, a real graphics card, the frame rate.

## 2027-01-02: the older MX-5s (ADR-155)
- Car, garage and catalogue tests: 1670 of 1670 passed, with new checks that each has its own sizes and the ND's mass, gears, engine and grip.
- Self-test part main: 0 failures; each stands still and drives off with its wheels on the simulated ones. Pad menus: 268 checks, 0 failed, including every setting of the three.
- One car is about 45,000 triangles close up (limit 70,000).
- **Not tested:** nobody has driven them, and there is no time from a real graphics card. The full physics tests run in the pull request.

## 2027-01-02: the vehicle model in parts (package 2.2, ADR-322)
- Full physics tests: 1886 of 1888 passed, before and after; the two failures are the known ones (KL-020, KL-022).
- Bench: all 117 fingerprints and every table unchanged. `tools/physics_compare`: 117 of 117 further runs and all 2919 car values identical.
- Time per substep, one core of a cloud machine, old and new in turn: Cup 5.9 to 4.9 µs (7.3 to 6.4 with rain, fuel, damage and surfaces), Evo 6.3 to 5.3, SR5 5.7 to 4.7.
- The game project builds. **Not tested:** the game itself was not started, and nobody has driven it.

## 2027-01-01: track builder in 3D, with bridges (ADR-185)
- Full physics tests: 1197 of 1199 passed; the two failures are the known ones (KL-020, KL-022). New since: 8 computer cars race 3 laps over and under a bridge, all finish, each on its own level.
- Self-test part builder: 0 failures, with an autopilot lap of the Bridge circuit (79.8 s, no barrier touched). Parts race and uk1: 0 failures. Pad menus: 214 checks, 0 failed, in a fresh user folder; two garage design checks fail when the test runs again on the files of an earlier run, also without this change.
- After combining with crash physics and road heat: TrackPlan and crash tests 20 of 20, self-test parts builder, race and crash 0 failures, pad menus 214 checks, 0 failed. The full suite then runs in the pull request.
- Cost to draw the Bridge circuit: 0.99 M triangles and 712 draws, with a race 0.99 M and 716 (limits 1.5 M / 800 and 2.5 M / 1500).
- Pictures looked at: the builder in both views, all three bridge looks from above and below.
- **Not tested:** a person using it, a real controller, a real graphics card. A full race with pictures was stopped after 9 minutes because the cloud draws too slowly.

## 2027-01-01: go-karts and Daytona Milton Keynes (ADR-270)
- Physics suite: 1238 of 1240 passed; the two known failures (KL-020, KL-022) are unchanged. Three tests that assumed a car's tyre (reference load, relaxation length, rain grip) now allow for the karts.
- SR5: 51.5 mph, 0-30 mph 9.2 s, 1.12 g on the skid pad, best computer lap 78.4 s (real record 71.6 s). DMAX: 70.5 mph, 0-30 mph 6.8 s, 1.79 g, 65.8 s. Full stick on a gamepad does not spin either of them from 8 to 22 m/s.
- Self-test parts drive, race, debug, crash and karts (new), after merging crash physics and track heat: 0 failures. Parts cinema and foot and the pad menus (190 checks) passed before that merge.
- Races of 12 karts over 5 laps ran to their result with both karts, all driven by the computer.
- Drawing at the heaviest place: 0.78 M triangles and 622 draw calls in the race check (limits 2.5 M and 1,500), 1280x720, without a graphics card.
- **Not tested:** a person driving, a controller or a wheel in the hand, a real graphics card, the frame rate.

## 2027-01-01: hill climb single-seater's body and new engine sounds (ADR-150)
Self-test main and race parts: 0 failures; the single-seater stands still, drives off and has its wheels on the simulated ones. Sound, car and garage physics tests: 698 of 698. Firing notes: V8 233 Hz at 3500 rpm, flat six 300 Hz at 6000 rpm, racing V8 533 Hz at 8000 rpm, each within 3 dB of the four's loudness. Only the V8 has a strong note below its firing note (0.45 of it; flat six 0.26, racing V8 0.02). About 20,000 triangles for the car without driver. Not judged by ear, not driven by a person.

## 2027-01-01: weather within the race (ADR-160)
- Physics tests for weather, wear and rain races: 22 of 22 passed. 40 seeds, wet and dry start, races of 150 s, 10 min and 90 min: the change always falls before 46 % of the race. The full suite runs in the pull request's checks.
- Self-test parts main, race, drift, debug and the drag event: 0 failures. One of the drag runs crashed in the engine while building Vale's terrain, before any weather code; see KL-161.
- Drawn without a graphics card: rain arriving at Brands Hatch with 12 cars, "Pit for dry tyres" on a drying Knockhill, the weather menu.
- **Not tested:** a person driving it, a controller, a real graphics card.

## 2027-01-01: ghost cars and leaderboards (ADR-170)
- Self-test: main part, ghosts (new), race, replay, rally, stages1, uk1, builder, debug, and the events ta_knockhill and sprint_dunsfold: 0 failures. Pad menus: 173 checks, 0 failed.
- Three ghosts: 10,700 to 18,100 triangles each close up, one mesh each, coarser further away; about 0.03 ms of script per picture. Making their shapes took 0.3 to 1.3 s in the cloud, while the map loads.
- The physics library was not changed, so its tests were not run again.
- **Not tested:** a person driving against them, a controller in the hand, a real graphics card.

## 2026-12-29: cars for the other series (ADR-150)
- Physics suite: 1172 of 1174 passed; the two known failures (KL-020, KL-022) are unchanged. 40 new tests for the cars (`CarRangeTests`) and the drive layouts.
- 0 to 60 mph and top speed in the simulation: Mini 9.7 s, 98 mph; 205 GTI 7.5 s, 130 mph; Escort 5.9 s, 115 mph; Evo VI 5.2 s, 151 mph; S15 5.8 s, 160 mph; Mustang 5.0 s, 179 mph; 911 GT3 Cup 3.5 s, 176 mph. Front wheels lock first on all of them.
- Self-test: main part (all 18 builds shown, standing and driving off), race, drift, foot, endurance event: 0 failures. Pad menus: 158 checks, 0 failed.
- Drawing: 911 about 50,000 triangles and 60 surfaces close up. Twelve 911s at the start at Brands Hatch: 1.95 M triangles and 1,160 draw calls (limits 2.5 M and 1,500), drawn at 1280x720.
- **Not tested:** a person driving them, a controller in the hand, a real graphics card, full championship seasons.

## 2026-12-29: track builder (ADR-140)
- Physics suite: 775 of 777 passed; the two known failures (KL-020, KL-022) are unchanged. Four new tests for the track maker.
- Self-test parts builder, race, uk1, drift and debug: 0 failures. The computer drives a valid lap on the three tarmac starters. Pad menus: 118 checks, 0 failed.
- A 5-lap race with 12 computer drivers on the club starter ran to its result; best laps about 51 s.
- Drawing: club starter 1.41 million triangles and 780 draw calls at its heaviest place (limits 1.5 million and 800); Cadwell Park 1.63 million and 829 in the same check. With 12 cars at the start 2.78 million and 3544: over the limits, because of the cars.
- After joining 0.2.3: self-test parts builder, race and drive 0 failures, pad menus 149 checks and 0 failed, track maker and touge physics tests 9 of 9. The other parts were not run again here.
- **Not tested:** a real controller, a real graphics card, a person's own drawings.

## 2026-12-28: London street circuit (ADR-115)
- Self-test `street:london`: no failures. The computer driver laps in 141.0 s (top 159 km/h, Cup car) without touching a wall; driven flat out into the wall, the car stops. British circuits, first third: no failures.
- Drawing (`--budget`): 0.74 M triangles, 856 draw calls, 219 MB alone; with 12 cars at the start 3.66 M and 5,208, of which the other cars 2.9 M and 4,345: over the limit.
- Monaco: self-test `street:monaco` passes, computer lap 157.8 s without touching a wall (top 146 km/h); 0.65 M triangles, 789 draw calls, 213 MB alone.
- Tokyo: self-test `street:tokyo` passes, computer lap 284.7 s without touching a wall (top 160 km/h, all the Cup car has); 1.30 M triangles, 685 draw calls, 265 MB alone.
- Three test races on London (10, 10 and 12 cars, two laps) by the street racing work: every car finished. No races run on Monaco or Tokyo yet.
- Not tested: KL-115.

## 2026-12-28: rally seasons (ADR-094)
- Computer over all 10 stages in the season cars, dry, damp and wet (42 searches of 30 tries): 41 best runs without leaving the road for good, one (Vale stage, clubman car, wet) put back once.
- New physics tests: the closed road keeps its samples on three stages, and Shelsley Walsh in the tarmac car. They pass with the lap and sprint tests, 10 of 10. The full physics suite was not run here.
- Self-test parts race, debug and rally, and the pad menu tests (84 checks): 0 failures, no script errors.
- In the running game: season, car change, a stage in Vale to the results, last stage, points, back to the season. The finish was triggered by a script; **nobody has driven a stage or a season by hand.**

## 2026-12-28: new trackside models (ADR-078)
- Self-test: main, circuits, race, drift, Vale and rally all pass, no script errors. The physics was not touched, so its suite was not run here.
- Drawing cost, same cameras before and after: Brands Hatch paddock 1.82 to 1.86 million primitives, 599 to 645 draw calls; grandstand 1.45 to 1.51 million, 342 to 345; Oulton pits 1.78 to 1.75 million, 516 to 613; Vale yards under 0.5 % more primitives, same draw calls.
- Looked at in pictures: every model on its own; paddock, camp site, stand, pits and marshal post in the game; four of Vale's five kinds of yard item.
- Not tested: frame rate on a real graphics card; sheep, bales, aeroplanes and turbine in the game itself (only on their own); the models at night and in rain.

## 2026-12-28: career (ADR-080)
Race part of the self-test passed, with 11 new career checks: what is open at first, fourth and third place, a new and a worse season, the British title, and saves from before the career. Pad menu tests: 70 checks, 0 failed. The way back from a race to the season was checked in the running game. Nobody has driven a whole season to the end by hand.

## 2026-12-28: Brooklands (ADR-085)
- Physics suite: 732 of 734 passed; the two known failures (KL-020, KL-022) are unchanged. Three more tests were added after that run and pass on their own: ten cars race two laps (16 changes of place, nobody leaves the concrete or rolls), and a car drives off after standing on each banking.
- No-steering speeds within 0.3 mph of the published table. At 88 mph on 25 degrees of banking the simulated car needs a side force of 4 % of its weight.
- Computer driver, Cup car: 75.9 s, top 217 km/h. Laps on four other circuits identical to before.
- Self-test: circuits 1 to 3, race, drift and main part: no failures, no script errors; input 159, pad menus 68. New: the picture and the sim's road may differ by at most 0.1 m on every circuit (Brooklands 1 cm).
- Drawing, 12-car race, same moments: 3.8 and 3.4 million triangles, against 4.4 and 3.5 at Silverstone.
- **Not tested:** KL-099.

## 2026-12-28: race flags and penalties (ADR-071)
- Physics suite: 712 of 714 pass; the two known failures (KL-020, KL-022) are unchanged. The car model was not touched.
- Two-lap races between computer drivers: Knockhill (12 cars, 12 touches), Brands Hatch (12 cars) and Oulton (8 cars, 1 warning): no red flag, and at most one driver in two blamed for a contact.
- Self-test: circuits 126 + 114 + 112, race 52, drive 156, Vale 30, rally 43, drift and weather 20; no failures, no script errors.
- Looked at in pictures: green, double yellow and red on the screen, the starter and a marshal, the small line for an invalid lap, the player back on the grid after a red flag.
- Not tested: a person racing with these rules, so whether the blame feels fair is open; blue, white and slippery flags in a picture; the input-layer test (nothing there changed).

## 2026-12-28: sound, second pass (ADR-053)
- Physics suite: 709 of 711 pass; the two known failures (KL-020, KL-022) are unchanged. New sound tests: sides, front and rear pitch, hits, pops at 30, 75 and 240 fps, rival loops.
- The same computer-driven race at Knockhill (12 cars, driver's view) recorded from the old and new game: samples cut off at full scale 297 before, 0 after; average level -12.0 and -12.7 dB; difference between the ears 7 dB larger. Kerbs and two car contacts were picked up. Cost 0.22 ms per frame (0.25 before).
- Self-test: all parts, no failures, no script errors; input 140.
- **Not tested:** nobody has listened to it. Wall hits and scraping were tested in the sound itself, not by driving into a wall. Frame rate on the owner's PC.

## 2026-12-28: rivals' fuel, puddles, uneven wear (ADR-070)
- Physics suite: 702 of 704 pass; the two known failures (KL-020, KL-022) are unchanged. With wear off and no puddles, 34 car and surface runs are bit-identical to the last version.
- Best lap of a six-car wet race without / with puddles: Brands Hatch 131.7 / 131.7 s, Knockhill 72.5 / 72.6, Croft 118.6 / 121.2, Snetterton 162.6 / 167.2. No car had to be rescued.
- Contact left in 6 mm of water at 90 km/h: slicks 8 %, road tyres 35 %, rain tyres 86 % (model, not measured).
- Knockhill, 6 laps at ten times the fuel use: all five cars stop once and finish with 1.8 to 2.4 L.
- Self-test: circuits 126 + 114 + 112, race 41, drive 156, Vale 30, rally 43, drift and weather 20, input 140; no failures, no script errors.
- Looked at in pictures: puddles at Knockhill, a wet race at Croft, the tread bars, the pit menu.
- Not tested: a person driving through a puddle; the wear advice in the pit menu on screen; frame rate on a real graphics card.

## 2026-12-28: slipstream, track limits, the computer's lap (ADR-068, ADR-069)
- Physics suite: 672 of 674 pass; the two known failures (KL-020, KL-022) are unchanged. Garage cars bit-identical without another car in front.
- Eight seconds flat out from 45 m/s: 52.8 m/s alone, 54.1 behind another car.
- The computer's lap, Cup car: Knockhill 62.2 s, Cadwell 110.1 s (14 laps, 9 to 18 s of work). A clean lap on all 13 circuits. No real times were compared.
- Self-test: circuits 126 + 114 + 112, race 39, drive 156, Vale 30, rally 43, drift and weather 19, input 140; no failures, no script errors.
- Looked at in pictures: the braking line at Knockhill, spray at Silverstone.
- Not tested: a person racing with penalties or against the computer's lap; frame rate on a real graphics card with twelve cars in the rain.

## 2026-12-28: racing in the rain (ADR-067)
- Physics suite: 649 of 651 pass; the two known failures (KL-020, KL-022) are unchanged. New: a car grips more on the dry line; rain tyres win from 32 % wet; a driver stops in its box on all 13 circuits, within the speed limit and never closer than 1.4 m to the pit wall; three of eight cars come in out of traffic on four circuits; a field of six changes to slicks as the road dries and to rain tyres as it gets wet; nobody stops without a reason; traffic stays on the road.
- Self-test: race 33, drive 156, drift and weather 19; no failures. The race part now sends two rivals through the real pit lane, past walls and buildings.
- Looked at in pictures: Knockhill and Brands Hatch on a drying road, a rival in its box, the pit menu in a race.
- **Found and fixed:** cars pushed off the racing line took bends at the racing line's speed and ran wide; a lone car was moved as the race began; a car put back on the road forgot its pit stop.
- Not tested: a person racing in these conditions.

## 2026-12-28: clean-up and faster physics (ADR-066)
- Same results: 17 garage cars, two surfaces, 25 s each, bit-identical before and after. A tick of one car took 66 us before and 36 us after; memory made anew per tick 87 kB before, 2 bytes after (this test machine, optimised build).
- New test: driving makes no garbage. Physics suite: 622 of 624 pass; the two known failures (KL-020, KL-022) are unchanged.
- Self-test: drive 156, circuits 126 + 114 + 112, Vale 30, rally 43, race 28, drift and weather 19, input 140; no failures.
- **Found and fixed on the way:** the first version sometimes crashed while the game closed (12 clean runs since); rain did not reach the rivals placed behind the player's slot on the grid (new checks in the race self-test).
- A five-lap race at Brands Hatch on a drying road, all cars driven by the computer, ran to the end.

## 2026-12-28: changing weather and tyre wear (ADR-065)
- Physics: 11 new tests (showers wet the road and it dries, same seed same weather, wear per lap, worn tyres stop longer, wear stays after a reset, drivers slow down on less grip). Whole suite: all pass but the two known ones (TNum9 KL-020, TNum11 KL-022). It also found that the second drift car could not be built; fixed.
- 100 to 0 km/h on slicks: 36.1 m new, 41.1 m worn out. Slicks lose 2 to 3 % of their life per lap of the Brands Hatch GP circuit.
- Self-test, all parts: drive 156, circuits 126 + 114 + 112, Vale 30, rally 43, race 25, drift and weather 19, input 140; no failures.
- Pictures looked at: Brands Hatch before, in and after a shower. A race there with the weather changing: rivals kept lapping.
- **Not tested:** a person's opinion of any of it; how well rivals keep to the road in heavy rain; frame rate on a real graphics card.

## 2026-12-28: drift mode (ADR-064)
- Eight new physics tests: the drift car holds 20, 30 and 40 degrees; more steering lock holds more angle; points, multiplier, banking and losing. All pass. One of them found that points could start again while still against a wall; fixed.
- New self-test part drift, 9 checks, no failures: a scripted driver goes round the pad in one long drift through the real mode, and the run is saved.
- Pictures looked at: a drift on the pad, the menu.
- **Not tested:** drifting by a person; the circuits in this mode.

## 2026-12-28: race series, rally stages and cars (ADR-063)
- Self-test parts race 25 and rally 43: no failures. New: series points, table, grid and season end; the autopilot finishes each new stage in a car meant for it without touching a tree. Garage and preset tests: 304 pass.
- Pictures looked at: series screen, stage screen, race menu, main menu.
- **Not tested:** a season driven by a person; the stages by eye while driving.

## 2026-12-28: racing against the computer (ADR-062)
- `dotnet test` in parts, with six new race tests: all pass except the known T-NUM-9 (KL-020) and T-NUM-11 (KL-022). New: a lone driver laps four circuits without leaving the road and within 12 % of its plan; a race is repeatable to the bit; contact keeps momentum.
- Self-test parts drive 153, rally 25 and the new race part 14: no failures. The race part runs a two-lap, six-car race at Knockhill through the real game.
- Whole races outside the game, 12 cars and 2 laps at "hard": Knockhill, Brands Hatch, Donington and Castle Combe finish with 10 to 41 counted touches, hardest 13 m/s.
- First runs found faults, now fixed: a car right behind another did not brake for it; at Cadwell Park a driver at 0.91 runs up to 1.8 m wide, so that test uses "hard" (0.88) and the rest is in KL-075.
- Pictures looked at: start, first corners and later laps at Brands Hatch, race menu, result screen (with made-up rows).
- **Not tested:** racing against a person, how hard the levels feel, sound of the rivals, frame rate on a real graphics card.

## 2026-12-28: pit lanes, fuel, race-day circuits (ADR-061)
- `dotnet test` in three parts: **596 of 598 pass**; the two failures are the known T-NUM-9 (KL-020) and T-NUM-11 (KL-022). New: four fuel tests.
- Self-test parts drive 153, vale 30, rally 25, uk1 123, uk2 111, uk3 109: no failures. New: on all 13 circuits a scripted car drives in, stops in a box, takes fuel and leaves, without touching anything or leaving the tarmac. Input layer: 140 checks, none failed.
- That check found real faults first: long pit buildings stuck out over the lane at Silverstone and Donington, and a sliver of grass lay where every lane leaves the road. Both fixed.
- In the real game at Brands Hatch: rolled into a box, menu opened, refuelled from 5 to 23 litres while held, drove off. Pictures looked at: Brands Hatch, Silverstone, Castle Combe, Anglesey, Cadwell Park, Dunsfold.
- **Not tested:** driven by a person; changing parts from the pit menu; the other seven circuits by eye; frame rate on a real graphics card.

## 2026-12-28: best times per car (ADR-060)
- Self-test: 208 checks, uk1 113, uk2 103, uk3 101, no failures. New: each car has its own best lap and sectors, changing car changes the lap to beat. Input layer: 140 checks, none failed.
- The first run failed one check and found a real fault: a new best was sometimes not recognised because of a rounding difference. Fixed; five faster laps in a row were then all recognised.
- In the real game on Knockhill, car carried round by a script: race car to Caterham and back, own best and ghost each time, an older ghost file still used, laps from before still listed. Pictures looked at.
- **Not tested:** by a person driving; the same on Vale and the rally stage outside the self-test.

## 2026-12-28: timed laps on the British circuits (ADR-059)
- Self-test: 206 checks, uk1 111, uk2 101, uk3 99, no failures. New: on every circuit the autopilot's lap is saved with three splits that add up; a lap across the grass is saved as invalid and the next one counts. Input layer: 140 checks, none failed.
- In the real game on Knockhill, with the car carried round the road by a script: laps saved, best lap and ghost shown, restart logged, times on the circuit list and Records screen. Pictures looked at.
- Physics code not touched; its tests were not rerun here, only on GitHub.
- **Not tested:** a lap driven by a person.

## 2026-12-28: Caterham parts (ADR-058)
- `dotnet test` in three parts: **592 of 594 pass**; the two failures are the known T-NUM-9 (KL-020) and T-NUM-11 (KL-022). New: TSev7 to TSev11 (engines, wheels and tyres, ready-made builds, setup, parts), and every Caterham part goes through the catalogue drive.
- Whole self-test (206 checks) and uk1, uk2, uk3 (106, 96, 95): no failures. Run side by side they need a save folder each (`XDG_DATA_HOME`): sharing one gave false save-file failures. Input layer: 140 checks, none failed.
- Measured in the simulation: skid pad 1.11 g standard, 1.15 g on 13-inch ZZR; 620 style 687 kg with driver, 0-60 mph in 3.23 s (the maker says 2.79 s).
- Pictures looked at: 420 Cup style, 620R style and classic builds from outside and in the cockpit; engine, tyres, body, brakes, setup and paint pages of the Mods screen.
- **Not tested:** driven by a person; frame rate on a real graphics card.

## 2026-12-27: British circuits at Vale's level (ADR-057)
- Self-test parts uk1, uk2, uk3: no failures. All 13 load with their buildings, are lapped by the autopilot without touching a barrier, and the land never shows through the road. Gravel traps are gravel for the car (Brands Hatch); a barrier stops the car flat out (Goodwood).
- Pictures looked at in the game's own renderer: two or three places on every circuit, Silverstone at night, Brands Hatch in rain.
- Speed on a real graphics card not measured.

## 2026-12-27: Vale polish (ADR-054)
- Self-test (full, and the British circuits part): no failures. New checks: test pad drives like tarmac, smoke and marks made by spinning wheels, night, headlights, passing time, bushes off the road, solid arch legs and boards.
- Physics filters touched by this work: 286 of 286 pass.
- Pictures looked at in the game's own renderer: dust, smoke, marks, sunset, rain, hedges at night and sunrise. Changed as a result: leaf lighting, paler and thicker dust, no dark ticks in tyre marks. Spray at speed was not seen in a picture.

## 2026-12-27: Caterham Seven 420R (ADR-056)
- `dotnet test`: **545 of 547 pass**; the two failures are the known T-NUM-9 (slow full lock) and T-NUM-11.
- Self-test: no failures, with new checks (the Seven drives, wheels follow the physics within 1 cm, own body, wings, lamps and driver position, its own parts only, every Mods tab, back to the MX-5). Input layer: 140 checks, none failed.
- `CaterhamTests`: 0-60 mph 3.84 s (claim 3.8), 0-100 mph 10.22 s (10.3, excerpt), top speed 135.9 mph (drag was derived from 136), 1.11 g on the skid pad, 60-0 mph in 32.3 m, front wheels lock first, ride 1.55 and 1.59 Hz. The last four have no measured figure to compare with.
- Sound: inside the car, flat out, 2.6 dB louder than the MX-5.
- Pictures looked at: both screens, cage, cockpit, dials, driver and bonnet views, night, Mods screen.
- **Not tested:** by a person on a wheel; frame rate on the owner's PC (about 91,000 triangles including the hidden MX-5 body).

## 2026-12-27: Vale improvements, 13 British circuits (ADR-054, ADR-055)
Cloud container, Linux, software rendering.
- Physics tests in three parts: all pass except the same 2 known failures (KL-020, KL-022). New: 5 tests of the worn trails.
- Whole self-test: passed, 0 failures. Input layer: 140 checks, 0 failed.
- Every British circuit (`--part=uk`): the scripted driver laps it at up to 45 m/s with all wheels on the road and no barrier touched; length within 4 % of the published one; ground and credits load. A car driven flat out into a barrier does not get through.
- Pictures seen: Cadwell Park, Dunsfold, Brands Hatch by day and at sunset, the circuit menu; Vale by day, sunset and night.
- **Not seen or tested:** dust, spray, smoke and tyre marks in a picture; the other ten circuits in a picture; any circuit driven by a person; frame rate on a real graphics card.

## 2026-12-27: rally car, sound, tyre condition, weather (ADR-052, ADR-053)
Cloud container, Linux, software rendering, no sound device.
- Physics tests: 517 run in three parts, 515 pass, the same 2 known failures (KL-020, KL-022). Four garage tests had to learn about parts that need a certain tyre; the rally car commit had been made without running them.
- Packaged Linux build, self-test in three parts: 179 checks pass, 0 failures. Input layer: 140 checks, 0 failed.
- The first push failed on GitHub: three time-trial checks, only when the whole self-test runs in one process. The rally part left the turbo rally car on the test rig. The test now puts the standard car back; the game was not affected. Run the whole self-test once before a push, not only the parts.
- Tyre condition: warm tyres at 30 psi in the dry are bit-identical to no model, both cars. 80 to 0 km/h: road tyre 23.4 m dry, 26.2 damp, 32.6 wet; slick 23.2 dry, 51.1 wet. Slicks from 60 km/h: 13.1 m warm, 16.3 cold. Dirt from 60 km/h: 15.7 m dry, 19.2 after rain.
- Sound, measured: firing frequency right at 850, 3000 and 6800 rpm, never clips, silent when paused, 0.25 ms per frame. The self-test found that a standing car gave a bad number that would have silenced the sound for good; fixed.
- Pictures seen: rain in the chase and driver views, damp road, both map screens, Sound settings, Setup and Paint tabs.
- **Not tested:** how it sounds, on speakers, to a person; any of it driven on a pad or wheel; frame rate of the rain on a real graphics card.

## 2026-12-27: rally stage, ABS on loose ground (ADR-051)
Cloud container, Linux, software rendering.
- Physics tests: 463 run, 461 pass, the same 2 known failures (KL-020, KL-022).
- Game self-test: 157 checks pass, 0 failures, run as three parts side by side.
- ABS against locked wheels, road car, full pedal from 60 km/h: asphalt 13.2 / 14.9 m, gravel 22.6 / 17.8, dirt 15.8 / 15.8, mud 19.2 / 20.4, grass 24.4 / 27.4. Largest slip with ABS on any of them: 0.35.
- Scripted driver over the whole stage: race car 325 s, road car on gravel tyres 303 s, at most 3.3 m past the edge, no tree touched. With 80 % throttle in second gear the road car spun off at 1.7 km.
- In the game, by script: held at the line on full throttle, GO, recovery (+10 s), restart, finish, invalid run after a skip, and no clock after a teleport during the countdown.
- **Not tested:** driven by a person, on a wheel or pad; whether the corner notes come early enough at speed; frame rate on a real graphics card.

## 2026-12-27: overhaul stages 3 to 6, eleven parts, four tyres (ADR-045 to 050)
Cloud container, Linux, software rendering.
- Physics tests: 457 run, 455 pass, 2 known failures: T-NUM-11 (KL-020), T-NUM-9 slow full lock (KL-022).
- Game self-test: 143 checks pass, 0 failures, in the project and in the Linux package. New: safe saves, speed-test maths, and the handbrake key through to the rear wheels, with and without the part.
- Input layer: 140 checks, 0 failed. New: handbrake hold and toggle, a separate lever, unplugging it, old controls files, presets, key clashes, choosing the wheel profile.
- Road car with handbrake, clutch automatic, from 8, 15, 25 and 35 m/s: rear wheels lock, front wheels roll, the car turns in more, the engine does not stall. In first gear from 8.4 m/s the rears lock in about 0.4 s.
- Clash question: cancel, replace and the pause rule checked by script; menus, new parts and workshop looked at in screenshots.
- Speed test: full and short runs complete. The figures from here mean nothing (no graphics card).
- **Not tested:** any real wheel, pad, lever, graphics card or force feedback; unplugging a real device; the Windows package on a real screen; how the tyres and handbrake feel to a driver.

## 2026-12-27: overhaul stage 2 (packaged builds, ADR-044)
Cloud container, Linux, software rendering, unless it says otherwise.
- Linux package, run from another folder with a space in its name: self-test 135 checks pass, 0 failures. A trace of every file it opened shows none in the project folder.
- Without its data folder the game stops with a message instead of starting broken.
- Project version: self-test 135 checks pass, 0 failures. Input layer: 107 checks, 0 failed.
- Physics tests: 408 run, 406 pass, 2 known failures: T-NUM-11 (KL-020), T-NUM-9 slow full lock (KL-022).
- Windows package (95 MB zip, 228 MB unpacked), unzipped and run on a GitHub Windows machine without a screen or graphics card: self-test 135 checks pass, 0 failures. GitHub repeats this for every packaging change (`release.yml`).
- **Not tested:** the Windows package on a real screen, graphics card, wheel or pad; force feedback in the package; the draft release step, which first runs when this reaches `main`.

## 2026-12-27: overhaul stage 1 (documents and housekeeping, no game code changed)
Run in the cloud container, Linux, software rendering.
- Physics tests: 408 run, 406 pass, 2 known failures: T-NUM-11 (KL-020), T-NUM-9 slow full lock (KL-022).
- Game self-test: 134 checks pass, 0 failures (first written as 135: the summary line had been counted). Input layer: 107 checks, 0 failed.
- Menu and driving screenshots taken without script errors.
- **Not tested:** the launcher (one line of on-screen wording changed; needs Windows), a real wheel or pad, the owner's graphics card.

## 2026-12-27: car looks, lowering, body parts, live car in the Mods screen (ADR-042)
| Command | Result |
|---|---|
| `dotnet test tests/Mx5.Sim.Tests` | **408 tests: 406 pass, 2 FAIL** (known: T-NUM-11 KL-020, T-NUM-9 slow full lock KL-022) |
| Godot `-- --selftest` | 135 PASS, 0 failures (new: looks follow the build; drawn wheels match the simulated ones on a lowered car) |
| `tests/godot/test_input_layer.gd` | 107 checks, 0 failed |
| Menu screenshots, `car_preview.tscn -- --looks --out=DIR`, one still on track | looked at |

- **Not tested:** by a person, frame rate on the owner's PC (the 3D view adds work to the Mods screen), turning the car with the mouse. The car cannot be turned with a pad yet.

## 2026-12-27: Mods screen and new menus (ADR-041)
| Command | Result |
|---|---|
| `dotnet test tests/Mx5.Sim.Tests` | **396 tests: 394 pass, 2 FAIL** (known: T-NUM-11 KL-020, T-NUM-9 slow full lock KL-022) |
| Godot `-- --selftest` | 128 PASS, 0 failures (9 new checks for the Mods screen) |
| `tests/godot/test_input_layer.gd` | 107 checks, 0 failed |
| Screenshots of every menu (`-- --ui-shots=DIR`; `--mods-shots=DIR` for menus only) | looked at |

- Test drive, road car, 0-100 km/h: standard 6.55 s; Fast road build with the turbo 6.63 s. Its 7000 rpm limit and wheelspin cost more than the extra torque gives; the quarter mile is quicker (14.40 against 14.65 s, 170 against 156 km/h).
- **Not tested:** by a person, on a real wheel or pad, and on the owner's PC.

## 2026-12-26: first ND parts from the research, turbo corrected (ADR-040)
| Command | Result |
|---|---|
| `dotnet test tests/Mx5.Sim.Tests` | **389 tests: 387 pass, 2 FAIL** (known: T-NUM-11 KL-020, T-NUM-9 slow full lock KL-022) |
| Godot `-- --selftest` | 119 PASS, 0 failures |

- Turbo, Cup car, 0-100 km/h with the simple driver: 6.38 s (stock 7.70 s; 5.70 s with the wrong figures before).
- **Not tested:** the new parts driven by a person, and the garage screen looked at with the new entries.


## 2026-12-25: everything combined (stage 3 handling + ADR-039 parts + reverse trail fix KL-059)
| Command | Result |
|---|---|
| `dotnet test tests/Mx5.Sim.Tests` (three parallel groups) | **363 tests: 361 pass, 2 FAIL** (known: T-NUM-11 KL-020, T-NUM-9 slow full lock KL-022) |

- Reverse trail: at 8 m/s, tan alpha 0.05, M_z is -23.676 N m forwards and backwards (was +23.676 backwards). Largest M_z change per 1 mm/s through standstill 0.09 N m.
- Forward driving compared tick by tick with the old code over a 20 s drive: identical until the car rocks back at 0.016 m/s after stopping; largest speed difference 5e-8 m/s. The stock drive hash changed for that reason only (now DEED6677C2E46CA2).

## 2026-12-25: ride height, dampers, engine, gear and clutch parts (ADR-039), branch `physics-extensions`
| Command | Result |
|---|---|
| `dotnet test tests/Mx5.Sim.Tests` (three parallel groups) | **313 tests: 311 pass, 2 FAIL** (known: T-NUM-11 KL-020, T-NUM-9 slow full lock KL-022) |

- Bump 30 mm x 0.6 m at 20 m/s, peak wheel load: linear damper 18.1 kN front / 21.7 kN rear, Penske curve 6.5 / 6.2 kN (T-DMP-2).
- 0-100 km/h, simple full-throttle driver, Cup car: stock 7.70 s; final drive 2.866 9.02 s; turbo 5.70 s. Hand calculation moves the same way (6.91 / 8.13 / 4.74 s).
- Clutch at 307 N m with the 320 N m turbo: slips 199 rpm in 5th; the uprated clutch holds.
- **Not run:** the Godot self-test and the garage screen with the new options.

## 2026-12-25: MB stage 3 handling models (ADR-034; PM 7.4, 7.5, 7.9, 7.13; 7.3 left gated)
| Command | Result |
|---|---|
| `dotnet test tests/Mx5.Sim.Tests --artifacts-path build/art_handling` | **267 tests: 265 pass, 2 FAIL** (known: T-NUM-11 KL-020, T-NUM-9 slow full lock KL-022) |
| `dotnet build Mx5Racing.csproj` (private artifacts path) | builds |
| Godot `--build-solutions` | builds |
| Godot `-- --selftest` | **FAILS in files outside this work**: `godot/game/game.gd` (uncommitted in another session) cannot resolve `AxisCapture`; timed out at 400 s |

- **Commits:** 8851c27 (A, toe), 9b1b650 (B, steering geometry), b87dd07 (C, diff types + handbrake). Capabilities now on: `toe_v1`, `steer_geometry_v1`, `diff_types_v1`, `handbrake_v1`. `camber_v1` stays off (no sourced coefficient range, KL-058).
- **Stock cars:** bitwise unchanged at default settings by construction (toe 0, A = 0, inner stop 37.7 deg above the 31.4 deg mean lock, clutch-pack diff, T_hb,max = 0). RT-1 96.32 mph, RT-2 5.944 s, RT-3 14.312 s, RT-4 34.14 m, CT-1 6.643 s, CT-2 64.10 m/s, skidpad 0.9500 / 1.0540 g: same as before. T-BRK-3a: lever pulled on both stock cars, 0 state fields differ.
- **New tests (HandlingTests.cs):**
  - T-TOE-1: 1 deg front toe-in, coast: F_y equal and opposite (+-817 N), yaw 0, extra decel 96.5 % of the hand calc. T-TOE-2: signs per wheel, Cup guide conversion (-0.199 / +0.133 deg at D = 17 in, ASSUMED KL-049, flag "1 estimate"). T-TOE-3: rear toe-in 0.5 deg cuts step-steer yaw 0.1161 -> 0.1087 rad/s, toe-out raises it to 0.1198. T-TOE-4: symmetry 1e-15, energy 0.045 %, dt 0.0008 %, 3 deg extremes stable.
  - T-STG-1: Ackermann matches the cot oracle (1e-12) for A in {-0.5, 0, 0.5, 0.54, 1}; inner stop exact; A = 0.54 at full command gives 34.49 / 29.07 deg (manual 37.70 / 32.10 +-3). T-STG-2 (report): slow full lock vs kinematic bicycle **-10.7 % at A = 0 (stock), -3.9 % at 0.54, -0.6 % at 1**; outer-front circle 11.08 / 10.48 / 10.22 m (RR-071 kerb-to-kerb 9.39 m). A not changed. T-STG-3: camber-with-steer oracle (helper only, not wired). T-STG-4: trail 43.77 mm and scrub 14.87 mm reproduce the DB values. T-STG-5: symmetry, energy 0.16 %, dt 0.003 %, 65 deg angle kit stable. T-STG-6: **peak rim torque 24.32 N m at A = 0 and 0.54** (was 24.30 in T-STR-7's scenario; different scenario), config/ffb unchanged.
  - T-MOD-DIFF-1 split-mu launch, 4 s: open 6.25 m/s (|T_x| 0), OEM clutch-pack 10.83 m/s, spool equal wheel speeds; law |T_x| <= cap within 7e-5 relative (solver round-off of a stuck pair). T-MOD-DIFF-2: spool scrub 1901 N m at full lock, more understeer (0.1094 vs 0.1161 rad/s), symmetry, energy 0.046 %, dt.
  - T-BRK-3b: lever with clutch pressed locks both rears with EBD (Cup) and ABS (road, test value 1200 N m) active, fronts roll, decel follows rear sliding force; in gear without clutch the engine stalls (expected). T-BRK-3c: lever raises peak yaw 0.50 -> 1.94 rad/s, mirrored, dt, energy 0.07 %, 45 m/s extreme finite.
- T-GAR-3 field maps added for the new keys; its leaf walker now includes enums (DiffType was invisible).

## 2026-12-24: road tyre refit with air drag (ADR-038 item 1) and the R-047-1 fallback (ADR-038 item 3)
| Command | Result |
|---|---|
| `MX5_TTC_FIT=1 dotnet test --filter TTC_FitRoadTyre` | 26 min; `road_fit.csv`; 8 cases converged, none on a bound |
| `dotnet test tests/Mx5.Sim.Tests` | **222 tests: 220 pass, 2 FAIL** (known: T-NUM-11 KL-020, T-NUM-9 slow full lock KL-022) |

- **Refit (same method, band and tolerance as ADR-037):**
  - μ_x0 1.1960 → **1.1790** (band 1.142–1.314).
  - μ_y0 1.1013 → **1.0991** (band 1.056–1.192). Refitted because the drag-on skidpad residual, +0.0011 g, is outside the fit tolerance (±0.0004 g: the solver's 0.001 μ bracket × 0.852 g per unit μ).
  - Residuals −0.0001 g and +0.005 m. RT-1..3 were not used.
- **Carried through:**
  - Cup μ_y0 1.2485, μ_x0 1.3393 (× 1.13595).
  - Garage components hold ratios, so they are unchanged.
  - T-TC-01 golden re-recorded.
  - Graphs 01–10 regenerated.
- **Pins moved (ADR-038):**
  - R-BRK-3 ABS off: 38.41 → 38.90 m, pin 38.85–38.95.
  - `Brk_60_0_Matrix` base case: 33.76 → 34.14 m, pin 34.09–34.19.
  - T-TC-13 road passes again (34.14 m).

| Output | before refit (drag on, 44f4188) | after |
|---|---|---|
| RT-1 trap | 96.34 mph | 96.32 mph |
| RT-2 0-60 (rollout) | 5.915 s | 5.944 s |
| RT-3 ET (rollout) | 14.288 s | 14.312 s |
| RT-4 / T-TC-13 road | 33.76 m | 34.14 m |
| CT-1 Cup 0-60 | 6.642 s | 6.643 s |
| CT-2 Cup top speed | 64.10 m/s | 64.10 m/s |
| Skidpad quasi-steady road / Cup | 0.9511 / 1.0557 g | 0.9500 / 1.0540 g |
| Cup 60-0 (no ABS) | 33.82 m (pre-drag run) | 33.91 m |
| Peak rim torque (T-STR-7, Cup) | 24.51 N·m (pre-drag run) | 24.30 N·m: still above the 20 N·m FFB full scale |

- **R-047-1 after the refit (expectation changed again, ADR-038 item 3 fallback):**
  - At μ_x0 1.179 the open-loop launch no longer detects the defect: F-1 off 0.054 rad/s, F-1 on 0.204.
  - Its sensitivity depends on μ_x (at 1.196: off 1.789, on 0.154), so it is now report-only.
  - The raw wheel-speed driver (K = 10) separates: F-1 on 0.211 rad/s with 0 backward spins; F-1 off 3.351 with 18 backward spins. It is now the asserted run (on < 0.25 and 0 spins; off ≥ 0.25).
  - Lagged-slip κ′ driver, report only: 0.418.

## 2026-12-24: R-047-1 asserts on a run that detects the defect (ADR-038 item 3)
| Command | Result |
|---|---|
| `dotnet test --filter R047_1_Replication` | PASS |

Road feather-launch scenario, window: prelaunch + 0.1 s to V = 5 m/s. "F-1 off" is a test-only override (`carcass_damping_ratio_long` 0); the sim is unchanged.

| Run | F-1 on: HP rms, backward spins | F-1 off: HP rms, backward spins |
|---|---|---|
| **Open loop (K = 0, throttle 1), asserted** | **0.154 rad/s, 0** | **1.789 rad/s, 2** |
| Raw wheel-speed driver, K = 10 (report only) | 0.210, 0 | 3.157, 18 |
| Lagged-slip κ′ driver, K = 10 (report only) | 0.357, 0 | — |

- **Expectation changed (ADR-038):**
  - The asserted run is now the open-loop launch, not the κ′ driver.
  - Assertions: F-1 on must give HP rms < 0.25 rad/s (bound unchanged) and 0 backward spins; F-1 off must give HP rms ≥ 0.25, so the test fails if the run stops detecting the defect.
  - The raw-driver backward-spin assertion is dropped: other runs are report-only.
- Numbers are at road μ_x0 1.1960. They are re-run after the ADR-038 refit (next entry).

## 2026-12-24: aero drag in the car, both bases (director job 2; ADR-034 item 3, PHYSICS_MODEL §7.7, KL-046/KL-050)
| Command | Result |
|---|---|
| `dotnet test tests/Mx5.Sim.Tests` (`--artifacts-path build/art_phase2fixes`) | **222 tests: 218 pass, 4 FAIL**: T-NUM-11 (KL-020), T-NUM-9 slow full lock (KL-022), R-047-1 (job 1, director decision), **T-TC-13 road (new, see below)**. CT-2 now passes. |

- **New tests (`AeroDragTests`), all pass:**
  - AERO-1 coast-down at 20 s: v 30.63886 vs analytic 30.63891 m/s; x 698.087 vs 698.090 m.
  - AERO-2 terminal speed: 152.7205 vs √(F/k) 152.7207 m/s.
  - AERO-3 energy: ΔKE −413.932 kJ vs drag work −413.929 kJ.
  - AERO-4: drag at rest 6e-37 N; ρ is taken from SimSettings.
  - AERO-5 (report only) road CdA sensitivity.
  - T-NUM-6 full-car energy bookkeeping (Cup, drag on): residual 0.046 %.
- **Tests changed:**
  - T-NUM-1b and the coast-down RR difference test now run with aero off, to isolate F/m and rolling resistance.
  - CT-1 and CT-2 hand calcs (M2) now include the car's CdA and ρ; the CT-2 diagnostic drag load is removed.
  - Regression pins moved by drag: R-BRK-3 ABS-off 38.92 → 38.41 m; `Brk_60_0_Matrix` base 34.14 → 33.76 m.

| Output (stock) | before (no drag) | after (CdA 0.7) | reference |
|---|---|---|---|
| RT-1 trap (road) | 102.94 mph | **96.34 mph** | 94.1–97.0 (A1): PASS |
| RT-2 0-60 with rollout (road, report) | 5.756 s | 5.915 s | 5.4–5.9 s |
| RT-3 ET with rollout (road) | 13.943 s | **14.288 s** | 14.2–14.5 (A1): PASS |
| RT-4 / T-TC-13 60-0 ABS (road) | 34.14 m | 33.76 m (−1.1 %) | 34.14 m calibration target |
| CT-1 best 0-60 (Cup) | 6.492 s | 6.642 s; vs M2 with drag +1.7 % | theory 6.0–6.3 |
| CT-2 top speed (Cup) | 67.90 m/s (FAIL) | **64.10 m/s**; M2 with drag 64.59 (−0.8 %) | ≤ 65.3: PASS |
| Quasi-steady skidpad T-TC-12 road / Cup | 0.9500 / 1.062 g | 0.9511 / 1.0557 g | 0.95 road target |
| Fast-ramp skidpad T-TC-12 road / Cup | 0.927 / 1.042 g | 0.933 / 1.035 g | report |

- **T-TC-13 road FAILS:** 33.76 m against 34.14 ± 0.30 m.
  - Drag adds about 1.1 % deceleration to the stop the road μ_x0 was fitted to without drag.
  - Tyres not refitted (director rule). Director to decide: refit μ_x0 with drag in the car (ADR-037 P-4), or accept.
- **Road CdA sensitivity (AERO-5), RT-1 trap / RT-3 ET / 0-60:**
  - CdA 0 (before): 102.94 mph / 13.943 s / 5.756 s.
  - 0.58: 97.41 / 14.229 / 5.887.
  - 0.70: 96.34 / 14.288 / 5.915.
  - 0.85: 95.04 / 14.359 / 5.952.
  - CdA was not chosen from these numbers: 0.7 is the existing Cup placeholder.


## 2026-12-24: R-047-1 diagnosis after the tyre fit (director job 1; test `R047_1_Diagnosis_ReportOnly`, report only)
| Run (road feather launch, window prelaunch + 0.1 s to V = 5 m/s) | HP rms rad/s | dominant |
|---|---|---|
| κ′ driver K = 10, μ_x0 1.00 / 1.10 / **1.196 (fitted)** / 1.30 | 0.088 / 0.094 / **0.357** / 0.056 | 5-7 Hz |
| raw driver K = 10, same μ_x0 | 0.217 / 0.220 / 0.210 / 0.203 | 28-32 Hz |
| κ′ driver μ 1.196, K = 0 (open loop, throttle 1) / 2 / 5 / 10 / 20 | 0.154 / 0.184 / 0.254 / 0.357 / 0.408 | 5-7.5 Hz |
| κ′ driver K = 10, substeps 8 / 16 / 32 | 0.357 / 0.360 / 0.361 | 7.25-7.5 Hz |

- **Time window (κ′, K = 10, 0.1 s bins of HP rms on RL):** 0.05, 0.20, 0.20, 0.29, **0.89**, 0.11, 0.07, 0.05.
  - The 0.89 bin (t 1.5-1.6 s, V 3.0 m/s) is the only bin over the bound. It has throttle mean 0.55, min 0.00: the K = 10 controller cuts the throttle to zero once and restores it.
  - Just before it, Ω_RL jumps from 6.9 to 10.5 rad/s at V 1.7-2.3 m/s: the rear tyres pass their peak slip and spin up.
  - Clutch not stuck in any bin before V = 4.6 m/s, so the clutch-locked drivetrain mode (≈ 8 Hz) and the lock-up transition are not involved. Lock-up comes after the energy (bins 0.05, 0.02).
  - Without the 1.5 s bin the rms is about 0.16.
- **Classification: test driver plus metric, not a car defect.**
  - Not numerical: converged in dt.
  - Not a sustained oscillation: one event, then decay; 0 backward spins in every run.
  - Open loop at throttle 1 (no driver) gives 0.154, under the bound.
  - The result rises monotonically with the controller gain K.
  - It depends on μ_x as a threshold: the event happens only when the spin-up overshoot crosses the saturation of the lagged slip loop. The κ′ feedback lags by the relaxation length, so slip builds before the driver reacts. The 0.1 s throttle dip then reads as a 5-7 Hz component in a 0.76 s window.
- **Not changed:** bound, driver and test. R-047-1 stays FAILING for the director's decision. Proposal in KNOWN_LIMITATIONS KL-047.


## 2026-12-24: tyre calibration stage 4, Cup chain and garage re-reference (ADR-037 P-5, P-7, addendum b)
| Command | Result |
|---|---|
| `dotnet test tests/Mx5.Sim.Tests` | **216 tests: 212 pass, 4 FAIL**: known T-NUM-11, T-NUM-9 slow full lock, CT-2; R-047-1 (stage 3 finding, still open) |

- **T-TC-15 (new) PASS:**
  - μ_y Cup 1.2510 > R 1.2010 > 200TW 1.1509 > OE 1.1013 on both bases; μ_x 1.3586 > 1.3043 > 1.2635 > 1.1960; winter below OE.
  - The ordering comes from the chain; no factor was adjusted.
- **Cup outputs (behaviour change):**
  - Quasi-steady skidpad 1.062 g; fast-ramp run 1.042 g, K_us 0.08 °/g (was 0.23), rim torque at 0.4 g −8.71 N·m (was −8.64).
  - 60-0 without ABS 33.82 m (was 45.48 m).
  - CT-1 best 0-60 6.492 s (was 6.500 s); CT-2 67.90 m/s (unchanged, known failure).
- **Expectations changed (logged per ADR-037):**
  - **TyreDrivetrainTests.PureSlipPeakSitsAtTarget:** the peak target is now μ0·F_N0 (it was written as F_N0 while μ0 was the 1.0 placeholder). Peak position and r unchanged.
  - **UpshiftOpensPathForShiftTimeThenEngages:** the clutch must lock within 0.05 s (ASSUMED bound) after the shift path closes, instead of at once. With the Cup μ_x 1.359 it slips 7 ticks (0.029 s) first; at μ_x ≤ 1.2 it still locks at once. A grippier tyre holds wheel speed during engagement.
  - **TGar8:** the result status of the track-tyre μ is ESTIMATED (was ASSUMED; the root is now fitted).
  - **TMig1:** setup ids of the R-compound and 200TW builds (both bases) and of preset road_track_day change, because component content changed (P-7). The other 44 ids are unchanged.
- **T-TC-01 golden re-recorded** after the deliberate Cup μ change (regression lock).
- **Presets and saved setups:** all four presets load; fixture vs migrated build 0 differ, saved → build → car 0 differ (TGar10/TMig).

## 2026-12-24: tyre calibration stage 3, road tyre fit (ADR-037 P-2..P-4, addendum a)
| Command | Result |
|---|---|
| `MX5_TTC_FIT=1 dotnet test --filter TTC_FitRoadTyre` | 23 min; `road_fit.csv`; all 8 fit cases converged, none on a bound |
| `dotnet test tests/Mx5.Sim.Tests` | **215 tests: 211 pass, 4 FAIL**: known T-NUM-11, T-NUM-9 slow full lock, CT-2; **new: R-047-1** (see below) |

- **Behaviour change:** road μ_y0 1.0014 → 1.1013 and μ_x0 1.0014 → 1.1960. The Cup car is unchanged.
- **Calibration checks (not validation, ADR-037 item 6):**
  - Quasi-steady skidpad 0.8724 → 0.9500 g (target 0.95).
  - RT-4 / T-TC-13: 39.86 → 34.14 m (target 34.14 m).
  - Asserted ±0.01 g and ±0.3 m.
- **Pins moved (logged):**
  - R-BRK-3 (ABS off): 45.78 → 38.92 m, new pin 38.87–38.97.
  - `Brk_60_0_Matrix_ReportOnly` base case: 39.86 → 34.14 m, new pin 34.09–34.19.
  - R-BRK-2 still holds: ABS 34.14 m vs ideal limiter 33.28 m (+2.6 %, bound +5 %).
  - R-BRK-4: 32 substeps 34.13 m.
- **T-TC-01 golden re-recorded** (MX5_WRITE_TYRE_GOLDEN=1) after the deliberate μ change. T-TC-01 is now a regression lock of the calibrated tyre set. The F1 neutrality proof stands at commit 776d9b1; T-TC-01b still proves the algebra.
- **T-TC-12** fast-ramp run (K_us, rim torque): road 0.927 g, K_us 0.11 °/g (was 0.18), rim torque at 0.4 g −8.79 N·m (was −8.76).
- **Other road outputs:**
  - RT-1 trap 102.94 mph; RT-3 ET 13.943 s.
  - RT-2 0-60 5.756 s with rollout (best hold 3000 rpm).
  - Not yet compared with the pre-fit run. Comparison in the final report.
- **NEW FAILURE R-047-1** (`LowSpeedStabilityTests.R047_1_Replication_NoSustainedOscillation`, road feather launch, lagged-slip driver K = 10): HP rms 0.357 rad/s, bound 0.25; 0 backward spins.
  - μ_x alone causes it; μ_y alone gives 0.088.
  - HP rms against μ_x0, with μ_y0 = 1.10: 1.00 0.129 · 1.10 0.095 · 1.15 0.541 · 1.18 0.413 · 1.196 0.357 · 1.22 0.299 · 1.26 0.177 · 1.34 0.043.
  - The guard's earlier pass was not robust to μ. It is a KL-047 low-speed driver/tyre interaction, not a fit error.
  - Not tuned, not skipped: decision for the director (KL-047 owner).

## 2026-12-24: tyre calibration stage 2, tests T-TC-02..14 (ADR-037)
| Command | Result |
|---|---|
| `dotnet test tests/Mx5.Sim.Tests` | **215 tests: 212 pass, 3 FAIL** (known: T-NUM-11, T-NUM-9 slow full lock, CT-2); 15 new T-TC tests pass |
| `MX5_TTC14=1 dotnet test --filter TTC14` | sweep run, 1 min 22 s; `docs/phase2/Tyre_Validation_Graphs/ttc14_sweep.csv` |

- **T-TC-02/03/04/05** pass on all 7 distinct garage tyres (28 tyre x load cases; 229 068 combined points). Peak slip, peak value and slope within 0.5 %; F_y odd to 1e-12; μ(F) linear to 1e-9; F_peak monotonic to the clamp; clamp flag set; combined force within max(μ_x, μ_y)·F_z to 1e-9.
- **Expectation changed (logged per ADR-037), T-TC-03:** the report §6 criterion "F(κ = −1) = −r_x·μ_x·F_z within 1 %" was wrong. r_x is the asymptotic sliding ratio of the MF curve (κ → ∞), not its value at lock. The model gives 0.819–0.830·μ_x·F_z at κ = −1 with r_x = 0.8. The test now requires the locked force to lie between r_x·μ_x·F_z and the peak, with a monotonic fall from peak to lock. Consequence for RT-4 without ABS: the locked-wheel decel is ≈ 0.825·μ_x, not 0.8·μ_x.
- **Expectation changed (logged per ADR-037), T-TC-10:** the 63 %-after-σ point is asserted within 1 percentage point for V ≤ 20 m/s; first-order convergence (dt/2, dt/4) is asserted at every speed. **Finding:** at 40 m/s with σ = 0.3 m the linearly implicit q′ update (V·dt/σ = 0.069) reaches 61.95 % instead of 63.21 %, 1.26 points low. That is first-order time-discretisation lag, not a wrong relaxation length. Proposal (not applied): an exact exponential update would remove it; simulation-engineer's call. Code change for testability only: the q′ update moved verbatim to `Tyres/TyreLag.StepQ`; all forces unchanged (T-TC-01 still exact).
- **T-TC-06 (report only):** 65/48/37 % of F_y kept at α 5° with κ 0.10/0.15/0.20 (Cup and road defaults). The winter tyre is FLAGGED at κ 0.20 (30 %, edge of the 30–70 % band).
- **T-TC-07/08/09:** these document that camber is not modelled (c_γ = p_γ = 0 on every tyre, so forces are identical at 0/−2.8/−3.8°) and that there is no pressure or temperature input.
- **T-TC-11:** 7 distinct tyres. Equal keys give equal forces, and differing μ keys always give differing forces.
- **T-TC-12 skidpad (new, `tools/scenarios/ttc12_skidpad.json`), calibration check (ADR-037 item 6), current DB:**
  - road: 0.842 g, K_us 0.18 °/g, rim torque at 0.4 g −8.76 N·m.
  - Cup: 0.850 g, K_us 0.23 °/g, −8.64 N·m.
  - Both end at the front limit ("cannot hold radius").
- **T-TC-13 stop (new, `ttc13_stop.json`):** road with ABS 39.86 m (equals RT-4); Cup without ABS 45.48 m.
- **T-TC-14 sweep (road tyre, §3.2 ranges, one at a time):**
  - a_y is most sensitive to μ_y0 (0.800–1.094 g), α_m (0.732–0.875 g, the largest relative effect after μ_y0), p_μy (0.799–0.879) and κ_m (0.839–0.866).
  - Stop distance is set by μ_x0 (31.5–37.3 m over 1.08–1.34), then p_μx (38.7–40.4), κ_m (39.7–40.6) and r_x (39.7–40.0).
  - K_us is most sensitive to α_m (−0.08 to +0.50 °/g) and r_y (0.10–0.25).
  - σ has no measurable effect on these metrics.
  - Caveat: the μ_y0 = 1.3 skidpad ended on the time limit (not at the tyre limit), so 1.094 g is a lower bound for that case.

## 2026-12-24: tyre calibration stage 1, F1 common reference load (ADR-037 P-1)
| Command | Result |
|---|---|
| `dotnet test tests/Mx5.Sim.Tests` | **200 tests: 197 pass, 3 FAIL** (known: T-NUM-11, T-NUM-9 slow full lock, CT-2); new T-TC-01, T-TC-01b pass |

- **T-TC-01 (new):** forces (F_x, F_y, M_z at 20 m/s and in the 1 m/s low-speed branch, 5 loads × 6 κ × 6 α) of all 36 garage tyres (both bases, every tyre component on each slot) compared with a golden recorded from the pre-F1 DBs (`Fixtures/tyre_f1_golden.json`). 30 tyres: worst relative error below 1e-12 (exact). **6 tyres changed, by design, logged here (ADR-037):** the road-base R-compound and 200TW (front, rear and rear-slot), worst 2.85e-3 / 2.93e-3 (0.14 % at 2750 N, more at the load extremes). Their component scales μ from the **Cup** DB (`reference_base: cup_2026`) while the load law is the road DB's; before F1 the Cup μ0 was defined at 2752 N and the road law about 2790 N, so the pair was inconsistent by the reference-load difference. F1 puts both at 2750 N. The test allows these six ≤ 5e-3 and lists them; stage 4 (P-7) replaces the mechanism.
- **T-TC-01b (new):** `TyreReference.Reexpress` round trip at 1500/2752/2790/4000 N for every tyre: worst below 1e-12.
- No other test expectation changed.

## 2026-12-21: Phase 2 Stage D, road-car ABS (ADR-036.2) + R-047-1 driver change (ADR-036 addendum b)
| Command | Result |
|---|---|
| `dotnet test` (tests project, `--artifacts-path build/art_phase2fixes`) | **198 tests: 195 pass, 3 FAIL** (known: T-NUM-11 KL-020, T-NUM-9 slow full lock KL-022, CT-2) |
| Godot `--build-solutions` / `-- --selftest` | build OK; `SELFTEST PASSED (0 failures)` |

- **R-047-1 (ADR-036 addendum b):** the assertion now runs on the lagged-slip (κ′) driver. HP rms 0.129 rad/s (< 0.25), 0 backward spins: **PASS**. The raw wheel-speed driver run is report-only (0.274 rad/s, 0 backward spins; backward spins still asserted 0).
- **ABS tests** (`BrakeEbdTests.cs`): capability gate (road on, Cup off) PASS; no lock-up at pedal 0.3/0.5/0.7/1.0 (road) PASS.
- **R-BRK-2** PASS: RT-4 with ABS 39.86 m vs the test-only ideal slip limiter 38.95 m (+2.3 %, bound 0…+5 %).
- **R-BRK-3** PASS: ABS off reproduces 45.78 m.
- **R-BRK-4** PASS: 32 substeps 39.85 m (−0.03 %).
- **RT-4 (report only):** 45.78 → **39.86 m, ratio 1.169** against 34.1 m (B1). Not tuned. The remaining gap is the ASSUMED road tyre μ / reference (≈ 40 % of the original +33 %, WP-3). `Brk_60_0_Matrix_ReportOnly` pin moved to 39.81–39.91 m.
- **Cup outputs:** unchanged (ABS off).


## 2026-12-21: Phase 2 Stage C, test clean-up (ADR-036.3–5; session phase2-fixes)
| Command | Result |
|---|---|
| `dotnet test` (tests project, `--artifacts-path build/art_phase2fixes`) | **195 tests: 191 pass, 4 FAIL**: T-NUM-11 (KL-020, numerical), T-NUM-9 slow full lock (KL-022, parallel steer), R-047-1 (stage A, bound for the director), CT-2 (known) |
| Godot `--build-solutions` / `-- --selftest` | build OK; `SELFTEST PASSED (0 failures)` |

**Expectation changes, each with its ADR:**
| Test | Before | Now | ADR |
|---|---|---|---|
| `TNum9_StopWithoutRollingBack` | one test, pedal 0.5: roll-back < 1 mm (failed first, so the rock-back < 2 cm check was never reached, T-24) | **removed and split** into 9a / 9b / 9c below | 036.3 |
| T-NUM-9a `TNum9a_HoldIsNumericallyExact` (new) | — | pedal 0.5, 30 s: ground-point drift < 1e-6 mm and \|v\| < 1e-6 m/s over max(all-stuck + 1 s, 8 s) → 30 s. **PASS** (4.6e-10 mm, 7.4e-12 m/s). The window is the WP-4 probe's (8 s → 30 s gave the quoted 7e-10 mm); at all-stuck + 1 s the spring-back is still settling physically (0.37 mm). | 036.3 |
| T-NUM-9b `TNum9b_FullPedalNoSlipWithMargin` (new) | — | pedal 1.0: max R_e\|F_x\|/cap < 1 on every wheel (0.462 / 0.413), roll-back from all-stuck < 0.01 mm (0.000), rock-back within the derived limit (23.42 ≤ 35.01 mm). **PASS** | 036.3 |
| T-NUM-9c `TNum9c_HalfPedal_RollBackAndRockBack` (new) | report-only while ratio ≥ 1 | promoted: the ratio is now 0.910 / 0.830 (< 1, EBD + hardware rear), so roll-back < 0.01 mm is asserted (0.000 mm); rock-back 23.47 ≤ 34.41 mm asserted. **PASS** | 036.3, 036.2 |
| Rock-back bound | 2 cm (unsourced, masked) | **derived limit** h\|θ_stop − θ_rest\| + 2ū, ū = mean F_x,i/k_x,i at the stop, k_x = K_x(F_N)/σ (pitch release at support-point level + undamped step-release bound of the tread spring); Physics_Test_Decisions §1.7 | 036.3 |
| T-STR-7 car, 3 % drop | asserted (failed) | **report only** (currently "no"); the timing assertion is kept and passes | 036.4 |
| W-1 steady turn (new) | — | per-axle lateral transfer within ±8 % of the oracle: +0.2 / +1.1 / +2.3 % at a_y 3 / 6 / 8 m/s²; ΣF_N = m g (0.000 %); contact kept. **PASS** | 036.5 |
| W-2 trail braking (new) | — | corner loads within ±10 % of the oracle: worst 1.5 %; inside rear lightest at a_x −5.1, a_y 6.4. **PASS** | 036.5 |
| W-3 unloading allowed (new) | — | test copy with CG 0.450 → 1.128 m (oracle lift at 5.00 m/s²): FL lifts at 4.878 m/s² (−2.4 %, bound ±5 %); F_N ≥ 0, contact ⇔ F_N > 0, no NaN, contact recovers. **PASS** | 036.5 |
| W-4 static + substeps (new) | — | static loads = DB (0.000 %); transfer per a_y 8 vs 32 substeps identical to 0.01 N/(m/s²). **PASS** | 036.5 |

The W oracle is this sim's suspension (support points h below the CG, no roll centres, KL-014), with the −m g h roll/pitch correction. It checks the load distribution at the measured accelerations, not the tyre grip.


## 2026-12-21: Phase 2 Stage B, EBD and rear torque (ADR-036.2; session phase2-fixes)
| Command | Result |
|---|---|
| `dotnet test` (tests project, `--artifacts-path build/art_phase2fixes` because another session held the shared bin) | **189 tests: 183 pass, 6 FAIL**: T-NUM-11, T-STR-7, T-NUM-9 ×2, CT-2 (known) and R-047-1 (stage A, bound for the director) |
| Godot `--build-solutions` / `-- --selftest` | build OK; `SELFTEST PASSED (0 failures)` |

**New tests** (`BrakeEbdTests.cs`): **R-BRK-1** PASS. Pedal 0.3–1.0 from 60 mph, both bases: no rear locks before a front (rears never lock). The EBD-off contrast with the hardware rear torque locks the rears first from pedal 0.5 (Cup rear 0.446 s, front never; road 0.407 s). `Ebd_InactiveBelowCutout_BitIdentical` PASS.

**Before / after (stage A → stage B):**
| Output | Stage A | Stage B | Why |
|---|---|---|---|
| RT-4 60–0 (road, pedal 1, no ABS) | 44.80 m (ratio 1.314) | **45.78 m (1.342)** | fronts lock at 0.10 s (no ABS); EBD keeps rears at the locked fronts' slip; rear mean T_b 427 N·m. Before stage A: 45.37 m. |
| T-NUM-9 stop, Cup pedal 0.5: wheel roll-back | 5.598 mm (FAIL < 1 mm) | **0.000 mm (passes this assertion)** | rear hardware torque 600 N·m at pedal 0.5 holds the wheel (was 335 N·m, rear ratio 1.13) |
| T-NUM-9 stop: ground-point rock-back | 20.39 mm | 23.47 mm | now the first failing assertion (< 2 cm, unsourced; stage C) |
| CT-1, RT-1, RT-2, RT-3, CT-2 | — | unchanged (no braking) | |
| Cup 60–0 at pedal 0.5 / 1.0 | — | 42.57 / 45.23 m (EBD off, hardware rear: 41.78 / 44.27 m) | reported only; no Cup target (ABS status UNKNOWN) |

**Expectation changes (ADR-036.2):** `SurfaceTests.LockedWheelBrakingDistanceFrom20MsMatchesHandCalc` now runs with EBD off, because its hand calc needs all four wheels locked. `Brk_60_0_Matrix_ReportOnly` RT-4 pin 44.75–44.85 → 45.73–45.83 m. The matrix's "rear 1200 N m (test copy)" cases now equal stock.


## 2026-12-21: Phase 2 Stage A, KL-047 fix F-1 (ADR-036.1; session phase2-fixes)
| Command | Result |
|---|---|
| `dotnet test Mx5Racing.sln` before | 183 tests: 178 pass, 5 known FAIL (T-NUM-11, T-STR-7, T-NUM-9 ×2, CT-2) |
| `dotnet test Mx5Racing.sln` after | **187 tests: 181 pass, 6 FAIL**: the same 5 known + **R-047-1 (new, fails its proposed bound, see below)** |
| Godot `--build-solutions` / `-- --selftest` | build OK; `SELFTEST PASSED (0 failures)` |

**New tests** (`LowSpeedStabilityTests.cs`, thresholds from KL-047_Investigation §7):
| Id | Result |
|---|---|
| R-047-1 replication, road, K = 10, raw wheel-speed slip | **FAIL**: HP rms 0.274 rad/s (bound 0.25 proposed; before 1.61), 0 backward spins (before: 14 with ζ_ls 0), dominant 17.5 Hz amp 0.17 rad/s. With the κ′ driver: 0.13. Bound is the director's decision; not tuned. |
| R-047-2 free decay ζ(V) 0.25–20 m/s, rear, clutch decoupled | PASS: ζ_sim 0.54–0.78 (min was 0.072 at 3 m/s); sim vs discrete oracle +1.3…+2.2 % (bound 15 %) |
| R-047-3 steady-state Fx invariance at 5/15/30 m/s | PASS: worst relative difference 4.2e-12 (bound 1e-9) |
| R-047-4 higher-speed behaviour | reported below (no in-test pre-fix model exists to compare against) |
| R-047-5 P2 §8.2 open-loop set, both bases | PASS: 0 backward spins except stall runs (exempt, now detected per tick); HP max < 1 rad/s except road start-from-rest (1.09 rad/s, the 5 Hz launch-wheelspin trend; was 1.93; report only) |

**Before / after (stock outputs that moved, all from the F-1 model change):**
| Output | Before | After | Change |
|---|---|---|---|
| CT-1 Cup best 0–60 (5500 rpm) | 6.501 s | 6.500 s | −0.02 % |
| RT-1 trap | 102.46 mph | 102.45 mph | −0.01 % |
| RT-3 ET (rollout) | 14.562 s | 14.594 s | +0.22 % |
| RT-2 best 0–60 (2500 rpm, rollout) | 6.469 s | 6.504 s | **+0.54 %** (R-047-4 asked ≤ 0.5 %; now just outside the ±10 % stage-1a band of 5.9 s; report-only test) |
| RT-4 60–0 | 45.37 m (ratio 1.330) | 44.80 m (1.314) | −1.26 % |
| CT-2 top speed | 67.91 m/s | 67.90 m/s | — |
| T-NUM-2 braking error @1/1920 | 0.0092 % | 0.0091 % | — |
| T-NUM-6 energy residual @1/1920 | 0.152 % | 0.042 % | better |
| T-NUM-9 Cup pedal 0.5 rock-back / wheel roll-back | 20.45 / 5.69 mm | 20.40 / 5.59 mm | small |
| T-NUM-11 vs continuous oracle @1/1920 | ζ +9.6 % (old oracle) | ω_d −3.5 %, ζ +1.9 % (new oracle, AR(2)); vs implicit-Euler prediction ζ −0.07 % | still FAIL (KL-020, numerical) |
| State hashes (determinism tests) | e.g. 83353F8CDAA60E72 | C9CEFD395341B57E | expected: model change; determinism tests still pass |

**Expectation changes:** T-NUM-11 oracle re-derived for the new model and measured by AR(2) (ADR-036.1; tolerance unchanged). H1 / R-047-2 AR(2) window limited to 4 envelope time constants (measurement only; tolerance unchanged). `Brk_60_0_Matrix_ReportOnly` RT-4 pin moved 45.3–45.45 → 44.75–44.85 m (ADR-036.1). First attempt without Vehicle.cs step 6a broke T-NUM-2 braking (0.21 % > 0.1 %, splitting bias c_xd a dt); fixed by giving the body the damper at the solved tread rate, not by changing the bound.


## 2026-12-20: Stage 1 road test (sub-session stage1-roadtest; road_test_reference.md §5)
| Command | Result |
|---|---|
| `dotnet test tests/Mx5.Sim.Tests` | **148 / 153 pass, 5 FAIL**: the 4 known (T-NUM-11, two T-NUM-9, T-STR-7) + **CT-2** (honest fail, no aero) |
| `dotnet test --filter RoadTestValidationTests` | 7 / 8 pass; CT-2 fails |
| runner on `tools/scenarios/{ct1,ct2,rt1_rt3,rt2,rt4}_*.json` | traces in `telemetry/road_test/`; plot `docs/research/img/road_test_speed_vs_time.png` |

Stage 1 road-test table. Best of a launch sweep (2 500–6 500 rpm + auto-clutch), shift 7 450 rpm; times without / **with** 1-ft rollout. 240 Hz × 8, flat, ISA, no wind. Details: `docs/research/road_test_results.md`.

| Check | Sim | Reference (status) | Criterion | Stage 1a (±10 %) | End of stage 1 (±5 %) |
|---|---|---|---|---|---|
| CT-1 Cup 0–60 mph, theory check | 6.50 / **6.08 s** (5 500 rpm); 0–100 km/h 6.81 s | M2 hand calc same inputs 6.38 s; note 6.0–6.3 s (theory, no real data) | ±5 % of M2 at each launch rpm | **PASS** (+1.5…+2.0 %) | **PASS** |
| CT-2 Cup solo top speed | 67.9 m/s (limiter) | ≤ 65.3 m/s (RR-064, UNKNOWN-grade, drafted); M2 68.2 | ≤ 65.3 and ±2 % of M2 | **FAIL** (KL-046: no aero) | **FAIL** |
| RT-1 road ¼-mile trap | 102.5 mph | 94.1–97.0 mph (A1–A10, PUBLISHED-INCOMPLETE / UNKNOWN) | band ± tol | **PASS** | **FAIL** (+5.6 %) |
| RT-3 road ¼-mile ET | 14.93 / **14.56 s** | 14.2–14.5 s | band ± tol | **PASS** | **PASS** |
| RT-2 road 0–60 | 6.84 / **6.47 s**; 6.12 s on the limiter | 5.4–5.9 s | report only (road tyre μ ASSUMED) | REPORT (inside at the edge) | REPORT (outside) |
| RT-4 road 60–0 | 45.4 m | 34.1 m (B1) | report only (μ ASSUMED, no ABS) | REPORT (+33 %) | REPORT |
| Launch driver (holds launch rpm, shifts on limiter) | mean 4 000 rpm while slipping; shift at 7 476 rpm after limiter cut | — | 3 900–4 100 rpm; shift after cut | PASS | — |
| Standing-start breakdown (road, Cup) | time-loss tables | M2 per step | report (runs and reaches 60 mph) | PASS | — |

Diagnostic only (test-only drag load, Cup CdA 0.7 ASSUMED): CT-2 64.1 m/s, RT-1 95.95 mph, RT-3 14.91 s.
Not tested: test-mass ±10 kg, road FD 3.58 variant, tick-rate repeatability, SAE correction, a throttle-feathering driver (dropped, KL-047).

## 2026-12-20: menus / UI (sub-session ui-menus)
| Command | Result |
|---|---|
| `Godot --headless --path . -- --selftest` | **SELFTEST PASSED, 111 / 111** (incl. 19 flow checks: settings and controls round trip, garage evaluate/apply/illegal, every screen builds, records delete; menus flow with FFB paused; Vale reset-to-road, teleports, scenery not on roads; Vale builds 4524 ms) |
| `dotnet test` | **141 / 145**, only the 4 known failures (T-NUM-11, two T-NUM-9, T-STR-7) |
| `Godot --path . -- --ui-shots=docs/screenshots/ui` | 25 shots, exit 0, no script errors; all looked at |
| `--perf` on Vale, 1600×900, RX 6600 | before: 75 fps vsync, 13.33 ms, 500 k primitives, 206 draw calls. After: vsync on 75 fps 13.33 ms, 675 k primitives, 478 draw calls; vsync off **413 fps, 2.42 ms**; vsync off without trees 400 fps, 2.50 ms, 568 k, 461 draw calls. Drive-scene `_process` 0.11 ms |

Not tested: a real wheel rebind and FFB fade by hand (no wheel on the test machine), fullscreen modes, the ghost over a full real lap.

## 2026-12-19: garage overlay backend and road ND2 base (sub-session garage-backend, ADR-033)
| Command | Result |
|---|---|
| `dotnet test tests/Mx5.Sim.Tests` (whole suite, incl. other sessions' new tests) | **141 / 145 pass, 4 FAIL**: only the 4 known (T-NUM-11, two T-NUM-9, T-STR-7). |
| `dotnet test --filter GarageTests` | **52 / 52 pass** |

| Test | Measured | Criterion | Result |
|---|---|---|---|
| T-GAR-1 base selection = today's CarSpec | 164 CarSpec leaves compared, 0 differ (Cup and open mode), Source string identical, 0 changes, flag "" | bit-identical | PASS |
| T-GAR-2 road base loads | 1138.1 kg (2509 lb), L 2.3089 m, a/b 1.108/1.201 m, h 0.470 m, gears 5.087…1.000, FD 2.866, wheel rates 10 565 / 9 532 N/m, ARB 4 937 / 3 453 N/m, R0 0.308 m; refused in Cup mode | values as in the file | PASS |
| T-GAR-3 each option changes only its fields (35 options on both bases) | 0 unexpected CarSpec fields for every option; damping never changes | field map in docs/GARAGE.md §3 | PASS |
| T-GAR-4 illegal Cup combos | 8 refused with reasons (R-comp, 200TW, road base, road springs on Cup, −20 L → 2442.2 lb, −30 L + 2 plates → 2445.7 lb, unknown option/category); 3 legal accepted (−20 L + 4 plates = 2482.2 lb) | refused / accepted | PASS |
| T-GAR-5 setup id | 37 selections → 37 distinct ids; equal across two loads; explicit default = implicit | stable, distinct | PASS |
| T-GAR-6 tyre μ ratios | R-comp 0.96/0.96, 200TW 0.92/0.93 (Cup and road base, vs Cup slick), winter 0.94/0.77 vs OE; peak slips scale the same | = note §1.3 to 1e-12 | PASS |
| T-GAR-7 spring part keeps c | c unchanged on all corners; effective ζ 0.350 → 0.234 F / 0.217 R with FM springs | c equal | PASS |
| T-GAR-8 flags | cup_spec/road_stock "", road_track_day "MODIFIED · 2 estimates" (200TW, bars; FM springs are PUBLISHED-INCOMPLETE), ballast only "MODIFIED · 0 estimates" / CUP SETUP; tyre μ result tag ASSUMED | as stated | PASS |
| T-GAR-9 ECU tune | 26 knots × 1.054, speeds unchanged | exact | PASS |
| T-GAR-10 saved setups | save/load/delete round trip; illegal save refused; ids preserved | round trip | PASS |
| T-GAR-11 base files untouched | SHA-256 and mtime of both base files unchanged after applying every option | unchanged | PASS |
| T-GAR-12 drive smoke (10 s WOT, 5 s brake) | road_stock 0–60 7.02 s, road_track_day 7.26 s, cup_low_fuel_ballasted 7.22 s; all stop (v < 0.1 m/s), no pivot guards | finite, reaches 60 mph, stops | PASS (smoke only, see KL-043) |

Not covered: no Godot UI (another session); no RT-1…RT-4 road-test runs on the new road base; no sensitivity sweeps over the overlay ranges; tyre classes not driven on a track.

## 2026-12-19: Vale Proving Ground v1 + ground surfaces wired in (sub-session vale-pg-build)
| Command | Result |
|---|---|
| `dotnet test tests/Mx5.Sim.Tests` (run before the garage session added `GarageTests.cs`, which at the time of writing does not compile: `Garage` is a namespace) | **89 / 93 pass, 4 FAIL**: the 4 known (T-NUM-11, two T-NUM-9, T-STR-7 car); the 4 new `HeightfieldGroundTests` pass |
| Godot `--headless -- --selftest` | **PASSED, 73/73** (incl. 18 Vale + 5 surface checks; custom circuit lap 356.99 s, identical to before surfaces) |
| `python tools/track/build_vale_pg.py` | ~11 s; outputs + plots `research/track_design/vale_pg_v1_tt_overlap.png`, `vale_pg_v1_surface.png` |
| `drive_test -- --perf` (1600×900, vsync on, RX 6600) | 75 fps (vsync), frame 13.3 ms, process 9.75 ms, 0.50 M primitives, 206 draw calls; world built 2.68 M triangles (terrain near LOD 2.54 M), 168 road meshes; build 4.6 s |

| Test | Measured | Criterion | Result |
|---|---|---|---|
| Heightfield plane / C1 continuity / gradient vs FD | exact to 1e-5 | exact | PASS |
| Drive surface vs road data on all road centre lines | median 0.4 mm, p90 45 mm, max 0.59 m (junction blends); 9 samples on grass | median < 0.01, p90 < 0.10 m | PASS |
| Vale bowl lane 3 autopilot, ~60 mph | 124.9 s lap, top 26.5 m/s, 0 off-road ticks, max sim−mesh 0.034 m (119 920 samples) | no NaN, 0 off, < 0.1 m | PASS |
| Vale time-trial autopilot | 0 off-road ticks, max sim−mesh 0.064 m (353 152); lap 360.68 s valid, sectors 115.554/125.1/120.025 sum to lap; read API | no NaN, 0 off, < 0.1 m, lap logged | PASS |
| Garage bay / start box triggers | fire once on entry | once | PASS |
| Vale TT lap with surface layer on vs off | 360.68 s both | equal | PASS |
| Dirt trail R086 (no road is tagged gravel in the design or OSM, so dirt) | 4 wheels "dirt", μ scale 0.80 each, finite | all wheels dirt, μ scale < 0.95 | PASS |
| Asphalt unchanged, 3 s fixed inputs, layer on vs off | Vale bowl and custom circuit: final position and speed equal to the last bit | bit-identical | PASS |

Not covered: no human drive of Vale yet; frame time measured only on the owner's PC at 1600×900; the J032 gore (KL-038) is not driven by any test; perf with FFB hardware attached not measured.

## 2026-12-19: car model and cameras (sub-session godot-developer)
| Command | Result |
|---|---|
| Godot `--headless -- --selftest` (drive_test) | **PASSED, 68/68** (incl. Vale checks of the map session) |
| Godot `hud_camera_test.tscn -- --selftest` | **PASSED** |
| `car_preview.tscn -- --out=docs/screenshots/car` (windowed) | 10 images; 14 826 triangles; 0.65 ms/frame car alone (vsync off, RX 6600) |
| `drive_test.tscn -- --circuit=mini --camera=X --shot=...` (vsync off) | Driver 1.85 ms, Bonnet 1.77, Chase 1.87, FarChase 2.17, Replay 1.87 ms/frame |

| Test | Measured | Criterion | Result |
|---|---|---|---|
| Drawn wheel centres vs `SimVehicleAdapter.WheelCentres()` while driving at full left lock | 0.00 mm (travel -17/+11/-11/+17 mm) | < 10 mm | PASS |
| Front wheel mesh steer angle = sim road-wheel angle | equal | equal | PASS |
| Each of 5 cameras selectable, current, attached (cockpit mounts to 1 mm; chase behind the car), also after moving the car | all | all | PASS |
| FOV calculator, 27 in 16:9 at 60 cm | 31.3 deg vertical | = 2 atan(h/2d) | PASS |

Not covered: the wheel check uses the same corner model as the sim (it proves the display chain, not tyre deflection, which the sim lacks); head movement and spring feel only checked by eye in stills, not in motion; no wheel/FFB hardware run (input and FFB code untouched).

## 2026-12-19: ground surfaces (PHYSICS_MODEL §4.6, sub-session dirt-physics)
| Command | Result |
|---|---|
| `dotnet test tests/Mx5.Sim.Tests` | **85 / 89 pass, 4 FAIL**: the same 4 known failures (T-NUM-11, two T-NUM-9, T-STR-7 car); all 11 new `SurfaceTests` pass |
| Godot self-test | **not run** (the game does not use surfaces yet, KL-036) |

| Test | Measured | Criterion | Result |
|---|---|---|---|
| Asphalt tyre bit-identical | 720 states (F_N 0–7000 N, κ, q, v), Fx/Fy/Mz/My/dFx/dκ equal bit for bit | exact | PASS |
| Asphalt car run bit-identical | 12 s launch/shift/slalom/brake, state hash equal every tick | exact | PASS |
| Table validity | E_x/E_y < 1 for 7 surfaces and all pairwise blends, 0.1–2.1 F_N0 (at F_N0: gravel −3.63/−5.79, wet grass 0.22/−0.26) | E < 1 | PASS |
| Curve shape at F_N0 | peak Fx/F_N asphalt 1.000 at κ 0.10, locked 0.826; gravel peak 0.706, locked/peak 1.000, monotone to κ = 1; F_y at 0.5 rad/peak: asphalt 0.838, gravel 0.973 | gravel peak < 0.8 × asphalt; gravel no fall-off | PASS |
| Locked braking 20 m/s → 0 | d_sim vs hand: asphalt 24.87/24.69 (+0.7 %), gravel 29.68/28.89 (+2.7 %), dirt 26.59/26.09 (+1.9 %), mud 34.90/34.58 (+0.9 %), grass 49.43/49.37 (+0.1 %), wet grass 77.85/77.94 (−0.1 %); mean κ′ 1.000 | within 5 % | PASS |
| Coast-down Δv after 5 s from 20 m/s vs asphalt | gravel 0.3301 vs hand 0.3362 (−1.8 %), dirt 1.7741/1.7769, mud 3.2101/3.2177, grass 4.1728/4.1782 (−0.1…−0.2 %) | within 5 % | PASS (first run failed at −5.4 %: hand calc lacked wheel spin inertia; oracle completed, bound unchanged) |
| Provider continuity, 1 mm steps | road edge max Δμ 2.500e-3 (bound 2.525e-3); station segment 1.470e-3 (bound 1.485e-3) | ≤ 1.5·Δk/w per step | PASS |
| Boundary crossing, 15 m/s, brake 0.15, 1/1920 s | largest FL F_x change per substep: hard switch 910 N, blended 20.7 N | blended < 0.25 × hard | PASS |
| Roughness field | RMS 4.80 mm (target 4.80); gradient = finite difference | ±10 %; 1e-7 | PASS |
| Gravel drive with roughness | 10 s, no NaN, pivot guard 0, two runs same hash | repeatable | PASS |
| PGM surface map | pure at cell centres, 0.5/0.5 between rows, outside → grass | exact | PASS |

## 2026-12-18 (stage 1): ADR-032 applied, stage-1 test values replaced by researched values
| Command | Result |
|---|---|
| `dotnet test tests/Mx5.Sim.Tests` | **74 / 78 pass, 4 FAIL**: known T-NUM-11, two known T-NUM-9 (changed numbers below), **new T-STR-7 (car)** |
| Godot `--build-solutions`, then `-- --selftest` | **PASS 38/38** (0 failures); HUD banner now reads 0 TEST VALUES (`Spec.TestValuesUsed` empty) |

**Oracle completions (bounds unchanged).** Two oracles assumed zero values that are now real DB values; they were completed, not loosened: TNum10 roll stiffness now includes the ARB term K_φ,ARB (`ArbFrontNPerM·tf² + ArbRearNPerM·tr²`), bound 0.5 % kept; TNum9 slope release now includes rolling resistance (`f_r = C_rr·r_0/r_e`), bound 2 % kept. CarSpec tests updated for the new keys (per-axle damping ratios, idle settings from `sim_settings.json`, empty test-value list; new `RepositoryDatabaseNeedsNoTestValues`).

| Test / quantity | Before (test values) | Now (ADR-032) | Result |
|---|---|---|---|
| Wheel rate F / R | — | 39 307 / 42 556 N/m (MR_f 0.67, MR_r 0.90) | — |
| Heave / pitch modes (rigid tyre) | — | 1.834 / 1.989 Hz | — |
| Roll frequency (TNum10) | — | 2.962 Hz, K_φ 141 967 N·m/rad | PASS |
| Static compression F / R | — | 72.8 / 62.1 mm | — |
| Front damping bump / rebound | — | 5420 / 5758 N·s/m | — |
| T-NUM-11 ζ at 1/1920 s | +10.4 % | +9.55 % | FAIL (known) |
| T-NUM-9 stop roll-back | 3.5 mm | **5.69 mm** (rest 14.67 mm behind stop point, max rock-back 20.44 mm), bound 1 mm | FAIL (worse) |
| T-NUM-9 full lock | yaw −11.59 %, R 4.49 vs 3.97 m | unchanged | FAIL (known) |
| T-NUM-9 slope release 10 % | — | −0.8241 vs oracle −0.8254 m/s² (−0.15 %) | PASS |
| T-NUM-12 stick-slip stop | PASS | PASS | PASS |
| T-STR-4 steady turn ±0.05 at 20 m/s | ±1.717 N·m | **±8.811 N·m** (trail 0.044 m) | PASS |
| T-STR-7 car, steer ramp | peak −3.85 N·m, −8 % at F_y peak | peak **−18.844 N·m** at 3.98 s, before F_y peak at 4.47 s, but only −0.7 % by then (criterion: already falling) | **FAIL (new)** — predicted in steering_geometry.md §5.2 (caster trail dominates pneumatic trail) |
| Self-test FFB, steer 0.04 at 22.5 m/s | T_sw −1.518 N·m, req +0.076 | T_sw −7.768 N·m, req +0.388 | INFO: **above cap 0.3** |
| Self-test FFB, keyboard full lock 5.8 m/s | T_sw 0 (light) | T_sw −13.79 N·m, req +0.690 | INFO: above cap |
| Smoke 0–100 km/h | — | 7.52 s | — |

**FFB cap exceeded.** With the defaults (strength 0.25, full scale 5 N·m, cap 0.3) the output saturates from |T_sw| = 6 N·m, i.e. from about a_y 2.5 m/s². Steady turns and all real cornering now clip. Nothing changed; scaling is the owner's / director's call (KL-030 update).

## 2026-12-18 (stage 1): force feedback, steering torque, wheel buttons
| Command | Result |
|---|---|
| `dotnet test tests/Mx5.Sim.Tests` | **74 / 77 pass, 3 FAIL**: the known T-NUM-11 and two T-NUM-9 (unchanged); all 7 new tests pass |
| Godot `--build-solutions`, then `drive_test.tscn -- --selftest` | **PASS 38/38** (new: T-STR-9 headless sign and magnitude, wheel/pad command mapping, pause, 1:1 lock mapping) |
| Windowed run `-- --no-ffb --shot=…` | HUD graph and F3 panel rendered and looked at: `docs/screenshots/stage1_ffb_hud.png`, `stage1_ffb_panel.png` |
| Windowed run `-- --ffb-zero` | ran without errors; **wheel not found** (unplugged at the time), so the in-game device path and latency are NOT measured |

**SDL 3 next to Godot (scratch probes, wheel connected, zero force only):** separate process and same process (second SDL 3 DLL loaded by C# inside Godot 4.8) both open the TMX haptic device (features constant/spring/damper/gain, 1 axis, 128 effects), create and run a zero-level constant effect, update it (0.018–0.023 ms per call mean, 0.21 ms max) and quit; Godot keeps the pad connected. Godot's axis input while an effect runs: **not tested** (KL-027). No non-zero force was ever sent.

**Steering torque (`SteeringTorqueTests`):**
| Test | Measured | Result |
|---|---|---|
| T-STR-7 tyre, F_N 2752 N, 25 m/s | \|M_z\| peak 18.2 N·m at 3.60°; F_y peak 2752 N at 5.75°; M_z there 14.1 N·m (78 %); trail 10.1 mm at 1° → 0 at 11° | PASS (peak before) |
| T-STR-7 car, steer ramp 0→0.30 over 8 s at ~20 m/s | rim torque peak −3.85 N·m at 3.57 s (a_y 8.49 m/s²); front F_y peak 5355 N at 4.50 s (a_y 8.65); rim torque there −3.54 N·m (−8 %) | PASS |
| T-STR-4 steady turn ±0.05 at 20 m/s | T_sw −1.717 / +1.717 N·m (restoring both ways, symmetric) | PASS |
| Straight line 25 m/s, 2 s | max \|T_sw\| 0 (< 1e-6) | PASS |
| T-STR-5 with test geometry t_m 20 mm, r_s 10 mm | caster trail adds −7.10 N·m to a left turn; equal braking 0; left-only braking +1.29 N·m (pulls left) | PASS |
| T-STR-8 parking speeds, full-lock sweeps | finite, max \|T_sw\| 0.23 N·m | PASS |
| FFB processor | left-turn torque → push right; −50 N·m clipped at the cap 0.5; fades to 0 in 0.25 s; NaN → 0 | PASS |
| Self-test T-STR-9 (headless, steer 0.04 left at 23.3 m/s) | T_sw −1.518 N·m → requested +0.0759 (= −T/5 N·m × 0.25), sent 0 (no device in self-test) | PASS |
| Self-test, keyboard full lock at 6 m/s | T_sw 0.000: fronts beyond the trail-collapse angle (light wheel) | INFO |

Not verifiable without hands on the wheel: direction, strength, smoothness, lock, latency on the device (owner checklist in PROGRESS.md).

## 2026-12-18 (later): dt = 1/1920 s (ADR-031) and road surface / custom circuit
Same environment as below.

| Command | Result |
|---|---|
| `dotnet build Mx5Racing.sln --no-incremental` | PASS, 0 warnings |
| `dotnet test tests/Mx5.Sim.Tests` | **67 / 70 pass, 3 FAIL**: T-NUM-11, T-NUM-9 stop roll-back, T-NUM-9 slow full lock (the last two accepted by ADR-031 as stage-1 limitations) |
| Godot `--build-solutions`, then `drive_test.tscn -- --selftest` | PASS 24/24 (19 mini-track checks + 5 custom-circuit checks) |
| Windowed run, `--write-movie` (chase and cockpit, at S/F and s = 1900 m) | rendered, looked at; frames in `docs/screenshots/` |

**At 1/1920 s:** T-NUM-2 step steer now passes (lateral 1.07 cm ≤ 2 cm; yaw RMS 0.031 %; speed 0.004 %; braking distance 0.007 %). T-NUM-11 still fails: ω_d +0.35 %, ζ +10.4 % (bound 1 %). T-NUM-9 roll-back 3.5 mm (bound 1 mm), full-lock yaw −11.4 % (bound 5 %). T-NUM-3 now asserts the corrected bound ωh/(2−ωh): met exactly (0.0526, 0.333, 1, 19). T-NUM-6 residual 0.038 % of throughput. T-NUM-4 0 mismatches (incl. 120 Hz × 16 vs 240 Hz × 8). T-PERF-1 28.7 µs/substep = 5.5 % of one core in real time (Debug).

**Road tests (`RoadTests`, all pass):**
| Test | Measured |
|---|---|
| Parked, 15 % grade, inclined plane | ΣF_N 10887.5 N = m g cos θ (0.000 %); front/rear axle −0.09 % / +0.09 % vs rigid-car hand calc; tyre force along slope = m g sin θ (0.000 %), speed 4e-13 m/s |
| Parked, 15 % grade, road file (circle R 1000 m, z = 150 sin(s/R)) | road normal at s = 0 equals the plane's to 5 digits; same loads as the plane |
| Parked, 10° bank, road file | ΣF_N = m g cos β (0.000 %); lateral force = m g sin β (0.000 %); left/right 4827/6016 N vs 4848/5995 N hand calc |
| Crest / dip, vertical radius 416 m | crest at 26.1 m/s: ΣF_N 9170 N vs m(g cos θ + v²κ) 9168 N (+0.02 %, −16.7 % vs static); dip at 32.6 m/s: 13873 vs 13868 N (+0.04 %, +26 %) |
| Custom circuit smoothness (every 0.1 m, centre and ±4 m, across S/F twice) | no step (max excess 4.8e-5 m), no kink (max 2nd difference 0.0097 1/m = spline max z″; smallest vertical radius 103 m at s ≈ 1908 m); S/F slope −0.0626/−0.0633/−0.0640 continuous |
| Flat mini-track file vs flat plane, 12 s drive | 0 state-hash mismatches (bit-identical) |

**Custom-circuit autopilot (headless self-test):** full timed lap 353.9 s (5.33 km, slow autopilot, top speed 18.2 m/s), lap valid, no wheel off the road in 170,204 ticks, no NaN/Inf; max |sim road height − road mesh height| at the wheels **5.5 cm** (KL-026).

**Terrain tool:** 598 × 543 nodes at 2 m; ground never above the road within the shoulder (max 0.0 m); min blend width 4.1 m (sections are ≥ 23 m apart; no crossings); max cut/fill on the road 5.7 m. Hillshade checked by eye: no ridges or steps.

**Not tested:** driving the custom circuit by hand with pad or wheel; frame rate with the terrain mesh on the owner's PC; exported build (`track/` is .gdignore'd, dev-only loading).

## 2026-12-18: Stage-1 C# physics (`sim/`) and drive test on the sim
Environment: Windows 11, .NET SDK 10.0.300 (runtime 10.0.8), Debug build, Ryzen 5 PRO 5650GE; Godot 4.8.stable.mono. All runs on TEST VALUES (KL-024).

| Command | Result |
|---|---|
| `dotnet build Mx5Racing.sln --no-incremental` | PASS, 0 warnings (warnings are errors in `sim/`) |
| `dotnet test tests/Mx5.Sim.Tests` | **60 / 64 pass, 4 FAIL** (below), 44 s |
| Godot `--headless --path . --build-solutions --quit`, then `--headless --path . res://godot/scenes/drive_test.tscn -- --selftest` | PASS 19/19 with the sim (default); PASS with `use_sim_physics = false` (stand-in) |

**Failures (not tuned away)**
| Test | Measured | Bound | Note |
|---|---|---|---|
| T-NUM-11 wheel/lagged-slip step response | ζ +21.8 %, ω_d −1.53 % at 1/960 s (ζ +10.4 % at 1/1920, +4.5 % at 1/3840) | proposed few % | implicit-Euler numerical damping, first order (KL-020) |
| T-NUM-2 step steer 25 m/s | lateral position error 2.29 cm after 5 s at 1/960 s (yaw RMS 0.066 % of peak, speed 0.009 %) | 2 cm | observed order p = 0.995 / 0.999 / 1.000; passes at 1/1920 s (1.07 cm) |
| T-NUM-9 stop without rolling back | wheels roll back 3.7 mm after a 50 % brake stop from 15 m/s; ground point rocks back 16 mm, rests 11 mm behind | 1 mm | tyre spring-back exceeds the TEST-VALUE rear brake hold (KL-022a) |
| T-NUM-9 slow full lock | yaw rate −11.4 % vs kinematic bicycle at 0.96 m/s; circle 4.48 m vs 3.97 m | 5 % | parallel steer in stage 1 (KL-022b) |

**Passing (measured)**
- CarSpec (32 cases): unit spot values and round trips (worst 1.2e-16), misspelt units refused, UNKNOWN values refused and named (13 names), TEST-VALUE overlay rules; loads mass 1122.6 kg, a/b 1.109/1.201 m, wheel rates 87.6/42.6 kN/m.
- Rigid body: T-NUM-1a/1b exact; T-NUM-1c vs RK4 ratio 2.00 per halving; T-NUM-3 bounded at ωh ≤ 1.9 and grows at 2.05 (the proposed bound ωh is wrong; exact excursion ωh/(2−ωh)); T-NUM-5 ||q|−1| ≤ 2.2e-16 over 10⁶ steps; T-NUM-7 drop and settle, no energy gain, loads exact; T-VD-1 static loads exact; T-VD-2 heave 1.9875 Hz / pitch 2.7473 Hz (0.000 %); T-NUM-10 roll 2.9524 vs 2.9525 Hz; T-VD-7 drift 4.9e-7; T-SIGN-3 signs right.
- Tyre/drivetrain: peak at target slip; analytic slope vs finite difference 5.7e-9; force never above μF_N (max ratio 1.000000); T-SIGN-1/2 signs right; engine peak 181.0 hp; limiter max 7514 rpm; upshift 0.06 s then engages; T-NUM-12 brake stop at 0.0667 s, no chatter.
- Numerics: T-NUM-2 braking 40→10 m/s distance error 0.016 % at 1/960 s; T-NUM-4 0 hash mismatches (repeat, save/restore at tick 2000, 120 Hz × 8 vs 240 Hz × 4); T-NUM-6 residual 0.076 % of throughput at 1/960 s, halves with dt; T-NUM-8 144 runs (dt × 12 speeds × 4 events) no NaN, pivot guard 0, no chatter (alternating-increment check; the spectral >200 Hz criterion is not implemented); T-NUM-9 parked 60 s drift 0.000 mm, 10 % grade creep 0.000 mm/60 s, release accel −0.936 vs −0.939 m/s² (−0.28 %), launch no chatter.
- T-PERF-1: 29 µs per substep (Debug), ≈ 2.8 % of one core in real time; budget 250 µs.

**Not tested:** T-NUM-2 kerb strikes (no road profile in stage 1); T-NUM-8 spectral chatter criterion; driving with a pad or wheel in the windowed game (selftest is headless); Release-build timing.

## 2026-12-15: Godot input layer
Environment: Godot 4.8.stable.steam.6b1d9928d, Windows 11, no joypads connected.

| Test | Command | Result |
|---|---|---|
| Headless import | `godot --headless --path . --import` | PASS (exit 0, no errors or warnings) |
| Input layer self-test (56 checks: calibration maths, config load/validation, keyboard steering slew, throttle/brake, gear-press edge, profile switching) | `godot --headless --path . --script res://tests/godot/test_input_layer.gd` | PASS (56/56). Exit code 1 on any failure; a script error also counts as a failure |
| Debug scene, headless | `godot --headless --path . --fixed-fps 60 --quit-after 130 res://godot/scenes/input_debug.tscn` | PASS (runs, prints controls once per second) |
| Debug scene, windowed | same, with `--write-movie` | PASS (layout checked from recorded frames) |

**Not tested (needs hardware):** gamepad sticks/triggers/buttons on a real pad; every axis/button number and range in the `wheel` profile (PLACEHOLDER); wheel paddles.

## C++ physics
No tests yet. No toolchain installed (see CURRENT_STATUS).


## Modification system, MB stages 1–2 and PM §7.2 (ADR-034, 2026-12-21)
`dotnet test tests/Mx5.Sim.Tests`: **169 / 174 pass.** The 5 failures are the known baseline: TNum11, TStr7, TNum9 ×2, CT-2. CT-2 still fails because PM §7.7 drag was stopped by the Phase 2 brief. Godot `--build-solutions` OK; `-- --selftest` SELFTEST PASSED (0 failures).

New tests (all pass, all print what they measure):
- **T-MOD-MASS-1…4** (`ModificationTests`): composed M is exact; r_cg is within 1e-12; I_cg matches a hand parallel-axis tensor to 1e-9 relative. Moving an item: Δ front fraction = Δm·Δx/(M·L) (−7.544e-3 both), I_zz matches the hand value, and static corner loads match M g b/(2L). Cross weight matches the hand value to 1e-12. Refusals for M ≤ 0, CG outside the wheelbase/track, non-PD inertia, and triangle inequality.
- **T-MOD-STOCK-1/2/3:** the stock build equals `CarSpec.LoadDefault()` bitwise (214 leaves, doubles compared as bit patterns). 1,000 random builds (seed 20261220; 964 applied, 36 refused), then stock: 0 leaves differ, same setup id, same 20 s drive hash. Add-then-remove of every offered component gives the build bitwise.
- **T-MIG-1/2:** 49 ADR-033 option/preset setup ids unchanged; the only change is `road_nd2_club roof=rf` (now a mass item). The fixture presets, migrated builds and saved-setup round trips give the same `CarSpec` bitwise.
- **T-MOD-GATE-1:** with only `mass_composition_v1`, the spool is listed but not offered, and `Check` gives "needs the diff_types_v1 model (not built yet)". With the flag it is offered. The camber setup is refused without `camber_v1`.
- **T-MOD-CAT-1/2** (`CatalogueTests`): 44 components load. Fits are applied and driven 10 s on asphalt and `grass_wet` (KL-051): every fit stable, only the declared `affects` change, and removal restores the base bitwise. Gated fits are refused with the reason. 16 direction checks pass.
- **T-MOD-TYRE-1/2** (`PhysicsExtensionTests`, PM §7.2):
  - TyreRear = copy of Tyre gives the same drive hash.
  - A rear-only tw200 gives rear PeakMu and F_y(α) equal to the tw200 targets, with the front unchanged. tw200 all round lowers the peak a_y (0.882 → 0.822 g). Rear-only: no direction asserted (KL-053).
  - Per-axle load sensitivity is used. Coasting Ω_R/Ω_F = R_e,F/R_e,R (0.97090 vs 0.97087), and the engine speed at reset uses the rear R_e.
  - Energy residual 0.156 % with different front/rear I_w and R_e.
- Adapted: T-GAR-3 maps `mass_composition` and the effective rear tyre (`TyreRear ?? Tyre`); all T-GAR pass.

## Touge (2026-12-29, ADR-130)
- `TougeTests`: 5 of 5. Two computer drivers finish both roads without a rescue and stop before the road ends; at most 1.2 m past the edge, in a test without guard rails.
- `Race`, `OpenRoad` and `Field` tests: 346 of 346. The other xUnit tests were not run again for this change.
- `--selftest --part=touge`: 33 checks pass, with a whole battle of two runs. Parts `drive`, `race`, `drift`, `debug` and `stages1` to `stages3` pass.
- `--budget`: `tg_rokko_up` OK, 0.51 M triangles, 720 draws, 213 MB; `tg_rokko_down` OK, 0.50 M triangles, 751 draws, 211 MB (320x180 window).
- Not checked: a person driving it, a controller, a real graphics card.

## Force feedback (ADR-180), 2027-01-01
Cloud container, no wheel. `dotnet test`: 1195 passed, 2 failed (TNum9_SlowFullLock and TNum11, the known KL-020 and KL-022). `--selftest`: 0 failures. Settings page looked at in a picture.
- Steps in the force, slalom at 25 m/s: 10.4 times smaller at 30 fps, 4.4 at 60, 4.6 at 90.
- Peak estimate against a steering ramp, all 37 ready-made builds: ratio 0.54 (single-seater, downforce) to 1.29 (Mini), most about 0.9.
- Simulated wheel let go at 20 degrees: centres at 12, 25 and 40 m/s (strength 0.8 and 1.5) and 50 m/s (0.8). With the wrong sign, or the right sign without drag, it runs to the stop.

## Heat in the ground (2027-01-01, ADR-230)
- `RoadHeatTests`: 7 of 7. British Grand Prix day 2026: 43 to 46 °C worked out, 37.5 to 43.8 °C measured (RR-323). Mild noon 37 °C in the sun, 19 °C in the shade; hot noon 49 °C; night 16 °C; ten minutes of rain 37 to 27 °C.
- Two minutes of bends on slicks: tread 48 °C on a cool night, 63 °C at a mild noon, 70 °C at a hot noon; pressure 27.9, 29.1 and 29.7 psi; grip by temperature 0.98, 1.00 and 1.00. Rain tyres at a hot noon wear 15 % faster than at a mild one.
- All xUnit tests: 1187 of 1189; the two that fail are the known ones (KL-020, KL-022).
- `--selftest` parts `drift` (with the new checks), `race` and `debug` pass. Brands Hatch: 5,619 trees and buildings for shade, found in 35 ms.
- Not checked: a person driving it, a real graphics card, the cost per frame on the owner's PC.

## Crash physics (ADR-240), 2027-01-01
Cloud container without a graphics card.
- `dotnet test`: 1208 passed, 2 failed (TNum9_SlowFullLock and TNum11, the known KL-020 and KL-022).
- `--selftest`: 0 failures in the main run and in the parts race, touge, drift, docks, replay, ghosts, foot, debug, crash, cinema, builder, street, uk1, stages1, rallycross and garage autotest. Parts uk2, uk3, stages2, stages3 and the other events were left to the checks on GitHub. All but the crash part drive with damage off. Pad menus: 206 checks, 0 failed. After merging 0.3.1 only the part `crash` and the pad menus were run again.
- Part `crash` (new): a wall at 14.8 m/s pushes the front in by 0.54 m, and the nose is drawn within 0.1 m of that. Repair, rolling over, settings and debug buttons work.
- A race of 12 computer cars at Brands Hatch with damage on, 130 s: one light touch (3.9 m/s), dents of 1 cm, nobody slowed.
- Bending a car's 23,000 points: 4 to 7 ms on another thread, 2 to 3 ms on the game's own, once or twice per crash (software drawing).
- `--budget=3 --race`, `uk_brands_hatch`: OK, 1.27 M triangles, 1099 draws, 260 MB (320x180 window), with undamaged cars.
- Not checked: a person driving it, a real graphics card, many damaged cars at once.

## Daytona grid, kerbs and surroundings (ADR-343), 2027-01-02
Cloud container without a graphics card.
- xUnit, filter `FastLap|CarRange|Race`: 134 of 134 passed, among them the new `TheKartGridIsTightAndNobodyTouches` (14 karts).
- `--selftest --part=karts`: 0 failures.
- `--budget`, `kt_daytona_mk`: 0.67 M triangles, 678 draws, 60 MB at 320x180. Before this change: 0.87 M, 760 draws, 60 MB.
- Not checked: a person driving it, a real graphics card, the frame rate on the owner's PC.

## Daytona ground and bushes (ADR-344), 2027-01-02
- `--selftest --part=karts`: 0 failures.
- `--budget`, `kt_daytona_mk`: 0.67 M triangles, 680 draws, 60 MB; with `--race`: 0.72 M, 631 draws, 67 MB (320x180).
- Not checked: a real graphics card, the frame rate on the owner's PC.
