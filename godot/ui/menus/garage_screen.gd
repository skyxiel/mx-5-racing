class_name GarageScreen
extends MenuScreen
## The garage's buttons and texts over GarageRoom (ADR-095). It is in one of five states:
##   look   the left stick goes round the room; the car in the middle is the chosen one
##   move   the chosen car follows the left stick until it is put down
##   menu   a list of what can be done with the chosen car
##   sit    the camera is in the driver's seat
##   walk   the player is on foot (Walker); the car within reach is the chosen one
## After move, menu and sit it goes back to `home`: look or walk.
## One invisible control (_stage) holds the focus outside "menu", so the menus' own pad handling stays as it is.

const PAN := 7.0                         ## [m/s] at the usual distance
const MOVE := 3.4                        ## [m/s]
const TURN := 1.9                        ## [rad/s]
const TURN_STEP := 5.0                   ## a car comes to rest at a multiple of this [deg]
const DRAG_PX := 6.0

var room: GarageRoom
var state := "look"
var home := "look"
var car: Dictionary = {}                 ## the chosen one, or {}

var _stage: Control
var _card: PanelContainer
var _bar: HBoxContainer
var _band: ColorRect
var _count: Label
var _panel: PanelContainer
var _from := {}                          ## where the car being moved stood before; "new" = it was just added
var _editing := -1                       ## id of the car that is open under Parts and paint or Setup
var _drag := ""                          ## mouse: "" | "press" | "car" | "view"
var _pressed_at := Vector2.ZERO
var _grab := Vector2.ZERO
var _shown := ""


func _init(garage_room: GarageRoom = null) -> void:
	room = garage_room


func build() -> void:
	_stage = Control.new()
	_stage.name = "Stage"
	_stage.focus_mode = Control.FOCUS_ALL
	_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage.gui_input.connect(_on_stage_input)
	add_child(_stage)
	for side: String in ["left", "right", "top", "bottom", "next", "previous"]:
		_stage.set("focus_" + side if side in ["next", "previous"] else "focus_neighbor_" + side, NodePath("."))
	_first = _stage
	var head := Ui.panel(self, Color(Ui.BG_SOLID, 0.86))
	head.position = Vector2(Ui.SPACE_XL, Ui.SPACE_XL)
	var v := Ui.vbox(head, 2)
	Ui.label(v, "Garage", Ui.SIZE_DISPLAY)
	_count = Ui.label(v, "", Ui.SIZE_SMALL, Ui.DIM)
	_card = Ui.panel(self, Color(Ui.BG_SOLID, 0.86))
	_card.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_card.offset_left = Ui.SPACE_XL
	_card.offset_bottom = -Ui.SPACE_XXL
	_card.custom_minimum_size.x = 420
	_band = ColorRect.new()                  # behind the pad's strip, which is hard to read over the pale floor
	_band.color = Color(Ui.BG_SOLID, 0.86)
	_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_band.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_band.offset_top = -40
	add_child(_band)
	_bar = Ui.hbox(self, Ui.SPACE_S)
	_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_bar.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_bar.offset_right = -Ui.SPACE_XL
	_bar.offset_bottom = -Ui.SPACE_XXL
	choose(room.near(room.focus))
	visibility_changed.connect(func() -> void:
		room.visible = is_visible_in_tree()
		_hold_walker())   # nothing to draw behind a full page


# ------------------------------------------------------------------- texts --

