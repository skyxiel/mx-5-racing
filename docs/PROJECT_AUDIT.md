# Technical audit (Stage 1 of the realism directive)

Date: 2027-01-02. Audited: version 0.3.3 (`344919e`, the same content as `unfinished2` at `67b32cc`). No game code was changed.
What to do about it: [DEVELOPMENT_ROADMAP](DEVELOPMENT_ROADMAP.md). Who does it: [AI_MODEL_ALLOCATION](AI_MODEL_ALLOCATION.md). Decision record: ADR-290.

**How it was audited.** The code in `sim/` and `godot/` was read, the full physics test suite was run, and a small separate program drove the cars to check claims that no test covers. Statements marked *(measured)* come from those runs. Statements about the real car carry a register id (RR) or are marked as not known.

## 1. Summary

1. **The physics architecture is suitable and should stay.** The cars run on the project's own physics library (fixed 240 Hz, 8 substeps, so 1920 steps per second). Godot only draws the result. No arcade shortcuts were found in the core: no grip multiplier for the player, no speed-based steering help on a wheel, and computer drivers use the same car model.
2. **The biggest physical gap is at the wheel.** A wheel has no weight of its own, the tyre has no springiness, and the road touches it at one point. Kerbs, bumps and wheel hop therefore cannot be right (KL-057). Circuit kerbs are also only drawn: they are flat and grip like tarmac.
3. **Camber does nothing to grip** *(measured: −6° on every wheel gives the same cornering to four decimals)*. Roll centres, anti-dive and bump steer are absent too. So several set-up changes a real MX-5 driver relies on have no effect.
4. **Heat is only modelled in the tyres.** Brakes never fade, the clutch and engine never overheat in normal driving, and air temperature does not change power or drag.
5. **Much of the car's data is estimated.** Of the Cup car's 234 parameters, 72 are verified, 24 published but incomplete, 34 estimated, 75 assumed and 29 unknown. The weakest areas are tyre data, suspension hard points, brake hardware and aerodynamics.
6. **The overall figures are believable but not proof.** The road MX-5 matches its published cornering and braking, because the tyre was fitted to those two figures. Acceleration was not fitted and comes out close (section 5).
7. **The karts need their track fixed first.** The built circuit is 1158 m and the venue states 1360 m. Kart grip was raised towards a real lap record on that shorter track, so that grip should not be trusted until the length is settled.
8. **Nobody has driven most of the recent physics** (force feedback, driving feel, karts, crash, track heat). Measurements cannot replace that.

Ratings used below: **Good** (right form, works), **Partial** (right form, important parts missing), **Weak** (a stand-in), **Missing**.

## 2. Is the physics architecture suitable? (directive section 13)

| Question | Finding |
|---|---|
| Who computes the car? | `sim/Model/Vehicle.cs` and its modules, in C# without Godot. Jolt is not used for the car. |
| Timestep | Fixed 1/240 s with 8 substeps (rivals 4). Independent of the frame rate; drawn positions are interpolated. |
| Integration | Semi-implicit Euler for the body, quaternion orientation. Wheel speeds, engine and clutch are solved together, linearly implicit, with true stick and slip. This is the right choice for stiff wheels and is covered by convergence tests. |
| Determinism | Same inputs give the same result bit for bit within a build. Optional modules (fuel, damage, tyre condition, surfaces) are bit-identical when off. |
| Tyre contact | One point per wheel against a smooth road spline or height field, force along the ground normal. This is the weakest part. |
| Cost *(measured)* | One Cup car with tyre heat: about 55 µs per tick at 8 substeps and 95 µs at 16. A tick lasts 4167 µs. The player's car has room for a much richer model; a 20-car grid has room for a simpler one. Measured on a cloud machine under load, not on the owner's PC. |
| Tests | 1886 physics tests: 1884 pass, 2 fail. Both failures are old and documented (see section 6). |

**Verdict:** keep it and extend it. Nothing found justifies replacing the physics engine, and Godot 4.8 stays. The one structural weakness is that `Vehicle.cs` holds over 1100 lines in which suspension, steering, brakes, tyres and powertrain all meet. Two threads cannot work on it at once. The roadmap therefore starts by dividing it, with identical results (done 2027-01-02, ADR-322; line numbers of `Vehicle.cs` in this audit are from before).

## 3. Which MX-5 is it? (directive section 5)

