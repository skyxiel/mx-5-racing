class_name DesignScreen
extends MenuScreen
## The livery editor (ADR-099): the car's paint, and shapes, texts and numbers on top of it. On the left what the design is
## made of, in the middle the chosen piece, on the right the car. "Place it" moves the piece straight on the car: left
## stick, LB / RB to turn, triggers for the size. Works on a copy of the colours of the car in use, like Parts and paint.

const COLOURS := ["#f2f2f0", "#9a9ea5", "#3f444c", "#0b0c0e", "#6b0a10", "#b3121a", "#c4500a", "#d1a106", "#0c3b24", "#3f8f3a", "#0b5a5c", "#4f8fc0", "#123f8c", "#3a1650", "#c2407a", "#a08d6c"]
const NAMES := ["White", "Silver", "Grey", "Black", "Deep red", "Bright red", "Orange", "Yellow", "Racing green", "Green", "Teal", "Sky blue", "Blue", "Purple", "Pink", "Sand"]
const SPONSORS := ["QUILLMOOR", "TARNBECK", "PIPKIN", "MX-5 RACING"]        ## made up
const VIEWS := {"sides": [270.0, 6.0, 8.6, Vector3(0, 0.55, 0)], "left": [270.0, 6.0, 8.6, Vector3(0, 0.55, 0)], "right": [90.0, 6.0, 8.6, Vector3(0, 0.55, 0)], "top": [180.0, 52.0, 6.8, Vector3(0, 0.6, 0)],
	"top_both": [180.0, 52.0, 6.8, Vector3(0, 0.6, 0)], "nose": [180.0, 8.0, 5.2, Vector3(0, 0.5, -1.0)], "tail": [0.0, 8.0, 5.2, Vector3(0, 0.5, 1.0)]}

var _key := "road"
var _c := {}                         ## {paint, rims, livery, design} being worked on
var _on := -1                        ## the chosen piece; -1 = the car's paint
var _placing := false
var _before := {}                    ## the piece as it was before "Place it"
var _asking := false
var _view: CarView
var _pieces: VBoxContainer
var _form: VBoxContainer
var _foot: HBoxContainer
var _ask: HBoxContainer
var _stage: Control                  ## holds the focus while a piece is being placed
var _tip: Label


func build() -> void:
	_key = Game.car_key_of(Game.garage_selection)
	_c = Game.colours[_key].duplicate(true)
	var col := page("garage_room", 1780)
	Ui.title(col, "Design", Game.setup_name())
	var mid := Ui.hbox(col, Ui.SPACE_L)
	mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_pieces = ModsScreen._column(mid, 300)
	_form = ModsScreen._column(mid, 560, true)
	var side := Ui.vbox(mid, Ui.SPACE_S)
	side.custom_minimum_size.x = 820
	_view = CarView.new()
	_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(_view)
	_tip = Ui.label(side, "", Ui.SIZE_BODY, Ui.DIM)
	_foot = Ui.hbox(col, Ui.SPACE_M)
	Ui.primary(Ui.icon_button(_foot, "check", "Use this design", _apply))
	Ui.icon_button(_foot, "undo", "Undo changes", func() -> void:
		_c = Game.colours[_key].duplicate(true)
		_choose(-1))
	back_button(_foot)
	_ask = Ui.hbox(col, Ui.SPACE_M)
	_ask.visible = false
	Ui.label(_ask, "Keep your design?", Ui.SIZE_BODY).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	Ui.primary(Ui.button(_ask, "Use this design", _apply, 180))
	Ui.button(_ask, "Throw it away", Game.pop_screen, 180)
	Ui.button(_ask, "Stay here", back, 140)
	_stage = Control.new()
	_stage.focus_mode = Control.FOCUS_NONE
	for s: String in ["neighbor_left", "neighbor_right", "neighbor_top", "neighbor_bottom", "next", "previous"]:
		_stage.set("focus_" + s, NodePath("."))
	_stage.gui_input.connect(func(e: InputEvent) -> void:
		if e.is_action_pressed(&"ui_accept"):
			_place_done(true)
		_stage.accept_event())
	add_child(_stage)
	_draw_all()
	_show_car()


