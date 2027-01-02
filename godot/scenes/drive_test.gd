class_name DriveScene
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
## V camera, F get out of the car and in again, 1-6 pick a camera, R reset to the nearest road, Backspace restart lap,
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
## This script is the coordinator; the parts are in godot/scenes/drive/: DriveSpawn (start,
## reset, teleport), DriveGarage, LapSession (time trial, ghost, timing HUD), DriveDisplay
## (profile, hint, status, minimap), DriveDev (dev options), DriveSelftest*.
## Dev options (skip the menus): --circuit=vale|mini|custom|uk_<name>|uks_<name> --tt --camera=Driver
## --spawn=garage|tt|bowl --spawn-s=1900 --perf --shot=FILE --shot-still=FILE --topcam=...

## Road data files; the sim reads the SAME csv the road mesh is built from.
const CIRCUITS := {
	"mini": {"csv": "res://track/geometry/mini_test_track.csv", "json": "res://track/geometry/mini_test_track.json",
		"terrain": "", "grid_before": 20.0, "pad": true},
	"custom": {"csv": "res://track/geometry/custom_circuit_v1.csv", "json": "res://track/geometry/custom_circuit_v1.json",
		"terrain": "res://track/terrain/custom_circuit_v1_ground.json", "grid_before": 3.0, "pad": false},
	## Open map: `world` builds everything; csv/json = the time-trial course (custom circuit in the Vale frame).
	"vale": {"world": "res://track/geometry/vale_pg_v1.json", "csv": Courses.TIME_TRIAL.csv,
		"json": Courses.TIME_TRIAL.json, "terrain": "", "grid_before": 3.0, "pad": false},
}
const CIRCUIT_ORDER := ["vale", "mini", "custom"]   ## F2 cycles in this order
const ValeWorldScript := preload("res://godot/scripts/track/ValeWorld.cs")
const ObstacleFieldScript := preload("res://godot/scripts/track/ObstacleField.cs")
const PAD_KEY := KEY_T                               ## self-test: the default test-pad key
const TerrainBuilderScript := preload("res://godot/scripts/track/TerrainBuilder.cs")
const CircuitBuildingsScript := preload("res://godot/scripts/track/CircuitBuildings.cs")
const CityBuildingsScript := preload("res://godot/scripts/track/CityBuildings.cs")
const SimAdapter := preload("res://godot/scripts/SimVehicleAdapter.cs")
const WheelEffectsScript := preload("res://godot/scripts/effects/WheelEffects.cs")
const ReplayTapeScript := preload("res://godot/scripts/replay/ReplayTape.cs")
const CarAudioScript := preload("res://godot/scripts/audio/CarAudio.cs")
const CarScene := preload("res://godot/assets/car/mx5_car.tscn")
const SIM_BANNER := "SIM PHYSICS stage 1 - road height from the track file, one grip level, %d TEST VALUES in use (not validated)"
const STANDIN_BANNER := "STAND-IN DRIVING MODEL - not the physics, for trying controls only"
const GARAGE_STOP_S := 0.6       ## [s] standing still in the bay before the garage opens

## true: drive the C# sim (sim/). false: the old stand-in model.
@export var use_sim_physics: bool = true
## Which circuit to load (see CIRCUITS); Game.map_id when started from the menus.
@export var circuit: String = "vale"

