class_name RaceSetup
extends MenuScreen
## A single race: circuit, laps, rivals, how good they are, where to start, weather.

const LAPS := [[2, "2"], [3, "3"], [5, "5"], [8, "8"], [10, "10"], [15, "15"], [20, "20"]]
const RIVALS := [[1, "1"], [3, "3"], [5, "5"], [7, "7"], [9, "9"], [11, "11"], [15, "15"], [19, "19"]]
const STARTS := [["back", "From the back"], ["middle", "From the middle"], ["front", "From the front"]]
const CARS := [["same", "The same as mine"], ["cup", "Cup race cars"], ["road", "Road MX-5s"], ["seven", "Caterham Sevens"], ["mixed", "Cup cars and Caterhams"]]

static var circuit := "uk_brands_hatch"


func build() -> void:
	var col := Ui.screen(self, 1500)
	Ui.title(col, "Race", "Against other cars, from a standing start. They have the same physics as yours: no extra grip, no extra power.")
	var row := Ui.hbox(col, 28)
	var left := Ui.vbox(row, 10)
	left.custom_minimum_size.x = 520
	var picks: Array = UkCircuits.ids().map(func(id: String) -> Array: return [id, String(UkCircuits.card(id).title)])
	var preview := Ui.vbox(left)
	var show_it := func() -> void:
		for c in preview.get_children():
			c.queue_free()
		preview.add_child(MapPreview.new(UkCircuits.csv(circuit), "", false, true))
		Ui.para(preview, String(UkCircuits.card(circuit).desc).get_slice(".  ", 0), 16)
	show_it.call()
	var right := Ui.vbox(row, 8)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Ui.option_row(right, "Circuit", picks, circuit, func(v: Variant) -> void:
		circuit = String(v)
		show_it.call(), 170)
	_row(right, "Laps", LAPS, "laps")
	_row(right, "Other cars", RIVALS, "rivals")
	_row(right, "How good they are", Array(RaceSession.RaceGridScript.Levels()), "level")
	_row(right, "Their cars", CARS, "cars")
	_row(right, "Start", STARTS, "start")
	Conditions.rows(right, func() -> void: pass)
	Conditions.time_rows(right)
	Ui.spring(col)
	var foot := Ui.hbox(col, 16)
	foot.alignment = BoxContainer.ALIGNMENT_BEGIN
	_first = Ui.primary(Ui.button(foot, "Start the race", func() -> void: Game.start_race(circuit), 260))
	back_button(foot)
	Ui.button(foot, "Change car", func() -> void: Game.open_garage("menu"), 180)
	var l := Ui.label(foot, "Car: %s" % Game.setup_name(), 18, Ui.DIM)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER


func _row(parent: Node, text: String, items: Array, key: String) -> void:
	Ui.option_row(parent, text, items, Game.settings.get_value("race", key), func(v: Variant) -> void:
		Game.settings.set_value("race", key, v), 170)


func on_return() -> void:
	for c in get_children():
		c.queue_free()
	build()
