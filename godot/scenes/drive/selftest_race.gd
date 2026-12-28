class_name DriveSelftestRace
extends DriveSelftestCircuits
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
	held.brake = 0.0
	r.hold_car(held)
	_check(held.brake == 0.0, "race: the player is let go")
	var t0 := Time.get_ticks_msec()
	var n := 0
	while not r.grid.Over and n < 240 * 400:
		r.step(1.0 / 240.0)
		n += 1
	var us := 1000.0 * (Time.get_ticks_msec() - t0) / maxi(n, 1)
	r._refresh()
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
