# Tyre calibration report (WP-1, P2 Part 6)

> **Who:** `tyre-engineer` with `technical-researcher` (side session of the director). **Date:** 2026-12-21.
> **Scope:** research and test design only. No change to `sim/`, `config/`, the parameter DB or `RESEARCH_REGISTER.md`. New: this file, `tools/tyre_fit/` (Python), `docs/phase2/Tyre_Validation_Graphs/` (graphs of the *current* model).
> **Binding:** P2 Part 6 (`docs/PHASE_2_BRIEF.md`), PROJECT_BIBLE §3.2 / §5.2, ADR-018 tags, ADR-019 (DB/register edits by `technical-researcher` with director approval only). Register ids below start at **RR-180** and are proposals.
> **Companion:** audit §2.1 and §3.3 WP-1 (`Phase_2_Engineering_Audit.md`), `docs/research/tyres.md` (model MX5-T1), `docs/research/garage_tyres_and_mods.md` (class ratios).

## Phase B status (2026-12-24, implementation under ADR-037; commits 776d9b1, afbfa3a, 7d9460b, ec49beb)

| Item | Result |
|---|---|
| F1 / P-1 | reference load 2750 N on every tyre; behaviour-neutral, T-TC-01 to 1e-12 (6 cross-referenced tyres ≤ 2.9e-3, logged) |
| Tests | T-TC-01..15 in `tests/Mx5.Sim.Tests/TyreCalibrationTests.cs`; skidpad and stop drivers in `sim/Headless/TyreManoeuvres.cs`; T-TC-14 sweep `ttc14_sweep.csv` |
| Report §6 criteria corrected | T-TC-03: r_x is the MF asymptote; the locked force is 0.82–0.83·μ_x·F_z, not r_x·μ_x·F_z. T-TC-10: the q′ update lags 1.3 points at 40 m/s (first-order in dt) |
| Road fit (P-3/P-4) | **μ_y0 1.1013** (band 1.058–1.196 over p_μy), **μ_x0 1.1960** (band 1.159–1.337 over p_μx and ABS target 0.6–1.0), at p ≈ −0.098; ESTIMATED; residuals −0.0001 g / +0.003 m; nearly decoupled (`road_fit.csv`) |
| Skidpad method | must be quasi-steady: a 0.15 m/s² ramp reads 0.018 g low; the fit uses 0.025 m/s² |
| Cup (P-5) | μ_y0 1.2510, μ_x0 1.3586 = road × 1.13595 (M-03 = 1.0 ASSUMED); p equal to road (P-6 not met). **ESTIMATED low, not calibrated** |
| Garage (P-7) | R-compound and 200TW reference the road root; T-TC-15 ordering Cup > R > 200TW > OE > winter holds on both bases; KL-041 resolved by evidence |
| Open | R-047-1 feather-launch guard fails at the fitted μ_x (non-monotonic in μ_x); FFB peak rim torque 24.5 N·m (Cup) > 20 N·m full scale; M-03, k_z, c_t, wheel mass still unsourced |

Graphs 01–10 were regenerated from the calibrated DBs. Graph 09 now shows one chain; graph 10 shows the fitted values against the quasi-static bounds.

---

## 0. Bottom line

1. **The Cup tyre is a Michelin 20/61-17, dry compound H (MSPN 58304), not a 215/40 R17.** The 2024 Flis TSB (RR-003, re-read in full today), the Michelin price/limit sheets and the sidewall photo all give 20/61-17. The official series page (RR-010, re-read today) still prints "Michelin 215/40R17 Race Spec Tires". The 215/40 R17 matches the size of the BFGoodrich g-Force R1-S that the series used before Michelin. It is a marketing size carried over, not the size of the fitted tyre. The project's DB is right. The research pack (`Vehicles/MX-5_Cup_ND.md`) should be corrected.
2. **Neither tyre has any force data.** Michelin publishes only limits for the Cup tyre (load, speed, rim, minimum pressures, camber/stint table). For the road tyre we have only its identity (excerpt) and vehicle-level magazine figures. Every MX5-T1 force target in both DBs is an ASSUMED placeholder, and the two DBs hold **the same values**.
3. **Grip inversion confirmed, with one correction to the audit's wording.** The tyre model gives both tyres the same grip (within 0.14 % at equal load). The visible inversion (KL-041) comes from the garage. Track tyres on the road base take **the Cup DB's μ** (`reference_base: cup_2026`, `GarageService.cs:604-612`) × class ratios (0.92 to 0.96). The OE road tyre keeps the road DB's own μ = 1.0. Two placeholders that were never put on one scale are being compared. Nothing in the force model explains the inversion physically.
4. **Principled fix (§4):** (F1) make the reference load F_z0 a property of the tyre, with one common value for all tyres; this changes no behaviour. (F2) Give every tyre on both bases an absolute μ from **one evidence chain with one root**: the OE road tyre, which has vehicle-level data (0.95 g, 112 ft). (F3) Let shape parameters differ only where evidence says they do (racing vs road tyre: peak slip, load sensitivity). (F4) Add an ordering regression test. No tyre gets a scale factor to restore the order. The order follows from the chain.
5. **What vehicle-level evidence can do (§5, graph 10).** The road car's 0.95 g needs μ_y0 ≥ 0.95 to 1.12, depending on load sensitivity and LLTD. Its 112 ft stop is a mean of **1.075 g**, which needs μ_x0 ≥ 1.08 to 1.34, depending on load sensitivity and ABS efficiency. The current μ_x0 = 1.0 is therefore **too low for the road tyre** under any assumption. A vehicle number constrains a *curve* in (μ0, p), never a point. RT-4 (45.37 m) measures **locked-wheel sliding friction** (r_x·μ_x = 0.8 → 45.9 m by hand), not peak μ_x. It cannot be used to fit μ_x until ABS exists (P2 Part 7).
6. **No Cup-car vehicle-level number was found** (no skidpad, braking g or logged data in public). The only usable Cup evidence is ordering: the qualifying record at the repaved Laguna Seca is 1:36.392 (Michelin, May 2024). A secondary source gives 1:48.47 for a 2019 road Club (MotorTrend, not verified). Plus the class chain. The Cup absolute μ therefore stays ESTIMATED-low until one of: Cup data logs, the missing S001 ↔ extreme-summer link, or Michelin/Calspan data.
7. **TTC data** (Calspan/Milliken) is the only realistic source of measured racing-tyre trends for camber, pressure, temperature, load and combined slip. It is limited to FSAE-size tyres. Access is by school membership (US$500). It allows no commercial use, no redistribution and no posting online, and requires credit. It could be used locally for *trend shapes* only, if the owner's school is a member, and only after the agreement PDF is read.

