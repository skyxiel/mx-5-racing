class_name Hud
extends Control
## Speed, height, throttle, and where the next gate is. Text changes ten times a second, the marks every frame.

const INK := Color(1, 1, 1)
const SHADE := Color(0, 0, 0, 0.55)

var main: Main
var _speed := _label(44)
var _side := _label(20)
var _feel := _label(20)
var _note := _label(30)
var _due := 0.0


func _label(size_px: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	return l


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	for l: Label in [_speed, _side, _feel, _note]:
		add_child(l)
	_speed.position = Vector2(30, 560)
	_side.position = Vector2(32, 620)
	_feel.position = Vector2(32, 20)


func _process(delta: float) -> void:
	queue_redraw()
	_due -= delta
	if _due > 0.0:
		return
	_due = 0.1
	var f := main.flight
	_speed.text = main.speed_text(f.velocity.length())
	_side.text = "Height %.1f m    Climb %+.1f m/s" % [maxf(f.position.y - Flight.RADIUS, 0.0), f.velocity.y]
	_speed.position.y = size.y - 130
	_side.position.y = size.y - 66
	_feel.text = "%s    Gravity %.2f x    %s    Camera %d°\nGate %d of %d    Lap %s    Best %s\n%d FPS" % [main.feel_name(), f.feel.gravity,
		"Self-levelling" if f.self_level else "Full FPV", roundi(main.tilt), main.gate + 1, World.GATES.size(),
		clock(main.lap) if main.lap >= 0.0 else "-", clock(main.best) if main.best > 0.0 else "-", roundi(Engine.get_frames_per_second())]
	_note.text = "Crashed" if f.crashed else ("Too far out, turn back" if Vector2(f.position.x, f.position.z).length() > 450.0 else "")
	_note.position = Vector2((size.x - _note.size.x) / 2, size.y * 0.3)


static func clock(t: float) -> String:
	return "%d:%05.2f" % [int(t / 60.0), fmod(t, 60.0)]


func _draw() -> void:
	var mid := size / 2
	for d: Vector2 in [Vector2(14, 0), Vector2(-14, 0), Vector2(0, 14)]:
		draw_line(mid + d * 0.4, mid + d, SHADE, 5)
		draw_line(mid + d * 0.4, mid + d, INK, 2)
	# Throttle, with a mark where a level drone holds its height.
	var bar := Rect2(size.x - 46, size.y - 230, 16, 200)
	var most := Flight.G * float(main.flight.feel.power)
	var fill := clampf(main.flight.thrust / most, 0.0, 1.0)
	var hold := clampf(main.flight.weight() / most, 0.0, 1.0)
	draw_rect(bar, SHADE)
	draw_rect(Rect2(bar.position.x, bar.end.y - 200 * fill, 16, 200 * fill), Color(1.0, 0.45, 0.0))
	draw_line(Vector2(bar.position.x - 6, bar.end.y - 200 * hold), Vector2(bar.end.x + 6, bar.end.y - 200 * hold), INK, 2)
	_point_to_gate(mid)


func _point_to_gate(mid: Vector2) -> void:
	var cam := main.cam
	var at: Vector3 = World.GATES[main.gate][0]
	var p := cam.global_transform.affine_inverse() * at
	var room := size / 2 - Vector2(70, 70)
	var text := "%d m" % roundi(p.length())
	var col := Color(1.0, 0.6, 0.15)
	if p.z < -0.5:
		var q := cam.unproject_position(at)
		if absf(q.x - mid.x) < room.x and absf(q.y - mid.y) < room.y:
			if p.length() > 8.0:
				draw_string_outline(get_theme_default_font(), q + Vector2(-20, -24), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 5, Color.BLACK)
				draw_string(get_theme_default_font(), q + Vector2(-20, -24), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, col)
			return
	var d := Vector2(p.x, -p.y)              # off the picture: an arrow at the edge, pointing the way to turn
	d = d.normalized() if d.length() > 0.01 else Vector2.DOWN
	var tip := mid + d * minf(room.x / maxf(absf(d.x), 0.001), room.y / maxf(absf(d.y), 0.001))
	var n := d.orthogonal()
	draw_colored_polygon(PackedVector2Array([tip + d * 22, tip + n * 15, tip - n * 15]), col)
	draw_string_outline(get_theme_default_font(), tip - d * 34 + Vector2(-20, 6), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 5, Color.BLACK)
	draw_string(get_theme_default_font(), tip - d * 34 + Vector2(-20, 6), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, col)
