class_name HudPage
extends SettingsPage
## Units, what the HUD shows, and menu motion.


func page_title() -> String:
	return "HUD & units"


func build() -> void:
	var s := Game.settings
	Ui.option_row(body, "Speed units", [["kmh", "km/h"], ["mph", "mph"]], s.data.get("units", "kmh"), func(x: Variant) -> void:
		s.data["units"] = x
		Game.settings_changed.emit())
	Ui.section(body, "Show on the HUD")
	for item: Array in GameSettings.HUD_ITEMS:
		Ui.check_row(body, item[1], s.hud_on(item[0]), func(on: bool) -> void:
			s.set_value("hud", item[0], on)
			Game.settings_changed.emit())
	Ui.check_row(body, "Minimap turns with the car (off: north up)", bool(s.data.get("minimap_rotate", true)), func(on: bool) -> void:
		s.data["minimap_rotate"] = on
		Game.settings_changed.emit())
	Ui.para(body, "The debug overlay holds the development lines (data source, controller, surface, force-feedback delay, map credits). F12 shows or hides it while driving.")
	Ui.section(body, "Menus")
	Ui.check_row(body, "Reduce motion (no fades)", bool(s.get_value("ui", "reduce_motion")), func(on: bool) -> void:
		s.set_value("ui", "reduce_motion", on))
