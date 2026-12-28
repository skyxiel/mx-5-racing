class_name MapSelect
extends MenuScreen
## Map cards (Vale default). mode "time_trial" or "rally": the course on Vale. The British circuits are listed under "drive" and "time_trial"; their laps are always timed.

const LINES := {"vale": "res://track/geometry/vale_pg_v1_roads.csv", "mini": "res://track/geometry/mini_test_track.csv", "custom": "res://track/geometry/custom_circuit_v1.csv"}

var tab := "main"             ## "main" (Vale and the test tracks) | "uk" (British circuits); in mode "rally": "main" | "rally" | "hill" (British stages and hill climbs)
var _mode := "drive"
var _weather: OptionButton
var _tab_button: Button


func _init(drive_mode := "drive") -> void:
	_mode = drive_mode


func build() -> void:
	var col := Ui.screen(self, 1500)
	Ui.title(col, "Drive" if not Courses.is_timed(_mode) else Courses.mode_title(_mode),
		"Choose where to drive." if not Courses.is_timed(_mode) else "Every run is saved with its splits. Your best one drives along as a ghost.")
	var tabs := Ui.hbox(col, 12)
	tabs.alignment = BoxContainer.ALIGNMENT_BEGIN
	for t: Array in _tabs():
		var b := Ui.button(tabs, t[1], func() -> void: _show_tab(t[0]), 240)
		b.toggle_mode = true
		b.set_pressed_no_signal(tab == t[0])
		if tab == t[0]:
			_tab_button = b
	if _mode == "rally" and tab != "main":
		_british(col)
		_conditions(col)
		return
	if _mode == "rally":
		var stages := Ui.hbox(col, 12)
		stages.alignment = BoxContainer.ALIGNMENT_BEGIN
		for k in Courses.STAGES.size():
			var b := Ui.button(stages, String(Courses.STAGES[k].title), func() -> void:
				Courses.stage = k
				on_return()
				focus_first.call_deferred(), 300)
			b.toggle_mode = true
			b.set_pressed_no_signal(k == Courses.stage)
	if _mode != "rally" and tab == "uk":
		_circuits(col)
		_conditions(col)
		return
	var row := Ui.hbox(col, 20)
	if Courses.is_timed(_mode):
		_course_card(row)
	else:
		for m: Dictionary in Game.MAPS:
			_card(row, String(LINES[m.id]), "", String(m.title), String(m.desc), "Drive here", String(m.id))
	_conditions(col)


## Weather and time of day, then the bottom row.
func _conditions(col: Node) -> void:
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


## Every British circuit as a small card.
func _circuits(col: Node) -> void:
	Ui.para(col, "Real layouts and hills, with woods, buildings, stands and gravel traps where the map has them. Every lap is timed and saved, and your best one drives along as a ghost. Best laps shown: %s." % Game.car_title(Game.garage_selection), 18)
	var list := Ui.scroll(col, 600)
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	list.add_child(grid)
	var best := TimeTrial.best_times(TimeTrial.DEFAULT_PATH, Game.car_key_of(Game.garage_selection))
	for id in UkCircuits.ids():
		var c := UkCircuits.card(id)
		var time := float(best.get(Conditions.course_key(Courses.for_circuit(id).id, Conditions.weather()), 0.0))
		var p := Ui.panel(grid, Ui.PANEL_LIGHT)
		p.custom_minimum_size.x = 284
		p.tooltip_text = String(c.desc)
		var v := Ui.vbox(p, 8)
		v.add_child(MapPreview.new(UkCircuits.csv(id), "", false, true))
		Ui.label(v, String(c.title), 22)
		Ui.label(v, ", ".join(String(c.desc).get_slice(".  ", 0).split(", ").slice(0, 2)), 15, Ui.DIM)
		Ui.label(v, "Best lap  " + Ui.time(time) if time > 0.0 else "No lap yet", 17, Ui.BEST if time > 0.0 else Ui.DIM)
		var b := Ui.button(v, "Drive here", func() -> void: Game.start_drive(id, "time_trial"))
		if _first == null or not is_instance_valid(_first):
			_first = b


