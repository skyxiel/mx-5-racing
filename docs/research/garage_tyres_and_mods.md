# Garage: tyres, setup and mods — research for the garage feature

Owner: `technical-researcher` (with tyre, suspension, powertrain, brake-steering and vehicle-dynamics input). Status: **research draft v0.1, 2026-12-18.** Docs only. Nothing in the parameter DB, the register or any config was changed (ADR-019). Proposed register ids RR-110 onward are in §7; they are proposals, not entries.

Status tags follow ADR-018: **VERIFIED · PUBLISHED-INCOMPLETE · ESTIMATED · ASSUMED · UNKNOWN**. "Read" = page or document read in full on the date given. "Excerpt" = search-result text only; nothing rests on an excerpt alone without saying so.

---

## 0. Bottom line

1. **The base Cup tyre is not calibrated.** In the DB (v1.2.0) every MX5-T1 force target (`mu_*_peak_nominal` = 1.0, stiffnesses 20, peak slips 0.10, …) is an ASSUMED dev placeholder (ADR-027). Any tyre defined "relative to the Cup tyre" therefore has an ESTIMATED **ratio** but an ASSUMED **absolute** value, until calibration C1/C2 of the Cup tyre is done. The garage must not hide this.
2. **The best grip evidence found is one same-car, same-tyre-size test series**: Tire Rack 2025 Test 4 on a BMW M2, 275/35 R18 (read 2026-12-18, RR-110…112). It gives measured dry average-cornering g, 60–0 mph stopping distance and lap times for R-compound, 200-treadwear and extreme-performance-summer tyres, plus a Michelin racing slick vs Hoosier R7 lap-time comparison. Together with the Edmunds summer/all-season/winter test (RR-114) this supports **class-level μ ratios** with ±3–5 % (same test) to ±10–15 % (chained or lap-time-derived) uncertainty.
3. **Nothing supports per-tyre cornering stiffness, relaxation length, load sensitivity or temperature windows.** Those stay at the base value (ASSUMED "not scaled") or follow from μ by brush theory (ESTIMATED, theory). Temperature, pressure and wear effects stay deferred, as in tyres.md §8.
4. **Cup-legal adjustments are few and mostly not representable yet.** Front ARB has 3 positions (Soft/Medium/Stiff, delivered Medium), the rear bar can be disconnected, Penske dampers have 12 + 12 low-speed clicks and a 2-position high-speed compression lever, plus ride height, camber, toe, caster and pressures. Springs, gearing, LSD and brake bias are fixed. The sim has **no camber or toe effect, no ride-height/aero model, no per-click damper data and no pressure model**, so only ARB, ballast/fuel mass and (crudely) damping are honest first-scope items.
5. **"Open mode" mods need a road-car base, not the Cup car.** The Cup car already has coilovers, a Brembo kit, a sequential box and a sealed engine. Aftermarket road parts must sit on a road ND2 base (the test-only road overlay proposed as P3 in road_test_reference.md). Almost every aftermarket number found is a vendor claim seen as a search excerpt; the only independent figure is the stock ND2 dyno (≈168 whp, also an excerpt).
6. **Recommended first scope:** 5 tyres (Cup slick base, R-compound, 200TW, OEM road summer on the road base, winter dry-only) and ~10 adjustments (§5). Everything else deferred with a stated reason.

---

## 1. Tyres

### 1.1 What the tyres are (published data)

Geometric unloaded radius from the ISO size designation, R₀ = (rim_in × 0.0254 + 2 × width × aspect)/2. This is ESTIMATED (standard designation arithmetic; real diameters differ by a few mm). Load index → max load from the ISO 4000-1 / ETRTO table (84 = 500 kg, 87 = 545 kg, 91 = 615 kg); listed values are as printed in the retailer listings.

| Tyre (class) | Sizes that fit (ND) | R₀ from size | Construction, UTQG | Mass | Pressure guidance | Status / source |
|---|---|---|---|---|---|---|
| **Michelin Pilot Sport Competition 20/61-17, compound H** (Cup dry, spec) | 20/61-17 on Rays 17×7.5 | 0.305 m (DB, ESTIMATED) | Racing tyre, DOT-free; slick vs patterned not documented. The 2025 Flis User Guide photo (p.35) shows no visible tread on the shoulder (photo only, ASSUMED slick) | UNKNOWN | Min cold 1.5 bar, min hot 2.0 bar (RR-004); scrutineering 30 psi (RR-001) | Product, MSPN 58304: VERIFIED (RR-003, RR-116 p.35) |
| **Michelin 20/61-17 P2H** (Cup wet) | 20/61-17 | as dry | Wet racing tyre | UNKNOWN | UNKNOWN | MSPN 18613 VERIFIED (RR-003, RR-116 p.35). No other data found |
| **Bridgestone Potenza S001** (ND OE road, Club/GT) | 205/45 R17 84W | 0.308 m | Max-performance summer radial; UTQG 280 AA? (listing shows "280 A", temperature grade not seen) | not found | Mazda door placard not read | OE fitment: excerpt only (RR-132); ND2 Club fitment not confirmed (road_test_reference.md) |
| ND base road tyre (Sport) | 195/50 R16 | 0.301 m | not established which brand/model per market | not found | — | UNKNOWN (model) |
| **Bridgestone Potenza RE-71RS** (200TW extreme-performance summer) | 205/45 R17, 215/45 R17, 205/50 R16 etc. (size list not read) | 0.308 / 0.313 m | UTQG 200; radial | not found | Track pressures not read | Grip data READ (RR-110) on 275/35 R18 |
| **Falken Azenis RT660 / RT660+** (200TW) | 205/40 R17 84W XL (no 205/45 R17 found) | 0.298 m | UTQG 200 AA | 20–21 lb (9.1–9.5 kg), sources differ | — | Excerpt (RR-131). In the 2025 Tire Rack/M2 group (Tyre Reviews summary, RR-113) but not in Test 4F |
| **Yokohama Advan A052** (200TW) | not read | — | UTQG 200 | not found | — | Ranked in RR-113 summary; no numbers read |
| **Hoosier R7 / A7** (R-compound DOT, "racetrack & autocross only") | 15-in sizes common (e.g. 225/45 R15); 17-in availability not checked | 0.292 m (225/45 R15) | DOT-R radial, near-slick; R7 for hot/dry, A7 for cool/light cars (vendor wording, excerpt) | not found | Hoosier chart (copy on tirerack.com, excerpt, **not read**): 2200–2600 lb cars 24–26 psi cold / 32–34 psi hot; 0.7 psi per 10 °F — verify before use | Grip data READ (RR-110, RR-111, RR-112) |
| **Yokohama Advan A055**, Toyo Proxes R, Pirelli Trofeo Track (R-compound) | not checked | — | DOT-R | not found | — | Lap times READ (RR-111) |
| **Michelin Pilot Sport Cup 2 (240TW)**, Continental ExtremeContact Force (extreme-performance summer, sub-200TW category per Tire Rack) | not checked for ND | — | road-legal summer | not found | Michelin road Cup 2: 2.3–2.7 bar hot (excerpt, not read) | Grip data READ (RR-110) |
| **Winter** (Michelin Primacy Alpin PA3 used in RR-114) | 195/50 R16 or 205/45 R17 for the ND (model availability not checked) | 0.301 / 0.308 m | studless winter, siped | not found | — | Grip ratios READ (RR-114, on 215/45 R17 Honda Civic Si) |
| All-season (Michelin Pilot HX MXM4 in RR-114) | as above | — | — | — | — | RR-114 |
| Other spec MX-5 control tyres (context) | Nankang NS-2R 215/45 R17 91W XL, "100TW", no separate wet (BRSCC MX-5 SuperCup 2026); SCCA Spec MX-5 moves to Hoosier from 2026 (headline only) | — | — | — | — | RR-120 (read by sub-agent), RR-133 (headline) |

