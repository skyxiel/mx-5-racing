class_name EventsSelftest
extends RefCounted
## Self-test part "event:<id>" (ADR-090): one event driven through the real session by a scripted driver.

const SHORT_RACE := {"minutes": 5.0, "rivals": 3, "laps": 2, "level": "hard", "seed": 7, "fuel_rate": 12.0}   ## in place of the event's own, unless --full
const DT := 1.0 / 240.0
const SAVES := "user://event_selftest.json"
const LAPS := "user://event_laps_selftest.json"
const COMPUTER := "user://event_computer_selftest.json"

var drive: DriveScene
var event: EventSession
var failures := PackedStringArray()
var heard: Array = []


func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		failures.append(what)


func run(scene: DriveScene) -> PackedStringArray:
	drive = scene
	if drive.race != null:
		_race(drive.race)
		return failures
	event = drive.event
	check(event != null and Game.mode == "event", "event: %s starts" % [Game.event_run.get("id")])
	if event == null:
		return failures
	drive.set_physics_process(false)          # stepped here
	for p: String in [SAVES, LAPS, COMPUTER]:
		SaveStore.remove(p)
	event.results_path = SAVES
	event.extra = {"round": 3}
	if drive.tt != null:
		drive.tt.path = LAPS
		drive.laps.computer.path = COMPUTER
	Game.event_finished.connect(_hear)
	match String(event.ev.type):
		"time_attack":
			_time_attack(event)
		"sprint":
			_sprint(event)
		"autotest":
			_autotest(event)
		"drag":
			_drag(event)
	_result()
	_table()
	Game.event_finished.disconnect(_hear)
	for p: String in [SAVES, LAPS, COMPUTER]:
		SaveStore.remove(p)
	return failures


## Endurance and rallycross: the computer drives for the player.
func _race(r: RaceSession) -> void:
	drive.set_physics_process(false)
	var e := MotorEvents.current()
	var set_ := Game.race_setup
	var timed := e.has("minutes")
	check(Game.mode == "race" and r.rows.size() == set_.rivals + 1, "race: %s starts with %d cars" % [e.id, r.rows.size()])
	check(PitStop.rate() == float(set_.fuel_rate) and r._rivals.all(func(x: Variant) -> bool: return x == null or x.sim.HasFuel), "race: everyone burns fuel at the event's rate")
	Game.event_finished.connect(_hear)
	r.grid.DrivePlayer("hard")
	var n := 0
	var texts := {}
	while not r.grid.Over and n < 240 * 5000:
		r.step(DT)
		n += 1
		if n % 480 == 0:
			r._refresh()
			texts[r._panel._lap.text.get_slice("   ", 1) if timed else r._panel._lap.text] = true
			if "--trace" in OS.get_cmdline_user_args():
				print("TRACE %.0f s  %s  %s" % [r.grid.TimeS, r._panel._lap.text, r.rows.map(func(x: Dictionary) -> String: return "%s %d %.0f" % [x.name, x.laps, x.distance])])
	r._refresh()
	print("INFO  race: %.1f s, %d laps, %d put back on the road; %s" % [r.grid.TimeS, r.grid.Laps, r.grid.Restarts, r.rows.map(func(x: Dictionary) -> String: return "%s %d laps %.1f s best %.1f, %d stops, %d touches" % [x.name, x.laps, x.finish, x.best, x.stops, x.contacts])])
	check(r.grid.Over and r.rows.all(func(x: Dictionary) -> bool: return float(x.finish) > 0.0), "race: everyone sees the flag")
	if timed:
		check(float(r.rows[0].finish) - float(r.rows[0].penalty) >= 60.0 * set_.minutes and int(r.rows[0].laps) == r.grid.Laps, "race: it ends at the line after the time is up")
		check(r.rows.all(func(x: Dictionary) -> bool: return int(x.stops) >= 1), "race: nobody gets through without a stop")
		check(texts.size() > 10, "race: the panel counts the time down")
	var result := MotorEvents.finish_race(r, SAVES)
	check(heard.size() == 1 and heard[0] == result and result.event == e.id and result.valid and result.cars == r.rows.size() and int(result.place) == r.place, "event: the race's result is announced, %s of %d" % [RaceResults.ordinal(int(result.place)), result.cars])
	var rows: Array = result.rows
	check(rows.all(func(x: Dictionary) -> bool: return x.valid and x.score > 0.0) and (rows[0].score > rows[-1].score) == timed, "event: best first (%s to %s)" % [MotorEvents.score_text(rows[0].score, e.type), MotorEvents.score_text(rows[-1].score, e.type)])
	check(bool(result.new_best) and not MotorEvents.best(e.id, result.weather, result.car, SAVES).is_empty(), "event: saved as best")
	var scr := EventResults.new(result)
	drive.add_child(scr)
	check(scr.find_children("*", "Button", true, false).size() == 3, "event: the result screen builds")
	scr.free()
	Game.event_finished.disconnect(_hear)
	SaveStore.remove(SAVES)


