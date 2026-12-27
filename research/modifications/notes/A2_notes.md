# A2 notes: engine internals, ECU, displacement and forced induction (ENG-101 to ENG-198)

Theory is marked **[T]**. Everything else is from the sources in `data/sources/A2.json`.

## 1. Boost, and what it can explain
- **[T]** Full-load torque follows trapped air: `T ≈ T_stock · (p_man / p_atm) · (T_ref / T_charge) · η_ratio · f(ignition, back pressure)`. Air heats as it is compressed: `T2 = T1 · [1 + (PR^0.286 − 1) / η_c]`. At 7 psi (PR 1.48), η_c = 0.7 and 20 °C inlet the outlet is about 70 °C, which is why every kit here except the bare blowers has an intercooler.
- **Check against published figures.** BBR ND 2.0 turbo: torque 236 / 153 lb.ft = 1.54 at PR 1.48. BBR NC Stage One: 225 / 141 = 1.6 at PR 1.45. Slightly more than the pressure ratio; the kits also change the exhaust and the stock figure is a rating.
- **Track Dog Racing** prints 239 rwhp at 10 psi for the stock 1999 1.8; Flyin' Miata gives 110 hp for that car at the wheels. That is 2.2 times at PR 1.68, about 29 % more than the boost explains (1.6: 21 %, 94-97 1.8: 27 %). The test cars also had a header, mid-pipe and silencer. TDR's own estimate two years earlier was about 215, and for the kit sold now, which has another pulley, it claims only "over 225". Treat TDR peaks as an upper bound (ENG-120 to ENG-122, confidence `medium`).
- **The same check on BBR's NC turbos** (against the 126 and 160 PS ratings): 2.0 torque about 12 % above the pressure ratio (ENG-107, 109); 1.8 power 29 % above it (ENG-108, 110). The 1.8 figures are an upper bound. All four are `medium`.

## 2. Spool and curve shape
| Type | Shape | Example |
|---|---|---|
| Turbo | plateau from the point where the wastegate opens; lag after a throttle step | ND 2.0: 236 lb.ft at 3250 rpm (ENG-112) |
| Centrifugal (Rotrex) | **[T]** boost grows roughly with speed squared; torque climbs late, no spool state | NC +89 bhp but only +66 lb.ft (ENG-126) |
| Positive displacement (M45, MP62, TVS) | near-constant boost from low speed, more charge heating | NB M45 196 rwhp / 173 lb-ft at 8 psi (ENG-123) |

**No source gives a spool time or a boost curve.** The only curves with numbers are BBR's website charts for the ND 2.0 and 1.5 (12 rounded points), and **their torque series do not give the printed peak power**: 235 against 248 bhp (ENG-112) and 187 against 210 bhp (ENG-113). Each entry holds the chart as published and, separately, a corrected curve marked `engineering_assumption`:
- **ENG-113 (1.5):** the page text ("over 150lb.ft ... to just under 7000rpm") supports the power series, so torque at 6000, 6500 and 7000 rpm comes from chart power: 237.4, 230.1, 208.5 N·m. Nothing usable between 7000 rpm and the 7750 rpm limiter.
- **ENG-112 (2.0):** chart up to 6500 rpm plus the two printed peaks (320 N·m at 3250, 247 N·m at 7150 rpm). The chart point at 7000 rpm (237 N·m) is left out: with it torque would have to rise by 10 N·m in the last 150 rpm.

## 3. Knock and compression ratio
- Boost was limited by the stock ratio already in 1990: 0.5 bar at 9.4:1 (ENG-101).
- **[T]** Ideal cycle `η = 1 − r^(1−γ)`, γ = 1.3: 13 → 11.5 costs about 3 %, 9.4 → 11 gains about 5 %, 9.0 → 11 about 6 %. Real gains are smaller when the ignition is knock-limited; 949 Racing puts best torque of the NB engine at about 10.3:1 on US 91 octane (search excerpt).
- Seller ratios are nominal: they depend on head volume, gasket and bore.

## 4. Heat, fuel and lubrication
- **[T]** Heat to coolant and oil rises roughly in proportion to fuel burnt, so +50 % power on track is about +50 % heat. Flyin' Miata asks for a larger radiator for track use on its NA/NB kits; for the NC it offers a larger turbine housing to unload the cooling system.
- **ND2 fuel limit:** BBR lowers the limiter to 7000 rpm on both boosted ND2 Stage One kits because the direct injection cannot deliver more; Stage Two adds port injection (ENG-114, 132, 133).
- Above 280 hp Flyin' Miata sees the stock BP damper overwhelmed and oil pump gears cracked (ENG-171).

