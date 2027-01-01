class_name CinemaSelftest
extends DriveSelftestBase
## The map intro (part `cinema`): its shots, that it holds the drive, and that any button ends it without driving the car.


func run() -> PackedStringArray:
	var shots := MapIntro.shots_for(drive)
	var ok := shots.size() >= 2
	for shot in shots:
		for p: Vector3 in shot.at:
			ok = ok and p.is_finite() and (shot.has("follow") or p.y > MapIntro.ground(drive, p) + 0.3)
	_check(ok, "map intro: %d shots, all above the ground, %.1f s" % [shots.size(), Cutscene.length_of(shots)])
	var bad := PackedStringArray()
	for id: String in UkCircuits.ids() + UkStages.ids():
		var c := UkStages.circuit(id) if UkStages.has(id) else UkCircuits.circuit(id)
		var t := TrackGeometry.load_files(c.csv, c.json)
		var s := MapIntro.best_corner(t)
		if not t.is_valid() or s < 60.0 or s > t.length - 60.0:
			bad.append(id)
	_check(bad.is_empty(), "map intro: every British map has a corner to show %s" % ", ".join(bad))
	bad.clear()
	var placed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DataPath.at(MapIntro.PLACED)))
	_check(placed is Dictionary, "map intro: the hand-placed shots can be read")
	for id: String in (placed as Dictionary):
		if id == "_note":
			continue
		if not FileAccess.file_exists(DataPath.at("res://track/geometry/%s.csv" % id)):
			bad.append(id)
		for row: Dictionary in placed[id]:
			for p: Array in row.at + row.look:
				if p.size() != 3 or float(row.seconds) <= 0.0:
					bad.append(id)
	_check(bad.is_empty(), "map intro: every hand-placed shot is for a map and complete %s" % ", ".join(bad))

	var view := drive.rig.active_camera()
	MapIntro.play(drive)
	var time := drive.current.sim_time
	var gear := drive.current.gear
	_press(JOY_BUTTON_RIGHT_SHOULDER)
	await _wait(0.1)
	_check(drive.intro != null, "map intro: the press that started the map does not skip it")
	await _wait(0.5)
	_check(drive.current.sim_time == time and not drive.hud.visible and get_viewport().get_camera_3d() == drive.intro.scene.camera, "map intro: car held, displays hidden, own camera")
	for b: JoyButton in [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_START, JOY_BUTTON_DPAD_UP]:
		_check(Cutscene.skips(_button(b)), "cutscene: pad button %d skips" % b)
	_press(JOY_BUTTON_START)
	await _frames(3)
	_check(drive.intro == null and drive.hud.visible and get_viewport().get_camera_3d() == view, "map intro: skipped, camera and displays back")
	_check(not drive.paused and drive.current.gear == gear, "map intro: the skipping press does nothing else")
	await _wait(0.2)
	_check(drive.current.sim_time > time, "map intro: the car is free afterwards")

	MapIntro.play(drive)                     # to its own end, at the longest step the player takes
	var left := 400
	while drive.intro != null and left > 0:
		drive.intro.scene._process(Cutscene.LONGEST_FRAME)
		left -= 1
	await _frames(2)
	_check(left > 0 and drive.intro == null and drive.hud.visible and get_viewport().get_camera_3d() == view, "map intro: plays to its end")
	MapIntro.play(drive)
	Game.open_pause()
	_check(drive.intro == null and drive.paused, "map intro: losing the window's focus ends it in the pause menu")
	Game.close_pause()
	return _failures


static func _button(b: JoyButton) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = b
	e.pressed = true
	return e


func _press(b: JoyButton) -> void:
	Input.parse_input_event(_button(b))
	Input.flush_buffered_events()
	var up := _button(b)
	up.pressed = false
	Input.parse_input_event(up)
