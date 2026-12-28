class_name Minimap
extends PanelContainer
## Top-down map of the road data with the car as an arrow (and the ghost as a dot).
## The roads are drawn once into a child canvas item (cached by Godot); each frame
## only that item's transform moves, so the map costs almost nothing per frame.
## Lines are in Godot ground coordinates (x, z) in metres.

const SIZE := Vector2(320, 320)
const CAR_COLOR := Color(1.0, 0.85, 0.2)

var metres_across := 1100.0      ## visible width [m]
var rotate_with_car := true
var _map: Node2D
var _lines: Array = []            ## [PackedVector2Array, width_m, Color]
var _car_pos := Vector2.ZERO
var _car_heading := 0.0           ## Godot yaw (rotation.y)
var _ghost := Vector2.INF
var _rivals := PackedVector2Array()
var _clip: Control
var _overlay: Control


func _ready() -> void:
	add_theme_stylebox_override("panel", Ui.box(Color(0.05, 0.06, 0.08, 0.72), 10, 0, Color(1, 1, 1, 0.15)))
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clip = Control.new()
	_clip.custom_minimum_size = SIZE
	_clip.clip_contents = true
	_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_clip)
	_map = Node2D.new()
	_map.draw.connect(_draw_map)
	_clip.add_child(_map)
	_overlay = Control.new()
	_overlay.custom_minimum_size = SIZE
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_draw_overlay)
	_clip.add_child(_overlay)


## lines: Array of [PackedVector2Array (Godot x, z), width_m, Color].
func set_lines(lines: Array, across_m: float) -> void:
	_lines = lines
	metres_across = across_m
	if _map != null:
		_map.queue_redraw()


func _draw_map() -> void:
	for l: Array in _lines:
		var pts: PackedVector2Array = l[0]
		if pts.size() >= 2:
			_map.draw_polyline(pts, l[2], l[1], false)


## pos: Godot position; yaw: Godot rotation.y of the car.
func set_car(pos: Vector3, yaw: float, ghost := Vector3.INF) -> void:
	_car_pos = Vector2(pos.x, pos.z)
	_car_heading = yaw
	_ghost = Vector2(ghost.x, ghost.z) if ghost != Vector3.INF else Vector2.INF
	var s := SIZE.x / metres_across
	var rot := _car_heading if rotate_with_car else 0.0
	# screen = centre + R(rot) * s * (world - car); car forward (-z) points up when rotating.
	var xf := Transform2D(rot, Vector2(s, s), 0.0, SIZE * 0.5)
	_map.transform = xf * Transform2D(0.0, -_car_pos)
	_overlay.queue_redraw()


## The other cars of a race, as dots.
func set_rivals(at: PackedVector2Array) -> void:
	_rivals = at


func _draw_overlay() -> void:
	var c := SIZE * 0.5
	var s := SIZE.x / metres_across
	var rot := _car_heading if rotate_with_car else 0.0
	if _ghost != Vector2.INF:
		var g := c + (_ghost - _car_pos).rotated(rot) * s
		_overlay.draw_circle(g, 4.0, Color(0.7, 0.45, 1.0, 0.9))
	for r in _rivals:
		_overlay.draw_circle(c + (r - _car_pos).rotated(rot) * s, 4.5, Color(0.30, 0.78, 0.95))
	var heading := 0.0 if rotate_with_car else -_car_heading
	var fwd := Vector2(0, -1).rotated(heading)
	var right := Vector2(fwd.y * -1, fwd.x)
	var pts := PackedVector2Array([c + fwd * 9.0, c - fwd * 6.0 + right * 6.0, c - fwd * 3.0, c - fwd * 6.0 - right * 6.0])
	_overlay.draw_colored_polygon(pts, CAR_COLOR)
