class_name BattlePanel
extends VBoxContainer
## Top of the screen in a touge battle: which run it is, the gap to the rival, the way to go, and the next corner.

var pace := PaceNote.new()
var _head: Label
var _gap: Label
var _go: Label


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 8)
	var box := PanelContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_stylebox_override("panel", Ui.box(Color(Ui.HUD_BG, 0.72), 8, 12))
	add_child(box)
	var row := Ui.hbox(box, 26)
	_head = _cell(row, 190, 18, HORIZONTAL_ALIGNMENT_LEFT, Ui.DIM)
	_gap = _cell(row, 170, 38, HORIZONTAL_ALIGNMENT_CENTER, Ui.TEXT)
	_go = _cell(row, 190, 18, HORIZONTAL_ALIGNMENT_RIGHT, Ui.DIM)
	pace.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	add_child(pace)


static func _cell(row: Node, wide: float, size_: int, align: HorizontalAlignment, col: Color) -> Label:
	var l := Ui.label(row, "", size_, col)
	l.custom_minimum_size.x = wide
	l.horizontal_alignment = align
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return l


## gap: + = the player is ahead [s].
func show_run(run: int, lead: bool, gap: float, to_go: float, done: Array, penalty: float, over: bool) -> void:
	_head.text = "Run %d of 2\n%s" % [run + 1, "You started in front" if lead else "You started behind"]
	_gap.text = "%s%.2f" % ["+" if gap >= 0.0 else "-", absf(gap)] if over else "%s%.1f" % ["+" if gap >= 0.0 else "-", absf(gap)]
	_gap.add_theme_color_override("font_color", Ui.GOOD if gap >= 0.0 else Ui.WARN)
	var text := "%.1f km to go" % (to_go / 1000.0)
	if run > 0:
		text += "\nRun 1: " + Touge.signed(float(done[0]))
	if penalty > 0.0:
		text += "\nPenalty: %d s" % int(penalty)
	_go.text = text
