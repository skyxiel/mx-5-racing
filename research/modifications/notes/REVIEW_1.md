# Independent review 1: fragments A1, B and C

Reviewer: testing-engineer, 2026-12-26. The reviewer did not write the data and did not change it.

## Result
| | wrong | misleading | minor |
|---|---|---|---|
| Findings (one row each, a row may cover several entries) | 8 | 18 | 11 |

**The copied numbers are mostly right. The errors are in what is attached to them:** the market a ratio belongs to, which price was copied, stock values that disagree with `baselines.json`, `gaps` that say "not printed" when it is printed, and confidence reasons that are not true.

## Method
1. All 248 entries were printed in compact form and read by eye: A1 (80), B (77), C (91).
2. Sample: `random.Random(2026).sample(entries, 14)` per fragment, 42 entries. The `read` source pages of these were opened with `read_page.py` and each value compared with the page.
3. Every other `read` source page of the three fragments was fetched too (163 pages). Their product text was compared with the entries, but less closely than the sample; long pages were read in part and by search.
4. Scripts: sale against regular price; part number against page; entries above `low` whose numbers are all excerpts; confidence reasons that name a page read; coverage status against entries.
5. Arithmetic: all derived values in the sample, overall gear ratios, and anti-roll bar section stiffness (J proportional to Do^4 - Di^4).

### Sample
- **A1:** ENG-016, 041, 065, 066, 014, 029, 072, 054, 071, 063, 057, 031, 001, 011
- **B:** DRV-016, 041, 065, 066, 014, 029, 054, 063, 057, 031, 001, 011, 015, 037
- **C:** SUS-016, 041, 065, 066, 083, 014, 029, 077, 080, 072, 054, 074, 071, 063

### Error rate in the sample
Count of values in `stock_spec`, `modified_spec`, `performance_effect.values`, `mass_change` and `cost_gbp`.

| Source of the value | A1 | B | C | Total | Wrong |
|---|---|---|---|---|---|
| `read` page, compared with the page | 18 | 17 | 19 | 54 | **1** (SUS-083 price), 1.9 % |
| derived, arithmetic redone | 3 | 17 | 0 | 20 | 0 arithmetic errors; 1 used for the wrong engine (DRV-014) |
| `excerpt`, page not readable or number not on it | 28 | 24 | 12 | 64 | **not verified** |
| `repo` | 0 | 3 | 1 | 4 | not re-opened |

Only 54 of 142 values (38 %) could be checked against a page. The 1.9 % says nothing about the 64 excerpt values.
At entry level the picture is worse: 13 of the 42 sampled entries have a finding of some kind (ENG-014, 016, 041, 066; DRV-014, 015, 037; SUS-014, 029, 074, 077, 080, 083).

## Findings
"(S)" = in the sample. "Baseline" = `data/baselines.json`.

### Wrong
| # | Entry | What is wrong | What the source says | Correction |
|---|---|---|---|---|
| W1 | DRV-039 | Overall first gear "With 3.727 ... 14.22" multiplies the **US** first gear by the **UK** final drive. None of our sources describes such a car. | Moss (US car) 2014 page: 6MT "3.815", Final Drive "4.1" for all gearboxes. Baseline UK 2.0i Sport: "3.709, 2.190, 1.536, 1.177, 1.000 and 0.832" with "3.727". `Z_notes.md`: "never mix the two sets". | UK: gears 3.709 / 2.190 / 1.536 / 1.177 / 1.000 / 0.832, overall first 3.709 x 3.727 = **13.82**. US set: 3.815 x 4.1 = **15.64**. Keep them as two sets. |
| W2 | DRV-040 | The ratios given for BBR's (UK) conversion are the US NC set, with confidence `high`. BBR's page prints no ratios at all. | BBR: "Mazda MX-5 NC 6 speed gearbox (not included)". The ratios come from Moss's US 2006 page. | Give the UK set as above (first gear torque with 2.866: 27 % lower, not 25 %), US set as a variant. Confidence `medium`. Gap should be "which market", not only "which year". |
| W3 | SUS-078 | Part number "SPL RTAEL ND" is not on the page. | "SPLSKU: SPL-RTAEL-NC", under a title that says ND; the text says "NC Miata Rear Toe Arms (RTA)". | `part_number`: "SPL-RTAEL-NC (as printed)" or null. Add a gap: ND fitment is only in the title, the stock code and text are for the NC. Confidence `low`. |
| W4 | SUS-028 | Gap says "BBR's standard and comfort rates are not printed". They are. | BBR: "Standard - 350/175 lbs/in", "Comfort - 300/150 lbs/in". | Delete the gap. Add the comfort option: 52538 / 26269 N/m. |
| W5 | SUS-051 | Gap says "length range not recorded", although the page gives it. | "The length can be adjusted from 60mm to 68mm (2.4\" to 2.7\")." | Add `length_range` [0.060, 0.068] m; delete the gap. |
| W6 | SUS-017, 022, 025, 026, 031, 053, 055, 058, 062, 069, 078, 082, **083 (S)** | `cost_gbp` is the struck-through "Regular price", not the price asked. SUS-021, 077, 084 and every A1/B entry from the same shop use the sale price. | SUS-083: "Sale price£415.38 / Regular price£461.53". | Sale prices: 017 £1,034.10; 022 £1,124.10; 025 £1,034.10; 026 £1,124.10; 031 £1,350.00; 053 £148.80; 055 £74.07; 058 £454.07; 062 £415.38; 069 £188.66; 078 £449.51; 082 £340.26; 083 £415.38. Or use the regular price everywhere. One rule for all fragments, written in the README. |
| W7 | DRV-020 | Confidence `high` because "Maker's own page was read". The page is a shop (Tegiwa), not RPC. | URL www.tegiwa.com; the only mass is in the product title ("5.9kg"). | `medium`, "Seller page read; stock mass from another maker's page". |
| W8 | DRV-033 | Confidence `medium`, "Seller page was read". The Quaife shop page is an excerpt (and blocked here). The page that was read (Moss 2001) only holds the stock ratios. | S-B-044 `access: excerpt` holds all new ratios, the mass and the price. | `low`, "all new ratios from one excerpt". |

