extends Node3D
## Drive scene: the car on one map (Vale Proving Ground, the mini track or the custom
## circuit), driven with a wheel, pad or keyboard. Started by Game (main menu > map
## select > loading screen), or directly (editor / command line, see the dev options).
##
## use_sim_physics = true (default): the car is the C# physics library in sim/
## (stage 1), stepped through SimVehicleAdapter once per Godot physics tick
## (240 Hz, project.godot). Per physics tick: sample controls (InputMapper.update),
## step the sim, time the lap. Per frame: draw interpolate(previous, current,
## Engine.get_physics_interpolation_fraction()).
## use_sim_physics = false: the old StandInVehicle placeholder.
##
## Game commands: keyboard keys from Settings > Controls (defaults: Esc/P pause menu,
## V camera, 1-5 pick a camera, R reset to the nearest road, Backspace restart lap,
## G garage, T test pad / time-trial start, F3 FFB panel, F10 screenshot, F12 debug
## overlay, M minimap zoom, F1 next controls profile, F5 reload controls, F2 next map);
## pad and wheel buttons from the active controls profile's "commands"
## (config/controls/default_controls.json or the player's user://controls.json).
## Force feedback: Game's ForceFeedback node gets the physics steering torque from the
## adapter straight after each 240 Hz tick; it fades out on pause, menus, reset, focus loss.
## Vale: the time trial is armed by driving into the yellow box before the course's
## start line; the garage screen opens when the car stops in the garage bay.
## Self-test: `-- --selftest` runs Game's flow checks, then scripted checks here on the
## mini track, an autopilot lap of the custom circuit and the Vale checks; exit 0 / 1.
## Dev options (skip the menus): --circuit=vale|mini|custom --tt --camera=Driver
## --spawn=garage|tt|bowl --spawn-s=1900 --perf --shot=FILE --shot-still=FILE --topcam=...

## Road data files; the sim reads the SAME csv the road mesh is built from.
const CIRCUITS := {
	"mini": {"csv": "res://track/geometry/mini_test_track.csv", "json": "res://track/geometry/mini_test_track.json",
		"terrain": "", "grid_before": 20.0, "pad": true},
	"custom": {"csv": "res://track/geometry/custom_circuit_v1.csv", "json": "res://track/geometry/custom_circuit_v1.json",
		"terrain": "res://track/terrain/custom_circuit_v1_ground.json", "grid_before": 3.0, "pad": false},
	## Open map: `world` builds everything; csv/json = the time-trial course (custom circuit in the Vale frame).
	"vale": {"world": "res://track/geometry/vale_pg_v1.json", "csv": "res://track/geometry/vale_tt_custom_v1.csv",
		"json": "res://track/geometry/vale_tt_custom_v1.json", "terrain": "", "grid_before": 3.0, "pad": false},
}
const CIRCUIT_ORDER := ["vale", "mini", "custom"]   ## F2 cycles in this order
const TT_COURSE_ID := "vale_custom_circuit_v1"
const TT_REFERENCE := "user://tt_reference.json"    ## best lap's time-at-distance trace + ghost path
const ValeWorldScript := preload("res://godot/scripts/track/ValeWorld.cs")
const ObstacleFieldScript := preload("res://godot/scripts/track/ObstacleField.cs")
const PAD_KEY := KEY_T                               ## self-test: the default test-pad key
const TerrainBuilderScript := preload("res://godot/scripts/track/TerrainBuilder.cs")
const SimAdapter := preload("res://godot/scripts/SimVehicleAdapter.cs")
const CarScene := preload("res://godot/assets/car/mx5_car.tscn")
const SIM_BANNER := "SIM PHYSICS stage 1 - road height from the track file, one grip level, %d TEST VALUES in use (not validated)"
const STANDIN_BANNER := "STAND-IN DRIVING MODEL - not the physics, for trying controls only"
const GARAGE_STOP_S := 0.6       ## [s] standing still in the bay before the garage opens

## true: drive the C# sim (sim/). false: the old stand-in model.
@export var use_sim_physics: bool = true
## Which circuit to load (see CIRCUITS); Game.map_id when started from the menus.
@export_enum("vale", "mini", "custom") var circuit: String = "vale"

## Step [s] of the stand-in model only. ASSUMPTION: 1/120 s.
@export var fixed_dt: float = 1.0 / 120.0
@export var max_steps_per_frame: int = 8
## "auto" picks "wheel" when a wheel listed in WHEEL_NAMES is connected, else "gamepad".
@export var start_profile: String = "auto"
## Parts of Godot joypad names that mean "use the wheel profile" (TMX in PC mode = "44F B67F").
const WHEEL_NAMES := ["B67F"]

@onready var mapper: InputMapper = $InputMapper
@onready var car_visual: VehicleVisual = $Car
@onready var hud: Hud = $Hud
@onready var rig: CameraRig = $CameraRig
@onready var track_builder: TrackBuilder = $Track
@onready var pad: TestPad = $TestPad

var track: TrackGeometry
var timer: LapTimer
var car := StandInVehicle.new()
var previous: VehicleState
var current: VehicleState
var display_state: VehicleState
var accumulator := 0.0
var alpha := 0.0
var _pending_shift := 0
var _selftest := false
var sim: Node = null                  ## SimVehicleAdapter when use_sim_physics
var _controls := VehicleControls.new()
var _circuit: Dictionary
var _attribution := ""
var ffb: Node = null                  ## ForceFeedback (Game's) when use_sim_physics
var ffb_panel: FfbPanel
var paused := false
var vale: Node3D = null               ## ValeWorld when circuit == "vale"
var tt: TimeTrial = null              ## time trial on the Vale course
var roads: ValeRoads = null           ## Vale road centre lines (minimap, teleports, reset)
var _ready_done := false
var _in_bay_still := 0.0
var _garage_shown := false
var _mode := "drive"
# Time-trial live data: reference (best) lap trace and ghost.
var _ref: Dictionary = {}             ## {lap_time, s: [], t: [], ghost: [[x,y,z,qx,qy,qz,qw] @ 10 Hz]}
var _rec_s := PackedFloat32Array()
var _rec_t := PackedFloat32Array()
var _rec_ghost: Array = []
var _rec_on := false
var _rec_lap := 0
var _rec_next_ghost := 0.0
var _seen_recorded := 0
var _best_lap_sectors: Array = []
var _best_sectors := PackedFloat64Array()
var ghost: Node3D = null
var _minimap_far := false
var _menu_was_open := false


func _ready() -> void:
	_selftest = "--selftest" in OS.get_cmdline_user_args()
	_setup()


func _progress(f: float, text: String) -> void:
	Game.report_loading(f, text)


## Set-up in steps (awaits a frame between the big ones so the loading screen shows progress).
func _setup() -> void:
	if Game.loading != null:
		circuit = Game.map_id
		_mode = Game.mode
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--circuit="):
			circuit = a.trim_prefix("--circuit=")
		elif a == "--tt":
			_mode = "time_trial"
	if _selftest or not CIRCUITS.has(circuit):
		circuit = "mini"
	if circuit != "vale":
		_mode = "drive"
	_circuit = CIRCUITS[circuit]
	hud.settings = Game.settings
	_progress(0.02, "Track data")
	track = TrackGeometry.load_files(_circuit.csv, _circuit.json)
	if not track.is_valid():
		push_error("Track failed to load: %s" % ", ".join(track.problems))
		return
	if _circuit.has("world"):
		vale = ValeWorldScript.new()
		vale.name = "ValeWorld"
		add_child(vale)
		if not vale.BuildBegin(_circuit.world):
			push_error("Vale world failed to build: %s" % vale.LoadError)
			return
		var n: int = vale.BuildStepCount
		for k in n:
			_progress(0.05 + 0.6 * k / n, "Building: " + String(vale.NextStepName))
			await get_tree().process_frame
			vale.BuildStep()
		if vale.LoadError != "":
			push_error("Vale world failed to build: %s" % vale.LoadError)
			return
		$Ground.visible = false
		_attribution = vale.Attribution
		vale.GarageEntered.connect(_on_garage_entered)
		vale.GarageExited.connect(_on_garage_exited)
		vale.TimeTrialStartEntered.connect(_on_time_trial_start)
		roads = ValeRoads.load_world(vale.WorldData())
	else:
		track_builder.build(track)
	pad.visible = _circuit.pad
	if _circuit.terrain != "":
		_progress(0.3, "Terrain")
		await get_tree().process_frame
		var tb: Node3D = TerrainBuilderScript.new()
		tb.name = "Terrain"
		add_child(tb)
		if tb.Build(_circuit.terrain):
			$Ground.visible = false
			_attribution = tb.Attribution
		else:
			push_error("Terrain failed to load: %s" % tb.LoadError)
	_progress(0.7, "Car and physics")
	await get_tree().process_frame
	($CameraRig/Replay as ReplayCamera).mounts = _replay_mounts()
	mapper.auto_update = false
	if not _selftest:
		mapper.config_path = ControlsStore.config_path()
		mapper.load_config()
		start_profile = String(Game.settings.get_value("controls", "profile"))
	if use_sim_physics:
		sim = SimAdapter.new()
		sim.name = "SimVehicleAdapter"
		add_child(sim)
		if not sim.Setup():
			push_error("Sim failed to load (%s); falling back to the stand-in." % sim.LoadError)
			sim.queue_free()
			sim = null
			use_sim_physics = false
		elif vale != null and not sim.UseHeightfield(vale.GroundJson):
			push_error("Sim drive surface failed to load (%s)" % sim.LoadError)
		elif vale == null and not sim.UseRoad(_circuit.csv):
			push_error("Sim road failed to load (%s)" % sim.LoadError)
		elif Engine.physics_ticks_per_second != sim.TickRateHz:
			push_error("Godot physics rate %d Hz != sim tick %d Hz (project.godot physics_ticks_per_second)" % [
				Engine.physics_ticks_per_second, sim.TickRateHz])
	if sim != null and vale != null:
		sim.Obstacles = vale.Obstacles   # garage + sheds now; trees and hedges join when the scenery is built
	if use_sim_physics:
		ffb = Game.ffb
		sim.Ffb = ffb
		_apply_garage_at_load()
	timer = LapTimer.new(track)
	if vale != null:
		tt = TimeTrial.new(timer, TT_COURSE_ID)
		_update_tt_setup()
		_load_reference()
	ffb_panel = FfbPanel.new()
	ffb_panel.ffb = ffb
	hud.add_child(ffb_panel)
	if sim != null:
		ffb_panel.set_car_lock(sim.SteeringWheelLockDeg)
		hud.set_rev_limit(sim.RevLimitRpm)
	hud.set_banner(SIM_BANNER % sim.TestValueCount if use_sim_physics else STANDIN_BANNER)
	# >>> car model + cameras (godot-developer, 2026-12-18)
	if sim != null:
		(car_visual as Mx5Car).set_look(Game.car_look())
		(car_visual as Mx5Car).configure_from_sim(sim)
	if _selftest:
		rig.persist = false   # the self-test never changes the saved camera
	# <<< car model + cameras
	_apply_profile()
	Input.joy_connection_changed.connect(func(_id: int, _connected: bool) -> void: _apply_profile())
	rig.camera_changed.connect(hud.set_camera_name)
	hud.set_camera_name(rig.active_camera_name())
	if vale != null and not _selftest and bool(Game.settings.get_value("graphics", "scenery")):
		_progress(0.8, "Trees and hedges")
		await get_tree().process_frame
		var sc := ValeScenery.new()
		sc.name = "Scenery"
		add_child(sc)
		sc.foliage = String(Game.settings.get_value("graphics", "foliage"))
		sc.build(roads, sim, vale.WorldData(), vale.Obstacles, vale)
	_progress(0.92, "Minimap")
	_setup_minimap()
	Game.settings.apply_scene(get_tree())
	Game.settings_changed.connect(_on_settings_changed)
	reset_to_grid()
	if _mode == "time_trial" and vale != null:
		_spawn_vale("tt")
	_show_controls_hint()
	_update_setup_badge()
	# Dev options for screenshots: -- --camera=Cockpit --spawn-s=1900
	var spawned := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--camera="):
			# >>> car model + cameras: dev option, never overwrites the saved camera
			rig.persist = false
			rig.select(maxi(rig.index_of(a.trim_prefix("--camera=")), 0))
			# <<< car model + cameras
		elif a.begins_with("--spawn=") and vale != null:
			_spawn_vale(a.trim_prefix("--spawn="))
			spawned = true
		elif a == "--perf":
			_print_perf.call_deferred()
		elif a.begins_with("--shot-still="):
			_still_and_quit.call_deferred(a.trim_prefix("--shot-still="))
		elif a.begins_with("--topcam="):
			_top_camera(a.trim_prefix("--topcam="))
		elif a.begins_with("--spawn-s="):
			var i := _index_at_s(fposmod(float(a.trim_prefix("--spawn-s=")), track.length))
			_place(track.points[i], track.tangents[i])
			spawned = true
		elif a == "--ffb-panel":
			ffb_panel.toggle.call_deferred()
		elif a.begins_with("--shot="):
			# Known trap (fixed 2026-12-19): from the Vale garage spawn the 4 s gentle-left drive hit the
			# workshop. Without an explicit spawn, --shot now starts on bowl lane 3 (open road ahead).
			if vale != null and not spawned:
				_spawn_vale("bowl")
			_screenshot_and_quit.call_deferred(a.trim_prefix("--shot="))
	_progress(1.0, "Ready")
	_ready_done = true
	Game.drive_ready(self)
	if _selftest:
		_run_selftest.call_deferred()


