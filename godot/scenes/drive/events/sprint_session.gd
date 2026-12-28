class_name SprintSession
extends EventSession
## A sprint: single runs from a standing start over part of a circuit, the best counts. The clock starts when the car
## crosses the line, not at a signal, as in British sprints and hill climbs.

const BACK_M := 2.4                ## [m] car centre behind the line at the start (as RallySession.START_BACK)
const BEFORE_M := 14.0             ## [m] of road kept before the line and after the finish
const AFTER_M := 320.0
const NEXT_RUN_S := 6.0

var runs: Array = []               ## [seconds, counts, why not]
var timer: SprintTimer
var _seen := 0
var _next := 0.0


## The timer and everything else on screen see only the piece of road that is used.
func prepare() -> void:
	drive.track = slice(drive.track, float(ev.start_m), float(ev.length_m))
	drive.course = MotorEvents.course(ev)
	drive.pit.lane = null


func make_timer() -> LapTimer:
	timer = SprintTimer.new(drive.track)
	return timer


func ready_to_drive() -> void:
	drive.laps.computer.run = [float(ev.start_m), float(ev.length_m), BACK_M]
	drive.hud.run_word = "Run"
	_lines()


## A closed circuit from start_m for length_m as an open course: s = 0 at the start line, finish_s at the finish.
static func slice(t: TrackGeometry, start_m: float, length_m: float) -> TrackGeometry:
	var o := TrackGeometry.new()
	o.closed = false
	o.name = t.name
	o.length = length_m + AFTER_M
	o.finish_s = length_m
	o.meta = {"attribution": t.meta.get("attribution", "")}
	o.sector_starts = PackedFloat64Array([0.0, length_m / 3.0, 2.0 * length_m / 3.0])
	var n := t.size()
	var from := 0
	while from < n - 1 and t.s_values[from] < fposmod(start_m - BEFORE_M, t.length):
		from += 1
	for k in 2 * n:
		var i := (from + k) % n
		var s := t.s_values[i] + t.length * floorf(float(from + k) / n) - (start_m if start_m >= BEFORE_M else start_m + t.length)
		if s > length_m + AFTER_M:
			break
		o.s_values.append(s)
		o.points.append(t.points[i])
		o.tangents.append(t.tangents[i])
		o.half_width_left.append(t.half_width_left[i])
		o.half_width_right.append(t.half_width_right[i])
	return o


func start() -> void:
	super.start()
	runs = []
	_to_line()
	drive.laps.computer.find_quietly()


func _to_line() -> void:
	var t := drive.track
	var i := 0
	while i < t.size() - 1 and t.s_values[i + 1] <= -BACK_M:
		i += 1
	drive.spawner._place(t.points[i] + t.tangents[i] * (-BACK_M - t.s_values[i]), t.tangents[i])
	drive.tt.arm()
	_seen = drive.tt.recorded_laps
	_next = 0.0
	drive.hud.show_message("Run %d of %d. Go when you are ready" % [runs.size() + 1, int(ev.runs)], 5.0)


func step(dt: float) -> void:
	super.step(dt)
	if timer.state == StageTimer.State.WAITING and not over and timer.s >= 0.0:
		timer.go()
	if drive.tt.recorded_laps != _seen and not over:
		_seen = drive.tt.recorded_laps
		var l := drive.tt.last_lap
		runs.append([float(l.lap_time_s), bool(l.valid), String(l.invalid_reason)])
		drive.tt.armed = false
		if runs.size() >= int(ev.runs):
			end()
		else:
			_next = NEXT_RUN_S
	if _next > 0.0:
		_next -= dt
		if _next <= 0.0:
			_to_line()


## A reset during a run ends it: it is one of the runs, without a time.
func recover() -> bool:
	if over or _next > 0.0:
		return true
	if not timer.running():
		_to_line()
		return true
	drive.tt.on_reset()
	runs.append([0.0, false, "reset"])
	_seen = drive.tt.recorded_laps
	if runs.size() >= int(ev.runs):
		timer.state = StageTimer.State.FINISHED
		end()
	else:
		_to_line()
	return true


func timing() -> bool:
	return timer.running()


func score() -> float:
	var best := -1.0
	for r: Array in runs:
		if r[1] and (best < 0.0 or r[0] < best):
			best = r[0]
	return best


func state_text() -> String:
	if over:
		return "Sprint: finished"
	if _next > 0.0:
		return "Next run in %d s" % ceili(_next)
	if timer.running():
		return "Run %d of %d   %d m to go%s" % [runs.size() + 1, int(ev.runs), roundi(maxf(drive.track.finish_s - timer.s, 0.0) / 10.0) * 10, "" if timer.lap_valid else "   off the road, will not count"]
	return "Run %d of %d: the clock starts at the line" % [runs.size() + 1, int(ev.runs)]


func result_lines() -> Array:
	var out := []
	for k in runs.size():
		out.append("Run %d   %s" % [k + 1, Ui.time(runs[k][0]) if runs[k][1] else "does not count: " + String(ResultsScreen.REASONS.get(runs[k][2], runs[k][2]))])
	return out


## White line, cones and a board at the start and the finish.
func _lines() -> void:
	var cones := []
	for m: Array in [[0.0, "START"], [drive.track.finish_s, "FINISH"]]:
		var t := drive.track
		var i := drive._index_at_s(m[0])
		var at := t.points[i] + t.tangents[i] * (float(m[0]) - t.s_values[i])
		var left := t.left_normal(i)
		var b := Basis(-left, Vector3.UP, -t.tangents[i]).orthonormalized()
		var line := MeshInstance3D.new()
		var q := BoxMesh.new()
		q.size = Vector3(t.half_width_left[i] + t.half_width_right[i], 0.02, 0.3)
		line.mesh = q
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.95, 0.95, 0.95)
		line.material_override = mat
		line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		line.transform = Transform3D(b, at + left * (t.half_width_left[i] - t.half_width_right[i]) * 0.5 + Vector3.UP * 0.03)
		add_child(line)
		for side: float in [t.half_width_left[i] + 0.6, -t.half_width_right[i] - 0.6]:
			for back: float in [0.0, 2.0, 4.0]:
				cones.append([Transform3D(Basis.IDENTITY, at + left * side - t.tangents[i] * back), Color.WHITE])
		var sign_ := TrackMesh.new()
		sign_.box(Vector3(2.4, 0.7, 0.06), Vector3(0, 1.35, 0), Color(0.12, 0.14, 0.17))
		sign_.box(Vector3(0.08, 1.0, 0.08), Vector3(-1.0, 0.5, 0), Color(0.3, 0.3, 0.32))
		sign_.box(Vector3(0.08, 1.0, 0.08), Vector3(1.0, 0.5, 0), Color(0.3, 0.3, 0.32))
		var where := Transform3D(b, at - left * (t.half_width_right[i] + 2.4))
		TrackMesh.scatter(self, sign_.mesh(), [[where, Color.WHITE]], 400.0)
		TrackMesh.text(self, m[1], where * Transform3D(Basis.IDENTITY, Vector3(0, 1.35, 0.04)), 0.45, Color.WHITE)
	TrackMesh.scatter(self, PitDressing.cone_mesh(), cones, 200.0)
