# The missing numbers for stage 2 (package 2.8)

Written 2027-01-02. **Proposal: nothing here is in the car data yet** (ADR-019). Each package enters the rows it uses and bumps the definition version. Sources were read on 2027-01-02, mostly through a text extraction of the page or PDF, so figures drawn only as graphs were not read.

How to read the tables: **use** is the proposed value, **range** the low and high case to run on the bench. PUBLISHED = a source states it. ESTIMATED = worked out here from sources, reasoning given. ASSUMED = engineering judgement with no source; treat the range as the real answer. "Road" is the ND2 Club, "Cup" the 2026 Cup car.

## 1. What changed most
1. **Mazda has published ND suspension geometry** in its paper on the 2022 posture control (RR-340): anti-dive 3.7 deg front, anti-lift 22.2 deg rear, centre of gravity 0.480 m. It also says the rear roll centre is relatively high compared with the front, without a height.
2. **The tyre stiffness estimate now has a method behind it.** The unsourced 230 kN/m agrees with a published formula for radial tyres.
3. **Camber stiffness has a bounded ratio** from two textbooks. It can no longer be left at zero for want of a source.
4. **The engine's closed-throttle drag is measured** by the US EPA on a close relative of this engine, and is higher than ours at high rpm.
5. **The wheel corner weight is now mostly built from weighed parts**, thanks to forum pages the owner pasted: 35 kg holds up.
6. **The road car's springs are probably too soft in our data.** See section 3.

## 2. For package 2.3: tyre springiness and wheel weight

| Quantity | Use | Range | Unit | Tag | Source and reasoning |
|---|---|---|---|---|---|
| Vertical stiffness, road 205/45 R17, 220 kPa hot | 230 | 195–260 | kN/m | ESTIMATED | Rhyne formula (below) gives 232 |
| Vertical stiffness, Cup 20/61-17, 220 kPa hot | 235 | 200–290 | kN/m | ESTIMATED | Same formula, 207 x 607 mm (RR-344), gives 234. It is for road radials; a race carcass may be stiffer, so the range leans upwards |
| Change with pressure | +0.75 | 0.6–0.9 | % per % of gauge pressure | ESTIMATED | RR-343 measured +12 to 14 % for 216 to 264 kPa, about 0.6; the formula gives about 0.85 |
| Vertical damping of a rolling tyre | 200 | 50–500 | N s/m | ASSUMED | 200 is 3 to 4 % of critical at wheel hop. Wong's table gives 360–800 for a 7.5-16 tyre dropped **without rolling** (RR-345), so that is an upper guide. RR-342 found it small enough to leave out |
| Unloaded radius, Cup tyre | 0.3035 | ±0.002 | m | PUBLISHED | Inflated diameter 607 mm, circumference 1907 mm (RR-344). Data has 0.305 |
| Wheel with tyre, road | 17.1 | 15.6–17.4 | kg | PUBLISHED, medium | Weighed by Good-Win Racing on US 2016 cars: 37.65 lb (17.1 kg) with the LE wheel, 35 lb (15.9 kg) with the BBS wheel, both with 205 Bridgestones (RR-362). One owner weighed 15.6 kg with a Rays wheel and used tyre (RR-346) |
| Wheel with tyre, Cup | 16.5 | 15–18 | kg | ESTIMATED | Tyre 9 + forged wheel 7.5, both ASSUMED. Neither Michelin nor Mazda states a weight in what was read |
| **Unsprung mass per corner, front** | 35 | 32–38 | kg | ESTIMATED, mostly from weighed parts | Parts table below: 34.9 |
| **Unsprung mass per corner, rear** | 35 | 30–40 | kg | ESTIMATED, partly from weighed parts | Parts table below: 25.5 weighed, about 9.5 estimated |

- **Formula (RR-341):** K = 9.80665 x [0.00028 P sqrt((1.03 - 0.004 AR) S D) + 3.45] N/mm, with P in kPa, S section width and D diameter in mm, AR the aspect ratio. The paper's abstract was read, **its formula was not**: the coefficients are from memory. They were checked against the values in RR-342 for 215/45 R16, which that paper took from an empirical relation: 216 and 261 here, 215.5 and 260.9 there. Those are formula results too, **not a second measurement**. Package 2.3 then found the formula quoted with all its coefficients (RR-367): the same as here.
- **Result:** the 35 kg that was only a placeholder holds up, and its range is now narrower. The Cup car has other wheels, tyres, discs and front calipers, which were not weighed; use the same 35 kg with 30 to 40.
- **Expect:** with the Cup values (230 kN/m, wheel rates in section 3) wheel hop is about 14 Hz at both ends, the body about 1.9 Hz front and 2.0 Hz rear, and the tyre squashes about 12 mm at rest.

