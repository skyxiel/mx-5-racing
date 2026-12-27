# Review 2: what was done with each finding

Applied 2026-12-26 to `data/entries|sources|coverage/{D,E,F,G,H}.json`, `data/sources/Z.json` and `data/baselines.json`. Pages were opened again before a change; new numbers have a quote. The reviewer was not found wrong on any point that could be checked; "applied differently" says where the solution is not the one proposed.

## Findings
| # | Result | What |
|---|---|---|
| 1 | applied | BRK-030: more rear torque, balance moves rearward; S-D-004 added, bias parameter and proportioning valve added |
| 2 | applied | BRK-041: 310 °C from the page read; 325 °C is the conflict in the note |
| 3 | applied | BRK-008: NC 1.8 and 2.0; gap on the two caliper makes |
| 4 | applied | WHT-061: 7.0 to 8.5 in by one maker's range, 9 in is outside |
| 5 | applied | 23 wheel entries: rings are optional. Lug nuts stay mandatory only for the three Enkei wheels whose shop page says they must be bought separately; elsewhere "check the seat". The 73 mm of WHT-002 is gone. NC and 73.1 mm bores are marked as engineering judgement |
| 6 | applied | COO-039: NB-1.8 and NB-1.8-VVT; not for the MAZDASPEED |
| 7 | applied | CHS-006: cowl panel N244-56-35X mandatory on cars without the factory brace; its price is a gap |
| 8 | applied | CHS-070 |
| 9 | applied | WHT-040 to 047: each has a text from its own tests; where no test was found, it says so |
| 10 | applied | WHT-036 |
| 11 | applied | COO-022: £617.76, thermostatic |
| 12 | applied | BRK-029 (1.38 in) and BRK-030 (1.0 in), with derived areas |
| 13 | applied | BRK-031, 033, 034: "effect unknown" |
| 14 | applied | BRK-019 to 035: supplied pads, lines and fluid are in `modified_spec` and `physics`. BRK-023 and 027: pads not stated in the text seen, recorded as a gap. BRK-020: rear compound not visible in the page text. Also found: three shop pages sell the brake lines separately (BRK-022, 024, 028), now mandatory |
| 15 | applied | BRK-019: ratios for the 235, 255 and 270 mm disc |
| 16 | applied differently | WHT-007 is now NC only; the ND half was dropped, not split off, because no page read supports an ND version |
| 17 | applied | WHT-060 |
| 18 | applied | WHT-006: -8.5 kg for 17 in cars only, -2.3 kg for 16 in cars as a separate value |
| 19 | applied | WHT-002, 005, 020: one `mass_per_wheel` in kg, the printed number as text |
| 20 | applied | CHS-001 |
| 21 | applied | CHS-035, CHS-042, BRK-031: the variant is named and the second price added |
| 22 | applied | AER-010: baseline 0.38, 0.36 in the note |
| 23 | applied | AER-012: value removed, gap added |
| 24 | applied | NC `kerb_mass` 1080 kg derived, `kerb_mass_with_driver` 1155 kg. Same for `kerb_mass_sport` (1095 kg) and `kerb_mass_sport_with_driver` (1170 kg). `kerb_mass_without_driver` stays valid. NB note: basis not printed, taken as without driver, with the reason |
| 25 | applied | value "PE-VP", PE-VPS in the note |
| 26 | applied | see "Engines" below |
| 27 | applied | sale price in all five fragments, regular price in `note` (see decision 1) |
| 28 | applied | BRK-039: Brembo statement removed, listed as unconfirmed |
| 29 | applied | BRK-034 |
| 30 | applied | BRK-001, 002, 003: USD price, gap "UK price" |
| 31 | applied | BRK-018 uses the baseline 255 mm; NC `rear_disc_thickness` 10 mm added (2.0 only; the 1.8 stays a gap) |
| 32 | applied differently | BRK-013 renamed "(NA/NB)" and the 235 mm size added, because the page lists it. NB-1.6 is unconfirmed. New gap: the page does not say whether the price is for front or rear |
| 33 | applied | the 1.38 in example is gone from BRK-019, 022, 024, 026, 028 |
| 34 | applied | evidence classes changed; USD prices of seat and rail added to CHS-065 |
| 35 | applied | -2.54, -2.45, +3.99, -3.99 kg |
| 36 | applied | ND-2.0-160 oil 4.5 US qt from Mazda's 2016 manual. That text (search result) does not print the filter basis; the note says so |
| 37 | applied | 0.52 for the manual |
| 38 | applied | COO-018 and 019, also COO-048 |
| 39 | applied | COO-038, 039: 438.7 K; COO-040 and 041 still assumed |
| 40, 41, 42 | applied | COO-048, CHS-002, WHT-028 to 030 |
| 43 | applied | tyre sizes on every lap time from that test |
| 44 | applied | AER-025: -64.5 N. AER-001 had the same unit problem and is in N too |

