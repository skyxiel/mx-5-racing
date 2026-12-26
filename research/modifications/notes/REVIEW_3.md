# Independent review 3: fragment A2 (engine internals, ECU, displacement, turbo, supercharger)

Reviewer: testing-engineer, 2026-12-26. The reviewer did not write the data and did not change it.

## Result
| | wrong | misleading | minor |
|---|---|---|---|
| Findings (one row each, a row may cover several entries) | 9 | 12 | 10 |

**The copied numbers are right again: no copying error in 70 values.** The errors are in what a number is said to include (software, header, exhaust, which blower), in gaps and shared dependencies, and in the two chart curves, which do not reproduce the printed peaks.

## Method
1. All 73 entries were printed and read by eye, with sources, coverage and `A2_notes.md`.
2. Sample: `random.Random(2026).sample(entries, 18)` plus ENG-112, 113, 114. ENG-112 and 113 are the only entries with curves; ENG-114 was also drawn by the sample, so there are **20** different entries.
3. All 52 pages marked `read` were fetched, not only those of the sample. Sample values were compared one by one; the other pages were read for product text, options, exclusions and prices.
4. Scripts: curves (P against T x omega, peak implied by the torque table), option prices, confidence against source access, `build_mod_database.py --check`.
5. Comparison with A1 (ENG-025, 035, 040, 041).

### Sample
ENG-121, 154, 188, 189, 114, 134, 172, 186, 182, 140, 101, 153, 106, 108, 124, 171, 107, 191, 112, 113

### Error rate in the sample
Values in `stock_spec`, `modified_spec`, `performance_effect.values`, `mass_change` and `cost_gbp`; references to baselines not counted.

| Source of the value | Values | Wrong |
|---|---|---|
| `read` page, compared with the page | 70 | **0** (5 prices are right but described wrongly: W1, M2) |
| derived, arithmetic redone | 1 | 0 |
| `excerpt` | 15 | **not verified** |

In the whole fragment 200 of 283 values come from read pages, a much better share than in A1 to C.
At entry level, 15 of the 20 sampled entries have a finding of some kind (all except ENG-101, 153, 154, 188, 189).

## Findings
"(S)" = in the sample. "Baseline" = `data/baselines.json`. "Inc" = including VAT.