**Weighed parts of a 2016 ND (RR-362, non-Brembo, pasted from the forum by the owner).** Parts that move with the wheel at one end count half.

| Part | Front, lb (kg) | Rear, lb (kg) | Counted |
|---|---|---|---|
| Wheel and tyre, LE | 37.65 (17.08) | same | all |
| Disc | 13.10 (5.94) | 8.45 (3.83) | all |
| Caliper with pads | 8.95 (4.06) | 7.75 (3.52) | all |
| Brake line | 0.35 (0.16) | 0.30 (0.14) | half |
| Upright | 4.1 (1.86), one post | not given | all |
| Hub and bearing | 4.84 (2.20), **assumed by the poster** from the previous car's part | not given | all |
| Lower / upper arm | 5.91 / 2.2 (2.68 / 1.00), one post | links not given | half |
| Damper, non-Bilstein | 4.15 (1.88) | 4.65 (2.11) | half |
| Spring, steering or toe link | not given; 0.9 kg counted, ASSUMED | not given | half |
| Rear upright, hub, links, spring, half a driveshaft | – | not given; 9.5 kg counted, ASSUMED | – |

These are 2016 cars; the same weights on the ND2 are ASSUMED. The two discs were weighed by two people who agree within 0.05 lb.

## 3. For package 2.4: suspension shape, springs and movement

**What 2.4 used (2027-01-02, ADR-324).** Package 2.4 searched again and found more: Mazda's own camber by ride height, front and rear (RR-072 read again, RR-380), three roll-centre figures of the first MX-5 (RR-347, RR-384), toe change of other cars (RR-385) and four fitted tyres with camber terms (RR-386 to RR-390). Where the proposals below differ from the car data, the car data is right (PHYSICS_MODEL §7.20.1 and §7.20.4). Springs of the road car: 27.3 and 17.5 N/mm. The ranges for the camber numbers were widened by the fitted tyres.

