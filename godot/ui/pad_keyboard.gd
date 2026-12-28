class_name PadKeyboard
extends Control
## Typing with a pad: a keyboard over the current screen, for one text box. It takes every pad event while it is open,
## so nothing underneath moves. A real keyboard still works: its first key closes this one.

const ROWS := ["1234567890", "qwertyuiop", "asdfghjkl'", "zxcvbnm-_."]
const LAST := ["Capitals", "Space", "Delete", "Done"]
const HELP := [["A", "Type"], ["X", "Delete"], ["Y", "Space"], ["B", "Cancel"], ["Menu", "Done"]]

static var _open: PadKeyboard = null

var _edit: LineEdit
var _text: Label
var _keys: Array[Array] = []         ## rows of Button
var _row := 1
var _col := 0
var _capitals := true
var _before := ""


static func open_now() -> bool:
	return is_instance_valid(_open) and _open.is_inside_tree()


static func open(screen: Control, edit: LineEdit) -> PadKeyboard:
	var k := PadKeyboard.new()
	k._edit = edit
	k._before = edit.text
	_open = k
	screen.add_child(k)
	return k


func _ready() -> void:
	theme = Ui.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var veil := ColorRect.new()
	veil.color = Ui.VEIL
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(veil)
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(centre)
	var v := Ui.vbox(Ui.card(centre), Ui.SPACE_S)
	_text = Ui.label(v, "", Ui.SIZE_HEADING)
	_text.custom_minimum_size = Vector2(760, 48)
	_text.clip_text = true
	for line: String in ROWS:
		var r := Ui.hbox(v, Ui.SPACE_S)
		_keys.append(Array(line.split("")).map(func(ch: String) -> Button: return _key(r, ch, 70)))
	var low := Ui.hbox(v, Ui.SPACE_S)
	_keys.append(LAST.map(func(t: String) -> Button: return _key(low, t, 187)))
	_show()


func _key(row: Node, text: String, width: float) -> Button:
	var b := Ui.button(row, text, func() -> void: _type(text), width)
	b.focus_mode = Control.FOCUS_NONE        # the choice is drawn here; the focus stays on the text box
	return b


func _show() -> void:
	_text.text = _edit.text + "_"
	for r in _keys.size():
		for c in _keys[r].size():
			var b: Button = _keys[r][c]
			if r < ROWS.size():
				b.text = ROWS[r][c].to_upper() if _capitals else ROWS[r][c]
			if r == _row and c == _col:
				UiStyle.primary(b)
			else:
				for s: String in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]:
					b.remove_theme_stylebox_override(s)
				for s: String in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
					b.remove_theme_color_override(s)


func _type(key: String) -> void:
	match key:
		"Capitals":
			_capitals = not _capitals
		"Space":
			_add(" ")
		"Delete":
			_edit.text = _edit.text.left(-1)
		"Done":
			_close()
			return
		_:
			_add(key.to_upper() if _capitals else key)
			_capitals = false
	_show()


func _add(ch: String) -> void:
	if _edit.max_length <= 0 or _edit.text.length() < _edit.max_length:
		_edit.text += ch


## Up and down keep the place across rows of different length.
func _move(dx: int, dy: int) -> void:
	if dy != 0:
		var from := _keys[_row].size()
		_row = posmod(_row + dy, _keys.size())
		_col = clampi(floori((_col + 0.5) * _keys[_row].size() / from), 0, _keys[_row].size() - 1)
	_col = posmod(_col + dx, _keys[_row].size())
	_show()


func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		if event.is_action_pressed(&"ui_cancel"):
			get_viewport().set_input_as_handled()
		if event.pressed:
			_close()
		return
	if not (event is InputEventJoypadButton or event is InputEventJoypadMotion or event is InputEventAction):
		return
	get_viewport().set_input_as_handled()
	var b := event as InputEventJoypadButton
	if event.is_action_pressed(&"ui_up"):
		_move(0, -1)
	elif event.is_action_pressed(&"ui_down"):
		_move(0, 1)
	elif event.is_action_pressed(&"ui_left"):
		_move(-1, 0)
	elif event.is_action_pressed(&"ui_right"):
		_move(1, 0)
	elif event.is_action_pressed(&"ui_accept"):
		var chosen: Button = _keys[_row][_col]
		_type(chosen.text.to_lower() if _row < ROWS.size() else chosen.text)
	elif event.is_action_pressed(&"ui_cancel"):
		_edit.text = _before
		_close()
	elif b != null and b.pressed and b.button_index == JOY_BUTTON_X:
		_type("Delete")
	elif b != null and b.pressed and b.button_index == JOY_BUTTON_Y:
		_type("Space")
	elif b != null and b.pressed and b.button_index == JOY_BUTTON_START:
		_type("Done")


func _close() -> void:
	_open = null
	get_parent().remove_child(self)
	queue_free()
	if is_instance_valid(_edit) and _edit.is_inside_tree():
		_edit.caret_column = _edit.text.length()
		_edit.grab_focus()
