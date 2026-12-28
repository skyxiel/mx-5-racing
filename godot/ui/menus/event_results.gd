class_name EventResults
extends MenuScreen
## A motorsport event has ended: place, the table, the player's runs and what to do next.

var result: Dictionary


func _init(r: Dictionary) -> void:
	result = r


func build() -> void:
	var col := Ui.screen(self, 1300)
	var rows: Array = result.rows
	var ok := bool(result.valid)
	var race: bool = result.type in MotorEvents.RACES
	var type := String(result.type)
	var head := "No time that counts" if not race else "You did not finish"
	if ok:
		head = "You finished %s of %d" % [RaceResults.ordinal(int(result.place)), rows.size()] if rows.size() > 1 else MotorEvents.score_text(float(result.score), type)
	Ui.title(col, head, String(result.title))
	var body := Ui.hbox(col, 60)
	var list := Ui.scroll(body, 520)
	list.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var g := GridContainer.new()
	g.columns = 4
	g.add_theme_constant_override("h_separation", 34)
	g.add_theme_constant_override("v_separation", 6)
	list.add_child(g)
	for h: String in ["", "Driver", "Average" if type == "endurance" else "Time", "Behind" if type != "drag" else ""]:
		Ui.label(g, h, 15, Ui.DIM)
	for k in rows.size():
		var r: Dictionary = rows[k]
		var c := Ui.ACCENT if r.player else Ui.TEXT
		Ui.label(g, str(k + 1), 20, c)
		Ui.label(g, String(r.name), 20, c).custom_minimum_size.x = 260
		Ui.label(g, MotorEvents.score_text(float(r.score), type) if float(r.finish) > 0.0 or not race else "still racing", 20, c)
		var behind := ""
		if race:
			behind = RacePanel.gap_text(r, k) if k > 0 and float(r.finish) > 0.0 else ""
		elif k > 0 and r.valid and type != "drag":
			behind = "%+.3f" % (float(r.score) - float(rows[0].score))
		Ui.label(g, behind, 20, c)
	var side := Ui.vbox(body, 8)
	side.custom_minimum_size.x = 420
	Ui.section(side, "Your runs" if not race else "Your race")
	for line: String in result.get("lines", []):
		Ui.para(side, line, 18, Ui.TEXT)
	Ui.gap(side, 8)
	if bool(result.get("new_best", false)):
		Ui.label(side, "New personal best", 22, Ui.BEST)
	elif float(result.get("best", -1.0)) >= 0.0:
		Ui.label(side, "Your best: %s" % MotorEvents.score_text(float(result.best), type), 18, Ui.DIM)
	if rows.size() < 2:
		Ui.para(side, "The computer found no clean run in this car here, so there are no other times.", 16)
	var foot := Ui.hbox(col, 16)
	foot.alignment = BoxContainer.ALIGNMENT_BEGIN
	_first = Ui.primary(Ui.button(foot, "Go again", _again, 220))
	Ui.button(foot, "Other events", _to_events, 220)
	Ui.button(foot, "Main menu", Game.goto_main_menu, 200)


func _again() -> void:
	if result.type in MotorEvents.RACES:
		Game.restart_session()
		return
	Game.close_pause()
	Game.drive.reset_to_grid()


func _to_events() -> void:
	EventsScreen.type = String(result.type)
	Game.goto_main_menu()
	Game.push_screen(EventsScreen.new())


func back() -> void:
	_again()
