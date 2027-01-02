# UNKNOWN PARAMETERS — ranked by effect on simulation accuracy

DB §12 T3 / ADR-020. Owner: `technical-researcher`. **Re-ranked 2026-12-15 after ADR-022 to ADR-027 were applied** to `config/vehicle/mx5_cup_2026.json` (schema 1.1.0); **updated 2026-12-18 for ADR-032** (schema 1.2.0, vehicle definition v1.1).

This file lists every parameter in the database that is not VERIFIED or PUBLISHED-INCOMPLETE. That is **130 of 219** (schema 1.2.0): 29 UNKNOWN (`value null`), 71 ASSUMED (of which most are *dev placeholders*; one, `brakes.brake_torque_max_rear_per_wheel`, is a documented calibration standing in for EBD), and 30 ESTIMATED. (Before ADR-032: 123 of 202, 39 / 70 / 14.)

**How the ranking works.** Rank = how strongly the parameter drives what a time-trial driver feels and what the validation lab (DB §6) measures (cornering limit, braking, acceleration, transient response), times how uncertain the stored value is now. A dev placeholder counts as fully uncertain. An ESTIMATED value with a stated band counts as partly known. The sensitivity notes are **reasoning from textbook relations, not measurements**. No number below is vehicle data.

**Rule (ADR-018):** the sim must not run on an UNKNOWN value. A dev placeholder lets code and tests run, but no handling conclusion may rest on it.

Symbols: $m$ mass [kg], $g$ gravitational acceleration [m/s²], $a_y$ lateral acceleration [m/s²], $h$ CG height [m], $t$ track [m], $L$ wheelbase [m], $\mu$ tyre friction coefficient [–], $r$ tyre radius [m], $i$ overall ratio [–], $\omega_e$ engine speed [rad/s], $v$ speed [m/s], $MR$ motion ratio [–].

---

## What changed on 2026-12-18 (ADR-032)
- The stage-1 TEST-VALUEs are gone: every value the stage-1 model reads is now in the DB. Front MR 0.67, ARBs, per-axle damping (Penske typical curves, RR-097), wheel spin inertia, rolling resistance and brake torques are ESTIMATED; bump-stop gap/rate and the rear brake (EBD stand-in) are ASSUMED. Steering KPI, caster, trail and scrub are no longer UNKNOWN.
- The idle controller band and clamp left the vehicle data: they are sim settings (`config/sim/sim_settings.json`).
- Ranks are unchanged; the suspension and brake items stay high because most new values are low-confidence estimates.

## What changed in the 2026-12-15 re-rank
- **Torque curve (was rank 3) → rank 7.** It is now ESTIMATED from 4000 to 7500 rpm through all four published road facts (ADR-027). The engine lives in 5750–7500 rpm on track, so the remaining doubt is "is the Cup engine the road engine?" (about ±3 %).
- **SADEV ratios (was rank 5) → rank 8.** ADR-023 adopted one reading at medium confidence. The 34 % binary risk is now bounded by the tyre speed rating.
- **Brakes (was rank 7) → rank 4.** Bias, line pressure and pad μ are still UNKNOWN and are needed before any brake code. ABS behaviour is ASSUMED active (ADR-024) and its calibration is UNKNOWN.
- **Suspension (was rank 4) → rank 3.** The front motion ratio is still UNKNOWN (the only source is a snippet, not approved) and both ARB stiffnesses are UNKNOWN. These set the front/rear balance.
- **Tyre structure (was rank 9) → "blocking" list.** Four values stay UNKNOWN and stop Phase 3.

## Blocks the simulation now (UNKNOWN, needed before the stage that uses them)
| Key | Needed by | Gap |
|---|---|---|
| `suspension.helper_spring_rate`, `suspension.wheel_travel_and_bump_stop_gap`, `suspension.hard_points` | nothing today: since ADR-324 movement tables and droop limits stand in for them | G-04 |

Since ADR-032 the stage-1 model reads no UNKNOWN value and no TEST-VALUE. Brake bias and line pressure stay UNKNOWN as values; stage 1 uses approved per-wheel torques instead.

Each needs an approved ESTIMATED value (registered method) or an ASSUMED dev placeholder before that code runs.

---

