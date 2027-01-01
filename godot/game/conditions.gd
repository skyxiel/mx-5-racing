class_name Conditions
extends RefCounted
## Weather, tyre-temperature (ADR-053) and time-of-day (ADR-054) choices. The physics is sim/Tyres/TyreConditions.cs and the pictures DriveWeather.

const CLOUD := {"dry": 0.2, "damp": 0.6, "rain": 1.0}      ## of the weathers that stay as they are, for the warmth of the road
const WEATHER := {
	"dry": {"title": "Dry", "wetness": 0.0, "air_c": 20.0, "rain": 0.0},
	"damp": {"title": "Damp road", "wetness": 0.4, "air_c": 14.0, "rain": 0.0},
	"rain": {"title": "Rain", "wetness": 1.0, "air_c": 12.0, "rain": 1.0},
	"showers": {"title": "Changing: showers", "wetness": 0.0, "air_c": 14.0, "rain": 0.0, "changes": true},
	"drying": {"title": "Changing: after rain", "wetness": 1.0, "air_c": 14.0, "rain": 0.7, "changes": true},
	"surprise": {"title": "Changing: surprise", "wetness": 0.0, "air_c": 14.0, "rain": 0.0, "changes": true},      # wet or dry at the start: DriveWeather.start_wet
}
const TIMES := {
	"day": {"title": "Day", "hour": 13.0},
	"sunset": {"title": "Sunset", "hour": 18.3},
	"night": {"title": "Night", "hour": 23.0},
	"sunrise": {"title": "Sunrise", "hour": 5.8},
}
const PASSING := {
	"off": {"title": "Stands still", "minutes": 0.0},
	"slow": {"title": "A day in an hour", "minutes": 60.0},
	"fast": {"title": "A day in 12 minutes", "minutes": 12.0},
}
const LIGHTS := [["auto", "Automatic"], ["on", "On"], ["off", "Off"]]
## The day's air against the weather's own (ADR-190). The sun then warms the road from there.
const DAYS := {
	"normal": {"title": "Normal day", "by": 0.0},
	"cool": {"title": "Cool day", "by": -10.0},
	"hot": {"title": "Hot day", "by": 12.0},
}
const ORDER := ["dry", "damp", "rain", "showers", "drying", "surprise"]
const TYRES := [["warm", "Warm at the start"], ["cold", "Cold at the start"], ["off", "Off: always at their best"]]


static func weather() -> String:
	var w := String(Game.settings.get_value("conditions", "weather"))
	return w if WEATHER.has(w) else "dry"


static func row(id: String) -> Dictionary:
	return WEATHER.get(id, WEATHER.dry)


## Air at one in the afternoon [deg C].
static func air_c(id: String) -> float:
	return float(row(id).air_c) + float(DAYS[pick("day", DAYS)].by)


static func pick(key: String, from: Dictionary) -> String:
	var v := String(Game.settings.get_value("conditions", key))
	return v if from.has(v) else String(from.keys()[0])


static func _titles(from: Dictionary) -> Array:
	return from.keys().map(func(id: String) -> Array: return [id, from[id].title])


## Time of day, whether it passes, how warm the day is, and the headlights. Lap times are not kept apart by them, so no on_change.
static func time_rows(parent: Node) -> void:
	Ui.option_row(parent, "Time of day", _titles(TIMES), pick("time", TIMES), func(v: Variant) -> void:
		Game.settings.set_value("conditions", "time", v), 170)
	Ui.option_row(parent, "Passing time", _titles(PASSING), pick("time_pass", PASSING), func(v: Variant) -> void:
		Game.settings.set_value("conditions", "time_pass", v), 170)
	Ui.option_row(parent, "Warmth", _titles(DAYS), pick("day", DAYS), func(v: Variant) -> void:
		Game.settings.set_value("conditions", "day", v), 170)
	Ui.option_row(parent, "Headlights", LIGHTS, Game.settings.get_value("conditions", "headlights"), func(v: Variant) -> void:
		Game.settings.set_value("conditions", "headlights", v), 170)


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