| Quantity | Low | Use | High | Unit | Tag | Source and reasoning |
|---|---|---|---|---|---|---|
| Roll centre front, road | 20 | 40 | 60 | mm | ESTIMATED, low | Two uncited forum posts give a Miata 25 and 60 front (RR-347); a Lotus Elise is quoted at 30 (RR-348) |
| Roll centre rear, road | 70 | 110 | 120 | mm | ESTIMATED, low | Same posts: 110 and 120; Elise 75. Mazda confirms rear above front for the ND (RR-340) |
| Roll centre front, Cup | 0 | 20 | 50 | mm | ASSUMED | The Cup car sits lower, which lowers the roll centre of a double wishbone. The road ride height to compare with is not in the data |
| Roll centre rear, Cup | 60 | 90 | 120 | mm | ASSUMED | As above |
| Camber gain, front and rear | 0.012 | 0.020 | 0.030 | deg/mm | ESTIMATED, low | No ND figure found. Elise quoted at 0.012 front and 0.018 rear (RR-348). Gives 0.6, 1.0 and 1.5 deg over 50 mm |
| Same, as `camber_roll_factor` | 0.84 | 0.74 | 0.61 | – | ESTIMATED | 1 - half track x gain. Now 1, meaning no gain at all |
| Anti-dive angle, front | – | 3.7 | – | deg | PUBLISHED | RR-340, 990 kg Roadster (1.5). Same arms on the 2.0 and Cup car ASSUMED |
| Anti-lift angle, rear (braking) | – | 22.2 | – | deg | PUBLISHED | As above. Measured from the tyre contact, as the brakes are on the wheel |
| Rear anti-squat slope (driving) | 0.1 | 0.2 | 0.3 | – | ASSUMED | The differential is on the body, so the line starts at the wheel centre: 0.408 - 0.303 / swing arm. The arm length (1 to 3 m) is unknown |
| Motion ratio front | 0.65 | 0.70 | 0.75 | – | ESTIMATED | HKS states a lever ratio of 1.40, so 0.714 (RR-350); earlier sources 0.65 to 0.70; an owner estimates 0.75. A forum post asks whether 0.71 is confirmed (RR-363): a question, not a source |
| Motion ratio rear | 0.88 | 0.91 | 1.00 | – | PUBLISHED | HKS 1.10, so 0.909 (RR-350). Mazda says the damper ratio was set to 1:1 by mounting it on the hub carrier (RR-352); HKS's 1.10 fits that with a leaning damper (inferred) |
| Springs, road Club, front | 23.5 | 27.3 | 29.6 | N/mm | PUBLISHED, low | A forum poster "believes" 27.3 front (RR-363). An owner's table of Mazda springs: 2.0 RS 29.6 / 16.9, 2.0 VS 26.9 / 14.5, 1.5 S 22.2 / 11.6, from 3.02 / 1.72, 2.74 / 1.48, 2.26 / 1.18 kgf/mm (RR-353; columns not labelled, front / rear inferred) |
| Springs, road Club, rear | 11.8 | 17.5 | 17.5 | N/mm | PUBLISHED, low | Same post: 17.5 for the Club, 14.0 for the others. The data holds 23.5 / 11.8, close to the 1.5 car |
| Springs, Cup | – | 500 / 300 | – | lbf/in | PUBLISHED-INCOMPLETE | No change; nothing new found on the unit |
| Helper spring, Cup | 10 | 15 | 25 | N/mm | ASSUMED | Other makers' helpers: HKS 19.8 N/mm (RR-350), about 10 called typical. Hardly matters on the ground: it is closed at rest |
| Droop from rest, front (wheel) | 40 | 50 road, 60 Cup | 90 | mm | ESTIMATED | Road: HKS leaves 36 mm at the damper, x 1.40 = 50. Cup: the main spring is free after 59 mm |
| Droop from rest, rear (wheel) | 40 | 64 road, 55 Cup | 90 | mm | ESTIMATED | Road: HKS 56 to 60 mm x 1.10 = 62 to 66. Cup: free after 53 mm |
| Bump from rest, front / rear (wheel) | 70 / 65 | 88 / 85 | 100 / 100 | mm | ESTIMATED | HKS 63 and 70 to 89 mm at the damper. Includes squeezing the bump rubber. That kit is not Mazda's damper |
| Gap to the bump rubber | 30 | 50 | 70 | mm | ASSUMED | No source. Fits inside the travel above, so no reason to change it |

- **How the Mazda angles act:** under braking, the links carry tan(angle) x brake force as vertical force on the body. With 70 % front braking that cancels about 22 % of the dive and 59 % of the rear lift.
- **Keep roll centre and camber gain in matching cases** (low with low). Do not mix freely: both come from the same arms.
- **The road springs need a decision before use.** The bench should compare 23.5 / 11.8 with 27.3 / 17.5. Two separate, weak sources now both say the 2.0 car is stiffer than our data. The road tyre was fitted with the softer pair.
- **A rear motion ratio of 0.56 is not adopted.** The same forum post asks whether 0.56 is confirmed. It conflicts with HKS and with Mazda's own paper, and it would put the rear body frequency at 0.7 to 0.8 Hz, far below the front's 1.1. With 0.91 and the Club spring it is about 1.2 Hz.

### Camber and the tyre

| Quantity (key) | Low | Use | High | Tag | Source and reasoning |
|---|---|---|---|---|---|
| Camber stiffness / load (`tyre.camber_stiffness`) | 1.0 | 1.4 | 2.0 | 1/rad, ESTIMATED | Blundell and Harty: cornering up to 20 times camber per degree for a typical car tyre. Abe: camber normally under one tenth (both RR-354). Our normalised cornering stiffness is 20, so 1.0 to 2.0; 1.4 is the geometric middle. Wong agrees on direction: under a fifth for radials (RR-345) |
| Grip loss with camber (`tyre.camber_mu_loss`) | 7 | 13 | 25 | 1/rad2, ASSUMED | No measured figure found. Chosen so that the tyre's best lean is about 2.5 deg |

- With our formula the best lean is camber stiffness / (2 x grip x loss). With 1.4 and 13 that is 2.5 deg and about 2.4 % more grip than upright. The case range (1.4 with 25, 1.4 with 7) gives 1.3 to 4.6 deg.
- **Support for that size:** Michelin's guide for the earlier Cup tyre in this size allows -1.0 to -4.0 deg and no running beyond (RR-355), and the Cup baseline is -2.8 / -3.0. That is a durability rule, so it only shows the best lean is not far outside.
- This is the softest number in the package. Judge it by direction and by the skidpad, not as data.

