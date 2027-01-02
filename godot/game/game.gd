extends Node
## Autoload "Game": the game flow around the drive scene.
##
##   main menu (main_menu.tscn) -> map select -> loading screen -> driving (drive_test.tscn)
##   driving -> pause menu (resume, restart, reset, teleport, garage, settings, main menu)
##
## Owns what must outlive a scene change: the player settings (GameSettings), the
## force-feedback node (one device owner for the whole run, so every menu
## transition and pause fades the wheel: ForceFeedback sends nothing unless the
## sim ticks, and Paused is set on every menu/pause/load), the garage bridge and
## the current garage selection, the menu stack and toasts.
##
## Self-test (`-- --selftest`): flow checks here (screens build, settings and
## garage round trips), then the drive scene's own self-test via the loading screen.

signal settings_changed
signal touge_finished(result: Dictionary)   ## a touge battle has ended: see TougeSession.go_on
signal event_finished(result: Dictionary)   ## a motorsport event has ended: see MotorEvents

const MENU_SCENE := "res://godot/scenes/main_menu.tscn"
const GARAGE_SCENE := "res://godot/scenes/garage/garage.tscn"
const DRIVE_SCENE := "res://godot/scenes/drive_test.tscn"
const OWN_MODES := ["race", "drift", "event"]   ## modes a British circuit can be driven in besides timed laps
const GARAGE_CURRENT := "user://garage_current.json"
const COLOURS := "user://car_colours.json"
const FfbScript := preload("res://godot/scripts/ffb/ForceFeedback.cs")
const GarageBridgeScript := preload("res://godot/scripts/garage/GarageBridge.cs")
const WorldPreloadScript := preload("res://godot/scripts/track/WorldPreload.cs")
const VALE_WORLD := "res://track/geometry/vale_pg_v1.json"
## Map cards for the map select screen. "tt": has a time-trial course.
const MAPS := [
	{"id": "vale", "title": "Vale Proving Ground", "tt": true,
		"desc": "Open proving ground: 173 roads, banked bowl, Long Mile, Beacon Hill route, round pad, town loop, scrubland trails and the time-trial circuit. Loads in about 5 s."},
	{"id": "mini", "title": "Mini test track", "tt": false,
		"desc": "675 m test loop with a flat test pad. Quick to load; the self-test runs here."},
	{"id": "custom", "title": "Custom circuit", "tt": false,
		"desc": "The owner's 5.3 km circuit on its own, draped on the real terrain (1 m LIDAR)."},
]

var settings: GameSettings
var ffb: Node = null            ## ForceFeedback (C#), lives for the whole run
var garage: Node = null         ## GarageBridge (C#)
var garage_ok := false
var garage_selection: Dictionary = {}   ## applied selection {base, mode, options}
var colours := {}   ## car key (Mx5Car.CAR_KEYS) -> {paint, rims: "#rrggbb", livery: a Mx5Car.LIVERIES name, design}, "" = standard; per car, looks only
var garage_info: Dictionary = {}        ## GarageBridge.Evaluate(garage_selection)
var map_id := "vale"
var mode := "drive"             ## "drive" | "time_trial" | "rally"
var _speed_test := {}           ## {short, quit} while a speed test waits for the map
var selftest := false
var _open_next: Array = []             ## screens wanted on top of the main menu
var race_setup := {}                  ## the race to run; {} = as chosen in the race menu
var event_run := {}                   ## {id, extra} of the motorsport event being driven, else {}
var drive: Node = null          ## the drive scene while driving
var paused := false
var updates := Updates.new()  ## a newer version on GitHub, offered in the main menu
var in_my_garage := false       ## the garage scene is open (GarageRoom)
var _controllers := {}          ## joypad id -> name: the name is gone once a device is unplugged
var flow_failures := PackedStringArray()

var _ui: CanvasLayer
var _toast_box: VBoxContainer
var _stack: Array[Control] = []
var loading: Control = null
var _shot_seq := 0


func _init() -> void:
	for k: String in Mx5Car.CAR_KEYS:
		colours[k] = {"paint": "", "rims": "", "livery": "", "design": []}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	selftest = "--selftest" in OS.get_cmdline_user_args()
	if not FileAccess.file_exists(DataPath.at("res://VERSION")):
		# Usually the program was started from inside the zip, or moved out of its folder.
		push_error("Game data not found in " + DataPath.root())
		OS.alert("The game's data folder is missing.\n\nUnzip the whole download first, then start the game from that folder. Keep the program and the 'data' folder together.\n\nLooked in: " + DataPath.root(), "MX-5 Racing")
		OS.kill(OS.get_process_id())
		return
	settings = GameSettings.load_from("user://settings_selftest.json" if selftest else GameSettings.PATH, not selftest)
	if not selftest:
		ControlsStore.apply_keybinds()
	ffb = FfbScript.new()
	ffb.name = "ForceFeedback"
	ffb.Paused = true
	add_child(ffb)
	garage = GarageBridgeScript.new()
	garage.name = "GarageBridge"
	add_child(garage)
	garage_ok = garage.Load()
	if garage_ok:
		_load_garage_current()
	Input.joy_connection_changed.connect(_on_controller_changed)
	add_child(PadMenus.new())   # before the screens, so a screen that is reading a button gets it first
	_ui = CanvasLayer.new()
	_ui.layer = 20
	add_child(_ui)
	var toasts := CanvasLayer.new()
	toasts.layer = 30
	add_child(toasts)
	_toast_box = VBoxContainer.new()
	_toast_box.theme = Ui.theme()
	_toast_box.alignment = BoxContainer.ALIGNMENT_END
	_toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_box.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_toast_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_toast_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_toast_box.position -= Vector2(24, 24)
	toasts.add_child(_toast_box)
	add_child(FpsCounter.new())
	add_child(updates)
	if not selftest and OS.get_cmdline_user_args().is_empty():   # a player's run, not a test
		add_child(SlowWatch.new())
		if Updates.possible():
			updates.look.call_deferred()
	if not selftest:
		settings.apply_graphics.call_deferred(get_viewport())


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if drive != null and not paused and loading == null and bool(settings.get_value("gameplay", "auto_pause")) and not selftest \
				and not drive.speed_test_running():
			open_pause()
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		if ffb != null:
			ffb.Paused = true


func _input(event: InputEvent) -> void:
	if _stack.is_empty() or loading != null:
		return
	if event.is_action_pressed(&"ui_cancel") and not event.is_echo():
		var top: Control = _stack.back()
		if top.has_method("back"):
			top.back()
		else:
			pop_screen()
		get_viewport().set_input_as_handled()