---

## 1. The tyres

### 1.1 Cup car (2025 MY ND2, 2026 IMSA season): dry tyre

| Item | Value | Tag | Source |
|---|---|---|---|
| Maker / product (TSB title) | Michelin **Pilot Sport Competition**, required from the 2024 season | VERIFIED | RR-003 p.1 (re-read 2026-12-21) |
| Size | **20/61-17** (TSB text, price table, sidewall photo) | VERIFIED | RR-003 pp.1–2; RR-004 |
| Dry compound / part | **H ("Hard")**, MSPN **58304**, same tyre on all four corners | VERIFIED | RR-003 p.2 |
| Wet | 20/61-17 **P2H**, MSPN 18613; on Michelin's sheet "Pilot Sport GT P2H", min cold 1.6 bar, min hot 2.2 bar | VERIFIED | RR-003 pp.2, 6 (new detail) |
| Name on Michelin's limit sheets | "Pilot Sport Cup^T **M1**" (2023 sheets inside the TSB); "Pilot Sport Cup^T **H1**" (2024 sheet, RR-004). The sidewall photo reads "PILOT SPORT CUP". | VERIFIED (naming three-way, open) | RR-003 pp.3–5; RR-004 |
| Made in | dry: USA; wet: France | VERIFIED | RR-003 p.2 |
| Max load (static + dynamic) | 390 daN = 3900 N | VERIFIED | RR-004, RR-003 |
| Max speed | 240 km/h | VERIFIED | RR-004 |
| Rim | 7.5J17 (Rays forged 17 × 7-1/2) | VERIFIED | RR-004, RR-011 |
| Min cold pressure (dry) | 1.5 bar | VERIFIED | RR-004 |
| Min hot pressure (dry) | Tracks without banking: **2.0 bar** for 1 stint (190 km) at any camber up to −2.8° F / −3.8° R; **0 stints** at 1.9 bar or beyond −2.8° F / −3.8° R. Daytona: 2.1 bar up to −2.5° F / −3.5° R, 2.2 bar up to −2.8° F / −3.8° R. Wet P2H: 2.2 bar. | VERIFIED | RR-003 pp.3–5 / RR-004 |
| Scrutineering pressure | 30.0 ± 0.5 psi (inspection value, not a running pressure) | VERIFIED | RR-001 Art. 3.4.8 |
| Builder's baseline alignment | camber −2.8° F / −3.0° R | VERIFIED (setup advice) | RR-116 p.25 |
| Construction | Not published. Treadless slick in the TSB photo (photo only). Radial vs bias not stated. | ASSUMED (slick) / UNKNOWN (carcass) | RR-003 p.1 photo; RR-116 p.35 |
| Mass, k_z, loaded/effective radius, F&M curves, thermal window | not published | UNKNOWN | — |
| "215/40 R17" | Official series page, re-read 2026-12-21: "Michelin 215/40R17 Race Spec Tires" (page © 2026). A search excerpt of Mazda Motorsports' BFGoodrich g-Force R1-S page gives 215/40ZR17, 218 mm section, 610 mm OD, for the pre-2024 BFG tyre (page timed out, **not read**). | **Rejected as spec value**: legacy/marketing size. Size arithmetic: 215/40 R17 → 604 mm OD; 20/61 → ~610 mm. Within 1 %, so R₀ is unaffected at the DB's precision. | RR-010; RR-190 (proposed) |

**Pressure and camber guidance (what Michelin actually says).** Michelin publishes **minimum** hot pressures as a function of camber, for a 190 km stint: 2.0 bar on unbanked tracks; at Daytona more negative camber needs more pressure (2.1 → 2.2 bar). Beyond −2.8° front / −3.8° rear no pressure is allowed (RR-004). This is a structural-durability limit (shoulder load), not a grip recommendation. No optimum pressure, temperature window or grip-vs-camber data is published. The research pack's "Michelin 215/40 R17" (`research/vehicle_research_pack/Vehicles/MX-5_Cup_ND.md` l.30) should be corrected to 20/61-17 with RR-003.

### 1.2 Road ND2 (validation base, 2019 Club 6MT)

| Item | Value | Tag | Source |
|---|---|---|---|
| Size | 205/45 R17 84W | PUBLISHED-INCOMPLETE | RR-068, RR-132 (excerpt) |
| OE model | Bridgestone Potenza S001 (ND Club/GT OE per retailer note). **ND2 Club fitment not confirmed.** The tyre on MotorTrend's RR-059 test car is not named. | PUBLISHED-INCOMPLETE / UNKNOWN for the test car | RR-132 (excerpt) |
| Michelin US fitment search, 2025 MX-5 RF Club | lists replacement options (PS4 AS, PS5, Primacy 3) at 205/45 R17 **88** (XL), not the OE tyre | read 2026-12-21; negative finding for OE identity | RR-191 (proposed) |
| Construction | steel-belted radial, max-performance summer (class) | ASSUMED from class | — |
| Load index / max load | 84 → 500 kg = 4903 N | ESTIMATED | RR-132 |
| Door-placard pressure | not read | UNKNOWN | — |
| Vehicle-level data | 0.95 g average lateral; 60–0 mph in 112 ft; figure-8 25.2 s @ 0.73 g | PUBLISHED-INCOMPLETE (magazine, repost) | RR-059 |

---

## 2. Evidence by property (P2 §6.1)

"Can constrain" means what the evidence could fix in MX5-T1. "Missing" is the measurement that would close it.

