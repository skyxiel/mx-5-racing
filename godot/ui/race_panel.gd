class_name RacePanel
extends PanelContainer
## The race order while driving: place, lap, and the cars around the player with their gaps.

const SHOWN := 9
const WIDTHS := [34.0, 196.0, 30.0, 92.0]     ## place, name, skill, gap

var _head: Label
var _lap: Label
var _rows: Array = []                   ## [place, name, skill, gap, the strip behind them]
var _plain := Ui.box(Color(1, 1, 1, 0.05), 3, 4)
var _mine := Ui.box(Ui.ACCENT, 3, 4)    ## the player's line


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
	Ui.gap(v, 2)
	for k in SHOWN:
		var strip := PanelContainer.new()
		strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		strip.add_theme_stylebox_override("panel", _plain)
		v.add_child(strip)
		var row := Ui.hbox(strip, 8)
		var cells: Array = []
		for w: float in WIDTHS:
			var l := Ui.label(row, "", 17)
			l.custom_minimum_size.x = w
			cells.append(l)
		cells[0].horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cells[1].clip_text = true
		cells[2].horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		(cells[2] as Label).add_theme_color_override("font_color", Ui.DIM)
		cells[3].horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		cells.append(strip)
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
		var strip: PanelContainer = cells[4]
		strip.visible = i < rows.size()
		if not strip.visible:
			continue
		var r: Dictionary = rows[i]
		cells[0].text = str(i + 1)
		cells[1].text = String(r.name) + ("  +%d s" % int(r.penalty) if float(r.get("penalty", 0.0)) > 0.0 else "")
		cells[2].text = skill_text(r)
		cells[3].text = "" if not racing else ("in pits" if bool(r.get("pits", false)) else gap_text(r, i))
		var box := _mine if r.player else _plain
		if strip.get_theme_stylebox(&"panel") != box:   # setting it lays the line out again
			strip.add_theme_stylebox_override("panel", box)
			for k2 in 4:
				(cells[k2] as Label).add_theme_color_override("font_color", Ui.INK if r.player else (Ui.DIM if k2 == 2 else Ui.TEXT))


## How good the driver is (AiChoice); empty while the player's is not known yet.
static func skill_text(r: Dictionary) -> String:
	return str(roundi(float(r.skill))) if float(r.get("skill", -1.0)) >= 0.0 else ""


static func gap_text(r: Dictionary, i: int) -> String:
	if i == 0:
		return "leader" if float(r.finish) < 0.0 else Ui.time(float(r.finish))
	if int(r.laps_down) > 0:
		return "+%d lap%s" % [int(r.laps_down), "" if int(r.laps_down) == 1 else "s"]
	return "+%.1f" % float(r.gap)
