class_name ControlsStore
extends RefCounted
## The player's copy of the controls config. Rebinding edits user://controls.json
## (a copy of config/controls/default_controls.json, same format, read by
## ControlsConfig/InputMapper); "Restore defaults" deletes it. Keyboard keys for the
## car controls are project input actions, saved in user://keybinds.json and
## applied to the InputMap at start (apply_keybinds).

const DEFAULT_PATH := "res://config/controls/default_controls.json"
const USER_PATH := "user://controls.json"
const KEYBINDS_PATH := "user://keybinds.json"
## Car-control input actions a player may rebind (keyboard).
const KEY_ACTIONS := [["throttle", "Throttle"], ["brake", "Brake"], ["steer_left", "Steer left"], ["steer_right", "Steer right"],
	["clutch", "Clutch"], ["handbrake", "Handbrake"], ["gear_up", "Shift up"], ["gear_down", "Shift down"]]
## Channels shown on the Controls tab: [channel, title, axis?]
const CHANNELS := [["steering", "Steering", true], ["throttle", "Throttle", true], ["brake", "Brake", true], ["clutch", "Clutch", true],
	["handbrake", "Handbrake", false], ["gear_up", "Shift up", false], ["gear_down", "Shift down", false]]
const DEVICE_TYPES := ["joy_axis", "joy_button"]
## Part of the joypad name of the owner's Thrustmaster TMX (drive_test.gd WHEEL_NAMES).
const TMX_NAME := "B67F"
## Godot always reports a D-pad (hat) as buttons 11-14, also on a device it has no mapping for.
const DPAD_NAMES := {11: "D-pad up", 12: "D-pad down", 13: "D-pad left", 14: "D-pad right"}
const PADDLE_NAMES := {0: "Left paddle", 1: "Right paddle"}   ## TMX, measured 2026-12-18
const PAD_NAMES := {0: "A / Cross", 1: "B / Circle", 2: "X / Square", 3: "Y / Triangle", 4: "View / Back", 5: "Guide",
	6: "Menu / Start", 7: "Left stick click", 8: "Right stick click", 9: "Left shoulder", 10: "Right shoulder"}
## Command -> title, from ControlsConfig.COMMAND_INFO.
static var COMMAND_TITLES: Dictionary = _command_titles()

var raw: Dictionary = {}
var path := USER_PATH


static func _command_titles() -> Dictionary:
	var out := {}
	for c: Array in ControlsConfig.COMMAND_INFO:
		out[String(c[0])] = c[1]
	return out


static func config_path(use_user := true) -> String:
	return USER_PATH if use_user and SaveStore.exists(USER_PATH) else DEFAULT_PATH


static func open(file_path: String = USER_PATH) -> ControlsStore:
	var s := ControlsStore.new()
	s.path = file_path
	s.raw = SaveStore.read(file_path)
	if s.raw.is_empty():
		s.raw = SaveStore.read(DataPath.at(DEFAULT_PATH))
	else:
		s.add_missing()
	return s


## Files saved before the menu commands and the handbrake existed get their defaults (not written until save()).
func add_missing() -> void:
	var defaults: Variant = JSON.parse_string(FileAccess.get_file_as_string(DataPath.at(DEFAULT_PATH)))
	if not (defaults is Dictionary):
		return
	for p: String in profile_names():
		var from: Variant = (defaults.get("profiles", {}) as Dictionary).get(p, {}).get("commands", {})
		var prof := profile(p)
		for ch: StringName in ControlsConfig.ADDED_LATER:
			if not prof.has(String(ch)):
				var list: Array = (defaults.get("profiles", {}) as Dictionary).get(p, {}).get(String(ch), ControlsConfig.ADDED_LATER[ch]).duplicate(true)
				# A button the player already uses for something else is not taken.
				prof[String(ch)] = list.filter(func(b: Dictionary) -> bool: return users_of(p, b, String(ch)).is_empty())
		if not (from is Dictionary):
			continue
		if not (prof.get("commands") is Dictionary):
			prof["commands"] = {}
		for c: Array in ControlsConfig.COMMAND_INFO:
			var cmd := String(c[0])
			if c[2] == ControlsConfig.Use.MENU and from.has(cmd) and not prof["commands"].has(cmd):
				prof["commands"][cmd] = from[cmd]


func save() -> bool:
	return SaveStore.write(path, raw)