| Property | Published / experimental evidence found | Access | Can constrain | Missing measurement |
|---|---|---|---|---|
| **Dimensions** | 20/61-17 on 7.5J17 (RR-003/004); road 205/45 R17 (RR-068) | public | R₀ (±1 %), width (Cup: nominal 20 cm reading ASSUMED) | Michelin section/tread width, loaded radius vs load (k_z) |
| **Construction / compound** | Cup: H compound, slick in photo; naming conflict. Road: summer radial class | public | nothing numeric | Michelin construction note (on request) |
| **Load sensitivity** | (a) Milliken & Milliken fig. 2.9, racing tyre: peak F_y/F_z 1.10 / 1.08 / 0.97 at 900 / 1350 / 1800 lbf, read via Wikipedia (RR-183, tertiary; book RR-028 not read) → p_μy ≈ −0.18 about 1350 lbf. (b) Michelin "Grip" booklet (RR-180): lateral grip coefficient falls with load (loss of lateral rigidity in the patch), while longitudinal μ "depends very little" on load (pp. 38 and 50 of the booklet), so **p_μx should be smaller in magnitude than p_μy**. (c) TTC data, FSAE tyres (RR-021). | (a) book, (b) public PDF © Michelin, (c) restricted | sign and rough size of p_μy for a racing tyre; p_μx < p_μy in magnitude (qualitative) | F_y,peak and F_x,peak at ≥ 3 loads for the actual tyre |
| **Slip-angle behaviour** | Michelin booklet: Y_max at 4–7° for car tyres (p.50); production tyres 6–10° (Milliken p.27 via RR-183); racing tyre fig. 2.9: 5.6–6.7° at 0.9–1.8 klbf; F1 ~3° (Wright, via RR-183). Michelin: a laterally stiff tyre reaches Y_max sooner (p.53). | as above | α_m range by class: racing < road | F_y(α) at several loads (gives K_y, α_m, r_y) |
| **Longitudinal grip** | Michelin booklet: car tyres μ_max at 5–15 % slip (p.39), **racing tyres at 2–3 %** (thin, almost patternless tread, p.44). Peak slip falls with speed (p.39). Road car 60–0 (RR-059). Tire Rack class braking ratios (RR-110). | public / magazine | κ_m range by class; μ_x0 lower bound (road, §5) | F_x(κ) at several loads and speeds |
| **Combined slip** | Michelin booklet p.56: longitudinal slip cuts lateral force more than slip angle cuts longitudinal force; at 10–20 % slip (ABS) lateral keeps "about 50 %". Friction "circle" approximately (p.55). No numeric curves. | public | qualitative check only. The current model at α = 5°: κ 0.10 / 0.15 / 0.20 keep 65 / 48 / 37 % of F_y (`tools/tyre_fit`), consistent with "about 50 %". The model is symmetric in normalised slip, so the asymmetry is **not** represented. | combined F_x–F_y data (TTC has it for FSAE tyres) |
| **Camber** | Michelin camber/stint/pressure table (RR-004): camber matters for durability, and the limits are −2.8° / −3.8°. Builder baseline −2.8° / −3.0° (RR-116). No grip-vs-camber data. | public | the operating camber range; nothing on F_y(γ) | camber thrust and μ_y(γ) data (TTC trend shapes only) |
| **Pressure** | Michelin minimum hot pressures (RR-004); Michelin booklet: peak slip angle depends on inflation pressure (p.50); under-inflated rear tyres → oversteer (p.75). TTC sweeps pressure. | public / restricted | the legal operating band 2.0–2.5 bar hot; direction of effects only | K_y, μ, k_z vs pressure for the actual tyre |
| **Temperature** | Michelin booklet: grip comes from hysteresis peaking near the glass transition; 10× stress frequency ≈ 7–8 °C colder; grip falls as the tread overheats at high slip (pp. 13–19, 43, 53). TTC records three tread-surface temperatures. Hoosier wording on R7/A7 (garage_tyres_and_mods.md §1.1, excerpt) is vendor-only. | public / restricted | the **mechanism** (a T–frequency shift model), not a window or a magnitude | μ vs tread temperature for the H compound; warm-up and cool-down rates |
| **Transient** | Relaxation length rule of thumb σ ≈ wheel radius, range 0.12–0.45 m (RR-022, tertiary); Pacejka (RR-027, not read) | public | σ range only | σ vs load for the actual tyre (TTC dynamic tests are FSAE-size) |
| **Vertical stiffness k_z** | none for either tyre; TTC measures spring rates (FSAE sizes) | — | nothing | k_z, loaded radius vs load (blocks unsprung DOF, Phase 3) |
| **Rolling resistance** | Michelin booklet: car tyre ≈ 0.01 (p.43); RR-100 range 0.0062–0.015 | public | f_r range (current 0.012 consistent) | — |

### 2.1 Data access, by source

| Source | What it has | Terms | Use here |
|---|---|---|---|
| **Michelin Motorsport / Flis Performance** (tyre contact named in RR-003 p.7) | the real F&M and thermal data, if released | proprietary; on request | Ask (director decision D-3). Only route to VERIFIED tyre data. |
| **Calspan TIRF, paid commercial test** | flat-belt F&M of the actual 20/61-17 | commercial contract, cost UNKNOWN | Option for the owner (D-3). Would give everything in §2 for one tyre set. |
| **FSAE TTC** (RR-021, pages re-read 2026-12-21) | Rounds 1–9 (2005–2022): Hoosier, Goodyear, Continental, Michelin (rounds 3–4), Avon, Dunlop, MRF. Channels: slip angle, inclination, slip ratio, load, F_x, F_y, M_z, M_x, loaded/effective radius, pressure, 3 tread temps, ambient/road temp, spring rates. Belt 120 grit, ~25 mph. Milliken says 9 rounds; Calspan's page says 8. | US$500 per school; individuals only at the directors' discretion. **No commercial use; no donating, selling or posting online; publications credit Calspan and the FSAE TTC.** Agreement PDF fetched, text **not** extracted, so it is still to be read. | Trend shapes only (wrong size, rim, compound), local copy, never in the repo. Values derived from it are tagged "ESTIMATED (TTC proxy)", and their redistribution status needs the agreement read first. |
| **SAE papers** on race-tyre load sensitivity: Trevorrow et al. 2004-01-3527 (track-surface effects; RR-185); Shi & Hall 2006-01-1630 (contact heat as the cause; RR-186) | method / mechanism | paywalled; abstracts only seen | Not read; no values taken. |
| **Michelin "Grip" booklet** (Société de Technologie Michelin, 2001; RR-180) | qualitative mechanisms, class ranges for κ_m and α_m | © Michelin; read from a university-hosted copy | Ranges and directions only, with page cited; no reproduction. |
| **Magazine and tyre tests** (RR-059, RR-110…115) | vehicle-level g, stopping distance, lap times | public | §5: bounds and class ratios |
| **Series timing** (IMSA/Al Kamel PDFs, e.g. 2025 MX-5 Cup qualifying time cards; RR-188, not read) | lap times, conditions | public | lap-time cross-checks once a lap model exists |

---

## 3. Parameter uncertainty register

Current values are as in both DBs today (identical unless shown). "Plausible range" is the band the evidence supports. Where the band is a judgement on qualitative evidence it says so. **"Rank"** is the *expected* effect on handling, to be confirmed by the sensitivity sweep T-TC-14 (§6). It is not yet measured.

### 3.1 Cup tyre (Michelin 20/61-17 H)

