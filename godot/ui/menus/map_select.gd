class_name MapSelect
extends MenuScreen
## Map cards (Vale default). mode "time_trial": only maps with a time-trial course.

var _mode := "drive"


func _init(drive_mode := "drive") -> void:
	_mode = drive_mode


func build() -> void:
	var col := Ui.screen(self, 1150)
	Ui.title(col, "Time Trial" if _mode == "time_trial" else "Drive", "Choose where to drive." if _mode == "drive" else "The time trial runs on the owner's custom circuit inside Vale Proving Ground.")
	var row := Ui.hbox(col, 18)
	for m: Dictionary in Game.MAPS:
		var p := Ui.panel(row, Ui.PANEL_LIGHT)
		p.custom_minimum_size = Vector2(360, 300)
		var v := Ui.vbox(p)
		Ui.label(v, String(m.title), 26)
		if m.id == "vale":
			Ui.tag(v, "DEFAULT", Ui.ACCENT)
		Ui.para(v, String(m.desc), 16)
		var fill := Control.new()
		fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
		v.add_child(fill)
		var ok: bool = _mode == "drive" or bool(m.tt)
		var b := Ui.button(v, "Start" if ok else "No time-trial course", func() -> void: Game.start_drive(String(m.id), _mode), 200)
		b.disabled = not ok
		if m.id == "vale":
			_first = b
	var car := Ui.hbox(col)
	Ui.label(car, "Car: %s" % Game.setup_name(), 16, Ui.DIM)
	if String(Game.garage_info.get("hud_flag", "")) != "":
		Ui.tag(car, String(Game.garage_info.hud_flag), Ui.WARN)
	Ui.button(car, "Garage", func() -> void: Game.open_garage("menu"), 140)
	back_button(col)
