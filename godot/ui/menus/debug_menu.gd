class_name DebugMenu
extends MenuScreen
## Debug menu (ADR-081): straight to any track, car, weather, race situation or championship state, without playing up to it.
## In the main menu and the pause menu while Settings > Gameplay has it on. To add a check: one more button in its tab here,
## and what it does in DebugTools (the drive that is running) or DebugCareer (the championships).

const MODES := [["drive", "Free drive"], ["time_trial", "Time trial"], ["race", "Race"], ["rally", "Rally stage"], ["drift", "Drift"], ["touge", "Touge battle"]]
const PLACES := [[1, "1st"], [2, "2nd"], [3, "3rd"], [4, "4th"], [99, "Last"]]
const LABEL_W := 200.0

static var tab := ""
## What the "Go to" tab was left on.
static var pick := {"mode": "drive", "map": "vale", "stage": 0, "car": "", "weather": "", "time": "", "laps": 3, "rivals": 7, "level": "medium", "start": "back"}
static var season := {"id": "road_club", "round": 1, "place": 1}

var _note: Label
var _busy := false


## The entry in the main and pause menus.
static func add_button(parent: Node) -> void:
	if bool(Game.settings.get_value("gameplay", "debug_menu")):
		Ui.menu_button(parent, "Debug menu", func() -> void: Game.push_screen(DebugMenu.new()))


## [id, title] of the tabs that make sense now.
func tabs() -> Array:
	var out := [["go", "Go to"]]
	if Game.drive != null:
		if Game.drive.race != null:
			out.append(["race", "This race"])
		if Game.drive.sim != null:
			out.append(["now", "Car and weather"])
	out.append(["career", "Championships"])
	return out


func build() -> void:
	_first = null
	var ids: Array = tabs().map(func(t: Array) -> String: return t[0])
	if tab not in ids:
		tab = "race" if "race" in ids else ids[0]
	var col := page("debug")
	Ui.title(col, "Debug menu", "Jump straight to what you want to check. Drives changed from here are not saved in your records.")
	PlacePicker.tab_row(col, tabs(), tab, _show)
	var edge := MarginContainer.new()        # room for the ring round the chosen control
	edge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side: String in ["left", "top", "right", "bottom"]:
		edge.add_theme_constant_override("margin_" + side, 6)
	Ui.scroll(col, 420).add_child(edge)
	var body := Ui.vbox(edge)
	call("_" + tab, body)
	var foot := Ui.hbox(col, 16)
	foot.alignment = BoxContainer.ALIGNMENT_BEGIN
	back_button(foot)
	_note = Ui.label(foot, "", 20, Ui.ACCENT)
	_note.size_flags_vertical = Control.SIZE_SHRINK_CENTER


func _show(id: String) -> void:
	tab = id
	again()


## Builds the screen again; focus: the text of the control to choose, else the tab's first one.
func again(focus := "") -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	build()
	for c: Control in find_children("*", "BaseButton", true, false):
		if focus != "" and (c.name == focus or c.get("text") == focus):
			_first = c
	focus_first()


func on_return() -> void:
	again()


## LB / RB.
func switch_tab(step: int) -> void:
	if _busy:
		return
	var ids: Array = tabs().map(func(t: Array) -> String: return t[0])
	_show(ids[posmod(ids.find(tab) + step, ids.size())])


func back() -> void:
	if _busy:                               # B stops skipping ahead; the race goes on from there
		DebugTools.of(Game.drive).skipping = false
		return
	super.back()


func _group(parent: Node, title: String, note := "") -> HFlowContainer:
	Ui.section(parent, title)
	if note != "":
		Ui.para(parent, note, 18)
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 12)
	f.add_theme_constant_override("v_separation", 12)
	parent.add_child(f)
	return f


## A button that does something and goes back to driving.
func _act(parent: Node, text: String, what: Callable) -> Button:
	var b := Ui.button(parent, text, func() -> void:
		if _busy:
			return
		what.call()
		Game.close_pause(), 230)
	if _first == null:
		_first = b
	return b


