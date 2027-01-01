class_name EventsScreen
extends MenuScreen
## Motorsport events (ADR-090): a tab per type, a card per event with the best result in this kind of car.

const COLUMNS := 3

static var type := "time_attack"

var _weather: OptionButton
var _tab_button: Button
var _starts: Array[Button] = []


func build() -> void:
	var t := MotorEvents.type_of(type)
	var col := page("events")
	Ui.title(col, "Events", String(t.text))
	var tabs := Ui.hbox(col, Ui.SPACE_XS)
	tabs.alignment = BoxContainer.ALIGNMENT_BEGIN
	for x: Dictionary in MotorEvents.types():
		var b := Ui.button(tabs, String(x.title), _show_type.bind(String(x.id)), 200)
		UiStyle.tab_button(b, x.id == type)
		if x.id == type:
			_tab_button = b
	var body := Ui.hbox(col, 28)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var list := Ui.scroll(body, 420)
	list.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var events := MotorEvents.all(type)
	var grid := GridContainer.new()
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	list.add_child(grid)
	var best := MotorEvents.all_best()
	for e: Dictionary in events:
		_card(grid, e, best.get(MotorEvents.key(e.id, Conditions.weather(), Game.car_key_of(Game.garage_selection)), {}))
	_link_rows()
	var side := Ui.vbox(body, 8)
	side.custom_minimum_size.x = 500
	Ui.section(side, "Rules")
	for line: String in t.rules:
		Ui.para(side, line, 18, Ui.TEXT)
	Ui.gap(side, 8)
	if type != "offroad":                       # times to beat there depend on the car alone
		Ui.option_row(side, "The others", Array(RaceSession.RaceGridScript.Levels()), Game.settings.get_value("race", "level"), func(v: Variant) -> void:
			Game.settings.set_value("race", "level", v), 170)
	_weather = Conditions.rows(side, _on_weather)
	Conditions.time_rows(side)
	var foot := Ui.hbox(col, 16)
	foot.alignment = BoxContainer.ALIGNMENT_BEGIN
	back_button(foot)
	Ui.button(foot, "Change car", func() -> void: Game.open_garage("menu"), 180)
	var l := Ui.label(foot, "Car: %s" % Game.setup_name(), 18, Ui.DIM)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER


func _card(grid: Node, e: Dictionary, best: Dictionary) -> void:
	var p := Ui.panel(grid, Ui.PANEL_LIGHT)
	p.custom_minimum_size.x = 300
	var v := Ui.vbox(p, 8)
	if UkCircuits.has(String(e.venue)):
		v.add_child(MapPreview.new(UkCircuits.csv(String(e.venue)), "", false, true))
	Ui.label(v, String(e.title), 22)
	Ui.para(v, String(e.text), 15)
	Ui.spring(v)
	Ui.label(v, "Best  %s   %s of %d" % [MotorEvents.score_text(float(best.score), type), RaceResults.ordinal(int(best.place)), int(best.cars)] if not best.is_empty() else "Not driven yet", 17, Ui.BEST if not best.is_empty() else Ui.DIM)
	var b := Ui.button(v, "Start", func() -> void:
		if not Game.selftest:
			Game.settings.save()
		MotorEvents.start(String(e.id)))
	_starts.append(b)
	if _first == null or not is_instance_valid(_first):
		_first = b


## Up and down go from card to card also where the next row is still out of view.
func _link_rows() -> void:
	for k in _starts.size() - COLUMNS:
		_starts[k].focus_neighbor_bottom = _starts[k].get_path_to(_starts[k + COLUMNS])
		_starts[k + COLUMNS].focus_neighbor_top = _starts[k + COLUMNS].get_path_to(_starts[k])


## LB / RB: the next type.
func switch_tab(step: int) -> void:
	var ids: Array = MotorEvents.types().map(func(x: Dictionary) -> String: return String(x.id))
	_show_type(ids[posmod(ids.find(type) + step, ids.size())])


func _show_type(id: String) -> void:
	type = id
	on_return()
	_tab_button.grab_focus.call_deferred()


## The best results shown belong to the weather chosen.
func _on_weather() -> void:
	on_return()
	_weather.grab_focus.call_deferred()


func on_return() -> void:
	_first = null
	_starts.clear()
	for c in get_children():
		c.queue_free()
	build()
