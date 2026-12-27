class_name MapPreview
extends Control
## The roads of a map, drawn from its road file; an optional course is drawn on top in the accent colour.

var _roads: Array[PackedVector2Array] = []
var _course: Array[PackedVector2Array] = []
var _zoom := false


## zoom: show the course and what is round it, not the whole map.
func _init(csv: String, course := "", zoom := false, small := false) -> void:
	_zoom = zoom
	clip_contents = true
	custom_minimum_size = Vector2(440, 300) if not small else Vector2(250, 150)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_roads = _load(csv)
	if course != "":
		_course = _load(course)


## One line per road_id (or one line for a file without that column); every fourth point is plenty at this size.
static func _load(path: String) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	var f := FileAccess.open(DataPath.at(path), FileAccess.READ)
	if f == null:
		return out
	var head := f.get_csv_line()
	var ix := head.find("x_m")
	var id := head.find("road_id")
	var last := "-"
	var n := 0
	var line := PackedVector2Array()
	while not f.eof_reached():
		var c := f.get_line().split(",")
		if c.size() <= ix + 1:
			continue
		var road := c[id] if id >= 0 else ""
		if road != last:
			if line.size() > 1:
				out.append(line)
			line = PackedVector2Array()
			last = road
			n = 0
		if n % 4 == 0:
			line.append(Vector2(float(c[ix]), -float(c[ix + 1])))
		n += 1
	if line.size() > 1:
		out.append(line)
	return out


func _draw() -> void:
	draw_style_box(Ui.box(Color(0.045, 0.055, 0.075), 6, 0), Rect2(Vector2.ZERO, size))
	if _roads.is_empty():
		return
	var frame := _course if _zoom and not _course.is_empty() else _roads
	var r := Rect2(frame[0][0], Vector2.ZERO)
	for l in frame:
		for p in l:
			r = r.expand(p)
	var s := minf((size.x - 32) / maxf(r.size.x, 1), (size.y - 32) / maxf(r.size.y, 1))
	var xf := Transform2D(0, Vector2(s, s), 0, size * 0.5 - r.get_center() * s)
	for l in _roads:
		draw_polyline(xf * l, Color(0.72, 0.77, 0.84, 0.75 if _course.is_empty() else 0.4), 3.0 if _roads.size() == 1 else 1.4, true)
	for l in _course:
		draw_polyline(xf * l, Ui.ACCENT, 3.0, true)
