# Generation compatibility matrix (deliverable 2)

How far parts carry over between the NA (1989-1997), NB (1998-2005), NC (2005-2015) and ND (2015 onwards), then a table of every researched modification by generation.

**Rule used throughout:** a part counts as fitting a generation only when a source says so for that generation. A shared size or layout is a clue, not proof. Source ids lead to [SOURCE_LIBRARY.md](SOURCE_LIBRARY.md); stock values are in `data/baselines.json`.

## 1. In one minute
- **NA and NB are close relatives.** Many suspension, brake, wheel, differential and gearbox parts are sold for both, but engines, bars, springs and Sport brakes differ, and the 1.6 and 1.8 NA differ from each other.
- **The NC stands alone.** Different platform, engine family, rear suspension and wheel bolt pattern (5x114.3).
- **The ND stands alone too**, although it returns to the NA/NB bolt pattern (4x100, 54.1 mm spigot). The 1.5 has smaller brakes than the 2.0, and the 160 PS and 184 PS engines differ in the flywheel, among other things.

## 2. What the stock cars share

| Area | NA | NB | NC | ND | Carries over? |
|---|---|---|---|---|---|
| Suspension layout | wishbones front and rear | same as NA | wishbones front, multi-link rear | wishbones front, multi-link rear | NA and NB: often, when the seller lists both. NC and ND: own parts |
| Engine family | B6 1.6, BP 1.8 | B6 1.6, BP 1.8 (VVT later), factory turbo in some markets | MZR 1.8, 2.0 | Skyactiv-G 1.5, 2.0 | Within a family only, and head type matters |
| Bolt pattern, spigot | 4x100, 54.1 mm | 4x100, 54.1 mm | 5x114.3, spigot not found | 4x100, 54.1 mm | NC wheels fit only the NC. For the rest, check width, offset and brake clearance (S-Z-013, S-Z-014) |
| Discs front/rear | 235/231 mm (1.6), 255/251 mm (1.8) | 255/251 mm, Sport 270/276 mm | 290/280 mm | 258/255 mm (1.5), 280/280 mm (2.0) | By disc size, not by year (S-Z-009) |
| Differential | 6 in ring gear (1.6), 7 in (1.8) | 7 in on the 1.8; 1.6 not found | size not found | own unit | 7 in unit into an NA or NB with the 1.8 propshaft and half-shafts |
| Clutch, flywheel | 200 mm (1.6), 215 mm (1.8), 22-spline | 1.8 as NA | 225 or 215 mm: sources conflict | single-mass (160 PS), dual-mass (184 PS) | 1.8 clutch on a 1.6 needs the 1.8 flywheel (S-Z-015, S-Z-016). ND flywheels do not interchange (S-Z-012) |
| Gearbox | 5-speed | 5- or 6-speed | 5- or 6-speed | 6-speed, direct top gear | Between engine families only with a conversion kit, such as BBR's NC gearbox kit for the ND (S-Z-020) |
| ECU | by engine and year | by engine and year | by engine and year | by engine and year | No source on interchange was read: treat as not interchangeable |

## 3. Traps
1. **"MX-5 1989-2005" listings** may cover several part numbers. Ask for the disc size, the engine size and the differential, not the year.
2. **The NC 5-speed prints the same ratios as the NA/NB 5-speed.** That does not make it the same gearbox.
3. **UK and US 6-speed NCs differ** in both the gears and the final drive. Never mix the two sets.
4. **An ND final drive of 2.866 belongs to its direct sixth gear.** It means nothing on another gearbox.
5. **Spring rates do not compare across generations,** because the motion ratios differ.
6. **NC wheel offset is disputed** (55 or 45 mm), so no track change is calculated from it.

## 4. What this means for the simulator
Only the ND exists as a car today. NA, NB and NC entries stay research until each generation has its own validated vehicle file (see [PHYSICS_INTEGRATION.md](PHYSICS_INTEGRATION.md), sections 1 and 6). The game's compatibility check should then use the facts above (engine code, disc size, differential size, bolt pattern) and not only the generation.

## 5. Every modification by generation
Entry ids lead to [TECHNICAL_SPECIFICATION_LIBRARY.md](TECHNICAL_SPECIFICATION_LIBRARY.md). "None found" means it was searched for and no usable product turned up.

<!-- generated:matrix -->
A question mark means that no source confirms the fitment for an MX-5 of that generation.