| | Main car | Second car |
|---|---|---|
| Car | 2026 Global MX-5 Cup (ND generation) | Road ND2 MX-5 Club, 6-speed manual, US market |
| Engine | SKYACTIV-G 2.0, 181 hp at 7000 rpm, 205 N·m at 4000 rpm, 7500 rpm limit | the same |
| Gearbox | SADEV 6-speed sequential, 3.455 final drive | 6-speed manual, 2.866 final drive |
| Weight | 2475 lb (1123 kg) minimum with driver | 2339 lb (1061 kg) kerb, 1138 kg with driver |
| Tyres | Michelin 20/61-17 slick, compound H | 205/45 R17 summer tyre |
| Suspension | Penske dampers, 500/300 lbf/in springs, Flis front bar | standard springs and bars, rates assumed |
| Data | `config/vehicle/mx5_cup_2026.json` | `config/vehicle/validation/nd2_road_club_6mt.json` |

**Recommendation:** keep the Cup car as the reference for racing, and use the road ND2 to check the physics, because only the road car has independent published test figures.

## 4. System by system

Each table answers the seven questions of directive section 2. "Core change" means a change inside `sim/`.

### 4.1 Vehicle physics and chassis: Good
| | |
|---|---|
| Exists | Rigid body with six degrees of freedom, four corners, gravity, slopes and crests. |
| How it works | Forces at each contact are summed at the centre of gravity. Checked against hand calculations for crests, dips, banking and a 15 % slope, all within 0.15 %. |
| Realistic? | Yes for a stiff car on a smooth road. |
| Approximations | The body is perfectly stiff. Wheels have spin but no mass. The reaction of spinning up wheels on pitch is left out (2 to 3 %). No gyroscopic effects. |
| Missing | Unsprung mass; chassis twist (matters for karts, little for an MX-5). |
| Improve | Unsprung mass and tyre spring per corner (specification already written: PHYSICS_MODEL §7.16). |
| Core change | Yes. |

### 4.2 Weight distribution and centre of gravity: Good
| | |
|---|---|
| Exists | Mass, centre of gravity and inertia are composed from parts, driver, ballast and fuel (`MassComposer`). |
| How it works | Load transfer follows from the forces and geometry. It is not a separate formula. |
| Realistic? | Yes. 52 % front is published for the road car (RR register). |
| Approximations | Centre of gravity 0.45 m high is ESTIMATED; yaw, pitch and roll inertia are ESTIMATED; the Cup's front share is ASSUMED. |
| Missing | Fuel changes the mass but not the balance or inertia as it burns. |
| Improve | Put the tank at its place behind the seats and recompose as it empties. |
| Core change | Small. |

### 4.3 Suspension: Partial
| | |
|---|---|
| Exists | Springs, motion ratios, anti-roll bars, bump stops, and dampers with separate slow and fast rates for bump and rebound. |
| How it works | Wheel rate is spring rate times motion ratio squared. *(Measured)* Cup: 39.3/42.6 kN/m at the wheel, 1.85/2.00 Hz. Road: 0.95/0.94 Hz, 4.0° roll at 0.5 g. |
| Realistic? | The vertical springs and dampers are. The way cornering load is shared between axles is not complete, because roll centres are in effect at ground level. |
| Approximations | Bump stop gap of 50 mm and its rate are ASSUMED. Road springs are ASSUMED and may be too soft: another second-hand source gives 27/14 N/mm against 23.5/11.8 in the game. The road car may droop about 275 mm, far more than a real one. |
| Missing | Unsprung mass, roll centres, anti-dive and anti-squat, camber gain, bump steer, droop limit, friction. Mazda's hard points are not public. |
| Improve | Per axle, a table of camber, toe, track and roll-centre height against wheel travel, from estimated ND geometry with a stated range. Later data can replace it. |
| Core change | Yes. |

### 4.4 Tyres: Partial
| | |
|---|---|
| Exists | MX5-T1, a simplified Magic Formula: combined braking and cornering, load sensitivity, slip build-up over distance, self-aligning torque, rolling resistance. Separately: two temperatures, pressure, wear in three bands, wet grip, aquaplaning. |
| How it works | Grip comes from slip and load. Temperature, pressure, wear and surface then scale peak grip, stiffness and peak slip. |
| Realistic? | The form is sound and established. The numbers are not measured tyre data. |
| Approximations | Peak grip was fitted to one skidpad figure and one braking distance (road), then scaled for the slick. Peak slip angle, sliding grip and stiffness are ASSUMED. Nearly all heat and wear values are ASSUMED. |
| Missing | Camber (passed to the tyre as 0, `Vehicle.cs:372`); vertical stiffness; temperature across the tread; effect of temperature on stiffness; dirt picked up off track; flat spots; graining; overturning moment. |
| Improve | Camber first, then inner, middle and outer temperatures, which make camber and pressure set-up meaningful. Use published ranges and test the sensitivity. |
| Core change | Yes. |

