class_name DriveSelftestRally
extends DriveSelftestLaps
## Self-test: the rally stage (ADR-051): course file, timer rules, dressing and a full autopilot run.


## The rally part by itself: builds the map and its trees first.
func _selftest_rally_alone() -> void:
	var w: Node3D = drive.ValeWorldScript.new()
	drive.add_child(w)
	var s2: Node = drive.SimAdapter.new()
	if not (w.Build(drive.CIRCUITS.vale.world) and s2.Setup() and s2.UseHeightfield(w.GroundJson)):
		_check(false, "rally: the Vale map loads %s" % w.LoadError)
		return
	var sc := ValeScenery.new()
	drive.add_child(sc)
	sc.build(ValeRoads.load_world(w.WorldData()), s2, w.WorldData(), w.Obstacles, w)
	_selftest_rally(s2, w)
	s2.free()


## s2: sim on the Vale drive surface; w: the built ValeWorld with its trees.
func _selftest_rally(s2: Node, w: Node3D) -> void:
	var t := TrackGeometry.load_files(Courses.RALLY.csv, Courses.RALLY.json)
	_check(t.is_valid() and not t.closed and t.finish_s > 2000.0 and t.length > t.finish_s + 40.0, "rally: stage loads, %.0f m timed plus room to stop" % t.finish_s)
	var off := 0
	for i in t.size():
		if s2.FieldSurfaceAt(t.points[i]) != 4:
			off += 1
	_check(off * 2 < 60, "rally: the stage line stays on the existing dirt trails (%d m of %d m beside them, at rounded joins)" % [off * 2, int(t.length)])
	_rally_timer_rules(t)
	var dress := RallyDressing.new()
	drive.add_child(dress)
	var solid := drive.ObstacleFieldScript.new()
	dress.build(t, s2, solid)
	var in_way := 0
	for n in dress.get_children():
		var p := (n as Node3D).position
		var i := t.nearest_index(p)
		var gap := Vector2(p.x - t.points[i].x, p.z - t.points[i].z).length()
		if gap > 0.5 and gap < t.half_width_left[i] + 1.0:   # the arches stand over the line
			in_way += 1
	_check(dress.placed_boards >= 15 and in_way == 0, "rally: %d corner boards, nothing standing on the stage (%d)" % [dress.placed_boards, in_way])
	_check(solid.Count >= dress.placed_boards + 4, "rally: arch legs and board posts stop the car (%d shapes)" % solid.Count)
	dress.queue_free()
	_rally_run(s2, w.Obstacles, t)
	for id: String in ["rally_car", "rally_car_turbo"]:
		var err := String(Game.garage.ApplyTo(s2, Game.garage.Preset(id)))
		_check(err == "", "rally car: %s goes on the car %s" % [id, err])
		_rally_run(s2, w.Obstacles, t, id)
	for k in range(1, Courses.STAGES.size()):
		_other_stage(s2, w, Courses.STAGES[k])
	# The bowl and time-trial checks that follow in a full run are for the standard car.
	_check(String(Game.garage.ApplyTo(s2, Game.garage.DefaultSelection("cup_2026", "cup"))) == "", "rally: the standard car is back for the next checks")


## A further stage: on its own surface, clear of its signs, and a rally car gets round it.
func _other_stage(s2: Node, w: Node3D, course: Dictionary) -> void:
	var t := TrackGeometry.load_files(course.csv, course.json)
	var tarmac := String(t.meta.surface) == "asphalt"
	var off := 0
	for i in t.size():
		if (s2.FieldSurfaceAt(t.points[i]) == 4) == tarmac:
			off += 1
	_check(t.is_valid() and off * 2 < 60, "rally: %s loads, %.0f m, %d m beside its road" % [course.title, t.finish_s, off * 2])
	var id := "rally_tarmac" if tarmac else "rally_road"
	var err := String(Game.garage.ApplyTo(s2, Game.garage.Preset(id)))
	_check(err == "", "rally car: %s goes on the car %s" % [id, err])
	_rally_run(s2, w.Obstacles, t, "%s, %s" % [id, course.title], course)