func restore_defaults() -> void:
	SaveStore.remove(path)
	raw = SaveStore.read(DataPath.at(DEFAULT_PATH))


func profile_names() -> PackedStringArray:
	return PackedStringArray((raw.get("profiles", {}) as Dictionary).keys())


func profile(p: String) -> Dictionary:
	return (raw.get("profiles", {}) as Dictionary).get(p, {})


## First device (joy_axis / joy_button) binding of a channel, or {}.
func device_binding(p: String, channel: String) -> Dictionary:
	for b: Variant in profile(p).get(channel, []):
		if b is Dictionary and String(b.get("type", "")) in ["joy_axis", "joy_button"]:
			return b
	return {}


## Replaces (or adds, first in the list) the device binding of a channel.
func set_device_binding(p: String, channel: String, b: Dictionary) -> void:
	var prof := profile(p)
	if prof.is_empty():
		return
	var list: Array = prof.get(channel, [])
	for i in list.size():
		if list[i] is Dictionary and String(list[i].get("type", "")) in ["joy_axis", "joy_button"]:
			var keep_name: String = String(list[i].get("device_name", ""))
			if keep_name != "" and not b.has("device_name"):
				b["device_name"] = keep_name
			list[i] = b
			prof[channel] = list
			return
	list.insert(0, b)
	prof[channel] = list


func command_binding(p: String, cmd: String) -> Dictionary:
	var c: Dictionary = profile(p).get("commands", {})
	for b: Variant in c.get(cmd, []):
		if b is Dictionary:
			return b
	return {}


func set_command_binding(p: String, cmd: String, b: Dictionary) -> void:
	var prof := profile(p)
	if prof.is_empty():
		return
	if not (prof.get("commands") is Dictionary):
		prof["commands"] = {}
	prof["commands"][cmd] = [b]


func clear_command_binding(p: String, cmd: String) -> void:
	var prof := profile(p)
	if prof.is_empty():
		return
	if not (prof.get("commands") is Dictionary):
		prof["commands"] = {}
	prof["commands"][cmd] = []   # an empty list: cleared on purpose, so no default comes back


## Removes the wheel/pad binding of a car control; its keyboard binding stays.
func clear_device_binding(p: String, channel: String) -> void:
	var list: Array = profile(p).get(channel, [])
	for i in range(list.size() - 1, -1, -1):
		if list[i] is Dictionary and String(list[i].get("type", "")) in DEVICE_TYPES:
			list.remove_at(i)


## The device a profile steers with is plugged in (by name). A profile set up for one wheel is not
## chosen because some other pad is connected.
static func wheel_connected(cfg: ControlsConfig, names: PackedStringArray, p := "wheel") -> bool:
	if cfg == null or not cfg.profiles.has(p):
		return false
	for b: InputBinding in (cfg.profiles[p] as ControlsConfig.Profile).bindings(&"steering"):
		if b.kind != InputBinding.Kind.JOY_AXIS or b.device_name == "":
			continue
		for n: String in names:
			if n.to_lower().contains(b.device_name.to_lower()):
				return true
	return false


static func joypad_names() -> PackedStringArray:
	var out := PackedStringArray()
	for id: int in Input.get_connected_joypads():
		out.append(Input.get_joy_name(id))
	return out


## Who already uses a keyboard key: [[action, title, is_car_control], ...]. "keys" are the game keys (GameSettings).
static func key_users(code: int, except: String, settings: GameSettings) -> Array:
	var out: Array = []
	for a: Array in KEY_ACTIONS:
		if a[0] == except:
			continue
		for e: InputEvent in InputMap.action_get_events(a[0]):
			if e is InputEventKey and int((e as InputEventKey).physical_keycode) == code:
				out.append([a[0], a[1], true])
				break
	for cmd: String in GameSettings.DEFAULT_KEYS:
		if cmd != except and settings.key(cmd) == code:
			out.append([cmd, GameSettings.KEY_TITLES.get(cmd, cmd), false])
	return out


## Every button action of a profile: [[name, title, ControlsConfig.Use, is_channel], ...].
static func button_actions() -> Array:
	var out: Array = []
	for ch: Array in CHANNELS:
		if not ch[2]:
			out.append([ch[0], ch[1], ControlsConfig.Use.PRESS, true])
	for c: Array in ControlsConfig.COMMAND_INFO:
		out.append([String(c[0]), c[1], c[2], false])
	return out


