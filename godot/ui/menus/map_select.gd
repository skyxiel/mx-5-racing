class_name MapSelect
extends MenuScreen
## Map cards (Vale default). mode "time_trial" or "rally": the course on Vale.

const LINES := {"vale": "res://track/geometry/vale_pg_v1_roads.csv", "mini": "res://track/geometry/mini_test_track.csv", "custom": "res://track/geometry/custom_circuit_v1.csv"}

var _mode := "drive"
var _weather: OptionButton


func _init(drive_mode := "drive") -> void:
	_mode = drive_mode


func build() -> void:
	var col := Ui.screen(self, 1500)
	Ui.title(col, "Drive" if not Courses.is_timed(_mode) else Courses.mode_title(_mode),
		"Choose where to drive." if not Courses.is_timed(_mode) else "Every run is saved with its splits. Your best one drives along as a ghost.")
	var row := Ui.hbox(col, 20)
	if Courses.is_timed(_mode):
		_course_card(row)
	else:
		for m: Dictionary in Game.MAPS:
			_card(row, String(LINES[m.id]), "", String(m.title), String(m.desc), "Drive here", String(m.id))
	var cond := Ui.hbox(col, 40)
	_weather = Conditions.rows(cond, _on_conditions)
	Conditions.time_rows(Ui.hbox(col, 40))
	Ui.spring(col)
	var foot := Ui.hbox(col, 16)
	foot.alignment = BoxContainer.ALIGNMENT_BEGIN
	back_button(foot)
	Ui.button(foot, "Change car", func() -> void: Game.open_garage("menu"), 180)
	var l := Ui.label(foot, "Car: %s" % Game.setup_name(), 18, Ui.DIM)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER


func _card(row: Node, roads: String, course: String, title: String, text: String, action: String, map: String, width := 486.0) -> VBoxContainer:
	var p := Ui.panel(row, Ui.PANEL_LIGHT)
	p.custom_minimum_size = Vector2(width, 560)
	var v := Ui.vbox(p, 12)
	v.add_child(MapPreview.new(roads, course, _mode == "rally"))
	Ui.label(v, title, 28)
	Ui.para(v, text, 18)
	Ui.spring(v)
	var b := Ui.button(v, action, func() -> void: Game.start_drive(map, _mode))
	if map == "vale":
		_first = Ui.primary(b)
	return v


func _course_card(row: Node) -> void:
	var c := Courses.for_mode(_mode)
	var t := TrackGeometry.load_files(c.csv, c.json)
	var rally := _mode == "rally"
	var text := "A 5.3 km circuit on tarmac inside Vale. Drive through the yellow start box and across the line." if not rally else \
		"One run over the scrubland trails: dirt all the way, tight hairpins and %d m between the lowest and highest point. Standing start, two splits." % roundi(float(t.meta.get("height_range_m", 0.0)))
	_card(row, LINES.vale, c.csv, "Rally stage" if rally else "Custom circuit", text, "Start the stage" if rally else "Start time trial", "vale", 620)
	var side := Ui.vbox(row, 14)
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var facts := Ui.hbox(side, 36)
	Ui.stat(facts, "Length", "%.1f km" % (t.finish_s / 1000.0))
	var best := TimeTrial.best_lap(Conditions.course_key(c.id, Conditions.weather()))
	Ui.stat(facts, "Best run" if rally else "Best lap", Ui.time(float(best.lap_time_s)) if not best.is_empty() else "None yet", Ui.BEST if not best.is_empty() else Ui.DIM)
	if rally:
		Ui.section(side, "How it works")
		for line: String in ["The clock starts on GO and stops at the finish arch.",
				"The arrow at the top shows the next corner, from 1 (very tight) to 6 (nearly straight).",
				"Stuck? %s puts the car back on the stage and adds 10 seconds." % OS.get_keycode_string(Game.settings.key("reset_car")),
				"Running wide only costs time. Skipping part of the stage means the run does not count.",
				"Red and white tape closes the trails that are not part of the stage."]:
			Ui.para(side, line, 18, Ui.TEXT)
		Ui.section(side, "Car")
		Ui.para(side, "Any car can run it, but the rally car is built for it: gravel tyres, long suspension and a handbrake for the hairpins. The turbo one is faster and harder to hold.", 18, Ui.TEXT)
		if Game.garage_ok:
			var cars := Ui.hbox(side, 14)
			for c2: Array in [["rally_car", "Use the rally car"], ["rally_car_turbo", "Use the turbo rally car"]]:
				var b := Ui.button(cars, c2[1], func() -> void: _take(c2[0]), 280)
				b.disabled = Game.garage.SetupId(Game.garage.Preset(c2[0])) == String(Game.garage_info.get("setup_id", ""))


func _take(id: String) -> void:
	var err := Game.use_preset(id)
	if err != "":
		Game.toast("Not changed: " + err, 4.0, Ui.BAD)
		return
	on_return()
	if _first != null:
		_first.grab_focus.call_deferred()


## The best time shown belongs to the weather chosen.
func _on_conditions() -> void:
	if Courses.is_timed(_mode):
		on_return()
		_weather.grab_focus.call_deferred()   # a controller stays on the row it was on


func on_return() -> void:
	for c in get_children():
		c.queue_free()
	build()