## Dev: `-- --shot=C:/path/file.png` drives gently left for 4 s, saves the window and quits.
func _screenshot_and_quit(path: String) -> void:
	Input.action_press(&"throttle")
	await get_tree().create_timer(2.5).timeout
	Input.action_press(&"steer_left")
	await get_tree().create_timer(0.15).timeout
	Input.action_release(&"steer_left")
	await get_tree().create_timer(1.5).timeout
	# car model + cameras: frame time and primitives for the report
	print("camera %s at car-local %s: %.2f ms/frame (%.0f fps), %d primitives in frame" % [rig.active_camera_name(),
		car_visual.global_transform.affine_inverse() * rig.active_camera().global_position,
		1000.0 / maxf(Engine.get_frames_per_second(), 1.0), Engine.get_frames_per_second(),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	get_viewport().get_texture().get_image().save_png(path)
	print("screenshot saved: " + path)
	get_tree().quit()


func _physics_process(delta: float) -> void:
	if not _ready_done or timer == null or not use_sim_physics or paused:
		return
	_controls = mapper.update(delta)
	var shift := 1 if _controls.gear_up else (-1 if _controls.gear_down else 0)
	previous = current
	car.on_grass = not _on_asphalt(current.position)   # shown on the HUD only: stage 1 has one grip level
	sim.StepTick(_controls, shift)
	current = VehicleState.new()
	sim.FillState(current)
	timer.step(delta, current.position)
	if tt != null:
		tt.observe(delta)
		_record_trace()
	timer.write_into(current)
	if vale != null:
		vale.UpdateTriggers(current.position)
		_garage_stop_check(delta)


func _process(delta: float) -> void:
	if not _ready_done or timer == null:
		return
	if not _selftest:
		var menu := Game.menu_open()
		for cmd: StringName in mapper.poll_commands():
			if menu:
				if cmd == &"pause":
					Game.toggle_pause()
			elif not _menu_was_open:   # the press that closed a menu is not also a driving command
				run_command(cmd)
		_menu_was_open = menu
		rig.look(mapper.command_held(&"look_left"), mapper.command_held(&"look_right"), mapper.command_held(&"look_back"))
	if ffb != null:
		hud.apply_ffb(ffb.GetHistory(), ffb.GetRequestedHistory(), ffb.MaxOutput, ffb.ClipFraction(), _ffb_text())
	if use_sim_physics:
		alpha = 1.0 if paused else Engine.get_physics_interpolation_fraction()
		display_state = VehicleState.interpolate(previous, current, alpha)
		car_visual.apply_state(display_state)
		(car_visual as Mx5Car).set_brake(_controls.brake)   # car model: brake lights
		hud.apply_state(display_state)
		hud.apply_controls(_controls)
		if hud.debug_box.visible:
			hud.set_status(_status_text())
		_update_timing_hud()
		_update_minimap()
		return
	var c := mapper.update(delta)
	if c.gear_up:
		_pending_shift = 1
	elif c.gear_down:
		_pending_shift = -1
	accumulator += delta
	var steps := 0
	while accumulator >= fixed_dt and steps < max_steps_per_frame:
		_tick(c)
		accumulator -= fixed_dt
		steps += 1
	if steps == max_steps_per_frame:
		accumulator = minf(accumulator, fixed_dt)
	alpha = accumulator / fixed_dt
	display_state = VehicleState.interpolate(previous, current, alpha)
	car_visual.apply_state(display_state)
	hud.apply_state(display_state)
	hud.apply_controls(c)
	hud.set_status(_status_text())


## One fixed step: stand-in car, then timing. `c` is held for the whole frame.
func _tick(c: VehicleControls) -> void:
	previous = current
	car.on_grass = not _on_asphalt(current.position)
	car.step(fixed_dt, c, _pending_shift)
	_pending_shift = 0
	current = car.get_state()
	timer.step(fixed_dt, current.position)
	timer.write_into(current)


func _unhandled_input(event: InputEvent) -> void:
	if not _ready_done or Game.menu_open():
		return
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		if event.is_action_pressed(&"debug_next_profile"):
			mapper.cycle_profile()
		return
	var code := int(k.physical_keycode)
	if event.is_action_pressed(&"debug_next_profile"):
		mapper.cycle_profile()
		_show_controls_hint()
		return
	if event.is_action_pressed(&"debug_reload_controls"):
		reload_controls()
		return
	if code >= KEY_1 and code <= KEY_5 and code - KEY_1 < rig.cameras.size():
		rig.select(code - KEY_1)
		return
	if code == KEY_F2:
		var next: String = CIRCUIT_ORDER[(CIRCUIT_ORDER.find(circuit) + 1) % CIRCUIT_ORDER.size()]
		Game.start_drive(next, "drive")
		return
	if code == KEY_B and vale != null:
		_spawn_vale("bowl")
		return
	var cmd := Game.settings.command_for_key(code)
	match cmd:
		"pause", "pause_alt":
			run_command(&"pause")
		"":
			pass
		_:
			run_command(StringName(cmd))


## One game command (from a key or the active profile's buttons).
func run_command(cmd: StringName) -> void:
	match cmd:
		&"camera_next":
			rig.cycle()
		&"reset_car":
			reset_to_road()
		&"restart_lap":
			restart_lap()
		&"test_pad":
			if _circuit.pad:
				reset_to_pad()
			elif vale != null:
				_spawn_vale("tt")
		&"pause":
			if _selftest:
				set_paused(not paused)
			else:
				Game.toggle_pause()
		&"ffb_settings":
			ffb_panel.toggle()
		&"garage":
			if not _selftest:
				Game.open_garage("drive")
		&"screenshot":
			Game.screenshot()
		&"debug_overlay":
			hud.toggle_debug()
		&"look_minimap_zoom":
			_minimap_far = not _minimap_far
			_setup_minimap()
		&"next_profile":
			mapper.cycle_profile()
			_show_controls_hint()
		&"next_map":
			Game.start_drive(CIRCUIT_ORDER[(CIRCUIT_ORDER.find(circuit) + 1) % CIRCUIT_ORDER.size()], "drive")


func set_paused(on: bool) -> void:
	paused = on
	if ffb != null:
		ffb.Paused = on


func reload_controls() -> void:
	if not _selftest:
		mapper.config_path = ControlsStore.config_path()
	mapper.load_config()
	_apply_profile()
	_show_controls_hint()


func _on_settings_changed() -> void:
	hud.settings_changed()
	_setup_minimap()
	start_profile = String(Game.settings.get_value("controls", "profile"))
	_apply_profile()
	if ghost != null and not bool(Game.settings.get_value("gameplay", "ghost")):
		ghost.visible = false


func _ffb_text() -> String:
	return "FFB %+.0f%%  gain %.0f%%  car wheel %+.2f N m  | %s" % [
		100.0 * ffb.Command, 100.0 * ffb.Gain, ffb.LastTorqueNm, ffb.DeviceStatus]


func _pick_profile() -> String:
	if start_profile != "auto" and start_profile != "":
		return start_profile
	for id: int in Input.get_connected_joypads():
		for part: String in WHEEL_NAMES:
			if Input.get_joy_name(id).contains(part):
				return "wheel"
	return "gamepad"


func _apply_profile() -> void:
	var want := _pick_profile()
	if not mapper.set_profile(want):
		push_warning("Controls profile '%s' not found; using '%s'" % [want, mapper.config.active_profile])
	if sim != null:
		sim.WheelMapping = mapper.config.active_profile == "wheel"


## Bottom-left hint for the controls profile in use: its game buttons and the main keys.
func _show_controls_hint() -> void:
	if _selftest or mapper.config == null or not mapper.config.is_valid():
		return
	var p := mapper.config.active()
	var parts := PackedStringArray()
	var names := {&"pause": "pause", &"reset_car": "reset", &"restart_lap": "restart lap", &"camera_next": "camera", &"garage": "garage", &"screenshot": "screenshot"}
	for cmd: StringName in names:
		var bs := p.command_bindings(cmd)
		if not bs.is_empty() and bs[0].kind == InputBinding.Kind.JOY_BUTTON:
			parts.append("%s %s" % [_button_name(bs[0].index), names[cmd]])
	var keys := "%s pause · %s reset · %s restart lap · %s camera · %s garage" % [OS.get_keycode_string(Game.settings.key("pause")),
		OS.get_keycode_string(Game.settings.key("reset_car")), OS.get_keycode_string(Game.settings.key("restart_lap")),
		OS.get_keycode_string(Game.settings.key("camera_next")), OS.get_keycode_string(Game.settings.key("garage"))]
	var text := "Controls: %s" % mapper.config.active_profile.capitalize()
	if not parts.is_empty():
		text += "   " + " · ".join(parts)
	hud.show_hint(text + "\nKeys: " + keys, 12.0)


static func _button_name(i: int) -> String:
	return {11: "D-pad up", 12: "D-pad down", 13: "D-pad left", 14: "D-pad right"}.get(i, "button %d" % i)


func reset_to_grid() -> void:
	if vale != null:
		_spawn_vale("carpark")
		return
	var i := _index_at_s(track.length - float(_circuit.grid_before))
	_place(track.points[i], track.tangents[i])


## Puts the car back on the nearest road point, facing along the road (Vale: the direction
## closest to the car's heading, one-way roads their own way; circuits: the race direction).
func reset_to_road() -> void:
	var fwd := -Basis(current.orientation).z
	if roads != null:
		var r := roads.nearest(current.position, fwd, sim)
		if not r.is_empty():
			_place(r.pos, r.forward)
			return
	var i := track.nearest_index(current.position)
	_place(track.points[i], track.tangents[i])


## Restart: time trial -> the start box (re-arms); free drive -> the start (Vale car park / circuit grid).
func restart_lap() -> void:
	if vale != null and _mode == "time_trial":
		_spawn_vale("tt")
		hud.show_message("Restart: drive through the start box", 2.5)
	else:
		reset_to_grid()


func reset_to_pad() -> void:
	_place(pad.spawn_position, Vector3.FORWARD)


func _place(at: Vector3, forward: Vector3) -> void:
	_place_yaw(at, atan2(-forward.x, -forward.z))


## Vale spawn points: "carpark" (central car park, the start of a free drive), "garage" (apron), "tt" (time-trial start box), "bowl" (lane 3), "pad" (round pad).
func _spawn_vale(where: String) -> void:
	var sp: Array = vale.SpawnTimeTrial() if where == "tt" else (vale.SpawnBowl() if where == "bowl" else (vale.SpawnCarPark() if where == "carpark" else vale.SpawnGarage()))
	if where == "pad":
		var pd: Dictionary = vale.WorldData().get("pad", {})
		var c: Array = pd.get("centre_xy", [0, 0])
		sp = [Vector3(-float(c[1]), 0.0, -float(c[0])), 0.0]
	_place_yaw(sp[0], sp[1])


func _place_yaw(at: Vector3, yaw: float) -> void:
	if tt != null:
		tt.on_reset()
	_rec_on = false
	if use_sim_physics:
		sim.ResetCar(at, yaw)
		current = VehicleState.new()
		sim.FillState(current)
	else:
		car.reset(at, yaw)
		current = car.get_state()
	timer.reset(current.position)
	timer.write_into(current)
	previous = current.copy()
	display_state = current
	accumulator = 0.0
	_pending_shift = 0


# ------------------------------------------------------------------ teleport --

## Named places for the pause menu: [{id, title}].
func teleport_targets() -> Array:
	var out: Array = []
	if vale != null:
		out.append({"id": "carpark", "title": "Car park (start)"})
		out.append({"id": "garage", "title": "Garage (workshop apron)"})
		out.append({"id": "tt", "title": "Time-trial start box"})
		out.append({"id": "bowl", "title": "Vale Bowl (lane 3)"})
		out.append({"id": "pad", "title": "Round Pad"})
		var routes: Dictionary = vale.WorldData().get("routes", {})
		for rid: String in routes:
			out.append({"id": "route:" + rid, "title": String(routes[rid].get("name", rid))})
	else:
		out.append({"id": "grid", "title": "Start line"})
		if _circuit.pad:
			out.append({"id": "testpad", "title": "Test pad"})
	return out


func teleport(id: String) -> void:
	if id == "grid":
		reset_to_grid()
	elif id == "testpad":
		reset_to_pad()
	elif id.begins_with("route:") and roads != null:
		var r: Dictionary = (vale.WorldData().get("routes", {}) as Dictionary).get(id.trim_prefix("route:"), {})
		var first: Array = (r.get("roads", []) as Array)[0] if not (r.get("roads", []) as Array).is_empty() else []
		if not first.is_empty():
			var st := roads.road_start(String(first[0]), String(first[1]))
			if not st.is_empty():
				_place(st.pos, st.forward)
				hud.show_message(String(r.get("name", "")), 2.5)
	elif vale != null:
		_spawn_vale(id)


# -------------------------------------------------------------------- garage --

## In-game garage changes only when the car is stopped in the Vale garage bay.
func can_apply_garage() -> bool:
	return vale != null and vale.InGarageBay and current != null and current.speed < 0.5


## Rebuilds the car from Game.garage_selection. Not in the bay: moves the car to the garage (Vale) or the start.
func apply_garage() -> String:
	if sim == null:
		return "no sim"
	var here := can_apply_garage()
	var err: String = Game.garage.ApplyTo(sim, Game.garage_selection)
	if err != "":
		return err
	(car_visual as Mx5Car).set_look(Game.car_look())
	(car_visual as Mx5Car).configure_from_sim(sim)
	hud.set_rev_limit(sim.RevLimitRpm)
	_update_tt_setup()
	_update_setup_badge()
	if here:
		_place_yaw(current.position, Basis(current.orientation).get_euler().y)
	else:
		reset_to_grid()
	return ""


func _apply_garage_at_load() -> void:
	if not Game.garage_ok:
		return
	var sel := Game.garage_selection
	if bool(Game.garage_info.get("modified", false)) or String(sel.get("base", "cup_2026")) != "cup_2026":
		var err: String = Game.garage.ApplyTo(sim, sel)
		if err != "":
			push_error("Garage setup not applied: " + err)
			Game.toast("Garage setup not applied: " + err, 5.0, Ui.BAD)


func _update_tt_setup() -> void:
	if tt != null and Game.garage_ok:
		tt.setup_id = String(Game.garage_info.get("setup_id", "base"))
		tt.setup_name = Game.setup_name()


func _update_setup_badge() -> void:
	var flag := String(Game.garage_info.get("hud_flag", ""))
	hud.set_setup(("%s · %s" % [String(Game.garage_info.get("badge", "")), flag]) if flag != "" else "")


func _on_garage_entered() -> void:
	_garage_shown = false
	_in_bay_still = 0.0
	hud.show_message("Garage bay: stop here to open the garage", 3.0)


func _on_garage_exited() -> void:
	_garage_shown = false
	hud.show_message("", 0.0)


func _garage_stop_check(delta: float) -> void:
	if _selftest or _garage_shown or not vale.InGarageBay:
		return
	_in_bay_still = _in_bay_still + delta if current.speed < 0.3 else 0.0
	if _in_bay_still >= GARAGE_STOP_S:
		_garage_shown = true
		Game.open_garage.call_deferred("drive")


func _on_asphalt(p: Vector3) -> bool:
	if vale != null and sim != null:
		return sim.FieldSurfaceAt(p) != 1
	if pad.contains(p):
		return true
	return timer.index >= 0 and track.is_on_track(p, timer.index)


func _status_text() -> String:
	var pads := Input.get_connected_joypads()
	var pad_name := Input.get_joy_name(pads[0]) if not pads.is_empty() else "no gamepad found (keyboard works)"
	var surface := "asphalt" if not car.on_grass else ("GRASS (same grip in sim stage 1)" if use_sim_physics else "GRASS")
	var lap := "lap valid" if timer.lap_valid else "LAP INVALID"
	if not timer.near_track:
		lap = "off circuit (not timing)"
	var best := Hud.format_time(timer.best_lap_time) if timer.best_lap_time >= 0.0 else "--"
	var text := "Controller: %s | profile: %s\nCircuit: %s | Surface: %s | %s | best %s\nSetup: %s (%s)" % [
		pad_name, mapper.config.active_profile, track.name, surface, lap, best, Game.setup_name(), String(Game.garage_info.get("setup_id", "base"))]
	if sim != null and vale != null:
		text += " | wheels on %s" % ", ".join(PackedStringArray(sim.WheelSurfaceNames()))
	if tt != null:
		text += "\n" + _tt_text()
	if _attribution != "":
		text += "\nTerrain: " + _attribution
	if ffb != null:
		text += "\nFFB latency " + ffb.LatencyText()
	return text


func _on_time_trial_start() -> void:
	if tt != null:
		tt.arm()
		hud.show_message("TIME TRIAL ARMED - cross the start line", 3.0)


func _tt_text() -> String:
	var best_s := Hud.format_time(tt.best_lap_time) if tt.best_lap_time > 0.0 else "--"
	var last := Hud.format_time(timer.last_lap_time) if timer.last_lap_time > 0.0 and tt.recorded_laps > 0 else "--"
	var deltas := ""
	for k in tt.last_sector_deltas.size():
		deltas += "  S%d %+.2f" % [k + 1, tt.last_sector_deltas[k]]
	var state := "ARMED" if tt.armed else "not armed (T = start box)"
	var cur := Hud.format_time(timer.lap_time) if tt.armed and timer.lap_number > 0 else "--"
	return "Time trial: %s | lap %s | last %s | best %s%s" % [state, cur, last, best_s, deltas]


# --------------------------------------------------------- time-trial live UI --

func _load_reference() -> void:
	_ref = {}
	if FileAccess.file_exists(TT_REFERENCE) and not _selftest:
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(TT_REFERENCE))
		if d is Dictionary and (d as Dictionary).has(TT_COURSE_ID):
			_ref = d[TT_COURSE_ID]
	# Stale (its lap was deleted from the log): drop it.
	if not _ref.is_empty() and (tt.best_lap_time < 0.0 or float(_ref.get("lap_time", 0.0)) < tt.best_lap_time - 0.002):
		_ref = {}
	_refresh_best_sectors()
	_seen_recorded = tt.recorded_laps


func _refresh_best_sectors() -> void:
	var b := TimeTrial.best_lap(TT_COURSE_ID, tt.path)
	_best_lap_sectors = b.get("sector_times_s", []) if not b.is_empty() else []
	_best_sectors = TimeTrial.best_sectors(TT_COURSE_ID, tt.path)


## Per physics tick: time-at-distance trace (every 5 m) and ghost samples (10 Hz) of an armed lap.
func _record_trace() -> void:
	if timer.lap_number != _rec_lap:
		_rec_lap = timer.lap_number
		_rec_on = tt.armed and timer.lap_number > 0
		_rec_s = PackedFloat32Array()
		_rec_t = PackedFloat32Array()
		_rec_ghost = []
		_rec_next_ghost = 0.0
	if tt.recorded_laps != _seen_recorded:
		_seen_recorded = tt.recorded_laps
		_on_lap_recorded()
	if not _rec_on or timer.index < 0:
		return
	var s := track.s_values[timer.index]
	if _rec_s.is_empty() or (s > _rec_s[_rec_s.size() - 1] + 5.0 and s < _rec_s[_rec_s.size() - 1] + 200.0):
		_rec_s.append(s)
		_rec_t.append(timer.lap_time)
	if timer.lap_time >= _rec_next_ghost:
		_rec_next_ghost += 0.1
		var q: Quaternion = current.orientation
		_rec_ghost.append([snappedf(current.position.x, 0.01), snappedf(current.position.y, 0.01), snappedf(current.position.z, 0.01),
			snappedf(q.x, 0.0001), snappedf(q.y, 0.0001), snappedf(q.z, 0.0001), snappedf(q.w, 0.0001)])


## A lap was just saved by TimeTrial: end-of-lap panel; new best -> new reference/ghost.
func _on_lap_recorded() -> void:
	var l := tt.last_lap
	if l.is_empty():
		return
	var lap_time := float(l.lap_time_s)
	var valid := bool(l.valid)
	var new_best := valid and (_ref.is_empty() or lap_time < float(_ref.get("lap_time", INF)))
	var lines: Array = []
	lines.append(["NEW BEST LAP" if new_best else ("LAP COMPLETE" if valid else "LAP INVALID"), 22, Ui.BEST if new_best else (Ui.TEXT if valid else Ui.BAD)])
	lines.append([Hud.format_time(lap_time), 44, Ui.BEST if new_best else Ui.TEXT])
	if not valid:
		lines.append([String(ResultsScreen.REASONS.get(String(l.invalid_reason), String(l.invalid_reason))), 18, Ui.BAD])
	var secs: Array = l.get("sector_times_s", [])
	var sl := PackedStringArray()
	for k in secs.size():
		var d := ""
		if k < tt.last_sector_deltas.size():
			d = " (%+.2f)" % tt.last_sector_deltas[k]
		sl.append("S%d %.2f%s" % [k + 1, float(secs[k]), d])
	lines.append(["   ".join(sl), 17, Ui.DIM])
	if not _ref.is_empty() and valid and not new_best:
		lines.append(["%+.3f to best" % (lap_time - float(_ref.lap_time)), 18, Ui.BAD])
	lines.append(["Setup: " + tt.setup_name, 15, Ui.DIM])
	hud.show_lap_panel(lines, 6.0)
	Game.toast("Lap saved: %s%s" % [Hud.format_time(lap_time), "" if valid else " (invalid)"])
	if new_best and _rec_s.size() > 10:
		_ref = {"lap_time": lap_time, "setup_id": tt.setup_id, "s": Array(_rec_s), "t": Array(_rec_t), "ghost": _rec_ghost.duplicate()}
		if not _selftest:
			var all: Dictionary = {}
			if FileAccess.file_exists(TT_REFERENCE):
				var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(TT_REFERENCE))
				if d is Dictionary:
					all = d
			all[TT_COURSE_ID] = _ref
			var f := FileAccess.open(TT_REFERENCE, FileAccess.WRITE)
			if f != null:
				f.store_string(JSON.stringify(all))
	_refresh_best_sectors()