| Parameter (DB key) | Current | Tag | Plausible range | Evidence | Rank |
|---|---|---|---|---|---|
| μ_y0 (`mu_y_peak_nominal`) | 1.0 | ASSUMED | **1.0–1.4** (derived): lower end from ordering (≥ road OE, whose bound is ≥ 0.95–1.12, §5); upper end from R-compound 1.09 g vehicle-level (RR-110) ÷ slick/R-comp ratio 0.83 (lowest of RR-111/112 range) plus a few % vehicle→tyre correction | RR-110–112, §5 | 1 (sets every limit) |
| μ_x0 (`mu_x_peak_nominal`) | 1.0 | ASSUMED | ≥ μ_y0 likely (road tyre needs μ_x0 > μ_y0, §5); same derived band, upper end open | RR-059 by analogy, §5 | 2 (braking, traction) |
| p_μy (`mu_load_sensitivity_y`) | −0.1 | ASSUMED | **−0.10 to −0.25**; racing-tyre example −0.18 | RR-183 → RR-028 fig. 2.9 (to verify in the book); RR-180 p.50 | 3 (balance via LLTD; also tied to μ_y0 in any fit) |
| p_μx (`mu_load_sensitivity_x`) | −0.1 | ASSUMED | **0 to −0.15** (judgement: Michelin says μ "depends very little" on load) | RR-180 pp.38, 50 | 6 |
| α_m (`slip_angle_at_peak`) | 0.10 rad (5.7°) | ASSUMED | **0.05–0.12 rad** (3–7°): racing tyres peak at a smaller angle than road tyres | RR-180 p.50; RR-183 (fig. 2.9: 5.6–6.7°; F1 ~3°) | 4 (response, steer angle, FFB) |
| κ_m (`slip_ratio_at_peak`) | 0.10 | ASSUMED | **0.03–0.10** (judgement band between Michelin's racing 2–3 % and car 5–15 %; peak slip falls with speed) | RR-180 pp.39, 44 | 5 (braking/traction, ABS target) |
| K_y/F_z0 (`cornering_stiffness_y_normalised`) | 20 /rad | ASSUMED | not independent: tied to μ_y0 and α_m (brush theory, α_sl = atan(3μF_z/K_y)); a stiffer racing tyre → higher K/F_z | RR-180 p.53; tyres.md §4.6 | 4 (with α_m) |
| K_x/F_z (`slip_stiffness_x_normalised`) | 20 | ASSUMED | tied to μ_x0 and κ_m in the same way | as above | 5 |
| p_Ky (`load_at_max_cornering_stiffness_factor`) | 2.0 | ASSUMED | UNKNOWN (MF default form) | — | 8 |
| p_Kx (`slip_stiffness_x_load_factor`) | 0 | ASSUMED | UNKNOWN | — | 10 |
| r_x, r_y (`sliding_ratio_*`) | 0.8 / 0.8 | ASSUMED | 0.6–0.9 (judgement; heating lowers sliding μ, Michelin p.43) | RR-180 | 3 for locked braking/drift; RT-4 is set by r_x·μ_x |
| camber (`camber_stiffness`, `camber_mu_loss`) | 0 / 0 | ASSUMED | **UNKNOWN**; known to matter (Michelin camber table) | RR-004 | 3 (F/R balance at −2.8°/−3.0°) |
| pressure effect | none | — | UNKNOWN; operating band 2.0–2.5 bar hot | RR-004 | 7 now; high for setup work (P2 §5.6) |
| temperature effect | none | — | UNKNOWN; mechanism known (Tg, WLF) | RR-180 | 7 now; high for stints (P2 §5.7) |
| σ_long, σ_lat | 0.30 m | ESTIMATED | 0.12–0.45 m; racing shorter (judgement) | RR-022 | 6 (transient, KL-047 link) |
| F_z0 (`load_nominal`) | 2752 N | ASSUMED | definitional (reference load); see F1 | RR-001 | 0 if re-expressed (F1) |
| load clamp | 5850 N | ASSUMED | numerical (1.5 × rated 3900 N) | RR-004 | 9 (extreme loads only) |
| R₀ / R_e | 0.305 / 0.300 m | ESTIMATED | ±1 % (size arithmetic: 20/61 vs 215/40 R17) | RR-003, RR-010 | 9 |
| width | 0.20 m | ASSUMED | 0.20–0.22 m (215 mm if the legacy size is the same carcass) | RR-003, RR-010 | 10 (trail only) |
| contact_pressure | 206.8 kPa | ASSUMED | it is the inflation pressure; real patch pressure is not equal to it | — | 10 (trail only) |
| k_z | — | UNKNOWN | — | — | blocks Phase 3 unsprung DOF |
| f_r | 0.012 | ESTIMATED | 0.010–0.020 | RR-100, RR-180 p.43 | 11 |

### 3.2 Road tyre (205/45 R17, S001 class)

| Parameter | Current | Tag | Plausible range | Evidence | Rank |
|---|---|---|---|---|---|
| μ_y0 | 1.0 | ASSUMED | **≥ 0.95–1.12** at F_z0 2790 N (lower bound, depends on p_μy and LLTD 0.55–0.65) | RR-059 0.95 g, §5 bound | 1 |
| μ_x0 | 1.0 | ASSUMED | **≥ 1.08–1.34** (depends on p_μx and ABS efficiency η 0.85–1.0); **the current 1.0 is below the bound** | RR-059 112 ft → 1.075 g mean, §5 | 2 |
| p_μy | −0.1 | ASSUMED | −0.05 to −0.20 (judgement; road tyres show load sensitivity too, RR-180) | RR-180 | 3 |
| p_μx | −0.1 | ASSUMED | 0 to −0.15 | RR-180 | 6 |
| α_m | 0.10 rad | ASSUMED | **0.07–0.17 rad** (4–10°) | RR-180 p.50; RR-183 | 4 |
| κ_m | 0.10 | ASSUMED | **0.05–0.15** | RR-180 p.39 | 5 |
| K_y/F_z, K_x/F_z, p_Ky, p_Kx, r | as Cup | ASSUMED | as Cup rows, road class | — | as Cup |
| camber terms | 0 | ASSUMED | UNKNOWN (road alignment much less negative) | — | 5 |
| σ | 0.30 m | ESTIMATED | 0.12–0.45 m | RR-022 | 6 |
| F_z0 | 2790 N | ASSUMED | definitional; F1 | RR-005 | 0 after F1 |
| contact_pressure | 206.8 kPa | ASSUMED | placard UNKNOWN | — | 10 |
| width / R₀ / R_e | 0.205 / 0.308 / 0.303 m | ESTIMATED | ±1 % | RR-068 | 9 |

---

## 4. Grip inversion (P2 §6.2)

### 4.1 The trace, re-done from code and data (2026-12-21)

| P2 §6.2 check | Cup | Road | Finding |
|---|---|---|---|
| Friction coefficient | μ_x0 = μ_y0 = 1.0 ASSUMED | same | identical placeholders |
| Load sensitivity | p = −0.1 / −0.1 | same | identical; the formula `Mx5T1.cs:86-89` gives road +0.14 % at equal load only because F_z0 differs (2790 vs 2752 N). Graph 03 shows the two lines on top of each other. |
| Slip-angle response | K_y/F_z0 20, α_m 0.10, r_y 0.8, p_Ky 2.0 | same | identical; but K_y = 20·F_z0·sin(2·atan(F_z/(2F_z0))) (`Mx5T1.cs:90-91`) also depends on the *car's* F_z0 |
| Longitudinal slip | K_x/F_z 20, κ_m 0.10, r_x 0.8 | same | identical (graph 02) |
| Combined slip | normalised slip vector, same for both | same | identical (graph 04 applies to both) |
| Temperature / pressure | not modelled | not modelled | identical (graphs 05, 06) |
| Dimensions | width 0.200, R₀ 0.305 | 0.205, 0.308 | affect trail and wheel radius only, not grip |
| Normalisation | F_z0 = Cup static corner load | F_z0 = road static corner load | **a car property, not a tyre property** (audit PD-012) |
| Force limits | clamp 5850 N | 7355 N | differ only above 5850 N (graph 03, right) |
| **Garage ratios** | R-comp ×0.96, 200TW ×0.92 (μ_y) / ×0.93 (μ_x), **taken from the Cup DB** | OE road tyre: **no effects**, keeps road DB μ 1.0 | `GarageService.cs:604-612`: for a component with `reference_base`, the scale is applied to the reference base's DB value, not the car's. So on the road base: R-comp 0.96, 200TW 0.92, OE 1.00 (graph 09). |

**Confirmed:** the audit's conclusion holds. One wording correction: the ratios multiply the **Cup** DB's μ (reference base), not the road base's. Numerically this is the same today because both are 1.0. It matters for the fix: once the Cup μ changes, the road-base track tyres move with it, and the OE road tyre does not. **No physical mechanism in the model** makes the road tyre grip more. The inversion is two independent placeholders that were never put on one scale.

### 4.2 Proposed fix (for director decision D-1). No arbitrary scaling.

**F1. Reference load as a tyre property, behaviour-neutral.** Store `load_nominal` as the tyre's reference load F_ref, the same value for every tyre in the project (proposal: 2750 N, ASSUMED: a numerical reference only, chosen near both cars' static corner loads). Re-express μ0 and p exactly so that μ(F_z) is unchanged for each tyre. The model is linear: μ(F) = μ0 + μ0·p·(F − F0)/F0. So μ0′ = μ(F_ref) and p′ = μ0·p·F_ref/(F0·μ0′). Do the same for the K_y reference load (p_Ky·F0). After F1, μ0 values of different tyres are directly comparable, and a tyre behaves the same on any car. Test: T-TC-01 (forces unchanged to 1e-12 for both bases before and after).