func _hear(r: Dictionary) -> void:
	heard.append(r)


## One tick as DriveScene does it, with the given controls.
func tick(c: VehicleControls, shift := 0) -> void:
	event.hold_car(c)
	drive.previous = drive.current
	drive.sim.StepTick(c, shift)
	drive.current = VehicleState.new()
	drive.sim.FillState(drive.current)
	drive.timer.step(DT, drive.current.position)
	if drive.tt != null:
		drive.tt.observe(DT)
		drive.laps._record_trace()
	event.step(DT)


## Follows the middle of drive.track at a careful pace. side = metres to the left of it.
func follow(pace := 1.0, side := 0.0) -> void:
	var t := drive.track
	var st := drive.current
	var c := VehicleControls.new()
	var n := t.size()
	var i := maxi(drive.timer.index, 0)
	var ds := t.length / n if t.closed else (t.s_values[n - 1] - t.s_values[0]) / (n - 1)
	var at := func(k: int) -> int: return k % n if t.closed else mini(k, n - 1)
	var v := st.speed
	var want := 45.0
	for k in range(0, int((v * v / 9.0 + 25.0) / ds), 2):
		var a := t.tangents[at.call(i + k)]
		var b := t.tangents[at.call(i + k + 5)]
		var bend := absf(Vector2(a.x, a.z).angle_to(Vector2(b.x, b.z))) / (5.0 * ds)
		want = minf(want, sqrt(6.5 * pace / maxf(bend, 1e-4) + 9.0 * k * ds))
	c.throttle = clampf((want - v) * 0.4, 0.0, 1.0)
	c.brake = clampf((v - want) * 0.2, 0.0, 0.8)
	var j: int = at.call(i + int(clampf(0.5 * v + 4.0, 6.0, 22.0) / ds))
	var to := t.points[j] + t.left_normal(j) * side - st.position
	var fwd := -Basis(st.orientation).z
	var alpha := atan2(fwd.cross(to).y, fwd.dot(to))
	c.steering = clampf(-atan(2.0 * float(drive.sim.WheelbaseM) * sin(alpha) / maxf(Vector2(to.x, to.z).length(), 1.0)) / float(drive.sim.SteerLockRad), -1.0, 1.0)
	tick(c, 1 if st.engine_rpm > 6600.0 and st.gear < 6 else (-1 if st.engine_rpm < 2600.0 and st.gear > 1 else 0))


## The search for the others' times runs beside the game; wait for it here.
func wait_reference() -> void:
	var t0 := Time.get_ticks_msec()
	while drive.laps.computer.busy() and Time.get_ticks_msec() - t0 < 120000:
		OS.delay_msec(20)
		drive.laps.computer._process(0.0)
	print("INFO  waited %.1f s for the computer's time" % ((Time.get_ticks_msec() - t0) / 1000.0))


func _coast(seconds: float) -> void:
	for k in int(seconds / DT):
		follow(0.6)


