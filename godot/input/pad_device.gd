class_name PadDevice
extends RefCounted
## Which controller the player is using now: the one touched last. A pad and a wheel can both stay plugged in.

const MOVED := 0.35                  ## [raw] axis travel that counts as touching a control, above stick drift and wheel shake
## Part of the names pads report. Anything else (wheels, pedal sets, levers) is not treated as a pad.
const PAD_NAMES := ["xbox", "x-box", "xinput", "gamepad", "game pad", "dualshock", "dualsense", "ps4 controller", "ps5 controller", "wireless controller", "pro controller"]
const SHORT := {0: "A", 1: "B", 2: "X", 3: "Y", 4: "View", 5: "Guide", 6: "Menu", 7: "Left stick click", 8: "Right stick click", 9: "LB", 10: "RB",
	11: "D-pad up", 12: "D-pad down", 13: "D-pad left", 14: "D-pad right"}
const AXES := {0: ["Left stick left", "Left stick right"], 1: ["Left stick up", "Left stick down"], 2: ["Right stick left", "Right stick right"],
	3: ["Right stick up", "Right stick down"], 4: ["LT", "LT"], 5: ["RT", "RT"]}

static var last := -1                ## joypad id touched last, -1 = none yet
static var on_pad := false           ## the last thing touched was a pad (not a wheel, mouse or keyboard): on-screen help shows pad buttons
static var _rest := {}               ## joypad id -> axis readings when it was last touched
static var _labels := {}             ## command -> short button name in the pad profile


## Known by its name, and not the wheel the player set up.
static func is_pad(id: int) -> bool:
	return not RawInputState.wheels.has(id) and is_pad_name(Input.get_joy_name(id))


static func is_pad_name(joy_name: String) -> bool:
	var n := joy_name.to_lower()
	return PAD_NAMES.any(func(p: String) -> bool: return n.contains(p))


## Call once a frame. True when the player went over to another controller.
static func poll() -> bool:
	var ids := Input.get_connected_joypads()
	if last >= 0 and not ids.has(last):
		_rest.erase(last)
		last = -1
		on_pad = false
	for id: int in ids:
		if not _touched(id) or (id == last and on_pad == not RawInputState.wheels.has(id)):
			continue
		return use(id)
	return false


## The player touched this controller. True if another one was in use before.
static func use(id: int) -> bool:
	var other := id != last
	last = id
	on_pad = not RawInputState.wheels.has(id)
	if on_pad:
		RawInputState.preferred = id
	return other


## The controller touched last is a pad, whatever the mouse and keyboard did since.
static func pad_last() -> bool:
	return last >= 0 and not RawInputState.wheels.has(last)


static func _touched(id: int) -> bool:
	for b: int in 15:                # face, shoulder, stick and D-pad buttons
		if Input.is_joy_button_pressed(id, b as JoyButton):
			_keep(id)
			return true
	if not _rest.has(id):
		_keep(id)
		return false
	var rest: PackedFloat32Array = _rest[id]
	for a: int in 6:
		if absf(Input.get_joy_axis(id, a as JoyAxis) - rest[a]) > MOVED:
			_keep(id)
			return true
	return false


static func _keep(id: int) -> void:
	var now := PackedFloat32Array()
	for a: int in 6:
		now.append(Input.get_joy_axis(id, a as JoyAxis))
	_rest[id] = now


## Reads the pad's button names from the saved controls (MenuInput calls this whenever they change).
static func read_labels(store: ControlsStore) -> void:
	_labels = {}
	for c: Array in ControlsConfig.COMMAND_INFO:
		_labels[c[0]] = label_of(store.command_binding("gamepad", String(c[0])))


## Short name of a pad binding: "A", "LB", "Right stick left"; "" = none.
static func label_of(b: Dictionary) -> String:
	match String(b.get("type", "")):
		"joy_button":
			return SHORT.get(int(b.get("index", -1)), "Button %d" % int(b.get("index", -1)))
		"joy_axis":
			return (AXES.get(int(b.get("index", -1)), ["Axis %d" % int(b.get("index", -1))]) as Array)[-1 if float(b.get("max", 1.0)) > float(b.get("min", 0.0)) else 0]
	return ""


static func label(cmd: StringName) -> String:
	return _labels.get(cmd, "")


## What to press for a game command: the pad's button while a pad is in use, else the keyboard key.
static func prompt(cmd: StringName) -> String:
	if on_pad and label(cmd) != "":
		return label(cmd)
	var game := (Engine.get_main_loop() as SceneTree).root.get_node("Game")   # by path: tests compile this before the autoloads exist
	return OS.get_keycode_string(game.settings.key(String(cmd)))