## Rank 1 — Tyre force targets · G-01
Keys (all ASSUMED dev placeholders): `tyre.mu_x_peak_nominal`, `mu_y_peak_nominal`, `mu_load_sensitivity_x/_y`, `slip_stiffness_x_normalised`, `cornering_stiffness_y_normalised`, `load_at_max_cornering_stiffness_factor`, `slip_stiffness_x_load_factor`, `slip_ratio_at_peak`, `slip_angle_at_peak`, `sliding_ratio_x/_y`, `camber_mu_loss`, `camber_stiffness`, `camber_thrust_at_peak`. The last three are ESTIMATED since 2027-01-02 (ADR-324) from four fitted tyres: 7 (4–13) /rad², 1.4 (0.55–2.0) /rad and 0.4 (0–1); the friction follows the refitted road tyre. They decide the best camber and a good part of the understeer. A cornering test of the tyre at two lean angles would replace them.

- **Why it matters.** Every force except gravity and aero passes through the contact patches. Peak μ sets the cornering, braking and traction limits. Cornering stiffness sets steering response. Load sensitivity decides how much grip is lost to load transfer, so it is how springs, ARBs and CG height affect balance at all.
- **Sensitivity.** $a_{y,max} \approx \mu g$, so a 10 % error in μ is a 10 % error in lateral g and about 5 % in corner speed ($v = \sqrt{\mu g R}$). μ = 1.0 is a round placeholder, not an estimate.
- **Ways to obtain.** Calibration C1 (literature ranges, RR-028/RR-030 once read with page numbers), then C2 (Cup data logs: steady-corner lateral g, braking from known speeds), then C3 (proxy force-and-moment data such as RR-021, if the licence allows). Ask Michelin Motorsport, Flis or the series for data.

## Rank 2 — Mass distribution · G-02
`dimensions_mass.cg_height` 0.45 m (ESTIMATED, low; band 0.40–0.50), `inertia_roll_Ixx` 410, `inertia_pitch_Iyy` 1500, `inertia_yaw_Izz` 1600 kg·m² (ESTIMATED, low; RR-019 regression), `front_weight_fraction_cup` 0.52 (ASSUMED road split), `cg_lateral_offset` 0, `inertia_product_Ixz` 0 (ASSUMED placeholders), `sim_total_mass` 2475 lb (ASSUMED = rulebook minimum, low uncertainty), `fuel_capacity_cup` (UNKNOWN, minor).

- **Why.** Total load transfer, static axle loads (balance), yaw and roll response.
- **Sensitivity.** Lateral transfer $\Delta F_z = m a_y h / t$ and braking transfer $m a_x h / L$ are both linear in $h$, so the ±11 % band on $h$ gives ±11 % transfer. A 1-point error in weight split moves about 110 N of static axle load. Yaw response time scales with $I_{zz}$. The regression was fitted to road cars; a caged, ballasted car may sit outside it.
- **Ways.** Corner-weight sheet (split, lateral offset). Axle-lift test (h). Pendulum tests (inertias). Ask Flis or teams. Until then: sensitivity sweeps over the stated bands.

## Rank 3 — Suspension rates and balance · G-04
UNKNOWN: `helper_spring_rate`, `hard_points`, `wheel_travel_and_bump_stop_gap`. ESTIMATED since 2027-01-02 (ADR-324, `geometry`, `geometry_case`): roll centres 17 and 87 mm (−3 to 37, 48 to 97) on the Cup, 40 and 110 (20 to 60, 70 to 120) on the road car, toe with travel, droop 60/55 mm (40–90); ASSUMED `rest_height_*` 340 mm (320–360). Between the ends the understeer moves by 0.3 °/g on the Cup and 1.0 on the road car. **Way to settle it:** jack a car up in steps of 20 mm and measure camber, toe and track at each. ESTIMATED (ADR-032, low confidence): `motion_ratio_front` 0.67 (0.65–0.71), `arb_front_stiffness` 47 000 N·m/rad (30 000–70 000), `arb_rear_stiffness` 7 800 (5 000–11 200), `damping_ratio_bump/rebound_front/rear` 0.80/0.85 and 1.10/1.00, steering `caster_angle` 8.3°, `mechanical_trail` 0.044 m, `scrub_radius` 0.015 m, `kingpin_track`; PUBLISHED-INCOMPLETE `kingpin_inclination`, `damper_fv_*_typical`. ASSUMED: `motion_ratio_rear` 0.9 (sweep 0.7–1.0; 0.88 ESTIMATED proposed in stage1_test_values_research.md, not approved), `bump_stops` (10 × wheel rate), `bump_stop_gap_from_static` 0.05 m, `bump_stop_rate_factor` 10, `steering.ackermann_fraction` 0.