func _time_attack(e: TimeAttackSession) -> void:
	drive.spawner.reset_to_grid()
	check(drive.laps.computer.busy() and drive.laps.computer.quiet, "time attack: the computer looks for its time in the background")
	check(e.state_text().begins_with("Out lap"), "time attack: starts with an out lap")
	var n := 0
	var wide := false
	while not e.over and n < 240 * 900:
		var off := e.laps.size() == 1 and not wide
		follow(1.0, 0.0)
		if off and drive.timer.lap_time > 5.0:        # the second lap is spoiled
			drive.timer.lap_valid = false
			wide = true
		n += 1
	check(e.laps.size() == 3 and e.laps[0][1] and not e.laps[1][1] and e.laps[2][1], "time attack: three laps, the spoiled one does not count %s" % [e.laps])
	check(e.score() == minf(e.laps[0][0], e.laps[2][0]), "time attack: the best lap that counts is the result (%.3f)" % e.score())
	check(not drive.laps.computer.shown, "time attack: the computer's lap is not shown as a ghost")
	wait_reference()
	_coast(3.2)


func _sprint(e: SprintSession) -> void:
	drive.spawner.reset_to_grid()
	var t := drive.track
	check(not t.closed and absf(t.s_values[0] + SprintSession.BEFORE_M) < 3.0 and t.s_values[-1] > t.finish_s + 250.0, "sprint: the course is cut from the circuit (%.0f to %.0f m, finish at %.0f)" % [t.s_values[0], t.s_values[-1], t.finish_s])
	var jump := 0.0
	for i in range(1, t.size()):
		jump = maxf(jump, t.points[i].distance_to(t.points[i - 1]))
	check(jump < 4.0, "sprint: without a gap in it (%.1f m)" % jump)
	for k in 240:
		tick(VehicleControls.new())
	check(not e.timer.running() and e.timer.lap_time == 0.0, "sprint: the clock waits for the car")
	var n := 0
	while e.runs.is_empty() and n < 240 * 400:
		follow()
		n += 1
	check(e.runs.size() == 1 and e.runs[0][1], "sprint: the first run counts %s" % [e.runs])
	check(is_equal_approx(drive.tt.last_lap.lap_time_s, e.runs[0][0]) and TimeTrial.laps("event_%s_v1" % e.ev.id, LAPS).size() == 1, "sprint: and is saved with its splits %s" % [drive.tt.last_lap.sector_times_s])
	_coast(SprintSession.NEXT_RUN_S + 0.1)
	check(e.timer.state == StageTimer.State.WAITING and drive.current.speed < 1.0, "sprint: back at the start for the second")
	n = 0
	while not e.timer.running() and n < 2400:
		follow()
		n += 1
	for k in 480:
		follow()
	check(e.recover() and e.runs.size() == 2 and e.over, "sprint: a reset ends that run without a time")
	check(e.score() == e.runs[0][0], "sprint: the better run is the result (%.3f)" % e.score())
	wait_reference()
	_coast(3.2)


var _path := PackedVector2Array()          ## of the leg being driven, 0.5 m apart
var _leg := -1
var _i := 0
var _count := 0


## The way through the steps from here to the next stop: smooth curves from middle to middle.
func _plan(e: AutotestSession) -> void:
	_path = PackedVector2Array()
	_i = 0
	var a := e.course(drive.current.position)
	var da := e.heading()
	for k in range(e.at, e.steps.size()):
		var t := e.target(k)
		var b: Vector2 = t[0]
		var db: Vector2 = t[1]
		if e.steps[k].has("box"):       # straight in
			b.y = float(e.steps[k].box[1]) - 2.5
		var far := a.distance_to(b)
		for j in int(far * 2.6):
			_path.append(_hermite(a, da * far, b, db * far, float(j) / int(far * 2.6)))
		a = b
		da = db
		if e.steps[k].has("box"):
			break
	for j in 24:
		_path.append(a + da * 0.5 * j)


