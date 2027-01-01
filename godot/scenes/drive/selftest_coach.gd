class_name CoachSelftest
extends DriveSelftestBase
## Self-test part "coach": the driving line on circuits, a stage and Vale, the tips, the review and practising a corner.
## With `--coach-shots=FOLDER` (needs a window) it saves pictures as well.

const FILE := "user://corner_bests_selftest.json"


func run() -> PackedStringArray:
	var was := Game.settings.data.duplicate(true)
	var c := drive.coach
	drive.set_physics_process(false)          # stepped here
	SaveStore.remove(FILE)
	c.bests_path = FILE
	c.in_test = true
	c.begin()
	_check(c.line != null, "coach: there is a driving line here")
	if c.line == null:
		return _failures
	c.line.Finish()
	c._new_corners()
	_check(c.active() and c.corners.size() >= 2, "coach: finds the corners (%s)" % ", ".join(c.corners.map(func(x: Dictionary) -> String: return x.name)))
	var names := c.corners.map(func(x: Dictionary) -> String: return x.name)
	_check(names.all(func(n: String) -> bool: return names.count(n) == 1), "coach: every corner has a name of its own")
	_line_checks(c)
	_settings_checks(c)
	_lap_checks(c)
	if c.can_practise():
		await _practice_checks(c)
	await _screens(c)
	Game.settings.data = was
	SaveStore.remove(FILE)
	return _failures


## Lays the line down in front of the car at places all round and looks at where it is.
func _line_checks(c: CoachSession) -> void:
	var t := drive.track
	var worst := 0.0
	var off := 0
	var us := 0
	var n := 0
	for i in range(0, t.size(), maxi(t.size() / 60, 1)):
		if not t.closed and t.s_values[i] > t.finish_s - 60.0:
			continue
		c.line.Moved()
		c.line.Draw(t.points[i], 30.0, 1.0)
		var t0 := Time.get_ticks_usec()
		c.line.Draw(t.points[i], 30.0, 1.0)
		us += Time.get_ticks_usec() - t0
		n += 1
		for k in [0, 8, 20]:
			var p: Vector3 = c.line.RowAt(k)
			var j := t.nearest_index(p, i, 60)
			if not t.is_on_track(p, j):
				off += 1
			var road := p.y - (t.at(j, t.lateral_offset(p, j)).y + (TrackBuilder.ROAD_Y if drive.vale == null else 0.0))
			if drive.vale != null:
				road = p.y - (float(drive.sim.GroundHeightAt(p)) + float(drive.vale.DrawnLift(p)))
			worst = maxf(worst, absf(road - 0.03))
	_check(off == 0, "coach: the line stays on the road (%d of %d places off it)" % [off, 3 * n])
	_check(worst < 0.15, "coach: and lies on the drawn road (at most %.0f mm from where it should)" % (worst * 1000.0))
	print("coach: laying the line costs %.0f us per picture" % (float(us) / n))
	var k0: Dictionary = c.corners[0]
	var i0 := drive._index_at_s(fposmod(float(k0["from"]) - 60.0, t.length) if t.closed else maxf(float(k0["from"]) - 60.0, t.s_values[0]))
	c.line.Moved()
	c.line.Draw(t.points[i0], float(k0.speed) * 0.5, 1.0)
	var slow: Vector2 = c.line.RedAhead()
	c.line.Draw(t.points[i0], float(k0.speed) * 1.8, 1.0)
	var fast: Vector2 = c.line.RedAhead()
	_check(fast.y >= 0.0 and (slow.y < 0.0 or fast.y < slow.y), "coach: red begins %.0f m ahead at speed, %.0f m when slow (-1 = none)" % [fast.y, slow.y])


func _settings_checks(c: CoachSession) -> void:
	Game.settings.set_value("gameplay", "driving_line", "full")
	c.settings_changed()
	_check(c.line.Mode == 1, "coach: whole line")
	c.cycle_line()
	_check(c.line.Mode == 2, "coach: the key changes it to braking only")
	c.cycle_line()
	c.line.Draw(drive.track.points[0], 20.0, 0.1)
	_check(c.line.Mode == 0 and not c.line.visible, "coach: then off")
	c.cycle_line()


## Two laps (or runs) at a steady pace, the second a little quicker.
func _lap_checks(c: CoachSession) -> void:
	c.last = {}
	_go(c, 0.90)
	var first := c.last.duplicate(true)
	_check(first.size() >= c.corners.size() - 1, "coach: a lap judges its corners (%d of %d)" % [first.size(), c.corners.size()])
	_check(first.values().all(func(r: Dictionary) -> bool: return CoachSession.tip(r).length() > 5), "coach: each with a tip")
	_go(c, 0.95)
	var quicker := c.last.keys().filter(func(k: int) -> bool: return first.has(k) and c.last[k].record)
	_check(quicker.size() >= first.size() - 1, "coach: a quicker lap is the best at its corners (%d)" % quicker.size())
	if drive.track.closed:
		_check(c.ideal_lap() > 0.0 and c.ideal_lap() < 1.35 * float(c.line.PlanLapS), "coach: the best corners make a lap of %.1f s, the plan %.1f s" % [c.ideal_lap(), c.line.PlanLapS])
	_check(c.worst().size() > 0 and c.lap_lines(1000.0).size() == 1, "coach: and the end of a lap names the corner to work on (%s)" % [c.lap_lines(1000.0)])
	c._save()
	var saved := SaveStore.read(FILE)
	_check(saved.size() == 1 and (saved.values()[0] as Dictionary).size() == c.bests.size(), "coach: the best corners are saved")
	var bad := {"corner": 0, "time": 1.0, "lost": 0.5, "fault": "Wide", "amount": 2.0, "slowest": 10.0, "plan_slowest": 12.0, "wide": 2.0}
	c._corner_done(bad)
	_check(not bad.record, "coach: leaving the road sets no best")
	for f: String in ["Wide", "BrakedLate", "BrakedEarly", "SlowMiddle", "MissedInside", "LateThrottle", "Coasted", "None"]:
		_check(CoachSession.tip({"fault": f, "amount": 12.0, "lost": 0.3}).ends_with("."), "coach: words for %s" % f)