Gaps: no tyre mass for any candidate except the RT660 excerpt; no Michelin Cup-tyre mass, construction or pressure-vs-grip data; no ND-specific tyre comparison was reachable (GRM "Triple Threat" ND pages, possibly paywalled, not read).

### 1.2 Measured grip evidence

**A. Tire Rack 2025 Test 4F, "Extreme Performance Summer & Track" (RR-110, read 2026-12-18).** BMW M2 (2024), all tyres 275/35 R18, same programme (published 2025-09-16). Values copied from the site's result charts.

| Tyre | Category (Tire Rack) | Dry avg cornering (g) | Wet avg cornering (g) | 60–0 mph dry (ft) | 60–0 mph wet (ft) | Test-track dry lap (s) | Road course best / avg (s) |
|---|---|---|---|---|---|---|---|
| Hoosier A7 | Racetrack & Autocross Only | 1.09 | 0.43 | 92.10 | 311.7 | 26.91 | 97.90 / 98.98 |
| Yokohama Advan A055 | Racetrack & Autocross Only | 1.09 | 0.50 | 92.10 | 306.0 | 26.91 | 97.95 / 98.67 |
| Goodyear Eagle F1 Supercar 3R | Streetable Track & Competition | 1.08 | 0.68 | 97.00 | 204.3 | 27.11 | 97.95 / 99.64 |
| Bridgestone Potenza RE-71RS | Extreme Performance Summer (200TW) | 1.04 | 0.75 | 95.47 | 156.9 | 27.17 | 98.35 / 99.14 |
| Hoosier Track Attack Pro | Streetable Track & Competition | 1.04 | 0.63 | 95.80 | 216.2 | 27.26 | 98.88 / 100.40 |
| Goodyear Eagle F1 Supercar 3 | Extreme Performance Summer | 1.04 | 0.78 | 99.00 | 161.1 | 27.43 | 99.39 / 99.92 |
| Michelin Pilot Sport Cup 2 (240) | Extreme Performance Summer | 1.00 | 0.77 | 99.70 | 157.0 | 27.87 | 100.28 / 101.66 |
| Continental ExtremeContact Force | Extreme Performance Summer | 1.00 | 0.73 | 102.80 | 168.0 | 27.72 | 101.05 / 101.76 |

Units as published (g, ft, s). "Average cornering" is Tire Rack's own track measurement, not a constant-radius skidpad; braking is 60–0 mph with the car's ABS.

**B. Tire Rack 2025 Test 4C and 4B, racing slick vs R-compound (RR-111, RR-112, read).** Same M2, same road course, published 2025-09-03; lap times only (no g or braking). Ambient low-to-mid 90s °F; the R7 was the control tyre with more laps on it.

| Tyre | Size | Fastest lap (s) | Average lap (s) |
|---|---|---|---|
| **Michelin Pilot Sport GT S8M (racing slick, non-DOT)** | 27/65-18 | 98.13 | 98.63 |
| Yokohama Advan A055 | 275/35 R18 | 99.03 | 100.13 |
| Hoosier A7 | 275/35 R18 | 99.20 | 100.56 |
| Pirelli P Zero Trofeo Track | 275/35 R18 | 99.55 | 100.70 |
| Hoosier R7 | 275/35 R18 | 99.73 | 101.11 |
| Toyo Proxes R | 275/35 R18 | 101.20 | 101.49 |

Test 4C and Test 4F were on different days: the A7 did 99.20 s in 4C and 97.90 s in 4F. Only within-test comparisons are used.

**C. Tyre Reviews summary of the 2025 Tire Rack 200TW test (RR-113, read).** Same M2, 275/35 R18. RE-71RS, Vitour Tempesta P1, BFG Rival S 1.5, Nankang CR-S, Yokohama A052, Falken RT660+, BFG Rival+: composite dry scores within **97.5–99.9 % of best**. Conclusion for the garage: **within the 200TW class, differences are ≈ 1–3 %**, below the uncertainty of the class ratio. One "200TW" garage tyre is honest; separate brand entries would imply precision we do not have.

**D. Edmunds, "Tire Test: All-Season vs. Snow vs. Summer" (RR-114, read).** 2009 Honda Civic Si, all Michelin 215/45 R17: Pilot Exalto PE2 (summer), Pilot HX MXM4 (all-season), Primacy Alpin PA3 (winter). VBOX data. Article date not shown on the page (the car is a 2009 model; ASSUMED ≈ 2009–2010).

| Surface | Measure | Summer | All-season | Winter |
|---|---|---|---|---|
| Dry | Skidpad (g) | 0.86 | 0.84 | 0.81 |
| Dry | 60–0 mph (ft) | 120 | 131 | 155 |
| Wet (controlled wet VDA) | Skidpad (g) | 0.81 | 0.65 | 0.71 |
| Wet | 60–0 mph (ft) | 157 | 215 | 181 |
| Snow | Skidpad (g) | 0.15 | 0.28 | 0.30 |
| Snow | 40–0 mph (ft) | 351 | 184 | 156 |

**E. Tyre Reviews, "Road vs Trackday Tyres" (RR-115, read).** Toyota MR2, Donington, warm dry day: Kumho V70a semi-slick best 1:22.9 vs Toyo T1R road tyre best 1:25.0 (2.5 % lap time). One car, one driver, one session; used only as a cross-check.

**F. ND road-car vehicle data (already registered).** 2019 ND2 Club, MotorTrend: 0.95 g average lateral, 60–0 mph 112 ft (RR-059, repost; tyre not named in the copy read). C&D-attributed 0.90 g skidpad (RR-069, excerpt).

### 1.3 From the evidence to μ ratios

**Method.** Within one test, on one car and size, take the ratio of the vehicle-level measure as the ratio of tyre peak μ:
- lateral: f_y ≈ a_y,tyre / a_y,ref (steady cornering g);
- longitudinal: f_x ≈ d_ref / d_tyre (stopping distance at the same speed, d ∝ 1/μ_x when tyre-limited);
- lap time (only where no g/braking exists): a fully grip-limited corner gives t ∝ μ^(−1/2); a real lap mixes straights, braking and traction, so the lap-time elasticity e = d ln t / d ln μ is somewhere between 0 and ~0.7. Inside Test 4F the two class steps give e ≈ 0.69 (RE-71RS vs ExtremeContact Force) and e ≈ 0.10 (A7 vs RE-71RS, best laps), so lap times convert to μ only within a wide band.

**Why vehicle ratios ≈ tyre ratios (assumptions, each ASSUMED):** same car, so load transfer and suspension are common to both tyres; tyre load sensitivity is similar between the tyres compared; the M2's 275-wide tyre at ≈ 4 kN corner load behaves in ratio like a 205–225 tyre at ≈ 2.75 kN on the MX-5; ABS efficiency is the same for each tyre. Each assumption adds error; the uncertainty column includes it.

