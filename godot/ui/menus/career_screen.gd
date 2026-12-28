class_name CareerScreen
extends MenuScreen
## The career: four divisions side by side, the highest tier on top, and the season to go on with.

const COLUMN := 372.0


func build() -> void:
	_first = null
	var col := Ui.screen(self, 1560)
	Ui.title(col, "Career", "Finish a season in the top %d to open the next championship. Win the British championship in all four divisions to become the British all-rounder." % Career.top())
	Ui.label(col, "British titles: %d of %d" % [Career.titles(), Career.divisions().size()], Ui.SIZE_HEADING, Ui.BEST if Career.titles() > 0 else Ui.DIM)
	var grid := GridContainer.new()
	grid.columns = Career.divisions().size()
	grid.add_theme_constant_override("h_separation", Ui.SPACE_L)
	grid.add_theme_constant_override("v_separation", Ui.SPACE_M)
	col.add_child(grid)
	for d: Dictionary in Career.divisions():
		Ui.label(grid, String(d.title), Ui.SIZE_HEADING).custom_minimum_size.x = COLUMN
	for up in range(2, -1, -1):
		for d: Dictionary in Career.divisions():
			_tier(grid, d.tiers[up])
	for d: Dictionary in Career.divisions():
		if d.has("practice"):
			Ui.button(grid, "Practise: %s" % d.practice, func() -> void: _practise(String(d.id)))
		else:
			Ui.gap(grid, 0)
	Ui.spring(col)
	var foot := Ui.hbox(col, 16)
	foot.alignment = BoxContainer.ALIGNMENT_BEGIN
	var go := Career.next()
	_first = Ui.primary(Ui.button(foot, "Continue: %s" % RaceSeries.of(go).title, func() -> void: _open(go), 420))
	back_button(foot)


func _tier(grid: Node, t: Dictionary) -> void:
	var card := Ui.card(grid)
	card.custom_minimum_size.x = COLUMN
	card.size_flags_vertical = Control.SIZE_FILL
	var v := Ui.vbox(card, Ui.SPACE_S)
	Ui.label(v, String(t.title), Ui.SIZE_SMALL, Ui.DIM)
	if not t.has("series"):
		Ui.para(v, String(t.plan), Ui.SIZE_BODY, Ui.DIM)
		Ui.label(v, "Coming later", Ui.SIZE_SMALL, Ui.DIM)
		return
	for id: String in t.series:
		var open := Career.is_open(id)
		var b := Ui.button(v, String(RaceSeries.of(id).title), func() -> void: _open(id))
		if not open:
			b.add_theme_color_override("font_color", Ui.DIM)
		var b1 := Career.best(id)
		Ui.label(v, Career.status(id), Ui.SIZE_SMALL, Ui.BEST if b1 == 1 else (Ui.GOOD if b1 > 0 and b1 <= Career.top() else Ui.DIM))


func _open(id: String) -> void:
	SeriesScreen.chosen = id
	Game.push_screen(SeriesScreen.new())


## Divisions without a season yet: the free mode that is there already.
func _practise(division: String) -> void:
	if division == "drift":
		Game.push_screen(DriftSetup.new())
		return
	Courses.stage = Courses.STAGES.size() - 1 if division == "hill" else 0
	Game.push_screen(MapSelect.new("rally"))


func on_return() -> void:
	for c in get_children():
		c.queue_free()
	build()
	focus_first.call_deferred()
