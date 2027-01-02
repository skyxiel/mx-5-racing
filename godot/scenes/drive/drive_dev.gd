class_name DriveDev
extends Node
## Developer options of the drive scene: screenshots, top camera, perf print.

var drive: DriveScene


func _init(scene: DriveScene) -> void:
	drive = scene


## `-- --camera=... --spawn=... --shot=...`: see the list at the top of drive_test.gd.
func apply_args() -> void:
	var spawned := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--camera="):
			# >>> car model + cameras: dev option, never overwrites the saved camera
			drive.rig.persist = false
			drive.rig.select(maxi(drive.rig.index_of(a.trim_prefix("--camera=")), 0))
			# <<< car model + cameras
		elif a.begins_with("--spawn=") and drive.vale != null:
			drive.spawner._spawn_vale(a.trim_prefix("--spawn="))
			spawned = true
		elif a == "--perf":
			_print_perf.call_deferred()
		elif a.begins_with("--shot-still="):
			_still_and_quit.call_deferred(a.trim_prefix("--shot-still="))
		elif a.begins_with("--views="):
			_views.call_deferred(a.trim_prefix("--views="))
		elif a.begins_with("--topcam="):
			_top_camera(a.trim_prefix("--topcam="))
		elif a.begins_with("--spawn-s="):
			var i := drive._index_at_s(fposmod(float(a.trim_prefix("--spawn-s=")), drive.track.length) if drive.track.closed else float(a.trim_prefix("--spawn-s=")))
			drive.spawner._place(drive.track.points[i], drive.track.tangents[i])
			spawned = true
		elif a.begins_with("--tour="):
			_tour.call_deferred(a.trim_prefix("--tour="))
		elif a.begins_with("--race-shots=") and drive.race != null:
			_race_shots.call_deferred(a.trim_prefix("--race-shots="))
		elif a.begins_with("--speed-costs") and drive.vale != null:
			var costs := SpeedCosts.new(drive, a.ends_with("=quick"))
			drive.add_child(costs)
			costs.run.call_deferred()
		elif a == "--budget" or a.begins_with("--budget="):
			var budget := DrawBudget.new(drive, int(a.trim_prefix("--budget=")) if a.contains("=") else 8)
			drive.add_child(budget)
			budget.run.call_deferred()
		elif a == "--race-perf" and drive.race != null:
			_race_perf.call_deferred()
		elif a.begins_with("--drift-shot=") and drive.drift != null:
			_drift_shot.call_deferred(a.trim_prefix("--drift-shot="))
		elif a.begins_with("--foot-shots="):
			_foot_shots.call_deferred(a.trim_prefix("--foot-shots="))
		elif a == "--crash-perf" or a.begins_with("--crash-perf="):
			var costs_ := CrashPerf.new(drive, float(a.trim_prefix("--crash-perf=")) if a.contains("=") else 0.0)
			drive.add_child(costs_)
			costs_.run.call_deferred()
		elif a.begins_with("--crash-shots="):
			_crash_shots.call_deferred(a.trim_prefix("--crash-shots="))
		elif a == "--ffb-panel":
			drive.ffb_panel.toggle.call_deferred()
		elif a.begins_with("--shot="):
			# Known trap (fixed 2026-12-19): from the Vale garage spawn the 4 s gentle-left drive hit the
			# workshop. Without an explicit spawn, --shot now starts on bowl lane 3 (open road ahead).
			if drive.vale != null and not spawned and drive.rally == null:
				drive.spawner._spawn_vale("bowl")
			_screenshot_and_quit.call_deferred(a.trim_prefix("--shot="))