- **Why.** The roll-stiffness split front/rear plus tyre load sensitivity sets under/oversteer. Dampers set transient load transfer. Bump stops dominate if the car rides on them.
- **Sensitivity.** Wheel rate $k_w = k_s MR^2$, so a 10 % MR error is about 20 % in wheel rate. Over the 0.7–1.0 sweep the rear wheel rate changes by a factor of 2. The front ARB is the main legal balance adjustment, so its stiffness is a first-order term. The spring unit (lbf/in, PUBLISHED-INCOMPLETE) is supported by ride frequency but not confirmed.
- **Ways.** Measure MRs on a car (Cup keeps Mazda arms); RR-053's "1-to-1" is superseded (ADR-032). Flis front-bar drawing or per-hole rate (the wall thickness alone moves the front ARB by about ±25 %). The bump-rubber F151-28-775B force curve and free length. Penske's individual dyno sheets (each damper ships with one). A team setup guide.

## Rank 4 — Brakes and ABS · G-07
UNKNOWN: `brakes.brake_bias_front_fraction`, `max_line_pressure`, `pad_friction_front/_rear`, `front_disc_diameter`, `front_disc_thickness`, `front_piston_diameters`, `rear_piston_diameter`, `front/rear_effective_radius`, `pedal_ratio_booster_master_cylinder`, `abs_calibration`, `disc_mass_thermal_properties`. ESTIMATED (ADR-032): `brake_torque_max_front_per_wheel` 2 000 N·m, `brake_torque_hardware_rear_per_wheel` 1 200 N·m (inputs from excerpts plus ASSUMED μ_pad 0.45, p_max 100 bar, r_eff). ASSUMED: `brake_torque_max_rear_per_wheel` 670 N·m (**calibration standing in for EBD**, remove with an EBD model), `abs_active` (ADR-024), `rear_brake`, `rear_disc_diameter` 11 in.

- **Why.** Bias decides which axle locks first, so stability on corner entry. ABS behaviour changes braking technique completely. Absolute brake torque matters less if pedal input is scaled to a tyre-limited deceleration.
- **Sensitivity.** Bias error moves the axle that saturates first: forward gives early front lock (understeer, lost steering); rearward gives rear lock (spin). With ABS active, the ABS logic sets peak deceleration within a few percent of tyre-limited, so its UNKNOWN calibration matters mainly for feel and threshold behaviour.
- **Ways.** Read RR-048 directly for disc and piston sizes (310 mm not approved). Brembo/PAGID data sheets. Measure a car. Bias from geometry (piston areas × effective radii × pad μ) once sizes are known. ABS state and calibration: ask Flis; look for ABS cycling in onboard brake-pressure traces.

## Rank 5 — Limited-slip differential · G-05
`transmission.lsd_preload` 50 N·m, `lsd_locking_coefficient_accel` 0.333, `lsd_locking_coefficient_decel` 0.333 (ASSUMED dev placeholders); `lsd_type` (ESTIMATED family, low).

- **Why.** Corner-exit traction, power-on oversteer, off-throttle stability, inside-wheel spin.
- **Sensitivity.** In slow corners with a light inside rear wheel, an open diff limits drive to about twice the inside-wheel traction. A locking diff can use much more of the outside wheel's grip. Torque-bias ratio 2.0 is a round placeholder. A 2024-MY asymmetric unit (RR-055, not read) would make accel and decel differ.
- **Ways.** Confirm the unit with Flis. Mazda service data for the ramp/preload. Breakaway torque with one wheel up (preload). Onboard wheel-speed data on corner exit.

