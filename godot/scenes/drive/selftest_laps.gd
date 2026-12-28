class_name DriveSelftestLaps
extends DriveSelftestChecks
## Self-test: autopilot laps of the mini track and the custom circuit.


## Drives the car model (sim or stand-in) round the track with a simple
## look-ahead steering rule (no rendering) to check the track, surface test and
## lap timer together.
func _autopilot_laps() -> void:
	var dt := 1.0 / 240.0 if drive.use_sim_physics else drive.fixed_dt
	var v := StandInVehicle.new()
	var s2: Node = null
	if drive.use_sim_physics:
		s2 = drive.SimAdapter.new()
		s2.Setup()
	var lt := LapTimer.new(drive.track)
	var i0 := drive._index_at_s(drive.track.length - float(drive._circuit.grid_before))
	var yaw0 := atan2(-drive.track.tangents[i0].x, -drive.track.tangents[i0].z)
	var st := VehicleState.new()
	if s2 != null:
		s2.ResetCar(drive.track.points[i0], yaw0)
		s2.FillState(st)
	else:
		v.reset(drive.track.points[i0], yaw0)
		st = v.get_state()
	lt.reset(st.position)
	var c := VehicleControls.new()
	var shift := 0
	var max_speed := 0.0
	for k in int(240.0 / dt):
		var idx := lt.index if lt.index >= 0 else drive.track.nearest_index(st.position)
		var target := drive.track.points[(idx + 12) % drive.track.size()]
		var to := (target - st.position)
		var fwd := -Basis(st.orientation).z
		var err := atan2(fwd.cross(to).y, fwd.dot(to))   # + = target is to the left
		c.steering = clampf(-err * 2.5, -1.0, 1.0)
		var v_target := 14.0
		c.throttle = 1.0 if st.speed < v_target else 0.0
		c.brake = 0.3 if st.speed > v_target + 2.0 else 0.0
		shift = 1 if st.gear < 2 and st.engine_rpm > 6000.0 else 0
		if s2 != null:
			s2.StepTick(c, shift)
			s2.FillState(st)
		else:
			v.on_grass = not drive.track.is_on_track(st.position, idx)
			v.step(dt, c, shift)
			st = v.get_state()
		max_speed = maxf(max_speed, st.speed)
		lt.step(dt, st.position)
		if lt.lap_number >= 3:
			break
	if s2 != null:
		s2.free()
	_check(lt.lap_number >= 3, "autopilot completes 2 timed laps (lap %d, top speed %.1f m/s)" % [lt.lap_number, max_speed])
	_check(lt.last_lap_time > 0.0, "last lap time recorded (%.3f s)" % lt.last_lap_time)
	_check(lt.last_lap_valid, "autopilot lap counted valid (stayed on track, all sectors)")
	var expected := drive.track.length / 14.0
	_check(absf(lt.last_lap_time - expected) / expected < 0.25,
		"lap time plausible for ~14 m/s (%.1f s vs %.1f s)" % [lt.last_lap_time, expected])


## Headless autopilot lap of the custom circuit on the sim (no rendering): the
## sim road comes from the same CSV as the road mesh; the mesh height is
## recomputed from the geometry (TrackGeometry.mesh_height_at) to compare.
## Slow on purpose: speed from the curvature ahead, pure-pursuit steering.
func _autopilot_custom_lap() -> void:
	_autopilot_lap(drive.CIRCUITS.custom, "custom circuit", 18.0)


