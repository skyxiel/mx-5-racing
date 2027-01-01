class_name PauseMenu
extends MenuScreen
## Pause menu while driving. The sim is stopped and force feedback faded while it is open.


func build() -> void:
	var veil := ColorRect.new()
	veil.color = Ui.VEIL
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(veil)
	var col := Ui.side_menu(self)
	var d: Node = Game.drive
	Ui.gap(col, 30)
	Ui.label(col, "Paused", 46)
	Ui.label(col, "%s  ·  %s" % [String(Game._map_card(Game.map_id).title), Courses.mode_title(Game.mode)], 18, Ui.DIM)
	Ui.gap(col, 26)
	_first = Ui.primary(Ui.menu_button(col, "Resume", Game.close_pause))
	Ui.menu_button(col, {"time_trial": "Restart lap", "rally": "Restart stage", "race": "Restart the race", "touge": "Restart the battle", "drift": "Start a new run", "event": "Start the event again"}.get(Game.mode, "Back to the start"), func() -> void:
		if Game.mode in ["race", "touge"]:
			Game.restart_session()
			return
		Game.close_pause()
		d.run_command(&"restart_lap"))
	Ui.menu_button(col, "Reset car to the road" if Game.mode != "rally" else "Put car back on the stage (+10 s)", func() -> void:
		Game.close_pause()
		d.run_command(&"reset_car"))
	if d.tape != null and not d.on_foot.active and d.tape.LengthS >= DroneReplay.LEAST_S:
		Ui.menu_button(col, "Drone replay", d.start_replay)
		Ui.menu_button(col, "Photo mode", d.start_replay.bind(true))
	var computer: ComputerLap = d.laps.computer
	if computer != null and computer.possible():
		var b := Ui.menu_button(col, computer.button_text(), func() -> void:
			computer.press()
			Game.close_pause())
		b.disabled = computer.busy()
	if d.tt != null and Game.mode in ["time_trial", "rally", "drive"]:
		Ui.menu_button(col, "Leaderboard and ghosts", func() -> void: Game.push_screen(LeaderboardScreen.new(d.tt.course_id, d.tt.path)))
	if d.coach.active():
		Ui.menu_button(col, "Lap review and driving tips", func() -> void: Game.push_screen(ReviewScreen.new()))
	if d.coach.practising >= 0:
		Ui.menu_button(col, "Stop practising this corner", func() -> void:
			Game.close_pause()
			d.coach.stop_practice())
	if d.pit.in_box():
		Ui.menu_button(col, "Pit stop", func() -> void: Game.push_screen(PitScreen.new()))
	if Game.mode not in ["race", "touge", "event"] and d.has_method("teleport_targets") and not d.teleport_targets().is_empty():
		Ui.menu_button(col, "Teleport", func() -> void: Game.push_screen(TeleportMenu.new()))
	if Game.mode not in ["race", "touge", "event"]:
		Ui.menu_button(col, "Setup", func() -> void: Game.push_screen(SetupScreen.new("drive")))
		Ui.menu_button(col, "Parts and paint", func() -> void: Game.push_screen(ModsScreen.new("drive")))
	Ui.menu_button(col, "Settings", func() -> void: Game.push_screen(SettingsScreen.new()))
	DebugMenu.add_button(col)
	if Game.map_id.begins_with("my_") and MyTracks.has(Game.map_id):
		Ui.menu_button(col, "Change this track", func() -> void:
			TrackEditor.wanted = Game.map_id
			Game.goto_main_menu([TracksScreen, TrackEditor]))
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
