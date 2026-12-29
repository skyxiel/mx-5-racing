class_name PedalTrace
extends HBoxContainer
## The pedals while driving: throttle and brake over the last seconds, then a bar with its per cent for each pedal.
## Display only. Samples follow the simulation clock, so a pause leaves the lines where they are.

const SECONDS := 5.0
const RATE := 30.0                   ## [1/s] samples kept and drawn; the lines move in steps this small
const KEPT := int(SECONDS * RATE)
const GRAPH := Vector2(270, 118)
const BAR := Vector2(26, 96)
const PEDALS := [["C", Ui.CLUTCH], ["B", Ui.BAD], ["T", Ui.GOOD]]

var _graph: Control
var _bars: Array[Bar] = []
var _throttle := PackedFloat32Array()
var _brake := PackedFloat32Array()
var _last := -1.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 14)
	_graph = Control.new()
	_graph.custom_minimum_size = GRAPH
	_graph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_graph.draw.connect(_draw_graph)
	add_child(_graph)
	var bars := Ui.hbox(self, 6)
	for p: Array in PEDALS:
		var b := Bar.new(p[0], p[1])
		bars.add_child(b)
		_bars.append(b)


## Pedal positions 0..1 at the simulation time `now` [s].
func add(now: float, throttle: float, brake: float, clutch: float) -> void:
	_bars[0].put(clutch)
	_bars[1].put(brake)
	_bars[2].put(throttle)
	if now < _last:                  # restarted
		_throttle.clear()
		_brake.clear()
	elif _last >= 0.0 and now - _last < 1.0 / RATE:
		return
	_last = now
	_throttle.append(throttle)
	_brake.append(brake)
	if _throttle.size() > KEPT:
		_throttle.remove_at(0)
		_brake.remove_at(0)
	_graph.queue_redraw()


func _draw_graph() -> void:
	_graph.draw_rect(Rect2(Vector2.ZERO, GRAPH), Color(1, 1, 1, 0.05))
	for k in range(1, 4):
		var y := GRAPH.y * k / 4.0
		_graph.draw_line(Vector2(0, y), Vector2(GRAPH.x, y), Color(1, 1, 1, 0.09))
	_line(_throttle, Ui.GOOD)
	_line(_brake, Ui.BAD)


func _line(v: PackedFloat32Array, col: Color) -> void:
	var n := v.size()
	if n < 2:
		return
	var pts := PackedVector2Array()
	pts.resize(n)
	for k in n:
		pts[k] = Vector2(GRAPH.x * float(KEPT - n + k) / float(KEPT - 1), 2.0 + (GRAPH.y - 4.0) * (1.0 - clampf(v[k], 0.0, 1.0)))
	_graph.draw_polyline(pts, col, 2.5, true)


## One pedal: its per cent on top, the bar, and its letter inside the foot of the bar.
class Bar extends VBoxContainer:
	var _value := -1
	var _number: Label
	var _bar: Control
	var _letter: String
	var _col: Color

	func _init(letter: String, col: Color) -> void:
		_letter = letter
		_col = col
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_theme_constant_override("separation", 0)
		_number = Ui.label(self, "", Ui.SIZE_SMALL)
		_number.custom_minimum_size.x = 32
		_number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_bar = Control.new()
		_bar.custom_minimum_size = BAR
		_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_bar.draw.connect(_draw_bar)
		add_child(_bar)
		put(0.0)

	func put(v: float) -> void:
		var now := roundi(clampf(v, 0.0, 1.0) * 100.0)
		if now == _value:
			return
		_value = now
		_number.text = str(now)
		_bar.queue_redraw()

	func _draw_bar() -> void:
		var h := BAR.y * _value / 100.0
		_bar.draw_rect(Rect2(Vector2.ZERO, BAR), Color(1, 1, 1, 0.10))
		_bar.draw_rect(Rect2(0, BAR.y - h, BAR.x, h), _col)
		_bar.draw_string(Ui.head_font(), Vector2(0, BAR.y - 6), _letter, HORIZONTAL_ALIGNMENT_CENTER, BAR.x, Ui.SIZE_SMALL, Ui.INK if h > 14.0 else Ui.DIM)