static func _hermite(a: Vector2, da: Vector2, b: Vector2, db: Vector2, t: float) -> Vector2:
	var t2 := t * t
	var t3 := t2 * t
	return a * (2 * t3 - 3 * t2 + 1) + da * (t3 - 2 * t2 + t) + b * (3 * t2 - 2 * t3) + db * (t3 - t2)


## Drives an autotest course by itself.
func pilot(e: AutotestSession) -> void:
	var st := drive.current
	var c := VehicleControls.new()
	_count += 1
	if e.state in [AutotestSession.STOPPING, AutotestSession.DONE]:
		c.brake = 1.0
		tick(c)
		return
	var s: Dictionary = e.steps[mini(e.at, e.steps.size() - 1)]
	var back := bool(s.get("reverse", false))
	if back != (st.gear < 0) or (not back and st.gear < 1):          # stop, then through neutral
		c.brake = 1.0
		_leg = -1
		tick(c, (-1 if back else 1) if st.speed < 0.5 and _count % 40 == 0 else 0)
		return
	if back:
		c.throttle = clampf((4.0 - st.speed) * 0.35, 0.0, 0.5)
		tick(c)
		return
	var leg := 0
	for k in e.at:
		leg += 1 if e.steps[k].has("box") or e.steps[k].get("reverse", false) else 0
	if leg != _leg:
		_leg = leg
		_plan(e)
	var p := e.course(st.position)
	var h := e.heading()
	while _i < _path.size() - 2 and p.distance_squared_to(_path[_i + 1]) < p.distance_squared_to(_path[_i]):
		_i += 1
	var v := st.speed
	var want := 14.0
	var gone := 0.0
	for k in range(_i + 1, mini(_i + 60, _path.size() - 5)):
		gone += _path[k].distance_to(_path[k - 1])
		var bend := absf((_path[k] - _path[k - 1]).angle_to(_path[k + 4] - _path[k + 3])) / maxf(4.0 * _path[k].distance_to(_path[k + 1]), 0.1)
		want = minf(want, sqrt(5.5 / maxf(bend, 0.01) + 2.0 * 4.0 * gone))
	if s.has("box"):
		var left: float = float(s.box[3]) - 0.35 - float(e._half[0]) - p.y
		want = minf(want, sqrt(maxf(2.0 * 4.0 * left, 0.0)))
	elif s.has("finish"):
		want = minf(want, sqrt(3.0 + 2.0 * 4.0 * p.distance_to(e.target(e.at)[0])))
	c.throttle = clampf((want - v) * 0.35, 0.0, 0.6)
	c.brake = clampf((v - want) * 0.4, 0.0, 1.0)
	var j := _i
	while j < _path.size() - 1 and p.distance_to(_path[j]) < clampf(0.35 * v + 1.2, 2.2, 6.0):
		j += 1
	var to := _path[j] - p
	c.steering = clampf(-atan(2.0 * e.wheelbase * sin(h.angle_to(to)) / maxf(to.length(), 1.0)) / float(drive.sim.SteerLockRad), -1.0, 1.0)
	tick(c, 0)