## 5. Known weak points, and who says so
| Part | Stated limit | Who | Evidence |
|---|---|---|---|
| ND 2.0 stock rods | failures at 10 psi and above; safe at just under 7 psi, about 230 ft-lb | BBR | read |
| ND clutch | not more than 240 lb.ft | BBR | read |
| ND gearbox | "not robust enough" for greatly improved torque; no number | BBR | read |
| NC standard engine | boost kept below 10 psi; 300 bhp with the Rotrex | BBR | read |
| NC 2006-08 and automatics | 8 psi, cast internals | Flyin' Miata | excerpt |
| NC standard clutch | sets the Stage One output (225 lb.ft) | BBR | read |
| BP 1.8 stock engine | about 250 ft-lb | Track Dog Racing | read |
| BP stock boost | 12 psi (94-97), 10 psi (99-05) | Flyin' Miata | excerpt |
| Mazdaspeed rods and pistons | 300 whp | Flyin' Miata | excerpt |
| BP speed limits | pistons 7500, rods and valve springs 7800, crank 8600 rpm | 949 Racing | excerpt |
| NA/NB gearboxes | 5-speed about 300 hp, 6-speed about 350 hp | Flyin' Miata | excerpt |
| 1.6 differential | "very weak", needs changing at 200 whp on track | one forum poster | excerpt |

These are experience, not tests. **[T]** Rods and gearboxes fail on torque and on speed squared (7000 → 8000 rpm: +31 % inertia load), so a limit in horsepower alone cannot be used in a model.

## 6. Conflicts (both values are kept)
- ND 2.0 turbo torque: product page 236 lb.ft; BBR's 2018 article says it now holds peak torque below 230 ft-lb with electronic boost control, which the product page sells as a £195 option.
- NC 2.0 remap: BBR 8 bhp (own back-to-back test), Delicious Tuning 7-12 whp, Fab9 12-17 whp.
- ND1 2.0 remap: BBR 17 bhp, Delicious 12-14 whp, Fab9 14-17 whp: these agree reasonably.
- NB Rotrex: Kraftwerks 195 hp at 9.5 psi, TDR 239 rwhp at 10 psi.
- Edelbrock ND: CARB lists 15 psi maximum, too high for 190 rwhp; conditions unknown.
- ND2 Super 220: "over 160 lb.ft" at 7500 rpm would be 228 bhp, the stated peak is 221 bhp at 7800 rpm (149 lb.ft). Autocar prints 166 lb ft at 4350 rpm. The plateau claim is the one to doubt.
- "Balancing" parts found are torsional dampers, not mass balancing.

## 7. Traps
- Crank and wheel figures are mixed. The only pairs on one car: BBR NC 262/230 and 302/270 bhp (11 to 12 % loss).
- **BBR prices follow the shop's preselected options.** NC kits and ND1 supercharger kits: the displayed price includes software and programming cable. ND2 kits: hardware only. ND1 turbo kits: with software, but the displayed price adds i-ELOOP parts (and on the 1.5 a cable), so £4495 ex VAT is recorded for both. Each `cost_gbp.note` says what is included. Fitted prices exclude VAT.
- **What a power figure includes.** Header, exhaust, silencer or intercooler: ENG-109, 110, 120 to 124, 126, 127, 131, 133, 134, 193. Never add the gain of such a part on top; the entries name the parts to exclude.
- **Rev limit.** ENG-107, 109, 112 and 128 make peak power above the stock limiter and do not print the new one. With the stock limiter the car never reaches the figure.
- ENG-126 and 127: the gains fit the 2.0 only.
- Rod mass comparisons mix sources. Only the Pauter page prints both (455 g against 534 g stock). Flyin' Miata's "1/4 lb per cylinder" is pistons **and** Carrillo rods together: only ENG-160 books a mass, ENG-150 and 151 do not.
- ENG-191 and ENG-192 are the packages ENG-025 and ENG-041 again, filed for their rev limit. Never stack them.
- One calibration per ECU: a remap (ENG-180 to 183, 197, 198) never adds to a package or kit that already contains one.
- Sold twice: ENG-155 = ENG-154 + 165; ENG-143 is in ENG-121; ENG-140/141 are in ENG-103 to 106; ENG-145 is in ENG-133.

## 8. What the simulator would need
1. **Now possible:** a replacement full-load curve plus a rev limit. ENG-112 is the best candidate (its corrected curve, which is ESTIMATED), on a road ND1 base, not on the sealed Cup engine. It also needs a limiter of at least 7150 rpm, which BBR does not print for this kit.
2. **Boost state [T]:** `dp/dt = (p_target(ω, u) − p) / τ(ω)`, torque interpolated between the off-boost and full-boost curves. Rotrex and Roots kits need `τ = 0`. τ has no source: ASSUMED until a boost log is found.
3. **Thermal:** coolant, oil and charge temperature with heat proportional to fuel power; without it an intercooler or radiator can only add mass and drag.
4. **Strength:** torque and speed limits per part (rods, clutch, gearbox, differential) from section 5, shown as a warning first. The clutch check already exists.
5. **Fuel limit:** a power ceiling at high speed for the ND2.
6. Kit masses are published nowhere in these sources. They must be weighed or estimated, never left at zero without saying so.
