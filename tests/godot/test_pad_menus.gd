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
	await _test_garage()
	await _test_update()
	_true("all 11 test functions ran to the end (no script errors)", _done == 11)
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
			["events_screen"], ["tracks_screen"], ["results_screen", ["user://pad_test_times.json"]], ["leaderboard_screen", ["", "user://pad_test_times.json"]], ["credits_screen"], ["debug_menu"]]:
		var c := _new(s[0], s[1] if s.size() > 1 else [])
		game.push_screen(c)
		await _check_screen(" ".join(PackedStringArray([s[0]] + (s[1] if s.size() > 1 else []))), c)
		game.clear_screens()
	var seasons := load("res://godot/ui/menus/series_screen.gd") as GDScript
	var first := String(seasons.chosen)
	for x: Dictionary in load("res://godot/scripts/data/race_series.gd").all():   # every season's page is built to the end, where the start button is
		seasons.chosen = String(x.id)
		var page := _new("series_screen")
		game.push_screen(page)
		await process_frame
		_true("season page: %s has its buttons" % x.title, page._first != null)
		game.clear_screens()
	seasons.chosen = first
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
	var edit: LineEdit = m._body.find_children("*", "LineEdit", true, false)[0]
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
	for view in 2:                            # the same spot and the same button in the model and from above
		var spot := Vector2(700, 500)
		_true("%s: picture to land and back" % ["model", "above"][view], c.to_px(c.to_m(spot, 4.0), 4.0).distance_to(spot) < 0.5 and c.flat == (view == 1))
		c.stick(Vector2(0.5, 0.0), 1.0 / 60.0)
		_press(JOY_BUTTON_RIGHT_STICK)
	_true("clicking the right stick changes the view and back", not c.flat)
	var before: Array = e.track.points
	e.track.points = store.STARTERS.bridge[1].duplicate(true)
	for p: Array in e.track.points:
		p[2] = 0.0
	c.refresh()
	c.chosen = 5
	_true("a road across itself asks for a bridge", not c.ok() and c.shape.crossings.size() == 1)
	c.bridge()
	_true("the chosen road goes over", c.ok() and c.shape.crossings[0].over < c.shape.crossings[0].under and c.chosen > 0)
	c.bridge()
	_true("and under, asked again", c.ok() and c.shape.crossings[0].over > c.shape.crossings[0].under)
	c.undo()
	c.undo()
	_true("undo takes the bridge away", not c.ok())
	e.track.points = before
	c.refresh()
	_true("no crossing, no bridge", not c.bridge())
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


func _stick(x: float, y: float) -> void:
	for a: Array in [[JOY_AXIS_LEFT_X, x], [JOY_AXIS_LEFT_Y, y]]:
		var e := InputEventJoypadMotion.new()
		e.device = 0
		e.axis = a[0]
		e.axis_value = a[1]
		Input.parse_input_event(e)
	Input.flush_buffered_events()