## Dev: `-- --shot=C:/path/file.png` drives gently left for 4 s, saves the window and quits.
## With --drive-for=S[,steer] it instead holds full throttle for S seconds, changing up, and steers left (0..1) from the
## first second on, e.g. to see smoke and dust.
func _screenshot_and_quit(path: String) -> void:
	var hold := PackedFloat64Array()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--drive-for="):
			hold = a.trim_prefix("--drive-for=").split_floats(",")
	Input.action_press(&"throttle")
	if hold.is_empty():
		await get_tree().create_timer(2.5).timeout
		Input.action_press(&"steer_left")
		await get_tree().create_timer(0.15).timeout
		Input.action_release(&"steer_left")
		await get_tree().create_timer(1.5).timeout
	else:
		var t := 0.0
		while t < hold[0]:
			await get_tree().create_timer(0.25).timeout
			t += 0.25
			if hold.size() > 1 and hold[1] > 0.0 and t >= 1.0:
				Input.action_press(&"steer_left", hold[1])
			elif drive.current.engine_rpm > 0.93 * drive.sim.RevLimitRpm and drive.current.speed > 8.0:
				Input.action_press(&"gear_up")
				await get_tree().process_frame
				await get_tree().process_frame
				Input.action_release(&"gear_up")
	# car model + cameras: frame time and primitives for the report
	print("camera %s at car-local %s: %.2f ms/frame (%.0f fps), %d primitives in frame" % [drive.rig.active_camera_name(),
		drive.car_visual.global_transform.affine_inverse() * drive.rig.active_camera().global_position,
		1000.0 / maxf(Engine.get_frames_per_second(), 1.0), Engine.get_frames_per_second(),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	get_viewport().get_texture().get_image().save_png(path)
	print("screenshot saved: " + path)
	get_tree().quit()


## Dev: `-- --foot-shots=FOLDER`: the driver at the wheel, climbing out, on foot in both views, and quits.
func _foot_shots(folder: String) -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	var foot := drive.on_foot
	var save := func(file: String) -> void:
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(folder.path_join(file + ".png"))
	await get_tree().create_timer(1.5).timeout
	drive.rig.persist = false
	for c: String in ["Driver", "Chase"]:
		drive.rig.select(drive.rig.index_of(c))
		await get_tree().create_timer(0.5).timeout
		await save.call("seat_" + c.to_lower())
	foot.press()
	foot.walker.first_person = false
	foot.set_process(false)                      # stepped here
	foot.walker.look_yaw += 0.7
	for k in 5:
		if foot.state == OnFoot.GETTING_OUT and foot.walker.carried:
			foot._show_climb(0.27)
			await save.call("climb_%d" % k)
	foot.set_process(true)
	while foot.state != OnFoot.WALKING:
		await get_tree().process_frame
	await save.call("beside")
	var w := foot.walker
	w.stick = Vector2(0.0, 1.0)
	for v: Array in [["walk", 0.9, false], ["walk_back", -2.4, false], ["first", 0.0, true]]:
		w.first_person = v[2]
		w.look_yaw += v[1]
		await get_tree().create_timer(1.6).timeout
		await save.call(v[0])
	w.stick = Vector2.ZERO
	var to := (drive.car_visual.global_position - w.global_position)
	w.look_yaw = atan2(-to.x, -to.z)
	w.look_pitch = -0.25
	await get_tree().create_timer(0.8).timeout
	await save.call("first_car")
	w.look_pitch = -1.1
	await get_tree().create_timer(0.4).timeout
	await save.call("first_down")
	get_tree().quit()


## Dev: `-- --shot-still=C:/path.png` waits 3 s (car at rest), saves the window and quits.
func _still_and_quit(path: String) -> void:
	await get_tree().create_timer(3.0).timeout
	get_viewport().get_texture().get_image().save_png(path)
	print("screenshot saved: " + path)
	get_tree().quit()


## Dev: `-- --race --race-auto --race-shots=FOLDER,t1,t2,...`: a race with the computer in every car; saves a picture at
## each race time [s] ("end" = the result screen, "pits" = a rival called in, standing in its box, "menu" = the pit menu,
## "red" = a red flag, "yellow" = a rival parked ahead of the camera, "note" = an invalid lap, "starter" and "marshal" = a close look at them) and quits.
func _race_shots(list: String) -> void:
	var a := list.split(",")
	for k in range(1, a.size()):
		var until := INF if a[k] == "end" else 0.0 if a[k] in ["pits", "menu", "red", "yellow", "note", "starter", "marshal"] else float(a[k]) - 0.5
		while drive.race.grid.TimeS < until and not drive.race.grid.Over:   # stepped here, not frame by frame: much quicker
			drive.race.step(1.0 / 240.0)
			drive.weather.step(1.0 / 240.0)
		if a[k] == "pits":
			drive.race.grid.CallIn(1)
			while not drive.race.grid.AtWork(1) and not drive.race.grid.Over:
				drive.race.step(1.0 / 240.0)
				drive.weather.step(1.0 / 240.0)
			var cam := Camera3D.new()
			drive.add_child(cam)
			var at: Vector3 = drive.race.grid.PositionOf(1)
			var to_road := (drive.track.points[drive.track.nearest_index(at, -1)] - at).slide(Vector3.UP).normalized()
			cam.look_at_from_position(at + to_road * 7.0 + to_road.rotated(Vector3.UP, 1.3) * 7.0 + Vector3.UP * 3.0, at + Vector3.UP * 0.6)
			cam.make_current()
		if a[k] in ["starter", "marshal"]:
			drive.race._refresh()
			var arm: Node3D = drive.race._marshals._posts[0 if a[k] == "starter" else 1].arm
			var close := Camera3D.new()
			drive.add_child(close)
			close.look_at_from_position(arm.global_transform * Vector3(1.5, 1.0, 7.0), arm.global_position)
			close.make_current()
		if a[k] == "note":
			drive.hud.show_lap_note(LapSession.invalid_note("LAP", 94.518, "off_track"), 30.0)
		if a[k] == "red":
			drive.race.grid.ThrowRed()
		if a[k] in ["red", "yellow"]:
			for t in 480:
				if a[k] == "yellow":           # the leader breaks down
					drive.race.grid.Hold(int(drive.race.grid.Order()[0]))
				drive.race.step(1.0 / 240.0)
			drive.race._refresh()
		if a[k] == "menu":
			Game.push_screen(PitScreen.new())
		if a[k] == "end":
			drive.race._finish()
		print("race at %s s: road %d %% wet, rivals' best %s" % [a[k], roundi(100.0 * drive.weather.wetness), drive.race.rows.map(func(x: Dictionary) -> String: return "%.1f" % float(x.best)).slice(0, 4)])
		for f in 5:
			var t0 := Time.get_ticks_msec()
			await get_tree().process_frame
			print("race shot %s frame %d: %d ms, %d triangles, %d draws" % [a[k], f, Time.get_ticks_msec() - t0,
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/race_%s_%s.png" % [a[0], drive.circuit, a[k]])
	print("race shots saved")
	get_tree().quit()


## Dev: `-- --circuit=uk_brands_hatch --race --race-perf`: what a race costs. Mean time of each part of a tick and of a
## frame on the main thread, then triangles and draw calls of a frame. Works headless, except for the last line.
func _race_perf() -> void:
	drive.set_physics_process(false)
	drive.set_process(false)
	drive.race.auto = false
	var c := VehicleControls.new()
	c.throttle = 0.5
	while drive.race.grid.TimeS < 6.0:        # off the grid, still close together
		drive.sim.StepTick(c, 0)
		drive.race.step(1.0 / 240.0)
	const N := 1200
	var parts := {"player's car": drive.sim.StepTick.bind(c, 0), "race.step": drive.race.step.bind(1.0 / 240.0)}
	for part: String in parts:
		var f: Callable = parts[part]
		var each := PackedFloat64Array()
		for k in N:
			var t := Time.get_ticks_usec()
			f.call()
			each.append(Time.get_ticks_usec() - t)
		each.sort()
		var sum := 0.0
		for v in each:
			sum += v
		print("RACEPERF tick %s: mean %.3f ms, median %.3f, 99 %% %.3f" % [part, sum / N / 1000.0, each[N / 2] / 1000.0, each[N * 99 / 100] / 1000.0])
	drive.set_physics_process(true)
	for whole: Array in [["whole _physics_process", drive._physics_process, 1.0 / 240.0], ["whole _process", drive._process, 1.0 / 60.0], ["race.draw", drive.race.draw.bind(1.0 / 60.0), 0.5],
			["effects.Step", drive.effects.Step, 1.0 / 60.0]]:
		var t := Time.get_ticks_usec()
		for k in 240:
			(whole[1] as Callable).call(whole[2])
		print("RACEPERF %s: mean %.3f ms" % [whole[0], (Time.get_ticks_usec() - t) / 240000.0])
	drive.set_process(true)
	for k in 4:
		await get_tree().process_frame
	var seen := []
	for what: Viewport.RenderInfo in [Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME]:
		for pass_: Viewport.RenderInfoType in [Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_TYPE_SHADOW]:
			seen.append(get_viewport().get_render_info(pass_, what))
	print("RACEPERF frame: %d triangles seen + %d in shadows, %d + %d draws" % seen)
	get_tree().quit()


## Dev: `-- --circuit=vale --drift --car=drift_starter --drift-shot=FILE`: the self-test's scripted slide, a picture in the middle of it.
func _drift_shot(path: String) -> void:
	drive.set_physics_process(false)
	var driver := DriftSelftest.new(drive)
	driver.slide(28.0, 14.0)
	driver.free()
	for f in 5:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("screenshot saved: " + path)
	get_tree().quit()


## Dev: `-- --tour=FOLDER,s1,s2,...`: puts the car at each distance [m] along the lap ("pit" = its box, "pitmenu" = a whole stop there, "lap" = work out the computer's lap first, "s@o" = o metres to the left), saves a picture of each, quits.
func _tour(list: String) -> void:
	var a := list.split(",")
	for k in range(1, a.size()):
		var spot := a[k].split("@")
		var i := drive._index_at_s(fposmod(float(spot[0]), drive.track.length))
		if a[k] == "pitmenu":
			await _tour_stop(a[0])
			continue
		if a[k] == "lap":                     # the computer's lap in this car, then on to the next place
			drive.laps.computer.press()
			while drive.laps.computer.busy():
				await get_tree().process_frame
			continue
		if a[k] == "pit":
			drive.spawner.to_pit_box()
		else:
			drive.spawner._place(drive.track.points[i] + drive.track.left_normal(i) * (float(spot[1]) if spot.size() > 1 else 0.0), drive.track.tangents[i])
		await get_tree().create_timer(1.0).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [a[0], drive.circuit, a[k]])
	print("tour saved")
	get_tree().quit()


## A pit stop as the player does it: roll in the box, stop, the menu opens, refuel, go.
func _tour_stop(folder: String) -> void:
	drive.spawner.to_pit_box()
	drive.sim.SetFuel(5.0)
	Input.action_press(&"throttle")
	var t := 0.0
	while drive.current.speed < 2.0 and t < 5.0:
		await get_tree().process_frame
		t += 0.02
	Input.action_release(&"throttle")
	Input.action_press(&"brake")
	for w in 40:
		await get_tree().create_timer(0.25).timeout
		if not Game._stack.is_empty():
			break
	print("PITSTOP menu open %s, box %s" % [not Game._stack.is_empty(), drive.pit.in_box()])
	if Game._stack.is_empty():
		return
	await get_tree().create_timer(0.6).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s_pitmenu.png" % [folder, drive.circuit])
	Input.action_release(&"brake")
	(Game._stack[-1] as PitScreen)._first.pressed.emit()
	await get_tree().create_timer(1.0).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s_pitfill.png" % [folder, drive.circuit])
	var held: float = drive.current.speed
	for w in 60:
		await get_tree().create_timer(0.25).timeout
		if drive.pit.service_left <= 0.0:
			break
	Input.action_press(&"throttle")
	await get_tree().create_timer(2.0).timeout
	Input.action_release(&"throttle")
	print("PITSTOP held at %.2f m/s, fuel now %.1f L, away at %.1f m/s, menu closed %s" % [held, drive.sim.FuelL, drive.current.speed, Game._stack.is_empty()])


## Dev: `-- --views=FOLDER;name,s,left,up,s_look,left_look,up_look;...` saves pictures from places beside a circuit and quits.
## s = metres along the lap, left = metres left of the centre line, up = metres above the road's surface there.
func _views(list: String) -> void:
	var parts := list.split(";")
	var cam := Camera3D.new()
	cam.far = 6000.0
	cam.fov = 60.0
	drive.add_child(cam)
	drive.hud.visible = false
	await get_tree().create_timer(1.5).timeout          # the loading screen fades away first
	for k in range(1, parts.size()):
		var v := parts[k].split(",")
		var p: Array[Vector3] = []
		for q: int in [1, 4]:
			p.append(drive.track.at(drive._index_at_s(fposmod(float(v[q]), drive.track.length)), float(v[q + 1])) + Vector3.UP * float(v[q + 2]))
		cam.look_at_from_position(p[0], p[1])
		cam.make_current()
		for f in 4:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(parts[0].path_join(v[0] + ".png"))
	get_tree().quit()


## Dev: `-- --topcam=x,y,height,look_x,look_y[,look_height]` (ISO metres) adds a fixed camera for overview screenshots.
func _top_camera(spec: String) -> void:
	var v := spec.split_floats(",")
	var cam := Camera3D.new()
	cam.far = 4000.0
	drive.add_child(cam)
	var at := TrackGeometry.iso_to_godot(Vector3(v[0], v[1], v[2]))
	var look := TrackGeometry.iso_to_godot(Vector3(v[3], v[4], v[5] if v.size() > 5 else 0.0))
	if drive.sim != null and drive.vale != null:
		look.y = drive.sim.FieldHeightAt(look)
	cam.look_at_from_position(at, look)
	await get_tree().process_frame
	await get_tree().process_frame
	cam.make_current()
	drive.hud.visible = false


## Dev: `-- --perf` prints frame time, our own script time and draw calls after 5 s of rendering.
func _print_perf() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)   # dev measurement only; settings untouched
	Engine.max_fps = 0
	await get_tree().create_timer(5.0).timeout
	var prims := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	var draws := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	# Our own per-frame work, timed directly (the engine's process monitor also contains the render sync wait).
	var t0 := Time.get_ticks_usec()
	for k in 20:
		drive._process(1.0 / 60.0)
	var ours := (Time.get_ticks_usec() - t0) / 20.0 / 1000.0
	var t1 := Time.get_ticks_usec()
	var frames := 0
	while Time.get_ticks_usec() - t1 < 2000000:
		await get_tree().process_frame
		frames += 1
	var mean := (Time.get_ticks_usec() - t1) / 1000.0 / frames
	print("PERF fps %.0f, frame %.2f ms (mean over 2 s %.2f ms), process monitor %.2f ms, physics monitor %.2f ms, drive-scene _process %.2f ms, primitives in frame %d, draw calls %d, vsync %s%s" % [
		Engine.get_frames_per_second(), 1000.0 / maxf(Engine.get_frames_per_second(), 1.0), mean,
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		ours, prims, draws, DisplayServer.window_get_vsync_mode(),
		(", world triangles %d (terrain near LOD %d), roads %d" % [drive.vale.TriangleCount, drive.vale.TerrainTriangleCount, drive.vale.RoadCount]) if drive.vale != null else ""])
	get_tree().quit()


## Dev: `-- --circuit=mini --crash-shots=DIR`: the car hits a wall, a tree and the road with its roof; a picture after each.
func _crash_shots(dir: String) -> void:
	var cam := Camera3D.new()
	cam.fov = 45.0
	drive.add_child(cam)
	await get_tree().create_timer(1.5).timeout
	var was: RefCounted = drive.sim.Obstacles
	var at := drive.current.position
	var yaw := Basis(drive.current.orientation).get_euler().y
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	for shot: Array in [["wall", 15.0, 0.0], ["tree", 17.0, 0.5], ["side", 11.0, 0.0], ["roof", 0.0, 0.0]]:
		var field := drive.ObstacleFieldScript.new()
		if shot[0] == "wall":
			field.AddBox(at + fwd * 8.0, yaw + PI / 2.0, 6.0, 0.5)
		elif shot[0] == "roof":
			pass
		else:
			field.AddTree(at + fwd * 8.0 + fwd.cross(Vector3.UP) * shot[2], 1.0)
		drive.sim.Obstacles = field
		drive.spawner._move(at, yaw)
		drive.pit.placed(true)
		drive.sim.ResetRolling(at, yaw + (PI / 2.0 if shot[0] == "side" else 0.0), shot[1] if shot[0] != "side" else 0.0)
		if shot[0] == "side":
			drive.sim.Push(fwd * shot[1])
		if shot[0] == "roof":
			drive.sim.Throw(3.2, 4.5)
		for name_: String in ["a", "b"] if shot[0] == "roof" else ["a"]:
			RenderingServer.render_loop_enabled = false     # nobody sees the frames in between
			for k in 220 if name_ == "a" else 600:
				await get_tree().physics_frame
			RenderingServer.render_loop_enabled = true
			var c: Transform3D = (drive.car_visual as Mx5Car).global_transform
			var eye := c.origin + Basis(Vector3.UP, yaw) * Vector3(-3.6, 1.7, -4.2)
			cam.look_at_from_position(eye, c.origin + Vector3.UP * 0.45)
			cam.make_current()
			for k in 3:
				await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/crash_%s_%s.png" % [dir, shot[0], name_])
	var d: RefCounted = drive.crash.cars[0].near
	print("CRASH bits lying on the road %d, lift %.3f m" % [drive.crash.bits.Alive, drive.crash.bits.Lift])
	print("CRASH points %d, beside the game %.1f ms, handed over in %.2f ms" % [d.Moved, d.WorkMs, d.HandOverMs])
	drive.sim.Obstacles = was
	get_tree().quit()
