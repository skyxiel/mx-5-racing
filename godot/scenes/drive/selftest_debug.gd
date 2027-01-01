class_name DebugSelftest
extends DriveSelftestBase
## Self-test part "debug": the debug menu's shortcuts, on the race of part "race" (two laps at Knockhill, six cars).

const FILES := {"kept": "user://debug_kept_selftest.json", "series": "user://debug_series_selftest.json", "career": "user://debug_career_selftest.json"}

var t: DebugTools


func run() -> PackedStringArray:
	drive.set_physics_process(false)          # stepped here
	t = DebugTools.of(drive)
	t.set_physics_process(false)
	_check(drive.race != null and t == DebugTools.of(drive), "debug: one set of tools for the drive")
	_championships()
	_steps_race()
	var rep := ReplaySelftest.new(drive)
	drive.add_child(rep)
	_failures.append_array(rep.rivals())
	await _skips()
	_finishes()
	await _menu()
	return _failures


func _go(seconds: float) -> void:
	for k in int(seconds * 240.0):
		drive.race.step(DebugTools.TICK)
		t.step(DebugTools.TICK)


func _speed(k: int) -> float:
	var a: Vector3 = drive.race.grid.PositionOf(k)
	_go(0.25)
	return a.distance_to(drive.race.grid.PositionOf(k)) / 0.25


func _steps_race() -> void:
	var r := drive.race
	_check(r.counts, "debug: an untouched race counts")
	t.skip_lights()
	_check(r.grid.Racing and r.grid.TimeS < 0.1 and r.counts, "debug: through the lights at once (%.2f s)" % r.grid.TimeS)
	for kind: int in FlagLook.WORDS:
		if kind == FlagLook.RED:
			continue
		t.flag(kind)
		_check(r._flag.shown == kind and r._marshals.showing(kind) == r._marshals.posts(), "debug: %s for the player and at every post" % FlagLook.WORDS[kind][0])
	_go(DebugTools.FLAG_S + 0.1)
	_check(int(r.grid.ShownFlag) == -1, "debug: the flag goes away by itself")
	_check(not r.counts, "debug: a changed race is not kept with the results")
	var said := []
	for k in 4:
		t.stewards("cut")
		said.append(RaceSession.ruling_text(r.grid.RulingAt(r.grid.RulingCount - 1)))
	_check(said[0] == "Corner cut: warning 1 of 3" and said[3] == "Corner cut: 5 seconds added" and r.grid.PlayerPenalty == 5.0, "debug: three warnings, then seconds %s" % [said])
	t.stewards("contact")
	_check(r.grid.PlayerPenalty == 5.0, "debug: the first crash is a warning")
	t.stewards("contact")
	t.stewards("pitspeed")
	_check(r.grid.PlayerPenalty == 15.0, "debug: then seconds, and for the pits (%d)" % r.grid.PlayerPenalty)
	t.stewards("hit")
	_check(RaceSession.ruling_text(r.grid.RulingAt(r.grid.RulingCount - 1)).contains("ran into you") and r.grid.PlayerPenalty == 15.0, "debug: another driver is blamed for hitting me")
	t.park_car_ahead()
	var k: int = t._parked
	_go(4.0)
	_check(k >= 0 and r._rivals[k].sim.StateFinite() and _speed(k) < 1.5, "debug: the car ahead stands still")
	_check(int(r.grid.PlayerFlag) in [FlagLook.YELLOW, FlagLook.DOUBLE_YELLOW, FlagLook.RED], "debug: and the real flags come out for it (%d)" % r.grid.PlayerFlag)
	t._parked = -1
	t.flag(FlagLook.RED)
	_check(r.grid.Stopped, "debug: the red flag stops the race")
	t.low_fuel()
	t.worn_tyres()
	_check(not drive.sim.HasFuel or drive.sim.FuelL <= 2.0, "debug: nearly no fuel")


func _skips() -> void:
	var r := drive.race
	var n := 0
	while r.grid.Stopped and n < 240 * 20:
		r.step(DebugTools.TICK)
		n += 1
	var heard := []
	await t.skip_laps(1, func(text: String) -> void: heard.append(text))
	_check(int(t._player_row().laps) == 1 and heard.size() > 0, "debug: the computer drives on to the last lap (%s)" % (heard[-1] if heard.size() > 0 else ""))
	_check(r.auto and int(r.grid.Player) == -1, "debug: it keeps the wheel for a moment")
	_check(drive.current.position.distance_to(r.grid.PositionOf(r._rivals.find(null))) < 2.0, "debug: the scene knows where the car is now")
	_go(DebugTools.HAND_OVER_S + 0.1)
	_check(not r.auto and int(r.grid.Player) == r._rivals.find(null), "debug: then the player drives again")
	_check(drive.sim.StateFinite() and r.grid.Racing, "debug: the race goes on")
	t.last_lap()
	_check(int(r.grid.Laps) == 2, "debug: the last lap stays the last lap")