## Rank 6 — Tyre structure · G-10
ESTIMATED with ranges since 2027-01-02 (ADR-323): `tyre.vertical_stiffness` 235 kN/m (200–290), `vertical_stiffness_pressure_gain` 0.75; ASSUMED `vertical_damping` 200 N·s/m (50–500), `wheel_mass` 16.5 kg (15–18). They only decide loads over kerbs (KL-323). A load-deflection curve of the tyre would replace them. ESTIMATED (ADR-032): `wheel_spin_inertia` 0.96 kg·m² (0.85–1.10, tyre mass ASSUMED), `rolling_resistance_coeff` 0.012 (0.010–0.020). ESTIMATED: `relaxation_length_long/_lat` 0.30 m (passenger-tyre rule; race tyres likely shorter), `radius_effective_rolling` 0.300 m (from the size designation). PUBLISHED-INCOMPLETE: `radius_unloaded` 0.3035 m (RR-344). ASSUMED: `width` 0.20 m, `contact_pressure`, `load_nominal` (definition), `load_clamp_model`, numerical terms `low_speed_blend_speed`, `low_speed_damping_ratio`, `rolling_resistance_smoothing_speed`; `tyre.model` (MX5-T1 choice, ADR-027).

- **Why.** Rolling radius converts rpm to speed. Vertical stiffness sets contact-load variation and wheel hop. Relaxation length sets the lag between steering and lateral force. Spin inertia governs lock-up and wheelspin.
- **Sensitivity.** A 2 % radius error is a 2 % speed-per-rpm error. Relaxation length matters in fast transients, not in steady state. Rolling resistance is small next to drag at speed.
- **Ways.** Weigh and measure a tyre and wheel (mass, circumference, deflection under load). Onboard rpm/speed for the rolling radius (together with ADR-023). Literature ranges (RR-029, RR-030 when read).

## Rank 7 — Engine full-load torque · G-03
`engine.wot_torque_curve_4000_7500` (ESTIMATED, medium), `wot_falloff_exponent` 3.83 (ESTIMATED), `wot_torque_curve_below_4000` (ASSUMED dev placeholder).

- **Why.** Acceleration on every straight; shift points.
- **Sensitivity.** Wheel force $F_x = T\,i\,\eta / r$ is linear in torque. The curve passes exactly through the four road facts. The open questions are Cup vs road output (unknown test standard, exhaust, sealed ECU: about ±3 %) and the power-peak location (7500 rpm instead of 7000 changes torque by ≤ 2 % at 6000 rpm). Below 4000 rpm matters only for launches, pit lane and spins.
- **Ways.** A chassis-dyno sheet from a team or Flis. Reconstruction from onboard WOT pulls (needs ranks 6 and 9).

## Rank 8 — Gearing · G-05
`transmission.gear_ratios_1st_to_6th`, `input_stage_ratio`, `overall_ratios_1st_to_6th` (ESTIMATED, medium, ADR-023).

- **Why.** Engine speed vs road speed in every gear.
- **Sensitivity.** Tooth counts are VERIFIED; only the reading is estimated. The rejected reading would change every ratio by about 34 % and give about 329 km/h in 6th, which is implausible. Residual risk is low, but the consequence would be large.
- **Ways.** rpm and GPS speed in any two gears from an onboard overlay. Gear-to-gear ratios do not depend on tyre radius. Or written confirmation from SADEV/Flis.

## Rank 9 — Aerodynamics · G-08
`aero.drag_area_CdA` 0.70 m² (ASSUMED placeholder, sweep 0.60–0.85), `lift_area_ClA_front/_rear` 0 (ASSUMED), `frontal_area` (UNKNOWN; not separately needed), `drag_application_height` (ASSUMED = CG height), `environment_default` (ASSUMED ISA sea level).

- **Why.** Top speed and high-speed acceleration. Lift changes high-speed balance; no downforce is entered.
- **Sensitivity.** $F_D = \tfrac12\rho C_DA v^2$. Power-limited top speed $\propto (C_DA)^{-1/3}$, so the sweep range is about ±5 % in top speed. Small in slow corners.
- **Ways.** Documented Cup top speed or coast-down. Onboard acceleration-vs-speed reconstruction (needs rank 7).

## Rank 10 — Engine dynamics · G-06
`engine.rotating_inertia` 0.15 kg·m², `closed_throttle_c0/c1/c2`, `throttle_map`, `throttle_time_constant`, `limiter_hysteresis`, `idle_speed`, `stall_speed` (all ASSUMED placeholders); `rev_limiter_type` (UNKNOWN). The idle target is in conflict: DB 900 rpm vs KL-023's 850 rpm (ADR-032 item 5, open). The idle-controller band and clamp are sim settings, not listed here.

