# Review 2: fragments D, E, F, G, H and the stock data

Independent review, 2026-12-26. The reviewer did not write the data and changed nothing in it. Covers `data/entries|sources|coverage/{D,E,F,G,H}.json` (301 entries) and `data/baselines.json`.

## Result in short
- **Copying is sound.** Of the 97 sampled values that rest on a page that can be opened, none was miscopied, and all 12 sampled derived values recompute correctly.
- **The errors are in the text around the numbers:** fitment, dependencies, effect texts and gaps. In the sample, 6 of 45 entries (13 %) contain a statement the page contradicts.
- **Findings table: 11 wrong, 16 misleading, 17 minor.** One row can cover several entries.
- About half of the sampled values (82 of 175) come from search excerpts. They could not be checked, so this review says nothing about whether they are right.

## Method
1. Sample: `random.Random(2026).sample(entries, 9)`, with a fresh generator per fragment, on the file order. Baselines: `random.Random(2026).sample(...)` of 20 from the 93 values whose source is `read` (order: generation, then the keys as stored).
2. Every `read` page behind the sample was opened with `read_page.py` and compared with the whole entry (45 entries, 35 pages; 11 baseline pages).
3. All 301 entries were read in a compact listing. The product text of the other `read` pages of D-H was read too, mostly the first 1300-1700 characters. A search for exclusion wording ("not compatible", "will not fit", "is required") ran over the longer page text. Text further down a long page may therefore have been missed.
4. Scripts: price basis (sale or regular), evidence class against source type, engine scope against the fitment note, coverage rows against entries, entry stock values against baselines.
5. `build_mod_database.py --check` still gives 0 errors, 34 warnings. None of the findings below is visible to it.

### Sample
| Fragment | Entries |
|---|---|
| D | BRK-008, 021, 033, 052, 042, 007, 015, 039, 040 |
| E | WHT-016, 021, 033, 061, 062, 042, 056, 007, 015 |
| F | CHS-016, 041, 065, 066, 014, 029, 072, 054, 071 |
| G | AER-008, 021, 033, 050, 042, 007, 015, 039, 040 |
| H | COO-008, 021, 033, 049, 042, 007, 015, 039, 040 |

Baselines: NA-1.8 oil capacity, flywheel mass, bore; NA-1.6 displacement; NB-1.8 stroke, 5-speed ratios; NB-1.8-T stroke; NC-2.0 US 6-speed ratios; NC front and rear suspension, steering ratio, US kerb mass; ND-2.0-160 coolant, oil, dyno power, dyno torque, flywheel mass; ND-2.0-184 oil, 6-speed ratios; ND front weight fraction.

### Error rate in the sample
| Checked | Number | Wrong | Remark |
|---|---|---|---|
| Entry values on `read` pages (13 are prices) | 77 | 0 miscopied | 9 misleading: 7 sale prices not marked as such, 2 with the wrong evidence class |
| Baseline values on `read` pages | 20 | 0 miscopied | 1 on another basis than its neighbour (oil without filter) |
| Derived values, recomputed | 12 | 0 | |
| Entries with a statement the page contradicts | 45 | 6 (13 %) | BRK-008, WHT-015, WHT-016, WHT-021, WHT-061, COO-039 |
| Entries with an unsupported or misleading statement | 45 | 4 more | BRK-033, BRK-039, WHT-007, CHS-065 |
| Values from excerpts or the register | 86 | not checkable | 82 excerpt, 4 repo |

17 of the 45 sampled entries have no page that can be opened at all.

## Findings
Severity: **wrong** = contradicted by the cited page or by the database itself; **misleading** = true in part, but a reader or the simulator would draw a wrong conclusion; **minor** = small or cosmetic.