### 4.5 Engine: Partial
| | |
|---|---|
| Exists | Full-throttle torque table, engine braking line, inertia, throttle lag, idle control, limiter, stalling, fuel use. |
| How it works | Torque is a straight blend between closed and full throttle (`EngineModel.cs`). |
| Realistic? | At full throttle yes: peak torque and power are published and verified. At part throttle no: a real engine gives most of its torque early in the throttle's travel at low rpm. |
| Approximations | The curve below 4000 rpm, inertia, engine braking and throttle response are ASSUMED. |
| Missing | Air temperature, pressure and humidity; coolant and oil temperature; realistic part throttle; turbo lag. |
| Improve | Correct torque for air density with the published SAE formula, a throttle map by rpm, and a coolant and oil heat balance. |
| Core change | Yes, separate file. |

### 4.6 Gearbox, clutch and driveline: Partial
| | |
|---|---|
| Exists | Ratios from tooth counts (Cup) and published ratios (road), a clutch that really slips, automatic clutch as an aid, ignition cut and throttle blip on shifts. |
| How it works | The clutch is a friction link solved together with the engine and wheels. |
| Realistic? | Good for the sequential Cup car. **Not for the road car**, which shifts with the same up and down request and always blips by itself. |
| Approximations | Clutch capacity 307 N·m and shift times are ASSUMED. Efficiency is a constant 92 %. |
| Missing | H-pattern shifting, missed shifts, rev matching by the driver, clutch heat and wear (a race start puts up to 378 kJ into a clutch that never notices, KL-048), springiness in the driveshafts. |
| Improve | Real manual with gate, clutch and synchroniser limits, with the present behaviour kept as an aid. Clutch heat balance. |
| Core change | Yes. |

### 4.7 Differential: Good form, unknown data
| | |
|---|---|
| Exists | Friction limited-slip with preload and separate locking on power and lift-off, open, spool and four-wheel drive. |
| How it works | The locking torque is a friction link between the two shafts, so it locks and slips properly. |
| Realistic? | Yes in form. |
| Approximations | Preload 50 N·m and locking 0.333 are ASSUMED. The Cup's real unit is sealed and its figures are not public. |
| Missing | Heat in the unit. Low importance. |
| Improve | Show how sensitive lap time and balance are to the two numbers. No model change needed. |
| Core change | No. |

### 4.8 Steering and force feedback: Partial
| | |
|---|---|
| Exists | Fixed ratio 15.5, lock, toe, caster trail and scrub. Force feedback comes from the tyres' aligning torque. |
| How it works | The torque at the steering axis is carried through the ratio to the rim, then scaled for the wheel. |
| Realistic? | The source of the force is right. What lies between tyre and hands is not modelled. |
| Approximations | Ackermann is 0 (ASSUMED), though published lock angles of 37.7° and 32.1° (RR-072) suggest about half Ackermann at full lock. A speed-dependent drag replaces real friction. |
| Missing | Power steering, column and rack friction, flexibility, weight jacking, camber from caster. |
| Improve | Ackermann and caster camber are already coded and need values and wiring. Then a small rack model with friction and assist. |
| Core change | Yes. |
| Warning | The reworked force feedback (ADR-180) has not yet been felt on a real wheel. That comes before any new steering model. |

### 4.9 Brakes: Weak
| | |
|---|---|
| Exists | Brake torque by pedal, electronic front-rear balance, ABS on road cars, handbrake. |
| How it works | Torque is pedal times a maximum (2000 front, 1200 rear N·m per wheel). ABS holds slip just below the peak. |
| Realistic? | Stopping distances are (34.14 m from 60 mph, published 34.1 m, but the tyre was fitted to that). Behaviour over a race is not. |
| Approximations | Torques are ESTIMATED; ABS and balance are idealised, without the pulsing of a real unit. |
| Missing | Disc temperature, fade, pad and disc wear, pedal feel and pressure, cooling, air temperature. Sizes of the Cup's Brembo parts are not public. |
| Improve | Heat balance per disc with pad friction by temperature (specification: PHYSICS_MODEL §7.15), then pressure, balance and wear. |
| Core change | Yes, own module. |

