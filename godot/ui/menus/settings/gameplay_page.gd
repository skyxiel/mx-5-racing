class_name GameplayPage
extends SettingsPage
## Driving aids that are not about the car.


func page_title() -> String:
	return "Gameplay"


func build() -> void:
	var s := Game.settings
	Ui.check_row(body, "Pause when the game window loses focus", bool(s.get_value("gameplay", "auto_pause")), func(on: bool) -> void: s.set_value("gameplay", "auto_pause", on))
	Ui.check_row(body, "Ghost cars of the laps you race against", bool(s.get_value("gameplay", "ghost")), func(on: bool) -> void:
		s.set_value("gameplay", "ghost", on)
		Game.settings_changed.emit())
	Ui.option_row(body, "Driving line on the road", CoachSession.LINES, String(s.get_value("gameplay", "driving_line")), func(v: Variant) -> void:
		s.set_value("gameplay", "driving_line", v)
		Game.settings_changed.emit())
	Ui.option_row(body, "Driving line colours", CoachSession.COLOURS.map(func(c: Array) -> Array: return [c[0], c[1]]), String(s.get_value("gameplay", "line_colours")), func(v: Variant) -> void:
		s.set_value("gameplay", "line_colours", v)
		Game.settings_changed.emit())
	Ui.check_row(body, "Driving tip after each corner (not in races)", bool(s.get_value("gameplay", "tips")), func(on: bool) -> void:
		s.set_value("gameplay", "tips", on)
		Game.settings_changed.emit())
	Ui.check_row(body, "Braking line on the road with the computer's lap", bool(s.get_value("gameplay", "brake_line")), func(on: bool) -> void:
		s.set_value("gameplay", "brake_line", on)
		Game.settings_changed.emit())
	Ui.option_row(body, "Fuel use", [[0.0, "Off"], [1.0, "Real"], [3.0, "3 times real"], [6.0, "6 times real"]], float(s.get_value("gameplay", "fuel_rate")), func(v: Variant) -> void:
		s.set_value("gameplay", "fuel_rate", float(v))
		Game.settings_changed.emit())
	Ui.option_row(body, "Tyre wear", [[0.0, "Off"], [1.0, "Real"], [3.0, "3 times real"], [6.0, "6 times real"]], float(s.get_value("gameplay", "wear_rate")), func(v: Variant) -> void:
		s.set_value("gameplay", "wear_rate", float(v))
		Game.settings_changed.emit())
	Ui.check_row(body, "Hold the pit lane speed limit for me", bool(s.get_value("gameplay", "pit_limiter")), func(on: bool) -> void: s.set_value("gameplay", "pit_limiter", on))
	Ui.check_row(body, "Opening scene when the game starts", bool(s.get_value("cutscenes", "opening")), func(on: bool) -> void: s.set_value("cutscenes", "opening", on))
	Ui.check_row(body, "Show each map before driving (any button skips)", bool(s.get_value("cutscenes", "maps")), func(on: bool) -> void: s.set_value("cutscenes", "maps", on))
	Ui.check_row(body, "Debug menu in the main and pause menus", bool(s.get_value("gameplay", "debug_menu")), func(on: bool) -> void: s.set_value("gameplay", "debug_menu", on))
	Ui.para(body, "Force feedback always fades out on pause, reset, menus and focus loss (safety rule).")
