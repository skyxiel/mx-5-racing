class_name LapSession
extends Node
## Time-trial session on top of LapTimer/TimeTrial: arming, the reference (best) lap
## trace, the ghost car and the timing part of the HUD.

var drive: DriveScene

# Time-trial live data: reference (best) lap trace and ghost.
var _ref: Dictionary = {}             ## {lap_time, s: [], t: [], ghost: [[x,y,z,qx,qy,qz,qw] @ 10 Hz]}
var _rec_s := PackedFloat32Array()
var _rec_t := PackedFloat32Array()
var _rec_ghost: Array = []
var _rec_on := false
var _rec_lap := 0
var _rec_next_ghost := 0.0
var _seen_recorded := 0
var _best_lap_sectors: Array = []
var _best_sectors := PackedFloat64Array()
var ghost: Node3D = null
var computer: ComputerLap = null


func _init(scene: DriveScene) -> void:
	drive = scene


func _on_time_trial_start() -> void:
	if drive.tt != null and drive.rally == null:
		drive.tt.arm()
		drive.hud.show_message("TIME TRIAL ARMED - cross the start line", 3.0)


func _tt_text() -> String:
	var best_s := Hud.format_time(drive.tt.best_lap_time) if drive.tt.best_lap_time > 0.0 else "--"
	var last := Hud.format_time(drive.timer.last_lap_time) if drive.timer.last_lap_time > 0.0 and drive.tt.recorded_laps > 0 else "--"
	var deltas := ""
	for k in drive.tt.last_sector_deltas.size():
		deltas += "  S%d %+.2f" % [k + 1, drive.tt.last_sector_deltas[k]]
	var state := "ARMED" if drive.tt.armed else "not armed (T = start box)"
	var cur := Hud.format_time(drive.timer.lap_time) if drive.tt.armed and drive.timer.lap_number > 0 else "--"
	return "Time trial: %s | lap %s | last %s | best %s%s" % [state, cur, last, best_s, deltas]


# --------------------------------------------------------- time-trial live UI --

## The lap to beat: the computer's when it was asked for, else the player's own best.
func _against() -> Dictionary:
	return computer.lap if computer != null and computer.shown else _ref


## The lap to beat has changed.
func new_ghost() -> void:
	if ghost != null:
		ghost.queue_free()
		ghost = null


## Where this car's best lap on this course is kept in the reference file.
func _ref_key() -> String:
	return "%s#%s" % [drive.tt.course_id, TimeTrial.car_of(drive.tt.setup_id)]


func _load_reference() -> void:
	_ref = {}
	new_ghost()                           # rebuilt as the car now in use
	if computer != null:
		computer.car_changed()
	if not drive._selftest:
		var d := SaveStore.read(drive.TT_REFERENCE)
		_ref = d.get(_ref_key(), {})
		if _ref.is_empty():               # saved before best times were per car
			var old: Dictionary = d.get(drive.tt.course_id, {})
			if TimeTrial.car_of(String(old.get("setup_id", "base"))) == TimeTrial.car_of(drive.tt.setup_id):
				_ref = old
	# Stale (its lap was deleted from the log): drop it.
	if not _ref.is_empty() and (drive.tt.best_lap_time < 0.0 or float(_ref.get("lap_time", 0.0)) < drive.tt.best_lap_time - 0.002):
		_ref = {}
	_refresh_best_sectors()
	_seen_recorded = drive.tt.recorded_laps


func _refresh_best_sectors() -> void:
	var b := TimeTrial.best_lap(drive.tt.course_id, drive.tt.path, TimeTrial.car_of(drive.tt.setup_id))
	_best_lap_sectors = b.get("sector_times_s", []) if not b.is_empty() else []
	_best_sectors = TimeTrial.best_sectors(drive.tt.course_id, drive.tt.path, TimeTrial.car_of(drive.tt.setup_id))