## Step [s] of the stand-in model only. ASSUMPTION: 1/120 s.
@export var fixed_dt: float = 1.0 / 120.0
@export var max_steps_per_frame: int = 8
## "auto" picks "wheel" when the wheel named in the wheel profile is connected, else "gamepad".
@export var start_profile: String = "auto"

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
var weather: DriveWeather = null     ## null in the self-test: dry, no temperature effects
var day: DayCycle = null              ## null in the self-test: the plain daytime picture
var lights: CarLights = null          ## headlights, null in the self-test
var effects: Node3D = null            ## WheelEffects: dust, spray, smoke and tyre marks
var sound: Node = null                ## CarAudio when use_sim_physics
var sim: Node = null                  ## SimVehicleAdapter when use_sim_physics
var _controls := VehicleControls.new()
var _circuit: Dictionary
var _attribution := ""
var ffb: Node = null                  ## ForceFeedback (Game's) when use_sim_physics
var ffb_panel: FfbPanel
var paused := false
var dressing: CircuitDressing = null   ## start line, signs, stands and pits of a British circuit, or the edges of a stage
var dressing_obstacles: RefCounted = null   ## what stops the car on a British circuit
var circuit_buildings: Node3D = null  ## CircuitBuildings of a British circuit
var vale: Node3D = null               ## ValeWorld when circuit == "vale"
var tt: TimeTrial = null              ## timed runs on the Vale course or a British circuit
var course: Dictionary = Courses.TIME_TRIAL   ## the timed course (its id names the saved times)
var drift: DriftSession = null        ## points for sliding, in mode "drift"
var race: RaceSession = null          ## a race against other cars, in mode "race"
var tape: RefCounted = null           ## ReplayTape: the last minutes of driving, when use_sim_physics
var replay: DroneReplay = null        ## while the drone or photo mode is on; the drive stands still
var event: EventSession = null        ## a motorsport event, in mode "event" (ADR-090)
var rally: RallySession = null        ## the rally stage, in mode "rally"
var roads: ValeRoads = null           ## Vale road centre lines (minimap, teleports, reset)
var _ready_done := false
var _mode := "drive"
var _menu_was_open := false
var spawner: DriveSpawn
var garage: DriveGarage
var laps: LapSession
var display: DriveDisplay
var dev: DriveDev
var builder: DriveWorld
var standin: DriveStandIn
var seat: DriveSeat                   ## stands the drawn cars on the drawn road
var on_foot: OnFoot                   ## out of the car and walking about
var pit: PitStop                      ## fuel and the pit lane
var crash: DriveCrash                 ## dents, bits and repairs
var pad_steering := PadSteering.new()
var intro: MapIntro = null            ## while the map is being shown before the driving starts
var speed: SpeedTest = null           ## while a speed test runs or after it

