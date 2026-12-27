extends Node3D
## Turnaround of the procedural car (dev tool, needs a window, not headless):
##   Godot --path . res://godot/assets/car/car_preview.tscn -- --out=C:/dir
## Saves 8 views round the car + close-ups into --out, prints the triangle
## count and the mean frame time, then quits.

@onready var car: Mx5Car = $Car
@onready var cam: Camera3D = $Camera


func _ready() -> void:
	var out := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 40)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.35, 0.36, 0.38)
	ground.material_override = gm
	add_child(ground)
	if out != "":
		_run.call_deferred(out)


func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)


func _run(out: String) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	if "--looks" in OS.get_cmdline_user_args():
		await _looks(out)
		get_tree().quit()
		return
	var s := VehicleState.new()
	s.steering_angle = deg_to_rad(15.0)
	s.gear = 3
	s.speed = 32.0
	s.engine_rpm = 6100.0
	car.apply_state(s)
	for k in 8:
		var a := TAU * k / 8.0 + PI * 0.15
		cam.position = Vector3(sin(a) * 7.5, 1.9, cos(a) * 7.5)
		cam.look_at(Vector3(0, 0.55, 0))
		await _shot("%s/turnaround_%d.png" % [out, k])
	cam.fov = 55.0
	cam.position = Vector3(1.6, 0.5, -2.4)
	cam.look_at(Vector3(0.75, 0.3, -1.155))
	await _shot(out + "/closeup_front_wheel.png")
	cam.position = Vector3(1.4, 2.0, 2.2)
	cam.look_at(Vector3(-0.2, 0.6, 0.5))
	await _shot(out + "/closeup_cockpit.png")
	for v in [["side", Vector3(-6.0, 0.9, 0.0), Vector3(0, 0.6, 0), 40.0], ["mirror_left", Vector3(-1.7, 1.25, -1.0), Vector3(-0.85, 0.85, -0.17), 30.0],
			["front", Vector3(-1.2, 0.75, -4.2), Vector3(0, 0.45, -1.6), 40.0], ["rear", Vector3(1.2, 0.95, 4.4), Vector3(0, 0.5, 1.5), 40.0],
			["mirror_right", Vector3(1.5, 1.15, 0.7), Vector3(0.85, 0.85, -0.17), 30.0], ["cockpit_wide", Vector3(0.1, 1.25, 1.0), Vector3(-0.15, 0.6, 0.0), 75.0]]:
		cam.fov = v[3]
		cam.position = v[1]
		cam.look_at(v[2])
		await _shot("%s/%s.png" % [out, v[0]])
	for m in [["driver_eye", 60.0], ["bonnet_eye", 60.0]]:
		cam.fov = m[1]
		cam.near = 0.02
		s.steering_angle = 0.0
		car.apply_state(s)
		cam.transform = Transform3D(Basis(Vector3.RIGHT, -deg_to_rad(4.0)), car.get(m[0]))
		await _shot("%s/view_%s.png" % [out, m[0]])
	cam.near = 0.05
	# Frame time: mean over 300 frames, turnaround view, vsync off.
	cam.fov = 40.0
	cam.position = Vector3(5, 1.9, 5)
	cam.look_at(Vector3(0, 0.55, 0))
	var t0 := Time.get_ticks_usec()
	for k in 300:
		await get_tree().process_frame
	var ms := (Time.get_ticks_usec() - t0) / 300.0 / 1000.0
	var prims := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	print("CAR triangles (built): %d   primitives in frame: %d   mean frame time %.2f ms (%s)" % [
		car.tri_count, prims, ms, RenderingServer.get_video_adapter_name()])
	get_tree().quit()


## `--looks`: a few builds from three sides, to check fitted parts.
func _looks(out: String) -> void:
	var sets := {
		"road_standard": {"road": true, "parts": {"wheels": "oem_17x7"}},
		"road_fast": {"road": true, "paint": "#1f4f8f", "drop_front": -0.04, "drop_rear": -0.035, "parts": {"wheels": "wheels.kogeki_17x9", "roll_bar": "x", "front_splitter": "aerodynamics.verus_splitter", "rear_wing": "aerodynamics.apr_gtc200", "bonnet": "x", "engine": "turbo", "intake_exhaust": "roadstersport"}},
		"road_rf": {"road": true, "paint": "#8a8d91", "drop_front": -0.02, "drop_rear": -0.02, "parts": {"roof": "rf", "wheels": "te37_17x75", "front_splitter": "aerodynamics.maxton_lip", "rear_wing": "aerodynamics.maxton_spoiler"}},
		"cup": {"road": false, "parts": {"wheels": "wheels.kogeki_17x8"}}}
	for n: String in sets:
		var t0 := Time.get_ticks_msec()
		car.set_look(sets[n])
		car.stand()
		print("LOOK %s built in %d ms, %d triangles" % [n, Time.get_ticks_msec() - t0, car.tri_count])
		cam.fov = 32.0
		for v: Array in [["front", Vector3(-4.2, 1.5, -5.4), Vector3(0, 0.5, -0.1)], ["rear", Vector3(4.0, 1.9, 5.4), Vector3(0, 0.55, 0.2)], ["side", Vector3(-7.4, 0.9, 0.0), Vector3(0, 0.55, 0)], ["wheel", Vector3(-2.6, 0.55, -2.1), Vector3(-0.75, 0.32, -1.155)]]:
			cam.position = v[1]
			cam.look_at(v[2])
			await _shot("%s/%s_%s.png" % [out, n, v[0]])
		cam.fov = 60.0
		cam.near = 0.02
		cam.transform = car.transform * Transform3D(Basis(Vector3.RIGHT, -deg_to_rad(4.0)), car.driver_eye)
		await _shot("%s/%s_driver.png" % [out, n])
		cam.near = 0.05
