class_name DriveSelftestRace
extends DriveSelftestStages
## Self-test part "race": a two-lap race at Knockhill started as the menu does it, with the computer in the player's car.

const SETUP := {"laps": 2, "rivals": 5, "level": "hard", "start": "back", "cars": "mixed", "seed": 7}
const RESULTS := "user://race_results_selftest.json"


func _selftest_race() -> void:
	var r := drive.race
	_check(r != null and Game.mode == "race", "race: the grid is set up from the menu's choices")
	if r == null:
		return
	drive.set_physics_process(false)          # stepped here
	_check(r.rows.size() == 6 and r.place == 6, "race: six cars, the player last on the grid (%d of %d)" % [r.place, r.rows.size()])
	_check(r._line != null, "race: the start line and its lights are found")
	var gaps := INF
	for i in 6:
		for j in i:
			gaps = minf(gaps, r.grid.PositionOf(i).distance_to(r.grid.PositionOf(j)))
	_check(gaps > 5.0, "race: the cars stand apart on the grid (%.1f m)" % gaps)
	_flags_before(r)
	var others := r._rivals.filter(func(x: Variant) -> bool: return x != null)
	var k := r._rivals.find(others[-1])
	var tb := drive.track_builder
	_check(tb.kerb_left.size() == drive.track.size() and tb.kerb_right.size() == drive.track.size() and 1 in tb.kerb_left and 1 in tb.kerb_right, "race: the sound knows where the kerbs are")
	var dry: float = r.grid.SlowestPlanned(k)
	r.set_wetness(1.0)
	for i in 6:
		r.grid.Regrip()
	_check(others.size() == 5 and others.all(func(x: Dictionary) -> bool: return x.sim.WetnessNow() == 1.0), "race: rain reaches all five rivals")
	_check(r.grid.SlowestPlanned(k) < dry * 0.92, "race: and they plan slower corners (%.1f instead of %.1f m/s)" % [r.grid.SlowestPlanned(k), dry])
	r.set_wetness(0.0)
	for i in 6:
		r.grid.Regrip()
	_check(is_equal_approx(r.grid.SlowestPlanned(k), dry), "race: back to normal on a dry road")
	var held := VehicleControls.new()
	r.hold_car(held)
	_check(held.brake == 1.0, "race: the player is held until the lights go out")
	var at: Vector3 = r.grid.PositionOf(0)
	r.grid.DrivePlayer("hard")
	var seen := 0
	while not r.grid.Racing:
		r.step(1.0 / 240.0)
		seen = maxi(seen, r.grid.LightsOn)
	_check(seen == 5 and r.grid.LightsOn == 0, "race: five lights, then out")
	_check(at.distance_to(r.grid.PositionOf(0)) < 0.3, "race: nobody moves before that")
	_red_flag(r)
	held.brake = 0.0
	r.hold_car(held)
	_check(held.brake == 0.0, "race: the player is let go")
	for x: Dictionary in others:
		x.sim.FitTank("cup", 0.0, 10.0)
	var thirsty := 2
	r._rivals[thirsty].sim.SetFuel(5.0)    # not enough for two laps at ten times the use
	r.grid.CallIn(1)                       # two stops, past the real pit wall and buildings
	r.grid.CallIn(3)
	var pitted := {}
	var t0 := Time.get_ticks_msec()
	var n := 0
	while not r.grid.Over and n < 240 * 400:
		r.step(1.0 / 240.0)
		n += 1
		if n % 480 == 0:
			for x: Dictionary in r.grid.Table():
				if x.pits:
					pitted[int(x.index)] = true
	_check(int(r.grid.FlagAt(0, true)) == FlagLook.CHEQUERED and int(r.grid.PlayerFlag) == FlagLook.CHEQUERED, "flags: chequered at the end, for the starter and the player")
	_check(r.grid.FuelStopsOf(thirsty) == 1 and r.grid.FuelOf(thirsty) > 0.0, "race: a rival short of fuel came in for it (%.1f L left at the end)" % r.grid.FuelOf(thirsty))
	_check(r.grid.FuelStopsOf(4) == 0 and r.grid.FuelOf(4) > 0.0 and r.grid.FuelOf(4) < 22.0, "race: one with enough did not (%.1f L left)" % r.grid.FuelOf(4))
	var us := 1000.0 * (Time.get_ticks_msec() - t0) / maxi(n, 1)
	r._refresh()
	_check(pitted.keys().size() == 3 and pitted.has(1) and pitted.has(3) and pitted.has(thirsty), "race: the called and the thirsty go through the pits (%s; %d cars put back on the road in the race)" % [pitted.keys(), r.grid.Restarts])
	var home := r.rows.filter(func(x: Dictionary) -> bool: return float(x.finish) > 0.0).size()
	_check(r.grid.Over and home == 6, "race: all six finish two laps (%d, %.0f s, %.0f us a tick)" % [home, r.grid.TimeS, us])
	var last := 0.0
	var sorted := true
	for x: Dictionary in r.rows:
		sorted = sorted and float(x.finish) >= last and float(x.best) > 40.0
		last = float(x.finish)
	if not sorted:
		print(r.rows)
	_check(sorted, "race: the result is in finishing order, with a best lap each")
	_check(r.rows.map(func(x: Dictionary) -> String: return x.name).has("You"), "race: the player is in the result")
	var hard := 0
	for x: Dictionary in r.rows:
		hard += int(x.contacts)
	_check(hard < 25, "race: %d touches between six cars" % hard)
	_drivers(r)
	for id: String in ["cup_spec", "road_stock", "seven_track"]:
		var sets: Array = Game.garage.TyreSets(Game.garage.Preset(id))
		_check(sets.size() == 2 and sets[0].id == "dry" and sets[1].id == "wet" and float(sets[1].dry_front) < 1.0 and float(sets[1].dry_front) > 0.8,
			"race: %s has dry and rain tyres (%s, %.3f of the dry grip)" % [id, sets[1].front if sets.size() > 1 else "?", float(sets[1].dry_front) if sets.size() > 1 else 0.0])
	_check(Game.garage.TyreSets(Game.garage.Preset("seven_stock")).size() == 1, "race: the standard Seven only has its own tyres")
	_computer_lap()
	SaveStore.remove(RESULTS)
	var res := {"circuit": drive.circuit, "laps": 2, "place": 3, "cars": 6, "level": "hard", "rows": r.rows.duplicate(true)}
	RaceSession.save_result(res, RESULTS)
	RaceSession.save_result(res, RESULTS)
	var back: Array = SaveStore.read(RESULTS).get("races", [])
	_check(back.size() == 2 and not back[0].has("rows"), "race: results are kept, one after the other")
	SaveStore.remove(RESULTS)
	var scr := RaceResults.new(res)
	drive.add_child(scr)
	_check(scr.find_children("*", "Button", true, false).size() >= 3, "race: the result screen builds")
	scr.queue_free()
	_series_rules()


