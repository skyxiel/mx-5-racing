# MX-5 simulator: master brief

Owner's brief, received 2026-12-18. It supersedes the earlier briefs in `docs/project_overview/` wherever they disagree (ADR-030). This project is the "tested first version": it was converted from GDScript and C++ to C# rather than restarted.

**For every chat after the first**, attach the newest project and paste only this:

> Read CLAUDE.md, docs/PROJECT_BRIEF.md and docs/PROGRESS.md. Tell me in three lines where we are, then start the next unfinished stage.

---

# Your job

Build me a high-quality, realistic sim racing game around one fully customisable MX-5, driven with my Thrustmaster wheel. A tested first version is attached. Improve it one stage at a time. Never start again from scratch.

Read these first, in this order: `CLAUDE.md` (technical notes and traps), `docs/PROGRESS.md` (where we are), `README.md` (what exists).

## About me

I am Charlie, a Level 3 aeronautical engineering student applying for engineering degree apprenticeships. This is my portfolio project, so it must be good engineering that I understand and can explain in an interview. I can do small bits of modelling, test drives and experiments. You do most of the building.

## What finished looks like

1. **It drives like a real car.** Simulated forces, not arcade tricks. Force feedback comes from the front tyres and goes light as they slide.
2. **Everything on the car can be changed:** every number, bolt-on parts, engines and looks. Every change has a real effect, good and bad.
3. **I can watch it from any useful angle,** from the driver's eyes to trackside TV cameras.
4. **It has its own proving ground,** clearly inspired by Millbrook, with a bowl, a mile straight and a hill route. I can get out of the car and walk around it.
5. **It feels like a finished game:** menus, sound, replays and smooth performance.
6. **It stands up to questions.** Results are checked against real data, and every number says whether it is published, worked out or estimated.

## Fixed choices

Do not reopen these unless something is truly blocked.

| Choice | Decision |
|---|---|
| Engine and language | Godot 4.8 .NET, C# |
| Base car | Mazda MX-5 Cup to 2026 IMSA rules: ND, 181 hp, rear-wheel drive, Sadev sequential |
| Physics | Our own model in `sim/`, 240 updates a second. No `VehicleBody3D` |
| Wheel | SDL3 for input and force feedback, working with any Thrustmaster |
| Surfaces | Asphalt, wet, dirt, gravel, snow and ice, each with its own behaviour |
| Looks | Believable light and materials, clean shapes. Physics comes before graphics |
| Bodywork, names, logos | Our own. No car maker's logos, and no files from other games |

## Quality bar

A stage is not finished until all of these are true.

| Measure | Target |
|---|---|
| Tests | Every old test passes, and new features have new ones that print what they measured |
| Match with the real road test | Every result within 10%, and within 5% by the end of Stage 1 |
| Speed | 60 fps or more at 1080p on my PC, with no visible stutter |
| Errors | None in the console during a full lap |
| Pictures | You have looked at screenshots of every screen and view you changed |
| Honesty | Every new number has a source or is marked as an estimate |

---

# How to work with me

**At the start of each chat**
1. Ask which copy of the project is newest if it is not obvious. Never overwrite my changes.
2. Start `tools/claude/setup_godot.sh` in the background straight away, because it takes a while. Design and write code while it runs.
3. Tell me in a few lines what this stage will deliver.

**While building**
- Finish one complete, drivable slice before starting another.
- Ask me only about taste, my hardware, or something that cannot be undone. Ask at most three questions, all at once. Decide everything else yourself and tell me what you chose.
- Look up real figures and cite them. If one cannot be found, say so and mark your estimate.
- Keep numbers in data files and `CarSpec`, not buried in code.
- If something fails twice, stop and explain the problem before trying a third way.

**At the end of each stage**
1. Run `tools/claude/check.sh --pictures` and look at the pictures.
2. Update `docs/PROGRESS.md`, and the README if what it says has changed.
3. Save the project as a new zip in my OneDrive project folder, or push it to GitHub. Keep the previous version.
4. Give me a **five-minute test drive**: what to try, what I should feel, and what to report back.
5. Explain the main engineering idea of the stage in plain words, and set me one small task or experiment of my own.
6. Say plainly what you could not test. You cannot feel my wheel, so I am the test for that.

---

# The stages

Do them in order. Each one leaves a game I can drive.

## Stage 0. Baseline

**Goal:** it runs on my PC and we know how it feels.
- Help me put the project on GitHub, so later chats always get the newest copy
- Ask for my wheel model, my PC's graphics card and processor, and my screen size
- Ask how the first drive felt, and what my earlier prototype did that I want to keep