**F2. One evidence chain, one root.** Every tyre's absolute peak μ is the root tyre's fitted μ times documented class ratios. The root is the tyre with the best absolute evidence: **the OE road tyre** (vehicle-level 0.95 g and 112 ft, RR-059). The Cup tyre has none.
- Root: road OE μ_y0 fitted at vehicle level (C2, §5.3). μ_x0 is fitted only once a tyre-limited braking test exists (§5.2).
- Chain to the slick: OE → extreme-performance summer **(missing link M-03)** → R-compound (×1/0.917, RR-110 same test) → Cup slick (×1/0.96, range 0.835–1.018, RR-111/112). 200TW hangs off the R-compound (×0.954). The road-base track tyres then reference the same chain, so on the road base they sit **above** the OE tyre by evidence.
- Until M-03 exists: carry the ordering constraint μ_Cup > μ_R > μ_200TW > μ_EPS ≥ μ_OE as an inequality (test T-TC-15). Give the Cup tyre a **provisional** value from the chain with the M-03 factor taken as 1.0 (ASSUMED: an S001-class max-performance summer tyre is not above an extreme-performance summer tyre; RR-110 classes). That gives μ_Cup ≥ μ_OE × 1.14 (chained range 1.03–1.36; M-03 can only raise it under that assumption). Tag ESTIMATED-low. **Never call it calibrated.**
- Alternative root (D-1 option B): Cup data logs (AiM/MoTeC) from a team or Mazda's driver programme. These give the Cup car's own steady a_y and braking g, so the Cup μ is fitted directly and the chain becomes a cross-check.

**F3. Per-tyre shape from evidence, not from a gain.** The two tyres may differ where §2 gives a reason: racing slick vs road radial → smaller α_m and κ_m and a stiffer K/F_z (Michelin booklet pp. 44, 50, 53); p_μy from the racing-tyre example (−0.18, to verify in RR-028) for the Cup tyre; p_μx smaller in magnitude than p_μy for both. Each value comes from its §3 range and is swept (T-TC-14). Anything without evidence stays equal between the two tyres. That is the "comparable modelling assumptions" requirement.

**F4. Same model, same rules.** Same MX5-T1 equations, same clamp rule (1.5 × rated load), same contact-pressure meaning (inflation, trail only), same relaxation rule, same numerical low-speed treatment. The garage keeps scaling only μ and peak slip (garage §1.4). `oe_road_summer.json` gets its ratio explicitly (1.0 vs the root) so that every tyre's μ has one documented path. The `reference_base` mechanism then points to the root/chain, not to an uncalibrated Cup placeholder.

**What the fix does not do:** it does not lower the road tyre or raise the Cup tyre to restore an order; the order is a *test* the evidence must pass. It does not fit to one scenario (P2 §6.3). Both lateral and longitudinal, at several loads, are checked against their own evidence. It does not claim calibration for the Cup tyre.

---

## 5. Fitting approach

### 5.1 What each piece of evidence can and cannot constrain