## Along the racing line with a share of the plan's speed at every corner.
func _go(c: CoachSession, share: float) -> void:
	var t := drive.track
	var laps := 2 * t.size() if t.closed else t.size()
	var speeds := {}
	for k in c.corners.size():
		var d: Dictionary = c.line.Speeds(k)
		var i0 := drive._index_at_s(fposmod(float(c.corners[k]["from"]), t.length) if t.closed else float(c.corners[k]["from"]))
		for q in (d.plan as PackedFloat32Array).size():
			speeds[posmod(i0 + q, t.size())] = d.plan[q]
	c.line.Moved()
	var lane: PackedFloat32Array = RaceSession.RaceGridScript.LineOffsets(drive._circuit.csv) if t.closed and drive.vale == null else PackedFloat32Array()
	drive._controls.throttle = 1.0
	drive._controls.brake = 0.0
	for q in laps:
		var i := q % t.size()
		var v := share * float(speeds.get(i, 30.0))
		drive.current.position = t.at(i, lane[i] if lane.size() == t.size() else 0.0)
		drive.current.speed = v
		for tick in 4:
			c.step(t.length / t.size() / v / 4.0)


func _practice_checks(c: CoachSession) -> void:
	c.practise(1)
	var k: Dictionary = c.corners[1]
	var s: float = drive.track.s_values[drive.track.nearest_index(drive.current.position)]
	var before := fposmod(float(k["from"]) - s, drive.track.length)
	_check(c.practising == 1 and before > 30.0 and before < 350.0 and drive.current.speed > 8.0, "coach: practice rolls up to %s, %.0f m before it at %.0f m/s" % [k.name, before, drive.current.speed])
	c._corner_done(c.last[1].duplicate())
	_check(c.tries.size() == 1, "coach: a try is counted")
	drive.run_command(&"restart_lap")
	_check(c.practising == 1 and c.tries.size() == 1, "coach: the restart button goes back to the corner")
	c.stop_practice()
	_check(c.practising < 0 and drive.current.speed < 1.0, "coach: stopping goes back to the start")
	await get_tree().process_frame


func _screens(c: CoachSession) -> void:
	var to := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--coach-shots="):
			to = a.trim_prefix("--coach-shots=")
	if to != "":
		DirAccess.make_dir_recursive_absolute(to)
		await _wait(3.0)
		await _road_pictures(c, to)
	for s: Array in [["review", ReviewScreen.new()], ["tips", DrivingTips.new()]]:
		Game.push_screen(s[1])
		await get_tree().process_frame
		_check(s[1].get_child_count() > 0 and get_viewport().gui_get_focus_owner() != null, "coach: the %s page builds and can be used with a controller" % s[0])
		if to != "":
			await _wait(1.0)
			await _save("%s/%s.png" % [to, s[0]])
		Game.pop_screen()


## The car on its way to a few corners, as the player sees it.
func _road_pictures(c: CoachSession, to: String) -> void:
	drive.rig.persist = false
	for shot: Array in [["chase", "Chase", 1, 1.2, "lights", "full"], ["driver", "Driver", 1, 1.2, "lights", "full"], ["brakes-only", "Chase", 1, 1.6, "lights", "brakes"], ["blue", "Chase", 2, 1.2, "blue", "full"], ["corner", "Chase", 1, -1.0, "lights", "full"]]:
		Game.settings.set_value("gameplay", "driving_line", shot[5])
		Game.settings.set_value("gameplay", "line_colours", shot[4])
		c.settings_changed()
		drive.rig.select(drive.rig.index_of(shot[1]))
		drive.set_physics_process(true)
		drive.paused = true
		c.practise(shot[2])
		var k: Dictionary = c.corners[shot[2]]
		var at := drive._index_at_s(fposmod(float(k["from"]) - 30.0 * float(shot[3]), drive.track.length))
		drive.spawner._move(drive.track.at(at, 0.0), atan2(-drive.track.tangents[at].x, -drive.track.tangents[at].z))
		drive.current.speed = float(c.line.Speeds(int(shot[2])).plan[0])
		c.line.Record(drive.current.position, 0.0, 30.0, 1.0, 0.0)
		if c.last.has(int(shot[2])):
			c.panel.show_tip(String(k.name), CoachSession.tip({"fault": "BrakedEarly", "amount": 18.0, "lost": 0.24}), 0.24, false)
		drive.hud.message_label.text = ""
		for f in 40:
			for q in 4:
				c.line.Record(drive.current.position, 0.0, 30.0, 1.0, 0.0)
			await get_tree().process_frame
		await _save("%s/line-%s.png" % [to, shot[0]])
	drive.paused = false
	drive.set_physics_process(false)
	c.practising = -1


func _save(file: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(file)