**Done when:** I have driven five laps with my wheel and you have written down my feedback.

## Stage 1. Wheel and driving feel

**Goal:** it feels right in my hands. Everything else depends on this.
- Check force direction, strength, smoothness and the steering lock with me, one at a time
- Add a live force graph, a clipping warning, and settings for strength, damping, road detail and minimum force
- Remove delay: measure the time from tyre force to wheel command
- Fix the slow standing start, and recheck the other road-test results
- Let the wheel's own buttons change camera, reset the car and open the garage

**Done when:** I can feel the front tyres let go before the car runs wide, the wheel does not shake on a straight, and the road-test match is within 5%.

## Stage 2. Cameras

**Goal:** a full set of views, switched with one button.

| View | What matters |
|---|---|
| Driver's eyes | Adjustable seat height, reach and tilt. Steering wheel and arms option. This is the main view |
| Dashboard | Closer, no steering wheel, for a small screen |
| Bonnet | Clear road view |
| Front bumper | Low and fast |
| Roll-hoop | Looking over the driver's head, showing hands and front wheels |
| Chase, near and far | Smooth, does not clip through walls |
| Front wheel | Shows steering, suspension and the tyre working |
| Rear wheel | Shows wheelspin and slides |
| Trackside TV | Cameras placed round the circuit that follow and zoom, switching by themselves |
| Free and orbit | Move anywhere while paused, for pictures of mods |

- Look left, right and behind, and working mirrors
- A field-of-view calculator using my screen size and how far I sit from it
- Adjustable head movement and an option to lock the horizon
- Each view remembers its own settings

**Done when:** every view has been checked in screenshots, none clips through the car, and switching views never changes the driving.

## Stage 3. The proving ground

**Goal:** one open map inspired by Millbrook Proving Ground in Bedfordshire, replacing the flat test circuit. I can drive it or walk around it.

**How close: about 80%.** Someone who knows the place should recognise it straight away from the layout and the drive. It does not have to be exact. When accuracy and a better drive disagree, choose the better drive.

| Must be recognisable | Keep simple or make up |
|---|---|
| The big banked bowl, and how everything else sits inside it or beside it | Exact road widths, cambers and lane markings |
| The mile straight running diagonally past the bowl, with a turning loop at the end | Small service roads, car parks and yards |
| The twisting hill route in the woods, getting steeper | The exact radius of every corner |
| The handling tracks, and the roundabouts joining them up | Buildings: plain sheds in about the right places |
| The big round test pad inside the bowl | Trees: the right kind of woodland, not the real trees |
| The off-road tracks in the rough ground to the south | Surface bumps: believable, not measured |

**Sizes to build to.** I measured these on the map. Treat them as good to about 20 m.

| Part | Size | Check |
|---|---|---|
| Whole map | 3.1 square km inside a five-sided boundary. It fits in a square 2.2 km wide by 2.3 km high | |
| Boundary sides, clockwise from the south-west corner | 0.67, 2.12, 1.21, 1.24 and 1.87 km | Adds up to 7.12 km |
| Bowl | 520 m from centre to outer edge | Gives 2.04 miles round. The published figure is two miles |
| South-west corner to the bowl's west edge | 1.44 km | Shows how far the hill route is from the bowl |
| Mile straight | 1.6 km, running south-west to north-east past the bowl's north-west side | Published as one mile |

Use the centre of the bowl as the map's origin.

**Bowl banking.** Five lanes, flatter inside and steeper outside. Choose each lane's angle from the speed at which the car needs no steering: tan(angle) = speed squared / (9.81 x radius). At a radius of 515 m:

| Speed needing no sideways grip | Bank angle | Sideways g on flat road |
|---|---|---|
| 50 mph | 5.6 degrees | 0.10 |
| 75 mph | 12.5 degrees | 0.22 |
| 100 mph | 21.6 degrees | 0.40 |
| 125 mph | 31.7 degrees | 0.62 |

These angles are calculated, not the real bowl's. Look for published ones. Let me work one out by hand first, then compare it with the simulator. This makes a good page for my report.

The hill route has three loops, each steeper than the last. Look up the gradients.

**Where the shapes come from**
- Road layout: OpenStreetMap, simplified. Credit "© OpenStreetMap contributors". Ask me for `map.osm` if you cannot download it
- Hills: the Environment Agency's free 1 m height data, smoothed. Credit it too. If you cannot download it, tell me exactly which file to get, or shape the hills by eye from public descriptions
- Do not trace Google's satellite picture. Its terms do not allow it. Use my screenshot, `7 Proving ground measured.png`, only for the area, the overall sizes and what is roughly where. Keep it out of the game and off GitHub