func _at(t: TrackGeometry, s: float, side := 0.0) -> Vector3:
	var i := 0
	while i < t.size() - 1 and t.s_values[i] < s:
		i += 1
	return t.points[i] + t.left_normal(i) * side


## Moves a point along the stage from s0 to s1 at 20 m/s, `side` metres to the left.
func _slide(lt: StageTimer, t: TrackGeometry, s0: float, s1: float, side := 0.0) -> void:
	var s := s0
	while s < s1:
		lt.step(0.05, _at(t, s, side))
		s += 1.0


func _rally_timer_rules(t: TrackGeometry) -> void:
	var lt := StageTimer.new(t)
	lt.reset(_at(t, -2.0))
	for _k in 40:
		lt.step(0.05, _at(t, -2.0))
	_check(lt.lap_time == 0.0 and not lt.running(), "rally timer: the clock waits for GO")
	lt.go()
	_slide(lt, t, 0.0, 100.0)
	_slide(lt, t, 100.0, 140.0, 5.0)     # wide, both sides of the edge
	_check(lt.lap_valid and absf(lt.s - 140.0) < 6.0, "rally timer: running wide does not spoil the run (s %.0f m)" % lt.s)
	var before := lt.lap_time
	lt.recover()
	_check(is_equal_approx(lt.lap_time, before + StageTimer.RECOVERY_S) and lt.lap_valid, "rally timer: a recovery adds 10 s and the run still counts")
	_slide(lt, t, 140.0, t.finish_s + 4.0)
	_check(lt.state == StageTimer.State.FINISHED and lt.last_lap_valid and lt.last_lap_time > 100.0, "rally timer: finish line stops the clock (%.1f s, valid)" % lt.last_lap_time)
	var done := lt.last_lap_time
	_slide(lt, t, t.finish_s + 4.0, t.finish_s + 40.0)
	_check(lt.last_lap_time == done and lt.lap_time == done, "rally timer: the time stands after the finish")
	# A cut: leave the stage and join it 600 m further on.
	lt.reset(_at(t, -2.0))
	lt.go()
	_slide(lt, t, 0.0, 300.0)
	for _k in 60:
		lt.step(0.05, _at(t, 300.0, 60.0))
	_slide(lt, t, 900.0, t.finish_s + 4.0)
	_check(lt.state == StageTimer.State.FINISHED and not lt.last_lap_valid and lt.invalid_reason == "cut", "rally timer: a cut run finishes but does not count (%s)" % lt.invalid_reason)