### Misleading
| # | Entry | What is wrong | What the source says | Correction |
|---|---|---|---|---|
| M1 | SUS-005, 006, 021-024 | Stock NC springs 165 / 158 lb/in (a forum estimate marked "~") are 49 % and 76 % above the baseline. The upgrade looks much smaller than it is. | S-C-017: "~165 lbs/in front and ~158 lbs/in rear". Baseline: "110.8516 lbf/in" and "89.7098 lbf/in", from a Mazda reply giving part numbers. | Point to `NC.spring_rate_front/rear` (19413 / 15711 N/m), forum value in the note. SUS-006: 27 N/mm is then about 39 % stiffer than stock, not "close to" it. |
| M2 | SUS-007 to 010, 025 to 031 (029 is S) | Stock ND springs are CorkSport's 2.40 / 1.20 kg/mm (23.5 / 11.8 N/mm); the baseline chose 27 / 14 N/mm and lists CorkSport as the conflict. | Baseline: "27 N/mm", "14 N/mm" (Eibach's stock figures; Good-Win 156 lb/in agrees). | Use the baseline in all of them. SUS-008 "Exactly double the vendor-listed OEM rates" becomes 1.74x / 1.68x against the baseline. |
| M3 | SUS-003 | Gap "NB stock rate not found". | Baseline has 28371 / 20665 N/m (162 / 118 lb/in) plus the Sport and MSM rates. | Replace by `baseline: NB.spring_rate_front/rear`. |
| M4 | SUS-002 | Gap "absolute spring rate not published on the page" is true of the page, but the project already holds the numbers. | S-Z-038: "21% (front - 195 lb/in) and 34% (rear - 123 lb/in)". | Add 195 / 123 lb/in = 34150 / 21541 N/m (excerpt). |
| M5 | SUS-037 | Stock front bar 0.75" (19.05 mm) disagrees with the baseline (it equals the NA bar). Also entered for the whole NB. | Rimmer: "standard 0.75\" original diameter", "All models from 2001-05". Baseline NB: 22 mm, 1999-2005. | Stock 22 mm. Section ratio is then 2.3, not 4.1. Put "2001-05 only" in the name and in `compatibility.notes`. |
| M6 | SUS-038, 043 | The gaps say the vendor's stiffness ratio does not fit the section formula. It does, if the stock bar is taken as hollow, which the baseline says it is. | Baseline NC: 21.1 mm, "Hollow, 2.5 mm wall"; ND: 22.9 mm, 0.09 in wall. | NC: **2.69** against the printed 2.67. ND front: **3.32** against 3.39. Delete both gaps: these are now two of the best-supported stiffness ratios in C. |
| M7 | SUS-027 | The spring rate comes from a listing sold **without springs**, the price from another shop's kit. Confidence `high`. | ML Performance: title "... (ND) 2015+ - No Springs", £1,935.99, "Spring rate 100 N/mm (70 N/mm option)" (it also says "incl. springs"). BBR (£3,234.00) prints **no** spring rate. RR-124: 70 / 40, 100 as option. | Front: "70 or 100 N/mm, not settled". Do not pair 100 N/mm with £3,234. Confidence `medium` at most. |
| M8 | SUS-014 (S), SUS-013 | `cost_gbp` is one damper, but `price_usd` and the entry are the set of four. Only the gap says so. | Rimmer: "Shock Absorber Adjustable Sport Front (single)", the rear listed separately at the same price. | Null with the per-damper price in a note, or a derived 4 x £333 = £1,332 (SUS-013: 4 x £318 = £1,272). SUS-011 similar: £804.25 is the front pair only ("Sold as a pair"). |
| M9 | SUS-074 (S) | The effect text promises more caster. The part only gives access to the factory range. The twin entry SUS-068 says this; SUS-074 does not. | "full use of the ±2° **factory** adjustment range" | Effect: "Restores the factory range; no extra caster." Copy SUS-068's gap. |
| M10 | DRV-014 (S), DRV-012, 013 | Stock mass 19 lb 4 oz (one owner) where the baseline uses 18 lb (NA 1.8, VVT) or 17.15 lb (NB 1.8). DRV-014 also applies it to the 1.6. | Baseline: NA-1.6 "17.5 lbs"; NA-1.8 "18 lbs". | DRV-014: -3.27 kg on a 1.6, -3.49 kg on an NA 1.8, instead of -4.06. DRV-012: -2.27 instead of -2.84. DRV-013: -4.08 instead of -4.65. |
| M11 | DRV-038 | Overall ratios use US final drives only. A UK car differs. | Baseline UK: 5-speed "4.100", 6-speed "3.636". | Add UK: 3.76 x 3.636 = 13.67 against 3.136 x 4.1 = 12.86. |
| M12 | DRV-037 (S) | `engines` is ND-2.0-184 only, but the source is a 2017 article, before that engine existed. | The entry's own note: "names the Global MX-5 Cup car (ND1 at the time)". | Add ND-2.0-160, or split the 2017 package from the ND2 homologation. |
| M13 | ENG-014 (S) | "Short-to-medium runners" and "Works against a mid-range build: shorter runners move the ram peak up". The page says the opposite, and the stock length is listed as not found. | "10.00” **long** intake runners"; "yielding both torque and power gains" | "254 mm runners; shorter or longer than stock unknown." Delete the interaction. |
| M14 | ENG-041 (S), 035, 036, 040 | (a) The remap is a "recommended" extra, though it is part of the kit. (b) ENG-035 and 041 give workshop time at BBR beside the **self-install** price. (c) All prices are for the manifold without catalyst; not said. | ENG-041: "BBR Custom StarChip ECU remap" under key components; "available at £2895+VAT fitted ... self-install ... £2235+VAT"; option "Manifold with Catalyst No / Yes". | Remap: mandatory, included, `basis: source`. Note "self-install, non-catted". Fitted, inc VAT: ENG-041 £3,474; ENG-040 £3,354; ENG-035 £2,634; ENG-036 £2,514. |
| M15 | ENG-036 | +39 bhp is against an unstated stock figure well above Mazda's. | 175 - 39 = 136 bhp implied. Baseline: 126 PS = 124 bhp. (For the 2.0, 205 - 47 = 158 fits 160 PS.) | Add the implied stock 136 bhp / 128 lb-ft as `stock_spec`; note that BBR's 1.8 reads about 9 % high. Use the ratio 1.287, never +39 bhp on 126 PS. |
| M16 | ENG-042 to 045 | Spring **forces** are stored in kg. Any program that reads the unit takes them as masses. | "30kg @ 38mm seat 80kg" | Store newtons: 042: 293.6; 043: 378.1 / 911.9; 044 and 045: 294.2 / 784.5. "N" must be added to the README unit list. ENG-045 also derives one constant rate, but BBR says the springs are now "conical", so 37718 N/m is only an average. |
| M17 | DRV-060 | The product is sold in two versions. The entry does not mention it. | "Diff Option: 1.0/1.5 Way" and "1.5/2.0 Way", both £900.59 | Add both. The way decides the overrun locking, so it matters for `lsd_locking_coefficient_decel`. |
| M18 | DRV-061 | Price and part number are from two listings with different fitment, not shown to be the same product. | Moss 998-676: "1990-1997". Mazda Motorsports 0000-02-5500: "1990-1993". | Part number "998-676 (Moss)"; keep 0000-02-5500 and 45/45 as a separate, unconfirmed listing. Confidence `low`: the only technical number is an excerpt. |

