class_name LapTimer
extends RefCounted
## Lap and sector timing from the car's position along the track centreline.
## Runs once per fixed step, so times are multiples of the step dt.
##
## Rules (simple, for testing):
##  - The first crossing of start/finish ends the out lap and starts lap 1.
##  - A lap counts only if every sector was entered in order.
##  - Car centre more than OFF_TRACK_MARGIN beyond a road edge -> lap invalid
##    (roughly "all four wheels off"; PLACEHOLDER rule, not a series regulation).
## Later the C++ core may own timing; then this class goes away.

const OFF_TRACK_MARGIN := 0.9        ## [m] ~ half the car's width, PLACEHOLDER
const CROSSING_WINDOW := 30.0        ## [m] either side of S/F that counts as a crossing
const NEAR_TRACK := 8.0              ## [m] beyond the edge: further away = not on the circuit

var track: TrackGeometry
var index := -1                      ## nearest centreline sample
var s := 0.0                         ## distance along track [m]
var on_track := true
var near_track := true
var lap_valid := true
var last_lap_valid := false
var invalid_reason := ""             ## set by StageTimer or a visit to the pits; empty: TimeTrial works it out
var pit: PitLane = null              ## the circuit's pit lane: driving on it is not leaving the track, but the lap is no timed lap
var pitted := false                  ## this lap went behind the pit wall
var best_lap_time := -1.0            ## [s], valid laps only
var lap_number := 0                  ## 0 = out lap
var lap_time := 0.0
var sector_index := 0
var sector_time := 0.0
var last_lap_time := -1.0
var _prev_s := 0.0
var _next_sector := 1                ## sector we expect to enter next


func _init(t: TrackGeometry) -> void:
	track = t


## Call after teleporting the car: restarts as an out lap.
func reset(position: Vector3) -> void:
	index = track.nearest_index(position, -1)
	s = track.s_at(position, index)
	_prev_s = s
	lap_number = 0
	lap_time = 0.0
	sector_time = 0.0
	sector_index = track.sector_at(s)
	_next_sector = (sector_index + 1) % track.sector_starts.size()
	lap_valid = true
	pitted = false


func step(dt: float, position: Vector3) -> void:
	index = track.nearest_index(position, index)
	var lat := track.lateral_offset(position, index)
	var hw_l := track.half_width_left[index]
	var hw_r := track.half_width_right[index]
	on_track = lat <= hw_l + OFF_TRACK_MARGIN and lat >= -hw_r - OFF_TRACK_MARGIN
	near_track = lat <= hw_l + NEAR_TRACK and lat >= -hw_r - NEAR_TRACK
	if pit != null and pit.on_lane(position, index):
		on_track = true
		near_track = true
		if pit.behind_wall(position, index):
			pitted = true
			lap_valid = false
	if not near_track:
		# Away from the circuit (e.g. on the test pad): re-find the track from
		# scratch next time. The clock runs on, but this lap no longer counts.
		index = -1
		on_track = false
		lap_valid = false
		lap_time += dt
		sector_time += dt
		return
	s = track.s_at(position, index)
	lap_time += dt
	sector_time += dt
	if not on_track:
		lap_valid = false

	var L := track.length
	if _prev_s > L - CROSSING_WINDOW and s < CROSSING_WINDOW:
		_cross_start_finish()
	elif _prev_s < CROSSING_WINDOW and s > L - CROSSING_WINDOW:
		lap_valid = false       # reversed over the line
	else:
		var sec := track.sector_at(s)
		if sec != sector_index:
			if sec == _next_sector:
				sector_time = 0.0
				_next_sector = (sec + 1) % track.sector_starts.size()
			else:
				lap_valid = false   # skipped or reversed through a sector
			sector_index = sec
	_prev_s = s


func write_into(state: VehicleState) -> void:
	state.lap_number = lap_number
	state.lap_time = lap_time
	state.sector_index = sector_index
	state.sector_time = sector_time
	state.last_lap_time = last_lap_time


func _cross_start_finish() -> void:
	var complete := _next_sector == 0
	if lap_number > 0:
		last_lap_time = lap_time
		last_lap_valid = lap_valid and complete
		if pit != null:
			invalid_reason = "pits" if pitted else ""
		if last_lap_valid and (best_lap_time < 0.0 or lap_time < best_lap_time):
			best_lap_time = lap_time
	lap_number += 1
	lap_time = 0.0
	sector_time = 0.0
	sector_index = 0
	_next_sector = 1 % track.sector_starts.size()
	pitted = false
	lap_valid = true
