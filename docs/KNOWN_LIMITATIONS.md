# KNOWN_LIMITATIONS.md

Owner: `simulation-engineer`. Started 2026-12-15 (Phase 0). MASTER_PROMPT §27.10: limitations are listed, never hidden.

Each entry: **what** the limitation is, **impact** on results, **mitigation / plan**, **status**. IDs are permanent (a resolved entry keeps its ID and is marked RESOLVED). Section references (§) point to [`PHYSICS_MODEL.md`](PHYSICS_MODEL.md) unless marked MASTER_PROMPT.

Status values: OPEN (real, not yet addressed) · ACCEPTED (deliberate, impact judged small) · PENDING-TEST (believed fine, not yet proven).

---

## Numerical

### KL-001 Slip definitions are singular at standstill: PENDING-TEST (fix specified, ADR-026)
- **What:** slip ratio κ and slip angle α both divide by |v_cx| (§1.4). At v → 0 they are undefined, and tiny velocity noise gives huge slip values.
- **Impact (if untreated):** the car jitters or creeps when stopped, at launch, and in slow pit manoeuvres.
- **Fix (accepted, ADR-026 item 4):** the tyre never uses the steady-state κ, α as inputs. From stage 2 it uses lagged slip states κ′, q′ (relaxation-length transient model, `docs/research/tyres.md` §4.7), which need no division by |v_cx|, plus a documented low-speed damping term below v_low (KL-017). Updated in the implicit wheel blocks (§2.2.1).
- **Remaining:** relaxation lengths and the low-speed damping parameters are placeholders. Becomes RESOLVED when T-NUM-9 (parked, slope, stop, launch) and T-NUM-11 pass.
### KL-002 dt = 1/960 s is not yet validated: PENDING-TEST
- **What:** the timestep is an ASSUMPTION (§2.1). With steady-state slip the wheel-spin update would be unstable below v_crit = dt·C_κ·R_e²/(2·I_w) ≈ 2–9 m/s for estimated parameters, whatever dt (`docs/research/numerical_simulation.md` §4.2).
- **Amended (ADR-026):** the stability part is addressed by design: lagged slip states plus the linearly implicit wheel blocks (§2.2.1) remove the v_crit limit, and all spring-like modes are estimated at ω·dt ≤ 0.26. What remains open is **accuracy**: whether the first-order error at 1/960 s is within tolerance.
- **Plan:** T-NUM-2 (convergence) and T-NUM-8 (stability sweep, including the pivot-guard counter) once stage-2/3 models exist. If T-NUM-2 fails, dt = 1/1920 s (fallback, §2.1). Record the final dt in DECISIONS.md.
### KL-003 Brake friction near zero wheel speed: PENDING-TEST (fix specified, ADR-026)
- **What:** brake torque opposes wheel spin and cannot reverse it. An explicit update of a braked wheel near Ω = 0 overshoots through zero and chatters; a smoothed (tanh) friction law would need a transition of ≈ 1 rad/s to be stable and would let the car creep on a slope.
- **Fix (accepted, ADR-026 item 5):** stick/slip treatment for brakes, clutch and LSD (§2.2.1 item 2): a pair that can hold sticks exactly; no smoothing.
- **Remaining:** becomes RESOLVED when T-NUM-12 (brake stop without chatter) and the slope-hold part of T-NUM-9 pass.
### KL-004 First-order integrator: ACCEPTED (PENDING-TEST for error size)
- **What:** semi-implicit Euler has global error proportional to dt (§2.2). It is a deliberate choice (one force evaluation per step, bounded oscillation energy).
- **Impact:** small systematic error per step; amplitude-stable but slightly phase-shifted oscillations.
- **Plan:** T-NUM-2 quantifies the error against dt/2, dt/4, dt/8 and an RK4 reference; if the error is too large, reduce dt before changing the integrator.

### KL-007 Bit-identical determinism only within one build: ACCEPTED
- **What:** determinism (§2.6) is promised for the same binary on the same platform. Different compilers/CPUs may round differently.
- **Impact:** a telemetry file from another machine or compiler may differ in the last digits and diverge slowly over long runs.
- **Plan:** cross-build comparisons use a documented tolerance; compiler, C-runtime version and floating-point flags (contraction off, ADR-026) are logged with every test result; within one build, Release vs Debug equality is tested (T-NUM-4).

### KL-009 Rendering uses 32-bit floats: ACCEPTED
- **What:** Godot's standard build stores transforms as float32; the binding casts the double-precision physics state for display (§1.2 C21).
- **Impact:** about 0.2 mm resolution at 2 km from the origin: invisible. Physics is unaffected because it never reads float32 data back.
- **Plan:** none needed for a single track of normal size; revisit only if the track origin is placed far from the circuit.

### KL-015 Single-threaded physics step: ACCEPTED
- **What:** no multithreading inside a step (§2.6), to keep determinism simple.
- **Impact:** performance only. One car at ~1 kHz is expected to be cheap (ASSUMPTION, to benchmark).
- **Plan:** benchmark once stage-3 models exist; only parallelise with a specified deterministic scheme.

## Timing and latency

