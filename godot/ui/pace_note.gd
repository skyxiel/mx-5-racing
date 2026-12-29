class_name PaceNote
extends PanelContainer
## Rally pace note at the top of the screen: an arrow with the shape of the next corner, its grade
## (1 very tight ... 6 nearly straight) and the distance to it. "then" names a corner that follows at once.

const LEAD_S := 4.0            ## [s] at the current speed a note is shown before its corner
const LEAD_MIN_M := 45.0

var _arrow := Arrow.new()
var _main: Label
var _sub: Label


func _init() -> void:
	name = "PaceNote"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", Ui.box(Color(Ui.HUD_BG, 0.78), 10, 14))
	custom_minimum_size = Vector2(430, 104)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	add_child(row)
	row.add_child(_arrow)
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 0)
	row.add_child(col)
	_main = Ui.label(col, "", 34)
	_sub = Ui.label(col, "", 20, Ui.DIM)
	visible = false


static func text(n: Dictionary) -> String:
	var side := String(n.dir)
	var out := "Hairpin " + side if int(n.grade) == 0 else "%s %d" % [side.capitalize(), int(n.grade)]
	return out + (", long" if bool(n.long) else "")


## `after`: the corner straight after this one, or {}.
func show_note(n: Dictionary, distance: float, after: Dictionary) -> void:
	visible = true
	_main.text = text(n)
	var where := "now" if distance < 5.0 else "%d m" % (roundi(distance / 10.0) * 10)
	_sub.text = where + ("" if after.is_empty() else "   then " + text(after).to_lower())
	var turn := deg_to_rad(minf(float(n.turn_deg), 170.0)) * (1.0 if n.dir == "right" else -1.0)
	var col := Ui.BAD if int(n.grade) <= 1 else (Ui.WARN if int(n.grade) <= 3 else Ui.GOOD)
	if not is_equal_approx(turn, _arrow.turn) or col != _arrow.col:
		_arrow.turn = turn
		_arrow.col = col
		_arrow.queue_redraw()


## Shows the corner the car is in or coming up to, out of a stage's list, and nothing while it is still far away.
func follow(notes: Array, s: float, speed: float, on := true) -> void:
	var k := 0
	while k < notes.size() and float(notes[k].end_s_m) < s:
		k += 1
	if not on or k >= notes.size() or float(notes[k].s_m) - s >= maxf(speed * LEAD_S, LEAD_MIN_M):
		visible = false
		return
	var after: Dictionary = notes[k + 1] if k + 1 < notes.size() else {}
	if not after.is_empty() and float(after.s_m) - float(notes[k].end_s_m) > 40.0:
		after = {}
	show_note(notes[k], maxf(float(notes[k].s_m) - s, 0.0), after)


## Straight on, then bent by `turn` [rad, + = right].
class Arrow extends Control:
	var turn := 0.0
	var col := Color.WHITE

	func _init() -> void:
		custom_minimum_size = Vector2(76, 76)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var p := PackedVector2Array([Vector2.ZERO, Vector2(0, -22)])
		var a := 0.0
		for k in 12:
			a += turn / 12.0
			p.append(p[-1] + Vector2(sin(a), -cos(a)) * 3.6)
		p.append(p[-1] + Vector2(sin(a), -cos(a)) * 8.0)
		var tip := p[-1] + Vector2(sin(a), -cos(a)) * 14.0
		var side := Vector2(cos(a), sin(a)) * 11.0
		var head := PackedVector2Array([tip, p[-1] + side, p[-1] - side])
		var r := Rect2(p[0], Vector2.ZERO)
		for q in p + head:
			r = r.expand(q)
		draw_set_transform(size * 0.5 - r.get_center())
		draw_polyline(p, col, 8.0, true)
		draw_colored_polygon(head, col)