# ------------------------------------------------------------------ screens --

func push_screen(c: Control) -> Control:
	if not _stack.is_empty():
		_stack.back().visible = false
	_stack.append(c)
	_ui.add_child(c)
	if c.has_method("focus_first"):
		c.focus_first.call_deferred()
	return c


func pop_screen() -> void:
	if _stack.is_empty():
		return
	var c: Control = _stack.pop_back()
	c.queue_free()
	if not _stack.is_empty():
		var top: Control = _stack.back()
		top.visible = true
		if top.has_method("on_return"):
			top.on_return()
		if top.has_method("focus_first"):
			top.focus_first.call_deferred()
	elif drive != null and paused:
		close_pause()


## From the side menu: the main menu with this page on top of it. No page: the main menu itself.
func open_page(make: Callable) -> void:
	if _stack.size() > 1 and _stack.back().has_method("leave") and not _stack.back().leave():
		return
	while _stack.size() > 1:
		(_stack.pop_back() as Control).queue_free()
	if make.is_valid():
		var c: Control = make.call()
		if c != null:                        # null: it opened something else itself, such as the garage
			push_screen(c)
	elif not _stack.is_empty():
		var home: Control = _stack.back()
		home.visible = true
		if home.has_method("on_return"):
			home.on_return()
		home.focus_first.call_deferred()


func clear_screens() -> void:
	for c in _stack:
		c.queue_free()
	_stack.clear()


func menu_open() -> bool:
	return not _stack.is_empty() or loading != null


func top_screen() -> Control:
	return null if _stack.is_empty() else _stack.back()


## Called by main_menu.tscn when it is ready. scene: where the opening scene can play.
func on_menu_scene_ready(scene: Node3D = null) -> void:
	drive = null
	paused = false
	in_my_garage = false
	ffb.Paused = true
	clear_screens()
	if selftest:
		run_flow_selftest.call_deferred()
		return
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--soak="):         # dev: many maps in a row, for leaks (soak.gd)
			push_screen(MainMenu.new())
			if not has_node("Soak"):
				var soak := Soak.new()
				soak.name = "Soak"
				add_child(soak)
				soak.run.call_deferred(a.trim_prefix("--soak="))
			return
		if a.begins_with("--mods-shots="):   # menus only, no driving
			push_screen(MainMenu.new())
			run_ui_shots.call_deferred(a.trim_prefix("--mods-shots="), true)
			return
		if a.begins_with("--garage-shots="):   # dev: pictures of the garage, then quit
			open_my_garage.call_deferred()
			return
		if a.begins_with("--ui-shots="):
			push_screen(MainMenu.new())
			run_ui_shots.call_deferred(a.trim_prefix("--ui-shots="))
			return
	for a in args:   # `-- --speed-test[=short]`: run it, print the result and quit
		if a == "--speed-test" or a.begins_with("--speed-test="):
			start_speed_test(a == "--speed-test=short", true)
			return
	# Dev options that drive straight away (no menus): see drive_test.gd.
	for a in args:
		for p: String in ["--perf", "--shot=", "--shot-still=", "--spawn=", "--spawn-s=", "--circuit=", "--topcam=", "--tt", "--rally", "--drive", "--event=", "--camera="]:
			if a.begins_with("--event="):
				MotorEvents.start(a.trim_prefix("--event="))
				return
			if a.begins_with(p):
				var map := "vale"
				for b in args:
					if b.begins_with("--circuit="):
						map = b.trim_prefix("--circuit=")
				start_drive(map, "race" if "--race" in args else ("drift" if "--drift" in args else "touge" if "--touge" in args else ("rally" if "--rally" in args else ("time_trial" if "--tt" in args else "drive"))))
				return
	if scene != null and _open_next.is_empty() and Opening.due():
		Opening.start(scene, _show_menu)
		return
	_show_menu()


func _show_menu() -> void:
	push_screen(MainMenu.new())
	for screen: GDScript in _open_next:
		push_screen(screen.new())
	_open_next = []


## open: screens (classes) to put on top of the main menu once it is there.
func goto_main_menu(open: Array = []) -> void:
	_open_next = open
	ffb.Paused = true
	if drive != null and drive.has_method("set_paused"):
		drive.set_paused(true)
	drive = null
	paused = false
	clear_screens()
	get_tree().change_scene_to_file(MENU_SCENE)


## Debug menu: the scene from the start of the game once more.
func replay_opening() -> void:
	Opening.again()
	goto_main_menu()


func quit_game() -> void:
	ffb.Paused = true
	if drive != null and drive.has_method("set_paused"):
		drive.set_paused(true)
	await get_tree().create_timer(0.15).timeout   # let the wheel's fade reach zero before closing
	get_tree().quit()


## The garage with the player's cars, from a menu. Returns null: it is a scene of its own, not a page.
func open_my_garage() -> Control:
	if not garage_ok:
		toast("The parts data did not load: " + String(garage.LoadError), 4.0, Ui.BAD)
		return null
	ffb.Paused = true
	clear_screens()
	in_my_garage = true
	get_tree().change_scene_to_file(GARAGE_SCENE)
	return null


## Called by garage.tscn when it is ready.
func on_garage_ready(room: GarageRoom) -> void:
	drive = null
	paused = false
	push_screen(GarageScreen.new(room))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--garage-shots="):
			GarageShots.run(room, a.trim_prefix("--garage-shots="))


# ------------------------------------------------------------------ driving --

## A race on a British circuit. setup: {} = the choices of the race menu, else a round of a series.
func start_race(circuit: String, setup := {}) -> void:
	if setup.is_empty() and not selftest:
		settings.save()
	start_drive(circuit, "race")
	race_setup = setup


## A touge battle on a mountain pass. setup: {} = the choices of its menu, else any of {rival, first, car}.
func start_touge(road: String, setup := {}) -> void:
	start_drive(road, "touge")
	race_setup = setup


func finish_touge(result: Dictionary) -> void:
	touge_finished.emit(result)
	if selftest or drive == null or loading != null:
		return
	clear_screens()
	paused = true
	drive.set_paused(true)
	push_screen(TougeResults.new(result))


## A motorsport event has ended; its session has saved the result.
func finish_event(result: Dictionary) -> void:
	event_finished.emit(result)
	if selftest or drive == null or loading != null:
		return
	clear_screens()
	paused = true
	drive.set_paused(true)
	push_screen(EventResults.new(result))