| Evidence | Constrains | Cannot constrain | Why |
|---|---|---|---|
| Steady skidpad a_y (road 0.95 g) | one curve in (μ_y0, p_μy), given the car's LLTD | μ_y0 and p_μy separately; K_y, α_m, r_y, camber | a single equilibrium at the limit; LLTD (springs/ARBs) and load sensitivity trade off |
| 60–0 distance (road 112 ft) | one curve in (μ_x0, p_μx), given ABS efficiency η | μ_x0 alone (η UNKNOWN); κ_m, K_x; r_x only if wheels lock | ABS hunts around the peak (RR-180 p.57); efficiency unknown |
| RT-4 in the sim (no ABS, locked) | r_x·μ_x (sliding) | peak μ_x | locked wheels: 45.37 m sim vs 45.9 m hand calculation with r_x·μ_x = 0.8 |
| Figure-8 (25.2 s @ 0.73 g) | weak combined/transient check | anything individually | driver, path and transients mixed |
| Lap times (Cup Laguna 1:36.392; road 1:48.47, unverified) | ordering; a lap-model cross-check | any single parameter | driver, track surface (repaved 2024), car differences, elasticity 0.1–0.7 (garage §1.3) |
| Tire Rack same-car class tests (RR-110–113) | class μ **ratios** (±3–15 %) | absolute μ, shapes | vehicle-level ratios ≈ tyre ratios under stated assumptions |
| Michelin booklet / textbooks (RR-180, RR-028, RR-183) | ranges and directions for α_m, κ_m, p, combined asymmetry | values for this tyre | generic classes |
| TTC (if accessible) | normalised shapes, load/camber/pressure/temperature *trends* | absolute values for a 20/61-17 | different size, compound, rim, belt surface |
| Michelin or Calspan data on the actual tyre | everything in §3 | — | the only VERIFIED route |

### 5.2 Vehicle-level bounds now (graph 10, `tools/tyre_fit/vehicle_bounds.py`)