## Skill numbers, the sliders, and the player's own number (AiChoice).
func _drivers(r: RaceSession) -> void:
	var rated := r.rows.filter(func(x: Dictionary) -> bool: return float(x.skill) > 20.0 and float(x.skill) < 110.0)
	_check(rated.size() == 6, "drivers: everyone in the race has a skill number (%s)" % [r.rows.map(func(x: Dictionary) -> int: return roundi(x.skill))])
	_measure_alone()
	AiChoice.path = "user://driver_skill_selftest.json"
	SaveStore.remove(AiChoice.path)
	_check(not AiChoice.measured() and AiChoice.skill() == AiChoice.START, "drivers: no number before the first race")
	AiChoice.add_race(60.0)
	_check(AiChoice.skill() == 60.0, "drivers: the first race sets it")
	AiChoice.add_race(80.0)
	_check(AiChoice.skill() == 70.0 and AiChoice.measured(), "drivers: the next one moves it")
	SaveStore.remove(AiChoice.path)
	AiChoice.path = AiChoice.PATH
	for x: Array in [[10.0, "easy"], [55.0, "medium"], [75.0, "hard"], [100.0, "expert"]]:
		_check(RaceSession.RaceGridScript.NearestLevel(x[0]) == x[1], "drivers: skill %d counts as %s in the events" % [x[0], x[1]])


