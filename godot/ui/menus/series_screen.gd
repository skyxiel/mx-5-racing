class_name SeriesScreen
extends MenuScreen
## The seasons of a career division: pick one, see the rounds and the points table, start the next round.

static var chosen := "road_club"

var _dialog: ConfirmDialog


func build() -> void:
	_first = null
	var s := RaceSeries.of(chosen)
	var p := RaceSeries.progress(chosen)
	var over := RaceSeries.done(chosen)
	var col := page("career")
	Ui.title(col, String(Career.where(chosen).division.title), "A season with the same rivals. Points after every round, saved as you go.")
	var tabs := Ui.hbox(col, 12)
	tabs.alignment = BoxContainer.ALIGNMENT_BEGIN
	for id: String in _ids():
		var b := Ui.button(tabs, String(RaceSeries.of(id).title), func() -> void: _choose(id), 330)
		b.toggle_mode = true
		b.set_pressed_no_signal(id == chosen)
	var far := "about %d km" % int(s.race_km) if s.has("race_km") else "%d laps" % int(s.get("laps", 0))
	var rally := RallyRounds.is_rally(s)
	var what := "%d rallies of three or four stages against %d rivals. The lowest total time wins a rally." % [(s.rounds as Array).size(), int(s.rivals)] if rally \
		else "%d races of %s against %d rivals." % [(s.rounds as Array).size(), far, int(s.rivals)]
	Ui.para(col, "%s %s %s" % [s.desc, what, s.venues], 18)
	var row := Ui.hbox(col, 40)
	var left := Ui.vbox(row, 8)
	left.custom_minimum_size.x = 620
	Ui.section(left, "Rounds")
	for k in (s.rounds as Array).size():
		var line := Ui.hbox(left, 14)
		var next := k == int(p.round)
		var c := Ui.ACCENT if next else (Ui.DIM if k < int(p.round) else Ui.TEXT)
		Ui.label(line, str(k + 1), 20, c).custom_minimum_size.x = 30
		Ui.label(line, RaceSeries.round_title(s, k), 20, c).custom_minimum_size.x = 260
		if s.has("times"):
			Ui.label(line, "%s, %d laps" % [Conditions.TIMES[RaceSeries.time_of(s, k)].title, RaceSeries.laps(s, k)], 18, c).custom_minimum_size.x = 170
		Ui.label(line, "you were %s" % RaceResults.ordinal(int(p.places[k])) if k < (p.places as Array).size() else ("next" if next else ""), 18, c)
		if rally:
			Ui.label(left, "      " + RallyRounds.stage_list(s, k), 15, Ui.DIM)
	var right := Ui.vbox(row, 4)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Ui.section(right, "Final table" if over else "Points")
	table(right, chosen)
	Ui.spring(col)
	var ok := RaceSeries.car_fits(chosen)
	var open := Career.is_open(chosen)
	if not open:
		Ui.para(col, Career.locked_text(chosen), 20, Ui.WARN)
	elif over:
		Ui.para(col, Career.season_text(chosen), 20, Ui.TEXT)
	elif not ok:
		Ui.para(col, ("This rally is for the %s. You drive: %s." % [String(Game.garage.NameForSetupId(Game.garage.SetupId(Game.garage.Preset(RaceSeries.preset(chosen))))).to_lower(), Game.setup_name()]) if rally \
			else "This series is for another kind of car. You drive a %s now." % Game.car_title(Game.garage_selection), 18, Ui.WARN)
	var foot := Ui.hbox(col, 16)
	foot.alignment = BoxContainer.ALIGNMENT_BEGIN
	if not open:
		_first = back_button(foot)
	elif over:
		_first = Ui.primary(Ui.button(foot, "Start a new season", _again, 260))
	elif ok:
		_first = Ui.primary(Ui.button(foot, _start_text(p), func() -> void: RaceSeries.start(chosen), 260))
	else:
		_first = Ui.primary(Ui.button(foot, "Use that car" if rally else "Use a car of this series", _take, 300))
	if open:
		back_button(foot)
	Ui.button(foot, "Change car", func() -> void: Game.open_garage("menu"), 180)
	if (int(p.round) > 0 or not RallyRounds.driven(chosen).is_empty()) and not over:
		Ui.button(foot, "Start the season again", _again, 260)
	Conditions.rows(foot, func() -> void: pass)


func _start_text(p: Dictionary) -> String:
	var n := RallyRounds.driven(chosen).size()
	return "Start round %d" % (int(p.round) + 1) if n == 0 else "Round %d: start stage %d" % [int(p.round) + 1, n + 1]


## The points table; used on the result screen too.
static func table(parent: Node, id: String) -> void:
	var g := GridContainer.new()
	g.columns = 3
	g.add_theme_constant_override("h_separation", 26)
	g.add_theme_constant_override("v_separation", 3)
	parent.add_child(g)
	var rows := RaceSeries.standings(id)
	for k in rows.size():
		var c := Ui.ACCENT if rows[k].player else Ui.TEXT
		Ui.label(g, str(k + 1), 18, c)
		Ui.label(g, String(rows[k].name), 18, c).custom_minimum_size.x = 220
		Ui.label(g, str(rows[k].points), 18, c)


## The seasons shown as tabs: those of the division, lowest tier first.
func _ids() -> Array:
	return Career.series_of(Career.where(chosen).division)


## LB / RB: the next series.
func switch_tab(step: int) -> void:
	if is_instance_valid(_dialog) and _dialog.is_inside_tree():
		return
	var ids := _ids()
	_choose(ids[posmod(ids.find(chosen) + step, ids.size())])


func _choose(id: String) -> void:
	chosen = id
	on_return()


func _take() -> void:
	var err := Game.use_preset(RaceSeries.preset(chosen))
	if err != "":
		Game.toast("Not changed: " + err, 4.0, Ui.BAD)
		return
	on_return()


func _again() -> void:
	if RaceSeries.done(chosen):
		RaceSeries.reset(chosen)
		on_return()
		return
	_dialog = ConfirmDialog.ask(self, "Start the season again?", "The points and results of this season are deleted.", "Start again", func() -> void:
		RaceSeries.reset(chosen)
		on_return())


## Back closes the question first.
func back() -> void:
	if is_instance_valid(_dialog) and not _dialog.is_queued_for_deletion():
		_dialog.cancel()
		return
	super.back()


func on_return() -> void:
	for c in get_children():
		c.queue_free()
	build()
	focus_first.call_deferred()