## Reference lap time at course distance s (linear between samples), NAN without one.
func _ref_time_at(s: float) -> float:
	var ss: Array = _ref.get("s", [])
	var ts: Array = _ref.get("t", [])
	if ss.size() < 2:
		return NAN
	var lo := 0
	var hi := ss.size() - 1
	if s <= float(ss[0]):
		return float(ts[0])
	if s >= float(ss[hi]):
		return float(ts[hi])
	while hi - lo > 1:
		var mid := (lo + hi) / 2
		if float(ss[mid]) <= s:
			lo = mid
		else:
			hi = mid
	var f := (s - float(ss[lo])) / maxf(float(ss[hi]) - float(ss[lo]), 1e-6)
	return lerpf(float(ts[lo]), float(ts[hi]), f)


func _update_timing_hud() -> void:
	if tt == null:
		hud.set_timing(NAN, [], timer.best_lap_time, "")
		return
	var lapping := tt.armed and timer.lap_number > 0 and _rec_on
	var delta := NAN
	if lapping and timer.index >= 0 and not _ref.is_empty():
		delta = timer.lap_time - _ref_time_at(track.s_values[timer.index])
	var cells: Array = []
	if lapping:
		var done := tt._sectors_so_far(timer.lap_time, false)
		for k in 3:
			if k < done.size():
				var t := done[k]
				var col := Ui.WARN
				if k < _best_sectors.size() and t < _best_sectors[k]:
					col = Ui.BEST
				elif k < _best_lap_sectors.size() and t < float(_best_lap_sectors[k]):
					col = Ui.GOOD
				cells.append([t, col])
			else:
				cells.append([0.0, Ui.DIM])
	var state := ""
	if _mode == "time_trial" or tt.armed:
		if not tt.armed:
			state = "Time trial: drive into the yellow start box (%s restart)" % OS.get_keycode_string(Game.settings.key("restart_lap"))
		elif timer.lap_number <= 0 or not _rec_on:
			state = "ARMED: cross the start line"
		else:
			state = "Time trial  ·  lap %d recorded" % tt.recorded_laps if tt.recorded_laps > 0 else "Time trial"
	hud.set_timing(delta, cells, tt.best_lap_time, state)
	_update_ghost(lapping)