## 4. Brakes (package 2.7)

| Quantity | Use | Range | Tag | Source and reasoning |
|---|---|---|---|---|
| Cup front disc | 310 x 28 mm, two-piece, slotted | – | PUBLISHED | Mazda Motorsports (RR-048, **now read**) |
| Cup front pistons | 36 and 30 mm, two of each per caliper | – | PUBLISHED | Seal kits for 36 and 30 mm (RR-048). Two of each is inferred from four pistons |
| Road front disc; minimum thickness | 280 x 22; 20 mm | – | PUBLISHED | Brembo catalogue (RR-050, **now read**) |
| Rear disc, both cars; minimum | 280 x 9.5; 7.5 mm | – | PUBLISHED | RR-050 |
| Road front piston; rear piston | 51; 38 mm | – | PUBLISHED | RR-050, rebuilt calipers. The front agrees with Flyin' Miata's "3.0 square inch", matched to the factory |
| Effective radius, Cup front / road front / rear | 130 / 115 / 118 mm | ±5 | ESTIMATED | Disc radius less half the pad depth (ASSUMED 45 to 50 mm) |
| Front share at equal pressure and pad grip | Cup 0.63, road 0.64 | 0.60–0.68 | ESTIMATED | From the rows above. That they match fits Mazda's remark that the kit works with the standard ABS |
| Pad grip, Cup | 0.45 | 0.38–0.55 | ASSUMED | PAGID's charts run 0.25 to 0.60 (RR-356), but the Cup part numbers are not linked to a compound |
| Pad grip, road | 0.38 | 0.30–0.45 | ASSUMED | No source |
| Line pressure at full pedal | 100 | 70–140 bar | ASSUMED | Locking a loaded front wheel needs about 74 bar in both cars with these numbers |
| Disc mass: road front / rear / Cup front ring | 5.94 / 3.83 / 6.0 kg | road ±2 %, Cup ±20 % | Road PUBLISHED, Cup ESTIMATED | Road weighed (RR-362). Cup ring from geometry: iron at 7200 kg/m3, 68 % solid |
| Master cylinder, pedal ratio, booster | unknown | – | UNKNOWN | Not needed if the pedal commands line pressure, which is the advice here |

## 5. Air, mass and engine

| Quantity | Use | Range | Tag | Source and reasoning |
|---|---|---|---|---|
| Drag area, road car, roof up | 0.75 | 0.63–0.86 m2 | ESTIMATED | Top speed 219 km/h claimed, 217 measured (RR-357). In 5th that is 7000 rpm, the power peak, and needs 0.79 to 0.89; in 6th it needs 0.67 to 0.74. An often quoted drag coefficient of 0.35, which has **no official source**, with 1.8 m2 gives 0.63 |
| Drag area, Cup car | 0.70 | 0.60–0.85 m2 | ASSUMED | No change; nothing found |
| Frontal area | 1.80 | 1.71–1.86 m2 | ESTIMATED | 0.84 x width x height, 1.735 x 1.235 m |
| Lift, front and rear | 0 | -0.115 and -0.19 m2 | UNKNOWN, range ESTIMATED | No MX-5 figure found. The low case borrows a computed result for a Nissan 350Z: 188 lb of lift at 150 mph, 62 % rear (RR-358). In the code **plus is downforce**, so lift is negative |
| Centre of gravity height, road | 0.480 | 0.47–0.49 m | PUBLISHED | RR-340, 990 kg car. Car and Driver's 18.5 in (0.470) agrees |
| Centre of gravity height, Cup | 0.45 | 0.43–0.47 m | ESTIMATED | No change: lower ride height, no roof |
| Roll, pitch, yaw inertia | 410 / 1500 / 1600 | ±12 % | ESTIMATED | No change. Mazda says only that yaw inertia is 11 % below the previous car (RR-359). NHTSA's "small passenger car" mean is 393 / 1632 / 1799 at 969 kg sprung (RR-360), in line for a longer car |
| Closed-throttle drag torque | 14.3 + 0.042 w | ±15 % | N m, w in rad/s, ESTIMATED | Line through five EPA points on a 2014 SKYACTIV-G 2.0 (RR-349): 20.6 N m at 1400 rpm, 28.8 at 3850, 33.5 at 4050, 35.0 at 4450, 42.7 at 6500. Data has 15 + 0.03 w: 35 N m at 6500 rpm, 18 % low |
| Engine inertia | 0.15 | 0.10–0.20 kg m2 | ASSUMED | EPA used 0.10 from a rule on engine size, not a test. No ND figure |
| Throttle body | 65 | – mm | PUBLISHED, low | Fab9 on the standard part (RR-351). Mazda gives 55 mm for the 1.5 |