| Category | Modification | NA | NB | NC | ND |
|---|---|---|---|---|---|
| A | intake systems | ENG-001 | ENG-002, ENG-003, ENG-004 | ENG-005 | ENG-006, ENG-007, ENG-008, ENG-009 |
| A | air filters | ENG-010 | ENG-011 | ENG-012 | ENG-013 |
| A | intake manifolds | ENG-014 | ENG-014, ENG-015 | ENG-016 | none found |
| A | throttle bodies | ENG-017 | ENG-018 | ENG-019 | ENG-020 |
| A | individual throttle bodies | ENG-021 | ENG-021, ENG-022 | ENG-023, ENG-024, ENG-025 | none found |
| A | camshafts | ENG-026, ENG-027, ENG-028, ENG-029, ENG-030 | ENG-028, ENG-031, ENG-032 | ENG-033, ENG-034, ENG-035, ENG-036, ENG-037 | ENG-038, ENG-039, ENG-040, ENG-041 |
| A | valve springs | ENG-042, ENG-043 | ENG-042, ENG-043 | ENG-044 | ENG-045 |
| A | cylinder head porting | ENG-046 | ENG-046, ENG-047? | ENG-048 | ENG-049 |
| A | compression ratio | ENG-156, ENG-157 | ENG-156, ENG-157 | ENG-158 | ENG-155 |
| A | pistons | ENG-150, ENG-151, ENG-152 | ENG-150, ENG-151, ENG-152 | ENG-153 | ENG-154 |
| A | connecting rods | ENG-160, ENG-161, ENG-162, ENG-163 | ENG-160, ENG-161, ENG-162, ENG-163 | ENG-164 | ENG-165 |
| A | crankshafts | none found | none found | ENG-170 | none found |
| A | engine balancing | ENG-171, ENG-172 | ENG-171, ENG-172 | ENG-172 | none found |
| A | ecu tuning | none found | none found | ENG-180, ENG-181 | ENG-182, ENG-183, ENG-197, ENG-198 |
| A | engine management | ENG-184, ENG-187 | ENG-185, ENG-186, ENG-187, ENG-188 | ENG-189 | none found |
| A | rpm limit | ENG-190 | ENG-190 | ENG-191 | ENG-192 |
| A | displacement increase | ENG-195, ENG-196 | ENG-195 | ENG-193, ENG-194 | none found |
| A | turbochargers | ENG-101, ENG-102, ENG-103, ENG-104 | ENG-102, ENG-105, ENG-106 | ENG-107, ENG-108, ENG-109, ENG-110, ENG-111 | ENG-112, ENG-113, ENG-114 |
| A | superchargers | ENG-120, ENG-121 | ENG-122, ENG-123, ENG-124, ENG-125 | ENG-126, ENG-127, ENG-128, ENG-129 | ENG-130, ENG-131, ENG-132, ENG-133, ENG-134, ENG-135 |
| A | intercoolers | ENG-140, ENG-143 | ENG-141, ENG-142 | ENG-144 | ENG-145 |
| A | exhaust manifolds | ENG-051, ENG-052 | ENG-050 | ENG-053, ENG-054 | ENG-055, ENG-056, ENG-057 |
| A | catalytic converters | ENG-058, ENG-059 | ENG-060, ENG-061 | ENG-062, ENG-063 | ENG-064, ENG-065 |
| A | exhaust systems | ENG-066?, ENG-067, ENG-068 | ENG-069, ENG-070, ENG-071 | ENG-072, ENG-073, ENG-074, ENG-075 | ENG-076, ENG-077, ENG-078, ENG-079, ENG-080 |
| B | clutches | DRV-001, DRV-002, DRV-003, DRV-004 | DRV-002, DRV-003, DRV-004 | DRV-005, DRV-006, DRV-007 | DRV-008, DRV-009, DRV-010 |
| B | lightweight flywheels | DRV-011, DRV-012, DRV-013, DRV-014 | DRV-011, DRV-012, DRV-013, DRV-014 | DRV-015, DRV-016, DRV-017 | DRV-018, DRV-019, DRV-020 |
| B | short shift kits | DRV-021, DRV-022 | DRV-021 | DRV-023, DRV-024 | DRV-025, DRV-026 |
| B | gearbox upgrades | DRV-027, DRV-028 | DRV-027, DRV-028 | DRV-029, DRV-030 | DRV-031, DRV-032 |
| B | close ratio gearboxes | DRV-033 | DRV-033 | none found | DRV-034 |
| B | sequential transmissions | DRV-035 | DRV-035 | none found | DRV-036, DRV-037 |
| B | individual gear ratios | none found | DRV-038 | DRV-039 | DRV-040 |
| B | final drive ratios | DRV-041, DRV-042, DRV-043 | DRV-041, DRV-042 | DRV-044, DRV-045 | DRV-046, DRV-047, DRV-048, DRV-049 |
| B | limited slip differentials | DRV-050, DRV-051, DRV-056, DRV-057, DRV-058, DRV-060, DRV-061 | DRV-051, DRV-052, DRV-057, DRV-059, DRV-060, DRV-062 | DRV-053, DRV-063, DRV-064, DRV-065, DRV-066, DRV-067, DRV-068 | DRV-054, DRV-055, DRV-069, DRV-070, DRV-071, DRV-072 |
| B | driveshafts | DRV-073, DRV-075, DRV-076 | DRV-073, DRV-074, DRV-075, DRV-076 | none found | DRV-077 |
| C | lowering springs | SUS-001, SUS-002 | SUS-003, SUS-004 | SUS-005, SUS-006 | SUS-007, SUS-008, SUS-009, SUS-010 |
| C | performance dampers | SUS-011 | SUS-012 | SUS-013 | SUS-014 |
| C | coilovers | SUS-015, SUS-016, SUS-017, SUS-018, SUS-020 | SUS-015, SUS-016, SUS-017, SUS-019, SUS-020 | SUS-021, SUS-022, SUS-023, SUS-024 | SUS-025, SUS-026, SUS-027, SUS-028, SUS-029, SUS-030, SUS-031 |
| C | anti roll bars | SUS-032, SUS-033, SUS-034, SUS-035 | SUS-035, SUS-036, SUS-037 | SUS-038, SUS-039, SUS-040, SUS-041 | SUS-042, SUS-043, SUS-044, SUS-045, SUS-046 |
| C | adjustable drop links | SUS-047 | SUS-047, SUS-048, SUS-049 | SUS-049, SUS-050 | SUS-049, SUS-051 |
| C | polyurethane bushes | SUS-052 | SUS-052, SUS-053 | SUS-054 | SUS-055 |
| C | solid bushes | SUS-056 | SUS-056 | SUS-057 | SUS-058 |
| C | adjustable control arms | SUS-059, SUS-060 | SUS-059, SUS-060 | SUS-061 | SUS-062 |
| C | adjustable top mounts | SUS-063, SUS-065 | SUS-064, SUS-065 | SUS-066 | SUS-067 |
| C | camber adjustment | SUS-068 | SUS-068 | SUS-069, SUS-070 | SUS-071, SUS-072 |
| C | caster adjustment | SUS-073 | SUS-074 | SUS-075 | none found |
| C | toe adjustment | SUS-076 | SUS-076 | SUS-077 | SUS-078 |
| C | roll centre correction | SUS-079 | SUS-079 | SUS-080 | none found |
| C | bump steer correction | SUS-081, SUS-082 | SUS-081, SUS-082 | SUS-083 | SUS-084 |
| C | ball joints | SUS-085 | SUS-085 | none found | none found |
| C | geometry packages | SUS-086, SUS-090 | SUS-086, SUS-090, SUS-091 | SUS-086, SUS-089 | SUS-087, SUS-088 |
| D | brake pads | BRK-001, BRK-002, BRK-004, BRK-005, BRK-006, BRK-007 | BRK-002, BRK-003, BRK-004, BRK-006, BRK-007 | BRK-008, BRK-009 | BRK-010, BRK-011 |
| D | brake discs | BRK-012, BRK-013 | BRK-013 | BRK-014 | BRK-015 |
| D | larger brake discs | BRK-016 | BRK-017 | none found | BRK-018 |
| D | big brake kits | BRK-019, BRK-020 | BRK-019, BRK-020 | BRK-021, BRK-022, BRK-023, BRK-028 | BRK-024, BRK-025, BRK-026, BRK-027 |
| D | brake calipers | BRK-029, BRK-030 | BRK-029, BRK-030 | BRK-031, BRK-032 | BRK-033, BRK-034, BRK-035 |
| D | braided lines | BRK-036 | BRK-036, BRK-037 | BRK-038 | BRK-039 |
| D | brake fluid | BRK-040, BRK-041 | BRK-040, BRK-041 | BRK-040, BRK-041 | BRK-040, BRK-041 |
| D | master cylinders | BRK-042, BRK-043 | BRK-042, BRK-043, BRK-044 | none found | none found |
| D | brake ducts | BRK-045, BRK-047 | BRK-046, BRK-047 | BRK-048 | BRK-049, BRK-050 |
| D | brake bias | BRK-051 | BRK-051 | none found | none found |
| D | abs modifications | BRK-052?, BRK-053 | BRK-052?, BRK-054 | BRK-052? | BRK-052? |
| E | lightweight alloy wheels | WHT-001, WHT-002, WHT-008? | WHT-001, WHT-002, WHT-008? | WHT-003, WHT-005, WHT-007 | WHT-002, WHT-004, WHT-006 |
| E | forged wheels | WHT-009, WHT-010 | WHT-009, WHT-010 | WHT-013? | WHT-011, WHT-012, WHT-014 |
| E | wheel width | WHT-015, WHT-016, WHT-017 | WHT-015, WHT-016, WHT-017 | WHT-019? | WHT-018 |
| E | wheel diameter | WHT-020 | WHT-020 | WHT-023 | WHT-021?, WHT-022 |
| E | wheel offset | WHT-024, WHT-025 | WHT-024, WHT-025 | WHT-026 | WHT-025 |
| E | road tyres | WHT-027 | WHT-028 | WHT-029, WHT-030 | WHT-030, WHT-031 |
| E | track tyres | WHT-032, WHT-034, WHT-036, WHT-037, WHT-039? | WHT-032, WHT-034, WHT-036, WHT-037, WHT-039? | WHT-033, WHT-035, WHT-038 | WHT-033, WHT-035, WHT-038 |
| E | semi slick tyres | WHT-040, WHT-041, WHT-043, WHT-044?, WHT-046? | WHT-040, WHT-041, WHT-043, WHT-044?, WHT-046? | WHT-042, WHT-045? | WHT-042, WHT-045?, WHT-047? |
| E | racing slicks | WHT-048?, WHT-050? | WHT-048?, WHT-050? | WHT-049? | WHT-049?, WHT-051?, WHT-052 |
| E | wet tyres | WHT-053?, WHT-054 | WHT-053?, WHT-054 | WHT-055 | WHT-055, WHT-056 |
| E | tyre construction | WHT-057? | WHT-057? | WHT-058, WHT-059? | WHT-059? |
| E | tyre sizing | WHT-060, WHT-061 | WHT-060, WHT-061 | WHT-062 | WHT-063, WHT-064? |
| F | front strut braces | CHS-001, CHS-002, CHS-003 | CHS-001, CHS-002, CHS-003 | CHS-004, CHS-005 | CHS-006, CHS-007, CHS-008 |
| F | rear strut braces | CHS-009, CHS-010 | CHS-009, CHS-010, CHS-011 | CHS-012 | CHS-013, CHS-014, CHS-015 |
| F | frame rail braces | CHS-016, CHS-017? | CHS-016, CHS-017? | none found | none found |
| F | underbody bracing | CHS-018, CHS-019, CHS-020 | CHS-018, CHS-019, CHS-020 | CHS-021, CHS-022, CHS-023 | CHS-024, CHS-025, CHS-026, CHS-027, CHS-028 |
| F | subframe reinforcement | CHS-029, CHS-030 | CHS-029, CHS-030 | CHS-031 | CHS-032, CHS-033, CHS-034 |
| F | roll bars | CHS-035, CHS-036, CHS-037, CHS-038 | CHS-035, CHS-036, CHS-037, CHS-038 | CHS-039, CHS-040, CHS-041 | CHS-042, CHS-043, CHS-044, CHS-045, CHS-046 |
| F | roll cages | CHS-047, CHS-048, CHS-049, CHS-052 | CHS-048, CHS-049 | CHS-050 | CHS-051 |
| F | lightweight bonnets | CHS-053 | CHS-054, CHS-055 | CHS-056 | CHS-057 |
| F | lightweight boot lids | CHS-058 | CHS-059 | CHS-060 | CHS-061 |
| F | lightweight doors | CHS-062, CHS-063 | CHS-064 | none found | none found |
| F | lightweight seats | CHS-065, CHS-066, CHS-067? | CHS-067? | CHS-067?, CHS-068 | CHS-067?, CHS-069 |
| F | lightweight batteries | CHS-070, CHS-071, CHS-072 | CHS-070 | CHS-073 | CHS-074, CHS-075 |
| F | interior removal | CHS-076?, CHS-077 | CHS-076?, CHS-078 | CHS-079 | CHS-080 |
| G | front splitters | AER-001?, AER-002, AER-004 | AER-001?, AER-003, AER-005 | AER-006? | AER-007, AER-008 |
| G | front lips | AER-009 | AER-010 | AER-011 | AER-012 |
| G | rear spoilers | AER-013 | AER-014 | AER-015 | AER-016 |
| G | rear wings | AER-017, AER-020, AER-023 | AER-017, AER-020, AER-023 | AER-018, AER-021 | AER-019, AER-022, AER-024 |
| G | rear diffusers | AER-025?, AER-026 | AER-025?, AER-027 | AER-028 | AER-029 |
| G | side skirts | AER-030, AER-031 | AER-031 | AER-032 | AER-033, AER-034 |
| G | flat underbody | AER-035 | AER-035 | none found | AER-036 |
| G | bonnet vents | AER-037?, AER-039 | AER-038, AER-040 | AER-041, AER-042 | AER-043 |
| G | complete aero kits | AER-044?, AER-045?, AER-046?, AER-047?, AER-048, AER-049 | AER-044?, AER-045?, AER-046?, AER-047?, AER-049 | AER-050, AER-051? | AER-052 |
| H | aluminium radiators | COO-001, COO-002, COO-003, COO-004 | COO-001, COO-002, COO-004, COO-005 | COO-006, COO-007, COO-008 | COO-009, COO-010, COO-011 |
| H | cooling fans | COO-012, COO-014 | COO-013, COO-015 | COO-016, COO-017 | none found |
| H | thermostats | COO-018, COO-019 | COO-018, COO-020 | COO-021 | none found |
| H | oil coolers | COO-025, COO-027, COO-030 | COO-026, COO-027, COO-028, COO-030 | COO-029, COO-030 | COO-022, COO-023, COO-024, COO-030 |
| H | baffled sumps | COO-031, COO-032 | COO-031, COO-032 | COO-033 | none found |
| H | larger sumps | none found | none found | COO-034 | none found |
| H | oil catch cans | COO-035 | COO-035 | COO-036 | COO-037 |
| H | coolant hoses | COO-038 | COO-039 | COO-040 | COO-041 |
| H | transmission coolers | COO-042 | COO-042 | none found | COO-043, COO-044 |
| H | differential coolers | COO-045 | COO-045 | COO-046 | COO-047 |
| H | coolant reroute | COO-048, COO-049, COO-050, COO-051 | COO-048, COO-049, COO-050 | none found | none found |

