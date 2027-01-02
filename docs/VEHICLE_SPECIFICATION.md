# VEHICLE SPECIFICATION — Whelen Mazda MX-5 Cup, ND2, 2026 IMSA rules

Human-readable view of the parameter database **`config/vehicle/mx5_cup_2026.json`** (ADR-019). The tables in §2–§9 are generated from the same data as the JSON, so the two match row for row. Only `technical-researcher` edits either file, and only with director approval. This page covers the Cup car only. The Caterham Seven 420R (ADR-056) is in `config/vehicle/caterham/seven_420r.json`, with a source and status for every value.

- **2027-01-02 (definition v1.4, ADR-324):** rows for the movement of the suspension, droop, static camber and toe, and the tyre's camber; peak friction follows the refitted road tyre.
- **2027-01-02 (definition v1.3, ADR-323):** rows for unsprung mass, unloaded radius, vertical stiffness and damping, mass of wheel and tyre.
- Last full update: 2026-12-18 (schema_version 1.2.0 = vehicle definition v1.1; director decisions ADR-022 to ADR-027 and ADR-032 applied). Change log in the JSON `vehicle.change_log`.
- **Reference configuration:** **one 2025-model-year ND2** MX-5 Cup car (ADR-022) built by Flis Performance, to the IMSA 2026 MX-5 Cup Technical Regulations (rev. 2026-01-14, RR-001), the 2026 ND.2 Homologation Document **Version #20** (2026-01-15, RR-011) and the TSBs published up to 2026-12-15. It uses the Mazda 2023 OEM ABS unit, sensors, steering rack and ECU (RR-012), so 2019–2023 road-car steering values apply.
- **Status tags (ADR-018):** VERIFIED · PUBLISHED-INCOMPLETE · ESTIMATED · ASSUMED · UNKNOWN. UNKNOWN = no value yet (`null`); the sim must not run on it (see `docs/UNKNOWN_PARAMETERS.md`). ESTIMATED values were approved in ADR-023 and ADR-027.
- **Dev placeholder:** an ASSUMED value whose note says "dev placeholder" exists only so code and tests can run; no handling conclusion may rest on it.
- **Confidence:** high / medium / low, which says how far to trust the transcription and the source for this car.
- **Units:** published units are kept where the PHYSICS_MODEL.md C1–C18 table converts them (in, lb, lbf/in, psi, bar, hp, rpm, deg, km/h). Otherwise values are SI, with the published value quoted in the notes. `none` = dimensionless, `text` = descriptive.
- "Road" = the 2019 ND2 road car (RR-005). It is used only where the Cup rules keep the Mazda part.

## 1. Verification of the director brief's starting spec (DB §2)

