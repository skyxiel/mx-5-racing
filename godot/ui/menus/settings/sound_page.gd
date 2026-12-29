class_name SoundPage
extends SettingsPage
## Volumes. The sound itself is made by godot/scripts/audio/CarSoundSynth.cs.

const ROWS := [["master", "Overall volume"], ["engine", "Engine and gearbox"], ["tyres", "Tyres and stones"], ["wind", "Wind and rain"], ["music", "Music in the cutscenes"]]


func page_title() -> String:
	return "Sound"


func build() -> void:
	var s := Game.settings
	for r: Array in ROWS:
		Ui.slider_row(body, r[1], 0.0, 100.0, 5.0, float(s.get_value("sound", r[0])) * 100.0, "%.0f %%", func(v: float) -> void:
			s.set_value("sound", r[0], v / 100.0)
			SoundPage.apply_master()
			Game.settings_changed.emit())
	Ui.para(body, "The sounds of driving are generated from what the car is doing. The countdown follows the overall volume.")


## Overall volume, on Godot's main output.
static func apply_master() -> void:
	var v := float(Game.settings.get_value("sound", "master"))
	AudioServer.set_bus_mute(0, v <= 0.0)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(v, 0.001)))
