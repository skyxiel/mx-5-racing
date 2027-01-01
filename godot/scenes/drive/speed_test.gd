class_name SpeedTest
extends Node
## Runs the speed test in a loaded Vale drive scene: flies the SpeedRoute camera, times
## every frame, then saves the result and shows SpeedTestScreen. The sim keeps running
## with the parked car (its CPU cost is part of a normal drive); the car drawn in the
## chase scene is only posed along the road. Vsync and the frame cap are off during the
## test and put back however it ends (finish, Esc, scene change).

const SETTLE_S := 3.0       ## per scene, not counted
const MEASURE_S := 12.0     ## per scene: 4 x (3 + 12) = 60 s
const SHORT_SETTLE_S := 1.0 ## `--speed-test=short`: a check that it runs (slow renderers)
const SHORT_MEASURE_S := 2.0
const SHORT_MIN_FRAMES := 5

var drive: DriveScene
var short := false
var quit_after := false
var running := false

var _route: SpeedRoute
var _cam: Camera3D
var _label: Label
var _layer: CanvasLayer
var _scene := 0
var _settled := false
var _t := 0.0
var _last_usec := 0
var _results: Array = []
var _all_ms := PackedFloat64Array()
var _ms := PackedFloat64Array()
var _info := {}             ## key -> per-frame values of this scene
var _all_info := {}
var _old_vsync := DisplayServer.VSYNC_ENABLED
var _old_max_fps := 0
var _vp := RID()
var _card: Thread          ## reads the graphics card while the last scene is drawn


func _init(scene: DriveScene, short_run: bool, quit_when_done: bool) -> void:
	drive = scene
	short = short_run
	quit_after = quit_when_done


func _ready() -> void:
	if drive.vale == null or drive.sim == null:
		push_error("Speed test needs the Vale map and the sim")
		_leave.call_deferred(1)
		return
	_route = SpeedRoute.new(drive)
	_cam = Camera3D.new()
	_cam.fov = 65.0
	_cam.far = 6000.0
	drive.add_child(_cam)
	_cam.make_current()
	_layer = CanvasLayer.new()
	_layer.layer = 15
	add_child(_layer)
	var p := Ui.panel(_layer)
	p.theme = Ui.theme()
	p.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 90)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_label = Ui.label(p, "", 22)
	drive.hud.show_hint("", 0.0)
	drive.ffb.Paused = true
	_old_vsync = DisplayServer.window_get_vsync_mode()
	_old_max_fps = Engine.max_fps
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_vp = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_vp, true)
	running = true
	_start_scene(0)


func _start_scene(i: int) -> void:
	_scene = i
	_settled = false
	_t = 0.0
	_ms = PackedFloat64Array()
	_info = {}
	_label.text = "Speed test: %s (%d of %d). Esc cancels." % [SpeedRoute.SCENES[i], i + 1, SpeedRoute.SCENES.size()]
	_show_pose(0.0)
	_last_usec = 0
	if i == SpeedRoute.SCENES.size() - 1:   # its start is not counted
		_card = Thread.new()
		_card.start(SlowWatch.read_card.bind(RenderingServer.get_video_adapter_vendor()))


func _process(_delta: float) -> void:
	if not running:
		return
	if &"pause" in drive.mapper.poll_commands():   # a wheel or pad's pause button
		cancel()
		return
	var now := Time.get_ticks_usec()
	if _last_usec == 0:
		_last_usec = now
		return
	var ms := (now - _last_usec) / 1000.0
	_last_usec = now
	_t += ms / 1000.0
	if not _settled:
		if _t >= (SHORT_SETTLE_S if short else SETTLE_S):
			_settled = true
			_t = 0.0
		return
	_sample(ms)
	var length := SHORT_MEASURE_S if short else MEASURE_S
	if _t >= length and (not short or _ms.size() >= SHORT_MIN_FRAMES):
		_end_scene()
		return
	_show_pose(clampf(_t / length, 0.0, 1.0))


func _show_pose(u: float) -> void:
	var car := _route.pose(_scene, u, _cam)
	drive.display_state = car
	drive.car_visual.apply_state(car)
	drive.hud.apply_state(car)
	drive.display._update_minimap()


func _sample(ms: float) -> void:
	_ms.append(ms)
	var cpu := RenderingServer.viewport_get_measured_render_time_cpu(_vp)
	_add("gpu_ms", RenderingServer.viewport_get_measured_render_time_gpu(_vp))
	_add("cpu_ms", cpu + RenderingServer.get_frame_setup_time_cpu() if cpu > 0.0 else 0.0)
	_add("vram_mb", Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0)
	_add("draw_calls", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	_add("primitives", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))