func _draw_all() -> void:
	_draw_pieces()
	_draw_form()


# ------------------------------------------------------------------ pieces --

func _draw_pieces() -> void:
	ModsScreen._clear(_pieces)
	Ui.section(_pieces, "Pieces, the last one on top")
	_first = _piece_button("Paint and wheels", -1)
	for i in (_c.design as Array).size():
		var b := _piece_button("%d  %s" % [i + 1, piece_name(_c.design[i])], i)
		if i == _on:
			_first = b
	Ui.section(_pieces, "Add")
	for s: Array in CarDesign.SHAPES:
		var b := Ui.button(_pieces, s[1], func() -> void: _add(s[0]))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.disabled = (_c.design as Array).size() >= CarDesign.MOST


static func piece_name(l: Dictionary) -> String:
	if l.shape == "text":
		return l.text if l.text != "" else "Empty text"
	for s: Array in CarDesign.SHAPES:
		if s[0] == l.shape:
			return s[1]
	return ""


func _piece_button(text: String, i: int) -> Button:
	var b := Ui.button(_pieces, text, func() -> void: _choose(i))
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	UiStyle.nav(b, i == _on)
	return b


func _choose(i: int) -> void:
	_on = i
	_draw_all()
	_show_car()
	focus_first.call_deferred()


func _add(shape: String) -> void:
	_c.design.append(CarDesign.fresh(shape, Color(_c.paint) if _c.paint != "" else Mx5Car.standard_paint(_key)))
	_choose(_c.design.size() - 1)


func _show_car(turn := true) -> void:
	_view.show_look(Game.car_look({}, {_key: _c}))
	if turn:
		if _on < 0:
			_view.look_at_part("")
		else:
			_view.look_from(VIEWS[_c.design[_on].zone])
	_tip.text = "" if _on < 0 else ("Place it moves the piece straight on the car." if not _placing else "Left stick or arrows move it, LB / RB or Q / E turn it, triggers or + / - change its size.")


# ------------------------------------------------------------ the piece --

func _draw_form() -> void:
	ModsScreen._clear(_form)
	if _on < 0:
		_draw_paint()
		return
	var l: Dictionary = _c.design[_on]
	Ui.section(_form, piece_name(l))
	var top := Ui.hbox(_form, Ui.SPACE_S)
	Ui.primary(Ui.icon_button(top, "length", "Place it", _place))
	Ui.button(top, "Copy", func() -> void:
		if _c.design.size() < CarDesign.MOST:
			_c.design.insert(_on + 1, l.duplicate())
			_choose(_on + 1))
	Ui.button(top, "Down", func() -> void: _shift(-1)).disabled = _on == 0
	Ui.button(top, "Up", func() -> void: _shift(1)).disabled = _on == _c.design.size() - 1
	Ui.button(top, "Remove", func() -> void:
		_c.design.remove_at(_on)
		_choose(_on - 1))
	if l.shape == "text":
		_text_rows(l)
	Ui.option_row(_form, "Where", CarDesign.ZONES, l.zone, func(z: String) -> void:
		var was := CarDesign.limits(l.zone)
		l.zone = z
		if CarDesign.limits(z) != was:       # another part of the car: start in its middle
			var lim := CarDesign.limits(z)
			l.a = 0.0
			l.b = 0.0 if lim[1].x < 0.0 else 0.5
		_tidy()
		_show_car()
		_draw_form.call_deferred()
		_refocus.call_deferred("Where"), 170).name = "Where"
	var side: bool = String(l.zone) in ["sides", "left", "right"]
	var top_zone: bool = String(l.zone).begins_with("top")
	var lim := CarDesign.limits(l.zone)
	_slider("Forwards" if side or top_zone else "Sideways", "a", lim[0], 0.01)
	_slider("Sideways" if top_zone else "Height", "b", lim[1], 0.01)
	if l.shape != "text":
		_slider("Length", "w", Vector2(0.03, 4.2), 0.01)
	_slider("Size" if l.shape == "text" else "Width", "h", Vector2(0.03, 2.0 if l.shape != "text" else 0.8), 0.01)
	_slider("Turn", "turn", Vector2(-180, 180), 1.0)
	_swatches("Colour", l.color, "", func(c: String) -> void: l.color = c)


