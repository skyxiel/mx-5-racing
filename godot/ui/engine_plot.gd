class_name EnginePlot
extends Control
## Torque (N m) and power (bhp) over engine speed for two cars. First car grey, second car in the accent colour;
## solid = torque, thin = power. Both share one scale, printed on the left.

var _a: Dictionary = {}
var _b: Dictionary = {}


func _init() -> void:
	custom_minimum_size = Vector2(590, 340)


func show_curves(a: Dictionary, b: Dictionary) -> void:
	_a = a
	_b = b
	queue_redraw()


func _draw() -> void:
	draw_style_box(Ui.box(Color(0.045, 0.055, 0.075), 6, 0), Rect2(Vector2.ZERO, size))
	if _a.is_empty() or _b.is_empty():
		return
	var font := get_theme_default_font()
	var box := Rect2(52, 44, size.x - 72, size.y - 84)
	var top := 0.0
	var right := 0.0
	for c: Dictionary in [_a, _b]:
		for k: String in ["torque", "power"]:
			for v: float in c[k]:
				top = maxf(top, v)
		right = maxf(right, (c.rpm as PackedFloat64Array)[-1])
	top = ceilf(top / 50.0) * 50.0
	for i in range(0, int(top) + 1, 50):
		var y := box.end.y - box.size.y * i / top
		draw_line(Vector2(box.position.x, y), Vector2(box.end.x, y), Color(1, 1, 1, 0.08))
		draw_string(font, Vector2(8, y + 5), str(i), HORIZONTAL_ALIGNMENT_RIGHT, 36, 14, Ui.DIM)
	for r in range(1000, int(right) + 1, 1000):
		var x := box.position.x + box.size.x * (r - 1000) / (right - 1000)
		draw_string(font, Vector2(x - 20, box.end.y + 20), str(r), HORIZONTAL_ALIGNMENT_CENTER, 40, 14, Ui.DIM)
	draw_string(font, Vector2(box.position.x, size.y - 6), "engine speed, rpm", HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 14, Ui.DIM)
	for c: Array in [[_a, Color(0.75, 0.79, 0.85)], [_b, Ui.ACCENT]]:
		for k: Array in [["torque", 3.5], ["power", 1.5]]:
			var pts := PackedVector2Array()
			for i in (c[0].rpm as PackedFloat64Array).size():
				pts.append(Vector2(box.position.x + box.size.x * (c[0].rpm[i] - 1000.0) / (right - 1000.0), box.end.y - box.size.y * c[0][k[0]][i] / top))
			draw_polyline(pts, c[1], k[1], true)
	var x0 := 52.0
	for l: Array in [["first car", Color(0.75, 0.79, 0.85), 3.5], ["second car", Ui.ACCENT, 3.5], ["thick: torque, N m   thin: power, bhp", Ui.DIM, 0.0]]:
		if l[2] > 0.0:
			draw_line(Vector2(x0, 22), Vector2(x0 + 24, 22), l[1], l[2])
			x0 += 32
		draw_string(font, Vector2(x0, 27), l[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Ui.DIM)
		x0 += font.get_string_size(l[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 24