### 4.10 Aerodynamics: Weak
| | |
|---|---|
| Exists | Drag, lift where a part gives it, slipstream for cars behind. |
| How it works | Drag area 0.7 m² times speed squared, along the car (`Vehicle.cs:607`). |
| Realistic? | Top speed is plausible: 143.4 mph alone *(measured)* against about 146 mph seen in a draft at Daytona (RR-064). |
| Approximations | Drag area ASSUMED. Lift is set to 0 because no source was found, not because the car has none. |
| Missing | Wind, side force, yaw moment, air density by weather, loss of front grip behind another car, ride height effects. |
| Improve | Wind and air density are exact physics and need no car data. Lift and side force need estimates with a range. |
| Core change | Small, own module. |

### 4.11 Collision: Partial
| | |
|---|---|
| Exists | Crumpling in twelve pieces, bent wheels, leaking radiator, rolling over, contact between cars, barriers and tyre walls, repairs. |
| How it works | Crush depth from impact energy and stiffness; damage changes toe, grip, drag, cooling and power. |
| Realistic? | Plausible in direction. |
| Approximations | Stiffness and damage effects are mostly ASSUMED. Barriers are rigid. |
| Missing | Separate damage to suspension arms, steering and brakes; wheels coming off; barriers that give way. |
| Improve | After the suspension geometry exists, so that damage can bend something real. |
| Core change | Yes, in `sim/Crash`. |

### 4.12 Track geometry: Partial
| | |
|---|---|
| Exists | About 40 roads and circuits from data files: centre line, height, widths, banking, surface. A builder for the player's own tracks. |
| How it works | Smooth curves through points, so height and slope have no steps. One loader for every track. |
| Realistic? | Layouts follow real maps. Details do not. |
| Approximations | *(Measured in the files)* **Banking is zero on every circuit**; only Vale has any. Each circuit has one constant width. Heights come from smoothed terrain data. |
| Missing | Camber and banking of corners, real widths, kerb shapes, surface bumps. |
| Improve | Open 1 m laser height data exists for England and the game's network list allows it. It gives banking, cross-slope and better heights. |
| Core change | No, the format already carries banking. Kerbs need a new layer. |

### 4.13 Track surfaces: Partial
| | |
|---|---|
| Exists | Asphalt, concrete, gravel, dirt, mud, dry and wet grass, with worn trails. Smooth transitions. |
| How it works | Each surface scales grip, stiffness, peak slip and rolling resistance, and may add roughness. |
| Realistic? | Good off road (sourced from terramechanics texts). Poor on circuits. |
| Approximations | Asphalt is perfectly smooth. Concrete equals asphalt. |
| Missing | Kerbs (drawn flat, grip like tarmac, only a sound), painted lines, old and new asphalt, dust, rubber on the line, marbles, bumps. |
| Improve | Kerb profiles and asphalt roughness in the same road layer, added after the tyre has a spring. |
| Core change | Yes, in `sim/Road` and `sim/Surface`. |

### 4.14 Environment: Good base
| | |
|---|---|
| Exists | Changing weather, wet and drying road, puddles, road temperature by sun, shade, cloud and rain, day and night. |
| How it works | Heat balance of the road surface; wetness by rain and drying. |
| Realistic? | The road heat balance is physical. |
| Approximations | The dry line appears whether or not cars drive on it. |
| Missing | Wind, humidity, air pressure and density; effect of air on engine, brakes and drag; rubber, dust and water moved by cars. |
| Improve | One `Atmosphere` that every system reads, then a grid over the track that cars change. |
| Core change | Yes, own modules. |

### 4.15 Input: Good
| | |
|---|---|
| Exists | Wheel, controller and keyboard, calibration, rebinding, vibration. |
| How it works | Wheels are passed on directly; controller steering is limited by speed and smoothed. |
| Realistic? | Right for a wheel. The controller aid is an honest aid. |
| Approximations | Pedals are straight lines unless the player sets a curve. |
| Missing | H-pattern gate input; feel checked on more than one wheel type. |
| Improve | Together with the manual gearbox. |
| Core change | No. |