func _finishes() -> void:
	var r := drive.race
	for p: int in [3, 1, 99]:
		r.grid.FinishNow(p)
		r._refresh()
		_check(r.place == mini(p, 6) and r.rows.all(func(x: Dictionary) -> bool: return float(x.finish) > 0.0), "debug: finished %d of 6" % r.place)
	_check(r.grid.Over and r.grid.PlayerPlaced(), "debug: and the race is over")


func _championships() -> void:
	var was := [DebugCareer.kept, RaceSeries.path, Career.path]
	DebugCareer.kept = FILES.kept
	RaceSeries.path = FILES.series
	Career.path = FILES.career
	for f: String in FILES.values():
		SaveStore.remove(f)
	SaveStore.write(Career.path, {"seven_newcomers": {"best": 5, "seasons": 2}})
	var next := String(Career.above("road_club")[0])
	_check(not Career.is_open(next), "debug: the next championship is locked at first")
	for p: int in [1, 2, 3, 4, 99]:
		DebugCareer.fill("road_club", DebugCareer.rounds("road_club"), p)
		var size := RaceSeries.standings("road_club").size()
		_check(RaceSeries.done("road_club") and RaceSeries.place("road_club") == mini(p, size) and Career.is_open(next) == (p <= 3),
			"debug: a season finished %d of %d, next one %s" % [RaceSeries.place("road_club"), size, "open" if Career.is_open(next) else "locked"])
	DebugCareer.fill("mx5_cup", 4, 2)
	_check(int(RaceSeries.progress("mx5_cup").round) == 4 and int(RaceSeries.setup("mx5_cup").start) == 1, "debug: straight to round 5, second in the table")
	DebugCareer.open_all()
	_check(RaceSeries.all().all(func(s: Dictionary) -> bool: return Career.is_open(s.id)), "debug: every championship open")
	DebugCareer.lock_all()
	_check(not Career.is_open(next) and int(RaceSeries.progress("mx5_cup").round) == 0, "debug: as a new player finds it")
	_check(DebugCareer.testing() and DebugCareer.put_back() and not DebugCareer.testing() and Career.best("seven_newcomers") == 5 and SaveStore.read(RaceSeries.path).is_empty(), "debug: the real progress comes back")
	for f: String in FILES.values():
		SaveStore.remove(f)
	DebugCareer.kept = was[0]
	RaceSeries.path = was[1]
	Career.path = was[2]


## Every tab builds while driving, and every track, car and stage on offer exists.
func _menu() -> void:
	DebugMenu.tab = ""
	var m: DebugMenu = Game.push_screen(DebugMenu.new())
	_check(DebugMenu.tab == "race" and m.tabs().size() == 4, "debug: opens on the race while racing")
	for x: Array in m.tabs():
		m._show(x[0])
		await get_tree().process_frame
		_check(m._first != null and m.is_ancestor_of(m._first), "debug: %s tab builds" % x[1])
	Game.clear_screens()
	for mode: Array in DebugMenu.MODES:
		_check(DebugMenu.maps(mode[0]).all(func(x: Array) -> bool: return UkCircuits.has(x[0]) or UkStages.has(x[0]) or DriveScene.CIRCUITS.has(x[0])), "debug: %s: every track exists" % mode[1])
	var before := Game.garage_selection
	var car: Node = drive.SimAdapter.new()
	add_child(car)
	car.Setup()
	car.UseFlat()
	for c: Array in DebugMenu.cars().slice(2):
		DebugMenu.use_car(c[0])
		var err: String = Game.garage.ApplyTo(car, Game.garage_selection)
		_check(bool(Game.garage_info.get("ok", false)) and err == "" and car.BodyLengthM() > (1.8 if KartScreen.is_kart(Game.garage_selection) else 3.0), "debug: %s can be used, and hits things (%.2f m long) %s" % [c[1], car.BodyLengthM(), err])
	car.queue_free()
	Game.garage_selection = before
	Game.garage_info = Game.garage.Evaluate(before)
