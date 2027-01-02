class_name DriveDisplay
extends Node
## Screen furniture of the drive scene: controls profile and hint, status text, FFB line, minimap.

var drive: DriveScene

var _minimap_far := false


func _init(scene: DriveScene) -> void:
	drive = scene


func _ffb_text() -> String:
	return "FFB %+.0f%%  gain %.0f%%  car wheel %+.2f N m  | %s" % [
		100.0 * drive.ffb.Command, 100.0 * drive.ffb.Gain, drive.ffb.LastTorqueNm, drive.ffb.DeviceStatus]


func _pick_profile() -> String:
	if drive.start_profile != "auto" and drive.start_profile != "":
		return drive.start_profile
	return "wheel" if not PadDevice.pad_last() and ControlsStore.wheel_connected(drive.mapper.config, ControlsStore.joypad_names()) else "gamepad"


## With "Automatic", the controller touched last drives. Only at a standstill or paused: a knock against the
## other one must never take the car away on the move.
func follow_device() -> void:
	if drive.start_profile in ["auto", ""] and (drive.paused or drive.current == null or drive.current.speed < 1.0) \
			and drive.mapper.config != null and drive.mapper.config.is_valid() and drive.mapper.config.active_profile != _pick_profile():
		_apply_profile()
		_show_controls_hint()


func _apply_profile() -> void:
	var want := _pick_profile()
	if not drive.mapper.set_profile(want):
		push_warning("Controls profile '%s' not found; using '%s'" % [want, drive.mapper.config.active_profile])
	if drive.sim != null:
		drive.sim.WheelMapping = drive.mapper.config.active_profile == "wheel"


## Bottom-left hint for the controls profile in use: its game buttons and the main keys.
func _show_controls_hint() -> void:
	if drive._selftest or drive.mapper.config == null or not drive.mapper.config.is_valid():
		return
	var p := drive.mapper.config.active()
	var parts := PackedStringArray()
	var names := {&"pause": "pause", &"reset_car": "reset", &"restart_lap": "restart lap" if drive.rally == null else "restart stage", &"camera_next": "camera", &"garage": "garage", &"headlights": "lights", &"look_minimap_zoom": "map zoom", &"look_back": "look back", &"get_out": "get out when stopped", &"screenshot": "screenshot"}
	for cmd: StringName in names:
		var bs := p.command_bindings(cmd)
		if not bs.is_empty() and bs[0].kind == InputBinding.Kind.JOY_BUTTON:
			parts.append("%s %s" % [PadDevice.SHORT.get(bs[0].index) if p.name == "gamepad" and PadDevice.SHORT.has(bs[0].index) else _button_name(bs[0].index), names[cmd]])
	var keys := "%s pause · %s reset · %s restart lap · %s camera · %s garage · %s get out" % [OS.get_keycode_string(Game.settings.key("pause")),
		OS.get_keycode_string(Game.settings.key("reset_car")), OS.get_keycode_string(Game.settings.key("restart_lap")),
		OS.get_keycode_string(Game.settings.key("camera_next")), OS.get_keycode_string(Game.settings.key("garage")), OS.get_keycode_string(Game.settings.key("get_out"))]
	var text := "Controls: %s" % drive.mapper.config.active_profile.capitalize()
	if not parts.is_empty():
		text += "   " + " · ".join(parts)
	drive.hud.show_hint(text + "\nKeys: " + keys, 12.0)
	if drive.ffb != null and drive.ffb.NeedsCheck and drive.mapper.config.active_profile == "wheel":
		Game.toast("Wheel force is at half strength until you check its direction: Settings, Force feedback", 8.0)


static func _button_name(i: int) -> String:
	return {11: "D-pad up", 12: "D-pad down", 13: "D-pad left", 14: "D-pad right"}.get(i, "button %d" % i)


func _status_text() -> String:
	var pads := Input.get_connected_joypads()
	var pad_name := Input.get_joy_name(pads[0]) if not pads.is_empty() else "no gamepad found (keyboard works)"
	var surface := "asphalt" if not drive.car.on_grass else ("GRASS (same grip in sim stage 1)" if drive.use_sim_physics else "GRASS")
	var lap := "lap valid" if drive.timer.lap_valid else "LAP INVALID"
	if not drive.timer.near_track:
		lap = "off circuit (not timing)"
	var best := Hud.format_time(drive.timer.best_lap_time) if drive.timer.best_lap_time >= 0.0 else "--"
	var text := "Controller: %s | profile: %s\nCircuit: %s | Surface: %s | %s | best %s\nSetup: %s (%s)" % [
		pad_name, drive.mapper.config.active_profile, drive.track.name, surface, lap, best, Game.setup_name(), String(Game.garage_info.get("setup_id", "base"))]
	if drive.sim != null and drive.vale != null:
		text += " | wheels on %s" % ", ".join(PackedStringArray(drive.sim.WheelSurfaceNames()))
	if drive.tt != null:
		text += "\n" + drive.laps._tt_text()
	if drive._attribution != "":
		text += "\nTerrain: " + (drive._attribution if not (drive._circuit.has("sketch") or drive._circuit.has("stage")) or not UkCircuits.own(drive.circuit).is_empty() else "track © OpenStreetMap contributors, ODbL. Heights: Mapzen Terrain Tiles. See CREDITS.md")
	if drive.ffb != null:
		text += "\nFFB latency " + drive.ffb.LatencyText()
	return text


# ------------------------------------------------------------------- minimap --

func _setup_minimap() -> void:
	var on := Game.settings.hud_on("minimap")
	drive.hud.minimap.visible = on
	if not on:
		return
	var lines: Array = []
	var across := 1100.0
	if drive.roads != null:
		lines = drive.roads.minimap_lines()
		var c := PackedVector2Array()
		for p in drive.track.points:
			c.append(Vector2(p.x, p.z))
		lines.append([c, 7.0, Color(1.0, 0.78, 0.25, 0.9)])   # time-trial course on top
		across = 2600.0 if _minimap_far else (1100.0 if drive.rally == null else 420.0)
	else:
		var c := PackedVector2Array()
		for p in drive.track.points:
			c.append(Vector2(p.x, p.z))
		if drive.track.closed and drive.track.points.size() > 0:
			c.append(Vector2(drive.track.points[0].x, drive.track.points[0].z))
		lines.append([c, 8.0 if drive.circuit == "mini" or not drive.track.closed else 14.0, Color(0.85, 0.87, 0.9, 0.9)])
		var lane: Array = (drive.track.meta.get("lane", {}) as Dictionary).get("points", [])
		if not lane.is_empty():                                   # the kart track's pit lane
			var l := PackedVector2Array()
			for q: Array in lane:
				l.append(Vector2(-float(q[1]), -float(q[0])))
			lines.append([l, 5.0, Color(0.55, 0.75, 1.0, 0.9)])
		across = (240.0 if drive.circuit == "mini" else (1000.0 if drive.track.closed else 420.0)) * (2.5 if _minimap_far else 1.0)
	drive.hud.minimap.rotate_with_car = bool(Game.settings.data.get("minimap_rotate", true))
	drive.hud.minimap.set_lines(lines, across)


func _update_minimap() -> void:
	if drive.hud.minimap.visible and drive.display_state != null:
		drive.hud.minimap.set_car(drive.display_state.position, Basis(drive.display_state.orientation).get_euler().y, drive.laps.ghost_position())
