class_name MainMenu
extends MenuScreen
## Title screen: the menu on the left, the car on its turntable (main_menu.tscn), and what is known
## about the car underneath it. The reference layout for the other screens.

const INFO_W := 1040.0


func build() -> void:
	var col := Ui.side_menu(self)
	Ui.gap(col, Ui.SPACE_L)
	Ui.label(col, "MX-5 RACING", Ui.SIZE_DISPLAY)
	Ui.label(col, "Vehicle-dynamics driving simulator", Ui.SIZE_BODY, Ui.DIM)
	Ui.gap(col, Ui.SPACE_XL)
	_first = Ui.primary(Ui.menu_button(col, "Drive", func() -> void: Game.push_screen(MapSelect.new("drive"))))
	_first.custom_minimum_size.y = 64
	_first.add_theme_font_size_override("font_size", Ui.SIZE_HEADING)
	Ui.menu_button(col, "Career", func() -> void: Game.push_screen(CareerScreen.new()))
	Ui.menu_button(col, "Time trial", func() -> void: Game.push_screen(MapSelect.new("time_trial")))
	Ui.menu_button(col, "Race", func() -> void: Game.push_screen(RaceSetup.new()))
	Ui.menu_button(col, "Events", func() -> void: Game.push_screen(EventsScreen.new()))
	Ui.menu_button(col, "Rally and hill climb", func() -> void: Game.push_screen(MapSelect.new("rally")))
	Ui.menu_button(col, "Drift", func() -> void: Game.push_screen(DriftSetup.new()))
	Ui.menu_button(col, "Mods and garage", func() -> void: Game.open_garage("menu"))
	Ui.gap(col, Ui.SPACE_M)
	col.add_child(HSeparator.new())
	Ui.gap(col, Ui.SPACE_M)
	Ui.menu_button(col, "Records", func() -> void: Game.push_screen(ResultsScreen.new()))
	Ui.menu_button(col, "Settings", func() -> void: Game.push_screen(SettingsScreen.new()))
	Ui.menu_button(col, "Credits", func() -> void: Game.push_screen(CreditsScreen.new()))
	DebugMenu.add_button(col)
	Ui.spring(col)
	Ui.menu_button(col, "Quit", Game.quit_game)
	Ui.gap(col, Ui.SPACE_S)
	var version := FileAccess.get_file_as_string(DataPath.at("res://VERSION")).strip_edges()
	Ui.para(col, "Mouse, keyboard, pad or wheel.\nVersion %s" % version)
	_info_panel()


## Bottom right, under the car: only what the garage and the lap log hold.
func _info_panel() -> void:
	var area := MarginContainer.new()
	area.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	area.offset_left = 500
	area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: String in ["left", "right", "bottom"]:
		area.add_theme_constant_override("margin_" + side, Ui.SPACE_XXL)
	add_child(area)
	var card := Ui.card(area)
	card.size_flags_horizontal = Control.SIZE_SHRINK_END
	card.size_flags_vertical = Control.SIZE_SHRINK_END
	card.custom_minimum_size.x = INFO_W
	var row := Ui.hbox(card, Ui.SPACE_XL)
	var car := Ui.vbox(row, Ui.SPACE_XS)
	car.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Ui.label(car, "Your car", Ui.SIZE_SMALL, Ui.DIM)
	Ui.para(car, Game.setup_name(), Ui.SIZE_HEADING, Ui.TEXT)
	if Game.garage_ok:
		Ui.label(car, Game.car_title(Game.garage_selection, true), Ui.SIZE_SMALL, Ui.DIM)
		var changes := (Game.garage_selection.get("options", {}) as Dictionary).size()
		Ui.stat(row, "Changes from standard", str(changes))
		var estimates := int((Game.garage.Status(Game.garage_selection) as Dictionary).get("estimates", 0))
		Ui.stat(row, "Estimated values", str(estimates), Ui.WARN if estimates > 0 else Ui.TEXT)
	for course: Dictionary in [Courses.TIME_TRIAL, Courses.for_mode("rally")]:
		var best := TimeTrial.best_lap(course.id, TimeTrial.DEFAULT_PATH, Game.car_key_of(Game.garage_selection))
		if best.is_empty():
			continue
		var v := Ui.stat(row, "Best time trial lap" if course == Courses.TIME_TRIAL else "Best rally run", Ui.time(float(best.lap_time_s)), Ui.BEST)
		Ui.label(v, "Set %s" % String(best.get("date", "")).get_slice("T", 0), Ui.SIZE_SMALL, Ui.DIM)


## The car in use, on the pause menu and the map screen.
static func car_card(parent: Node) -> void:
	var v := Ui.vbox(Ui.card(parent), Ui.SPACE_XS)
	Ui.label(v, "Your car", Ui.SIZE_SMALL, Ui.DIM)
	Ui.para(v, Game.setup_name(), Ui.SIZE_BODY, Ui.TEXT)
	var n := (Game.garage_selection.get("options", {}) as Dictionary).size()
	Ui.para(v, "Standard" if n == 0 else "%d change%s from standard" % [n, "" if n == 1 else "s"])


func on_return() -> void:
	if get_tree().current_scene.has_method("show_car"):
		get_tree().current_scene.show_car()
	for c in get_children():
		c.queue_free()
	build()


func back() -> void:
	pass   # the title screen has nowhere to go back to
