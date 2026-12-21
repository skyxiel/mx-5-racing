# Loose and off-road surfaces — tyre research (gravel, dirt, mud, grass)

Written 2026-12-19 by tyre-engineer / vehicle-dynamics-researcher (sub-session `dirt-physics`, director review pending).
Model spec: PHYSICS_MODEL §4.6. Code: `sim/Surface/`, `config/sim/surfaces.json`.

**Status of the sources.** Every number below is **secondary**: it was read on a page that transcribes or cites the
primary source, not in the primary text itself (Wong, Bosch, ISO 8608, Velenis/Tavernini, NHTSA). The PDFs failed,
were scanned or returned 403 (2026-12-18/19). So no value here is VERIFIED; the best is PUBLISHED-INCOMPLETE. The
proposed register entries (§9) say exactly what must be checked in the primary text.

Keep four things apart (CLAUDE.md):
- **Documented** = §1–4 tables (road-tyre measurements, not the Michelin slick).
- **Theory** = §2 mechanism (ploughing, sinkage).
- **Sim** = §6 (factors on MX5-T1) and the test results in TEST_RESULTS.
- **Unverified** = §7.

---

## 1. Friction levels (peak μ_p and locked-wheel μ_s)

Road-tyre averages, Wong, *Theory of Ground Vehicles* (2nd ed. 1993, p. 26; the table is often cited as Table 1.3 — table number not confirmed), as transcribed by hpwizard.com (RR-140).

| Surface | μ_p | μ_s | μ_s/μ_p | Ratio to dry asphalt μ_p (0.85) |
|---|---|---|---|---|
| Asphalt and concrete, dry | 0.80–0.90 | 0.75 | 0.88 | 1 |
| Asphalt, wet | 0.50–0.70 | 0.45–0.60 | — | — |
| Concrete, wet | 0.80 | 0.70 | — | — |
| Gravel | 0.60 | 0.55 | 0.92 | 0.706 (0.67–0.75) |
| Earth road, dry | 0.68 | 0.65 | 0.96 | 0.80 (0.76–0.85) |
| Earth road, wet (mud) | 0.55 | 0.40–0.50 | 0.82 (0.73–0.91) | 0.647 (0.61–0.69) |
| Snow, hard-packed | 0.20 | 0.15 | — | — |
| Ice | 0.10 | 0.07 | — | — |

- **Grass is not in Wong's table** and no primary grass value was found. The closest lead is Cenek et al., "Frictional characteristics of roadside grass types" (NZ locked-wheel and tyre-drag tests). Its PDF is image-only. A search snippet (source unknown) gave "wet, grassy field 0.20" against "dry asphaltic concrete 0.65" in the same table, a ratio of 0.31. The same snippet says white clover gives about 60 % of rye-grass braking friction when dry (RR-145, not verified).
- **These are road tyres on public-road surfaces.** Using them as *ratios* on the Cup slick is an assumption: a slick has no tread to key into loose material, so it is probably *worse* off-road than these ratios say (§7).

## 2. Curve shape: why loose surfaces don't fall off past the peak

**Mechanism (theory).** On a hard surface the friction force peaks at a small slip (about 10–15 % or a few degrees) and then falls as the patch slides. On loose material the sliding tyre pushes a wedge of gravel or soil ahead of it ("bulldozing", Wong ch. 2 terramechanics, not read here). That wedge adds resistance that grows with slip, so the force curve flattens or keeps rising up to a locked wheel. The material also shears inside itself before the tyre slides, which spreads the build-up of force over a much larger slip. So the slip at the peak moves out and the initial slope (cornering and slip stiffness) falls.

**Evidence (documented):**

