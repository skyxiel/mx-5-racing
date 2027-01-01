class_name TyrePanel
extends PanelContainer
## Four tyres: temperature of the tread, pressure, and a colour for how well the temperature suits them. Three bars per tyre
## show the tread left on its left, middle and right part. Under them the temperature of the road beneath the car, and of the air.

const COLD := Color(0.35, 0.62, 1.0)

var _cells: Array = []
var _ground: Label


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", Ui.box(Color(Ui.HUD_BG, 0.6), 8, 10))
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 8)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	add_child(v)
	v.add_child(g)
	_ground = Label.new()
	_ground.add_theme_font_size_override("font_size", 17)
	_ground.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_ground)
	for i in 4:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 7)
		var bar := Tread.new()
		bar.custom_minimum_size = Vector2(21, 40)
		h.add_child(bar)
		var l := Label.new()
		l.add_theme_font_size_override("font_size", 17)
		l.custom_minimum_size.x = 64
		h.add_child(l)
		g.add_child(h)
		_cells.append([bar, l])


## rows: per wheel (FL FR RL RR) [tread °C, pressure psi, -1 too cold .. 0 right .. +1 too hot, tread left or -1,
## then that of its left, middle and right part].
func show_tyres(rows: Array) -> void:
	for i in 4:
		var r: Array = rows[i]
		_cells[i][0].show_tread(colour(float(r[2])), [r[4], r[5], r[6]])
		_cells[i][1].text = "%.0f °C\n%.1f psi" % [r[0], r[1]]
		if float(r[3]) >= 0.0:
			_cells[i][1].text += "\n%d %% left" % roundi(100.0 * float(r[3]))
			_cells[i][1].add_theme_color_override("font_color", Ui.BAD if float(r[3]) < 0.2 else Ui.TEXT)


func show_ground(road_c: float, air_c: float) -> void:
	_ground.text = "Road %.0f °C   Air %.0f °C" % [road_c, air_c]


class Tread extends Control:
	var _colour := Color.WHITE
	var _left := [1.0, 1.0, 1.0]

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func show_tread(c: Color, left: Array) -> void:
		var same := c.is_equal_approx(_colour)
		for k in 3:
			same = same and absf(float(left[k]) - float(_left[k])) < 0.01
		if same:
			return
		_colour = c
		_left = left
		queue_redraw()

	func _draw() -> void:
		var w := (size.x - 6.0) / 3.0
		for k in 3:
			var h := size.y * float(_left[k])
			draw_rect(Rect2(k * (w + 3.0), 0.0, w, size.y), Color(1, 1, 1, 0.12))
			draw_rect(Rect2(k * (w + 3.0), size.y - h, w, h), _colour)


static func colour(k: float) -> Color:
	return Ui.GOOD.lerp(COLD if k < 0.0 else Ui.BAD, clampf(absf(k), 0.0, 1.0))
