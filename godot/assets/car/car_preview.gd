extends Node3D
## Turnaround of the procedural car (dev tool, needs a window, not headless):
##   Godot --path . res://godot/assets/car/car_preview.tscn -- --out=C:/dir
## Saves 8 views round the car + close-ups into --out, prints the triangle
## count and the mean frame time, then quits.
## --row=a,b,c puts several cars of RangeBody side by side in two pictures instead (2016, 2019, 2024: the ND road car of that year).

const SEAT := Vector3(-0.36, 0, 0)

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
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--row="):
			await _row(out, a.trim_prefix("--row=").split(","))
			get_tree().quit()
			return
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
	# Frame time: mean over 100 frames, turnaround view, vsync off.
	cam.fov = 40.0
	cam.position = Vector3(5, 1.9, 5)
	cam.look_at(Vector3(0, 0.55, 0))
	var t0 := Time.get_ticks_usec()
	for k in 100:
		await get_tree().process_frame
	var ms := (Time.get_ticks_usec() - t0) / 100.0 / 1000.0
	var prims := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	for d: float in [10.0, 25.0, 60.0]:
		cam.position = Vector3(d, 1.9, d) * 0.7
		cam.look_at(Vector3(0, 0.55, 0))
		for k in 3:
			await RenderingServer.frame_post_draw
		print("  %d m away: %d primitives in the frame" % [d, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	var t1 := Time.get_ticks_msec()
	var second := (load("res://godot/assets/car/mx5_car.tscn") as PackedScene).instantiate()
	add_child(second)
	print("  a second car takes %d ms" % (Time.get_ticks_msec() - t1))
	print("CAR triangles (built): %d   primitives in frame: %d   mean frame time %.2f ms (%s)" % [
		car.tri_count, prims, ms, RenderingServer.get_video_adapter_name()])
	get_tree().quit()


func _row(out: String, keys: PackedStringArray) -> void:
	car.visible = false
	for i in keys.size():
		var c: Mx5Car = (load("res://godot/assets/car/mx5_car.tscn") as PackedScene).instantiate()
		add_child(c)
		c.set_look({"car": keys[i], "road": true, "parts": {}} if not keys[i].begins_with("20") else {"car": "mx5", "road": true, "year": int(keys[i]), "parts": {"wheels": "oem_17x7"}})
		c.set_lamps("--lamps" in OS.get_cmdline_user_args())
		c.stand()
		c.position = Vector3((i - (keys.size() - 1) * 0.5) * 2.5, 0, 0.35 * absf(i - (keys.size() - 1) * 0.5))
		c.rotation.y = 0.42
	cam.fov = 28.0
	for v: Array in [["row_front", Vector3(0.0, 2.3, -11.5)], ["row_rear", Vector3(0.0, 2.6, 11.5)]]:
		cam.position = (v[1] as Vector3) * maxf(1.0, keys.size() / 3.0)
		cam.look_at(Vector3(0, 0.45, 0))
		await _shot("%s/%s.png" % [out, v[0]])


## `--looks`: a few builds from three sides, to check fitted parts.
func _looks(out: String) -> void:
	var rally := {"springs": "suspension.rally_long_travel", "wheels": "wheels.rally_15x7", "roof": "chassis.rally_hardtop", "sump_guard": "x", "light_pod": "x", "mud_flaps": "x", "brake_front": "brakes.brembo_cup_front"}
	var sets := {
		"seven": {"car": "seven", "road": false, "parts": {"wheels": "wheels.seven_orcus_15", "roof": "chassis.seven_windscreen"}},
		"seven_track": {"car": "seven", "road": false, "paint": "#e07a10", "livery": "plain", "parts": {"wheels": "wheels.seven_orcus_15", "roof": "chassis.seven_aero_screen", "roll_bar": "chassis.seven_roll_cage"}},
		"seven_cup": {"car": "seven", "road": false, "paint": "#c02018", "livery": "plain", "parts": {"wheels": "wheels.seven_apollo_13", "tyre": "tyres.seven_slick", "tyre_rear": "tyres.seven_rear_slick_215", "roof": "chassis.seven_aero_screen", "roll_bar": "chassis.seven_race_cage", "rear_wing": "x", "exhaust_tip": "intake_exhaust.seven_track_exhaust", "nosecone": "chassis.seven_mesh_nose", "harness": "x", "steering_wheel": "x", "light_pod": "x", "wishbones": "x"}},
		"seven_620": {"car": "seven", "road": false, "parts": {"wheels": "wheels.seven_apollo_13", "tyre_rear": "tyres.seven_rear_zzr_215", "roof": "chassis.seven_aero_screen", "roll_bar": "chassis.seven_track_bar", "exhaust_tip": "intake_exhaust.seven_rear_exit", "nosecone": "chassis.seven_carbon_nose", "wings": "x"}},
		"seven_classic": {"car": "seven", "road": false, "parts": {"wheels": "wheels.seven_classic_14", "roof": "chassis.seven_windscreen", "driver_seat": "x", "brake_front": "brakes.seven_solid_front"}},
		"rally": {"road": false, "drop_front": 0.0658, "drop_rear": 0.0658, "parts": rally},
		"road_standard": {"road": true, "parts": {"wheels": "oem_17x7"}},
		"road_fast": {"road": true, "paint": "#1f4f8f", "drop_front": -0.04, "drop_rear": -0.035, "parts": {"wheels": "wheels.kogeki_17x9", "roll_bar": "x", "front_splitter": "aerodynamics.verus_splitter", "rear_wing": "aerodynamics.apr_gtc200", "bonnet": "x", "engine": "turbo", "intake_exhaust": "roadstersport"}},
		"road_rf": {"road": true, "paint": "#8a8d91", "drop_front": -0.02, "drop_rear": -0.02, "parts": {"roof": "rf", "wheels": "te37_17x75", "front_splitter": "aerodynamics.maxton_lip", "rear_wing": "aerodynamics.maxton_spoiler"}},
		"cup_white": {"road": false, "paint": "#e4e6ea", "parts": {"wheels": "rays_17x75_cup"}},
		"cup": {"road": false, "paint": "#1f4fa3", "parts": {"wheels": "wheels.kogeki_17x8"}},
		"cup_standard": {"road": false, "parts": {"wheels": "rays_17x75_cup", "brake_front": "brakes.brembo_cup_front"}}}
	for key: String in Mx5Car.RANGE_KEYS:
		sets[key] = {"car": key, "road": true, "parts": {}}
	sets.merge({"mini_club": {"car": "mini", "road": true, "livery": "race", "parts": {"roof": "x", "side_skirts": "x"}},
		"gti_street": {"car": "gti", "road": true, "paint": "#e8e8e6", "parts": {"front_splitter": "x", "wheels": "wheels.mesh"}},
		"escort_gravel": {"car": "escort", "road": true, "livery": "rally", "parts": {"light_pod": "x", "mud_flaps": "x", "tyre": "tyres.gravel_rally"}},
		"evo_gravel": {"car": "evo", "road": true, "livery": "rally", "paint": "#e6e8ea", "parts": {"roof": "x", "light_pod": "x", "mud_flaps": "x", "tyre": "tyres.gravel_rally"}},
		"s15_drift": {"car": "s15", "road": true, "paint": "#c8c81e", "parts": {"roof": "x", "front_splitter": "x", "side_skirts": "x", "rear_wing": "x", "wheels": "wheels.deep_dish"}},
		"mustang_drag": {"car": "mustang", "road": true, "livery": "race", "parts": {"roof": "x", "wheels": "wheels.deep_dish"}}})
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mods"):
			await _mods(out)
			return
		if a.begins_with("--only="):
			only = a.trim_prefix("--only=")
	for n: String in sets:
		if only != "" and not only.split(",").has(n):
			continue
		var t0 := Time.get_ticks_msec()
		car.set_look(sets[n])
		var s := VehicleState.new()
		s.gear = 3
		s.speed = 32.0
		s.engine_rpm = 5200.0
		car.apply_state(s)
		car.stand()
		if "--driver" in OS.get_cmdline_user_args():
			car.seat_driver(true)
		car.set_lamps("--lamps" in OS.get_cmdline_user_args())
		var small := 0.62 if car.range_body() is KartBody else 1.0       # closer to a kart
		print("LOOK %s built in %d ms, %d triangles" % [n, Time.get_ticks_msec() - t0, car.tri_count])
		if "--count" in OS.get_cmdline_user_args():
			for m: MeshInstance3D in car.find_children("*", "MeshInstance3D", true, false):
				if m.is_visible_in_tree():
					print("  %s/%s: %d, %d surfaces" % [m.get_parent().name, m.name, m.mesh.get_faces().size() / 3, m.mesh.get_surface_count()])
		cam.fov = 32.0
		for v: Array in [["front", Vector3(-4.2, 1.5, -5.4), Vector3(0, 0.5, -0.1)], ["rear", Vector3(4.0, 1.9, 5.4), Vector3(0, 0.55, 0.2)], ["side", Vector3(-7.4, 0.9, 0.0), Vector3(0, 0.55, 0)], ["wheel", Vector3(-2.6, 0.55, -2.1), Vector3(-0.75, 0.32, -1.155)]]:
			cam.position = v[1] * small
			cam.look_at(v[2] * small)
			await _shot("%s/%s_%s.png" % [out, n, v[0]])
		cam.fov = 60.0
		cam.near = 0.02
		cam.transform = car.transform * Transform3D(Basis(Vector3.RIGHT, -deg_to_rad(4.0)), car.driver_eye)
		await _shot("%s/%s_driver.png" % [out, n])
		if not n.begins_with("seven"):           # cockpit from above, the lamps and the tail, close up
			for v: Array in [["cabin", Vector3(0.30, 1.42, 0.95), Vector3(-0.22, 0.62, 0.02), 62.0], ["dash", car.driver_eye + Vector3(-0.05 * signf(car.driver_eye.x), 0.02, 0.05), car.driver_eye + Vector3(-0.22 * signf(car.driver_eye.x), -0.30, -0.70), 62.0], ["wide", Vector3(-3.0, 1.35, -3.6), Vector3(0, 0.55, -0.1), 40.0], ["wide_back", Vector3(2.9, 1.5, 3.8), Vector3(0, 0.6, 0.1), 40.0], ["seats", Vector3(-0.1, 1.45, -0.15), Vector3(-0.15, 0.55, 0.85), 55.0],
					["nose", Vector3(-1.5, 0.85, -3.3), Vector3(-0.25, 0.42, -1.85), 32.0], ["tail", Vector3(1.3, 0.95, 3.5), Vector3(0.2, 0.52, 1.8), 32.0],
					["bonnet", Vector3(-0.5, 2.0, -3.2), Vector3(0.0, 0.70, -1.0), 38.0], ["door", Vector3(-3.6, 0.9, -1.0), Vector3(-0.8, 0.48, 0.0), 32.0]]:
				cam.fov = v[3]
				cam.position = v[1]
				cam.look_at(v[2])
				await _shot("%s/%s_%s.png" % [out, n, v[0]])
		if n.begins_with("seven"):               # open cockpit and suspension, close up
			cam.fov = 45.0
			for v: Array in [["cockpit", Vector3(-0.75, 1.75, 1.15), Vector3(0.05, 0.5, 0.15)], ["dials", Vector3(0.20, 0.86, 0.32), Vector3(0.16, 0.62, -0.07)], ["susp", Vector3(-1.35, 0.75, -2.05), Vector3(-0.35, 0.33, -1.1)], ["nose", Vector3(-0.6, 0.65, -2.9), Vector3(0, 0.4, -1.3)], ["back", Vector3(-1.5, 1.2, 2.7), Vector3(0, 0.45, 1.1)]]:
				cam.position = v[1]
				cam.look_at(v[2])
				await _shot("%s/%s_%s.png" % [out, n, v[0]])
		cam.near = 0.05


## `--looks --mods[=a,b]`: each bolt-on part close up from two angles (canards, skirts and diffuser on a lowered car).
func _mods(out: String) -> void:
	const R := {"wheels": "oem_17x7", "brake_front": "brakes.oem_road_front"}
	var shots := [
		["canards", {"canards": "aerodynamics.verus_canards"}, true, [Vector3(-2.2, 0.8, -3.2), Vector3(-2.4, 0.5, -1.5)], Vector3(-0.7, 0.38, -1.75)],
		["skirts", {"side_skirts": "aerodynamics.maxton_side_skirts"}, true, [Vector3(-3.4, 0.6, -1.2), Vector3(-2.2, 0.35, 1.9)], Vector3(-0.8, 0.18, 0.1)],
		["diffuser", {"rear_diffuser": "aerodynamics.verus_rear_diffuser"}, true, [Vector3(0.3, 0.35, 4.0), Vector3(2.2, 0.55, 3.3)], Vector3(0.0, 0.2, 1.8)],
		["ducktail", {"rear_wing": "aerodynamics.carbonmiata_ducktail"}, true, [Vector3(2.4, 1.5, 3.4), Vector3(-3.6, 1.0, 1.6)], Vector3(0.0, 0.85, 1.7)],
		["tip", {"exhaust_tip": "intake_exhaust.jass_dual_tip"}, true, [Vector3(0.6, 0.4, 3.3), Vector3(1.7, 0.5, 2.9)], Vector3(0.22, 0.2, 1.9)],
		["tow", {"tow_hook": "chassis.fm_front_tow_hook"}, true, [Vector3(0.9, 0.65, -3.4), Vector3(2.1, 0.45, -2.6)], Vector3(0.5, 0.3, -1.95)],
		["seat", {"driver_seat": "chassis.omp_wrc_xl_seat"}, true, [Vector3(-1.5, 1.7, -0.3), Vector3(0.55, 1.6, -0.05)], Vector3(-0.36, 0.65, 0.85)],
		["harness", {"driver_seat": "chassis.omp_wrc_xl_seat", "harness": "chassis.omp_first_harness"}, true, [Vector3(-1.4, 1.7, -0.25), Vector3(0.45, 1.55, -0.1)], Vector3(-0.36, 0.6, 0.85)],
		["seat_back", {"driver_seat": "chassis.omp_wrc_xl_seat", "harness": "chassis.omp_first_harness"}, true, [Vector3(-2.0, 1.6, 2.4), Vector3(-3.0, 1.2, 0.6)], Vector3(-0.36, 0.8, 0.9)],
		["brake_std", {}, true, [Vector3(-2.3, 0.45, -1.2), Vector3(-1.9, 0.6, -2.2)], Vector3(-0.75, 0.31, -1.155)],
		["brake_little", {"brake_front": "brakes.fm_little_big_brake_front", "wheels": "wheels.evolver_17x8"}, true, [Vector3(-2.3, 0.45, -1.2), Vector3(-1.9, 0.6, -2.2)], Vector3(-0.75, 0.31, -1.155)],
		["brake_big", {"brake_front": "brakes.fm_stage4_big_brake", "wheels": "wheels.evolver_17x8"}, true, [Vector3(-2.3, 0.45, -1.2), Vector3(-1.9, 0.6, -2.2)], Vector3(-0.75, 0.31, -1.155)],
		["brake_big_rear", {"brake_front": "brakes.fm_stage4_big_brake", "wheels": "wheels.konig_hypergram_17x8"}, true, [Vector3(-2.3, 0.45, 1.2), Vector3(-1.9, 0.6, 2.2)], Vector3(-0.75, 0.31, 1.155)],
		["wheel_hypergram", {"wheels": "wheels.konig_hypergram_17x8"}, true, [Vector3(-2.5, 0.4, -1.155), Vector3(-1.9, 0.6, -2.2)], Vector3(-0.75, 0.31, -1.155)],
		["wheel_evolver", {"wheels": "wheels.evolver_17x8"}, true, [Vector3(-2.5, 0.4, -1.155), Vector3(-1.9, 0.6, -2.2)], Vector3(-0.75, 0.31, -1.155)],
		["all_road", {"canards": "x", "side_skirts": "x", "rear_diffuser": "x", "rear_wing": "aerodynamics.carbonmiata_ducktail", "tow_hook": "x", "exhaust_tip": "x", "driver_seat": "x", "harness": "x", "front_splitter": "aerodynamics.maxton_lip", "brake_front": "brakes.fm_stage4_big_brake", "wheels": "wheels.evolver_17x8"}, true, [Vector3(-4.6, 1.6, -5.0), Vector3(4.4, 1.7, 5.0)], Vector3(0, 0.45, 0)],
		["all_cup", {"canards": "x", "side_skirts": "x", "rear_diffuser": "x", "rear_wing": "aerodynamics.carbonmiata_ducktail", "tow_hook": "x", "wheels": "rays_17x75_cup", "brake_front": "brakes.brembo_cup_front"}, false, [Vector3(-4.6, 1.6, -5.0), Vector3(4.4, 1.7, 5.0)], Vector3(0, 0.45, 0)]]
	shots.append(["cup_ducktail", {"rear_wing": "aerodynamics.carbonmiata_ducktail"}, false, [Vector3(2.4, 1.5, 3.4), Vector3(-3.6, 1.0, 1.6)], Vector3(0.0, 0.85, 1.7)])
	shots.append(["cup_front", {"canards": "x", "tow_hook": "x", "side_skirts": "x"}, false, [Vector3(-2.2, 0.8, -3.2), Vector3(-3.4, 0.7, -0.8)], Vector3(-0.6, 0.3, -1.4)])
	shots.append(["harness_stock", {"harness": "chassis.omp_first_harness"}, true, [Vector3(-1.4, 1.7, -0.25), Vector3(0.45, 1.55, -0.1)], Vector3(-0.36, 0.6, 0.85)])
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mods="):
			only = a.trim_prefix("--mods=")
	for s: Array in shots:
		if only != "" and not only.split(",").has(s[0]):
			continue
		var parts: Dictionary = R.duplicate()
		parts.merge(s[1], true)
		var low: bool = String(s[0]) in ["skirts", "diffuser", "all_road", "canards"]
		car.set_look({"road": s[2], "paint": "#2f6fb0" if s[2] else "", "drop_front": -0.04 if low else 0.0, "drop_rear": -0.035 if low else 0.0, "parts": parts})
		car.stand()
		print("MOD %s: %d triangles" % [s[0], car.tri_count])
		cam.fov = 30.0
		for v in 2:
			cam.position = s[3][v]
			cam.look_at(s[4])
			await _shot("%s/%s_%d.png" % [out, s[0], v])

