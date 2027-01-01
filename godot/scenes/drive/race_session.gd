class_name RaceSession
extends Node
## A race against other cars on a British circuit (ADR-062): the grid, the start lights, the rivals' cars and sound, the
## order on screen and the result. The race itself, and who drives how, is sim/Race through RaceGrid.

const RaceGridScript := preload("res://godot/scripts/race/RaceGrid.cs")
const RESULTS := "user://race_results.json"
const DRIVER_MOVES := 18.0              ## [m] the arms of a rival nearer than this follow the steering
const KEEP := 200                     ## results kept
const CAR_SETS := {"cup": ["cup_spec"], "road": ["road_stock", "road_fast", "road_track_day"], "seven": ["seven_stock", "seven_track", "seven_cup"],
	"mini": ["mini_club"], "gti": ["gti_club"], "hatch": ["gti_club", "mini_club", "gti_street"], "coupe": ["s15_street", "mustang_street", "s15_road", "mustang_road"], "rally": ["escort_tarmac", "evo_street"], "gt3": ["gt3_cup"],
	"seven_road": ["seven_stock"], "seven_cup": ["seven_cup"],
	"street_fast": ["evo_street", "mustang_street"]}
const PAINTS := ["#b3202a", "#1f4fa3", "#e2b714", "#2c7a46", "#e6e7e8", "#d9691e", "#5b2c83", "#1c1d20", "#3fa7c4", "#8b9096", "#7a1f35", "#c9d64a"]

var drive: DriveScene
var grid: Node
var rows: Array = []                   ## the last table, best first
var place := 1
var over_shown := false
var auto := false                      ## the computer drives the player's car as well (dev option --race-auto)
var sets: Array[Dictionary] = []       ## tyres the player can change to
var _setup: Dictionary
var _rivals: Array = []                ## per grid place: null for the player, else {sim, car, state, sound}
var _panel: RacePanel
var _clock := 0.0
var _lights := -1
var _regrip := 0.0
var _finish_wait := 0.0
var _line: StartLine
var _green := 0.0
var _ruled := 0                        ## decisions of the stewards seen so far
var _flag: FlagPanel
var _marshals: FlagMarshals = null
var _sped := false
var counts := true                     ## false once the debug menu changed the race: not kept with the results


func _init(scene: DriveScene) -> void:
	drive = scene
	name = "RaceSession"


## What was chosen for this race: the player's settings, or a round of a series.
static func choice() -> Dictionary:
	if not Game.race_setup.is_empty():
		return Game.race_setup
	var c := {}
	for k: String in GameSettings.DEFAULTS.race:
		c[k] = Game.settings.get_value("race", k)
	return c


## What a kind of race may do its own way (TougeSession): the choices, and the road.
func pick_setup() -> Dictionary:
	return choice()


func prepare_grid(seed_: int) -> bool:
	return grid.Prepare(drive._circuit.csv, int(_setup.laps), seed_, 60.0 * float(_setup.get("minutes", 0.0)))


## While loading: racing line, rivals' cars. Needs the player's sim and the circuit's obstacles.
func build() -> bool:
	_setup = pick_setup()
	var seed_ := int(_setup.get("seed", Time.get_ticks_msec()))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	grid = RaceGridScript.new()
	grid.name = "RaceGrid"
	add_child(grid)
	drive._progress(0.78, "Racing line")
	await get_tree().process_frame
	if not prepare_grid(seed_):
		return false
	AiChoice.prepare(grid, String(_setup.level))
	var count := clampi(int(_setup.rivals), 1, 19) + 1
	var at: int = int(_setup.start) if not (_setup.start is String) else {"front": 0, "middle": count / 2}.get(String(_setup.start), count - 1)
	var names: Array = Array(RaceGridScript.Names())
	var order: Array = _setup.get("grid", [])        # a series gives [name, talent] per rival, quickest first
	if order.is_empty():
		for k in count - 1:
			order.append([names[k % names.size()], lerpf(1.0, -1.0, float(k) / maxf(count - 2, 1)) * 0.8 + rng.randf_range(-0.2, 0.2)])
	sets = Game.garage.TyreSets(Game.garage_selection) if Game.garage_ok and drive.weather != null else ([] as Array[Dictionary])
	var r := 0
	for k in count:
		if k == at:
			_rivals.append(null)
			grid.Add(drive.sim, "You", Game.car_title(Game.garage_selection), "", 0.0, sets)
			continue
		drive._progress(0.78 + 0.12 * k / count, "Cars on the grid: %d of %d" % [k + 1, count])
		await get_tree().process_frame
		var d: Array = order[r % order.size()]
		if not _add_rival(String(d[0]), float(d[1]), r, rng):
			return false
		r += 1
	if drive.effects != null:
		drive.effects.Others = grid
		drive.effects.Skip = _rivals.find(null)
	_panel = RacePanel.new()
	drive.hud._root.add_child(_panel)
	_line = drive.dressing.start if drive.dressing != null else null
	_flag = FlagPanel.new()
	drive.hud.add_top_widget(_flag)
	if drive.dressing != null and not drive.dressing is StageDressing:
		_marshals = FlagMarshals.new()
		add_child(_marshals)
		_marshals.build(drive.track, drive.dressing)
	return true