func _redraw() -> void:
	var key := str([state, car.get("id", 0), car.get("name", ""), room.garage.cars.size(), PadDevice.on_pad, not car.is_empty() and MyGarage.is_in_use(car)])
	if key == _shown:
		return
	_shown = key
	var n := room.garage.cars.size()
	_count.text = "%d car%s, room for %d more" % [n, "" if n == 1 else "s", MyGarage.MOST - n] if n < MyGarage.MOST else "Full: %d cars" % n
	_card.visible = not car.is_empty() and state != "sit"
	for c in _card.get_children() + _bar.get_children():
		c.get_parent().remove_child(c)
		c.queue_free()
	if _card.visible:
		var v := Ui.vbox(_card, Ui.SPACE_S)
		Ui.label(v, car.name, Ui.SIZE_HEADING)
		var facts := Ui.hbox(v, Ui.SPACE_S)
		for f: Array in SessionScreen.car_facts(car.sel):
			Ui.pill(facts, f[0], f[1])
		var changes := (car.sel.get("options", {}) as Dictionary).size()
		if changes > 0:
			Ui.pill(facts, "wrench", "%d change%s" % [changes, "" if changes == 1 else "s"])
		if MyGarage.is_in_use(car):
			Ui.pill(facts, "check", "You drive this", Ui.ACCENT)
	_bar.visible = not PadDevice.on_pad and state != "menu"      # a pad has the strip at the bottom
	if _bar.visible:
		match state:
			"look":
				if not car.is_empty():
					_mouse_button("Move", start_move)
					_mouse_button("Car menu", open_menu)
				_mouse_button("Walk", walk)
				_mouse_button("Add a car", add_car)
				_mouse_button("Leave", back)
			"move":
				_mouse_button("Turn left", func() -> void: turn(deg_to_rad(15.0)))
				_mouse_button("Turn right", func() -> void: turn(-deg_to_rad(15.0)))
				_mouse_button("Put down", put_down)
				_mouse_button("Cancel", back)
			"sit":
				_mouse_button("Get out", back)
			"walk":                          # the mouse looks round here, so these are keys
				for h: Array in _walk_hints():
					Ui.tag(_bar, h[0], Ui.TEXT).add_theme_color_override("font_color", Ui.INK)
					Ui.label(_bar, h[1] + "   ", Ui.SIZE_SMALL, Ui.TEXT).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_card.set_deferred("offset_top", _card.offset_bottom)      # as small as what is in it now
	_bar.set_deferred("offset_left", _bar.offset_right)
	_band.visible = PadDevice.on_pad


func _walk_hints() -> Array:
	var pad := PadDevice.on_pad
	var out := [["Left stick", "Walk"], ["Right stick", "Look"], ["RT", "Run"]] if pad else [["Shift", "Run"]]
	if not car.is_empty():
		out.append_array([["A" if pad else "F", "Sit inside"], ["X" if pad else "C", "Car menu"]])
	out.append(["Y" if pad else "V", "Third person" if room.walker.first_person else "First person"])
	return out + [[PadDevice.label(&"menu_back") if pad else "Esc", "Stop walking"]]


## For the mouse only: the focus stays on the stage.
func _mouse_button(text: String, cb: Callable) -> void:
	Ui.button(_bar, text, cb, 110).focus_mode = Control.FOCUS_NONE


## The strip at the bottom while a pad is used (PadMenus).
func own_hints() -> Array:
	var ok := PadDevice.label(&"menu_accept")
	var no := PadDevice.label(&"menu_back")
	var tabs := "%s / %s" % [PadDevice.label(&"menu_tab_prev"), PadDevice.label(&"menu_tab_next")]
	match state:
		"move": return [["Left stick", "Move the car"], [tabs, "Turn it"], [ok, "Put it down"], [no, "Cancel"], ["Right stick", "Look"]]
		"sit": return [["Right stick", "Look round"], [no, "Get out"]]
		"menu": return [[ok, "Select"], [no, "Close"]] + ([] if home == "walk" else [["Right stick", "Look"]])
		"walk": return _walk_hints()
	var out := [["Left stick", "Go round"], ["Right stick", "Look"], ["LT / RT", "Zoom"], [tabs, "Next car"]]
	if not car.is_empty():
		out.append_array([[ok, "Move the car"], ["X", "Car menu"]])
	return out + [["Y", "Add a car"], ["L3", "Walk"], [no, "Leave"]]


# ------------------------------------------------------------------- input --

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	var stick := Input.get_vector(&"ui_left", &"ui_right", &"ui_up", &"ui_down", 0.2)
	if state == "look" and stick != Vector2.ZERO:
		room.focus += room.on_floor(stick) * PAN * delta * clampf(room.dist / 9.5, 0.5, 1.4)
		car = room.near(room.focus)
	elif state == "walk":
		car = room.in_reach()
	elif state == "move":
		if stick != Vector2.ZERO:
			var by := room.on_floor(stick) * MOVE * delta
			car.x += by.x
			car.z += by.y
		var spin := Input.get_action_strength(&"menu_tab_prev") - Input.get_action_strength(&"menu_tab_next") + float(Input.is_physical_key_pressed(KEY_Q)) - float(Input.is_physical_key_pressed(KEY_E))
		if spin != 0.0:
			car.yaw += clampf(spin, -1.0, 1.0) * TURN * delta
		if stick != Vector2.ZERO or spin != 0.0:
			_moved()
	var color := Color(1, 1, 1, 0.75)
	if state == "move":
		color = Color(Ui.GOOD, 0.95) if room.fits(car) else Color(Ui.BAD, 0.95)
	room.mark(car, color)
	_redraw()


