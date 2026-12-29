class_name FootSelftest
extends RefCounted
## Self-test part "foot": the driver at the wheel, getting out, walking and getting back in, on the small track.

var _failures := PackedStringArray()
var drive: DriveScene


func _check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		_failures.append(what)


func run(scene: DriveScene) -> PackedStringArray:
	drive = scene
	_limbs()
	_hands()
	_walls()
	_saved_buttons()
	await _out_and_in()
	return _failures


func _frames(n: int) -> void:
	for k in n:
		await drive.get_tree().process_frame


func _limbs() -> void:
	var worst := 0.0
	for k in 40:
		var to := Vector3(0.1, -0.05 * (k % 9), -0.05 * (k % 12) - 0.1)
		var j := DriverFigure.joint(Vector3.ZERO, to, 0.30, 0.265, Vector3(0.3, -1, 0.1))
		worst = maxf(worst, maxf(absf((j[0] as Vector3).length() - 0.30), absf((j[0] as Vector3).distance_to(j[1]) - 0.265)))
	_check(worst < 1e-3, "foot: arms and legs keep their length however they bend (%.4f m off)" % worst)
	var feet := 0.0
	for k in 60:
		var p := DriverPose.gait(Vector3(0, 0, -1.6 if k < 30 else -4.8), k / 30.0)
		feet = minf(feet, minf(p.foot[0].origin.y, p.foot[1].origin.y) - DriverMesh.ANKLE_Y)
	_check(feet > -0.001, "foot: no foot goes through the ground while walking or running")


## In every car the hands stay on the rim through a lock-to-lock turn, one at a time letting go.
func _hands() -> void:
	for l: Dictionary in [{"road": true, "parts": {}}, {"road": false, "parts": {}}, {"car": "seven", "road": false, "parts": {}}]:
		var car: Mx5Car = drive.CarScene.instantiate()
		drive.add_child(car)
		car.set_look(l)
		var shape := car.body_shape()
		car.seat_driver(true)
		_check(car.body_shape() == shape, "foot: the driver does not change the size of the car (%s)" % Mx5Car.car_key(l))
		var worst := 0.0
		var both_off := 0
		var short := 0.0
		var r: float = car.driver_fit().rim_r
		for k in 480:
			var angle := sin(k / 480.0 * TAU) * 7.0
			var p := car.pose_driver(angle, 2, 1.0 / 60.0)
			var seated := car._seated
			var column := (car.driver_fit().wheel as Node3D).get_parent() as Node3D
			var off := 0
			for s in 2:
				if seated._moving[s] < 1.0 or (s == seated.lever_side() and seated._away > 0.0):
					off += 1
					continue
				var palm := column.global_transform.affine_inverse() * car.global_transform * p.hand[s] * Vector3(0, -0.080, 0)
				worst = maxf(worst, absf(Vector2(palm.x, palm.y).length() - r))
				short = maxf(short, p.hand[s].origin.distance_to(p.chest * Vector3(0.185 * (s * 2 - 1), 0, 0)) - 0.11 - 0.565)
			both_off += 1 if off == 2 else 0
		_check(worst < 0.05 and both_off < 25, "foot: hands on the rim from lock to lock, %s (%.3f m, both off in %d of 480 frames)" % [Mx5Car.car_key(l), worst, both_off])
		_check(short < 0.01, "foot: the arms reach the wheel, %s (%.3f m)" % [Mx5Car.car_key(l), short])
		car.pose_driver(0.0, 3, 0.01)
		var moved := 0.0
		for k in 30:
			var p := car.pose_driver(0.0, 3, 1.0 / 60.0)
			if not bool(car.driver_fit().paddles):
				moved = maxf(moved, 1.0 - clampf(p.hand[car._seated.lever_side()].origin.distance_to(car.driver_fit().lever) / 0.13, 0.0, 1.0))
		_check(bool(car.driver_fit().paddles) or moved > 0.0, "foot: a hand goes to the gear lever, %s" % Mx5Car.car_key(l))
		var t0 := Time.get_ticks_usec()
		for k in 200:
			car.pose_driver(sin(k * 0.05) * 3.0, 3, 1.0 / 60.0)
		var us := (Time.get_ticks_usec() - t0) / 200.0
		_check(us < 2000.0, "foot: posing the driver takes %.0f microseconds a frame, %s" % [us, Mx5Car.car_key(l)])
		car.free()


