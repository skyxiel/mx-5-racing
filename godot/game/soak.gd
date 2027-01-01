class_name Soak
extends Node
## Dev: `-- --soak=vale,uk_brands_hatch:race,menu,garage,vale,...`: loads one place after the other as a player would, stays
## `--soak-stay=S` seconds in each (default 2), prints the memory in use and quits. `test` = a short speed test there.
## Growth from one visit to the next of the same place is a leak.


func run(list: String) -> void:
	var stay := 2.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--soak-stay="):
			stay = float(a.trim_prefix("--soak-stay="))
	for step in list.split(","):
		var p := step.split(":")
		if p[0] == "menu":
			Game.goto_main_menu()
			for k in 5:
				await get_tree().process_frame
		elif p[0] == "garage":
			Game.open_my_garage()
			for k in 30:
				await get_tree().process_frame
		else:
			Game.start_drive(p[0], p[1] if p.size() > 1 else "drive")
			while Game.drive == null:
				await get_tree().process_frame
			if Game.drive.race != null:      # the computer drives the player's car: a real race goes on
				Game.drive.race.auto = true
				Game.drive.race.start()
		await get_tree().create_timer(stay).timeout
		if p.size() > 2 and p[2] == "test":
			Game.drive.start_speed_test(true, false)
			while Game.drive.speed_test_running():
				await get_tree().process_frame
		show_memory(step)
		if "--soak-textures" in OS.get_cmdline_user_args():
			show_textures()
	print("SOAK DONE")
	get_tree().quit()


## The largest textures the renderer knows by name. [MB, size, format, path]
static func show_textures() -> void:
	var all: Array = RenderingServer.call("texture_debug_usage") if RenderingServer.has_method("texture_debug_usage") else []
	all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.bytes > b.bytes)
	for t: Dictionary in all.slice(0, 12):
		print("SOAK   %6.1f MB %d x %d x %d format %d %s" % [t.bytes / 1048576.0, t.width, t.height, t.depth, t.format, t.path])


static func show_memory(label: String) -> void:
	var mb := func(m: Performance.Monitor) -> float: return Performance.get_monitor(m) / 1048576.0
	print("SOAK %-22s video %6.0f MB (textures %5.0f, buffers %5.0f), static %5.0f MB, %d objects, %d resources, %d nodes, %d orphans" % [label,
		mb.call(Performance.RENDER_VIDEO_MEM_USED), mb.call(Performance.RENDER_TEXTURE_MEM_USED), mb.call(Performance.RENDER_BUFFER_MEM_USED), mb.call(Performance.MEMORY_STATIC),
		Performance.get_monitor(Performance.OBJECT_COUNT), Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT), Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)])
