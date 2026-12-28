class_name RacePanel
extends PanelContainer
## The race order while driving: place, lap, and the cars around the player with their gaps.

const SHOWN := 9

var _head: Label
var _lap: Label
var _rows: Array = []


func _ready() -> void:
	add_theme_stylebox_override("panel", Ui.box(Color(Ui.HUD_BG, 0.66), 8, 12))
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT, Control.PRESET_MODE_MINSIZE, 18)
	grow_vertical = Control.GROW_DIRECTION_BOTH
	var v := Ui.vbox(self, 2)
	var top := Ui.hbox(v, 18)
	_head = Ui.label(top, "", 34, Ui.ACCENT)
	_lap = Ui.label(top, "", 20, Ui.DIM)
	_lap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for k in SHOWN:
		var row := Ui.hbox(v, 8)
		var cells: Array = []
		for w: float in [30.0, 170.0, 86.0]:
			var l := Ui.label(row, "", 17)
			l.custom_minimum_size.x = w
			cells.append(l)
		(cells[2] as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_rows.append(cells)


## left_s: time left in a race over time, -1 in a race over laps.
func show_rows(rows: Array, place: int, laps: int, racing: bool, left_s := -1.0) -> void:
	_head.text = "P%d / %d" % [place, rows.size()]
	var me: Dictionary = rows[place - 1]
	_lap.text = "Lap %d of %d" % [mini(int(me.laps) + 1, laps), laps] if racing else "%d laps" % laps
	if left_s >= 0.0:
		_lap.text = "Lap %d, last lap" % (int(me.laps) + 1) if left_s == 0.0 else "Lap %d   %d:%02d left" % [int(me.laps) + 1, floori(left_s / 60.0), int(left_s) % 60]
	var first := clampi(place - 5, 0, maxi(rows.size() - SHOWN, 0))
	for k in SHOWN:
		var i := first + k
		var cells: Array = _rows[k]
		if i >= rows.size():
			for c: Label in cells:
				c.text = ""
			continue
		var r: Dictionary = rows[i]
		cells[0].text = str(i + 1)
		cells[1].text = String(r.name) + ("  +%d s" % int(r.penalty) if float(r.get("penalty", 0.0)) > 0.0 else "")
		cells[2].text = "" if not racing else ("in pits" if bool(r.get("pits", false)) else gap_text(r, i))
		for c: Label in cells:
			c.add_theme_color_override("font_color", Ui.ACCENT if r.player else Ui.TEXT)


static func gap_text(r: Dictionary, i: int) -> String:
	if i == 0:
		return "leader" if float(r.finish) < 0.0 else Ui.time(float(r.finish))
	if int(r.laps_down) > 0:
		return "+%d lap%s" % [int(r.laps_down), "" if int(r.laps_down) == 1 else "s"]
	return "+%.1f" % float(r.gap)