| Item | Result | Source / status |
|---|---|---|
| ABS on loose gravel | ABS-on stops were on average **27.2 % longer** than ABS-off on #617 crushed limestone about 2 in deep. On paved surfaces ABS was shorter. | Forkenbrock, Flick, Garrott, SAE 1999-01-1287 (NHTSA), RR-142. Secondary (snippets; PDF 403). ABS-off used the driver's own pedal technique. |
| ABS on gravel and snow | "may be inefficient … where locked wheels can produce much higher deceleration" | NHTSA ESV16 98-S2-W-36, RR-142. Secondary. |
| ABS vs locked on gravel | ABS always less effective than locked-wheel skidding on gravel | SAE 2010-01-0066, RR-142. Secondary (abstract snippet). |
| Bosch μ–slip figure (loose gravel rising to 100 % slip) | Widely reproduced, but no values could be read | Bosch Automotive Handbook, not found as text |
| Magic Formula fits, gravel vs asphalt | Gravel B = 1.5289, C = 1.0901, D = 0.6, E = −0.95084. Asphalt B = 6.8488, C = 1.4601, D = 1.0, E = −3.6121 | Attributed to Tavernini et al. 2013, read via a summary of an ICINCO 2017 paper, RR-143. Secondary; their origin (measured or chosen) is unverified. |

**What the fits imply** (hand derivation from the fits above, ESTIMATED):

| Quantity | Asphalt fit | Gravel fit | Gravel / asphalt |
|---|---|---|---|
| Initial slope B·C·D (per unit load) | 10.0 | 1.00 | **0.10** |
| Sliding ratio r = sin(π/2·(2 − C)) | 0.75 | **0.99** | — |
| Slip at the peak (solve φ = tan(π/2C)) | 0.149 | ≈ 3.0 | ≈ 20 |
| F at κ = 1 / D | 0.73 | 0.94 | — |

- The fits agree with the qualitative evidence: on gravel the curve is flat (r ≈ 0.99), and it is still rising when the wheel locks.
- The gravel fit's locked-wheel value, 0.6 × 0.94 = 0.56, matches Wong's μ_s of 0.55.
- **The softness (slope 0.10× asphalt) is the least certain part.** It makes the car need large slip angles on gravel. That matches how rally cars are driven, but no measured cornering stiffness on gravel was found.

## 3. Rolling resistance and sinkage

Coefficient f_r for car tyres (RR-141). The Bosch values are from the Bosch Automotive Handbook (4th ed. 1996, p. 330) and the Wong values from Wong (1993, p. 17), both as transcribed by hpwizard.com, so secondary:

| Surface | f_r | Source | Δf_r over Bosch asphalt (0.013) |
|---|---|---|---|
| Concrete / asphalt | 0.013 | Bosch | 0 |
| Large or small sett | 0.015 | Bosch | — |
| Rolled gravel | 0.02 | Bosch | **0.007** |
| Tar macadam | 0.025 | Bosch | — |
| Unpaved road | 0.05 | Bosch | **0.037** |
| Field | 0.10–0.35 | Bosch | **0.087–0.337** |
| Concrete | 0.015 | Wong | — |
| Medium-hard soil | 0.08 | Wong | **0.067** (vs 0.013) |
| Sand | 0.30 | Wong | — |

- **Why it rises (theory, not read in Wong):** on deformable ground the tyre sinks, compacts the soil ahead of it and pushes it aside, so it is always climbing out of its own rut. That compaction and bulldozing work shows up as extra rolling resistance.
- **Sinkage itself** (the car riding lower, ruts) is not modelled. Its energy cost is carried by Δf_r. Sinkage depth needs soil parameters (Bekker k_c, k_φ, n), and none exist for this map.
- **Our tyre's own f_r** is 0.012 (RR-100/029). It is added to, never replaced: f_r,total = f_r,tyre + Δf_r,surface. So the difference between two surfaces comes from one source.

## 4. Roughness

- **ISO 8608** classifies road profiles by their displacement PSD G_d(n) = G_d(n₀)·(n/n₀)^−w, with n₀ = 0.1 cycle/m and w = 2.
- **Class values:** only class A's upper bound, 32 × 10⁻⁶ m³, was seen in a source (secondary). The other bounds follow the standard's ×4 per class, and are recall that must be checked (RR-144):

| Class | Upper bound G_d(n₀) [10⁻⁶ m³] | Geometric mean |
|---|---|---|
| A | 32 | 16 |
| B | 128 | 64 |
| C | 512 | 256 |
| D | 2048 | 1024 |
| E | 8192 | 4096 |

