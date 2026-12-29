class_name RallyResults
extends MenuScreen
## After a stage of a rally season (ADR-094): the stage and the rally so far, and the next stage. After the last one: the rally and
## the season's points.

const SHOWN := 14

var result: Dictionary             ## from RallyRounds.add_stage


func _init(r: Dictionary) -> void:
	result = r


func build() -> void:
	var col := Ui.screen(self, 1400)
	var s := RaceSeries.of(result.series)
	var n := int(result.round)
	var k := int(result.stage)
	var stages := RallyRounds.stages(s, n)
	var rows: Array = result.rows
	var place := RaceResults.ordinal(RallyRounds.place_in(rows))
	var where := "%s, round %d of %d" % [RallyRounds.round_title(s, n), n + 1, (s.rounds as Array).size()]
	Ui.title(col, "You finished %s of %d" % [place, rows.size()] if result.last else "You are %s of %d after stage %d of %d" % [place, rows.size(), k + 1, stages.size()], where)
	var body := Ui.hbox(col, 60)
	if result.last:
		_times(body, "Final times", rows)
		var side := Ui.vbox(body, 6)
		Ui.section(side, "%s: points" % String(s.title))
		if RaceSeries.done(result.series):
			Ui.para(side, Career.season_text(result.series), 20, Ui.TEXT).custom_minimum_size.x = 420
		SeriesScreen.table(side, result.series)
	else:
		_times(body, "Stage %d: %s" % [k + 1, RallyRounds.stage_title(stages[k])], result.stage_rows)
		_times(body, "The rally so far", rows)
	Ui.spring(col)
	var foot := Ui.hbox(col, 16)
	foot.alignment = BoxContainer.ALIGNMENT_BEGIN
	if result.last:
		_first = Ui.primary(Ui.button(foot, "Back to the career", _to_series, 260))
	else:
		_first = Ui.primary(Ui.button(foot, "Next: %s" % RallyRounds.stage_title(stages[k + 1]), func() -> void: RaceSeries.start(result.series), 420))
		Ui.button(foot, "Back to the career", _to_series, 260)
	Ui.button(foot, "Main menu", Game.goto_main_menu, 200)


func _times(parent: Node, head: String, rows: Array) -> void:
	var v := Ui.vbox(parent, 6)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Ui.section(v, head)
	var g := GridContainer.new()
	g.columns = 4
	g.add_theme_constant_override("h_separation", 26)
	g.add_theme_constant_override("v_separation", 4)
	v.add_child(g)
	for h: String in ["", "Driver", "Time", "Behind"]:
		Ui.label(g, h, 15, Ui.DIM)
	for k in mini(rows.size(), SHOWN):
		var r: Dictionary = rows[k]
		var c := Ui.ACCENT if r.player else Ui.TEXT
		Ui.label(g, str(k + 1), 19, c)
		Ui.label(g, String(r.name), 19, c).custom_minimum_size.x = 220
		Ui.label(g, RallyRounds.clock(float(r.time)), 19, c)
		Ui.label(g, "+%.1f" % (float(r.time) - float(rows[0].time)) if k > 0 else "", 19, c)


func _to_series() -> void:
	SeriesScreen.chosen = String(result.series)
	Game.goto_main_menu([CareerScreen, SeriesScreen])


func back() -> void:
	_to_series()