func _add_rival(who: String, talent: float, n: int, rng: RandomNumberGenerator) -> bool:
	var sel := rival_selection(String(_setup.cars), n)
	var sim: Node = drive.SimAdapter.new()
	sim.Substeps = RaceGridScript.RivalSteps()
	if not sim.Setup():
		return false
	add_child(sim)
	var w := Conditions.row(drive.weather.id if drive.weather != null else "dry")
	sim.SetWeather(drive.weather.start_wet if drive.weather != null else 0.0, w.air_c, "off")
	sim.SetWearRate(PitStop.wear_rate() if drive.weather != null else 0.0)
	if drive.weather != null and drive.weather.changes and drive._circuit.has("sketch"):
		sim.SetDryLine(drive._circuit.csv)
	if drive.weather != null and drive._circuit.has("sketch"):
		DriveWeather.puddles_to(sim, drive.weather.id, drive._circuit.csv)
	if not sim.UseRoad(drive._circuit.csv):
		return false
	var err: String = Game.garage.ApplyTo(sim, sel) if Game.garage_ok else ""
	if err != "":
		push_error("Rival's car: " + err)
		return false
	var look: Dictionary = Game.garage.Look(sel) if Game.garage_ok else {"road": false, "parts": {}}
	var parts: Dictionary = look.get("parts", {})
	sim.SetTyres(String(parts.get("tyre", "")), String(parts.get("tyre_rear", "")))
	if not drive._selftest or _setup.has("fuel_rate"):                # the same tank and thirst as the player's car
		sim.FitTank(Game.car_key_of(sel), PitStop.option_litres(sel), PitStop.rate())
	sim.Obstacles = drive.dressing_obstacles
	look["paint"] = _setup.get("paint", PAINTS[n % PAINTS.size()])
	var car: Mx5Car = drive.CarScene.instantiate()
	add_child(car)
	car.set_look(look)
	car.configure_from_sim(sim)
	car.give_shape(sim)
	car.seat_driver(true, OnFoot.suit_colour(look))
	_lighten(car)
	var far := CarFar.new(car, [Game.car_key_of(sel), look, car.wheel_radius])
	var sound := RivalSound.new()
	sound.open_exhaust = drive.open_exhaust(look)
	sound.engine = drive.engine_kind(look)
	car.add_child(sound)
	grid.Add(sim, who, Game.car_title(sel), String(_setup.level), talent + rng.randf_range(-0.02, 0.02), Game.garage.TyreSets(sel) if drive.weather != null else ([] as Array[Dictionary]))
	_rivals.append({"sim": sim, "car": car, "state": VehicleState.new(), "sound": sound, "far": far})
	return true


## Small parts of a rival are not drawn when far off. The whole car gives way to its simple version (CarFar).
static func _lighten(car: Node) -> void:
	for m: GeometryInstance3D in car.find_children("*", "GeometryInstance3D", true, false):
		if m.get_aabb().size.length() < 0.8:
			m.visibility_range_end = 15.0


