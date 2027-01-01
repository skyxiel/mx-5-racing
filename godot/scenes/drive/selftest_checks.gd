class_name DriveSelftestChecks
extends DriveSelftestBase
## Self-test: menus and HUD, car model and cameras, reverse, force feedback, commands, pause.


# >>> menus, UI and QoL (godot-developer, 2026-12-19) -------------------------

## Reset to the nearest road, restart, teleports, HUD units, minimap, pause menu, garage rebuild.
func _check_menus_flow() -> void:
	# Reset to the road: off the track on the test pad -> back on the circuit facing the race direction.
	drive.spawner.reset_to_pad()
	await _frames(2)
	drive.run_command(&"reset_car")
	var i := drive.track.nearest_index(drive.current.position)
	var fwd := -Basis(drive.current.orientation).z
	_check(drive.track.is_on_track(drive.current.position, i) and fwd.dot(drive.track.tangents[i]) > 0.95,
		"reset_car: nearest road point, facing the race direction (heading dot %.3f)" % fwd.dot(drive.track.tangents[i]))
	drive.run_command(&"restart_lap")
	var g := drive._index_at_s(drive.track.length - float(drive._circuit.grid_before))
	_check(drive.current.position.distance_to(drive.track.points[g]) < 1.0, "restart_lap (free drive) returns to the start")
	_check(drive.spawner.teleport_targets().size() >= 1, "teleport targets listed (%d)" % drive.spawner.teleport_targets().size())
	# HUD: units and elements.
	var st := VehicleState.new()
	st.speed = 44.704
	Game.settings.data.units = "mph"
	drive.hud.apply_state(st)
	var mph_text := drive.hud.speed_label.text
	Game.settings.data.units = "kmh"
	drive.hud.apply_state(st)
	_check(mph_text.strip_edges() == "100 mph" and drive.hud.speed_label.text.strip_edges() == "161 km/h", "HUD units: 44.704 m/s = '%s' / '%s'" % [mph_text, drive.hud.speed_label.text])
	_check(drive.hud.minimap.visible and drive.hud.minimap._lines.size() >= 1, "minimap built (%d lines)" % drive.hud.minimap._lines.size())
	_check(not drive.hud.debug_box.visible, "debug overlay off by default")
	drive.hud.toggle_debug()
	_check(drive.hud.debug_box.visible, "F12 debug overlay toggles on")
	drive.hud.toggle_debug()
	if drive.use_sim_physics:
		_check(drive.sim.RevLimitRpm > 1000.0 and is_equal_approx(drive.hud.rev_limit_rpm, drive.sim.RevLimitRpm), "shift lights use the car's rev limit from the sim (%.0f rpm)" % drive.sim.RevLimitRpm)
		# Pause menu: stops the sim, FFB faded, resumes.
		var t0 := drive.current.sim_time
		Game.open_pause()
		await _frames(6)
		_check(drive.paused and Game.paused and Game.top_screen() is PauseMenu and drive.current.sim_time == t0 and drive.ffb.Gain == 0.0,
			"pause menu: sim stopped, FFB gain %.2f, menu shown" % drive.ffb.Gain)
		Game.push_screen(TeleportMenu.new())
		await _frames(2)
		_check(Game.top_screen() is TeleportMenu, "teleport menu opens from the pause menu")
		Game.close_pause()
		await _frames(4)
		_check(not drive.paused and Game.top_screen() == null and drive.current.sim_time > t0, "resume: sim runs again")
		# Garage: a modified setup rebuilds the car (new Vehicle); the base car comes back the same.
		if Game.garage_ok:
			var base: Dictionary = Game.garage_selection.duplicate(true)
			var soft: Dictionary = base.duplicate(true)
			soft.options["front_arb"] = "soft"
			var err := Game.set_garage_selection(soft)
			var err2 := drive.garage.apply_garage()
			_check(err == "" and err2 == "" and drive.tt == null, "garage: soft front ARB applied in the drive scene (%s%s)" % [err, err2])
			Input.action_press(&"throttle")
			await _wait(0.5)
			Input.action_release(&"throttle")
			_check(drive.sim.StateFinite() and drive.current.speed > 0.5, "garage: rebuilt car drives (%.2f m/s)" % drive.current.speed)
			_check(String(Game.garage_info.hud_flag).begins_with("MODIFIED") and drive.hud.setup_label.text.contains("MODIFIED"), "HUD shows '%s'" % drive.hud.setup_label.text)
			# A lowered road car: drawn as built, with its wheels still on the simulated ones.
			var err3 := Game.set_garage_selection(Game.garage.Preset("road_fast"))
			var err4 := drive.garage.apply_garage()
			await _wait(0.5)
			var shown: Dictionary = (drive.car_visual as Mx5Car).look
			_check(err3 == "" and err4 == "" and bool(shown.road) and float(shown.drop_front) < 0.0, "car on track is the lowered road car (%s%s)" % [err3, err4])
			_check_wheels_follow_sim()
			await _check_handbrake(base)
			await _check_seven()
			await _check_range()
			Game.set_garage_selection(base)
			drive.garage.apply_garage()
			_check(not bool(Game.garage_info.modified) and drive.hud.setup_label.text == "", "garage: back to Cup-spec, HUD flag cleared")
			drive.spawner.reset_to_grid()


