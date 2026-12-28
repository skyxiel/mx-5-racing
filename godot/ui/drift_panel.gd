class_name DriftPanel
extends PanelContainer
## Drift score while driving: banked points, the drift going on with its multiplier, angle and time left.

var _banked: Label
var _now: Label
var _angle: Label
var _left: Label
var _dial: Control
var _deg := 0.0


func _ready() -> void:
	add_theme_stylebox_override("panel", Ui.box(Color(Ui.HUD_BG, 0.66), 8, 12))
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := Ui.vbox(self, 2)
	var top := Ui.hbox(v, 28)
	_left = Ui.label(top, "", 22, Ui.DIM)
	_left.custom_minimum_size.x = 90
	_banked = Ui.label(top, "0", 40)
	_banked.custom_minimum_size.x = 170
	_banked.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_angle = Ui.label(top, "", 22, Ui.DIM)
	_angle.custom_minimum_size.x = 90
	_angle.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_dial = Control.new()
	_dial.custom_minimum_size = Vector2(400, 10)
	_dial.draw.connect(_draw_dial)
	v.add_child(_dial)
	_now = Ui.label(v, " ", 26, Ui.ACCENT)
	_now.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func show_score(banked: float, pending: float, times: int, deg: float, left: float, close: bool) -> void:
	_banked.text = str(roundi(banked))
	_now.text = "+%d  x%d%s" % [roundi(pending), times, "   on the line" if close else ""] if pending > 0.0 else " "
	_angle.text = "%d°" % roundi(absf(deg))
	_left.text = "%d s" % ceili(left)
	_deg = deg
	_dial.queue_redraw()


## Bar from the middle to the side the tail hangs out, full at 60 degrees.
func _draw_dial() -> void:
	var c := _dial.size.x * 0.5
	_dial.draw_rect(Rect2(0, 0, _dial.size.x, 8), Color(1, 1, 1, 0.10))
	var w := clampf(_deg / 60.0, -1.0, 1.0) * c
	_dial.draw_rect(Rect2(minf(c, c + w), 0, absf(w), 8), Ui.ACCENT if absf(_deg) > 12.0 else Ui.DIM)
	_dial.draw_rect(Rect2(c - 1, 0, 2, 8), Color(1, 1, 1, 0.5))