func _moved() -> void:
	room.hold_inside(car)
	room.place(car)
	if _drag == "":
		room.focus = Vector2(car.x, car.z)


## X and Y on a pad; keys that do the same.
func _input(e: InputEvent) -> void:
	if not is_visible_in_tree() or not e.is_pressed() or e.is_echo() or not _dialog().is_empty():
		return
	var what := ""
	if e is InputEventJoypadButton:
		what = {JOY_BUTTON_X: "menu", JOY_BUTTON_Y: "add", JOY_BUTTON_LEFT_STICK: "walk"}.get(e.button_index, "")
	elif e is InputEventKey:
		what = {KEY_C: "menu", KEY_N: "add", KEY_DELETE: "remove", KEY_F: "walk", KEY_V: "view"}.get(e.keycode, "")
	if state == "walk":
		what = {"add": "view" if e is InputEventJoypadButton else "", "walk": "sit" if e is InputEventKey else "stop"}.get(what, what)
	if what == "" or what == "remove" and state == "walk" or what == "view" and state != "walk" or not state in ["look", "walk"]:
		return
	get_viewport().set_input_as_handled()
	match what:
		"menu": open_menu()
		"add": add_car()
		"remove": ask_remove()
		"walk": walk()
		"stop": back()
		"sit": sit()
		"view":
			room.walker.first_person = not room.walker.first_person
			if not Game.selftest:
				Game.settings.set_value("gameplay", "walk_first_person", room.walker.first_person)
				Game.settings.save()


func _on_stage_input(e: InputEvent) -> void:
	if e is InputEventMouse:
		_mouse(e)
	elif e.is_action_pressed(&"ui_accept"):
		if state == "look":
			start_move()
		elif state == "move":
			put_down()
		elif state == "walk" and not e is InputEventKey:
			sit()
	_stage.accept_event()


func _mouse(e: InputEventMouse) -> void:
	if state == "walk":
		return
	if e is InputEventMouseButton:
		var b := e as InputEventMouseButton
		if b.pressed and b.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			room.zoom_view(0.9 if b.button_index == MOUSE_BUTTON_WHEEL_UP else 1.11)
		elif b.pressed and _drag == "":
			_stage.grab_focus()
			_pressed_at = b.position
			var hit := room.car_at(b.position) if state != "sit" else {}
			if b.button_index != MOUSE_BUTTON_LEFT or hit.is_empty() or (state == "move" and hit.id != car.id):
				_drag = "view"
			else:
				if state == "look":
					car = hit
				_grab = Vector2(car.x, car.z) - _under(b.position)
				_drag = "press"
				if b.double_click and state == "look":
					_drag = ""
					room.focus = Vector2(car.x, car.z)
					open_menu()
		elif not b.pressed:
			if _drag == "car" and room.fits(car):
				put_down()
			_drag = ""
	elif e is InputEventMouseMotion:
		var m := e as InputEventMouseMotion
		if _drag == "view":
			room.turn_view(m.relative * 0.005)
		elif _drag == "press" and m.position.distance_to(_pressed_at) > DRAG_PX:
			if state == "look":
				start_move()
			_drag = "car"
		if _drag == "car":
			var at := _under(m.position) + _grab
			car.x = at.x
			car.z = at.y
			_moved()


func _under(px: Vector2) -> Vector2:
	var p: Variant = room.floor_at(px, 0.5)
	return Vector2(car.x, car.z) if p == null else p


## Right stick and triggers (PadMenus).
func pad_look(look: Vector2, zoom: float, delta: float) -> void:
	if room.on_foot():                       # Walker reads the stick itself
		return
	room.turn_view(look * 2.2 * delta)
	if absf(zoom) > 0.05:
		room.zoom_view(exp(-zoom * 1.3 * delta))


