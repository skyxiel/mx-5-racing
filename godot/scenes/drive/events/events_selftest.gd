class_name EventsSelftest
extends RefCounted
## Self-test part "event:<id>" (ADR-090): one event driven through the real session by a scripted driver.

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
	_result()
	_table()
	Game.event_finished.disconnect(_hear)
	for p: String in [SAVES, LAPS, COMPUTER]:
		SaveStore.remove(p)
	return failures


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


func _result() -> void:
	check(heard.size() == 1, "event: the result is announced once (%d)" % heard.size())
	if heard.is_empty():
		return
	var r: Dictionary = heard[0]
	print("INFO  place %d of %d; %s" % [r.place, r.cars, r.rows.map(func(x: Dictionary) -> String: return "%s %.2f" % [x.name, x.score])])
	check(r.event == event.ev.id and r.valid and r.extra == {"round": 3} and r.rows.size() == r.cars and r.rows[int(r.place) - 1].player, "event: with the caller's data and the table in finishing order")
	check(int(r.cars) == 12, "event: against eleven others (%d)" % (int(r.cars) - 1))
	check(r.new_best and is_equal_approx(float(MotorEvents.best(r.event, "dry", "cup", SAVES).get("score", 0.0)), float(r.score)), "event: saved as the best")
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
		if x.type in ["time_attack", "sprint"] and not UkCircuits.has(String(x.venue)):
			check(false, "event: %s has a circuit" % x.id)