# <<< menus, UI and QoL --------------------------------------------------------


# >>> car model + cameras (godot-developer, 2026-12-18) ----------------------

## Drawn wheel centres = the sim's wheel centres (corner point + travel + radius
## along body z, SimVehicleAdapter.WheelCentres) within 1 cm, on the exact (not
## interpolated) state, while driving and steering.
func _check_wheels_follow_sim() -> void:
	drive.seat.settle(drive.car_visual as Mx5Car, drive.current, 0.0)
	drive.car_visual.apply_state(drive.current)
	var lift := (drive.car_visual as Mx5Car).road_lift
	var sim_c: Array = drive.sim.WheelCentres()
	var worst := 0.0
	for i in VehicleState.WHEEL_COUNT:
		worst = maxf(worst, (drive.car_visual as Mx5Car).wheel_centre_global(i).distance_to(sim_c[i] + Vector3.UP * lift[i]))
	var travel := drive.current.suspension_travel
	_check(worst < 0.01, "wheel meshes follow the sim wheel centres: worst %.2f mm (travel %+.1f/%+.1f/%+.1f/%+.1f mm, steer %.2f deg)" % [
		worst * 1000.0, travel[0] * 1000.0, travel[1] * 1000.0, travel[2] * 1000.0, travel[3] * 1000.0, rad_to_deg(drive.current.steering_angle)])
	_check(absf(lift[0] - TrackBuilder.ROAD_Y) < 0.012, "tyres stand on the drawn road, not in it: raised %.1f mm with it" % (lift[0] * 1000.0))
	var fl := (drive.car_visual as Mx5Car).get_node("WheelFL") as Node3D
	_check(is_equal_approx(fl.rotation.y, drive.current.steering_angle), "front wheel mesh steers with the sim road-wheel angle")


