class_name DroneChaseCamera
extends ChaseCamera
## "Drone": a chase view that flies itself. It follows where the car is going instead of where it points, so a slide is seen
## from the side, and it leans into the turns like an FPV drone. To fly one by hand: Drone replay in the pause menu.

const SLOW := 4.0                    ## [m/s] below this the car's nose decides
const LEAN := 0.22                   ## share of the true lean for the turn
const LEAN_MAX := 0.38               ## [rad]

var _last := Vector3.INF
var _way := Vector3.ZERO             ## [m/s] smoothed
var _lean := 0.0


func _heading(t: Transform3D, delta: float) -> float:
	var nose := super(t, delta)
	if _last == Vector3.INF or _last.distance_to(t.origin) > 5.0 + 100.0 * delta or delta <= 0.0:
		_way = Vector3.ZERO
	else:
		_way = _way.lerp((t.origin - _last) / delta, 1.0 - exp(-8.0 * delta))
	_last = t.origin
	var flat := Vector2(_way.x, _way.z).length()
	if flat < 0.1 or _way.dot(-t.basis.z) < 0.0:       # standing, reversing or spun round
		return nose
	return nose + wrapf(atan2(-_way.x, -_way.z) - nose, -PI, PI) * smoothstep(SLOW * 0.5, SLOW * 1.5, flat)


func _process(delta: float) -> void:
	super(delta)
	if target == null:
		return
	var turn := clampf(_yaw_rate * Vector2(_way.x, _way.z).length() / 9.81 * LEAN, -LEAN_MAX, LEAN_MAX)
	_lean += (turn - _lean) * (1.0 - exp(-4.0 * delta))
	rotate_object_local(Vector3.BACK, _lean)
