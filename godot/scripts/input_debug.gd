extends Control
## Live view of raw device values (left) and normalised VehicleControls (right).
## Use it to calibrate a wheel/pedal set: move one control, see which axis
## changes and what it reads at rest and at full travel, then put those numbers
## in config/controls/default_controls.json.
## Steering is a centred slider (-1..1); pedals are fill bars (0..1).
## F1: next profile. F5: reload the config file.
## In headless mode it prints a summary once a second instead of drawing.

@onready var _mapper: InputMapper = $InputMapper
@onready var _raw_label: Label = %RawLabel
@onready var _status_label: Label = %StatusLabel
@onready var _bars: Dictionary = {
	&"steering": %SteeringBar,
	&"throttle": %ThrottleBar,
	&"brake": %BrakeBar,
	&"clutch": %ClutchBar,
}
@onready var _values: Dictionary = {
	&"steering": %SteeringValue,
	&"throttle": %ThrottleValue,
	&"brake": %BrakeValue,
	&"clutch": %ClutchValue,
}
@onready var _gear_label: Label = %GearLabel

var _gear_up_count: int = 0
var _gear_down_count: int = 0
var _headless: bool = DisplayServer.get_name() == "headless"
var _ticks: int = 0


func _ready() -> void:
	_mapper.controls_updated.connect(_on_controls_updated)
	_mapper.config_loaded.connect(func(_cfg: ControlsConfig) -> void: _update_status())
	_update_status()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"debug_next_profile"):
		_mapper.cycle_profile()
		_update_status()
	elif event.is_action_pressed(&"debug_reload_controls"):
		_mapper.load_config()


func _on_controls_updated(c: VehicleControls) -> void:
	if c.gear_up:
		_gear_up_count += 1
	if c.gear_down:
		_gear_down_count += 1
	_ticks += 1
	if _headless:
		if _ticks % Engine.physics_ticks_per_second == 0:
			print("[input_debug] profile=%s joypads=%d controls=%s" % [
				_mapper.config.active_profile, _mapper.raw.joypads.size(), c.to_dict()])
		return
	for ch: StringName in _bars:
		var v: float = c.get(ch)
		(_bars[ch] as Range).value = v
		(_values[ch] as Label).text = "%+.3f" % v
	_gear_label.text = "gear up presses: %d    gear down presses: %d" % [_gear_up_count, _gear_down_count]
	_raw_label.text = _raw_text(_mapper.raw)


func _update_status() -> void:
	var cfg := _mapper.config
	var lines := PackedStringArray()
	lines.append("Config: %s" % cfg.path)
	if cfg.is_valid():
		lines.append("Profile: %s  (F1 next: %s)  F5 reload" % [cfg.active_profile, ", ".join(cfg.profile_names())])
		lines.append(cfg.active().description)
		for ch: StringName in ControlsConfig.ANALOG_CHANNELS + ControlsConfig.BUTTON_CHANNELS:
			var parts := PackedStringArray()
			for b: InputBinding in cfg.active().bindings(ch):
				parts.append(b.describe())
			lines.append("  %s <- %s" % [ch, ", ".join(parts)])
	for p: String in cfg.problems:
		lines.append("WARNING: " + p)
	if _headless:
		print("[input_debug] " + "\n[input_debug] ".join(lines))
	else:
		_status_label.text = "\n".join(lines)


func _raw_text(r: RawInputState) -> String:
	var lines := PackedStringArray()
	lines.append("RAW INPUT")
	lines.append("Keyboard actions (raw strength):")
	for a: StringName in InputMapper.ACTIONS:
		lines.append("  %-12s %.2f" % [a, r.action(a)])
	if r.joypads.is_empty():
		lines.append("No joypads / wheels connected.")
	for j: RawInputState.Joypad in r.joypads:
		lines.append("")
		lines.append("Joypad id %d: %s" % [j.id, j.name])
		lines.append("  guid %s" % j.guid)
		for a: int in j.axes.size():
			lines.append("  axis %d: %+.4f" % [a, j.axes[a]])
		var pressed := j.pressed_buttons()
		var btn_text := ", ".join(Array(pressed).map(func(i: int) -> String: return str(i)))
		lines.append("  buttons pressed: %s" % (btn_text if not pressed.is_empty() else "none"))
	return "\n".join(lines)
