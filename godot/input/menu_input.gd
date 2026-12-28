class_name MenuInput
extends RefCounted
## Wheel and pad buttons for the menus: turns the menu_* commands of the controls config into
## events of Godot's ui_* actions, one set per connected device.
##
## Godot's defaults react to the D-pad and to axes 0/1 of every joypad. On the TMX those axes are
## the steering and the brake, so turning the wheel or touching the brake moved the menu; a wheel
## therefore gets buttons only, a pad also keeps its left stick. Godot's defaults have no pad or
## wheel button for select and back at all.

const ACTIONS := {"menu_up": &"ui_up", "menu_down": &"ui_down", "menu_left": &"ui_left", "menu_right": &"ui_right",
	"menu_accept": &"ui_accept", "menu_back": &"ui_cancel",
	"menu_tab_prev": &"menu_tab_prev", "menu_tab_next": &"menu_tab_next"}   ## the last two are the game's own (PadMenus)
const STICK := {&"ui_left": [JOY_AXIS_LEFT_X, -1.0], &"ui_right": [JOY_AXIS_LEFT_X, 1.0],
	&"ui_up": [JOY_AXIS_LEFT_Y, -1.0], &"ui_down": [JOY_AXIS_LEFT_Y, 1.0]}


## Applies the saved config now and whenever a device is plugged in or out.
static func start() -> void:
	if not Input.joy_connection_changed.is_connected(_on_joy_changed):
		Input.joy_connection_changed.connect(_on_joy_changed)
	apply()


static func _on_joy_changed(_device: int, _connected: bool) -> void:
	apply()


## joypads: device id -> name; {} = what is connected now.
static func apply(store: ControlsStore = null, joypads: Dictionary = {}) -> void:
	if store == null:
		store = ControlsStore.open()
	if joypads.is_empty():
		for id: int in Input.get_connected_joypads():
			joypads[id] = Input.get_joy_name(id)
	RawInputState.wheels = {}
	for id: int in joypads:
		if is_wheel(String(joypads[id]), store):
			RawInputState.wheels[id] = true
	PadDevice.read_labels(store)
	for action: StringName in ACTIONS.values():
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for e: InputEvent in InputMap.action_get_events(action):
			if e is InputEventJoypadButton or e is InputEventJoypadMotion:
				InputMap.action_erase_event(action, e)
	for id: int in joypads:
		var wheel := RawInputState.wheels.has(id)
		for cmd: String in ACTIONS:
			var e := _event(store.command_binding("wheel" if wheel else "gamepad", cmd), id, String(joypads[id]))
			if e != null:
				InputMap.action_add_event(ACTIONS[cmd], e)
		if not wheel:
			for action: StringName in STICK:
				var m := InputEventJoypadMotion.new()
				m.device = id
				m.axis = STICK[action][0]
				m.axis_value = STICK[action][1]
				InputMap.action_add_event(action, m)


## The owner's TMX, or any device the "wheel" profile names.
static func is_wheel(joy_name: String, store: ControlsStore) -> bool:
	if joy_name.contains(ControlsStore.TMX_NAME):
		return true
	for ch: Array in ControlsStore.CHANNELS:
		var part := String(store.device_binding("wheel", ch[0]).get("device_name", ""))
		if part != "" and joy_name.to_lower().contains(part.to_lower()):
			return true
	return false


## First connected wheel's name, or "".
static func connected_wheel(store: ControlsStore) -> String:
	for id: int in Input.get_connected_joypads():
		if is_wheel(Input.get_joy_name(id), store):
			return Input.get_joy_name(id)
	return ""


static func _event(b: Dictionary, device: int, joy_name: String) -> InputEvent:
	var part := String(b.get("device_name", ""))
	if part != "" and not joy_name.to_lower().contains(part.to_lower()):
		return null
	match String(b.get("type", "")):
		"joy_button":
			var e := InputEventJoypadButton.new()
			e.device = device
			e.button_index = int(b.get("index", 0)) as JoyButton
			return e
		"joy_axis":
			var m := InputEventJoypadMotion.new()
			m.device = device
			m.axis = int(b.get("index", 0)) as JoyAxis
			m.axis_value = signf(float(b.get("max", 1.0)) - float(b.get("min", 0.0)))
			return m
	return null
