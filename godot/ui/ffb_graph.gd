class_name FfbGraph
extends PanelContainer
## Live force-feedback graph: the last 4 s of the command sent to the wheel
## (fraction of the wheel's maximum, + = push right), the hard cap as dashed
## lines, and a CLIPPING warning when the cap cut the command recently.
## Display only; data comes from ForceFeedback (godot/scripts/ffb/).

const SIZE := Vector2(300, 90)
## Warn when the cap cut the command in more than this share of the last 0.5 s.
const CLIP_WARN_FRACTION := 0.02

var _plot: Control
var _title: Label
var _clip: Label
var _samples := PackedFloat32Array()
var _requested := PackedFloat32Array()
var _cap := 1.0


func _ready() -> void:
	var box := VBoxContainer.new()
	add_child(box)
	var row := HBoxContainer.new()
	box.add_child(row)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 13)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_title)
	_clip = Label.new()
	_clip.text = "CLIPPING"
	_clip.add_theme_font_size_override("font_size", 13)
	_clip.add_theme_color_override("font_color", Color(1, 0.25, 0.2))
	_clip.visible = false
	row.add_child(_clip)
	_plot = Control.new()
	_plot.custom_minimum_size = SIZE
	_plot.draw.connect(_draw_plot)
	box.add_child(_plot)


## samples / requested: oldest first, device fractions. cap: hard cap (0..1).
func show_data(samples: PackedFloat32Array, requested: PackedFloat32Array, cap: float,
		clip_fraction: float, status: String) -> void:
	_samples = samples
	_requested = requested
	_cap = maxf(cap, 0.05)
	_title.text = status
	_clip.visible = clip_fraction > CLIP_WARN_FRACTION
	_plot.queue_redraw()


func _draw_plot() -> void:
	var w := _plot.size.x
	var h := _plot.size.y
	var mid := h * 0.5
	var scale := mid / 1.0   # full height = 100 % of the device
	_plot.draw_rect(Rect2(Vector2.ZERO, _plot.size), Color(0, 0, 0, 0.35))
	_plot.draw_line(Vector2(0, mid), Vector2(w, mid), Color(1, 1, 1, 0.25))
	for sgn: float in [-1.0, 1.0]:
		var y := mid - sgn * _cap * scale
		_plot.draw_dashed_line(Vector2(0, y), Vector2(w, y), Color(1, 0.4, 0.3, 0.8), 1.0, 4.0)
	var n := _samples.size()
	if n < 2:
		return
	var step := maxi(1, n / int(w))
	var req := PackedVector2Array()
	var pts := PackedVector2Array()
	for i in range(0, n, step):
		var x := w * float(i) / float(n - 1)
		pts.append(Vector2(x, mid - clampf(_samples[i], -1.0, 1.0) * scale))
		if i < _requested.size():
			req.append(Vector2(x, mid - clampf(_requested[i], -1.0, 1.0) * scale))
	if req.size() >= 2:
		_plot.draw_polyline(req, Color(1, 1, 1, 0.25), 1.0)
	_plot.draw_polyline(pts, Color(0.3, 0.9, 1.0), 1.5)