## The garage: choose, move, turn, put down, add, take out, sit in and change a car, all from the pad.
func _test_garage() -> void:
	var saves := load("res://godot/scripts/data/save_store.gd") as GDScript
	var garage_file := load("res://godot/scripts/data/my_garage.gd") as GDScript
	saves.call("remove", "user://my_garage_selftest.json")
	game.in_my_garage = true
	var room: Node3D = (load("res://godot/scenes/garage/garage.tscn") as PackedScene).instantiate()
	root.add_child(room)
	await _frames(8)
	var ui: Control = game.top_screen()
	var cars: Array = room.garage.cars
	_true("garage: a new one has %d cars, all in free places" % cars.size(), cars.size() >= 3 and room.ready_now() and cars.all(room.fits))
	var was: Dictionary = ui.car
	_press(JOY_BUTTON_RIGHT_SHOULDER)
	_true("garage: RB goes to the next car", not ui.car.is_empty() and ui.car != was)
	var car: Dictionary = ui.car
	var at := Vector3(car.x, car.z, car.yaw)
	_press(JOY_BUTTON_A)
	_true("garage: A picks the car up", ui.state == "move")
	_stick(0.0, -1.0)
	var t0 := Time.get_ticks_msec()
	while Vector2(car.x - at.x, car.z - at.y).length() < 3.0 and Time.get_ticks_msec() - t0 < 5000:
		await process_frame
	_stick(0.0, 0.0)
	_button(JOY_BUTTON_LEFT_SHOULDER, true)
	await _frames(5)
	_button(JOY_BUTTON_LEFT_SHOULDER, false)
	_true("garage: the left stick moves it and LB turns it", Vector2(car.x - at.x, car.z - at.y).length() >= 3.0 and car.yaw != at.z)
	_press(JOY_BUTTON_A)
	_true("garage: A puts it down", ui.state == "look")
	var read: Array = garage_file.call("open").cars
	_true("garage: the new place is saved", read.size() == cars.size() and read.any(func(c: Dictionary) -> bool: return is_equal_approx(c.x, car.x) and is_equal_approx(c.z, car.z) and is_equal_approx(c.yaw, car.yaw)))
	at = Vector3(car.x, car.z, car.yaw)
	_press(JOY_BUTTON_A)
	car.x = was.x
	car.z = was.z
	ui._moved()
	_press(JOY_BUTTON_A)
	_true("garage: a car cannot be put down on another one", ui.state == "move")
	_press(JOY_BUTTON_B)
	_true("garage: B puts it back where it was", ui.state == "look" and Vector3(car.x, car.z, car.yaw).is_equal_approx(at))
	car.x = 500.0
	room.hold_inside(car)
	_true("garage: the walls hold a car", car.x < 13.0)
	car.x = at.x
	room.place(car)
	var n := cars.size()
	for keep: bool in [false, true]:
		_press(JOY_BUTTON_Y)
		await _frames(3)
		_true("garage: Y opens the cars to add, without the side menu", game.top_screen() != ui and game.top_screen().find_children("*", "SideNav", true, false).is_empty())
		for step in 3:                       # car, model (if it has more than one), configuration
			if game.top_screen() != ui:
				_press(JOY_BUTTON_A)
				await _frames(3)
		_true("garage: the car picked is in hand, in a free place", game.top_screen() == ui and ui.state == "move" and cars.size() == n + 1 and room.fits(ui.car))
		_press(JOY_BUTTON_A if keep else JOY_BUTTON_B)
		_true("garage: %s" % ("A leaves it there" if keep else "B sends it back"), cars.size() == n + (1 if keep else 0) and ui.state == "look")
	_press(JOY_BUTTON_X)
	await _check_screen("garage car menu", ui)
	_press(JOY_BUTTON_B)
	await _frames(2)
	_true("garage: B closes the car menu", ui.state == "look" and _focus() == ui._stage)
	var mine: Dictionary = ui.car
	ui._edit((load("res://godot/ui/menus/mods_screen.gd") as GDScript).new("menu"))
	await _frames(2)
	_true("garage: parts and paint opens on that car", game.top_screen() != ui and room.garage.is_in_use(mine) and not room.visible)
	var colours: Dictionary = game.colours.duplicate(true)
	colours[game.car_key_of(mine.sel)].paint = "#0c3b24"
	game.set_colours(colours)
	game.pop_screen()
	await _frames(2)
	_true("garage: only that car has the new paint", mine.colours.paint == "#0c3b24" and room.node_of(mine).look.paint == "#0c3b24" and room.visible
		and cars.filter(func(c: Dictionary) -> bool: return c.colours.paint == "#0c3b24").size() == 1)
	await _choose_car(ui, room)
	await _upgrades(ui, room)
	await _design(ui, room)
	ui.open_menu()
	ui.ask_remove()
	await _frames(2)
	_press(JOY_BUTTON_DPAD_RIGHT)
	_press(JOY_BUTTON_A)
	await _frames(2)
	_true("garage: a car can be taken out", cars.size() == n and not mine in cars and ui.state == "look")
	await _walk(ui, room)
	while cars.size() < 12:
		var e: Dictionary = room.garage.add("Filler", cars[0].sel)
		room.show_car(e)
		if not room.find_place(e):
			break
	_true("garage: there is room for 12 cars", cars.size() == 12 and cars.all(room.fits))
	game.clear_screens()
	game.in_my_garage = false
	room.queue_free()
	await process_frame
	saves.call("remove", "user://my_garage_selftest.json")
	_done += 1


