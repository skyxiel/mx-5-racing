class_name ControlsConfig
extends RefCounted
## Loads the controls JSON (config/controls/*.json) into profiles of bindings.
##
## A profile is a named device set ("keyboard", "gamepad", "wheel"). Each
## channel in a profile lists one or more bindings; the InputMapper uses the
## binding with the largest magnitude, so keyboard keys still work alongside a
## wheel. See config/controls/default_controls.json for the format.

const SCHEMA_VERSION := 1
const ANALOG_CHANNELS: Array[StringName] = [&"steering", &"throttle", &"brake", &"clutch", &"handbrake"]
const BUTTON_CHANNELS: Array[StringName] = [&"gear_up", &"gear_down"]
## Where a command is listened for. The same button may do one thing while driving and another in a menu.
enum Use { PRESS, HOLD, MENU }
## Every button command (not car controls), the one list behind the config loader, ControlsStore,
## the Settings rows and the wheel set-up screen: [name, title, use]. Optional per profile under "commands".
##   PRESS  fired once per press while driving (InputMapper.poll_commands -> drive scene run_command)
##   HOLD   active while held (InputMapper.command_held)
##   MENU   feeds Godot's ui_* actions (MenuInput), only used by the menus
const COMMAND_INFO := [
	[&"pause", "Pause menu", Use.PRESS],
	[&"reset_car", "Reset car", Use.PRESS],
	[&"camera_next", "Next camera", Use.PRESS],
	[&"look_left", "Look left (hold)", Use.HOLD],
	[&"look_right", "Look right (hold)", Use.HOLD],
	[&"look_back", "Look back (hold)", Use.HOLD],
	[&"restart_lap", "Restart lap", Use.PRESS],
	[&"garage", "Garage", Use.PRESS],
	[&"look_minimap_zoom", "Minimap zoom", Use.PRESS],
	[&"test_pad", "Test pad / TT start", Use.PRESS],
	[&"ffb_settings", "Force-feedback panel", Use.PRESS],
	[&"screenshot", "Screenshot", Use.PRESS],
	[&"debug_overlay", "Debug overlay", Use.PRESS],
	[&"fps_counter", "Frame-rate counter", Use.PRESS],
	[&"headlights", "Headlights", Use.PRESS],
	[&"get_out", "Get out of the car, get in", Use.PRESS],
	[&"next_profile", "Next controls profile", Use.PRESS],
	[&"next_map", "Next map", Use.PRESS],
	[&"menu_up", "Menu up", Use.MENU],
	[&"menu_down", "Menu down", Use.MENU],
	[&"menu_left", "Menu left", Use.MENU],
	[&"menu_right", "Menu right", Use.MENU],
	[&"menu_accept", "Menu select", Use.MENU],
	[&"menu_back", "Menu back", Use.MENU],
	[&"menu_tab_prev", "Menu previous tab", Use.MENU],
	[&"menu_tab_next", "Menu next tab", Use.MENU],
]
static var COMMANDS: Array[StringName] = _command_names()


## Channel name -> Array[InputBinding].
class Profile:
	var name: String = ""
	var description: String = ""
	var channels: Dictionary = {}
	## Command name -> Array[InputBinding] (only joy_button / action bindings make sense here).
	var commands: Dictionary = {}
	## One press pulls the handbrake, the next releases it (buttons and keys; a lever axis is never latched).
	var handbrake_toggle := false

	func command_bindings(command: StringName) -> Array[InputBinding]:
		var out: Array[InputBinding] = []
		out.assign(commands.get(command, []))
		return out

	func bindings(channel: StringName) -> Array[InputBinding]:
		var out: Array[InputBinding] = []
		out.assign(channels.get(channel, []))
		return out

	func reset_state() -> void:
		for list: Array in channels.values():
			for b: InputBinding in list:
				b.reset_state()
		for list: Array in commands.values():
			for b: InputBinding in list:
				b.reset_state()


## Channels added after files were already saved: a file without one gets this, so the key works at once.
const ADDED_LATER := {&"handbrake": [{"type": "action", "action": "handbrake", "rate_per_s": 8.0}]}

var path: String = ""
var profiles: Dictionary = {}  # String -> Profile, in file order
var active_profile: String = ""
## Human-readable problems found while loading. Empty = clean load.
var problems := PackedStringArray()


