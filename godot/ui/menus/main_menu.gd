class_name MainMenu
extends MenuScreen
## Title screen. The 3D backdrop (car on a turntable) is main_menu.tscn.


func build() -> void:
	var col := Ui.side_menu(self)
	Ui.gap(col, 30)
	Ui.label(col, "MX-5 RACING", 50)
	Ui.label(col, "Vehicle-dynamics driving simulator", 18, Ui.DIM)
	Ui.gap(col, 34)
	_first = Ui.primary(Ui.menu_button(col, "Drive", func() -> void: Game.push_screen(MapSelect.new("drive"))))
	Ui.menu_button(col, "Time trial", func() -> void: Game.push_screen(MapSelect.new("time_trial")))
	Ui.menu_button(col, "Mods and garage", func() -> void: Game.open_garage("menu"))
	Ui.menu_button(col, "Records", func() -> void: Game.push_screen(ResultsScreen.new()))
	Ui.menu_button(col, "Settings", func() -> void: Game.push_screen(SettingsScreen.new()))
	Ui.gap(col, 6)
	Ui.menu_button(col, "Credits", func() -> void: Game.push_screen(CreditsScreen.new()))
	Ui.menu_button(col, "Quit", Game.quit_game)
	Ui.spring(col)
	car_card(col)
	Ui.para(col, "Mouse, keyboard, pad or wheel.  Version %s" % FileAccess.get_file_as_string(DataPath.at("res://VERSION")).strip_edges(), 15)


## The car in use, on the main and pause menus and the map screen.
static func car_card(parent: Node) -> void:
	var v := Ui.vbox(Ui.panel(parent, Ui.PANEL_LIGHT), 4)
	Ui.label(v, "YOUR CAR", 14, Ui.ACCENT)
	Ui.para(v, Game.setup_name(), 19, Ui.TEXT)
	var n := (Game.garage_selection.get("options", {}) as Dictionary).size()
	Ui.para(v, "Standard" if n == 0 else "%d change%s from standard" % [n, "" if n == 1 else "s"], 16)


func on_return() -> void:
	if get_tree().current_scene.has_method("show_car"):
		get_tree().current_scene.show_car()
	for c in get_children():
		c.queue_free()
	build()


func back() -> void:
	pass   # the title screen has nowhere to go back to
