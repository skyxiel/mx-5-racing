class_name CoachPanel
extends VBoxContainer
## Left of the screen, under the lap times: the next corner with its gear and speed, and after a corner one tip about it.

const WIDTH := 400.0
const TIP_S := 7.0

var _arrow := PaceNote.Arrow.new()
var _name: Label
var _how: Label
var _brake: Label
var _next: PanelContainer
var _tip: PanelContainer
var _tip_head: Label
var _tip_text: Label
var _left := 0.0


func _init() -> void:
	name = "CoachPanel"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 8)
	custom_minimum_size.x = WIDTH
	position = Vector2(20, 300)
	_next = _box()
	var row := Ui.hbox(_next, 14)
	_arrow.custom_minimum_size = Vector2(64, 64)
	row.add_child(_arrow)
	var v := Ui.vbox(row, 0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name = Ui.label(v, "", 22)
	_name.clip_text = true
	_how = Ui.label(v, "", 18, Ui.DIM)
	_brake = Ui.label(row, "", 26)
	_brake.custom_minimum_size.x = 96
	_brake.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_brake.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_tip = _box()
	var t := Ui.vbox(_tip, 2)
	_tip_head = Ui.label(t, "", 20)
	_tip_text = Ui.para(t, "", 18, Ui.TEXT)
	_tip_text.custom_minimum_size.x = WIDTH - 30.0
	_tip.visible = false


func _box() -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", Ui.box(Color(Ui.HUD_BG, 0.72), 8, 12))
	add_child(p)
	return p


func place_under(above: Control) -> void:
	position.y = above.position.y + above.size.y + 10.0 if above.visible else 20.0


## c: a row of CoachSession.corners, {} = none left. to_brakes and to_slowest in metres.
func show_next(c: Dictionary, to_brakes: float, to_slowest: float, how: String) -> void:
	_next.visible = not c.is_empty()
	if c.is_empty():
		return
	if _name.text != c.name:
		_name.text = c.name
		_arrow.turn = deg_to_rad(80.0) * (-1.0 if int(c.side) > 0 else 1.0)
		_arrow.col = Ui.TEXT
		_arrow.queue_redraw()
	if _how.text != how:
		_how.text = how
	var text := "%d m" % (roundi(to_brakes / 10.0) * 10) if to_brakes > 5.0 else ("Slow" if to_slowest > 8.0 else "Go")
	if _brake.text != text:
		_brake.text = text
		Hud._tint(_brake, Ui.TEXT if to_brakes > 5.0 else (Ui.BAD if to_slowest > 8.0 else Ui.GOOD))


func show_tip(corner: String, text: String, lost: float, record: bool) -> void:
	var good := lost < CoachSession.WORTH_S
	_tip_head.text = corner + (": your best yet" if record else "") + ("" if good else "   %.2f s to find" % lost)
	Hud._tint(_tip_head, Ui.BEST if record else (Ui.GOOD if good else Ui.WARN))
	_tip_text.text = text
	_tip.visible = true
	_tip.modulate.a = 1.0
	_left = TIP_S


func _process(delta: float) -> void:
	if _left <= 0.0:
		return
	_left -= delta
	_tip.modulate.a = clampf(_left, 0.0, 1.0)
	_tip.visible = _left > 0.0