| Step | Evidence | f_y (lateral) | f_x (braking) | Uncertainty | Status |
|---|---|---|---|---|---|
| R-compound / racing slick | 4C/4B lap times: GT S8M 98.13 vs A7 99.20 (best), 98.63 vs 100.56 (avg); e = 0.1–0.69 | **0.96** (range 0.83–0.98) | 0.96 (same) | large: the slick here is S8M, not the Cup H compound; lap-time conversion | ESTIMATED, low |
| 200TW / R-compound | 4F: 1.04/1.09 g; 92.10/95.47 ft | **0.954** | **0.965** | ±3 % (0.01 g resolution, one session) + transfer to MX-5 | ESTIMATED, medium |
| Extreme-perf. summer (Cup 2 240, ECF) / R-compound | 4F: 1.00/1.09 g; 92.10/99.70 (Cup 2), 92.10/102.80 (ECF) | **0.917** | **0.90–0.92** | ±3–4 % | ESTIMATED, medium |
| Max-perf summer road tyre (ND OE S001 class) / extreme-perf. summer | **no same-test link found** | — | — | — | UNKNOWN → anchored separately (below) |
| All-season / summer | RR-114 dry: 0.84/0.86 g; 120/131 ft | 0.977 | 0.916 | ±3 %; different car, old tyres | ESTIMATED, medium-low |
| Winter / summer (dry asphalt) | RR-114 dry: 0.81/0.86 g; 120/155 ft | **0.94** | **0.77** | ±5 %; old test, one tyre | ESTIMATED, medium-low |
| Winter / summer (wet) | RR-114 wet: 0.71/0.81 g; 157/181 ft | 0.88 | 0.87 | needs a wet surface model | stored, not used |
| R-compound / 200TW wet | 4F wet: 0.43–0.50 vs 0.75 g | 0.57–0.67 | ≈ 0.51 (156.9/306–312 ft) | — | stored, not used (no wet track yet) |

Chained relative to the Cup slick (f values multiply; uncertainties add roughly in quadrature, then widened for the slick ≠ Cup-H issue):

| Garage tyre class | f_y vs Cup slick | f_x vs Cup slick | Combined uncertainty |
|---|---|---|---|
| Cup slick 20/61-17 H (base) | 1.00 | 1.00 | — (base itself is ASSUMED dev μ = 1.0) |
| R-compound (Hoosier R7/A7, A055 class) | 0.96 | 0.96 | −13 % / +6 % |
| 200TW (RE-71RS class) | 0.92 | 0.93 | ±10–15 % |
| Extreme-perf. summer (Cup 2 / ECF class) | 0.88 | 0.86–0.88 | ±10–15 % |

**The road OE tyre is anchored differently.** No test links an S001-class road tyre to the Tire Rack classes. But the road car has vehicle-level data (0.95 g, 112 ft from 60 mph; RR-059). So the OE tyre's μ should be set by **vehicle-level calibration on the road base** (calibration stage C2 in tyres.md §6, applied to the road car): run the road-overlay car on a steady-state skidpad and a 60–0 stop, fit μ_y0 and μ_x0 to 0.95 g and 34.1 m, and record the fit as a calibration ADR. This is better evidence than the Cup tyre has. The fitted road μ then also gives an ESTIMATED **check** on the Cup tyre (via S001 → extreme-perf. summer, once that link is found), not a value for it.

The winter and all-season factors multiply the OE summer tyre's calibrated μ (RR-114 compares like-for-like Michelin road tyres), not the Cup slick.

### 1.4 Scaling method on MX5-T1 (what each garage tyre may change)

Each garage tyre file stores **factors and absolute geometry**, never Magic-Formula coefficients. Applied to the base `tyre.*` targets (tyres.md §4.3–4.4), after which MX5-T1 derives B, C, D, E as usual and the loader runs its existing checks (E < 1, 0 < r < 1).

| MX5-T1 target (DB key) | Rule in the garage | Evidence | Tag |
|---|---|---|---|
| `mu_y_peak_nominal` | × f_y (§1.3) | vehicle-level same-test ratios | ESTIMATED (ratio); absolute inherits base ASSUMED |
| `mu_x_peak_nominal` | × f_x | as above | as above |
| `mu_load_sensitivity_x/_y` | unchanged (Δ = 0) | none per tyre | ASSUMED ("not scaled") |
| `cornering_stiffness_y_normalised`, `slip_stiffness_x_normalised` | unchanged (f_K = 1) by default. Winter tyre: qualitative evidence of lower stiffness ("noticeable squirm", RR-114) but no number, so still 1.0 and flagged | none numeric | ASSUMED ("not scaled") |
| `slip_angle_at_peak`, `slip_ratio_at_peak` | × f_μ / f_K. Brush theory: full-sliding slip angle α_sl = atan(3 μ F_N / K_y) (tyres.md §4.6, RR-027), so peak slip scales with μ/K | theory | ESTIMATED (theory) |
| `sliding_ratio_x/_y` | unchanged | none | ASSUMED |
| `relaxation_length_long/_lat` | × f_K (theory: σ ≈ K/c_carcass with carcass stiffness unchanged; f_K = 1 → unchanged) | theory | ESTIMATED (theory) / ASSUMED |
| `camber_*` | unchanged (0 today) | — | — |
| `radius_unloaded`, `radius_effective_rolling`, `width` | from the size designation (§1.1); R_e = R₀ − (R₀ − R_l)/3 per tyres.md §4.9 needs k_z, so keep the base R₀ − R_e offset (0.005 m) | size arithmetic | ESTIMATED |
| `load_max` | from load index | ISO/ETRTO table | VERIFIED once the tyre's printed index is confirmed |
| `contact_pressure` | = the garage cold/hot pressure (still only used for contact-patch length → trail) | — | ASSUMED (model simplification as in base) |
| `wheel_spin_inertia`, `wheel_mass` | recomputed from tyre mass + wheel mass where published, using the same annulus method as RR-099/stage1 §5 | published masses mostly not found | ESTIMATED or ASSUMED per input |
| `rolling_resistance_coeff` | unchanged | — | ASSUMED |
| temperature window, wear, wet μ | **metadata only**, not used by the model (deferred, tyres.md §8) | Hoosier R7 vs A7 wording; wet ratios above | text |

**Uncertainty to report with every tyre:** the f ranges in §1.3. A sensitivity run (T-TY-14 style) at f_min and f_max should accompany any statement about a tyre's lap-time effect.

**What this method cannot do:** give a tyre its own shape (peak sharpness, fall-off), camber response, heat build-up or pressure sensitivity. A track tyre that "falls off after lap 1" (R7 in RR-112) behaves identically to one that does not.

---

## 2. Mods and setup

### 2a. Cup-legal setup adjustments (Cup mode)

Rule basis: homologation v20 §1c lists ride height and rake (spring perches), toe F/R, camber F/R, caster, ARB link positions/lengths and damper compression/rebound as legal adjustments (DB `suspension.legal_adjustments`, VERIFIED, RR-011); anything not listed is banned (ADR-024). Not re-read this session: the IMSA 2026 TR (HTTP 403 to automated fetch) and the homologation PDFs (too large for the fetch tool). New this session: the **2025 Flis ND.2 Cup User Guide** pp. 25–35 (RR-116, read 2026-12-18 from page images), the **Penske Cup damper manual REV1** (RR-098, re-read by a sub-agent) and **Flis CIB 2024-08-01** (RR-117, oval-only).

