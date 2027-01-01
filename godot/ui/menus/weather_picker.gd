class_name WeatherPicker
extends MenuScreen
## Weather and time of day as pictures, and the finer choices under them.

const ABOUT := {"dry": "Grip as the tyres were made for.", "damp": "Less grip, no standing water.", "rain": "Wet road, puddles and spray.",
	"showers": "Starts dry. Rain comes and goes.", "drying": "Starts wet and dries as you drive.",
	"surprise": "Wet or dry at the start. No forecast."}

var _focus := ""
var _here := "drive"                 ## entry of the side menu


func _init(here := "drive") -> void:
	_here = here


func build() -> void:
	var col := page(_here)
	Ui.title(col, "Weather and time of day")
	_first = null
	Ui.section(col, "Weather")
	var now := Conditions.weather()
	var time := Conditions.pick("time", Conditions.TIMES)
	var row := Ui.hbox(col, 14)
	for id: String in Conditions.ORDER:
		_tile(row, "weather", id, id == now, Vector2(238, 270), SkyPicture.new(id, time), Conditions.WEATHER[id].title, ABOUT[id])
	Ui.section(col, "Time of day")
	row = Ui.hbox(col, 14)
	for id: String in Conditions.TIMES:
		_tile(row, "time", id, id == time, Vector2(288, 210), SkyPicture.new(now, id), Conditions.TIMES[id].title, "")
	Ui.section(col, "More")
	row = Ui.hbox(col, Ui.SPACE_L)
	Ui.option_row(row, "Passing time", Conditions._titles(Conditions.PASSING), Conditions.pick("time_pass", Conditions.PASSING), func(v: Variant) -> void:
		Game.settings.set_value("conditions", "time_pass", v), 110)
	Ui.option_row(row, "Headlights", Conditions.LIGHTS, Game.settings.get_value("conditions", "headlights"), func(v: Variant) -> void:
		Game.settings.set_value("conditions", "headlights", v), 100)
	Ui.option_row(row, "Tyres", Conditions.TYRES, Game.settings.get_value("conditions", "tyre_temp"), func(v: Variant) -> void:
		Game.settings.set_value("conditions", "tyre_temp", v), 60)
	Ui.spring(col)
	Ui.primary(back_button(col, "Done"))


func _tile(row: Node, key: String, id: String, on: bool, px: Vector2, pic: Control, title: String, about: String) -> void:
	var t := PickTile.new(px, 150, on)
	row.add_child(t)
	t.facts.visible = false
	t.picture.add_child(pic)
	t.words(title, about)
	t.pressed.connect(func() -> void:
		Game.settings.set_value("conditions", key, id)
		_focus = key + "/" + id
		for c in get_children():
			remove_child(c)
			c.queue_free()
		build()
		focus_first.call_deferred())
	if _focus == key + "/" + id or (_focus == "" and key == "weather" and on):
		_first = t
