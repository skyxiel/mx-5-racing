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
	if type == "offroad" and rows.size() > 1:
		head = ["Gold", "Silver", "Bronze", "No medal yet"][clampi(int(result.place) - 1, 0, 3)]
	Ui.title(col, head, String(result.title))
	var body := Ui.hbox(col, 60)
	var list := Ui.scroll(body, 520)
	list.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var g := GridContainer.new()
	g.columns = 4
	g.add_theme_constant_override("h_separation", 34)
	g.add_theme_constant_override("v_separation", 6)
	list.add_child(g)
	for h: String in ["", "Driver" if type != "offroad" else "Time to beat", "Average" if type == "endurance" else "Time", "Behind" if type != "drag" else ""]:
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
		Ui.para(side, "There are no times to beat for this car." if type == "offroad" else "The computer found no clean run in this car here, so there are no other times.", 16)
	if result.has("report"):
		_report(list, side)
	var foot := Ui.hbox(col, 16)
	foot.alignment = BoxContainer.ALIGNMENT_BEGIN
	_first = Ui.primary(Ui.button(foot, "Go again", _again, 220))
	if result.has("report"):
		Ui.button(foot, "Change setup", func() -> void: Game.push_screen(SetupScreen.new("drive")), 200)
		Ui.button(foot, "Parts", func() -> void: Game.push_screen(ModsScreen.new("drive")), 130)
	Ui.button(foot, "Other events", _to_events, 220)
	Ui.button(foot, "Main menu", Game.goto_main_menu, 200)


## Off-road: what the suspension did, next to the run before, and what to try.
func _report(list: Control, side: Control) -> void:
	var box := VBoxContainer.new()                  # the table of times moves into it, the report goes below
	var times := list.get_child(0)
	list.remove_child(times)
	list.add_child(box)
	box.add_child(times)
	Ui.gap(box, 12)
	Ui.section(box, "Suspension report")
	var g := GridContainer.new()
	g.columns = 3
	g.add_theme_constant_override("h_separation", 34)
	g.add_theme_constant_override("v_separation", 4)
	box.add_child(g)
	var was: Dictionary = result.before
	for h: String in ["", "This run", "The run before" if not was.is_empty() else ""]:
		Ui.label(g, h, 15, Ui.DIM)
	var now := SuspensionRuns.rows(result.report)
	var old := SuspensionRuns.rows(was.report) if not was.is_empty() else []
	for k in now.size():
		Ui.label(g, now[k][0], 18, Ui.DIM).custom_minimum_size.x = 260
		var c := Ui.TEXT
		if not old.is_empty() and int(now[k][2]) != 0 and now[k][3] != old[k][3]:
			c = Ui.GOOD if (float(now[k][1]) < float(old[k][1])) == (int(now[k][2]) < 0) else Ui.BAD
		Ui.label(g, now[k][3], 18, c).custom_minimum_size.x = 170
		Ui.label(g, old[k][3] if not old.is_empty() else "", 18, Ui.DIM)
	if not was.is_empty():
		Ui.gap(side, 8)
		Ui.section(side, "The run before")
		Ui.para(side, "%s with %s" % [Ui.time(float(was.score)), was.setup], 18, Ui.TEXT)
	Ui.gap(side, 8)
	Ui.section(side, "Try next")
	for line: String in SuspensionRuns.advice(result.report):
		Ui.para(side, line, 18, Ui.TEXT)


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