### 4.16 Camera: Good
| | |
|---|---|
| Exists | Cockpit, bonnet, chase, replay, drone and photo views. |
| How it works | Follows the interpolated car state. |
| Realistic? | Adequate. |
| Approximations | Head movement is mild and simple. |
| Missing | Field of view worked out from screen size and distance; adjustable seat; mirrors that show cars. |
| Improve | A field-of-view calculator first, because it affects how fast and how wide everything feels. |
| Core change | No. |

### 4.17 Audio: Good
| | |
|---|---|
| Exists | Engine, tyres, wind, rain, kerbs, impacts and turbo, all synthesised. |
| How it works | Driven by rpm, load, slip and speed from the physics. |
| Realistic? | Plausible; not compared with recordings. |
| Approximations | No real samples. |
| Missing | Gearbox whine by load, brake sounds, clutch slip, suspension knocks, limiter detail. |
| Improve | Feed it the new physical signals once they exist. |
| Core change | No. |

### 4.18 Setup and modification system: Good structure, limited effect
| | |
|---|---|
| Exists | Parts, upgrades and settings as data files, composed into a car. |
| How it works | A part changes real parameters (spring rate, mass, torque curve), not a performance score. |
| Realistic? | Yes where the physics uses the parameter. |
| Approximations | Most step sizes are ASSUMED (RR-309). |
| Missing | Camber effect, single gears, caster, brake pads and cooling, intake and exhaust flow, turbo lag. The sourced research in `research/modifications/` is not read by the game. |
| Improve | Mostly by adding the physics first; then connect the researched parts. |
| Core change | No, follows from the others. |

### 4.19 Computer drivers: Good
| | |
|---|---|
| Exists | A driver with pedals and wheel in the same car model. Sliders, skill numbers, adaptive pace. |
| How it works | Racing line from curvature, speed plan from grip, closed-loop driving. |
| Realistic? | No hidden grip was found. |
| Approximations | Rivals' tyres stay at their best temperature, and they use 4 substeps. |
| Missing | Mistakes, weather planning, frequent overtaking (KL-103). |
| Improve | After the physics stages, because every physics change shifts their limits. Re-measure with `tools/race_bench` at the end of each stage. |
| Core change | No, `sim/Race`. |

### 4.20 Race systems: Partial
| | |
|---|---|
| Exists | Grid start with lights, laps, flags, penalties, pit stops, fuel, tyre choice, championships, careers and events. |
| How it works | `RaceField` has four phases: lights, racing, finished, red flag. |
| Realistic? | For a sprint race, yes. |
| Approximations | Yellow flags are shown but not enforced. |
| Missing | Practice, qualifying, formation lap, rolling start, safety car, driver changes. Kart sessions by time. |
| Improve | A session manager around `RaceField`. |
| Core change | No, `sim/Race`. |

### 4.21 Saving and loading: Good
| | |
|---|---|
| Exists | Settings, garage, careers, laps, ghosts and results as files in the player's folder, written safely. |
| How it works | Each system owns a JSON file; a store writes a temporary file first. |
| Realistic? | Not applicable. |
| Approximations | None that matter. |
| Missing | Saved replays (the last five minutes are kept in memory only); a physics version on lap records. |
| Improve | **Mark records and ghosts with a physics version before Stage 2**, or old laps will be compared with a different car. |
| Core change | No. |

### 4.22 Telemetry and instruments: Weak
| | |
|---|---|
| Exists | A file writer for tests, a force feedback graph, pedal traces, tyre panel, speed, rpm and gear. |
| How it works | `sim/Headless/TelemetryWriter.cs` is used outside the game only. |
| Realistic? | The channels come straight from the physics. |
| Approximations | The cockpit's fuel bar always shows full. |
| Missing | Recording in the game, graphs, lap comparison, coolant and oil gauges, warning lamps. |
| Improve | A recorder and a lap comparison. Work on a paused branch can be reused. |
| Core change | No. |

### 4.23 Karts: Partial
| | |
|---|---|
| Exists | Sodi SR5 and DMAX on Daytona Milton Keynes. |
| How it works | The car model with a solid rear axle, steering that lifts the inner rear wheel, a centrifugal clutch, rear brakes only and stiff springs standing in for the frame. |
| Realistic? | It has the key behaviour: *(measured)* the inner rear wheel unloads fully in a tight turn, which a kart needs to turn at all. |
| Approximations | Grip is an estimate raised towards the lap record: 1.24 to 1.45 (SR5) and 1.66 to 1.85 (DMAX). Engine curves are published at two points only. |
| Missing | Frame twist, seat and driver movement, engine and clutch heat, chain. |
| New facts | The venue now states 10 hp for the SR5 (the game uses 9). It says engine work and softer Heidenau tyres made the fleet 2 to 3 seconds a lap faster (article of 15 February 2024). Both belong in the register. |
| Core change | Yes, one extra degree of freedom for the frame. |