## Car, model, configuration: every build is found under its model, and a car in the garage can change without being lost.
func _choose_car(ui: Control, room: Node3D) -> void:
	var list := load("res://godot/scripts/data/car_list.gd") as GDScript
	var picker := load("res://godot/ui/menus/car_picker.gd") as GDScript
	var was: Dictionary = game.garage_selection.duplicate(true)
	_true("cars: one can be saved", game.garage.SaveSetup("Pad test road", game.garage.Fit(game.garage.DefaultSelection("road_nd2_club", "open"), "tyre", "tw200")) == "")
	var shown: Array = []
	for c: Dictionary in list.call("all"):
		for m: Dictionary in c.models:
			shown.append_array((list.call("configurations", m.base) as Array).map(func(b: Dictionary) -> String: return b.name))
	var missing: Array = game.garage.Builds().filter(func(b: Dictionary) -> bool: return bool(b.ok) and shown.count(b.name) != 1).map(func(b: Dictionary) -> String: return b.name)
	_true("cars: every build stands under one model, missing: %s" % [missing], missing.is_empty() and shown.size() > 30)
	_true("cars: a model on borrowed figures says so", list.call("borrowed", {"physics_from": "road_nd2_club"}) == "Drives like the ND for now." and list.call("borrowed", {"title": "x"}) == "")
	_true("cars: the saved one comes first", list.call("configurations", "road_nd2_club")[0].name == "Pad test road")
	game.set_garage_selection(game.garage.Preset("cup_spec"))
	var p: Control = game.push_screen(picker.new())
	await _check_screen("car step", p)
	p.focus_first()
	_press(JOY_BUTTON_A)
	await _check_screen("model step", p)
	_true("cars: A on the MX-5 asks for the model", p._car == "mx5" and p._base == "")
	p._enter("mini")
	_true("cars: one model only goes straight on", p._base == "mini")
	p._go_to(1)
	p._enter("mx5")
	p._base = "road_nd2_club"
	p._show()
	await _check_screen("configuration step", p)
	_press(JOY_BUTTON_B)
	_true("cars: B goes back to the model", p._car == "mx5" and p._base == "" and game.top_screen() == p)
	await _frames(1)
	_press(JOY_BUTTON_B)
	_true("cars: and to the car", p._car == "" and game.top_screen() == p)
	await _frames(1)
	_press(JOY_BUTTON_B)
	await _frames(1)
	_true("cars: and out", game.top_screen() == ui)
	# A car in the garage: same place, another configuration, its unsaved parts kept.
	var e: Dictionary = room.garage.add("Swap", game.garage.Fit(game.garage.DefaultSelection("road_nd2_club", "open"), "wheels", "te37_17x75"), {"paint": "#123456"})
	room.show_car(e)
	room.find_place(e)
	room.place(e)
	ui.choose(e)
	var at := Vector2(e.x, e.z)
	var before: int = game.garage.Builds().size()
	p = game.push_screen(picker.new("garage_room", ui._swap, e.sel))
	await _check_screen("garage car configuration", p)
	p._take(list.call("configurations", "road_nd2_club")[0])
	await _frames(1)
	_true("cars: the garage car has changed in its place", game.top_screen() == ui and e.name == "Pad test road" and e.sel.options.has("tyre") and e.colours.paint == "#123456" and Vector2(e.x, e.z) == at)
	_true("cars: what it was is kept as a build", game.garage.Builds().size() == before + 1)
	for b: Dictionary in game.garage.Builds():
		if not bool(b.preset):
			game.garage.DeleteSetup(b.name)
	room.garage.remove(e)
	room.hide_car(e)
	ui.choose(room.garage.cars.back())
	game.set_garage_selection(was)