func _add(key: String, value: float) -> void:
	for into: Dictionary in [_info, _all_info]:
		if not into.has(key):
			into[key] = []   # Array: stored by reference (a packed array here would be copied)
		into[key].append(value)


func _row(title: String, ms: PackedFloat64Array, info: Dictionary) -> Dictionary:
	var row := SpeedStats.summarise(ms)
	row["name"] = title
	for key: String in info:
		row[key] = SpeedStats.mean_given(PackedFloat64Array(info[key]))
	return row


func _end_scene() -> void:
	_results.append(_row(SpeedRoute.SCENES[_scene], _ms, _info))
	_all_ms.append_array(_ms)
	if _scene + 1 < SpeedRoute.SCENES.size():
		_start_scene(_scene + 1)
	else:
		_finish()


func _result() -> Dictionary:
	var g: Dictionary = (Game.settings.data.graphics as Dictionary).duplicate()
	var headless := DisplayServer.get_name() == "headless"
	var window := DisplayServer.window_get_size()
	var scale := get_viewport().scaling_3d_scale
	var gpu := RenderingServer.get_video_adapter_name()
	var lower := gpu.to_lower()
	return {
		"date": Time.get_datetime_string_from_system(),
		"version": FileAccess.get_file_as_string(DataPath.at("res://VERSION")).strip_edges(),
		"short": short, "headless": headless,
		"software": lower.contains("llvmpipe") or lower.contains("swiftshader") or RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_CPU and not headless,
		"gpu": {"name": gpu, "vendor": RenderingServer.get_video_adapter_vendor(), "api": RenderingServer.get_video_adapter_api_version(),
			"driver": "" if headless else RenderingServer.get_current_rendering_driver_name(),
			"method": "" if headless else RenderingServer.get_current_rendering_method()},
		"screen": "" if headless else _size(DisplayServer.screen_get_size(DisplayServer.window_get_current_screen())),
		"window": "" if headless else _size(window),
		"render": "" if headless else _size(Vector2i((Vector2(window) * scale).round())),
		"graphics": g,
		"scenes": _results,
		"overall": _row("All scenes", _all_ms, _all_info),
	}


static func _size(v: Vector2i) -> String:
	return "%d x %d" % [v.x, v.y]


func _finish() -> void:
	var result := _result()
	result["card"] = _card.wait_to_finish()
	_card = null
	_restore()
	result["verdict"] = SpeedReport.verdict(result)
	var saved := SpeedReport.append(result)
	print(SpeedReport.text(result))
	drive.set_paused(true)
	Game.paused = true
	var screen := SpeedTestScreen.new(result)
	Game.push_screen(screen)
	print("SPEEDTEST DONE (%s)" % ("saved to " + ProjectSettings.globalize_path(SpeedReport.PATH) if saved else "NOT saved"))
	if quit_after:
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--speed-shot="):   # dev: picture of the result screen
				for k in 4:
					await get_tree().process_frame
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png(a.trim_prefix("--speed-shot="))
		_leave(0)


func cancel() -> void:
	if not running:
		return
	_restore()
	print("SPEEDTEST CANCELLED")
	_leave(1)


func _leave(code: int) -> void:
	if quit_after:
		get_tree().quit(code)
	else:
		Game.goto_main_menu()


## Puts back everything the test changed. Safe to call twice.
func _restore() -> void:
	if not running:
		return
	running = false
	DisplayServer.window_set_vsync_mode(_old_vsync)
	Engine.max_fps = _old_max_fps
	RenderingServer.viewport_set_measure_render_time(_vp, false)
	if is_instance_valid(_layer):
		_layer.queue_free()
	if is_instance_valid(_cam):
		_cam.queue_free()
		drive.rig.cameras[drive.rig.active_index].make_current()
		drive.spawner.reset_to_grid()


func _exit_tree() -> void:
	if _card != null:
		_card.wait_to_finish()
	if running:   # the scene is going away: only the engine-wide settings matter
		running = false
		DisplayServer.window_set_vsync_mode(_old_vsync)
		Engine.max_fps = _old_max_fps
		RenderingServer.viewport_set_measure_render_time(_vp, false)


## While the test runs, keys and buttons only cancel it: nothing may move the camera or menus.
func _input(event: InputEvent) -> void:
	if not running or not (event is InputEventKey or event is InputEventJoypadButton):
		return
	get_viewport().set_input_as_handled()
	var k := event as InputEventKey
	if event.is_pressed() and not event.is_echo() and (event.is_action(&"ui_cancel") or (k != null and Game.settings.command_for_key(k.physical_keycode) in ["pause", "pause_alt"])):
		cancel()