func _slider(title: String, field: String, span: Vector2, step: float) -> void:
	var l: Dictionary = _c.design[_on]
	var unit := 1.0 if field == "turn" else 100.0
	Ui.slider_row(_form, title, span.x * unit, span.y * unit, step * unit, float(l[field]) * unit, "%.0f°" if field == "turn" else "%.0f cm", func(v: float) -> void:
		l[field] = v / unit
		_tidy()
		_show_car(false), 170)


func _text_rows(l: Dictionary) -> void:
	var row := Ui.hbox(_form, Ui.SPACE_S)
	Ui.label(row, "Text").custom_minimum_size.x = 170
	var edit := LineEdit.new()
	edit.text = l.text
	edit.max_length = 16
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edit.custom_minimum_size.y = 44
	edit.text_changed.connect(func(t: String) -> void:
		l.text = t
		_tidy()
		_show_car(false)
		_draw_pieces.call_deferred())
	row.add_child(edit)
	var ready_made := HFlowContainer.new()
	_form.add_child(ready_made)
	for s: String in SPONSORS:
		Ui.button(ready_made, s, func() -> void:
			l.text = s
			_choose(_on))


func _shift(by: int) -> void:
	var l: Dictionary = _c.design.pop_at(_on)
	_c.design.insert(_on + by, l)
	_choose(_on + by)


## Keeps the piece within its limits; the same Dictionary stays in use by the controls.
func _tidy() -> void:
	var good := CarDesign.clean([_c.design[_on]])
	if not good.is_empty():
		(_c.design[_on] as Dictionary).merge(good[0], true)


func _refocus(control: String) -> void:
	var c := _form.find_child(control, true, false) as Control
	if c != null:
		c.grab_focus()


func _draw_paint() -> void:
	_swatches("Body colour", _c.paint, "Standard", func(c: String) -> void: _c.paint = c)
	_swatches("Wheel colour", _c.rims, "As supplied", func(c: String) -> void: _c.rims = c)
	Ui.section(_form, "Under your pieces")
	var base := HFlowContainer.new()
	_form.add_child(base)
	for d: Array in [["Standard", ""], ["Plain", "plain"], ["Race stripes", "race"], ["Rally", "rally"]]:
		if _key == "seven" and d[1] == "rally":
			continue
		_mark(Ui.button(base, d[0], func() -> void:
			_c.livery = d[1]
			_show_car(false)
			_draw_form()
			_refocus.call_deferred("base " + String(d[0])), 120), _c.livery == d[1]).name = "base " + String(d[0])
	Ui.section(_form, "Start from")
	Ui.para(_form, "Replaces the pieces you have. The car's own number and names go away while it has pieces.")
	var from := HFlowContainer.new()
	_form.add_child(from)
	for s: Array in CarDesign.starters():
		Ui.button(from, s[0], func() -> void:
			_c.design = (s[1] as Array).duplicate(true)
			_draw_pieces()
			_show_car(false), 120)


static func _mark(b: Button, on: bool) -> Button:
	if on:
		b.add_theme_color_override("font_color", Ui.ACCENT)
	return b


## Colour samples. standard: name of the first one, which stands for "no choice"; "" = there is none.
func _swatches(title: String, now: String, standard: String, pick: Callable) -> void:
	Ui.section(_form, title)
	var g := GridContainer.new()
	g.columns = 8
	_form.add_child(g)
	var row := Ui.hbox(_form, Ui.SPACE_S) if standard != "" else null
	for i in COLOURS.size():
		var hex: String = COLOURS[i]
		var id := "%s %s" % [title, NAMES[i]]
		var b := Ui.button(g, "", _picked.bind(pick, hex, id), 56)
		b.name = id
		b.tooltip_text = NAMES[i]
		for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
			b.add_theme_stylebox_override(state, Ui.box(Color(hex), Ui.RADIUS, 0, Ui.TEXT if hex == now else Ui.CHIP_EDGE, 4 if hex == now else 1))
	if row != null:
		var id := "%s %s" % [title, standard]
		_mark(Ui.button(row, standard, _picked.bind(pick, "", id), 150), now == "").name = id


