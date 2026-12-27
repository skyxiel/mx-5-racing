class_name Conditions
extends RefCounted
## Weather and tyre-temperature choices (ADR-053). The physics is sim/Tyres/TyreConditions.cs and the pictures DriveWeather.

const WEATHER := {
	"dry": {"title": "Dry", "wetness": 0.0, "air_c": 20.0, "rain": 0.0},
	"damp": {"title": "Damp road", "wetness": 0.4, "air_c": 14.0, "rain": 0.0},
	"rain": {"title": "Rain", "wetness": 1.0, "air_c": 12.0, "rain": 1.0},
}
const ORDER := ["dry", "damp", "rain"]
const TYRES := [["warm", "Warm at the start"], ["cold", "Cold at the start"], ["off", "Off: always at their best"]]


static func weather() -> String:
	var w := String(Game.settings.get_value("conditions", "weather"))
	return w if WEATHER.has(w) else "dry"


static func row(id: String) -> Dictionary:
	return WEATHER.get(id, WEATHER.dry)


## Times are kept apart per weather: dry keeps the course's own id, so older times stay where they are.
static func course_key(course_id: String, weather_id: String) -> String:
	return course_id if weather_id == "dry" else "%s@%s" % [course_id, weather_id]


## The two rows for a menu; returns the weather one. on_change() is called after a new weather.
static func rows(parent: Node, on_change: Callable) -> OptionButton:
	var picks: Array = ORDER.map(func(id: String) -> Array: return [id, WEATHER[id].title])
	var w := Ui.option_row(parent, "Weather", picks, weather(), func(v: Variant) -> void:
		Game.settings.set_value("conditions", "weather", v)
		on_change.call(), 170)
	Ui.option_row(parent, "Tyre temperature", TYRES, Game.settings.get_value("conditions", "tyre_temp"), func(v: Variant) -> void:
		Game.settings.set_value("conditions", "tyre_temp", v), 170)
	return w