**Part throttle (package 2.9).** Share of full-load torque by throttle-blade travel, from `tools/research/part_throttle.py` (air flow through a 65 mm butterfly):

| Blade | 1000 | 2000 | 3000 | 4000 | 5000 | 6000 | 7000 rpm |
|---|---|---|---|---|---|---|---|
| 0 % | -0.01 | -0.13 | -0.15 | -0.16 | -0.18 | -0.21 | -0.25 |
| 10 % | 0.81 | 0.45 | 0.20 | 0.06 | -0.03 | -0.11 | -0.18 |
| 20 % | 0.96 | 0.86 | 0.72 | 0.56 | 0.41 | 0.27 | 0.15 |
| 30 % | 0.99 | 0.96 | 0.90 | 0.83 | 0.75 | 0.66 | 0.56 |
| 40 % | 1.00 | 0.98 | 0.96 | 0.93 | 0.89 | 0.85 | 0.79 |
| 60 % | 1.00 | 1.00 | 0.99 | 0.98 | 0.97 | 0.96 | 0.95 |
| 100 % | 1 | 1 | 1 | 1 | 1 | 1 | 1 |

ESTIMATED, shape only. **It is the blade, not the pedal.** The car is drive-by-wire and Mazda's pedal map is unknown, so a blade map used directly would feel far too sudden at low rpm. Options for 2.9: today's straight pedal-to-torque line (the computer evens it out), or a cable-throttle feel from this table. This is a choice, not a fact. EPA also notes that below about 75 N m the engine throttles conventionally and above that it uses valve timing (RR-361), which the table leaves out.

## 6. Proposed register entries
Ids from RR-340 as reserved for stage 2. Each package adds the rows it uses to `RESEARCH_REGISTER.md`; 2.3 added RR-341 to 346 and 362.