## Per physics tick: time-at-distance trace (every 5 m) and ghost samples (10 Hz) of an armed lap.
func _record_trace() -> void:
	# First, while the finished lap's trace is still there: it becomes the new reference.
	if drive.tt.recorded_laps != _seen_recorded:
		_seen_recorded = drive.tt.recorded_laps
		_on_lap_recorded()
	if drive.timer.lap_number != _rec_lap:
		_rec_lap = drive.timer.lap_number
		_rec_on = drive.tt.armed and drive.timer.lap_number > 0
		_rec_s = PackedFloat32Array()
		_rec_t = PackedFloat32Array()
		_rec_ghost = []
		_rec_next_ghost = 0.0
	if not _rec_on or drive.timer.index < 0:
		return
	var s := drive.track.s_values[drive.timer.index]
	if _rec_s.is_empty() or (s > _rec_s[_rec_s.size() - 1] + 5.0 and s < _rec_s[_rec_s.size() - 1] + 200.0):
		_rec_s.append(s)
		_rec_t.append(drive.timer.lap_time)
	if drive.timer.lap_time >= _rec_next_ghost:
		_rec_next_ghost += 0.1
		var q: Quaternion = drive.current.orientation
		_rec_ghost.append([snappedf(drive.current.position.x, 0.01), snappedf(drive.current.position.y, 0.01), snappedf(drive.current.position.z, 0.01),
			snappedf(q.x, 0.0001), snappedf(q.y, 0.0001), snappedf(q.z, 0.0001), snappedf(q.w, 0.0001)])


## A lap was just saved by TimeTrial: end-of-lap panel; new best -> new reference/ghost.
func _on_lap_recorded() -> void:
	var l := drive.tt.last_lap
	if l.is_empty():
		return
	var lap_time := float(l.lap_time_s)
	var valid := bool(l.valid)
	var new_best := valid and lap_time < drive.tt.best_lap_time + 0.0005   # the best is read back from the file: same time, last digit may differ
	var lines: Array = []
	var what := "RUN" if String(drive.course.get("word", "lap")) == "run" else "LAP"
	lines.append(["NEW BEST " + what if new_best else what + " COMPLETE", 22, Ui.BEST if new_best else Ui.TEXT])
	lines.append([Hud.format_time(lap_time), 44, Ui.BEST if new_best else Ui.TEXT])
	var secs: Array = l.get("sector_times_s", [])
	var sl := PackedStringArray()
	for k in secs.size():
		var d := ""
		if k < drive.tt.last_sector_deltas.size():
			d = " (%+.2f)" % drive.tt.last_sector_deltas[k]
		sl.append("S%d %.2f%s" % [k + 1, float(secs[k]), d])
	lines.append(["   ".join(sl), 17, Ui.DIM])
	if valid and not new_best:
		lines.append(["%+.3f to best" % (lap_time - drive.tt.best_lap_time), 18, Ui.BAD])
	lines.append(["Setup: " + drive.tt.setup_name, 15, Ui.DIM])
	if drive.weather != null and drive.weather.id != "dry":
		lines.append(["Weather: %s (times are kept apart from dry ones)" % Conditions.row(drive.weather.id).title, 15, Ui.DIM])
	if drive.rally != null:
		lines.append_array(drive.rally.finish_lines())
	if drive.race != null:
		lines = lines.slice(0, 2)
	if valid:
		drive.hud.show_lap_panel(lines, 6.0 if drive.rally == null else 12.0)
		Game.toast(what.capitalize() + " saved: %s" % Hud.format_time(lap_time))
	else:                                 # one small line at the top, out of the way of the road
		var note := invalid_note(what, lap_time, String(l.invalid_reason))
		if drive.rally != null:
			note += "   " + String(drive.rally.finish_lines()[-1][0])
		drive.hud.show_lap_note(note, 5.0 if drive.rally == null else 12.0)
	if new_best and _rec_s.size() > 10:
		_ref = {"lap_time": lap_time, "setup_id": drive.tt.setup_id, "s": Array(_rec_s), "t": Array(_rec_t), "ghost": _rec_ghost.duplicate()}
		if not drive._selftest:
			var all := SaveStore.read(drive.TT_REFERENCE)
			all[_ref_key()] = _ref
			SaveStore.write(drive.TT_REFERENCE, all, "")
	_refresh_best_sectors()


static func invalid_note(what: String, lap_time: float, reason: String) -> String:
	return "%s invalid: %s   %s" % [what.capitalize(), String(ResultsScreen.REASONS.get(reason, reason)), Hud.format_time(lap_time)]