Quasi-static, road DB car (1138 kg, h 0.47 m ASSUMED, 52/48, tracks and wheelbase VERIFIED). Both tyres of an axle at peak together (an upper bound on what the car can reach), so these are **lower bounds** on μ:
- Skidpad 0.95 g: μ_y0 ≥ 0.95 (p = 0) up to 1.07 / 1.10 / 1.12 (p = −0.25) for front LLTD 0.55 / 0.60 / 0.65. At p = −0.1: 0.995–1.013. The current 1.0 sits on the bound only if p ≈ −0.1 and LLTD ≤ 0.60, i.e. with zero margin. A real car below the ideal-peak bound needs more.
- 60–0 in 112 ft = 10.54 m/s² mean (1.075 g; no rollout or reaction correction applied, ASSUMED to be none in MotorTrend's figure): μ_x0 ≥ 1.075 (η = 1, p = 0) up to 1.34 (η = 0.85, p = −0.25). **μ_x0 = 1.0 cannot reproduce 112 ft under any setting.** This is a finding for the braking session (P2 Part 7), not a value: η is UNKNOWN.
- Consequence for the road placeholder: μ_y0 ≈ 1.0 is plausible. μ_x0 = 1.0 is too low. The fitted road tyre will probably have μ_x0 > μ_y0, which is common for road tyres but must come from the fit, not from this note.

### 5.3 Method (stages C0 → C3 of tyres.md §6, made concrete)

1. **F1 re-expression** (no behaviour change). T-TC-01 proves it.
2. **C1, literature ranges** (`fit_targets.py`, planned). Store each §3 range with its RR id. Derive B, C, D, E and check E < 1 and 0 < r < 1 across the whole range box (graphs 01–04 regenerated at min/mid/max). Run the **one-at-a-time sensitivity sweep** T-TC-14 on lap-independent metrics (steady a_y, understeer gradient, 60–0, step-steer yaw-rate rise time). This turns the "Rank" column of §3 from expectation into measurement.
3. **C2, road root** (`fit_vehicle.py`, planned). Headless scenarios (§6.2): constant-radius skidpad (61 m diameter, MotorTrend-type 200 ft; ASSUMED geometry) and, after ABS exists, a 60–0 stop with ABS. Fit μ_y0 with p_μy held at C1 mid-value, then repeat at the C1 ends so the result is a **band**, not a point. Use `scipy.optimize.least_squares` with C1 bounds. A fit that ends on a bound is reported, not accepted. Report parameter correlation (μ0 ↔ p is expected near −1). Record a calibration ADR (ADR-033 item 4). μ_x0 waits for tyre-limited braking (ABS, or a test-only ideal slip controller holding κ_m, which is a *measurement harness*, not car physics).
4. **Chain to the Cup tyre (F2).** Apply class ratios with their ranges; check the ordering test; tag ESTIMATED-low; publish the range alongside the value.
5. **Cross-checks, not fits.** Figure-8 time, the Laguna lap ordering (if a quasi-steady lap model of Laguna is built later), Michelin's qualitative statements (combined ≈ 50 % lateral at ABS slip; racing peak slip below road peak slip). A cross-check failure is reported and investigated; it never adjusts a gain.
6. **C3 when data arrives.** TTC: fit normalised shapes (α_m/α_m,ref, r, p, camber and pressure trends) and transfer **trends only** to the Cup tyre. Michelin/Calspan data: fit MX5-T1 targets directly. If the data supports it, move to full MF 6.1 (tyres.md §4.5 upgrade path).
7. **Guard rails.** One scenario never sets a parameter on its own. Every stage records source, method, residual and range in DECISIONS.md. Temperature and pressure stay out of grip until a staged model (P2 §5.6–5.7) and data exist; graphs 05–06 must keep showing "not modelled" until then.

---

## 6. Tests and graphs (P2 §6.3)

### 6.1 xUnit, tyre function only (new `tests/Mx5.Sim.Tests/TyreCalibrationTests.cs`, owner `testing-engineer`/`csharp-developer`)

Oracle: `tools/tyre_fit/mx5t1.py` (selfcheck passes today) or the closed-form construction. Each test runs for **both** base tyres and every garage tyre. Existing T-TY-01…16 (tyres.md §7) stay. These are additions:

| Id | Test | Inputs | Pass criterion |
|---|---|---|---|
| T-TC-01 | F1 re-expression neutral | each tyre, F_z ∈ {0.25…2.5}×F_ref, κ/α grid | F_x, F_y, M_z equal before/after to 1e-12 rel |
| T-TC-02 | Pure lateral, multiple loads | α ∈ [0, 20°], F_z ∈ {1.5, 2.75, 4.0, 5.5} kN, γ = 0 | peak at α_m(F_z) within 0.5 %, value μ_y(F_z)·F_z within 0.5 %, slope K_y within 0.5 %, odd symmetry 1e-12 |
| T-TC-03 | Pure longitudinal, multiple loads | κ ∈ [−1, 1], same loads | as T-TC-02 with κ_m, μ_x, K_x; F(κ = −1) = −r_x·μ_x·F_z within 1 % |
| T-TC-04 | Load sensitivity | F_z sweep 0.25–2.5 × F_ref | μ(F_z) linear with slope μ0·p/F_ref (1e-9); F_peak monotonic in F_z up to the clamp; clamp flag set above it |
| T-TC-05 | Combined slip envelope | κ × α grid, each load | \|F\| ≤ max(μ_x, μ_y)·F_z (1e-9); pure edges equal T-TC-02/03 |
| T-TC-06 | Combined-slip qualitative check (Michelin RR-180 p.56) | α = 5°, κ = 0.10/0.15/0.20 | report the fraction of F_y kept; today 65/48/37 %. **Report only** (qualitative source), flagged if outside 30–70 % |
| T-TC-07 | Camber | γ ∈ {0, −2.8°, −3.8°} × α sweep | today: identical (c_γ = p_γ = 0) and the test says "camber not modelled". When terms exist: sign and fade per tyres.md §4.5 |
| T-TC-08 | Pressure | p_hot ∈ {2.0, 2.25, 2.5} bar | today: identical force; test documents "no pressure input". When P2 §5.6 lands: monotonic K_y and k_z with pressure, no grip change without a documented law |
| T-TC-09 | Temperature | T_tread ∈ {20…110} °C | today: identical; documents "no temperature input". When P2 §5.7 lands: no step change anywhere (no thresholds) |
| T-TC-10 | Transient | step in q at V_x = 10, 20, 40 m/s, both tyres | 63 % after σ travelled (1 %), independent of V_x; converges at dt/2, dt/4 |
| T-TC-11 | Tyre comparability | Cup vs road at F_ref, same slips | every difference in output traces to a differing DB key (diff of TyreSpec); fails if two tyres with equal keys give different forces, or equal forces with different μ keys |
| T-TC-15 | Grip ordering (regression on the evidence chain, not a tuning target) | peak μ_y, μ_x at F_ref for Cup slick, R-comp, 200TW, OE road on **both** bases | Cup ≥ R ≥ 200TW ≥ OE once F2 lands; **today it fails on the road base** (KL-041) and should be added as an expected failure that is visible in TEST_RESULTS, not skipped |

### 6.2 Vehicle scenarios (`tools/scenarios/`, headless runner)

| Id | Scenario | Measures | Used for |
|---|---|---|---|
| T-TC-12 skid | constant-radius 30.5 m (200 ft dia.) skidpad, slow speed ramp to the limit, both bases | a_y max (steady), understeer gradient, steer and slip angles per axle, inside-wheel load | C2 fit of μ_y0 (road); Cup cross-check |
| T-TC-13 brake | 60–0 with ABS (after P2 Part 7); before ABS: threshold brake by a test-only slip controller at κ_m | mean decel, distance | C2 fit of μ_x0 (road). Keep RT-4 (locked) as a separate test of r_x·μ_x |
| T-TC-14 sweep | each §3 parameter at min/mid/max, one at a time, on T-TC-12/13 + step steer (`step_steer_25ms.json`) | Δa_y, Δdistance, Δyaw-rate rise time, Δundersteer gradient | ranks the uncertainty register (replaces the "expected" rank) |
| T-TC-16 fig-8 | figure-8 path at the limit | time, mean a_y | cross-check vs 25.2 s @ 0.73 g (RR-059); report only |

### 6.3 Graphs (P2 §6.3 list), generated today from the current model

`python -I tools/tyre_fit/plot_current.py` and `vehicle_bounds.py` → `docs/phase2/Tyre_Validation_Graphs/`:

| File | P2 graph | What it shows today |
|---|---|---|
| `01_Fy_vs_slip_angle.png` | lateral force vs slip angle | four loads, Cup vs road side by side: identical |
| `02_Fx_vs_slip_ratio.png` | longitudinal force vs slip ratio | identical; locked-wheel level 0.8·μ·F_z |
| `03_grip_vs_vertical_load.png` | grip vs vertical load | μ and F_peak vs F_z: lines overlap; Cup flattens at its 5850 N clamp |
| `04_combined_slip_envelope.png` | combined-slip force behaviour | Cup at F_z0: constant-α and constant-κ curves inside the μ circle |
| `05_grip_vs_temperature.png` | grip vs temperature | flat: no temperature input |
| `06_grip_vs_pressure.png` | grip vs pressure | flat: no pressure input; Michelin min-hot band shaded |
| `07_camber_sensitivity.png` | (camber) | three camber values, identical curves |
| `08_transient_relaxation.png` | (transient) | first-order lag, σ = 0.30 m for both |
| `09_garage_grip_ladder_today.png` | (inversion) | absolute μ_y0 per garage tyre and base: OE 1.00 above R-comp 0.96 and 200TW 0.92 on the road base |
| `10_vehicle_level_constraints.png` | (fitting) | lower bounds on road μ_y0 and μ_x0 from RR-059 |
| `current_model_values.csv` | — | the plotted numbers |

After each calibration stage the same scripts are rerun with "placeholder vs stage-n" overlays (tyres.md §7 last paragraph).

---

## 7. Proposed register entries and DB changes (not applied; ADR-019)

### 7.1 RESEARCH_REGISTER (new ids from RR-180)

| Id | Source | Type / reliability | Status | Holds | Use |
|---|---|---|---|---|---|
| RR-180 | *Grip* (Michelin tyre booklet), Société de Technologie Michelin, © 2001; copy hosted at docenti.ing.unipi.it/~a005973/Michelin_Tire_Grip.pdf | Manufacturer educational; medium (generic classes) | **Read** 2026-12-21 (text extracted locally; book pp. 19, 28, 35–57, 72–75) | μ_max at 5–15 % slip for car tyres, 2–3 % for racing tyres; Y_max at 4–7° (car); lateral grip load-sensitive, longitudinal hardly; combined asymmetry and ≈ 50 % lateral at ABS slip; Tg / frequency–temperature mechanism; f_r ≈ 0.01 | ranges and directions (§3), T-TC-06 |
| RR-181 | "Jeansonne sets new Whelen Mazda MX-5 Cup qualifying lap record at WeatherTech Raceway Laguna Seca", mx-5cup.com, dateline 2024-05-10 | Primary (series); high for the time | **Read** 2026-12-21 | 1:36.392, repaved circuit, "new-for-2024 Michelin tires"; no temperatures or previous record | Cup ordering / lap cross-check |
| RR-182 | MotorTrend 2019 MX-5 Miata Club, Laguna Seca 1:48.47 (as cited by an s2ki forum post and fastestlaps.com) | Secondary of secondary | **Not read — to verify** (fastestlaps 403; MotorTrend blocks automated access) | road Club Laguna lap | ordering only |
| RR-183 | "Tire load sensitivity", Wikipedia (rev. 1379620743, 2026-10-11), reproducing Milliken & Milliken fig. 2.9 and p.27; Wright, *Formula 1 Technology* | Tertiary | **Read** 2026-12-21 | F_y/F_z 1.10/1.08/0.97 at 900/1350/1800 lbf, α at peak 5.6/6.0/6.7°; production tyres 6–10°; F1 ~3° | p_μy, α_m ranges, until RR-028 fig. 2.9 is read directly |
| RR-184 | Update to **RR-021**: Milliken FSAE TTC page and Calspan TTC page re-read 2026-12-21 | Primary (programme) | Read; agreement PDF fetched, text not extracted | rounds 1–9 (2005–2022) and brands, channel list, US$500/school, restrictions as §2.1; Milliken "9 rounds" vs Calspan "8" | data-access decision D-3 |
| RR-185 | Trevorrow, Kuhnell, Preston, "Track Surface Effects on Race Tyre Performance", SAE 2004-01-3527 | Secondary (paper) | **Not read** (paywall; abstract via search) | race-tyre load sensitivity from track asperities | future C1 support |
| RR-186 | Shi, Hall, "An Investigation of the Cornering Load Sensitivity of the Race Tyre", SAE 2006-01-1630 | Secondary (paper) | **Not read** (paywall) | contact heat as cause of load sensitivity | future |
| RR-187 | Speed.academy "Just How Good Is the MX-5 Cup Car?" and GRM "Mazda MX-5 Cup car track test and review" | Magazine | **Not read** (TLS expired / HTTP 403); search excerpts only: Cup vs road lateral-g traces at Thunderhill, BFG slicks (pre-2024) | wrong tyre era; possible a_y traces | only if readable and the tyre era is stated |
| RR-188 | IMSA / Al Kamel timing PDFs, 2025 Whelen Mazda MX-5 Cup qualifying (e.g. CTMP, VIR) | Primary (timing) | **Not read** | lap times per driver | lap-model cross-check later |
| RR-189 | Update to **RR-003** (re-read in full 2026-12-21): 2023 Michelin sheets name the dry tyre "Pilot Sport Cup^T **M1**"; wet "Pilot Sport GT P2H" min cold 1.6 bar, min hot 2.2 bar; dry made in USA, wet in France; tread photo smooth | Primary | Read | naming three-way (Competition / Cup^T M1 / Cup^T H1) | §1.1 |
| RR-190 | Mazda Motorsports BFGoodrich g-Force R1-S page (215/40ZR17, 218 mm section, 610 mm OD) | Primary (old) | **Not read — excerpt** (connection timeout) | explains the legacy "215/40R17" | §1.1 discrepancy note |
| RR-191 | Michelin US fitment search, 2025 MX-5 Miata RF Club, 205/45 R17 | Maker retail | Read 2026-12-21 | replacement options at 88 XL load index; no OE named | negative finding: OE identity still UNKNOWN for ND2 Club |

Also: update **RR-010** notes ("215/40R17 Race Spec Tires" still on the page, © 2026, rejected as spec; see RR-190). Correct the research pack's Cup tyre line to 20/61-17 (owner's file; for the owner).

