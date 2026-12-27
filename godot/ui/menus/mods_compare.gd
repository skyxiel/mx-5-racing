class_name ModsCompare
extends HBoxContainer
## Compare tab of the Mods screen: two cars side by side, calculated figures, test drives and the engine curves.

var _now: Dictionary
var _cars: Array = []             ## [{name, selection}]
var _pick := [0, 1]
var _table: VBoxContainer
var _plot: EnginePlot
var _drive_btn: Button
var _drive_note: Label
var _runs := ["", ""]             ## setup ids of the test drives being shown
var _driving := false


func _init(current: Dictionary) -> void:
	_now = current


func _ready() -> void:
	add_theme_constant_override("separation", 18)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cars = [{"name": "Standard car", "selection": Game.garage.DefaultSelection(String(_now.base), String(_now.mode))}, {"name": "The car you are editing", "selection": _now}]
	for b: Dictionary in Game.garage.Builds():
		if bool(b.ok):
			_cars.append({"name": b.name, "selection": b.selection})
	var left := Ui.vbox(self, 12)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row := Ui.hbox(left, 12)
	for side in 2:
		var o := OptionButton.new()
		o.custom_minimum_size = Vector2(380, 44)
		for c: Dictionary in _cars:
			o.add_item(String(c.name))
		o.select(_pick[side])
		o.item_selected.connect(func(i: int) -> void:
			_pick[side] = i
			_reset())
		row.add_child(o)
		if side == 0:
			Ui.label(row, "against", 18, Ui.DIM).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_table = ModsScreen._column(left, 850, true)
	var rp := Ui.panel(self, Ui.PANEL_LIGHT)
	rp.custom_minimum_size.x = 640
	var right := Ui.vbox(rp, 12)
	Ui.label(right, "Engine at full throttle", 20, Ui.ACCENT)
	_plot = EnginePlot.new()
	right.add_child(_plot)
	Ui.label(right, "Test drives", 20, Ui.ACCENT)
	_drive_note = Ui.para(right, "", 17)
	_drive_btn = Ui.button(right, "", _toggle_drive, 260)
	_drive_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_reset()


func _exit_tree() -> void:
	if _driving:
		Game.garage.CancelTestDrives()


func _reset() -> void:
	if _driving:
		Game.garage.CancelTestDrives()
	_driving = false
	for i in 2:
		_runs[i] = String(Game.garage.SetupId(_cars[_pick[i]].selection))
	_plot.show_curves(Game.garage.EngineCurve(_cars[_pick[0]].selection), Game.garage.EngineCurve(_cars[_pick[1]].selection))
	_fill()


func _toggle_drive() -> void:
	if _driving:
		Game.garage.CancelTestDrives()
		_driving = false
	else:
		_driving = true
		for i in 2:
			_runs[i] = Game.garage.StartTestDrive(_cars[_pick[i]].selection)
	_fill()


func _process(_d: float) -> void:
	if not _driving:
		return
	var p := 0.0
	var open := 0
	var stage := ""
	for id: String in _runs:
		var s: Dictionary = Game.garage.TestDriveStatus(id)
		if s.state == "running":
			open += 1
			p += float(s.progress)
			stage = String(s.stage)
		else:
			p += 1.0
	_drive_note.text = "Driving: %s, %d %%" % [stage.to_lower(), roundi(p * 50.0)]
	if open == 0:
		_driving = false
		_fill()


func _fill() -> void:
	ModsScreen._clear(_table)
	var a: Array = Game.garage.Figures(_cars[_pick[0]].selection)
	var b: Array = Game.garage.Figures(_cars[_pick[1]].selection)
	var done := 0
	var driven: Array = [[], []]
	for i in 2:
		var s: Dictionary = Game.garage.TestDriveStatus(_runs[i])
		if s.get("state", "") == "done":
			done += 1
			driven[i] = s.figures
	if done == 2:
		a = driven[0] + a
		b = driven[1] + b
	if a.is_empty() or b.is_empty():
		Ui.para(_table, "One of these cars is not ready to drive. Fix it on the Parts tab first.", 19, Ui.WARN)
	else:
		table(_table, a, b, true)
	_drive_btn.text = "Stop" if _driving else "Run test drives"
	_drive_btn.visible = done < 2
	_drive_btn.disabled = a.is_empty() or b.is_empty()
	if not _driving:
		_drive_note.text = "Done: see the top of the table. Flat dry asphalt, scripted driver." if done == 2 else "Lets the simulator drive both cars: 0 to 100 km/h, quarter mile, braking and cornering. Takes about 10 seconds."


# ------------------------------------------------------------------- figures --

static func _shown(f: Dictionary, v: float) -> String:
	var unit := String(f.unit)
	if unit == "km/h" and Game.settings.mph():
		v /= 1.609344
		unit = "mph"
	return ("%." + str(int(f.decimals)) + "f") % v + (unit if unit == "%" else ("" if unit == "" else " " + unit))


## Green = the better direction, red = the worse, plain where neither is.
static func _colour(f: Dictionary, d: float) -> Color:
	if int(f.better) == 0 or d == 0.0:
		return Ui.TEXT
	return Ui.GOOD if signf(d) == float(f.better) else Ui.BAD


## Only what differs, for the side panel.
static func changes(parent: Node, a: Array, b: Array, nothing: String) -> void:
	if b.is_empty() or a.is_empty() or not table(parent, a, b, false):
		Ui.para(parent, nothing, 17)


## Rows of label, value a, value b. all = false: only rows that differ. Returns whether any row was drawn.
static func table(parent: Node, a: Array, b: Array, all: bool) -> bool:
	var g := GridContainer.new()
	g.columns = 3
	g.add_theme_constant_override("h_separation", 26)
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var other := {}
	for f: Dictionary in b:
		other[f.id] = f
	var group := ""
	var any := false
	for f: Dictionary in a:
		if not other.has(f.id):
			continue
		var va := float(f.value)
		var vb := float(other[f.id].value)
		var ta := _shown(f, va)
		var tb := _shown(f, vb)
		if ta == tb and not all:
			continue
		if all and String(f.group) != group:
			group = String(f.group)
			for t: String in [group, "", ""]:
				Ui.label(g, t, 19, Ui.ACCENT)
		any = true
		var l := Ui.label(g, String(f.label), 17, Ui.DIM if ta == tb else Ui.TEXT)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		Ui.label(g, ta, 17, Ui.DIM).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		var r := Ui.label(g, tb, 17, Ui.DIM if ta == tb else _colour(f, vb - va))
		r.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		r.custom_minimum_size.x = 120
	if any:
		parent.add_child(g)
	else:
		g.free()
	return any
