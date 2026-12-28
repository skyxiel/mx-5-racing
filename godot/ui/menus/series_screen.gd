class_name SeriesScreen
extends MenuScreen
## Race series: pick one, see the rounds and the points table, start the next round.

static var chosen := "mx5_cup"

var _dialog: ConfirmDialog


func build() -> void:
	_first = null
	var s := RaceSeries.of(chosen)
	var p := RaceSeries.progress(chosen)
	var over := RaceSeries.done(chosen)
	var col := Ui.screen(self, 1500)
	Ui.title(col, "Race series", "A season of races with the same rivals. Points after every round, saved as you go.")
	var tabs := Ui.hbox(col, 12)
	tabs.alignment = BoxContainer.ALIGNMENT_BEGIN
	for x: Dictionary in RaceSeries.all():
		var b := Ui.button(tabs, String(x.title), func() -> void: _choose(String(x.id)), 330)
		b.toggle_mode = true
		b.set_pressed_no_signal(x.id == chosen)
	Ui.para(col, "%s %d races of %d laps against %d rivals. %s" % [s.desc, (s.rounds as Array).size(), int(s.laps), int(s.rivals), s.venues], 18)
	var row := Ui.hbox(col, 40)
	var left := Ui.vbox(row, 8)
	left.custom_minimum_size.x = 620
	Ui.section(left, "Rounds")
	for k in (s.rounds as Array).size():
		var line := Ui.hbox(left, 14)
		var next := k == int(p.round)
		var c := Ui.ACCENT if next else (Ui.DIM if k < int(p.round) else Ui.TEXT)
		Ui.label(line, str(k + 1), 20, c).custom_minimum_size.x = 30
		Ui.label(line, String(UkCircuits.card(String(s.rounds[k])).title), 20, c).custom_minimum_size.x = 260
		Ui.label(line, "you were %s" % RaceResults.ordinal(int(p.places[k])) if k < (p.places as Array).size() else ("next" if next else ""), 18, c)
	var right := Ui.vbox(row, 4)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Ui.section(right, "Final table" if over else "Points")
	table(right, chosen)
	Ui.spring(col)
	var ok := Game.garage_ok and Game.car_key_of(Game.garage_selection) == String(s.car)
	if not ok and not over:
		Ui.para(col, "This series is for another kind of car. You drive a %s now." % Game.car_title(Game.garage_selection), 18, Ui.WARN)
	var foot := Ui.hbox(col, 16)
	foot.alignment = BoxContainer.ALIGNMENT_BEGIN
	if over:
		_first = Ui.primary(Ui.button(foot, "Start a new season", _again, 260))
	elif ok:
		_first = Ui.primary(Ui.button(foot, "Start round %d" % (int(p.round) + 1), func() -> void: Game.start_race(RaceSeries.circuit(chosen), RaceSeries.setup(chosen)), 260))
	else:
		_first = Ui.primary(Ui.button(foot, "Use a car of this series", _take, 300))
	back_button(foot)
	Ui.button(foot, "Change car", func() -> void: Game.open_garage("menu"), 180)
	if int(p.round) > 0 and not over:
		Ui.button(foot, "Start the season again", _again, 260)
	Conditions.rows(foot, func() -> void: pass)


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


## LB / RB: the next series.
func switch_tab(step: int) -> void:
	if is_instance_valid(_dialog) and _dialog.is_inside_tree():
		return
	var ids: Array = RaceSeries.all().map(func(x: Dictionary) -> String: return String(x.id))
	_choose(ids[posmod(ids.find(chosen) + step, ids.size())])


func _choose(id: String) -> void:
	chosen = id
	on_return()


func _take() -> void:
	var err := Game.use_preset(String(RaceSeries.of(chosen).preset))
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