static func _command_names() -> Array[StringName]:
	var out: Array[StringName] = []
	for c: Array in COMMAND_INFO:
		out.append(c[0])
	return out


static func command_use(command: StringName) -> Use:
	for c: Array in COMMAND_INFO:
		if c[0] == command:
			return c[2]
	return Use.PRESS


static func load_file(file_path: String) -> ControlsConfig:
	var cfg := ControlsConfig.new()
	cfg.path = file_path
	var text := FileAccess.get_file_as_string(DataPath.at(file_path))
	if text.is_empty():
		cfg.problems.append("cannot read %s (%s)" % [file_path, error_string(FileAccess.get_open_error())])
		return cfg
	var json := JSON.new()
	if json.parse(text) != OK:
		cfg.problems.append("%s line %d: %s" % [file_path, json.get_error_line(), json.get_error_message()])
		return cfg
	if typeof(json.data) != TYPE_DICTIONARY:
		cfg.problems.append("%s: top level must be an object" % file_path)
		return cfg
	cfg._parse(json.data)
	return cfg


func is_valid() -> bool:
	return profiles.has(active_profile)


func active() -> Profile:
	return profiles.get(active_profile)


func profile_names() -> PackedStringArray:
	return PackedStringArray(profiles.keys())


func _parse(root: Dictionary) -> void:
	var version := int(root.get("schema_version", -1))
	if version != SCHEMA_VERSION:
		problems.append("schema_version %d, expected %d" % [version, SCHEMA_VERSION])
	var raw_profiles: Variant = root.get("profiles", {})
	if typeof(raw_profiles) != TYPE_DICTIONARY or (raw_profiles as Dictionary).is_empty():
		problems.append("no profiles defined")
		return
	for pname: String in (raw_profiles as Dictionary):
		var pd: Variant = raw_profiles[pname]
		if typeof(pd) != TYPE_DICTIONARY:
			problems.append("profile '%s' is not an object" % pname)
			continue
		profiles[pname] = _parse_profile(pname, pd)
	active_profile = String(root.get("active_profile", ""))
	if not profiles.has(active_profile):
		problems.append("active_profile '%s' not found, using '%s'" % [active_profile, profiles.keys()[0]])
		active_profile = profiles.keys()[0]


func _parse_profile(pname: String, pd: Dictionary) -> Profile:
	var p := Profile.new()
	p.name = pname
	p.description = String(pd.get("description", ""))
	p.handbrake_toggle = bool(pd.get("handbrake_toggle", false))
	for channel: StringName in ANALOG_CHANNELS + BUTTON_CHANNELS:
		var list: Array[InputBinding] = []
		var entries: Variant = pd.get(String(channel), ADDED_LATER.get(channel, []))
		if typeof(entries) != TYPE_ARRAY:
			problems.append("%s.%s must be a list" % [pname, channel])
			entries = []
		if (entries as Array).is_empty() and not ADDED_LATER.has(channel):
			problems.append("%s.%s has no bindings" % [pname, channel])
		for e: Variant in entries:
			if typeof(e) != TYPE_DICTIONARY:
				problems.append("%s.%s: binding is not an object" % [pname, channel])
				continue
			var local := PackedStringArray()
			var b := InputBinding.from_dict(e, channel == &"steering", local)
			for msg: String in local:
				problems.append("%s.%s: %s" % [pname, channel, msg])
			if b != null:
				list.append(b)
		p.channels[channel] = list
	var cmds: Variant = pd.get("commands", {})
	if typeof(cmds) != TYPE_DICTIONARY:
		problems.append("%s.commands must be an object" % pname)
		cmds = {}
	for cname: String in (cmds as Dictionary):
		if cname.begins_with("_"):
			continue
		if not COMMANDS.has(StringName(cname)):
			problems.append("%s.commands: unknown command '%s'" % [pname, cname])
			continue
		var clist: Array[InputBinding] = []
		var centries: Variant = cmds[cname]
		if typeof(centries) != TYPE_ARRAY:
			problems.append("%s.commands.%s must be a list" % [pname, cname])
			continue
		for e: Variant in centries:
			if typeof(e) != TYPE_DICTIONARY:
				continue
			var local := PackedStringArray()
			var b := InputBinding.from_dict(e, false, local)
			for msg: String in local:
				problems.append("%s.commands.%s: %s" % [pname, cname, msg])
			if b != null:
				clist.append(b)
		p.commands[StringName(cname)] = clist
	return p