## The Caterham Seven on track: right body, wheels on the simulated ones, wings and links follow, it drives, cameras fit.
func _check_seven() -> void:
	var e1 := Game.set_garage_selection(Game.garage.Preset("seven_stock"))
	var e2 := drive.garage.apply_garage()
	drive.spawner.reset_to_grid()
	var car := drive.car_visual as Mx5Car
	_check(e1 == "" and e2 == "" and car.is_seven(), "Seven: on track (%s%s)" % [e1, e2])
	await _wait(1.0)
	_check(drive.current.speed < 0.3 and drive.sim.StateFinite(), "Seven: stands still at the start (%.2f m/s)" % drive.current.speed)
	Input.action_press(&"throttle")
	await _wait(1.5)
	Input.action_press(&"steer_left", 0.4)
	await _wait(0.3)
	_check(drive.sim.StateFinite() and drive.current.speed > 4.0, "Seven: drives off (%.1f m/s after 1.8 s)" % drive.current.speed)
	_check_wheels_follow_sim()
	var fl := car.get_node("WheelFL") as Node3D
	_check(fl.get_node_or_null("Wing") != null and car.get_node("Seven").visible and not (car.get_node("Seat") as Node3D).visible, "Seven: cycle wings ride on the wheels, the MX-5 body is hidden")
	Input.action_release(&"throttle")
	Input.action_release(&"steer_left")
	_check(drive.effects.Made[2] > 0 and drive.effects.Marks.Laid > 0, "effects: spinning wheels leave smoke (%d) and marks (%d) on tarmac" % [drive.effects.Made[2], drive.effects.Marks.Laid])
	_check(is_equal_approx(car.driver_eye.x, SevenBody.EYE.x) and absf(car.driver_eye.y - SevenBody.EYE.y) < 0.05, "Seven: driver camera sits on the right, at %s" % car.driver_eye)
	_check(car.lamp_points()[0].is_equal_approx(SevenBody.LAMPS[0]), "Seven: beams come from its own lamps")
	# The 420 Cup style build: 13-inch wheels with wider, taller rears, and parts drawn and driven.
	var e3 := Game.set_garage_selection(Game.garage.Preset("seven_cup"))
	var e4 := drive.garage.apply_garage()
	drive.spawner.reset_to_grid()
	await _wait(1.0)
	Input.action_press(&"throttle")
	await _wait(1.5)
	Input.action_release(&"throttle")
	_check(e3 == "" and e4 == "" and drive.sim.StateFinite() and drive.current.speed > 3.0, "Seven: the 420 Cup build drives off (%.1f m/s) %s%s" % [drive.current.speed, e3, e4])
	_check(car.rear_wheel_radius - car.wheel_radius > 0.015 and car.rear_wheel_radius - car.wheel_radius < 0.018, "Seven: wide rear tyres stand %.1f mm taller than the fronts" % ((car.rear_wheel_radius - car.wheel_radius) * 1000.0))
	_check_wheels_follow_sim()
	drive.spawner.reset_to_grid()


## The closed cars of RangeBody: every ready-made build shows its own body on the simulated wheels and drives off.
func _check_range() -> void:
	var seen := {}
	await _wait(0.5)                             # the pedal of the check before comes up first
	for b: Dictionary in Game.garage.Builds():
		var key := Game.car_key_of(b.selection)
		if not bool(b.preset) or key not in Mx5Car.RANGE_KEYS:
			continue
		seen[key] = true
		var err := Game.set_garage_selection(b.selection) + drive.garage.apply_garage()
		drive.spawner.reset_to_grid()
		var car := drive.car_visual as Mx5Car
		var body := car.range_body()
		await _wait(0.8)
		var still := drive.current.speed
		Input.action_press(&"throttle")
		await _wait(1.2)
		Input.action_release(&"throttle")
		var shape := car.body_shape()
		var off := 0.0
		for i in 4:
			off = maxf(off, absf(absf(car.corner_point(i).x) - body.half_track(i < 2)) + absf(absf(car.corner_point(i).z) - body.half_base()))
		_check(err == "" and body.key == key and still < 0.05 and drive.sim.StateFinite() and drive.current.speed > (1.2 if body is KartBody else 2.5) and off < 0.012 and absf(float(shape.half_width) - body.half_width()) < 0.001 and car.driver_fit().has("wheel"),
			"%s: own body, wheels within %.0f mm of the simulated ones, stands still (%.2f m/s) and drives off (%.1f m/s) %s" % [b.name, off * 1000.0, still, drive.current.speed, err])
		await _wait(0.5)                         # the pedal comes up before the next car takes over
	_check(seen.size() == Mx5Car.RANGE_KEYS.size(), "new cars: all %d have a ready-made build" % Mx5Car.RANGE_KEYS.size())
	drive.spawner.reset_to_grid()