func _autotest(e: AutotestSession) -> void:
	drive.spawner.reset_to_grid()
	check(AutotestSession.crosses(Vector2(0, -1), Vector2(0, 1), [-2, 0, 2, 0]) and not AutotestSession.crosses(Vector2(0, 1), Vector2(0, -1), [-2, 0, 2, 0])
		and not AutotestSession.crosses(Vector2(3, -1), Vector2(3, 1), [-2, 0, 2, 0]), "autotest: a gate counts in its own direction only")
	check(e.clock == 0.0 and e.state == AutotestSession.READY and e._arrow.visible, "autotest: waits at the start, the arrow over the first gate")
	var n := 0
	while e.runs.is_empty() and n < 240 * 150:
		pilot(e)
		n += 1
		if n % 720 == 0 and "--trace" in OS.get_cmdline_user_args():
			print("TRACE t %.1f step %d at %s speed %.1f gear %d hit %d" % [e.clock, e.at, e.course(drive.current.position), drive.current.speed, drive.current.gear, e.hit])
	check(e.runs.size() == 1 and e.runs[0][1], "autotest: a run round the whole course counts %s" % [e.runs])
	print("INFO  %s, %s: %.2f s, %d cones" % [e.ev.id, Game.car_key_of(Game.garage_selection), e.clock, e.hit])
	var first_hits := e.hit
	check(is_equal_approx(e.runs[0][0], snappedf(e.clock + 5.0 * e.hit + (5.0 if "past the line" in e.runs[0][2] else 0.0), 0.001)), "autotest: time plus penalties")
	while e.state != AutotestSession.READY and n < 240 * 400:
		tick(VehicleControls.new())
		n += 1
	check(e._cones.all(func(x: Dictionary) -> bool: return not x.down and x.node.transform == x.home), "autotest: the cones stand again for the next run")
	var c: Dictionary = e._cones[0]                 # drive over one cone, slowly
	drive.sim.ResetCar(e.world(c.p + Vector2(0, -6)), 0.0)
	for k in 1200:
		var u := VehicleControls.new()
		u.throttle = 0.3
		if e.hit == 0:
			tick(u)
	check(e.hit == 1 and c.down, "autotest: a cone is hit once and falls (%d)" % e.hit)
	var f: Array = e.steps[-1].finish                 # and across the finish without the gates
	var g := e.target(e.steps.size() - 1)
	drive.sim.ResetCar(e.world(g[0] - g[1] * 6.0), -atan2(g[1].x, g[1].y))
	for k in 1600:
		var u := VehicleControls.new()
		u.throttle = 0.3
		if e.runs.size() < 2:
			tick(u)
	check(e.runs.size() == 2 and not e.runs[1][1] and e.runs[1][2] == "missed a gate", "autotest: the finish without the gates does not count %s" % [f])
	n = 0
	while e.state != AutotestSession.READY and n < 2400:
		tick(VehicleControls.new())
		n += 1
	e.recover()
	check(e.runs.size() == 2 and not e.over, "autotest: a reset before moving costs nothing")
	for k in 240:
		pilot(e)
	e.recover()
	check(e.runs.size() == 3 and e.over and e.score() == e.runs[0][0], "autotest: a reset in a run gives it up")
	check(first_hits == 0, "autotest: the scripted driver hits no cone (%d)" % first_hits)
	for k in 800:
		tick(VehicleControls.new())


func _drag(e: DragSession) -> void:
	check(e.field.size() == 7 and e.field.all(func(f: Dictionary) -> bool: return f.et > 5.0 and f.et < 30.0), "drag: seven others, their runs driven %s" % [e.field.map(func(f: Dictionary) -> String: return "%.2f" % f.et)])
	drive.spawner.reset_to_grid()
	var hold := VehicleControls.new()
	e.hold_car(hold)
	check(hold.brake == 1.0, "drag: the car stands still on the line by itself")
	var me := DragDriver.new()
	me.skill = 1.0
	var lamps := {}
	var n := 0
	while not e.over and n < 240 * 200:
		if e.state == DragSession.STAGED:
			lamps[e.lamp()] = true
		if e.clock < 0.10 or e.state == DragSession.STAGED:
			me.restart(drive.current)
			tick(me.wait_controls(drive.current, drive.sim))
		else:
			var gear := me.drive(drive.current, drive.sim, (drive.current.position - e._origin).dot(e._left) - float(e.rules.lane_m), e._ahead, DT, e.mine.et >= 0.0)
			tick(me.controls(), gear)
		n += 1
	print("INFO  drag: %s; best %.3f" % [e.runs, e.best_et])
	check([1, 2, 3].all(func(k: int) -> bool: return lamps.has(k)), "drag: three ambers before the green %s" % [lamps.keys()])
	check(e.runs.size() == 3 and e.out_at == 3, "drag: a quick start and a good run win three rounds")
	check(absf(float(e.theirs.et) - float(e.rival.et)) < 0.15, "drag: the other car repeats the run it was given (%.3f, %.3f)" % [e.theirs.et, e.rival.et])
	for k in 800:
		me.drive(drive.current, drive.sim, 0.0, e._ahead, DT, true)
		tick(me.controls())
	check(int(heard[0].place) == 1, "drag: the winner is first in the table")
	var keep := e.results_path
	e.results_path = SAVES + ".2"
	drive.spawner.reset_to_grid()                     # a red light, in a second event
	n = 0
	while not e.over and n < 2400:
		var u := VehicleControls.new()
		u.throttle = 0.5
		tick(u)
		n += 1
	check(e.over and String(e.mine.foul).begins_with("red") and e.lamp() == 5 and e.out_at == 0, "drag: moving before the green loses the run (%s)" % e.mine.foul)
	for k in 800:
		tick(VehicleControls.new())
	check(heard.size() == 2 and not heard[1].valid and heard[1].place == 8 and heard[1].rows.filter(func(x: Dictionary) -> bool: return x.out == 3).size() == 1, "drag: no time, last, and somebody else won")
	heard.resize(1)
	e.result = heard[0]
	e.results_path = keep
	SaveStore.remove(SAVES + ".2")