## Director's decisions
1. **Prices.** 19 prices in H changed from regular to sale. All 100 `cost_gbp` have a note with the variant and, where printed, the regular price. For single tyre sizes the page prints only the regular price of its default size; the note says so. Prices from ML Performance, and three from Tegiwa in D, are now `vat: inc`, which the pages state.
2. **Baselines.** Stock values refer to the baseline wherever it has them. New conflicts noted: ND coolant (6.3 L against 6.3 US qt), NC oil (4.26 L against 4.45 and 4.55 L), NC drag (0.34 against 0.39).
3. **Shared sentences.** Rewritten where the entry's own source does not carry them, beyond the findings:
   - D: pad texts (stock friction is unknown everywhere), "more disc mass" on big brake kits (no kit mass is published), braided lines, all six brake duct entries.
   - E: road, track, semi-slick, slick and wet tyre texts. "Best wet grip" and "road-legal" are gone where no source says it.
   - F: roll bars ("sellers say it stiffens" kept only for the three where one does), cages, subframe parts, two bonnets, one boot lid, doors, one seat. The custom cage for NA/NB quoted the maker's price of the NC kit; corrected.
   - G: aero balance dependencies marked as theory, "drilled boot-lid pedestals" removed from the three APR wings, styling parts.
   - H: radiators, fans, oil coolers, sump baffles, gearbox and axle coolers. The temperature figures of the Mishimoto ND coolers were measured without the thermostat plate.
4. **Kits**: see finding 14.
5. **Engines.** 101 entries now list fewer engines, or none; all but three (BRK-046, WHT-027 and WHT-029, where the sources settle it) say what is "unconfirmed". Rule used: engine parts from US-only pages do not cover engines never named there (NC 1.8, ND 1.5, NB 1.6); body parts, wheels and brake lines keep "all" when the page names the whole generation. 37 entries have an **empty** `engines` list, because no source supports any engine. For tyres the list follows the cars whose stock size is documented; the note adds that a tyre needs the wheel, not the engine.
6. **Coverage**: 14 rows begin with or contain "no confirmed MX-5 product: ...". Besides the reviewer's 12 this includes the ABS rows of NA and NB, which also have owner reports.
7. **Confidence**: 51 entries lowered to `low`. Shared reasons were replaced by a list of which figure was read and which was only seen in a search result.
8. **Baselines**: no parameter name was removed; three were added. Written through a temporary file.
9. **Weak excerpts**: gap added and confidence `low` for all entries in the table. WHT-022 is the hard case: its mass, offset and price were read on the maker's page, and only its diameter ratio is weak. For the stock wheel masses (S-E-032) the entries now use the baseline, whose source names each wheel.

## Not applied, or still open
- Nothing was rejected. The excerpt-only figures could not be confirmed; they are marked, not checked.
- `build_mod_database.py --check` without `--only` still reports 10 confidence errors in fragment A2, which is outside this task.
