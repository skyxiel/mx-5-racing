class_name GarageShots
extends RefCounted
## Dev: `-- --garage-shots=DIR` takes pictures of the garage, prints what it costs to draw, and quits. Saves nothing.


static func run(room: GarageRoom, dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	room.garage.path = "user://my_garage_shots.json"
	room.garage.cars.clear()
	room._queue.clear()
	var t0 := Time.get_ticks_msec()
	var spots := [["cup_spec", -8.6, -4.2, 200.0], ["road_stock", -4.4, -4.0, 200.0], ["seven_stock", -0.2, -4.2, 200.0], ["road_fast", 4.0, -4.0, 200.0],
		["seven_620", 8.4, -4.2, 200.0], ["rally_car", -8.4, 3.2, 20.0], ["road_track_day", 0.4, 3.0, 90.0], ["drift_starter", 7.6, 3.2, 340.0]]
	for s: Array in spots:
		var e := room.garage.add(String(s[0]), Game.garage.Preset(s[0]), {"paint": "#123f8c"} if s[0] == "road_fast" else {"paint": "#d1a106"} if s[0] == "drift_starter" else {})
		for b: Dictionary in Game.garage.Builds():
			if Game.garage.PresetId(b.name) == s[0]:
				e.name = b.name
		e.x = s[1]
		e.z = s[2]
		e.yaw = deg_to_rad(s[3])
		room.show_car(e)
		print("garage: %s fits: %s, %d triangles" % [e.name, room.fits(e), room.node_of(e).tri_count])
	print("garage: %d cars built in %d ms" % [spots.size(), Time.get_ticks_msec() - t0])
	var ui := Game.top_screen() as GarageScreen
	PadDevice.on_pad = true
	for v: Array in [] if "--designs" in OS.get_cmdline_user_args() else [["1_room", Vector2(0, -1.0), 0.25, 0.30, 15.0, "look"], ["2_car", Vector2(-4.4, -4.0), 0.9, 0.16, 6.5, "look"], ["3_move", Vector2(4.0, -4.0), 0.4, 0.75, 11.0, "move"],
			["4_menu", Vector2(-8.6, -4.2), -0.7, 0.2, 7.0, "menu"], ["5_above", Vector2(0, 0), 0.0, 1.3, 15.0, "look"], ["6_sit", Vector2(-4.4, -4.0), 0.0, 0.2, 7.0, "sit"]]:
		room.focus = v[1]
		room.yaw = v[2]
		room.pitch = v[3]
		room.dist = v[4]
		room._now = [v[1].x, v[1].y, v[2], v[3], v[4]]
		ui.car = room.near(room.focus)
		match v[5]:
			"move": ui.start_move()
			"menu": ui.open_menu()
			"sit":
				ui.state = "sit"
				room.sit_in(ui.car)
		await room.get_tree().create_timer(0.8).timeout
		await RenderingServer.frame_post_draw
		room.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, v[0]])
		print("garage shot %s: %d draw calls, %d triangles, %.0f MB graphics memory" % [v[0], RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0])
		if v[5] != "look":
			ui.back()
	for v: Array in [["11_walk", false, 0.35], ["12_walk_eyes", true, 0.0]]:
		ui.choose(room.garage.cars[1 if v[1] else 5])
		ui.walk()
		room.walker.first_person = v[1]
		room.walker.look_yaw += v[2]
		await room.get_tree().create_timer(0.8).timeout
		await RenderingServer.frame_post_draw
		room.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, v[0]])
		print("garage shot %s: %d draw calls" % [v[0], RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
		ui.back()
	if "--walk" in OS.get_cmdline_user_args():
		room.get_tree().quit()
		return
	Game.garage_selection = Game.garage.Preset("road_stock")
	if "--choose" in OS.get_cmdline_user_args():
		await _choose(room, dir)
		room.get_tree().quit()
		return
	await _tune(room, dir)
	if "--tune" in OS.get_cmdline_user_args():
		room.get_tree().quit()
		return
	Game.selftest = true                 # colours are not saved from here on
	for v: Array in [["8_design_road", "road_stock", "Twin stripes", "#0b5a5c", 3], ["9_design_cup", "cup_spec", "Chequered", "#123f8c", 1], ["10_design_seven", "seven_race", "Night runner", "#0b0c0e", 3]]:
		Game.garage_selection = Game.garage.Preset(v[1])
		var d := Game.push_screen(DesignScreen.new()) as DesignScreen
		d._c.paint = v[3]
		d._c.livery = "plain"
		for s: Array in CarDesign.starters():
			if s[0] == v[2]:
				d._c.design = s[1]
		d._choose(v[4])
		await room.get_tree().create_timer(1.6).timeout
		await RenderingServer.frame_post_draw
		room.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, v[0]])
		Game.pop_screen()
	SaveStore.remove(room.garage.path)
	room.get_tree().quit()


## Upgrade and tune: the list of areas, and the camera at some parts of a few cars.
static func _tune(room: GarageRoom, dir: String) -> void:
	for v: Array in [["a_areas", "road_stock", "", ""], ["b_brakes", "road_stock", "brakes", "brake_front"], ["c_springs", "road_stock", "suspension", "springs"],
			["d_gearing", "cup_spec", "drive", "tune_final_drive"], ["e_wing", "evo", "aero", "rear_wing"], ["f_toe", "mini", "steering", "tune_toe_front"], ["g_wing", "single", "aero", "tune_wing_rear"]]:
		Game.garage_selection = Game.garage.Preset(v[1]) if Game.garage.PresetId(v[1]) != "" or v[1] in ["road_stock", "cup_spec"] else Game.garage.DefaultSelection(v[1], "open")
		var t := Game.push_screen(TuneScreen.new()) as TuneScreen
		await room.get_tree().process_frame
		await room.get_tree().process_frame
		if v[2] == "":
			t._change(UpgradeSteps.at_level(t._sel, 1))
			(t._lines["tyres"] as Control).grab_focus()
		else:
			t._open(v[2])
			(t._lines[v[3]] as Stepper).grab_focus()
			(t._lines[v[3]] as Stepper).step(1)
		await room.get_tree().create_timer(2.0).timeout
		await RenderingServer.frame_post_draw
		room.get_viewport().get_texture().get_image().save_png("%s/tune_%s.png" % [dir, v[0]])
		Game.pop_screen()


## The three steps of choosing a car. Uses and then deletes two saved builds.
static func _choose(room: GarageRoom, dir: String) -> void:
	Game.garage_selection = Game.garage.Preset("road_stock")
	var road: Dictionary = Game.garage.DefaultSelection("road_nd2_club", "open")
	for v: Array in [["Brands Hatch", "tw200"], ["Track day", "r_compound"]]:
		Game.garage.SaveSetup(v[0], Game.garage.Fit(road, "tyre", v[1]))
	var p := Game.push_screen(CarPicker.new()) as CarPicker
	for v: Array in [["1_car", "", ""], ["2_model", "mx5", ""], ["3_configuration", "mx5", "road_nd2_club"]]:
		p._car = v[1]
		p._base = v[2]
		p._show()
		await room.get_tree().create_timer(5.0).timeout
		await RenderingServer.frame_post_draw
		room.get_viewport().get_texture().get_image().save_png("%s/choose_%s.png" % [dir, v[0]])
	for n: String in ["Brands Hatch", "Track day"]:
		Game.garage.DeleteSetup(n)