func _pick_row(parent: Node, text: String, items: Array, from: Dictionary, key: String, rebuild := false) -> void:
	var o := Ui.option_row(parent, text, items, from[key], func(v: Variant) -> void:
		from[key] = v
		if rebuild:
			again.call_deferred("pick_" + key), LABEL_W)
	o.name = "pick_" + key
	if o.selected >= 0 and items[o.selected][0] != from[key]:   # what was picked is not in this list
		from[key] = items[o.selected][0]


# ------------------------------------------------------------------- go to --

static func maps(mode: String) -> Array:
	var uk: Array = UkCircuits.ids().map(func(id: String) -> Array: return [id, String(UkCircuits.card(id).title)])
	match mode:
		"race":
			return uk
		"drive":
			return Game.MAPS.map(func(m: Dictionary) -> Array: return [m.id, m.title]) + uk
		"touge":
			return UkStages.ids("touge").map(func(id: String) -> Array: return [id, String(UkStages.card(id).title)])
		"drift":
			return [["vale", "Vale round pad"]] + UkCircuits.drift_places() + maps("touge") + uk
	return [["vale", "Vale custom circuit"]] + uk


## "" = the car in use, "saved" = the player's own, else a ready-made build.
static func cars() -> Array:
	var out := [["", "In use: %s" % Game.setup_name()], ["saved", "My own saved car"]]
	if Game.garage_ok:
		for p: Dictionary in Game.garage.Presets():
			out.append([p.id, String(p.title)])
	return out


func _go(body: Node) -> void:
	_first = Ui.primary(Ui.button(body, "Go", go, 260))
	_first.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_pick_row(body, "Kind of drive", MODES, pick, "mode", true)
	if pick.mode == "rally":
		_pick_row(body, "Stage", range(Courses.STAGES.size()).map(func(k: int) -> Array: return [k, Courses.STAGES[k].title]), pick, "stage")
	else:
		_pick_row(body, "Track", maps(pick.mode), pick, "map")
	pick.car = ""
	_pick_row(body, "Car", cars(), pick, "car")
	pick.weather = Conditions.weather()
	_pick_row(body, "Weather", Conditions._titles(Conditions.WEATHER), pick, "weather")
	pick.time = Conditions.pick("time", Conditions.TIMES)
	_pick_row(body, "Time of day", Conditions._titles(Conditions.TIMES), pick, "time")
	if pick.mode == "race":
		_pick_row(body, "Laps", SessionScreen.LAPS, pick, "laps")
		_pick_row(body, "Other cars", SessionScreen.RIVALS, pick, "rivals")
		_pick_row(body, "How good they are", Array(RaceSession.RaceGridScript.Levels()), pick, "level")
		_pick_row(body, "Start", SessionScreen.STARTS, pick, "start")
	Ui.para(body, "The car is only for now: your own saved car and builds stay as they are.", 18)
	var g := _group(body, "Cutscenes")
	Ui.button(g, "Opening scene", Game.replay_opening, 230)
	if Game.drive != null and Game.drive.speed == null:
		_act(g, "Show this map", MapIntro.play.bind(Game.drive))


func go() -> void:
	use_car(pick.car)
	Game.settings.set_value("conditions", "weather", pick.weather)
	Game.settings.set_value("conditions", "time", pick.time)
	if pick.mode == "race":
		Game.start_race(pick.map, {"laps": pick.laps, "rivals": pick.rivals, "level": pick.level, "start": pick.start, "cars": "same"})
		return
	if pick.mode == "touge":
		Game.start_touge(pick.map)
		return
	if pick.mode == "rally":
		Courses.stage = int(pick.stage)
	Game.start_drive("vale" if pick.mode == "rally" else String(pick.map), pick.mode)


## Puts a car in use without saving it.
static func use_car(id: String) -> void:
	if id == "" or not Game.garage_ok:
		return
	if id == "saved":
		Game._load_garage_current()
		return
	var sel: Dictionary = Game.garage.Preset(id)
	Game.garage_selection = sel
	Game.garage_info = Game.garage.Evaluate(sel)