func _update_ghost(lapping: bool) -> void:
	var g: Array = _ref.get("ghost", [])
	var want := lapping and g.size() > 2 and bool(Game.settings.get_value("gameplay", "ghost")) and not _selftest
	if not want:
		if ghost != null:
			ghost.visible = false
		return
	if ghost == null:
		ghost = CarScene.instantiate()
		ghost.name = "Ghost"
		add_child(ghost)
		if sim != null:
			(ghost as Mx5Car).set_look(Game.car_look())
			(ghost as Mx5Car).configure_from_sim(sim)
		_make_ghost_look(ghost)
	ghost.visible = true
	var x := timer.lap_time / 0.1
	var i := clampi(int(x), 0, g.size() - 2)
	var f := clampf(x - i, 0.0, 1.0)
	var a: Array = g[i]
	var b: Array = g[i + 1]
	var st := VehicleState.new()
	st.position = Vector3(a[0], a[1], a[2]).lerp(Vector3(b[0], b[1], b[2]), f)
	st.orientation = Quaternion(a[3], a[4], a[5], a[6]).normalized().slerp(Quaternion(b[3], b[4], b[5], b[6]).normalized(), f)
	(ghost as Mx5Car).apply_state(st)


static func _make_ghost_look(n: Node) -> void:
	for c in n.get_children():
		if c is GeometryInstance3D:
			(c as GeometryInstance3D).transparency = 0.65
			(c as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_make_ghost_look(c)


func ghost_position() -> Vector3:
	return ghost.global_position if ghost != null and ghost.visible else Vector3.INF


# ------------------------------------------------------------------- minimap --

func _setup_minimap() -> void:
	var on := Game.settings.hud_on("minimap")
	hud.minimap.visible = on
	if not on:
		return
	var lines: Array = []
	var across := 1100.0
	if roads != null:
		lines = roads.minimap_lines()
		var c := PackedVector2Array()
		for p in track.points:
			c.append(Vector2(p.x, p.z))
		lines.append([c, 7.0, Color(1.0, 0.78, 0.25, 0.9)])   # time-trial course on top
		across = 2600.0 if _minimap_far else 1100.0
	else:
		var c := PackedVector2Array()
		for p in track.points:
			c.append(Vector2(p.x, p.z))
		if track.points.size() > 0:
			c.append(Vector2(track.points[0].x, track.points[0].z))
		lines.append([c, 8.0 if circuit == "mini" else 14.0, Color(0.85, 0.87, 0.9, 0.9)])
		across = (240.0 if circuit == "mini" else 1000.0) * (2.5 if _minimap_far else 1.0)
	hud.minimap.rotate_with_car = bool(Game.settings.data.get("minimap_rotate", true))
	hud.minimap.set_lines(lines, across)


func _update_minimap() -> void:
	if hud.minimap.visible and display_state != null:
		hud.minimap.set_car(display_state.position, Basis(display_state.orientation).get_euler().y, ghost_position())


## Dev: `-- --shot-still=C:/path.png` waits 3 s (car at rest), saves the window and quits.
func _still_and_quit(path: String) -> void:
	await get_tree().create_timer(3.0).timeout
	get_viewport().get_texture().get_image().save_png(path)
	print("screenshot saved: " + path)
	get_tree().quit()


## Dev: `-- --topcam=x,y,height,look_x,look_y` (ISO metres) adds a fixed camera for overview screenshots.
func _top_camera(spec: String) -> void:
	var v := spec.split_floats(",")
	var cam := Camera3D.new()
	cam.far = 4000.0
	add_child(cam)
	var at := TrackGeometry.iso_to_godot(Vector3(v[0], v[1], v[2]))
	var look := TrackGeometry.iso_to_godot(Vector3(v[3], v[4], 0.0))
	if sim != null and vale != null:
		look.y = sim.FieldHeightAt(look)
	cam.look_at_from_position(at, look)
	await get_tree().process_frame
	await get_tree().process_frame
	cam.make_current()
	hud.visible = false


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
		_process(1.0 / 60.0)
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
		(", world triangles %d (terrain near LOD %d), roads %d" % [vale.TriangleCount, vale.TerrainTriangleCount, vale.RoadCount]) if vale != null else ""])
	get_tree().quit()


