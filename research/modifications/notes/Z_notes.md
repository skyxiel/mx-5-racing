# Stock cars: four generations compared (fragment Z)

Values with sources: `data/baselines.json`. Sources: `data/sources/Z.json`. Most Mazda figures come from search excerpts of Mazda's own sheets (page not opened); Moss, Flyin' Miata, Track Dog, Rimmer, ML Performance and BBR pages were read.

| | NA 1989-97 | NB 1998-2005 | NC 2005-15 | ND 2015 on |
|---|---|---|---|---|
| Wheelbase | 2265 mm | 2265 mm | 2330 mm | 2309 mm |
| Front / rear suspension | double wishbone / double wishbone | same as NA | double wishbone / multi-link | double wishbone / multi-link |
| Kerb mass, no driver | 955 kg (1.6), 990 kg (1.8) | 1035 kg (1.6, 1998); UK 2004 max 1086 / 1149 kg | about 1080 kg (UK 1155 kg with driver) | 975 kg (1.5), 1000 kg (2.0) |
| Engine | 1.6 B6, 1.8 BP | 1.6 B6; 1.8 BP-4W, then BP-Z3 with VVT | 1.8 and 2.0 MZR | Skyactiv-G 1.5 and 2.0 |
| UK/Europe output | 115 PS; 131 PS | 110 PS; 140, later 146 PS | 126 PS; 160 PS | 131 PS; 160, later 184 PS |
| Manual gearbox | 5-speed | 5- and 6-speed | 5- and 6-speed | 6-speed, direct top gear |
| Final drive (UK where known) | 4.300 (1.6), 4.10 (1.8) | 4.100; 6-speed 3.636 | 4.100; 6-speed 3.727 | 2.866 |
| Spring rate front / rear | no Mazda figure; about 21-28 / 15-18 N/mm | 29.4 / 21.7 N/mm (US 2004) | 19.4 / 15.7 N/mm (working rate?) | 27 / 14 N/mm (or 23.5 / 11.8) |
| Bars front / rear | 19 / 11-12 mm | 22 / 11-12 mm | 21.1 mm tube, 2.5 mm wall / 11-12 mm | 22.9 mm tube, 2.3 mm wall / 11 mm (RR-094) |
| Discs front / rear | 1.6: 235 / 231; 1.8: 255 / 251 mm | 255 / 251; Sport 270 / 276 mm | 290 / 280 mm | 1.5: 258 / 255; 2.0: 280 / 280 mm |
| Wheels | 14x5.5, later 14x6 | 14x5.5 to 16x6.5 (turbo 17x7) | 16x6.5, 17x7 | 16x6.5, 17x7 |
| Bolt pattern, spigot | 4x100, 54.1 mm | 4x100, 54.1 mm | **5x114.3**, spigot not found | 4x100, 54.1 mm |

Kerb masses use different bases (driver, fuel, "max"). Do not subtract one generation from another without reading the notes on each value.

## What NA and NB share, and what they do not
**Shared, as far as a source shows it:**
- Hub: 4x100 with a 54.1 mm spigot (S-Z-013, S-Z-014).
- Discs: the 1.8 NA and the non-Sport NB use the same 255/251 mm sizes (S-Z-009).
- 5-speed ratios: 3.136, 1.888, 1.330, 1.000, 0.814 (S-Z-001 to S-Z-004). The NC 5-speed prints the same ratios, which does **not** make it the same gearbox.
- Differential: the interchange guide says the 7-inch 1.8 unit fits any NA or NB, with the 1.8 propshaft and half shafts.
- 6-speed: a specialist says the NB 6-speed goes behind any 1.6 or 1.8 with any of their clutches; owners report one starter bolt that needs attention.

**Not shared:** engine tune, compression and VVT; bars (19 against 22 mm); springs; Sport brakes. Same suspension layout does not mean same part numbers: a part counts as interchangeable only when its seller says so.

## Facts that decide whether a part fits
1. **Bolt pattern and spigot.** NC wheels (5x114.3) do not fit the others. NA, NB and ND share 4x100 and 54.1 mm, but width, offset and arch room still differ. NC offset is disputed: 55 mm against 45 mm.
2. **Disc size.** Pads, calipers and brackets follow it. NA: 1.6 or 1.8. NB: standard or Sport. ND: 1.5 or 2.0. Ask for the disc size, not the year.
3. **Differential.** 6-inch ring gear on the 1.6 NA, 7-inch on the 1.8. An LSD or ring and pinion for one does not go in the other; the whole unit with its shafts does. NB 1.6 unit size: not found stated. NC ring gear size: not found.
4. **Clutch and flywheel.** 200 mm on the 1.6 NA, 215 mm on the 1.8; same 22-spline shaft, so a 1.8 clutch fits a 1.6 **with a 1.8 flywheel** (S-Z-015, S-Z-016). ND1 and ND2 flywheels are not interchangeable: the ND2 is dual-mass and its clutch disc has no springs (S-Z-012).
5. **Gearbox and bellhousing.** B6/BP, MZR and Skyactiv are three engine families. No source for a direct swap between them was found. BBR sells a kit to put the NC 6-speed behind the ND engine, so it needs a conversion (S-Z-020).
6. **Final drive.** It depends on market and gearbox. UK and US 6-speed NCs have different gears *and* final drives (3.709 first with 3.727; 3.815 first with 4.1): never mix the two sets. An ND ratio of 2.866 belongs with its direct sixth gear.
7. **ECU.** No page describing plug or ECU interchange was read. Treat ECUs as specific to the engine code and year. From engineering, not from a source: 1.6 NA cars meter air with a flap, VVT cars need a cam control output, and the NC and ND have electronic throttles.

## Traps in the data
- **Spring rates are the weakest numbers.** NA: only vendor percentages (121/88 lb/in for the 1.6, 161/92 for the 1.8) and owner posts (150/100). NC: 19.4/15.7 N/mm comes from a Mazda reply copied to a forum, and owners think it is a rate near ride height, because the springs are progressive. ND: 27/14 N/mm against CorkSport's 23.5/11.8 (RR-123).
- **Motion ratios differ by generation**, so spring rates do not compare directly. Wheel rate = spring rate x (motion ratio)^2 (theory). A hollow bar's stiffness goes with D^4 - d^4 (theory): the NC's 21.1 mm tube with 2.5 mm wall equals a solid bar of about 19 mm.
- **Moss Miata year pages repeat old values.** 2001-05 pages still print 9.5:1 and 116 lb-ft; Mazda's own 2004 sheet says 10:1 and 125 lb-ft. Their NA and NB kerb masses are rounded and identical across years: not used.
- **NC 6th gear (US)** is 0.832 on the 2006 page and 0.787 on the 2010 page: not explained.
- **NB drag coefficient:** Mazda US prints 0.38, Wikipedia 0.36. ND: 0.28 and 0.35 circulate on forums, neither from Mazda, so none is stored.
- **PS and hp:** listings that print "110 Hp" for European cars mean PS. A 2 % difference.
- **Curves:** the NC 2.0 and ND 2.0 (155 hp US) torque curves are owners' readings of a Mazda chart. The two readings differ by up to 3 lb-ft. Good for shape, not for calibration. No curve for the NA, NB, NC 1.8, ND 1.5 or ND2 was found.

## Not found anywhere
Frontal area, lift coefficients, NA/NB weight distribution and steering ratio, NC and NB factory alignment, NC spigot bore, clutch diameter of the ND, torsional stiffness from Mazda in N*m/deg. Each generation has a `gaps` list in `baselines.json`.