## The race is over for the player.
func open_results(result: Dictionary) -> void:
	if drive == null or loading != null:
		return
	clear_screens()
	paused = true
	drive.set_paused(true)
	push_screen(RaceResults.new(result))


## A stage of a rally season is over.
func open_rally_results(result: Dictionary) -> void:
	if drive == null or loading != null:
		return
	clear_screens()
	paused = true
	drive.set_paused(true)
	push_screen(RallyResults.new(result))


func start_drive(map: String, drive_mode: String, event := {}) -> void:
	in_my_garage = false
	_speed_test = {}
	race_setup = {}
	event_run = event
	map_id = map
	mode = drive_mode if map == "vale" else UkStages.mode_for(map, drive_mode) if UkStages.has(map) else ((drive_mode if drive_mode in OWN_MODES else "time_trial") if UkCircuits.has(map) else "drive")   # a British circuit always times its laps
	ffb.Paused = true
	if drive != null and drive.has_method("set_paused"):
		drive.set_paused(true)
	drive = null
	paused = false
	clear_screens()
	if loading != null:
		loading.queue_free()
	loading = LoadingScreen.new()
	loading.setup(_map_card(map))
	_ui.add_child(loading)
	_load_and_go(map)


## Loads the Vale map as for a normal drive, then runs the speed test (godot/scenes/drive/speed_test.gd).
func start_speed_test(short := false, quit_after := false) -> void:
	start_drive("vale", "drive")
	_speed_test = {"short": short, "quit": quit_after}


## True while a speed test has been asked for and the map is still loading.
func speed_test_waiting() -> bool:
	return not _speed_test.is_empty()


func _map_card(map: String) -> Dictionary:
	for m: Dictionary in MAPS:
		if m.id == map:
			return m
	var uk := UkCircuits.card(map)
	if uk.is_empty():
		uk = UkStages.card(map)
	return uk if not uk.is_empty() else MAPS[0]


func _load_and_go(map: String) -> void:
	var l: LoadingScreen = loading
	l.set_progress(0.02, "Reading the map")
	await get_tree().process_frame
	await get_tree().process_frame
	if map == "vale":
		var world: Variant = JSON.parse_string(FileAccess.get_file_as_string(DataPath.at(VALE_WORLD)))
		var ground := "res://" + String((world as Dictionary).get("ground", "")) if world is Dictionary else ""
		var t0 := Time.get_ticks_msec()
		var th := Thread.new()
		th.start(func() -> String: return WorldPreloadScript.Preload(ground))
		while th.is_alive():
			var e := (Time.get_ticks_msec() - t0) / 1000.0
			l.set_progress(0.04 + 0.5 * minf(e / 4.6, 0.97), "Drive surface (1 m heightfield, 19 MB)  %.1f s" % e)
			await get_tree().process_frame
		var err: String = th.wait_to_finish()
		if err != "":
			l.set_progress(0.55, "Drive surface failed: " + err)
			push_error("Loading: " + err)
		print("LOAD drive surface %.2f s" % ((Time.get_ticks_msec() - t0) / 1000.0))
	elif MyTracks.has(map):
		MyTracks.csv(map)
		var making := Thread.new()
		making.start(func() -> String: return MyTracks.make_ground(map))
		while making.is_alive():
			l.set_progress(0.2, "Making the land and scenery")
			await get_tree().process_frame
		making.wait_to_finish()
	l.set_progress(0.56, "Building the scene")
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().change_scene_to_file(DRIVE_SCENE)


## Called by the drive scene during its set-up: f = 0..1 of its own steps.
func report_loading(f: float, text: String) -> void:
	if loading != null:
		(loading as LoadingScreen).set_progress(0.56 + 0.44 * clampf(f, 0.0, 1.0), text)


## Called by the drive scene when it is ready to drive.
func drive_ready(scene: Node) -> void:
	drive = scene
	paused = false
	if loading != null:
		var l := loading
		loading = null
		(l as LoadingScreen).finish()
	ffb.Paused = false
	if not _speed_test.is_empty():
		drive.start_speed_test.call_deferred(_speed_test.short, _speed_test.quit)
		_speed_test = {}


func restart_session() -> void:
	var again := race_setup
	MapIntro.skip_next = true
	start_drive(map_id, mode, event_run)
	race_setup = again


# -------------------------------------------------------------------- pause --

func toggle_pause() -> void:
	if paused:
		close_pause()
	else:
		open_pause()


func open_pause() -> void:
	if drive == null or loading != null:
		return
	if drive.intro != null:               # the window lost the focus during the map's intro
		drive.intro.stop()
	if drive.replay != null:            # the drive stands still already
		drive.replay.hold()
		return
	paused = true
	drive.set_paused(true)
	if _stack.is_empty():
		push_screen(PauseMenu.new())


func close_pause() -> void:
	clear_screens()
	paused = false
	if drive != null:
		drive.set_paused(false)


## Parts and paint screen from the menu (context "menu") or from driving ("drive").
func open_garage(context: String) -> void:
	if context == "drive":
		if drive == null:
			return
		paused = true
		drive.set_paused(true)
	push_screen(ModsScreen.new(context))


## The car stopped in a pit box.
func open_pit() -> void:
	if drive == null or loading != null or not _stack.is_empty():
		return
	paused = true
	drive.set_paused(true)
	push_screen(PitScreen.new())


# ------------------------------------------------------------------- garage --

func _load_garage_current() -> void:
	var sel: Dictionary = {}
	if not selftest:
		sel = SaveStore.read(GARAGE_CURRENT)
	if sel.is_empty():
		sel = garage.DefaultSelection("cup_2026", "cup")
	var info: Dictionary = garage.Evaluate(sel)
	if not bool(info.get("ok", false)):
		push_warning("Saved garage selection refused (%s); using Cup-spec" % [info.get("errors", [])])
		sel = garage.DefaultSelection("cup_2026", "cup")
		info = garage.Evaluate(sel)
	garage_selection = sel
	garage_info = info
	for a in OS.get_cmdline_user_args():   # dev: `-- --car=seven_track` uses a ready-made build for this run, nothing saved
		if a.begins_with("--car="):
			var built: Dictionary = garage.Preset(a.trim_prefix("--car="))
			var got: Dictionary = garage.Evaluate(built)
			if bool(got.get("ok", false)):
				garage_selection = built
				garage_info = got
	if not selftest:
		var c := SaveStore.read(COLOURS)
		for k: String in colours:
			colours[k].design = CarDesign.clean((c.get(k, {}) as Dictionary).get("design", []) if c.get(k, {}) is Dictionary else [])
			for f: String in ["paint", "rims", "livery"]:
				var v := String((c.get(k, {}) as Dictionary).get(f, "")) if c.get(k, {}) is Dictionary else ""
				colours[k][f] = v if (v in Mx5Car.LIVERIES if f == "livery" else Color.html_is_valid(v)) else ""