| # | Entry | Severity | What is wrong | What the page says | Correction |
|---|---|---|---|---|---|
| 1 | BRK-030 (FM rear calipers, NA/NB) | wrong | Effect text: "nearly the same piston area: the torque and the balance stay close to stock". | S-D-004: "This rear setup does generate more braking power than stock, so you will see a shift in balance towards the rear." | Replace the text: more rear torque than stock, balance moves rearward; the four-wheel kit includes a proportioning valve for that reason. Add S-D-004 as source, `brakes.brake_bias_front_fraction` to physics and the valve as recommended. |
| 2 | BRK-041 (Castrol React SRF) | wrong | Dry boiling point 325 °C is the main value, from an excerpt. The note puts 310 °C only at "a US seller", and the confidence reason says the dry value comes from excerpts. | S-D-029, the page the entry already reads: "Typical dry boiling point is 310deg. C" | Main value 310 °C = 583.15 K, source S-D-029 (add the quote). Keep 325 °C (Castrol Canada, excerpt) as the conflict. Rewrite note and confidence reason. |
| 3 | BRK-008 (Bluestuff NDX, NC) | wrong | "the page lists MX5 Mk3 1.8 ...; other engines not confirmed". The caliper conflict on the page is not mentioned. | S-D-025 has two rows: "NC / 1.8 / 2005-2015" and "NC / 2 / 2005-2015". Page title: "Sumitomo Caliper"; heading: "Advics Caliper". | Note: "NC 1.8 and 2.0, 2005-2015". Add gap: "page names two caliper makes; check the pad shape (123 x 58 x 14 mm)". |
| 4 | WHT-061 (225/45R15 on 15x9) | wrong | Mandatory: "7 to 8.5 in rim **or wider**", reason "approved range". The entry's own gap says 9 in is outside the range. | S-E-065 (excerpt): "7.0-7.5-8.5" | "7.0 to 8.5 in rim (approved range); the 9 in rim of this entry is outside it, although Flyin' Miata recommends the pairing". |
| 5 | WHT-001 to 010, 012 to 022, 024, 026 (23 entries) | wrong | "Lug nuts that suit the wheel's seat, and centring rings where the bore is larger than the hub" is **mandatory** in all 23. The database's own read pages say the opposite for 4x100 wheels with a 67.1 mm bore. WHT-002 also gives "bore 73 mm" as sourced from S-E-017; the page prints no bore. | S-E-003 and S-E-001: "Centering rings aren't required, as the wheel will center on the taper of the lug nuts". S-Z-014: "these are a luxury as opposed to a necessity". S-E-004: "You can use stock lug nuts". | Move centring rings to optional ("easier fitting"). Keep lug nuts mandatory only where a page asks for them. WHT-002: remove the 73 mm or give its source. No page read covers the NC or the 73.1 mm bores, so mark those as engineering judgement. |
| 6 | COO-039 (Mishimoto hoses, NB) | wrong | Engines "all", no exclusion. | S-H-033: "Note: This hose kit will not fit MazdaSpeed models." | Remove NB-1.8-T; note "not for the MAZDASPEED turbo". 1.6 not stated: use NB-1.8 and NB-1.8-VVT. |
| 7 | CHS-006 (Hardrace front brace, ND) | wrong | No dependency listed. | S-F-026: "Genuine part "air cowl panel (N244-56-35X)" is required for models without factory strut bar." | Add mandatory dependency, basis source: cowl panel N244-56-35X on cars without the factory brace. Its price is not in the cost. |
| 8 | CHS-070 (Antigravity U1R) | wrong | "physically too small for NC and ND". | S-F-018: "These will technically fit NCs and NDs, but it's a physically smaller battery. The right size is a 51R" | "Drop-in for NA and NB; the seller says it will technically fit NC and ND but is smaller than their size (51R)". |
| 9 | WHT-040 to 047 (8 semi-slicks) | wrong | "Faster on a warm dry track in every same-car test found". The database holds tests where the AR-1 lost to tyres it files as `track_tyres`. | S-E-051: AD09 "1.52:97", A052 "1.52:30", AR-1 "1.53:10". S-E-053: AR-1 "1.13:11", CR-S "1.11:77". | "Faster than the road tyre in the same-car tests found; the best 200-treadwear tyres can match or beat the Nankang AR-1". |
| 10 | WHT-036 (AD09) | wrong | "Between road and semi-slick tyres in three separate tests". | S-E-051: AD09 1:52.97 is faster than the AR-1, 1:53.10, which the database files as a semi-slick. | "Faster than the road tyre, slower than the A052 in all three tests; slightly faster than the AR-1 in one". |
| 11 | COO-022 (Mishimoto **thermostatic** kit, ND1) | wrong | `cost_gbp` £637.20 belongs to the non-thermostatic kit, as its own note admits. | S-H-016: "Thermostatic / Silver Cooler - £617.76", "Non-Thermostatic ... £573.48", "Regular price£637.20" (default variant) | Use £617.76, thermostatic, sale price. The regular price of that variant is not printed. Or rename the entry. |
| 12 | BRK-029, BRK-030 | misleading | Gap "piston diameters". | S-D-004, read: "Since the 1.38" pistons are properly sized"; "a version of the same caliper with 1" pistons" | Front 4 x 1.38 in (one side 2.99 in²), rear 4 x 1.0 in (one side 1.57 in²), stated for the four-wheel kit with the same calipers. Remove the gap. |
| 13 | BRK-031, 033, 034 | misleading | Same sentence, "nearly the same piston area: the torque and the balance stay close to stock". It is supported for BRK-029 and 035 only. BRK-034 is a 6-piston caliper. | S-D-017 and S-D-018 say nothing on piston area or balance. S-D-005 says only that the calipers were "properly selected to work well with the stock master cylinder". | "Piston area not published, so the effect on torque and balance is unknown." Do not carry the Flyin' Miata figure over to the BBR kits. |
| 14 | BRK-019 to 035 (17 caliper and big-brake kits) | misleading | The kits change the pads, but no entry lists `brakes.pad_friction_front` or a rear pad change, or records the compound. "Torque stays close to stock" cannot be known without it. | BP-10 in S-D-041, 044, 045, 046, 047, 002, 006; BP-20 in S-D-008; "Wilwood BP20 compound brake pads giving you high performance with improved friction" in S-D-017; "Yellowstuff" in S-D-026. S-D-001: balance holds "unless you install a different pad type" | Add the pad compound to `modified_spec`, the pad friction parameter to `physics` and "friction of the supplied pad" to `gaps`. Not confirmed for the excerpt-only BRK-023 and 027. |
| 15 | BRK-019 (Wilwood 11 in, engines "all") | misleading | "10 % more leverage" is shown for every NA/NB. Only the 255 mm stock disc is listed. | S-D-041: "Huge 11" rotors increase brake leverage by 10%". 279.4/255 = 1.10, but 279.4/235 = 1.19 on the 1.6 and 279.4/270 = 1.03 on Sport brakes. | State that 10 % holds for the 255 mm disc; add the other two ratios as derived values. |
| 16 | WHT-007 (OZ 17x7.5, NC and ND) | misleading | `retailer_stated` for the ND rests on a photo file name. The two cars need different bolt patterns. | S-E-014 names no car, bolt pattern or offset; S-E-015 is the NC collection. | NC: retailer_stated. ND: unknown, or drop it. NC 5x114.3 and ND 4x100 are different wheels, so split the entry. |
| 17 | WHT-060 (205/50R15 on 15x7 **or** 15x8) | misleading | "fits NA and NB without fender work" is true for the 15x8 only. | S-E-001 (15x7, +23): "The 205 is just a bit oversize and it's possible that you'll need to roll the fenders a little." | Add: "on the 15x7 +23 a slight fender roll may be needed". |
| 18 | WHT-006 (WedsSport 16x7.5, ND) | misleading | Mass change -8.5 kg compares a 16 in wheel with the stock 17 in wheel and says the stock 16 in mass is unknown. It also applies to the 1.5 on 16 in wheels. | `baselines.json`, ND wheel_mass_sport note: "16x6.5 14.3-14.5 lb" (owner posts) | -8.5 kg for 17 in cars only, without the tyre change. For 16 in cars 4 x (5.95 - 6.53) = about -2.3 kg, low confidence. |
| 19 | WHT-002, 005, 020 (Enkei RPF1) | misleading | `mass_per_wheel` holds pounds with unit `none` (9.85, 16.05, 15.15), next to `mass_per_wheel_si`. A reader of the first field gets 9.85 kg. | S-E-020 (excerpt): bare numbers "9.85", "16.05", "15.15" | Keep the printed number as text and make the SI value the only `mass_per_wheel`. |
| 20 | CHS-001 (Whiteline KSB602) | misleading | NB with engines "all". | S-F-021 lists "Mazda Roadster I NA" and "Mazda Roadster II 16V NB 1.6 16V" only. | NA all, NB-1.6; "NB 1.8 not listed on the page". |
| 21 | CHS-035, CHS-042, BRK-031 | misleading | The metadata price is the cheapest variant, not marked. CHS-042 recommends double diagonals but prices the bar without them. | Variant codes: S-F-015 "0D" 1205.0, "2D" 1345.0; S-F-013 "0D" 1035.0 to "XD" 1255.0; S-D-005 "4P" 749.0, "6P" 999.0 | Say which variant the price is for. CHS-042 with double diagonals: $1,345. CHS-035 without diagonals is "not" Solo I compliant according to the page. BRK-031: add $999 for the 6-piston. |
| 22 | AER-010 (NB lip) | misleading | Stock Cd 0.36 from a catalogue site; baselines use 0.38 from Mazda. | Baseline NB drag_coefficient: "0.38 Miata & LS", manufacturer | Refer to `NB.drag_coefficient` (0.38) and note the 0.36. |
| 23 | AER-012 (ND lip) | misleading | Stores stock Cd 0.35, which `Z_notes.md` decided not to store. | Z notes: "0.28 and 0.35 circulate on forums, neither from Mazda, so none is stored". | Remove the value or move it to `gaps`. |
| 24 | Baseline NC `kerb_mass` | misleading | 1155 kg includes a 75 kg driver, while NA and ND `kerb_mass` do not. Same key, two bases. | Its own note: "INCLUDING a 75 kg driver (so about 1080 kg ...)" | Make `kerb_mass` 1080 kg (derived) and rename the printed one `kerb_mass_with_driver`. |
| 25 | Baseline ND-2.0-184 `mazda_engine_code` | misleading | `as_published` "PE-VP" but `value` "PE-VPS": the value is not what the source prints. | S-Z-085 (excerpt): "PE-VP" | Value "PE-VP", with PE-VPS in the note; or cite the register row that prints PE-VPS. |
| 26 | BRK-004, 010, 011, 024; WHT-013, 019; CHS-026, 027; COO-013, 024, 026, 037, 041, 043, 047 | misleading | Engines "all" although the note says not stated or not confirmed (mostly the ND 1.5), or the page read does not mention the 1.6 (COO-013, 026). COO-027 and 028 limit the same kind of part to the 1.8. | For example the BRK-024 note: "ND 2016+; 1.5 not confirmed" | List only the engines the source supports, or add an "unconfirmed engines" field. A compatibility filter reads `engines`, not the note. |
| 27 | 43 entries: BRK-008, 012, 021, 038, 039, 040; WHT-006, 008, 028-030, 032-035, 040, 048, 049, 054, 055, 059, 064; CHS-005, 006, 011, 020, 023, 024, 033; AER-007, 010-012, 016-019, 024, 029, 033, 036, 043, 052 | misleading | The stored price is a sale price (about 10-15 % off) and is not marked. H stores regular prices and says so, so the two cannot be compared. | For example BRK-008: "Price£135.06 GBPRegular price£150.07"; AER-007: "Sale price£466.91 / Regular price£518.79" | Pick one basis (regular suits a game better) and store the other in the note. For tyre sizes the page shows the regular price of the default size only. |
| 28 | BRK-039 (HEL lines, ND) | minor | "Brembo cars take another kit" is credited to S-D-035. | "Brembo" does not appear on that page. | Give its source or delete it. |
| 29 | BRK-034 | minor | The 3 mm spacer is shown as an extra mandatory part. | S-D-018: "slim 3mm spacer we include as standard in the kit (if requested for std wheel fitment)" | "ask for the included 3 mm spacer". |
| 30 | BRK-001, 002, 003 | minor | Gap "price". | S-D-052 "$128.14", S-D-051 "$128.41", S-D-053 "$157.23" | Record the USD price; gap "UK price". |
| 31 | BRK-018; baseline NC gaps | minor | Two gaps the database can fill: "1.5 rear disc size" and NC "rear disc thickness not found". | Baseline ND rear_disc_diameter_1_5 255 mm; S-D-095 (excerpt): "280 mm diameter and 10 mm thickness with an 8 mm minimum" | Fill both and remove the gaps. |
| 32 | BRK-013 | minor | Named "NA 1.8 / NB" but engines "all", which includes the NA 1.6. | S-D-039 is sold per model and also lists the 235 mm size. | Rename, or limit the engines. |
| 33 | BRK-022, 026, 028 | minor | The derivation quotes "four 1.38 in pistons ... = 3.0 in²", which is another caliper. The values themselves are right. | S-D-044 "Piston Count: 6 / Piston Area (In²): 3.46"; S-D-047 "Piston Count: 6 ... 3.08" | Say "printed area read as one side"; drop the 1.38 in example. |
| 34 | CHS-065, CHS-017 | minor | A seller's own table and one owner's postal scale are `measured`; the README classes them as `manufacturer_claim` and `owner_report`. CHS-065 also leaves out the price. | S-F-020: "An NA cloth seat weighs over 29lbs"; "Price: From $629.00 to $659.00"; rail "+ $99.00" | Change the classes, or widen the README rule. Add the USD price to CHS-065. |
| 35 | WHT-003, 005, 019, 023 | minor | NC mass changes use a 17 lb stock wheel; the baseline uses 17.4 lb (owner's scale) and 15.2 lb for the 16 in. | Baseline NC wheel_mass_sport 7.892 kg, wheel_mass 6.895 kg | With the baseline: -2.54, -2.45, +3.99 and -3.99 kg (stored: -1.81, -1.72, +4.72, -3.63). |
| 36 | Baselines ND-2.0-160 and ND-2.0-184 `oil_capacity` | minor | 4.3 qt without filter beside 4.5 qt with filter looks like a difference between the engines. | S-Z-008: "4.5 quarts with filter replacement, 4.3 quarts without filter replacement"; S-H-059: "4.3 L (4.5 US qt ...)" for 2016 | 4.5 US qt with filter for both. |
| 37 | Baseline ND `front_weight_fraction` | minor | 0.53 is stored; the manual car in the later table is 0.52, as in RR-005. | S-Z-008: "52/48 MT/ 53:47 AT" | Use 0.52 for the manual; keep 0.53 in the note. |
| 38 | COO-018, COO-019 | minor | Stock opening temperature for the NA is 195 °F in one entry and 188 °F in the other, without a cross-note. | S-H-015 "standard 195° thermostat"; S-H-054 (excerpt) "188°F" | Note the conflict in both. |
| 39 | COO-038, COO-039 | minor | "F assumed" for the 330 rating. | Both pages: "Max temperature of 330 F" | Value 438.7 K, stated. Still assumed for COO-040 and 041. |
| 40 | COO-048 | minor | Availability missing. | S-H-013: "they're going to be out of stock for a while as we wait for the new parts" | Add to gaps; the version read is being replaced. |
| 41 | CHS-002 | minor | Turbo caveat missing. | S-F-004: "while this will physically fit a Mazdaspeed Miata, it doesn't have provisions for the catch can" | Add to the notes. |
| 42 | WHT-028, 029, 030 | minor | The page contradicts itself on the product; not recorded. | Title "Michelin Pilot Sport 5 All Season Tyre"; text "5th generation sport summer road tyre" | Note the conflict; the text and the pattern name suggest the summer tyre. |
| 43 | WHT-028 to 030, 034 to 036, 040, 044, 045 | minor | Lap times from the BMW test do not name the tyre sizes. | S-E-051: "all a 235/40/18 front and a 265/35/18 rear" | Add the sizes to the notes, as WHT-032 does for the Civic test. |
| 44 | AER-025 | minor | Front loss is stored in kg, rear gain and drag in N. | Excerpt: "the front lost about 14.5 lbs" | 64.5 N, sign as a loss. |

## Excerpt sources that carry a main number alone
None of these could be opened. "Bare number" means the quote does not show which product, size or engine the number belongs to, so nobody can check the assignment from the database.

| Source | Entries | Why it is weak |
|---|---|---|
| S-G-008 (NC CFD thesis) | AER-006, AER-051 (all numbers) | "Case I (stock) C_L 0.084, C_D 0.393, C_M -0.046" and "-0.519 / 0.382 / -0.031" read like a condensed table, not page text. |
| S-F-076 | CHS-053 (owner figures) | "stock 17.5 lbs, fibreglass 16.5 lbs, carbon 14 lbs": British spelling on a US forum; probably a paraphrase. |
| S-E-055 | WHT-035, 036, 047, 051 | Bare lap times "1:28.0", "1:26.0", "1:24.4", "1:25.4", no tyre names. WHT-047 and 051 have no other tyre data. |
| S-E-059, S-E-060 | WHT-061, WHT-042 | Bare pairs of lap times. |
| S-E-020 | WHT-002, 005, 020 | Bare masses "9.85", "9.65", "15.15", "16.05"; the only mass source for the RPF1. |
| S-E-032 | stock wheel masses in most NA/NB wheel entries | Bare "18 lb", "12.3 lb", "13.1 lb". Only the ND line names its wheel. |
| S-E-065, S-E-066 | WHT-021, 022, 041, 042, 060, 061, 064 | Bare diameters, rim ranges and masses, without the size. |
| S-H-065 | COO-034 | "6 Quart Capacity" only; the note "pan without filter" has no quote behind it. |

## Coverage rows
- Statuses: 205 `entries`, 19 `none_found`, no `not_applicable`. Every `entries` row has an entry and the reverse. **No row was shown to be wrong.** The `none_found` rows could not be tested, because no search tool was allowed.
- 12 rows say `entries` but rest only on entries whose fitment is `unknown`: abs_modifications NC and ND (BRK-052, "no MX-5 installation found"); forged_wheels NC (WHT-013); wheel_width NC (WHT-019); racing_slicks NA, NB, NC; tyre_construction NA, NB, ND; lightweight_seats NB (CHS-067); front_splitters NC (AER-006, a CFD study, not a product). The matrix should show these as "no confirmed product".

## General patterns
1. **Shared sentences.** The same effect text or dependency is pasted over a whole topic and is wrong for some members (findings 1, 5, 9, 13). These matter most: they look sourced and reach the player.
2. **Page limits lost in fitment.** Exclusions and required extra parts printed low on the page are missing (6, 7, 20), and doubts sit in the notes while `engines` says "all" (26).
3. **Two price bases** (27) and cheapest-variant prices (11, 21).
4. **Gaps not checked against the database itself** (12, 30, 31).
5. **Kits treated as one change.** Pads and lines that come in the box are not in `physics` (14).
6. **What is good:** masses, sizes and signs are plausible throughout; derived aero areas recompute; conflicts are usually recorded; CFD figures are never called `measured`.

## Not verified
- All excerpt sources (see above), including every F fragment weight from ilmotorsport.de, carbonmiata.com and the forums, and the track and tunnel results of G.
- Whether `none_found` rows are really empty.
- Finding 27 for single tyre sizes: the discount is inferred from the default size on the same page.
- Whether the parts limited to unnamed engines (finding 26) fit those engines in reality; only the claim is unsupported.
