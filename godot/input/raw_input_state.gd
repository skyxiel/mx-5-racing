class_name RawInputState
extends RefCounted
## Snapshot of the raw devices at one instant, before any calibration (§15).
##
## Raw values are exactly what Godot reports: joystick axes in -1..1 (Godot's
## own scaling of the device's integer range), buttons pressed or not, and the
## raw strength of each keyboard action. Nothing here knows what "throttle" is.

## One connected joypad / wheel / pedal set as Godot sees it.
class Joypad:
	var id: int = -1
	var name: String = ""
	var guid: String = ""
	var axes := PackedFloat32Array()
	var buttons := PackedByteArray()

	func pressed_buttons() -> PackedInt32Array:
		var out := PackedInt32Array()
		for i: int in buttons.size():
			if buttons[i] != 0:
				out.append(i)
		return out


## Ids of connected wheels (MenuInput keeps this up to date), and the pad touched last (PadDevice), -1 = none.
static var wheels := {}
static var preferred := -1

var joypads: Array[Joypad] = []
## Action name (StringName) -> raw strength 0..1, no action dead zone applied.
var actions: Dictionary = {}
var time_usec: int = 0


static func capture(action_names: Array[StringName]) -> RawInputState:
	var s := RawInputState.new()
	s.time_usec = Time.get_ticks_usec()
	for id: int in Input.get_connected_joypads():
		var j := Joypad.new()
		j.id = id
		j.name = Input.get_joy_name(id)
		j.guid = Input.get_joy_guid(id)
		j.axes.resize(JOY_AXIS_MAX)
		for a: int in JOY_AXIS_MAX:
			j.axes[a] = Input.get_joy_axis(id, a as JoyAxis)
		j.buttons.resize(JOY_BUTTON_MAX)
		for b: int in JOY_BUTTON_MAX:
			j.buttons[b] = 1 if Input.is_joy_button_pressed(id, b as JoyButton) else 0
		s.joypads.append(j)
	for action: StringName in action_names:
		if InputMap.has_action(action):
			s.actions[action] = Input.get_action_raw_strength(action)
	return s


## Finds a joypad: by name substring if given (device ids can change between
## sessions, names don't), otherwise by id; id -1 means the pad in use: the one touched last, else the first
## that is not a wheel, else the first connected.
func find_joypad(device: int, name_contains: String) -> Joypad:
	if not name_contains.is_empty():
		var needle := name_contains.to_lower()
		for j: Joypad in joypads:
			if j.name.to_lower().contains(needle):
				return j
		return null
	if device < 0:
		var first: Joypad = null
		for j: Joypad in joypads:
			if wheels.has(j.id):
				continue
			if j.id >= 0 and j.id == preferred:
				return j
			if first == null:
				first = j
		return first if first != null else (joypads[0] if not joypads.is_empty() else null)
	for j: Joypad in joypads:
		if j.id == device:
			return j
	return null


func action(name: StringName) -> float:
	return float(actions.get(name, 0.0))