### Minor
| # | Entry | Finding | Correction |
|---|---|---|---|
| N1 | ENG-017, 018 | Gap "stock bore not found" | Baseline: 55 mm (owner report) |
| N2 | ENG-026 | Gap "stock B6 cam figures not found" | Baseline: 7.87 mm, 236/248 deg (owner report) |
| N3 | ENG-017, 067 | Part numbers null, but on the page | "309-10-0100"; "61-0171" |
| N4 | ENG-066 (S) | Installation text "two flange nuts and rubber hangers" is copied from the silencers; this set includes a header. "The header filled a mid-range dip" is not in the recorded quotes (they only show the dip). | Complexity `medium`; quote it or drop it |
| N5 | ENG-016 (S) | "On a cammed car, 156 to 176 whp": no quote mentions cams. The quote is a "20 WHP gain from the previous modification". | Drop "cammed" unless quoted |
| N6 | SUS-077 (S) | (a) The toe arm dependency cites an excerpt although the page that was read says it: "You must have adjustable toe arms". (b) `physics` replaces the toe value; a lockout only holds it. | Source S-C-107; physics "none, holds the setting" |
| N7 | SUS-076, 077, 078, 083, 086, 087, 089 | `suspension.toe_baseline_cup_*` is an ND Cup reference value that the physics does not read (`sim_parameters.json`: "acts through the garage setup file, not this key"). | Use the garage toe setting |
| N8 | SUS-015 | Page gives "Damper Stroke: 120mm" front and "110mm" rear; not recorded (the NC twin SUS-021 has them). Price $895.00 too. | Add |
| N9 | SUS-018, 019, 024, 029 (S), 045, 060, 070, 073, 080 (S); ENG-008 | A US dollar price is on the page that was read and is not recorded, against the README rule. | Add `price_usd`. SUS-060 ($275.00) also needs old arms in exchange or +$80.00 |
| N10 | DRV-014 (S), 015 (S) | Page gives the maker as "Competition Clutch" and the codes "08-26500 10.30" and "08-26106"; the entries say Flyin' Miata and null. | Add |
| N11 | ENG-055 | The "mandatory dependency" is another version of the same part (£834.00, catted). | Make it a variant note |