func _index_at_s(s: float) -> int:
	var best := 0
	for i in track.size():
		if absf(track.s_values[i] - s) < absf(track.s_values[best] - s):
			best = i
	return best


## Trackside camera mounts every ~70 m, 14 m outside the right-hand edge.
func _replay_mounts() -> PackedVector3Array:
	var out := PackedVector3Array()
	var step := maxi(1, int(70.0 / (track.length / track.size())))
	for i in range(0, track.size(), step):
		out.append(track.points[i] - track.left_normal(i) * (track.half_width_right[i] + 14.0) + Vector3.UP * 3.0)
	return out


static func _key(e: InputEvent, code: Key) -> bool:
	var k := e as InputEventKey
	return k != null and k.pressed and not k.echo and k.physical_keycode == code



# ---------------------------------------------------------------- self-test --

var _failures := PackedStringArray()


func _check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		_failures.append(what)


## Waits n physics ticks and n rendered frames (sim input is sampled per physics tick).
func _frames(n: int) -> void:
	for k in n:
		await get_tree().physics_frame
		await get_tree().process_frame


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _run_selftest() -> void:
	_check(track.is_valid() and track.size() > 100, "track loaded (%d samples, %.1f m)" % [track.size(), track.length])
	_check(track_builder.get_child_count() >= 5, "road mesh and markings built")
	_check(_on_asphalt(current.position), "grid spawn is on the road")
	_check(rig.cameras.size() == 5, "5 cameras (Driver, Bonnet, Chase, FarChase, Replay)")   # car model + cameras
	if use_sim_physics:
		var ax: String = SimAdapter.AxisSelfCheck()
		_check(ax == "", "T-AX-1..3 axis conversion checks %s" % ax)
		_check(Engine.physics_ticks_per_second == sim.TickRateHz, "physics tick %d Hz = sim tick" % Engine.physics_ticks_per_second)

	# Through the real input path: keyboard actions -> InputMapper -> stand-in.
	var x0 := current.position
	Input.action_press(&"throttle")
	await _wait(1.5)
	_check(current.speed > 2.0, "throttle action accelerates the car (%.1f m/s)" % current.speed)
	_check(current.position.distance_to(x0) > 1.0, "car moved forward")
	var g0 := current.gear
	Input.action_press(&"gear_up")
	await _frames(3)
	Input.action_release(&"gear_up")
	await _frames(3)
	await _wait(0.15)   # sim: shift takes 0.06 s (DB) before the new gear engages
	_check(current.gear == g0 + 1, "gear_up press shifts once (%d -> %d)" % [g0, current.gear])
	var yaw0 := current.orientation.get_euler().y
	Input.action_press(&"steer_left")
	await _wait(0.5)
	if use_sim_physics:
		_check_ffb_while_steering_left()
	Input.action_release(&"steer_left")
	_check(current.orientation.get_euler().y > yaw0, "steer_left turns the car left")
	if use_sim_physics:
		_check_wheels_follow_sim()   # car model + cameras
	Input.action_release(&"throttle")
	Input.action_press(&"brake")
	await _wait(2.5)
	Input.action_release(&"brake")
	_check(current.speed < 0.5, "brake stops the car (%.2f m/s)" % current.speed)
	_check(hud.input_box.get_parent().visible, "HUD input panel shown")

	# Reset buttons through _unhandled_input.
	var ev := InputEventKey.new()
	ev.physical_keycode = PAD_KEY
	ev.pressed = true
	Input.parse_input_event(ev)
	await _frames(3)
	_check(pad.contains(current.position), "T teleports to the test pad")
	_check_commands()
	await _frames(3)
	_check(track.is_on_track(current.position, track.nearest_index(current.position)), "reset_car command puts the car back on the road")
	await _check_menus_flow()
	if use_sim_physics:
		await _check_pause_and_lock()
	await _check_cameras()   # car model + cameras

	_autopilot_laps()
	if use_sim_physics:
		_autopilot_custom_lap()
		_check_reverse()
		_selftest_vale()
	_failures.append_array(Game.flow_failures)   # menus/flow checks run before this scene (Game.run_flow_selftest)
	print("SELFTEST %s (%d failures)" % ["PASSED" if _failures.is_empty() else "FAILED", _failures.size()])
	get_tree().quit(0 if _failures.is_empty() else 1)


# >>> menus, UI and QoL (godot-developer, 2026-12-19) -------------------------

## Reset to the nearest road, restart, teleports, HUD units, minimap, pause menu, garage rebuild.
func _check_menus_flow() -> void:
	# Reset to the road: off the track on the test pad -> back on the circuit facing the race direction.
	reset_to_pad()
	await _frames(2)
	run_command(&"reset_car")
	var i := track.nearest_index(current.position)
	var fwd := -Basis(current.orientation).z
	_check(track.is_on_track(current.position, i) and fwd.dot(track.tangents[i]) > 0.95,
		"reset_car: nearest road point, facing the race direction (heading dot %.3f)" % fwd.dot(track.tangents[i]))
	run_command(&"restart_lap")
	var g := _index_at_s(track.length - float(_circuit.grid_before))
	_check(current.position.distance_to(track.points[g]) < 1.0, "restart_lap (free drive) returns to the start")
	_check(teleport_targets().size() >= 1, "teleport targets listed (%d)" % teleport_targets().size())
	# HUD: units and elements.
	var st := VehicleState.new()
	st.speed = 44.704
	Game.settings.data.units = "mph"
	hud.apply_state(st)
	var mph_text := hud.speed_label.text
	Game.settings.data.units = "kmh"
	hud.apply_state(st)
	_check(mph_text.strip_edges() == "100 mph" and hud.speed_label.text.strip_edges() == "161 km/h", "HUD units: 44.704 m/s = '%s' / '%s'" % [mph_text, hud.speed_label.text])
	_check(hud.minimap.visible and hud.minimap._lines.size() >= 1, "minimap built (%d lines)" % hud.minimap._lines.size())
	_check(not hud.debug_box.visible, "debug overlay off by default")
	hud.toggle_debug()
	_check(hud.debug_box.visible, "F12 debug overlay toggles on")
	hud.toggle_debug()
	if use_sim_physics:
		_check(sim.RevLimitRpm > 1000.0 and is_equal_approx(hud.rev_limit_rpm, sim.RevLimitRpm), "shift lights use the car's rev limit from the sim (%.0f rpm)" % sim.RevLimitRpm)
		# Pause menu: stops the sim, FFB faded, resumes.
		var t0 := current.sim_time
		Game.open_pause()
		await _frames(6)
		_check(paused and Game.paused and Game.top_screen() is PauseMenu and current.sim_time == t0 and ffb.Gain == 0.0,
			"pause menu: sim stopped, FFB gain %.2f, menu shown" % ffb.Gain)
		Game.push_screen(TeleportMenu.new())
		await _frames(2)
		_check(Game.top_screen() is TeleportMenu, "teleport menu opens from the pause menu")
		Game.close_pause()
		await _frames(4)
		_check(not paused and Game.top_screen() == null and current.sim_time > t0, "resume: sim runs again")
		# Garage: a modified setup rebuilds the car (new Vehicle); the base car comes back the same.
		if Game.garage_ok:
			var base: Dictionary = Game.garage_selection.duplicate(true)
			var soft: Dictionary = base.duplicate(true)
			soft.options["front_arb"] = "soft"
			var err := Game.set_garage_selection(soft)
			var err2 := apply_garage()
			_check(err == "" and err2 == "" and tt == null, "garage: soft front ARB applied in the drive scene (%s%s)" % [err, err2])
			Input.action_press(&"throttle")
			await _wait(0.5)
			Input.action_release(&"throttle")
			_check(sim.StateFinite() and current.speed > 0.5, "garage: rebuilt car drives (%.2f m/s)" % current.speed)
			_check(String(Game.garage_info.hud_flag).begins_with("MODIFIED") and hud.setup_label.text.contains("MODIFIED"), "HUD shows '%s'" % hud.setup_label.text)
			# A lowered road car: drawn as built, with its wheels still on the simulated ones.
			var err3 := Game.set_garage_selection(Game.garage.Preset("road_fast"))
			var err4 := apply_garage()
			await _wait(0.5)
			var shown: Dictionary = (car_visual as Mx5Car).look
			_check(err3 == "" and err4 == "" and bool(shown.road) and float(shown.drop_front) < 0.0, "car on track is the lowered road car (%s%s)" % [err3, err4])
			_check_wheels_follow_sim()
			Game.set_garage_selection(base)
			apply_garage()
			_check(not bool(Game.garage_info.modified) and hud.setup_label.text == "", "garage: back to Cup-spec, HUD flag cleared")
			reset_to_grid()


# <<< menus, UI and QoL --------------------------------------------------------


# >>> car model + cameras (godot-developer, 2026-12-18) ----------------------

