# Review 1: what was done (fragments A1, B, C)

2026-12-26. One line per finding. "Checked" = the page was opened, or the baseline was read, before the change. Pages of excerpt sources could not be opened (network or site refusal), so those numbers were kept, not confirmed.

## Wrong
| # | Result | What |
|---|---|---|
| W1 | applied | DRV-039: UK set 13.82, US set 15.64, kept apart and labelled. The UK set comes from an excerpt of Mazda's sheet (new source S-B-108, copied from S-Z-027) |
| W2 | applied | DRV-040: UK set main (27 % lower), US set as alternative (25 %), `medium`, gap is now "which market" |
| W3 | applied | SUS-078: "SPL-RTAEL-NC (as printed)", gap, `low` |
| W4 | applied | SUS-028: gap deleted, comfort option 300/150 lb/in added; its own price was not seen |
| W5 | applied | SUS-051: 60 to 68 mm added, gap deleted, now `high` (the maker's page prints the figure) |
| W6 | applied | All 13 sale prices confirmed on the page; regular price in the cost note. Same note on every other Tegiwa price in A1, B and C, ENG-079 and SUS-044 |
| W7 | applied | DRV-020 `medium`, true reason |
| W8 | applied | DRV-033 `low`; the Moss page is no longer a source of the entry |

## Misleading
| # | Result | What |
|---|---|---|
| M1 | applied | NC springs point to the baseline in SUS-005, 006, 021-024 and 089; SUS-006 text recalculated (front +39 %) |
| M2 | applied | ND springs point to the baseline in SUS-007-010 and 025-031; SUS-008 is 1.74x / 1.68x |
| M3 | applied | SUS-003 |
| M4 | applied | SUS-002: 195 / 123 lb/in from new source S-C-129 (excerpt, copied from S-Z-038) |
| M5 | applied | SUS-037: 22 mm stock, ratio 2.29, 2001-05 only in name, notes and engines |
| M6 | applied | SUS-038: 2.69, SUS-043 front: 3.32, both gaps deleted. Added: the ND **rear** ratio by section is 3.97 against the printed 3.7. The ND front wall (0.188 in) comes from RR-125 |
| M7 | applied differently | SUS-027: 70 or 100 N/mm, `medium`. `cost_gbp` is null: neither price names a spring rate. Both prices are kept as values |
| M8 | applied | SUS-011, 013, 014: null, the price of the pair or single damper kept as a value. No 4 x price for SUS-013: only the front damper was priced |
| M9 | applied | SUS-074 |
| M10 | applied | DRV-012 -2.27, 013 -4.08, 014 -3.49 kg (1.6: -3.27). Added: the NB 1.8 baseline is 17.15 lb, so -1.89, -3.70 and -3.11 kg on that engine. Inertia band of DRV-013 recalculated |
| M11 | applied | DRV-038: UK 13.67 against 12.86, US 14.70 against 13.48 (new source S-B-109, excerpt, copied from S-Z-025) |
| M12 | applied | DRV-037: ND-2.0-160 added, 2017 package and ND2 homologation separated in the notes. Also `low`: no page was opened |
| M13 | applied | ENG-014 |
| M14 | applied, extended | Remap mandatory and included; "self-install, without catalyst" and the fitted price in ENG-035, 036, 040, 041. Same for ENG-025 and 056, which have the same page layout. ENG-040: the price seems to include a £200 + VAT programming cable (the page text says £2,195 + VAT for the DIY version) |
| M15 | applied differently | ENG-036: rule 2 wins, so `stock_spec` is the baseline (126 PS). The implied 136 bhp / 128 lb-ft and the ratios 1.287 / 1.125 are effect values |
| M16 | applied | ENG-042 to 045 in newtons; ENG-045 rate marked as an average (conical springs) |
| M17 | applied | DRV-060: both versions |
| M18 | applied | DRV-061: Moss number, `low`. Engines now NA 1.6 and 1.8, as Moss lists 1990-1997; a gap says one part for both axles is doubtful |

## Minor
| # | Result | What |
|---|---|---|
| N1, N2, N3 | applied | Baselines and part numbers |
| N4 | applied | ENG-066: `medium`; the "header filled the dip" claim dropped, the quote shows only the dip |
| N5 | applied | ENG-016 |
| N6 | applied | SUS-077 |
| N7 | applied differently | `sim_parameters.json` has no entry for the garage toe setting. SUS-078, 083, 086, 087, 089 use `suspension.static_toe_front_rear` with the garage setting named in the text; SUS-076 and 077 only hold a setting (`NEW:none`). SUS-088 keeps the Cup key: it is the Cup baseline |
| N8 | applied | SUS-015: strokes and $895.00 |
| N9 | applied, extended | US prices added to all listed entries, also ENG-076, 078 and SUS-013, 033. SUS-030 corrected: $1,750.00 is a cheaper variant, the kit with springs is $2,399 |
| N10 | applied, extended | DRV-014, 015; the page of DRV-018 and 019 names the same maker |
| N11 | applied | ENG-055: catted version is a variant note |

## Main number rests on an excerpt
- Applied: ENG-016, 020, 028, 030, 031, 032, 049, 051, 080 and SUS-006 have the gap line and are `low`.
- All entries on the reviewer's list of `medium` entries without a read number are `low`; also ENG-065 and DRV-050. DRV-040 keeps `medium`: its US gear set was read.
- SUS-044 was on the checker's list but stays `medium`: the BBR page prints 27 mm and 16 mm, and the values now point to it.

## Found while applying
- **ENG-028, 029, 030:** `cost_gbp` is null. The listings do not say whether £309 / £314 buys one cam or both.
- **ENG-063:** null. £599.99 and £799.99 are quoted without saying which is the sports cat.
- **False gaps fixed:** SUS-017 (32 damping steps are printed), SUS-018 and 019 (5 in shaft travel is printed), SUS-022, 025, 026 (steps and part numbers printed).
- **ENG-032:** the 1999 intake cam was removed as "stock": it is not the VVT engine's cam. No VVT cam figure was found.
- **DRV-044:** now has numbers for the UK 4.100 and 3.727, and the ratio 1.100.

## Not applied, not confirmed, open
- No finding was rejected.
- Not confirmed: every excerpt value, including the UK gear sets, and the pound prices from Rimmer Bros (the page shows US dollars here).
- Not changed: the page data of several Flyin' Miata parts names another maker (SuperTech, Thermal Research & Development, Powertrain Industries). The entries say Flyin' Miata.
- Measured "before" figures of one test car, and stock part masses, stay in `stock_spec`: `baselines.json` has no such value.
- The section ratios assume equal lever arms.

## Rule 2 on entries the review did not name
- **A1:** ENG-019, 021-025, 027, 028, 031-033, 038, 056.
- **B:** DRV-011 (-4.34 kg), 016 (-2.63 kg), 017 (-3.54 kg), 018, 019, 028, 034-036, 041-049.
- **C:** SUS-001, 004, 016, 020, 032-036 (034 ratio 2.47), 039-042, 044, 046 (2.46 by section), 090, 091.