| Brief item | Result | Evidence |
|---|---|---|
| 2.0 L SKYACTIV-G, ~181 hp, ~7500 rpm | **Confirmed.** Sealed engine; the series page says the calibration is "series-limited at 7,500 rpm". 181 hp is the road rating (no Cup test conditions). | RR-001 4.1, RR-010, RR-005 |
| SADEV 6-speed sequential | **Confirmed.** P/N 0000-02-5901-SD; gear list printed as tooth pairs. | RR-011 §16, RR-010 |
| Sealed LSD | **Confirmed** (sealed, unmodified, pump, cooler, thermal control). Type ESTIMATED as the Mazda OEM friction torque-sensing family; locking values are dev placeholders. | RR-011, RR-001 3.13.9, RR-010 |
| Michelin 215/40 R17 | **Not confirmed as written.** The series page and the 2025 brochure say "215/40R 17", but the required-tyre TSB, homologation v20 and Michelin's own usage sheet all give **20/61-17** (Michelin race sizing). **ADR-022:** 20/61-17 is the spec value; "215/40 R17" (marketing copy and the owner's brief) is recorded as a naming discrepancy only. | RR-003, RR-011, RR-004 vs RR-010, RR-007 |
| Penske adjustable dampers | **Confirmed.** Sealed, externally adjustable compression/rebound, not driver-adjustable. | RR-011, RR-001 3.12.15, RR-010 |
| Brembo Racing 4-piston front calipers | **Confirmed.** Kit P/N 0000-03-5423 with floating vented rotors (RR-016); disc size not approved (310 mm is from an unread excerpt, ADR-024). | RR-011, RR-010 |
| Race + helper springs | **Confirmed.** Front "500", rear "300" (2.25 in ID × 7 in), helper P/N 0000-04-9927. | RR-011, RR-010 |
| Adjustable front ARB | **Confirmed.** Flis Performance, P/N 0000-04-5606-FT. | RR-002, RR-010 |
| Stock rear ARB | **Confirmed.** Either bar may be disconnected (TSB 2022-01-13 #D). | RR-010, RR-002 |

**Open checks from the previous version, resolved:**
- *Newer homologation?* Yes. **Version #20 (2026-01-15)** is the current one; v19 (2025-04-03) also exists (Flis Performance media library, RR-014). The physics-relevant v20 pages were re-read (general notes, springs, damper drawing, tyres, Michelin sheets, wheel, SADEV gear list) and match v18. The brake, differential and front-ARB pages were not re-read; those rows keep ref RR-002.
- *Tyre naming (Pilot Sport Competition vs "Pilot Sport Cup^T H1")?* **Not resolved.** v20 still carries the 2024 Michelin sheets under the Cup^T H1 name next to the TSB's "Pilot Sport Competition". Both are the 20/61-17 spec tyre. The name is cosmetic for the model, but ask Michelin/Flis which one is right.

**Season-to-season changes (why 2026 is pinned):**
| Season | Change | Source |
|---|---|---|
| 2019 | ND2 car: 181 hp engine (ND1 was lower, redline 6,800 → 7,500 rpm) | RR-006, RR-001 3.5.1 |
| 2020 | SADEV sequential gearbox becomes the Cup spec (secondary sources; date not confirmed from a primary) | RR-007 |
| 2022 | Brembo front kit and PAGID pads required (TSB 2022-12-21 #A) | RR-011 §1 |
| 2024 | BFGoodrich → Michelin 20/61-17 | RR-003, RR-009 |
| 2025 (Jul) | Bosch MS6 ECU release 0112 required (throttle window, clutch-in start) | RR-013 |
| 2025 MY cars | New Flis harness, PMU, keypad; Mazda **2023** OEM ABS unit, wheel-speed sensors, steering rack and ECU required ("same performance platform") | RR-012, RR-010 |
| 2026 | Motul engine/gear oil required (TSB 2025-12-19, title only); 2025-MY air box tape rule (TR 4.1.5) | RR-014, RR-001 |
| 2027 | Door impact kit, light bar, shoulder bar TSBs (2026-12-04, titles only) — **outside the reference season** | RR-014 |

**Conclusion (ADR-022):** one 2025-MY car under 2026 IMSA rules + homologation v20 is the one reference configuration. Pre-2025-MY cars racing in 2026 differ only in electrics, per RR-012. The only mechanically relevant 2025-MY item is the required 2023 ABS hardware and steering rack.

## 2. Engine
| Parameter (JSON key) | Value | Unit | Status | Ref | Conf. | Notes |
|---|---|---|---|---|---|---|
| `engine_family` | SKYACTIV-G 2.0, sealed, as supplied by Mazda Motorsports / Long Road Racing / Flis Performance | text | VERIFIED | RR-001, RR-010 | high | IMSA TR Art. 4.1.1; series car-info page. |
| `layout` | inline 4, DOHC 16-valve, VVT | text | VERIFIED | RR-005 | high | Road ND2 2019 spec sheet; sealed Cup engine is the Mazda unit. |
| `displacement` | 0.001998 | m^3 | VERIFIED | RR-005 | high | Published 1998 cc (road ND2). |
| `bore` | 0.0835 | m | VERIFIED | RR-005 | high | Published 83.5 mm (road ND2). |
| `stroke` | 0.0912 | m | VERIFIED | RR-005 | high | Published 91.2 mm (road ND2). |
| `compression_ratio` | 13.0 | none | VERIFIED | RR-005 | high | Published 13:1 (road ND2). |
| `peak_power_road` | 181 | hp | VERIFIED | RR-005, RR-006 | high | Road ND2 rating; = 134 972 W (C14). |
| `peak_power_rpm_road` | 7000 | rpm | VERIFIED | RR-005, RR-006 | high | Road ND2. |
| `peak_power_cup` | 181 | hp | PUBLISHED-INCOMPLETE | RR-010, RR-007 | medium | 'Sealed 181-HP' — no rpm, no test standard, exhaust/ECU differ from road car. |
| `peak_torque_road` | 204.73 | N*m | VERIFIED | RR-005, RR-006 | high | Published 151 lb-ft; stored in SI because lb-ft is not in the C1-C18 table (factor 1.3558179483). |
| `peak_torque_rpm_road` | 4000 | rpm | VERIFIED | RR-005, RR-006 | high | Road ND2. |
| `rev_limit` | 7500 | rpm | VERIFIED | RR-010, RR-005 | medium | Series page: 'engine calibration sealed and series-limited at 7,500 rpm'; road redline also 7500 rpm. Limiter type unknown (see rev_limiter_type). |
| `ecu` | Bosch MS6 Cup, sealed, series/Flis-controlled; release 0112 required from 2025-07-25 | text | VERIFIED | RR-013, RR-001 | high | TSB #2025-07-25: throttle-body parameter window and clutch-in start; no rpm/power values published. |
| `fuel` | Sunoco 260 GT, 100 octane | text | VERIFIED | RR-001, RR-007 | high | IMSA TR Art. 3.13.5. |
| `wot_torque_curve_4000_7500` | 4000/204.73, 4250/204.73, 4500/204.71, 4750/204.63, 5000/204.42, 5250/204.01, 5500/203.28, 5750/202.12, 6000/200.37, 6250/197.88, 6500/194.48, 6750/189.97, 7000/184.13, 7250/176.74, 7500/167.55 | table[rpm, N*m] | ESTIMATED | RR-005, RR-006 | medium | Full-load torque knots every 250 rpm, interpolate monotone cubic (PCHIP). T = T1 - dT*((w-w1)/(w2-w1))^m through the four published road facts (peak torque 204.73 N*m @ 4000, peak power 181 hp @ 7000); m = 3.830 fixed by the power-peak condition, not tuned. Road ND2 figures used for the sealed Cup engine (series rates it 181 hp). engine.md §3.2; ADR-027. **G-03** |
| `wot_torque_curve_below_4000` | 900/163.78, 1500/163.78, 1750/167.88, 2000/171.97, 2250/176.07, 2500/180.16, 2750/184.26, 3000/188.35, 3250/192.45, 3500/196.54, 3750/200.64 | table[rpm, N*m] | ASSUMED | — | low | Dev placeholder, no source: linear from 204.73 N*m @ 4000 rpm to 0.80*T1 = 163.78 N*m @ 1500 rpm, constant down to idle. Affects launches, pit lane and spins only. engine.md §3.3; ADR-027. **G-03** |
| `wot_falloff_exponent` | 3.83 | none | ESTIMATED | RR-005, RR-006 | medium | Derived (engine.md E2); director check 3.82. Sensitivity: power peak at 7500 rpm gives m = 2.439. |
| `rev_limiter_type` | — | text | UNKNOWN | — | low | Hard cut vs soft cut; Cup ECU behaviour not published (engine.md §6). **G-06** |
| `limiter_hysteresis` | 50 | rpm | ASSUMED | — | low | Dev placeholder, no source (engine.md §9: 5.24 rad/s). **G-06** |
| `rotating_inertia` | 0.15 | kg*m^2 | ASSUMED | — | low | Dev placeholder, no source: crank + flywheel + clutch (engine.md §9). Replace from a free-rev video (rpm vs time in neutral). **G-06** |
| `closed_throttle_c0` | 15 | N*m | ASSUMED | RR-034 | low | Dev placeholder; engine braking T = -(c0 + c1*w + c2*w^2). Method only from RR-034 (not read). **G-06** |
| `closed_throttle_c1` | 0.03 | N*m*s/rad | ASSUMED | RR-034 | low | Dev placeholder (engine.md §4, §9). **G-06** |
| `closed_throttle_c2` | 0 | N*m*s^2/rad^2 | ASSUMED | RR-034 | low | Dev placeholder (engine.md §4, §9). **G-06** |
| `throttle_map` | linear pedal -> throttle fraction | text | ASSUMED | — | low | No source; drive-by-wire map is in the encrypted ECU calibration (RR-013). **G-06** |
| `throttle_time_constant` | 0.05 | s | ASSUMED | — | low | First-order throttle lag; no source (engine.md §9). **G-06** |
| `idle_speed` | 900 | rpm | ASSUMED | — | low | No source (engine.md §9: 94.25 rad/s). Conflict: KL-023 speaks of an 850 rpm target; DB keeps 900 until a source settles it (ADR-032 item 5, back to technical-researcher). The idle controller settings are sim settings (config/sim/sim_settings.json), not car data. **G-06** |
| `stall_speed` | 300 | rpm | ASSUMED | — | low | No source (engine.md §9: 31.42 rad/s). **G-06** |

## 3. Transmission and differential
Do **not** use the road 6MT ratios (5.087 … 1.000, FD 2.866, RR-005): that gearbox is not fitted to the Cup car. **ADR-023:** `gear_ratios_1st_to_6th` now include the 22/19 input stage (the previous table left it out of the gearbox column but put it in the overall column); the overall ratios are unchanged.

| Parameter (JSON key) | Value | Unit | Status | Ref | Conf. | Notes |
|---|---|---|---|---|---|---|
| `gearbox` | SADEV 6-speed sequential, sealed, P/N 0000-02-5901-SD | text | VERIFIED | RR-011, RR-010 | high | Homologation v20 §16; series page. |
| `gear_teeth_1st_to_6th` | 14/29, 17/27, 21/27, 21/23, 25/24, 22/19 | teeth | VERIFIED | RR-011 | high | Printed as tooth pairs (v20 p.54, identical to v18 p.51). Which gear drives is not stated. |
| `final_drive_teeth` | 19, 22 | teeth | VERIFIED | RR-011 | high | Printed 'FINAL DRIVE 19/22'. |
| `ring_and_pinion` | 3.455 | none | VERIFIED | RR-011 | high | Printed 'Ring and Pinion - 3.455'. |
| `gear_ratios_1st_to_6th` | 2.3985, 1.839, 1.4887, 1.2682, 1.1116, 1.0 | none | ESTIMATED | RR-011, RR-004 | medium | Gearbox ratios INCLUDING the 22/19 input stage (pair ratio x 22/19); 6th is direct. Reading A of drivetrain.md §2; supported by the 240 km/h tyre rating (RR-004), not proven. ADR-023: VERIFIED only with onboard rpm/speed data or SADEV/Flis confirmation. **G-05** |
| `input_stage_ratio` | 1.1579 | none | ESTIMATED | RR-011 | medium | The printed 19/22 pair read as a 22/19 step-down input stage (ADR-023). The reverse reading gives ~329 km/h in 6th at 7500 rpm, judged implausible. Already included in gear_ratios_1st_to_6th (formerly drop_gear_ratio). **G-05** |
| `overall_ratios_1st_to_6th` | 8.2868, 6.3538, 5.1435, 4.3815, 3.8405, 3.455 | none | ESTIMATED | RR-011, RR-004 | medium | gear_ratios x 3.455. Director check at 7500 rpm, r = 0.300 m: 102/134/165/194/221/245 km/h. **G-05** |
| `differential` | sealed LSD, P/N 0000-02-MS14-SD (SADEV cars), pump, Setrab cooler, thermal control; must be unmodified | text | VERIFIED | RR-011, RR-001, RR-010 | high | v20 §1 ii; IMSA TR 3.13.9. |
| `lsd_type` | Mazda OEM ND friction-type torque-sensing LSD, sealed | text | ESTIMATED | RR-002, RR-015, RR-008, RR-005 | low | Family ESTIMATED (Mazda part added at assembly, RR-015 p.2; 'MS14' stem matches a Mazda diff number, RR-056 not read). Internal design and symmetry UNKNOWN. Open check: did Cup cars receive the 2024-MY asymmetric LSD (RR-055, not read)? differential.md §8. **G-05** |
| `lsd_preload` | 50 | N*m | ASSUMED | — | low | Dev placeholder, no source (differential.md §5). Used so the sim never defaults to an open diff. **G-05** |
| `lsd_locking_coefficient_accel` | 0.333 | none | ASSUMED | — | low | Dev placeholder k_a (torque-bias ratio 2.0), no source. **G-05** |
| `lsd_locking_coefficient_decel` | 0.333 | none | ASSUMED | — | low | Dev placeholder k_d (TBR 2.0, symmetric), no source. **G-05** |
| `clutch_parts` | OEM pressure plate PE31-16-410, ACT disc 0000-02-5438-SS (ND.2 SADEV only), OEM release bearing LF01-16-510, flywheel PEES-11-500 | text | VERIFIED | RR-015 | medium | Parts list in homologation Rev 14 (superseded); re-check against v20. |
| `clutch_torque_capacity` | 307 | N*m | ASSUMED | — | low | Dev placeholder, no source (drivetrain.md §7). True value UNKNOWN; IMSA TR 3.13.7 gives no value. **G-09** |
| `clutch_engagement_curve` | linear | text | ASSUMED | — | low | No source. **G-09** |
| `shift_time_upper_bound` | 0.1 | s | PUBLISHED-INCOMPLETE | RR-017 | low | Team blog: shift 'in less than 100 milliseconds'; no definition of the interval. **G-09** |
| `shift_time_up` | 0.06 | s | ASSUMED | RR-017 | low | Sim value inside the published bound; no-lift auto-cut upshift (RR-017, RR-018). **G-09** |
| `shift_time_down` | 0.06 | s | ASSUMED | RR-017 | low | Sim value; ECU auto-blip downshift. **G-09** |
| `blip_band` | 10 | rad/s | ASSUMED | — | low | Downshift blip target band; no source. **G-09** |
| `neutral_position` | below 1st | text | ASSUMED | — | low | No source. |
| `efficiency_per_gear_mesh` | 0.98 | none | ASSUMED | RR-035 | low | Dev placeholder; method source RR-035 not read. **G-12** |
| `efficiency_hypoid` | 0.96 | none | ASSUMED | RR-035 | low | Dev placeholder; method source RR-035 not read. **G-12** |
| `driveline_inertias` | 0 | kg*m^2 | ASSUMED | — | low | Lumped to zero (input, clutch, propshaft, output); true values UNKNOWN. drivetrain.md §7. **G-12** |

## 4. Dimensions and mass
| Parameter (JSON key) | Value | Unit | Status | Ref | Conf. | Notes |
|---|---|---|---|---|---|---|
| `wheelbase_max` | 2.31 | m | VERIFIED | RR-001 | high | Max limit, published 2310 mm (90.9 in), Art. 3.4.4. |
| `wheelbase_road` | 90.9 | in | VERIFIED | RR-005 | high | Road ND2. |
| `track_front_max` | 1.495 | m | VERIFIED | RR-001 | high | Max, wheel centrelines, published 1495 mm, Art. 3.4.2. |
| `track_rear_max` | 1.505 | m | VERIFIED | RR-001 | high | Max, published 1505 mm, Art. 3.4.3. |
| `track_front_road` | 58.9 | in | VERIFIED | RR-005 | high | Road ND2, 17-in wheels. |
| `track_rear_road` | 59.17 | in | VERIFIED | RR-005 | high | Road ND2. |
| `length_max` | 3.915 | m | VERIFIED | RR-001 | high | Published 3915 mm, Art. 3.4.5. |
| `width_max_outer_rim` | 1.735 | m | VERIFIED | RR-001 | high | Published 1735 mm, Art. 3.4.6. |
| `height_road` | 48.6 | in | VERIFIED | RR-005 | high | Road ND2 Sport (Club 48.8 in). |
| `ride_height_min_dry` | 4.0 | in | VERIFIED | RR-001 | high | Published 4 in / 102 mm, as raced, between axles, Art. 3.4.7. |
| `ride_height_min_wet` | 3.875 | in | VERIFIED | RR-001 | high | Published 3.875 in / 99 mm. |
| `minimum_weight_incl_driver` | 2475 | lb | VERIFIED | RR-001 | high | Incl. driver, fuel and ballast, Art. 3.13.1 (= 1122.64 kg). |
| `sim_total_mass` | 2475 | lb | ASSUMED | RR-001 | medium | Assumes the car runs at the minimum weight, usual in a spec series. |
| `curb_weight_road` | 2339 | lb | VERIFIED | RR-005 | high | Road ND2 MT; not the Cup car. |
| `front_weight_fraction_road` | 0.52 | none | VERIFIED | RR-005 | high | Road ND2 MT 52/48; not the Cup car. |
| `fuel_capacity_road` | 0.04501 | m^3 | VERIFIED | RR-005 | high | Published 11.89 US gal (road). |
| `front_weight_fraction_cup` | 0.52 | none | ASSUMED | RR-005 | low | Road ND2 MT 52/48 used for the Cup car with driver (ADR-027). Replace with a corner-weight sheet. **G-02** |
| `cg_height` | 0.45 | m | ESTIMATED | RR-019 | low | Regression (vehicle_dynamics.md §3); sensitivity range 0.40-0.50 m. NHTSA has no SSF for the ND (RR-020). **G-02** |
| `cg_lateral_offset` | 0 | m | ASSUMED | — | low | Dev placeholder. Driver on left, ballast box in passenger area: true value UNKNOWN. **G-02** |
| `inertia_roll_Ixx` | 410 | kg*m^2 | ESTIMATED | RR-019 | low | Regression; band 360-462 (vehicle_dynamics.md §3.3). RR-019 inertia unit slug*ft^2 ASSUMED. **G-02** |
| `inertia_pitch_Iyy` | 1500 | kg*m^2 | ESTIMATED | RR-019 | low | Regression; band 1360-1645. **G-02** |
| `inertia_yaw_Izz` | 1600 | kg*m^2 | ESTIMATED | RR-019, RR-028 | low | Regression; band 1500-1765; dynamic-index cross-check uses RR-028 (not read). **G-02** |
| `inertia_product_Ixz` | 0 | kg*m^2 | ASSUMED | — | low | Dev placeholder. **G-02** |
| `unsprung_mass_front` | 35 | kg | ESTIMATED | RR-362, RR-346 | medium | Range 30–40. Moves with each front wheel (PHYSICS_MODEL §7.16). Weighed parts of a 2016 ND road car: 34.9 kg; the Cup car's own wheel, tyre, disc and caliper were not weighed. **G-02** |
| `unsprung_mass_rear` | 35 | kg | ESTIMATED | RR-362, RR-346 | low | Range 30–40. 25.5 kg weighed and about 9.5 kg estimated on a 2016 ND road car. **G-02** |
| `fuel_capacity_cup` | — | m^3 | UNKNOWN | — | low | IMSA TR 3.13.5: fuel system as supplied; capacity not printed. **G-02** |

## 5. Suspension
| Parameter (JSON key) | Value | Unit | Status | Ref | Conf. | Notes |
|---|---|---|---|---|---|---|
| `front_architecture` | double wishbone, aluminium arms (Mazda) | text | VERIFIED | RR-005, RR-001 | high | Cup keeps Mazda arms/uprights (TR 3.12.13). |
| `rear_architecture` | multi-link (Mazda) | text | VERIFIED | RR-005, RR-001 | high |  |
| `dampers` | Penske Racing Shocks, sealed, externally adjustable compression and rebound, not driver-adjustable | text | VERIFIED | RR-011, RR-001, RR-010 | high | TR 3.12.15. |
| `spring_rate_front` | 500 | lbf/in | PUBLISHED-INCOMPLETE | RR-011 | medium | Printed 'Front Spring 500 2.25 ID x 7"', P/N 0000-04-5500-07; unit not printed, lbf/in assumed (US convention) = 87 563 N/m. lbf/in reading supported by ride-frequency plausibility (2-3 Hz; N/mm would give ~6.6 Hz), unit not confirmed (ADR-027, suspension.md §1). |
| `spring_rate_rear` | 300 | lbf/in | PUBLISHED-INCOMPLETE | RR-011 | medium | Printed 'Rear Spring 300 2.25 ID x 7"', P/N 0000-04-5300-07; unit assumed = 52 538 N/m. lbf/in reading supported by ride-frequency plausibility, unit not confirmed (ADR-027). |
| `spring_inner_diameter` | 2.25 | in | VERIFIED | RR-011 | high |  |
| `spring_free_length` | 7.0 | in | VERIFIED | RR-011 | high |  |
| `helper_spring` | fitted, P/N 0000-04-9927 | text | VERIFIED | RR-011, RR-010 | high | Rate unknown (helper_spring_rate). |
| `arb_front` | Flis Performance adjustable, P/N 0000-04-5606-FT | text | VERIFIED | RR-002, RR-010 | high | Page not re-read in v20. |
| `arb_front_bushing_bore` | 1.25 | in | PUBLISHED-INCOMPLETE | RR-002 | medium | Bushing size implies bar OD; solid/tube and wall unknown. |
| `arb_rear` | stock Mazda | text | VERIFIED | RR-010, RR-007 | high | Either bar may be disconnected (TSB 2022-01-13 #D, in homologation). |
| `damper_overall_length_front` | 19.05 | in | PUBLISHED-INCOMPLETE | RR-098, RR-011 | medium | Penske/Mazda Motorsports REV1 drawing p.4 '19.050' (primary, unit not printed; inches by context). Replaces 19.35 read from the low-resolution homologation v20 p.44 drawing (ADR-032). |
| `damper_overall_length_rear` | 19.51 | in | PUBLISHED-INCOMPLETE | RR-011, RR-098 | medium | Homologation v20 p.44 drawing; agrees with the Penske/Mazda Motorsports REV1 drawing p.4 (RR-098). Unit not printed (inches by context). |
| `damper_exposed_shaft_front` | 4.47 | in | PUBLISHED-INCOMPLETE | RR-011, RR-098 | medium | Homologation v20 p.44 drawing; agrees with the Penske/Mazda Motorsports REV1 drawing p.4 (RR-098). Unit not printed (inches by context). |
| `damper_exposed_shaft_rear` | 4.93 | in | PUBLISHED-INCOMPLETE | RR-011, RR-098 | medium | Homologation v20 p.44 drawing; agrees with the Penske/Mazda Motorsports REV1 drawing p.4 (RR-098). Unit not printed (inches by context). |
| `camber_limit_front` | -2.8 | deg | VERIFIED | RR-004, RR-001 | high | Michelin Precos: -2.81 deg and beyond allowed 0 stints; binding via TR 3.12.13d. |
| `camber_limit_rear` | -3.8 | deg | VERIFIED | RR-004, RR-001 | high | As above, -3.81 deg row. |
| `legal_adjustments` | ride height and rake (spring perches), toe F/R, camber F/R, caster, ARB link positions/lengths, damper compression/rebound | text | VERIFIED | RR-011 | high | v20 §1 c. |
| `third_springs_packers` | prohibited | text | VERIFIED | RR-001 | high | TR 3.12.13e, 3.12.15c. |
| `motion_ratio_front` | 0.67 | none | ESTIMATED | RR-091, RR-092, RR-093 | low | Front damper on the lower arm. ND road: 0.65 (RR-091), ~0.7 (RR-092), 0.65-0.70 (RR-093); range 0.65-0.71. Replaces the unapproved 1.0 from RR-053 (snippet). Check: gives near-equal ride frequencies F/R (~1.97/2.10 Hz) with the 500/300 lbf/in springs. Constant over travel (ASSUMED). docs/research/stage1_test_values_research.md §1; ADR-032. **G-04** |
| `motion_ratio_rear` | 0.9 | none | ASSUMED | — | low | Dev placeholder, no source; mandatory sensitivity sweep 0.7-1.0 (suspension.md §12). **G-04** |
| `damper_force_velocity` | Penske 'typical' F-v curves (damper_fv_*_typical, RR-097); stage 1 uses a linear damper per axle from the low-speed secant at 2 in/s shaft speed (damping_ratio_*) | text | ESTIMATED | RR-097 | medium | Linear damper over-damps kerbs and bumps above the knee (~0.04 m/s shaft) by about 3-6x (KNOWN_LIMITATIONS). docs/research/stage1_test_values_research.md §4; ADR-032. **G-04** |
| `damper_fv_front_typical` | -0.2492/-1445.7, -0.0508/-645, -0.0254/-489.3, 0/0, 0.0254/444.8, 0.0508/622.8, 0.2492/1045.3 | table[m/s, N] | PUBLISHED-INCOMPLETE | RR-097 | medium | Shaft velocity vs force, + = compression (inferred: the + branch moves with the HS compression lever), - = rebound. Read off the 'Typical Force Vs. Velocity Front Damper' plot (TSB p.3), mid bundle near 6/6, HS soft (HS-6 read as SOFT, inferred), +/-10 lbf. Not read by the stage-1 solver. docs/research/stage1_test_values_research.md §4. |
| `damper_fv_rear_typical` | -0.2504/-800.7, -0.0508/-422.6, -0.0254/-378.1, 0/0, 0.0254/333.6, 0.0508/476, 0.2504/689.5 | table[m/s, N] | PUBLISHED-INCOMPLETE | RR-097 | medium | As front, 'Typical Force Vs. Velocity Rear Damper'. HS hard (HS-2) compression is higher: ~145/150/200 lbf at 1/2/9.86 in/s. Rear rebound not stronger than compression: unusual, sign reading flagged. docs/research/stage1_test_values_research.md §4. |
| `damping_ratio_bump_front` | 0.8 | none | ESTIMATED | RR-097, RR-091 | low | Linear wheel-referred damping c = zeta * 2 sqrt(k_w m_corner) (m_corner = static corner mass), from the RR-097 curves' secant at 2 in/s shaft speed, c_wheel = c_shaft * MR^2 with MR 0.67 F / 0.88 R. zeta scales with MR. docs/research/stage1_test_values_research.md §4; ADR-032. **G-04** |
| `damping_ratio_rebound_front` | 0.85 | none | ESTIMATED | RR-097, RR-091 | low | Linear wheel-referred damping c = zeta * 2 sqrt(k_w m_corner) (m_corner = static corner mass), from the RR-097 curves' secant at 2 in/s shaft speed, c_wheel = c_shaft * MR^2 with MR 0.67 F / 0.88 R. zeta scales with MR. docs/research/stage1_test_values_research.md §4; ADR-032. **G-04** |
| `damping_ratio_bump_rear` | 1.1 | none | ESTIMATED | RR-097, RR-091 | low | Linear wheel-referred damping c = zeta * 2 sqrt(k_w m_corner) (m_corner = static corner mass), from the RR-097 curves' secant at 2 in/s shaft speed, c_wheel = c_shaft * MR^2 with MR 0.67 F / 0.88 R. zeta scales with MR. docs/research/stage1_test_values_research.md §4; ADR-032. **G-04** |
| `damping_ratio_rebound_rear` | 1 | none | ESTIMATED | RR-097, RR-091 | low | Linear wheel-referred damping c = zeta * 2 sqrt(k_w m_corner) (m_corner = static corner mass), from the RR-097 curves' secant at 2 in/s shaft speed, c_wheel = c_shaft * MR^2 with MR 0.67 F / 0.88 R. zeta scales with MR. docs/research/stage1_test_values_research.md §4; ADR-032. **G-04** |
| `helper_spring_rate` | — | N/m | UNKNOWN | — | low |  **G-04** |
| `arb_front_stiffness` | 47000 | N*m/rad | ESTIMATED | RR-094, RR-095, RR-096 | low | Axle roll stiffness referred to the wheels (k_ARB = K_phi/t^2). Flis bar: OD 1.25 in = bushing bore (ASSUMED), wall UNKNOWN (0.120-0.188 in), stock ND arm geometry (RR-094, excerpt only) and link MR 0.5 (RR-053, excerpt): 4.3 x stock bar (11 050 N*m/rad). Range 30 000-70 000 (wall, hole). Middle hole ASSUMED. docs/research/stage1_test_values_research.md §2; ADR-032. **G-04** |
| `arb_rear_stiffness` | 7800 | N*m/rad | ESTIMATED | RR-094, RR-096 | low | Stock ND rear bar solid 0.44 in, R 5.25 in, C 6.75 in, L 32.0 in (RR-094, excerpt only), G 79.3 GPa, Puhn arm-bending factor 0.73 -> 35 lbf/in at the bar ends; link MR 0.75 ASSUMED (0.6-0.9). Range 5 000-11 200 (12.1 mm bar variant: 10 700). docs/research/stage1_test_values_research.md §2; ADR-032. **G-04** |
| `hard_points` | — | m | UNKNOWN | — | low | Not needed since ADR-324: the movement tables (`geometry`) stand in for them. **G-04** |
| `geometry` | `config/vehicle/suspension/mx5_nd.json` | text | ESTIMATED | RR-072, RR-380, RR-340, RR-385 | medium | How each wheel leans, toes, moves out and forward and turns its hub carrier as it goes up and down (PHYSICS_MODEL §7.20.1). Meets Mazda's camber at five heights within one minute and its anti-dive and anti-lift angles; roll centres, toe and the driving slope are estimates. |
| `geometry_case` | middle | text | ESTIMATED | — | low | low, middle or high end of those estimates. |
| `rest_height_front` | 340 | mm | ASSUMED | RR-381, RR-116 | low | Range 320–360. Edge of the wing down to the wheel's centre with the driver on board: where in the tables the car stands. 20 mm below the road car. |
| `rest_height_rear` | 340 | mm | ASSUMED | RR-381, RR-116 | low | As the front. |
| `droop_from_rest_front` | 60 | mm | ESTIMATED | RR-350 | low | Range 40–90. At the wheel; the main spring is free at 59 mm. |
| `droop_from_rest_rear` | 55 | mm | ESTIMATED | RR-350 | low | Range 40–90. At the wheel; the main spring is free at 53 mm. |
| `droop_stop_rate` | 1 000 000 | N/m | ASSUMED | — | low | Range 500 000–2 000 000. Rebound stop of the damper, at the wheel. |
| `bump_stops` | linear (n = 1), rate 10 x wheel rate; gap UNKNOWN | text | ASSUMED | — | low | Dev placeholder rule (suspension.md §10). Part: bump_stop_part (VERIFIED); gap and rate: bump_stop_gap_from_static, bump_stop_rate_factor (ASSUMED). **G-04** |
| `wheel_travel_and_bump_stop_gap` | — | m | UNKNOWN | — | low | Penske REV1 drawing (RR-098): exposed shaft at full extension 4.470 in F / 4.93 in R; bump-rubber length and static shaft position not published. Bound: droop-to-metal wheel travel <= stroke/MR (~170 mm F, ~142 mm R). **G-04** |
| `bump_stop_part` | Mazda bump rubber F151-28-775B on the damper shaft under the upper mount, Penske spacer DS-MX5CUP | text | VERIFIED | RR-098 | high | Penske/Mazda Motorsports MX-5 Cup adjustable coilover manual REV1 p.2-3. Free length and force-deflection curve not published. |
| `bump_stop_gap_from_static` | 0.05 | m | ASSUMED | — | low | Wheel travel beyond static compression before the bump rubber acts. No data (wheel_travel_and_bump_stop_gap UNKNOWN). Was a stage-1 TEST-VALUE; kept by ADR-032. With MR_f 0.67 the stop is reached at about half the load it was with 1.0: check braking logs. docs/research/stage1_test_values_research.md §3. **G-04** |
| `bump_stop_rate_factor` | 10 | none | ASSUMED | — | low | Linear bump-stop rate = factor x wheel rate (suspension.md §3.2 dev placeholder). Elastomer stops are progressive; an absolute rate would not change with MR or spring (proposal to simulation-engineer). docs/research/stage1_test_values_research.md §3. **G-04** |
| `static_camber_front` | -2.8 | deg | PUBLISHED-INCOMPLETE | RR-116, RR-073 | medium | Cup baseline setup (Flis 2025 guide p.25), equal to the legal limit. Acts since ADR-324. **G-11** |
| `static_camber_rear` | -3.0 | deg | PUBLISHED-INCOMPLETE | RR-116, RR-073 | medium | As the front, inside the -3.8 deg limit. Acts since ADR-324. **G-11** |
| `toe_front` | -1.5 | mm | PUBLISHED-INCOMPLETE | RR-116, RR-073 | medium | Per tyre, + = toe-in, across `toe_measurement_diameter`. Standard since ADR-250; replaces `static_toe_front_rear` (0, not read). |
| `toe_rear` | 1.0 | mm | PUBLISHED-INCOMPLETE | RR-116, RR-073 | medium | As `toe_front`. |
| `default_setup_other` | — | text | UNKNOWN | — | low | Ride heights/rake, ARB setting, damper clicks: no series setup guide found. **G-11** |

## 6. Steering
| Parameter (JSON key) | Value | Unit | Status | Ref | Conf. | Notes |
|---|---|---|---|---|---|---|
| `steering_rack` | Mazda OEM 2023 rack NA1J-32-110F required on 2025-MY Cup cars; rack as supplied | text | VERIFIED | RR-012, RR-001 | high | TSB #2026-01-08; TR 3.12.13f. |
| `steering_ratio` | 15.5 | none | PUBLISHED-INCOMPLETE | RR-005, RR-071 | medium | On-centre overall ratio 15.5:1, road ND 2016 (RR-071) and 2019 (RR-005); Cup rack NA1J-32-110F identity with the road spec not confirmed. Manual lock angles imply 13.9 average to lock (RR-072); variable ratio UNKNOWN. ADR-032. |
| `steering_turns_lock_to_lock` | 2.7 | none | ASSUMED | RR-005 | medium | Road ND2 value. |
| `steering_wheel_lock_each_side` | 486 | deg | ASSUMED | RR-005 | medium | Derived: 2.7 turns / 2 (= 8.482 rad). |
| `mean_road_wheel_lock` | 31.4 | deg | ASSUMED | RR-005 | medium | Derived, constant ratio: 486 deg / 15.5 (= 0.5473 rad). The 2016 manual gives 37.7/32.1 deg inner/outer (mean 34.9 deg, RR-072, max_wheel_angle_*); the derived value is kept until a ratio map exists (steering_geometry.md §8 item 8). |
| `max_wheel_angle_inner` | 37.7 | deg | PUBLISHED-INCOMPLETE | RR-072 | medium | 37 deg 42 min +/-3 deg, road ND1 2016 shop manual, used for the 2023 rack. Not read by the stage-1 solver. docs/research/steering_geometry.md §2. |
| `max_wheel_angle_outer` | 32.1 | deg | PUBLISHED-INCOMPLETE | RR-072 | medium | 32 deg 06 min +/-3 deg (as inner). Ackermann at lock ~54 % (ESTIMATED, very uncertain, docs/research/steering_geometry.md §2.3). |
| `turning_circle_kerb_to_kerb` | 9.39 | m | VERIFIED | RR-071 | high | Diameter, road ND 2016 (30.8 ft). Road value; Cup tyre/wheel offset differ slightly. |
| `turning_circle_wall_to_wall` | 10.4 | m | PUBLISHED-INCOMPLETE | RR-076 | low | Diameter; unsourced secondary (roadster.blog). |
| `eps` | Mazda OEM electric power steering, rack-mounted assist, retained | text | VERIFIED | RR-001, RR-005 | high | TR 3.12.13f rack as supplied; road spec EPAS. |
| `eps_type` | dual-pinion EPAS | text | VERIFIED | RR-071 | high | Road ND 2016 spec sheet; retained in the Cup car (eps). Cup assist map UNKNOWN (eps_calibration). |
| `eps_calibration` | — | text | UNKNOWN | — | low | Assist map of the Cup car not published. **G-13** |
| `steering_column` | Mazda OEM tilt (NA1J-32-100) or tilt-telescopic (ND6N-32-100) | text | VERIFIED | RR-002 | high | Homologation v18 p.8. |
| `steering_wheel` | free choice, quick release required | text | VERIFIED | RR-001 | high | TR 3.11.2. |
| `rack_c_factor` | — | m | UNKNOWN | — | low | Rack travel per pinion revolution (m/rev). **G-13** |
| `ratio_variation_with_angle` | — | text | UNKNOWN | — | low |  **G-13** |
| `ackermann_fraction` | 0 | none | ASSUMED | — | low | Dev placeholder for tests (steering.md §7); true value UNKNOWN. **G-04** |
| `caster_angle` | 8.3 | deg | ESTIMATED | RR-072, RR-011 | low | Road spec 7.4-8.3 deg +/-1 deg by ride height (RR-072, road VERIFIED); Cup car lowered -> lowest-height band. Adjustable (RR-002 p.3). docs/research/steering_geometry.md §3.1; ADR-032. **G-04** |
| `kingpin_inclination` | 13.88 | deg | PUBLISHED-INCOMPLETE | RR-072 | medium | 13 deg 53 min (0.2423 rad), 'reference value', road ND1 2016 shop manual (RR-072). docs/research/steering_geometry.md §3.1; ADR-032. **G-04** |
| `mechanical_trail` | 0.044 | m | ESTIMATED | RR-072 | low | Caster 8.3 deg x loaded radius 0.300 m, caster offset assumed 0; range 0.039-0.046 m. Was a stage-1 TEST-VALUE (0). docs/research/steering_geometry.md §3.2; ADR-032. **G-04** |
| `scrub_radius` | 0.015 | m | ESTIMATED | RR-077 | low | + = contact point outboard. No published ND value; earlier-MX-5 claims 0...+15 mm (RR-077, excerpt) + Cup ET40 wheel vs OEM ET45 = +5 mm; sweep 0...0.030 m. Was a stage-1 TEST-VALUE (0). docs/research/steering_geometry.md §3.3; ADR-032. **G-04** |
| `kingpin_track` | 1.465 | m | ESTIMATED | RR-001 | low | Front track 1.495 m - 2 x scrub radius 0.015 m. docs/research/steering_geometry.md §8 item 6; ADR-032. **G-04** |
| `eps_assist_gain` | — | none | UNKNOWN | — | low | FFB only. **G-13** |
| `coulomb_friction_at_wheel` | — | N*m | UNKNOWN | — | low | FFB only. **G-13** |
| `viscous_damping_at_wheel` | — | N*m*s/rad | UNKNOWN | — | low | FFB only. **G-13** |
| `steering_inertia_at_wheel` | — | kg*m^2 | UNKNOWN | — | low | Only if a dynamic column is modelled. **G-13** |

## 7. Tyres and wheels
| Parameter (JSON key) | Value | Unit | Status | Ref | Conf. | Notes |
|---|---|---|---|---|---|---|
| `tyre_dry` | Michelin Pilot Sport Competition 20/61-17, compound H (Hard), MSPN 58304, all four corners | text | VERIFIED | RR-003, RR-011 | high | Required from 2024 season (ADR-022). Michelin Precos sheet names it 'Pilot Sport Cup^T H1' (product name open). '215/40R 17' appears only in marketing copy (RR-007, RR-010) and the owner's brief: rejected as spec value, recorded as a naming discrepancy. |
| `tyre_wet` | Michelin 20/61-17 P2H, MSPN 18613 | text | VERIFIED | RR-003 | high |  |
| `tyre_max_load` | 3900 | N | VERIFIED | RR-004 | high | Published 390 daN (static + dynamic). |
| `tyre_max_speed` | 240 | km/h | VERIFIED | RR-004 | high |  |
| `rim_width` | 7.5 | in | VERIFIED | RR-004, RR-011 | high | Nominal rim 7.5 J 17; Rays 17 x 7-1/2. |
| `rim_diameter` | 17 | in | VERIFIED | RR-004, RR-011 | high |  |
| `min_cold_pressure_dry` | 1.5 | bar | VERIFIED | RR-004 | high |  |
| `min_hot_pressure_unbanked` | 2.0 | bar | VERIFIED | RR-004 | high | 1.9 bar column = 0 stints at every camber (tracks without banking). |
| `scrutineering_pressure` | 30.0 | psi | VERIFIED | RR-001 | high | Inspection pressure +/-0.5 psi, Art. 3.4.8; not a running pressure. |
| `wheel` | Rays forged 17 x 7-1/2 x 40, P/N 0000-04-5806 | text | VERIFIED | RR-011, RR-010 | high |  |
| `wheel_offset` | 0.04 | m | PUBLISHED-INCOMPLETE | RR-011 | medium | Printed '40'; mm assumed. |

### 7a. Tyre model block (`tyre`, MX5-T1, ADR-027; one set for all four corners)
Rows marked as dev placeholder wait for calibration C1 (`docs/research/tyres.md` §6).

| Parameter (JSON key) | Value | Unit | Status | Ref | Conf. | Notes |
|---|---|---|---|---|---|---|
| `model` | MX5-T1: simplified Magic Formula from physical targets; normalised-slip combined slip; brush-trail Mz; relaxation states; camber (ADR-324). | text | ASSUMED | RR-027 | medium | Model choice approved in ADR-027; equations per tyres.md §4. RR-027 (Pacejka) cited, not read. |
| `load_nominal` | 2752 | N | ASSUMED | RR-001 | high | Definition: 1122.6 kg x 9.80665 / 4, static corner load at minimum weight. |
| `load_max` | 3900 | N | VERIFIED | RR-004 | high | Michelin rated load (390 daN). Same value as tyres_wheels.tyre_max_load. |
| `load_clamp_model` | 5850 | N | ASSUMED | RR-004 | medium | 1.5 x rated load; numerical clamp. |
| `radius_unloaded` | 0.3035 | m | PUBLISHED-INCOMPLETE | RR-344, RR-003 | medium | Range 0.3015–0.3055. Half of the published inflated diameter of 607 mm; rim and pressure not stated. Was 0.305 from the size name (ADR-027). |
| `radius_effective_rolling` | 0.3 | m | ESTIMATED | RR-003 | medium | From the size designation (ADR-027). Check against onboard rpm/speed data (ADR-023). |
| `width` | 0.2 | m | ASSUMED | RR-003 | low | Size reading '20' as ~20 cm tread width. |
| `contact_pressure` | 206800 | Pa | ASSUMED | RR-001 | low | Taken equal to the 30 psi scrutineering pressure. |
| `mu_x_peak_nominal` | 1.3221 | none | ESTIMATED | RR-059, RR-110 to RR-112 | low | Range 1.20–1.58. Refitted road tyre (ADR-324) x 1.136 (ADR-037). Not measured on this tyre. **G-01** |
| `mu_y_peak_nominal` | 1.2787 | none | ESTIMATED | RR-059, RR-110 to RR-112 | low | Range 1.16–1.53. As `mu_x_peak_nominal`. **G-01** |
| `mu_load_sensitivity_x` | -0.1 | none | ASSUMED | — | low | Dev placeholder, NOT Michelin data; replace in calibration C1 (tyres.md §6). ADR-027. **G-01** |
| `mu_load_sensitivity_y` | -0.1 | none | ASSUMED | — | low | Dev placeholder, NOT Michelin data; replace in calibration C1 (tyres.md §6). ADR-027. **G-01** |
| `slip_stiffness_x_normalised` | 20 | none | ASSUMED | — | low | Dev placeholder, NOT Michelin data; replace in calibration C1 (tyres.md §6). ADR-027. **G-01** |
| `cornering_stiffness_y_normalised` | 20 | 1/rad | ASSUMED | — | low | Dev placeholder, NOT Michelin data; replace in calibration C1 (tyres.md §6). ADR-027. **G-01** |
| `load_at_max_cornering_stiffness_factor` | 2.0 | none | ASSUMED | — | low | Dev placeholder, NOT Michelin data; replace in calibration C1 (tyres.md §6). ADR-027. **G-01** |
| `slip_stiffness_x_load_factor` | 0 | none | ASSUMED | — | low | Dev placeholder, NOT Michelin data; replace in calibration C1 (tyres.md §6). ADR-027. **G-01** |
| `slip_ratio_at_peak` | 0.1 | none | ASSUMED | — | low | Dev placeholder, NOT Michelin data; replace in calibration C1 (tyres.md §6). ADR-027. **G-01** |
| `slip_angle_at_peak` | 0.1 | rad | ASSUMED | — | low | Dev placeholder, NOT Michelin data; replace in calibration C1 (tyres.md §6). ADR-027. **G-01** |
| `sliding_ratio_x` | 0.8 | none | ASSUMED | — | low | Dev placeholder, NOT Michelin data; replace in calibration C1 (tyres.md §6). ADR-027. **G-01** |
| `sliding_ratio_y` | 0.8 | none | ASSUMED | — | low | Dev placeholder, NOT Michelin data; replace in calibration C1 (tyres.md §6). ADR-027. **G-01** |
| `camber_mu_loss` | 7 | 1/rad^2 | ESTIMATED | RR-387, RR-388 | low | Range 4–13. Two fitted racing tyres give 4.6 and 9.7. This tyre's own value is UNKNOWN (ADR-324). **G-01** |
| `camber_stiffness` | 1.4 | 1/rad | ESTIMATED | RR-354, RR-345, RR-386, RR-389 | low | Range 0.55–2.0. Side force per lean and load of a rolling tyre without slip. This tyre's own value is UNKNOWN (ADR-324). **G-01** |
| `camber_thrust_at_peak` | 0.4 | none | ESTIMATED | RR-386, RR-387, RR-388 | low | Range 0–1. Share of that force that is left at the limit of grip. **G-01** |
| `relaxation_length_long` | 0.3 | m | ESTIMATED | RR-027, RR-022 | low | Rule of thumb sigma ~ wheel radius (passenger tyres; race tyres likely shorter). Via RR-022 until the RR-027 page is cited. **G-10** |
| `relaxation_length_lat` | 0.3 | m | ESTIMATED | RR-027, RR-022 | low | As above. **G-10** |
| `low_speed_blend_speed` | 3 | m/s | ASSUMED | — | medium | Numerical treatment (tyres.md §4.7; ADR-026). |
| `low_speed_damping_ratio` | 0.5 | none | ASSUMED | — | medium | Numerical treatment. Lateral only since ADR-036.1. |
| `carcass_damping_ratio_long` | 0.5 | none | ASSUMED | RR-027 (not read) | low | Longitudinal carcass/tread damper on σκ̇′, non-fading, zero in steady state (ADR-036.1, KL-047 fix F-1). 0.5 reuses the old low-speed ratio; source needed. KL-054. **G-10** |
| `rolling_resistance_smoothing_speed` | 0.1 | m/s | ASSUMED | — | medium | Numerical treatment. |
| `rolling_resistance_coeff` | 0.012 | none | ESTIMATED | RR-100, RR-029 | low | Car tyres 0.0062-0.015, ordinary car tyres on concrete 0.010-0.015 (RR-100); race compound and low pressure push up: range 0.010-0.020. Constant with speed (ASSUMED) until RR-029 is read. Was a stage-1 TEST-VALUE (0). docs/research/stage1_test_values_research.md §6; ADR-032. **G-10** |
| `vertical_stiffness` | 235 000 | N/m | ESTIMATED | RR-341, RR-367, RR-344 | low | Range 200 000–290 000. At the standard warm pressure, by a published formula for radial road tyres. **G-10** |
| `vertical_stiffness_pressure_gain` | 0.75 | none | ESTIMATED | RR-343, RR-341 | medium | Range 0.6–0.9. Relative change of the stiffness per relative change of gauge pressure. |
| `vertical_damping` | 200 | N*s/m | ASSUMED | RR-342, RR-345 | low | Range 50–500. Rolling tyre, 3 to 4 % of critical at wheel hop. |
| `wheel_mass` | 16.5 | kg | ASSUMED | — | low | Range 15–18. Tyre 9 kg and forged wheel 7.5 kg, both ASSUMED. Recorded only; part of the unsprung mass. **G-10** |
| `wheel_spin_inertia` | 0.96 | kg*m^2 | ESTIMATED | RR-003, RR-048, RR-099 | low | Sum of parts: tyre 9 kg (ASSUMED, 8-10) annulus 0.216-0.305 m = 0.63; forged 17x7.5 wheel 7.5 kg (ASSUMED) = 0.26; disc+hat 0.077 F / 0.054 R; hub 0.003; rear half-shaft ~0.006 -> 0.97 F / 0.95 R; one value for all wheels. Range 0.85-1.10. Was a stage-1 TEST-VALUE (1.0). docs/research/stage1_test_values_research.md §5; ADR-032. **G-10** |

## 8. Brakes
ADR-024: ABS/EBD hardware VERIFIED, modelled active (ASSUMED), calibration UNKNOWN; bias is a fixed property, not a setup item.

| Parameter (JSON key) | Value | Unit | Status | Ref | Conf. | Notes |
|---|---|---|---|---|---|---|
| `front_kit` | Brembo front brake kit P/N 0000-03-5423, required (TSB 2022-12-21 #A) | text | VERIFIED | RR-011, RR-002, RR-016 | high | v20 §1 a iii; TSB contents: calipers, brackets, front rotors with hats, hardware; no rear parts. |
| `front_calipers` | Brembo Racing 4-piston, floating vented rotors | text | VERIFIED | RR-010, RR-007 | medium | Equipment-list wording. |
| `pads` | PAGID front 0000-03-5106-61, rear 0000-03-5116-29 | text | VERIFIED | RR-002 | high | Brake section not re-read in v20. |
| `rear_brake` | Mazda stock: 11-in solid disc, single-piston floating caliper | text | ASSUMED | RR-005, RR-002, RR-016 | medium | Homologation lists no rear brake change (RR-002 p.3: stock unless listed); Brembo kit has no rear parts (RR-016). |
| `rear_disc_diameter` | 11 | in | ASSUMED | RR-005 | medium | Road ND2 value (0.2794 m). |
| `bias_adjustment` | not permitted; bias is a fixed vehicle property | text | VERIFIED | RR-002 | high | Allowed-adjustments list (v18 p.3) has no bias adjuster; anything not listed is banned (ADR-024). |
| `abs_hardware` | Mazda OEM 2023 ABS/EBD unit NGY0-43-7A0, SAS module and four ABS wheel-speed sensors required on 2025-MY Cup cars | text | VERIFIED | RR-012 | high | TSB #2026-01-08 (ADR-024). |
| `abs_active` | Cup: off in the sim; road: modelled (idealised) | text | ASSUMED | RR-012, RR-002 | medium | Corrected 2026-12-21 (ADR-036.2): the sim has no ABS. Open question for Flis: active in race trim, with which calibration? |
| `ebd_enabled` | 1 | none | ASSUMED (Cup) / VERIFIED (road, RR-179) | RR-012, RR-179 | medium | EBD model (ADR-036.2): rear service-brake torque ≤ R_e |F_x0,rear(κ′_front)|; behaviour ASSUMED, calibration UNKNOWN. KL-055 |
| `ebd_cutout_speed` | 2.0 | m/s | ASSUMED | — | low | EBD off below this contact speed; no source read. KL-055 |
| `abs_enabled` | road 1 / Cup 0 | none | VERIFIED (road, RR-179) / ASSUMED off (Cup; race-trim status UNKNOWN, RR-012) | RR-179, RR-012 | medium | Idealised slip-regulator ABS, ADR-036.2 stage D, KL-056 |
| `abs_target_slip_fraction` | 0.8 | none | ASSUMED | — | low | Fraction of tyre peak slip; below the peak for a stable torque limit. Not tuned to RT-4. KL-056 |
| `abs_calibration` | — | text | UNKNOWN | — | low | Cup calibration UNKNOWN (ADR-024). **G-07** |
| `front_disc_diameter` | — | m | UNKNOWN | — | low | 310 mm figure comes from a search excerpt of RR-048 (unreachable page): NOT approved until read (ADR-024). **G-07** |
| `front_disc_thickness` | — | m | UNKNOWN | — | low | 28 mm from the same excerpt (RR-048): not approved. **G-07** |
| `front_pistons_per_caliper` | 4 | none | VERIFIED | RR-007, RR-010 | medium | 4-piston; opposed 2+2 layout ASSUMED. |
| `front_piston_diameters` | — | m | UNKNOWN | — | low | Search excerpt of RR-048 (not read; ADR-027: no value rests on it alone) lists 36 mm and 30 mm seal kits (0000-03-5444, 0000-03-5441): one 36 + one 30 mm piston per side. Used only inside the approved ESTIMATED brake_torque_max_front_per_wheel. **G-07** |
| `rear_piston_diameter` | — | m | UNKNOWN | — | low | DRI 4204130 ND rear caliper listing (RR-099, excerpt, not read): 38 mm. Used only inside brake_torque_hardware_rear_per_wheel. **G-07** |
| `front_effective_radius` | — | m | UNKNOWN | — | low | Pad centroid radius. **G-07** |
| `rear_effective_radius` | — | m | UNKNOWN | — | low |  **G-07** |
| `pad_friction_front` | — | none | UNKNOWN | — | low | PAGID compound; not published. **G-07** |
| `pad_friction_rear` | — | none | UNKNOWN | — | low |  **G-07** |
| `brake_bias_front_fraction` | — | none | UNKNOWN | — | low | Fixed (not adjustable). Hardware at equal pressure ~0.62 front (excerpt piston sizes, stage1_test_values_research.md §7); the road car's EBD limits the rear. Stage-1 effective 2000/(2000+670) = 0.75 (calibration, ADR-032). **G-07** |
| `max_line_pressure` | — | Pa | UNKNOWN | — | low | p_max at full pedal. The approved torques assume 100 bar (ASSUMED, stage1_test_values_research.md §7). **G-07** |
| `pedal_ratio_booster_master_cylinder` | — | text | UNKNOWN | — | low | OEM, mechanical functions as delivered (RR-001 3.12.6). **G-07** |
| `brake_torque_max_front_per_wheel` | 2000 | N*m | ESTIMATED | RR-048, RR-016 | low | T = mu_pad p A_eff r_eff = 0.45 (ASSUMED) x 100 bar (ASSUMED) x 3.449e-3 m^2 (36+30 mm per side, RR-048 excerpt) x 0.128 m (ASSUMED) = 1990 N*m; range 1700-2500. Was a stage-1 TEST-VALUE (1500). docs/research/stage1_test_values_research.md §7; ADR-032. |
| ~~`brake_torque_max_rear_per_wheel`~~ | ~~670~~ | N*m | RETIRED | ADR-032, ADR-036.2 | — | Calibration standing in for EBD; removed from the DB 2026-12-21. The solver now reads `brake_torque_hardware_rear_per_wheel` (1200, ESTIMATED) behind EBD. |
| `brake_torque_hardware_rear_per_wheel` | 1200 | N*m | ESTIMATED | RR-099, RR-005 | low | 0.45 (ASSUMED) x 100 bar (ASSUMED) x 2.268e-3 m^2 (38 mm floating, RR-099 excerpt) x 0.118 m (ASSUMED, 280 mm disc) = 1204 N*m. Not read by the stage-1 solver (EBD missing). docs/research/stage1_test_values_research.md §7. |
| `disc_mass_thermal_properties` | — | text | UNKNOWN | — | low | Not used before Phase 4. **G-07** |

## 9. Aerodynamics
No downforce is entered (ADR-027). CdA is a dev placeholder. Since 2026-12-24 the solver applies drag on both cars (PHYSICS_MODEL §7.7). Road base `drag_area_CdA` is 0.7 ASSUMED (RR-054, range 0.58–0.85; was UNKNOWN).

| Parameter (JSON key) | Value | Unit | Status | Ref | Conf. | Notes |
|---|---|---|---|---|---|---|
| `moveable_aero` | prohibited while the car is moving | text | VERIFIED | RR-001 | high | Art. 3.6.1. |
| `bodywork` | as-delivered Cup components | text | VERIFIED | RR-001 | high | Art. 3.7.1. |
| `drag_area_CdA` | 0.7 | m^2 | ASSUMED | RR-054 | low | Dev placeholder: unsourced road-car Cd 0.39 (RR-054, not read) x estimated A 1.80 m^2; sensitivity 0.60-0.85. Replace by calibration (ADR-027). **G-08** |
| `frontal_area` | — | m^2 | UNKNOWN | — | low | 1.80 m^2 is only an input to the CdA placeholder, not a value. **G-08** |
| `lift_area_ClA_front` | 0 | m^2 | ASSUMED | — | low | True value UNKNOWN. No downforce is entered without data (DB §4, ADR-027). **G-08** |
| `lift_area_ClA_rear` | 0 | m^2 | ASSUMED | — | low | As above. **G-08** |
| `drag_application_height` | = cg_height | text | ASSUMED | — | low | aerodynamics.md §11. |
| `environment_default` | ISA sea level (ISO 2533), dry air, no wind | text | ASSUMED | RR-047 | medium | aerodynamics.md §11; RR-047 not read. |

## 10. Gap groups and approximation strategies

Ranked detail, sensitivity and ways to obtain each one: `docs/UNKNOWN_PARAMETERS.md`. Any value that fills a gap becomes ESTIMATED or ASSUMED, cites a registered method, and needs director approval. Calibrations go in DECISIONS.md.

| # | Gap | Approximation strategy |
|---|---|---|
| G-01 | Tyre force & moment model (Fx, Fy, Mz vs slip, load, camber, pressure), peak μ, load sensitivity | MX5-T1 simplified MF from physical targets (ADR-027), dev placeholders now; calibration C1 (literature ranges) → C2 (Cup data logs) → C3 (proxy data such as RR-021, licence permitting) |
| G-02 | CG height and lateral offset, Cup weight split, Ixx/Iyy/Izz, unsprung masses, Cup fuel capacity | Regression estimates (RR-019) for h and inertias, road 52/48 split, with sensitivity sweeps; replace by corner weights / measurement |
| G-03 | Full-load torque curve | Done: power-law fall-off through the four road facts (ESTIMATED ≥ 4000 rpm), placeholder below; replace with dyno or onboard-data reconstruction |
| G-04 | Motion ratios, damper curves, helper rate, ARB stiffness, hard points, travel/bump stops, Ackermann/caster | Corner spring–dampers from stage 1 (ADR-025); wheel rate k·MR²; rear MR placeholder 0.9 with sweep 0.7–1.0; front MR UNKNOWN until RR-053 is read or measured; bilinear dampers from damping ratio **2026-12-18 (ADR-032):** front MR 0.67, ARBs 47 000/7 800 N·m/rad, per-axle damping from Penske typical curves (RR-097), bump-stop part VERIFIED, gap/rate ASSUMED; steering geometry (KPI, caster, trail, scrub) ESTIMATED. |
| G-05 | LSD preload and locking (accel/decel) | Friction-LSD model (preload + accel/decel locking) with dev placeholders; never an open diff by default |
| G-06 | Engine inertia, friction/engine braking, limiter type, throttle map, idle | Dev placeholders (inertia 0.15 kg·m², quadratic engine braking, linear map, 50 rpm hysteresis); free-rev video for inertia **2026-12-18 (ADR-032):** idle-controller band and clamp are sim settings (`config/sim/sim_settings.json`), not car data; idle target 900 vs 850 rpm conflict open. |
| G-07 | Brake disc/piston sizes, master cylinder, bias, pad μ, ABS active state and calibration | Read the Brembo kit page (RR-048) before using any size; fixed bias and p_max as calibration values with a DECISIONS entry; ABS modelled active (ADR-024) behind a test switch **2026-12-18 (ADR-032):** front 2 000 N·m ESTIMATED; rear 670 N·m ASSUMED calibration standing in for EBD (hardware ≈ 1 200 N·m); piston sizes from RR-048/RR-099 excerpts only. |
| G-08 | CdA, frontal area, lift F/R | CdA 0.70 m² placeholder (sweep 0.60–0.85); lift 0; calibrate CdA against a documented top speed or coast-down |
| G-09 | Clutch capacity, shift time | Shift 0.060 s inside the published < 0.100 s bound; clutch capacity placeholder; clutch for launch only |
| G-10 | Tyre vertical stiffness, loaded/rolling radius, relaxation length, rolling resistance, mass and spin inertia | Radii ESTIMATED from size; relaxation 0.30 m rule of thumb; weigh a tyre/wheel **2026-12-18 (ADR-032):** wheel spin inertia 0.96 kg·m² and rolling resistance 0.012 ESTIMATED. **2027-01-02 (ADR-323):** vertical stiffness by formula and wheel mass ESTIMATED with ranges; a measured load-deflection curve of this tyre is still missing. |
| G-11 | Default team setup (alignment, ride heights, clicks) | Values inside legal limits, exposed as setup |
| G-12 | Driveline efficiency and inertias | Placeholders 0.98 per mesh, 0.96 hypoid, inertias lumped; RR-035 when read |
| G-13 | Steering assist (EPAS) map and friction | Needed for force feedback only; literature EPAS model, flagged |

## 11. Open checks
- Spring-rate unit (lbf/in assumed) and wheel-offset unit (mm assumed): ask Flis Performance.
- Re-read the damper drawing (v20 p.44) at higher resolution. Done for length via the Penske REV1 drawing (RR-098): front 19.050 in replaces 19.35 in (ADR-032).
- Re-read the brake, differential and front-ARB pages in v20.
- Is ABS active in race trim, and with which calibration? (ADR-024; ask Flis.)
- SADEV ratio reading: confirm with onboard rpm/speed in two gears or with SADEV/Flis (ADR-023).
- Did Cup cars receive the 2024-MY asymmetric LSD? (RR-055)
- Read RR-048 (Brembo kit page) directly: the approved front brake torque rests on its piston sizes (excerpt only). RR-053 is superseded for the front MR by RR-091–RR-093 (ADR-032).
- Tyre product name: Pilot Sport Competition vs Pilot Sport Cup^T H1 (ADR-022).
- mazdamotorsports.com (Cup car page, ND.2 documentation, Brembo kit page) did not respond on 2026-12-15; retry for brake sizes and any spec sheet.
