class_name DamagePanel
extends Control
## The car from above, shown only while it is damaged: the dented pieces, the bent wheels and the engine.

const SIZE := Vector2(104, 168)
## Depth at which a piece is fully red [m], for the front, the sides and the rear.
const WORST := [0.45, 0.20, 0.40]

var _dents := PackedFloat32Array()
var _wheels := PackedFloat32Array()
var _engine := 0.0
var damaged := false


func _init() -> void:
	custom_minimum_size = SIZE
	size = SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


## dents: SimVehicleAdapter.Dents(), wheels: BentWheels().
func show_damage(dents: PackedFloat32Array, wheels: PackedFloat32Array) -> void:
	_dents = dents
	_wheels = wheels
	damaged = false
	for d in dents:
		damaged = damaged or d > 0.01
	queue_redraw()


func show_engine(leaking: bool, coolant: float, power: float) -> void:
	var bad := maxf(1.0 - power, 0.35 + 0.5 * (1.0 - coolant) if leaking else 0.0)
	if absf(bad - _engine) > 0.03 or (bad == 0.0) != (_engine == 0.0):
		_engine = bad
		queue_redraw()


static func colour(bad: float) -> Color:
	if bad < 0.05:
		return Color(1, 1, 1, 0.20)
	return Ui.WARN.lerp(Ui.BAD, clampf(bad, 0.0, 1.0))


func _draw() -> void:
	if _dents.size() < 13:
		return
	draw_style_box(Ui.box(Color(Ui.HUD_BG, 0.6), 8, 10), Rect2(Vector2.ZERO, SIZE))
	var a := Vector2(28, 16)
	var b := Vector2(76, 152)
	for p in 3:
		var x := a.x + 16.0 * p
		var y := a.y + 14.0 + (b.y - a.y - 28.0) / 3.0 * p
		draw_rect(Rect2(x + 1, a.y, 14, 12), colour(_dents[p] / WORST[0]))
		draw_rect(Rect2(x + 1, b.y - 12, 14, 12), colour(_dents[6 + p] / WORST[2]))
		draw_rect(Rect2(a.x, y + 1, 9, 34), colour(_dents[3 + p] / WORST[1]))
		draw_rect(Rect2(b.x - 9, y + 1, 9, 34), colour(_dents[9 + p] / WORST[1]))
	draw_rect(Rect2(40, 76, 24, 34), colour(_dents[12] / 0.15))
	draw_rect(Rect2(40, 38, 24, 26), colour(_engine))
	for i in 4:
		var bad := _wheels[2 * i + 1] if _wheels.size() == 8 else 0.0
		var at := Vector2(18 if i % 2 == 0 else 86, 46 if i < 2 else 122)
		draw_set_transform(at, -_wheels[2 * i] * 3.0 if _wheels.size() == 8 else 0.0)
		draw_rect(Rect2(-5, -13, 10, 26), colour(bad))
	draw_set_transform(Vector2.ZERO)
