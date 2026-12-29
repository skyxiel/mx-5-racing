extends Node3D
## Developer scene: pictures of the driver on foot and in each car. `-- --out=FOLDER [--only=walk,cup,...]`.
## Godot --path . godot/character/driver_preview.tscn -- --out=C:/temp

var cam := Camera3D.new()


func _ready() -> void:
	var out := "user://driver"
	var only := PackedStringArray()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		elif a.begins_with("--only="):
			only = a.trim_prefix("--only=").split(",")
	DirAccess.make_dir_recursive_absolute(out)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.62, 0.78, 0.80)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.76, 0.81, 0.93)
	env.environment.ambient_light_energy = 0.7
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-38.0), deg_to_rad(-150.0), 0)
	sun.light_color = Color(1.0, 0.90, 0.74)
	sun.light_energy = 1.5
	sun.shadow_enabled = true
	add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(40, 40)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.42, 0.44, 0.42)
	plane.material = m
	floor_mesh.mesh = plane
	add_child(floor_mesh)
	add_child(cam)
	cam.make_current()
	if only.is_empty() or "walk" in only:
		await _on_foot(out)
	for l: Array in [["road", {"road": true, "parts": {"wheels": "oem_17x7"}}], ["cup", {"road": false, "parts": {"wheels": "rays_17x75_cup"}}], ["seven", {"car": "seven", "road": false, "parts": {"wheels": "wheels.seven_orcus_15", "roof": "chassis.seven_windscreen"}}]]:
		if only.is_empty() or l[0] in only:
			await _in_car(out, l[0], l[1])
	get_tree().quit()


func _on_foot(out: String) -> void:
	var all: Array[DriverFigure] = []
	for k in 6:
		var f := DriverFigure.new()
		f.position = Vector3(k * 1.0 - 2.5, 0, 0)
		add_child(f)
		all.append(f)
	all[0].show_pose(DriverPose.idle(0.0))
	all[1].helmet = true
	all[1].show_pose(DriverPose.idle(1.0))
	all[2].show_pose(DriverPose.gait(Vector3(0, 0, -1.6), 0.02))
	all[3].show_pose(DriverPose.gait(Vector3(0, 0, -1.6), 0.22))
	all[4].show_pose(DriverPose.gait(Vector3(0, 0, -4.6), 0.05))
	all[5].show_pose(DriverPose.gait(Vector3(0, 0, -4.6), 0.30))
	print("driver: %d triangles with head, %d with helmet" % [all[0].triangles(), all[1].triangles()])
	await _shot(out + "/foot_front.png", Vector3(1.2, 1.4, -6.2), Vector3(0, 0.9, 0), 46.0)
	for f in all:
		f.rotation.y = PI * 0.5
	await _shot(out + "/foot_side.png", Vector3(0, 1.2, -6.2), Vector3(0, 0.9, 0), 46.0)
	all[0].rotation.y = 0.0
	await _shot(out + "/face.png", Vector3(-2.2, 1.68, -0.9), Vector3(-2.5, 1.58, 0), 36.0)
	for f in all:
		f.queue_free()


func _in_car(out: String, id: String, look: Dictionary) -> void:
	var car: Mx5Car = (load("res://godot/assets/car/mx5_car.tscn") as PackedScene).instantiate()
	add_child(car)
	car.set_look(look)
	car.seat_driver(true)
	var s := VehicleState.new()
	s.gear = 3
	var shots := [["straight", 0.0], ["left60", 60.0], ["left150", 150.0], ["right100", -100.0]]
	var angle := 0.0
	for shot: Array in shots:
		var to := deg_to_rad(shot[1])
		for k in 40:                              # turned to there, as in the game
			angle = lerpf(angle, to, 0.12)
			s.steering_angle = angle / car.steering_ratio
			car.apply_state(s)
			car.move_driver(s, 1.0 / 60.0)
		await _inside(out + "/%s_%s.png" % [id, shot[0]], car)
	for k in 30:
		s.steering_angle = lerpf(s.steering_angle, 0.0, 0.3)
		car.apply_state(s)
		car.move_driver(s, 1.0 / 60.0)
	s.gear = 4
	for k in 12:
		car.apply_state(s)
		car.move_driver(s, 1.0 / 60.0)
	await _inside(out + "/%s_shift.png" % id, car)
	await _shot(out + "/%s_shift_out.png" % id, Vector3(0.9, 1.75, -0.7), Vector3(-0.15, 0.7, 0.5), 45.0)
	car.set_pedals(0.0, 0.8, 0.0, 1.0)
	for k in 30:
		car.move_driver(s, 1.0 / 60.0)
	await _shot(out + "/%s_out.png" % id, Vector3(-2.6, 1.7, -2.4), Vector3(-0.1, 0.7, 0.3), 40.0)
	await _shot(out + "/%s_side.png" % id, Vector3(-3.6 if id != "seven" else 3.6, 1.3, 0.3), Vector3(0, 0.7, 0.3), 36.0)
	for part: Node3D in car.find_children("*", "Node3D", false, false):
		part.visible = part == car.driver or String(part.name).begins_with("Steering")
	await _shot(out + "/%s_bare.png" % id, Vector3(-2.4, 1.0, 0.0), Vector3(-0.2, 0.6, 0.3), 45.0)
	car.queue_free()
	await get_tree().process_frame


func _inside(path: String, car: Mx5Car) -> void:
	car.driver.from_inside = true
	cam.near = 0.02
	await _shot(path, Vector3.ZERO, Vector3.ZERO, 60.0, car.transform * Transform3D(Basis(Vector3.RIGHT, -deg_to_rad(10.0)), car.driver_eye))
	car.driver.from_inside = false


func _shot(path: String, from: Vector3, at: Vector3, fov: float, xf := Transform3D.IDENTITY) -> void:
	cam.fov = fov
	if xf != Transform3D.IDENTITY:
		cam.transform = xf
	else:
		cam.look_at_from_position(from, at)
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
