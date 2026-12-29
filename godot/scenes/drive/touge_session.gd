class_name TougeSession
extends RaceSession
## A touge battle (ADR-098): two runs along a mountain pass against one rival, one with each car in front. The time between
## the two cars at the finish counts, and the better total wins. The run itself is sim/Race on a road from A to B.

const NEXT_S := 6.0                    ## [s] from the end of a run to the next one, or to the result

var run := 0
var gaps: Array = []                   ## [s] per run, + = the player was quicker
var _me := 0                           ## the player's number among the cars
var _him := 1
var _lead_first := false
var _scored := false
var _wait := 0.0
var _first_done := -1.0                ## [s] when the first car reached the finish
var _notes: Array = []
var _battle: BattlePanel
var _his_lights: CarLights             ## seen in the mirror and on the road when they are behind


func pick_setup() -> Dictionary:
	var c := {"rival": Game.settings.get_value("touge", "rival"), "first": Game.settings.get_value("touge", "first"), "car": Game.settings.get_value("touge", "cars")}
	c.merge(Game.race_setup, true)
	var r := Touge.rival(String(c.rival))
	_lead_first = c.first == "lead"
	c.merge({"laps": 1, "rivals": 1, "start": 0 if _lead_first else 1, "level": r.level, "grid": [[r.name, float(r.talent)]], "paint": r.paint,
		"cars": "same" if c.car == "same" else "preset:" + String(r.preset)}, true)
	return c


func prepare_grid(seed_: int) -> bool:
	return grid.PrepareRoad(drive._circuit.csv, drive.track.finish_s, drive.track.s_values[-1], seed_)


func build() -> bool:
	if not await super.build():
		return false
	_me = _rivals.find(null)
	_him = 1 - _me
	_panel.visible = false
	drive.hud._timing.visible = false      # there are no laps here; the panel at the top says it all
	if not drive._selftest:
		_his_lights = CarLights.new(_rivals[_him].car)
		_rivals[_him].car.add_child(_his_lights)
	_notes = drive.track.meta.get("notes", [])
	_battle = BattlePanel.new()
	drive.hud.add_top_widget(_battle)
	return true


func leading() -> bool:
	return _lead_first == (run == 0)


func rival_name() -> String:
	return String(Touge.rival(String(_setup.rival)).name)


func start() -> void:
	if auto and run > 0:                   # both cars belong to the computer by now
		grid.ToGrid()
		_lights = -1
		_refresh()
	else:
		super.start()
	drive.hud.show_message("Run %d of 2: %s" % [run + 1, "you are in front" if leading() else "you are behind %s" % rival_name()], 4.0)


func step(delta: float) -> void:
	super.step(delta)
	if _scored:
		_wait -= delta
		if _wait <= 0.0 and not drive._selftest:
			go_on()
		return
	var mine: float = grid.RunTimeOf(_me)
	var theirs: float = grid.RunTimeOf(_him)
	if mine < 0.0 and theirs < 0.0:
		return
	if _first_done < 0.0:
		_first_done = grid.TimeS
	if (mine < 0.0 or theirs < 0.0) and grid.TimeS - _first_done < float(Touge.data().cap_s):
		return
	_scored = true
	_wait = NEXT_S
	gaps.append(Touge.run_gap(mine, theirs))
	var g: float = gaps[-1]
	var text := "You were %.2f s %s" % [absf(g), "quicker" if g >= 0.0 else "slower"]
	if absf(g) >= float(Touge.data().cap_s):
		text = "You were more than %d s %s" % [int(Touge.data().cap_s), "quicker" if g > 0.0 else "slower"]
	drive.hud.show_message(text + (". Now the other way round" if run == 0 else ""), NEXT_S - 0.5)


## The other run, or the result.
func go_on() -> void:
	if over_shown:
		return
	if run == 0:
		run = 1
		_scored = false
		_first_done = -1.0
		_ruled = 0
		grid.Again(leading())
		start()
		return
	over_shown = true
	_refresh()
	var result := {"road": drive.circuit, "rival": String(_setup.rival), "gaps": gaps, "verdict": Touge.verdict(gaps), "lead_first": _lead_first}
	if counts and not auto:
		Touge.save(drive.circuit, String(_setup.rival), gaps)
	Game.finish_touge(result)


## RaceSession ends a race here; a battle ends in go_on.
func _finish() -> void:
	pass


func _refresh() -> void:
	rows = grid.Table()
	for k in rows.size():
		if rows[k].player:
			place = k + 1
	if _battle == null:
		return
	var gap := float(rows[1].gap) * (1.0 if place == 1 else -1.0)
	var to_go: float = maxf(drive.track.finish_s - maxf(grid.DistanceOf(_me), 0.0), 0.0)
	_battle.show_run(run, leading(), gap if not _scored else float(gaps[-1]), to_go, gaps, float(grid.PenaltyOf(_me)), _scored)
	_battle.pace.follow(_notes, drive.timer.s, drive.current.speed, grid.Racing and to_go > 0.0)
	if _his_lights != null and drive.day != null:
		_his_lights.update(drive.day.dark, drive.weather != null and drive.weather.rain > 0.3)
	var p: Vector3 = grid.PositionOf(_him)
	drive.hud.minimap.set_rivals(PackedVector2Array([Vector2(p.x, p.z)]))