## LB / RB: the next car. While a car is moved they turn it instead (_process).
func switch_tab(step: int) -> void:
	var all := room.garage.cars
	if state == "look" and not all.is_empty():
		choose(all[posmod(all.find(car) + step, all.size())] if not car.is_empty() else all[0])


func back() -> void:
	var open := _dialog()
	if not open.is_empty():
		open[0].cancel()
		return
	match state:
		"look": Game.goto_main_menu()
		"move": _cancel_move()
		"menu": close_menu()
		"sit":
			room.inside = {}
			_go_home()
		"walk":
			home = "look"
			state = "look"
			room.stop_walking()
			car = room.near(room.focus)


func _dialog() -> Array:
	return find_children("*", "ConfirmDialog", true, false).filter(func(n: Node) -> bool: return not n.is_queued_for_deletion())


# ----------------------------------------------------------------- actions --

## On foot, beside the chosen car.
func walk() -> void:
	if not room.ready_now():
		return
	home = "walk"
	state = "walk"
	room.walk(car)
	_hold_walker()


## After move, menu and sit: back to where it was called from.
func _go_home() -> void:
	if home == "walk" and not room.on_foot():
		walk()
	state = home
	_hold_walker()


func _hold_walker() -> void:
	if room.walker != null:
		room.walker.frozen = state != "walk" or not is_visible_in_tree()


func sit() -> void:
	if car.is_empty():
		return
	if room.on_foot():
		room.stop_walking()
	state = "sit"
	room.sit_in(car)


func choose(e: Dictionary) -> void:
	car = e
	if not e.is_empty():
		room.focus = Vector2(e.x, e.z)


func start_move() -> void:
	if car.is_empty() or room.node_of(car) == null:
		return
	if room.on_foot():
		room.stop_walking()
		room.focus = Vector2(car.x, car.z)
	_from = {"x": car.x, "z": car.z, "yaw": car.yaw}
	state = "move"


func turn(by: float) -> void:
	car.yaw += by
	_moved()


func put_down() -> void:
	var step := deg_to_rad(TURN_STEP)
	var was: float = car.yaw
	car.yaw = wrapf(roundf(was / step) * step, -PI, PI)
	room.hold_inside(car)
	if not room.fits(car):
		car.yaw = was
		_moved()
		Game.toast("There is something in the way. Move it until the outline is green.", 3.0, Ui.WARN)
		return
	room.place(car)
	room.focus = Vector2(car.x, car.z)
	_go_home()
	_from = {}
	room.garage.save()


func _cancel_move() -> void:
	_drag = ""
	if _from.has("new"):
		state = "look"
		_take_out()
		return
	car.merge(_from, true)
	_from = {}
	room.place(car)
	room.focus = Vector2(car.x, car.z)
	_go_home()


func add_car() -> void:
	if room.garage.cars.size() >= MyGarage.MOST:
		Game.toast("The garage is full. Take a car out first.", 3.0, Ui.WARN)
		return
	Game.push_screen(CarPicker.new("garage_room", _add))


## Another model or configuration for the car that stands here; it keeps its place, and its paint if the model is the same.
func _swap(b: Dictionary) -> void:
	if Game.garage.SetupId(b.selection) == Game.garage.SetupId(car.sel):
		return
	if not CarList.has_name(car.sel):
		var kept: String = Game.garage.FreeBuildName("My " + String(CarList.of_base(car.sel.base).model.title))
		var err: String = Game.garage.SaveSetup(kept, car.sel)
		if err != "":
			Game.toast("Not changed: its parts could not be saved. " + err, 4.0, Ui.BAD)
			return
		Game.toast("What it was is saved as " + kept, 4.0)
	var used := MyGarage.is_in_use(car)
	room.garage.change(car, b.name, b.selection)
	if used:
		_use()
	_redraw_car()


## The car picked, in a free place and in hand, ready to be moved.
func _add(b: Dictionary) -> void:
	var e := room.garage.add(b.name, b.selection)
	e.x = room.focus.x
	e.z = room.focus.y
	room.show_car(e)
	if not room.find_place(e):
		room.garage.remove(e)
		room.hide_car(e)
		Game.toast("No free place is large enough. Move or take out a car first.", 4.0, Ui.WARN)
		return
	room.place(e)
	choose(e)
	start_move()
	_from["new"] = true


