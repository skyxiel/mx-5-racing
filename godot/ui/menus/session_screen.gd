class_name SessionScreen
extends MenuScreen
## Getting ready to drive: a card each for the car, the place and the weather, what else the mode needs, and Start.
## Opens on Start, so the choices of last time are one press away. Pressing a card opens its choices.

const TITLES := {"drive": ["Free drive", "No clock and no rivals on Vale. The British circuits time every lap."],
	"time_trial": ["Time trial", "Every lap is saved with its splits. Race the ghost of your best one, or of any lap on the leaderboard."],
	"race": ["Race", "From a standing start, against cars with the same physics as yours."],
	"rally": ["Rally and hill climb", "One car at a time against the clock, from the start line to the finish arch."],
	"drift": ["Drift", "Slide for points. More angle, more speed and longer drifts give more; a spin loses the drift."],
	"touge": ["Touge", "A mountain pass at night, one rival, two runs: one with each car in front."],
	"kart": ["Go-karts", "The hire karts of Daytona Milton Keynes on their own track, or on any circuit you like."]}
const CARD := Vector2(486, 540)
const PICTURE_H := 360.0
const LAPS := [[2, "2"], [3, "3"], [5, "5"], [8, "8"], [10, "10"], [15, "15"], [20, "20"]]
const RIVALS := [[1, "1"], [3, "3"], [5, "5"], [7, "7"], [9, "9"], [11, "11"], [15, "15"], [19, "19"]]
const STARTS := [["back", "From the back"], ["middle", "From the middle"], ["front", "From the front"]]
const CARS := [["same", "The same as mine"], ["cup", "Cup race cars"], ["road", "Road MX-5s"], ["seven", "Caterham Sevens"], ["hatch", "Small hatchbacks"], ["coupe", "Street coupes"], ["rally", "Rally cars"], ["gt3", "GT3 Cup cars"], ["mixed", "Cup and Caterham"]]
## Cars built for a mode: [preset, name].
const SUITED := {"rally": [["rally_road", "Clubman rally car"], ["rally_car", "Rally car"], ["rally_car_turbo", "Turbo rally car"], ["rally_tarmac", "Tarmac rally car"], ["escort_gravel", "Escort, gravel"], ["escort_tarmac", "Escort, tarmac"], ["evo_gravel", "Evo VI, gravel"], ["hill_single", "Hill climb single-seater"]],
	"drift": [["drift_standard", "Standard-engine drift car"], ["drift_starter", "Turbo drift car"], ["s15_drift", "Silvia S15 drift car"]]}

var mode := "drive"
var _focus := ""                     ## the card to go back to


func _init(session_mode := "drive") -> void:
	mode = session_mode


func build() -> void:
	if mode != "kart":
		KartScreen.give_back()
	var col := page(mode)
	Ui.title(col, TITLES[mode][0], TITLES[mode][1])
	var row := Ui.hbox(col, 20)
	var p := Session.find(mode, Session.place(mode))
	var cards := {"car": _car_card(row), "place": _place_card(row, p), "weather": _weather_card(row)}
	Ui.gap(col, Ui.SPACE_XS)
	match mode:
		"race": _race_rows(col)
		"rally": _suited(col, "The rally cars have gravel tyres, long suspension and a handbrake. On tarmac stages and hill climbs take the tarmac car.")
		"drift": _suited(col, "Any car slides, but the drift cars have the steering angle, handbrake and locking differential to hold it.")
		"touge", "kart": rows_for_mode(col, p)
	if mode == "drift":
		_drift_best(col, String(p.id))
	Ui.spring(col)
	var foot := Ui.hbox(col, Ui.SPACE_M)
	if mode in ["time_trial", "rally"] or (mode == "kart" and String(Game.settings.get_value("kart", "event")) == "time_trial"):
		var course := Conditions.course_key(String(p.best_key), Conditions.weather())
		LeaderboardScreen.against_row(foot, course, func() -> void: pass)
		Ui.icon_button(foot, "podium", "Leaderboard", func() -> void: _pick("", LeaderboardScreen.new(course)))
	if mode == "race":
		cards["drivers"] = Ui.icon_button(foot, "people", "Computer drivers", func() -> void: _pick("drivers", AiScreen.new()))
	Ui.spring(foot)
	var go := Ui.icon_button(foot, Session.ICONS[mode], Session.START_TEXT[mode], func() -> void: Session.start(mode))
	go.custom_minimum_size.y = 64
	go.add_theme_font_size_override("font_size", Ui.SIZE_HEADING)
	Ui.primary(go)
	_first = cards.get(_focus, go)


func _car_card(row: Node) -> PickTile:
	var t := PickTile.new(CARD, PICTURE_H)
	row.add_child(t)
	var shots := CarShots.new()
	add_child(shots)
	shots.picture(t.picture, Game.car_look())
	for f: Array in car_facts(Game.garage_selection):
		t.fact(f[0], f[1])
	t.words(Game.setup_name(), Game.car_title(Game.garage_selection, true))
	_corner(t, "Kart" if mode == "kart" else "Car")
	t.pressed.connect(func() -> void: _pick("car", CarPicker.new(mode)))
	return t


