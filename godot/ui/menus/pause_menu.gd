class_name PauseMenu
extends MenuScreen
## Pause menu while driving. The sim is stopped and force feedback faded while it is open.


func build() -> void:
	var veil := ColorRect.new()
	veil.color = Color(0, 0, 0, 0.45)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(veil)
	var col := Ui.side_menu(self)
	var d: Node = Game.drive
	Ui.gap(col, 30)
	Ui.label(col, "Paused", 46)
	Ui.label(col, "%s  ·  %s" % [String(Game._map_card(Game.map_id).title), "Time trial" if Game.mode == "time_trial" else "Free drive"], 18, Ui.DIM)
	Ui.gap(col, 26)
	_first = Ui.primary(Ui.menu_button(col, "Resume", Game.close_pause))
	Ui.menu_button(col, "Restart lap" if Game.mode == "time_trial" else "Back to the start", func() -> void:
		Game.close_pause()
		d.run_command(&"restart_lap"))
	Ui.menu_button(col, "Reset car to the road", func() -> void:
		Game.close_pause()
		d.run_command(&"reset_car"))
	if d.has_method("teleport_targets") and not d.teleport_targets().is_empty():
		Ui.menu_button(col, "Teleport", func() -> void: Game.push_screen(TeleportMenu.new()))
	Ui.menu_button(col, "Mods and garage", func() -> void: Game.push_screen(ModsScreen.new("drive")))
	Ui.menu_button(col, "Settings", func() -> void: Game.push_screen(SettingsScreen.new()))
	Ui.gap(col, 6)
	Ui.menu_button(col, "Reload the map", Game.restart_session)
	Ui.menu_button(col, "Main menu", Game.goto_main_menu)
	Ui.menu_button(col, "Quit to desktop", Game.quit_game)
	Ui.spring(col)
	MainMenu.car_card(col)
	if Game.map_id == "vale":
		Ui.para(col, "Map data © OpenStreetMap contributors (ODbL 1.0); heights © Environment Agency (OGL v3.0).", 13)


func back() -> void:
	Game.close_pause()
