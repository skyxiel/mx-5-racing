class_name ControlPresets
extends RefCounted
## The player's own named control set-ups: every profile's bindings plus the keyboard keys, in one file.
## The built-in controls are config/controls/default_controls.json and are never written to.
## Functions return "" or a plain-English reason, so a screen can show it as it is.

const PATH := "user://control_presets.json"
const MAX_NAME := 40


static func names(path := PATH) -> PackedStringArray:
	var out := PackedStringArray((_all(path).presets as Dictionary).keys())
	out.sort()
	return out


## Saves what is in use now. An existing name is only replaced with overwrite = true.
static func save_current(name: String, store: ControlsStore, settings: GameSettings, overwrite := false, path := PATH) -> String:
	var all := _all(path)
	var why := _name_problem(name, all, overwrite)
	if why != "":
		return why
	var keys := {}
	for a: Array in ControlsStore.KEY_ACTIONS:
		keys[a[0]] = ControlsStore.action_key(a[0])
	var game_keys := {}
	for cmd: String in GameSettings.DEFAULT_KEYS:
		game_keys[cmd] = settings.key(cmd)
	all.presets[name.strip_edges()] = {"controls": store.raw.duplicate(true), "driving_keys": keys, "game_keys": game_keys,
		"profile": String(settings.get_value("controls", "profile"))}
	return _write(all, path)


## Puts a preset in use. The controls now in use are replaced, so the screen offers to save them first.
static func load_into(name: String, store: ControlsStore, settings: GameSettings, path := PATH, keybinds := ControlsStore.KEYBINDS_PATH) -> String:
	var p: Variant = (_all(path).presets as Dictionary).get(name)
	if not (p is Dictionary) or not (p.get("controls") is Dictionary) or not (p.controls.get("profiles") is Dictionary):
		return "That preset could not be read."
	store.raw = (p.controls as Dictionary).duplicate(true)
	store.add_missing()
	if not store.save():
		return "The controls could not be saved."
	for action: String in p.get("driving_keys", {}):
		if InputMap.has_action(action) and int(p.driving_keys[action]) != KEY_NONE:
			ControlsStore.save_keybind(action, int(p.driving_keys[action]), keybinds)
	for cmd: String in p.get("game_keys", {}):
		if GameSettings.DEFAULT_KEYS.has(cmd):
			settings.set_key(cmd, int(p.game_keys[cmd]))
	settings.set_value("controls", "profile", String(p.get("profile", "auto")))
	return "" if settings.save() else "The game keys could not be saved."


static func rename(from: String, to: String, path := PATH) -> String:
	return _copy(from, to, true, path)


static func duplicate_as(from: String, to: String, path := PATH) -> String:
	return _copy(from, to, false, path)


static func delete(name: String, path := PATH) -> String:
	var all := _all(path)
	if not (all.presets as Dictionary).erase(name):
		return "There is no preset called %s." % name
	return _write(all, path)


static func _copy(from: String, to: String, move: bool, path: String) -> String:
	var all := _all(path)
	if not all.presets.has(from):
		return "There is no preset called %s." % from
	var why := _name_problem(to, all, false)
	if why != "":
		return why
	all.presets[to.strip_edges()] = (all.presets[from] as Dictionary).duplicate(true)
	if move:
		all.presets.erase(from)
	return _write(all, path)


static func _name_problem(name: String, all: Dictionary, overwrite: bool) -> String:
	var n := name.strip_edges()
	if n == "":
		return "Type a name first."
	if n.length() > MAX_NAME:
		return "That name is too long."
	if all.presets.has(n) and not overwrite:
		return "There is already a preset called %s." % n
	return ""


static func _all(path: String) -> Dictionary:
	var d := SaveStore.read(path)
	if not (d.get("presets") is Dictionary):
		d["presets"] = {}
	d["version"] = 1
	return d


static func _write(all: Dictionary, path: String) -> String:
	return "" if SaveStore.write(path, all) else "The preset could not be saved."