## The player's own number, with the computer driving. On an empty road: in the race the car can be held up from start to finish, and then
## nothing counts, which is right but says nothing about the meter.
func _measure_alone() -> void:
	var g: Node = RaceSession.RaceGridScript.new()
	drive.add_child(g)
	g.Prepare(drive._circuit.csv, 2, int(SETUP.seed), 0.0)
	g.Add(drive.sim, "You", "", "", 0.0, [] as Array[Dictionary])
	var at: Array = g.PlayerPlace()
	drive.sim.ResetCar(at[0], at[1])
	g.ToGrid()
	g.DrivePlayer(String(SETUP.level))
	g.MeasurePlayer()
	var n := 0
	while not g.Over and n < 240 * 200:
		g.Step()
		n += 1
	var me: Dictionary = g.Table()[0]
	_check(int(g.PlayerStretches) >= 5 and absf(float(g.PlayerSkill) - float(me.skill)) < 15.0, "drivers: the player's car measures as %d on %d stretches, its driver is %d" % [roundi(g.PlayerSkill), g.PlayerStretches, roundi(me.skill)])
	g.queue_free()


func _flags_before(r: RaceSession) -> void:
	_check(r._marshals != null and r._marshals.posts() > 3 and r._marshals.posts() == drive.dressing.marshal_at.size() + 1, "flags: a starter and %d marshals" % (r._marshals.posts() - 1))
	for kind: int in FlagLook.WORDS:
		r._flag.show_flag(kind)
	_check(r._flag.visible and r._flag._title.text == "Chequered flag", "flags: the screen can show all %d" % FlagLook.WORDS.size())
	r._flag.show_flag(FlagLook.NONE)
	_check(not r._flag.visible, "flags: nothing on the screen without one")
	_check(RaceSession.ruling_text(["cut", "You", true, 0.0, false, "", 2]) == "Corner cut: warning 2 of 3"
		and RaceSession.ruling_text(["contact", "You", true, 5.0, false, "A", 0]) == "You ran into A: 5 seconds added"
		and RaceSession.ruling_text(["contact", "A", false, 5.0, true, "You", 0]) == "A ran into you: 5 second penalty"
		and RaceSession.ruling_text(["contact", "A", false, 5.0, false, "B", 0]) == "", "stewards: the player is told what concerns the player")
	var hud := drive.hud
	hud.show_lap_note(LapSession.invalid_note("LAP", 62.5, "off_track"))
	_check(hud._lap_note.visible and hud._lap_note.text == "Lap invalid: off track   1:02.500" and hud._lap_note.position.y < 100.0
		and hud._lap_note.get_theme_font_size(&"font_size") <= 18, "lap invalid: one small line at the top")
	hud._lap_note.visible = false


## Stopped just after the start: red everywhere, back to the grid in race order, lights, green.
func _red_flag(r: RaceSession) -> void:
	r._refresh()
	_check(r._marshals.showing(FlagLook.GREEN) == r._marshals.posts() and r._flag.shown == FlagLook.GREEN, "flags: green everywhere at the start")
	for n in 240 * 6:
		r.step(1.0 / 240.0)
	var order: Array = r.grid.Order()
	_check(r.grid.ThrowRed(), "red flag: the race is stopped")
	r.step(1.0 / 240.0)
	r._refresh()
	_check(r._marshals.showing(FlagLook.RED) == r._marshals.posts() and r._flag.shown == FlagLook.RED, "red flag: shown to everyone")
	var n := 0
	while r.grid.Stopped and n < 240 * 20:
		r.step(1.0 / 240.0)
		n += 1
	_check(not r.grid.Racing and r._flag.shown == FlagLook.NONE and r._marshals.showing(FlagLook.RED) == 0 and Array(r.grid.Order()) == order, "red flag: on the grid again after %.0f s, in the same order" % (n / 240.0))
	while not r.grid.Racing and n < 240 * 40:
		r.step(1.0 / 240.0)
		n += 1
	_check(r.grid.Racing, "red flag: and racing again")