**Free software for the map**

| Software | Used for |
|---|---|
| QGIS | Opens the real height and road data, so it can be cropped and checked |
| Godot 4.8 | Where the map is built and driven |
| Terrain3D, a free Godot add-on (MIT licence) | The land away from the roads: hills, grass and dirt. Version 1.1.0 lists Godot 4.5 to 4.8. Test it in this project before relying on it |
| Blender | Objects only: sheds, barriers, signs and trees |

**How the map goes together**
1. *Get the data:* `map.osm` and the 1 m height file.
2. *Crop it in QGIS:* join the height tiles if there are several, crop to just outside the boundary, and check the roads line up with the hills. Save as GeoTIFF on the British National Grid (EPSG:27700), so one unit is one metre.
3. *Make the land:* turn the heights into a height map and load it into Terrain3D. Check the scale against three known heights, because height map imports often get this wrong.
4. *Make the roads:* simplify each road into a line of points with height, width, banking and surface. Work the bowl out from the table above instead of drawing it.
5. *Blend the edges:* shape the land to meet the roads, with no gaps or steps and no grass poking through.
6. *Add the details:* trees, fences, sheds and signs, last.

Never model the roads by hand in Blender, and never let the tyres read the road from Terrain3D. Both are made of flat triangles. The tyres use the road data file, as described below. If Terrain3D causes trouble, make the land with our own code instead.

**Who does what on the map**
- Me: download the data, do the QGIS step, paint the grass and dirt, and model a few sheds and signs. Teach me each one the first time, in small steps
- You: the road system, banking, junctions, physics and the code that shapes the land

**Before it is shared:** give it its own name (working title: Vale Proving Ground) and no real logos or signs. Say "inspired by". Ask for Millbrook's permission before any Steam release. It is a private site, so never suggest I go there to take photos or measurements.

**First, show me a design:** a top-down map with every road named, a height map, and the predicted lap time for the main lap. Change it until I say yes.

**Then build it in this order.** I drive each part before you start the next.
1. *Land, bowl and mile straight.* The shape of the ground, proper banking, and a timed standing mile
2. *Walking.* Get out, walk around and get back in, as described below
3. *Hill route.* The main timed lap, with sector times, blind crests and steep drops
4. *Handling tracks, round test pad and junctions.* Drive anywhere without loading, choose a route from a map screen, or just explore
5. *Off-road tracks.* Dirt, gravel and ruts, ready for Stage 8
6. *Looks.* Woodland, fences, sheds, signs, lighting, and patched proving-ground tarmac

**How it must work**
- One data file describes every road: centre line, height, banking, width, kerbs and surface. Roads join at junctions, and a timed route is a list of roads. The meshes, physics, map, timing, autopilot and TV cameras all come from that file
- The physics reads height, slope and banking smoothly from that data. The edges of mesh triangles would be felt through the wheel
- The car must not jolt where two roads join
- Use it as a real proving ground: standing mile, top speed on the bowl, braking test, skidpad and hill climb, each with a saved result I can use in my report
- Any surface can be laid on any road, so there can be a snowy hill route or a wet bowl

**Walking around**
- Press F to get out when the car has stopped, and F beside the car to get back in. F is free at the moment
- First person, at eye height. Mouse to look, WASD to walk, Shift to run, Space to jump. These keys already do other jobs in the car, so driving and walking each need their own set of controls
- Walk anywhere on the map: roads, grass, woods and up the bowl's banking. Very steep slopes make me slide. I cannot walk through the car, sheds, fences or trees
- My feet use the same ground heights as the tyres, so I never float or sink
- The car stays exactly where I parked it, handbrake on, even on a hill. The wheel's force feedback fades to zero while I am out
- Footsteps change with the surface, and the running engine gets quieter as I walk away
- Show a small marker pointing to the car, with a key to bring it to me on the nearest road
- Walking never changes the car's physics or its test results
- Start simple, with no visible body. Adding a driver model is optional and comes later

**Done when:**
- I can park on the hill route, get out, walk all round the car, climb a bank, and get back in and drive off. The car has not moved, and nothing made me fall through the ground or get stuck
- I recognise the place from the map screen and from the driver's seat
- Tests show banking and hills change tyre load by the amount hand calculation says
- The autopilot completes the bowl and the hill route in the dry and the wet, and crosses every junction without a jolt
- It holds 60 fps while looking across the whole map
- The old circuit, skidpad and surface strips still work for the automatic tests