## Garage selection of rival n: the player's own build, or a car of the chosen kind.
static func rival_selection(kind: String, n: int) -> Dictionary:
	if not Game.garage_ok:
		return {}
	if kind.begins_with("preset:"):
		return Game.garage.Preset(kind.trim_prefix("preset:"))
	if kind == "same" or not (CAR_SETS.has(kind) or kind == "mixed"):
		return Game.garage_selection.duplicate(true)
	var ids: Array = CAR_SETS[kind] if kind != "mixed" else (CAR_SETS.cup + CAR_SETS.seven)
	return Game.garage.Preset(ids[n % ids.size()])


## Everyone to the grid, lights on. A restart needs a new race: the drive scene is loaded again for that.
func start() -> void:
	var at: Array = grid.PlayerPlace()
	drive.spawner._place_yaw(at[0], at[1])
	grid.ToGrid()
	for k in sets.size():                 # everyone starts on the tyres that suit the road
		if k > 0 and grid.TyresOf(grid.Player) == String(sets[k].id):
			drive.pit.fit_set(k)
			drive.hud.show_message("%s fitted for the start" % String(sets[k].title), 4.0)
	if auto:
		grid.DrivePlayer(String(_setup.level))
	_lights = -1
	_refresh()


## Before the player's car moves: held until the lights go out, and after the flag nothing is held.
## Changing weather reaches the rivals too.
func set_wetness(w: float, line := -1.0) -> void:
	for r: Variant in _rivals:       # null = the player's place
		if r != null:
			r.sim.SetWetness(w, line if line >= 0.0 else w)


func hold_car(c: VehicleControls) -> void:
	if not grid.Racing:
		c.brake = 1.0


func step(delta: float) -> void:
	grid.PlayerInPits = drive.pit != null and drive.pit.in_lane
	grid.Step()
	if grid.RestartDue:
		_restart()
	_tell_rulings()
	if grid.Player >= 0 and not grid.PlayerFinished:
		_watch_limits()
	_regrip += delta
	if _regrip > 0.25:
		_regrip = 0.0
		grid.Regrip()
	var on: int = grid.LightsOn
	if on != _lights:
		if _line != null:
			_line.set_lights(on)
		if on > _lights and on > 0 and drive.sound != null:
			drive.sound.Beep(660.0, 0.15)
		if on == 0 and grid.Racing:
			drive.hud.show_message("GO", 1.2, 110)
			if drive.sound != null:
				drive.sound.Beep(1320.0, 0.6)
		elif on > 0:
			drive.hud.show_message("●  ".repeat(on).strip_edges(), 1.4, 60)
		_lights = on
	if grid.PlayerFinished if grid.Player >= 0 else grid.Over:
		_finish_wait += delta
		if _finish_wait > 4.0 + float(grid.PlayerPenalty) and not over_shown and not drive._selftest:
			_finish()


## After a red flag: everyone back to the grid in the order of the race, and the lights again.
func _restart() -> void:
	if grid.Player >= 0:
		if drive.pit.service_left > 0.0:       # what the crew had begun is done by then
			drive.pit._service(drive.pit.service_left)
		var at: Array = grid.PlayerRestartPlace()
		drive.spawner._place_yaw(at[0], at[1], false)
	grid.Restart()
	_lights = -1
	_refresh()


## Tells the player what the stewards decided, if it is about the player.
func _tell_rulings() -> void:
	while _ruled < grid.RulingCount:
		var text := ruling_text(grid.RulingAt(_ruled))
		_ruled += 1
		if text != "":
			drive.hud.show_message(text, 4.0, 32)


## r: see RaceGrid.RulingAt. Empty when it is between other drivers.
static func ruling_text(r: Array) -> String:
	var secs := int(r[3])
	if r[4]:
		return "%s ran into you: %s" % [r[1], "%d second penalty" % secs if secs > 0 else "warned"]
	if not r[2]:
		return ""
	match String(r[0]):
		"cut":
			return "Corner cut: %d seconds added" % secs if secs > 0 else "Corner cut: warning %d of %d" % [int(r[6]), RaceGridScript.FreeCuts()]
		"contact":
			return "You ran into %s: %s" % [r[5], "%d seconds added" % secs if secs > 0 else "warning. The next one costs time"]
	return "Too fast in the pits: %d seconds added" % secs


