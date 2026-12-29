class_name CarPuppet
extends RefCounted
## Moves a drawn car along a road for a cutscene. For looks only: no physics is behind it, and nothing here is a claim
## about how the car behaves.

const LEAN := 0.0035                 ## [rad per m/s²] how far the body leans out of a corner, by eye
const TURN_M := 12.0                 ## [m] of road ahead that the steering looks at

var car: Mx5Car
var track: TrackGeometry
var lateral := 0.0                   ## [m] left of the centre line
var state := VehicleState.new()


func _init(what: Mx5Car, road: TrackGeometry) -> void:
	car = what
	track = road


## Where the middle of the lane is, s metres along the road.
func point(s: float) -> Vector3:
	var x := clampf((s - track.s_values[0]) / (track.s_values[1] - track.s_values[0]), 0.0, track.size() - 1.001)
	var i := int(x)
	return track.at(i, lateral).lerp(track.at(i + 1, lateral), x - i)


func place(s: float, speed: float, rpm: float, gear := 3) -> void:
	var front := point(s + 1.155)
	var back := point(s - 1.155)
	var way := (front - back).normalized()
	var ahead := (point(s + TURN_M) - point(s)).normalized()
	var bend := way.slide(Vector3.UP).normalized().signed_angle_to(ahead.slide(Vector3.UP).normalized(), Vector3.UP) * 2.0 / TURN_M   # [1/m], + = left
	state.position = (front + back) * 0.5 + Vector3.UP * TrackBuilder.ROAD_Y
	state.orientation = (Basis.looking_at(way) * Basis(Vector3.FORWARD, -bend * speed * speed * LEAN)).get_rotation_quaternion()
	state.speed = speed
	state.velocity = way * speed
	state.engine_rpm = rpm
	state.gear = gear
	state.steering_angle = clampf(atan(VehicleVisual.WHEELBASE * bend), -0.4, 0.4)
	for w in VehicleState.WHEEL_COUNT:
		state.wheel_spin_angle[w] = s / (car.wheel_radius if w < 2 else car.rear_wheel_radius)
	car.apply_state(state)
	car.set_pedals(0.0, 0.0, 0.8, 0.0)
	car.move_driver(state, car.get_process_delta_time())
