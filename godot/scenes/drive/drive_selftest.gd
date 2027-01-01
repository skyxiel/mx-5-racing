class_name DriveSelftest
extends WeatherSelftest
## Self-test runner (`-- --selftest`): the scripted checks, in order; exit 0 / 1.
## `--part=drive|vale|rally|race|drift|docks|replay|ghosts|coach|debug|cinema|builder|foot|uk|street|stages|touge|event:<id>` runs one part, so that they can run side by side; without it, all but the British circuits
## (uk, or uk1, uk2 and uk3 for a third each) and the British stages (stages, stages1 ..), which have their own steps in the checks.


func _run_selftest() -> void:
	match part():
		"vale":
			_selftest_vale(false)
		"rally":
			_selftest_rally_alone()
		"race":
			_selftest_race()
		"drift":
			_selftest_drift()
			_selftest_weather()
		"docks":
			_selftest_docks()
		"replay":
			var rep := ReplaySelftest.new(drive)
			drive.add_child(rep)
			_failures.append_array(await rep.run())
		"ghosts":
			var gh := GhostSelftest.new(drive)
			drive.add_child(gh)
			_failures.append_array(await gh.run())
		"coach":
			var co := CoachSelftest.new(drive)
			drive.add_child(co)
			_failures.append_array(await co.run())
		"foot":
			_failures.append_array(await FootSelftest.new().run(drive))
		"debug":
			var d := DebugSelftest.new(drive)
			drive.add_child(d)
			_failures.append_array(await d.run())
		"cinema":
			var c := CinemaSelftest.new(drive)
			drive.add_child(c)
			_failures.append_array(await c.run())
		var p when String(p).begins_with("event:"):
			_failures.append_array(EventsSelftest.new().run(drive))
		"uk", "uk1", "uk2", "uk3":
			_selftest_circuits()
		var p when String(p).begins_with("street"):
			_selftest_street()
		"stages", "stages1", "stages2", "stages3":
			_selftest_stages()
		"builder":
			BuilderSelftest.run(self)
		"touge":
			_failures.append_array(TougeSelftest.new(drive).run())
		"drive":
			await _drive_part()
		_:
			await _drive_part()
			_failures.append_array(await FootSelftest.new().run(drive))
			_selftest_vale(true)
	_failures.append_array(Game.flow_failures)   # menus/flow checks run before this scene (Game.run_flow_selftest)
	print("SELFTEST %s (%d failures)" % ["PASSED" if _failures.is_empty() else "FAILED", _failures.size()])
	get_tree().quit(0 if _failures.is_empty() else 1)


## Menus, input, cameras and laps on the small track and the custom circuit.
func _drive_part() -> void:
	_check(drive.track.is_valid() and drive.track.size() > 100, "track loaded (%d samples, %.1f m)" % [drive.track.size(), drive.track.length])
	_check(drive.track_builder.get_child_count() >= 5, "road mesh and markings built")
	_check(drive._on_asphalt(drive.current.position), "grid spawn is on the road")
	_check(drive.rig.cameras.size() == 6, "6 cameras (Driver, Bonnet, Chase, FarChase, Replay, Drone)")   # car model + cameras
	if drive.use_sim_physics:
		var ax: String = drive.SimAdapter.AxisSelfCheck()
		_check(ax == "", "T-AX-1..3 axis conversion checks %s" % ax)
		_check(Engine.physics_ticks_per_second == drive.sim.TickRateHz, "physics tick %d Hz = sim tick" % Engine.physics_ticks_per_second)

	# Through the real input path: keyboard actions -> InputMapper -> stand-in.
	var x0 := drive.current.position
	Input.action_press(&"throttle")
	await _wait(1.5)
	_check(drive.current.speed > 2.0, "throttle action accelerates the car (%.1f m/s)" % drive.current.speed)
	_check(drive.current.position.distance_to(x0) > 1.0, "car moved forward")
	var g0 := drive.current.gear
	Input.action_press(&"gear_up")
	await _frames(3)
	Input.action_release(&"gear_up")
	await _frames(3)
	await _wait(0.15)   # sim: shift takes 0.06 s (DB) before the new gear engages
	_check(drive.current.gear == g0 + 1, "gear_up press shifts once (%d -> %d)" % [g0, drive.current.gear])
	var yaw0 := drive.current.orientation.get_euler().y
	Input.action_press(&"steer_left")
	await _wait(0.5)
	if drive.use_sim_physics:
		_check_ffb_while_steering_left()
	Input.action_release(&"steer_left")
	_check(drive.current.orientation.get_euler().y > yaw0, "steer_left turns the car left")
	if drive.use_sim_physics:
		_check_wheels_follow_sim()   # car model + cameras
	Input.action_release(&"throttle")
	Input.action_press(&"brake")
	await _wait(2.5)
	Input.action_release(&"brake")
	_check(drive.current.speed < 0.5, "brake stops the car (%.2f m/s)" % drive.current.speed)
	_check(drive.hud.input_box.get_parent().visible, "HUD input panel shown")

	# Reset buttons through _unhandled_input.
	var ev := InputEventKey.new()
	ev.physical_keycode = drive.PAD_KEY
	ev.pressed = true
	Input.parse_input_event(ev)
	await _frames(3)
	_check(drive.pad.contains(drive.current.position), "T teleports to the test pad")
	_check_commands()
	if drive.use_sim_physics:
		_check_pad()
	await _frames(3)
	_check(drive.track.is_on_track(drive.current.position, drive.track.nearest_index(drive.current.position)), "reset_car command puts the car back on the road")
	await _check_menus_flow()
	if drive.use_sim_physics:
		await _check_pause_and_lock()
	await _check_cameras()   # car model + cameras
	if drive.use_sim_physics:
		await _check_conditions()
		await _check_day()

	_autopilot_laps()
	if drive.use_sim_physics:
		_autopilot_custom_lap()
		_check_reverse()
	_check_speed_stats()


## Speed-test maths on known frame times (no rendering needed).
func _check_speed_stats() -> void:
	var ms := PackedFloat64Array()
	ms.resize(99)
	ms.fill(10.0)
	ms.append(100.0)
	var a := SpeedStats.summarise(ms)   # 100 frames, 1090 ms; slowest 1 % = the 100 ms frame
	_check(a.frames == 100 and is_equal_approx(a.avg_ms, 10.9) and is_equal_approx(a.avg_fps, 100000.0 / 1090.0)
		and is_equal_approx(a.low1_fps, 10.0) and is_equal_approx(a.p99_ms, 10.0),
		"speed test stats: 99 x 10 ms + 1 x 100 ms = %.2f fps average, %.1f fps 1 %% low, %.1f ms 99th percentile" % [a.avg_fps, a.low1_fps, a.p99_ms])
	ms.resize(198)
	ms.fill(10.0)
	ms.append_array(PackedFloat64Array([40.0, 40.0]))
	var b := SpeedStats.summarise(ms)
	_check(is_equal_approx(b.low1_fps, 25.0) and SpeedStats.mean_given(PackedFloat64Array([0.0, 0.0])) == null
		and SpeedStats.show(null) == "not available", "speed test stats: slowest 2 of 200 frames = %.1f fps; no driver value = not available" % b.low1_fps)
