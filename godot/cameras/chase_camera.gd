class_name ChaseCamera
extends Camera3D
## Follows behind and above the car ("Chase" near, "FarChase" far).
##
## The camera moves with the car's position exactly (no lag that grows with
## speed) and only its heading is smoothed: the camera yaw follows the car yaw
## through a critically damped spring (yaw_omega), and its height follows the
## car's height through a second one (height_omega). The camera never rolls or
## pitches with the body, so roll, pitch, yaw rate and slides stay visible
## instead of being filtered out. Both springs are integrated with the exact
## solution for a constant target over the frame, so the motion is the same at
## 30 fps and 240 fps.
## Not yet: keeping out of walls (PB stage 2) - no walls on the test tracks.

@export var target: Node3D
@export var distance: float = 6.5      ## [m] behind the car
@export var height: float = 2.2        ## [m] above the car origin
@export var look_height: float = 1.0   ## [m] point on the car to aim at
@export var look_ahead: float = 0.0    ## [m] aim point ahead of the car origin
@export var yaw_omega: float = 4.0     ## [rad/s] heading spring (higher = stiffer)
@export var height_omega: float = 6.0  ## [rad/s] height spring

var closeness := 1.0       ## smaller = closer, for a car much smaller than usual (DriveGarage)
var look_yaw := 0.0   ## [rad] look left (+) / right (-) / back, set by CameraRig.look
var _initialised := false
var _yaw := 0.0
var _yaw_rate := 0.0
var _y := 0.0
var _y_rate := 0.0


func _ready() -> void:
	process_priority = 10   # after the car has been moved this frame


## Exact critically damped step of x towards target (state x, v; omega w).
static func _crit(x: float, v: float, target_x: float, w: float, dt: float) -> Vector2:
	var e := x - target_x
	var c := v + w * e
	var k := exp(-w * dt)
	return Vector2(target_x + (e + c * dt) * k, (v - w * c * dt) * k)


## [rad] Yaw the camera settles behind: where the car points.
func _heading(t: Transform3D, _delta: float) -> float:
	var fwd := -t.basis.z
	return atan2(-fwd.x, -fwd.z)


func _process(delta: float) -> void:
	if target == null:
		return
	var t := target.global_transform
	var car_yaw := _heading(t, delta)
	if not _initialised or t.origin.distance_to(global_position) > 4.0 * (distance + height):
		_yaw = car_yaw
		_yaw_rate = 0.0
		_y = t.origin.y
		_y_rate = 0.0
		_initialised = true
	else:
		var goal := _yaw + wrapf(car_yaw - _yaw, -PI, PI)
		var s := _crit(_yaw, _yaw_rate, goal, yaw_omega, delta)
		_yaw = wrapf(s.x, -PI, PI)
		_yaw_rate = s.y
		var h := _crit(_y, _y_rate, t.origin.y, height_omega, delta)
		_y = h.x
		_y_rate = h.y
	var b := Basis(Vector3.UP, _yaw + look_yaw)
	var base := Vector3(t.origin.x, _y, t.origin.z)
	global_position = base + b * Vector3(0.0, height, distance) * closeness
	var aim := t.origin + Vector3.UP * look_height * closeness + b * Vector3(0.0, 0.0, -look_ahead)
	if global_position.distance_squared_to(aim) > 1.0e-6:
		look_at(aim, Vector3.UP)