## Actions already on the control of binding b: [[name, title, is_channel], ...].
## A driving action and a menu action may share a button; "pause" is live in both.
func users_of(p: String, b: Dictionary, except: String) -> Array:
	var out: Array = []
	var in_menu := ControlsConfig.command_use(StringName(except)) == ControlsConfig.Use.MENU
	for a: Array in button_actions():
		if a[0] == except:
			continue
		if except != "pause" and a[0] != "pause" and in_menu != (a[2] == ControlsConfig.Use.MENU):
			continue
		if same_control(device_binding(p, a[0]) if a[3] else command_binding(p, a[0]), b):
			out.append([a[0], a[1], a[3]])
	return out


## True when two bindings read the same button (or the same half of an axis).
static func same_control(a: Dictionary, b: Dictionary) -> bool:
	if a.is_empty() or b.is_empty() or a.get("type") != b.get("type") or not (String(a.type) in DEVICE_TYPES):
		return false
	if int(a.get("index", 0)) != int(b.get("index", 0)):
		return false
	var na := String(a.get("device_name", "")).to_lower()
	var nb := String(b.get("device_name", "")).to_lower()
	if na != "" and nb != "" and not na.contains(nb) and not nb.contains(na):
		return false
	return a.type == "joy_button" or signf(float(a.get("max", 1)) - float(a.get("min", 0))) == signf(float(b.get("max", 1)) - float(b.get("min", 0)))


## "Left paddle (button 0)", "D-pad up", "Button 7"; device_name "" = a standard gamepad.
static func button_name(index: int, device_name: String) -> String:
	if DPAD_NAMES.has(index):
		return DPAD_NAMES[index]
	if device_name.contains(TMX_NAME) and PADDLE_NAMES.has(index):
		return "%s (button %d)" % [PADDLE_NAMES[index], index]
	if device_name == "" and PAD_NAMES.has(index):
		return "%s (button %d)" % [PAD_NAMES[index], index]
	return "Button %d" % index


## Readable text for a binding dictionary.
static func describe(b: Dictionary) -> String:
	if b.is_empty():
		return "(none)"
	match String(b.get("type", "")):
		"joy_axis":
			return "Axis %d  (%.2f -> %.2f, dead zone %.2f)" % [int(b.get("index", 0)), float(b.get("min", -1)), float(b.get("max", 1)), float(b.get("deadzone", 0))]
		"joy_button":
			return button_name(int(b.get("index", 0)), String(b.get("device_name", "")))
		"action":
			return "Key: " + String(b.get("action", ""))
	return String(b.get("type", "?"))


# ------------------------------------------------------------ keyboard keys --

## Applies saved keyboard keys to the project input actions (replacing their key events),
## and the wheel/pad menu buttons to the ui_* actions. Game calls this once at start.
static func apply_keybinds(file_path: String = KEYBINDS_PATH) -> void:
	MenuInput.start()
	var d := SaveStore.read(file_path)
	for action: String in d:
		if InputMap.has_action(action):
			set_action_key(action, int(d[action]))


static func set_action_key(action: String, code: int) -> void:
	for e: InputEvent in InputMap.action_get_events(action):
		if e is InputEventKey:
			InputMap.action_erase_event(action, e)
	if code == KEY_NONE:
		return
	var k := InputEventKey.new()
	k.physical_keycode = code as Key
	InputMap.action_add_event(action, k)


## Takes one key away from an action; its other keys stay.
static func free_key(action: String, code: int, file_path: String = KEYBINDS_PATH) -> void:
	for e: InputEvent in InputMap.action_get_events(action):
		if e is InputEventKey and int((e as InputEventKey).physical_keycode) == code:
			InputMap.action_erase_event(action, e)
	save_keybind(action, action_key(action), file_path)


## First key of an action (physical keycode) or KEY_NONE.
static func action_key(action: String) -> int:
	for e: InputEvent in InputMap.action_get_events(action):
		if e is InputEventKey:
			return int((e as InputEventKey).physical_keycode)
	return KEY_NONE


static func save_keybind(action: String, code: int, file_path: String = KEYBINDS_PATH) -> void:
	var d := SaveStore.read(file_path)
	d[action] = code
	SaveStore.write(file_path, d)
	set_action_key(action, code)