## Every camera can be selected, renders, and is attached to the car (also
## after the car moves to the test pad and back).
func _check_cameras() -> void:
	var car := drive.car_visual as Mx5Car
	for spot in 2:
		if spot == 1:
			drive.spawner.reset_to_pad()
		for i in drive.rig.cameras.size():
			drive.rig.select(i)
			await _frames(3)
			var cam := drive.rig.cameras[i]
			var ok := get_viewport().get_camera_3d() == cam
			var detail := ""
			var local := car.global_transform.affine_inverse() * cam.global_position
			if cam is CockpitCamera:
				var cc := cam as CockpitCamera
				var want := car.global_transform * (cc.mount_point() + cc.head_offset)
				var err := cam.global_position.distance_to(want)
				ok = ok and err < 1e-3 and absf(local.x) < 0.9 and local.y > 0.3 and local.y < 1.5 and absf(local.z) < 2.0
				detail = "mount %s, error %.2f mm" % [cc.mount_point(), err * 1000.0]
			elif cam is ChaseCamera:
				var ch := cam as ChaseCamera
				var d := cam.global_position.distance_to(car.global_position)
				ok = ok and local.z > 0.5 * ch.distance and d < 1.5 * Vector2(ch.distance, ch.height).length()
				detail = "%.1f m from the car, %.1f m behind" % [d, local.z]
			elif cam is ReplayCamera:
				ok = ok and (cam as ReplayCamera).mount_index >= 0
				detail = "trackside mount %d" % (cam as ReplayCamera).mount_index
			_check(ok, "camera %s selectable and attached to the car (%s)%s" % [cam.name, detail, " after moving the car" if spot == 1 else ""])
	_check(drive.rig.cameras[0] is CockpitCamera and (drive.rig.cameras[0] as CockpitCamera).is_driver_view and is_equal_approx(drive.rig.cameras[0].fov, CameraRig.DEFAULT_DRIVER_FOV) or CameraRig.fov_from_screen(drive.rig.settings.get("screen", {})) > 0.0,
		"driver camera FOV %.1f deg (calculator or 60 deg default)" % drive.rig.cameras[0].fov)
	_check(is_equal_approx(CameraRig.fov_from_screen({"diagonal_in": 27.0, "aspect_w": 16.0, "aspect_h": 9.0, "distance_cm": 60.0}), rad_to_deg(2.0 * atan(27.0 * 2.54 * 9.0 / sqrt(337.0) / 2.0 / 60.0))),
		"FOV calculator: 27 in 16:9 at 60 cm = %.1f deg vertical" % CameraRig.fov_from_screen({"diagonal_in": 27.0, "aspect_w": 16.0, "aspect_h": 9.0, "distance_cm": 60.0}))
	drive.spawner.reset_to_grid()

# <<< car model + cameras ---------------------------------------------------


## Reverse through the adapter: 1 -> N -> R at a standstill, throttle drives the car backwards, dash and HUD read "R".
func _check_reverse() -> void:
	var s2: Node = drive.SimAdapter.new()
	s2.Setup()
	s2.ResetCar(Vector3.ZERO, 0.0)
	var c := VehicleControls.new()
	var st := VehicleState.new()
	s2.FillState(st)
	var from := st.position
	var ahead := -Basis(st.orientation).z   # car model forward = -Z
	for k in 480:
		s2.StepTick(c, -1 if (k == 60 or k == 180) and st.gear > -1 else 0)
		s2.FillState(st)
	_check(st.gear == -1, "reverse: two down shifts from 1st at a standstill select R (gear %d)" % st.gear)
	c.throttle = 0.4
	for k in 480:
		s2.StepTick(c, 0)
	s2.FillState(st)
	var along := (st.position - from).dot(ahead)
	_check(along < -1.0, "reverse: throttle drives the car backwards (%.1f m)" % along)
	_check(Hud.gear_text(st.gear) == "R", "reverse: HUD shows R")
	s2.free()