## The choices only one kind of session has, for a screen of its own (TougeScreen).
func rows_for_mode(_col: Node, _place: Dictionary) -> void:
	pass


## Power and weight as the garage works them out, for a card.
static func car_facts(sel: Dictionary) -> Array:
	var out: Array = []
	if not Game.garage_ok:
		return out
	for f: Dictionary in Game.garage.Figures(sel):
		var icon := String({"power": "bolt", "mass": "weight"}.get(f.id, ""))
		if icon != "":
			out.append([icon, ModsCompare._shown(f, float(f.value))])
	return out


func _place_card(row: Node, p: Dictionary) -> PickTile:
	var t := PickTile.new(CARD, PICTURE_H)
	row.add_child(t)
	t.picture.add_child(MapPreview.new(p.csv, p.course, p.course != "", true))
	for f: Array in p.pills:
		t.fact(f[0], f[1])
	t.words(p.title, p.sub)
	var best := Session.best(p)
	if String(p.best_key) != "":
		Ui.label(t.body, "Best in this car  " + Ui.time(best) if best > 0.0 else "No time in this car yet", Ui.SIZE_BODY, Ui.BEST if best > 0.0 else Ui.DIM)
	_corner(t, "Stage" if mode == "rally" else "Track")
	t.pressed.connect(func() -> void: _pick("place", PlacePicker.new(mode)))
	return t


func _weather_card(row: Node) -> PickTile:
	var t := PickTile.new(CARD, PICTURE_H)
	row.add_child(t)
	var w := Conditions.row(Conditions.weather())
	var time := "night" if mode == "touge" else Conditions.pick("time", Conditions.TIMES)       # the pass is always driven at night
	t.picture.add_child(SkyPicture.new(Conditions.weather(), time))
	t.fact("temp", "%d °C" % roundi(float(w.air_c)))
	t.fact("drop", "Changing" if w.has("changes") else ("Dry road" if float(w.wetness) == 0.0 else ("Damp road" if float(w.wetness) < 0.7 else "Wet road")))
	t.words("%s, %s" % [w.title, String(Conditions.TIMES[time].title).to_lower()], "Tyres: %s" % String(Conditions.TYRES.filter(func(x: Array) -> bool: return x[0] == Game.settings.get_value("conditions", "tyre_temp"))[0][1]).to_lower())
	_corner(t, "Weather and time")
	t.pressed.connect(func() -> void: _pick("weather", WeatherPicker.new(mode)))
	return t


## What the card is for, over its picture.
static func _corner(t: PickTile, text: String) -> void:
	var l := Ui.label(t, text, Ui.SIZE_SMALL)
	l.add_theme_stylebox_override("normal", Ui.box(Color(Ui.BG_SOLID, 0.8), Ui.RADIUS, Ui.SPACE_S))
	l.position = Vector2(12, 12)


func _pick(card: String, screen: Control) -> void:
	_focus = card
	Game.push_screen(screen)


func _race_rows(col: Node) -> void:
	var row := Ui.hbox(Ui.card(col), Ui.SPACE_L)
	for r: Array in [["Laps", LAPS, "laps"], ["Other cars", RIVALS, "rivals"], ["How good they are", AiChoice.levels(), "level"], ["Their cars", CARS, "cars"], ["Your place on the grid", STARTS, "start"]]:
		var v := Ui.vbox(row, Ui.SPACE_XS)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		Ui.label(v, r[0], Ui.SIZE_SMALL, Ui.DIM)
		var o := Ui.option_row(v, "", r[1], Game.settings.get_value("race", r[2]), func(x: Variant) -> void: Game.settings.set_value("race", r[2], x), 0.0)
		o.custom_minimum_size.x = 0
		o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		(o.get_parent().get_child(0) as Control).visible = false


func _suited(col: Node, text: String) -> void:
	if not Game.garage_ok:
		return
	var v := Ui.vbox(Ui.card(col), Ui.SPACE_S)
	Ui.para(v, text, Ui.SIZE_BODY)
	var cars := GridContainer.new()
	cars.columns = 4
	cars.add_theme_constant_override("h_separation", Ui.SPACE_M)
	cars.add_theme_constant_override("v_separation", Ui.SPACE_S)
	v.add_child(cars)
	for c: Array in SUITED[mode]:
		var b := Ui.icon_button(cars, "car", c[1], func() -> void: _take(c[0]))
		b.disabled = Game.garage.SetupId(Game.garage.Preset(c[0])) == String(Game.garage_info.get("setup_id", ""))


func _take(id: String) -> void:
	var err := Game.use_preset(id)
	if err != "":
		Game.toast("Not changed: " + err, 4.0, Ui.BAD)
		return
	_focus = ""
	on_return()
	focus_first.call_deferred()


func _drift_best(col: Node, id: String) -> void:
	var runs := DriftScores.best(DriftScores.key("vale_pad" if id == "vale" else id, Conditions.weather(), Game.car_key_of(Game.garage_selection)))
	if not runs.is_empty():
		Ui.label(col, "Best here: %d points, widest %d°, longest drift %.1f s" % [int(runs[0].points), int(runs[0].angle_deg), float(runs[0].longest_s)], Ui.SIZE_BODY, Ui.BEST)


func on_return() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	build()
