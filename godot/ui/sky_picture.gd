class_name SkyPicture
extends Control
## A small flat picture of the weather and time of day: sky, hills, sun or moon, clouds and rain.
## Drawn from shapes, no image files, and only again when the choice changes.

const SKIES := {"day": [Color("3f7fb5"), Color("a9cfe0")], "sunset": [Color("3b3a63"), Color("f0915a")], "night": [Color("0b1024"), Color("26345c")], "sunrise": [Color("5a7fa8"), Color("f3c79a")]}
const DISC := {"day": [0.74, 0.27, Color("fff3c9")], "sunset": [0.70, 0.62, Color("ffd38a")], "night": [0.74, 0.26, Color("dfe6f5")], "sunrise": [0.26, 0.60, Color("ffe7b0")]}

var weather := "dry"
var time := "day"


func _init(weather_id: String, time_id: String) -> void:
	weather = weather_id
	time = time_id
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true


func _draw() -> void:
	var w := size.x
	var h := size.y
	var wet := {"dry": 0.0, "damp": 0.45, "rain": 1.0, "showers": 0.6, "drying": 0.5, "surprise": 0.7}.get(weather, 0.0) as float
	var dark := {"night": 0.35, "sunset": 0.8, "sunrise": 0.9}.get(time, 1.0) as float
	var grey := Color(0.42, 0.47, 0.53) * dark
	grey.a = 1.0
	var sky: Array = SKIES.get(time, SKIES.day)
	var top := (sky[0] as Color).lerp(grey.darkened(0.25), wet * 0.8)
	var low := (sky[1] as Color).lerp(grey.lightened(0.15), wet * 0.8)
	draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(w, 0), Vector2(w, h), Vector2(0, h)]), PackedColorArray([top, top, low, low]))
	if time == "night" and wet < 0.7:
		var rng := RandomNumberGenerator.new()
		rng.seed = 4
		for k in 40:
			draw_circle(Vector2(rng.randf() * w, rng.randf() * h * 0.55), rng.randf_range(0.7, 1.6), Color(1, 1, 1, 0.7))
	if wet < 1.0:
		var d: Array = DISC.get(time, DISC.day)
		var at := Vector2(w * float(d[0]), h * float(d[1]))
		draw_circle(at, h * 0.17, Color(d[2], 0.18), true, -1.0, true)
		draw_circle(at, h * 0.105, d[2], true, -1.0, true)
	_hill(0.70, 0.055, 1.3, low.lerp(Color(0.16, 0.27, 0.27) * dark, 0.55))
	_hill(0.79, 0.045, 3.4, low.lerp(Color(0.13, 0.25, 0.18) * dark, 0.82))
	var cloud := Color(0.93, 0.95, 0.97).lerp(Color(0.55, 0.59, 0.65), wet) * (dark if time != "sunset" else 0.92)
	cloud.a = 1.0
	if weather != "dry":
		_cloud(Vector2(w * 0.32, h * 0.30), h * 0.15, cloud)
		_cloud(Vector2(w * 0.66, h * 0.36), h * 0.18, cloud.darkened(0.08))
		if weather == "rain":
			_cloud(Vector2(w * 0.94, h * 0.26), h * 0.16, cloud)
			_cloud(Vector2(w * 0.05, h * 0.36), h * 0.15, cloud.darkened(0.05))
	else:
		_cloud(Vector2(w * 0.27, h * 0.33), h * 0.09, cloud)
	if weather in ["rain", "showers", "surprise"]:
		var rng := RandomNumberGenerator.new()
		rng.seed = 9
		for k in (70 if weather == "rain" else 26):
			var p := Vector2(rng.randf_range(0.0, w) if weather == "rain" else rng.randf_range(w * 0.52, w * 0.82), rng.randf_range(h * 0.48, h * 0.86))
			draw_line(p, p + Vector2(-0.18, 1.0) * h * 0.07, Color(0.85, 0.92, 1.0, 0.55), 1.6, true)
	if weather == "surprise":
		var px := roundi(h * 0.42)
		var at := Vector2(w * 0.30, h * 0.52)
		draw_string_outline(Ui.head_font(), at, "?", HORIZONTAL_ALIGNMENT_LEFT, -1, px, roundi(h * 0.05), Color(Ui.BG_SOLID, 0.55))
		draw_string(Ui.head_font(), at, "?", HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color.WHITE)
	# The road, shiny when wet.
	var tar := Color(0.17, 0.18, 0.20).lerp(low, wet * 0.35) * (0.55 + 0.45 * dark)
	tar.a = 1.0
	draw_colored_polygon(PackedVector2Array([Vector2(w * 0.47, h * 0.80), Vector2(w * 0.53, h * 0.80), Vector2(w * 0.80, h), Vector2(w * 0.20, h)]), tar)
	for k in 3:
		var a := 0.83 + 0.055 * k + 0.012 * k * k
		draw_line(Vector2(w * 0.5, h * a), Vector2(w * 0.5, h * (a + 0.022 + 0.008 * k)), Color(1, 1, 1, 0.75), 2.0 + k)


func _hill(y: float, lift: float, phase: float, c: Color) -> void:
	c.a = 1.0
	var pts := PackedVector2Array([Vector2(size.x, size.y), Vector2(0, size.y)])
	for k in 25:
		var x := k / 24.0
		pts.append(Vector2(x * size.x, size.y * (y - lift * (sin(x * 5.2 + phase) + 0.5 * sin(x * 11.0 + phase * 2.0)))))
	draw_colored_polygon(pts, c)


func _cloud(at: Vector2, r: float, c: Color) -> void:
	for b: Array in [[-1.25, 0.12, 0.62], [-0.45, -0.28, 0.92], [0.5, -0.12, 0.80], [1.25, 0.16, 0.56]]:
		draw_circle(at + Vector2(b[0], b[1]) * r, r * float(b[2]), c, true, -1.0, true)
	draw_rect(Rect2(at + Vector2(-1.25, 0.1) * r, Vector2(2.5, 0.62) * r), c)
