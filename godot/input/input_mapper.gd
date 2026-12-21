class_name InputMapper
extends Node
## Raw devices -> VehicleControls, once per physics tick (MASTER_PROMPT §15).
##
## Two stages, kept apart on purpose:
##   1. RawInputState.capture()  what the hardware says (no meaning attached)
##   2. bindings + calibration    what the driver is asking the car to do
## Only stage 2's output (`controls`) is meant for the physics library.
##
## Sampling happens in _physics_process so the controls change at the fixed
## physics rate, not the render rate. When the C++ physics bridge exists it can
## set auto_update = false and call update(dt) itself right before each step.

signal controls_updated(controls: VehicleControls)
signal config_loaded(cfg: ControlsConfig)

## Every input-map action the controls config is allowed to reference.
const ACTIONS: Array[StringName] = [
	&"steer_left", &"steer_right", &"throttle", &"brake", &"clutch",
	&"gear_up", &"gear_down",
]

@export_file("*.json") var config_path: String = "res://config/controls/default_controls.json"
@export var auto_update: bool = true

var config: ControlsConfig
var raw: RawInputState = RawInputState.new()
var controls: VehicleControls = VehicleControls.new()


func _ready() -> void:
	load_config()


func _physics_process(delta: float) -> void:
	if auto_update:
		update(delta)


func load_config() -> void:
	config = ControlsConfig.load_file(config_path)
	for p: String in config.problems:
		push_warning("Controls config: " + p)
	if config.is_valid():
		config.active().reset_state()
	controls.reset()
	config_loaded.emit(config)


func set_profile(profile_name: String) -> bool:
	if config == null or not config.profiles.has(profile_name):
		return false
	config.active_profile = profile_name
	config.active().reset_state()
	controls.reset()
	return true


func cycle_profile() -> void:
	if config == null or not config.is_valid():
		return
	var names := config.profile_names()
	var i := names.find(config.active_profile)
	set_profile(names[(i + 1) % names.size()])


func update(delta: float) -> VehicleControls:
	raw = RawInputState.capture(ACTIONS)
	if config == null or not config.is_valid():
		controls.reset()
	else:
		var p := config.active()
		controls.steering = _strongest(p.bindings(&"steering"), delta, -1.0)
		controls.throttle = _strongest(p.bindings(&"throttle"), delta, 0.0)
		controls.brake = _strongest(p.bindings(&"brake"), delta, 0.0)
		controls.clutch = _strongest(p.bindings(&"clutch"), delta, 0.0)
		controls.gear_up = _any_edge(p.bindings(&"gear_up"))
		controls.gear_down = _any_edge(p.bindings(&"gear_down"))
	controls_updated.emit(controls)
	return controls


## Value of the binding with the largest magnitude, clamped to [lo, 1].
## Every binding is read each tick so slew-limited sources keep their state.
func _strongest(bindings: Array[InputBinding], delta: float, lo: float) -> float:
	var best := 0.0
	for b: InputBinding in bindings:
		var v := b.read_value(raw, delta)
		if absf(v) > absf(best):
			best = v
	return clampf(best, lo, 1.0)


## Every binding's edge detector is advanced each tick, so no `or` short-circuit.
func _any_edge(bindings: Array[InputBinding]) -> bool:
	var fired := false
	for b: InputBinding in bindings:
		if b.just_pressed(raw):
			fired = true
	return fired


## Game commands pressed since the last call (edge-triggered), from the active
## profile's "commands" section. Called once per rendered frame, also while paused.
func poll_commands() -> Array[StringName]:
	return commands_from(RawInputState.capture(ACTIONS))


## Same, from a given raw snapshot (the self-test builds one with a fake wheel).
func commands_from(snapshot: RawInputState) -> Array[StringName]:
	var out: Array[StringName] = []
	if config == null or not config.is_valid():
		return out
	var p := config.active()
	for cmd: StringName in ControlsConfig.COMMANDS:
		var fired := false
		for b: InputBinding in p.command_bindings(cmd):
			if b.just_pressed(snapshot):
				fired = true
		if fired:
			out.append(cmd)
	return out