func _ready() -> void:
	_selftest = "--selftest" in OS.get_cmdline_user_args()
	spawner = DriveSpawn.new(self)
	garage = DriveGarage.new(self)
	laps = LapSession.new(self)
	display = DriveDisplay.new(self)
	dev = DriveDev.new(self)
	builder = DriveWorld.new(self)
	standin = DriveStandIn.new(self)
	pit = PitStop.new(self)
	crash = DriveCrash.new(self)
	seat = DriveSeat.new(self)
	on_foot = OnFoot.new(self)
	for part: Node in [spawner, garage, laps, display, dev, builder, standin, pit, crash, on_foot, PadRumble.new(self)]:
		add_child(part)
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
		elif a == "--rally":
			_mode = "rally"
		elif a == "--drift":
			_mode = "drift"
		elif a == "--touge":
			_mode = "touge"
		elif a == "--race":
			_mode = "race"
	var sketch := UkCircuits.has(circuit)
	if (_selftest and _mode not in Game.OWN_MODES and _mode != "touge" and DriveSelftest.part() != "ghosts") or not (CIRCUITS.has(circuit) or sketch or UkStages.has(circuit)):
		circuit = "mini"
	if UkStages.has(circuit):
		_mode = UkStages.mode_for(circuit, _mode)     # a hill climb or a stage is always run against the clock
	elif circuit != "vale":
		_mode = (_mode if _mode in Game.OWN_MODES and use_sim_physics else "time_trial") if sketch and (not _selftest or _mode in Game.OWN_MODES) else "drive"   # laps of a British circuit are always timed
	_circuit = CIRCUITS[circuit] if CIRCUITS.has(circuit) else (UkStages.circuit(circuit) if UkStages.has(circuit) else UkCircuits.circuit(circuit))
	if circuit == "vale":
		course = Courses.for_mode(_mode)
	elif UkCircuits.has(circuit):
		course = Courses.for_circuit(circuit)
	elif UkStages.has(circuit):
		course = Courses.for_stage(circuit)
	hud.settings = Game.settings
	_progress(0.02, "Track data")
	track = TrackGeometry.load_files(course.csv if circuit == "vale" else _circuit.csv, course.json if circuit == "vale" else _circuit.json)
	if not track.is_valid():
		push_error("Track failed to load: %s" % ", ".join(track.problems))
		return
	pit.lane = PitLane.of(track) if sketch else null
	if not await builder.build_map():
		return
	_progress(0.7, "Car and physics")
	await get_tree().process_frame
	($CameraRig/Replay as ReplayCamera).mounts = builder.replay_mounts()
	mapper.auto_update = false
	if not _selftest:
		mapper.config_path = ControlsStore.config_path()
		mapper.load_config()
		start_profile = String(Game.settings.get_value("controls", "profile"))
	if not _selftest:
		var pick := Conditions.weather()
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--weather="):
				pick = a.trim_prefix("--weather=")
		weather = DriveWeather.new(self, pick)
		add_child(weather)
		day = _pick_time()
		add_child(day)
	if use_sim_physics:
		builder.add_sim()
	if sim != null and vale != null:
		sim.Obstacles = vale.Obstacles   # garage + sheds now; trees and hedges join when the scenery is built
	elif sim != null and dressing_obstacles != null:
		sim.Obstacles = dressing_obstacles
	if use_sim_physics:
		ffb = Game.ffb
		sim.Ffb = ffb
		garage._apply_garage_at_load()
	if _mode == "event" and sim != null:
		event = EventSession.create(self)
	if event != null:
		event.prepare()
		add_child(event)
		timer = event.make_timer()
	if timer == null:
		timer = LapTimer.new(track) if track.closed else StageTimer.new(track)
	timer.pit = pit.lane
	if _mode == "drift" and sim != null:
		drift = DriftSession.new(self)
		add_child(drift)
	if _mode == "rally":
		rally = RallySession.new(self)
		add_child(rally)
	if (vale != null or _circuit.has("sketch") or _circuit.has("stage")) and (event == null or event.uses_time_trial()):
		tt = TimeTrial.new(timer, Conditions.course_key(course.id, weather.id if weather != null else "dry"))
		tt.always = _circuit.has("sketch")
		laps.computer = ComputerLap.new(self)
		add_child(laps.computer)
		laps._load_reference()
		garage._update_tt_setup()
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
		garage.fit_body()
		show_driver()
	if _selftest:
		rig.persist = false   # the self-test never changes the saved camera
	# <<< car model + cameras
	if sim != null:
		sound = CarAudioScript.new()
		sound.Sim = sim
		add_child(sound)
		apply_sound()
	display._apply_profile()
	Input.joy_connection_changed.connect(func(_id: int, _connected: bool) -> void: display._apply_profile())
	rig.camera_changed.connect(hud.set_camera_name)
	hud.set_camera_name(rig.active_camera_name())
	if weather != null:
		weather.show_it($WorldEnvironment as WorldEnvironment, $Sun as DirectionalLight3D)
	if sim != null:
		effects = WheelEffectsScript.new()
		effects.Sim = sim
		effects.Wet = weather.wetness if weather != null else 0.0
		add_child(effects)
	if _mode in ["race", "touge"] and sim != null:
		race = RaceSession.new(self) if _mode == "race" else TougeSession.new(self)
		add_child(race)
		race.auto = "--race-auto" in OS.get_cmdline_user_args()
		if not await race.build():
			push_error("The race could not be set up")
			race.queue_free()
			race = null
	if sim != null:
		tape = ReplayTapeScript.new()
		tape.Setup(sim, race.grid if race != null else null, sound, effects)
		crash.build()
	await builder.add_scenery()
	if day != null:
		if sim != null:
			weather.find_shade()
		day.start($WorldEnvironment as WorldEnvironment, $Sun as DirectionalLight3D)
		weather.start_changes()
		lights = CarLights.new(car_visual as Mx5Car)
		lights.mode = String(Game.settings.get_value("conditions", "headlights"))
		car_visual.add_child(lights)
	_progress(0.92, "Minimap")
	display._setup_minimap()
	Game.settings.apply_scene(get_tree())
	Game.settings_changed.connect(_on_settings_changed)
	if event != null:
		event.ready_to_drive()
	spawner.reset_to_grid()
	if _mode == "time_trial" and vale != null:
		spawner._spawn_vale("tt")
	display._show_controls_hint()
	garage._update_setup_badge()
	# Dev options for screenshots: -- --camera=Cockpit --spawn-s=1900
	dev.apply_args()
	_progress(1.0, "Ready")
	_ready_done = true
	MapIntro.begin(self)
	Game.drive_ready(self)
	if _selftest:
		var st := DriveSelftest.new(self)
		add_child(st)
		st._run_selftest.call_deferred()


