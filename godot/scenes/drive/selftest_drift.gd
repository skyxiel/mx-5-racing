class_name DriftSelftest
extends DriveSelftestRace
## Self-test part "drift": a scripted driver slides the turbo drift car round Vale's pad through the real mode, for points.

const SCORES := "user://drift_selftest.json"


func _selftest_drift() -> void:
	var d := drive.drift
	_check(d != null and Game.mode == "drift", "drift: the mode starts on the round pad")
	if d == null:
		return
	drive.set_physics_process(false)          # stepped here
	SaveStore.remove(SCORES)
	d.scores_path = SCORES
	drive.garage._apply_garage_at_load()
	d.start()
	d.left = 25.0
	_check(is_equal_approx(d._limit, DriftSession.PAD_S) and not d.started, "drift: the clock waits for the first drift")
	var far := slide(28.0, 60.0)
	_check(d.over, "drift: the run ends when the time is up")
	_check(d.judge.LongestS > 8.0 and d.judge.Banked > 3000.0, "drift: held for %.1f s, %d points, widest %d deg" % [d.judge.LongestS, d.judge.Banked, d.judge.BestAngleDeg])
	_check(far < 66.0, "drift: and it stays on the pad (%.0f m from the middle)" % far)
	var runs := DriftScores.best(DriftScores.key("vale_pad", "dry", "cup"), SCORES)
	_check(d.rank == 1 and runs.size() == 1 and int(runs[0].points) == roundi(d.judge.Banked), "drift: the run is saved as the best")
	_check(DriftScores.add(DriftScores.key("vale_pad", "dry", "cup"), {"points": 1}, SCORES) == 2, "drift: a weaker run comes second")
	SaveStore.remove(SCORES)
	d.start()
	_check(not d.over and d.judge.Banked == 0.0, "drift: a new run starts from nothing")
	d.left = 25.0
	slide(28.0, 60.0, true)
	_check(d.judge.LongestS > 8.0, "drift: a pad has enough opposite lock to hold a drift (%.1f s)" % d.judge.LongestS)
	SaveStore.remove(SCORES)
	d.start()
	var scr := DriftSetup.new()
	drive.add_child(scr)
	_check(scr.find_children("*", "Button", true, false).size() >= 5, "drift: the menu builds")
	scr.queue_free()
	for id: String in ["drift_standard", "drift_starter"]:
		_check(Game.garage.Check(Game.garage.Preset(id)).is_empty(), "drift: the car %s can be built" % id)


## Gets up to speed, flicks the car left and holds `deg` until the run is over. Returns the furthest it got from the pad's middle.
## pad: the steering is held to what a pad's full stick can give.
func slide(deg: float, seconds: float, pad := false) -> float:
	var d := drive.drift
	var c := VehicleControls.new()
	var dt := 1.0 / 240.0
	var lock: float = drive.sim.SteerLockRad
	var t0 := -1.0
	var was := 0.0
	var rate := 0.0
	var yaw_was := 0.0
	var far := 0.0
	for k in int(seconds / dt):
		var st := drive.current
		var b := Basis(st.orientation)
		var fw := (-b.z).dot(st.velocity)
		var side := (-b.x).dot(st.velocity)          # to the left
		var yaw := (wrapf(b.get_euler().y - yaw_was, -PI, PI)) / dt
		yaw_was = b.get_euler().y
		var beta := atan2(side, maxf(fw, 0.1))
		var t := k * dt
		var shift := 0
		c.clutch = 0.0
		c.handbrake = 0.0
		if t0 < 0.0:
			c.throttle = 1.0
			c.steering = 0.0
			if st.gear < 2 and st.speed > 11.0:
				shift = 1
			if st.speed > 14.0 and st.gear == 2:
				t0 = t
		elif t - t0 < 0.6:
			c.steering = -deg_to_rad(14.0) / lock
			c.throttle = 1.0
			c.clutch = 1.0 if t - t0 > 0.25 and t - t0 < 0.45 else 0.0
			c.handbrake = 1.0 if t - t0 > 0.2 and t - t0 < 0.45 else 0.0
		else:
			var r := Vector2(st.position.x - d._centre.x, st.position.z - d._centre.z).length()
			var err := beta + deg_to_rad(clampf(deg + 0.6 * (r - 34.0), 18.0, 42.0))   # too far out: more angle, slower and tighter
			rate += ((beta - was) / dt - rate) * 0.05
			var front := atan2(side + yaw * 1.1, maxf(fw, 1.0))
			c.steering = -clampf((front + clampf(0.06 + 0.55 * err + 0.22 * rate, -0.16, 0.16)) / lock, -1.0, 1.0)
			c.throttle = clampf(0.75 + 0.8 * err + (0.4 if st.engine_rpm < 4200.0 else 0.0) - 0.12 * maxf(st.speed - 15.0, 0.0), 0.25, 1.0)
		if pad:
			var room: Vector2 = drive.sim.PadSteerRange()
			c.steering = clampf(c.steering, -room.x, room.y)
		was = beta
		drive.sim.StepTick(c, shift)
		drive.previous = drive.current
		drive.current = VehicleState.new()
		drive.sim.FillState(drive.current)
		if k % 4 == 0 and drive.effects != null:
			drive.effects.Step(4.0 * dt)       # smoke and marks as in a drawn drive
		drive.tape.Record(c.brake)
		d.step(dt)
		far = maxf(far, Vector2(drive.current.position.x - d._centre.x, drive.current.position.z - d._centre.z).length())
		if d.over:
			break
	return far
