class_name SprintTimer
extends StageTimer
## StageTimer on tarmac: a run with all four wheels off the road does not count.


func _off_by(position: Vector3, i: int) -> float:
	var lat := track.lateral_offset(position, i)
	return maxf(lat - track.half_width_left[i], -lat - track.half_width_right[i])


func step(dt: float, position: Vector3) -> void:
	super.step(dt, position)
	if state == State.RUNNING and lap_valid and _off_by(position, index) > OFF_TRACK_MARGIN:
		lap_valid = false
		invalid_reason = "off_track"