func _physics_process(delta: float) -> void:
	if not _ready_done or timer == null or not use_sim_physics or paused or replay != null or intro != null:
		return
	_controls = mapper.update(delta)
	_steer_pad(delta)
	if speed_test_running():   # the car stays parked
		_controls = VehicleControls.new()
		_controls.brake = 1.0
	if rally != null:
		rally.hold_car(_controls)
	if race != null:
		race.hold_car(_controls)
	if event != null:
		event.hold_car(_controls)
	pit.hold(_controls)
	on_foot.hold_car(_controls)
	var shift := 1 if _controls.gear_up else (-1 if _controls.gear_down else 0)
	previous = current
	car.on_grass = not _on_asphalt(current.position)   # shown on the HUD only: stage 1 has one grip level
	if race == null or not race.auto:
		sim.StepTick(_controls, shift)
	if race != null:
		race.step(delta)
	current = VehicleState.new()
	sim.FillState(current)
	if rally != null:
		rally.count_down(delta)
	timer.step(delta, current.position)
	if weather != null:
		weather.step(delta)
	if tt != null:
		tt.observe(delta)
		laps._record_trace()
	if event != null:
		event.step(delta)
	timer.write_into(current)
	pit.step(delta)
	if drift != null:
		drift.step(delta)
	if not speed_test_running():
		tape.Record(_controls.brake)
	if vale != null:
		vale.UpdateTriggers(current.position)
		garage._garage_stop_check(delta)


## The pad profile is in use.
func pad_driving() -> bool:
	return mapper.config != null and mapper.config.active_profile == "gamepad"


func _steer_pad(delta: float) -> void:
	if not pad_driving() or not mapper.steering_analogue and _controls.steering != 0.0:
		pad_steering.reset()   # a wheel or keys: untouched
		return
	_controls.steering = pad_steering.step(_controls.steering, sim.PadSteerRange(), float(Game.settings.get_value("controls", "pad_help")),
		float(Game.settings.get_value("controls", "pad_smooth")), delta)


## Time of day from the settings or the race, or --time= and --pass= (developer options). The speed test always runs by day.
func _pick_time() -> DayCycle:
	var t := Conditions.pick("time", Conditions.TIMES)
	var p := Conditions.pick("time_pass", Conditions.PASSING)
	if Game.race_setup.has("time"):       # a round of a street season
		t = String(Game.race_setup.time)
		p = "off"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--time="):
			t = a.trim_prefix("--time=")
		elif a.begins_with("--pass="):
			p = a.trim_prefix("--pass=")
	if Game.speed_test_waiting():
		t = "day"
		p = "off"
	var deep := String(track.meta.get("night", "")) == "dark"      # a place that only exists after dark
	var cycle := DayCycle.new(self, "night" if deep else t, "off" if deep else p)
	cycle.deep = deep
	return cycle


## The tyres' names are garage data; the sim's own car description does not carry them.
func weather_tyres() -> void:
	var parts: Dictionary = Game.car_look().get("parts", {})
	sim.SetTyres(String(parts.get("tyre", "")), String(parts.get("tyre_rear", "")))


## Volumes, and which parts on the car can be heard.
func apply_sound() -> void:
	if sound == null:
		return
	var s := Game.settings
	SoundPage.apply_master()
	sound.SetVolumes(float(s.get_value("sound", "engine")), float(s.get_value("sound", "tyres")), float(s.get_value("sound", "wind")))
	var l: Dictionary = Game.car_look()
	var parts: Dictionary = l.get("parts", {})
	sound.Turbo = String(parts.get("engine", "")).contains("turbo") or Mx5Car.car_key(l) in ["evo", "s13", "s14", "s14k", "s15"]
	sound.StraightCut = String(parts.get("gearbox", "")).contains("sadev") or ["sequential", "dog"].any(func(w: String) -> bool: return String(parts.get("gearbox", "")).contains(w)) or Mx5Car.car_key(l) in ["gt3", "escort", "single"]
	sound.Rain = weather.rain if weather != null else 0.0
	sound.Wet = weather.wetness if weather != null else 0.0
	sound.OpenCar = Mx5Car.car_key(l) in ["seven", "single", "sr5", "dmax"] or Mx5Car.car_key(l).begins_with("mx5_")
	sound.OpenExhaust = open_exhaust(l)
	sound.Engine = engine_kind(l)
	sound.KerbLeft = track_builder.kerb_left
	sound.KerbRight = track_builder.kerb_right
	sound.KerbSpan = track_builder.kerb_span


