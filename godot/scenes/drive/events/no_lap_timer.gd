class_name NoLapTimer
extends LapTimer
## For events that keep their own time away from the timed course: does nothing, and costs nothing per tick.


func reset(_position: Vector3) -> void:
	index = -1
	near_track = false


func step(_dt: float, _position: Vector3) -> void:
	pass
