class_name StageTimer
extends LapTimer
## Times one run of a point-to-point stage (ADR-051). LapTimer's fields keep their meaning, so TimeTrial
## and the HUD read it like a lap: the run is lap 1, and the finish moves lap_number to 2.
##
## Rules:
##  - go() starts the clock (the countdown is the session's job); crossing finish_s stops it.
##  - Running wide costs only time. Rejoining the stage further on than you left it is a cut: the run
##    still finishes and is saved, but it does not count.
##  - recover() puts a stuck car back on the stage for RECOVERY_S.

enum State { WAITING, RUNNING, FINISHED }

const RECOVERY_S := 10.0     ## [s] added when the car is put back on the stage (our own rule)
const OFF_STAGE := 5.0       ## [m] beyond the trail's edge: off the stage
const CUT_M := 30.0          ## [m] of stage skipped in one go that counts as a cut
const LOST_S := 1.0          ## [s] on another part of the stage before the timer follows the car there

var state := State.WAITING
var recoveries := 0
var _elsewhere := 0.0


func reset(position: Vector3) -> void:
	super.reset(position)
	state = State.WAITING
	sector_index = 0
	_next_sector = 1
	invalid_reason = ""
	recoveries = 0
	_elsewhere = 0.0
	near_track = true


func go() -> void:
	state = State.RUNNING
	lap_number = 1
	lap_time = 0.0
	sector_time = 0.0


func running() -> bool:
	return state == State.RUNNING


func step(dt: float, position: Vector3) -> void:
	if state == State.RUNNING:
		lap_time += dt
		sector_time += dt
	_follow(dt, position)
	if state != State.RUNNING:
		return
	while _next_sector < track.sector_starts.size() and s >= track.sector_starts[_next_sector]:
		sector_index = _next_sector
		_next_sector += 1
		sector_time = 0.0
	if s >= track.finish_s:
		_finish()


## Where on the stage to put a stuck car back; the clock keeps running, plus RECOVERY_S.
func recover() -> int:
	recoveries += 1
	lap_time += RECOVERY_S
	sector_time += RECOVERY_S
	return index


## Follows the car along the stage. The stage passes close to itself, so the search stays near the last place.
func _follow(dt: float, position: Vector3) -> void:
	var near := track.nearest_index(position, index)
	on_track = _off_by(position, near) <= OFF_STAGE
	if on_track:
		_move_to(position, near)
		_elsewhere = 0.0
		return
	# Off the stage: has the car driven to another part of it?
	var far := track.nearest_index(position)
	if absf(track.s_values[far] - s) > CUT_M and _off_by(position, far) <= 0.0:
		_elsewhere += dt
		if _elsewhere > LOST_S:
			_elsewhere = 0.0
			_move_to(position, far)
	else:
		_elsewhere = 0.0


func _move_to(position: Vector3, i: int) -> void:
	var s_new := track.s_at(position, i)
	if state == State.RUNNING and s_new - s > CUT_M:
		lap_valid = false
		invalid_reason = "cut"
	index = i
	s = s_new


## Distance beyond the trail's edge [m] (negative: on it).
func _off_by(position: Vector3, i: int) -> float:
	var d := position - track.points[i]
	return Vector2(d.x, d.z).length() - track.half_width_left[i]


func _finish() -> void:
	state = State.FINISHED
	last_lap_time = lap_time
	last_lap_valid = lap_valid
	if lap_valid and (best_lap_time < 0.0 or lap_time < best_lap_time):
		best_lap_time = lap_time
	lap_number = 2
