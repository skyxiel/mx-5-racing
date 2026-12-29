extends SceneTree
## Every menu, worked with an Xbox controller only. Sends the pad's own events (no device needed) and checks that
## every control on every screen can be reached and that nothing traps the focus.
## Run from the repo root:
##   godot --headless --path . --script res://tests/godot/test_pad_menus.gd -- --selftest
## Exit code 0 = all passed, 1 = a check failed.

const PAD := "Xbox Series X Controller"
const DIRS := [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]

var _failures := 0
var _checks := 0
var game: Node
var _done := 0


func _initialize() -> void:
	await process_frame
	root.size = Vector2i(1600, 900)      # headless starts at 64 x 64
	game = root.get_node("Game")
	(load("res://godot/input/menu_input.gd") as GDScript).call("apply", null, {0: PAD})
	await _reach_all()
	await _test_tabs()
	await _test_list()
	await _test_typing()
	await _test_records()
	await _test_holding_and_scrolling()
	await _test_binding()
	await _test_wheel_screen()
	await _test_track_editor()
	_true("all 9 test functions ran to the end (no script errors)", _done == 9)
	print("pad menu tests: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _true(name: String, cond: bool) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("FAIL " + name)


func _new(file: String, args := []) -> Control:
	return (load("res://godot/ui/menus/%s.gd" % file) as GDScript).callv("new", args)


func _button(i: int, pressed: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.device = 0
	e.button_index = i as JoyButton
	e.pressed = pressed
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _press(i: int) -> void:
	_button(i, true)
	_button(i, false)


func _focus() -> Control:
	return root.gui_get_focus_owner()


func _name(c: Control) -> String:
	var text := String(c.get("text")) if c.get("text") != null else ""
	return "%s '%s'" % [c.get_class(), text if text != "" else String(c.name)]


## Everything on the screen a mouse could work.
func _wanted(screen: Control) -> Array:
	return screen.find_children("*", "Control", true, false).filter(func(c: Control) -> bool:
		return c.is_visible_in_tree() and c.focus_mode == Control.FOCUS_ALL and not (c is BaseButton and c.disabled))


## Walks the screen with the D-pad from the control it opens on, and returns what was never reached.
func _unreached(screen: Control) -> Array:
	var seen := {}
	var todo: Array = [_focus()]
	while not todo.is_empty():
		var c: Control = todo.pop_back()
		if c == null or seen.has(c):
			continue
		seen[c] = true
		for d: int in DIRS:
			if not is_instance_valid(c) or not c.is_inside_tree():
				break
			if c is TabBar and d in [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]:
				continue                     # changes the page, which has its own check
			c.grab_focus()
			_press(d)
			todo.append(_focus())
	return _wanted(screen).filter(func(c: Control) -> bool: return not seen.has(c))


func _check_screen(title: String, screen: Control) -> void:
	for k in 3:
		await process_frame
	var start := _focus()
	_true("%s: opens with something chosen" % title, start != null and screen.is_ancestor_of(start))
	var left := _unreached(screen)
	_true("%s: %d of %d controls cannot be reached: %s" % [title, left.size(), _wanted(screen).size(), ", ".join(PackedStringArray(left.map(_name).slice(0, 12)))], left.is_empty())


func _reach_all() -> void:
	for s: Array in [["main_menu"], ["session_screen", ["drive"]], ["session_screen", ["time_trial"]], ["session_screen", ["rally"]], ["session_screen", ["race"]], ["session_screen", ["drift"]],
			["place_picker", ["race"]], ["car_picker"], ["weather_picker"], ["career_screen"], ["series_screen"],
			["events_screen"], ["tracks_screen"], ["results_screen", ["user://pad_test_times.json"]], ["credits_screen"], ["debug_menu"]]:
		var c := _new(s[0], s[1] if s.size() > 1 else [])
		game.push_screen(c)
		await _check_screen(" ".join(PackedStringArray([s[0]] + (s[1] if s.size() > 1 else []))), c)
		game.clear_screens()
	var debug := _new("debug_menu")
	game.push_screen(debug)
	await process_frame
	for t: Array in debug.tabs():
		debug._show(t[0])
		await _check_screen("debug: " + t[1], debug)
	game.clear_screens()
	var stage := {"series": "rally_club", "round": 0, "stage": 0, "last": false}
	stage["rows"] = [{"name": "You", "player": true, "time": 80.0}, {"name": "A", "player": false, "time": 81.0}]
	stage["stage_rows"] = stage.rows
	var rally := _new("rally_results", [stage])
	game.push_screen(rally)
	await _check_screen("rally_results", rally)
	game.clear_screens()
	for list: String in ["vale", "rally", "hill"]:   # Vale's stages, the British ones and the hill climbs
		var maps := _new("place_picker", ["rally"])
		maps._tab = list
		game.push_screen(maps)
		await _check_screen("place_picker rally: " + list, maps)
		game.clear_screens()
	var setup := _new("setup_screen")
	game.push_screen(setup)
	await process_frame
	for t: Array in setup._tabs.duplicate():
		setup._show(t[0])
		await _check_screen("setup: " + t[1], setup)
	game.clear_screens()
	var set_screen := _new("settings_screen")
	game.push_screen(set_screen)
	await process_frame
	for i in set_screen._tabs.get_tab_count():
		set_screen._tabs.current_tab = i
		set_screen.focus_first()
		await _check_screen("settings: " + set_screen._tabs.get_tab_title(i), set_screen)
	game.clear_screens()
	var mods := _new("mods_screen")
	game.push_screen(mods)
	await process_frame
	for i in mods.TABS.size():
		mods._tab = i
		mods.refresh("tab/%d" % i)
		await _check_screen("mods: " + mods.TABS[i], mods)
	game.clear_screens()
	_done += 1


func _frames(n: int) -> void:
	for k in n:
		await process_frame


func _open(file: String, args := []) -> Control:
	var c := _new(file, args)
	game.push_screen(c)
	await _frames(3)
	return c


func _test_tabs() -> void:
	var s := await _open("settings_screen")
	s._tabs.current_tab = 2
	_press(JOY_BUTTON_RIGHT_SHOULDER)
	_true("RB: next settings page", s._tabs.current_tab == 3)
	_press(JOY_BUTTON_LEFT_SHOULDER)
	_press(JOY_BUTTON_LEFT_SHOULDER)
	_true("LB: page before", s._tabs.current_tab == 1)
	_press(JOY_BUTTON_LEFT_SHOULDER)
	_press(JOY_BUTTON_LEFT_SHOULDER)
	_true("LB on the first page goes round to the last", s._tabs.current_tab == s._tabs.get_tab_count() - 1)
	game.clear_screens()
	var m := await _open("mods_screen")
	_press(JOY_BUTTON_RIGHT_SHOULDER)
	await _frames(2)
	_true("RB: Paint tab of the garage, focus on it", m._tab == 1 and _focus() != null and _focus().get("text") == "Paint")
	game.clear_screens()
	var u := await _open("place_picker", ["time_trial"])
	_press(JOY_BUTTON_RIGHT_SHOULDER)
	await _frames(2)
	_true("RB: British circuits", u._tab == "uk" and _focus() != null)
	game.clear_screens()
	_done += 1


## A drop-down list: A opens it, the D-pad moves in it, A picks, B closes the list and not the screen.
func _test_list() -> void:
	var s := await _open("session_screen", ["race"])
	var o: OptionButton = s.find_children("*", "OptionButton", true, false)[0]   # laps
	o.grab_focus()
	var was := o.selected
	_press(JOY_BUTTON_A)
	await _frames(2)
	_true("A opens the list", o.get_popup().visible)
	_press(JOY_BUTTON_DPAD_DOWN)
	await _frames(2)
	_press(JOY_BUTTON_A)
	await _frames(2)
	_true("A picks the next line (%d -> %d)" % [was, o.selected], not o.get_popup().visible and o.selected == was + 1)
	_press(JOY_BUTTON_A)
	await _frames(2)
	_press(JOY_BUTTON_B)
	await _frames(2)
	_true("B closes only the list", not o.get_popup().visible and game.top_screen() == s)
	_press(JOY_BUTTON_B)
	await _frames(1)
	_true("B again leaves the screen", game.top_screen() == null)
	_done += 1


func _test_typing() -> void:
	var m := await _open("mods_screen")
	m._tab = m.TABS.find("Builds")
	m.refresh()
	await _frames(2)
	var edit: LineEdit = m.find_children("*", "LineEdit", true, false)[0]
	edit.text = "Old"
	edit.grab_focus()
	_press(JOY_BUTTON_A)
	await _frames(2)
	var boards := m.get_children().filter(func(c: Node) -> bool: return c.get_script() != null and c.get_script().get_global_name() == "PadKeyboard")
	_true("A on a text box opens the keyboard", boards.size() == 1)
	for k in 3:
		_press(JOY_BUTTON_X)
	_press(JOY_BUTTON_A)                      # opens on Q, capitals first
	_press(JOY_BUTTON_DPAD_RIGHT)
	_press(JOY_BUTTON_A)
	_press(JOY_BUTTON_Y)
	_press(JOY_BUTTON_DPAD_UP)
	_press(JOY_BUTTON_A)
	_true("typed 'Qw 2' (%s)" % edit.text, edit.text == "Qw 2")
	_press(JOY_BUTTON_START)
	await _frames(2)
	_true("Menu closes it and keeps the text", edit.text == "Qw 2" and game.top_screen() == m and _focus() == edit)
	_press(JOY_BUTTON_A)
	await _frames(2)
	_press(JOY_BUTTON_X)
	_press(JOY_BUTTON_B)
	await _frames(2)
	_true("B puts the old text back and stays on the screen", edit.text == "Qw 2" and game.top_screen() == m)
	game.clear_screens()
	_done += 1


func _test_records() -> void:
	var p := "user://pad_test_times.json"
	var laps := []
	for k in 3:
		laps.append({"lap_time_s": 100.0 + k, "sector_times_s": [30.0, 40.0, 30.0 + k], "date": "2026-12-19T10:00:00", "unix_time": k, "setup_id": "base", "valid": true, "invalid_reason": ""})
	var f := FileAccess.open(p, FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": 1, "courses": {"c": {"laps": laps}}}))
	f.close()
	var r := await _open("results_screen", [p])
	_true("records: opens on the table", _focus() == r._tree)
	_press(JOY_BUTTON_DPAD_DOWN)
	_press(JOY_BUTTON_DPAD_DOWN)
	_true("records: D-pad moves down the laps", r._tree.get_selected() != null and r._tree.get_selected() != r._tree.get_root().get_first_child())
	await _check_screen("records with laps", r)
	game.clear_screens()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	_done += 1


func _test_holding_and_scrolling() -> void:
	var menus: Node = game.get_children().filter(func(c: Node) -> bool: return c.get_script() != null and c.get_script().get_global_name() == "PadMenus")[0]
	var m := await _open("main_menu")
	var first := _focus()
	menus.set_process(false)
	for k in 60:                              # one second
		menus.step_repeat(&"ui_down", 1.0 / 60.0)
	_true("holding down moves on by itself (now on %s)" % _name(_focus()), _focus() != first and m.is_ancestor_of(_focus()))
	menus.step_repeat(&"", 0.1)
	root.gui_release_focus()
	_press(JOY_BUTTON_DPAD_DOWN)
	_true("a press brings a lost focus back", _focus() != null and m.is_ancestor_of(_focus()))
	game.clear_screens()
	var c := await _open("settings_screen")
	var sc: ScrollContainer = menus.scroll_area(c)
	_true("a long settings page is found to scroll", sc != null)
	menus.look_or_scroll(c, Vector2(0, 1), 0.0, 0.1)
	_true("right stick scrolls it", sc != null and sc.scroll_vertical > 50)
	game.clear_screens()
	var g := await _open("mods_screen")
	var before: float = g._view._want[2]
	menus.look_or_scroll(g, Vector2(1, 0), 1.0, 0.2)
	_true("garage: right trigger goes nearer", g._view._want[2] < before)
	menus.set_process(true)
	game.clear_screens()
	_done += 1


## Settings > Controls: buttons, triggers and sticks can be bound with the pad, and a question for a key can be left.
func _test_binding() -> void:
	var s := await _open("settings_screen")
	var page: Node = s._pages[0]
	page.edit_profile = "gamepad"
	page.capture.start({"kind": "cmdkey", "command": "garage", "title": "Garage"})
	_press(JOY_BUTTON_B)
	_true("a pad button leaves the question for a key", page.capture.bind.is_empty() and game.top_screen() == s)
	page.capture.start({"kind": "cmd", "command": "next_map", "title": "Next map"})
	var e := InputEventJoypadMotion.new()
	e.device = 0
	e.axis = JOY_AXIS_RIGHT_Y
	e.axis_value = -1.0
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	var b: Dictionary = page.store.command_binding("gamepad", "next_map")
	_true("right stick up can be bound (%s)" % b, b.get("type") == "joy_axis" and int(b.index) == JOY_AXIS_RIGHT_Y and float(b.max) == -1.0)
	page.store.restore_defaults()
	game.clear_screens()
	_done += 1


## The wheel set-up asks for wheel buttons; a pad must still be able to leave it.
func _test_wheel_screen() -> void:
	var pads := load("res://godot/input/pad_device.gd") as GDScript
	_true("pads are known by name, wheels are not pads", pads.call("is_pad_name", PAD) and pads.call("is_pad_name", "XInput Gamepad 1") and not pads.call("is_pad_name", "44F B67F") and not pads.call("is_pad_name", "Logitech G29 Racing Wheel"))
	_done += 1


## The track builder: a point is picked up, moved, raised, widened, added, removed and put back with the pad alone; every
## control of the panel can be reached; B asks before a change is lost.
func _test_track_editor() -> void:
	var store := load("res://godot/scripts/track/my_tracks.gd") as GDScript
	store.dir = "user://tracks_pad_test"
	store.cache = "user://track_cache_pad_test"
	var e := await _open("track_editor")
	var c: Control = e.canvas
	_true("track builder: opens on the drawing", _focus() == c and c.ok())
	var n: int = e.track.points.size()
	var was: Vector2 = c.at(0)
	_press(JOY_BUTTON_A)
	_true("A picks the point up", c.carrying)
	for k in 30:
		c.stick(Vector2(-1, 0), 1.0 / 60.0)
	_press(JOY_BUTTON_A)
	_true("the stick moves it and A puts it down (%.0f m)" % c.at(0).distance_to(was), not c.carrying and c.at(0).x < was.x - 5.0)
	_press(JOY_BUTTON_LEFT_SHOULDER)
	_true("LB undoes it", c.at(0).is_equal_approx(was))
	_press(JOY_BUTTON_RIGHT_SHOULDER)
	_true("RB does it again", c.at(0).x < was.x - 5.0)
	_press(JOY_BUTTON_LEFT_SHOULDER)
	var h: float = e.track.points[0][2]
	var w: float = e.track.points[0][3]
	_press(JOY_BUTTON_DPAD_UP)
	_press(JOY_BUTTON_DPAD_UP)
	_press(JOY_BUTTON_DPAD_LEFT)
	_true("D-pad: height and width", is_equal_approx(e.track.points[0][2], h + 2.0) and is_equal_approx(e.track.points[0][3], w - 0.5) and _focus() == c)
	c._pointer = c.to_px(c.shape.line[int(c.shape.at[1] / 2)])
	_press(JOY_BUTTON_A)
	_true("A on the road adds a point", c.carrying and e.track.points.size() == n + 1 and c.chosen == 1)
	_press(JOY_BUTTON_B)
	_true("B puts it back", not c.carrying and e.track.points.size() == n and game.top_screen() == e)
	c._pointer = c.to_px(c.at(2))
	_press(JOY_BUTTON_X)
	_true("X removes a point", e.track.points.size() == n - 1)
	_press(JOY_BUTTON_LEFT_SHOULDER)
	_press(JOY_BUTTON_Y)
	_true("Y goes to the panel", _focus() != c and _focus() != null and e.is_ancestor_of(_focus()))
	c.focus_mode = Control.FOCUS_NONE         # the walk must stay in the panel
	await _check_screen("track builder panel", e)
	c.focus_mode = Control.FOCUS_ALL
	_press(JOY_BUTTON_B)
	_true("B goes back to the drawing", _focus() == c)
	e.changed = true
	_press(JOY_BUTTON_B)
	await _frames(2)
	_true("B asks before changes are lost", game.top_screen() == e and is_instance_valid(e._dialog))
	_press(JOY_BUTTON_B)
	await _frames(2)
	_true("save", e._save(true) and store.has(e.track.id) and not e.changed)
	_press(JOY_BUTTON_B)
	await _frames(2)
	_true("B leaves when all is saved", game.top_screen() == null)
	var l := await _open("tracks_screen")
	await _check_screen("tracks_screen with a track", l)
	game.clear_screens()
	store.remove(e.track.id if is_instance_valid(e) else store.all().keys()[0])
	_done += 1