## Makes sel the car for the next (or current) drive. Returns "" or why not.
func set_garage_selection(sel: Dictionary) -> String:
	var info: Dictionary = garage.Evaluate(sel)
	if not bool(info.get("ok", false)):
		return " ".join(PackedStringArray(info.get("errors", [])))
	garage_selection = sel.duplicate(true)
	garage_info = info
	if not selftest:
		SaveStore.write(GARAGE_CURRENT, sel)
	return ""


## What the car model shows (Mx5Car.set_look) for a selection; default: the car in use.
func car_look(sel := {}, cols := {}) -> Dictionary:
	if not garage_ok:
		return {"road": false, "parts": {}}
	var l: Dictionary = garage.Look(garage_selection if sel.is_empty() else sel)
	l.merge((colours if cols.is_empty() else cols)[Mx5Car.car_key(l)])
	return l


func set_colours(c: Dictionary) -> void:
	colours = c.duplicate(true)
	if selftest:
		return
	SaveStore.write(COLOURS, colours)


## Puts a ready-made build in use from a menu. A car that was never saved is kept as a build of its own first.
## Returns "" or why not.
func use_preset(id: String) -> String:
	var err := keep_unsaved_car()
	if err == "":
		err = set_garage_selection(garage.Preset(id))
	if err == "":
		toast("Car ready: " + setup_name(), 4.0)
	return err


## Saves the car in use as a build if it has no name yet, before another takes its place. Returns "" or why not.
func keep_unsaved_car() -> String:
	if selftest or not setup_name().begins_with("Unsaved "):
		return ""
	var kept: String = garage.FreeBuildName("My build")
	var e: String = garage.SaveSetup(kept, garage_selection)
	if e != "":
		return "Your unsaved car could not be kept: " + e
	toast("Your other car is saved as " + kept, 4.0)
	return ""


## Names of the cars for menus, by car key.
const CAR_TITLES := {"seven": "Caterham Seven 420R", "road": "Road car", "cup": "Cup race car", "mini": "Mini Cooper S", "gti": "Peugeot 205 GTI", "escort": "Ford Escort RS1800", "evo": "Lancer Evolution VI",
	"s15": "Nissan Silvia S15", "mustang": "Ford Mustang GT", "gt3": "Porsche 911 GT3 Cup", "single": "Hill climb single-seater", "sr5": "Sodi SR5 hire kart", "dmax": "DMAX race kart",
	"mx5_na": "Mazda MX-5 NA", "mx5_nb": "Mazda MX-5 NB", "mx5_nc": "Mazda MX-5 NC",
	"mx5_na94": "Mazda MX-5 NA 1994", "mx5_nb01": "Mazda MX-5 NB 2001", "mx5_nc09": "Mazda MX-5 NC 2009", "mx5_nc13": "Mazda MX-5 NC 2013", "s13": "Nissan Silvia S13", "s14": "Nissan Silvia S14", "s14k": "Nissan Silvia S14 1996"}


## Which car a selection is: a Mx5Car.CAR_KEYS name (the colour sets).
static func car_key_of(sel: Dictionary) -> String:
	var b := String(sel.get("base", ""))
	if b in Mx5Car.RANGE_KEYS:
		return b
	return "seven" if b.begins_with("caterham") else ("road" if b.begins_with("road") else "cup")


## The car's name for menus; with_rules adds the race car's rule set.
static func car_title(sel: Dictionary, with_rules := false) -> String:
	if car_key_of(sel) != "cup":
		return CAR_TITLES[car_key_of(sel)] + {"road_nd1_2016": " 2016", "road_nd3_2024": " 2024"}.get(sel.get("base", ""), "")
	return "Cup race car" if not with_rules else ("Cup race car, race rules" if String(sel.get("mode", "")) == "cup" else "Cup race car, open class")


func setup_name() -> String:
	if not garage_ok:
		return "base"
	var id := String(garage_info.get("setup_id", "base"))
	var n: String = garage.NameForSetupId(id)
	if n != id:
		return n
	# Not saved under a name: say what it is. The end of the id keeps two such builds apart in the records.
	return "Unsaved %s build %s" % [{"road": "road car", "cup": "race car", "seven": "Seven"}.get(car_key_of(garage_selection), car_title(garage_selection)), id.right(4)]


# ------------------------------------------------------------- QoL helpers --

## A wheel, pad or pedal set was plugged in or dropped out. Losing one while driving pauses the game.
func _on_controller_changed(id: int, connected: bool) -> void:
	if selftest:
		return
	if connected:
		_controllers[id] = Input.get_joy_name(id)
		toast("Connected: %s" % _controllers[id], 4.0)
		return
	toast("Disconnected: %s" % _controllers.get(id, "a controller"), 8.0, Ui.WARN)
	_controllers.erase(id)
	if drive != null and not paused and loading == null and not drive.speed_test_running():
		open_pause()


## A save that failed or had to be recovered is always said on screen.
func _process(_delta: float) -> void:
	if not SaveStore.notices.is_empty() and _toast_box != null:
		var n := SaveStore.notices
		SaveStore.notices = PackedStringArray()
		for line: String in n:
			toast(line, 8.0, Ui.WARN)


