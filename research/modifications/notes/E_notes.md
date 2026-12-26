# E: wheels and tyres, engineering notes (2026-12-26)

Entries WHT-001 to WHT-064. "Theory" marks textbook reasoning; every number without a WHT or S-E id is our own arithmetic.

## 1. Spin inertia of a wheel and tyre
**Method** (same as the simulator's own value, PHYSICS_MODEL and stage1 research, RR-099): add the parts as rings.
```
I_tyre  = m_t (R_rim^2 + R_0^2) / 2           R_rim = rim diameter / 2,  R_0 = tyre overall radius
I_wheel = m_w (c R_rim)^2                     c = 0.86
I       = I_tyre + I_wheel + disc + hub       (disc and hub about 0.05 to 0.08 kg m^2, unchanged by a wheel swap)
```
**What must be assumed**, because no maker publishes it:
- `c`: how far out the wheel's mass sits. 0.86 is the value implied by the simulator database (0.26 kg m^2 for 7.5 kg on 17 in). A heavy barrel gives about 0.9, a heavy hub about 0.75: that is +9 % / -24 % on `I_wheel`.
- The tyre as an even ring from bead to tread. Real tread and belt mass sits further out, so this value is probably low.
- Tyre mass, wherever the maker does not print it (most entries).

A measured route exists: SAE 900760 swung 44 tyres on a pendulum and fitted mass and diameter to inertia (S-E, excerpt; the coefficients are behind the paywall). It would replace the ring assumption.

**Examples (wheel and tyre only, ESTIMATED):**

| Set | Mass each | I | I / R_0^2 |
|---|---|---|---|
| ND stock 17x7 (17.8 lb) + S001 (19 lb) | 16.7 kg | 0.89 kg m^2 | 9.3 kg |
| ND Kogeki 17x8 (15.95 lb), same tyre | 15.9 kg | 0.86 | 9.0 kg |
| ND OZ 17 in (6.35 kg), same tyre | 15.0 kg | 0.83 | 8.7 kg |
| ND Kogeki 17x9 + A052 245/40R17 (22 lb) | 17.6 kg | 0.99 | 10.0 kg |
| NA steel 14 in (18 lb) + 185/60R14 (17.4 lb) | 16.1 kg | 0.65 | 7.7 kg |
| NA 1990-93 alloy (12.3 lb), same tyre | 13.5 kg | 0.59 | 7.0 kg |

The tyre holds about two thirds of the inertia. A light wheel changes the total by 3 to 7 %; a heavier tyre can cancel it.

## 2. Equivalent mass
For acceleration in a straight line one rolling wheel counts as `m_eq = m + I / R_e^2`. Rim mass therefore counts about 1.5 to 1.6 times, tread mass almost twice. Four Kogeki 17x8 on an ND: 3.4 kg less mass, 1.3 kg less rotating equivalent, 4.6 kg together, or about 0.4 % of a 1100 kg car. A timed test on a 1992 Miata (about 30 lb against 42 lb per corner, so roughly 22 kg on the car) found 0.31 s per lap and 0.43 s to 60 mph (WHT-001). Do not promise more.
Lower unsprung mass also helps the tyre follow bumps. The simulator has no separate wheel motion (KL-057), so today it can only show the total mass, centre of gravity and spin parts.

## 3. Diameter and gearing
Wheel force in a gear = engine torque x total ratio / R_e; road speed = engine speed x R_e / total ratio. Only the **tyre** diameter counts, not the rim size.
- 225/45R15 on an ND (583 against 616 mm): +5.7 % wheel force, 5.4 % less speed at the same rpm. 205/50R15: +4.9 %.
- 245/40R17 on an ND: gearing 1.9 % taller. NC 16 in and 17 in factory sizes: within 1 %, so no gearing effect.
- Shorter is not always faster: on GRM's ND the 15 in set lapped in 1:27.5 against 1:26.4 for 245/40R17 (WHT-021, WHT-063).

## 4. Why width is not simply "more grip"
Theory. Friction falls as a tyre is loaded harder: `mu = mu_0 (1 + p dF_z)`, `p < 0`. At a given pressure and load the contact area is about the same for a wide and a narrow tyre; the wide one has a shorter, wider patch. This gives:
1. less loss of grip with load (p nearer zero) and a cooler tread, so the gain shows in long, heavily loaded corners;
2. higher cornering stiffness and a smaller slip angle at the peak, a sharper car;
3. a shorter patch, so less pneumatic trail and lighter steering;
4. more mass, spin inertia and drag, and slower warm-up on a light car.
A **wider rim** under the same tyre does mainly 2. An old SAE paper found cornering power rising about in proportion to rim width (410097, 1941, bias-ply era). GRM gained about half a second with the same 225 on a wider rim, and nothing from 205 to 225 on the same rim (WHT-015 to 017). So rim and tyre width must be one choice in the garage, and the effect belongs in `cornering_stiffness`, `mu_load_sensitivity` and `slip_angle_at_peak`, not in `mu`. No published numbers exist for these tyres; they stay at the base value.

## 5. What the tests can and cannot give
Same car, same day only. Lap-time ratios to the AR-1, a road-legal semi-slick:

| Test (car) | Road PS5 | AD09 | CR-S | AR-1 | A052 | DZ03G |
|---|---|---|---|---|---|---|
| Tegiwa 2023 (M240i) | 1.026 | 0.999 | 1.002 | 1 | 0.993 | 0.990 |
| Tegiwa 2024 (Civic FN2) | - | - | 0.982 | 1 | - | - |
| Tegiwa 2021 (Civic FN2; NS-2R 1.020) | - | - | - | 1 | - | 0.994 |

On an ND (GRM, one day), against the A052: AD09 1.023, A055 0.981, worn A005 slick 0.993.

- These are **ratios of lap time**. `docs/research/garage_tyres_and_mods.md` §1.3 finds that a 1 % grip change gives only 0 to 0.7 % lap time, so the grip ratio is only known within a wide band. Do not chain ratios across tests: the CR-S beats the AR-1 in one and loses in another.
- **Never an absolute friction value.** The Cup tyre, which all ratios would hang on, is still a placeholder (`mu` = 1.0, ADR-027), and no test contains both the Cup tyre and any tyre here.
- Honest today: radius, mass and spin inertia (where the mass is published), load index, class ratio with a wide band. Not honest: cornering stiffness, load sensitivity, slip at peak, relaxation length, temperature, pressure or wear per brand. This does not change the tyre plan in `docs/research/tyres.md`.
- **Wet:** order can reverse. AutoBild 2026, 100 to 0 km/h: A052 47.2 m wet and 30.98 m dry, CR-S 50.1 m wet and 30.7 m dry (WHT-034). Needs a wet surface model first. No numbers were found for full wet tyres on any MX-5.

## 6. Traps
- **Bolt pattern:** NA, NB and ND are 4x100 (54.1 mm hub); NC is 5x114.3 (67.1 mm). Wheels do not swap to or from the NC.
- **Brakes:** ND Brembo calipers rule out some wheels (WHT-004 needs a 5 mm spacer, WHT-006 does not fit). For 15 in wheels on an ND, check each wheel: Flyin' Miata says its Evolver 15x8 clears them, its help page warns against other 15 in wheels.
- **9 in wheels on NA/NB** need 2.5 in coilover springs, so they depend on category C parts.
- **Light does not follow from expensive:** Pro Race 1.2 and the Spec Miata forged wheel are heavier than the stock early alloy. Spec Miata has a minimum wheel weight.
- **Approved rim range:** 205/50R15 ends at 7.5 in and 225/45R15 at 8.5 in (Toyo), yet 8 and 9 in wheels are common.
- **Road use:** DZ03G and SL-1 are not road legal; the ACB10's road mark is for pre-1990 cars.
- **Tread wear numbers** are the maker's own rating. They sort classes, not grip.
- **Pressures** are hot targets by car weight and differ by maker: Nankang 27.5 to 37 psi, Toyo 28 to 40 psi (1000 to 1400 kg), Hoosier 34 to 36 psi or more.

## 7. Conflicts between sources (both kept)
- Pro Race 1.2 7x15: 6.5 kg (Tegiwa) against 7.24 kg (Oreca).
- NB 16 in stock wheel: 14 lb (miata.net) against 7.05 kg = 15.5 lb (owners' club). ND BBS wheel: 16.9 lb, "2 lb lighter than stock", and lower figures in the miata.net notes.
- 6UL 15x8: 12.3 lb now, 5.4 kg for an earlier version; offsets +34, +36, +40 by year. RPF1 15x8: 11.35 lb now, 8.40 lb on a 2015 sheet; the 15x7 is often sold as "9.5 lb", Enkei's table says 9.65 to 9.85 lb.
- AR-1 against CR-S: opposite order in the 2023 and 2024 tests.
- A052 205/45R17: the shop prints "8.76" without a unit; kilograms is our reading.
- Hoosier pressures: the current guide is 2 psi higher than an older copy.
- S001: UTQG "280AA" here, "280 A" in the garage note.

## 8. Interactions and models needed
Interacts with springs and camber (C), brake size (D), final drive (B: tyre radius), aero drag (G) and arch work (F).
Models that would be needed, in order of value: (1) tyre load sensitivity and stiffness from real force data, (2) wheel motion with tyre spring rate (KL-057), (3) camber effect (KL-058), (4) wet surface, (5) pressure and temperature. Track width per wheel offset already has a parameter but needs a geometry check for scrub radius.
Cheapest useful measurements: weigh one stock wheel and tyre per generation; swing one on a pendulum for `c`.
