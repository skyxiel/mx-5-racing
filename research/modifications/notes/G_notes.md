# G: aerodynamics (AER-001 to AER-052)

**Bottom line.** There is real MX-5 data, but we have not read it at source: the aero sites are still blocked, so the numbers below are search-result text and every entry built on them is `low`. No generation has a sourced, balanced front + rear package that is ready for the simulator. Three come close (last section).

## 1. Theory
Force on the car, for each axle and for drag:

`F = ½ · ρ · v² · C · A`

ρ is air density (kg/m³), v is speed through the air (m/s), C is the coefficient and A the reference area (m²). The simulator needs only the product C·A. A published force converts directly: `C·A = F / (½ρv²)`. At 100 mph (44.704 m/s) and ρ = 1.225 kg/m³, ½ρv² = 1224 Pa, so **100 lbf at 100 mph = 0.363 m²**. A coefficient converts only if its reference area is known, and most sources do not give it.

Force grows with v²: a part worth 100 lbf at 100 mph gives 36 lbf at 60 mph and 25 lbf at 50 mph.

**Balance.** Aero balance is front downforce / total downforce. If it equals the front share of the weight (0.52 for the road ND2, RR-005), grip rises at both ends together. Tyre load sensitivity shifts the ideal a little.
- Front device only: front load rises with v² and the rear gains nothing (a device ahead of the front axle also lifts the rear). The car becomes more nervous the faster it goes.
- Rear device only: a wing behind the rear axle also unloads the front by its lever. The car understeers more and more with speed.
- So the balance can be fine at 50 mph and wrong at 100 mph. That is why every one-ended entry recommends its opposite number.

**What each part does (theory).**

| Part | Mechanism | Trap |
|---|---|---|
| Splitter | High pressure on top, fast low-pressure air below | Needs a sealed air dam or bumper; very sensitive to height; the blade must carry its own load into the chassis |
| Lip | Less air under the car | A plastic styling lip has no data; do not give it splitter numbers |
| Spoiler | Raises pressure on the boot, tidies the wake | Little effect documented by product |
| Wing | Section lift × area; adds induced drag | Works in the air the roof leaves it |
| Diffuser | Slows underfloor air back to ambient, lowering pressure ahead of it | Needs a flat floor and a seal |
| Side skirt | Seals the floor | Little use without a low-pressure floor |
| Flat floor | Less friction and turbulence | Traps heat |
| Bonnet vent | Lets radiator air out upwards | Wrong position lets windscreen pressure in |

## 2. Measured data found
**Track test, Occam's Racer, Watkins Glen** (load cells under the springs, pitot tube, coast-downs). Air dam, 4 in splitter, 60 in wing at roof height, windows open. Negative = downforce. Only the roof changes:

| Roof | C_L front | C_L rear | C_L total | C_D | Front share | Entry |
|---|---|---|---|---|---|---|
| Open | -0.20 | -0.23 | -0.43 | 0.43 | 47% | AER-044 |
| Chop top | -0.20 | -0.33 | -0.53 | 0.45 | 38% | AER-045 |
| OEM hard top | -0.17 | -0.84 | -1.01 | 0.48 | 17% | AER-046 |
| Fastback | -0.12 | -1.09 | -1.20 | 0.41 | 10% | AER-047 |

- **Open roof:** the wing loses about three quarters of its rear downforce against the hard top. By accident that leaves the balance near the weight distribution.
- **Hard top:** more than twice the total, but strongly rear-biased.
- **Splitter alone:** 0.38 of front C_L and slightly less drag (AER-001).
- **Consistency check (ours):** the table's horsepower column gives the same effective area, 1.49 to 1.50 m² at ρ = 1.225, for all four rows. The rows therefore belong together, but the true area and air density are unknown. We convert with 1.50 and 1.67 m² (18 sq ft, used elsewhere by the same author) and keep the range.

**A2 wind tunnel, same author, an NA** (2024; full data only in a paid 54-page report): vents on a car with splitter and wing, +11.4 lbf front at 100 mph (AER-037). A diffuser without a flat floor gained 15 lbf at the rear and lost 14.5 lbf at the front for 3.5 lbf of drag; its test car is not identified (AER-025). The tunnel floor does not move, so underbody results are the least reliable.