- **RMS height** over a wavelength band [λ₁, λ₂]: σ² = G_d(n₀)·n₀²·(λ₂ − λ₁) [m²]. This is the integral of the n⁻² PSD between n = 1/λ₂ and n = 1/λ₁. For 1–10 m: class B 2.4 mm, **C 4.8 mm**, **D 9.6 mm** (geometric means).
- **No source maps surface types to classes** (one snippet: paved roads are rarely worse than D). The choices are ASSUMED: gravel and dirt trails class C; mud and grass class D; asphalt and concrete 0, because the track geometry already carries their height.
- **Wavelength band.** Waves shorter than about 1 m are filtered by the tyre's contact patch and carcass (enveloping). The sim uses point contact (KL-019), which would pass them straight to the suspension, so the band starts at 1 m. Waves longer than 10 m belong to the terrain heightfield.

## 5. Relaxation length and carcass stiffness on loose surfaces

**Not found.** The only related lead is that cornering stiffness measured on real asphalt is lower than on a flat-track machine (TRID 2706327). In theory, a compliant ground in series with the carcass lowers the effective stiffness. Whether it lengthens the relaxation length depends on the ratio of the stiffness to the lateral carcass stiffness, and neither is known. **The sim keeps σ unchanged on every surface** (ASSUMED, KL-033).

## 6. Recommended model: the smallest the data supports

- **The approach.** One set of factors per surface, applied to the existing MX5-T1 tyre. The tyre's own physics (load sensitivity, combined slip, relaxation, Mz trail) stays as it is. The full spec is in PHYSICS_MODEL §4.6.
- **Data limits.**
  - μ_p, μ_s and Δf_r have published (secondary) values.
  - Curve shape for gravel: one fitted pair of curves plus qualitative test evidence.
  - Stiffness and peak-slip factors for dirt, mud and grass: no data at all.
  - Grass friction: no data.
- **No surface-specific Magic Formula fit.** That would need force–slip data per surface. Only the gravel fit exists, and it was not for this tyre.