## A full run on the sim with what stands beside the road (field) in place, with the same session code as the game: times, splits, reference run.
## grip: how hard the driver corners [m/s2].
func _rally_run(s2: Node, field: RefCounted, t: TrackGeometry, car := "race car", course: Dictionary = Courses.RALLY, grip := 3.2) -> void:
	const LOG := "user://rally_selftest.json"
	SaveStore.remove(LOG)
	var lt := StageTimer.new(t)
	var trial := TimeTrial.new(lt, course.id, LOG)
	var keep := [drive.tt, drive.timer, drive.track, drive.current, drive.course]
	drive.tt = trial
	drive.timer = lt
	drive.track = t
	drive.course = course
	drive.laps._load_reference()
	s2.Obstacles = field
	var st := VehicleState.new()
	s2.ResetCar(_at(t, -2.0), atan2(-t.tangents[3].x, -t.tangents[3].z))
	s2.FillState(st)
	lt.reset(st.position)
	trial.arm()
	lt.go()
	var ds := t.length / t.size()
	var kappa := PackedFloat32Array()
	for i in t.size():
		var a := t.tangents[maxi(i - 2, 0)]
		var b := t.tangents[mini(i + 2, t.size() - 1)]
		kappa.append(absf(Vector2(a.x, a.z).angle_to(Vector2(b.x, b.z))) / (4.0 * ds))
	var c := VehicleControls.new()
	var top := 0.0
	var wide := 0.0
	var stuck := 0.0
	var ticks := 0
	while lt.running() and ticks < 240 * 700 and s2.StateFinite():
		var v := st.speed
		var v_t := 17.0
		for k in int((v * v / (1.5625 * grip) + 16.0) / ds):
			var j := mini(lt.index + k, t.size() - 1)
			v_t = minf(v_t, sqrt(grip / maxf(kappa[j], 1e-4) + 1.5625 * grip * k * ds))
		v_t = maxf(v_t, 3.5)
		c.throttle = clampf((v_t - v) * 0.4, 0.0, 0.8 if st.gear < 2 else 0.55) * (1.0 - 0.4 * absf(c.steering))
		c.brake = clampf((v - v_t) * 0.2, 0.0, 0.6)
		var to := t.points[mini(lt.index + int(clampf(0.45 * v + 3.5, 5.0, 12.0) / ds), t.size() - 1)] - st.position
		var fwd := -Basis(st.orientation).z
		var alpha := atan2(fwd.cross(to).y, fwd.dot(to))
		c.steering = clampf(-atan(2.0 * float(s2.WheelbaseM) * sin(alpha) / maxf(Vector2(to.x, to.z).length(), 1.0)) / float(s2.SteerLockRad), -1.0, 1.0)
		s2.StepTick(c, 1 if st.engine_rpm > 6500.0 and st.gear < 4 else (-1 if st.engine_rpm < 2300.0 and st.gear > 1 else 0))
		st = VehicleState.new()
		s2.FillState(st)
		drive.current = st
		lt.step(1.0 / 240.0, st.position)
		trial.observe(1.0 / 240.0)
		drive.laps._record_trace()
		top = maxf(top, st.speed)
		wide = maxf(wide, lt._off_by(st.position, lt.index))
		stuck = stuck + 1.0 / 240.0 if st.speed < 0.3 else 0.0
		if stuck > 6.0:
			break
		ticks += 1
	print("INFO  rally autopilot, " + car + ": s %.0f of %.0f m, %.1f s, top %.1f m/s, up to %.1f m past the edge" % [lt.s, t.finish_s, ticks / 240.0, top, wide])
	_check(lt.state == StageTimer.State.FINISHED and lt.last_lap_valid, "rally: autopilot finishes the stage in the %s, run counts (%.1f s, average %.0f km/h)" % [car, lt.last_lap_time, 3.6 * t.finish_s / maxf(lt.last_lap_time, 1.0)])
	_check(s2.ObstacleContactTicks == 0, "rally: no tree or hedge touched on the way (%d contact ticks)" % s2.ObstacleContactTicks)
	var runs: Array = TimeTrial.laps(course.id, LOG)
	var sum := 0.0
	if runs.size() == 1:
		for x: float in runs[0].sector_times_s:
			sum += x
	_check(runs.size() == 1 and (runs[0].sector_times_s as Array).size() == 3 and absf(sum - float(runs[0].lap_time_s)) < 0.01, "rally: one run saved, its 3 splits sum to the time")
	var ref: Dictionary = drive.laps._ref
	_check((ref.get("ghost", []) as Array).size() > 100 and absf(float(ref.get("lap_time", 0.0)) - lt.last_lap_time) < 0.01, "ghost: the best run is kept as the reference (%d positions)" % (ref.get("ghost", []) as Array).size())
	s2.Obstacles = null
	drive.tt = keep[0]
	drive.timer = keep[1]
	drive.track = keep[2]
	drive.current = keep[3]
	drive.course = keep[4]
	drive.laps._ref = {}
	SaveStore.remove(LOG)