## Drawn wheel centres = the sim's wheel centres (corner point + travel + radius
## along body z, SimVehicleAdapter.WheelCentres) within 1 cm, on the exact (not
## interpolated) state, while driving and steering.
func _check_wheels_follow_sim() -> void:
	car_visual.apply_state(current)
	var sim_c: Array = sim.WheelCentres()
	var worst := 0.0
	for i in VehicleState.WHEEL_COUNT:
		worst = maxf(worst, (car_visual as Mx5Car).wheel_centre_global(i).distance_to(sim_c[i]))
	var travel := current.suspension_travel
	_check(worst < 0.01, "wheel meshes follow the sim wheel centres: worst %.2f mm (travel %+.1f/%+.1f/%+.1f/%+.1f mm, steer %.2f deg)" % [
		worst * 1000.0, travel[0] * 1000.0, travel[1] * 1000.0, travel[2] * 1000.0, travel[3] * 1000.0, rad_to_deg(current.steering_angle)])
	var fl := (car_visual as Mx5Car).get_node("WheelFL") as Node3D
	_check(is_equal_approx(fl.rotation.y, current.steering_angle), "front wheel mesh steers with the sim road-wheel angle")


## Every camera can be selected, renders, and is attached to the car (also
## after the car moves to the test pad and back).
func _check_cameras() -> void:
	var car := car_visual as Mx5Car
	for spot in 2:
		if spot == 1:
			reset_to_pad()
		for i in rig.cameras.size():
			rig.select(i)
			await _frames(3)
			var cam := rig.cameras[i]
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
	_check(rig.cameras[0] is CockpitCamera and (rig.cameras[0] as CockpitCamera).is_driver_view and is_equal_approx(rig.cameras[0].fov, CameraRig.DEFAULT_DRIVER_FOV) or CameraRig.fov_from_screen(rig.settings.get("screen", {})) > 0.0,
		"driver camera FOV %.1f deg (calculator or 60 deg default)" % rig.cameras[0].fov)
	_check(is_equal_approx(CameraRig.fov_from_screen({"diagonal_in": 27.0, "aspect_w": 16.0, "aspect_h": 9.0, "distance_cm": 60.0}), rad_to_deg(2.0 * atan(27.0 * 2.54 * 9.0 / sqrt(337.0) / 2.0 / 60.0))),
		"FOV calculator: 27 in 16:9 at 60 cm = %.1f deg vertical" % CameraRig.fov_from_screen({"diagonal_in": 27.0, "aspect_w": 16.0, "aspect_h": 9.0, "distance_cm": 60.0}))
	reset_to_grid()

# <<< car model + cameras ---------------------------------------------------


## Reverse through the adapter: 1 -> N -> R at a standstill, throttle drives the car backwards, dash and HUD read "R".
func _check_reverse() -> void:
	var s2: Node = SimAdapter.new()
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
		current.speed, sim.SteeringTorqueNm, ffb.Requested])
	_check(not ffb.DeviceOpen and ffb.Command == 0.0, "self-test never drives the wheel (device closed, command 0)")
	# Controlled check on a second car: ~20 m/s, small left steer, FFB node attached.
	var s2: Node = SimAdapter.new()
	s2.Setup()
	s2.ResetCar(Vector3.ZERO, 0.0)
	s2.Ffb = ffb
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
	var d: Dictionary = ffb.GetSettings()
	var expect := clampf(-t / float(d.full_scale_nm) * float(d.strength), -1.0, 1.0)
	print("INFO  FFB steering left 0.04 at %.1f m/s: T_sw %.3f N m, requested %+.4f (expected %+.4f), sent %+.4f, gain %.2f" % [
		st.speed, t, ffb.Requested, expect, ffb.Command, ffb.Gain])
	_check(t < 0.0, "T-STR-9 (headless): left turn gives restoring rim torque T_sw < 0 (%.3f N m)" % t)
	_check(ffb.Requested > 0.0, "T-STR-9 (headless): FFB command pushes the rim right, back to centre (%+.4f)" % ffb.Requested)
	_check(absf(ffb.Requested - expect) < 1e-3, "FFB magnitude = -T_sw / full_scale x strength (%+.4f vs %+.4f)" % [ffb.Requested, expect])
	s2.Ffb = null
	s2.free()


## Commands through the real controls config with fake devices (no hardware in the self-test).
func _check_commands() -> void:
	var saved := mapper.config.active_profile
	var fired := func(profile: String, pad_name: String, buttons: Array) -> Array[StringName]:
		mapper.set_profile(profile)
		var raw := RawInputState.new()
		var j := RawInputState.Joypad.new()
		j.id = 0
		j.name = pad_name
		j.buttons.resize(JOY_BUTTON_MAX)
		raw.joypads.append(j)
		mapper.commands_from(raw)   # all released: arm the edge detectors
		for b: int in buttons:
			j.buttons[b] = 1
		return mapper.commands_from(raw)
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
	mapper.set_profile(saved)
	run_command(&"reset_car")
	var cam0 := rig.active_index
	run_command(&"camera_next")
	_check(rig.active_index == (cam0 + 1) % rig.cameras.size(), "camera_next command cycles camera")


## Pause stops the sim and fades FFB; wheel lock mapping is 1:1 in angle.
func _check_pause_and_lock() -> void:
	var t0 := current.sim_time
	set_paused(true)
	await _frames(10)
	_check(current.sim_time == t0, "pause stops the sim (sim time %.4f s)" % current.sim_time)
	_check(ffb.Gain == 0.0, "FFB gain is zero while paused")
	set_paused(false)
	var s2: Node = SimAdapter.new()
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


## Drives the car model (sim or stand-in) round the track with a simple
## look-ahead steering rule (no rendering) to check the track, surface test and
## lap timer together.
func _autopilot_laps() -> void:
	var dt := 1.0 / 240.0 if use_sim_physics else fixed_dt
	var v := StandInVehicle.new()
	var s2: Node = null
	if use_sim_physics:
		s2 = SimAdapter.new()
		s2.Setup()
	var lt := LapTimer.new(track)
	var i0 := _index_at_s(track.length - float(_circuit.grid_before))
	var yaw0 := atan2(-track.tangents[i0].x, -track.tangents[i0].z)
	var st := VehicleState.new()
	if s2 != null:
		s2.ResetCar(track.points[i0], yaw0)
		s2.FillState(st)
	else:
		v.reset(track.points[i0], yaw0)
		st = v.get_state()
	lt.reset(st.position)
	var c := VehicleControls.new()
	var shift := 0
	var max_speed := 0.0
	for k in int(240.0 / dt):
		var idx := lt.index if lt.index >= 0 else track.nearest_index(st.position)
		var target := track.points[(idx + 12) % track.size()]
		var to := (target - st.position)
		var fwd := -Basis(st.orientation).z
		var err := atan2(fwd.cross(to).y, fwd.dot(to))   # + = target is to the left
		c.steering = clampf(-err * 2.5, -1.0, 1.0)
		var v_target := 14.0
		c.throttle = 1.0 if st.speed < v_target else 0.0
		c.brake = 0.3 if st.speed > v_target + 2.0 else 0.0
		shift = 1 if st.gear < 2 and st.engine_rpm > 6000.0 else 0
		if s2 != null:
			s2.StepTick(c, shift)
			s2.FillState(st)
		else:
			v.on_grass = not track.is_on_track(st.position, idx)
			v.step(dt, c, shift)
			st = v.get_state()
		max_speed = maxf(max_speed, st.speed)
		lt.step(dt, st.position)
		if lt.lap_number >= 3:
			break
	if s2 != null:
		s2.free()
	_check(lt.lap_number >= 3, "autopilot completes 2 timed laps (lap %d, top speed %.1f m/s)" % [lt.lap_number, max_speed])
	_check(lt.last_lap_time > 0.0, "last lap time recorded (%.3f s)" % lt.last_lap_time)
	_check(lt.last_lap_valid, "autopilot lap counted valid (stayed on track, all sectors)")
	var expected := track.length / 14.0
	_check(absf(lt.last_lap_time - expected) / expected < 0.25,
		"lap time plausible for ~14 m/s (%.1f s vs %.1f s)" % [lt.last_lap_time, expected])