### Wrong
| # | Entry | What is wrong | What the page says | Correction |
|---|---|---|---|---|
| W1 | ENG-107 (S), 108 (S), 109, 110, 126, 127, 130 | `cost_gbp.date` says "parts kit; software extra". The recorded price **includes** the software and the programming cable. `A2_notes.md` section 7 repeats the error ("BBR hardware prices exclude the ECU software"; true only for the ND2 kits). | ENG-107: "£4,940.00 GBP exc VAT"; first option "I need a BBR ECU Connect ProEcu programming cable (+£745)"; "hardware only £4195". 4195 + 745 = 4940. The same sum fits 109 (5595 + 745 = 6340), 126 (4195 + 745), 127 (5195 + 745) and 130 (4195 + 845 = 5040). | Text: "DIY kit with software and cable". Hardware only, inc: 107, 108, 126, 130 £5,034; 109, 110 £6,714; 127 £6,234. Correct the note. |
| W2 | ENG-128 | Three statements are false: confidence "UK page read, but it gives no power figure"; effect "the basis is not stated"; gap "no torque figure". | Tegiwa: "Kit made 225Whp /172 Ft/Lbs @ 7350 rpm" | Add 225 whp = 167782 W and 172 lb-ft = 233.2 N*m, **wheel**. At 7350 rpm 225 hp is only 161 lb-ft, so the 7350 rpm belongs to the power; torque speed not stated. Effect: "225 whp, 172 lb-ft at the wheels (seller)". Delete the gap. `medium` is then right. |
| W3 | ENG-134 (S) | Effect: first test with "stock exhaust". An HKS silencer was fitted. | "Factory catalyzer & center pipe・HKS main muffler"; second test "Proto catalyzer & center pipe・HKS main muffler" | "HKS silencer, factory catalyst and centre pipe". Add: whether the stock runs (150 / 137 whp) had it is not stated. Test 1 at 12 °C, test 2 at 30 °C. Never add a silencer gain on top. |
| W4 | ENG-103, 104, 105, 106 (S) | Gap "US price shown as 0.00 on the page read". 0.00 is the empty shopping cart. | "Estimated total $0.00 USD" is the cart; "[meta og:price:amount]" 4,659.00 / 4,659.00 / 4,579.00 / 4,688.00 USD | Add `price_usd` 4659, 4659, 4579, 4688; delete the gap text. (More missing prices: N1.) |
| W5 | ENG-150, 151, with ENG-160 | The -0.4536 kg in the **piston** entries is the saving of pistons **and** Carrillo rods. ENG-160 books -0.408 kg for the same rods. Fitting both gives -0.86 kg instead of -0.45 kg. | "Use with our Carrillo rods ... **This combination** weighs 1/4 lb per cylinder less than stock." | Set the piston `mass_change` to null, or to the difference (-0.4536 + 0.408 = -0.05 kg, assumption). Put the pair value in the note. |
| W6 | ENG-111 | Dependency "ECU recalibration (EcuTek/**StarChip**) ... sold with or as an option to the kit". StarChip is BBR's product; this is Flyin' Miata's kit, with its own calibration in the box. | "The engine calibration was done by Calibrated Success ... you simply load the calibration in and you're done" | "Calibration supplied with the kit (Calibrated Success)", `basis: source`, S-A2-031. |
| W7 | ENG-184, 185, 186 (S) | Dependency "Dyno mapping, mandatory: the base map only starts the engine safely". The page says otherwise. (The sentence fits only ENG-187: "Base map is pre-loaded to help your engine start".) | "Supplied with rolling road certified and developed basemaps for either turbo or NA setups." | "Recommended: dyno mapping for the actual build". |
| W8 | ENG-185 | (a) The NB car needs no new air temperature sensor, only the stock one. (b) The price contains the optional sensor and boss, so the ECU looks £38.40 dearer than its twins 184 and 186. | "you will need to use the **stock** Intake Air Temperature Sensor - relocate it to the plenum"; "£611.17 exc VAT"; options "+£20.00", "+£12.00"; "DIY: £579.17 +VAT" | (a) Reword, `basis: source`. (b) `cost_gbp` £695.00. |
| W9 | ENG-145 | Gap/note "VAT basis of the option not stated". | Same page: "*All prices exclude VAT" | £450 ex = £540 inc. Delete the note. |

