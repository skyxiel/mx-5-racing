class_name ControlsConfig
extends RefCounted
## Loads the controls JSON (config/controls/*.json) into profiles of bindings.
##
## A profile is a named device set ("keyboard", "gamepad", "wheel"). Each
## channel in a profile lists one or more bindings; the InputMapper uses the
## binding with the largest magnitude, so keyboard keys still work alongside a
## wheel. See config/controls/default_controls.json for the format.

const SCHEMA_VERSION := 1
const ANALOG_CHANNELS: Array[StringName] = [&"steering", &"throttle", &"brake", &"clutch"]
const BUTTON_CHANNELS: Array[StringName] = [&"gear_up", &"gear_down"]
## Game commands (not car controls), optional per profile under "commands": fired once per press.
## restart_lap and screenshot added with the menus (2026-12-19); garage opens the garage screen.
const COMMANDS: Array[StringName] = [&"camera_next", &"reset_car", &"test_pad", &"garage", &"pause", &"ffb_settings", &"restart_lap", &"screenshot"]


## Channel name -> Array[InputBinding].
class Profile:
	var name: String = ""
	var description: String = ""
	var channels: Dictionary = {}
	## Command name -> Array[InputBinding] (only joy_button / action bindings make sense here).
	var commands: Dictionary = {}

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


var path: String = ""
var profiles: Dictionary = {}  # String -> Profile, in file order
var active_profile: String = ""
## Human-readable problems found while loading. Empty = clean load.
var problems := PackedStringArray()


static func load_file(file_path: String) -> ControlsConfig:
	var cfg := ControlsConfig.new()
	cfg.path = file_path
	var text := FileAccess.get_file_as_string(file_path)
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
	for channel: StringName in ANALOG_CHANNELS + BUTTON_CHANNELS:
		var list: Array[InputBinding] = []
		var entries: Variant = pd.get(String(channel), [])
		if typeof(entries) != TYPE_ARRAY:
			problems.append("%s.%s must be a list" % [pname, channel])
			entries = []
		if (entries as Array).is_empty():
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
