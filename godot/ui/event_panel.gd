class_name EventPanel
extends PanelContainer
## Top of the screen in an event that has its own clock: a big figure, and what to do now.

var _big: Label
var _line: Label


func _ready() -> void:
	add_theme_stylebox_override("panel", Ui.box(Color(Ui.HUD_BG, 0.66), 8, 12))
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := Ui.vbox(self, 0)
	_big = Ui.label(v, "0.00", 40)
	_big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_line = Ui.label(v, " ", 22, Ui.DIM)
	_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_line.custom_minimum_size.x = 440


func show_it(big: String, line: String) -> void:
	if _big.text != big:
		_big.text = big
	if _line.text != line:
		_line.text = line
