class_name Stepper
extends Control
## One setting as a row: name, value between two arrows, and a scale that shows where in its range the value is.
## Left and right change it, so a controller never has to open a list. The mouse can click the arrows or turn its wheel.

signal stepped(index: int)
signal refused(index: int)           ## the next value is not allowed

const VALUE_X := 0.42                ## where the value part starts, as a share of the width
const SCALE_W := 170.0

var title := ""
var values: Array = []               ## [{text, ok}]
var index := 0
var standard := -1                   ## marked on the scale
var changed := false


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	custom_minimum_size = Vector2(700, 50)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)


func set_index(i: int) -> void:
	index = i
	queue_redraw()


func step(dir: int) -> void:
	var to := index + dir
	if to < 0 or to >= values.size():
		return
	if not bool(values[to].ok):
		refused.emit(to)
		return
	index = to
	queue_redraw()
	stepped.emit(to)


func _gui_input(e: InputEvent) -> void:
	if e.is_action_pressed(&"ui_left", true):
		step(-1)
	elif e.is_action_pressed(&"ui_right", true):
		step(1)
	elif e is InputEventMouseButton and e.pressed:
		if e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			return                       # the wheel scrolls the list
		grab_focus()
		if e.button_index == MOUSE_BUTTON_LEFT and e.position.x > size.x * VALUE_X:
			step(-1 if e.position.x < (size.x * VALUE_X + size.x - SCALE_W) * 0.5 else 1)
	else:
		return
	accept_event()


func _draw() -> void:
	var on := has_focus()
	draw_style_box(Ui.box(Ui.PANEL_LIGHT if not on else Ui.SELECTED_BG, Ui.RADIUS, 0, Ui.LINE if not on else Ui.ACCENT, 1 if not on else 2), Rect2(Vector2.ZERO, size))
	var font := get_theme_font("font", "Label")
	var head := Ui.head_font()
	var y := size.y * 0.5 + Ui.SIZE_BODY * 0.36
	draw_string(font, Vector2(Ui.SPACE_M, y), title, HORIZONTAL_ALIGNMENT_LEFT, size.x * VALUE_X - 24, Ui.SIZE_BODY, Ui.TEXT)
	var x0 := size.x * VALUE_X
	var x1 := size.x - SCALE_W - Ui.SPACE_M
	for s: Array in [["left", x0, index > 0], ["right", x1 - 22.0, index < values.size() - 1]]:
		draw_texture(UiIcons.tex(s[0], 22), Vector2(s[1], (size.y - 22.0) * 0.5), (Ui.ACCENT if on else Ui.TEXT) if s[2] else Color(Ui.DIM, 0.25))
	if values.is_empty():
		return
	draw_string(head, Vector2(x0 + 26, y), String(values[index].text), HORIZONTAL_ALIGNMENT_CENTER, x1 - x0 - 52, Ui.SIZE_BODY, Ui.ACCENT if changed else Ui.TEXT)
	# The scale: one mark per value, a longer one for the standard setting, a block where it is now.
	var a := x1 + Ui.SPACE_M
	var w := SCALE_W - Ui.SPACE_M
	var mid := size.y * 0.5
	var n := maxi(values.size() - 1, 1)
	draw_line(Vector2(a, mid), Vector2(a + w, mid), Ui.LINE, 2.0)
	for k in values.size():
		var x := a + w * k / n
		var h := 9.0 if k == standard else 4.0
		draw_line(Vector2(x, mid - h), Vector2(x, mid + h), (Ui.DIM if k == standard else Ui.LINE_HI) if bool(values[k].ok) else Color(Ui.BAD, 0.7), 2.0)
	draw_rect(Rect2(a + w * index / n - 4.0, mid - 9.0, 8.0, 18.0), Ui.ACCENT if on or changed else Ui.TEXT)