## Racing silencer or a sports exhaust: louder, sharper, and it pops when the throttle closes.
static func open_exhaust(look: Dictionary) -> bool:
	var exhaust := String((look.get("parts", {}) as Dictionary).get("intake_exhaust", ""))
	return Mx5Car.car_key(look) in ["cup", "gt3", "escort", "single", "dmax"] or (Mx5Car.car_key(look) in Mx5Car.RANGE_KEYS and look.parts.has("roof")) or exhaust.contains("roadstersport") or exhaust.contains("catback") or exhaust.contains("track_exhaust")


## Which engine is heard (CarSoundSynth.EngineKind): 0 four in line, 1 road V8, 2 flat six, 3 racing V8, 4 one four-stroke cylinder, 5 one two-stroke.
static func engine_kind(look: Dictionary) -> int:
	return int({"mustang": 1, "gt3": 2, "single": 3, "sr5": 4, "dmax": 5}.get(Mx5Car.car_key(look), 0))


func _process(delta: float) -> void:
	if replay != null:
		replay.frame(delta)
		return
	if sound != null:
		sound.Active = _ready_done and not paused and not _selftest and not speed_test_running() and (intro == null or intro.at_the_car())
		sound.InCar = rig.inside_car() and not on_foot.active
	if not _ready_done or timer == null or speed_test_running():   # SpeedTest draws its own frames
		return
	if not _selftest:
		display.follow_device()
		if ffb != null:   # a wheel nobody holds must not turn by itself
			ffb.Paused = paused or intro != null or (pad_driving() and PadDevice.pad_last())
		var menu := Game.menu_open() or intro != null   # the press that skips the intro is no driving command either
		for cmd: StringName in mapper.poll_commands():
			if menu:
				if cmd == &"pause" and Game.top_screen() is PauseMenu:   # other screens have Back, which saves
					Game.toggle_pause()
			elif not _menu_was_open:   # the press that closed a menu is not also a driving command
				_player_command(cmd)
		_menu_was_open = menu
		rig.look(mapper.command_held(&"look_left"), mapper.command_held(&"look_right"), mapper.command_held(&"look_back"))
	if day != null:
		if not paused:
			day.step(delta)
		if lights != null:
			lights.update(day.dark, weather != null and weather.rain > 0.3)
	if effects != null and not paused:
		effects.Step(delta)
	if ffb != null:
		hud.apply_ffb(ffb.GetHistory(), ffb.GetRequestedHistory(), ffb.MaxOutput, ffb.ClipFraction(), display._ffb_text())
	if use_sim_physics:
		alpha = 1.0 if paused or intro != null else Engine.get_physics_interpolation_fraction()
		display_state = VehicleState.interpolate(previous, current, alpha)
		seat.settle(car_visual as Mx5Car, display_state, delta)
		car_visual.apply_state(display_state)
		(car_visual as Mx5Car).set_brake(_controls.brake)   # car model: brake lights
		if not paused:
			_move_driver(delta)
		hud.apply_state(display_state)
		if race != null:
			race.draw(alpha, delta)
		if not paused:
			crash.frame(delta)
		if drift != null:
			drift.draw()
		if event != null:
			event.draw(alpha, delta)
		hud.apply_controls(_controls)
		hud.apply_tyres(sim.TyreRows(), sim.RoadHere(), sim.AirHere())
		hud.set_fuel(pit.fuel_text())
		if hud.debug_box.visible:
			hud.set_status(display._status_text())
		laps._update_timing_hud()
		if rally != null:
			rally.update_hud()
		display._update_minimap()
		return
	standin.frame(delta)


func _unhandled_input(event: InputEvent) -> void:
	if not _ready_done or replay != null or intro != null or Game.menu_open() or speed_test_running():
		return
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		if event.is_action_pressed(&"debug_next_profile"):
			mapper.cycle_profile()
		return
	var code := int(k.physical_keycode)
	if event.is_action_pressed(&"debug_next_profile"):
		mapper.cycle_profile()
		display._show_controls_hint()
		return
	if event.is_action_pressed(&"debug_reload_controls"):
		reload_controls()
		return
	if on_foot.active and Game.settings.command_for_key(code) == "":
		return                                  # map and camera keys wait for the car
	if code >= KEY_1 and code <= KEY_6 and code - KEY_1 < rig.cameras.size():
		rig.select(code - KEY_1)
		return
	if code == KEY_F2:
		var next: String = CIRCUIT_ORDER[(CIRCUIT_ORDER.find(circuit) + 1) % CIRCUIT_ORDER.size()]
		Game.start_drive(next, "drive")
		return
	if code == KEY_B and vale != null:
		spawner._spawn_vale("bowl")
		return
	var cmd := Game.settings.command_for_key(code)
	match cmd:
		"pause", "pause_alt":
			_player_command(&"pause")
		"":
			pass
		_:
			_player_command(StringName(cmd))


