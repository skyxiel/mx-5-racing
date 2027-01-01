class_name Menu
extends PanelContainer
## One list: up and down choose, left and right change, A or Enter presses. Also works with the mouse.

const HELP := "PAD   Left stick: throttle and turn     Right stick: tip and roll     A: put back     X: next feel     Y: self-levelling\nD-pad left / right: gravity     D-pad up / down: camera tilt     View: hide display     Menu: this page\nKEYS   W A S D: throttle and turn     Arrows: tip and roll     R: put back     F: next feel     L: self-levelling\nG / H: gravity     Page up / down: camera tilt     Tab: hide display     Esc: this page"

var main: Main
var _rows: Array[Button] = []
var _items: Array = []


func _ready() -> void:
	# [name, what it shows, left/right, press]
	_items = [
		["Fly", func() -> String: return "", Callable(), main.close_menu],
		["Feel", main.feel_name, main.next_feel, main.next_feel.bind(1)],
		["Gravity", func() -> String: return "%.2f x real" % main.flight.feel.gravity, main.change_gravity, Callable()],
		["Motor power", func() -> String: return "%.1f x weight" % main.flight.feel.power, main.change_power, Callable()],
		["Stick speed", func() -> String: return "%d %%" % roundi(main.flight.stick_speed * 100), func(d: int) -> void: main.flight.stick_speed = clampf(snappedf(main.flight.stick_speed + d * 0.05, 0.01), 0.3, 2.0), Callable()],
		["Flying", func() -> String: return "Self-levelling" if main.flight.self_level else "Full FPV", func(_d: int) -> void: main.toggle_level(), main.toggle_level],
		["Camera tilt", func() -> String: return "%d°" % roundi(main.tilt), func(d: int) -> void: main.tilt = clampf(main.tilt + d * 5.0, 0.0, 60.0), Callable()],
		["Lens", func() -> String: return "%d° wide" % roundi(main.lens), func(d: int) -> void: main.lens = clampf(main.lens + d * 5.0, 60.0, 130.0), Callable()],
		["Picture", main.sharpness_name, main.change_sharpness, main.change_sharpness.bind(1)],
		["Speed in", func() -> String: return "mph" if main.mph else "km/h", func(_d: int) -> void: main.mph = not main.mph, func() -> void: main.mph = not main.mph],
		["Sound", func() -> String: return "%d %%" % roundi(main.volume * 100), func(d: int) -> void: main.volume = clampf(snappedf(main.volume + d * 0.1, 0.1), 0.0, 1.0), Callable()],
		["Full screen", func() -> String: return "On" if main.full_screen() else "Off", func(_d: int) -> void: main.toggle_screen(), main.toggle_screen],
		["Back to the start", func() -> String: return "", Callable(), main.restart],
		["Quit", func() -> String: return "", Callable(), main.quit],
	]
	var look := StyleBoxFlat.new()
	look.bg_color = Color(0.06, 0.07, 0.09, 0.92)
	look.set_content_margin_all(18)
	add_theme_stylebox_override("panel", look)
	set_anchors_and_offsets_preset(PRESET_CENTER)
	grow_horizontal = GROW_DIRECTION_BOTH
	grow_vertical = GROW_DIRECTION_BOTH
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	add_child(v)
	var title := Label.new()
	title.text = "FPV Practice"
	title.add_theme_font_size_override("font_size", 26)
	v.add_child(title)
	for i in _items.size():
		var b := Button.new()
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 17)
		for part: String in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(part, _row_look(Color(1, 1, 1, 0.0 if part == "normal" else 0.08)))
		b.pressed.connect(_press.bind(i))
		b.gui_input.connect(_on_row_input.bind(i))
		v.add_child(b)
		_rows.append(b)
	for i in _rows.size():
		_rows[i].focus_neighbor_top = _rows[i - 1].get_path()
		_rows[i].focus_neighbor_bottom = _rows[(i + 1) % _rows.size()].get_path()
	var help := Label.new()
	help.text = HELP
	help.add_theme_font_size_override("font_size", 15)
	help.add_theme_color_override("font_color", Color(0.75, 0.78, 0.82))
	v.add_child(help)


static func _row_look(col: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = col
	s.content_margin_top = 2
	s.content_margin_bottom = 2
	return s


func open() -> void:
	visible = true
	refresh()
	_rows[0].grab_focus()


func refresh() -> void:
	for i in _rows.size():
		var value: String = _items[i][1].call()
		_rows[i].text = "  %s" % _items[i][0] if value == "" else "  %s:   %s%s%s" % [_items[i][0], "<  " if _items[i][2].is_valid() else "", value, "  >" if _items[i][2].is_valid() else ""]


func _press(i: int) -> void:
	if _items[i][3].is_valid():
		_items[i][3].call()
		refresh()


func _on_row_input(e: InputEvent, i: int) -> void:
	if e is InputEventJoypadButton and e.button_index in [JOY_BUTTON_A, JOY_BUTTON_B]:    # not in Godot's own list for buttons
		_rows[i].accept_event()
		if e.pressed and e.button_index == JOY_BUTTON_A:
			_press(i)
		elif e.pressed:
			main.close_menu()
		return
	var d := int(e.is_action_pressed("ui_right", true)) - int(e.is_action_pressed("ui_left", true))
	if e is InputEventMouseButton and e.pressed and _items[i][3].is_null():    # a click on the left or right half
		if e.button_index == MOUSE_BUTTON_LEFT:
			d = 1 if e.position.x > _rows[i].size.x / 2 else -1
	if d != 0:
		if _items[i][2].is_valid():
			_items[i][2].call(d)
			refresh()
		_rows[i].accept_event()