## Headless autopilot lap of the custom circuit on the sim (no rendering): the
## sim road comes from the same CSV as the road mesh; the mesh height is
## recomputed from the geometry (TrackGeometry.mesh_height_at) to compare.
## Slow on purpose: speed from the curvature ahead, pure-pursuit steering.
func _autopilot_custom_lap() -> void:
	var cc: Dictionary = CIRCUITS.custom
	var t := TrackGeometry.load_files(cc.csv, cc.json)
	var s2: Node = SimAdapter.new()
	var ok: bool = s2.Setup() and s2.UseRoad(cc.csv)
	_check(ok and t.is_valid(), "custom circuit: sim road and geometry load from %s" % cc.csv)
	if not ok:
		s2.free()
		return
	var n := t.size()
	var ds := t.length / n
	var lt := LapTimer.new(t)
	var i0 := 0
	for i in n:
		if absf(t.s_values[i] - (t.length - float(cc.grid_before))) < absf(t.s_values[i0] - (t.length - float(cc.grid_before))):
			i0 = i
	s2.ResetCar(t.points[i0], atan2(-t.tangents[i0].x, -t.tangents[i0].z))
	var st := VehicleState.new()
	s2.FillState(st)
	lt.reset(st.position)
	# Horizontal curvature per sample.
	var kappa := PackedFloat32Array()
	kappa.resize(n)
	for i in n:
		var a := Vector2(t.tangents[i - 1].x, t.tangents[i - 1].z).normalized()
		var b := Vector2(t.tangents[(i + 1) % n].x, t.tangents[(i + 1) % n].z).normalized()
		kappa[i] = absf(a.angle_to(b)) / (2.0 * ds)
	var c := VehicleControls.new()
	var wheelbase: float = s2.WheelbaseM
	var lock: float = s2.SteerLockRad
	const A_LAT := 5.0      ## [m/s^2] autopilot cornering target (test-value tyres)
	const A_BRAKE := 4.0    ## [m/s^2] planning deceleration
	const V_MAX := 18.0     ## [m/s]
	var idx := i0
	var max_dh := 0.0
	var dh_samples := 0
	var off_road_ticks := 0
	var finite := true
	var max_speed := 0.0
	var ticks := 0
	var dt := 1.0 / 240.0
	while ticks < int(1500.0 / dt):
		idx = t.nearest_index(st.position, idx, 12)
		var v := st.speed
		# Target speed: allowed corner speeds ahead, reachable with A_BRAKE.
		var v_t := V_MAX
		var look := int((v * v / (2.0 * A_BRAKE) + 20.0) / ds)
		for k in look:
			var j := (idx + k) % n
			var v_c := sqrt(A_LAT / maxf(kappa[j], 1e-4))
			v_t = minf(v_t, sqrt(v_c * v_c + 2.0 * A_BRAKE * k * ds))
		c.throttle = clampf((v_t - v) * 0.5, 0.0, 1.0)
		c.brake = clampf((v - v_t) * 0.25, 0.0, 1.0)
		# Pure pursuit.
		var ld := clampf(0.4 * v + 4.0, 5.0, 14.0)
		var target := t.points[(idx + int(ld / ds)) % n]
		var to := target - st.position
		var fwd := -Basis(st.orientation).z
		var alpha := atan2(fwd.cross(to).y, fwd.dot(to))   # + = target to the left
		var delta := atan(2.0 * wheelbase * sin(alpha) / maxf(Vector2(to.x, to.z).length(), 1.0))
		c.steering = clampf(-delta / lock, -1.0, 1.0)
		var shift := 0
		if st.engine_rpm > 6500.0 and st.gear < 4:
			shift = 1
		elif st.engine_rpm < 2800.0 and st.gear > 1:
			shift = -1
		s2.StepTick(c, shift)
		s2.FillState(st)
		ticks += 1
		if not s2.StateFinite():
			finite = false
			break
		max_speed = maxf(max_speed, st.speed)
		var surf: PackedInt32Array = s2.WheelSurfaces()
		var contacts: PackedVector3Array = s2.WheelContacts()
		var any_off := false
		for w in 4:
			if surf[w] != 0:
				any_off = true
				continue
			var hm := t.mesh_height_at(contacts[w], idx)
			if not is_nan(hm):
				max_dh = maxf(max_dh, absf(contacts[w].y - hm))
				dh_samples += 1
		if any_off:
			off_road_ticks += 1
		lt.step(dt, st.position)
		if lt.lap_number >= 3:
			break
	s2.free()
	print("INFO  custom circuit autopilot: %d ticks (%.1f s sim), top speed %.1f m/s, lap %d, last lap %.2f s, wheel-off-road ticks %d" % [
		ticks, ticks * dt, max_speed, lt.lap_number, lt.last_lap_time, off_road_ticks])
	_check(finite, "custom circuit: no NaN/Inf in the sim state")
	_check(lt.lap_number >= 3 and lt.last_lap_time > 0.0, "custom circuit: autopilot completes a full timed lap (%.1f s, %.1f km)" % [lt.last_lap_time, t.length / 1000.0])
	_check(lt.last_lap_valid, "custom circuit: lap valid (car stayed on the road, all sectors)")
	_check(dh_samples > 0, "custom circuit: max |sim road height - road mesh| at the wheels %.4f m (%d samples)" % [max_dh, dh_samples])



# ------------------------------------------------------------ Vale self-test --

## Vale Proving Ground, headless: the world builds, triggers fire, and autopilot laps of
## the bowl (lane 3) and of the time-trial course run on the sim's drive surface with no
## NaN, no wheel on grass, sim/mesh height within 0.1 m; the timing gates log a lap.
func _selftest_vale() -> void:
	var vc: Dictionary = CIRCUITS.vale
	var w: Node3D = ValeWorldScript.new()
	add_child(w)
	var t0 := Time.get_ticks_msec()
	var ok: bool = w.Build(vc.world)
	_check(ok, "Vale: world builds (%d ms) %s" % [Time.get_ticks_msec() - t0, w.LoadError])
	if not ok:
		return
	_check(w.RoadCount >= 168, "Vale: %d road meshes (173 roads; the 3 bowl pieces are one annulus), %d triangles (terrain near LOD %d)" % [w.RoadCount, w.TriangleCount, w.TerrainTriangleCount])
	var garage_hits := [0]
	var box_hits := [0]
	w.GarageEntered.connect(func() -> void: garage_hits[0] += 1)
	w.TimeTrialStartEntered.connect(func() -> void: box_hits[0] += 1)
	w.UpdateTriggers(w.SpawnGarage()[0])
	w.UpdateTriggers(w.GarageBayCentre())
	w.UpdateTriggers(w.SpawnGarage()[0])
	w.UpdateTriggers(w.StartBoxCentre())
	_check(garage_hits[0] == 1 and not w.InGarageBay, "Vale: garage bay trigger fires once on entry (%d)" % garage_hits[0])
	_check(box_hits[0] == 1, "Vale: time-trial start box trigger fires (%d)" % box_hits[0])
	var s2: Node = SimAdapter.new()
	ok = s2.Setup() and s2.UseHeightfield(w.GroundJson)
	_check(ok, "Vale: sim drive surface loads %s" % w.GroundJson)
	if not ok:
		s2.free()
		return
	_check(s2.FieldSurfaceAt(w.SpawnGarage()[0]) == 3, "Vale: garage spawn is on the concrete apron")
	_check(s2.FieldSurfaceAt(w.SpawnCarPark()[0]) == 0, "Vale: car park spawn is on asphalt")
	_check(s2.SurfacesActive, "Vale: per-wheel ground surfaces from the surface map are active (dirt-physics hook)")
	# Menus/QoL on Vale: road data for reset/teleport/minimap; teleport targets on drivable ground; scenery on grass.
	var rd := ValeRoads.load_world(w.WorldData())
	_check((w.WorldData().get("unreachable_road_groups", ["missing"]) as Array).is_empty(), "Vale: every road can be driven to")
	_check(rd.ids.size() == 173, "Vale: road centre lines for reset/teleport/minimap (%d roads)" % rd.ids.size())
	var gs: Vector3 = w.SpawnGarage()[0]
	var nr := rd.nearest(gs + Vector3(25, 0, 0), Vector3.FORWARD, s2)
	_check(not nr.is_empty() and nr.dist < 60.0 and s2.FieldSurfaceAt(nr.pos) != 1, "Vale: reset finds the nearest road (%s, %.1f m away, surface %d)" % [nr.get("road"), nr.get("dist", -1.0), s2.FieldSurfaceAt(nr.get("pos", gs))])
	var bad := PackedStringArray()
	var routes: Dictionary = w.WorldData().get("routes", {})
	for rid: String in routes:
		var first: Array = (routes[rid].roads as Array)[0]
		var stp := rd.road_start(String(first[0]), String(first[1]))
		if stp.is_empty() or s2.FieldSurfaceAt(stp.pos) == 1:
			bad.append(rid)
	_check(bad.is_empty(), "Vale: all %d route teleports land on a road %s" % [routes.size(), bad])
	var t_sc := Time.get_ticks_msec()
	var sc := ValeScenery.new()
	add_child(sc)
	sc.build(rd, s2, w.WorldData(), w.Obstacles, w)
	var on_road := 0
	for mi in sc.get_children():
		if mi.name == &"Grass":
			continue   # placed in the shader from the grass mask
		var mm: MultiMesh = (mi as MultiMeshInstance3D).multimesh
		for k in mm.instance_count:
			if s2.FieldSurfaceAt(mm.get_instance_transform(k).origin) != 1:
				on_road += 1
	_check(sc.tree_count > 500 and on_road == 0, "Vale scenery: %d trees, %d hedge segments, %d chunks, none on a road surface (%d), %d ms" % [sc.tree_count, sc.hedge_count, sc.draw_items, on_road, Time.get_ticks_msec() - t_sc])
	var obs: RefCounted = w.Obstacles
	_check(obs.Count > 1000, "Vale obstacles: garage, sheds, trunks and hedges in the contact field (%d shapes)" % obs.Count)
	sc.queue_free()
	_selftest_obstacles(s2, w)
	_selftest_surfaces(s2)
	# Bowl: lane 3 circle, anticlockwise.
	var bowl_pts := PackedVector3Array()
	for k in 1440:
		var a := TAU * k / 1440.0 - PI / 2.0
		var gp := Vector3(-511.0 * sin(a), 0.0, -511.0 * cos(a))
		gp.y = s2.FieldHeightAt(gp)
		bowl_pts.append(gp)
	var sp: Array = w.SpawnBowl()
	var r := _autopilot_path(s2, w, bowl_pts, sp[0], sp[1], 26.8, null, null, 1.0)
	print("INFO  Vale bowl autopilot: %s" % r)
	_check(r.finite, "Vale bowl: no NaN/Inf")
	_check(r.loops >= 1, "Vale bowl: a full lap of lane 3 at ~60 mph (%.1f s, top %.1f m/s)" % [r.time, r.top])
	_check(r.off == 0, "Vale bowl: no wheel on grass (%d ticks)" % r.off)
	_check(r.dh < 0.1 and r.dh_n > 0, "Vale bowl: max |sim height - road mesh| at the wheels %.3f m (< 0.1, incl. display lift; %d samples)" % [r.dh, r.dh_n])
	# Time trial: start box -> line -> one full timed lap, logged to a self-test file.
	var t := TrackGeometry.load_files(vc.csv, vc.json)
	var lt := LapTimer.new(t)
	var log_path := "user://time_trials_selftest.json"
	if FileAccess.file_exists(log_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(log_path))
	var trial := TimeTrial.new(lt, TT_COURSE_ID, log_path)
	sp = w.SpawnTimeTrial()
	trial.arm()
	r = _autopilot_path(s2, w, t.points, sp[0], sp[1], 18.0, lt, trial, 5.0)
	print("INFO  Vale time-trial autopilot: %s" % r)
	_check(r.finite, "Vale time trial: no NaN/Inf")
	_check(r.off == 0, "Vale time trial: no wheel on grass (%d ticks)" % r.off)
	_check(r.dh < 0.1 and r.dh_n > 0, "Vale time trial: max |sim height - road mesh| at the wheels %.3f m (< 0.1; %d samples)" % [r.dh, r.dh_n])
	var laps: Array = TimeTrial.laps(TT_COURSE_ID, log_path)
	_check(laps.size() >= 1, "Vale time trial: timing gates logged %d lap(s) to %s" % [laps.size(), log_path])
	if laps.size() >= 1:
		var l: Dictionary = laps[0]
		var sum := 0.0
		for x: float in l.sector_times_s:
			sum += x
		_check(l.valid and (l.sector_times_s as Array).size() == 3 and absf(sum - float(l.lap_time_s)) < 0.01,
			"Vale time trial: lap %.2f s valid=%s, 3 sectors %s sum to the lap" % [l.lap_time_s, l.valid, l.sector_times_s])
		_check(not TimeTrial.best_lap(TT_COURSE_ID, log_path).is_empty() and TimeTrial.best_sectors(TT_COURSE_ID, log_path).size() == 3,
			"Vale time trial: read API best_lap / best_sectors")
	trial.on_reset()
	s2.free()
	w.queue_free()