## FFB (headless, no device): while turning left at speed the physics torque pulls
## the rim clockwise (T_sw < 0), so the command must push RIGHT (+), with the
## magnitude the settings give; and nothing is sent in the self-test.
func _check_ffb_while_steering_left() -> void:
	# Keyboard steer_left ramps to full lock: at that angle the front tyres slide past the
	# trail-collapse angle, so the physics gives (almost) no torque - the wheel goes light.
	print("INFO  FFB at full left lock (keyboard) at %.1f m/s: T_sw %.3f N m, requested %+.4f (fronts sliding: light wheel expected)" % [
		drive.current.speed, drive.sim.SteeringTorqueNm, drive.ffb.Requested])
	_check(not drive.ffb.DeviceOpen and drive.ffb.Command == 0.0, "self-test never drives the wheel (device closed, command 0)")
	# Controlled check on a second car: ~20 m/s, small left steer, FFB node attached.
	var s2: Node = drive.SimAdapter.new()
	s2.Setup()
	s2.ResetCar(Vector3.ZERO, 0.0)
	s2.Ffb = drive.ffb
	var d: Dictionary = drive.ffb.GetSettings()
	for plain: Array in [["linear", true], ["min_force", 0.0]]:   # the bare law; the tests of sim/ cover the curve
		drive.ffb.SetSetting(plain[0], plain[1])
	var c := VehicleControls.new()
	var st := VehicleState.new()
	for k in 240 * 12:
		c.throttle = 1.0 if st.speed < 20.0 else 0.2
		s2.StepTick(c, 1 if st.engine_rpm > 6500.0 and st.gear < 4 else 0)
		s2.FillState(st)
	c.steering = -0.04   # left (VehicleControls + = right), about 1.3 deg road wheel
	for k in 240:
		c.throttle = 0.4
		s2.StepTick(c, 0)
	s2.FillState(st)
	var t: float = s2.SteeringTorqueNm
	var expect := clampf(-t / float(drive.ffb.ScaleNm) * float(d.strength), -1.0, 1.0)
	_check(drive.ffb.ScaleNm > 20.0 and drive.ffb.ScaleNm < 40.0, "FFB is scaled to the car (%.1f N m fills the wheel)" % drive.ffb.ScaleNm)
	print("INFO  FFB steering left 0.04 at %.1f m/s: T_sw %.3f N m, requested %+.4f (expected %+.4f), sent %+.4f, gain %.2f" % [
		st.speed, t, drive.ffb.Requested, expect, drive.ffb.Command, drive.ffb.Gain])
	_check(t < 0.0, "T-STR-9 (headless): left turn gives restoring rim torque T_sw < 0 (%.3f N m)" % t)
	_check(drive.ffb.Requested > 0.0, "T-STR-9 (headless): FFB command pushes the rim right, back to centre (%+.4f)" % drive.ffb.Requested)
	_check(absf(drive.ffb.Requested - expect) < 1e-3, "FFB magnitude = -T_sw / car scale x strength (%+.4f vs %+.4f)" % [drive.ffb.Requested, expect])
	for key: String in ["linear", "min_force"]:
		drive.ffb.SetSetting(key, d[key])
	s2.Ffb = null
	s2.free()


## Commands through the real controls config with fake devices (no hardware in the self-test).
func _check_commands() -> void:
	var modes := [FpsCounter.mode()]
	for i in 3:
		drive.run_command(&"fps_counter")
		modes.append(FpsCounter.mode())
	_check(modes == ["off", "on", "details", "off"], "frame-rate counter command: %s" % [modes])
	var fc := FpsCounter.new()
	for i in 200:
		fc.add_frame(100.0)
	fc._trim()
	_check(fc._ms.size() == 100, "frame-rate counter keeps the last 10 s: %d frames of 100 ms" % fc._ms.size())
	fc.free()
	var sw := SlowWatch.new()
	var said := []
	for fps: float in [85.0, 85.0, 23.0, 23.0, 23.0, 85.0, 23.0, 23.0]:
		said.append(sw.judge(fps, 200.0 if said.size() < 5 else 400.0))
	_check(said == ["good", "", "", "slow", "", "", "", "slow"], "slow watch: one good moment, then only lasting slowness %s" % [said])
	sw.free()
	var card := SlowWatch.parse_card("3072, 2990, 1708, 1999, 3802, 4004, 71, 99, [N/A], P0, 0x0000000000000004\n")
	_check(card.get("clocks.gr") == 1708.0 and card.get("pstate") == "P0" and not card.has("power.draw") and SlowWatch.memory_full(card) and SlowWatch.parse_card("no devices").is_empty()
		and SlowWatch.card_line(card).contains("memory 2990 of 3072 MB"), "slow watch: reads the graphics card's figures")
	var saved := drive.mapper.config.active_profile
	var fired := func(profile: String, pad_name: String, buttons: Array) -> Array[StringName]:
		drive.mapper.set_profile(profile)
		var raw := RawInputState.new()
		var j := RawInputState.Joypad.new()
		j.id = 0
		j.name = pad_name
		j.buttons.resize(JOY_BUTTON_MAX)
		raw.joypads.append(j)
		drive.mapper.commands_from(raw)   # all released: arm the edge detectors
		for b: int in buttons:
			j.buttons[b] = 1
		return drive.mapper.commands_from(raw)
	var w12: Array[StringName] = fired.call("wheel", "44F B67F", [12])
	_check(w12 == [&"reset_car"], "wheel D-pad down (12) = reset_car %s" % [w12])
	var w14: Array[StringName] = fired.call("wheel", "44F B67F", [14])
	_check(w14 == [&"camera_next"], "wheel D-pad right (14) = camera_next %s" % [w14])
	var w_old: Array[StringName] = fired.call("wheel", "44F B67F", [3, 4, 6])
	_check(w_old.is_empty(), "wheel buttons 3/4/6 no longer fire the pad's camera/reset/test-pad %s" % [w_old])
	var other: Array[StringName] = fired.call("wheel", "Xbox Controller", [12, 14])
	_check(other.is_empty(), "wheel commands ignore other devices %s" % [other])
	var p4: Array[StringName] = fired.call("gamepad", "Xbox Controller", [4])
	_check(p4 == [&"reset_car"], "pad View (4) = reset_car %s" % [p4])
	var p3: Array[StringName] = fired.call("gamepad", "Xbox Controller", [3])
	_check(p3 == [&"camera_next"], "pad Y (3) = camera_next %s" % [p3])
	drive.mapper.set_profile(saved)
	drive.run_command(&"reset_car")
	var cam0 := drive.rig.active_index
	drive.run_command(&"camera_next")
	_check(drive.rig.active_index == (cam0 + 1) % drive.rig.cameras.size(), "camera_next command cycles camera")