func _picked(pick: Callable, hex: String, control: String) -> void:
	pick.call(hex)
	_show_car(false)
	_draw_form()
	_refocus.call_deferred(control)


# --------------------------------------------------------------- placing --

func _place() -> void:
	_before = _c.design[_on].duplicate()
	_placing = true
	_stage.focus_mode = Control.FOCUS_ALL
	_stage.grab_focus()
	_show_car()


func _place_done(keep: bool) -> void:
	if not keep:
		(_c.design[_on] as Dictionary).merge(_before, true)
	_placing = false
	_stage.focus_mode = Control.FOCUS_NONE
	_draw_all()
	_show_car(false)
	_first.grab_focus()


func _process(delta: float) -> void:
	if not _placing or not is_visible_in_tree():
		return
	var l: Dictionary = _c.design[_on]
	var go := Input.get_vector(&"ui_left", &"ui_right", &"ui_down", &"ui_up", 0.2)
	var turn := Input.get_action_strength(&"menu_tab_prev") - Input.get_action_strength(&"menu_tab_next") + float(Input.is_physical_key_pressed(KEY_Q)) - float(Input.is_physical_key_pressed(KEY_E))
	var grow := Input.get_joy_axis(maxi(PadDevice.last, 0), JOY_AXIS_TRIGGER_RIGHT) - Input.get_joy_axis(maxi(PadDevice.last, 0), JOY_AXIS_TRIGGER_LEFT)
	grow += float(Input.is_key_pressed(KEY_EQUAL) or Input.is_key_pressed(KEY_KP_ADD)) - float(Input.is_key_pressed(KEY_MINUS) or Input.is_key_pressed(KEY_KP_SUBTRACT))
	if go == Vector2.ZERO and turn == 0.0 and absf(grow) < 0.05:
		return
	var by := go * 0.55 * delta
	match String(l.zone):
		"sides", "left":                     # seen from the left, the nose is on the left
			l.a -= by.x
			l.b += by.y
		"right":
			l.a += by.x
			l.b += by.y
		"top", "top_both":                   # seen from in front of the car
			l.a -= by.y
			l.b -= by.x
		_:
			l.a += by.x
			l.b += by.y
	l.turn += clampf(turn, -1.0, 1.0) * 60.0 * delta * (-1.0 if String(l.zone) in ["sides", "left"] else 1.0)
	if absf(grow) >= 0.05:
		var f := exp(clampf(grow, -1.0, 1.0) * delta)
		l.w *= f
		l.h *= f
	_tidy()
	_show_car(false)


func pad_look(stick: Vector2, zoom: float, delta: float) -> void:
	_view.pad(stick.x, 0.0 if _placing else zoom, delta)


func own_hints() -> Array:
	var ok := PadDevice.label(&"menu_accept")
	var no := PadDevice.label(&"menu_back")
	if _placing:
		return [["Left stick", "Move"], ["%s / %s" % [PadDevice.label(&"menu_tab_prev"), PadDevice.label(&"menu_tab_next")], "Turn"], ["LT / RT", "Size"], [ok, "Done"], [no, "Put it back"]]
	return [[ok, "Select"], [no, "Back"], ["Right stick", "Turn the car"], ["LT / RT", "Zoom"]]


# ---------------------------------------------------------------- leaving --

func changed() -> bool:
	return _c != Game.colours[_key]


func _apply() -> void:
	var all := Game.colours.duplicate(true)
	_c.design = CarDesign.clean(_c.design)
	all[_key] = _c.duplicate(true)
	Game.set_colours(all)
	Game.toast("Design ready")
	Game.pop_screen()


func leave() -> bool:
	if not changed():
		return true
	if not _asking:
		back()
	return false


func back() -> void:
	if _placing:
		_place_done(false)
		return
	if not changed():
		Game.pop_screen()
		return
	_asking = not _asking
	_foot.visible = not _asking
	_ask.visible = _asking
	if _asking:
		(_ask.get_child(1) as Button).grab_focus()
	else:
		focus_first()