## The British rally stages or hill climbs, with the best run in this car.
func _british(col: Node) -> void:
	Ui.para(col, ("Real mountain, coast and forest roads, tarmac or gravel." if tab == "rally" else "Real hills where the clock is the only rival: one car at a time, from the start line to the top.")
		+ " Standing start after a countdown, two splits, and your best run drives along as a ghost. Best runs shown: %s." % Game.car_title(Game.garage_selection), 18)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	col.add_child(grid)
	var best := TimeTrial.best_times(TimeTrial.DEFAULT_PATH, Game.car_key_of(Game.garage_selection))
	for id in UkStages.ids(tab):
		var c := UkStages.card(id)
		var time := float(best.get(Conditions.course_key(Courses.for_stage(id).id, Conditions.weather()), 0.0))
		var p := Ui.panel(grid, Ui.PANEL_LIGHT)
		p.custom_minimum_size.x = 484
		var row := Ui.hbox(p, 14)
		var map := MapPreview.new(UkStages.csv(id), "", false, true)
		map.custom_minimum_size = Vector2(170, 170)
		row.add_child(map)
		var v := Ui.vbox(row, 5)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		Ui.label(v, String(c.title), 22)
		Ui.label(v, String(c.area), 15, Ui.DIM)
		Ui.para(v, String(c.facts), 15)
		Ui.label(v, "Best run  " + Ui.time(time) if time > 0.0 else "No run yet", 17, Ui.BEST if time > 0.0 else Ui.DIM)
		Ui.spring(v)
		var b := Ui.button(v, "Start the run", func() -> void: Game.start_drive(id, "rally"))
		if _first == null or not is_instance_valid(_first):
			_first = b
	if Game.garage_ok:
		var cars := Ui.hbox(col, 14)
		cars.alignment = BoxContainer.ALIGNMENT_BEGIN
		_car_buttons(cars, [["rally_tarmac", "Use the tarmac rally car"], ["rally_road", "Use the clubman rally car (gravel)"], ["rally_car_turbo", "Use the turbo rally car (gravel)"]] if tab == "rally" else [["rally_tarmac", "Use the tarmac rally car"]])


func _car_buttons(parent: Node, cars: Array) -> void:
	for c: Array in cars:
		var b := Ui.button(parent, c[1], func() -> void: _take(c[0]), 280)
		b.disabled = Game.garage.SetupId(Game.garage.Preset(c[0])) == String(Game.garage_info.get("setup_id", ""))


## [[id, title]] of the lists of maps in this mode.
func _tabs() -> Array:
	match _mode:
		"rally":
			return [["main", "Vale stages"], ["rally", "British rally stages"], ["hill", "British hill climbs"]]
		"drive":
			return [["main", "Vale and test tracks"], ["uk", "British circuits"]]
	return [["main", "Vale custom circuit"], ["uk", "British circuits"]]


## LB / RB: the other lists of maps.
func switch_tab(step: int) -> void:
	var ids := _tabs().map(func(t: Array) -> String: return t[0])
	_show_tab(ids[posmod(ids.find(tab) + step, ids.size())])


func _show_tab(id: String) -> void:
	tab = id
	on_return()
	_tab_button.grab_focus.call_deferred()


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
		"%s %d m between the lowest and highest point. Standing start, two splits." % [["One run over the scrubland trails: dirt all the way, with tight hairpins.", "The same trails driven the other way: every corner is new.", "Short and quick: dirt through the trees, no hairpins.", "Tarmac over the hill: fast bends, for a car on road or track tyres."][Courses.stage], roundi(float(t.meta.get("height_range_m", 0.0)))]
	_card(row, LINES.vale, c.csv, String(c.title) if rally else "Custom circuit", text, "Start the stage" if rally else "Start time trial", "vale", 620)
	var side := Ui.vbox(row, 14)
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var facts := Ui.hbox(side, 36)
	Ui.stat(facts, "Length", "%.1f km" % (t.finish_s / 1000.0))
	var best := TimeTrial.best_lap(Conditions.course_key(c.id, Conditions.weather()), TimeTrial.DEFAULT_PATH, Game.car_key_of(Game.garage_selection))
	Ui.stat(facts, "Best run in this car" if rally else "Best lap in this car", Ui.time(float(best.lap_time_s)) if not best.is_empty() else "None yet", Ui.BEST if not best.is_empty() else Ui.DIM)
	if rally:
		Ui.section(side, "How it works")
		for line: String in ["The clock starts on GO and stops at the finish arch.",
				"The arrow at the top shows the next corner, from 1 (very tight) to 6 (nearly straight).",
				"Stuck? %s puts the car back on the stage and adds 10 seconds." % PadDevice.prompt(&"reset_car"),
				"Running wide only costs time. Skipping part of the stage means the run does not count.",
				"Red and white tape closes the trails that are not part of the stage."]:
			Ui.para(side, line, 18, Ui.TEXT)
		Ui.section(side, "Car")
		Ui.para(side, "Any car can run it, but the rally cars are built for it: gravel tyres, long suspension and a handbrake. The clubman is the gentle one, the turbo the hardest to hold. The tarmac car belongs on Beacon Hill.", 18, Ui.TEXT)
		if Game.garage_ok:
			var cars := GridContainer.new()
			cars.columns = 2
			cars.add_theme_constant_override("h_separation", 14)
			cars.add_theme_constant_override("v_separation", 10)
			side.add_child(cars)
			_car_buttons(cars, [["rally_road", "Use the clubman rally car"], ["rally_car", "Use the rally car"], ["rally_car_turbo", "Use the turbo rally car"], ["rally_tarmac", "Use the tarmac rally car"]])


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
	if Courses.is_timed(_mode) or tab == "uk":
		on_return()
		_weather.grab_focus.call_deferred()   # a controller stays on the row it was on


func on_return() -> void:
	_first = null
	for c in get_children():
		c.queue_free()
	build()
