# Changelog

Newest first. Versions follow MAJOR.MINOR.PATCH; everything so far is alpha. Entries for released versions come from their [release notes](https://github.com/skyxiel/mx-5-racing/releases).

## Next version

### New
- **Three older MX-5s:** the NA with its pop-up headlamps, the NB and the NC, open-topped with their own bodies and cockpits. They drive like the ND road car for now; their own physics comes later
- **MX-5 by year:** pick the year the car really changed: NA 1989 or 1994, NB 1998 or 2001, NC 2005, 2009 or 2013, ND 2016, 2019 or 2024, each with its own lamps, nose and wheels. They all drive like the 2019 road car for now
- **Nissan Silvia S13 and S14:** the square S13, the round S14 and the sharper S14 of 1996, each also as a drift car. They drive like the S15 for now
- **Choosing a car in three steps:** the car (such as the Mazda MX-5), then its model (road car or Cup car), then a configuration. Your own saved ones come first, under the model they belong to
- **Change a car where it stands:** "Model and configuration" in the garage car menu. What it was is saved first if it had no name
- **Save the car you are using** right where you choose its configuration

### Better to drive
- **Every wheel moves by itself.** Each one now has its own weight and rides on a tyre that gives, in all cars and for the computer drivers too. Bumps, rough ground and hard landings load the car the way they do in real life, and it leans a little more in corners. Karts follow with their own frame
- **The MX-5's wheels lean the way the real ones do.** They tip in as the suspension is pressed down and as you steer, and a tyre that leans the right way holds a corner better. Worked out from Mazda's own workshop figures, and from estimates where Mazda gives none
- **Less nose-dive:** the MX-5 dips about 40 % less when you brake, as Mazda designed it
- **MX-5 road car on firmer springs:** it leans less and answers the wheel sooner. They were those of the smaller 1.5 engine
- **MX-5 Cup:** corners about 3 % harder and swings round less when you brake hard in a bend
- **Ride height in the garage** now also changes how an MX-5's wheels lean and how far they can hang
- **Ready for real kerbs:** the tyres can feel the shape of a kerb over their whole length. The circuits get shaped kerbs in the next step; until then they are still flat
- **Computer drivers start better.** They no longer change up while their wheels only spin: the Mini and the Caterham get away up to 0.7 s quicker

### Good to know
- Laps driven before this are kept and marked as older physics

## 0.3.3-alpha (not published yet): better driving feel, go-karts, a 3D track builder and smarter rivals

### Better to drive
- **MX-5 Cup over kerbs:** the car now soaks them up instead of being thrown into the air, with the real car's published dampers
- **MX-5 Cup turn-in:** it answers the wheel a little sooner, with the Cup guide's own wheel alignment
- **Porsche 911, Escort and hill climb single-seater:** much calmer over kerbs
- **Road cars:** the tyres let go more gradually, so you can feel the limit coming. Older cars with tall tyres slide at a bigger angle than modern ones
- **Classic Mini:** it no longer spins or falls over by itself in a fast corner; it runs wide, as the real one does

### New
- **Upgrade and tune:** one full-screen menu for parts and settings. The car fills the screen and the camera glides to the part you are changing. In the garage, the side menu and the pause menu. LB / RB goes to the next area
- **More to change on every car:** final drive, differential lock, brake strength, steering speed, toe, extra weight and, where the car has them, spring balance, rake, compression, rebound and wing angle
- **New parts for the road cars:** big brakes, quick steering rack, race clutch, light panels, track day slicks and a first engine tune for four of them
- **Tall rear wings press the car down** and add a little drag. They were only for looks before
- **Go-karts**, under their own heading in the menu: the Sodi SR5 hire kart (9 hp, 50 mph) and the DMAX race kart (23 hp two-stroke, 70 mph), each with its own physics, body, driver and sound
- **Daytona Milton Keynes**, built from the real map, with its tyre walls and the railway beside it. Race up to 15 other karts or drive against the clock. Every other circuit works with the karts too
- **The track builder is in 3D.** You see your track as a model with its land, trees, barriers and buildings while you draw it, before loading in. Right stick turns it, LT / RT zoom, a click on the right stick shows it from above. With a mouse: middle button turns, wheel zooms, V changes the view
- **Bridges:** a road may now cross over itself. Draw it across, then press "Make a bridge"; press again to swap which road is on top. Three looks: concrete, steel, stone arch
- **Bridge circuit**, a fifth track to start from: a figure of eight
- **Sliders for the computer drivers:** aggression, patience and clean racing, on the race page and in the pause menu, where they work at once
- **Match my pace:** the others get quicker or slower during the race to stay level with you, with a low, medium or high challenge
- **Skill numbers:** every driver has one in the race order and the results, and races give you your own

## 0.3.2-alpha (not published yet): crash physics and road heat

### New
- **Cars crumple.** Hit a wall, a tree or another car and the bodywork folds where it was struck, as deep as the speed deserves. Bits fly off and stay on the road for a while
- **Damage changes the driving:** bent wheels pull to one side and grip less, and a broken radiator steams until the engine loses power
- **Cars can roll over** and lie on their roof. Reset puts you back on your wheels
- **Crash damage** (Settings > Gameplay): off, only looks, normal or full
- **Repairs:** tick "Repair the damage" at a pit stop. Restarting repairs everything; a reset during a race only bends the car back far enough to drive
- **Damage display:** a small car from above shows what is bent, only while something is. Rivals get damaged too and come in for repairs
- **The road has a temperature, and your tyres feel it.** Sun heats the tarmac; shade, cloud, rain and night cool it. A hot road warms the tyres, raises their pressure and wears overheated ones faster. On a cold one slicks take longer to grip
- **Shade counts:** the road is cooler behind trees and buildings and in tunnels
- **Warmth of the day:** cool, normal or hot, under Weather and time of day, which also shows how hot the road will be
- **Road and air temperature** on the tyre display
- **Debug menu:** crush, dent, bend, roll and repair the car from "Car and weather"
- **Debug menu:** make the road 20 degrees hotter or colder at once

### Fixed
- Wheels in the air no longer hang far below the car

## 0.3.1-alpha (not published yet): force feedback and updates

### Fixed
- **The steering wheel no longer snaps to one side.** The force most likely pushed away from the centre instead of back to it, and it was often stuck at its limit
- The force came in steps, one per picture. It is now sent evenly, 250 times a second

### New
- **Update button:** the main menu tells you when a newer version is out, and gets it from GitHub through the launcher. Settings > Gameplay turns it off
- **Check direction** (Settings > Force feedback): take your hands off, press it, and the game finds out which way your wheel turns. Do this first, because the new force has not been felt on a real wheel yet. Until then the force is at half strength
- **The force suits each car**, and "Auto strength for this car" sets the most it can use without clipping, after about a minute of hard driving
- Linear mode, a lighter wheel when parked, and "Steadiness at speed"
- Your old force feedback settings are reset once, because they were chosen for the wrong force
- **New icon:** a red MX-5

## 0.2.5-alpha (not published yet): changing weather, ghost cars and leaderboards

### New
- **The weather changes in every race** when you choose one of the "Changing" weathers, however few laps you drive. The first change always comes before half distance
- **Surprise weather:** wet or dry at the start and no forecast, so watch the clouds
- **Weather on the driving display:** how wet the racing line is and when the rain is due or stops. In a race it also tells you when a stop for other tyres would pay off. Settings > HUD & units turns it off
- **Leaderboards** for every timed track, rally stage and hill climb, in the main menu and the pause menu: the best lap of each driver in each car, and the computer's. Type your name there, and change it when someone else drives on the same PC
- **Race any lap on the leaderboard** as a ghost: press it. Before a time trial or stage, "Race against" also offers the best in this car, the fastest of all, the three fastest at once, or the computer
- **Ghosts have a name, a time and the shape of the car that drove the lap**, in gold, silver and bronze when there are three. They fade out when you get close, so they never hide the road
- The end of a lap says who you beat and your place on the leaderboard
- **Hill climb single-seater:** 650 hp in about 450 kg, with open wheels, big wings and a screen on the steering wheel. Find it under GT and hill climb when you choose a car, or under Rally and hill climb
- **Engine sounds of their own** for the Mustang (V8), the 911 (flat six) and the single-seater (racing V8), for rivals too
- **Walk round your garage:** click the left stick (F on the keyboard), or choose it in a car's menu. First or third person, and you can run. Beside a car, A sits inside and X opens its menu
- **Upgrades for the new cars:** engine, gearbox, tyres, springs, body and more in big steps, as the MX-5 and the Seven already had
- **Street racing in the new cars:** Peugeot 205 GTIs in London, Silvias in the Two cities cup, and the Lancer Evo against Evos and Mustangs on the World street tour
- **Special intro shots** for ten standout maps
- **Slowdown record:** if the game stays below 40 fps for 20 seconds, it saves how the graphics card was doing (memory, clock speed, temperature) in a file on your PC, and tells you if the card's memory is full. NVIDIA cards only for the card's own figures. The speed test shows them too
- **Debug menu:** "Change in 15 seconds" brings the next change of weather at once

### Improved
- Barriers, fences and grass edges of the British circuits cost less to draw

### Fixed
- Times driven in the seven new cars were counted as times of the Cup race car

## 0.2.4-alpha (not published yet): seven new cars

### New
- **Seven new cars**, each with its own body, cockpit, driver, weight, engine, gearbox and tyres from published figures: Mini Cooper S, Peugeot 205 GTI, Ford Escort RS1800, Lancer Evolution VI, Nissan Silvia S15, Ford Mustang GT and Porsche 911 GT3 Cup
- **Eighteen ready-made versions**, from standard to street, club racing, rally, rallycross, drift and drag. Find them under Hatchbacks, Coupes, Rally cars and GT cars when you choose a car. Every one can be tuned, painted and kept in your garage
- **Front- and four-wheel drive**, and wings that press the car down harder the faster it goes
- **Three championships** in the circuit racing career: Minis, hot hatches and the GT cup
- **Rivals** in small hatchbacks, street coupes, rally cars or 911s

### Fixed
- The page of a rally season stopped half way and had no start button. Every season can be started again

### Known limits
- The new cars share the old engine sound for now, so the Mustang and the 911 do not sound like themselves yet

## 0.2.3-alpha (not published yet): street racing, a garage, a drone and walking about

### New
- **Opening scene** when the game starts: your own car wakes up in the dark workshop, drives the coast road at Great Orme and comes back into the main menu. Any button skips it
- **An intro for every map** before you drive, with its name and length. Any button skips it, and a restart does not play it again. Brooklands, Brands Hatch, Cadwell Park, London, Monaco, Tokyo, Midnight Docks, the Kobe pass and Great Orme have shots made for them. Settings > Gameplay turns either off, and Settings > Sound has the volume of their music
- **London**, a 3.9 km street circuit on real streets along the river, past the clock tower and through the arch, by day or by night
- **Monaco**, 3.2 km through the streets the Grand Prix uses, with the harbour, yachts and the tunnel by the sea
- **Tokyo's bayside expressway**, an 11 km loop with two harbour tunnels, made for the night
- **Street racing**, a fifth career division with three seasons, mostly at night: London, then London and Monaco, then a tour of all three
- **Midnight Docks**, a drift circuit late at night: 1.2 km through a container dockyard, lit by your headlights and a few lamps. Drift close to the striped boxes inside the bends for half as many points again
- **Touge:** a mountain pass above Kobe in Japan, uphill and downhill, with hairpins, guard rails, concrete walls and the city lights far below. It is dark, so the headlights do the work
- **Battles** on the pass: two runs against one rival, one with each car in front. The time between you at the finish counts and the better total wins. Four rivals, from easy to hard. The pass is also there for drift runs and for driving against the clock
- **Garage:** a hall for up to 12 of your cars, in the main menu. Add any car, pick it up, move and turn it, go round the room, or sit inside. Each car keeps its own parts and colours, and you can drive, tune or paint it from there. Works with a controller, or by dragging with the mouse
- **Upgrades**, from a car's menu in the garage: engine, tyres, suspension, brakes, wings and more in big steps, or the whole car to Street or Track with one press. The car and its figures change as you choose. Everything is free
- **Design your own car**, from the same menu: up to 16 stripes, shapes, names and numbers in any colour, put on the sides, top, nose or tail. Slide each piece straight over the car with the stick, or begin with a ready-made design. Every car keeps its own
- **FPV drone:** "Drone replay" in the pause menu plays your last five minutes again, with smoke, tyre marks and sound, while you fly a drone round it. Easy flying locks on the car and films it for you; real FPV flies like the real thing. Slow motion down to 1/8, rewind and zoom
- **Photo mode** in the pause menu: stop any moment, move the camera, soft background, four looks
- **Drone camera** while driving: flies behind the car by itself and shows a slide from the side
- **Get out and walk:** stop the car and click the left stick (F on the keyboard) to climb out, walk or run about and look around, in first or third person. A gets you back in. In free drive, time trials and drift mode
- **You can see your driver:** hands on the wheel in the driver view, taking a new hold on long turns, changing gear, pulling the handbrake and working the pedals. Rivals have drivers too. Can be switched off in Settings > Camera
- **Track builder** in the main menu: draw a circuit with corners, hills, width and dirt stretches, test drive it, race on it and save it. The game adds the land, barriers, gravel traps and scenery. Works with a controller, a mouse or the keyboard. A track can be saved as a file and brought in on another PC

### Improved
- **Lighter races:** rivals further away are drawn in a simpler version, so a full grid asks about a third of the triangles and a fifth of the draw calls it did at Brands Hatch
- **London's big wheel** can be seen: a grey block the size of the wheel stood in front of it

## 0.2.2-alpha (not published yet): new menus, rally seasons and cleaner racing

### New
- **New main menu:** a side menu that stays on every page, and one button that starts what you drove last
- **Cards instead of long lists:** each way of driving has one page with a card for the car, the track and the weather. Press a card to change it, with pictures of every car, track and sky
- **Setup page:** tyres, chassis, dampers and fuel in tabs. Change a value with left and right, see at once what you changed, and read in plain words what each setting does. Also in the pause and pit menus
- **Pedals on screen:** throttle and brake as lines over the last five seconds, with a bar for each pedal
- **Round dial** with gear, speed, revs and a marker for the steering
- **Rally seasons** in the career: Club on Vale's stages in the clubman car, National on real forest roads in the rally car, and British with the turbo car on gravel and the tarmac car on closed roads. A rally is three or four stages, the lowest total time wins, and you can stop between stages and go on later

### Improved
- **Race starts:** the computer drivers go straight ahead off the grid and take up the racing line at the first corner. Each reacts to the lights in its own time
- **Racing in a pack:** they leave room side by side, brake in time behind each other and run off the road far less
- The race order marks your own line, and the time difference to your best lap has a bar
- Timing takes less room, and the tyres moved to the bottom corner
- "Mods" is now "Parts and paint"; "Race series" is under "Career"

## 0.2.1-alpha (not published yet): a career, real rally stages and hill climbs, events and a new look

### New
- **Career:** rally, drifting, hill climb and circuit racing, each from Club to National to British level. Circuit racing can be driven now: finish a season in the top three to open the next championship. It replaces "Race series" in the main menu, and seasons you already started carry on
- **Five British hill climbs:** Shelsley Walsh, Craigantlet, Cairncastle, Rest and Be Thankful and Goodwood
- **Six British rally stages:** Great Orme and Mishnish Lochs on tarmac, Myherin, Sweet Lamb, Grizedale and Kielder on gravel. Real roads and hills, with pace notes, splits, saved runs and a ghost
- **Events**, a new button in the main menu, with six kinds of motorsport: time attack, sprint, autotest, drag racing, endurance and rallycross. 30 events in all, each with a result table and your best saved
- **Two rallycross circuits**, Clay Pit and Beacon Hill, part tarmac and part dirt
- **Brooklands**, the game's only oval: the 1907 to 1939 Outer Circuit, 4.45 km of 100 ft wide concrete with curved bankings up to 8.7 m high. Time trials, races and pit stops as on the other circuits
- **New MX-5 body and cockpits**, one cockpit for the road car and one for the race car, and a race paint design with made-up sponsors
- **Debug menu** in the main and pause menus: jump to any track, car, weather, flag, penalty, pit stop, last lap or championship round. Your records and progress stay safe. Settings > Gameplay turns it off
- **Frame-rate counter:** a small counter in the corner, off by default. F11 switches it on, then to details (slowest frames, frame time, graphics memory), then off

### Improved
- **A new look:** warm low sun, cool shade, soft haze, a teal sky with a few flat clouds, fresher greens and some gold and copper trees
- **Road surface:** older and newer tarmac, repairs, sealed cracks, dusty edges and stones that catch the light; slabs on concrete
- **New models beside the track:** parked cars, vans, lorries and campers with see-through windows and seats, spectators who no longer look like boxes, marshals, tents, sheep, bales, aeroplanes, pit equipment, and the containers, skips and bins in Vale
- **Lighter on the graphics card:** about 350 MB less graphics memory at 2560x1440, steadier slow moments, and a fifth to a third fewer triangles on Vale and at Brands Hatch, measured before the new models were added
- Rivals in the Club road car trophy are easier
- Computer drivers brake earlier and slide more on dirt

### Fixed
- The car no longer sinks into the road, banks and walls, and walls, fences and tyre stacks on the British circuits are solid
- The button after a season race takes you to the season instead of the main menu

### Known issues
- The game was once seen to slow down after a while on one PC. It did not happen again in tests (KL-101)

## 0.2.0-alpha.2 (2026-12-28): a launcher, races, British circuits and full controller support

### New
- **A new launcher:** installs the game, keeps it and itself up to date, shows what is new and starts it, also with the A button of a controller
- **A normal Windows download:** unzip it and run the program. Git, Godot and .NET are no longer needed to play
- **Mods screen** in place of the old garage: parts, paint, setup, saved builds, and a comparison with the standard car
- Live 3D car in the Mods screen. Highlighted parts show on the car before you fit them
- Road car look: no cage, number or stripes, with two seats and a folded or hard roof
- 15 body colours and 8 wheel colours
- Five wheel designs, each with its own width
- Coilovers lower the car where the maker publishes a figure, and a coilover height setting
- Front lip, splitter, boot spoiler, rear wing, carbon bonnet and roll bar
- 13 researched parts for the fourth-generation (ND) MX-5
- Three ready-made builds: fast road, open-class race, drift starter
- **Handbrake** on a key, button or separate lever. It needs the hydraulic handbrake part, now also for the road car
- Eleven more visible parts: canards, side skirts, diffuser, ducktail, twin exhaust tip, tow hook, big brake kit, bucket seat, harness and two wheels
- Four tyres with their own strengths: touring, drift, soft autocross and gravel rally
- A workshop behind the car in the main menu and Mods screen
- Control presets, tuning for every axis, and a question when a control is already used
- **Speed test** in the graphics settings
- **Rally stage:** 3.1 km against the clock on the dirt trails, with a countdown, corner notes, splits, saved runs and a ghost
- **Rally car**, normal and turbo: long suspension, 15-inch gravel wheels, sump guard, light pod, mud flaps, roof and a rally paint design. One button on the Rally stage screen puts it in use
- **Sound:** engine, gearbox, turbo, tyres, kerbs, hits and scrapes, stones, wind, rain and the stage countdown, with four volume sliders. Tyres are heard on the side and axle that slides, and exhausts pop
- **Weather:** dry, damp road or rain. Wet times are kept apart from dry ones
- **Tyre temperature and pressure:** each tyre has its own working range, shown while driving. Pressures are set in the garage
- **13 British circuits** with their real layouts, hills, woods, buildings, stands, bridges and gravel traps from open map data. Gravel slows the car
- **Races against up to 19 computer drivers** on all 13 circuits: standing start with lights, four levels, live order and gaps, and a result table. They drive the same cars with the same physics as you
- **Four race series** with 5 to 7 rounds, the same rivals all season and a points table: two for Caterhams, one for MX-5 race cars, one for road cars
- **Three more rally stages** (the first one backwards, a woodland sprint, tarmac over Beacon Hill) and two more rally cars (clubman, tarmac)
- Faster physics: a little over half the time per step, and no memory waste while driving
- **Changing weather:** showers that come and go, a road that gets wet and dries, and rivals who react to it
- **Racing in the rain:** rain tyres, a racing line that dries first, and computer drivers who come in for the right tyres
- **Puddles** on the British circuits in heavy rain: worn tyres and slicks float on them, rain tyres cope better
- **Rivals use fuel** and stop for it when they need to
- **Tyres wear unevenly** with camber, cornering and pressure; three bars per tyre show it, and the pit menu says what to change
- **The computer's fastest lap in your own car,** as a ghost, a time to beat and a coloured braking line on the road
- **Xbox controller:** every menu works with it alone, with tabs on LB / RB, an on-screen keyboard and button help. Pause is now the Menu button
- **Better driving with a controller:** full stick gives the steering the tyres can use at that speed, and the controller vibrates with the tyres, bumps and hits
- **More nature in Vale:** ponds with reeds and willows, wildflowers, bluebells, ferns, tall rocks and boulders, fallen logs, oaks and blossom trees
- **Slipstream, track limits and penalties** in races, and spray from the other cars
- **Race flags:** green, yellow, double yellow, white, blue, slippery road, black and white, red and chequered, on the screen and in the marshals' hands. A red flag stops the race and starts it again from the grid
- **Penalties for causing a collision:** a warning, then 5 seconds, or 10 for a hard one. A big corner cut costs time at once
- **Tyre wear,** with new tyres in the pits and a setting for how fast
- **Drift mode** on Vale's round pad and all 13 circuits: points for angle, speed and long drifts, best runs saved, and a second drift car
- **Pit lanes on all 13 circuits:** stop in a box to refuel or change parts and setup, with a speed limiter
- **Fuel** burns as you drive and makes the car lighter. The rate is a setting, and can be off
- **Race day at the circuits:** spectators, more stands, flags, boards, a full paddock, a start gantry with lights, and a numbered grid
- **Timed laps on every British circuit:** each lap is saved with its splits, and your best one drives along as a ghost. Best times show on the circuit list and the Records screen
- **Best times per car:** the race car, road car and Caterham each have their own best lap, splits and ghost on every timed course. Old times are sorted by themselves
- **Caterham Seven 420R:** a second kind of car, with its own handling, sound, cockpit with working dials, open suspension that moves, tyres, springs, wheels, sequential gearbox, aero screen and roll cage. Choose it in the Mods screen
- **53 parts for the Caterham**, mostly from Caterham's own options list: three more engines up to 310 hp, 13 and 14-inch wheels, wide rears, slicks, gearboxes, final drives, differentials, quick steering, brakes, race dampers with ten settings, exhausts, cages, a wing, carbon panels, seats and belts. New ready-made builds in 420 Cup and 620R style
- **Day and night:** day, sunset, night or sunrise, standing still or passing, with working headlights (key L) and lit buildings
- **Dust, spray, tyre smoke and tyre marks**
- **Vale:** detailed buildings, about 45 % more trees, four kinds of bush, ruts and changing grip on the dirt trails
- Research database of MX-5 modifications, with sources

### Improved
- All menus redesigned: charcoal and red-orange, larger text, clear focus for pad and wheel
- An invalid lap is one small line at the top of the screen
- Saves keep a backup and recover from a damaged file
- Any wheel you have set up is recognised, not only the TMX
- Unplugging a wheel, pad or pedals while driving pauses the game
- Restoring default controls asks first
- Player guides in `docs/`
- A clear message if the game is started without its data folder, for example from inside the zip
- Automatic checks on GitHub for every change

### Fixed
- The ghost and the live time gap never appeared in the time trial, because the best lap was thrown away as it was saved
- ABS on loose ground: from 60 km/h on gravel the road car now stops in 23 m instead of 77 m
- The turbo kit used figures for a smaller engine. It now uses the published 184 PS kit figures

### Known issues
- The body parts add no downforce and the big brake kit does not brake harder. The wing, bonnet and roll bar change only the car's weight
- The drift build has not been shown to hold a drift
- The handbrake strength and most tyre differences are estimates
- Controller steering and vibration, and the new sounds, were tuned by measurement and have not been tried by hand or ear yet (KL-090)
- Flags inform only: ignoring a yellow or blue flag is not punished, and computer drivers do not slow for yellow (KL-080)
- Vale's ponds do not slow the car (KL-085)
- The download is not signed, so Windows may warn that the publisher is unknown
- Two physics tests fail: T-NUM-11 (KL-020) and T-NUM-9 at slow full lock (KL-022)

## 0.1.0-alpha (2026-12-25): Visual Update, week 1

### New
- Reverse gear, a set-up screen for the wheel's buttons, and a Windows launcher
- Car park start in the middle of the map, trackside boards, signs, tyre walls and gravel
- Garage options for ride height, dampers, engine, gearbox, final drive and clutch

### Improved
- Cleaner low-poly world with about 12 times as many trees; new cockpit, mirrors, lights and wheels
- Roads 0.6 m wider and smoother, and all 173 can be reached
- Toe angles, steering geometry and differential types

### Fixed
- Force feedback restarts after a pause or when the wheel drops it (not yet tried on a real wheel)
- Steering force when driving backwards

## 0.0.1-alpha (2026-12-24): before the Visual Update

- C# physics, the Vale Proving Ground map, time trial, garage, five cameras and force feedback
