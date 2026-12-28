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
	&"gear_up", &"gear_down", &"handbrake",
]

@export_file("*.json") var config_path: String = "res://config/controls/default_controls.json"
@export var auto_update: bool = true

var config: ControlsConfig
var raw: RawInputState = RawInputState.new()
var controls: VehicleControls = VehicleControls.new()
## The steering now comes from an analogue axis, not from keys.
var steering_analogue := false

## Physics frames without update() (paused, in a menu) after which a held shift paddle is
## not a new press: closing a menu with a paddle must not change gear.
const RESUME_GAP_FRAMES := 24
var _last_physics_frame := -1
var _handbrake_on := false      ## latched by a press (toggle mode)
var _snapshot: RawInputState = null
var _from_axis := false
static var _hold_until_frame := -1


## Commands do not fire this frame or the next two. A screen that is reading buttons to bind
## them calls this every frame, so the button being bound does not also pause or reset.
static func hold_commands() -> void:
	_hold_until_frame = Engine.get_process_frames() + 2


func _ready() -> void:
	load_config()


func _physics_process(delta: float) -> void:
	if auto_update:
		update(delta)


## While driving, wheel and pad events must not work a control that kept the focus after a mouse
## click (the F3 force-feedback panel): shifting would toggle it. Menu screens (focus_first) keep them.
func _input(event: InputEvent) -> void:
	if not (event is InputEventJoypadButton or event is InputEventJoypadMotion):
		return
	var n: Node = get_viewport().gui_get_focus_owner()
	if n == null:
		return
	while n != null:
		if n.has_method("focus_first"):
			return
		n = n.get_parent()
	get_viewport().set_input_as_handled()


func load_config() -> void:
	config = ControlsConfig.load_file(config_path)
	for p: String in config.problems:
		push_warning("Controls config: " + p)
	if config.is_valid():
		config.active().reset_state()
	controls.reset()
	_handbrake_on = false
	config_loaded.emit(config)


func set_profile(profile_name: String) -> bool:
	if config == null or not config.profiles.has(profile_name):
		return false
	config.active_profile = profile_name
	config.active().reset_state()
	controls.reset()
	_handbrake_on = false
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
		var frame := Engine.get_physics_frames()
		if _last_physics_frame >= 0 and frame - _last_physics_frame > RESUME_GAP_FRAMES:
			_any_edge(p.bindings(&"gear_up"))
			_any_edge(p.bindings(&"gear_down"))
		_last_physics_frame = frame
		controls.steering = _strongest(p.bindings(&"steering"), delta, -1.0)
		steering_analogue = _from_axis
		controls.throttle = _strongest(p.bindings(&"throttle"), delta, 0.0)
		controls.brake = _strongest(p.bindings(&"brake"), delta, 0.0)
		controls.clutch = _strongest(p.bindings(&"clutch"), delta, 0.0)
		controls.handbrake = _handbrake(p, delta)
		controls.gear_up = _any_edge(p.bindings(&"gear_up"))
		controls.gear_down = _any_edge(p.bindings(&"gear_down"))
	controls_updated.emit(controls)
	return controls


## Value of the binding with the largest magnitude, clamped to [lo, 1].
## Every binding is read each tick so slew-limited sources keep their state.
func _strongest(bindings: Array[InputBinding], delta: float, lo: float) -> float:
	var best := 0.0
	_from_axis = false
	for b: InputBinding in bindings:
		var v := b.read_value(raw, delta)
		if absf(v) > absf(best):
			best = v
			_from_axis = b.kind == InputBinding.Kind.JOY_AXIS
	return clampf(best, lo, 1.0)


## Hold: the strongest source, as for the pedals. Toggle: each press of a key or button changes it over;
## an analogue lever still works directly, because a lever shows where it is.
func _handbrake(p: ControlsConfig.Profile, delta: float) -> float:
	var list := p.bindings(&"handbrake")
	if not p.handbrake_toggle:
		_handbrake_on = false
		return _strongest(list, delta, 0.0)
	var lever := 0.0
	for b: InputBinding in list:
		if b.kind == InputBinding.Kind.JOY_AXIS:
			lever = maxf(lever, b.read_value(raw, delta))
		elif b.just_pressed(raw):
			_handbrake_on = not _handbrake_on
	return 1.0 if _handbrake_on else clampf(lever, 0.0, 1.0)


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
	_snapshot = RawInputState.capture(ACTIONS)
	var fired := commands_from(_snapshot)   # always read, so the edge detectors stay current
	if Engine.get_process_frames() <= _hold_until_frame:
		fired.clear()
	return fired


## True while a HOLD command's button is down (as of the last poll_commands).
func command_held(cmd: StringName) -> bool:
	if _snapshot == null or config == null or not config.is_valid() or Engine.get_process_frames() <= _hold_until_frame:
		return false
	for b: InputBinding in config.active().command_bindings(cmd):
		if b.read_pressed(_snapshot):
			return true
	return false


## Same, from a given raw snapshot (the self-test builds one with a fake wheel).
func commands_from(snapshot: RawInputState) -> Array[StringName]:
	var out: Array[StringName] = []
	if config == null or not config.is_valid():
		return out
	var p := config.active()
	for info: Array in ControlsConfig.COMMAND_INFO:
		if info[2] != ControlsConfig.Use.PRESS:
			continue
		var cmd: StringName = info[0]
		var fired := false
		for b: InputBinding in p.command_bindings(cmd):
			if b.just_pressed(snapshot):
				fired = true
		if fired:
			out.append(cmd)
	return out