## One circuit: slow laps by the autopilot at up to v_top [m/s]; barriers: solid, and must not be touched.
func _autopilot_lap(cc: Dictionary, what: String, v_top: float, barriers: RefCounted = null, laps := 2, trial_id := "", trial_file := "") -> void:
	var t := TrackGeometry.load_files(cc.csv, cc.json)
	var s2: Node = drive.SimAdapter.new()
	var ok: bool = s2.Setup() and s2.UseRoad(cc.csv)
	_check(ok and t.is_valid(), "%s: sim road and geometry load from %s" % [what, cc.csv])
	if not ok:
		s2.free()
		return
	s2.Obstacles = barriers
	var n := t.size()
	var ds := t.length / n
	var lt := LapTimer.new(t)
	var trial: TimeTrial = null           # with a course id, the laps are also saved to trial_file
	if trial_id != "":
		trial = TimeTrial.new(lt, trial_id, trial_file)
		trial.always = true
	var i0 := 0
	for i in n:
		if absf(t.s_values[i] - (t.length - float(cc.grid_before))) < absf(t.s_values[i0] - (t.length - float(cc.grid_before))):
			i0 = i
	s2.ResetCar(t.points[i0], atan2(-t.tangents[i0].x, -t.tangents[i0].z))
	var st := VehicleState.new()
	s2.FillState(st)
	lt.reset(st.position)
	if trial != null:
		trial.on_reset()
	# Horizontal curvature per sample.
	var kappa := PackedFloat32Array()
	kappa.resize(n)
	for i in n:
		var a := Vector2(t.tangents[i - 1].x, t.tangents[i - 1].z).normalized()
		var b := Vector2(t.tangents[(i + 1) % n].x, t.tangents[(i + 1) % n].z).normalized()
		kappa[i] = absf(a.angle_to(b)) / (2.0 * ds)
	var c := VehicleControls.new()
	var wheelbase: float = s2.WheelbaseM
	var lock: float = s2.SteerLockRad
	const A_LAT := 5.0      ## [m/s^2] autopilot cornering target (test-value tyres)
	const A_BRAKE := 4.0    ## [m/s^2] planning deceleration
	var idx := i0
	var max_dh := 0.0
	var dh_samples := 0
	var off_road_ticks := 0
	var finite := true
	var max_speed := 0.0
	var ticks := 0
	var dt := 1.0 / 240.0
	while ticks < int(1500.0 / dt):
		idx = t.nearest_index(st.position, idx, 12)
		var v := st.speed
		# Target speed: allowed corner speeds ahead, reachable with A_BRAKE.
		var v_t := v_top
		var look := int((v * v / (2.0 * A_BRAKE) + 20.0) / ds)
		for k in look:
			var j := (idx + k) % n
			var v_c := sqrt(A_LAT / maxf(kappa[j], 1e-4))
			v_t = minf(v_t, sqrt(v_c * v_c + 2.0 * A_BRAKE * k * ds))
		c.throttle = clampf((v_t - v) * 0.5, 0.0, 1.0)
		c.brake = clampf((v - v_t) * 0.25, 0.0, 1.0)
		# Pure pursuit.
		var ld := clampf(0.4 * v + 4.0, 5.0, 14.0)
		var target := t.points[(idx + int(ld / ds)) % n]
		var to := target - st.position
		var fwd := -Basis(st.orientation).z
		var alpha := atan2(fwd.cross(to).y, fwd.dot(to))   # + = target to the left
		var delta := atan(2.0 * wheelbase * sin(alpha) / maxf(Vector2(to.x, to.z).length(), 1.0))
		c.steering = clampf(-delta / lock, -1.0, 1.0)
		var shift := 0
		if st.engine_rpm > 6500.0 and st.gear < 4:
			shift = 1
		elif st.engine_rpm < 2800.0 and st.gear > 1:
			shift = -1
		s2.StepTick(c, shift)
		s2.FillState(st)
		ticks += 1
		if not s2.StateFinite():
			finite = false
			break
		max_speed = maxf(max_speed, st.speed)
		var surf: PackedInt32Array = s2.WheelSurfaces()
		var contacts: PackedVector3Array = s2.WheelContacts()
		var any_off := false
		for w in 4:
			if surf[w] != 0:
				any_off = true
				continue
			var hm := t.mesh_height_at(contacts[w], idx)
			if not is_nan(hm):
				max_dh = maxf(max_dh, absf(contacts[w].y - hm))
				dh_samples += 1
		if any_off:
			off_road_ticks += 1
		lt.step(dt, st.position)
		if trial != null:
			trial.observe(dt)
		if lt.lap_number > laps:
			break
	if barriers != null:
		_check(s2.ObstacleContactTicks == 0, "%s: barriers stand clear of the road (%d ticks of contact)" % [what, s2.ObstacleContactTicks])
	s2.free()
	print("INFO  %s autopilot: %d ticks (%.1f s sim), top speed %.1f m/s, lap %d, last lap %.2f s, wheel-off-road ticks %d" % [
		what, ticks, ticks * dt, max_speed, lt.lap_number, lt.last_lap_time, off_road_ticks])
	_check(finite, "%s: no NaN/Inf in the sim state" % what)
	_check(lt.lap_number > laps and lt.last_lap_time > 0.0, "%s: autopilot completes a full timed lap (%.1f s, %.1f km)" % [what, lt.last_lap_time, t.length / 1000.0])
	_check(lt.last_lap_valid, "%s: lap valid (car stayed on the road, all sectors)" % what)
	_check(dh_samples > 0 and max_dh < 0.1, "%s: max |sim road height - road mesh| at the wheels %.4f m (< 0.1; %d samples)" % [what, max_dh, dh_samples])
