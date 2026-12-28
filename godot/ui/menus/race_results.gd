class_name RaceResults
extends MenuScreen
## The finished race: place, times and what to do next.

var result: Dictionary


func _init(r: Dictionary) -> void:
	result = r


func build() -> void:
	var col := Ui.screen(self, 1200)
	var place := int(result.place)
	Ui.title(col, "You finished %s of %d" % [ordinal(place), int(result.cars)], "%s, %d laps" % [String(UkCircuits.card(String(result.circuit)).get("title", "")), int(result.laps)])
	var list := Ui.scroll(col, 560)
	var g := GridContainer.new()
	g.columns = 5
	g.add_theme_constant_override("h_separation", 34)
	g.add_theme_constant_override("v_separation", 6)
	list.add_child(g)
	for h: String in ["", "Driver", "Car", "Time", "Best lap"]:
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
		Ui.label(g, String(r.car), 20, Ui.DIM if not r.player else c).custom_minimum_size.x = 260
		Ui.label(g, RacePanel.gap_text(r, k) if float(r.finish) >= 0.0 else "still racing", 20, c)
		Ui.label(g, Ui.time(float(r.best)) if float(r.best) > 0.0 else "-", 20, Ui.BEST if is_equal_approx(float(r.best), fastest) else c)
	Ui.spring(col)
	var foot := Ui.hbox(col, 16)
	foot.alignment = BoxContainer.ALIGNMENT_BEGIN
	_buttons(foot)


func _buttons(foot: Node) -> void:
	_first = Ui.primary(Ui.button(foot, "Race again", Game.restart_session, 220))
	Ui.button(foot, "Keep driving", Game.close_pause, 200)
	Ui.button(foot, "Main menu", Game.goto_main_menu, 200)


static func ordinal(n: int) -> String:
	if n % 100 in [11, 12, 13]:
		return "%dth" % n
	return "%d%s" % [n, {1: "st", 2: "nd", 3: "rd"}.get(n % 10, "th")]


func back() -> void:
	Game.close_pause()