func ask_remove() -> void:
	if car.is_empty():
		return
	ConfirmDialog.ask(self, "Take %s out?" % car.name, "It leaves the garage with its parts and colours. Builds you saved under Parts and paint stay there.", "Take it out", _take_out)


func _take_out() -> void:
	_from = {}
	close_menu()
	room.garage.remove(car)
	room.hide_car(car)
	room.garage.save()
	car = room.near(room.focus)


# -------------------------------------------------------------- car menu --

func open_menu() -> void:
	if car.is_empty():
		return
	state = "menu"
	_hold_walker()
	room.focus = Vector2(car.x, car.z)
	_stage.focus_mode = Control.FOCUS_NONE
	_panel = Ui.panel(self, Color(Ui.BG_SOLID, 0.94))
	_panel.custom_minimum_size.x = 400
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_panel.offset_right = -Ui.SPACE_XXL
	var v := Ui.vbox(_panel, Ui.SPACE_S)
	Ui.label(v, car.name, Ui.SIZE_HEADING)
	_first = null
	if not MyGarage.is_in_use(car):
		_entry(v, "wheel", "Drive this car", func() -> void:
			if _use():
				close_menu()
				Game.toast("This is your car now: " + String(car.name)))
	_entry(v, "length", "Move it", func() -> void:
		close_menu()
		start_move())
	_entry(v, "list", "Model and configuration", func() -> void:
		close_menu()
		Game.push_screen(CarPicker.new("garage_room", _swap, car.sel)))
	_entry(v, "bolt", "Upgrade and tune", func() -> void: _edit(TuneScreen.new("menu", _camera_from_car())))
	_entry(v, "wrench", "Parts and paint", func() -> void: _edit(ModsScreen.new("menu")))
	_entry(v, "corner", "Design", func() -> void: _edit(DesignScreen.new()))
	_entry(v, "car", "Sit inside", func() -> void:
		close_menu()
		sit())
	if home == "look":
		_entry(v, "person", "Walk round it", func() -> void:
			close_menu()
			walk())
	_entry(v, "undo", "Take it out of the garage", ask_remove)
	_entry(v, "left", "Close", close_menu)
	focus_first()


func _entry(v: Node, icon: String, text: String, cb: Callable) -> void:
	var b := Ui.icon_button(v, icon, text, cb)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size.y = 48
	if _first == null:
		_first = b


## Where the camera is as the car sees it, for the next page to begin there.
func _camera_from_car() -> Array:
	var node := room.node_of(car)
	if node == null:
		return []
	var cam: Transform3D = node.global_transform.affine_inverse() * room.cam.global_transform
	return [cam.origin, Vector3(0, 0.55, 0), room.cam.fov]


func close_menu() -> void:
	if _panel != null:
		remove_child(_panel)
		_panel.queue_free()
		_panel = null
	_stage.focus_mode = Control.FOCUS_ALL
	_first = _stage
	if state == "menu":
		_go_home()
	_stage.grab_focus()


func _use() -> bool:
	var err := room.garage.use(car)
	if err != "":
		Game.toast("Not changed: " + err, 4.0, Ui.BAD)
	return err == ""


## Parts, paint and setup work on the car in use, so this one becomes that first. What was changed comes back here.
func _edit(screen: Control) -> void:
	if not _use():
		screen.free()
		return
	close_menu()
	_editing = car.id
	Game.push_screen(screen)


func on_return() -> void:
	if _editing < 0 or car.get("id", -1) != _editing:
		return
	_editing = -1
	if String(car.sel.get("base", "")) != String(Game.garage_selection.get("base", "")):
		if not room.garage.cars.any(MyGarage.is_in_use) and room.garage.cars.size() < MyGarage.MOST:   # another car was chosen there: it gets a place of its own
			_add({"name": Game.setup_name(), "selection": Game.garage_selection})
		return
	if MyGarage.is_in_use(car):
		return
	var title := Game.setup_name()
	if not title.begins_with("Unsaved "):
		car.name = title
	car.sel = Game.garage_selection.duplicate(true)
	car.colours = Game.colours[Game.car_key_of(car.sel)].duplicate(true)
	_redraw_car()


func _redraw_car() -> void:
	room.show_car(car)
	if not room.fits(car):               # wider or longer than before
		room.find_place(car)
		room.place(car)
	room.garage.save()
	_shown = ""
