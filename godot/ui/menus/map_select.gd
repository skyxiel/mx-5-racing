class_name MapSelect
extends MenuScreen
## Map cards (Vale default). mode "time_trial": only maps with a time-trial course.

const LINES := {"vale": "res://track/geometry/vale_pg_v1_roads.csv", "mini": "res://track/geometry/mini_test_track.csv", "custom": "res://track/geometry/custom_circuit_v1.csv"}
const COURSE := "res://track/geometry/vale_tt_custom_v1.csv"

var _mode := "drive"


func _init(drive_mode := "drive") -> void:
	_mode = drive_mode


func build() -> void:
	var tt := _mode == "time_trial"
	var col := Ui.screen(self, 1500)
	Ui.title(col, "Time trial" if tt else "Drive", "Timed laps with sectors and a ghost, on the 5.3 km circuit inside Vale." if tt else "Choose where to drive.")
	var row := Ui.hbox(col, 20)
	for m: Dictionary in Game.MAPS:
		if tt and not bool(m.tt):
			continue
		var p := Ui.panel(row, Ui.PANEL_LIGHT)
		p.custom_minimum_size = Vector2(486, 560)
		var v := Ui.vbox(p, 12)
		v.add_child(MapPreview.new(LINES[m.id], COURSE if m.id == "vale" else ""))
		Ui.label(v, String(m.title), 28)
		Ui.para(v, String(m.desc), 18)
		Ui.spring(v)
		var b := Ui.button(v, "Start time trial" if tt else "Drive here", func() -> void: Game.start_drive(String(m.id), _mode))
		if m.id == "vale":
			_first = Ui.primary(b)
	Ui.spring(col)
	var foot := Ui.hbox(col, 16)
	foot.alignment = BoxContainer.ALIGNMENT_BEGIN
	back_button(foot)
	Ui.button(foot, "Change car", func() -> void: Game.open_garage("menu"), 180)
	var l := Ui.label(foot, "Car: %s" % Game.setup_name(), 18, Ui.DIM)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER


func on_return() -> void:
	for c in get_children():
		c.queue_free()
	build()