| Adjustment | Legal range / options | Published baseline | Source | What changes physically | `CarSpec` field | Sim now? |
|---|---|---|---|---|---|---|
| **Front ARB position** | 3 holes: Soft (outermost) / Medium / Stiff (inner-most); both sides together | Delivered at **Medium** | RR-116 §16 p.30: VERIFIED (positions) | Lever arm length → bar rate ∝ 1/L² | `ArbFrontNPerM` (from `arb_front_stiffness`) | **Yes**, but per-hole rates UNKNOWN: hole spacing and arm length are not published (drawing is a sketch). DB 47 000 N·m/rad (ESTIMATED) = Medium |
| **Front / rear ARB disconnect** | either bar may be disconnected | — | TSB 2022-01-13 #D in homologation (DB `arb_rear`, RR-010/RR-002): VERIFIED | roll stiffness of that axle → 0 from the bar | `ArbFrontNPerM` / `ArbRearNPerM` = 0 | **Yes** |
| ARB end-link length (preload) | adjustable | set "neutral" (no preload) after ride height and cross weight | RR-116 p.25 | static diagonal load | — | No (no per-corner preload model); keep neutral |
| **Damper LS compression** | 12 clicks, counted from full hard (clockwise = hard) | −6 clicks | RR-098 p.6 (Penske REV1): VERIFIED | low-speed compression force | `DampingBumpNsPerM` (linear ζ) | **Partly.** Only the −6 "typical" curve is published (TSB 2024-11-25, RR-097). Per-click curves for the Penske unit: UNKNOWN. A click → force law would be ASSUMED |
| **Damper LS rebound** | 12 clicks, same convention | −6 clicks | RR-098: VERIFIED | low-speed rebound force | `DampingReboundNsPerM` | Partly, as above |
| Damper HS compression | 2 positions, Soft / Hard | Soft | RR-098: VERIFIED | high-speed compression (kerbs) | — | **No**: linear damper model has no high-speed branch (stage1 research §4) |
| Damper HS rebound | not adjustable | — | RR-098 | — | — | n/a |
| **Ride height / rake** | min 4.0 in dry, 3.875 in wet, as raced, between axles | recommended **4-3/8 in** at the lowest point (excluding the plastic angles ahead of the front tyres) | RR-001 Art. 3.4.7 (DB, VERIFIED); RR-116 p.25 | CG height (≈ 1:1 with sprung-body height, small); bump-stop gap; aero (not modelled) | `CgHeightM`, `BumpStopStartM` | **Crude only**: no ride-height parameter; Δh can shift CG and bump gap. Real effects (roll centres, aero) need hard points and aero → model extension |
| Cross weight | via spring perches | **50.5 % right cross** ((RF+LR)/total) | RR-116 p.25 | diagonal load split | — | **No** (no per-corner preload) |
| **Camber** | front ≥ −2.8°, rear ≥ −3.8° (Michelin, RR-004; TR 3.12.13d) | **−2.8° F / −3.0° R** | RR-116 p.25 (same as 2019 guide, RR-073) | camber thrust, peak μ | none; DB `static_camber_*` (ASSUMED) not used by the tyre (c_γ = p_γ = 0) | **No** effect today. Needs camber terms in MX5-T1 (tyres.md §8) with data |
| **Toe** | free | **1.5 mm out each front, 1 mm in each rear** | RR-116 p.25 | static slip angle, straight-line stability, turn-in | none | **No**: needs static toe angle per wheel in the corner kinematics |
| Caster | legal adjustment; range not found | not given | RR-011 | mechanical trail, self-aligning torque, camber-with-steer | `MechanicalTrailM` (steering) | Partly (trail only); caster → trail mapping in steering_geometry.md §3.2 |
| **Tyre pressure** | dry: cold ≥ 1.5 bar, hot ≥ 2.0 bar; 30 ± 0.5 psi at scrutineering | none for road courses found; Michelin pressure/camber charts for Sebring and Daytona are linked from the guide but not read | RR-004, RR-001, RR-116 | stiffness, μ, contact patch | `ContactPressurePa` (trail only) | **No grip effect**: needs a pressure model (MF 6.1-type) and data |
| Springs | fixed: 500 F / 300 R lbf/in, four matched springs; on ovals they may be moved between corners but "must maintain the four same springs" | — | RR-011, RR-117 | — | `spring_rate_*` | Not a garage item (Cup) |
| **Ballast** | ballast box mandatory; 10 lb steel plates (P/N 0000-08-5128-10) to reach the minimum | minimum **2450 lb with driver, no fuel** (guide) vs **2475 lb incl. driver, fuel and ballast** (TR 3.13.1, DB) | RR-116 p.24–25, RR-001 | mass, CG | `MassKg` | **Yes** for mass. CG shift of the ballast box needs its position (UNKNOWN). The guide says "refer to series regulations"; TR value governs |
| **Fuel load** | 0 … capacity (capacity UNKNOWN, DB `fuel_capacity_cup`) | — | DB | mass | `MassKg` | Yes for mass; capacity UNKNOWN |
| Brake bias | **not adjustable** (no bias adjuster in the legal list) | — | DB `bias_adjustment`, VERIFIED (RR-002) | — | — | not a garage item |
| Brake pads | PAGID front 0000-03-5106-61, rear 0000-03-5116-29 required with the Brembo kit | — | RR-116 p.33 (re-confirms DB `pads`) | — | — | not a garage item |
| Gearing, final drive | single homologated set (SADEV, ring and pinion 3.455) | — | RR-011 | — | — | not a garage item |
| LSD | sealed, unmodified | — | RR-011, RR-001 | — | — | not a garage item |
| Dry / wet tyre choice | 20/61-17 H or P2H | — | RR-003 | — | — | wet: **No** (no wet surface, no wet tyre data) |

Notes and conflicts found:
- **The 2025 User Guide's damper section (§15, p.27) still describes the Multimatic DSSV damper** (clicks 0–11, start 5/5, per-click force–velocity sweep for the front, Figure 11). Penske dampers are required since TSB 2024-11-25 (RR-097), and the same guide then reproduces the Penske manual pages. The DSSV per-click curves must **not** be used for the Penske car.
- Brembo Racing TB 2021-03-31 (in RR-116 p.33) lists the caliper rebuild kit 0000-03-5416 as 38 mm pressure seals ×4, 38 mm dust boots ×4 and bleed screws ×2, called "Miata Gen4 OEM front" seals. This may bear on the UNKNOWN `front_piston_diameters`, but ×4 seals with ×2 bleed screws does not fit a single 4-piston caliper. Passed to `brake-steering-engineer` as a lead only; not a value.
- Oval baseline (RR-117, Martinsville 2024): asymmetric ride heights 4.25–5.75 in, camber LF +0.2 / RF −2.8, cold 12–22 psi, "Sway Bar: Hard". Oval-only; not usable as a road-course default.
- A Tire Rack "Club Spec MX-5" baseline (excerpt) is for a different car class and is not used.

### 2b. Non-Cup mods ("open" mode, on a road ND2 base)

These apply to a **road ND2 base** (P3 overlay in road_test_reference.md: road ratios and FD 2.866, road mass, road tyre), never to the Cup car. Unless marked "read", every number below comes from a search excerpt gathered by a sub-agent on 2026-12-18. Most are vendor claims.

**Power**