## Points, table and grid of a season, on a file of its own.
func _series_rules() -> void:
	RaceSeries.path = "user://series_selftest.json"
	SaveStore.remove(RaceSeries.path)
	Career.path = "user://career_selftest.json"
	SaveStore.remove(Career.path)
	for s: Dictionary in RaceSeries.all():
		if RallyRounds.is_rally(s):
			_rally_season(s)
			continue
		_check((s.rounds as Array).all(func(c: String) -> bool: return UkCircuits.has(c)) and Game.car_key_of(Game.garage.Preset(s.preset)) == s.car
			and _rivals_known(s.cars), "series: %s, %d rounds on circuits we have, with a car for it" % [s.title, (s.rounds as Array).size()])
	for x: Dictionary in RaceSeries.data().series:       # street seasons too when their circuits are not in the game yet
		if x.has("times"):
			_check((x.times as Array).size() == (x.rounds as Array).size() and (x.times as Array).all(func(w: String) -> bool: return Conditions.TIMES.has(w))
				and Game.car_key_of(Game.garage.Preset(x.preset)) == x.car and _rivals_known(x.cars), "series: %s has a time of day per round and cars for it" % x.title)
			var there := (x.rounds as Array).all(func(c: String) -> bool: return UkCircuits.has(c))
			_check(there == not RaceSeries.of(x.id).is_empty(), "series: %s is %s" % [x.title, "in the career" if there else "hidden until its circuits are there"])
			if there:
				var round_ := RaceSeries.setup(x.id)
				_check(round_.time == x.times[0] and int(round_.laps) >= 1, "series: %s starts with %d laps at %s" % [x.title, round_.laps, round_.time])
	var s: Dictionary = RaceSeries.all()[0]
	var id := String(s.id)
	var first := RaceSeries.setup(id)
	_check((first.grid as Array).size() == int(s.rivals) and int(first.start) == int(s.rivals) / 2, "series: the first grid has everyone, the player in the middle")
	var rows := [{"name": "You", "player": true, "best": 60.0}]
	for r: Array in RaceSeries.rivals(s):
		rows.append({"name": r[0], "player": false, "best": 61.0})
	_check(RaceSeries.add_result(id, 0, rows) and not RaceSeries.add_result(id, 0, rows), "series: a round counts once")
	var table := RaceSeries.standings(id)
	_check(table[0].name == "You" and int(table[0].points) == 26 and int(table[1].points) == 23, "series: 25 for the win and 1 for the fastest lap (%d, %d)" % [table[0].points, table[1].points])
	_check(int(RaceSeries.setup(id).start) == 0 and RaceSeries.circuit(id) == String(s.rounds[1]), "series: the leader starts the next round first")
	for k in range(1, (s.rounds as Array).size()):
		RaceSeries.add_result(id, k, rows)
	_check(RaceSeries.done(id), "series: over after the last round")
	RaceSeries.reset(id)
	_check(int(RaceSeries.progress(id).round) == 0, "series: a new season starts from nothing")
	_career_rules()
	var was := SeriesScreen.chosen
	for x: Dictionary in RaceSeries.all():               # every kind of season: an error on the way leaves the page without its buttons
		SeriesScreen.chosen = x.id
		var page_ := SeriesScreen.new()
		drive.add_child(page_)
		_check(is_instance_valid(page_._first), "series: the page of %s is complete" % x.title)
		page_.queue_free()
	SeriesScreen.chosen = was
	var scr := SeriesScreen.new()
	drive.add_child(scr)
	_check(scr.find_children("*", "Button", true, false).size() >= 7, "series: the screen builds")
	scr.queue_free()
	SaveStore.remove(RaceSeries.path)
	RaceSeries.path = RaceSeries.PATH
	SaveStore.remove(Career.path)
	Career.path = Career.PATH