## A command from the player's own hands: while they walk, most keys and buttons belong to the walking.
func _player_command(cmd: StringName) -> void:
	if on_foot.active:
		on_foot.command(cmd)
	else:
		run_command(cmd)


## The driver in the car, unless they are out of it or switched off in the settings.
func show_driver() -> void:
	var car_: Mx5Car = car_visual as Mx5Car
	if car_ != null and not on_foot.active:
		car_.seat_driver(bool(Game.settings.get_value("gameplay", "show_driver")), OnFoot.suit_colour(Game.car_look()))


func _move_driver(delta: float) -> void:
	var car_: Mx5Car = car_visual as Mx5Car
	if not car_.driver_seated():
		return
	car_.driver.from_inside = rig.inside_car() and rig.active_camera().current
	car_.set_pedals(_controls.clutch, _controls.brake, _controls.throttle, _controls.handbrake if sim.HasHandbrake else 0.0)
	car_.move_driver(display_state, delta)


## One game command (from a key or the active profile's buttons).
func run_command(cmd: StringName) -> void:
	match cmd:
		&"camera_next":
			rig.cycle()
		&"get_out":
			on_foot.press()
		&"reset_car":
			spawner.reset_to_road()
		&"restart_lap":
			spawner.restart_lap()
		&"test_pad":
			if _circuit.pad:
				spawner.reset_to_pad()
			elif vale != null:
				spawner._spawn_vale("tt")
		&"pause":
			if _selftest:
				set_paused(not paused)
			else:
				Game.toggle_pause()
		&"ffb_settings":
			ffb_panel.toggle()
		&"garage":
			if not _selftest and race == null and event == null:
				Game.open_garage("drive")
		&"screenshot":
			Game.screenshot()
		&"debug_overlay":
			hud.toggle_debug()
		&"fps_counter":
			FpsCounter.cycle()
		&"look_minimap_zoom":
			display._minimap_far = not display._minimap_far
			display._setup_minimap()
		&"headlights":
			if lights != null:
				lights.toggle()
		&"next_profile":
			mapper.cycle_profile()
			display._show_controls_hint()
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
	display._apply_profile()
	display._show_controls_hint()


func _on_settings_changed() -> void:
	apply_sound()
	show_driver()
	hud.settings_changed()
	if sim != null:
		crash.settings_changed()
		sim.SetFuelRate(PitStop.rate())
	display._setup_minimap()
	start_profile = String(Game.settings.get_value("controls", "profile"))
	display._apply_profile()
	if laps.computer != null:
		laps.computer.settings_changed()


# ------------------------------------------- called by Game and the menus --

func reset_to_grid() -> void:
	spawner.reset_to_grid()


func reset_to_road() -> void:
	spawner.reset_to_road()


func restart_lap() -> void:
	spawner.restart_lap()


func reset_to_pad() -> void:
	spawner.reset_to_pad()


## Named places for the pause menu: [{id, title}].
func teleport_targets() -> Array:
	return spawner.teleport_targets()


func teleport(id: String) -> void:
	spawner.teleport(id)


## From the pause menu: fly the drone round what was just driven, or take a photo of this moment.
func start_replay(photo := false) -> void:
	if replay != null or on_foot.active or tape == null or tape.LengthS < DroneReplay.LEAST_S:
		return
	Game.close_pause()
	replay = DroneReplay.new(self, photo)
	add_child(replay)


func start_speed_test(short: bool, quit_after: bool) -> void:
	speed = SpeedTest.new(self, short, quit_after)
	add_child(speed)


func speed_test_running() -> bool:
	return speed != null and speed.running


func can_apply_garage() -> bool:
	return garage.can_apply_garage()


func apply_garage() -> String:
	return garage.apply_garage()


func ghost_position() -> Vector3:
	return laps.ghost_position()


func _on_asphalt(p: Vector3) -> bool:
	if vale != null and sim != null:
		return sim.FieldSurfaceAt(p) != 1
	if pad.contains(p):
		return true
	return timer.index >= 0 and track.is_on_track(p, timer.index)


func _index_at_s(s: float) -> int:
	var best := 0
	for i in track.size():
		if absf(track.s_values[i] - s) < absf(track.s_values[best] - s):
			best = i
	return best