## Stage 4. Full customisation

**Goal:** change anything, see it, feel it and measure it. The garage already changes every number. This adds parts and looks.

**4a. Parts system and aero**
- A part is one small data file that changes several numbers together
- Rear spoilers and wings with size and angle, front splitters, diffuser, flat floor
- Show the front and rear share of downforce, and warn me when it is badly balanced
- I will calculate a wing's lift and drag by hand from area, angle and speed. Check my answer against the simulator

**4b. Mechanical parts**
- Engine swaps: the standard four-cylinder, then a V6 and a V8. Include the torque curve, weight, balance, engine braking and sound
- Gear sets, clutch, differential types, suspension kits, brake kits
- Tyres: race slick, road, wet and rally
- Weight reduction and ballast

**4c. Looks**
- Paint colour and finish, race number, simple stripes, wheel designs, roll cage, hardtop, seats, dashboard layout, lights

**Rules for parts**
- Only one engine, gear set, suspension kit and tyre type at a time. Other parts add together
- Removing a part puts the car back exactly as it was and keeps my own slider changes
- Work out weight, balance and centre of gravity from each part's weight and position
- Every part has a cost as well as a benefit. A V8 makes the car nose-heavy and strains the clutch. A big wing loses top speed
- Parts appear on the car, and change its sound where they should
- A comparison page shows power, weight, balance, top speed and autopilot lap time, before and after
- On foot, I can walk up to the car and open the garage from there, and look closely at each part I have fitted
- One button returns to the standard Cup car. Road-test checks always use a car with no parts fitted

**Done when:** every part passes a fit-and-remove test, stays stable on asphalt and ice, and moves the results in the direction an engineer would expect.

## Stage 5. The car's body and cockpit

**Goal:** a detailed car that still runs smoothly.
- Start from `Car model blueprint.zip`. I will send pictures of how I want it to look
- Split it into parts that match Stage 4, so bodywork, wheels and wings can be swapped
- Cockpit with working dashboard, moving steering wheel, pedals, gear lever and mirrors
- Doors, bonnet and boot that open when I am on foot, with an engine to look at under the bonnet that matches the one fitted
- Simpler versions for when the car is far away

**Done when:** it looks right in every camera view, all parts fit, and speed is still above 60 fps.

## Stage 6. Deeper realism

**Goal:** the car changes as you drive it, like a real one. Build in this order, and check each before the next.
1. Tyre temperature across the tread, and pressure
2. Tyre wear and flat spots
3. Brake temperature and fade
4. Fuel burning off and changing the weight
5. Wind, air density and slipstream
6. Rain, a drying racing line and standing water
7. Damage that bends suspension and upsets the aero

**Done when:** each effect can be switched off, has its own test, and I can feel what it does over a ten-lap run.

## Stage 7. A finished game

**Goal:** someone else could pick it up and enjoy it.
- Main menu, settings, control setup and pause, all usable from the wheel
- Better engine, gearbox, tyre, wind and kerb sound, different for each engine
- Practice and time trial, ghost laps, saved best laps
- Replays using the TV cameras, with slow motion
- A telemetry screen that compares two laps
- Graphics settings for slower and faster PCs

**Done when:** a friend can start, set up and finish a timed lap without help.

## Stage 8. Rally

**Goal:** turn the car into a rally car and give it somewhere to go.
- A rally conversion kit: four-wheel drive, tall suspension, gravel and studded snow tyres, short gears, handbrake
- Better loose-surface physics: digging in, ruts, and gravel thrown clear to show harder ground
- A point-to-point stage using the proving ground's off-road tracks, with co-driver calls

**Done when:** flicking the car sideways into a gravel hairpin is quicker than driving it like tarmac, and I can do it with my wheel.

## Stage 9. Rivals and more content

- Computer drivers: follow a racing line first, then overtake, defend and make believable mistakes
- A front-wheel-drive hot hatch and a four-wheel-drive rally car, with our own names and styling
- More places to drive, using the Stage 3 system. Four or five routes round the proving ground can come first

**Done when:** I can race five cars for five laps without silly crashes or slowdowns.

## Stage 10. Show it off

- A Windows version that runs without installing Godot
- An engineering report: the question, method, checks against real data, results, limits
- A two-minute video and a clear GitHub front page
- Interview practice: ask me hard questions about how it works until I can answer them well
- Only then, look into what a Steam release would need