| Part | Physical change | Published number | Source | Tag | `CarSpec` | Sim now? |
|---|---|---|---|---|---|---|
| Stock ND2 baseline | — | **168 whp, 149 lb-ft at the wheels**, Dynojet, ≈ 300 mi car (vs 181 hp / 151 lb-ft crank). GRM forum: run in 4th gear; correction ambiguous | RR-121 (GRM via Motor Illustrated, excerpt) | PUBLISHED-INCOMPLETE once read; excerpt now | check of `WotTorqueNm` × efficiency | Yes (validation, not a mod) |
| ECU tune (VersaTuner/Fab9 N1) | ignition/fuel/throttle map | ND2 "typically" +7–11 whp (vendor; no dyno sheet); CorkSport +12 whp at 6500 rpm is ND1 data | RR-122 (excerpt, vendor) | ASSUMED (vendor claim) | `WotTorqueNm` × k(rpm) | **Yes** as a uniform torque scale ×1.04–1.065 (shape ASSUMED) |
| Cat-back + tune | exhaust + map | CorkSport package +8 whp / +6 lb-ft at 6500 rpm (vendor) | RR-122 | ASSUMED | as above | Yes (uniform scale) |
| Intake alone, header alone | — | no ND2 number; Mishimoto ND1 test: gains low-rpm only (vendor) | RR-122 | UNKNOWN | — | not proposed |
| Turbo / supercharger (BBR, FM) | forced induction | BBR Stage 1 2.0: 248 hp / 236 lb-ft (crank vs wheel unclear); FM ND1 1.5 kit ≈ 200 whp at 5000 ft altitude | RR-122 (press/vendor) | ASSUMED | new torque table, intake air model | **Defer**: whole new torque curve and boost dynamics |

**Suspension (road ND front MR ≈ 0.67 applies; same chassis)**

| Part | Published number | Converted | Source | Tag | `CarSpec` | Sim now? |
|---|---|---|---|---|---|---|
| OEM ND springs | 2.40 kg/mm F / 1.20 kg/mm R (one vendor listing of the OEM rate) | 23.5 / 11.8 N/mm | RR-123 (CorkSport listing) | ASSUMED (not Mazda data) | `spring_rate_*` | Yes (road base value) |
| Flyin' Miata ND springs (soft top) | 300 F / 175 R lb/in (RF rear 205) | 52.5 / 30.6 (35.9) N/mm | RR-123 | PUBLISHED-INCOMPLETE (vendor) | `spring_rate_*` | Yes |
| FM/Koni Stage 2 GTS coilover | 350 / 175 lb/in | 61.3 / 30.6 N/mm | RR-123 | vendor | `spring_rate_*` | Yes (springs); damper curves UNKNOWN |
| Öhlins Road & Track | 70 / 40 N/mm (100 N/mm front option listed) | — | RR-124 | vendor | `spring_rate_*` | Yes (springs); damper clicks/curves UNKNOWN |
| Swift Spec-R springs | 4.8 / 2.4 kg/mm; drop ≈ 1.4 / 1.3 in | 47 / 23.5 N/mm | RR-124 | vendor | `spring_rate_*`, CG | Yes (rate); drop crude |
| Racing Beat ND front bar | tubular 1.125 in × 0.188 in wall, 3 holes; claimed 3.39× stock (23 mm) | torsion-only ratio (D⁴−d⁴)/D_stock⁴ = 1.91 at equal arms; the claim implies shorter arms (unverified) | RR-125 | ESTIMATED (geometry) / vendor claim | `arb_front_stiffness` | Yes as a scale; road-base bar rate itself is ESTIMATED from stage1 §2 |
| Racing Beat / FM ND rear bar | 5/8 in × 0.188 in wall tube | 3.97× the stock 0.44 in solid bar at equal arms (geometry) | RR-125 | ESTIMATED (geometry, arms ASSUMED equal) | `arb_rear_stiffness` | Yes |
| Eibach ND bars | 27 mm F / 16 mm R | — | RR-125 | vendor | `arb_*` | Yes (with wall/arm ASSUMED) |

Caution for implementers: the sim computes damping from ζ and wheel rate (c = ζ·2√(k_w m)). Changing a spring with ζ fixed silently re-scales damping. A spring part must therefore state its damper explicitly (stock damper = keep c, not ζ). This needs an architect decision.

**Brakes**

| Part | Published number | Source | Tag | `CarSpec` | Sim now? |
|---|---|---|---|---|---|
| OEM ND front rotor | 280 × 22 mm vented (aftermarket catalogue) | RR-126 | PUBLISHED-INCOMPLETE (catalogue) | `brake_torque_max_front_per_wheel` | Yes |
| Brembo GT/GT-R kit (ND) | 328 × 28 mm two-piece, 4-piston monobloc; pistons not found | RR-126 (retailer) | vendor | torque cap × r_eff ratio (pad height ASSUMED) | Yes, but **in a tyre-limited, cold-brake sim a BBK changes almost nothing** (stopping is μ-limited; fade is not modelled). Pedal-feel/bias shift needs piston sizes |
| Wilwood (FM Stage 1) | 11.75 × 0.81 in (298 × 20.6 mm), 4-piston Dynalite | RR-126 | vendor | as above | as above |
| Pads | μ not found | — | UNKNOWN | — | Defer (needs brake thermal model) |

**Wheels, weight, aero, drivetrain**

| Part | Published number | Source | Tag | `CarSpec` | Sim now? |
|---|---|---|---|---|---|
| OEM ND 17×7 | 17.8 lb (8.07 kg) (enthusiast table) | RR-127 | ASSUMED (provenance unclear) | `wheel_mass`, `WheelSpinInertiaKgM2`, unsprung | Yes |
| Volk TE37 17×7.5 | 15 lb (6.8 kg); 15×7 +43: 9.15 lb | RR-127 | PUBLISHED-INCOMPLETE (maker figure via table) | as above | Yes |
| 949 Racing 6UL 17×9 +40 | 16.9 lb (7.67 kg); 15×8 ≈ 11.9 lb | RR-127 | vendor | as above | Yes |
| Enkei RPF1 17-in | 15.6–21 lb (sources conflict) | RR-127 | UNKNOWN | — | not proposed |
| RF (retractable hardtop) vs soft top | +113 lb (2017: 2332 vs 2445 lb manual); RF 51:49 | RR-129 (Mazda USA, excerpt) | PUBLISHED-INCOMPLETE once read | `MassKg`, weight split | Yes (mass, split) |
| CG height (road ND, C&D) | soft top 18.5 in roof up / 17.5 down; RF 19.5 / 18.0 | RR-129 (via TTAC, excerpt) | PUBLISHED-INCOMPLETE once read | `CgHeightM` | Yes — note DB Cup `cg_height` 0.45 m (ESTIMATED) vs road 0.47 m |
| Lightweight battery | Fab9 lithium 1.7 kg; saving vs stock not stated | RR-129 | UNKNOWN (delta) | `MassKg` | not proposed |
| OEM detachable hardtop (soft-top car) | not found | — | UNKNOWN | — | not proposed |
| Aero (Verus underbody, dive planes; Nine Lives wing) | −0.010 Cd; dive planes +54 lb at 100 mph, −14 lb drag (vendor, no test conditions); wing CFD not read | RR-130 | vendor | — | **No**: `CarSpec` has no aero at all (DB CdA placeholder not wired). Needs the aero model first |
| Final drive (manual) | OEM 2.866 (43/15); 3.583/3.586 is the automatic's ratio; ND 4.10 not found | RR-128 (listing), RR-005 | VERIFIED for 2.866 (RR-005) | `FinalDriveRatio` | Yes (road base) |
| LSD (OS Giken Super Lock ND) | ramps 25/38, 24 plates (another listing 28), "10S" preload (unit unexplained) | RR-128 | UNKNOWN as model parameters | `LsdPreloadNm`, `LsdLocking*` | Parameters exist; values cannot be derived → defer |

