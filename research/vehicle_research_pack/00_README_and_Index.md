---
type: vehicle-research-index
project: driving-simulator
tags: [simulator, vehicle-research, obsidian]
---

# Vehicle Research Pack — Index

## What this pack is

Thirteen individual vehicle dossiers for the simulator, plus discipline design documents and a shared engineering implementation guide. These are research baselines, not completed physics models. Claude must preserve uncertainty and source provenance.

## Vehicle files

| Discipline | Vehicle dossier | Intended role |
|---|---|---|
| Circuit / one-make | [[MX-5_Cup_ND]] | Primary development and validation car |
| Circuit / one-make | [[Toyota_GR86_Cup]] | Higher-power cup-car comparison |
| Circuit / GT4 | [[Porsche_718_Cayman_GT4_Clubsport]] | Mid-engine comparison |
| Historic rally | [[Lancia_Delta_Integrale_8V]] | Period turbo AWD |
| Modern rally | [[Skoda_Fabia_RS_Rally2]] | Modern Rally2 AWD |
| GT endurance | [[Porsche_911_GT3_R_992]] | Rear-engine GT3 endurance |
| GT endurance | [[BMW_M4_GT3_EVO]] | Front-engine GT3 endurance |
| Hillclimb | [[Peugeot_208_T16_Pikes_Peak]] | Extreme ICE AWD sprint |
| Electric hillclimb | [[Volkswagen_ID_R]] | Electric AWD prototype |
| Autocross | [[Subaru_BRZ_Autocross]] | Road-based precision cone course |
| Drift | [[Nissan_Silvia_S15_Ryan_Litteral]] | RB-powered S15 competition build |
| Drift | [[Toyota_GR86_Drift_Car_2024]] | 2JZ-swapped GR86 drift reference |
| Drift | [[Ford_Mustang_RTR_Spec5_FD_James_Deane]] | High-power V8 drift reference |

## Additional vehicle dossiers

These additional files complete three-car candidate sets for rally, hillclimb and autocross:
- [[Toyota_GR_Yaris_Rally2]]
- [[Ford_F150_Lightning_SuperTruck]]
- [[Toyota_GR86_Road_Autocross]]
- [[Mazda_MX5_Road_Autocross]]

## Three-car discipline coverage

The supplied list contains three circuit cars and three drift cars, but only two named examples in rally, GT endurance and hillclimb, and one named autocross car. Do not pretend the list contains three in every category. The following are **additional research candidates** to investigate before adding them as fully specified vehicle dossiers:

- **Autocross:** Subaru BRZ, Toyota GR86 road car and Mazda MX-5 road car. All three now have individual dossiers. Class legality must be determined against a pinned SCCA Solo rulebook year and class.
- **Rally:** Lancia Delta Integrale 8V, Škoda Fabia RS Rally2 and Toyota GR Yaris Rally2. All three now have individual dossiers.
- **GT endurance:** Porsche 911 GT3 R (included); BMW M4 GT3 EVO (included); Mercedes-AMG GT3 or Ferrari 296 GT3 as a third GT3 reference. Choose an exact year/Evo package.
- **Hillclimb:** Peugeot 208 T16 Pikes Peak (included); Volkswagen ID.R (included); a third car should be selected from a specific Pikes Peak Unlimited or hillclimb class with a proper technical sheet. Do not add a generic road car merely to fill a count.
- **Circuit:** MX-5 Cup, GR86 Cup and Cayman GT4 Clubsport are the three starting references.
- **Drift:** S15, GR86 drift car and Mustang RTR Spec 5-FD are the three starting references.

## Recommended development order

1. Implement only the ND MX-5 Cup baseline and one test track.
2. Validate rigid body, suspension, wheel, tyre, engine, gearbox, differential and brake systems.
3. Add GR86 Cup as the second circuit comparison.
4. Add the other circuit cars only after shared systems support them.
5. Add rally surface and AWD systems before the Delta/Fabia.
6. Add endurance thermal/degradation systems before GT3 cars.
7. Add electric powertrain and high-speed aero before ID.R.
8. Add cone course scoring and reset before autocross.
9. Add high steering angle and drift metrics only after tyre and steering systems are credible.

## Non-negotiable research rules

- No made-up torque curves, tyre coefficients, inertia values, spring rates, gear ratios or aero maps.
- Do not mix road car and race car specifications.
- Record year, variant, source URL, retrieval date and confidence for every parameter.
- Keep BOP separate from the vehicle's intrinsic physics.
- A vehicle is not complete until it has a reproducible test suite and evidence.
