class_name GearDial
extends Control
## Round dial: the gear in the middle, the speed under it, the revs as an arc around them with the last part marked,
## and a marker on the rim that turns with the steering. The arc is drawn again only when it has moved visibly.

const SIDE := 176.0
const FROM := 0.75 * PI              ## the arc starts at the lower left and runs clockwise
const SWEEP := 1.5 * PI
const STEER_TURN := 0.75 * PI        ## marker at full steering
const STEP := 0.004                  ## smallest visible change of the arc, as a part of it

var gear: Label
var speed: Label
var rpm: Label
var max_value := 8000.0:
	set(v):
		max_value = v
		queue_redraw()
var value := 0.0:                    ## engine speed [rpm], at most max_value
	set(v):
		value = clampf(v, 0.0, max_value)
		if absf(value / max_value - _drawn) > STEP:
			queue_redraw()
var red_from := 0.0                  ## [rpm] where the marked part starts; 0: none
var steer := 0.0:                    ## -1..1, right positive
	set(v):
		if absf(v - steer) > 0.003:
			steer = v
			queue_redraw()
var show_revs := true
var show_steer := true
var _drawn := -1.0


func _init() -> void:
	custom_minimum_size = Vector2(SIDE, SIDE)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	gear = _text(70, 22.0, 78.0)
	speed = _text(28, 96.0, 34.0)
	rpm = _text(15, 134.0, 20.0)
	rpm.add_theme_color_override("font_color", Ui.DIM)


func _text(px: int, y: float, h: float) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", Ui.head_font())
	l.add_theme_font_size_override("font_size", px)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.position = Vector2(0, y)
	l.size = Vector2(SIDE, h)
	add_child(l)
	return l


func _draw() -> void:
	var c := Vector2.ONE * SIDE * 0.5
	var r := SIDE * 0.5 - 14.0
	_drawn = value / max_value
	if show_revs:
		var red := clampf(red_from / max_value, 0.0, 1.0) if red_from > 0.0 else 1.0
		draw_arc(c, r, FROM, FROM + SWEEP, 48, Color(1, 1, 1, 0.12), 9.0, true)
		if red < 1.0:
			draw_arc(c, r, FROM + SWEEP * red, FROM + SWEEP, 12, Color(Ui.BAD, 0.45), 9.0, true)
		if _drawn > 0.005:
			draw_arc(c, r, FROM, FROM + SWEEP * _drawn, maxi(int(48 * _drawn), 3), Ui.BAD if _drawn >= red else Ui.TEXT, 9.0, true)
	if show_steer:
		var a := -PI * 0.5 + clampf(steer, -1.0, 1.0) * STEER_TURN
		var out := Vector2(cos(a), sin(a))
		draw_line(c + out * (r + 2.0), c + out * (SIDE * 0.5 - 1.0), Ui.ACCENT, 6.0, true)