func toast(text: String, seconds := 2.5, color := Ui.TEXT) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Ui.box(Color(0.08, 0.09, 0.11, 0.92), 6, 16, Ui.ACCENT.darkened(0.2)))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := Ui.label(p, text, 18, color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_box.add_child(p)
	print("TOAST " + text)
	var tw := p.create_tween()
	tw.tween_interval(seconds)
	tw.tween_property(p, "modulate:a", 0.0, 0.4)
	tw.tween_callback(p.queue_free)


## Saves the window to user://screenshots/ (or `path`) and shows a toast. Returns the file path.
func screenshot(path := "") -> String:
	if path == "":
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://screenshots"))
		_shot_seq += 1
		path = "user://screenshots/mx5_%s_%02d.png" % [Time.get_datetime_string_from_system(false, false).replace(":", "").replace("-", ""), _shot_seq]
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(path)
	toast("Screenshot saved: " + ProjectSettings.globalize_path(path).get_file())
	return ProjectSettings.globalize_path(path)


func save_settings() -> void:
	if settings.save():
		toast("Settings saved")
	settings_changed.emit()


# ---------------------------------------------------------------- self-test --

func flow_check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		flow_failures.append(what)


## Headless flow checks, then the drive scene's self-test through the loading screen.
func run_flow_selftest() -> void:
	if DriveSelftest.part() in ["race", "debug"]:
		start_race("uk_knockhill", DriveSelftestRace.SETUP)
		return
	if DriveSelftest.part() == "touge":
		start_touge("tg_rokko_down", TougeSelftest.SETUP)
		return
	if DriveSelftest.part().begins_with("event:"):
		MotorEvents.start(DriveSelftest.part().trim_prefix("event:"))
		if not race_setup.is_empty() and "--full" not in OS.get_cmdline_user_args():
			for k: String in EventsSelftest.SHORT_RACE:
				if race_setup.has(k):
					race_setup[k] = EventsSelftest.SHORT_RACE[k]
		return
	if DriveSelftest.part() in ["drift", "replay"]:
		set_garage_selection(garage.Preset("drift_starter"))
		start_drive("vale", "drift")
		return
	if DriveSelftest.part() == "ghosts":
		start_drive("vale", "time_trial")
		return
	if DriveSelftest.part() == "docks":
		set_garage_selection(garage.Preset("drift_starter"))
		start_drive("dr_midnight_docks", "drift")
		return
	if DriveSelftest.part() in ["vale", "rally", "builder"] or DriveSelftest.part().begins_with("stages"):   # one part only: no menu checks
		start_drive("mini", "drive")
		return
	flow_check(Ui.theme() != null, "flow: UI theme builds")
	flow_check(garage.DataRoot == DataPath.root() and FileAccess.file_exists(DataPath.at("res://CREDITS.md")),
		"flow: both data-path helpers agree (%s)" % DataPath.root())
	# Settings round trip on a self-test file.
	var p := "user://settings_selftest.json"
	var s := GameSettings.load_from(p, false)
	s.data.units = "mph"
	s.set_value("hud", "minimap", false)
	s.set_key("camera_next", KEY_C)
	s.save()
	var s2 := GameSettings.load_from(p)
	flow_check(s2.mph() and not s2.hud_on("minimap") and s2.key("camera_next") == KEY_C and s2.key("pause") == KEY_ESCAPE,
		"flow: settings save/load round trip (units, HUD item, key; missing keys default)")
	flow_check(absf(s2.speed_value(44.704) - 100.0) < 1e-6 and absf(settings.speed_value(10.0) - 36.0) < 1e-6,
		"flow: speed display 44.704 m/s = 100 mph, 10 m/s = 36 km/h")
	SaveStore.remove(p)
	settings = GameSettings.load_from(p, false)
	# Controls store: a rebind round trip on a self-test copy.
	var cp := "user://controls_selftest.json"
	var cs := ControlsStore.open(cp)
	cs.set_device_binding("wheel", "throttle", {"type": "joy_axis", "device": -1, "index": 4, "min": 1.0, "max": -1.0, "deadzone": 0.05, "curve": 1.0})
	cs.set_command_binding("wheel", "restart_lap", {"type": "joy_button", "device": -1, "index": 5})
	cs.save()
	var cfg := ControlsConfig.load_file(cp)
	var tb: Array[InputBinding] = cfg.profiles["wheel"].bindings(&"throttle")
	flow_check(cfg.problems.is_empty() and tb[0].index == 4 and cfg.profiles["wheel"].command_bindings(&"restart_lap").size() == 1,
		"flow: controls rebind saves a config the mapper loads (%s)" % [cfg.problems])
	SaveStore.remove(cp)
	# Garage bridge.
	flow_check(garage_ok, "flow: garage data loads (%s)" % garage.LoadError)
	if garage_ok:
		var base: Dictionary = garage.DefaultSelection("cup_2026", "cup")
		var ev: Dictionary = garage.Evaluate(base)
		flow_check(ev.ok and ev.badge == "CUP-SPEC" and ev.hud_flag == "", "flow: garage Cup-spec evaluates (%s, '%s')" % [ev.get("badge"), ev.get("hud_flag")])
		var cats: Array = garage.Categories("cup_2026", "cup")
		flow_check(cats.size() >= 4, "flow: garage lists %d Cup categories" % cats.size())
		var light: Dictionary = base.duplicate(true)
		light.options["fuel"] = "minus30l"
		var ev2: Dictionary = garage.Evaluate(light)
		flow_check(not ev2.ok and (ev2.errors as Array).size() > 0, "flow: Cup car under minimum weight refused: %s" % [ev2.get("errors")])
		var soft: Dictionary = base.duplicate(true)
		soft.options["front_arb"] = "soft"
		var ev3: Dictionary = garage.Evaluate(soft)
		flow_check(ev3.ok and ev3.modified and String(ev3.hud_flag).begins_with("MODIFIED") and ev3.setup_id != ev.setup_id,
			"flow: soft front ARB is a modified setup ('%s', %s)" % [ev3.get("hud_flag"), ev3.get("setup_id")])
		flow_check(garage.SetupId(soft) == ev3.setup_id, "flow: setup id is stable")
	# Every screen builds.
	var used: Dictionary = garage_selection.duplicate(true)
	push_screen(KartScreen.new())
	flow_check(KartScreen.is_kart(garage_selection) and not Session.find("kart", Session.place("kart")).is_empty(), "flow: the go-karts page brings a kart")
	clear_screens()
	push_screen(SessionScreen.new("drive"))
	flow_check(garage_selection == used, "flow: and the car from before comes back")
	clear_screens()
	for c: Control in [MainMenu.new(), SessionScreen.new("drive"), SessionScreen.new("time_trial"), SessionScreen.new("rally"), SessionScreen.new("race"), AiScreen.new(), PlacePicker.new("drive"), PlacePicker.new("rally"), CarPicker.new(), WeatherPicker.new(), SetupScreen.new("menu"), CareerScreen.new(), SeriesScreen.new(), SessionScreen.new("drift"), TougeScreen.new(), TougeResults.new({"road": "tg_rokko_down", "rival": "hayase", "gaps": [1.2, -0.4], "verdict": 1, "lead_first": false}), EventsScreen.new(), SettingsScreen.new(), ModsScreen.new("menu"),
			ResultsScreen.new("user://time_trials_selftest_flow.json"), LeaderboardScreen.new("", "user://time_trials_selftest_flow.json"), CreditsScreen.new()]:
		push_screen(c)
		await get_tree().process_frame
		flow_check(c.is_inside_tree() and c.get_child_count() > 0, "flow: %s screen builds" % c.get_script().get_global_name())
	clear_screens()
	if garage_ok:
		await _selftest_mods()
	_selftest_results_file()
	_selftest_saves()
	await get_tree().process_frame
	# On to the drive scene's self-test through the loading screen.
	start_drive("mini", "drive")


## Mods screen: every tab, fit and remove, reasons, build files (in the self-test's own file), leaving with changes.
func _selftest_mods() -> void:
	DirAccess.remove_absolute(garage.SetupsPath)
	var m: ModsScreen = push_screen(ModsScreen.new("menu"))
	for i in ModsScreen.TABS.size():
		m._tab = i
		m.refresh()
		await get_tree().process_frame
		flow_check(m._body.get_child_count() > 0, "mods: %s tab builds" % ModsScreen.TABS[i])
	var road: Dictionary = garage.DefaultSelection("road_nd2_club", "open")
	var parts := {}
	for s: Dictionary in garage.ModShelves(road):
		for it: Dictionary in s.items:
			parts[it.id] = it
	flow_check(parts.size() > 25 and parts["suspension.koni_gts"].state == "available", "mods: road car lists %d parts" % parts.size())
	var fitted: Dictionary = garage.Fit(road, "springs", "suspension.koni_gts")
	flow_check(garage.SetupId(fitted) != garage.SetupId(road) and garage.SetupId(garage.Unfit(fitted, "springs")) == garage.SetupId(road), "mods: fit and remove gives the standard car back")
	var stopped := 0
	for s: Dictionary in garage.ModShelves(garage.DefaultSelection("cup_2026", "cup")):
		for it: Dictionary in s.items:
			if it.state in ["blocked", "locked"]:
				stopped += 1 if (it.reasons as Array).size() > 0 else -1000
	flow_check(stopped > 5, "mods: %d parts say why they cannot be fitted under race rules" % stopped)
	var free: String = garage.FreeBuildName("Test")
	flow_check(garage.SaveSetup(free, fitted) == "" and garage.RenameBuild(free, "Test renamed") == "" and garage.RenameBuild("Test renamed", "") != ""
		and garage.Builds().any(func(b: Dictionary) -> bool: return b.name == "Test renamed" and b.ok) and garage.DeleteSetup("Test renamed"), "mods: save, rename and delete a build")
	m._sel = fitted
	m._tab = 0
	m.refresh()
	flow_check(bool(m._view.car.look.road) and m._view.car.look.drop_front < 0.0, "mods: the 3D car shows the road car, lowered by the coilovers")
	m._sel = garage.Fit(fitted, "rear_wing", "aerodynamics.apr_gtc200")
	m._colours.road.paint = "#123f8c"
	m.refresh()
	flow_check(m._view.car.look.parts.has("rear_wing") and m._view.car.look.paint == "#123f8c" and is_equal_approx(m._view.car.wheel_centre_global(0).y, m._view.car.wheel_radius), "mods: wing and paint show, wheels stay on the ground")
	m._sel = garage.Preset("seven_track")
	m.refresh()
	var seven := m._view.car
	flow_check(seven.is_seven() and seven.look.car == "seven" and is_equal_approx(seven.wheel_radius, 0.288) and is_equal_approx(seven.wheel_centre_global(0).y, 0.288)
		and is_equal_approx(seven.wheel_centre_global(3).z - seven.wheel_centre_global(1).z, 2.225), "mods: the Seven shows on its own 15 in wheels and 2.225 m wheelbase")
	var shared := 0
	var own := 0
	for s: Dictionary in garage.ModShelves(garage.DefaultSelection("caterham_420r", "open")):
		for it: Dictionary in s.items:
			own += 1 if String(it.id).contains("seven") else 0
			shared += 1 if not String(it.id).contains("seven") else 0
	flow_check(own >= 45 and shared == 0, "mods: the Seven lists only its own parts (%d, %d from the MX-5)" % [own, shared])
	for i in ModsScreen.TABS.size():
		m._tab = i
		m.refresh()
		await get_tree().process_frame
		flow_check(m._body.get_child_count() > 0, "mods: %s tab builds for the Seven" % ModsScreen.TABS[i])
	m._sel = garage.DefaultSelection("cup_2026", "cup")
	m.refresh()
	flow_check(not m._view.car.is_seven() and is_equal_approx(m._view.car.wheel_centre_global(3).z - m._view.car.wheel_centre_global(1).z, 2.310), "mods: back to the MX-5")
	m._sel = fitted
	m.back()
	await get_tree().process_frame
	flow_check(top_screen() == m and m._asking, "mods: leaving with changes asks first")
	clear_screens()
	DirAccess.remove_absolute(garage.SetupsPath)


## Results screen data: delete a lap from a self-test log.
func _selftest_results_file() -> void:
	var p := "user://time_trials_selftest_flow.json"
	var data := {"version": 1, "courses": {"c": {"laps": [
		{"lap_time_s": 100.0, "sector_times_s": [30.0, 40.0, 30.0], "date": "2026-12-19T10:00:00", "unix_time": 1, "setup_id": "base", "physics": TimeTrial.physics_version(), "valid": true, "invalid_reason": ""},
		{"lap_time_s": 99.0, "sector_times_s": [31.0, 38.0, 30.0], "date": "2026-12-19T10:02:00", "unix_time": 2, "setup_id": "base", "physics": TimeTrial.physics_version(), "valid": true, "invalid_reason": ""},
		{"lap_time_s": 95.0, "sector_times_s": [29.0], "date": "2026-12-19T10:04:00", "unix_time": 3, "setup_id": "base", "physics": TimeTrial.physics_version(), "valid": false, "invalid_reason": "reset"}]}}}
	var f := FileAccess.open(p, FileAccess.WRITE)
	f.store_string(JSON.stringify(data))
	f.close()
	flow_check(is_equal_approx(TimeTrial.theoretical_best("c", p), 98.0), "flow: theoretical best = sum of best sectors (98.000)")
	flow_check(TimeTrial.delete_lap("c", 1, p) and TimeTrial.laps("c", p).size() == 2 and float(TimeTrial.best_lap("c", p).lap_time_s) == 100.0,
		"flow: delete lap removes it from the log")
	data.courses.c.laps[1].setup_id = garage.SetupId(garage.DefaultSelection("caterham_420r", "open"))
	data.courses.c.laps.append({"lap_time_s": 120.0, "sector_times_s": [40.0, 40.0, 40.0], "setup_id": garage.SetupId(garage.DefaultSelection("road_nd2_club", "open")), "physics": TimeTrial.physics_version(), "valid": true, "invalid_reason": ""})
	SaveStore.write(p, data, "")
	var by_car := ["cup", "seven", "road", ""].map(func(k: String) -> float: return float(TimeTrial.best_times(p, k).get("c", 0.0)))
	flow_check(by_car == [100.0, 99.0, 120.0, 99.0] and is_equal_approx(TimeTrial.theoretical_best("c", p, "seven"), 99.0), "flow: each car has its own best lap and sectors %s" % [by_car])
	var trial := TimeTrial.new(LapTimer.new(TrackGeometry.new()), "c", p)
	trial.set_setup(data.courses.c.laps[1].setup_id, "x")
	flow_check(trial.best_lap_time == 99.0, "flow: changing the car changes the best lap to beat")
	data.courses.c.laps.append({"lap_time_s": 50.0, "sector_times_s": [10.0, 20.0, 20.0], "unix_time": 9, "setup_id": "base", "valid": true, "invalid_reason": ""})   # as 0.3.3 saved it
	SaveStore.write(p, data, "")
	var rows := Leaderboard.rows("c", p, "cup")
	flow_check(float(TimeTrial.best_lap("c", p, "cup").lap_time_s) == 100.0 and rows.size() == 2 and not rows[0].older and rows[0].place == 1 and rows[1].older and rows[1].place == 0
		and TimeTrial.laps("c", p).size() == 5, "flow: a lap from older physics is kept and listed, but not ranked")
	SaveStore.remove(p)


## Saves survive a damaged file, and a deliberate delete stays deleted.
func _selftest_saves() -> void:
	var p := "user://save_selftest.json"
	SaveStore.remove(p)
	flow_check(SaveStore.read(p).is_empty() and SaveStore.write(p, {"n": 1}) and SaveStore.write(p, {"n": 2}), "saves: two versions written")
	var f := FileAccess.open(p, FileAccess.WRITE)
	f.store_string("{ \"n\": 3, cut off")
	f.close()
	var before := SaveStore.notices.size()
	flow_check(int(SaveStore.read(p).get("n", 0)) == 1 and SaveStore.notices.size() == before + 1, "saves: a damaged file falls back to the last good copy and says so")
	flow_check(SaveStore.write(p, {"n": 4}) and int(SaveStore.read(p).n) == 4 and int(SaveStore.read(p + ".bak").n) == 1,
		"saves: a damaged file never replaces the good copy")
	SaveStore.remove(p)
	flow_check(not SaveStore.exists(p) and FileAccess.file_exists(p + ".damaged"), "saves: a deleted file stays deleted, the damaged one is kept")
	SaveStore.notices.resize(before)
	SaveStore.remove(p + ".damaged")


# ------------------------------------------------------------ UI screenshots --

## Dev: `-- --ui-shots=C:/dir` takes a screenshot of every screen (menus, settings tabs,
## garage, records, loading, HUD, pause, teleport, in-drive garage) and quits. Needs a window.
## The records screen uses a separate demo log (user://time_trials_uishots.json, labelled DEMO).
func _mods_shots(shot: Callable) -> void:
	DirAccess.remove_absolute(garage.SetupsPath)
	garage.SaveSetup("Sunday car", garage.Fit(garage.DefaultSelection("road_nd2_club", "open"), "springs", "suspension.koni_gts"))
	var m: ModsScreen = push_screen(ModsScreen.new("menu"))
	await shot.call("05_mods_parts_standard")
	m._sel = garage.Fit(garage.DefaultSelection("road_nd2_club", "open"), "wheels", "wheels.kogeki_17x8")
	m._shelf = "suspension"
	m.refresh("part/springs/suspension.koni_gts")
	await get_tree().create_timer(1.0).timeout
	await shot.call("06_mods_parts_road")
	m._sel = garage.Fit(garage.Fit(garage.Preset("road_fast"), "front_splitter", "aerodynamics.verus_splitter"), "bonnet", "chassis.carbon_bonnet")
	m._colours.road.paint = "#123f8c"
	m._shelf = "aerodynamics"
	m.refresh("part/rear_wing/aerodynamics.apr_gtc200")
	await get_tree().create_timer(1.0).timeout
	await shot.call("06b_mods_wing")
	m._colours.road.rims = "#6b451f"
	m._shelf = "wheels"
	m.refresh("part/wheels/wheels.kogeki_17x8")
	await get_tree().create_timer(1.0).timeout
	await shot.call("06c_mods_wheels")
	var road_sel: Dictionary = m._sel
	m._sel = garage.DefaultSelection("caterham_420r", "open")
	m._shelf = "suspension"
	m.refresh("part/springs/suspension.seven_track")
	await get_tree().create_timer(1.0).timeout
	await shot.call("06e_mods_seven")
	for v: Array in [["g_engine", "seven_620", "engine", "engine/engine.seven_620"], ["h_tyres", "seven_stock", "tyres", "tyre/tyres.seven_zzr"], ["i_body", "seven_620", "chassis", "nosecone/chassis.seven_carbon_nose"],
			["j_brakes", "seven_cup", "brakes", "brake_front/brakes.seven_vented_front"]]:
		m._sel = garage.Preset(v[1])
		m._shelf = v[2]
		m.refresh("part/" + String(v[3]))
		await get_tree().create_timer(1.0).timeout
		await shot.call("06%s_seven" % v[0])
	m._shelf = "chassis"
	m._tab = 1
	m.refresh("livery/Bare aluminium")
	await get_tree().create_timer(1.0).timeout
	await shot.call("06f_mods_seven_paint")
	m._sel = road_sel
	m._tab = 1
	m.refresh("paint/Blue")
	await get_tree().create_timer(1.0).timeout
	await shot.call("06d_mods_paint")
	m._tab = 0
	m._show_detail = true
	m._sel = garage.WithMode(garage.Preset("drift_starter"), "cup")
	m._shelf = "differential"
	m.refresh("part/differential/differential.plate_lsd_2way")
	await shot.call("07_mods_not_allowed")
	m._sel = garage.Preset("race_open")
	m._tab = 2
	m.refresh("save")
	await shot.call("08b_mods_builds")
	m._sel = garage.Fit(garage.Preset("road_fast"), "engine", "engine.bbr_turbo_stage1_class")
	m._tab = 3
	m.refresh()
	await get_tree().process_frame
	var c: ModsCompare = m._body.get_child(m._body.get_child_count() - 1)
	c._toggle_drive()
	while c._driving:
		await get_tree().process_frame
	await shot.call("08c_mods_compare")
	m.back()
	await shot.call("08d_mods_leave")
	clear_screens()
	DirAccess.remove_absolute(garage.SetupsPath)
	push_screen(MainMenu.new())


func run_ui_shots(dir: String, menus_only := false) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	var shot := func(name: String) -> void:
		await get_tree().create_timer(0.6).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, name])
		print("UI shot " + name)
	await get_tree().create_timer(1.5).timeout
	await shot.call("01_main_menu")
	push_screen(SessionScreen.new("race"))
	await shot.call("01b_race_setup")
	pop_screen()
	var level_was: Variant = settings.get_value("race", "level")
	settings.set_value("race", "level", "adaptive")
	push_screen(AiScreen.new())
	await shot.call("01h_computer_drivers")
	pop_screen()
	settings.set_value("race", "level", level_was)
	push_screen(KartScreen.new())
	await shot.call("01i_karts")
	push_screen(CarPicker.new("kart"))
	await shot.call("01i_karts_pick")
	pop_screen()
	pop_screen()
	KartScreen.give_back()
	var demo_rows: Array = []
	for k in 12:
		demo_rows.append({"name": "You" if k == 3 else RaceSession.RaceGridScript.Names()[k], "car": "DEMO DATA", "player": k == 3, "laps": 5, "skill": 71 - 2 * k, "best": 61.2 + 0.31 * ((k * 5) % 7), "finish": 318.4 + 2.7 * k, "gap": 2.7 * k, "laps_down": 0})
	push_screen(RaceResults.new({"place": 4, "cars": 12, "circuit": "uk_knockhill", "laps": 5, "rows": demo_rows, "skill": 65.0, "skill_overall": 61.0}))
	await shot.call("01c_race_results_demo")
	pop_screen()
	push_screen(CareerScreen.new())
	await shot.call("01g_career")
	pop_screen()
	push_screen(SeriesScreen.new())
	await shot.call("01d_series")
	pop_screen()
	for t: Dictionary in MotorEvents.types():
		EventsScreen.type = t.id
		push_screen(EventsScreen.new())
		await shot.call("01g_events_" + String(t.id))
		pop_screen()
	push_screen(SessionScreen.new("drift"))
	await shot.call("01f_drift")
	pop_screen()
	for x: Array in [["02_free_drive", SessionScreen.new("drive")], ["02b_time_trial", SessionScreen.new("time_trial")], ["02c_rally", SessionScreen.new("rally")], ["02d_touge", TougeScreen.new()], ["02e_touge_result", TougeResults.new({"road": "tg_rokko_down", "rival": "hayase", "gaps": [1.24, -0.41], "verdict": 1, "lead_first": false})], ["03_places", PlacePicker.new("race")],
			["03b_stages", PlacePicker.new("rally")], ["03c_cars", CarPicker.new()], ["03d_weather", WeatherPicker.new()], ["08_setup", SetupScreen.new("menu")]]:
		push_screen(x[1])
		await get_tree().create_timer(1.0).timeout
		await shot.call(x[0])
		pop_screen()
	var ss: SettingsScreen = push_screen(SettingsScreen.new())
	await get_tree().process_frame
	for i in ss._tabs.get_tab_count():
		ss._tabs.current_tab = i
		await shot.call("04_settings_%d_%s" % [i, ss._tabs.get_tab_title(i).to_lower().replace(" ", "_").replace("&", "and")])
	clear_screens()
	push_screen(MainMenu.new())
	await _mods_shots(shot)
	var demo := "user://time_trials_uishots.json"
	var laps: Array = []
	var base_t := [62.41, 71.88, 58.92]
	for k in 7:
		var secs := [base_t[0] + 0.37 * sin(k * 1.7), base_t[1] + 0.52 * cos(k * 1.3), base_t[2] + 0.29 * sin(k * 2.1 + 1)]
		var valid := k != 2 and k != 5
		laps.append({"lap_time_s": snappedf(secs[0] + secs[1] + secs[2], 0.001), "sector_times_s": secs.map(func(x: float) -> float: return snappedf(x, 0.001)),
			"date": "2026-12-19T15:%02d:00" % (10 + k * 4), "unix_time": 1766156000 + k, "setup_id": "base",
			"setup_name": "DEMO DATA (screenshot only)", "physics": TimeTrial.physics_version(), "valid": valid, "invalid_reason": "" if valid else ("off_track" if k == 2 else "reset")})
	var f := FileAccess.open(demo, FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": 1, "courses": {"vale_custom_circuit_v1": {"laps": laps}}}))
	f.close()
	push_screen(ResultsScreen.new(demo))
	await shot.call("09_time_trial_records_demo")
	pop_screen()
	SaveStore.remove(demo)
	push_screen(CreditsScreen.new())
	await shot.call("10_credits")
	pop_screen()
	if menus_only:
		get_tree().quit()
		return
	start_drive("vale", "time_trial")
	for _i in 6:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir + "/11_loading.png")
	while drive == null:
		await get_tree().process_frame
	await get_tree().create_timer(3.0).timeout
	await shot.call("12_hud_time_trial_start_box")
	Input.action_press(&"throttle")
	await get_tree().create_timer(5.0).timeout
	await shot.call("13_hud_driving")
	Input.action_release(&"throttle")
	drive.hud.toggle_debug()
	await shot.call("14_hud_debug_overlay")
	drive.hud.toggle_debug()
	drive.hud.show_lap_panel([["LAP COMPLETE (DEMO PANEL)", 22, Ui.TEXT], ["3:13.210", 44, Ui.TEXT], ["S1 62.41 (+0.12)   S2 71.88 (-0.30)   S3 58.92 (+0.05)", 17, Ui.DIM], ["Setup: Cup-spec (base)", 15, Ui.DIM]], 5.0)
	await shot.call("15_hud_end_of_lap_panel_demo")
	open_pause()
	await shot.call("16_pause_menu")
	push_screen(TeleportMenu.new())
	await shot.call("17_teleport_menu")
	close_pause()
	drive.teleport("bowl")
	await get_tree().create_timer(0.5).timeout
	open_garage("drive")
	await shot.call("18_garage_from_drive")
	close_pause()
	drive.teleport("route:hill_main")
	await get_tree().create_timer(1.5).timeout
	await shot.call("19_hud_hill_route_scenery")
	drive.rig.select(2)
	await get_tree().create_timer(1.0).timeout
	await shot.call("20_chase_scenery")
	print("UI shots done: " + dir)
	get_tree().quit()
