class_name SpeedReport
extends RefCounted
## What a speed-test result says: the verdict, the table cells, the clipboard text and
## the history file (the last KEEP runs in user://speed_tests.json).

const PATH := "user://speed_tests.json"
const KEEP := 20
const TARGET_FPS := 60.0
## [title, key, format] of the per-scene numbers, in table order.
const COLUMNS := [
	["Average fps", "avg_fps", "%.1f"], ["1 % low fps", "low1_fps", "%.1f"], ["Average ms", "avg_ms", "%.1f"],
	["99th pct ms", "p99_ms", "%.1f"], ["GPU ms", "gpu_ms", "%.1f"], ["CPU render ms", "cpu_ms", "%.1f"],
	["Video memory MB", "vram_mb", "%.0f"], ["Draw calls", "draw_calls", "%.0f"], ["Primitives", "primitives", "%.0f"],
]


static func verdict(r: Dictionary) -> String:
	if bool(r.headless):
		return "Nothing was drawn (no graphics output), so there is no verdict."
	var all: Dictionary = r.overall
	if all.avg_fps == null:
		return "No frames were measured, so there is no verdict."
	var worst: Dictionary = r.scenes[0]
	for s: Dictionary in r.scenes:
		if float(s.avg_fps) < float(worst.avg_fps):
			worst = s
	var text := ""
	if float(all.low1_fps) >= TARGET_FPS:
		text = "Good: the game holds 60 fps or better, even in the slowest moments."
	elif float(all.avg_fps) >= TARGET_FPS:
		text = "Mostly smooth: %.0f fps on average, but the slowest moments drop to %.0f fps. Slowest scene: %s." % [all.avg_fps, all.low1_fps, worst.name]
	elif float(all.avg_fps) >= TARGET_FPS / 2.0:
		text = "Below 60 fps: %.0f fps on average. Drivable, but not smooth. Slowest scene: %s (%.0f fps). Try lower shadows, render scale or foliage in Settings > Graphics." % [all.avg_fps, worst.name, worst.avg_fps]
	else:
		text = "Too slow to drive well at these settings: %.0f fps on average, far below 60. Lower shadows, render scale, resolution and foliage in Settings > Graphics." % all.avg_fps
	if bool(r.software):
		text += " This run used software rendering, not a graphics card."
	if bool(r.short):
		text += " Short run: too few frames to trust the 1 % low."
	return text


static func cells(row: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	for c: Array in COLUMNS:
		out.append(SpeedStats.show(row.get(c[1]), c[2]))
	return out


static func machine_lines(r: Dictionary) -> PackedStringArray:
	var g: Dictionary = r.gpu
	var s: Dictionary = r.graphics
	return PackedStringArray([
		"Graphics card: %s (%s)" % [SpeedStats.show(g.name, "%s"), SpeedStats.show(g.vendor, "%s")],
		"Driver API: %s %s, renderer %s" % [SpeedStats.show(g.driver, "%s"), SpeedStats.show(g.api, "%s"), SpeedStats.show(g.method, "%s")],
		"Screen %s, window %s, 3D render %s" % [SpeedStats.show(r.screen, "%s"), SpeedStats.show(r.window, "%s"), SpeedStats.show(r.render, "%s")],
		"Settings: window %s, resolution %s, render scale %d %%, anti-aliasing %s, shadows %s, scenery %s, foliage %s" % [
			s.window_mode, s.resolution, roundi(float(s.render_scale) * 100.0), s.aa, s.shadows, "on" if bool(s.scenery) else "off", s.foliage],
		"Your vsync (%s) and frame cap (%s) were switched off for the test (a driver override can still force vsync)." % [s.vsync, "none" if int(s.fps_cap) == 0 else str(int(s.fps_cap))],
	])


static func text(r: Dictionary) -> String:
	var lines := PackedStringArray(["MX-5 Racing speed test%s" % (" (short run)" if bool(r.short) else ""),
		"Version %s, %s" % [SpeedStats.show(r.version, "%s"), String(r.date).replace("T", " ")], verdict(r), ""])
	lines.append_array(machine_lines(r))
	if r.has("card"):
		lines.append(SlowWatch.card_line(r.card))
	var rows: Array = (r.scenes as Array).duplicate()
	rows.append(r.overall)
	for row: Dictionary in rows:
		lines.append("")
		lines.append("%s (%d frames, %.1f s)" % [row.name, row.frames, row.seconds])
		var values := cells(row)
		var parts := PackedStringArray()
		for i in COLUMNS.size():
			parts.append("%s: %s" % [COLUMNS[i][0], values[i]])
		lines.append("  " + ", ".join(parts))
	lines.append("")
	lines.append("1 % low = fps of the slowest 1 % of frames.")
	return "\n".join(lines)


static func append(r: Dictionary, path := PATH) -> bool:
	var runs: Array = SaveStore.read(path).get("runs", [])
	runs.append(r)
	while runs.size() > KEEP:
		runs.pop_front()
	return SaveStore.write(path, {"version": 1, "runs": runs})
