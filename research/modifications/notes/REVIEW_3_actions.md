# Review 3, fragment A2: what was done

powertrain-engineer, 2026-12-26. Every page named in a finding was read again and every calculation redone before a change. "Differently" = the finding is right, the fix is not the one proposed.

## Wrong
| # | Action | Note |
|---|---|---|
| W1 | applied | ENG-107 to 110, 126, 127, 130: option sums confirmed on all pages. `note`: DIY kit with software and cable, plus the hardware-only price. ENG-130: the page text still says £3995 for the hardware, the shop £4195; both noted. |
| W2 | applied | ENG-128: 225 whp and 172 lb-ft at the wheels, 7350 rpm on the power. The US "225+" stays as a text claim. |
| W3 | applied | ENG-134: HKS silencer, catalyst, temperature and fuel of each test in the text and the notes; gap about the stock runs; no exhaust gain on top. |
| W4 | applied | ENG-103 to 106: `price_usd` 4659, 4659, 4579, 4688; false gap deleted. |
| W5 | applied | ENG-150, 151: `mass_change` null, pair value explained in `interactions`; ENG-160 keeps the rod part (-0.408 kg). |
| W6 | applied | ENG-111: calibration supplied with the kit, source S-A2-031. |
| W7 | applied | ENG-184 to 186: mapping now recommended, with the base-map sentence as source. ENG-187 keeps it as mandatory, now sourced. |
| W8 | applied differently | ENG-185: sensor text as proposed. Price stored as £579.17 ex VAT, because £695.00 is not printed on that page; the note gives £695.00 inc VAT. |
| W9 | applied | ENG-145: £450 ex VAT, now in `cost_gbp`; note £540 inc VAT. |

## Misleading
| # | Action | Note |
|---|---|---|
| M1 | applied differently | Chart curves kept as published, corrected curves added as `engineering_assumption` (director's decision 1). ENG-113 as proposed (237.4 / 230.1 / 208.5 N·m), plus the printed 197 lb.ft at 4150 rpm. ENG-112: both printed peaks added, but the chart point at 7000 rpm left out as well, because 237 N·m there and 247 at 7150 rpm would make torque rise at the end. 7500 rpm dropped in both. |
| M2 | applied differently | ENG-112, 113: £4495.00 ex VAT as printed, note £5,394 inc VAT. ENG-114, 132, 133: the printed hardware price stays, marked HARDWARE ONLY; the totals with software are in the note, because no total including VAT is printed. |
| M3 | applied | ENG-107, 109, 112, 128: gap "limiter not stated ..." and `engine.rev_limit`. ENG-113: `engine.rev_limit` with BBR's 7750 rpm. |
| M4 | applied | ENG-120 to 122: blower and pulley sold now recorded; gap: no dyno figure for that version. |
| M5 | applied | ENG-120 to 122 `medium`; the maker's lower claims and 2013 estimates added. Recomputed excess over the pressure ratio: 21, 27 and 29 % (review: about 20). The summary of the ENG-122 page says "over 240", its text "over 225"; noted. |
| M6 | applied | ENG-120 to 124: parts of the test cars in text, value notes and recommended dependencies; all five `medium`. |
| M7 | applied | ENG-120, 121. ENG-122 was tested at 10 and 11 psi, at the edge of the later limit, and says that. |
| M8 | applied | ENG-143, 140, 141, 145: "part of ..., never fit twice", and the reverse in the kits. |
| M9 | applied | ENG-109, 110, 131: contents listed as included, exhaust entries excluded. |
| M10 | applied | ENG-126, 127: gap and value notes, gain fits the 2.0 only. |
| M11 | applied | Radiator (ENG-103 to 106), ABS part (105, 106), clutch and flywheel (133) are mandatory. |
| M12 | applied | ENG-125, 135, 163, 164, 170, 171, 181, 182, 183, 194 are `low`. |

## Minor
| # | Action | Note |
|---|---|---|
| N1 | applied | All nine US prices and the part numbers; also part numbers for ENG-140, 141, 142, 171. |
| N2 | applied | ENG-192: 166 lb ft at 4350 rpm (Autocar); the plateau claim is marked as the doubtful one. |
| N3 | applied differently | Press release now dated 18 October 2022. BBR's current product page exists and was read (new source S-A2-095): £7,608.00 inc VAT with software and cable. The 2022 prices are in the note. |
| N4 | applied | ENG-102, 129: `cost_gbp` null, launch prices as dated values. ENG-102 also has the £3995.00 self-install price. |
| N5 | applied | ENG-164: null; price of one rod kept as a value, 4 x £264 in the gap. |
| N6 | applied | ENG-193: "with a good 4-1 manifold"; the 375 BHP sentence is deleted. |
| N7 | applied | ENG-140 to 143, 145: true reasons. |
| N8 | applied | All ten kits: calibration "included", `basis: source`. ENG-112: boost control named as a £195 option. |
| N9 | applied differently | ENG-196: 10 to 13 %. US against US gives 10 %, European against European 12.6 %, so the upper end is not a mix. |
| N10 | applied | ENG-121, 122: conditions of the 315 rwhp car; ENG-154, 155, 165 exclude each other. |

Comparison with A1: ENG-191 now has the same price as ENG-025 (£4,578.00 inc VAT) and names the 4-1 manifold; ENG-192 is `medium` like ENG-041. The remaps list the packages they must not be added to. A1 was not touched: ENG-025, 035, 040, 041 and 056 still lack the reverse warning.

**Not applied:** nothing was rejected. Not checked: the excerpt values, and the cut-off ends of the Flyin' Miata pages.

## Found beyond the review (decision 5 and 6)
- **ENG-107 to 110** `high` to `medium`: 2.0 torque about 12 %, 1.8 power 29 % above what the boost explains. The same rule as for the TDR kits.
- **ENG-112, 113** `high` to `medium`: chart and text of the maker contradict each other.
- **ENG-126, 127, 131, 133, 193** `high` to `medium`: the figures need parts outside the kit, or it is unclear whether an option was fitted.
- **ENG-154, 165:** the 280 bhp belong to pistons and rods together; the value moved to ENG-155. ENG-165 is `medium` without it.
- **ENG-126:** clutch advice removed; BBR asks for one only with Stage Two.
- **ENG-113:** a standard battery is needed and not included. The clutch and gearbox warnings do not name the 1.5; now said so, and for the ND2 in ENG-114.
- **ENG-108, 110:** the 8 psi limit for cast internals was written for the 2.0; now said so.
- **ENG-125:** larger fuel pump removed (not in the excerpt); the second retailer's address carries the part number of the NC kit.
- **ENG-158:** "wrist pins sold separately" removed (not in the excerpt). **ENG-162:** "UK stock item" was false: 0 in stock.
- **ENG-184 to 186, 188:** "needed by most NA/NB builds" removed; several kits keep the factory ECU.
- **ENG-101 to 106, 111, 120 to 125, 129, 135, 150 to 155, 188 to 190:** shared reasons replaced by the entry's own numbers, or marked as our advice.
- **Coverage, turbochargers ND:** a BBR ND2 Stage 2 Turbo page exists; not read, no entry.

## Checks
- `build_mod_database.py --check --only A2`: 73 entries, 95 sources, 0 errors, **2 warnings**: the curve mismatch of ENG-112 and 113. It stays on purpose: the checker tests the chart as published; both corrected curves pass.
- `verify_quotes.py --only A2`: 53 read sources, 514 quotes, 0 problems.
