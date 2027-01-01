class_name SuspensionPanel
extends Control
## How far each wheel's suspension is pushed in, as the car is seen from above: the middle line is where it stands, the top is the bump
## stop. A mark stays where the last seconds' most was; the bar turns red on the stop.

const BAR := Vector2(22, 74)
const GAP := Vector2(58, 32)
const HOLD_S := 2.0

var _now := PackedFloat64Array([0, 0, 0, 0])
var _most := PackedFloat64Array([0, 0, 0, 0])
var _held := [0.0, 0.0, 0.0, 0.0]


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(2.0 * BAR.x + GAP.x + 36.0, 2.0 * BAR.y + GAP.y + 50.0)


func show_it(travel: PackedFloat64Array, delta: float) -> void:
	for i in 4:
		_held[i] -= delta
		if travel[i] > _most[i] or _held[i] <= 0.0:
			_most[i] = travel[i]
			_held[i] = HOLD_S
	_now = travel
	queue_redraw()


func _draw() -> void:
	draw_style_box(Ui.box(Color(Ui.HUD_BG, 0.66), 8, 8), Rect2(Vector2.ZERO, size))
	draw_string(UiStyle.font(), Vector2(0, 24), "Suspension", HORIZONTAL_ALIGNMENT_CENTER, size.x, 17, Ui.DIM)
	for i in 4:
		var at := Vector2(18.0 + (i % 2) * (BAR.x + GAP.x), 36.0 + (i / 2) * (BAR.y + GAP.y))
		draw_rect(Rect2(at, BAR), Color(1, 1, 1, 0.10))
		var y := func(t: float) -> float: return at.y + BAR.y * 0.5 * (1.0 - clampf(t, -1.0, 1.0))
		var mid: float = y.call(0.0)
		var to: float = y.call(_now[i])
		var c := Ui.BAD if _now[i] >= 1.0 else (Ui.WARN if _now[i] > 0.8 else (Ui.GOOD if _now[i] > -0.98 else Color(0.35, 0.62, 1.0)))
		draw_rect(Rect2(at.x, minf(mid, to), BAR.x, maxf(absf(to - mid), 2.0)), c)
		draw_rect(Rect2(at.x - 4.0, mid - 1.0, BAR.x + 8.0, 2.0), Color(1, 1, 1, 0.45))
		draw_rect(Rect2(at.x - 2.0, float(y.call(_most[i])) - 1.0, BAR.x + 4.0, 3.0), Ui.BAD if _most[i] >= 1.0 else Ui.TEXT)
		draw_string(UiStyle.font(), Vector2(at.x - 18.0, at.y + BAR.y + 18.0), "air" if _now[i] <= -0.98 else ("stop" if _most[i] >= 1.0 else ""), HORIZONTAL_ALIGNMENT_CENTER, BAR.x + 36.0, 14, Ui.TEXT)
