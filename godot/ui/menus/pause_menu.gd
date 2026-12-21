class_name PauseMenu
extends MenuScreen
## Pause menu while driving. The sim is stopped and force feedback faded while it is open.


func build() -> void:
	var col := Ui.screen(self, 520)
	var d: Node = Game.drive
	Ui.title(col, "Paused", "%s  ·  %s" % [String(Game._map_card(Game.map_id).title), "Time trial" if Game.mode == "time_trial" else "Free drive"])
	_first = Ui.button(col, "Resume", Game.close_pause)
	Ui.button(col, "Restart lap" if Game.mode == "time_trial" else "Restart (back to the start)", func() -> void:
		Game.close_pause()
		d.run_command(&"restart_lap"))
	Ui.button(col, "Reset car to the road", func() -> void:
		Game.close_pause()
		d.run_command(&"reset_car"))
	if d.has_method("teleport_targets") and not d.teleport_targets().is_empty():
		Ui.button(col, "Teleport", func() -> void: Game.push_screen(TeleportMenu.new()))
	Ui.button(col, "Restart session (reload the map)", Game.restart_session)
	Ui.button(col, "Garage", func() -> void: Game.push_screen(GarageScreen.new("drive")))
	Ui.button(col, "Settings", func() -> void: Game.push_screen(SettingsScreen.new()))
	Ui.button(col, "Main menu", Game.goto_main_menu)
	Ui.button(col, "Quit to desktop", Game.quit_game)
	if Game.map_id == "vale":
		Ui.para(col, "Map data © OpenStreetMap contributors (ODbL 1.0); heights © Environment Agency (OGL v3.0).", 12, Ui.DIM)


func back() -> void:
	Game.close_pause()
