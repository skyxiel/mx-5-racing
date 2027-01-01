class_name WeatherPanel
extends PanelContainer
## Changing weather at a glance: the sky now, how wet the racing line is, what comes next, and tyre advice in a race.

var _icons: Dictionary = {}            ## name -> TextureRect
var _road: Label
var _next: Label
var _tyres: Label


func _ready() -> void:
	add_theme_stylebox_override("panel", Ui.box(Color(Ui.HUD_BG, 0.66), 8, 12))
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size.x = Minimap.SIZE.x
	var row := Ui.hbox(self, 12)
	for n: String in ["sun", "cloud", "drop"]:
		var i := UiIcons.add(row, n, Ui.TEXT, 32)
		i.visible = false
		_icons[n] = i
	var v := Ui.vbox(row, 0)
	_road = Ui.label(v, "", 20)
	_next = Ui.label(v, "", 17, Ui.DIM)
	_tyres = Ui.label(v, "", 17, Ui.WARN)
	_tyres.visible = false


## Called four times a second; a label whose text stays the same costs nothing.
func show_weather(rain: float, cloud: float, line_wet: float, next: String, tyres: String) -> void:
	var now := "drop" if rain > 0.1 else ("cloud" if cloud > 0.45 else "sun")
	for n: String in _icons:
		(_icons[n] as Control).visible = n == now
	var pct := roundi(line_wet * 20.0) * 5
	_road.text = DriveWeather.road_word(line_wet) + ("" if line_wet < 0.05 else "  %d %%" % pct)
	_next.text = next
	_tyres.text = tyres
	_tyres.visible = tyres != ""
