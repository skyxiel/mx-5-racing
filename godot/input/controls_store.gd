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
	["clutch", "Clutch"], ["gear_up", "Shift up"], ["gear_down", "Shift down"]]
## Channels shown on the Controls tab: [channel, title, axis?]
const CHANNELS := [["steering", "Steering", true], ["throttle", "Throttle", true], ["brake", "Brake", true], ["clutch", "Clutch", true],
	["gear_up", "Shift up", false], ["gear_down", "Shift down", false]]
const COMMAND_TITLES := {"camera_next": "Next camera", "reset_car": "Reset car", "restart_lap": "Restart lap",
	"test_pad": "Test pad / TT start", "garage": "Garage", "pause": "Pause menu", "ffb_settings": "FFB panel",
	"screenshot": "Screenshot"}

var raw: Dictionary = {}
var path := USER_PATH


static func config_path(use_user := true) -> String:
	return USER_PATH if use_user and FileAccess.file_exists(USER_PATH) else DEFAULT_PATH


static func open(file_path: String = USER_PATH) -> ControlsStore:
	var s := ControlsStore.new()
	s.path = file_path
	var src := file_path if FileAccess.file_exists(file_path) else DEFAULT_PATH
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(src))
	s.raw = d if d is Dictionary else {}
	return s


func save() -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(raw, "  "))
	return true


func restore_defaults() -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(DEFAULT_PATH))
	raw = d if d is Dictionary else {}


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
	if prof.get("commands") is Dictionary:
		(prof["commands"] as Dictionary).erase(cmd)


## Readable text for a binding dictionary.
static func describe(b: Dictionary) -> String:
	if b.is_empty():
		return "(none)"
	match String(b.get("type", "")):
		"joy_axis":
			return "Axis %d  (%.2f -> %.2f, dead zone %.2f)" % [int(b.get("index", 0)), float(b.get("min", -1)), float(b.get("max", 1)), float(b.get("deadzone", 0))]
		"joy_button":
			return "Button %d" % int(b.get("index", 0))
		"action":
			return "Key: " + String(b.get("action", ""))
	return String(b.get("type", "?"))


# ------------------------------------------------------------ keyboard keys --

## Applies saved keyboard keys to the project input actions (replacing their key events).
static func apply_keybinds(file_path: String = KEYBINDS_PATH) -> void:
	if not FileAccess.file_exists(file_path):
		return
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(file_path))
	if not (d is Dictionary):
		return
	for action: String in d:
		if InputMap.has_action(action):
			set_action_key(action, int(d[action]))


static func set_action_key(action: String, code: int) -> void:
	for e: InputEvent in InputMap.action_get_events(action):
		if e is InputEventKey:
			InputMap.action_erase_event(action, e)
	var k := InputEventKey.new()
	k.physical_keycode = code as Key
	InputMap.action_add_event(action, k)


## First key of an action (physical keycode) or KEY_NONE.
static func action_key(action: String) -> int:
	for e: InputEvent in InputMap.action_get_events(action):
		if e is InputEventKey:
			return int((e as InputEventKey).physical_keycode)
	return KEY_NONE


static func save_keybind(action: String, code: int, file_path: String = KEYBINDS_PATH) -> void:
	var d: Dictionary = {}
	if FileAccess.file_exists(file_path):
		var x: Variant = JSON.parse_string(FileAccess.get_file_as_string(file_path))
		if x is Dictionary:
			d = x
	d[action] = code
	var f := FileAccess.open(file_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(d, "  "))
	set_action_key(action, code)