## Upgrade and tune: on every car each choice fits, has help and a camera view, and the camera never goes through the car.
func _tune_rows() -> void:
	var tune := load("res://godot/ui/menus/tune_screen.gd") as GDScript
	var view := load("res://godot/ui/car_view.gd") as GDScript
	var help := load("res://godot/ui/menus/setup_help.gd") as GDScript
	var was: Dictionary = game.garage_selection
	for base: String in ["road_nd2_club", "caterham_420r", "cup_2026", "mini", "gti", "escort", "evo", "s15", "mustang", "gt3", "single", "mx5_na", "mx5_nb", "mx5_nc", "road_nd3_2024", "mx5_nc13", "s13", "s14k"]:
		var bad: Array = []
		var areas := {}
		game.garage_selection = game.garage.DefaultSelection(base, "open")
		var t0 := Time.get_ticks_msec()
		var rows: Array = tune.call("rows_of", game.garage_selection)
		t0 = Time.get_ticks_msec() - t0
		for r: Dictionary in rows:
			areas[r.area] = true
			if r.index < 0 or not view.call("has_view", tune.call("view_of", r.id, base == "caterham_420r"), base == "caterham_420r"):
				bad.append("%s: no value or view" % r.id)
			if not r.part and String(help.call("of", r.id).what) == "":
				bad.append("%s: no help" % r.id)
			for i in r.options.size():
				if bool(r.options[i].ok) and not bool(game.garage.Status(tune.call("with_choice", game.garage_selection, r, i)).ok):
					bad.append("%s %s is refused" % [r.id, r.options[i].id])
		var screen: Control = game.push_screen(tune.new())
		await _frames(2)
		var v: Control = screen._view
		v.set_process(false)
		var inside := {}
		var from := ""
		for key: String in ["brakes", "brakes_rear", "engine", "differential", "springs_front", "rear_wing", "toe_front", "toe_rear", "steering", "tyre_rear", "brakes"]:
			v.look_at_part(key)
			for k in 90:
				v.advance(1.0 / 60.0)
				var p: Vector3 = v._cam.position
				if absf(p.x) < 1.0 and absf(p.z) < 2.1 and p.y < 1.4:
					inside["%s > %s" % [from, key]] = true
			if absf(float(v._now[2]) - float(v._want[2])) > 0.1:
				bad.append("camera not at %s" % key)
			from = key
		game.pop_screen()
		await _frames(1)
		print("DBG tune %s: %d lines in %d areas, read in %d ms" % [base, rows.size(), areas.size(), t0])
		_true("tune %s: %s" % [base, bad], bad.is_empty() and areas.size() >= 6)
		_true("tune %s: the camera stays outside the car %s" % [base, inside.keys()], inside.is_empty())
	for base: String in ["sr5", "dmax"]:        # karts have few parts, but the page opens from the pause menu
		game.garage_selection = game.garage.DefaultSelection(base, "open")
		var rows: Array = tune.call("rows_of", game.garage_selection)
		print("DBG tune %s: %s" % [base, rows.map(func(r: Dictionary) -> String: return "%s/%s" % [r.area, r.id])])
		for r: Dictionary in rows:
			_true("tune %s: %s has a value and a view" % [base, r.id], r.index >= 0 and view.call("has_view", tune.call("view_of", r.id, false), false))
		var kart: Control = game.push_screen(tune.new())
		for r: Dictionary in rows:
			kart._open(r.area)
		await _frames(2)
		_true("tune %s: opens" % base, game.top_screen() == kart)
		game.pop_screen()
		await _frames(1)
	game.garage_selection = was