| Factor (on MX5-T1) | asphalt | concrete | gravel | dirt | mud | grass | grass_wet |
|---|---|---|---|---|---|---|---|
| mu_scale | 1 | 1 (P-I) | 0.706 (P-I) | 0.80 (P-I) | 0.647 (P-I) | 0.5 (**ASSUMED**) | 0.31 (**ASSUMED**) |
| sliding ratio r (replaces tyre's 0.80) | tyre | tyre | 0.99 (EST) | 0.956 (P-I) | 0.82 (P-I) | tyre | tyre |
| stiffness_scale | 1 | 1 | 0.10 (EST) | 0.5 (ASSUMED) | 0.3 (ASSUMED) | 0.5 (ASSUMED) | 0.5 (ASSUMED) |
| peak_slip_scale | 1 | 1 | 10 (EST; fit says ~20) | 3 (ASSUMED) | 3 (ASSUMED) | 1 (ASSUMED) | 1 (ASSUMED) |
| Δf_r | 0 | 0 (P-I) | 0.007 (P-I) | 0.037 (P-I) | 0.067 (P-I) | 0.087 (P-I, low end of "field") | 0.087 |
| roughness RMS, 1–10 m | 0 | 0 | 4.8 mm (C) | 4.8 mm (C) | 9.6 mm (D) | 9.6 mm (D) | 9.6 mm (D) |

P-I = PUBLISHED-INCOMPLETE (secondary source); EST = ESTIMATED from the secondary MF fit.

- **Sliding ratio is a replacement, not a scale.** Loose-surface curve shape comes from the ground, not from the tyre, so the factor replaces the tyre's r. The value r = 0.99 (not 1) keeps the MF single-peak condition E < 1 (tyres.md §4.4). The table is checked for E < 1 at every surface, every pairwise blend and every load (`SurfaceTable.ValidateAgainst`). A bad table is rejected, never clamped.
- **Gravel peak slip: 10, not 20.** A factor of 10 puts the peak at κ = 1.0 (locked) with the tyre's κ_m = 0.10. This is the conservative end: "rising up to lock", as the NHTSA tests show. The fit's value of 20 would put the peak past lock.
- **Dirt, mud and grass stiffness and peak slip** are ASSUMED placeholders, set between asphalt and gravel. They are flagged as the first calibration targets.

## 7. Unverified, and what would change the numbers

1. **Slick vs road tyre.** Every ratio comes from road-tyre data. A slick on gravel or grass is very likely worse than a treaded tyre (no tread voids to bite into loose material or clear water). Expect μ_scale lower than the table, especially on grass. UNKNOWN by how much.
2. **Grass friction:** no primary value. Grass grip depends hugely on moisture, species (clover vs rye) and length.
3. **Gravel stiffness 0.10** rests on one secondary fit of unknown origin. This number most affects how the car feels on gravel.
4. **Loose gravel depth.** The data mixes rolled gravel (f_r 0.02) with deep loose gravel (the NHTSA tests used 2 in). Deep gravel traps would need much higher Δf_r and sinkage, which is not modelled.
5. **Primary text.** Wong table numbers, Bosch values and the ISO 8608 classes must be checked against the primary text (RR-140, 141, 144).

## 8. Plain-language summary (for the owner)

- **What changes on dirt.** Off the tarmac the tyre has less grip, and the grip builds up more slowly as the tyre slips. It also doesn't drop away once you're sliding, because the tyre bulldozes loose stones in front of it.
- **In practice:** on gravel you can lock the wheels and still stop about as well as when braking just short of locking. The car needs much bigger slip angles before it grips, and it "floats".
- **Rolling drag.** Grass and mud also drag at the tyres: a car coasting onto grass slows about 0.09 g harder than on tarmac.
- **Bumps.** Off-road surfaces get small bumps (a few millimetres over 1–10 m), so the suspension works.
- **How sure we are.** The grip levels for gravel and dirt come from standard road-friction tables. The "feel" numbers, and all the grass numbers, are educated placeholders until better data is found.

## 9. Proposed register entries (for `technical-researcher`; NOT applied, ADR-019)

| Id | Source | What to verify | Used for |
|---|---|---|---|
| RR-140 | Wong, *Theory of Ground Vehicles*, 2nd ed. 1993, p. 26 ("Average values of coefficient of road adhesion"); seen via https://hpwizard.com/tire-friction-coefficient.html | Table number and values in the book | mu_scale and sliding ratio: concrete, gravel, dirt, mud |
| RR-141 | Bosch Automotive Handbook, 4th ed. 1996, p. 330 (rolling resistance); Wong 1993 p. 17; both via hpwizard.com | Values in primary text | rolling_resistance_extra |
| RR-142 | Forkenbrock, Flick, Garrott, "A Test Track Study of Light Vehicle ABS Performance Over a Broad Range of Surfaces and Maneuvers", SAE 1999-01-1287 (NHTSA, https://www.nhtsa.gov/sites/nhtsa.dot.gov/files/sae1999-01-1287.pdf); NHTSA ESV16 98-S2-W-36; SAE 2010-01-0066 | 27.2 % figure, surface description | gravel peak at lock (qualitative) |
| RR-143 | Tavernini et al. 2013 (MF parameters gravel/asphalt), seen via ICINCO 2017 paper 63930 (https://www.scitepress.org/PublishedPapers/2017/63930/63930.pdf); also Velenis, Tsiotras, Lu, ECC 2007 | Whether the fits are measured; whether D is μ | gravel stiffness_scale, peak_slip_scale, sliding ratio |
| RR-144 | ISO 8608 (1995/2016) road roughness classes; secondary for class A bound | Class bounds A–H, w = 2 | roughness_rms |
| RR-145 | Cenek et al., "Frictional characteristics of roadside grass types" (https://saferroadsconference.com/wp-content/uploads/2016/05/Peter-Cenek-Frictional-Characteristics-Roadside-Grass-Types.pdf; TRID 783691) | Extract grass μ (dry/wet, species) | grass mu_scale (now ASSUMED) |
| RR-146 | (gap) Loose-surface cornering/slip stiffness and peak slip for dirt, mud, grass | Any measured force–slip data; lead: Croft-White, UCT thesis (https://core.ac.uk/download/138158.pdf) | stiffness_scale, peak_slip_scale (ASSUMED) |
| RR-147 | TRID 2706327, "On the relationship between tyre cornering stiffness and road roughness" | — | context for §5 (no number used) |