---

## 3. Proposed garage data format

Principle: **the base DB is never edited by the garage.** A garage selection is a list of overlay files applied, in a fixed order, on top of one base file, producing a `CarSpec` plus a provenance manifest. The format below is a proposal for `software-architect` (it needs an ADR: the existing `ParameterDatabase` overlay only fills null values with TEST-VALUEs and refuses to override DB values, so a garage overlay is a new, separate layer).

### 3.1 Files

```
config/garage/
  bases.json                     # which base files exist: cup_2026 -> config/vehicle/mx5_cup_2026.json,
                                 #   road_nd2_club -> config/vehicle/validation/nd2_road_club_6mt.json (needs P3 approval)
  rules/cup_2026_legal.json      # Cup mode whitelist: which keys may change, allowed values/steps, rule refs
  tyres/<id>.json                # one per garage tyre (factors + geometry), §1.4
  setup/<id>.json                # Cup-legal adjustment definitions (ARB holes, clicks, ballast, fuel)
  parts/<id>.json                # open-mode parts (springs, bars, wheels, tune, ...)
  presets/<id>.json              # a named combination: base + tyre + setup values + parts
```

### 3.2 Overlay entry (shared by tyres, setup and parts)

```json
{
  "id": "tyre_200tw",
  "title": "200-treadwear extreme-performance summer (RE-71RS class)",
  "kind": "tyre",                        // tyre | setup | part
  "bases": ["cup_2026", "road_nd2_club"],
  "modes": ["open"],                     // cup | open
  "layer": 20,                           // application order: tyre 10-29, parts 30-69, setup 70-89
  "conflicts_with": ["tyre_*"],          // one tyre at a time
  "entries": [
    {
      "key": "tyre.mu_y_peak_nominal",   // DB path; must exist in the base
      "op": "scale",                     // set | scale | add
      "value": 0.92,
      "range": [0.80, 1.02],             // uncertainty band, used by sensitivity runs and shown in the UI
      "unit": "none",
      "status": "ESTIMATED",
      "ref": "RR-110, RR-111, RR-112",
      "confidence": "low",
      "notes": "Ratio to Cup slick, chained 4F lateral g x 4C lap times; garage_tyres_and_mods.md §1.3"
    }
  ],
  "metadata": { "temperature_window": "text only, not modelled", "wet_ratio": 0.72 }
}
```

Rules:
- Units are published units listed in the PHYSICS_MODEL C1–C18 table, or SI, as in the DB; conversion happens in `ParameterDatabase` (B1), same as for the base.
- `op = scale` and `add` are only allowed where the base value is numeric; `set` replaces it.
- **Status of a result** = the weakest of (base status, overlay status) in the order VERIFIED > PUBLISHED-INCOMPLETE > ESTIMATED > ASSUMED > UNKNOWN. So a scale factor of 0.92 (ESTIMATED) on a dev-placeholder μ (ASSUMED) yields ASSUMED.
- An overlay may not set a value to null, and may not touch a key whose base value is UNKNOWN (the existing TEST-VALUE rule still covers those).
- Cup mode: the loader refuses any key not in `rules/cup_2026_legal.json`, and any value outside its listed options. Open mode: any key, but every override is logged.
- Setup entries take discrete options (e.g. `"options": {"soft": {...}, "medium": {...}, "stiff": {...}}`, `"default": "medium"`) so the UI never offers a value that is not in the file.

### 3.3 Producing a CarSpec

1. Load the base DB (read-only) → `ParameterDatabase`.
2. Apply the TEST-VALUE overlay (existing rule: fills nulls only).
3. Apply garage overlays sorted by `layer`, then by file id; record each change (key, old value, new value, op, status, ref, file, file hash).
4. Run the existing validity checks (MX5-T1 E < 1, 0 < r < 1; positive rates; mass ≥ legal minimum in Cup mode) on the result; a failing combination is refused, not clamped.
5. `CarSpec.From(...)` as today. The manifest (base id + schema version, overlay ids + hashes, preset id, per-key changes, weakest status, count of ESTIMATED/ASSUMED overrides) goes into `CarSpec.Source` and the telemetry header.

### 3.4 HUD and telemetry flags

- HUD badge, always visible in the garage and on track: **CUP-SPEC** (base, no overrides), **CUP SETUP** (Cup mode with legal setup changes), **OPEN** (open mode).
- Next to it, a data badge: e.g. "DATA: 3 ESTIMATED · 2 ASSUMED overrides"; colour by the weakest status (green VERIFIED/PUBLISHED-INCOMPLETE, amber ESTIMATED, red ASSUMED). Hover/expand lists each overridden key, its source and its range.
- Each garage tyre and part shows its uncertainty band (e.g. "grip 0.92 of Cup tyre, range 0.80–1.02").
- Telemetry CSV header: the full manifest of §3.3. Each lap row gets a `config_hash` column; lap-time tables only compare laps with the same hash, and mark non-base laps "not comparable to base".
- A run with any ASSUMED **force-determining** override (tyre μ, spring, bar) must not be used for validation (DB §6); TEST_RESULTS rows must state the preset id.

---

## 4. Recommended first garage scope

**Tyres (5)**

| # | Garage tyre | Base | Why it is honest now | Caveat shown in the UI |
|---|---|---|---|---|
| 1 | Michelin Cup 20/61-17 H (dry) | Cup | it is the base | base μ is a dev placeholder until C1/C2 |
| 2 | R-compound (Hoosier R7/A7 class) | Cup, road | same-car lap/g/braking data (RR-110/111/112) | ratio to the Cup tyre is lap-time-derived, −13 %/+6 % |
| 3 | 200TW (RE-71RS class, one entry for the class) | Cup, road | same-test g and braking vs R-compound | ±10–15 % to the Cup tyre; brands within the class differ by less than this |
| 4 | OE road summer 205/45 R17 (S001 class) | road only | anchored to the road car's 0.95 g / 112 ft at vehicle level | needs the road base (P3) and a calibration ADR |
| 5 | Winter 205/45 R17 (dry asphalt only) | road only | same-make, same-size dry ratios (RR-114) | dry only; on snow/ice it is meaningless until a surface model exists |

**Adjustments (~10)**

Cup mode: (1) front ARB Soft/Medium/Stiff, (2) front ARB disconnect, (3) rear ARB connect/disconnect, (4) fuel load, (5) ballast plates (10 lb steps, legal minimum enforced), (6) tyre choice dry (wet greyed out).
Open mode on the road base: (7) spring set (OEM / FM 300/175 / Öhlins 70/40 N/mm), (8) sway-bar set (OEM / Racing Beat-class tube bars, geometry-scaled), (9) wheels (OEM 17×7 / TE37 17×7.5), (10) ECU tune (+0 / +4–6.5 % torque, vendor claim, flagged ASSUMED), (11) roof (soft top / RF mass).

Each of these maps to an existing `CarSpec` field. Per-hole front ARB rates and road bar rates still need values: until a drawing gives the arm lengths, the Soft/Stiff values are ASSUMED (dev placeholder, e.g. Medium ×0.8 / ×1.25 with a mandatory sweep). The director decides whether ASSUMED setup steps may be offered at all, or hidden until data exists.

**Defer, with reason**