## Upgrades: every step of every car fits, also all together, and they end up on the garage car.
func _upgrades(ui: Control, room: Node3D) -> void:
	var file := load("res://godot/ui/menus/upgrade_steps.gd") as GDScript
	for base: String in ["road_nd2_club", "caterham_420r", "cup_2026", "mini", "gti", "escort", "evo", "s15", "mustang", "road_nd1_2016", "s13", "s14"]:
		var plain: Dictionary = game.garage.DefaultSelection(base, "open")
		var bad: Array = []
		for a: Dictionary in file.call("areas", plain):
			for k in (a.steps as Array).size() + 1:
				var s: Dictionary = file.call("with_step", plain, a, k)
				if not game.garage.Status(s).ok or file.call("step_of", s, a) != k:
					bad.append("%s %d %s" % [a.id, k, game.garage.Status(s).errors])
		for level: int in [0, 1, 99]:
			var s: Dictionary = file.call("at_level", plain, level)
			if not game.garage.Status(s).ok:
				bad.append("level %d %s" % [level, game.garage.Status(s).errors])
		_true("upgrades of %s all fit: %s" % [base, bad], bad.is_empty() and not (file.call("areas", plain) as Array).is_empty())
	var e: Dictionary = room.garage.add("Racer", game.garage.DefaultSelection("cup_2026", "cup"))
	room.show_car(e)
	room.find_place(e)
	room.place(e)
	ui.choose(e)
	ui.open_menu()
	ui._edit((load("res://godot/ui/menus/tune_screen.gd") as GDScript).new("menu", ui._camera_from_car()))
	var up: Control = game.top_screen()
	await _check_screen("tune", up)
	up.on_return()
	up._change(game.garage_selection.duplicate(true))   # reaching everything has changed some lines
	up._open("engine")
	await _frames(1)
	_press(JOY_BUTTON_DPAD_RIGHT)
	_true("tune: a race car leaves the race rules", up._sel.mode == "open" and up.changed())
	_press(JOY_BUTTON_DPAD_LEFT)
	_true("tune: and comes back without the part", up._sel.mode == "cup" and not up.changed())
	_press(JOY_BUTTON_DPAD_RIGHT)
	_press(JOY_BUTTON_B)
	_true("tune: B goes back to the areas", game.top_screen() == up and up._area == "" and not up._asking)
	_press(JOY_BUTTON_B)
	_true("tune: and asks before changes are lost", game.top_screen() == up and up._asking)
	_press(JOY_BUTTON_A)
	await _frames(2)
	_true("tune: the garage car has them", game.top_screen() == ui and not (e.sel.options as Dictionary).is_empty())
	await _tune_rows()
	room.garage.remove(e)
	room.hide_car(e)
	ui.choose(room.garage.cars.back())


## The livery editor: every control in reach, a piece placed with the sticks, and the result on that garage car alone.
func _design(ui: Control, room: Node3D) -> void:
	var file := load("res://godot/scripts/data/car_design.gd") as GDScript
	var odd: Array = file.call("clean", [{"shape": "star", "zone": "top", "a": 99, "b": "x", "w": -1, "h": 0.2, "turn": 540, "color": "pink?"}, {"shape": "blob", "zone": "top"}, 7])
	_true("design: a damaged file is put right", odd.size() == 1 and odd[0].a <= 2.1 and odd[0].w > 0.0 and file.call("clean", odd) == odd)
	var e: Dictionary = ui.car
	ui._edit((load("res://godot/ui/menus/design_screen.gd") as GDScript).new())
	var d: Control = game.top_screen()
	await _check_screen("design: paint", d)
	d._add("text")
	await _check_screen("design: a text", d)
	var piece: Dictionary = d._c.design[0]
	d._place()
	var was := piece.duplicate()
	_stick(1.0, 0.0)
	_button(JOY_BUTTON_RIGHT_SHOULDER, true)
	await _frames(20)
	_stick(0.0, 0.0)
	_button(JOY_BUTTON_RIGHT_SHOULDER, false)
	_true("design: the stick moves the piece towards the tail, RB turns it", piece.a < was.a and piece.turn != was.turn)
	_press(JOY_BUTTON_B)
	_true("design: B puts it back", piece.a == was.a and piece.turn == was.turn and not d._placing and game.top_screen() == d)
	piece.text = "Ab 9"
	d._tidy()
	d._apply()
	await _frames(2)
	var mat: ShaderMaterial = room.node_of(e)._mats[&"body"]
	_true("design: it is on that car alone", game.top_screen() == ui and e.colours.design.size() == 1 and e.colours.design[0].text == "AB 9" and mat.get_shader_parameter(&"layer_count") == 1
		and room.garage.cars.filter(func(c: Dictionary) -> bool: return not c.colours.design.is_empty()).size() == 1)
	var again: Array = (load("res://godot/scripts/data/my_garage.gd") as GDScript).call("open").cars
	_true("design: it is saved", again.any(func(c: Dictionary) -> bool: return c.colours.design == e.colours.design))