## Watches the player's speed in the pits.
func _watch_limits() -> void:
	if drive.pit != null:
		if drive.pit.in_lane and drive.pit.speeding > 0.3:
			_sped = true
		elif _sped and not drive.pit.in_lane:
			_sped = false
			grid.PitSpeeding()


func draw(alpha: float, delta: float) -> void:
	var eye := get_viewport().get_camera_3d()
	var here := drive.display_state.position
	for k in _rivals.size():
		if _rivals[k] == null:
			if auto:
				grid.Draw(k, drive.display_state, alpha)
				drive.car_visual.apply_state(drive.display_state)
			continue
		var r: Dictionary = _rivals[k]
		grid.Draw(k, r.state, alpha)
		var car: Mx5Car = r.car
		drive.seat.settle_simply(car, r.state)
		car.apply_state(r.state)
		car.set_brake(grid.BrakeOf(k))
		(r.far as CarFar).choose(eye)
		if here.distance_squared_to((r.state as VehicleState).position) < DRIVER_MOVES * DRIVER_MOVES:
			car.set_pedals(0.0, grid.BrakeOf(k), grid.ThrottleOf(k), 0.0)
			car.move_driver(r.state, delta)
		(r.sound as RivalSound).update(r.state, here.distance_to((r.state as VehicleState).position), grid.ThrottleOf(k))
	if _marshals != null:
		_marshals.wave(delta)
	_clock -= delta
	if _clock <= 0.0:
		_clock = 0.25
		_refresh()
		var dark := drive.day != null and (drive.day.dark > 0.4 or drive.weather.rain > 0.3)
		for r: Variant in _rivals:
			if r != null:
				(r.car as Mx5Car).set_lamps(dark)


func _refresh() -> void:
	rows = grid.Table()
	for k in rows.size():
		if rows[k].player:
			place = k + 1
	_panel.show_rows(rows, place, grid.Laps, grid.Racing, grid.LeftS)
	_flag.show_flag(grid.PlayerFlag)
	if _marshals != null:
		_marshals.refresh(grid)
	var dots := PackedVector2Array()
	for k in _rivals.size():
		if _rivals[k] != null:
			var p: Vector3 = grid.PositionOf(k)
			dots.append(Vector2(p.x, p.z))
	drive.hud.minimap.set_rivals(dots)


## The flag for the player: cars still out keep the order they have.
func _finish() -> void:
	over_shown = true
	_refresh()
	var mine: float = grid.PlayerSkill
	var learnt: bool = grid.Player >= 0 and counts and mine >= 0.0 and int(grid.PlayerStretches) >= AiChoice.LEAST
	var overall := AiChoice.add_race(mine) if learnt else -1.0
	if not Game.event_run.is_empty():
		MotorEvents.finish_race(self)
		return
	var points_row := rows.map(func(r: Dictionary) -> Dictionary: return {"name": r.name, "car": r.car, "player": r.player, "laps": r.laps, "best": r.best, "finish": r.finish, "gap": r.gap, "laps_down": r.laps_down, "penalty": r.penalty, "skill": r.skill})
	var result := {"date": Time.get_datetime_string_from_system(), "circuit": drive.circuit, "laps": grid.Laps, "level": String(_setup.level),
		"place": place, "cars": rows.size(), "touches": grid.PlayerContacts, "setup": Game.setup_name(), "rows": points_row, "series": String(_setup.get("series", ""))}
	if learnt:
		result["skill"] = mine
		result["skill_overall"] = overall
	if result.series != "" and grid.Player >= 0:
		result["counted"] = RaceSeries.add_result(result.series, int(_setup.round), rows)
	if grid.Player >= 0 and counts:
		save_result(result)
	Game.open_results(result)


static func save_result(result: Dictionary, path := RESULTS) -> void:
	var d := SaveStore.read(path)
	var all: Array = d.get("races", [])
	var short := result.duplicate(true)
	short.erase("rows")
	all.append(short)
	d["races"] = all.slice(maxi(all.size() - KEEP, 0))
	SaveStore.write(path, d)