| Item | Reason | Unblocked by |
|---|---|---|
| Camber, toe, caster (Cup) | no camber/toe effect in the model | camber terms in MX5-T1 + data; static toe per wheel in kinematics; hard points |
| Damper clicks | no per-click Penske data; linear damper only | Penske per-click curves (ask Flis/Penske), or a click → force scale accepted as ASSUMED |
| HS compression lever | no high-speed damper branch | bilinear damper model |
| Ride height, cross weight | no ride-height, roll-centre, aero or corner-preload model | hard points, aero model, per-corner preload |
| Tyre pressure | contact-patch length only; no pressure → grip/stiffness | pressure model + data |
| Wet tyre (P2H), wet R-comp ratios | no wet surface | wet track model |
| Tyre temperature windows (R7 vs A7) | no thermal model | stage 8 thermal model + data |
| Aero parts | no aero in `CarSpec` | aero model; any independent downforce data |
| BBK, pads | sim is μ-limited, no fade | brake thermal model |
| Forced induction | new torque curve and boost model | dyno curves (independent) |
| Aftermarket LSDs | catalogue data cannot be converted to preload/locking | measured breakaway torque or TBR |
| Brand-level 200TW/R-comp entries | spread inside a class ≈ 1–3 %, below the uncertainty | per-tyre data on one car |

---

## 5. Model extensions the garage would need later (for `simulation-engineer`, `tyre-engineer`)

1. Camber thrust and camber μ loss (non-zero `camber_stiffness`, `camber_mu_loss`) plus static camber per wheel in the corner state → unlocks camber settings.
2. Static toe per wheel → toe settings.
3. Ride height → CG and bump-stop gap at least; roll-centre heights need hard points (UNKNOWN).
4. Bilinear (knee) damper with a per-click map → damper clicks and HS lever.
5. Pressure dependence (MF 6.1-style pressure terms) → pressures.
6. Aero forces in `CarSpec` (CdA, ClA front/rear) → aero parts and ride-height effects.
7. Wet surface μ scaling → wet tyres.
8. Tyre thermal model → temperature windows, R7 vs A7, fall-off.

---

## 6. Outstanding questions

1. Director: may ASSUMED setup steps (front ARB Soft/Stiff rates) be shown in the garage, flagged, or must they wait for data?
2. Director/architect: is the road base overlay (P3, `config/vehicle/validation/nd2_road_club_6mt.json`) approved? Open mode and tyres 4–5 depend on it.
3. Architect: ADR for a garage overlay layer separate from the TEST-VALUE overlay (§3); and how a spring part handles damping (keep c, not ζ).
4. Research: the missing link **S001-class OE tyre ↔ 200TW/extreme-performance summer** on one car (a Tire Rack "Max Performance Summer" test with a 200TW control, or a GRM ND test). It would turn the OE tyre into a second, independent check on the Cup tyre's μ.
5. Research: Flis/Penske for per-click Penske curves; Flis front ARB drawing (arm length and hole spacing); Michelin for any Cup-tyre mass, pressure or camber data (the guide links Michelin pressure/camber charts for Sebring and Daytona: not read).
6. Read in full (blocked this session): IMSA 2026 TR (403), homologation v20 legal-adjustment pages, the IMSA 2026 sporting regulations (tyre allocation, wet-tyre rules), the GRM ND2 dyno article, the Hoosier pressure sheet.
7. Brake lead: what the Brembo TB's 38 mm seals ×4 / bleed screws ×2 mean for `front_piston_diameters` (brake-steering-engineer).
8. Minimum weight wording: guide 2450 lb "with driver, no fuel" vs TR 2475 lb "incl. driver, fuel and ballast". The TR governs; check whether the guide's figure is a pre-2026 value.

---

## 7. Proposed register entries (not applied; ADR-019)