## Pure-pursuit autopilot along a closed Godot-frame polyline on the sim.
## Speed limited by curvature ahead (a_lat 5 m/s^2) and v_max. Stops after one loop
## (no timer) or when the time trial has logged a lap. Returns a summary dictionary.
## Ground surfaces (ADR-033, dirt-physics hook): a dirt trail reads dirt and lower grip; asphalt runs are
## bit-identical with the surface layer on and off (Vale bowl and the custom circuit road).
## Car-obstacle contact (KL-044, Godot-side impulse): full throttle from the garage spawn into a wall and
## into a tree placed ahead; the car's plan rectangle must not pass the obstacle and must come to rest.
func _selftest_obstacles(s2: Node, w: Node) -> void:
	var sp: Array = w.SpawnGarage()
	var yaw: float = sp[1]
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var side := Vector3(fwd.z, 0.0, -fwd.x)
	var half_len := 3.915 / 2.0
	for case in [["wall", 0.0], ["tree", 0.4]]:
		var field := ObstacleFieldScript.new()
		var target: Vector3 = sp[0] + fwd * 14.0 + side * float(case[1])
		if case[0] == "wall":
			field.AddBox(target, yaw + PI / 2.0, 6.0, 0.5)    # 12 m wide, 1 m thick, across the path
		else:
			field.AddTree(target, 1.0)
		s2.Obstacles = field
		s2.ResetCar(sp[0], yaw)
		var c := VehicleControls.new()
		var st := VehicleState.new()
		var reach := -1e9
		for k in 240 * 6:
			var touched: bool = s2.ObstacleContactTicks > 0   # full throttle until the impact, then brake
			c.throttle = 0.0 if touched else 1.0
			c.brake = 0.8 if touched else 0.0
			s2.StepTick(c, 0)
			s2.FillState(st)
			reach = maxf(reach, (st.position - target).dot(fwd) + half_len)
		var face := -0.5 if case[0] == "wall" else -0.3
		_check(s2.ObstacleContactTicks > 0 and reach < face + 0.1 and st.speed < 1.0 and s2.StateFinite(),
			"obstacle contact (%s): impact %.1f m/s, car front reached %.2f m (face at %.2f), end speed %.2f m/s, %d contact ticks" % [
				case[0], s2.ObstacleMaxImpactMs, reach, face, st.speed, s2.ObstacleContactTicks])
	s2.Obstacles = null


func _selftest_surfaces(s2: Node) -> void:
	# Scrubland Trails (R086, design surface "dirt"; no Vale road is tagged gravel in the design or OSM).
	var p := Vector3(722.65, 0.0, 23.36)          # ISO (-23.36, -722.65), heading -y
	p.y = s2.FieldHeightAt(p)
	_check(s2.FieldSurfaceAt(p) == 4, "surfaces: R086 Scrubland Trails is dirt in the surface map")
	var r := _open_loop(s2, p, -PI / 2.0, 480, 0.4, 0.0)
	var names: PackedStringArray = s2.WheelSurfaceNames()
	var mu: PackedFloat64Array = s2.WheelMuScale()
	var all_dirt := true
	for k in 4:
		all_dirt = all_dirt and names[k] == "dirt" and mu[k] < 0.95
	_check(r.finite and all_dirt, "surfaces: on the dirt trail every wheel reports dirt with lower grip (%s, mu scale %s)" % [names, mu])
	# Asphalt unchanged: same inputs with the layer on and off, Vale bowl lane 3 and the custom circuit.
	var b := Vector3(511.0, 0.0, 0.0)             # ISO (0, -511), heading +x
	b.y = s2.FieldHeightAt(b)
	var on := _open_loop(s2, b, 0.0, 720, 0.5, 0.0)
	var names_b: PackedStringArray = s2.WheelSurfaceNames()
	s2.SurfacesActive = false
	var off := _open_loop(s2, b, 0.0, 720, 0.5, 0.0)
	s2.SurfacesActive = true
	_check(on.pos == off.pos and on.v == off.v and Array(names_b).count("asphalt") == 4,
		"surfaces: 3 s on the Vale bowl (asphalt) identical with the layer on/off (%s vs %s)" % [on.pos, off.pos])
	var cc: Dictionary = CIRCUITS.custom
	var s3: Node = SimAdapter.new()
	if not (s3.Setup() and s3.UseRoad(cc.csv)):
		_check(false, "surfaces: custom circuit road loads")
		s3.free()
		return
	var t := TrackGeometry.load_files(cc.csv, cc.json)
	var i0 := 0
	var yaw := atan2(-t.tangents[i0].x, -t.tangents[i0].z)
	var on2 := _open_loop(s3, t.points[i0], yaw, 720, 0.5, 0.0)
	var names_c: PackedStringArray = s3.WheelSurfaceNames()
	s3.SurfacesActive = false
	var off2 := _open_loop(s3, t.points[i0], yaw, 720, 0.5, 0.0)
	_check(on2.pos == off2.pos and on2.v == off2.v and Array(names_c).count("asphalt") == 4,
		"surfaces: 3 s on the custom circuit (asphalt) identical with the layer on/off (%s vs %s)" % [on2.pos, off2.pos])
	s3.free()


## Fixed inputs from a reset: final position and speed (for repeatability comparisons).
func _open_loop(s2: Node, at: Vector3, yaw: float, ticks: int, throttle: float, steer: float) -> Dictionary:
	s2.ResetCar(at, yaw)
	var st := VehicleState.new()
	var c := VehicleControls.new()
	c.throttle = throttle
	c.steering = steer
	var finite := true
	for i in ticks:
		s2.StepTick(c, 0)
		if not s2.StateFinite():
			finite = false
			break
	s2.FillState(st)
	return {"pos": st.position, "v": st.speed, "finite": finite}


func _autopilot_path(s2: Node, w: Node3D, pts: PackedVector3Array, at: Vector3, yaw: float, v_max: float,
		lt: LapTimer, trial: TimeTrial, ds_hint: float) -> Dictionary:
	var n := pts.size()
	var seg := 0.0
	for i in n:
		seg += Vector2(pts[(i + 1) % n].x - pts[i].x, pts[(i + 1) % n].z - pts[i].z).length()
	var ds := seg / n
	var kappa := PackedFloat32Array()
	kappa.resize(n)
	for i in n:
		var a := Vector2(pts[i].x - pts[i - 1].x, pts[i].z - pts[i - 1].z).normalized()
		var b := Vector2(pts[(i + 1) % n].x - pts[i].x, pts[(i + 1) % n].z - pts[i].z).normalized()
		kappa[i] = absf(a.angle_to(b)) / ds
	s2.ResetCar(at, yaw)
	var st := VehicleState.new()
	s2.FillState(st)
	if lt != null:
		lt.reset(st.position)
	var c := VehicleControls.new()
	var wheelbase: float = s2.WheelbaseM
	var lock: float = s2.SteerLockRad
	var idx := 0
	var best_d := INF
	for i in n:
		var d := Vector2(pts[i].x - at.x, pts[i].z - at.z).length_squared()
		if d < best_d:
			best_d = d
			idx = i
	var start_idx := idx
	var travelled := 0
	var res := {"finite": true, "off": 0, "dh": 0.0, "dh_n": 0, "top": 0.0, "time": 0.0, "loops": 0, "ticks": 0}
	var dt := 1.0 / 240.0
	var ticks := 0
	while ticks < int(900.0 / dt):
		var prev := idx
		for k in range(0, 40):   # advance the nearest index (forward search)
			var j := (idx + 1) % n
			if Vector2(pts[j].x - st.position.x, pts[j].z - st.position.z).length() < Vector2(pts[idx].x - st.position.x, pts[idx].z - st.position.z).length():
				idx = j
			else:
				break
		travelled += (idx - prev + n) % n
		var v := st.speed
		var v_t := v_max
		var look := int((v * v / 8.0 + 20.0) / ds)
		for k in look:
			var j := (idx + k) % n
			v_t = minf(v_t, sqrt(sqrt(5.0 / maxf(kappa[j], 1e-4)) ** 2 + 8.0 * k * ds))
		c.throttle = clampf((v_t - v) * 0.5, 0.0, 1.0)
		c.brake = clampf((v - v_t) * 0.25, 0.0, 1.0)
		var ld := clampf(0.5 * v + 4.0, 5.0, 20.0)
		var target := pts[(idx + int(ld / ds)) % n]
		var to := target - st.position
		var fwd := -Basis(st.orientation).z
		var alpha := atan2(fwd.cross(to).y, fwd.dot(to))
		var delta := atan(2.0 * wheelbase * sin(alpha) / maxf(Vector2(to.x, to.z).length(), 1.0))
		c.steering = clampf(-delta / lock, -1.0, 1.0)
		var shift := 0
		if st.engine_rpm > 6500.0 and st.gear < 5:
			shift = 1
		elif st.engine_rpm < 2800.0 and st.gear > 1:
			shift = -1
		s2.StepTick(c, shift)
		s2.FillState(st)
		ticks += 1
		if not s2.StateFinite():
			res.finite = false
			break
		res.top = maxf(res.top, st.speed)
		var contacts: PackedVector3Array = s2.WheelContacts()
		var surf: PackedInt32Array = s2.WheelSurfaces()
		var off := false
		for k in 4:
			if surf[k] != 0:
				off = true
			var hm: float = w.MeshHeightAt(contacts[k])
			if not is_nan(hm):
				res.dh = maxf(res.dh, absf(contacts[k].y - hm))
				res.dh_n += 1
		if off:
			res.off += 1
		if lt != null:
			lt.step(dt, st.position)
			trial.observe(dt)
			if trial.recorded_laps >= 1:
				break
		elif travelled >= n:
			res.loops = 1
			break
	res.time = ticks * dt
	res.ticks = ticks
	return res