## Pad: full stick at speed turns the car more than full lock does, parking still has full lock, and the vibration
## says something when the tyres do. On a flat plane, stepped here.
func _check_pad() -> void:
	var sideways := {}
	for help: float in [0.0, 1.0]:
		var s2: Node = drive.SimAdapter.new()
		s2.Setup()
		s2.ResetCar(Vector3.ZERO, 0.0)
		var c := VehicleControls.new()
		var st := VehicleState.new()
		var p := PadSteering.new()
		s2.FillState(st)
		var ahead := -Basis(st.orientation).z
		var from := st.position
		if help > 0.0:
			_check(s2.PadSteerRange() == Vector2.ONE, "pad: full lock at a standstill")
			_check(p.step(0.0, Vector2(0.2, 0.2), 1.0, 0.5, 1.0) == 0.0, "pad: a centred stick is straight ahead")
		while st.speed < 30.0 and st.sim_time < 30.0:
			c.throttle = 1.0
			s2.StepTick(c, 1 if st.engine_rpm > 6500.0 else 0)
			s2.FillState(st)
		c.throttle = 0.3
		for k in 240:
			s2.StepTick(c, 0)
		s2.PadRumble(1.0 / 60.0)
		var calm := Vector2.ZERO
		for k in 60:
			for n in 4:
				s2.StepTick(c, 0)
			calm = calm.max(s2.PadRumble(1.0 / 60.0))
		s2.FillState(st)
		from = st.position
		var felt := Vector2.ZERO
		for k in 480:
			c.steering = p.step(1.0, s2.PadSteerRange(), help, 0.5, 1.0 / 240.0)
			s2.StepTick(c, 0)
			if k % 4 == 3:
				felt = felt.max(s2.PadRumble(1.0 / 60.0))
		s2.FillState(st)
		sideways[help] = (st.position - from).dot(ahead.cross(Vector3.UP))
		if help > 0.0:
			_check(calm.x < 0.1 and calm.y < 0.1, "pad: no vibration on a straight, smooth road (%.2f, %.2f)" % [calm.x, calm.y])
			_check(felt.y > 0.1, "pad: the front tyres at their limit can be felt (%.2f)" % felt.y)
			var brake := Vector2.ZERO
			c.steering = 0.0
			c.throttle = 0.0
			for k in 240:
				s2.StepTick(c, 0)
			c.brake = 1.0
			for k in 120:
				s2.StepTick(c, 0)
				if k % 4 == 3:
					brake = brake.max(s2.PadRumble(1.0 / 60.0))
			_check(brake.y > 0.3 and brake.x < 0.9, "pad: hard braking can be felt (%.2f, %.2f)" % [brake.x, brake.y])
		s2.free()
	_check(sideways[1.0] > 1.1 * sideways[0.0], "pad: full stick at 30 m/s moves the car %.1f m sideways in 2 s, full lock %.1f m" % [sideways[1.0], sideways[0.0]])