| Id | Title | Org / author | URL | Date | Type | Read? | Use |
|---|---|---|---|---|---|---|---|
| RR-110 | Extreme Performance Summer & Track Tire Test, 2025 Test 4F | Tire Rack | https://www.tirerack.com/tires/tests/extreme-performance-summer-track-tire-test?ttid=345 | 2025-09-16 | Secondary (independent test) | **Read 2026-12-18** (chart data) | Class μ ratios (dry g, 60–0), wet ratios |
| RR-111 | Racetrack & Autocross Only Tires, 2025 Test 4C | Tire Rack | https://www.tirerack.com/tires/tests/racetrack-autocross-only-tires?ttid=342 | 2025-09-03 | Secondary | **Read** | Slick vs R-compound lap times |
| RR-112 | Pilot Sport GT M vs Hoosier R7, 2025 Test 4B | Tire Rack | https://www.tirerack.com/tires/tests/pilot-sport-gt-m-vs-hoosier-r7?ttid=341 | 2025-09-03 | Secondary | **Read** | Slick vs R7, conditions, fall-off |
| RR-113 | 2025 Tire Rack Extreme Performance Track Tyre Test (summary) | Tyre Reviews (J. Benson) | https://www.tyrereviews.com/Tyre-Tests/2025-Tire-Rack-Extreme-Performance-Track-Tyre-Test.htm | 2025-11-09 | Tertiary (re-analysis of Tire Rack data) | **Read** | Spread inside the 200TW class |
| RR-114 | Tire Test: All-Season vs. Snow vs. Summer | Edmunds | https://www.edmunds.com/car-reviews/features/tire-test-all-season-vs-snow-vs-summer.html | not shown (2009 car; ASSUMED ≈ 2009–10) | Secondary | **Read** | Winter/all-season/summer ratios, dry/wet/snow |
| RR-115 | Road VS Trackday Tyres – Mega Test (+ data page) | Tyre Reviews (J. Benson) | https://www.tyrereviews.com/Article/Road-VS-Trackday-Tyres-Mega-Test.htm | 2012-02-01 (upd. 2025-01-08) | Secondary | **Read** | Cross-check: semi-slick vs road tyre lap time |
| RR-116 | ND.2 Flis Performance Mazda MX-5 Cup User Guide 2025 | Flis Performance | https://flisperformance.com/wp-content/uploads/2025/01/ND.2-Flis-Performance-Mazda-MX-5-User-Guide-2025.pdf | 2025 | **Primary** (builder) | **Read pp. 2–3, 24–35** (page images) | Baseline setup, front ARB 3 positions, ballast, tyre MSPNs; DSSV section outdated |
| RR-117 | CIB 2024-08-01 Recommended Baseline Setup, Martinsville Oval Test | Flis Performance | https://flisperformance.com/wp-content/uploads/2024/08/ND2-CIB-2024-08-01-Recommended-Baseline-Setup-for-Martinsville-Oval-Test.pdf | 2024-08-01 | Primary | Read (sub-agent) | Spring-swap rule ("four same springs"); oval only |
| RR-118 | Brembo Racing TB "Miata MX-5 Cup Caliper Rebuild" and "Hardware Replacement" (in RR-116) | Brembo Racing | in RR-116 p.33–34 | 2021-03-31; 2024-08-22 | Primary | Read | Brake lead (seal size); service notes |
| RR-119 | Hoosier Track Attack Pro / DOT radial pressure chart (copy) | Hoosier via Tire Rack | https://www.tirerack.com/images/pdf/Hoosier_TrackAttackPro.pdf | n/a | Primary (maker) | **Not read — excerpt** | R-comp pressure guidance, to verify |
| RR-120 | 2026 Tyre Information – Mazda Championships | BRSCC | https://brscc.co.uk/wp-content/uploads/2026/02/2026-Tyre-Info-Mazda-Championships.pdf | 2026-02 | Primary (series) | Read (sub-agent) | Context: other MX-5 spec tyres |
| RR-121 | GRM first Mazda Miata ND2 dyno (168 whp / 149 lb-ft) | Grassroots Motorsports (reported by Motor Illustrated) | https://grassrootsmotorsports.com/news/grm-first-mazda-miata-nd2-dyno ; https://motorillustrated.com/2019-mx-5-more-powerful-than-mazda-says/6898/ | 2018 (ASSUMED) | Secondary | **Not read — excerpt** | Road ND2 wheel-power check |
| RR-122 | ND tune/exhaust/turbo power claims (CorkSport, Fab9, Flyin' Miata, BBR via Motor1) | vendors / press | https://corksport.com/mx-5-miata-performance-package-cbe.html ; https://fab9tuning.com/versatuner-n1-tune-mx-5-nd/ ; https://www.flyinmiata.com/bbr-stage-1-turbo.html ; https://www.motor1.com/news/143243/bbr-mazda-mx-5-miata/ | n/d | Vendor | **Not read — excerpt** | Open-mode power (ASSUMED) |
| RR-123 | ND spring rates: OEM listing, Flyin' Miata springs, FM/Koni GTS | CorkSport; Flyin' Miata | https://corksport.com/mazda-mx5-2016-lowering-spring-set.html ; https://www.flyinmiata.com/ND/nd-flyin-miata-springs.html ; https://flyinmiata.com/products/fm-koni-stage-2-gts-coilover-kit-nd | n/d | Vendor | **Not read — excerpt** | Open-mode springs |
| RR-124 | Öhlins Road & Track ND; Swift Spec-R ND rates | springrates.com; MAPerformance | https://www.springrates.com/products/ohlins-road-track-coilovers-2015-2024-mazda-miata-mx-5-nd ; https://www.springrates.com/products/swift-spec-r-springs-2016-mazda-miata-mx-5-nd | n/d | Retailer | **Not read — excerpt** | Open-mode springs |
| RR-125 | ND sway bars: Racing Beat, FM Fox Stage 2, Eibach, Progress | vendors | https://www.racingbeat.com/Miata-MX5-2006-Present/Sway-Bars/54126.html ; https://www.flyinmiata.com/stage-2-fox-for-nd.html ; https://eibach.com/product/E40-55-019-01-11 | n/d | Vendor | **Not read — excerpt** (racingbeat.com 403 earlier) | Open-mode bars |
| RR-126 | ND brake rotor and BBK sizes (Brembo catalogue, Brembo GT kit, Wilwood/FM) | Brembo; Vivid Racing; Wilwood | https://www.bremboparts.com/america/en/catalogue/mazda-mx-5-iv-nd-2-0/000117572-1 ; https://wilwood.com/PDF/Flyers/fl614.pdf | n/d | Catalogue/vendor | **Not read — excerpt** | Open-mode brakes (deferred) |
| RR-127 | Miata wheel weights FAQ; 949 Racing 6UL | miata.net; 949 Racing | https://miata.net/faq/wheel_weights.html ; https://www.949racing.com/product/15x8-6ul/ | n/d | Enthusiast table / vendor | **Not read — excerpt** | Wheel masses |
| RR-128 | OS Giken ND LSD listing; ND open diff 2.866 listing | retailers | https://www.attackingtheclockracing.com/products/os-giken-2016-mazda-miata-mx-5-nd-2-0l-lsd ; https://www.redlineautoparts.com/mazda-miata/2016-2019-nd-mx-5-miata/2016-2019-mazda-mx5-miata-open-differential-2-866-ratio-manual-oem-nd007 | n/d | Retailer | **Not read — excerpt** | LSD (deferred), FD check |
| RR-129 | 2017 MX-5 RF/soft-top weights; C&D CG heights (via TTAC) | Mazda USA; The Truth About Cars | https://news.mazdausa.com/vehicles-2017-mx-5-miata ; https://www.thetruthaboutcars.com/2017/01/no-fixed-abode-one-hundred-thirteen-pounds-pain/ | 2016–17 | Primary (Mazda) / press | **Not read — excerpt** | Roof mass, road CG height |
| RR-130 | Verus Engineering ND underbody and dive-plane claims | Verus Engineering | https://www.verus-engineering.com/shop/a0095a-flat-underbody-panels-miata-mx5-nd-376 | n/d | Vendor | **Not read — excerpt** | Aero (deferred) |
| RR-131 | Falken Azenis RT660 205/40 R17 specs | retailers | (America's Tire / tiresize.com listings) | n/d | Retailer | **Not read — excerpt** | Tyre mass (one data point) |
| RR-132 | Bridgestone Potenza S001 205/45 R17 84W listing (UTQG) | retailers; Modern Tire Dealer (OE note) | (Priority Tire / Mavis listings) | n/d | Retailer | **Not read — excerpt** | OE tyre identity, UTQG |
| RR-133 | Spec MX-5 to race on Hoosier tires starting in 2026 | SCCA | https://www.scca.com/articles/2020044-spec-mx-5-to-race-on-hoosier-tires-starting-in-2026 | n/d | Primary (series) | **Headline only** | Context |

Already registered and re-used: RR-001, RR-003, RR-004, RR-011, RR-027, RR-059, RR-069, RR-073, RR-097, RR-098, RR-099.

Sources sought, not obtained (2026-12-18): IMSA 2026 TR and sporting regulations (403); homologation v18/v20 legal-adjustment pages (file size); Mazda Motorsports pages (timeouts); GRM ND tyre and dyno articles (403/paywall); Hoosier R7/A7 data sheet (404); any Michelin Cup-tyre mass, construction or pressure data; any per-click Penske Cup damper curves; any independent before/after dyno of ND2 bolt-ons; any ND aero measurement.

---

## 8. Plain-language summary (for the owner)

A garage can honestly offer **a handful of tyre classes, not a catalogue of brands**. The best public evidence is Tire Rack's 2025 test series, where one BMW M2 ran racing slicks, R-compound track tyres, 200-treadwear tyres and road performance tyres on the same tracks. It shows, roughly: R-compound tyres corner about 5 % harder than 200TW tyres and about 9 % harder than road performance tyres, and stop about 4 % and 8–10 % shorter. A Michelin racing slick was faster again than any R-compound. Edmunds measured a winter tyre at about 94 % of a summer tyre's cornering grip on dry roads but only about 77 % of its braking. Inside one class (say, 200TW) the brands differ by only 1–3 %, less than the uncertainty of the class itself, so one entry per class is the honest choice.

We turn these into **grip multipliers** on the sim's tyre model. We do not invent new tyre curves. Each multiplier carries its source and its uncertainty, and the garage shows both. The catch: the Cup tyre itself still uses placeholder grip numbers, so every garage tyre is "x % of a placeholder" until the Cup tyre is calibrated.

For setup, the Cup rules allow only a few changes: anti-roll bar holes and disconnects, damper clicks, ride height, alignment and pressures. Springs, gearing, diff and brake bias are fixed. The sim can represent the bars and car weight now. Alignment, ride height, pressures and damper clicks need model features (camber, toe, ride height, damper maps, pressure) that are not built yet. Road-car modifications (springs, bars, wheels, a tune, the RF roof) need a road-car base, because the Cup car already has its race parts. Their numbers are mostly manufacturers' claims, and the garage will label them that way.