### KL-005 Controls are sampled once per outer tick: ACCEPTED
- **What:** driver inputs are held constant over the N substeps of a tick (§2.3).
- **Impact:** input latency up to one tick (8.3 ms at the proposed 120 Hz, 16.7 ms at Godot's default 60 Hz), on top of device and OS latency.
- **Plan:** keep the tick rate at 120 Hz or higher if latency is noticeable; the rate is a project setting, not a physics change.

### KL-006 Render interpolation adds up to one tick of display lag: ACCEPTED
- **What:** the drawn car is interpolated between the previous and current snapshot (§2.5), so it is up to one outer tick behind the newest physics state.
- **Impact:** ≤ 8.3 ms extra visual latency at 120 Hz. Smooth motion is worth more than that.
- **Plan:** none; measure total input-to-photon latency during wheel testing.

### KL-008 Simulation slows down if the PC cannot keep up: ACCEPTED
- **What:** if rendering is too slow for Godot to run every tick (`max_physics_steps_per_frame`), simulated time runs slower than wall-clock time (§2.1).
- **Impact:** the game appears in slow motion on an overloaded machine. Lap times remain correct in simulated time (they come from `step_count`), but would not match a stopwatch.
- **Plan:** the HUD/debug overlay should show when the sim falls behind real time; never "fix" it by enlarging dt.

### KL-010 Force-feedback output limited to the outer tick rate: OPEN
- **What:** snapshots, including any steering-torque output, are published once per outer tick (§2.3), not per substep.
- **Impact:** FFB updates at 60 to 120 Hz, which may feel coarse on direct-drive wheels.
- **Plan:** revisit when FFB is designed (MASTER_PROMPT §16): options include averaging substep torque into the snapshot or a dedicated higher-rate FFB channel.
- **Update 2026-12-18:** FFB built. The torque is the mean over the tick's 8 substeps, sent once per 240 Hz tick straight from the tick. See KL-028 for the remaining limit: Godot runs the physics ticks in bursts once per rendered frame.

## Modelling scope

### KL-011 Flat, non-rotating earth and standard gravity: ACCEPTED
- **What:** the earth frame is flat and inertial; g = 9.80665 m/s² (ASSUMPTION, §1.1).
- **Impact:** Earth curvature and Coriolis effects are negligible over a km-scale track; local gravity differs from standard by < 0.3 %.
- **Plan:** none.

### KL-014 No vehicle data validated; stage 1 has no tyres: OPEN
- **What:** this specification contains no Mazda, tyre or suspension parameters (MASTER_PROMPT §27.1–2); the parameter database holds them, mostly as ESTIMATED, ASSUMED or UNKNOWN. Stage 1 is a 6-DOF body on four massless corner spring–dampers (ADR-025) with no tyre horizontal forces; the corner force acts along the ground normal, not a suspension axis (§4.3).
- **Impact:** no result can be compared with the real car yet; stage-1 roll and pitch come from equivalent ride rates, not suspension geometry.
- **Plan:** parameters via the database / RESEARCH_REGISTER (ADR-019); models added stage by stage (MASTER_PROMPT §8); stage 4 replaces the corner element with suspension + unsprung mass + tyre.
## Conventions and interfaces

### KL-012 Slip-angle sign must be matched to each tyre data source: OPEN
- **What:** sources disagree on the sign of the slip angle. This project defines α by formula so that F_y and α share a sign (§1.4).
- **Impact:** using published tyre coefficients fitted with the opposite sign would mirror the cornering force: the car would steer into a slide instead of out of it.
- **Plan:** `vehicle-dynamics-researcher` records the source's convention in RESEARCH_REGISTER; any conversion happens at the config loader (B1); test T-SIGN-2 checks the result.

### KL-013 Physical steering-wheel rotation vs. the car's steering lock: OPEN
- **What:** `VehicleControls.steering` is a fraction of lock (§1.5). If the physical wheel's rotation range differs from the car's lock-to-lock, a given wheel rotation in degrees does not equal the same rotation of the car's steering wheel.
- **Impact:** the driver's hands do not match the in-car steering-wheel angle; this affects realism, not physics correctness.
- **Plan:** input layer/calibration decision (device rotation range set to match the car's lock, once researched); car lock is PLACEHOLDER until VEHICLE_SPECIFICATION has it.
- **Update 2026-12-18:** wheel profile now maps 1:1 in angle (PHYSICS_MODEL §4.5) using the "wheel rotation" setting (default 900°, must match the Thrustmaster Control Panel). The car's lock is 486° each side (ASSUMED, road ratio), so a 900° wheel reaches 92.6 % of the car's lock; a wheel set beyond 972° hits a force end stop at the car's lock. Keyboard/pad unchanged (full input = full lock).

## Tyre model (MX5-T1, `docs/research/tyres.md`)

### KL-016 Camber has no effect on tyre forces in v1: CLOSED for the MX-5s (ADR-324, 2027-01-02); the other cars' tyres still have no camber numbers
- **What:** tyre model v1 sets the camber terms to zero (no camber thrust, no camber effect on grip), because no camber data exists for this tyre.
- **Impact:** not neutral: Michelin specifies camber limits for this tyre and the car runs large negative camber, so camber matters to its grip. Setup changes to camber have no effect, and grip at the real camber is whatever the placeholder targets give.
- **Plan:** add camber terms when proxy trend data (e.g. a registered comparable racing tyre) or Michelin data exists; test with the tyre camber tests in `tyres.md`.

### KL-017 Low-speed tyre damping is a numerical treatment: ACCEPTED (PENDING-TEST)
- **What:** below a blend speed v_low a slip-velocity damping force is added to the lagged-slip tyre (`tyres.md` §4.7) so the wheel–tyre oscillation does not ring at standstill. It is not measured tyre physics.
- **Impact:** tyre forces below v_low (pit lane, launch, parking) are partly set by the damping ratio and v_low, not by tyre data. Above v_low it has no effect.
- **Plan:** record it as a documented calibration in DECISIONS.md (ADR-026 item 4); keep v_low as low as T-NUM-9 allows; check that removing it above v_low changes no result (T-NUM-8).

### KL-018 Tyre coefficients are development placeholders: OPEN
- **What:** every MX5-T1 target (peak μ, slip at peak, stiffness, load sensitivity, relaxation lengths) is an ASSUMED dev placeholder (ADR-027); no Michelin force-and-moment data exists (G-01).
- **Impact:** absolute grip, balance and lap times are not predictions of the real car. The tyre is the largest single source of error in the simulator.
- **Plan:** calibration process in `tyres.md` (Michelin data on request, or a registered proxy dataset); never label results as Michelin-accurate until then.

## Contact

### KL-019 Single-point road contact under-samples short road features: CLOSED for cars with wheel mass (ADR-323), OPEN for karts
- **What:** one road query per corner per substep (§4.2). At 57 m/s the car travels ≈ 6 cm per substep, so features shorter than ≈ 12 cm are under-sampled, and a point contact does not envelop edges the way a ≈ 0.1–0.15 m contact patch does.
- **Impact:** kerbs and sharp bumps give spikier, more step-size-dependent loads than a real tyre.
- **Plan:** filter the road profile over the contact length or add an enveloping model with the track work (DB §11 step 6); T-NUM-2 checks kerb strikes for dt dependence.
- **2027-01-02 (ADR-323):** cars with wheel mass read such a road every 10 mm over the tyre's length (PHYSICS_MODEL §7.16.3). Peak load on a 50 mm kerb is within 0.3 % with 4, 8 and 16 substeps against 64 for the cars tested at 30 m/s, and within 2.4 % (4 substeps) and 1.1 % (8) for all eleven cars from 20 to 65 m/s (review 2). Karts still use one point (package 5.2).

---

## Stage-1 C# implementation (`sim/`, 2026-12-18, csharp-developer)

Status notes for KL-001…004 from the first runs: T-NUM-11 fails at 1/960 s (KL-020); T-NUM-12 and the slope hold of T-NUM-9 pass (KL-003 progress); T-NUM-2 shows first order (p = 1.00) with the lateral-position error at 1/960 s just over its proposed bound (2.29 cm vs 2 cm, KL-002). Results: TEST_RESULTS.md 2026-12-18.

### KL-020 Implicit wheel/slip update adds numerical damping at 1/960 s: CLOSED (ADR-323)
- **What:** the linearly implicit block update damps the wheel-spin/lagged-slip mode more than the continuous model: T-NUM-11 measures ζ +21.8 % (0.254 → 0.310) and ω_d −1.5 % at 1/960 s; +10.4 % at 1/1920 s, +4.5 % at 1/3840 s (first order, as implicit Euler predicts).
- **Impact:** wheel-speed oscillations after brake/throttle steps die out faster than they should; tyre/drivetrain feel slightly over-damped.
- **Plan:** director/simulation-engineer decide: accept with a looser T-NUM-11 bound, or dt = 1/1920 s (fallback, §2.1; ≈ 2× cost, still ≈ 6 % of one core).
- **2026-12-21 (ADR-036.1):** T-NUM-11's oracle was re-derived (ζ = ζ_c + V/(2σω_n) = 0.747 at 20 m/s) and the measurement changed to an AR(2) fit over 4 envelope time constants (zero-crossing/peak counting cannot measure ζ ≈ 0.75). The sim matches the linearly-implicit-Euler prediction (ζ −0.07 %, ω_d +1.6 %); against the continuous oracle it is ω_d −3.5 %, ζ +1.9 % at 1/1920 s, −1.1 %/+1.1 % at 1/3840 s (first order). Still FAIL against the 1 % bound: numerical, not a model error.
- **2027-01-02 (ADR-323), fixed:** the block is solved at the middle of the step. T-NUM-11 measures ω_d +0.10 %, ζ −0.04 % at 1/1920 s and +0.25 %/−0.15 % at 1/960 s; the error falls with dt². The test now holds the car still, because its reference value holds only then: in a free car the body's own mass shifts the frequency by 0.9 %.

### KL-021 Low-speed tread-deflection limit (numerical treatment, not in the spec): PENDING-APPROVAL
- **What:** after every substep |κ′| ≤ μx F_N/(K_x w) and |q′| ≤ μy F_N/(K_y w) (setting `tyre_low_speed_deflection_limit` in `config/sim/sim_settings.json`). Without it a locked wheel stopped with κ′ = −1 stored, and the stored force then pushed the car backwards at up to 1.1 m/s.
- **Impact:** caps stored tyre deflection at what friction can hold; none above a few m/s, where the lagged slip relaxes on its own.
- **Plan:** simulation-engineer to review and write it into PHYSICS_MODEL §4.3 / an ADR, or replace it.

### KL-022 Tyre spring-back after a stop can slip the brakes; full-lock circles are too wide: OPEN
- **What:** (a) After a 50 % brake stop from 15 m/s the stored tyre force releases: the car rocks back 16 mm (rests 11 mm behind the stop point) and the rear brakes (TEST-VALUE 600 N·m max) briefly slip, rolling the wheels back 3.7 mm (T-NUM-9 limit 1 mm). (b) Stage 1 steers both fronts by the same angle (no Ackermann): at full lock and ≈ 1 m/s the fronts fight, the yaw rate is 11 % below the kinematic bicycle and the circle is 4.48 m instead of 3.97 m (T-NUM-9 limit 5 %). Coasting at full lock, the stored lateral deflection also makes the car oscillate slowly after it stops.
- **Impact:** small rock-back after hard stops; slow manoeuvres at full lock (pit lane, hairpins) less accurate.
- **Plan:** (a) real brake torques (G-gap) and the low-speed tyre parameters, then re-run; (b) steering geometry (Ackermann) is a steering-model item for brake-steering-engineer.

- **2026-12-21 (ADR-036.2/3):** the brake-slip half is resolved. With EBD and the hardware rear torque the reaction ratio at pedal 0.5 is 0.91 / 0.83, there is no brake slip, and roll-back is 0.000 mm (T-NUM-9c). T-NUM-9 is split into 9a/9b/9c with a derived rock-back limit; all pass. The full-lock circle (T-NUM-9 slow full lock, −11.6 %, parallel steer) stays OPEN.
- **2027-01-02:** −10.1 % since ADR-323 and −9.8 % since ADR-324, because both changed the front tyres' loads and lean. Cause and limit (5 %) are the same.

### KL-023 Stage-1 vehicle simplifications in the C# sim: ACCEPTED (stage 1)
- **What:** no ABS (the car has one, ADR-024; full brake locks the fronts); no aero; flat ground at one height, one grip level everywhere (grass is shown on the HUD but has no effect); rolling resistance off (TEST-VALUE 0); no reverse gear; engine stall/auto-restart is a simple ASSUMED rule; driveline efficiency is folded into engine torque when the clutch is locked; idle controller is proportional only, so idle sits at ≈ 808 rpm, not the 850 target; tyre deflection energy is not counted in the T-NUM-6 energy bookkeeping.
- **Impact:** lap times and braking are not representative; launch, braking and slow manoeuvres differ from the real car.
- **Plan:** later stages per PB; ABS with brake-steering-engineer, aero and road height with the stage plan.

### KL-024 Stage-1 runs on TEST VALUES: CLOSED (ADR-032, 2026-12-18)
- **What:** 13 parameters needed by the model are UNKNOWN in the database; they are supplied by `config/vehicle/stage1_test_values.json` (status TEST-VALUE, each with a basis), listed in every telemetry header and counted on the HUD banner: front motion ratio, ARB stiffnesses (0), bump-stop gap and rate, damping ratios, wheel spin inertia, rolling resistance (0), brake torques, idle controller band and max.
- **Impact:** handling, ride and braking are not the real car's.
- **Plan:** technical-researcher to replace them in the database with approved values (proposals in the 2026-12-18 report).

### KL-025 Off-road ground is the road cross-section extended sideways: ACCEPTED (stage 1)
- **What:** beyond the road edge the sim's ground continues the road's cross-section (h = z(s) + e·tan β(s)), surface id OFF-ROAD (PHYSICS_MODEL §4.4). The displayed ground matches it out to the 2 m shoulder (`tools/track/build_terrain.py`), then blends to the LIDAR terrain over 4–25 m. Grip is the same as on the road (KL-023).
- **Impact:** a car more than ≈ 2 m off the road drives on an invisible extension of the road, not on the grass/banks you see; on the inside of very tight corners (radius < half width + shoulder) the projection is less well defined.
- **Plan:** an off-road ground model (heightfield shared by sim and mesh, grass grip) with the track/run-off work.

### KL-026 Road mesh is linear between 2 m samples; the sim road is a spline: OPEN
- **What:** the road mesh (TrackBuilder) uses flat quads between the 2 m samples, edges along the sample normals; the sim uses the cubic-spline surface. On tight corners on gradients the two disagree: the custom-circuit autopilot lap logged max |sim − mesh| = 5.5 cm at the wheels (680,816 samples).
- **Impact:** visual only (wheels can look a few cm sunk or floating on tight, steep corners); the sim never reads the mesh.
- **Plan:** build the road mesh vertices from the sim's road surface (same file, spline heights) and/or finer spacing; re-check the logged Δh.

### KL-027 Wheel input while our SDL drives the force-feedback motor is unverified: OPEN
- **What:** Godot reads the TMX through its own built-in SDL; the FFB opens the same wheel through a second SDL 3 (ppy.SDL3-CS). Tested 2026-12-18: both open the device in one process, a zero-level effect runs, Godot keeps the pad connected. Not tested: Godot's axis readings while an effect runs (needs someone turning the wheel), and the device path in the game (the wheel was unplugged when the game was run).
- **Impact:** if Godot stops getting wheel input while forces run, the wheel would be undrivable with FFB on.
- **Plan:** owner hands-on step 0. Fallback (director decision): read the wheel's axes and buttons through our SDL as well.

### KL-028 FFB commands leave in bursts at the render rate: CLOSED
- **What:** the command is sent in the same call as the sim tick (no render-frame delay), but Godot runs the 240 Hz physics ticks back-to-back at the start of each rendered frame (4 per frame at 60 fps). So the wheel sees ~4 updates within ~1 ms, then a gap of one frame. Latency stats (tick end → command issued, interval between commands) are measured and logged every 10 s and at exit, but have not yet been measured with the wheel connected.
- **Impact:** effective FFB update ≈ the frame rate; at 60 fps up to ~17 ms between fresh values.
- **Update 2027-01-01 (ADR-180):** CLOSED. A steady thread plays the queued ticks back every 4 ms. The owner's log had shown gaps of 13 to 15 ms (99th percentile) between bunches.
- **Plan (old):** read the logged numbers from the owner; if the interval matters, run the sim on its own 240 Hz thread (architect review) so commands are evenly spaced.

### KL-029 Wheel button numbers are guesses: OPEN
- **What:** the TMX's buttons 2–14 were recorded without names. Defaults: D-pad (Godot 11–14) for garage/reset/test pad/camera, buttons 9 (pause) and 8 (FFB panel) unverified. Garage is a placeholder message (no garage yet).
- **Plan:** owner checks in `input_debug.tscn` and edits `config/controls/default_controls.json` (`profiles.wheel.commands`).

### KL-030 Steering torque magnitude is a placeholder: OPEN
- **What:** steering torque comes only from the tyre's pneumatic trail (mechanical trail and scrub radius are 0 TEST-VALUEs; weight jacking and EPS not modelled). The tyre's trail falls from 10 mm at small slip to zero at 11°; at the grip peak (5.75°) the aligning moment is still 78 % of its peak. In a 20 m/s steer ramp the rim torque peaks (−3.85 N·m) 0.9 s before the front axle's force does, but has dropped only 8 % when grip peaks.
- **Impact:** the "going light" cue exists but is mild, and the absolute strength is not validated (no Cup steering-torque data). Real cars keep a caster-trail torque that this lacks, so feel at the limit is lighter relative to on-centre than a real car's might be.
- **Plan:** ESTIMATED caster/mechanical trail and KPI from suspension geometry (`suspension-engineer`), then weight jacking via the vector form (steering.md §3.1).

### KL-031 Linear damper over-damps kerbs and bumps: OPEN
- **What:** each corner damper is linear, with one bump and one rebound coefficient per axle (ADR-032). The coefficients come from the low-speed part of Penske's typical Cup curves (secant at 2 in/s shaft speed, RR-097): ζ 0.80/0.85 front, 1.10/1.00 rear. The real damper is digressive: above its knee (about 0.04 m/s shaft) the slope drops to ζ ≈ 0.13–0.27.
- **Impact:** body roll and pitch are about right, but kerb strikes, sharp bumps and wheel hop are damped about 3–6 times too hard, so the car reacts more harshly and transmits more load over kerbs than the real one.
- **Plan:** a two-slope (bilinear) damper per suspension.md §3.2, specified by simulation-engineer from the `damper_fv_*_typical` tables in the DB.

### KL-032 Rear brake torque is a calibration standing in for EBD: CLOSED 2026-12-21 (ADR-036.2: EBD modelled, rear = hardware 1200 N·m; see KL-055)
- **What:** the DB's rear brake torque at full pedal is 670 N·m (ASSUMED calibration, ADR-032). The hardware could give about 1 200 N·m, but then the rears would lock first, because the road car relies on its EBD to limit rear pressure and the sim has no EBD/ABS (KL-023).
- **Impact:** brake bias is fixed at 0.75 front. Front-first lock holds up to tyre μ ≈ 1.18; above that the rears would lock first. The real EBD varies the rear limit with load.
- **Plan:** remove the calibration when EBD/ABS is modelled (ADR-024, brake-steering-engineer).

### KL-033 Loose-surface tyre factors are road-tyre ratios with placeholders: OPEN
- **What:** surfaces (PHYSICS_MODEL §4.6) scale the slick's MX5-T1 curve by ratios taken from road-tyre tables. The sources are secondary (loose_surfaces.md, proposed RR-140…146).
  - Grass μ (0.5 dry, 0.31 wet) is ASSUMED: no source value was found.
  - Gravel stiffness 0.10 and peak slip ×10 come from one secondary MF fit of unknown origin.
  - The dirt, mud and grass stiffness and peak-slip factors are ASSUMED.
  - The relaxation length is unchanged on every surface.
- **Impact:** grip *levels* on gravel and dirt are roughly right for a road tyre. A slick is probably worse off-road. The *feel* (how much slip is needed before grip builds) is uncertain, and so is everything on grass.
- **Plan:** read the primary texts (Wong, Bosch, Cenek grass study, NHTSA gravel report), then calibrate against any loose-surface force-slip data (RR-146).

### KL-034 No sinkage or deep-gravel model: OPEN
- **What:** soft ground only adds rolling resistance Δf_r. The car does not sink, there are no ruts, and the wheels are not dragged by deep loose gravel (gravel traps). The `gravel` entry is a rolled gravel trail.
- **Impact:** gravel traps and deep mud would stop the car too gently, and the car never gets stuck.
- **Plan:** a separate `gravel_trap` entry with Bekker-type sinkage if the map gets traps (needs soil data).

### KL-035 Surface roughness is a synthetic ISO-8608-class field under a point contact: OPEN
- **What:** off-road bumps are 8 deterministic plane waves (1–10 m) with the RMS of an assumed ISO 8608 class (C for gravel and dirt, D for mud and grass). They are not measured profiles. The class-to-surface mapping is ASSUMED, and the class values are partly from recall (RR-144).
- **Impact:** the bumps are plausible but generic, and they repeat across the map. Waves under 1 m are left out, because point contact (KL-019) would pass them through unfiltered.
- **Plan:** use measured profiles or a tyre enveloping model if ride quality off road matters.

### KL-036 Surfaces are not wired into the drive test yet: OPEN
- **What:** `Vehicle.Surfaces` is null in the game until the map session adds the lookup hook (see the dirt-physics hand-over). Until then every surface drives like asphalt (as before; KL-023 still holds in the game).
- **Plan:** the hook described in the hand-over: build a `SurfaceLayer` from `config/sim/surfaces.json` + `RoadSurfaceProvider` (road segments) over a `GridSurfaceProvider` (terrain surface map).
- **Update 2026-12-19 (vale-pg-build): CLOSED.** `SimVehicleAdapter` builds the layer on every road map. Vale (`UseHeightfield`): `GridSurfaceProvider` over the 1 m surface map `track/terrain/vale_pg_v1_surface_map.json` (asphalt, concrete, dirt, gravel, grass; kerb paint → asphalt). mini/custom (`UseRoad`): `RoadSurfaceProvider` from the CSV `surface` column (absent → asphalt) over a grass verge. Flat pad: none. Self-test: a dirt trail reads dirt (μ scale 0.80); asphalt runs are bit-identical with the layer on/off. No Vale road is gravel: the design and OSM tag the trails dirt (design report says "dirt/gravel"); the builder maps `gravel` to id 5 if the design changes.

### KL-037 Vale drive surface is a 1 m heightfield, not the road data itself: OPEN
- **What:** on Vale the sim reads `track/terrain/vale_pg_v1_ground.f32` (1 m grid, bicubic Catmull-Rom, C1) generated from the road data, not `RoadSurface` per road. On road centre lines it matches the data to median 0.4 mm, p90 45 mm, max 0.59 m (junction blend zones); the time-trial centre line to 0.109 m max. Surface ids are nearest-node at 1 m (edges ±0.5 m).
- **Impact:** banking and camber are rebuilt from the grid, so features under ~2 m (kerb lips, crowns) are smoothed; at junctions the drive surface is a relaxed blend, not either road's exact section. The rendered meshes are draped on the same grid (display lifts 0.02–0.055 m).
- **Plan:** per-road `RoadSurface` near the car with the grid as fallback, if kerb or crown detail ever matters.
- **Update 2026-12-21 (map pass):** the time-trial kerbs are now drawn raised (0.9 m wide, 0.06 m crown above the course mesh, 1 m red/white blocks); the sim surface still has no lip there (display only).

### KL-038 Vale road grades changed by the custom-circuit overlap, one steep gore: OPEN
- **What:** where the owner's custom circuit shares ground with design roads, the design roads were re-pinned to the circuit's heights (soft 10 m zone, ramps 40 m at ≤ 6 %). Largest height changes: R015 5.33 m, R014 5.20 m, R019 3.29 m, R023 3.09 m, R122 2.88 m, R013 2.57 m. One ~4 m² gore between R023 and R044 at J032 (x ≈ −586, y ≈ −870) keeps a 90 % cross-slope; on-road p99 slope 39 % (bowl lane 5 bank). Plot: `research/track_design/vale_pg_v1_tt_overlap.png`.
- **Impact:** those hill roads are not exactly the v0 design's DTM-following profile; the gore can upset a car that cuts that corner.
- **Plan:** fix the J032 gore by hand-shaping the junction if it bothers anyone in driving.
- **Update 2026-12-21 (map pass):** cause: R023 (lifted ~3 m by the circuit pin) and R044 (18 % climb) meet in a ~28° Y and overlap for ~20 m; the 25 m junction plane could not reconcile them. New `gore_constraint` pass in `build_vale_pg.py` limits the height difference between a road and the nearest point of each other road at the junction (6 % across the overlap, 25 % grass bank beyond the edges, ASSUMED), pulled as ramps (≤ 15 % next to the junction, ≤ 8 % elsewhere), circuit samples fixed. On-road max slope 89.8 % → 39.1 % (= the bowl lane 5 bank); nodes > 30 % in the J032/J014 window 85 → 8; no road over its grade limit that was not before (R059 32.9 → 29.2 %). Plot `docs/screenshots/map/j032_grade_before_after.png`. Gore part of this KL closed; the re-pinned grades remain.

### KL-039 Vale off-road ground is DTM at 1 m with cut/fill fades only: OPEN
- **What:** off the roads the ground is the EA 1 m DTM, with road cut/fill faded over 25 m. Natural slopes reach 214 % near the site boundary and old quarries (not smoothed, no walls). No trees, fences, ditches or barriers; buildings are plain boxes with no collision.
- **Impact:** a car can drive anywhere, including up steep banks and through buildings.
- **Plan:** collision volumes and boundary fence in a later Vale pass.
- **Update 2026-12-21 (map pass):** buildings and the garage now stop the car (KL-044 interim contact). Sheds have a plinth, palette cladding and a low-pitch roof. No boundary fence yet; steep natural banks remain.

### KL-040 Vale render cost: terrain triangles: CLOSED 2026-12-20
- **What:** terrain is 1 m data drawn at 2 m in 128 m chunks (near LOD within 650 m) plus an 8 m far LOD with skirts: 2.68 M triangles built, ~0.5 M drawn per frame, 206 draw calls. Measured 75 fps vsync-locked (13.3 ms) at 1600×900 on the owner's PC (RX 6600); the process step is 9.75 ms (cause not profiled; the world itself has no per-frame work beyond two trigger checks).
- **Impact:** fine on a mid PC; weaker GPUs may need a smaller near radius. The 19 MB ground file loads in ~4.6 s.
- **Plan:** shader-based terrain/clipmap if load time or memory matters.
- **Closed 2026-12-20 (ui-menus):** the 9.75 ms "process" figure is the vsync wait inside the engine's process monitor. With vsync off Vale runs at ~413 fps (2.42 ms frame) with trees, 478 draw calls; the drive scene's own `_process` is 0.11 ms. Load is mesh building (~4.5 s), not file reading (~0.03 s).
- **Update 2026-12-21 (map pass, vsync off, 1600×900, owner's PC, `--perf`):** time-trial start chase view 2.42 → 2.51 ms (421 k → 619 k primitives, 339 → 348 draw calls); garage spawn 3.69 → 4.43 ms (767 k → 1.05 M primitives, 470 → 525 draws). Cost is the multi-blob trees (5 kinds, ~250–350 triangles each) and kerb/paint meshes.

### KL-041 Garage tyres on the road base: grip order not meaningful yet: OPEN
- **What:** garage tyre ratios (garage_tyres_and_mods.md §1.3) multiply a reference tyre's μ. R-compound and 200TW are defined against the Cup slick, whose μ is the ASSUMED dev placeholder 1.0; the road base's OE summer tyre is its own placeholder 1.0. So on the road base the 200TW gives μ 0.92/0.93 and the OE road tyre 1.0, an inverted order. Winter is consistent (× OE tyre).
- **Impact:** open-mode tyre comparisons on the road base are not meaningful; every such car shows "MODIFIED · n estimates" and its changes stay tagged ASSUMED.
- **Plan:** the OE-tyre vehicle-level fit to 0.95 g / 34.1 m (RR-059) under its own ADR (ADR-033 item 4) and Cup calibration C1/C2; or the missing S001 ↔ 200TW link (research note §6 Q4).

### KL-042 Garage parts change only what CarSpec can hold: OPEN
- **What:** (a) damper coefficients c are held at the base car's values, so aftermarket springs run on stock dampers and the Öhlins/Koni curves are not modelled; (b) ballast, fuel and the RF roof change mass (and the roof its split and CG height) but not inertia, and ballast/fuel do not move the CG (positions UNKNOWN); (c) fuel options are relative to the base car's fuel load, which is UNKNOWN, as is the Cup tank capacity, so no upper fuel limit is checked; (d) wheels change spin inertia only (no unsprung mass in CarSpec); (e) the ECU tune is a uniform ×1.054 torque scale (vendor claim, shape ASSUMED); (f) the front ARB Soft/Stiff steps are ASSUMED ×0.8/×1.25.
- **Impact:** setup effects are first-order only; every ASSUMED step is flagged in the result (`Estimates`, `HudFlag`).
- **Plan:** per research note §5 (model extensions) and §6 (data).

### KL-043 Road ND2 base still has dev placeholders: OPEN
- **What:** `nd2_road_club_6mt.json` (ADR-033 item 4) carries road facts where published (ratios, FD, mass, dimensions, split, engine), but tyre force targets, damping ratios (0.35, no source), clutch capacity, front brake torque, inertias and CG height (excerpt) are ASSUMED, and CdA is UNKNOWN. With the soft OEM springs the zero-length corner spring gives a design compression of 0.27–0.28 m (Cup 0.06–0.07 m), i.e. an unrealistically long droop before a wheel unloads.
- **Impact:** the road car is a configuration check (method M1), not a validated car. A smoke run (T-GAR-12, auto-clutch, shifts at 7000 rpm, no launch sweep or rollout) gives 0–60 mph 7.0 s against the magazines' 5.4–5.9 s: not a test result, but a lead for RT-2 (launch sweep, 7450 rpm shifts, 1-ft rollout, road tyre μ).
- **Plan:** run RT-1…RT-4 per road_test_reference.md §5; spring preload/droop travel when hard points are known.
- **Update 2026-12-20:** RT-1…RT-4 run (`docs/research/road_test_results.md`). The 7.0 s smoke figure is test method plus traction: 6.47 s with rollout (6.12 s shifting on the limiter) against 5.4–5.9 s. The remaining gap is wheelspin on the placeholder road tyre. The launch also shows a ±15 % rear-load pitch/heave swing on the placeholder damping.

**Status updates 2026-12-18 (ADR-031, dt = 1/1920 s):** KL-002: T-NUM-2 passes at 1/1920 s (lateral error 1.07 cm). KL-020: T-NUM-11 still fails at 1/1920 s (ζ +10.4 %, ω_d +0.35 %). KL-021: approved. KL-022: accepted for stage 1, still failing as expected (3.5 mm roll-back; −11.4 % yaw).

**Status updates 2026-12-18 (ADR-032 applied, schema 1.2.0):** KL-024 **CLOSED**: the stage-1 model reads no TEST-VALUE (the HUD and telemetry list none); the idle controller band and clamp are sim settings. KL-023: rolling resistance is now on (f_r 0.012). KL-022 (still failing, now worse): (a) the wheels roll back 5.7 mm after the 50 % stop (was 3.5 mm; bound 1 mm). The car rests 14.7 mm behind the stop point (was 11 mm). The softer front (MR 0.67) gives more dive to spring back; the slightly higher rear holding torque (335 vs 300 N·m at 50 % pedal) does not offset it. (b) full lock unchanged: yaw −11.6 %. KL-020: T-NUM-11 ζ +9.55 % at 1/1920 s (was +10.4 %; wheel inertia 0.96). KL-030: the trail is now 0.044 m ESTIMATED and the scrub 0.015 m. Rim torque is about 5× larger (peak −18.8 N·m in the T-STR-7 ramp, was −3.85), and it falls only 0.7 % between its peak and the front-force peak (was 8 %). The T-STR-7 car test now **fails** its "already falling" criterion, as steering_geometry.md §5.2 predicted. With the FFB defaults (strength 0.25, full scale 5 N·m), the output reaches the 0.3 cap from about 6 N·m of rim torque, i.e. a_y ≈ 2.5 m/s². Moderate cornering therefore clips.

### KL-044 Vale collisions are a simple outline check: OPEN
- **Now:** buildings, tree trunks, hedges, rally arch legs and board posts stop the car. Bushes, stage tape and rocks do not. Since ADR-079 also walls, fences, marshal huts and signs of the British circuits, with the outline of the drawn car.
- **Update 2026-12-21 (map pass):** interim Godot-side contact: `ObstacleField` (garage, 1 shed box each, tree trunks as circles r = 0.3 m × scale, hedges as 6.3 × 1.3 m boxes; spatial hash) and `SimVehicleAdapter.ResolveObstacles()` after every tick: the car's plan rectangle (length_max × width_max_outer_rim, RR-001, centred mid-wheelbase ASSUMED) is pushed out and a planar impulse (mass, Izz, restitution 0.15 and friction 0.4 ASSUMED, `config/world/obstacle_contact.json`) removes the closing velocity. Self-test: 8.3 m/s into a wall and a tree, stops within 0.06 m of the face. Limits: 2-D (no height: a car cannot clip a roof edge or ride a hedge), no damage, no contact forces through the tyres/suspension, push-out happens after the tick (up to one tick of penetration). Proper fix needs the sim interface proposed in the map-pass report. Trees exist only when the scenery setting is on.

### KL-045 Time-trial ghost and delta use the best lap's 5 m trace: OPEN
- **What:** delta is time at the same distance along the course from `user://tt_reference.json` (best valid lap, samples every 5 m); the ghost replays 10 Hz samples. Neither depends on the setup, so the reference can come from another setup.
- **Impact:** a fine guide, not telemetry-grade; the reference is replaced only by a faster valid lap.
- **Plan:** per-setup references if the owner wants them.

### KL-046 No aerodynamic drag or lift in the sim: DRAG CLOSED 2026-12-24 (ADR-034 item 3); lift OPEN
- **2026-12-24:** drag is in the car (PHYSICS_MODEL §7.7), CdA 0.7 ASSUMED on both cars. CT-2 passes on its own: 64.10 m/s, against M2 with drag 64.59 m/s and the bound 65.3. RT-1 is 96.34 mph and RT-3 14.288 s, both inside the A1 ranges. No lift or downforce without a source. CdA is still a placeholder (G-08): calibrate it against a documented coast-down or top speed.
- **What:** CarSpec does not read `aero.*` (Cup `drag_area_CdA` 0.7 ASSUMED; road CdA UNKNOWN). Straight-line speed is limited only by rolling resistance and the rev limiter.
- **Impact:** CT-2 **fails** its real-car bound (solo top speed 67.9 m/s, limiter-bound, against ≤ 65.3 m/s). RT-1 trap is 102.5 mph against 94.1–97.0 (fails ±5 %). 0–60 is ≈ 0.15 s too quick. With a diagnostic test-only drag load at CdA 0.7, CT-2 gives 64.1 m/s and RT-1 95.95 mph.
- **Plan:** P-RT-1 (road_test_results.md §4): drag model reading the DB keys; the road CdA needs a source.

### KL-047 Low-speed wheel/tyre oscillation while the clutch slips: MODEL CAUSE FIXED (ADR-036.1, 2026-12-21); residual driver effect OPEN
- **What:** below ≈ 3 m/s, with the clutch slipping (engine inertia decoupled), the driven wheels' spin oscillates at ≈ 15 Hz between ≈ 0 and 20 rad/s when the drive torque is modulated (seen with a throttle-feathering launch driver, road base). The lagged slip can still drive forward while a wheel briefly turns backwards. The wheel + tyre-carcass torsional mode is lightly damped at low speed.
- **Impact:** no launch or traction controller can be built on the slip signal at walking pace. Full-throttle launches are not affected visibly (the tyres saturate). The headless slip-limited driver was dropped for this reason.
- **Plan:** P-RT-2: tyre-engineer / simulation-engineer to analyse the low-speed tyre transient (relates to KL-001, KL-021).
- **2026-12-21 (ADR-036.1, fix F-1):** the faded longitudinal low-speed damping is replaced by a non-fading carcass damper on the tread deflection rate (`tyre.carcass_damping_ratio_long` 0.5, ASSUMED). The wheel+tread mode now has ζ ≥ 0.54 at every speed (valley was 0.072 at 3 m/s), and the sim matches the discrete oracle within 2.2 % (R-047-2). Open-loop set: no backward spin except stalls (R-047-5). Replication with the raw wheel-speed slip driver (K = 10): HP rms 1.61 → 0.274 rad/s, 0 backward spins, but a small 17.5 Hz driver-loop residual remains (amp 0.17 rad/s), so R-047-1's proposed 0.25 rad/s bound is **not met**. With the lagged-slip (κ′) driver the HP rms is 0.13 rad/s (launch transient only). Residual = controller design (F-2: drivers use κ′ or a filtered wheel speed); director to decide the R-047-1 bound.

- **2026-12-24 (R-047-1 diagnosis, after the ADR-037 tyre fit):** R-047-1 fails at 0.357 rad/s. The cause is the test's lagged-slip K = 10 controller and the metric, not the car. Evidence is in TEST_RESULTS 2026-12-24:
  - one throttle cut (1 → 0 → 1) after a rear spin-up at V ≈ 2-3 m/s holds about 85 % of the HP energy;
  - dt-converged; rises monotonically with K; open loop (K = 0) gives 0.154;
  - threshold dependence on μ_x; clutch not locked during the event; 0 backward spins.
  - **Proposal for the director (not applied):** assert the KL-047 guard on the car rather than on a bang-bang driver. Any one of:
    - (a) assert on the open-loop run (K = 0, throttle 1, bound 0.25) and keep the κ′ and raw driver runs report-only;
    - (b) give the test driver a human-like throttle rate limit, e.g. a full stroke in ≥ 0.1 s (ASSUMED);
    - (c) take the HP rms over a window that excludes driver throttle reversals.
  - Keep the 0-backward-spin assertion in all three. Option (a) is the smallest and tests only the car.

### KL-048 Clutch heat is not modelled: OPEN
- **What:** the clutch can slip indefinitely. The best Cup launch in the CT-1 sweep (5 500 rpm) slips for 4.6 s and dissipates 270 kJ; 4 000 rpm dissipates 142 kJ and is 0.10 s slower. The real clutch's thermal limit is UNKNOWN.
- **Impact:** the best-of launch sweep is optimistic for high launch rpm, and so is a player who slips the clutch for long.
- **Plan:** P-RT-7: report the energy now; add a thermal limit when a clutch source exists.


### KL-049 Toe measurement diameter: OPEN (ADR-034 item 5)
The Cup guide's toe in mm does not state the diameter it is measured across (RR-073). The DB key `suspension.toe_measurement_diameter` is 17 in, the rim (ASSUMED). At the tyre OD (≈ 0.61 m) the angles would be about ×1.4 smaller. Toe (`toe_v1`) is not built yet (stopped by the Phase 2 brief), so nothing uses the key today.

### KL-050 Road base has no aero CdA: CLOSED 2026-12-24 (placeholder)
- **2026-12-24:** road `drag_area_CdA` 0.7 ASSUMED, range 0.58–0.85, the same as the Cup placeholder. No published ND/ND2 C_D or frontal area was found. Sensitivity over the range (AERO-5): RT-1 97.41–95.04 mph, RT-3 14.229–14.359 s. Not chosen to fit RT-1/RT-3.
`aero.drag_area_CdA` is UNKNOWN in `nd2_road_club_6mt.json`. When PM §7.7 drag lands (stopped by the Phase 2 brief), the road car would get no drag; proposal to the director: 0.7 m² ASSUMED, the same as the Cup car, until sourced.

### KL-051 No ice surface for T-MOD-CAT-1: OPEN
MODIFICATION_ARCHITECTURE §13 asks for a 10 s drive "on the ice surface". `config/sim/surfaces.json` has no ice, so T-MOD-CAT-1 uses the lowest-grip surface there (`grass_wet`) and says so.

### KL-052 Road-base tyre directions cannot be checked: OPEN
The road base's tyre μ is a dev placeholder equal to the Cup slick (RR-059, ADR-033 item 4). So on the road base, "R-compound / 200TW grip more than the OE tyre" (engineering expectation) is not true in the sim and T-MOD-CAT-2 does not check it (components record it under `direction_pending`). Closes with the road-tyre vehicle-level fit.

### KL-053 Rear-only tyre change: no balance direction check: OPEN
The older tyres scale peak μ and peak slip only. The four added on 2026-12-27 also scale stiffness and fall-off, with ASSUMED figures. On the rear axle alone it barely changes the linear-range balance, and the stock car is front-limited, so neither peak a_y nor step-steer yaw rate moved in T-MOD-TYRE-1 (0.882 → 0.884 g; 0.2035 → 0.2034 rad/s). The per-axle mechanics are verified exactly (targets, other axle unchanged); a near-limit balance metric is a director decision.

### KL-054 Longitudinal carcass damping ratio is ASSUMED: OPEN (ADR-036.1)
`tyre.carcass_damping_ratio_long` = 0.5 reuses the old low-speed ratio; no source has been read (RR-027 candidate, not read). It sets the wheel+tread mode damping (ζ 0.54–0.78 from 0 to 20 m/s) and above ≈ 10 m/s it adds a lead (τ_d = 2ζ_c/ω_n ≈ 7.8 ms) to longitudinal force build-up, so it affects transients and FFB, not steady-state forces (R-047-3: identical within 4e-12). The body sees the damper at the solved tread rate (Vehicle.cs step 6a) to avoid a first-order splitting bias. The lateral low-speed damping still fades over 0–3 m/s (unchanged; lateral F-1 to be decided separately).

### KL-055 EBD is an idealised slip-matching model: OPEN (ADR-036.2)
The rear limit is R_e |F_x0,rear(κ̄′_front)|: rear slip never above front slip, with no threshold, no hold/dump valve dynamics and pure-slip force (cornering not deducted, so under combined braking and cornering the limit is slightly high). The real Mazda EBD calibration is UNKNOWN; whether it is active on the Cup car in race trim is UNKNOWN (assumed active). Cut-out speed 2.0 m/s ASSUMED. At brake application the rear builds with the front's lagged slip (≈ σ/V later than with pressure alone). With fronts locked (no ABS) the rear limit follows the locked front's sliding force, so rears stay unlocked (R-BRK-1). The Cup braking target stays unset (ABS status UNKNOWN).

### KL-056 ABS is an idealised slip regulator: OPEN (ADR-036.2 stage D)
Road car only. The brake torque is capped at R_e |F_x0(κ_t)| at the wheel's load and surface, κ_t = 0.8 × peak slip (ASSUMED). There is no valve cycling, wheel-speed filtering or pressure dynamics, so it is close to the ideal stop (+2.3 %): an upper bound on real ABS. Pure-slip force: cornering is not deducted. Real Mazda calibration UNKNOWN. Cup ABS off (race-trim status UNKNOWN). Same 2 m/s cut-out as EBD.

### KL-057 No unsprung mass DOF; Stage E BLOCKED on tyre vertical data: CLOSED (ADR-323, 2027-01-02)
**Built in package 2.3 with estimated numbers, as ADR-290 allows; all tests listed below exist (`WheelMassTests`). What is left open is in KL-323.** The text below is the state before.
- **What:** each corner is one massless spring–damper. The wheel has no vertical mass, so wheel hop, kerb response and tyre-load variation from unsprung mass are absent (PHYSICS_MODEL §7.16, P2 §5.8, task T-16).
- **Why blocked:** the DOF's behaviour (the wheel-hop mode) is set by the tyre's vertical stiffness and damping. Both are UNKNOWN. The only number (k_t 230 kN/m, range 180–300, numerical_simulation.md §2.1) has no source. Implementing on it would validate nothing, so the director has held Stage E.
- **Data needed** (tyre-engineer / technical-researcher; register ids, page references):
  1. `tyre.vertical_stiffness` k_t [N/m] for the Michelin Cup tyre (215/40 R17 or the Cup size) at the race cold/hot pressure. Ideally load–deflection data, or at least a range with a source (RR-027/028 or Michelin data).
  2. Tyre vertical damping c_t [N·s/m], or a sourced damping ratio of the wheel-hop mode.
  3. `tyre.wheel_mass` (tyre + wheel), plus hub, brake and upright mass per corner, front/rear, replacing `suspension.unsprung_mass_front/rear` 35 kg (ASSUMED). The Flis/Brembo parts lists may give part masses.
  4. The share of spring, damper and ARB that counts as unsprung (motion-ratio-weighted link masses), if available.
- **Hand-calc tests to run once the data exists:**
  - Quarter-car eigenfrequencies:
    - Wheel hop f_hop = (1/2π)√((k_w + k_t)/m_u).
    - Body f_body = (1/2π)√(k_ride/m_s), with k_ride = k_w k_t/(k_w + k_t).
    - Sim free decay within 2 % per corner, front and rear, at 1/1920 s and 1/7680 s.
  - Wheel-hop damping: ζ_hop = (c_w + c_t)/(2√((k_w + k_t) m_u)), within 10 %.
  - Static: tyre deflection F_s/k_t, and ride height and corner loads unchanged within 0.1 % (W-4 still passes).
  - Step bump (e.g. 20 mm at 20 m/s): peak tyre load and contact loss against the 2-DOF linear oracle. F_N ≥ 0 always, contact ⇔ F_N > 0.
  - Energy: T-NUM-6 residual first order, and still ≤ 0.1 % at 1/1920 s.
  - Stock outputs (RT/CT, W-1…W-4, T-NUM-2/9) reported before/after; nothing tuned to targets.

### KL-058 Camber has no effect on tyre forces; camber_v1 gated: CLOSED for the MX-5s (ADR-324, 2027-01-02)
- **2027-01-02:** a second search found four fitted tyres (RR-386 to RR-390). The MX-5s' tyres now pull and grip by their lean with estimated numbers, and the road tyre was fitted again to the same two figures. What stays open is in KL-324. The text below is the state before.
- **What:** the Mx5T1 camber terms exist with c_gamma = p_gamma = 0 (ASSUMED). Static camber, camber with roll and with steer (SteeringGeometry.CamberWithSteerRad, tested, not wired) are not applied.
- **Why:** a time-boxed search (2026-12-25) found no measured camber stiffness or camber mu-loss for the Cup or road tyre, nor a citable generic range. The calibrated grip (0.950 g, 34.14 m) already contains the real cars' camber.
- **Data needed:** TTC (RR-021) proxy trends or Michelin data; then a director decision on refit.

### KL-059 Pneumatic trail sign in reverse: FIXED 2026-12-25
- **What was wrong:** Mx5T1 used M_z = -t F_y in both directions, so rolling backwards the aligning torque had the wrong sign.
- **Fix:** M_z = -t F_y sgn(V_cx). The sign blends over 0-0.5 m/s of backward rolling (`reverse_trail_blend`, SIM-SETTING) so the steering force has no step at standstill. Forward driving is bitwise unchanged.
- **Tests:** ReverseGearTests: backwards equals the forward tyre turned half a turn (exact), no step through standstill, front tyres trail in a slow turn both ways, forward driving independent of the branch.
- **Still missing:** the contact patch's own roll-out length (the real flip takes about one patch length), and the feel has not been checked on the owner's wheel.

### KL-060 Ride height does not change the air
On the MX-5s ride height now also moves camber, toe, track, roll centre and the droop left (ADR-324). On the other cars it still moves only the centre of gravity and the bump stops. Lift and drag do not change with ride height on any car: no aero map exists.

### KL-061 Damper click forces are mostly borrowed
Only front rebound has a published click spread. Front compression and both rear adjusters use the same ratios (ASSUMED). The high-speed lever is not offered: only its rear compression curve was read.

### KL-062 Turbo kit has no lag, heat or mass
Only two points of its torque curve are published. Throttle response is better than a real turbo car's, and the kit's weight is missing from the front axle.

### KL-063 ABS on loose ground: fixed, calibrated to one figure
Fixed by ADR-051. From 60 km/h on gravel: 22.6 m with ABS, 17.8 m locked (27 % longer, as in RR-142). The figure was read in a citing text, not the report itself. ABS is still an ideal regulator with no pulsing. It no longer locks a wheel on dirt, mud or grass.

### KL-064 Older semi-slick tyres grip gravel too well
Only the four newer tyres have their own loose-ground grip. `r_compound` and `tw200` still beat the road tyre on gravel. Correcting them changes saved builds that use them, so it needs the owner's go-ahead.

### KL-065 New tyre compounds are mostly estimates
Differences in stiffness, fall-off and loose-ground grip are ASSUMED, and the drift tyre entirely so. There is no wear, temperature, pressure or wet grip.

### KL-066 Rally stage: simple ground, boards you can drive through
The trails have one dirt surface: no ruts, loose stones or change in grip during a run, and no dust. Arches, boards and tape have no collision. The steepest climbs are about 28 %: a car stopped there needs full throttle to pull away.

### KL-067 Rally car: estimates and missing effects
Spring rates come from a search excerpt and damping is ASSUMED. The simulator has no floor contact, wheel droop limit, stone damage or dust, so the sump guard only adds weight. Whether the Cup front brakes fit inside a 15-inch wheel is not known. The scripted driver takes the stage gently (at most 17 m/s), so its times do not rank the cars.

### KL-068 Test pad on the mini track drives like grass: FIXED 2026-12-27 (ADR-054)
It was drawn as tarmac, but the physics had grass there. The pad now counts as tarmac (`PadArea`). Braking or skid-pad figures taken on it before that date are wrong.

### KL-069 Sound: nobody has judged it against the real car
Tone and balance were set by measurement and judgement, without listening. No menu sounds, no echo from buildings. The ghost is silent, and rivals have an engine sound only (no tyres). Every hit sounds alike, whatever was struck.

### KL-070 Tyre condition and weather are approximations
Heat capacities, working ranges, wet factors per tyre and pressure effects are ASSUMED; only the wet asphalt ratio has a source (RR-140). One temperature across the tread, no wear, no blistering. Off the British circuits there is one wetness for the whole map, without puddles (KL-079). Spray is only drawn. Rain does not touch the windscreen.

### KL-071 British circuits are not surveys: OPEN
Road width is one assumed value per circuit; no banking or camber; heights are smoothed from tiles made from about 2 to 30 m data, so short crests and dips (the Mountain at Cadwell, Deer Leap at Oulton) are softer than the real ones. Croft measures 3.7 % and Anglesey 2.6 % shorter than published, the other eleven are within 1.2 %. Woods, buildings, stands, hedges, gravel traps, tarmac run-off and bridges stand where OpenStreetMap has them (ADR-057); what it lacks is missing here (Snetterton, Thruxton, Croft, Cadwell and Castle Combe have no gravel traps in it). Building looks, most heights, kerbs, barriers, tyre walls, catch fences, boards and marshal posts are made up. Kerbs are flat and drive like tarmac. Pit lanes are drawn but shut off by the barrier. Saved times belong to this version of the road (ADR-059). Beyond the barriers the drawn land and the physics ground differ.

### KL-072 Caterham Seven is mostly estimated where it handles: OPEN
Size, tyres, gears, power, steering and brakes are published. Tyre grip, dampers, suspension geometry, centre of gravity height, inertia and brake balance are ASSUMED or ESTIMATED; no measured data was found. The de Dion rear axle uses the same independent-corner model as the MX-5, so the wheels' shared camber and mass are not represented. Drag is derived from the claimed top speed. Lift at speed is not modelled (no figure found).

### KL-073 Caterham parts: what is guessed: OPEN
Only peak engine figures, ratios, sizes and prices are published (ADR-058). Tyre grip steps, the effect of width, damper steps, brake forces, differential locking, flywheel weight and wheel inertia are assumed. The 620's added weight is the whole car's. The 13-inch ZZS and R888R keep the 15-inch pressure settings. Track exhausts only make the sound louder and add pops. Lowered floors move the driver's weight, not the camera. The rear wing, aero arms, carbon panels, cages and seats are looks only.

### KL-074 Fuel and pit lanes: what is guessed: OPEN
Burn rate, refuelling speed and the Cup car's tank size are assumed (ADR-061); no measured consumption was found. Fuel sits at the centre of gravity, so a full tank changes the weight but not the balance. There is no fuel surge. Pit lane widths, box places and the speed limit are not the real ones. There are no pit crew, tyre change or speeding penalties. A strip of grass can show between the pit lane and the garages.

### KL-075 Racing: what is simple or missing: OPEN
Rivals (ADR-062) burn no fuel and have tyres that are always at their best temperature. No flags (since built: ADR-071) or damage (since built: ADR-190). Slipstream and track limits are built (ADR-068): the front car gains nothing from a car behind, and there is no loss of grip in dirty air. The cars still touch: about one to four touches per car in a two-lap race with twelve cars, most of them light, the hardest seen 13 m/s (Castle Combe). At Cadwell Park the "expert" level runs up to 4.5 m wide at two blind downhill corners. Their engine sound is two loops, pulling and coasting. How good the levels feel to a person is not known.

### KL-076 Drift mode, changing weather and tyre wear are partly game rules (ADR-064, ADR-065)
- The drift score is this game's own; no judged competition works like it, and nobody has compared the car's drift with a real one.
- One wetness for the map and one for the racing line of a circuit: puddles on circuits only (KL-079). The road does not cool or warm with the weather.
- Tyre wear has three parts across the tread (KL-079) but none round it: no flat spots, no graining. The size of every effect is ASSUMED.
- Rivals change tyres (ADR-067) but burn no fuel.

### KL-077 Racing in the rain: what is assumed (ADR-067): OPEN
- The Cup rain tyre is real, but no figure for its grip, temperature range or life was found; all are ASSUMED. From 32 % wet it beats the slick in this model. For the MX-5 road car and the Seven no rain tyre was found.
- The racing line dries with time, the same whether one car laps or twenty.
- Rivals judge the road as it is now. They do not wait for each other's stops, and in a short race on a drying road they rightly stay out: at Knockhill slicks gain about 2 s a lap and a stop costs about 30 s.
- A rain tyre looks the same as a slick on the car.

### KL-078 The computer's lap (ADR-069): OPEN
Its line on the road does not change, only its speeds, so a person can be faster with another line. Tyres are at their best temperature, new, and no fuel is carried beyond the car's own weight. Not for the Vale circuit, rally stages or changing weather. No real lap time was compared with it.

### KL-079 Puddles, uneven wear and rivals' fuel (ADR-070): OPEN
- Puddles are not where real ones are: the crossfall of the circuits is not in the data. None on the Vale circuit, rally stages or in the pit lane. They follow the road's wetness and do not run or splash away.
- A floating tyre feels no push from the water on the car's body, only on the wheel, so deep water slows the car too little.
- Wear across the tread uses the set camber; body roll and camber change with steering are left out. Temperature is still one value across the tread. Camber changes the grip of the MX-5s' tyres only (ADR-324).
- Rivals do not save fuel, and plan their laps without its weight. The computer's fastest lap carries no fuel use.

### KL-080 Flags and penalties (ADR-071): OPEN
- Flags inform only: overtaking under yellow or ignoring blue is not punished, and computer drivers do not slow down for yellow.
- No black flag (disqualification), and no orange-disc flag for damage.
- Blame is worked out from speeds at the moment of contact, not from who was entitled to the corner.
- Hitting a wall is not judged. Penalties are added to the race time; there are no drive-throughs.

### KL-090 Xbox controller (ADR-073): OPEN
- Checked with sent button events and the physics, not with a real controller in the hand: the feel of the steering and the vibration strengths need the owner's opinion.
- The British circuits have no kerbs in their road data, so kerbs vibrate on Vale only.
- The triggers have no vibration of their own (Xbox impulse triggers): Godot has no call for them.

### KL-085 Vale's ponds do not act on the car (ADR-075): OPEN
A car that leaves the road into a pond drives on the bottom as if on grass: no drag, no splash, no loss of grip. The ponds are under 0.8 m deep. Where they stand follows the hollows in the height data, not a survey.

### KL-086 The MX-5's look (ADR-076): OPEN
Compared by eye with photographs of the 2016 Cup car, not with drawings or measurements: curves, lamps and cockpit sizes are by eye. The photographed car's window net and door bars are not modelled. Mirrors show only sky. The frame rate was not measured on a graphics card, only triangles and a software renderer. There is no driver in the car.

### KL-102 New menus and driving displays (ADR-093): OPEN
- Tried with sent button events and still pictures, not with a real controller in the hand. The frame rate with the new displays was not measured on a graphics card.
- The steering marker shows how far the steering is turned as a part of full lock, not degrees.
- The setup explanations are general vehicle dynamics. Not each one was checked against this game's physics.

### KL-106 Street racing (ADR-097): OPEN
Race distances, number of rivals and difficulty are guesses, and no person has driven these seasons. Computer-driven races with 10 cars (2026-12-29) all finished and no car was put back on the road: 205s on London, Silvias on Monaco, Evos and Mustangs on Monaco and Tokyo. At most 4 recorded touches between cars in a race, walls touched at 3.4 m/s at most. Nine rivals at most, because of the drawing cost of a full grid in a city.

### KL-101 The game can get slow after it has been open for a while (ADR-091): OPEN
- One report: 23 fps after 17 minutes on a GTX 1060 3GB, against 88 fps freshly started with the same settings, triangles and draw calls. Every scene was about four times slower.
- Suspected, not proven: the card's memory was full. The game used about 1.55 GB and other programs about 1.5 GB of 3 GB. ADR-091 lowers the game's share.
- Not the cause as far as checked: the engine's memory figures stay level over three races and menus in a row, and a 12-car race takes about 0.3 ms per physics tick on the processor (measured on a server, not on that PC).
- Not reproduced on that PC on 2026-12-28: a 12-minute session of the new build ended at 85 fps.
- 2027-01-01: no growth either over two rounds of 11 places (races, drift, rally, touge, garage and menu): 402 MB on the second and third visit to Vale.
- The report itself had about 42 of 43 ms on the graphics card, with the same work to draw, so the card was slower, not the game's processor side. Two causes fit: its memory was full because of other programs, or it ran at a low clock speed. Nothing measured tells them apart yet.
- Next: `user://slowdowns.json` records both by itself when it happens again (ADR-100, point 7).

### KL-096 Road MX-5: outside size taken from the Cup car (ADR-081): OPEN
`nd2_road_club_6mt.json` has no length or width, so contact uses the Cup car's 3.915 x 1.735 m. ASSUMED. The road car's own figures need a source.

### KL-095 What can still be seen to clip (ADR-079): OPEN
- The underside is 8 to 12 points of the standard body: a fitted splitter or diffuser can still dip a few cm into a bank. Rivals have no underside contact, and a car on its roof would still sink in.
- The chase camera can pass through walls and hills.
- Kit beside the pit boxes, awnings, pit signs and the start gantry's legs next to a pit lane are not solid.

### KL-092 Trackside models (ADR-078): OPEN
All shapes and sizes are made up to look right. Nobody moves: the crowd, the flags on poles and the wind turbine stand still. A model changes to its plain version in whole 50 m squares, which can be seen if you look for it. Frame rate not measured on a real graphics card.

### KL-098 British hill climbs and rally stages (ADR-084): OPEN
- Not surveys. Road widths, camber (none), verges and the exact start points are ASSUMED. The height data smooths out small crests, dips and jumps, and forest roads have no ruts or loose-line grip of their own.
- Prescott, Harewood, Doune, Loton Park, Gurston Down, Wiscombe and Barbon are missing: the map source used here (Overture Maps) leaves out roads marked as race tracks. The OpenStreetMap server itself has them.
- Nobody can run wide: the edge is solid from start to finish, also where the real road has an open drop or a field.
- No spectators, service park or marshals, no other cars and no computer's lap. Side roads end in coloured blocks.
- Not driven by a person yet, and frame rate not measured on the owner's PC.

### KL-099 Brooklands: what is guessed (ADR-085): OPEN
- ASSUMED: buildings, trees, stands, barriers, the pit lane beside the Railway Straight, where the start line is, and how each banking begins and ends (165 m). Two of the four bends (9 and 27 degrees) are inferred: the source's text has lost its decimal points.
- ESTIMATED: straights, gradients and ground levels, fitted to open height data. The height of the bump at the river (28 cm) is set so that a car just lifts at 130 mph.
- The concrete is as smooth as any other circuit. The real one was famous for being rough; no measurement was found.
- An MX-5 is too slow to need the top of the bankings, so computer drivers stay low on them.
- Not tried: a person driving it, force feedback on the bankings, and the frame rate on the owner's PC.

### KL-100 Motorsport events (ADR-090): OPEN
- Nobody has driven them with a controller or a wheel yet: tested by scripted drivers and by looking at still pictures.
- Levels, spreads, reaction times and fuel and wear rates of the events are ASSUMED game rules. No real results were compared.
- Rallycross has no joker lap (the longer way round that real races ask for once), because a circuit here has one road only. Both circuits are invented.
- Rallycross circuits have no pit lane.
- The others in time attack, sprint and autotest are times only; they are not seen.
- Autotest reference times are for a scripted driver, one per kind of car, and do not follow parts from the garage. In the wet they are scaled by an ASSUMED factor.
- The drag strip has no rubber, no burnout and no handicap start.
- Godot reports a few leaked objects when it closes after an event self-test. Cause not found; no effect seen in play.

### KL-115 Street circuits (ADR-115): OPEN
- Driven by the computer driver only. Nobody has driven them with a controller or a wheel, and no frame rate is measured on the owner's PC.
- Road widths, walls and corner shapes are ASSUMED. No street camber, manhole covers or road markings other than lane lines.
- No pit lane, so no pit stops there.
- Tokyo has no other traffic, and its two turns do not exist in reality.
- Buildings are outlines pulled straight up, with a few kinds of front. They look like the city, not like the real buildings.
- With twelve cars at the start the picture is over the speed limits (London 3.7 M triangles, 5,200 draw calls), of which the other cars are 2.9 M and 4,300. The street itself is within them.

### KL-103 Computer drivers seldom pass each other on a clear lap (ADR-086): OPEN
- Two Cup cars, the faster one behind, 200 s, six circuits: with 0.18 more pace it got past on 3 of 6 (1 of 6 before ADR-086); with 0.10 more on none (1 of 6 before). It closes up in the corners and then follows, as both have the same engine. Places change mostly in the first corners.
- Since ADR-260 they let a leader by under a blue flag, push harder when stuck behind a car, and pass and defend more with the aggression slider up. They still make no mistakes on purpose.

### KL-104 Rally seasons (ADR-094)
- The rivals are times only; nobody is seen on the stage, and no rival ever retires or crashes.
- The computer is careful on gravel: 54 to 75 km/h on average on the forest stages. How far a person beats that is not known, so the season levels may need changing once someone has driven them.
- Times are for the round's own car. Better tyres or suspension from the garage are an advantage the rivals do not answer.
- Changing weather gives the rivals the middle of a dry and a wet time, whatever the road was like for the player.
- A stage can be started again until its first valid finish.

### KL-110 Midnight Docks (ADR-110): OPEN
- Not driven by a person yet: how dark it is, the width and the places of the clipping points were judged from pictures and a scripted driver.
- Frame rate not measured on a real graphics card.
- The lamps throw no shadows, so their light also falls behind containers.
- Nothing but the barriers, sheds and the start gantry is solid; the barriers keep every car away from the rest.

### KL-105 The garage (ADR-095)
- Frame rate on the owner's GTX 1060 and the feel on a real controller are not checked. The pad was tested with made-up button events only.
- A car changed outside the garage, under "Parts and paint" in the main menu, does not change in the garage.
- Mirrors show no picture, and doors do not open.
- On foot (ADR-121): the driver sits down and gets out at once, without climbing over the door, and throws only a soft spot as a shadow.
- Own designs (ADR-099): the cost of 16 pieces on a real graphics card is not measured. Pieces lie flat on the side, top, nose or tail, so they stretch where the body curves away. Only the player's cars wear them, not the rivals.

### KL-107 Drone and photo mode (ADR-098): OPEN
- Not flown with a real controller yet: the stick feel of both ways to fly needs the owner's opinion. Frame rate with the wide lens not measured on the owner's PC.
- The drone stays out of the ground and the player's car, but flies through trees, buildings and other cars.
- A replay cannot be saved: it is gone when the map is left, the race is started again or the car is changed. The game does not make video files; record the screen (Windows: Win+Alt+R).
- Other cars' smoke is not in the replay. Weather and time of day stay as they were when the drive was paused.
- Not reachable from the result screens after a race or event, only from the pause menu.

### KL-120 The driver and walking (ADR-120): OPEN
- Not tried with a real controller in the hand, and the frame rate is not measured on the owner's PC.
- Doors do not open: the driver climbs over them, or the picture fades in cars with a roof or a cage.
- The gear lever and handbrake of the road MX-5 are part of the console and stay still under the hand. The Seven's lever moves.
- Rivals and the ghost do not see someone standing on the track: they drive through them.
- No going into buildings, no jumping and no sitting in the passenger seat. The driver has one face and one kind of suit.

### KL-130 Touge (ADR-130): OPEN
- Road width, guard rails, walls, lamps and signs are not surveyed. The height data is coarser than in Britain, so short crests and dips are missing.
- The rivals' pace is a guess: nobody has driven against them yet.
- A rival does not defend its line and seldom passes (KL-103), so a run is mostly decided by the gap.
- Drift scoring has no hairpin zones on the pass.
- Frame rate was not measured on a real graphics card; only triangles, draw calls and memory were counted.

### KL-140 Track builder (ADR-140)
- Loops only: no stages from A to B, no banking, no pit lane, no second layout on one track.
- The land is made up round the road. Kerbs and barriers are placed by rule and cannot be moved by hand.
- The computer's test lap was checked on the three tarmac starters, not on the rallycross one or on drawings by people.
- With a full grid, the start is over the draw call limit, as on the British circuits: that is the rivals' cars, not the track.
- Tried with simulated controller input only, and drawn without a graphics card. Not tried on the owner's PC.

### KL-125 Cutscenes (ADR-105)
- Checked in software rendering and by self-test; not yet timed on the owner's graphics card, and nobody has listened to the music yet.
- Hand-placed shots: Brooklands, Brands Hatch, Cadwell Park, London, Monaco, Tokyo, Midnight Docks, Omote-Rokko both ways, Great Orme. All other maps use the ones worked out from the road. The night maps are dark in them.
- On Vale in free drive the shots show the time trial circuit, then the car where it stands.

### KL-156 Model years and the older Silvias drive like another car (ADR-156)
- The MX-5 years drive like the 2019 ND road car, the S13 and S14 like the S15: engine, gearbox, mass, suspension, steering, brakes, air and grip. The 2016 ND really has 158 hp instead of 181. Times set in them mean nothing yet.
- Lamps, mouths, wheels and overhangs are shaped by eye (ASSUMED). Rim widths of the S13 and S14 are ASSUMED; the tracks of the 1996 S14 are those of 1994.
- The cockpits do not change with the year, except that the Silvia S13 has an older dash. No own engine sounds. The ND years share one set of colours.
- Not driven by a person yet, and not timed on a real graphics card.

### KL-155 The older MX-5s drive like the ND (ADR-155)
- Engine, gearbox, mass, suspension, steering, brakes, air and tyre grip of the NA, NB and NC are the ND road car's. Only the sizes are their own. Times set in them mean nothing yet.
- The bodies are shaped by eye from the published sizes; overhangs, lamps and cabin are ASSUMED. No soft top up, no hardtop, no own engine sound. Rivals do not use them, except with "The same as mine".
- Not driven by a person yet, and not timed on a real graphics card.

### KL-150 Cars for the other series (ADR-150)
- The hill climb single-seater is our own design; its shape and most of its figures are estimates (RR-307). No computer rivals drive it in the hill climb yet.
- Not driven by a person yet. Only acceleration, top speed, which wheels lock first and steady cornering were compared with reports; damping, bars, centre of gravity, inertia and most suspension data are estimates or assumptions.
- One tyre grip per tyre class. A real Mini on 1960s tyres and a 205 on its own differ more than here.
- The Evo's centre and rear differentials are plain couplings: no active yaw control. The Mustang's rear axle and the Mini's cones are described by wheel rates only.
- The V8 and flat-six sounds are generated, not recorded. Their pitch is right; their character was measured but not yet judged by ear.
- No reference time for the new cars in the autotests, and no rally or drift season for them yet; they can be driven there.
- Drawn without a graphics card only: frame rate is not measured on the owner's PC.

### KL-160 Weather within the race (ADR-160): OPEN
- The forecast is always right, and the rivals do not use it: they judge the road as it is now. So does the tyre advice.
- In a short race a tyre stop rarely pays (about 30 s lost), so the right answer is often to stay out. There is then no advice.
- Touge battles, rally stages and events without a race keep the general timing: first change after 70 to 240 s from dry.
- Rain also falls in the tunnels of Monaco and Tokyo, and their road gets wet.
- Not yet driven by a person or timed on the owner's graphics card.

### KL-161 One unexplained crash while loading Vale: OPEN
- Seen once in eight headless self-test runs of the drag event on a cloud machine (2027-01-01): the engine aborted in `ValeWorld.BuildTerrain` while adding a mesh, with two other copies of the game running. It did not happen again and the cause is not known. Worth a look if a map ever fails to load.

### KL-170 Ghost cars and leaderboards (ADR-170)
- Only laps on this PC: no online leaderboard, and a ghost cannot be sent to someone else yet.
- Of laps from before this version only the best one per car has a ghost; the others have just a time. If its car is no longer known, the ghost shows the nearest build of that kind.
- A ghost's wheels do not turn or steer.
- Best times and sector colours while driving are per car, not per driver.
- Not driven by a person yet, and not timed on the owner's graphics card.

### KL-180 Force feedback (ADR-180): OPEN
- Not felt on a real wheel yet. The direction comes from the documentation and other programs; the direction check in the settings settles it.
- Hands off, the simulated wheel centres up to 40 m/s at strength 1.5 and up to 50 m/s at 0.8. Faster or stronger than that it can still swing by itself unless it is held. The TMX's inertia and friction in that test are ASSUMED.
- The force runs about one drawn frame behind the tyres, more when the frame rate is uneven.
- Only the Thrustmaster TMX is driven (vendor and product number in `ForceFeedback.cs`).
- The model still has no power steering and no weight jacking (KL-030).
- **Checked with wheel mass (ADR-323):** nothing shakes by itself when parked, straight or in a bend, with the wheel held still; a 50 mm kerb kicks 1.7 to 1.9 N·m at the rim (2.1 to 2.2 before) and is gone after 0.7 s. Hands off and let go from an angle, the road car's steering keeps swinging above about 42 m/s (150 km/h), as before, now from 1 to 2 m/s less. For package 2.6.

### KL-185 Bridges and the 3D view in the track builder (ADR-185): OPEN
- Not used by a person yet, nor with a real controller or on a real graphics card.
- Only roads over roads: no tunnels, no junctions on one level, no bridges over water or over nothing.
- Camera cars, the drone and walking were not tried under or on a bridge. Rain falls under bridges too.
- The model shows simpler trees and buildings than the game.

### KL-190 Updates from the main menu (ADR-190): OPEN
- Tried against a pretend server on Linux: finding the version, fetching the launcher, a wrong checksum, no connection. Starting the launcher from the game on Windows has not been tried.
- Versions before 0.3.1 do not have the button. They need the launcher.
- Only versions the owner has published are found, not drafts.

### KL-260 Sliders and adaptive AI (ADR-260): OPEN
- Not raced against by a person yet. The player's measurement was only tested with a computer driver in the car; it read up to 0.03 of pace (8 skill points) off.
- It rewards pace on clean stretches only. Somebody who is quick but crashes often gets rivals who are too quick; the low challenge helps.
- The quickest computer driver is skill 100. A quicker player outruns them, whatever the challenge.
- "Gentle" drivers touch each other less often, but not more softly.
- The sliders do nothing in drag races, autotests and other events against a table of times; there an own skill number counts as the nearest of the four levels.

### KL-230 Heat in the ground (ADR-230): OPEN
- The computer drivers' tyres are always at their best temperature, as before: a hot or cold road changes the player's tyres, not theirs.
- One measured day is the only check. How much a real tyre's grip changes with the road's temperature was not validated: the tyres' working ranges and the heat flow from the road are ASSUMED (§7.17).
- A place that has just come out of the shade is at once as warm as if it had always been in the sun. Only matters with passing time.
- Hills, bridges and barriers cast no shade on the road, and trees are fewer with the foliage setting low, so there is less shade too.
- One wetness for the warmth of the whole road, that of the racing line.
- The sun stands as at Vale in April on every map, also in Tokyo and Monaco: the same as in the picture.
- Burnouts do not heat the spot they are made on.
- Not driven by a person yet.

### KL-240 Crash physics (ADR-240): OPEN
- One class-average body strength for every car, and no roll cage in it. Nothing was compared with a crash test of an MX-5: no free data was found.
- Hedges and barriers are as rigid as walls. Real hedges, tyre stacks and steel barriers give way.
- The contact is flat: a car cannot be thrown over a barrier by the blow, and a low wall counts as a high one.
- Wheels do not come off, glass does not break, doors do not open. Bits are decoration: cars drive through them.
- A replay shows the damage of its last moment from the start. The ghost is never damaged.
- Stripes and numbers painted by the shader slide a little over a dent.
- Nobody has judged by driving whether "normal" is too much or too little.

### KL-250 The feel changes of ADR-250: OPEN
- Measured in scripted runs, not yet driven by a person.
- Tyre springiness and wheel mass came with ADR-323: the same 50 mm kerb now gives 3.6 to 6.4 times the standing load instead of 4.3 to 17, also on cars without a damper knee.
- The damper knee of the Escort, 911 and single-seater and every peak slip angle are ASSUMED.

### KL-270 Go-karts and Daytona Milton Keynes (ADR-270): OPEN
- Not driven by a person yet, neither with a controller nor a wheel. The gamepad's steering range for karts is tested in the physics only.
- The frame does not flex: a real kart's frame twists and lifts the inner rear wheel. Here the steering jacking and stiff springs do that.
- The SR5's best computer lap is 77.8 s on the rebuilt track (78.4 s before), the real record 71.6 s. Likely causes, none proven: tyre grip, driver weight (75 kg here), width and use of the kerbs, the slow pull below 2700 rpm.
- No tyre, drag or clutch data of either kart was found; no real DMAX lap time either.
- Track (rebuilt, ADR-342): 1129 m and 6.5 m wide everywhere (no paved widenings). The mouth of the pit lane, the white line into it, the lane from past the pit building back to the track, the places of the things beside it and the start line are estimates from pictures. Kerbs are only recorded in the track data, not shaped. No banking or camber; heights come from a coarse terrain model.
- The pit lane has no pit logic: no speed limiter, no stops, rivals never use it, and a lap through it does not count.
- Buildings, railway and tyre walls are our own simple shapes.

### KL-280 Upgrade and tune (ADR-280): OPEN
- The size of every step is assumed: directions hold, amounts are a guess (RR-309).
- Inner parts such as the engine, gearbox and springs are not modelled; the camera goes to where they sit.
- Camber cannot be changed yet, although the MX-5s' tyres feel it since ADR-324: the garage has no dial for it. Gears cannot be set one by one; the final drive moves them all.
- Not tried with a real controller, and the frame rate on the owner's PC is not measured.

### KL-321 The measuring bench (ADR-321): OPEN
- Cars that drive on another car's numbers (KL-155, KL-156) are left out, unless named: `bench mx5_na`.
- Flat dry reference surface only: no roughness, surfaces, tyre heat, wear or fuel.
- The kerb test's loads rest on estimated tyre stiffness (KL-323). For the karts they still mean nothing: their wheels have no mass.
- The test drivers are simple. A changed figure can come from the driver as well as the car.
- **Acceleration with spinning wheels:** the test driver floors the throttle and changes up as soon as the engine is at its limit, also when only the wheels spin. In its best start the Mustang changes into second at 6 m/s, so its 0 to 60 mph of 6.1 s says little about the car. The Caterham's best figure (4.12 s) was one start of seven; with the round wheels of ADR-324 no start repeats it, and the best is 4.46 s (Escort 4.46 to 4.65 s for the same reason). The MX-5s' best starts do not spin. Give this driver the rule that the computer drivers have (ADR-323 item 11), and measure the older physics again with it, before these figures are compared with published ones.
- The physics version is raised by hand. A change made on the owner's PC without raising it ranks old and new laps together.
- Drift scores and saved career results carry no physics version.

### KL-323 Wheels with mass and springy tyres (ADR-323): OPEN
- Not driven by a person yet, and not felt on a wheel.
- **No circuit has kerb shapes yet** (package 2.5). Until then kerbs are flat paint, and the contact patch works only on the bench and in tests.
- **Kerb loads rest on estimates:** the peak on a 50 mm kerb is uncertain by −11 % to +17 %, mostly from the tyre's stiffness. The tyre's damping is ASSUMED. No measured kerb load of any of these cars was found.
- **Loose ground shakes the wheels more, and nothing has been compared with that.** Front left load at 25 m/s on gravel, rms of the resting load, before and after: road MX-5 8 and 24 %, Escort 15 and 21 %, Cup 22 % both times; the same with 4, 8 and 16 substeps. A stiff tyre with a hopping wheel does that, so grip on rally stages and trails differs from before.
- Not in the model: the tyre's width (the road is read under its middle only), the rim hitting a kerb or the ground (in a 1.5 m drop the tyres are squashed by 85 to 205 mm, more than their sidewalls are high; review 2), steps higher than 0.4 of the tyre's radius, a rolling radius that changes with the squash, the wheel's gyroscopic moment, and brake torque that reacts through the suspension links (on the MX-5s it does since ADR-324).
- The wheel hangs on an ASSUMED droop stop where its spring would be free, 11 to 106 mm below rest. The MX-5s have estimated stops of their own since ADR-324.
- **A pitched car on a road read at one point** stood a little too low on its tyres, 0.18 mm at 2° and 1.1 mm at 5°, and the road pushed 5 mm per degree from below the wheel's centre: 0.03 s a lap at most, but up to 5.8° more turning when the Cup car braked hard in a turn. Fixed with ADR-324: the wheels are round on every road.
- A crash pushes the car as one rigid body, so its wheels jump with it.
- Steering jacking (§7.19) works in this model too, but no car with wheel mass has such an arm yet.
- The roll centre stays on the road under the middle of the car (ASSUMED), except on the MX-5s (ADR-324).
- Another tyre size in the garage keeps the stiffness of the car's own tyre. By the formula of RR-341 that is up to about 10 % wrong, inside the stated range.
- **Two standard pressures:** the stiffnesses come from that formula at 220 kPa (GT3 200, Caterham 165, single-seater 120), but the game takes them as those at its own standard warm pressure, 206.8 kPa unless a tyre has its own (`config/sim/tyre_conditions.json`). At 206.8 kPa the formula gives about 5 % less for the MX-5s, and at the 200 kPa of the Caterham's ZZR and slick tyres 202 kN/m instead of 172. Inside the stated ranges.
- The best 0 to 60 time comes from a short list of launch revs. It moves by up to 0.1 s when a car starts to spin its wheels at slightly lower revs (Escort 4.36 to 4.46 s). Launches without wheelspin agree with the old model within 0.007 s.
- The energy check counts the tyres at their standard pressure.

### KL-324 Suspension movement and wheel lean of the MX-5s (ADR-324): OPEN
- Not driven by a person yet, and not felt on a wheel.
- **Mostly estimates.** Published by Mazda: camber and caster at five heights, and anti-dive and anti-lift of the 1.5 litre car. Estimated from other cars, tyres and a few owners' figures: height of the roll centres, toe change, squat under power, droop and the three camber numbers of the tyre. They decide understeer most: 0.20, 0.35 and 0.50 °/g on the Cup in the low, middle and high case, 0.22, 0.72 and 1.20 °/g on the road car. Grip, braking and lap time differ by less than 1.5 %, 0.3 m and 0.1 s between the cases.
- **The Cup car grips 3 % more** (1.039 to 1.069 g on the quick skidpad). Its grip is the road tyre's times a fixed factor, so the refit of the road tyre passes to it, and its standard camber suits the tyre better. No measured figure of the real car stands behind that.
- The older MX-5s and the other model years carry the ND road car's tables (KL-155, KL-156). The suspension of the NA to NC is a different design. All other cars keep upright wheels that move straight up and down.
- A wheel steers about its own centre line. The real one swings about its kingpin, which moves the contact point and lifts the car a little. Mazda writes of a **negative** kingpin offset (RR-352), the data hold +15 mm of scrub radius. Both for 2.6.
- The kingpin axis does not turn with the wheel's travel. The speed at which the driver turns the wheel is not in the speed of the tyre's foot.
- The plane through the four wheels leaves out the squash of the tyres. Rocked for a minute on a road read at one point, a car without dampers loses 1.6 % (Cup) and 1.3 % (road car) of its energy.
- The pull of a leaning tyre fades out below 3 m/s, so that a parked car stays where it is. That is numerical, not physics.
- Let down from a drop, the tyres stay pinched sideways until the car rolls. It then stands up to 0.15 mm off.
- Beyond the ends of the tables (240 and 440 mm) the wheel goes straight on. Only a raised car at full droop gets there.
- Coilovers keep the droop of the standard dampers: no maker prints it.
- Static camber and toe stay as set when the ride height is changed in the garage, as if the car was aligned again.
- The tread's wear still uses the static camber (KL-079).
- **The drawn wheels do not lean.** The game draws travel and steering only (`godot/scripts/SimVehicleAdapter.cs`).
- The road car's springs are two owners' figures between the soft excerpt used before and a stiffer list; nobody measured one (ADR-324 item 8).

### KL-271 Daytona's surroundings (ADR-343): OPEN
- Places and sizes are read from a few pictures. They are not surveyed, and only the final turn has been matched against a video still (kerbs off, black tyre wall); turns 1, 2, 4, 6 and the railway straight have not.
- The kerbs are flat paint: nothing is felt when a kart runs over one (package 2.5).
- Ground colours are read by eye from a few pictures. Trees look near black in pictures taken in the cloud renderer, on other tracks too; not checked on a real graphics card.
