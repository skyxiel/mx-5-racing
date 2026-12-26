# Validation report

How the research was checked, what the checks found, and what is still weak. Date: 26 December 2026.

## 1. Numbers
<!-- generated:numbers -->
| Check | Result |
|---|---|
| Entries | 622 |
| Sources | 982 (537 excerpt, 422 read, 23 repo) |
| Confidence | 82 high, 262 medium, 278 low |
| Could become a part (all generations) | 154 usable now, 78 peak figures only, 221 figure, but no model that uses it, 169 no physical figure found |
| Could become a part (ND only, the one car in the game) | 57 usable now, 26 peak figures only, 63 figure, but no model that uses it, 43 no physical figure found |
| Values by evidence | 1468 manufacturer claim, 186 engineering assumption, 133 measured, 93 published estimate, 92 owner report |
| Published numbers found in their quote and converted correctly | 1541 of 1618 (77 in a form the checker cannot convert) |
| Entries with a UK price | 215 |
| Entries with a mass change | 96 |
| Entries with a real curve (five points or more) | 2 |
| Topic and generation pairs with no product found | 37 of 420 |
| Errors / warnings | 0 / 37 |
<!-- /generated:numbers -->

"Usable now" means that the entry has the figure its main effect needs, and that the physics uses it. A strut brace with a known weight is not usable, because stiffness is not simulated; a tyre with a known diameter is not usable, because its grip is not known. It does not say that the figure is good: that is the confidence rating. Outside the ND, "usable" also needs a car of that generation in the game first.

## 2. How it was checked
| Step | What it proves |
|---|---|
| Automatic checker (`tools/research/build_mod_database.py`) | Every published figure is printed in a quote of its source and converted correctly. References, topics and parameters exist. Confidence is not higher than the evidence allows. Curves reach the printed peak. A power peak above the rev limit is explained |
| Page comparison (`tools/research/verify_quotes.py`) | Every quote of an opened page is really on that page |
| Three independent reviews (`notes/REVIEW_1.md` to `REVIEW_3.md`) | A reviewer who did not write the data compared a random sample with the pages, and read all entries for errors a script cannot see |
| Corrections (`notes/REVIEW_*_actions.md`) | One line for every finding |

## 3. What the reviews found
- **Copying was reliable.** Of 221 sampled figures from opened pages, 1 was wrong (a list price taken for a sale price).
- **The context was not.** The reviews made 112 findings: 28 wrong, 46 misleading, 38 minor. Typical: US gears with a UK final drive; the price of one damper for a set of four; a sentence pasted over a whole group of parts; fitment limits missed at the bottom of a page.
- **All findings were dealt with.** The action files say where a correction differs from the proposal.
- **The rules became stricter:** a figure seen only in a search result now always rates "low", and a single peak no longer counts as a curve.

## 4. What is still weak
1. **More than half of the sources were seen only as search excerpts.** The network settings allow 20 addresses, and several important sites refuse automated readers (mx5parts.co.uk, Goodwin Racing, 949 Racing, Racing Beat, miata.net, Wikipedia). Nobody has compared those figures with the page.
2. **Most figures come from the people who sell the parts.** Independent measurements are rare, and are marked `measured`.
3. **Torque curves are almost absent.** Only two kits have one, both BBR turbos for the ND (1.5, and 2.0 with 160 PS), and neither chart reaches BBR's own printed peak power.
4. **Damper force curves, bush stiffness, brake piston sizes, tyre grip and most part weights are not published.** The entries say so under "Unknown".
5. **Aerodynamics:** no generation has a sourced, balanced front and rear package.
6. **Prices** are those of one day in December 2026, some of them sale prices.
7. **"None found" means that a search found nothing.** It does not prove that no such part exists.

## 5. What the research says about the current game
State when the research was finished. The turbo was corrected afterwards (ADR-040); the others still need a decision.

| Finding | Where | Evidence |
|---|---|---|
| **The garage turbo has the wrong engine's figures.** 248 bhp and 236 lb.ft belong to BBR's kit for the 160 PS engine. The game offers it on the 184 PS cars, for which BBR prints 254 bhp, 222 lb.ft and a rev limiter lowered to 7000 rpm | `config/garage/components/engine/bbr_turbo_stage1_class.json` | ENG-112, ENG-114, both pages opened |
| **The road car's springs may be too soft.** The game has 23.5 / 11.8 N/mm; figures attributed to Eibach are 27 / 14 N/mm | `config/vehicle/validation/nd2_road_club_6mt.json` | conflict: both sides are second-hand. Needs a Mazda or Eibach document |
| **The Cup car's springs are disputed.** Flyin' Miata says that the Global Cup cars use 600 / 350 lb/in; the game has 500 / 300 from the homologation papers | `config/vehicle/mx5_cup_2026.json` | the homologation papers rank higher, and the seller may mean an earlier car. No change proposed |
| **Downforce is stored but never applied,** and two project documents use opposite signs for it | `sim/Model/Vehicle.cs`, PHYSICS_MODEL §7.7, `docs/research/aerodynamics.md` | read in the code |
| **A wrong reference:** RR-099 is cited for the wheel-inertia method but is a brake caliper listing | `docs/research/mod_catalogue_drift_race.md` | read in the register |
| **Parts already in the garage rest on pages nobody has opened** (clutches RR-166, angle kit RR-170, Öhlins RR-124) | `config/garage/components/` | marked "Not read" in the register |

## 6. What would improve the database most
1. Opening the Mazda documents (news.mazdausa.com, and the UK brochures on xr793.com) for the stock data.
2. Opening makers' sites that are not in the allowed list yet (whether they answer automated readers is not known): ACT, Verus Engineering, Occam's Racer, 9 Lives Racing, Ferodo, Powerflex, Mishimoto, Kelford.
3. Weighing parts, and dyno sheets with numbers. Owners and workshops have them; shops rarely print them.