## On foot in the garage: begin, walk against a car, reach it, its menu, sit in it, move it, and stop.
func _walk(ui: Control, room: Node3D) -> void:
	ui.choose(room.garage.cars[0])
	var car: Dictionary = ui.car
	_press(JOY_BUTTON_LEFT_STICK)
	var w: Node3D = room.walker
	await _frames(2)
	_true("walk: L3 puts the player beside the car", ui.state == "walk" and w.active and w.camera.current and ui.car == car)
	var plan: Object = room.hall.plan
	var free := func() -> bool: return room.garage.cars.map(room.print_of).all(func(p: Dictionary) -> bool: return plan.get_script().call("gap", p, Vector2(w.position.x, w.position.z)) > 0.28)
	_true("walk: in a free place", free.call())
	var bad := 0
	for yaw: float in [0.0, 1.1, 2.0, 2.9, 4.0, 5.2]:
		w.look_yaw = yaw
		for i in 120:
			w.step(0.05, Vector2(0.3, 1.0), true)
			bad += 0 if free.call() and absf(w.position.x) < 12.8 and absf(w.position.z) < 8.8 else 1
	_true("walk: never through a car or a wall (%d)" % bad, bad == 0)
	var view: bool = w.first_person
	_press(JOY_BUTTON_Y)
	_true("walk: Y changes the view", w.first_person != view and ui.state == "walk")
	_press(JOY_BUTTON_Y)
	room.walk(car)
	await _frames(2)
	_press(JOY_BUTTON_X)
	_true("walk: X opens the car's menu and the player waits", ui.state == "menu" and w.frozen and w.camera.current)
	await _frames(2)
	_press(JOY_BUTTON_B)
	_true("walk: B closes it, on foot again", ui.state == "walk" and not w.frozen)
	await _frames(2)
	_press(JOY_BUTTON_A)
	_true("walk: A sits inside", ui.state == "sit" and room.inside == car and not w.active and room.cam.current)
	_press(JOY_BUTTON_B)
	_true("walk: B gets out again", ui.state == "walk" and w.active and room.inside.is_empty() and free.call())
	ui.car = car
	ui.start_move()
	_true("walk: a car is moved with the camera over the room", ui.state == "move" and room.cam.current)
	_press(JOY_BUTTON_B)
	_true("walk: and then on foot again", ui.state == "walk" and w.active)
	_press(JOY_BUTTON_B)
	_true("walk: B stops walking", ui.state == "look" and room.cam.current and not w.active)


## A newer version on GitHub: which one is offered, and that its button can be reached in the main menu.
func _test_update() -> void:
	var up := load("res://godot/game/updates.gd") as GDScript
	var order := ["rubbish", "0.2.0-alpha", "0.2.0-alpha.2", "0.2.0-alpha.10", "0.2.0", "0.3.1-alpha", "0.10.0-alpha"]
	for i in order.size() - 1:
		_true("update: %s is older than %s" % [order[i], order[i + 1]], up.compare(order[i], order[i + 1]) == -1 and up.compare(order[i + 1], order[i]) == 1)
	_true("update: the same version is no update", up.compare("0.3.1-alpha", "0.3.1-alpha") == 0)
	var sha := "a".repeat(64)
	var release := func(version: String, draft: bool, zip: bool) -> Dictionary:
		var files := [{"name": "MX-5-Racing-Launcher.exe", "digest": "sha256:" + sha, "browser_download_url": "https://example.invalid/" + version}]
		if zip:
			files.append({"name": "MX-5-Racing-%s-windows.zip" % version})
		return {"tag_name": "v" + version, "draft": draft, "assets": files}
	var json := JSON.stringify([release.call("0.3.2-alpha", false, true), release.call("0.9.0-alpha", true, true), release.call("0.8.0-alpha", false, false),
			release.call("0.3.3-alpha", false, true), {"tag_name": "v0.0.1-alpha", "assets": []}])
	var found: Dictionary = up.newest(json, "0.3.1-alpha")
	_true("update: the newest published version with a download is offered", found == {"version": "0.3.3-alpha", "launcher_url": "https://example.invalid/0.3.3-alpha", "sha256": sha})
	for x: String in [json.replace("0.3.3", "0.3.1").replace("0.3.2", "0.3.0"), "", "{}", "[]", "<html>"]:
		_true("update: nothing is offered for '%s'" % x.left(6), up.newest(x, "0.3.1-alpha").is_empty())
	var menu := _new("main_menu")
	game.push_screen(menu)
	await process_frame
	game.updates.found = found
	game.updates.changed.emit()
	await _check_screen("main_menu with an update", menu)
	_true("update: the main menu shows it", _wanted(menu).any(func(c: Control) -> bool: return c is Button and c.text == "Update"))
	game.updates.found = {}
	game.clear_screens()
	_done += 1