func _walls() -> void:
	var f: RefCounted = drive.ObstacleFieldScript.new()
	f.AddBox(Vector3(10, 0, 0), 0.0, 3.0, 0.1)
	f.AddCircle(Vector3(0, 0, 10), 0.5)
	var a: Vector3 = f.PushOut(Vector3(10.15, 1, 1), 0.3)
	var b: Vector3 = f.PushOut(Vector3(0.2, 0, 10), 0.3)
	_check(absf(a.x - 10.4) < 0.001 and is_equal_approx(a.z, 1.0) and is_equal_approx(a.y, 1.0) and absf(b.distance_to(Vector3(0, 0, 10)) - 0.8) < 0.001, "foot: walls and trunks push the walker out %s %s" % [a, b])
	var w := Walker.new()
	drive.add_child(w)
	w.field = f
	w.place(Vector3(9, 0, 0), -PI * 0.5)
	for k in 240:
		w.step(1.0 / 60.0, Vector2(0, 1), true)
	_check(w.position.x < 9.61 and w.velocity.length() < 1.0, "foot: nobody runs through a wall (x %.2f)" % w.position.x)
	w.ground = func(p: Vector3) -> float: return maxf(0.0, (-p.z - 5.0) * 3.0)
	w.field = null
	w.place(Vector3.ZERO, 0.0)
	for k in 240:
		w.step(1.0 / 60.0, Vector2(0, 1), true)
	_check(w.position.y < 1.0, "foot: a cliff cannot be climbed (%.2f m up)" % w.position.y)
	w.free()


## A saved controls file from before this button gets it, unless the button is taken.
func _saved_buttons() -> void:
	var s := ControlsStore.open("user://none_selftest.json")
	s.profile("gamepad").commands.erase("get_out")
	s.add_missing()
	var added := int(s.command_binding("gamepad", "get_out").get("index", -1))
	s.profile("gamepad").commands.erase("get_out")
	s.set_command_binding("gamepad", "headlights", {"type": "joy_button", "device": -1, "index": 7})
	s.add_missing()
	_check(added == 7 and s.command_binding("gamepad", "get_out").is_empty(), "foot: older saved controls get the new button if it is free")


func _out_and_in() -> void:
	var foot := drive.on_foot
	var car := drive.car_visual as Mx5Car
	drive.reset_to_grid()
	await _frames(5)
	_check(car.driver_seated(), "foot: the driver sits in the car")
	drive.run_command(&"get_out")
	for k in 400:
		await _frames(1)
		if foot.state == OnFoot.WALKING:
			break
	var parked := drive.current.position
	_check(foot.state == OnFoot.WALKING and not car.driver_seated() and foot.walker.camera.current and not drive.hud.visible, "foot: out of the car")
	_check(foot.near_car() and foot.gap() > 0.2, "foot: standing beside it (%.2f m)" % foot.gap())
	Input.action_press(&"throttle")
	var from := foot.walker.global_position
	var most := 0.0
	for k in 200:
		await _frames(1)
		most = maxf(most, foot.walker.velocity.length())
		if foot.walker.global_position.distance_to(from) > 4.0:
			break
	Input.action_release(&"throttle")
	_check(foot.walker.global_position.distance_to(from) > 0.5 and most <= Walker.RUN, "foot: the throttle key walks (%.1f m)" % foot.walker.global_position.distance_to(from))
	_check(drive.current.position.distance_to(parked) < 0.1, "foot: the car stays parked")
	foot.command(&"camera_next")
	_check(foot.walker.first_person and foot.walker.figure.from_inside, "foot: first person")
	foot.command(&"camera_next")
	_check(not foot.walker.first_person, "foot: and back to third person")
	foot.walker.place(car.global_transform * Vector3(-1.4, 0, 0.4), 0.0)
	foot.press()
	for k in 400:
		await _frames(1)
		if not foot.active:
			break
	_check(not foot.active and car.driver_seated() and drive.rig.active_camera().current and drive.hud.visible, "foot: back in the car")
	drive.run_command(&"get_out")
	await _frames(3)
	drive.reset_to_grid()
	await _frames(2)
	_check(not foot.active and car.driver_seated(), "foot: moving the car takes the driver along")
	drive.current.speed = 12.0
	foot.press()
	_check(not foot.active, "foot: nobody gets out of a moving car")
