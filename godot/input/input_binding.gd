class_name InputBinding
extends RefCounted
## One raw source feeding one control channel, plus its calibration.
##
## Kinds (the "type" field in the JSON config):
##   joy_axis     an analogue axis of a joypad/wheel/pedal set -> AxisCalibration
##   joy_button   a button of a joypad/wheel (shift paddles, clutch button) -> 0 or 1
##   action       a project input-map action (keyboard) -> 0 or 1
##   action_pair  two actions, negative and positive (keyboard steering) -> -1, 0, 1
## Digital sources can be slewed with rate_per_s so a key does not jump the
## steering from centre to full lock in one tick.

enum Kind { JOY_AXIS, JOY_BUTTON, ACTION, ACTION_PAIR }

const KIND_NAMES := {
	"joy_axis": Kind.JOY_AXIS,
	"joy_button": Kind.JOY_BUTTON,
	"action": Kind.ACTION,
	"action_pair": Kind.ACTION_PAIR,
}

var kind: Kind = Kind.ACTION
var device: int = -1
var device_name: String = ""
var index: int = 0
var action: StringName = &""
var negative_action: StringName = &""
var positive_action: StringName = &""
## Max change of a digital source's output per second; 0 = instant.
var rate_per_s: float = 0.0
var calibration := AxisCalibration.new()

var _value: float = 0.0
var _was_pressed: bool = false
## Joystick axes: Windows reports an axis only when it changes, so Godot reads
## 0.0 until the first event. For pedals that rest at +1, 0.0 means half
## pressed. The axis is treated as at rest until its reading first changes.
var _axis_first: float = NAN
var _axis_live: bool = false


## Builds a binding from one config entry. Returns null and appends to
## `problems` if the entry is unusable.
static func from_dict(d: Dictionary, bipolar: bool, problems: PackedStringArray) -> InputBinding:
	var type_name := String(d.get("type", ""))
	if not KIND_NAMES.has(type_name):
		problems.append("unknown binding type '%s'" % type_name)
		return null
	var b := InputBinding.new()
	b.kind = KIND_NAMES[type_name]
	b.device = int(d.get("device", -1))
	b.device_name = String(d.get("device_name", ""))
	b.index = int(d.get("index", 0))
	b.action = StringName(d.get("action", ""))
	b.negative_action = StringName(d.get("negative", ""))
	b.positive_action = StringName(d.get("positive", ""))
	b.rate_per_s = maxf(0.0, float(d.get("rate_per_s", 0.0)))
	match b.kind:
		Kind.JOY_AXIS:
			if b.index < 0 or b.index >= JOY_AXIS_MAX:
				problems.append("axis index %d outside 0..%d" % [b.index, JOY_AXIS_MAX - 1])
				return null
		Kind.JOY_BUTTON:
			if b.index < 0 or b.index >= JOY_BUTTON_MAX:
				problems.append("button index %d outside 0..%d" % [b.index, JOY_BUTTON_MAX - 1])
				return null
		Kind.ACTION:
			if not InputMap.has_action(b.action):
				problems.append("action '%s' not in the project input map" % b.action)
				return null
		Kind.ACTION_PAIR:
			for a: StringName in [b.negative_action, b.positive_action]:
				if not InputMap.has_action(a):
					problems.append("action '%s' not in the project input map" % a)
					return null
	for p: String in b.calibration.load_from(d, bipolar):
		problems.append(p)
	return b


## Analogue value of this source: -1..1 if the channel is bipolar, else 0..1.
func read_value(raw: RawInputState, delta: float) -> float:
	match kind:
		Kind.JOY_AXIS:
			var j := raw.find_joypad(device, device_name)
			# No device connected: report rest, not a stale or random value.
			if j == null:
				_axis_first = NAN      # plugged in again: at rest until it moves, or a pedal reads half pressed
				_axis_live = false
				return 0.0
			var a: float = j.axes[index]
			if not _axis_live:
				if is_nan(_axis_first):
					_axis_first = a
				if a == _axis_first:
					return 0.0
				_axis_live = true
			return calibration.apply(a)
		Kind.JOY_BUTTON:
			return _slew(1.0 if read_pressed(raw) else 0.0, delta)
		Kind.ACTION:
			return _slew(calibration.shape(raw.action(action)), delta)
		Kind.ACTION_PAIR:
			var target := raw.action(positive_action) - raw.action(negative_action)
			return _slew(signf(target) * calibration.shape(absf(target)), delta)
	return 0.0


func read_pressed(raw: RawInputState) -> bool:
	match kind:
		Kind.JOY_BUTTON:
			var j := raw.find_joypad(device, device_name)
			return j != null and j.buttons[index] != 0
		Kind.ACTION:
			return raw.action(action) > 0.5
		Kind.JOY_AXIS:
			return read_value(raw, 0.0) > 0.5
		Kind.ACTION_PAIR:
			return absf(raw.action(positive_action) - raw.action(negative_action)) > 0.5
	return false


## true only on the update where the source goes from released to pressed.
func just_pressed(raw: RawInputState) -> bool:
	var now := read_pressed(raw)
	var edge := now and not _was_pressed
	_was_pressed = now
	return edge


func reset_state() -> void:
	_value = 0.0
	_was_pressed = false
	_axis_first = NAN
	_axis_live = false


func describe() -> String:
	match kind:
		Kind.JOY_AXIS:
			return "joy %s axis %d" % [_device_text(), index]
		Kind.JOY_BUTTON:
			return "joy %s button %d" % [_device_text(), index]
		Kind.ACTION:
			return "action %s" % action
		Kind.ACTION_PAIR:
			return "actions %s/%s" % [negative_action, positive_action]
	return "?"


func _device_text() -> String:
	if not device_name.is_empty():
		return "'%s'" % device_name
	return "first" if device < 0 else str(device)


func _slew(target: float, delta: float) -> float:
	if rate_per_s <= 0.0 or delta <= 0.0:
		_value = target
	else:
		_value = move_toward(_value, target, rate_per_s * delta)
	return _value
