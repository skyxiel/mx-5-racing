class_name RaceResults
extends MenuScreen
## The finished race: place, times and what to do next.

var result: Dictionary


func _init(r: Dictionary) -> void:
	result = r


func build() -> void:
	var col := Ui.screen(self, 1400)
	var place := int(result.place)
	Ui.title(col, "You finished %s of %d" % [ordinal(place), int(result.cars)], "%s, %d laps" % [String(UkCircuits.card(String(result.circuit)).get("title", "")), int(result.laps)])
	var body := Ui.hbox(col, 40)
	var list := Ui.scroll(body, 560)
	list.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var g := GridContainer.new()
	g.columns = 6
	g.add_theme_constant_override("h_separation", 34)
	g.add_theme_constant_override("v_separation", 6)
	list.add_child(g)
	for h: String in ["", "Driver", "Skill", "Car", "Time", "Best lap"]:
		Ui.label(g, h, 15, Ui.DIM)
	var rows: Array = result.rows
	var fastest := INF
	for r: Dictionary in rows:
		if float(r.best) > 0.0:
			fastest = minf(fastest, float(r.best))
	for k in rows.size():
		var r: Dictionary = rows[k]
		var c := Ui.ACCENT if r.player else Ui.TEXT
		Ui.label(g, str(k + 1), 20, c)
		Ui.label(g, String(r.name), 20, c).custom_minimum_size.x = 260
		Ui.label(g, RacePanel.skill_text(r), 20, Ui.DIM if not r.player else c)
		Ui.label(g, String(r.car), 20, Ui.DIM if not r.player else c).custom_minimum_size.x = 260
		Ui.label(g, RacePanel.gap_text(r, k) if float(r.finish) >= 0.0 else "still racing", 20, c).text += "   (%d s penalty)" % int(r.penalty) if float(r.get("penalty", 0.0)) > 0.0 else ""
		Ui.label(g, Ui.time(float(r.best)) if float(r.best) > 0.0 else "-", 20, Ui.BEST if is_equal_approx(float(r.best), fastest) else c)
	if String(result.get("series", "")) != "":
		var side := Ui.vbox(body, 6)
		Ui.section(side, "%s: points" % String(RaceSeries.of(result.series).title))
		if RaceSeries.done(result.series):
			Ui.para(side, Career.season_text(result.series), 20, Ui.TEXT).custom_minimum_size.x = 420
		SeriesScreen.table(side, result.series)
		if not bool(result.get("counted", true)):
			Ui.para(side, "This round was already scored, so this race adds no points.", 16)
	if result.has("skill"):
		Ui.label(col, "Your skill in this race: %d.  Overall: %d" % [roundi(float(result.skill)), roundi(float(result.skill_overall))], Ui.SIZE_BODY, Ui.BEST)
	Ui.spring(col)
	var foot := Ui.hbox(col, 16)
	foot.alignment = BoxContainer.ALIGNMENT_BEGIN
	_buttons(foot)


func _buttons(foot: Node) -> void:
	if String(result.get("series", "")) != "":
		_first = Ui.primary(Ui.button(foot, "Back to the career", _to_series, 260))
	else:
		_first = Ui.primary(Ui.button(foot, "Race again", Game.restart_session, 220))
	Ui.button(foot, "Keep driving", Game.close_pause, 200)
	Ui.button(foot, "Main menu", Game.goto_main_menu, 200)


func _to_series() -> void:
	SeriesScreen.chosen = String(result.series)
	Game.goto_main_menu([CareerScreen, SeriesScreen])


static func ordinal(n: int) -> String:
	if n % 100 in [11, 12, 13]:
		return "%dth" % n
	return "%d%s" % [n, {1: "st", 2: "nd", 3: "rd"}.get(n % 10, "th")]


func back() -> void:
	Game.close_pause()