## Pause stops the sim and fades FFB; wheel lock mapping is 1:1 in angle.
func _check_pause_and_lock() -> void:
	var t0 := drive.current.sim_time
	drive.set_paused(true)
	await _frames(10)
	_check(drive.current.sim_time == t0, "pause stops the sim (sim time %.4f s)" % drive.current.sim_time)
	_check(drive.ffb.Gain == 0.0, "FFB gain is zero while paused")
	drive.set_paused(false)
	var s2: Node = drive.SimAdapter.new()
	s2.Setup()
	s2.WheelMapping = true
	s2.WheelRotationDeg = 900.0
	var c := VehicleControls.new()
	c.steering = 1.0
	s2.ResetCar(Vector3.ZERO, 0.0)
	s2.StepTick(c, 0)
	var want: float = -450.0 / float(s2.SteeringWheelLockDeg)
	_check(absf(s2.LastSteerCmd - want) < 1e-9, "wheel at 450 deg right -> steer_cmd %.4f = -450/%.0f (1:1 angle)" % [s2.LastSteerCmd, s2.SteeringWheelLockDeg])
	s2.WheelMapping = false
	s2.StepTick(c, 0)
	_check(s2.LastSteerCmd == -1.0, "keyboard/pad full input = full lock")
	s2.free()


## The handbrake key all the way through: key -> InputMapper -> adapter -> physics -> rear wheels, and the HUD.
func _check_handbrake(base: Dictionary) -> void:
	for fitted: bool in [false, true]:
		var sel: Dictionary = base.duplicate(true)
		if fitted:
			sel["mode"] = "open"
			sel.options["handbrake"] = "brakes.hydraulic_handbrake"
		var err := Game.set_garage_selection(sel) + drive.garage.apply_garage()
		Input.action_press(&"throttle")
		await _wait(2.5)
		Input.action_release(&"throttle")
		var v0 := drive.current.speed
		Input.action_press(&"handbrake")
		await _wait(0.6)   # in gear the lever stops the engine too: about 0.4 s to lock from here
		var a := drive.current.wheel_spin_angle.duplicate()
		await _wait(0.2)
		var b := drive.current.wheel_spin_angle.duplicate()
		var front := absf(b[0] - a[0])
		var rear := maxf(absf(b[2] - a[2]), absf(b[3] - a[3]))
		var hud_text := drive.hud.handbrake_label.text if drive.hud.handbrake_label.visible else ""
		var foot := drive._controls.brake
		Input.action_release(&"handbrake")
		await _wait(0.3)
		var c := drive.current.wheel_spin_angle.duplicate()
		await _wait(0.1)
		var rolls := absf(drive.current.wheel_spin_angle[2] - c[2]) > 0.05
		var ok := err == "" and v0 > 2.0 and front > 0.2 and foot == 0.0 and rolls and not drive.hud.handbrake_label.visible
		if fitted:
			ok = ok and rear < 0.02 and hud_text == "HANDBRAKE 100%"
		else:
			ok = ok and rear > 0.2 and hud_text.begins_with("NO HANDBRAKE")
		_check(ok, "handbrake key, part %s: from %.1f m/s, wheels turn %.2f rad front, %.2f rear; HUD '%s'; rolls again after %s"
			% ["fitted" if fitted else "not fitted", v0, front, rear, hud_text, err])


