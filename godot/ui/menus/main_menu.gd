class_name MainMenu
extends MenuScreen
## Title screen: Drive, Time Trial, Garage, Records, Settings, Credits, Quit.
## The 3D backdrop (car on a turntable) is main_menu.tscn.


func build() -> void:
	var side := PanelContainer.new()
	side.add_theme_stylebox_override("panel", Ui.box(Color(0.05, 0.06, 0.08, 0.95), 0, 56))
	side.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	side.custom_minimum_size.x = 520
	add_child(side)
	var col := Ui.vbox(side, 12)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	Ui.label(col, "MX-5 CUP SIM", 46, Ui.TEXT)
	Ui.label(col, "Vehicle-dynamics driving simulator", 17, Ui.DIM)
	var sp := Control.new()
	sp.custom_minimum_size.y = 24
	col.add_child(sp)
	_first = Ui.button(col, "Drive", func() -> void: Game.push_screen(MapSelect.new("drive")), 300)
	Ui.button(col, "Time Trial", func() -> void: Game.push_screen(MapSelect.new("time_trial")), 300)
	Ui.button(col, "Garage", func() -> void: Game.open_garage("menu"), 300)
	Ui.button(col, "Time Trial Records", func() -> void: Game.push_screen(ResultsScreen.new()), 300)
	Ui.button(col, "Settings", func() -> void: Game.push_screen(SettingsScreen.new()), 300)
	Ui.button(col, "Credits", func() -> void: Game.push_screen(CreditsScreen.new()), 300)
	Ui.button(col, "Quit", Game.quit_game, 300)
	var sp2 := Control.new()
	sp2.custom_minimum_size.y = 24
	col.add_child(sp2)
	var info := Game.garage_info
	var car := "Car: %s  %s" % [Game.setup_name(), String(info.get("badge", ""))]
	Ui.label(col, car, 15, Ui.DIM)
	if String(info.get("hud_flag", "")) != "":
		Ui.label(col, String(info.hud_flag), 15, Ui.WARN)
	Ui.label(col, "Menus: mouse, keyboard, pad or wheel D-pad. Paddles: left = select, right = back.", 13, Ui.DIM).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func back() -> void:
	pass   # the title screen has nowhere to go back to