### Misleading
| # | Entry | What is wrong | What the page says, or the calculation | Correction |
|---|---|---|---|---|
| M1 | ENG-112 (S), 113 (S) | **The torque curves do not give the printed power**, and `engine.wot_torque_curve` would take them. ENG-112: the table peaks at 235 bhp (6500 rpm), printed 248 at 7150; at 7150 rpm it gives 216 bhp (-13 %). ENG-113: table peak 187 bhp, printed 210 (-11 %). The entry leaves this open for the 1.5 and says only "do not agree exactly" for the 2.0. | The 1.5 page settles it: "over **150lb.ft** on tap from 3000rpm to just under **7000rpm**". The torque series has 140 lb.ft at 6500 and 7000. The power series gives 175 / 170 / 154 lb.ft at 6000 / 6500 / 7000. | ENG-113: use torque derived from power at 6000, 6500, 7000 rpm: **237 / 230 / 209 N*m**. ENG-112: add the printed point 248 bhp at 7150 rpm = **247 N*m**, and 236 lb.ft at 3250 rpm (the chart stops at 230). Both: drop the 7500 rpm point (limiter; for the 1.5 it also contradicts "more than 150 bhp ... all the way to the 7750rpm limiter"). |
| M2 | ENG-112 (S), 113 (S), 114 (S), 132, 133 | Prices on different bases, so the kits cannot be compared. 112: £4,670 ex is £175 above the stated £4,495, which equals the i-ELOOP parts. 113: £4,920 ex is £425 above, which equals cable + i-ELOOP parts. So the 1.5 kit looks £300 dearer but both cost the same. 114, 132, 133 are hardware only, and 114 includes the catted downpipe. | 112 and 113, both pages: "A DIY version, including **all hardware and software** is also available priced at £4495.00". 114: "CATTED DOWN PIPE (+£200)", "STARCHIP ... INC PROGRAMMING CABLE (+£695)". | 112 and 113: £5,394 inc, "with software, without cable and i-ELOOP parts". With software and cable, inc: 114 £6,108 (catted) or £5,868; 132 £5,988; 133 £7,728. |
| M3 | ENG-107 (S), 109, 112 (S), 128 | Peak power lies **above the stock rev limit** and neither `gaps` nor `physics` says so. With the stock limit the car never reaches the printed power. | Peaks at 7350 (107, 109, 128) and 7150 rpm (112). Baseline: NC 7200 rpm from 2009, 6700 with fuel cut at 7000 on the 2006 car; ND1 6800. ENG-040 (A1) prints BBR's ND1 limiter as 7150 rpm. | Add `engine.rev_limit` and the gap "new limiter not printed; must be at least the power peak". ENG-113: add `engine.rev_limit` 7750 rpm, which the entry already holds as a value. |
| M4 | ENG-120, 121 (S), 122 | The price is for today's kit, the power for another one. The note only says the kit "can differ". | Tested 2015: C30-74 (1.6) with 85 mm pulley, C30-84 with 85 / 80 mm. Sold now: 1.6 "C30-84 blower with 72mm 4-rib pulley"; 1.8 "C30-84 ... 72mm ... or C30-94 with 90mm". June 2020: "We detune it to 10/11 psi". | Record the present blower and pulley. State that no dyno figure exists for the present kit. |
| M5 | ENG-120, 121 (S), 122 | Confidence `high`, but the figures are not plausible for the boost and the doubt stands only in the notes. Wheel power 2.2 times stock at pressure ratio 1.68 to 1.82 (stock 93 / 100 / 110 hp, Flyin' Miata). | Present product pages: "Over 200", "over 220", "over **225** RWHP" (entry 122: 239). 2013 estimate at about 10 psi: 190 / 205 / 215. | `medium`. Add the page's own lower claims and the gap "about 20 % above what boost explains; dyno optimistic". |
| M6 | ENG-120, 121 (S), 122, 123, 124 (S) | Power is not from the kit alone, and the missing parts are not dependencies. 123 and 124 say only "on the stock engine". 123 also lists the intercooler as merely "recommended", though the figure was made with it. | 123: "Stock motor with JRSC header ... Goodwin Mid-pipe and Racing Beat muffler"; 124 the same; 120 to 122: Racing Beat header, mid-pipe, silencer, Spec clutch and aluminium flywheel. | Effect: "with header, mid-pipe, silencer and intercooler". Add them as recommended dependencies ("needed for the printed figure"), so that a header gain is not added again. |
| M7 | ENG-120, 121 (S) | "Forged internals recommended above 10/11 psi" stands beside boost settings of 12/13 and 11/13 psi on a stock engine without comment. | "Forged engine internals are recommended as well for anything above 10/11 psi" (2020); 2015: "For the occasional track day, keep the boost lower for reliability." | Say that the tested settings are above the maker's later limit, and that the upgrade pulley is not for track use. |
| M8 | ENG-143 | Sold as an add-on for the Rotrex kit. ENG-121 already contains it, so a player would pay for it and fit it twice. | S-A2-049: "Kit includes the ROTREX Supercharger, **intercooler**, all required mounting hardware" | Interaction: "Part of ENG-121; only for a kit bought without it." The same for ENG-140/141 with 103 to 106, and ENG-145 with 133 (page: "With the addition of ... Forge Motorsport Intercooler"). |
| M9 | ENG-109, 110, 131 | The kits contain an exhaust; the entries do not say so, or call it a separate dependency. | 109: "With the addition of ... Twin Friction uprated clutch ... exhaust centre section ... Super Sport rear silencer". 131: "4-1 Stainless steel exhaust manifold ... centre section including sports catalyst ... rear silencer". | List the contents as included, `basis: source`. Exclude ENG-053 to 055, 062, 064 and silencers with them. |
| M10 | ENG-126, 127 | Entered for the 1.8 and 2.0 with one gain. The figures are those of the 2.0. 127 has no gap about it. | 127: +144 and "restrict ... to 300 BHP". 158 + 144 = 302 fits the 2.0; 124 + 144 = 268 does not. 126: 158 + 89 = 247 fits its "250BHP intake restrictor". | Gap in both: "gain fits the 2.0; no figure for the 1.8". Do not add +89 / +144 bhp to a 1.8. |
| M11 | ENG-103 to 106 (106 S), 133 | Requirements softened or missing. (a) The radiator is "recommended", the maker requires it for track use. (b) ABS cars (105, 106) need another part. (c) 133: clutch and solid flywheel are "recommended", the page requires them on track. This is a track simulator. | "Cars that see track use ... will also **require** a radiator upgrade." "If your car has ABS, you will need the Aluminum Washer Bottle Relocation kit." 133: "**will be required** for extreme/track use" | Mandatory for track use; add the ABS part. |
| M12 | ENG-125, 135, 163, 164, 170, 171 (S), 181, 182 (S), 183, 194 | `medium`, although every technical number is from an excerpt. ENG-171: the only number (6.20 lb) is an excerpt for an assembly "not confirmed as the same". The checker now reports all ten as errors. | README rule 6: `low` = "every figure seen only in search results" | `low`. |

### Minor
| # | Entry | Finding | Correction |
|---|---|---|---|
| N1 | ENG-111, 140, 141, 142, 150, 151, 160, 171, 172 | A US price is on the page read and not recorded (README rule). | $5,825.99; $409 (140, listed out of stock); $409; $439; $869; $1,099; $1,249; $609; $579.99. Part numbers too: 04-69410 (150), 04-69420 (151), 04-66005 (160), 916-148 (172). |
| N2 | ENG-192 | The torque peak is missing, though the Autocar page the entry cites prints it. ENG-041 (A1) has it. | Add "166lb ft at 4350rpm". It also shows "over 160 to 7500 rpm" is the claim to doubt: 221 bhp at 7800 is 149 lb.ft. |
| N3 | ENG-131 | Date text "page date not stated". The page is dated. The price is a **fitted** one without the EcuTek licence; the other kits are self-install. | "October 18th 2022"; DIY hardware "£5395", with software from "£5990", ex VAT. |
| N4 | ENG-102, 129 | `cost_gbp` holds a 2010 and a 2008 price, against the README ("price asked on the day"). 102: "Priced at £4995.00 **fitted**", but installation says unknown; "DIY ... £3995.00" not recorded. | `cost_gbp` null, old price in a note. |
| N5 | ENG-164 | £264 is one rod; the entry describes the set. | Null, or derived 4 x 264 = £1,056. |
| N6 | ENG-193 | "Standard cams about 180 bhp" omits a condition. The interaction "2.5 Stage Three turbo ... 375 BHP" is in none of the entry's sources. | Page: "approx. 180BHP (**with a good 4-1 manifold**)". Delete or source the 375 BHP. |
| N7 | ENG-140, 141, 142, 143, 145 | Reason "not every number comes from the maker's opened page" is not true: the only other number is our own core volume, and 143 and 145 have none. | "Size or price only; no performance data." |
| N8 | ENG-107 to 110, 112, 113, 126, 127, 130, 131 | The remap has `basis: engineering`, though the page lists it ("BBR Starchip EcuTek RaceRom calibration software"). | `basis: source`, "included". ENG-112: electronic boost control is a £195 option, so "later kits hold ... below 230 ft-lb" is true only with it. |
| N9 | ENG-196 | "+12 %" compares a European 1.8 rating (152 Nm) with a US 1.6 rating (100 lb ft). | US against US (110 / 100 lb ft): +10 %. Give 10 to 12 %. |
| N10 | ENG-121 (S), 122; 155 | 121/122: the "315 rwhp on a stock 1.8" car had a C30-94, a MegaSquirt ECU, 1000 cc injectors and a "Flex Fuel Kit for E-85", and its engine is the 1999-2000 one, not the 94-97 of ENG-121. 155 is ENG-154 + 165 sold together, without a warning. | Add the conditions (fuel of the run not stated). Add "never fit with 154 or 165". |

## Comparison with A1
| Package | Agreement | Difference |
|---|---|---|
| Super 225: ENG-191 / 025 | power, torque, speeds, limiter equal | Price £3,815 **ex** VAT against £4,578 **inc** (the same price). 191 leaves the 4-1 manifold out of the package text. Valve springs: 025 recommends them, 191 records that they are not mentioned. |
| Super 220: ENG-192 / 041 | power, speed, stock 185 bhp, price equal | 192 lacks the torque peak (N2). 041 says "rev limit not printed", while 192 has 7800 rpm from Autocar. Confidence `high` against `medium`. |
| Both | | The warning "never fit both" is only in 191 and 192, not in 025 and 041. Better: one entry per package, listed under two topics. |

Remaps (ENG-180, 183, 198) and the A1 packages (ENG-025, 035, 040, 041, 056) that contain the same StarChip have no exclusion either.

## Points that were checked and are right
- Engine and generation: 160 PS against 184 PS, 1.5 against 2.0, NC 1.8 against 2.0 and NA 1.6 against 1.8 are never swapped in the read values.
- Crank and wheel figures are labelled correctly wherever the page says which it is (except W2).
- Chart units and axis: 12 points for 13 labels from "2" to "8", so 2000 to 7500 rpm; lb.ft and bhp converted correctly. In the 2.0 chart the two series agree within -10 / +7 %.
- "Power 9 to 21 % above torque" for the 1.5 (6000 to 7000 rpm) recomputes exactly.
- Stock values refer to the baselines throughout; this pattern of review 1 is gone.
- Every coverage row marked `entries` has an entry.

## General patterns
1. **Shared sentences again** (W6, W7, N7, N8): one dependency text pasted over all kits or ECUs.
2. **"What does the number include?"** Seller dyno figures include header, exhaust and intercooler (M6, W3); kit prices follow the shop's first option (W1, M2, W8). A field `includes` per entry would solve both, and double gains too (M8, M9).
3. **Doubts stay in the notes** (M5) or are left open although the page answers them (M1).
4. **A curve needs one check before use:** its own peak power against the printed peak. The checker can do this.
5. **Rev limit:** any entry whose power peak is above the baseline limit must carry a limiter value or a gap. A script can check this as well.

## Not verified
- All 74 excerpt values of the fragment (15 in the sample), including the 949 Racing limits, the Flyin' Miata boost ceilings, all Racing Beat Europe prices and the Edelbrock and Fab9 figures.
- W1 and M2: the split of BBR prices is worked out from the option surcharges, which add up exactly; the page does not label which option is preselected.
- The ends of the five Flyin' Miata turbo pages: the tool cuts the text, so further requirements may exist.
- That the 1.5 page really shows the series named `s1bhp15` / `s1torque15`; only the variable names say so. The crank basis of the 1.5 chart is also weaker than the entry says: its stock trace peaks at 135 bhp and 118 lb.ft, against 129 and 111 stock on BBR's page.
- M5: whether the TDR dyno reads high; the figures are only unlikely.
- Whether `none_found` rows are really empty.
