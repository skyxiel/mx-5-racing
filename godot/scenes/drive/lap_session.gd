class_name LapSession
extends Node
## Time-trial session on top of LapTimer/TimeTrial: arming, the reference (best) lap
## trace, the ghost cars (ADR-170) and the timing part of the HUD.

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
var rivals: Array[Dictionary] = []    ## laps picked to race against (Leaderboard.ghost); empty = _ref
var ghosts: Array[GhostCar] = []
var ghosts_in_test := false
var _stale := true                    ## the ghosts are not the ones that should be shown
var _shapes := {}                     ## setup id -> _shape()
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

## The lap to beat: the computer's when it was asked for, else the one picked, else the best in this car.
func _against() -> Dictionary:
	return computer.lap if computer != null and computer.shown else (rivals[0] if not rivals.is_empty() else _ref)


## The lap to beat has changed.
func new_ghost() -> void:
	_stale = true


## Finds the laps to race against: the one picked on the leaderboard, or what "Race against" says. Events keep to the best in this car.
func choose_rivals() -> void:
	rivals = []
	new_ghost()
	if drive.tt == null or drive.event != null or drive.race != null or drive.drift != null:
		return
	var course := drive.tt.course_id
	if Leaderboard.picked.get("course", "") == course:
		var one := Leaderboard.ghost(course, Leaderboard.picked.row)
		if not one.is_empty():
			rivals.append(one)
			return
	var against := String(Game.settings.get_value("gameplay", "against"))
	if against == "computer" and computer != null and not drive._selftest:
		computer.want.call_deferred()
	if against not in ["record", "three"]:
		return
	for row in Leaderboard.rows(course, drive.tt.path):
		if row.ghost and rivals.size() < (3 if against == "three" else 1):
			var d := Leaderboard.ghost(course, row)
			if not d.is_empty():
				rivals.append(d)


func _load_reference() -> void:
	_ref = {}
	if computer != null:
		computer.car_changed()
	if not drive._selftest or ghosts_in_test:
		GhostStore.bring_in_old(drive.tt.path)
		_ref = GhostStore.read(drive.tt.path, drive.tt.course_id, TimeTrial.best_lap(drive.tt.course_id, drive.tt.path, TimeTrial.car_of(drive.tt.setup_id)))
	choose_rivals()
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
	if valid and drive.race == null and drive.event == null:
		lines.append_array(_board_lines(lap_time))
		lines.append_array(drive.coach.lap_lines(lap_time))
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
	if valid and _rec_s.size() > 10:
		var data := {"lap_time": lap_time, "setup_id": drive.tt.setup_id, "selection": Game.garage_selection.duplicate(true), "s": Array(_rec_s), "t": Array(_rec_t), "ghost": _rec_ghost.duplicate()}
		if new_best:
			_ref = data
			new_ghost()
		if not drive._selftest or ghosts_in_test:
			if GhostStore.keep(drive.tt.path, drive.tt.course_id, l, data) and Leaderboard.picked.get("course", "") != drive.tt.course_id:
				choose_rivals()
	_refresh_best_sectors()


## The end-of-lap panel's lines about the others: the ghost beaten or not, and the place on the leaderboard.
func _board_lines(lap_time: float) -> Array:
	var out: Array = []
	if not rivals.is_empty() and not (computer != null and computer.shown):
		var gap := lap_time - float(rivals[0].lap_time)
		out.append(["%.3f s %s %s" % [absf(gap), "ahead of" if gap < 0.0 else "behind", _rival_name(rivals[0])], 18, Ui.GOOD if gap < 0.0 else Ui.WARN])
	var at := Leaderboard.place_of(drive.tt.course_id, drive.tt.path, lap_time)
	if int(at[1]) > 1:
		out.append(["%s on the leaderboard" % RaceResults.ordinal(at[0]), 18, Ui.BEST if int(at[0]) == 1 else Ui.DIM])
	return out


static func _rival_name(l: Dictionary) -> String:
	return "the computer" if bool(l.get("computer", false)) else ("your ghost" if String(l.driver) == "You" else String(l.driver))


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
	elif lapping and not rivals.is_empty():
		state = "Racing %s: %s" % [_rival_name(rivals[0]), Hud.format_time(float(rivals[0].lap_time))]
	drive.hud.set_timing(delta, cells, drive.tt.best_lap_time, state)
	_update_ghosts(lapping)


## The laps that drive along: the one or more picked to race against, else the best in this car.
func _shown_laps() -> Array[Dictionary]:
	if computer != null and computer.shown:
		return [computer.lap.merged({"driver": Leaderboard.COMPUTER, "computer": true})]
	if not rivals.is_empty():
		return rivals
	if _ref.is_empty():
		return []
	return [_ref]


func _update_ghosts(lapping: bool) -> void:
	var on := bool(Game.settings.get_value("gameplay", "ghost")) and (not drive._selftest or ghosts_in_test) and drive.sim != null
	if on and _stale:                     # while the map loads, or just after a lap that changed them; the shapes are kept
		_stale = false
		_build_ghosts()
	for g in ghosts:
		if on and lapping:
			g.pose(drive.timer.lap_time, _lift, drive.current.position)
		else:
			g.visible = false


func _build_ghosts() -> void:
	for g in ghosts:
		g.queue_free()
	ghosts.clear()
	var laps := _shown_laps()
	for l: Dictionary in laps:
		if (l.get("ghost", []) as Array).size() > 2:
			var g := GhostCar.new(l, _shape(l), GhostCar.colour_of(l, laps.size() > 1), ghosts.size())
			ghosts.append(g)
			drive.add_child(g)
	_shape({"setup_id": drive.tt.setup_id})      # a lap in this car may become a ghost at the line: its shape is ready then


## {mesh, low}: the simple shape of the car a lap was driven in, and how that car sits on its springs. Made once per build.
func _shape(l: Dictionary) -> Dictionary:
	var id := String(l.get("setup_id", drive.tt.setup_id))
	if _shapes.has(id):
		return _shapes[id]
	var own := id == drive.tt.setup_id
	var sel := {} if own else GhostStore.selection_of(l)
	var sim: Node = drive.sim
	if not sel.is_empty():
		sim = drive.SimAdapter.new()
		add_child(sim)
		if not sim.Setup() or Game.garage.ApplyTo(sim, sel) != "":
			sim.free()
			sim = drive.sim
			sel = {}
	var look := Game.car_look(sel)
	var car: Mx5Car = drive.CarScene.instantiate()
	drive.add_child(car)
	car.set_look(look)
	car.configure_from_sim(sim)
	var far := CarFar.new(car, ["ghost", id])
	var one := SurfaceTool.new()          # one surface: one thing to draw
	for k in far.node.mesh.get_surface_count():
		one.append_from(far.node.mesh, k, Transform3D.IDENTITY)
	one.index()
	var light := ImporterMesh.from_mesh(one.commit())
	light.generate_lods(60.0, -1.0, [])   # coarser further away
	_shapes[id] = {"mesh": light.get_mesh(), "low": car._lowered()}
	car.free()
	if sim != drive.sim:
		sim.free()
	return _shapes[id]


func _lift(p: Vector3) -> float:
	return drive.vale.DrawnLift(p) if drive.vale != null else TrackBuilder.ROAD_Y


func ghost_position() -> Vector3:
	for g in ghosts:
		if g.visible:
			return g.global_position
	return Vector3.INF