## 3. Stock cars
| Gen | C_D | Lift | Frontal area |
|---|---|---|---|
| NA | 0.38 (reference sites); a 1998 magazine quote implies 0.39 | 106 lbf **lift** and 141 lbf drag at 100 mph (vendor, CFD), C_L·A ≈ +0.39 m², C_D·A ≈ 0.51 m² | 17.7 sq ft (1.64 m²), forum |
| NB | 0.36 (reference site, "claimed") | none found | none found |
| NC | Mazda: 0.34 soft top, 0.32 folding hard top. Auto Bild tunnel, second-hand: 0.45 roof open, 0.39 soft top, 0.37 hard top | CFD thesis: C_L +0.084, C_D 0.393 | 1.62 m² (thesis model, 2 × 0.81) |
| ND | 0.35 soft top / 0.36 RF (magazine site, no primary source) | none found | none found |

Mazda's US specification decks for the ND have a "Coefficient of Drag (cd)" row, but the value is missing from the text we could see. Opening that PDF would settle a gap the project has had since phase 1.

## 4. Conflicts
1. **Verus ND canards:** 60 lbf and -10 lbf drag (seller, page read) against 54 lbf and -14 lbf (maker's blog). Both kept. Either way C_L·A is about -0.20 to -0.22 m², and how it splits between the axles is not stated.
2. **NC drag:** Mazda 0.34, Auto Bild 0.39, thesis CFD 0.393.
3. **Fastback:** "129.7%" of the hard-top rear downforce is a gain of 30%, not 130%. The table settles it (-1.09 against -0.84). Some posts repeat it as "130% more".
4. **Splitter test:** the 69 lbf loss and the 0.38 coefficient change do not match at 90 mph unless speed or area differs from what we assume.
5. **Reference area:** the A2 vent result implies about 2.1 m², the track test about 1.5 m². Never mix coefficients from the two.
6. **Nine Lives NC kit:** "1,026 lbs" of downforce with no speed. Unusable. The same maker's NA estimate is 193 lbf at 100 mph.
7. **"69% aero balance"** (Nine Lives CFD) has no definition and does not agree with the 10 to 47% measured on the track car.
8. **Track Dog splitters** are listed as extending 2.5' (feet). Surely inches, but recorded as printed.

## 5. What the data does not cover
- **Ride height and rake.** Splitter and floor forces change quickly with ground clearance, and braking pitches the nose down. Every figure here is for one unstated height. A constant C·A will overstate front downforce at some heights and miss it at others.
- **Yaw.** All tests are straight ahead. In a corner the wing and splitter meet the air at an angle.
- **Roof and windows.** Only one test compares roofs, all with windows open. The ND soft top and RF have no data.
- **Splitter mounting loads and areas**, wing section tables and most part masses.
- **Cooling.** Vents are sold for it, but no temperature or flow figure was found.

## 6. Interactions
- Wing with roof (above); wing with splitter; diffuser with flat floor and exhaust; vents with splitter and radiator ducting.
- Real downforce loads the springs: at 100 mph the hard-top set would push the rear down by roughly 1.5 to 1.7 kN, so spring rate and ride height become part of the aero set-up.
- Splitters and wings are masses at the ends of the car: they raise yaw inertia and, for a wing, the centre of gravity.
- More downforce raises brake and tyre loads at speed, not at low speed.

## 7. What the simulator can use today
- Drag acts (`aero.drag_area_CdA`, 0.7 m², ASSUMED). The front and rear lift areas exist in `CarSpec` but `Vehicle.cs` does not apply them (PHYSICS_MODEL §7.7: 0, no source). `data/sim_parameters.json` marks both as "acts", which is **wrong today**: a value entered there changes nothing.
- **Sign trap:** `docs/research/aerodynamics.md` §3.2 defines lift as positive; PHYSICS_MODEL §7.7 defines the force as downward. The converted values here use **lift positive**. One convention must be fixed before any number goes in.
- Needed, in order: apply constant front and rear lift areas; then the wing model of §7.7 (needs a section table); then ride-height and pitch maps (no data); cooling flow last.
- Nothing here fits the Cup car: its bodywork must stay as delivered.

## 8. Is there a sourced, balanced front + rear package?
| Gen | Best candidate | Verdict |
|---|---|---|
| NA / NB | Track test, open roof (AER-044): 47% front, C_L·A about -0.30 to -0.33 front and -0.34 to -0.38 rear | Measured and close to balanced, but the generation, area and ride height are not confirmed. **Not ready; the first page to open.** |
| NC | CFD thesis with splitter, diffuser and wing (AER-051): C_L -0.519, pitching moment back near stock | Balanced by design, CFD only, no axle split. **Not ready.** |
| ND | None. Verus sells a matched splitter and wing but its figures are in a packet we could not read | **No.** |