| Id | Source | Read | Reliability |
|---|---|---|---|
| RR-340 | Mazda Technical Review 2022, no. 31, Kinematic Posture Control, table 1. https://origin.wwwmazdacom.mazda.com/globalassets/en/assets/innovation/technology/gihou/2022/files/2022_no031.pdf | Yes | High |
| RR-341 | Rhyne, Development of a Vertical Stiffness Relationship for Belted Radial Tires, Tire Science and Technology 33(3). https://tst.kglmeridian.com/view/journals/tist/33/3/article-p136.xml | **Abstract only** | Medium |
| RR-342 | The Influence of Run-Flat Tires on the Ride Comfort and Dynamic Behavior of the Vehicle, MDPI. https://www.mdpi.com/2079-9292/15/16/3636 | Yes | Medium; values from formula and graphs |
| RR-343 | Tyre Vertical Dynamic Stiffness and Damping Using Flat Trac, SAE 2026-26-0607. https://saemobilus.sae.org/papers/experimental-evaluation-tyre-vertical-dynamic-stiffness-damping-ride-model-applications-using-flat-trac-2026-26-0607 | Abstract only | High for the trend |
| RR-344 | APR, Michelin 20/61-17 Pilot Sport Cup Hard. https://apr-europe.com/en/tires/20-61-17-tl-pilot-sport-cup-hard-rfid-competition-mi/ (same sizes for Cup T in https://pneu-sport.cz/download/catalog-michelin-circuit.pdf) | Yes | Medium |
| RR-345 | Wong, Theory of Ground Vehicles, chapter 1, table 1.9 and pp. 42–43. https://isy.gitlab-pages.liu.se/fs/en/courses/TSFS02/Lectures/WongChapter1.pdf | Yes | High; not modern car tyres |
| RR-346 | Wheel and tyre weights, MX-5 Owners Club forum. https://forum.mx5oc.co.uk/t/wheel-tyre-weights/127845 | Yes | Low; one weighing |
| RR-347 | Roll center heights, eng-tips forum. https://www.eng-tips.com/threads/roll-center-heights-i-apologize-in-advance.431615/ | Yes | Low; no origin given, one post means the first Miata |
| RR-348 | Roll centers, LotusTalk forum. https://www.lotustalk.com/threads/roll-centers.76108/page-3 | Yes | Low; poster unsure of accuracy |
| RR-349 | EPA, engine map procedure for the 2014 Mazda 2.0 SKYACTIV. https://www.epa.gov/sites/default/files/2016-11/documents/procs-gen-eng-fuel-cons-map-2014-mazda-2-0l-skyact.pdf | Yes | High; not the ND2 engine |
| RR-350 | HKS Hipermax data, Roadster ND5RC and ND5RE. https://www.hks-power.co.jp/product_db/hipermax/db/31715 and /36714 | Yes | Medium; 1.5 cars |
| RR-351 | Fab9, 68 mm throttle body for the ND. https://fab9tuning.com/bosch-68mm-high-volume-throttle-body-nd-mx-5 | Yes | Low (seller) |
| RR-352 | Mazda Technical Review 2015, no. 23, ND chassis. https://www.mazda.com/content/dam/mazda/corporate/mazda-com/ja/pdf/innovation/monozukuri/technology/tech-review/2015/2015_no023.pdf | Text; **graphs not read** | High |
| RR-353 | Mazda standard springs, Minkara review. https://minkara.carview.co.jp/userid/3589396/car/3513628/12649826/parts.aspx | Yes | Low |
| RR-354 | Camber angle excerpts (Blundell and Harty 2015; Abe 2015), ScienceDirect. https://www.sciencedirect.com/topics/engineering/camber-angle-gamma | Excerpts | Medium |
| RR-355 | Michelin customer racing guide, circuit. https://www.horag.com/de/documents/reifen/michelin-guidepro-motorsport-circuit-en.pdf | Yes | High; earlier Cup T tyre |
| RR-356 | PAGID RST friction compounds. https://www.design911.com/uploads/images/product/pagid/Pagid_RST_Friction-Compound.pdf | Yes | Medium |
| RR-357 | Zeperfs, MX-5 2.0 184 PS. https://zeperfs.com/en/fiche7495-mazda-mx-5-iv-2-0-skyactiv-g.htm | Yes | Medium |
| RR-358 | Grassroots Motorsports, virtual wind tunnel part 2 (350Z). https://grassrootsmotorsports.com/articles/against-wind-part-2/ | Yes | Low for an MX-5 |
| RR-359 | Mazda Technical Review 2015, no. 18, ND packaging. Same folder as RR-352, `2015_no018.pdf` | Yes | High |
| RR-360 | Heydinger et al. 1999 class means, in Penn State ME 481 notes. https://www.me.psu.edu/sommer/me481/notes_07_04.pdf | Yes | Medium |
| RR-361 | EPA, SAE 2016-01-1007, 2014 SKYACTIV benchmark. https://www.epa.gov/sites/production/files/2016-10/documents/2016-01-1007-benchmark-hil-operat-2014-mazda-skyactiv-2.0l.pdf | Yes | High |
| RR-362 | ND component weights, forum.miata.net thread 587669, posts 2 to 23 (2015). Pasted by the owner, 2027-01-02 | Yes, the pasted part | Medium for the Good-Win, 949 and Flyin' Miata weighings; low for the arm and upright post |
| RR-363 | ND Motion Ratio & Un-Sprung Weight, forum.miata.net thread 670486, first post. Pasted by the owner, 2027-01-02 | Yes, first post only | Low: asks about the motion ratios, believes the spring rates |

RR-048 and RR-050 change from "not read" to read.

## 7. Still unknown, and the cheapest way to settle it
| Missing | Cheapest way |
|---|---|
| Rear upright, hub, link, spring and driveshaft weights | Later replies in forum threads 670486 and 587669, which the site does not let Claude read |
| Roll centres and camber gain | Hard points measured on a car, or the graphs in RR-352 read by eye |
| Cup tyre stiffness, camber effect, weight | Michelin Motorsport, or a team |
| Drag and lift | A coast-down on a real car, or a magazine wind-tunnel table |
| Cup pad compound, line pressure, ABS in race trim | Flis Performance |
| Pedal map | A logged drive (pedal against throttle) from any ND2 |