## Main number rests on an excerpt that reads like a summary
These quotes are sentences, not specification lines. **I could not open the pages, so this is suspicion, not proof.**

| Entry | Quote | Why |
|---|---|---|
| ENG-028 | "inlet duration of 238°, exhaust duration of 256°" | Prose. The 1.8 twin (ENG-029) prints lines, 256 / 256. 238 is the one most likely to be wrong. |
| ENG-030 | "Duration is **also** 256° on both sides" | "Also" compares two pages, which a product page would not do |
| ENG-031, 032 | "10.00 mm lift on both"; "exhaust **stays at** 10.00 mm" | Compares two part numbers in prose |
| ENG-049 | "150lbft and 188bhp before the headswap, cams, and porting, and the best after result was ..." | Told in the third person, not an owner's post |
| ENG-051, 080 | "at 11.96 lbs against a stock weight of 16.30 lbs" | The same shop's other pages print "Fujitsubo Weight (lbs): ... Stock Weight (lbs): ..." |
| ENG-016, 020 | "about 13whp at 5700rpm on a 2.0L that was already well tuned" | Summary of a thread |
| SUS-006 | "progressive spring with an initial spring rate of 13.80 and a final ..." | Prose; the whole rear curve rests on it |

Entries at `medium` with no technical number from a page that was read: ENG-006, 015, 016, 020, 037, 047, 057; DRV-002, 033, 037, 043, 046, 061; SUS-004, 008, 020, 046, 061, 062, 068, 074, 079, 080, 089. The README allows this only when two independent excerpts agree. Clearly not met: ENG-047, DRV-033, DRV-061, SUS-004 (its own gap reports conflicting drops), SUS-062, SUS-080. SUS-061: the track figure is from an RX-8 listing.

## Coverage
- Every row marked `entries` has an entry, and no other row has one.
- The 10 rows marked `none_found` read as plausible. **I could not prove any of them wrong or right:** the tool has no web search, and shop search pages did not return usable results.
- There are no `not_applicable` rows in A1, B or C.

## General patterns
1. **Fragments do not use the baselines.** Stock springs, bars, flywheels, throttle and cams were looked up again, often from a weaker source. Rule: `stock_spec` points to a baseline, or the note says why not. A script can check this.
2. **US pages describe US cars.** Moss and Flyin' Miata are the main readable sources; gear sets and final drives need a market label.
3. **`gaps` are not checked by anything**, and several are false.
4. **Confidence reasons are template text.** "Maker's own page" and "Seller page was read" must refer to the source of the main number.
5. **Prices need three facts:** sale or regular, how many pieces, which version.
6. **Good points:** unit conversions, front/rear order, quoted `read` numbers and the recording of conflicts were reliable. No implausible part value was found among the new-part numbers.

## Not verified
- All 64 excerpt values and 4 repo values in the sample.
- All pound prices from Rimmer Bros: the page shows this reader US dollars only.
- ENG-066, which intake/exhaust step gave the first gain.
- W3: whether the SPL arms really fit an ND.
- M7: which front spring Öhlins ships as standard.