### 4.24 Daytona Milton Keynes circuit: Partial
| | |
|---|---|
| Exists | One layout from OpenStreetMap, 1158 m, with simple surroundings. |
| Realistic? | The outline is. The venue states **1360 m, 11 corners and an uphill straight**, which the build does not match. |
| Approximations | Width 7.5 m, start line, heights, buildings and tyre walls. No banking, flat kerbs. |
| Missing | The correct length, pit lane, real kerbs, kart session format, the separate 400 m junior circuit. |
| Why it matters | The SR5 record of 71.6 s (RR-333) is an average of 58 km/h over 1158 m but 68 km/h over 1360 m. Kart pace cannot be judged until this is settled. |

## 5. Validation snapshot

The living table is [VALIDATION_RESULTS](VALIDATION_RESULTS.md). In short, for the road ND2 on dry flat asphalt:

| Check | Published | Game | Fitted to it? |
|---|---|---|---|
| Cornering, 200 ft circle | 0.95 g | 0.951 g | Yes, so it proves nothing |
| 60 to 0 mph | 34.1 m | 34.14 m | Yes, so it proves nothing |
| 0 to 60 mph | 5.4 to 5.9 s | 5.94 s | No. Slightly slow |
| Quarter mile | 14.2 to 14.5 s | 14.31 s | No. Inside |
| Quarter mile speed | 94.1 to 97.0 mph | 96.3 mph | No. Inside |

There is no independent check yet for handling in transitions, lap time, tyre temperature or kerb behaviour.

## 6. Known test failures

- `TNum9_SlowFullLock` (KL-022): at crawling speed on full lock the car turns about 12 % too little. Zero Ackermann is a likely cause.
- `TNum11_WheelAndLaggedSlipStepResponse` (KL-020): damping of the wheel and tyre is about 10 % high at the normal timestep.

Both belong to the first physics package.

## 7. What is missing, in order of effect on driving

| # | Missing system | Why it matters | Data available? |
|---|---|---|---|
| 1 | Wheel mass and tyre springiness | Kerbs, bumps, grip on rough roads | Physics known; stiffness must be estimated |
| 2 | Real kerbs and road roughness | Every circuit lap | Shapes estimated; heights measurable |
| 3 | Camber and suspension movement | Balance, set-up, tyre wear | Estimates with a range |
| 4 | Brake heat and fade | Every race longer than a few laps | Heat balance known; pads estimated |
| 5 | Banking and true widths of circuits | Corner speeds and lines | Laser height data is open |
| 6 | Steering friction, assist and Ackermann | Feel in the hands | Partly published |
| 7 | Manual gearbox and clutch heat | The road car's character | Ratios published; the rest estimated |
| 8 | Air density, temperature and wind | Power, drag, stability | Exact physics |
| 9 | Engine temperatures and part throttle | Long races, throttle control | Estimates |
| 10 | Track that changes as cars drive on it | Races in rain, grip evolution | Estimates |
| 11 | Telemetry and lap comparison | Learning, and checking all of the above | Not needed |
| 12 | Practice, qualifying, rolling start | Race weekends | Rules are public |
| 13 | Kart frame twist | How a kart really corners | Estimates |

## 8. Problems in the project itself

- `MASTER_ROADMAP.md` described the abandoned first plan ("Phase 1 not started, C++"). It now points to the new roadmap.
- The physics rules blocked wheel mass and camber until measured data appeared (KL-057, KL-058). That data is not public. ADR-290 proposes building them with labelled estimates and a stated range.
- Four paused branches hold finished pieces that are ageing (about 55 commits behind). The roadmap says which to reuse.
- Lap records, ghosts and the kart lap checks will all change with the physics.

## 9. What this audit did not cover

The game was not opened on the owner's PC, and nobody drove it for this audit. Frame rate, feel on the real wheel, sound and appearance are not judged. Published figures were taken from the project's own register and not read again, except the Daytona pages, read on 2027-01-02.
