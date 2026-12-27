# Upgrade dependencies and interactions (deliverable 5)

What a modification needs, what sensibly goes with it, and what it changes elsewhere on the car. Research only: nothing here is wired into the game. The same data per entry, for software, is in `upgrade_dependencies.json`.

## 1. The three kinds
| Kind | Meaning | What the game should do |
|---|---|---|
| **Mandatory** | The part cannot be fitted, or fails, without it | Refuse the build and say what is missing. The garage already does this through `requires` and `excludes` |
| **Recommended** | It works without it, but a careful builder would add it | Show it as advice. Never force it |
| **Optional** | It goes well with it | Mention it |

**Basis** matters: "source" means the seller or maker says so. "Our reasoning" means it follows from engineering and nobody stated it for that part. A rule from our reasoning may advise the player, but should not block a build until a source backs it.

**Do not force upgrades.** A limit that the physics already shows needs no rule. If the engine makes more torque than the clutch can carry, the clutch slips, and the player can feel why a stronger one is needed.

## 2. Fit rules with a source
These are the checks a compatibility system should make first. Ids point to the entry with the evidence.

| Check | Rule | Examples |
|---|---|---|
| **Differential size** | NA/NB: a ring and pinion, or LSD, for the 7 in unit does not go in the 6 in unit of the 1.6 NA. The whole 7 in unit goes in with the 1.8 propshaft | DRV-041, DRV-043 |
| **Flywheel and clutch as a pair** | A 1.8 flywheel on a 1.6 needs the 1.8 clutch. ND 184 PS: a single-mass flywheel needs a clutch disc with springs, because the stock disc relies on the dual-mass flywheel | DRV-009, DRV-010, DRV-014, DRV-019 |
| **Gearbox swap** | Brings its own clutch, hydraulics, speed signal, and final drive: the ND's 2.866 is wrong for NC gears | DRV-028, DRV-031 |
| **Brake clearance** | Big kits name a wheel size or a spacer: 17 in for most NC and ND kits, 3 mm spacer for some | BRK-022, BRK-023, BRK-025, BRK-031, BRK-034 |
| **Brake size family** | A caliper made for the ND 2.0's 280 mm disc needs that disc on a 1.5; Sport and 1.8 conversions need carriers, discs and pads together | BRK-016, BRK-017, BRK-033 |
| **Wide wheel and spring** | A 15x9 wheel does not clear springs of stock diameter: it needs coilovers with 2.5 in springs | WHT-016, WHT-017 |
| **Cam and valve springs** | High-lift ND cams need their own springs: the stock ones leave 0.45 mm of extra lift | ENG-038, ENG-039 |
| **Cam and head type** | Hydraulic-lifter and solid-lifter heads need different cams | ENG-027 |
| **Splitter mounting** | The Track Dog splitters bolt to a particular factory lip | AER-002, AER-003 |
| **Roof and cage** | Some bars and cages need the soft top, its hoops or the interior trim removed. Those removals are mass changes too | CHS-042, CHS-048 |
| **Road use** | Slicks and some manifolds are sold for track use only | WHT-048, WHT-049 |

## 3. Limits to calculate, not to hard-code
The simulator can work these out from the parts that are fitted, which is better than a list of allowed pairs.

| Check | Formula | Data needed | Today |
|---|---|---|---|
| Clutch | peak engine torque ≤ clutch capacity | both torques, same basis (crank) | **works** |
| Wheel and brake | caliper envelope inside the wheel barrel | wheel and caliper drawings | no data: use the seller's stated wheel size |
| Tyre and rim | rim width inside the tyre's approved range | tyre data book | data for some tyres |
| Wheel, offset and body | track and scrub change from offset | stock offset | NC offset disputed |
| Ride height | bump travel left before the bump stop | spring, travel | **works** for the ND Cup car |
| Gearbox, differential, driveshaft | torque below the stated rating | ratings, mostly owner reports | no strength model |
| Aero balance | front share of downforce close to the front share of weight | downforce at each axle | no downforce model |

## 4. Interactions
| Change | Also changes | Physics |
|---|---|---|
| Lower ride height | camber, toe, roll centre, bump travel; the usual advice is an alignment afterwards | centre of gravity and bump travel act today; the geometry needs hard points |
| Stiffer springs | need more damping to stay controlled: critical damping rises with √k | acts: the stock damper is kept unless a damper is fitted |
| Stiffer bar at one end | balance: more roll stiffness at the front adds understeer, at the rear oversteer | acts, through load transfer and tyre load sensitivity |
| More tyre grip | more load transfer, roll, brake and drivetrain load | load transfer and roll act; strength does not |
| Bigger brakes | wheel clearance, unsprung mass, front/rear bias; ABS and brake distribution on 2001-05 cars and later | bias needs the brake hardware model |
| Pads at one axle | brake balance moves toward that axle | needs the brake hardware model |
| Lighter wheel | less spin inertia and unsprung mass | spin inertia acts; unsprung effect needs its own model |
| Bigger tyre diameter | taller gearing, higher car, speedometer error | acts |
| Lighter flywheel | faster rev changes, less stored energy at launch, rougher idle | inertia acts; idle quality does not |
| Shorter final drive | more wheel force, lower top speed, more shifts; a stronger flywheel effect (square of the ratio) | acts |
| Exhaust, cams, throttle bodies | each needs the others and a calibration to give the figures the maker prints; never add up separate claims | needs one curve for the package |
| Oil cooler in front of the radiator | warms and slows the radiator's air | needs engine temperature |
| Splitter alone or wing alone | balance moves with speed | needs a downforce model |
| Roof up, off or hardtop | rear downforce and drag, several times over in one track test (AER-044, AER-047) | needs data per roof |
| Cage, seats, battery, trim | mass, centre of gravity and inertia | acts, once mass and position are known |

**Power claims do not add up.** A package figure (for example cams, manifold, intake and remap together) must be stored as one modification with one curve. Fitting the parts one by one and adding their claims would give a car that never existed.

## 5. Forced induction
The category with the most real dependencies, and the best sourced.

| Needed | Kind | What the sources say | Entries |
|---|---|---|---|
| ECU calibration | **Mandatory** | Fuel, ignition and boost must be remapped. Some kits include it, some sell it as an option, some leave it to the buyer | all; ENG-114, ENG-128, ENG-134 |
| Fuelling (injectors, pump, port injection) | **Mandatory** on most kits | Included by BBR for the NC; required by Track Dog for the NA/NB. On the ND 184 PS, Stage One lowers the limiter to 7000 rpm because the standard fuel system cannot deliver more, and Stage Two adds port injection | ENG-107, ENG-114, ENG-120, ENG-132, ENG-133 |
| Clutch | **Mandatory** on some, advised on the rest | Flyin' Miata (NA/NB) and Track Dog say a new one is needed; BBR includes one in the NC Stage Two. BBR states the standard ND clutch takes no more than 240 lb.ft (325 N·m) | ENG-103 to ENG-106, ENG-109, ENG-120 |
| Manifold and exhaust | **Mandatory** on some superchargers | Tubular manifold on the NC Rotrex kits; 2.5 in exhaust on the ND Stage Two kits | ENG-126, ENG-127, ENG-133 |
| Pistons and rods | Recommended above a stated boost | NC and Track Dog: above about 10 psi. ND: BBR runs just under 7 psi and saw failures at 10 psi and above | ENG-109, ENG-112, ENG-120 |
| Radiator | **Mandatory for track use** on Flyin' Miata's NA/NB kits | "Cars that see track use ... will also require a radiator upgrade". For other kits it is our reasoning, and only advice | ENG-103 to ENG-106 |
| Oil cooler | Recommended for track use | Our reasoning: more power means more heat | ENG-103 to ENG-106, ENG-112 |
| Clutch and flywheel, ND 184 PS Stage Two | **Mandatory for track use** | BBR: a solid flywheel conversion and its clutch "will be required for extreme/track use" | ENG-133 |
| Gearbox | Know the limit | BBR: the ND gearbox is "not robust enough" for greatly improved torque. No figure given | ENG-112, DRV-031 |

**An intercooler does nothing on an engine without boost** (ENG-140 to ENG-145), and part of the radiator loses airflow behind it.

**What a printed figure includes.** The Track Dog power figures (ENG-120 to ENG-124) were measured with a header, a full exhaust and an intercooler; HKS's (ENG-134) with a silencer. Adding those parts again would count their gain twice.

**The same package can appear twice.** ENG-191 and ENG-192 are ENG-025 and ENG-041 again, filed for their rev limit. Never fit or add up both.

**In the simulator** the clutch limit and the 7000 rpm limiter can work today. Fuelling, knock, heat and strength limits cannot, so a turbo build would be too healthy: it would never overheat, knock or break. The strength figures that exist are workshop experience, mostly in horsepower, and a model needs torque and engine speed.

## 6. Every entry with a dependency
"Our reasoning" marks a rule without a source.