## A rally season: its stages, cars and rivals' times, and one rally from the first stage to the points.
func _rally_season(s: Dictionary) -> void:
	var id := String(s.id)
	var bad := []
	var quickest := INF
	var slowest := 0.0
	for n in (s.rounds as Array).size():
		var car := RallyRounds.preset(s, n)
		if not RallyRounds.car_fits(s, n, Game.garage.Preset(car)) or RallyRounds.car_fits(s, n, Game.garage.Preset("seven_cup")) or RallyRounds.stages(s, n).size() not in [3, 4]:
			bad.append(RallyRounds.round_title(s, n))
		for k in RallyRounds.stages(s, n).size():
			var stage := String(RallyRounds.stages(s, n)[k])
			var course := RallyRounds.course(stage)
			if course.is_empty():
				bad.append(stage)
				continue
			var length := float((JSON.parse_string(FileAccess.get_file_as_string(DataPath.at(course.json))) as Dictionary).finish_s_m)
			var dry := RallyRounds.computer_time(stage, car, "dry")
			for w: String in Conditions.ORDER:
				if RallyRounds.computer_time(stage, car, w) < 0.98 * dry or dry <= 0.0:
					bad.append("%s, %s" % [stage, w])
			var times := RallyRounds.rival_times(s, n, k, "dry").values()
			quickest = minf(quickest, length / times.max() * 3.6)
			slowest = maxf(slowest, length / times.min() * 3.6)
	_check(bad.is_empty() and quickest > 30.0 and slowest < 125.0, "rally season: %s, %d rallies with a car, stages and rivals' times for every weather (%.0f to %.0f km/h) %s" % [s.title, (s.rounds as Array).size(), quickest, slowest, bad])
	var need := RallyRounds.stages(s, 0).size()
	var res := {}
	for k in need:
		var at := RallyRounds.driven(id).size()
		res = RallyRounds.add_stage(id, 0, k, 30.0, "dry")
		if k == 0:
			_check(at == 0 and RallyRounds.add_stage(id, 0, 0, 20.0, "dry").is_empty() and RallyRounds.driven(id).size() == 1 and not res.last, "rally season: a stage counts once, and the rally goes on after it")
	_check(res.last and RallyRounds.place_in(res.rows) == 1 and is_equal_approx(float(res.rows[0].time), 30.0 * need) and int(RaceSeries.progress(id).round) == 1 and RallyRounds.driven(id).is_empty(), "rally season: the lowest total wins, and the next rally starts from nothing")
	var table := RaceSeries.standings(id)
	_check(int(table[0].points) == 25 and int(table[1].points) == 18 and int(table[9].points) == 1, "rally season: 25, 18 and so on to 1 for tenth (%d, %d, %d)" % [table[0].points, table[1].points, table[9].points])
	var screen := RallyResults.new(res)
	drive.add_child(screen)
	_check(screen.find_children("*", "Button", true, false).size() >= 2, "rally season: the results build")
	screen.queue_free()
	RaceSeries.reset(id)