**Products a source states for more than one generation (162):**

- AER-001 4-inch splitter added to a vertical air dam (track test): NA, NB (unknown) The MX-5 generation of the test car is NOT stated in the text seen ("Spec Miata"); filed under NA and NB because that class uses those cars. Confirm on the page before use. unconfirmed: generation and engine
- AER-017 APR Performance GTC-200 wing (NA/NB): NA, NB (retailer stated) 90-05
- AER-020 Nine Lives Racing Big Wang 64 in wing (NA/NB): NA, NB (manufacturer stated) 1990-2005
- AER-023 Track Car Aero Sleek wing (NA/NB): NA, NB (manufacturer stated)
- AER-025 DIY rear diffuser without a flat floor (wind tunnel): NA, NB (unknown) Text says only "Miata"; generation not stated. Filed under NA/NB, to be confirmed on the page. unconfirmed: generation and engine
- AER-031 Feed style side skirts (NA/NB): NA, NB (retailer stated)
- AER-035 SPS Motorsport flat underbody kit (NA/NB): NA, NB (manufacturer stated) NA, NB and NB facelift
- AER-044 Air dam, 4 in splitter and 60 in wing, open top (track test): NA, NB (unknown) The MX-5 generation of the test car is NOT stated in the text seen ("Spec Miata"); filed under NA and NB because that class uses those cars. Confirm on the page before use. unconfirmed: generation and engine
- AER-045 Air dam, 4 in splitter and 60 in wing, chop top (track test): NA, NB (unknown) The MX-5 generation of the test car is NOT stated in the text seen ("Spec Miata"); filed under NA and NB because that class uses those cars. Confirm on the page before use. unconfirmed: generation and engine
- AER-046 Air dam, 4 in splitter and 60 in wing, OEM hard top (track test): NA, NB (unknown) The MX-5 generation of the test car is NOT stated in the text seen ("Spec Miata"); filed under NA and NB because that class uses those cars. Confirm on the page before use. unconfirmed: generation and engine
- AER-047 Air dam, 4 in splitter and 60 in wing, fastback (track test): NA, NB (unknown) The MX-5 generation of the test car is NOT stated in the text seen ("Spec Miata"); filed under NA and NB because that class uses those cars. Confirm on the page before use. unconfirmed: generation and engine
- AER-049 Nine Lives Racing Medium Downforce Kit (NA/NB): NA, NB (manufacturer stated) 1990-2005
- BRK-002 EBC Yellowstuff front pads (255 mm disc): NA, NB (retailer stated) 255 mm disc cars. The page body also names 270 mm cars, which take DP41452R: measure the disc
- BRK-004 Ferodo DS3000 front pads (NA/NB): NA, NB (retailer stated) The page title says "NA/NB front" only. unconfirmed: every engine, because the disc size (235, 255 or 270 mm) is not stated
- BRK-006 Project Mu NS front pads (1.8): NA, NB (retailer stated) NA8C/NB8C
- BRK-007 Hawk HP Plus pads (NA/NB): NA, NB (retailer stated) offered for each NA and NB disc size, front and rear
- BRK-013 DBA slotted rotors, pair (NA/NB): NA, NB (retailer stated) choose by disc size: 235 mm (NA 1.6), 255 mm (NA 1.8, NB) or 270 mm (NB Sport). US page. unconfirmed: NB-1.6 and NB-1.8-T (not named)
- BRK-019 Wilwood Dynalite 11 in front kit (NA/NB): NA, NB (manufacturer stated) with or without ABS
- BRK-020 Flyin' Miata Stage 4 four-wheel kit (NA/NB): NA, NB (manufacturer stated) NA/NB
- BRK-029 Flyin' Miata Little Big Brake Kit, front (NA/NB): NA, NB (manufacturer stated) 1994-05 stock discs
- BRK-030 Flyin' Miata four-piston rear calipers (NA/NB): NA, NB (manufacturer stated) with 1994-02 or Sport rear discs. The maker intends it for a car that already has a big brake kit; the NA 1.6 needs the larger rotors
- BRK-036 Goodridge braided hose kit (NA/NB, standard brakes): NA, NB (retailer stated) all 1.6 and 1.8 Mk1, Mk2 and Mk2.5 with standard size brakes, not Sport. unconfirmed: NB-1.8-T (not named)
- BRK-040 Motul RBF 660 Factory Line: NA, NB, NC, ND (retailer stated) for all hydraulic systems on non-silicone fluid; not vehicle specific
- BRK-041 Castrol React SRF Racing: NA, NB, NC, ND (retailer stated) all disc and drum systems except mineral oil; not vehicle specific
- BRK-042 1 in high volume master cylinder (NA/NB): NA, NB (retailer stated) NA/NB 1989-2005; ABS cars not addressed
- BRK-043 Mazda 929 master cylinder swap (NA/NB): NA, NB (owner report) two owners. unconfirmed: which engines and years
- BRK-047 Singular Motorsports 3 in duct package (NA/NB): NA, NB (retailer stated) 1990-2005, 14 in wheels and up
- BRK-051 Flyin' Miata adjustable proportioning kit (NA/NB): NA, NB (manufacturer stated) not for cars with both Sport brakes and ABS
- BRK-052 Bosch Motorsport ABS M5 Clubsport: NA, NB, NC, ND (unknown) universal kit; no MX-5 installation found. unconfirmed: every generation and engine
- CHS-001 Whiteline KSB602 front strut brace (NA/NB): NA, NB (retailer stated) NA 1989-98 and NB 1.6 1998-2005 are listed. unconfirmed: NB 1.8 (not listed on the page)
- CHS-002 Flyin' Miata shock tower brace (NA/NB): NA, NB (manufacturer stated) 1990-2005. It physically fits the Mazdaspeed (NB-1.8-T), but has no provision for the catch can (air/oil separator) or its plumbing
- CHS-003 I.L.Motorsport aluminium strut brace with brake reducer (NA/NB): NA, NB (manufacturer stated)
- CHS-009 I.L.Motorsport rear strut brace (NA/NB): NA, NB (manufacturer stated)
- CHS-010 I.L.Motorsport Superlight rear brace bar (NA/NB): NA, NB (retailer stated)
- CHS-016 Flyin' Miata frame rails v2.0 (NA/NB): NA, NB (manufacturer stated)
- CHS-017 V8 Roadsters Gen 2 frame rails (NA/NB): NA, NB (unknown) The text seen does not state the fitment; the thread is in an NA/NB context. unconfirmed: every NA and NB
- CHS-018 Flyin' Miata butterfly brace upgrade (NA/NB): NA, NB (manufacturer stated)
- CHS-019 Paco Motorsports Strong Arms (NA/NB): NA, NB (retailer stated)
- CHS-020 Ultra Racing front lower brace (NA/NB): NA, NB (retailer stated)
- CHS-029 Mazda Motorsports front subframe gussets (NA/NB): NA, NB (manufacturer stated)
- CHS-030 Flyin' Miata Cannon rear subframe brace (NA/NB): NA, NB (manufacturer stated) 1990-91 and 1999-05 directly; 1992-97 only after cutting off a bracket.
- CHS-035 Hard Dog M1 Hard Core roll bar (NA/NB): NA, NB (retailer stated) Made for the NA; on the NB only with a plastic window or without a soft top.
- CHS-036 Hard Dog Sport roll bar (NA/NB): NA, NB (retailer stated)
- CHS-037 TR Lane X-shaped roll bar with harness bar (NA/NB): NA, NB (retailer stated)
- CHS-038 Cybul V roll bar with door mounts (NA/NB): NA, NB (retailer stated)
- CHS-048 Safety Devices Z030 6-point bolt-in cage (NA/NB): NA, NB (manufacturer stated)
- CHS-049 Custom Cages multipoint T45 weld-in cage (NA/NB): NA, NB (retailer stated)
- CHS-067 Tillett B6 Screamer seat (all generations, with mount): NA, NB, NC, ND (unknown) Universal FIA shell; MX-5 fit depends on the mount and the driver. unconfirmed: every generation
- CHS-070 Antigravity U1R lithium battery (NA/NB): NA, NB (retailer stated) Drop-in for NA and NB; the seller says it will technically fit NC and ND but is smaller than their size (51R)
- CHS-076 Interior and spare strip, owner list (NA/NB): NA, NB (unknown) The text seen does not say which generation was stripped. unconfirmed: every NA and NB
- COO-001 Flyin' Miata crossflow radiator (NA/NB): NA, NB (manufacturer stated) "all 1990-05 Miatas"; NB needs new upper mounts
- COO-002 SuperMiata crossflow radiator, CSF 8027 (NA/NB): NA, NB (manufacturer stated) listed for 90-05 NA/NB
- COO-004 Track Dog Racing aluminium race radiator 40 mm (NA/NB): NA, NB (manufacturer stated) 1990-2005 Miata
- COO-018 Flyin' Miata 180 F thermostat (NA/NB): NA, NB (manufacturer stated) "Fits all NA and NB engines."
- COO-027 Track Dog Racing engine oil cooler kit (NA/NB 1.8): NA, NB (manufacturer stated) 1994-2005 1.8; a separate kit exists for the 1.6
- COO-030 Tegiwa Setrab/Mocal universal oil cooler kit: NA, NB, NC, ND (retailer stated) universal kit in the seller's Mazda range; MX-5 thread, brackets and space not stated. unconfirmed: every generation and engine
- COO-031 JPM sump baffle (NA/NB): NA, NB (manufacturer stated) designed for the 1.6, fits the 1.8 with slight trimming
- COO-032 Maruha sump baffle (NA/NB): NA, NB (retailer stated) MK1, MK2, MK2.5 1989-2005
- COO-035 Radium Engineering catch can kit (NA/NB): NA, NB (retailer stated) 1990-2005, 1.6 and 1.8
- COO-042 SPS Motorsport gearbox oil cooling set (NA/NB): NA, NB (manufacturer stated) NA / NB / NBFL
- COO-045 SPS Motorsport differential oil cooling set (NA/NB): NA, NB (manufacturer stated) NA / NB / NBFL
- COO-048 Flyin' Miata coolant reroute (NA/NB): NA, NB (manufacturer stated) NA and NB versions; RHD not stated
- COO-049 SuperMiata Qmax coolant reroute (NA/NB): NA, NB (retailer stated) 1990-2005; RHD not stated
- COO-050 SkidNation coolant reroute (NA 1.8 / NB): NA, NB (retailer stated) NA 1.8 and all NB; RHD not confirmed
- DRV-002 ACT HD/Perf Street Sprung clutch kit, 1.8 (1994-2005): NA, NB (manufacturer stated)
- DRV-003 Flyin' Miata Level 1 / Level 2 clutch with 10.3 lb flywheel (Happy Meal): NA, NB (manufacturer stated)
- DRV-004 Exedy Stage 1 organic clutch, 1.8 (ZK03H710): NA, NB (retailer stated) Listed for BP-ZE 93-05
- DRV-011 RPC chromoly flywheel 3.6 kg, 1.6: NA, NB (retailer stated)
- DRV-012 Competition Clutch 5.89 kg steel flywheel, 1.8: NA, NB (retailer stated)
- DRV-013 ACT XACT ProLite flywheel, 9 lb, 1.8: NA, NB (retailer stated)
- DRV-014 Flyin' Miata 10.3 lb flywheel, NA/NB: NA, NB (manufacturer stated)
- DRV-021 Cobalt short lever, 5-speed Mk1-2.5: NA, NB (retailer stated)
- DRV-027 Mazda Motorsports competition gear set, NA/NB 5-speed: NA, NB (manufacturer stated)
- DRV-028 KPower BMW E46 ZF 6-speed conversion, NA/NB 1.8: NA, NB (retailer stated)
- DRV-033 Quaife close-ratio 5-speed synchro gear kit: NA, NB (manufacturer stated)
- DRV-035 Quaife QBE60G sequential, NA/NB package: NA, NB (manufacturer stated) Quaife page (2014) says MX-5 (NA/NB); engine not stated, entered for the 1.8
- DRV-041 MFactory final drive 4.57 / 4.44 / 3.9 / 3.3, 1994-2005: NA, NB (retailer stated)
- DRV-042 Maruha 4.77 final drive: NA, NB (retailer stated)
- DRV-051 Mazda Torsen, 1.8 (1994-2002): NA, NB (retailer stated) Option on manual cars; fits the 7 inch axle
- DRV-057 KAAZ 1.5-way plate LSD, NA/NB 1.8 axle: NA, NB (retailer stated)
- DRV-060 MFactory plate LSD, 1994-2005: NA, NB (retailer stated) Sold in two versions, 1.0/1.5-way and 1.5/2.0-way: choose one when ordering
- DRV-073 Driveshaft Shop Level 2 half-shafts, 1.8 differential: NA, NB (retailer stated)
- DRV-075 Insane Shafts rear axles, 1994-2005: NA, NB (retailer stated)
- DRV-076 Flyin' Miata rebuildable steel propshaft: NA, NB (manufacturer stated)
- ENG-014 Skunk2 Ultra Street intake manifold (NA/NB 1.8): NA, NB (retailer stated)
- ENG-021 BBR individual throttle bodies (NA/NB): NA, NB (manufacturer stated) On the 1.6 the idle valve rail is not available
- ENG-028 Piper BP270 Fast Road cams (NA/NB 1.6): NA, NB (manufacturer stated) Piper titles the part 'MX5 MK1 MK2 1.6 NON VVT'
- ENG-042 Kelford KVS12 valve springs (NA/NB 1.6 and 1.8): NA, NB (manufacturer stated) Maker title 'Mazda B6/BP1800'; year split and VVT not stated, VVT left out
- ENG-043 Dual valve springs with titanium retainers (NA/NB 1.8): NA, NB (manufacturer stated)
- ENG-046 Flyin' Miata 1 mm oversize Inconel exhaust valve (NA/NB 1.8): NA, NB (manufacturer stated) Maker: only in the 1994-05 exhaust size
- ENG-102 BBR Anniversary Phase One turbo (Mk1/Mk2 1.6): NA, NB (manufacturer stated) Also offered for the 1.8, but BBR printed no 1.8 figure
- ENG-150 Flyin' Miata/Wiseco forged turbo pistons (B6 1.6): NA, NB (manufacturer stated) NA and NB 1.6 blocks
- ENG-151 Flyin' Miata/Wiseco forged turbo pistons (BP 1.8): NA, NB (manufacturer stated) NA and NB 1.8 blocks
- ENG-152 Supertech P4-MA84-CR9 forged pistons (BP 1.8): NA, NB (retailer stated) 1994-2005 1.8
- ENG-156 Flyin' Miata/Wiseco 11.0:1 naturally aspirated pistons (1.6 and 1.8): NA, NB (manufacturer stated) Catalogue lists NA/NB 1.6 and 1.8 versions
- ENG-157 Supertech 11:1 forged pistons (BP 1.8): NA, NB (retailer stated)
- ENG-160 Carrillo Super A connecting rods (NA/NB 1.6 and 1.8): NA, NB (retailer stated) All 1.6 and 1.8 engines 1990-05
- ENG-161 Pauter connecting rods (Mazda Motorsports, NA/NB): NA, NB (manufacturer stated) 1.6 and 1.8, 1990-2005
- ENG-162 Eagle CRS5233M3D H-beam rods (NA/NB): NA, NB (retailer stated) 1.6 and 1.8 B6/BP
- ENG-163 Manley H-beam rods 14011-4 (NA/NB): NA, NB (retailer stated)
- ENG-171 ATI Super Damper kit (NA/NB 1.8, 1996-05): NA, NB (manufacturer stated) Fits all 1996-05 Miatas; earlier cars have another kit
- ENG-172 Fluidampr internally balanced damper (NA 1.8, NB, NC): NA, NB, NC (retailer stated) Moss lists 1993-97 and 1999-2015 on one page; the NC uses a different part (601011)
- ENG-187 AMP EFI plug-and-play ECU (NA/NB, manual): NA, NB (retailer stated) 1990-2005 manual cars; for the 1.6 the seller names 1990-93 and European and Japanese 1994-97 cars
- ENG-190 Raised rev limit on the BP 1.8 (949 Racing build guidance): NA, NB (manufacturer stated) Written for the BP 1.8
- ENG-195 Maruha 2.1 litre long-stroke kit (BP 1.8): NA, NB (retailer stated) NA8/NB 1994-2004
- SUS-015 MeisterR Sport-Z coilovers (NA/NB): NA, NB (retailer stated)
- SUS-016 MeisterR ZetaCRD coilovers (NA/NB): NA, NB (retailer stated)
- SUS-017 MeisterR ZetaRace coilovers (NA/NB): NA, NB (retailer stated)
- SUS-020 Öhlins Road & Track (NA/NB): NA, NB (retailer stated)
- SUS-035 Racing Beat rear solid anti-roll bar (NA/NB to 2000): NA, NB (retailer stated)
- SUS-047 Racing Beat adjustable drop links (NA all, NB rear): NA, NB (retailer stated)
- SUS-049 Flyin' Miata adjustable end links (NB, NC, ND front): NB, NC, ND (manufacturer stated)
- SUS-052 SuperPro complete polyurethane bush kit (NA/NB): NA, NB (manufacturer stated)
- SUS-056 Flyin' Miata sealed spherical control arm bearings (NA/NB): NA, NB (manufacturer stated)
- SUS-059 Cybul adjustable front upper arms (NA/NB): NA, NB (retailer stated)
- SUS-060 AWR adjustable rear upper arms (NA/NB): NA, NB (retailer stated)
- SUS-065 DIFtech extended top hats (NA/NB): NA, NB (retailer stated)
- SUS-068 SPC camber/caster/toe bolts (NA/NB): NA, NB (retailer stated)
- SUS-076 Paco eccentric lock alignment bolts (NA/NB): NA, NB (manufacturer stated)
- SUS-079 Destroy or Die front super knuckles (NA/NB): NA, NB (manufacturer stated)
- SUS-081 Mazda R-package tie rod ends (NA/NB): NA, NB (manufacturer stated)
- SUS-082 SPL bump-steer-adjustable tie rod ends (NA/NB manual rack): NA, NB (retailer stated)
- SUS-085 Flyin' Miata extended lower ball joints (NA/NB): NA, NB (manufacturer stated)
- SUS-086 Flyin' Miata all-round alignment (NA/NB/NC): NA, NB, NC (manufacturer stated)
- SUS-090 Spec Miata suspension kit (NA/NB): NA, NB (manufacturer stated)
- WHT-001 Kogeki 15x7 flow-formed wheel (NA/NB): NA, NB (manufacturer stated) Made for NA/NB; 195/50R15 fits, 205/50R15 may need a slight fender roll
- WHT-002 Enkei RPF1 15x7 +35 (NA, NB, ND): NA, NB, ND (retailer stated) Moss lists NA, NB and 2016-2025 ND
- WHT-008 Team Dynamics Pro Race 1.2 15x7 (4x100): NA, NB (unknown) 4x100 matches NA and NB; the shop asks for the car to confirm fitment. unconfirmed: every NA and NB
- WHT-009 RAYS ZE40-based forged 15x7 Spec Miata wheel (NA/NB): NA, NB (manufacturer stated) Class wheel for Spec Miata (NA/NB)
- WHT-010 RAYS Volk TE37 Sonic SL 15x7 (NA, NB, ND 1.5): NA, NB (retailer stated) 15in 4x100 for NA, NB and the ND 1.5 (brake clearance); +24 needs a spacer over NB Sport brakes
- WHT-015 949 Racing 6UL 15x8 (NA/NB): NA, NB (retailer stated) NA/NB 1989-2004
- WHT-016 949 Racing 6UL 15x9 (NA/NB): NA, NB (retailer stated) NA/NB 1989-2004 (reseller)
- WHT-017 Kogeki 15x9 flow-formed wheel (NA/NB): NA, NB (manufacturer stated) 225/45R15 fits an NB unmodified; an NA needs a fender roll
- WHT-020 Enkei RPF1 17x7 +43 (NA/NB): NA, NB (retailer stated) Moss lists NA, NB and ND
- WHT-024 Like Wheels LW1 15x8 +25 (NA/NB): NA, NB (manufacturer stated) NA will probably need a bit of fender rolling with 205/50R15
- WHT-025 Flyin' Miata 3 mm and 5 mm wheel spacers (NA, NB, ND): NA, NB, ND (manufacturer stated) Set of 4, fits NA, NB and ND
- WHT-030 Michelin Pilot Sport 5 205/45 R17 (NC, ND): NC, ND (retailer stated) 205/45R17 is the stock 17 in size of the 2008 NC and of the 2016 and 2019 ND (US 2.0 cars). unconfirmed: NC-1.8 and ND-1.5 (16 in wheels as standard). A tyre needs the matching wheel, not a certain engine
- WHT-032 Nankang NS-2R 195/50R15 (NA/NB): NA, NB (retailer stated) 195/50R15 was a factory size with 15 in wheels on the 1994 NA and the 1999 NB, both 1.8. unconfirmed: other engines. A tyre needs the matching wheel, not a certain engine
- WHT-033 Nankang NS-2R 205/45R17 and 215/45R17 (NC, ND): NC, ND (retailer stated) 205/45R17 is the stock 17 in size of the 2008 NC and of the 2016 and 2019 ND (US 2.0 cars). unconfirmed: NC-1.8 and ND-1.5 (16 in wheels as standard). A tyre needs the matching wheel, not a certain engine
- WHT-034 Yokohama Advan A052 195/50R15 (NA/NB): NA, NB (retailer stated) 195/50R15 was a factory size with 15 in wheels on the 1994 NA and the 1999 NB, both 1.8. unconfirmed: other engines. A tyre needs the matching wheel, not a certain engine
- WHT-035 Yokohama Advan A052 205/45R17 (NC, ND): NC, ND (retailer stated) 205/45R17 is the stock 17 in size of the 2008 NC and of the 2016 and 2019 ND (US 2.0 cars). unconfirmed: NC-1.8 and ND-1.5 (16 in wheels as standard). A tyre needs the matching wheel, not a certain engine
- WHT-036 Yokohama Advan Neova AD09 195/50R15 (NA/NB): NA, NB (retailer stated) 195/50R15 was a factory size with 15 in wheels on the 1994 NA and the 1999 NB, both 1.8. unconfirmed: other engines. A tyre needs the matching wheel, not a certain engine
- WHT-037 Nankang CR-S 195/50R15 and 225/45R15 (NA/NB): NA, NB (retailer stated) 195/50R15 was a factory size with 15 in wheels on the 1994 NA and the 1999 NB, both 1.8. unconfirmed: other engines. A tyre needs the matching wheel, not a certain engine
- WHT-038 Nankang CR-S 205/45R17 (NC, ND): NC, ND (retailer stated) 205/45R17 is the stock 17 in size of the 2008 NC and of the 2016 and 2019 ND (US 2.0 cars). unconfirmed: NC-1.8 and ND-1.5 (16 in wheels as standard). A tyre needs the matching wheel, not a certain engine
- WHT-039 Hankook Ventus R-S4 225/45R15 (NA/NB): NA, NB (unknown) 225/45R15 needs a 15x7 to 15x8 wheel; the pages seen name no car. unconfirmed: every NA and NB
- WHT-040 Nankang AR-1 195/50R15 (NA/NB): NA, NB (retailer stated) 195/50R15 was a factory size with 15 in wheels on the 1994 NA and the 1999 NB, both 1.8. unconfirmed: other engines. A tyre needs the matching wheel, not a certain engine
- WHT-041 Toyo Proxes R888R 195/50R15 82V (NA/NB): NA, NB (retailer stated) 195/50R15 was a factory size with 15 in wheels on the 1994 NA and the 1999 NB, both 1.8. unconfirmed: other engines. A tyre needs the matching wheel, not a certain engine
- WHT-042 Toyo Proxes R888R 205/45R17 (NC, ND): NC, ND (retailer stated) 205/45R17 is the stock 17 in size of the 2008 NC and of the 2016 and 2019 ND (US 2.0 cars). unconfirmed: NC-1.8 and ND-1.5 (16 in wheels as standard). A tyre needs the matching wheel, not a certain engine
- WHT-043 Avon ZZR 195/50R15 and 205/50R15 (NA/NB): NA, NB (retailer stated) 195/50R15 was a factory size with 15 in wheels on the 1994 NA and the 1999 NB, both 1.8. unconfirmed: other engines. A tyre needs the matching wheel, not a certain engine
- WHT-044 Dunlop Direzza DZ03G 205/50R15 (NA/NB): NA, NB (unknown) 205/50R15 needs a 15 in wheel; the page names no car. unconfirmed: every NA and NB
- WHT-045 Dunlop Direzza DZ03G 215/45R17 (NC, ND): NC, ND (unknown) slightly larger than the stock 205/45R17; the page names no car. unconfirmed: every NC and ND
- WHT-046 Hoosier R7 205/50R15 (NA/NB): NA, NB (unknown) 205/50R15 needs a 15 in wheel; the pages name no car. unconfirmed: every NA and NB
- WHT-048 Nankang SL-1 200/580R15 slick (NA/NB): NA, NB (unknown) 15 in race size close to 205/50R15; the page names no car. unconfirmed: every NA and NB
- WHT-049 Nankang SL-1 210/610R17 slick (NC, ND): NC, ND (unknown) 17 in race size close to 205/45R17; the page names no car. unconfirmed: every NC and ND
- WHT-050 Hoosier 215/580R15 radial slick (NA/NB): NA, NB (unknown) 15 in race size; the page names no car. unconfirmed: every NA and NB
- WHT-053 Hoosier Radial Wet H2O 225/45R15 (NA/NB): NA, NB (unknown) 225/45R15 needs a 15 in wheel of 7 to 8.5 in; the pages name no car. unconfirmed: every NA and NB
- WHT-054 MRF ZWR wet tyre 195/50R15 (NA/NB): NA, NB (retailer stated) 195/50R15 was a factory size with 15 in wheels on the 1994 NA and the 1999 NB, both 1.8. unconfirmed: other engines. A tyre needs the matching wheel, not a certain engine
- WHT-055 MRF ZWR wet tyre 205/45R17 (NC, ND): NC, ND (retailer stated) 205/45R17 is the stock 17 in size of the 2008 NC and of the 2016 and 2019 ND (US 2.0 cars). unconfirmed: NC-1.8 and ND-1.5 (16 in wheels as standard). A tyre needs the matching wheel, not a certain engine
- WHT-057 Avon ACB10 Sport cross-ply 7.0/22.0-15 (NA/NB): NA, NB (unknown) needs a 15 in rim; the pages name no car. unconfirmed: every NA and NB
- WHT-059 Kevlar-reinforced Nankang AR-1 215/45R17 (NC, ND): NC, ND (unknown) slightly larger than the stock 205/45R17; the page names no car. unconfirmed: every NC and ND
- WHT-060 205/50R15 on a 15x7 or 15x8 wheel (NA/NB): NA, NB (manufacturer stated) Flyin' Miata: ideal size for most on its 15x8 +36, fits NA and NB with no fender modifications; on the 15x7 +23 a slight fender roll may be needed
- WHT-061 225/45R15 on a 15x9 wheel (NA/NB): NA, NB (manufacturer stated) Fits an NB on 15x9 unmodified, an NA needs a fender roll
<!-- /generated:matrix -->