func _result() -> void:
	check(heard.size() == 1, "event: the result is announced once (%d)" % heard.size())
	if heard.is_empty():
		return
	var r: Dictionary = heard[0]
	print("INFO  place %d of %d; %s" % [r.place, r.cars, r.rows.map(func(x: Dictionary) -> String: return "%s %.2f" % [x.name, x.score])])
	check(r.event == event.ev.id and r.valid and r.extra == {"round": 3} and r.rows.size() == r.cars and r.rows[int(r.place) - 1].player, "event: with the caller's data and the table in finishing order")
	var n := 8 if r.type == "drag" else 12
	check(int(r.cars) == n, "event: %d in the table (%d)" % [n, r.cars])
	check(r.new_best and is_equal_approx(float(MotorEvents.best(r.event, "dry", Game.car_key_of(Game.garage_selection), SAVES).get("score", 0.0)), float(r.score)), "event: saved as the best")
	var again := r.duplicate(true)
	again.score = float(r.score) + 1.0
	MotorEvents.save(again, SAVES)
	check(not again.new_best and is_equal_approx(float(again.best), float(r.score)), "event: a slower one does not replace it")
	var s := EventResults.new(r)
	drive.add_child(s)
	check(s.find_children("*", "Button", true, false).size() == 3, "event: the result screen builds")
	s.free()


## The rules of the table, without driving.
func _table() -> void:
	var rows := MotorEvents.table([["A", 60.0], ["B", 58.0], ["C", -1.0]], 59.0, "x")
	check(rows.map(func(x: Dictionary) -> String: return x.name) == ["B", "You", "A", "C"], "event: quickest first, no time last")
	rows = MotorEvents.table([["A", 60.0]], -1.0, "x")
	check(MotorEvents.place_in(rows) == 2, "event: no time is behind everybody")
	var e: Dictionary = MotorEvents.all()[0]
	check(MotorEvents.times(e, 100.0, "hard") == MotorEvents.times(e, 100.0, "hard") and float(MotorEvents.times(e, 100.0, "easy")[0][1]) > float(MotorEvents.times(e, 100.0, "expert")[0][1]), "event: the same people and times each visit, slower on an easier level")
	var mine := MotorEvents.times(e, 100.0, "hard", {"rivals": [["X", 1.0], ["Y", -1.0]]})
	check(mine.size() == 2 and mine[0][0] == "X" and mine[0][1] < mine[1][1], "event: the caller's own rivals")
	for x: Dictionary in MotorEvents.all():
		if x.type in ["time_attack", "sprint", "endurance", "rallycross"] and not UkCircuits.has(String(x.venue)):
			check(false, "event: %s has a circuit" % x.id)