# --------------------------------------------------------------- this race --

func _race(body: Node) -> void:
	var t := DebugTools.of(Game.drive)
	var race: RaceSession = Game.drive.race
	var over: bool = race.over_shown or race.grid.PlayerPlaced()
	if over:
		Ui.para(body, "This race is over.", 20, Ui.WARN)
		_act(body, "Start it again", Game.restart_session).size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		return
	var g := _group(body, "Move the race on")
	_act(g, "Skip the start lights", t.skip_lights).disabled = race.grid.Racing
	if race.grid.Racing:
		_first = null
	var skip := Ui.button(g, "Skip one lap ahead", _skip.bind(1), 230)
	if _first == null:
		_first = skip
	Ui.button(g, "Skip to the last lap", _skip.bind(999), 230)
	_act(g, "Make this the last lap", t.last_lap)
	_act(g, "Take the wheel back" if race.auto else "Let the computer drive", func() -> void: t.computer_drives(not race.auto))
	g = _group(body, "Finish now", "Ends the race and shows the result. In a championship the place counts, so you can see what it opens.")
	for p: Array in PLACES:
		var b := Ui.button(g, String(p[1]), func() -> void:
			if not _busy:
				t.finish(int(p[0])), 110)
		b.name = "finish_%d" % int(p[0])
	g = _group(body, "Flags", "Shown for %d seconds. The red flag really stops the race." % int(DebugTools.FLAG_S))
	for kind: int in FlagLook.WORDS:
		_act(g, String(FlagLook.WORDS[kind][0]), t.flag.bind(kind))
	g = _group(body, "Other cars")
	_act(g, "Car ahead breaks down", t.park_car_ahead)
	_act(g, "Car ahead goes to the pits", t.send_car_ahead_to_pits)
	g = _group(body, "Penalties", "The first ones are warnings, as in a real race. Choose again for the seconds.")
	_act(g, "I cut a corner", t.stewards.bind("cut"))
	_act(g, "I caused a crash", t.stewards.bind("contact"))
	_act(g, "Somebody hit me", t.stewards.bind("hit"))
	_act(g, "Too fast in the pits", t.stewards.bind("pitspeed"))


func _skip(laps: int) -> void:
	if _busy:
		return
	_busy = true
	await DebugTools.of(Game.drive).skip_laps(laps, func(text: String) -> void: _note.text = text + "   (Back stops it)")
	_busy = false
	Game.close_pause()


# --------------------------------------------------------- car and weather --

func _now(body: Node) -> void:
	var d: DriveScene = Game.drive
	var t := DebugTools.of(d)
	var g := _group(body, "Car")
	if d.pit.lane != null:
		var b := Ui.button(g, "Pit stop", func() -> void:
			Game.close_pause()
			t.pit_stop(), 230)
		_first = b
	_act(g, "Nearly empty tank", t.low_fuel).disabled = not d.sim.HasFuel
	_act(g, "Worn-out tyres", t.worn_tyres)
	_act(g, "Physics numbers on screen", d.hud.toggle_debug)
	if d.tape != null and not d.on_foot.active and d.tape.LengthS >= DroneReplay.LEAST_S:
		Ui.button(g, "Drone replay", d.start_replay, 230)
		Ui.button(g, "Photo mode", d.start_replay.bind(true), 230)
	_act(g, "Get out of the car, or in", d.on_foot.press).disabled = d.on_foot.forbidden() != "" or (d.on_foot.active and not d.on_foot.near_car())
	if d.race == null and not d.teleport_targets().is_empty():
		Ui.button(g, "Teleport", func() -> void: Game.push_screen(TeleportMenu.new()), 230)
	g = _group(body, "Crashes", "Does nothing while crash damage is off in Settings > Gameplay.")
	for what: Array in [["front", "Crush the front"], ["side", "Dent the left side"], ["rear", "Dent the rear"], ["wheel", "Bend a front wheel"], ["roll", "Roll the car over"], ["repair", "Repair everything"]]:
		_act(g, what[1], t.crash.bind(what[0])).disabled = not d.sim.CanBreak
	if d.day == null or d.weather == null:
		return
	g = _group(body, "Time of day")
	for id: String in Conditions.TIMES:
		_act(g, Conditions.TIMES[id].title, t.set_time.bind(id))
	if d.weather.heat != null:
		g = _group(body, "Road temperature", "In the sun %.0f °C, in the shade %.0f °C, air %.0f °C. It works on the tyres when tyre temperature is on." % [d.weather.heat.SunC, d.weather.heat.ShadeC, d.weather.heat.AirC])
		_act(g, "20 degrees hotter", t.shift_road.bind(20.0))
		_act(g, "20 degrees colder", t.shift_road.bind(-20.0))
	if d.weather.changes:
		g = _group(body, "Weather now")
		_act(g, "Make it rain", func() -> void: _weather(t, true))
		_act(g, "Dry the road", func() -> void: _weather(t, false))
		_act(g, "Change in 15 seconds", t.hurry_weather)
	g = _group(body, "Load again with other weather", "The changing ones can then be switched between rain and dry from here.")
	for id: String in Conditions.ORDER:
		Ui.button(g, Conditions.WEATHER[id].title, func() -> void:
			Game.settings.set_value("conditions", "weather", id)
			Game.restart_session(), 230)