## Tiers: what opens the next championship, on files of its own.
func _career_rules() -> void:
	SaveStore.remove(RaceSeries.path)
	SaveStore.remove(Career.path)
	var ids := []
	for d: Dictionary in Career.divisions():
		ids.append_array(Career.series_of(d))
	_check(ids.size() == RaceSeries.all().size() and RaceSeries.all().all(func(s: Dictionary) -> bool: return s.id in ids), "career: every season has its place")
	var open := func() -> Array: return ids.filter(Career.is_open)
	var lowest := []
	for d: Dictionary in Career.divisions():
		lowest.append_array(Career.seasons(d.tiers[0]))
	_check(open.call() == lowest and "road_club" in lowest and "mx5_cup" not in lowest and Career.next() == "road_club", "career: only the club seasons are open at first (%s)" % [open.call()])
	_drive_season("road_club", 4)
	_check(Career.best("road_club") == 4 and not Career.is_open("mx5_cup"), "career: fourth does not open the next championship")
	RaceSeries.reset("road_club")
	_drive_season("road_club", 3)
	_check(Career.best("road_club") == 3 and Career.is_open("mx5_cup") and not Career.is_open("seven_cup"), "career: third opens the next one, and only that")
	RaceSeries.reset("road_club")
	_check(Career.best("road_club") == 3 and Career.is_open("mx5_cup") and Career.next() == "mx5_cup", "career: it stays open when a new season starts")
	_drive_season("road_club", 6)
	_check(Career.best("road_club") == 3 and Career.is_open("mx5_cup"), "career: a worse season later takes nothing away")
	_drive_season("mx5_cup", 1)
	_drive_season("seven_cup", 1)
	_check(Career.titles() == 1 and Career.status("seven_cup") == "Champion", "career: winning the highest tier is a British title")
	SaveStore.remove(Career.path)
	SaveStore.remove(RaceSeries.path)
	var old := {"mx5_cup": {"round": 1, "points": {"You": 25}, "places": [1]}}
	SaveStore.write(RaceSeries.path, old)
	_check(Career.is_open("mx5_cup") and not Career.is_open("seven_cup"), "career: a season started before the career can be finished")
	var full := (RaceSeries.of("road_club").rounds as Array).size()
	SaveStore.write(RaceSeries.path, {"road_club": {"round": full, "points": {"You": 150}, "places": []}})
	_check(Career.is_open("mx5_cup"), "career: a season finished before the career counts")
	RaceSeries.reset("road_club")
	_check(Career.is_open("mx5_cup"), "career: also after it is started again")
	var scr := CareerScreen.new()
	drive.add_child(scr)
	var practice := Career.divisions().filter(func(d: Dictionary) -> bool: return d.has("practice")).size()
	_check(scr.find_children("*", "Button", true, false).size() == ids.size() + practice + 2, "career: the screen builds")
	scr.queue_free()
	SaveStore.remove(Career.path)
	SaveStore.remove(RaceSeries.path)


## A whole season with the player in the same place every round.
func _drive_season(id: String, place: int) -> void:
	for n in (RaceSeries.of(id).rounds as Array).size():
		var rows := RaceSeries.rivals(RaceSeries.of(id)).map(func(r: Array) -> Dictionary: return {"name": r[0], "player": false, "best": 61.0})
		rows.insert(place - 1, {"name": "You", "player": true, "best": 62.0})
		RaceSeries.add_result(id, n, rows)


## The computer's fastest lap in the player's car: found beside the game, kept, and used as the ghost and the time to beat.
func _computer_lap() -> void:
	const LAPS := "user://computer_laps_selftest.json"
	SaveStore.remove(LAPS)
	var c := drive.laps.computer
	c.path = LAPS
	c.press()
	_check(c.busy(), "computer's lap: the search starts")
	var t0 := Time.get_ticks_msec()
	while c.busy() and not c._finder.Ready and Time.get_ticks_msec() - t0 < 60000:
		OS.delay_msec(20)
	c.finish()
	var l := c.lap
	_check(c.shown and float(l.get("lap_time", 0.0)) > 55.0 and float(l.lap_time) < 63.5, "computer's lap: %.2f s round Knockhill, found in %.1f s" % [float(l.get("lap_time", 0.0)), 0.001 * (Time.get_ticks_msec() - t0)])
	var off := 0.0
	for p: Array in l.path:
		var at := Vector3(p[0], p[1], p[2])
		off = maxf(off, absf(at.y - drive.track.points[drive.track.nearest_index(at, -1)].y))
	_check((l.ghost as Array).size() == int(float(l.lap_time) * 10.0) + 1 and off < 0.6, "computer's lap: the ghost follows the road (at most %.2f m above or below its middle)" % off)
	_check(drive.laps._against() == l and absf(drive.laps._ref_time_at(drive.track.length * 0.999) - float(l.lap_time)) < 0.3, "computer's lap: it is the time to beat")
	c.press()
	_check(not c.shown and drive.laps._against() != l and c._line == null, "computer's lap: the player's own best is back")
	c.lap = {}
	c.press()
	_check(c.shown and not c.busy(), "computer's lap: the next time it is read from the file")
	c.press()
	SaveStore.remove(LAPS)


## A set of cars, or "preset:" and a build that exists.
func _rivals_known(cars: String) -> bool:
	return RaceSession.CAR_SETS.has(cars) or cars.begins_with("preset:") and not (Game.garage.Preset(cars.trim_prefix("preset:")) as Dictionary).is_empty()