- **Why / sensitivity.** Inertia adds an apparent mass $I_e i^2/r^2$: largest in 1st and 2nd, small in top gear. Engine braking matters off throttle and interacts with LSD decel locking. Limiter type affects the feel at 7500 rpm.
- **Ways.** Free-rev video (rpm vs time in neutral) for inertia. Onboard audio/rpm for the limiter. Literature friction correlations (RR-034 once read).

## Rank 11 — Clutch and shifting · G-09
`transmission.shift_time_up/_down` 0.060 s (ASSUMED, inside the published < 0.100 s bound), `blip_band`, `clutch_torque_capacity` 307 N·m (placeholder), `clutch_engagement_curve`.
- **Why / sensitivity.** Each upshift loses roughly $v \cdot t_{shift}$ of drive. The clutch matters only for launches; time trials start rolling.
- **Ways.** Onboard rpm traces at shifts.

## Rank 12 — Driveline efficiency and inertia · G-12
`transmission.efficiency_per_gear_mesh` 0.98, `efficiency_hypoid` 0.96, `driveline_inertias` 0 (lumped) — ASSUMED.
- **Why / sensitivity.** Wheel torque scales with η: a few percent, hard to separate from torque-curve error.
- **Ways.** RR-035 ranges once read; chassis-dyno vs engine-dyno comparison.

## Rank 13 — Steering ratio and force feedback · G-13
PUBLISHED-INCOMPLETE (ADR-032): `steering.steering_ratio` 15.5 (road 2016/2019; Cup rack identity unconfirmed), `max_wheel_angle_inner/outer` 37.7°/32.1°. ASSUMED: `steering_turns_lock_to_lock` 2.7, `steering_wheel_lock_each_side` 486°, `mean_road_wheel_lock` 31.4°. UNKNOWN (FFB only): `eps_calibration`, `eps_assist_gain`, `coulomb_friction_at_wheel`, `viscous_damping_at_wheel`, `steering_inertia_at_wheel`, `rack_c_factor`, `ratio_variation_with_angle`.
- **Why / sensitivity.** The ratio rescales driver input, not the car's limit. Assist and friction affect only force feedback (DB §4/§16).
- **Ways.** Mazda workshop data for rack NA1J-32-110F; measure wheel vs road-wheel angle on a car.

## Rank 14 — Default setup · G-11
`suspension.static_camber_front/_rear` −2.8/−3.0°, `toe_front/_rear` −1.5/+1.0 mm (PUBLISHED-INCOMPLETE, the Cup guide's baseline); `default_setup_other` (UNKNOWN: ride heights, ARB setting, damper clicks).
- **Why.** A choice within legal limits, not a property of the car; balance results depend on it.
- **Ways.** A series or team setup guide (none found).

## Rank 15 — Remaining low-impact items
| Key | Status | Why low |
|---|---|---|
| `dimensions_mass.unsprung_mass_front/_rear` 35 kg | ESTIMATED | Kerbs and wheel hop; range 30–40 kg, from weighed parts of the road car (RR-362) |
| `dimensions_mass.fuel_capacity_cup` | UNKNOWN | Time trial can fix the fuel load |
| `transmission.neutral_position` | ASSUMED | Interface only |
| `brakes.rear_brake`, `rear_disc_diameter` | ASSUMED | Covered under rank 4; strong supporting evidence (RR-002 p.3, RR-016) |

## Also watch (PUBLISHED-INCOMPLETE, not in the counts above)
- Spring rates 500/300: unit not printed. lbf/in is supported by ride frequency (ADR-027). If wrong, the factor is 175.
- `engine.peak_power_cup`: "181 HP" with no test conditions. Feeds rank 7.
- `transmission.shift_time_upper_bound`: team blog, interval not defined.
- Damper drawing lengths and wheel offset: unit not printed.

## Cheapest high-value actions (proposal)
1. **One message to Flis Performance:** ABS active and calibration; spring-rate unit; SADEV ratio confirmation; LSD type; front ARB bar dimensions; a corner-weight sheet. That would settle parts of ranks 2, 3, 4, 5 and 8.
2. **One registered onboard video with an AiM overlay** (rpm, speed, gear, g): gearing and rolling radius, torque-shape check, peak lateral and longitudinal g for calibration C2, shift times, limiter type.
3. **Read the two unread snippet sources** (RR-048 brake page, RR-053 Autoblog) in the browser pane: these could turn the front disc size and front MR into approvable values.
4. **Weigh and measure one tyre and wheel:** removes all four G-10 blockers.