func _weather(t: DebugTools, rain: bool) -> void:
	if not t.run_weather(rain):
		Game.toast("The weather did not get that far", 3.0, Ui.WARN)


# ----------------------------------------------------------- championships --

func _career(body: Node) -> void:
	if DebugCareer.testing():
		Ui.para(body, "You are on test progress. Your real progress is kept safe until you put it back.", 20, Ui.WARN)
		_first = Ui.button(body, "Put my real progress back", func() -> void:
			if DebugCareer.put_back():
				again()
				_note.text = "Your real progress is back"
			else:
				_note.text = "That did not work. Nothing was changed", 320)
		_first.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_pick_row(body, "Championship", RaceSeries.all().map(func(s: Dictionary) -> Array: return [s.id, "%s (%s)" % [s.title, Career.status(s.id)]]), season, "id", true)
	var rounds: Array = RaceSeries.of(season.id).rounds
	_pick_row(body, "Round", range(rounds.size()).map(func(k: int) -> Array: return [k + 1, "%d: %s" % [k + 1, RaceSeries.round_title(RaceSeries.of(season.id), k)]]), season, "round")
	_pick_row(body, "My place so far", PLACES, season, "place")
	if _first == null:
		_first = find_child("pick_id", true, false)
	var g := _group(body, "Go there", "Rounds before it are filled in with that place.")
	Ui.button(g, "Drive this round", drive_round, 230)
	Ui.button(g, "Finish the season in that place", func() -> void:
		DebugCareer.fill(season.id, DebugCareer.rounds(season.id), int(season.place))
		_see(), 330)
	g = _group(body, "Unlocks")
	Ui.button(g, "Open every championship", func() -> void: _changed(DebugCareer.open_all, "Everything is open"), 300)
	Ui.button(g, "Start as a new player", func() -> void: _changed(DebugCareer.lock_all, "Only the first championships are open"), 300)
	if Game.drive == null:
		Ui.button(g, "See the career screen", func() -> void: Game.push_screen(CareerScreen.new()), 300)


func _changed(what: Callable, text: String) -> void:
	what.call()
	again()
	_note.text = text


## The season's own screen; from a drive that is only possible through the main menu.
func _see() -> void:
	SeriesScreen.chosen = season.id
	if Game.drive == null:
		Game.push_screen(SeriesScreen.new())
	else:
		Game.goto_main_menu([CareerScreen, SeriesScreen])


func drive_round() -> void:
	DebugCareer.fill(season.id, int(season.round) - 1, int(season.place))
	if not RaceSeries.car_fits(season.id):
		use_car(RaceSeries.preset(season.id))
	RaceSeries.start(season.id)