## Reference lap time at course distance s (linear between samples), NAN without one.
func _ref_time_at(s: float) -> float:
	var ss: Array = _against().get("s", [])
	var ts: Array = _against().get("t", [])
	if ss.size() < 2:
		return NAN
	var lo := 0
	var hi := ss.size() - 1
	if s <= float(ss[0]):
		return float(ts[0])
	if s >= float(ss[hi]):
		return float(ts[hi])
	while hi - lo > 1:
		var mid := (lo + hi) / 2
		if float(ss[mid]) <= s:
			lo = mid
		else:
			hi = mid
	var f := (s - float(ss[lo])) / maxf(float(ss[hi]) - float(ss[lo]), 1e-6)
	return lerpf(float(ts[lo]), float(ts[hi]), f)


func _update_timing_hud() -> void:
	if drive.tt == null or drive.race != null or drive.drift != null:
		drive.hud.set_timing(NAN, [], drive.timer.best_lap_time, "")
		return
	var lapping := drive.tt.armed and drive.timer.lap_number > 0 and _rec_on and (drive.rally == null or drive.rally.timer.running()) and (drive.event == null or drive.event.timing())
	var delta := NAN
	if lapping and drive.timer.index >= 0 and not _against().is_empty():
		delta = drive.timer.lap_time - _ref_time_at(drive.track.s_values[drive.timer.index])
	var cells: Array = []
	if lapping:
		var done := drive.tt._sectors_so_far(drive.timer.lap_time, false)
		for k in drive.track.sector_starts.size():
			if k < done.size():
				var t := done[k]
				var col := Ui.WARN
				if k < _best_sectors.size() and t < _best_sectors[k]:
					col = Ui.BEST
				elif k < _best_lap_sectors.size() and t < float(_best_lap_sectors[k]):
					col = Ui.GOOD
				cells.append([t, col])
			else:
				cells.append([0.0, Ui.DIM])
	var state := ""
	if drive.rally != null:
		state = drive.rally.state_text()
	elif drive.event != null:
		state = drive.event.state_text()
	elif drive._mode == "time_trial" or drive.tt.armed:
		if not drive.tt.armed:
			state = "Time trial: drive into the yellow start box (%s restart)" % PadDevice.prompt(&"restart_lap")
		elif drive.timer.lap_number <= 0 or not _rec_on:
			state = "ARMED: cross the start line" if not drive.tt.always else "Cross the start line to start the clock"
		else:
			state = "Time trial  ·  lap %d recorded" % drive.tt.recorded_laps if drive.tt.recorded_laps > 0 else "Time trial"
	if computer != null and computer.busy() and not computer.quiet:
		state = computer.button_text()
	elif computer != null and computer.shown:
		state = "Computer's lap in this car: %s" % Hud.format_time(float(computer.lap.lap_time))
	drive.hud.set_timing(delta, cells, drive.tt.best_lap_time, state)
	_update_ghost(lapping)


func _update_ghost(lapping: bool) -> void:
	var g: Array = _against().get("ghost", [])
	var want := lapping and g.size() > 2 and bool(Game.settings.get_value("gameplay", "ghost")) and not drive._selftest
	if not want:
		if ghost != null:
			ghost.visible = false
		return
	if ghost == null:
		ghost = drive.CarScene.instantiate()
		ghost.name = "Ghost"
		drive.add_child(ghost)
		if drive.sim != null:
			(ghost as Mx5Car).set_look(Game.car_look())
			(ghost as Mx5Car).configure_from_sim(drive.sim)
		_make_ghost_look(ghost)
	ghost.visible = true
	var x := drive.timer.lap_time / 0.1
	var i := clampi(int(x), 0, g.size() - 2)
	var f := clampf(x - i, 0.0, 1.0)
	var a: Array = g[i]
	var b: Array = g[i + 1]
	var st := VehicleState.new()
	st.position = Vector3(a[0], a[1], a[2]).lerp(Vector3(b[0], b[1], b[2]), f)
	st.orientation = Quaternion(a[3], a[4], a[5], a[6]).normalized().slerp(Quaternion(b[3], b[4], b[5], b[6]).normalized(), f)
	drive.seat.settle_simply(ghost as Mx5Car, st)
	(ghost as Mx5Car).apply_state(st)


static func _make_ghost_look(n: Node) -> void:
	for c in n.get_children():
		if c is GeometryInstance3D:
			(c as GeometryInstance3D).transparency = 0.65
			(c as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_make_ghost_look(c)


func ghost_position() -> Vector3:
	return ghost.global_position if ghost != null and ghost.visible else Vector3.INF