<!-- generated:table -->
| Id | Modification | Mandatory | Recommended | Optional |
|---|---|---|---|---|
| AER-001 | 4-inch splitter added to a vertical air dam (track test) | air dam or a sealed bumper (the tested gain is for a splitter bolted to an air dam, our reasoning) | rear downforce (wing) of matching size (theory: a front device alone moves the aero balance forward and unloads the rear at speed, our reasoning) | - |
| AER-002 | Track Dog Racing Radical air splitter (NA) | factory R-Package lip (the splitter is bolted to it) | rear downforce (wing) of matching size (theory: a front device alone moves the aero balance forward and unloads the rear at speed; the size of the effect is not published for this part, our reasoning) | - |
| AER-003 | Track Dog Racing Radical air splitter (NB, 1999-2000) | factory 1999-2000 Sport lip (the splitter is bolted to it) | rear downforce (wing) of matching size (theory: a front device alone moves the aero balance forward and unloads the rear at speed; the size of the effect is not published for this part, our reasoning) | - |
| AER-004 | RGR chassis-mounted splitter kit (NA) | - | rear downforce (wing) of matching size (theory: a front device alone moves the aero balance forward and unloads the rear at speed; the size of the effect is not published for this part, our reasoning) | front wheel spats (sold as a match, our reasoning) |
| AER-005 | RGR chassis-mounted splitter kit (NB) | - | rear downforce (wing) of matching size (theory: a front device alone moves the aero balance forward and unloads the rear at speed; the size of the effect is not published for this part, our reasoning) | front wheel spats (sold as a match, our reasoning) |
| AER-006 | 6-inch splitter with 12 degree rear diffuser, no wing (CFD study) | - | rear downforce (wing) of matching size (theory: a front device alone moves the aero balance forward and unloads the rear at speed, our reasoning) | - |
| AER-007 | Verus Engineering front splitter (ND) | - | rear downforce (wing) of matching size (the splitter is designed to balance moderate rear aero loads, says the seller; alone it moves the balance forward) | - |
| AER-008 | Verus Engineering dive planes / canards (ND) | - | rear downforce (wing) of matching size (theory: a front device alone moves the aero balance forward and unloads the rear at speed, our reasoning) | - |
| AER-009 | R-Package style front air dam (NA) | - | - | Track Dog Racing Radical splitter (made to bolt to the factory R-Package lip, our reasoning) |
| AER-013 | KG Works boot spoiler (NA) | - | front splitter or air dam of matching size (theory: if this spoiler adds rear downforce, the aero balance moves rearward; no figure is published, our reasoning) | - |
| AER-014 | Mazda-pattern fixed boot spoiler SI4655 (NB) | - | front splitter or air dam of matching size (theory: if this spoiler adds rear downforce, the aero balance moves rearward; no figure is published, our reasoning) | - |
| AER-015 | Rear spoiler with brake light (NC soft top) | - | front splitter or air dam of matching size (theory: if this spoiler adds rear downforce, the aero balance moves rearward; no figure is published, our reasoning) | - |
| AER-016 | Maxton Design spoiler cap (ND) | - | front splitter or air dam of matching size (theory: if this spoiler adds rear downforce, the aero balance moves rearward; no figure is published, our reasoning) | - |
| AER-017 | APR Performance GTC-200 wing (NA/NB) | - | front splitter or air dam of matching size (theory: a rear wing alone moves the aero balance rearward: understeer that grows with speed, our reasoning); hard top (theory: an open roof disturbs the air to the wing; in one Miata track test with another wing the hard top gave far more rear downforce, our reasoning) | - |
| AER-018 | APR Performance GTC-200 wing (NC) | - | front splitter or air dam of matching size (theory: a rear wing alone moves the aero balance rearward: understeer that grows with speed, our reasoning); hard top (theory: an open roof disturbs the air to the wing; in one Miata track test with another wing the hard top gave far more rear downforce, our reasoning) | - |
| AER-019 | APR Performance GTC-200 wing (ND) | - | front splitter or air dam of matching size (theory: a rear wing alone moves the aero balance rearward: understeer that grows with speed, our reasoning); hard top (theory: an open roof disturbs the air to the wing; in one Miata track test with another wing the hard top gave far more rear downforce, our reasoning) | - |
| AER-020 | Nine Lives Racing Big Wang 64 in wing (NA/NB) | - | front splitter or air dam of matching size (theory: a rear wing alone moves the aero balance rearward: understeer that grows with speed, our reasoning); hard top (theory: an open roof disturbs the air to the wing; in one Miata track test with another wing the hard top gave far more rear downforce, our reasoning) | - |
| AER-021 | Nine Lives Racing Big Wang V2 wing (NC) | - | front splitter or air dam of matching size (theory: a rear wing alone moves the aero balance rearward: understeer that grows with speed, our reasoning) | - |
| AER-022 | Nine Lives Racing Big Wang 68 in wing (ND) | - | front splitter or air dam of matching size (theory: a rear wing alone moves the aero balance rearward: understeer that grows with speed, our reasoning) | - |
| AER-023 | Track Car Aero Sleek wing (NA/NB) | - | front splitter or air dam of matching size (theory: a rear wing alone moves the aero balance rearward: understeer that grows with speed, our reasoning) | - |
| AER-024 | Verus Engineering high-efficiency swan-neck wing (ND soft top) | - | front splitter or air dam of matching size (theory: a rear wing alone moves the aero balance rearward: understeer that grows with speed, our reasoning) | - |
| AER-025 | DIY rear diffuser without a flat floor (wind tunnel) | - | flat floor ahead of it (the tester blames the missing flat floor, our reasoning) | - |
| AER-026 | RGR / FS Performance rear diffuser (NA) | rear subframe with brace mounting points (1990-91 subframes lack them) | splitter and side skirts (the low pressure under the car extends further with them, says the seller) | - |
| AER-027 | RGR / FS Performance rear diffuser (NB) | - | splitter and side skirts (the low pressure under the car extends further with them, says the seller) | - |
| AER-029 | Verus Engineering rear diffuser (ND) | - | flat underbody panels (feed the diffuser, our reasoning); front splitter (keeps balance, our reasoning) | - |
| AER-030 | RGR aero side skirts (NA) | - | - | flat floor (a skirt only helps when it seals a low-pressure floor, our reasoning) |
| AER-036 | Verus Engineering flat underbody panels (ND manual) | manual gearbox (panels fit only that car) | - | rear diffuser (flat floor feeds it, our reasoning) |
| AER-037 | Bonnet vents on a car with splitter and wing (A2 tunnel test) | - | splitter (the tester found the gain on a car with one, our reasoning) | - |
| AER-038 | Race Louvers centre and side louvres (NB) | - | - | splitter (gains add up better with one, our reasoning) |
| AER-052 | Verus Engineering Ventus 1 package (ND) | - | - | front splitter and rear wing (the maker's next step (Ventus 2), our reasoning) |
| BRK-001 | EBC Yellowstuff front pads, 1.6 (235 mm disc) | - | Bed the pads in on the disc (friction is not stable before a transfer layer exists, our reasoning) | - |
| BRK-002 | EBC Yellowstuff front pads (255 mm disc) | - | Bed the pads in on the disc (friction is not stable before a transfer layer exists, our reasoning) | - |
| BRK-003 | EBC Yellowstuff front pads (270 mm big brakes) | - | Bed the pads in on the disc (friction is not stable before a transfer layer exists, our reasoning) | - |
| BRK-004 | Ferodo DS3000 front pads (NA/NB) | - | Bed the pads in on the disc (friction is not stable before a transfer layer exists, our reasoning) | - |
| BRK-005 | Ferodo DS1.11 front pads (NA 1995-98) | - | Bed the pads in on the disc (friction is not stable before a transfer layer exists, our reasoning) | - |
| BRK-006 | Project Mu NS front pads (1.8) | - | Bed the pads in on the disc (friction is not stable before a transfer layer exists, our reasoning) | - |
| BRK-007 | Hawk HP Plus pads (NA/NB) | - | Bed the pads in on the disc (friction is not stable before a transfer layer exists, our reasoning) | - |
| BRK-008 | EBC Bluestuff NDX front pads (NC) | - | Bed the pads in on the disc (friction is not stable before a transfer layer exists, our reasoning) | - |
| BRK-009 | Pagid RSL29 front pads (NC) | - | Bed the pads in on the disc (friction is not stable before a transfer layer exists, our reasoning) | - |
| BRK-010 | Ferodo DS2500 front pads (ND, standard calipers) | - | Bed the pads in on the disc (friction is not stable before a transfer layer exists, our reasoning) | - |
| BRK-011 | BBR high performance front pads (ND) | - | Bed the pads in on the disc (friction is not stable before a transfer layer exists, our reasoning) | - |
| BRK-012 | EBC GD418 Turbo Groove front discs (NA 1.6) | - | New pads (old pads do not match the new surface, our reasoning) | - |
| BRK-013 | DBA slotted rotors, pair (NA/NB) | - | New pads (old pads do not match the new surface, our reasoning) | - |
| BRK-015 | Supermiata 11 in lightweight two-piece front rotors (ND) | Standard, not Brembo, front calipers (the maker says it hits the Brembo caliper) | - | - |
| BRK-016 | 1.8 brake conversion on a 1.6 (255 mm front, 251 mm rear) | 1.8 caliper carriers, discs and pads (only the caliper body is shared) | Fresh fluid and a full bleed (the hydraulic circuit is opened, our reasoning); Change front and rear together (keeps the balance, our reasoning) | - |
| BRK-017 | Factory Sport / Hard S brake conversion (270 mm front, 276 mm rear) | Sport calipers, carriers, discs and pads, and a wheel that clears them (Mazda fitted 16 in wheels to clear them) | Fresh fluid and a full bleed (the hydraulic circuit is opened, our reasoning) | - |
| BRK-018 | 2.0 front brakes on a 1.5 (280 mm) | - | Fresh fluid and a full bleed (the hydraulic circuit is opened, our reasoning); Trial fit under 16 in wheels (owners were not sure it clears, our reasoning) | - |
| BRK-019 | Wilwood Dynalite 11 in front kit (NA/NB) | Fresh fluid and a full bleed (the hydraulic circuit is opened, our reasoning); Wilwood brake lines (906170) (sold separately at two shops: stock lines do not fit the calipers. Moss says its kit contains everything) | Wheel clearance check with the maker template (the caliper sits close to the spokes and barrel); Bias valve (front torque per bar rises with the radius, so the balance moves forward unless piston area or pads cancel it, our reasoning) | - |
| BRK-020 | Flyin' Miata Stage 4 four-wheel kit (NA/NB) | Fresh fluid and a full bleed (the hydraulic circuit is opened, our reasoning) | Wheel clearance check (larger discs and calipers; the minimum wheel size is not in the page text read, our reasoning) | - |
| BRK-021 | EBC Apollo-4 330 mm front kit (NC) | Wheels that clear a 330 mm disc and 4-pot caliper (the disc alone is 13 in, our reasoning) | Matched rear pads (in the kit at ML Performance) (limits the forward shift of the balance) | - |
| BRK-022 | Wilwood Superlite 6-piston 12.88 in front kit (NC) | 17 in wheels with the supplied spacer (the maker of the listing requires it for stock 17 in wheels); Fresh fluid and a full bleed (the hydraulic circuit is opened, our reasoning); Wilwood stainless brake lines (not included at this shop; stock and other braided lines do not bolt to the calipers) | - | - |
| BRK-023 | V-Maxx 330 mm 4-pot front kit (NC) | 17 in wheels (the dealer states 17 in only) | - | - |
| BRK-024 | Wilwood Dynalite 12.19 in front kit (ND) | Fresh fluid and a full bleed (the hydraulic circuit is opened, our reasoning); Wilwood stainless brake lines (not included at Track Dog: stock and other braided lines do not bolt to the calipers. Moss says its kit includes everything) | Wheel clearance check with the maker template (the caliper sits close to the spokes and barrel) | - |
| BRK-025 | Flyin' Miata Stage 4 four-wheel kit (ND) | 17 in or proven wheels (fits stock 17 in without spacer; 16 in untested); Fresh fluid and a full bleed (the hydraulic circuit is opened, our reasoning) | - | - |
| BRK-026 | Flyin' Miata Stage 5 (Big Mama Jama) kit (ND) | Fresh fluid and a full bleed (the hydraulic circuit is opened, our reasoning) | Tyres with more grip (the tyres limit a single stop, our reasoning) | - |
| BRK-027 | Brembo MX-5 Cup front kit (ND) | Wheels that clear the kit (maker: wheel size permitting, our reasoning) | Pagid pads 0000-03-5106-61 (the pads used in the series, our reasoning) | - |
| BRK-028 | Wilwood Dynapro 12.88 in rear kit (NC) | 17 in wheels (minimum stated by the seller); Wilwood stainless brake lines (not included at this shop; stock and other braided lines do not bolt to the calipers) | Matching front kit (a rear-only increase moves the balance toward rear lock-up, our reasoning) | - |
| BRK-029 | Flyin' Miata Little Big Brake Kit, front (NA/NB) | Fresh fluid and a full bleed (the hydraulic circuit is opened, our reasoning); Wilwood Powerlite pads (standard Miata pads do not fit, our reasoning) | Wheel clearance check with the maker template (the caliper sits close to the spokes and barrel) | - |
| BRK-030 | Flyin' Miata four-piston rear calipers (NA/NB) | Fresh fluid and a full bleed (the hydraulic circuit is opened, our reasoning) | Adjustable proportioning valve (BRK-051) (the balance moves rearward; Flyin' Miata includes the valve in its four-wheel kit) | - |
| BRK-031 | Flyin' Miata front caliper kit, 4 or 6 piston (NC) | 3 mm spacer with stock 16 and 17 in wheels, 5 mm with NC3 Club wheels (caliper clearance); Fresh fluid and a full bleed (the hydraulic circuit is opened, our reasoning) | - | - |
| BRK-032 | Flyin' Miata four-piston rear kit (NC) | Fresh fluid and a full bleed (the hydraulic circuit is opened, our reasoning) | - | - |
| BRK-033 | BBR / Wilwood 4-piston front caliper kit (ND) | 280 mm 2.0 discs on a 1.5 (the caliper is made for the 2.0 disc); Fresh fluid and a full bleed (the hydraulic circuit is opened, our reasoning) | - | - |
| BRK-034 | BBR / Wilwood 6-piston front caliper kit (ND) | 280 mm 2.0 discs on a 1.5 (the caliper is made for the 2.0 disc); Fresh fluid and a full bleed (the hydraulic circuit is opened, our reasoning); 3 mm spacer with standard 17x7 wheels: ask for the one included in the kit (caliper clearance) | - | - |
| BRK-035 | Flyin' Miata Stage 2 four-wheel calipers (ND) | Fresh fluid and a full bleed (the hydraulic circuit is opened, our reasoning) | - | - |
| BRK-036 | Goodridge braided hose kit (NA/NB, standard brakes) | Fresh fluid and a full bleed (the hydraulic circuit is opened, our reasoning) | - | - |
| BRK-037 | HEL braided line kit (NB 1.6) | Fresh fluid and a full bleed (the hydraulic circuit is opened, our reasoning) | - | - |
| BRK-038 | HEL braided line kit (NC) | Fresh fluid and a full bleed (the hydraulic circuit is opened, our reasoning) | - | - |
| BRK-039 | HEL braided line kit (ND) | Fresh fluid and a full bleed (the hydraulic circuit is opened, our reasoning) | - | - |
| BRK-040 | Motul RBF 660 Factory Line | - | Change it often (racing DOT 4 absorbs water, and the wet value is 121 K lower, our reasoning) | - |
| BRK-041 | Castrol React SRF Racing | - | Replace within 18 months (the seller repeats this interval) | - |
| BRK-042 | 1 in high volume master cylinder (NA/NB) | Fresh fluid and a full bleed (the hydraulic circuit is opened, our reasoning) | Calipers with more piston area (otherwise the pedal only gets heavier, our reasoning) | - |
| BRK-043 | Mazda 929 master cylinder swap (NA/NB) | Fresh fluid and a full bleed (the hydraulic circuit is opened, our reasoning); Reworked line fittings (the rear port needs a flare fitting) | - | - |
| BRK-044 | 15/16 in Sport master cylinder (NB) | Fresh fluid and a full bleed (the hydraulic circuit is opened, our reasoning) | Sport calipers (the larger bore belongs to the larger brakes, our reasoning) | - |
| BRK-045 | Flyin' Miata R-package lip duct kit (NA) | R-package style front lip (the ducts attach to its openings); Hose and backing plates (not in the kit) | - | - |
| BRK-046 | Flyin' Miata fog light duct inlets (NB 2001-05) | Hose and backing plates (not in the kit) | - | - |
| BRK-047 | Singular Motorsports 3 in duct package (NA/NB) | - | Modified undertray with 9 in wheels (hose clearance) | - |
| BRK-051 | Flyin' Miata adjustable proportioning kit (NA/NB) | Fresh fluid and a full bleed (the hydraulic circuit is opened, our reasoning) | Set it on a safe surface, front locking first (rear lock-up first is unstable) | Stickier tyres (more load transfer changes the ideal split, our reasoning) |
| BRK-052 | Bosch Motorsport ABS M5 Clubsport | Wheel speed sensors and calibration to the car (the unit cannot work without them, our reasoning) | - | - |
| BRK-053 | Factory ABS retrofit by subframe swap (NA) | Complete donor car parts (unit, sensors, rings, wiring) (the system is not modular, our reasoning) | - | - |
| BRK-054 | ABS removal (NB) | A proportioning valve (2001-05 ABS cars set the rear pressure electronically, so without the unit nothing limits the rear, our reasoning) | - | Adjustable valve (lets the balance be set, our reasoning) |
| CHS-004 | I.L.Motorsport front upper strut bar (NC) | Firewall bracket (2,5kg) on cars without a factory strut bar (the bar has no mounting point otherwise) | - | - |
| CHS-006 | Hardrace front strut brace, right-hand drive (ND) | Mazda air cowl panel N244-56-35X on cars without the factory strut brace (the maker requires it for right-hand drive cars without the factory brace; it is not in the price) | - | - |
| CHS-016 | Flyin' Miata frame rails v2.0 (NA/NB) | Sound original frame rails (the part slides over the rail and cannot replace a rusted one, our reasoning) | - | Flyin' Miata butterfly brace upgrade (the v2.0 rails are its mounting base) |
| CHS-017 | V8 Roadsters Gen 2 frame rails (NA/NB) | Sound original frame rails (the part sleeves the rail, our reasoning) | - | - |
| CHS-018 | Flyin' Miata butterfly brace upgrade (NA/NB) | Flyin' Miata v2.0 frame rails (13.5 lb) (cannot be mounted without them; older rails do not fit) | - | - |
| CHS-029 | Mazda Motorsports front subframe gussets (NA/NB) | Welding to the subframe (the plates are welded) | - | - |
| CHS-035 | Hard Dog M1 Hard Core roll bar (NA/NB) | - | Padding where a helmet can touch the bar (bare tube injures an occupant without it, our reasoning) | - |
| CHS-036 | Hard Dog Sport roll bar (NA/NB) | - | Padding where a helmet can touch the bar (bare tube injures an occupant without it, our reasoning) | - |
| CHS-037 | TR Lane X-shaped roll bar with harness bar (NA/NB) | - | Padding where a helmet can touch the bar (bare tube injures an occupant without it, our reasoning) | - |
| CHS-038 | Cybul V roll bar with door mounts (NA/NB) | - | Padding where a helmet can touch the bar (bare tube injures an occupant without it, our reasoning) | - |
| CHS-039 | Hard Dog Sport roll bar, soft top (NC) | - | Padding where a helmet can touch the bar (bare tube injures an occupant without it, our reasoning) | - |
| CHS-040 | Blackbird Fabworx 6-point bar (NC) | - | Padding where a helmet can touch the bar (bare tube injures an occupant without it, our reasoning) | - |
| CHS-041 | Cybul roll bar, folding hardtop version (NC) | - | Padding where a helmet can touch the bar (bare tube injures an occupant without it, our reasoning) | - |
| CHS-042 | Hard Dog M4 Sport roll bar (ND soft top) | Removal of the factory hoops and cross brace (the bar uses their mounting points) | Padding where a helmet can touch the bar (bare tube injures an occupant without it, our reasoning); Double diagonals (needed for NASA HPDE and SCCA time trial rules (US)) | - |
| CHS-043 | Hard Dog RF roll bar (ND RF) | - | Padding where a helmet can touch the bar (bare tube injures an occupant without it, our reasoning) | - |
| CHS-044 | Blackbird Fabworx RZ roll bar (ND) | - | Padding where a helmet can touch the bar (bare tube injures an occupant without it, our reasoning) | - |
| CHS-045 | Blackbird Fabworx GT3 roll bar (ND) | - | Padding where a helmet can touch the bar (bare tube injures an occupant without it, our reasoning) | - |
| CHS-046 | Cybul soft top roll bar, track version (ND) | Cutting the side mounts in the body (the one-piece main hoop does not fit otherwise) | Padding where a helmet can touch the bar (bare tube injures an occupant without it, our reasoning) | - |
| CHS-047 | Safety Devices bolt-in rear cage (NA) | - | Harness, race seat, helmet and padding (bare tube near an unprotected head is dangerous, above all on the road, our reasoning) | - |
| CHS-048 | Safety Devices Z030 6-point bolt-in cage (NA/NB) | Interior trim removed (for vehicles without interior trim); Soft top removed (the hood does not fit) | Harness, race seat, helmet and padding (bare tube near an unprotected head is dangerous, above all on the road, our reasoning) | - |
| CHS-049 | Custom Cages multipoint T45 weld-in cage (NA/NB) | Stripped shell and welding by a qualified fabricator (the kit is weld-in); Interior trim cut or removed around the tubes (the tubes run through the trim, our reasoning) | Harness, race seat, helmet and padding (bare tube near an unprotected head is dangerous, above all on the road, our reasoning) | - |
| CHS-050 | Custom Cages multipoint T45 weld-in cage (NC) | Stripped shell and welding by a qualified fabricator (the kit is weld-in); Interior trim cut or removed around the tubes (the tubes run through the trim, our reasoning) | Harness, race seat, helmet and padding (bare tube near an unprotected head is dangerous, above all on the road, our reasoning) | - |
| CHS-051 | Safety Devices Z029 6-point cage (ND) | - | Harness, race seat, helmet and padding (bare tube near an unprotected head is dangerous, above all on the road, our reasoning) | - |
| CHS-052 | Weld-in club racing cage, product class (NA) | Interior trim cut or removed around the tubes (the tubes run through the trim, our reasoning) | Harness, race seat, helmet and padding (bare tube near an unprotected head is dangerous, above all on the road, our reasoning) | - |
| CHS-053 | CarbonMiata dry carbon bonnet (NA) | - | Bonnet pins (light panels without the factory frame can lift at speed, our reasoning) | - |
| CHS-054 | CarbonMiata dry carbon bonnet (NB) | - | Bonnet pins (light panels without the factory frame can lift at speed, our reasoning) | - |
| CHS-055 | Destroy or Die vented fibreglass bonnet (NB) | - | Bonnet pins (light panels without the factory frame can lift at speed, our reasoning) | - |
| CHS-056 | CarbonMiata AD9 vented bonnet, full carbon (NC) | - | Bonnet pins (light panels without the factory frame can lift at speed, our reasoning) | - |
| CHS-057 | CarbonMiata vented bonnet, full carbon (ND) | - | Bonnet pins (light panels without the factory frame can lift at speed, our reasoning) | - |
| CHS-062 | CarbonMiata full carbon doors (NA) | Roll cage with door bars (composite or gutted doors have no side impact protection) | - | - |
| CHS-063 | Gutted steel doors, owner work (NA) | Roll cage with door bars (composite or gutted doors have no side impact protection) | - | - |
| CHS-064 | CarbonMiata complete carbon doors (NB) | Roll cage with door bars (composite or gutted doors have no side impact protection) | - | - |
| CHS-065 | Ultra Shield TDR Rally Sport seat on TDR rail (NA) | Generation-specific seat mount (the shell does not bolt to the factory floor points, our reasoning) | Harness and roll bar (an aluminium race seat is made for a harness, our reasoning) | - |
| CHS-066 | Kirkey aluminium seats (NA) | Generation-specific seat mount (the shell does not bolt to the factory floor points, our reasoning) | - | - |
| CHS-067 | Tillett B6 Screamer seat (all generations, with mount) | Generation-specific seat mount (the shell does not bolt to the factory floor points, our reasoning) | - | - |
| CHS-068 | Sparco QRT-R on PCI fixed mounts (NC) | Generation-specific seat mount (the shell does not bolt to the factory floor points, our reasoning) | - | - |
| CHS-070 | Antigravity U1R lithium battery (NA/NB) | - | Charger made for lithium iron phosphate cells (a generic charger will damage the battery) | - |
| CHS-071 | Odyssey PC680 battery (NA) | Adapter tray and terminals (the case is much smaller than the original, our reasoning) | - | - |
| CHS-072 | Small Yuasa battery (NA) | Adapter tray (the case is smaller, our reasoning) | - | - |
| CHS-073 | Braille lightweight battery with mount (NC) | Adapter mount (the case is smaller) | - | - |
| CHS-074 | Antigravity ATX20 lithium battery and mount kit (ND) | - | Charger made for lithium iron phosphate cells (a generic charger will damage the battery) | - |
| CHS-075 | Fab9 lithium battery system (ND) | - | Check of the i-ELOOP or i-stop charging system (the charge voltage varies, our reasoning) | - |
| CHS-078 | Power steering removal and roof choice (NB) | Manual rack or a depowered rack (a power rack without a pump has high drag, our reasoning) | - | - |
| COO-001 | Flyin' Miata crossflow radiator (NA/NB) | NB: upper bracket kit (new upper mounts are required on an NB); modified shroud or airflow kit (stock fan shrouds do not fit unmodified) | coolant reroute (the maker recommends the combination; the radiator does not fix the front-to-front flow path, our reasoning) | - |
| COO-007 | Flyin' Miata NC race radiator 32 mm | separate fluid cooler on automatic cars (no provision for automatic gearbox fluid) | - | - |
| COO-009 | Koyo Racing aluminium radiator 25, 36 or 48 mm (ND) | variant that matches the car (with or without oil cooler) (the page lists different OEM references for cars with an oil cooler, our reasoning) | - | - |
| COO-012 | Flyin' Miata Stage 1 airflow kit, two Spal fans (NA 1.6) | upright (not crossflow) radiator (a special kit exists for crossflow radiators) | - | - |
| COO-013 | Flyin' Miata Stage 1 airflow kit, two Spal fans (NB) | upright (not crossflow) radiator (a special kit exists for crossflow radiators) | - | - |
| COO-015 | Mishimoto aluminium fan shroud kit (NB) | Mishimoto 1999-2005 radiator (the page lists fit with that radiator only) | - | - |
| COO-022 | Mishimoto thermostatic oil cooler kit (ND1) | - | thermostatic plate for road use (over-cooled oil: the highway test without a thermostat stayed near 180-186 F, our reasoning) | - |
| COO-023 | Mishimoto oil cooler kit (ND2) | remove the factory liquid-to-liquid cooler (the kit replaces it) | - | - |
| COO-024 | Flyin' Miata oil cooler kit (ND) | kit 04-37249 on 2019+ cars (the stock cooler must be removed) | - | - |
| COO-027 | Track Dog Racing engine oil cooler kit (NA/NB 1.8) | remove fog lights (not compatible with fog lights) | - | - |
| COO-030 | Tegiwa Setrab/Mocal universal oil cooler kit | confirm the oil filter thread and bracket position (the page is a universal fitment and does not state either, our reasoning) | - | - |
| COO-031 | JPM sump baffle (NA/NB) | - | oil level near the full mark (low level is the usual first cause of surge, our reasoning) | oil accumulator (owners report pressure loss under braking that a baffle does not cure, our reasoning) |
| COO-035 | Radium Engineering catch can kit (NA/NB) | aftermarket intake (the factory air box cannot be used) | - | - |
| COO-048 | Flyin' Miata coolant reroute (NA/NB) | - | radiator in good condition (a reroute evens the head temperature but does not add heat rejection, our reasoning) | - |
| COO-051 | I.L. Motorsport coolant reroute (NA 1.6, LHD) | left-hand-drive car (the UK listing is headed LHD) | - | - |
| DRV-009 | Flyin' Miata ND clutch kit | Flyin' Miata ND flywheel (the clutch does not fit the stock flywheel, which cannot be modified) | - | - |
| DRV-010 | ACT HD/Perf Street rigid clutch kit, ND 2019 on (ZM15-HDSD) | OE dual-mass flywheel or the ACT flywheel (the disc has no springs, so the flywheel must suit it) | - | - |
| DRV-011 | RPC chromoly flywheel 3.6 kg, 1.6 | - | new clutch at the same time (same labour, our reasoning) | - |
| DRV-012 | Competition Clutch 5.89 kg steel flywheel, 1.8 | - | new clutch at the same time (same labour, our reasoning) | - |
| DRV-014 | Flyin' Miata 10.3 lb flywheel, NA/NB | 1.8 clutch when fitted to a 1990-93 1.6 (the flywheel is the 1994-05 size) | - | - |
| DRV-019 | Flyin' Miata single-mass flywheel, ND2 (2019 on) | sprung-centre clutch (maker's own or the ND1 clutch) (the stock ND2 disc has no springs and relies on the dual-mass flywheel) | - | - |
| DRV-028 | KPower BMW E46 ZF 6-speed conversion, NA/NB 1.8 | BMW E46 clutch kit (22 spline, 240 mm) (the supplied flywheel takes only that clutch); differential mount for PPF delete (the power plant frame no longer supports the stock differential); speed signal replacement (the car's speed sensor goes with the old gearbox); the BMW gearbox itself (adapter package only, our reasoning) | - | - |
| DRV-029 | SPS reinforced 6-speed gearbox, NC | old gearbox in exchange (sold on an exchange basis) | - | - |
| DRV-031 | BBR NC 6-speed gearbox conversion set, ND | NC 6-speed gearbox (not included); NC 6-speed clutch (not included); NC slave cylinder and adapted clutch line (hydraulics differ); Fiat 124 or ND automatic differential, or other crown wheel and pinion (the 2.866 final drive is wrong for NC ratios) | - | - |
| DRV-033 | Quaife close-ratio 5-speed synchro gear kit | 3-part synchro gearbox (1994 on) (the kit does not fit the earlier gearbox) | shorter final drive (first gear is 18-25% taller than stock, our reasoning) | - |
| DRV-034 | SPS dog-engagement 6-speed, shortened ratios, ND | - | final drive around 4.1-4.44 (restores first-gear torque, our reasoning) | - |
| DRV-035 | Quaife QBE60G sequential, NA/NB package | - | shorter final drive (the ratios are close and tall, our reasoning); ignition-cut control (needed to shift without the clutch, our reasoning) | - |
| DRV-036 | Quaife sequential 6-speed, ND | - | shorter final drive (3.45 or more) (first gear overall would be 6.42 with the stock 2.866, our reasoning); ignition-cut control (needed to shift without the clutch, our reasoning) | - |
| DRV-037 | SADEV 6-speed sequential, MX-5 Cup retrofit package | 3.455 ring and pinion (the Cup ratios are used with it) | - | - |
| DRV-038 | Mazda NB 6-speed gearbox in place of the 5-speed | - | The 6-speed final drive of the same market (UK 3.636, US 3.909) (with the 5-speed car's final drive the 6-speed is geared short, our reasoning) | - |
| DRV-040 | NC 6-speed ratios in the ND (with the BBR conversion) | BBR conversion set and a different final drive (stated by the maker) | - | - |
| DRV-041 | MFactory final drive 4.57 / 4.44 / 3.9 / 3.3, 1994-2005 | 1.8 (7 inch) differential carrier (stated by the seller) | - | - |
| DRV-043 | 1.8 (7 inch) differential in a 1990-93 1.6 | 1.8 propshaft (the 1.8 shaft is part of a Torsen retrofit on a 1990-93 car); 1.8 half-shafts (the 7 inch axle uses different shafts, our reasoning) | - | Torsen from a 1994-2002 car (fits the 7 inch housing, our reasoning) |
| DRV-048 | 4.44 final drive, ND 2.0 | - | NC gearbox conversion (recommended for that case by the seller) | - |
| DRV-073 | Driveshaft Shop Level 2 half-shafts, 1.8 differential | 1.8 (7 inch) LSD differential (does not fit 1.6, non-LSD or Mazdaspeed cars) | - | - |
| ENG-003 | Flyin' Miata Randall cowl intake V2 (NB) | Left-hand-drive car (the maker says it does not fit right-hand drive, so it does NOT fit a UK car) | - | - |
| ENG-006 | CorkSport cold air intake (ND 2.0, 160 PS) | - | ECU calibration (remap or stand-alone) (the air flow changes, so fuel, ignition and cam timing must be recalibrated to get the gain, our reasoning) | - |
| ENG-014 | Skunk2 Ultra Street intake manifold (NA/NB 1.8) | Throttle body and gasket matched to the 68 mm inlet (a smaller stock bore leaves a step at the inlet; adapter need not confirmed by the seller, our reasoning) | ECU calibration (remap or stand-alone) (the air flow changes, so fuel, ignition and cam timing must be recalibrated to get the gain, our reasoning) | Cams and header (runner tuning only pays when the rest of the engine breathes at the same rpm, our reasoning) |
| ENG-015 | Mazda 'squaretop' intake manifold, non-US 2001-05 (NB 1.8) | - | ECU calibration (remap or stand-alone) (the air flow changes, so fuel, ignition and cam timing must be recalibrated to get the gain, our reasoning) | - |
| ENG-016 | Fab9 Elite intake manifold (NC 2.0) | Bosch 68 mm throttle body (the maker says it is required); ECU calibration (the air-flow scaling changes: 'a tune is strongly recommended') | - | - |
| ENG-017 | Skunk2 Pro Series 64 mm throttle body (NA 1.8) | - | Larger-inlet manifold and cams (on a stock engine the throttle is not the main restriction at full load (theory; measured on the ND in ENG-020), our reasoning) | - |
| ENG-018 | Skunk2 Pro Series 64 mm throttle body (NB 1.8) | - | Larger-inlet manifold and cams (on a stock engine the throttle is not the main restriction at full load (theory; measured on the ND in ENG-020), our reasoning) | - |
| ENG-019 | Bosch 68 mm throttle body (NC, with Fab9 manifold) | Fab9 Elite manifold (the bore must match the manifold inlet); ECU calibration (the electronic throttle and air-flow model must know the new plate area, our reasoning) | - | - |
| ENG-020 | Mazda ND2 60 mm throttle body on an ND1 2.0 | Connector change on the loom (the ND2 unit has a different plug) | - | - |
| ENG-021 | BBR individual throttle bodies (NA/NB) | Aftermarket ECU (sold as plug and play with aftermarket ECUs; the stock air-flow meter is no longer used) | Foam filter or air box (the trumpets are open; road dust wears the engine, our reasoning); Cams (the gain grows when the cam also breathes at high rpm, our reasoning) | - |
| ENG-022 | Jenvey TB45 kit CKMZ01 (NB 1.8) | Aftermarket ECU (the air-flow meter is lost; Jenvey states this for its NC kit, for the NB it is our inference, our reasoning) | Air box or filter (open trumpets, our reasoning) | - |
| ENG-023 | BBR drive-by-wire individual throttle bodies (NC) | ECU remap (the kit runs without the air-flow meter on the stock ECU, so the calibration must change, our reasoning) | BBR cams and 4-1 manifold (the claimed gain is on a tuned engine, our reasoning) | - |
| ENG-024 | Jenvey 45 mm direct-to-head throttle bodies (NC) | Aftermarket ECU (stated by the seller; the standard air box does not fit) | - | - |
| ENG-025 | BBR Super 225 package: cams + ITBs + 4-1 manifold + remap (NC 2.0) | BBR StarChip remap (included in the package) | Uprated valve springs (rev limit up to 7800 rpm, our reasoning) | - |
| ENG-026 | Kelford 203-A camshafts (NA 1.6) | - | ECU calibration (remap or stand-alone) (the air flow changes, so fuel, ignition and cam timing must be recalibrated to get the gain, our reasoning) | - |
| ENG-027 | Kelford 203-B camshafts (NA 1.6) | Hydraulic-lifter head (the maker says hydraulic lifters only) | ECU calibration (remap or stand-alone) (the air flow changes, so fuel, ignition and cam timing must be recalibrated to get the gain, our reasoning); Kelford KVS12 valve springs (recommended by the maker) | - |
| ENG-028 | Piper BP270 Fast Road cams (NA/NB 1.6) | - | ECU calibration (remap or stand-alone) (the air flow changes, so fuel, ignition and cam timing must be recalibrated to get the gain, our reasoning) | - |
| ENG-029 | Piper BP270 Fast Road cams (NA 1.8) | - | ECU calibration (remap or stand-alone) (the air flow changes, so fuel, ignition and cam timing must be recalibrated to get the gain, our reasoning) | - |
| ENG-030 | Piper BP285 Ultimate Road cams (NA 1.8) | - | ECU calibration (remap or stand-alone) (the air flow changes, so fuel, ignition and cam timing must be recalibrated to get the gain, our reasoning); Ported head and throttle bodies (Piper says this profile suits them, our reasoning) | - |
| ENG-031 | Tomei Procam 252/256 (early NB 1.8) | - | ECU calibration (remap or stand-alone) (the air flow changes, so fuel, ignition and cam timing must be recalibrated to get the gain, our reasoning) | - |
| ENG-032 | Tomei Procam 252/256 (late NB 1.8 VVT) | - | ECU calibration (remap or stand-alone) (the air flow changes, so fuel, ignition and cam timing must be recalibrated to get the gain, our reasoning) | - |
| ENG-033 | BBR Super 200 camshafts (NC 2.0) | ECU remap (the quoted result is 'with a suitable ECU remap') | BBR 4-1 manifold and intake (part of the quoted result, our reasoning) | - |
| ENG-034 | BBR Super 175 camshafts (NC 1.8) | ECU remap (sold for use with a recalibration, our reasoning) | ECU calibration (remap or stand-alone) (the air flow changes, so fuel, ignition and cam timing must be recalibrated to get the gain, our reasoning) | - |
| ENG-035 | BBR Super 200 package: cams + 4-1 manifold + filter + remap (NC 2.0) | BBR StarChip ECU remap (included in the kit) (listed by the maker as a component of the package) | - | - |
| ENG-036 | BBR Super 175 package: cams + 4-1 manifold + filter + remap (NC 1.8) | BBR StarChip ECU remap (included in the kit) (listed by the maker as a component of the package) | - | - |
| ENG-037 | Kelford 211-B camshafts (NC 2.0) | - | ECU calibration (remap or stand-alone) (the air flow changes, so fuel, ignition and cam timing must be recalibrated to get the gain, our reasoning) | - |
| ENG-038 | BBR SkyActiv camshafts, Super 200 profile (ND 2.0, 160 PS) | BBR valve springs (included) (the stock springs leave only 0.45 mm of extra lift); ECU remap (the 195 bhp figure needs it) | ECU calibration (remap or stand-alone) (the air flow changes, so fuel, ignition and cam timing must be recalibrated to get the gain, our reasoning) | - |
| ENG-039 | BBR SkyActiv camshafts, Super 220 profile (ND 2.0, 184 PS) | BBR valve springs (included) (required and included) | ECU calibration (remap or stand-alone) (the air flow changes, so fuel, ignition and cam timing must be recalibrated to get the gain, our reasoning) | - |
| ENG-040 | BBR Super 200 package: cams + 4-1 + intake + remap (ND 2.0, 160 PS) | BBR StarChip ECU remap (included in the kit) (listed by the maker as a component of the package) | - | - |
| ENG-041 | BBR Super 220 package: cams + 4-1 + intake + remap (ND 2.0, 184 PS) | BBR StarChip ECU remap (included in the kit) (listed by the maker as a component of the package) | - | - |
| ENG-043 | Dual valve springs with titanium retainers (NA/NB 1.8) | NB valve keepers on an NA head (stated by the maker) | - | High-lift cams (only then is the lift room used, our reasoning) |
| ENG-044 | BBR valve springs (NC) | - | Fit them when lift rises by more than 1.5 mm or for high rpm (stated by the maker) | - |
| ENG-046 | Flyin' Miata 1 mm oversize Inconel exhaust valve (NA/NB 1.8) | Valve seat machining (the seat must match the 1 mm larger head, our reasoning) | - | Turbocharging (the heat resistance is needed mainly there, our reasoning) |
| ENG-047 | Ported 1999 (NB) head on a race engine with stock cams | Head gasket set and valve job (the head is off and the seats are cut, our reasoning) | ECU calibration (remap or stand-alone) (the air flow changes, so fuel, ignition and cam timing must be recalibrated to get the gain, our reasoning); Cams with more lift (full porting pays with race cams or boost, our reasoning) | - |
| ENG-048 | Cosworth CNC big valve head (MZR 2.0, NC) | Cams and calibration to use the flow (larger ports slow the gas at low rpm, our reasoning) | - | - |
| ENG-049 | Ported ND2 head and ND2 manifold with BBR cams on an ND1 2.0 | ECU calibration (remap or stand-alone) (the air flow changes, so fuel, ignition and cam timing must be recalibrated to get the gain, our reasoning) | - | - |
| ENG-050 | Racing Beat 4-1 header (NB 1.8) | Manual gearbox (stated by the seller) | ECU calibration (remap or stand-alone) (the air flow changes, so fuel, ignition and cam timing must be recalibrated to get the gain, our reasoning) | - |
| ENG-051 | Fujitsubo Super Ex header (NA 1.6) | 5-speed manual car (stated by the seller) | - | - |
| ENG-053 | BBR 4-1 catted manifold (NC) | - | ECU calibration (remap or stand-alone) (the air flow changes, so fuel, ignition and cam timing must be recalibrated to get the gain, our reasoning) | - |
| ENG-054 | BBR 4-1 de-cat manifold (NC) | - | ECU calibration (remap or stand-alone) (the air flow changes, so fuel, ignition and cam timing must be recalibrated to get the gain, our reasoning) | - |
| ENG-055 | BBR 4-1 manifold (ND 2.0) | - | ECU calibration (remap or stand-alone) (the air flow changes, so fuel, ignition and cam timing must be recalibrated to get the gain, our reasoning) | - |
| ENG-056 | BBR Super 200 package: 4-1 + intake + filter + remap, no cams (ND 2.0, 184 PS) | BBR StarChip ECU remap (included in the kit) (listed by the maker as a component of the package) | - | - |
| ENG-057 | RoadsterSport Max Torque 4-2-1 header (ND 2.0) | - | ECU calibration (remap or stand-alone) (the air flow changes, so fuel, ignition and cam timing must be recalibrated to get the gain, our reasoning) | - |
| ENG-058 | Flyin' Miata 300-cell cat (NA 1.6) | - | Emissions check (a non-approved cat can fail the MOT emissions test, our reasoning) | - |
| ENG-059 | Flyin' Miata 300-cell cat (NA 1.8) | Aftermarket exhaust on UK cars from 1996 (P registration) (their stock cat is 475 mm long instead of 440 mm) | - | - |
| ENG-060 | Flyin' Miata 2.25 in midpipe and cat (NB) | - | Emissions check (a non-approved cat can fail the MOT emissions test, our reasoning) | - |
| ENG-061 | Flyin' Miata downpipe and cat (NB factory turbo) | Stock turbocharger (the maker says stock turbo only) | Matching Mazdaspeed exhaust (the gain is for both) | - |
| ENG-065 | Flyin' Miata high-flow midpipe with cat (ND) | Manual gearbox (does not fit automatics) | - | - |
| ENG-071 | Flyin' Miata exhaust and midpipe (NB factory turbo) | - | Flyin' Miata downpipe (the power figure is for both) | - |
| ENG-074 | RoadsterSport double-resonator midpipe, no cat (NC) | Manual gearbox (stated by the seller) | - | - |
| ENG-075 | Good-Win street header, midpipe and silencer (NC 2.0) | - | ECU calibration (remap or stand-alone) (the air flow changes, so fuel, ignition and cam timing must be recalibrated to get the gain, our reasoning) | - |
| ENG-101 | BBR Turbo, original Mazda UK dealer conversion (Mk1 1.6) | Piggyback ECU (BBR Interceptor) (the original ECU cannot control on-boost fuelling) | Uprated clutch (torque 54 % above stock; our advice, neither source mentions a clutch, our reasoning) | - |
| ENG-102 | BBR Anniversary Phase One turbo (Mk1/Mk2 1.6) | Larger injectors (included in the kit); Piggyback or standalone ECU (included as BBR Interceptor 2010) | Uprated clutch (175 lb.ft against about 100 lb.ft stock; our advice, BBR does not mention a clutch, our reasoning) | - |
| ENG-103 | Flyin' Miata Stage 1 turbo (1990-93 1.6) | New clutch (the maker says one is needed); Larger radiator for track use or hot climates (the maker says such cars will require it; this simulator is track use) | Coolant reroute and oil cooler (our advice for track use; the maker names only the radiator, our reasoning) | Larger injectors and a standalone ECU (removes the injector limit, our reasoning) |
| ENG-104 | Flyin' Miata Stage 1 turbo (1994-95 1.8) | New clutch (the maker says one is needed); Larger radiator for track use or hot climates (the maker says such cars will require it; this simulator is track use) | Coolant reroute and oil cooler (our advice for track use; the maker names only the radiator, our reasoning) | Larger injectors and a standalone ECU (removes the injector limit, our reasoning) |
| ENG-105 | Flyin' Miata Stage 1 turbo (1999-00 1.8) | New clutch (the maker says one is needed); Larger radiator for track use or hot climates (the maker says such cars will require it; this simulator is track use); Aluminium washer bottle relocation kit on cars with ABS (the maker says it is needed) | Coolant reroute and oil cooler (our advice for track use; the maker names only the radiator, our reasoning) | Larger injectors and a standalone ECU (removes the injector limit, our reasoning) |
| ENG-106 | Flyin' Miata Stage 1 turbo (2001-02 1.8 VVT) | New clutch (the maker says one is needed); Larger radiator for track use or hot climates (the maker says such cars will require it; this simulator is track use); Aluminium washer bottle relocation kit on cars with ABS (the maker says it is needed) | Coolant reroute and oil cooler (our advice for track use; the maker names only the radiator, our reasoning) | Larger injectors and a standalone ECU (removes the injector limit, our reasoning) |
| ENG-107 | BBR Stage One turbo (NC 2.0) | BBR StarChip EcuTek calibration (in the maker's parts list and included in this price); Larger injectors (included in the kit) | Uprated clutch before raising boost (the standard clutch is the limiting factor) | - |
| ENG-108 | BBR Stage One turbo (NC 1.8) | BBR StarChip EcuTek calibration (in the maker's parts list and included in this price); Larger injectors (included in the kit) | Uprated clutch before raising boost (the standard clutch is the limiting factor) | - |
| ENG-109 | BBR Stage Two turbo (NC 2.0) | BBR StarChip EcuTek calibration (in the maker's parts list and included in this price); Uprated clutch (included in the kit (BBR Twin Friction)); Exhaust centre section and Super Sport rear silencer, K&N filter, iridium plugs (included in the kit; the printed figures are made with them) | Oil cooler and larger radiator for track use (heat rejection, our reasoning); Forged pistons and rods above 10 psi (BBR keeps boost below 10 psi on the standard engine) | - |
| ENG-110 | BBR Stage Two turbo (NC 1.8) | BBR StarChip EcuTek calibration (in the maker's parts list and included in this price); Uprated clutch (included in the kit (BBR Twin Friction)); Exhaust centre section and Super Sport rear silencer, K&N filter, iridium plugs (included in the kit; the printed figures are made with them) | Oil cooler and larger radiator for track use (heat rejection, our reasoning); Forged pistons and rods above 10 psi (BBR keeps boost below 10 psi on the standard engine) | - |
| ENG-111 | Flyin' Miata Stage 1 turbo (NC 2.0) | Calibration supplied with the kit (supplied with the kit, made by Calibrated Success; it only has to be loaded) | Stay at 8 psi on 2006-08 cars and automatics (cast engine internals); Larger turbine housing (0.86 A/R) for track use (less stress on the cooling system); Uprated clutch (our advice: BBR calls the standard NC clutch the limit at 225 lb.ft (ENG-107), our reasoning) | - |
| ENG-112 | BBR Stage 1 twin-scroll turbo (ND 2.0) | BBR StarChip EcuTek RaceRom calibration (in the maker's parts list and included in this price); Keep boost under 7 psi and torque near 230 ft-lb (standard clutch and rods) | Oil cooler for track use (heat rejection, our reasoning) | Electronic boost control (£195 option of the maker; it holds the torque curve flat) |
| ENG-113 | BBR Stage 1 twin-scroll turbo (ND 1.5) | BBR StarChip EcuTek RaceRom calibration (in the maker's parts list and included in this price); Standard-size battery (type 159) (not included in the self-install kit, says the maker) | Oil cooler for track use (heat rejection, our reasoning) | Electronic boost control (£195 option of the maker; it holds the torque curve flat) |
| ENG-114 | BBR Stage 1 turbo (ND2 2.0 184 PS) | ND2 StarChip ECU calibration (needed for the printed figures; £695 ex VAT on top of the hardware price); Lower the rev limiter to 7000 rpm (standard fuel system delivery limit) | - | Forge Motorsport intercooler (lower charge temperature on track) |
| ENG-120 | Track Dog Racing Rotrex supercharger (90-93 1.6) | Larger injectors and fuel pump (the stock ones do not flow enough; 335 cc injectors and a 255 lph pump are in the listed kit configuration); Fuel management (fuel card or standalone ECU) (required by the maker; fuel cards are in the price); Uprated clutch (stock clutch cannot hold the torque) | Forged internals above 10/11 psi (the maker's later (2020) advice; both tested settings, 12 and 13 psi, are above it); Boost and air-fuel gauges (monitoring, our reasoning); 4-1 header, connecting pipe and silencer (Racing Beat) (fitted on the test car: needed for the printed figure, not in the kit) | - |
| ENG-121 | Track Dog Racing Rotrex supercharger (94-97 1.8) | Larger injectors and fuel pump (the stock ones do not flow enough; 335 cc injectors and a 255 lph pump are in the listed kit configuration); Fuel management (fuel card or standalone ECU) (required by the maker; not in the listed kit configuration); Uprated clutch (stock clutch cannot hold the torque) | Forged internals above 10/11 psi (the maker's later (2020) advice; the tested 11 psi is at the edge, 13 psi above it); Boost and air-fuel gauges (monitoring, our reasoning); 4-1 header, mid-pipe and silencer (Racing Beat) (fitted on the test car: needed for the printed figure, not in the kit) | - |
| ENG-122 | Track Dog Racing Rotrex supercharger (99-00 1.8) | Larger injectors and fuel pump (the stock ones do not flow enough; 335 cc injectors and a 255 lph pump are in the listed kit configuration); Fuel management (fuel card or standalone ECU) (required by the maker; not in the listed kit configuration); Uprated clutch (stock clutch cannot hold the torque) | Forged internals above 10/11 psi (the maker's 2020 advice; the tested 10 and 11 psi are at its edge); Boost and air-fuel gauges (monitoring, our reasoning); 4-1 header (Racing Beat), mid-pipe (RoadsterSport) and silencer (Racing Beat) (fitted on the test car: needed for the printed figure, not in the kit) | - |
| ENG-123 | Jackson Racing M45 supercharger with TDR intercooler (NB 1.8, 1999) | Fuel and timing card and larger fuel pump (fitted on the test car) | TDR air-to-air intercooler (fitted on the test car: needed for the printed figure); JRSC header, Goodwin mid-pipe and Racing Beat silencer (fitted on the test car: needed for the printed figure); Uprated clutch (our advice; the page does not mention one, our reasoning) | - |
| ENG-124 | Moss MP62 supercharger with TDR boost upgrade (NB 1.8, 1999) | Larger injectors, fuel and timing control (part of the tested system); Improved belt tensioner (needed with the small pulley) | TDR air-to-air intercooler (fitted on the test car: needed for the printed figure); JRSC header, Goodwin mid-pipe and Racing Beat silencer (fitted on the test car: needed for the printed figure); Uprated clutch (our advice; the page says this power is not hard on the drive train, our reasoning) | - |
| ENG-125 | Kraftwerks Rotrex supercharger (NB 1.8) | Injectors, 350 cc/min (listed with the kit) | Uprated clutch (our advice; 150 lb-ft is about 26 % above stock, our reasoning) | - |
| ENG-126 | BBR Stage One Rotrex supercharger (NC 1.8 and 2.0) | BBR StarChip EcuTek calibration (in the maker's parts list and included in this price); Tubular exhaust manifold (the maker requires an aftermarket sports manifold (its 4-1 advised, ENG-053 or 054); not in the kit); Larger injectors (included) | - | - |
| ENG-127 | BBR Stage Two Rotrex supercharger (NC 1.8 and 2.0) | BBR StarChip EcuTek calibration (in the maker's parts list and included in this price); Tubular exhaust manifold (the maker requires an aftermarket sports manifold (its 4-1 advised, ENG-053 or 054); not in the kit) | 2.5 inch exhaust and stage one clutch (recommended at this power); Forged engine for 400+ bhp (stock engine limit) | - |
| ENG-128 | Kraftwerks Rotrex supercharger without tune (NC 2.0) | EcuTek or other tune (this kit is sold without one) | Uprated clutch (the seller recommends one) | - |
| ENG-129 | Cosworth Eaton MP62 supercharger (NC 2.0, 2005-08) | ECU recalibration and fuelling (more air than the stock map covers, our reasoning) | Uprated clutch (our advice for +50 % power; not in the excerpts, our reasoning) | - |
| ENG-130 | BBR Stage One Rotrex supercharger (ND 2.0, 2015-2019) | BBR StarChip EcuTek calibration (in the maker's parts list and included in this price) | - | Forge Motorsport intercooler (£450 ex VAT more; for track use) |
| ENG-131 | BBR Stage Two Rotrex supercharger (ND 2.0, 2015-2019) | BBR StarChip EcuTek calibration (in the maker's parts list and included in this price); 4-1 manifold, 2.5 inch centre section with sports catalyst, Grand Tourer silencer (included in the kit; the gain over Stage One comes from it) | Uprated clutch for track use (torque close to the stated clutch limit, our reasoning) | Forge Motorsport intercooler (£450 ex VAT more; for track use) |
| ENG-132 | BBR Stage One Rotrex supercharger (ND2 184 PS) | ND2 StarChip ECU calibration (needed for the printed figures; £695 ex VAT on top of the hardware price); Rev limiter at 7000 rpm (standard fuel system delivery limit) | - | Forge Motorsport intercooler (£450 ex VAT more; for track use) |
| ENG-133 | BBR Stage Two Rotrex supercharger (ND2 184 PS) | Port injection and its ECU (included; it removes the direct-injection limit); ND2 StarChip calibration (300 bhp) (needed for the printed figures; £695 ex VAT on top of the hardware price); 2.5 inch exhaust (the maker requires it at this power; not in the kit); Solid flywheel conversion and stage one clutch (the maker requires both for extreme or track use) | Forged internals above 300 bhp (standard internals) | - |
| ENG-134 | HKS GT2 Supercharger Pro Kit (ND 2.0) | ECU recalibration (not included in the kit) | Uprated clutch (215 ft-lb at the wheels is about BBR's 240 lb.ft clutch limit at the crank, our reasoning) | - |
| ENG-135 | Edelbrock E-Force TVS R900 supercharger (ND 2.0, 2016-18) | ECU calibration (the two retailers describe one version with a tune (1554) and one without (15540), our reasoning) | Uprated clutch (our advice; not in the excerpts, our reasoning) | - |
| ENG-140 | Flyin' Miata 15 inch front-mount intercooler (1990-97) | A turbo or supercharger (no function on a naturally aspirated engine, our reasoning) | Radiator in good condition or uprated (the core blocks part of the radiator air, our reasoning) | - |
| ENG-141 | Flyin' Miata 15 inch front-mount intercooler (1999-05) | A turbo or supercharger (no function on a naturally aspirated engine, our reasoning) | Radiator in good condition or uprated (the core blocks part of the radiator air, our reasoning) | - |
| ENG-142 | Flyin' Miata intercooler upgrade (Mazdaspeed NB) | Stock pipes trimmed (maker's instruction) | - | Boost controller, downpipe (bolt-ons take the car from about 155 to about 200 whp) |
| ENG-143 | TDR intercooler system for Rotrex cars (NA 1.8) | Rotrex supercharger kit (designed for it) | - | - |
| ENG-144 | SpeedZone bar-and-plate intercooler (NC 2.0 turbo) | A turbo or supercharger (no function on a naturally aspirated engine, our reasoning); Matching pipework (bare cooler and brackets, our reasoning) | Radiator in good condition or uprated (the core blocks part of the radiator air, our reasoning) | - |
| ENG-145 | Forge Motorsport track intercooler option (ND BBR kits) | BBR turbo or supercharger kit (an option of BBR's ND1 supercharger and ND2 turbo kits) | - | - |
| ENG-150 | Flyin' Miata/Wiseco forged turbo pistons (B6 1.6) | Block bored to 79 mm (1 mm over the stock bore, our reasoning); ECU calibration (1639 cc and 9:1 instead of 1597 cc and 9.4:1, and any added boost, our reasoning) | Forged rods (the maker recommends its Carrillo rods with them (ENG-160)) | - |
| ENG-151 | Flyin' Miata/Wiseco forged turbo pistons (BP 1.8) | Block bored to 84 mm (1 mm over the stock bore, our reasoning); ECU calibration (1884 cc instead of 1839 cc, and any added boost, our reasoning) | Forged rods (the maker recommends its Carrillo rods with them (ENG-160)) | - |
| ENG-152 | Supertech P4-MA84-CR9 forged pistons (BP 1.8) | Block bored to 84 mm (oversize piston, our reasoning); ECU calibration (oversize bore, on the NB also a lower ratio (9.5 to 9:1), and any added boost, our reasoning) | Forged rods (our advice; the excerpt covers pistons only, our reasoning) | - |
| ENG-153 | Supertech forged piston and H-beam rod kit (NC2 2.0) | NC2 crankshaft in a 2006-08 engine (the kit is made for the later rods and crank, our reasoning); ECU calibration (the ratio of the kit is not visible, so the map must be checked, our reasoning) | - | - |
| ENG-154 | BBR SKYACTIV-G forged low-compression pistons (ND 2.0) | ECU calibration (ratio lowered from 13 to 11.5:1, our reasoning) | BBR forged rods (the stock rods fail first) | - |
| ENG-155 | BBR SKYACTIV-G forged piston and rod set, 11.5:1 (ND 2.0) | ECU calibration (ratio lowered from 13 to 11.5:1, our reasoning) | NC gearbox conversion once torque exceeds the ND clutch limit (240 lb.ft) (BBR: a stronger clutch alone ends in gearbox failure) | - |
| ENG-156 | Flyin' Miata/Wiseco 11.0:1 naturally aspirated pistons (1.6 and 1.8) | Programmable ECU and high-octane fuel (ignition must be mapped for the ratio, our reasoning) | - | - |
| ENG-157 | Supertech 11:1 forged pistons (BP 1.8) | Block bored to 84 mm (oversize piston, our reasoning); Programmable ECU (ignition map, our reasoning) | Check valve-to-piston clearance (raised dome, our reasoning) | - |
| ENG-158 | Mahle Spec MX-5 forged pistons (NC 2.0) | Bore matched to the piston (0.003 inch over the standard bore) | - | - |
| ENG-160 | Carrillo Super A connecting rods (NA/NB 1.6 and 1.8) | New rod bearings (engine rebuild practice, our reasoning) | Forged pistons (sold as a pair for boost) | - |
| ENG-161 | Pauter connecting rods (Mazda Motorsports, NA/NB) | New rod bearings (engine rebuild practice, our reasoning) | - | - |
| ENG-162 | Eagle CRS5233M3D H-beam rods (NA/NB) | New rod bearings (engine rebuild practice, our reasoning) | Forged pistons for boost (our advice; the page covers rods only, our reasoning) | - |
| ENG-163 | Manley H-beam rods 14011-4 (NA/NB) | New rod bearings (engine rebuild practice, our reasoning) | - | - |
| ENG-164 | Mazda forged rods from the late NC (NC 1.8 and 2.0) | Matching crankshaft (NC1 and NC2 parts do not mix freely); New rod bearings (engine rebuild practice, our reasoning) | - | - |
| ENG-165 | BBR SKYACTIV-G forged connecting rods (ND 2.0) | New rod bearings (engine rebuild practice, our reasoning) | Low-compression pistons for higher boost (sold as a set) | - |
| ENG-170 | Mazda forged steel crankshaft from the later NC (NC 2.0) | NC2 connecting rods in a 2006-08 engine (stated by the seller) | - | - |
| ENG-171 | ATI Super Damper kit (NA/NB 1.8, 1996-05) | Trigger wheel (included, needed to run); Timing wheel with the FM Stage 1 turbo (sold separately) | - | - |
| ENG-184 | Motorsport Electronics ME221 plug-in ECU (NA 1989-95) | Intake air temperature sensor if the air flow meter is removed (needed for speed-density fuelling) | Dyno mapping for the actual build (the ECU comes with base maps developed on a rolling road for standard and turbo engines; another build needs its own); Wideband oxygen sensor (mapping, our reasoning); Variable throttle position sensor on the 1.6 (the 1.6 has only a switch; the seller suggests a sensor) | Boost control solenoid (closed-loop boost, our reasoning) |
| ENG-185 | Motorsport Electronics ME221 plug-in ECU (NB 1999-00) | Stock intake air temperature sensor relocated, if the air flow meter is removed (no new sensor: the stock one is used, moved to the plenum with a turbo or supercharger) | Dyno mapping for the actual build (the ECU comes with base maps developed on a rolling road for standard and turbo engines; another build needs its own); Wideband oxygen sensor (mapping, our reasoning) | Boost control solenoid (closed-loop boost, our reasoning) |
| ENG-186 | Motorsport Electronics ME221 plug-in ECU (NB 2001-05 VVT) | Intake air temperature sensor if the air flow meter is removed (the seller says one must be installed then; £20 ex VAT option) | Dyno mapping for the actual build (the ECU comes with base maps developed on a rolling road for standard and turbo engines; another build needs its own); Wideband oxygen sensor (mapping, our reasoning) | Boost control solenoid (closed-loop boost, our reasoning) |
| ENG-187 | AMP EFI plug-and-play ECU (NA/NB, manual) | Dyno mapping (the pre-loaded base map is only meant to help the engine start) | - | Boost control solenoid kit (closed-loop boost control); Intake air temperature sensor kit (only if the air flow meter is removed) |
| ENG-188 | Link MX5Link plug-in ECU (NB 1998-2000 1.8) | Dyno mapping (a standalone ECU needs a map for the actual engine; what map it ships with is not in the excerpt, our reasoning) | - | - |
| ENG-189 | Motorsport Electronics ME442 (NC) | Dyno mapping (a standalone ECU needs a map for the actual engine; what map it ships with is not in the excerpt, our reasoning) | - | - |
| ENG-190 | Raised rev limit on the BP 1.8 (949 Racing build guidance) | Standalone ECU (to move the limiter, our reasoning); Stronger valve springs (NB valves float at about 7800 rpm); Forged rods above about 7800 rpm (stock rods deform) | Billet oil pump gears and a good damper (Flyin' Miata: above 280 hp the stock damper is overwhelmed and the oil pump gears can crack); Oil cooler (oil temperature at sustained speed, our reasoning); Billet crank for sustained 8500 rpm or 350 whp (workshop advice) | - |
| ENG-191 | BBR Super 225 raised limiter (NC 2.0) | Camshafts, throttle bodies, 4-1 manifold and ECU remap (parts of the package) | - | - |
| ENG-192 | BBR Super 220 raised limiter (ND2 184 PS) | Camshafts with stronger conical valve springs (part of the package); ECU remap (part of the package); 4-1 manifold, cold air intake and filter (parts of the package) | - | - |
| ENG-193 | 2.5 Duratec HE crate engine (NC) | Check which NC parts must be moved over (sump, front pulley, accessories) (our advice: a crate engine comes without the car-specific parts; the page only says "almost a direct swap", our reasoning); ECU calibration (larger engine, our reasoning) | Camshafts (BBR's minimum specification); Uprated clutch (15-20 % more torque, our reasoning) | - |
| ENG-194 | Owner-built 2.5 swap with cam (NC 2.0, 2014 car) | ECU calibration (larger engine, our reasoning) | Camshafts (the standard 2.5 cam stops at about 6000 rpm) | - |
| ENG-195 | Maruha 2.1 litre long-stroke kit (BP 1.8) | Block bored for the pistons (2.1 litres with an 89 mm stroke needs about 86.7 mm bore, our reasoning); Standalone ECU (more air than the stock map covers, our reasoning) | Larger injectors, cams and head work (to feed the displacement, our reasoning) | - |
| ENG-196 | 1.6 to 1.8 engine conversion (Flyin' Miata kit) | Donor 1.8 engine (the kit holds only adapters, our reasoning); Throttle body adapter and cam angle sensor wiring (the parts in the kit) | Standalone ECU for a VVT engine (the 1.6 computer does not control VVT, our reasoning) | - |
| SUS-001 | Flyin' Miata spring set (NA) | - | Dampers matched to the rate (stock shocks cannot control these rates); Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-002 | Racing Beat lowering springs (NA 1.8) | - | Uprated dampers (worn dampers cannot control a stiffer spring); Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-003 | Flyin' Miata spring set (NB) | - | Dampers matched to the rate (stock shocks cannot control these rates); Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-004 | Eibach Pro-Kit (NB) | - | Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-005 | Flyin' Miata spring set V2 (NC) | - | Dampers matched to the rate (not recommended with stock shocks); Softer or stock rear anti-roll bar (rear springs already add rear roll stiffness); Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-006 | I.L.Motorsport / Eibach 45 mm sport springs (NC) | Not with factory Bilstein dampers (listing excludes them) | Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning); Rear toe arms with more range (lowered NC links give too much toe-in) | - |
| SUS-007 | BBR high performance springs (ND) | - | Headlight levelling rod (ND1) (lowering disturbs the auto-levelling sensor); Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-008 | Swift Spec-R springs (ND) | - | Headlight levelling kit (2016+ cars need it after lowering); Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-009 | Flyin' Miata spring set (ND) | New dampers unless 2016-17 soft top with Bilsteins (other factory dampers cannot control these springs) | Softer rear bump stops (MCU) (keeps progressive contact at lower height); Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-010 | Eibach Pro-Kit (ND) | Headlight levelling kit (required on 2016+ cars after lowering) | Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-011 | Koni Sport (NA) | - | Bump stops that suit the drop (travel is lost when lowering, our reasoning) | Stiffer springs (the rebound range is meant to cover them) |
| SUS-012 | Koni Sport (NB) | - | Bump stops that suit the drop (travel is lost when lowering, our reasoning) | Stiffer springs (the rebound range is meant to cover them) |
| SUS-013 | Koni Sport (NC) | - | Bump stops that suit the drop (travel is lost when lowering, our reasoning) | Stiffer springs (the rebound range is meant to cover them) |
| SUS-014 | Koni Sport (ND) | - | Bump stops that suit the drop (travel is lost when lowering, our reasoning) | Stiffer springs (the rebound range is meant to cover them) |
| SUS-015 | MeisterR Sport-Z coilovers (NA/NB) | - | Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-016 | MeisterR ZetaCRD coilovers (NA/NB) | - | Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | Adjustable drop links (removes anti-roll bar preload after lowering, our reasoning) |
| SUS-017 | MeisterR ZetaRace coilovers (NA/NB) | - | Four-wheel alignment after settling (maker's fitting advice); Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-018 | Flyin' Miata Fox coilovers (NA) | - | Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-019 | Flyin' Miata Fox coilovers (NB) | - | Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-020 | Öhlins Road & Track (NA/NB) | - | Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-021 | MeisterR Sport-Z coilovers (NC) | - | Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-022 | MeisterR ZetaRace coilovers (NC) | - | Four-wheel alignment after settling (maker's fitting advice); Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-023 | Öhlins Road & Track (NC) | - | Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-024 | Flyin' Miata Fox coilovers (NC) | - | Less rear anti-roll bar (rear springs carry more of the roll stiffness); Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-025 | MeisterR ZetaSport coilovers (ND) | - | Four-wheel alignment after settling (maker's fitting advice); Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-026 | MeisterR ZetaRace coilovers (ND) | - | Four-wheel alignment after settling (maker's fitting advice); Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-027 | Öhlins Road & Track (ND) | Factory top mounts (not included in the kit) | Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-028 | Koni GTS coilovers (ND) | - | Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-029 | Bilstein B14 PSS coilovers (ND) | - | Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-030 | Flyin' Miata Fox coilovers (ND) | - | Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-031 | Tein Mono Sport coilovers (ND) | - | Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-032 | Flyin' Miata anti-roll bars (NA 1.6) | - | - | Adjustable drop links (zero bar preload at ride height, our reasoning) |
| SUS-033 | Flyin' Miata anti-roll bars (NA 1.8) | - | - | Adjustable drop links (zero bar preload at ride height, our reasoning) |
| SUS-034 | Racing Beat front solid anti-roll bar (NA 1.8) | - | - | Adjustable drop links (zero bar preload at ride height, our reasoning) |
| SUS-035 | Racing Beat rear solid anti-roll bar (NA/NB to 2000) | - | Matching larger front bar (maker sells it as a set for balance, our reasoning) | Adjustable drop links (zero bar preload at ride height, our reasoning) |
| SUS-036 | Flyin' Miata anti-roll bars (NB) | - | - | Adjustable drop links (zero bar preload at ride height, our reasoning) |
| SUS-037 | Racing Beat front tubular anti-roll bar (NB, 2001-05 only) | - | - | Adjustable drop links (zero bar preload at ride height, our reasoning) |
| SUS-038 | Racing Beat front tubular anti-roll bar (NC) | - | - | Adjustable drop links (zero bar preload at ride height, our reasoning) |
| SUS-039 | Racing Beat rear tubular anti-roll bar (NC) | - | - | Adjustable drop links (zero bar preload at ride height, our reasoning) |
| SUS-040 | Flyin' Miata anti-roll bars (NC) | - | - | Adjustable drop links (zero bar preload at ride height, our reasoning) |
| SUS-041 | Whiteline anti-roll bar kit (NC) | - | - | Adjustable drop links (zero bar preload at ride height, our reasoning) |
| SUS-042 | Flyin' Miata anti-roll bars (ND) | - | - | Adjustable drop links (zero bar preload at ride height, our reasoning) |
| SUS-043 | Racing Beat anti-roll bars (ND) | - | - | Adjustable drop links (zero bar preload at ride height, our reasoning) |
| SUS-044 | Eibach Anti-Roll Kit (ND) | - | - | Adjustable drop links (zero bar preload at ride height, our reasoning) |
| SUS-045 | Whiteline anti-roll bar kit (ND) | - | - | Adjustable drop links (zero bar preload at ride height, our reasoning) |
| SUS-046 | Cusco 14 mm rear anti-roll bar (ND) | - | - | Adjustable drop links (zero bar preload at ride height, our reasoning) |
| SUS-047 | Racing Beat adjustable drop links (NA all, NB rear) | - | - | Corner weighting (preload acts like a cross-weight change, our reasoning) |
| SUS-048 | Racing Beat adjustable front drop links (NB) | - | - | Corner weighting (preload acts like a cross-weight change, our reasoning) |
| SUS-049 | Flyin' Miata adjustable end links (NB, NC, ND front) | - | - | Corner weighting (preload acts like a cross-weight change, our reasoning) |
| SUS-050 | Cobalt heim-joint drop links (NC front) | - | - | Corner weighting (preload acts like a cross-weight change, our reasoning) |
| SUS-051 | Flyin' Miata adjustable end links (ND rear) | - | - | Corner weighting (preload acts like a cross-weight change, our reasoning) |
| SUS-052 | SuperPro complete polyurethane bush kit (NA/NB) | - | Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-053 | PolyBush front suspension kit (NB) | - | Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-054 | Powerflex front lower arm front bush (NC) | - | Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-055 | Powerflex Road Series front lower arm front bush (ND) | - | Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-056 | Flyin' Miata sealed spherical control arm bearings (NA/NB) | - | Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-057 | Mazda Motorsports offset Delrin front upper arm bushes (NC) | - | Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-058 | SPL spherical front lower arm bush kit (ND) | - | Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-059 | Cybul adjustable front upper arms (NA/NB) | - | Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-060 | AWR adjustable rear upper arms (NA/NB) | Outer bush NA01-34-490 (cam bolt is larger than the OEM bolt); Your old upper arms in exchange, or $80.00 more (the arms are modified originals) | Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-061 | Destroy or Die front lower arms with super knuckles (NC) | NA/NB lower ball joints (not in the kit); Extended tie rods (needed when the track is widened) | Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-062 | SPL rear upper camber arms (ND) | - | Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-063 | Flyin' Miata rear shock mounts (NA) | Aftermarket bump stops (not compatible with stock bump stops) | - | - |
| SUS-067 | DIFtech front top hats for Penske 8300 (ND) | Penske 8300 coilovers (made for that damper) | - | - |
| SUS-068 | SPC camber/caster/toe bolts (NA/NB) | - | Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-069 | Powerflex camber-adjustable front upper bush (NC) | - | Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-070 | SuperPro double-offset front upper bushes (NC) | - | Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-071 | Flyin' Miata offset knuckle bushes (ND) | - | Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-072 | Powerflex camber-adjustable front upper bush (ND) | - | Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-073 | SuperPro alignment bush kit (NA) | - | Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-074 | SPC camber/caster bolts used for caster (NB) | - | Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-075 | Eibach Pro-Alignment kit (NC) | - | Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-076 | Paco eccentric lock alignment bolts (NA/NB) | - | Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-077 | SPL eccentric toe lockout (NC) | Adjustable rear toe arms (toe cannot be set once the eccentric is removed) | Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-078 | SPL rear toe arms with eccentric lockout (ND) | - | Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-079 | Destroy or Die front super knuckles (NA/NB) | Height-adjustable coilovers (the drop raises the car and must be compensated) | Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-080 | Whiteline front camber correction kit (NC) | - | Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-081 | Mazda R-package tie rod ends (NA/NB) | - | Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-082 | SPL bump-steer-adjustable tie rod ends (NA/NB manual rack) | Manual rack, or the power-rack version (de-powered racks need the NAPS or NBPS kit) | Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-083 | SPL rear toe arms, bump-steer adjustable (NC) | - | Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-084 | SPL rear upper traction arms (ND) | - | Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| SUS-085 | Flyin' Miata extended lower ball joints (NA/NB) | - | Four-wheel alignment (ride height or arm length changes camber and toe, our reasoning) | - |
| WHT-001 | Kogeki 15x7 flow-formed wheel (NA/NB) | - | Alignment check (offset, width and tyre radius change the clearance and scrub, our reasoning) | Centring rings (easier fitting only: the wheel centres on the taper of the lug nuts) |
| WHT-002 | Enkei RPF1 15x7 +35 (NA, NB, ND) | Lug nuts for these wheels (not included with the wheel, says the shop) | Test fit over the brakes (ND) (15in barrel is close to the ND calipers, our reasoning); Alignment check (offset, width and tyre radius change the clearance and scrub, our reasoning) | Centring rings (sold separately at this shop; the wheel's bore is not printed there. Flyin' Miata calls rings unnecessary on its 67.1 mm bore wheels) |
| WHT-003 | Kogeki 17x8 flow-formed wheel (NC) | - | Alignment check (offset, width and tyre radius change the clearance and scrub, our reasoning) | Centring rings (engineering judgement: easier fitting; no page read covers this wheel's bore on this car, our reasoning) |
| WHT-004 | Kogeki 17x8 flow-formed wheel (ND) | 5 mm spacer and longer studs with the factory Brembo brakes (caliper clearance) | Alignment check (offset, width and tyre radius change the clearance and scrub, our reasoning) | Centring rings (easier fitting only: Flyin' Miata says this of its 4x100 wheels with a 67.1 mm bore, which centre on the lug nuts) |
| WHT-005 | Enkei RPF1 17x8 +45 (NC) | Lug nuts for these wheels (not included with the wheel, says the shop) | Alignment check (offset, width and tyre radius change the clearance and scrub, our reasoning) | Centring rings (engineering judgement: easier fitting; no page read covers this wheel's bore on this car, our reasoning) |
| WHT-006 | WedsSport TC-105X Yoshimura 16x7.5 (ND) | Standard (not Brembo) brakes (the maker says it does not clear the Brembo calipers) | Alignment check (offset, width and tyre radius change the clearance and scrub, our reasoning); Check that the lug nuts suit the seat of the wheel (the pages read do not say whether the stock nuts fit, our reasoning) | Centring rings (engineering judgement: easier fitting; no page read covers this wheel's bore on this car, our reasoning) |
| WHT-007 | OZ Alleggerita HLT 17x7.5 (NC) | - | Alignment check (offset, width and tyre radius change the clearance and scrub, our reasoning); Check that the lug nuts suit the seat of the wheel (the pages read do not say whether the stock nuts fit, our reasoning) | Centring rings (engineering judgement: easier fitting; no page read covers this wheel's bore on this car, our reasoning) |
| WHT-008 | Team Dynamics Pro Race 1.2 15x7 (4x100) | - | Alignment check (offset, width and tyre radius change the clearance and scrub, our reasoning); Check that the lug nuts suit the seat of the wheel (the pages read do not say whether the stock nuts fit, our reasoning); Spigot rings (73.1 mm bore on a 54.1 mm hub) (the shop asks for the car so that it can supply the right ring size) | - |
| WHT-009 | RAYS ZE40-based forged 15x7 Spec Miata wheel (NA/NB) | - | Alignment check (offset, width and tyre radius change the clearance and scrub, our reasoning); Check that the lug nuts suit the seat of the wheel (the pages read do not say whether the stock nuts fit, our reasoning) | Centring rings (engineering judgement: easier fitting; no page read covers this wheel's bore on this car, our reasoning) |
| WHT-010 | RAYS Volk TE37 Sonic SL 15x7 (NA, NB, ND 1.5) | Spacer with NB Sport brakes (+24 version) (caliper clearance) | Alignment check (offset, width and tyre radius change the clearance and scrub, our reasoning); Check that the lug nuts suit the seat of the wheel (the pages read do not say whether the stock nuts fit, our reasoning) | Centring rings (engineering judgement: easier fitting; no page read covers this wheel's bore on this car, our reasoning) |
| WHT-012 | Apex SM-8RS forged 17x9 (ND) | - | Alignment check (offset, width and tyre radius change the clearance and scrub, our reasoning); Fender rolling with 245/40R17 (tyre width); Check that the lug nuts suit the seat of the wheel (the pages read do not say whether the stock nuts fit, our reasoning) | - |
| WHT-013 | Apex SM-10RS forged 17x9.5 (NC) | - | Alignment check (offset, width and tyre radius change the clearance and scrub, our reasoning); Check that the lug nuts suit the seat of the wheel (the pages read do not say whether the stock nuts fit, our reasoning) | Centring rings (engineering judgement: easier fitting; no page read covers this wheel's bore on this car, our reasoning) |
| WHT-014 | 949 Racing 6UL-MF 18x9 forged magnesium (ND) | 18in tyre of close to 24.3 in diameter (keeps gearing and speedometer, our reasoning) | Alignment check (offset, width and tyre radius change the clearance and scrub, our reasoning); Regular crack and corrosion checks (magnesium race wheel, our reasoning); Check that the lug nuts suit the seat of the wheel (the pages read do not say whether the stock nuts fit, our reasoning) | Centring rings (engineering judgement: easier fitting; no page read covers this wheel's bore on this car, our reasoning) |
| WHT-015 | 949 Racing 6UL 15x8 (NA/NB) | - | Alignment check (offset, width and tyre radius change the clearance and scrub, our reasoning); Check that the lug nuts suit the seat of the wheel (the pages read do not say whether the stock nuts fit, our reasoning) | 205/50R15 tyre (approved rim range reaches 7.5 in; 8 in is outside most makers' range, our reasoning); Centring rings (engineering judgement: easier fitting; no page read covers this wheel's bore on this car, our reasoning) |
| WHT-016 | 949 Racing 6UL 15x9 (NA/NB) | Coilovers with 2.5 in springs (9in wheels do not clear stock-diameter springs (stated for the same size by Flyin' Miata)) | Fender rolling on the NA (stated for a 9in wheel with 225/45R15); Alignment check (offset, width and tyre radius change the clearance and scrub, our reasoning); Check that the lug nuts suit the seat of the wheel (the pages read do not say whether the stock nuts fit, our reasoning) | Centring rings (easier fitting only: Flyin' Miata says this of its 4x100 wheels with a 67.1 mm bore, which centre on the lug nuts) |
| WHT-017 | Kogeki 15x9 flow-formed wheel (NA/NB) | 2.5 in or smaller springs (coilovers) (9in wheel does not clear stock-diameter springs) | Alignment check (offset, width and tyre radius change the clearance and scrub, our reasoning) | Centring rings (easier fitting only: the wheel centres on the taper of the lug nuts) |
| WHT-018 | Kogeki 17x9 flow-formed wheel (ND) | - | Fender rolling with 245/40R17 (tyre width); Move the rear brake line (tyre and wheel come close to it); Alignment check (offset, width and tyre radius change the clearance and scrub, our reasoning) | Centring rings (easier fitting only: Flyin' Miata says this of its 4x100 wheels with a 67.1 mm bore, which centre on the lug nuts) |
| WHT-019 | Apex VS-5 17x9.5 flow-formed wheel (NC) | - | Alignment check (offset, width and tyre radius change the clearance and scrub, our reasoning); Check that the lug nuts suit the seat of the wheel (the pages read do not say whether the stock nuts fit, our reasoning) | Centring rings (engineering judgement: easier fitting; no page read covers this wheel's bore on this car, our reasoning) |
| WHT-020 | Enkei RPF1 17x7 +43 (NA/NB) | Low-profile tyre near the stock diameter (clearance and gearing, our reasoning); Lug nuts for these wheels (not included with the wheel, says the shop) | Alignment check (offset, width and tyre radius change the clearance and scrub, our reasoning) | Centring rings (engineering judgement: easier fitting; no page read covers this wheel's bore on this car, our reasoning) |
| WHT-021 | 15in wheel conversion: Kogeki 15x9 on the ND | Brake clearance check with the maker's template (15in barrel over ND brakes, our reasoning) | Alignment check (offset, width and tyre radius change the clearance and scrub, our reasoning) | Final drive check (shorter tyres raise rpm at a given speed, our reasoning); Centring rings (easier fitting only: the wheel centres on the taper of the lug nuts) |
| WHT-022 | Evolver 15x8 on the ND | - | Alignment check (offset, width and tyre radius change the clearance and scrub, our reasoning) | Final drive check (shorter tyres raise rpm at a given speed, our reasoning); Centring rings (easier fitting only) |
| WHT-024 | Like Wheels LW1 15x8 +25 (NA/NB) | - | Alignment check (offset, width and tyre radius change the clearance and scrub, our reasoning); Fender rolling (NA) (wheel sits further out); Check that the lug nuts suit the seat of the wheel (the pages read do not say whether the stock nuts fit, our reasoning) | Centring rings (engineering judgement: easier fitting; no page read covers this wheel's bore on this car, our reasoning) |
| WHT-025 | Flyin' Miata 3 mm and 5 mm wheel spacers (NA, NB, ND) | Longer (ARP) studs with the 5 mm spacer (thread engagement) | Alignment check (offset, width and tyre radius change the clearance and scrub, our reasoning) | - |
| WHT-026 | Enkei RPF1 17x8 +35 instead of +45 (NC) | - | Alignment check (offset, width and tyre radius change the clearance and scrub, our reasoning); Fender clearance check (wheel sits 10 mm further out than the +45 version, our reasoning); Check that the lug nuts suit the seat of the wheel (the pages read do not say whether the stock nuts fit, our reasoning) | Centring rings (engineering judgement: easier fitting; no page read covers this wheel's bore on this car, our reasoning) |
| WHT-039 | Hankook Ventus R-S4 225/45R15 (NA/NB) | - | 7 to 8 in rim (maker's approved range, our reasoning) | - |
| WHT-040 | Nankang AR-1 195/50R15 (NA/NB) | - | More negative camber (the maker recommends -1 to -3 degrees) | - |
| WHT-041 | Toyo Proxes R888R 195/50R15 82V (NA/NB) | - | More negative camber (semi-slick construction, our reasoning) | - |
| WHT-047 | Yokohama Advan A055 (tested on an ND) | - | 17x9 wheels for 245/40R17 (tested set-up of this car) | - |
| WHT-048 | Nankang SL-1 200/580R15 slick (NA/NB) | Trailer or second wheel set (the seller says it is not road legal) | More negative camber and stiffer springs (higher lateral load, our reasoning) | - |
| WHT-049 | Nankang SL-1 210/610R17 slick (NC, ND) | Trailer or second wheel set (the seller says it is not road legal) | - | - |
| WHT-057 | Avon ACB10 Sport cross-ply 7.0/22.0-15 (NA/NB) | - | Less negative camber than with radials (cross-ply tread stays flatter in a corner (theory), our reasoning) | - |
| WHT-058 | Run-flat 205/45R17 factory option against standard tyre (NC) | Pressure monitoring while run-flats are fitted (the driver cannot feel a flat tyre, our reasoning) | - | - |
| WHT-060 | 205/50R15 on a 15x7 or 15x8 wheel (NA/NB) | - | 7 to 7.5 in rim (approved range ends at 7.5 in); Slight fender roll on a 15x7 wheel with +23 offset (the 205 is a bit oversize, says Flyin' Miata) | - |
| WHT-061 | 225/45R15 on a 15x9 wheel (NA/NB) | 7.0 to 8.5 in rim by the approved range of one tyre maker (approved range of the Toyo R888R; the 9 in rim of this entry is outside it, although Flyin' Miata recommends the pairing) | Coilovers with 2.5 in springs for a 9in wheel (spring clearance) | - |
| WHT-062 | 225/45R17 or 235/40R17 on a 17x8 wheel (NC) | 8 in rim (stated for this wheel) | - | - |
| WHT-063 | 245/40R17 on a 17x9 wheel (ND) | 17x9 wheel (used in the test; stock is 17x7); Fender rolling, depending on alignment (clearance) | Alignment check (offset, width and tyre radius change the clearance and scrub, our reasoning) | - |
<!-- /generated:table -->
