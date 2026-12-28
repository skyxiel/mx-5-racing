class_name TyrePanel
extends PanelContainer
## Four tyres: temperature of the tread, pressure, and a colour for how well the temperature suits them.

const COLD := Color(0.35, 0.62, 1.0)

var _cells: Array = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", Ui.box(Color(Ui.HUD_BG, 0.6), 8, 10))
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 8)
	add_child(g)
	for i in 4:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 7)
		var bar := ColorRect.new()
		bar.custom_minimum_size = Vector2(9, 40)
		h.add_child(bar)
		var l := Label.new()
		l.add_theme_font_size_override("font_size", 17)
		l.custom_minimum_size.x = 64
		h.add_child(l)
		g.add_child(h)
		_cells.append([bar, l])


## rows: per wheel (FL FR RL RR) [tread °C, pressure psi, -1 too cold .. 0 right .. +1 too hot, tread left or -1].
func show_tyres(rows: Array) -> void:
	for i in 4:
		var r: Array = rows[i]
		_cells[i][0].color = colour(float(r[2]))
		_cells[i][1].text = "%.0f °C\n%.1f psi" % [r[0], r[1]]
		if float(r[3]) >= 0.0:
			_cells[i][1].text += "\n%d %% left" % roundi(100.0 * float(r[3]))
			_cells[i][1].add_theme_color_override("font_color", Ui.BAD if float(r[3]) < 0.2 else Ui.TEXT)


static func colour(k: float) -> Color:
	return Ui.GOOD.lerp(COLD if k < 0.0 else Ui.BAD, clampf(absf(k), 0.0, 1.0))