## Night, noon and passing time, and the headlights that go with them. The plain daytime picture is put back afterwards.
func _check_day() -> void:
	var we := drive.get_node("WorldEnvironment") as WorldEnvironment
	var sun := drive.get_node("Sun") as DirectionalLight3D
	var kept := [we.environment, sun.basis, sun.light_color, sun.light_energy]
	var day := DayCycle.new(drive, "night", "off")
	drive.add_child(day)
	day.start(we, sun)
	var night_fog := we.environment.fog_light_color
	_check(day.dark > 0.99 and sun.light_energy < float(kept[3]) * 0.7, "night: dark %.2f, light %.2f of %.2f" % [day.dark, sun.light_energy, kept[3]])
	var beams := CarLights.new(drive.car_visual as Mx5Car)
	drive.car_visual.add_child(beams)
	beams.update(day.dark, false)
	var auto_on := beams.on
	beams.toggle()
	beams.update(day.dark, false)
	var off := not beams.on
	beams.mode = "auto"
	beams.update(0.0, false)
	_check(auto_on and off and not beams.on, "headlights: on by themselves at night, off with the key, off by day")
	day.hour = 12.5
	day.passing = 1.0
	day.step(0.5)
	_check(is_equal_approx(day.hour, 13.0) and day.dark < 0.01 and we.environment.fog_light_color.v > night_fog.v + 0.3, "time passes: 13:00 is bright again")
	beams.queue_free()
	day.queue_free()
	we.environment = kept[0]
	sun.basis = kept[1]
	sun.light_color = kept[2]
	sun.light_energy = kept[3]
	await _frames(2)


## Weather, tyre temperature and sound (ADR-053): each choice reaches the car, and switching it off gives the old car back.
func _check_conditions() -> void:
	_check(drive.sim.TyreRows().is_empty(), "conditions: off in the self-test, so the other checks run on the plain car")
	drive.spawner.reset_to_pad()
	await _frames(3)
	_check(drive.sim.FieldSurfaceAt(drive.current.position) != 1 and Array(drive.sim.WheelSurfaceNames()).all(func(n: String) -> bool: return n == "asphalt"), "test pad: drives like tarmac %s" % [drive.sim.WheelSurfaceNames()])
	var idle: float = drive.sound.LevelNow()
	Input.action_press(&"throttle")
	await _wait(1.5)
	var pulling: float = drive.sound.LevelNow()
	Input.action_release(&"throttle")
	_check(idle > 0.005 and pulling > idle * 1.5, "sound: made from the car, louder under power (%.3f idle, %.3f pulling)" % [idle, pulling])
	var stop := {}
	for w: String in ["dry", "rain"]:
		var c := Conditions.row(w)
		drive.sim.SetWeather(c.wetness, c.air_c, "warm")
		drive.weather_tyres()
		_check(drive.sim.UseRoad(drive._circuit.csv), "conditions: ground loads for %s" % c.title)
		drive.spawner.reset_to_grid()
		await _frames(3)
		Input.action_press(&"throttle")
		var tries := 0
		while drive.current.speed < 10.0 and tries < 900:
			await _frames(1)
			tries += 1
		_check(drive.current.speed >= 10.0, "conditions: reaches 36 km/h (%.1f m/s, gear %d, at %s)" % [drive.current.speed, drive.current.gear, drive.current.position])
		Input.action_release(&"throttle")
		var from := drive.current.position
		var v0 := drive.current.speed
		Input.action_press(&"brake")
		tries = 0
		while drive.current.speed > 0.5 and tries < 900:
			await _frames(1)
			tries += 1
		Input.action_release(&"brake")
		stop[w] = drive.current.position.distance_to(from) * 100.0 / (v0 * v0)   # scaled to 10 m/s
	_check(stop.rain > stop.dry * 1.4, "conditions: slicks stop in %.1f m dry and %.1f m in the rain from 36 km/h" % [stop.dry, stop.rain])
	var rows: Array = drive.sim.TyreRows()
	_check(drive.sim.TyreName() == "tyres.cup_slick_h", "conditions: the race car's own tyre is used (%s)" % drive.sim.TyreName())
	_check(rows.size() == 4 and float(rows[0][1]) > 20.0, "conditions: tyre readout (%.0f °C, %.1f psi)" % [rows[0][0], rows[0][1]])
	drive.hud.apply_tyres(rows)
	_check(drive.hud.tyre_panel.visible, "conditions: tyre panel shown")
	drive.sim.SetWeather(0.0, 20.0, "off")
	_check(drive.sim.UseRoad(drive._circuit.csv) and drive.sim.TyreRows().is_empty(), "conditions: off again")
	drive.hud.apply_tyres([])
	drive.spawner.reset_to_grid()
	_check(Conditions.course_key("c", "dry") == "c" and Courses.title(Conditions.course_key(Courses.RALLY.id, "rain")) == "Vale rally stage, rain",
		"conditions: wet times are kept apart from dry ones")