### 7.2 Parameter DB (`mx5_cup_2026.json`, `nd2_road_club_6mt.json`); none applied

| # | Change | Values | Tag | Needs |
|---|---|---|---|---|
| P-1 | F1: `tyre.load_nominal` redefined as tyre reference load F_ref = 2750 N (both DBs) with μ0, p, p_Ky re-expressed exactly | computed, behaviour-neutral | ASSUMED (numerical reference) | D-1; T-TC-01 |
| P-2 | Add `range` and `ref` metadata to every MX5-T1 force target per §3 (values unchanged) | §3 ranges | ESTIMATED (ranges) | D-2 |
| P-3 | Road `mu_y_peak_nominal` from the C2 skidpad fit (no value proposed now; bound ≥ 0.95–1.12) | fit | ESTIMATED (calibrated) | T-TC-12 scenario, calibration ADR |
| P-4 | Road `mu_x_peak_nominal` from a tyre-limited braking fit; note now that 1.0 is below the RR-059 bound | fit after P2 Part 7 | ESTIMATED (calibrated) | ABS or slip-controller harness |
| P-5 | Cup `mu_*_peak_nominal` = road root × class chain (F2), with M-03 = 1.0 ASSUMED until found | ≈ 1.14 × road root (range 1.03–1.36) | ESTIMATED (low) | D-1, P-3 |
| P-6 | Cup `mu_load_sensitivity_y` −0.18 (racing-tyre example) | −0.18, range −0.10 to −0.25 | ESTIMATED (low, tertiary until RR-028 read) | read RR-028 fig. 2.9 |
| P-7 | Garage: `oe_road_summer.json` gets an explicit μ ratio 1.0 to the root; `reference_base` for track tyres points to the chain root, not the uncalibrated Cup DB | — | — | software-architect (cross-module), D-1 |

---

## 8. Missing measurements (what would close the gaps)

| Id | Measurement | Closes | Route |
|---|---|---|---|
| M-01 | F&M sweep of the Michelin 20/61-17 H (F_y, F_x, M_z vs α, κ, F_z ×3, γ ×3, p ×3) | all of §3.1 | Michelin/Flis release, or paid Calspan TIRF test |
| M-02 | Cup-car logged data: steady a_y, braking g, speeds, steer (AiM/MoTeC) | Cup μ root (option B), understeer gradient | team or Mazda driver programme |
| M-03 | Same-test link between an S001-class max-performance summer tyre and an extreme-performance summer tyre | F2 chain | Tire Rack / Tyre Reviews archive search |
| M-04 | ND2 Club road test with the tyre named, plus door-placard pressure | road root identity | Mazda owner docs, MotorTrend original |
| M-05 | Thermal: μ vs tread temperature, warm-up/cool-down for the H compound | P2 §5.7 | Michelin, or TTC trend + team tyre temperature logs |
| M-06 | k_z and loaded radius vs load | Phase 3 unsprung DOF | Michelin, TTC trend, or a simple static load test on a real tyre |
| M-07 | Read RR-028 fig. 2.9 and p.27 and RR-027 relaxation chapter directly | p_μy, α_m, σ ranges | library |
