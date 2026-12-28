class_name DroneFlight
extends RefCounted
## How the camera drone flies (ADR-096). A camera, not part of the car's physics: nothing here touches the sim.
##
## Real FPV ("acro"): the sticks turn the drone at a rate and it stays at the angle it was left at, thrust only pushes along
## its own up axis, and air drag slows it. Stick curve: the "Actual" rates formula of Betaflight, the usual flight software.
## Easy: the sticks ask for a speed, the drone keeps itself level. Locked on the car, it travels along and aims by itself.
##
## All figures below are ASSUMED: chosen for a pad's short, self-centring sticks and for filming, not taken from one drone.

const STEP := 1.0 / 240.0             ## [s] longest step
const G := 9.81
const MAX_THRUST := 4.5 * G          ## [m/s2] full throttle
const DRAG := 0.022                  ## [1/m] quadratic: about 150 km/h flat out
const DRAG_LOW := 0.12               ## [1/s] linear
const RATE_MID := 70.0               ## [deg/s] per full stick, near the middle
const RATE_MAX := Vector3(480.0, 300.0, 520.0)   ## [deg/s] at full stick: pitch, yaw, roll
const RATE_EXPO := 0.35
const TURN_TAU := 0.045              ## [s] the frame answers the stick
const MOTOR_TAU := 0.05              ## [s] the motors answer the throttle
const EASY_SPEED := 16.0             ## [m/s] full stick
const EASY_CLIMB := 7.0
const EASY_ACCEL := 14.0             ## [m/s2]
const EASY_YAW := 110.0              ## [deg/s]
const LOCK_LAG := 0.12               ## [s] the car runs this far ahead of the drone's own idea of it
const CLEAR := 0.22                  ## [m] over the ground
const CEILING := 120.0               ## [m] over the ground
const REACH := 160.0                 ## [m] from the car while locked
const CAR_HALF := Vector3(1.15, 1.25, 2.3)   ## [m] kept out of: half width, height, half length

var position := Vector3.ZERO
var velocity := Vector3.ZERO         ## [m/s] over the ground, or beside the car while locked
var attitude := Quaternion.IDENTITY
var easy := true
var locked := true
var pace := 1.0                      ## share of the easy speeds (photo mode is slow and exact)
var tilt := 25.0                     ## [deg] real FPV: the camera looks up from the frame by this much
var look := -12.0                    ## [deg] easy: the camera's own up and down
var roll_extra := 0.0                ## [deg] photo mode
var touching := false
var _yaw := 0.0
var _pitch := 0.0
var _bank := 0.0
var _omega := Vector3.ZERO
var _thrust := G
var _anchor := Vector3.INF           ## where the lock thinks the car is
var _offset := Vector3.ZERO
var _car_v := Vector3.ZERO


## [deg/s] for a stick at -1..1.
static func rate(stick: float, most: float) -> float:
	var a := absf(stick)
	var curve := a * (pow(a, 5.0) * RATE_EXPO + a * (1.0 - RATE_EXPO))
	return signf(stick) * (a * RATE_MID + maxf(most - RATE_MID, 0.0) * curve)


## Pad sticks spring back to the middle, so the middle is hover thrust (a real radio's throttle stays where it is put).
static func thrust_for(stick: float) -> float:
	return G * (1.0 + stick) if stick < 0.0 else G + (MAX_THRUST - G) * (0.45 * stick + 0.55 * stick * stick)


## Puts the drone somewhere, looking at a point.
func place(at: Vector3, aim: Vector3) -> void:
	position = at
	velocity = Vector3.ZERO
	_omega = Vector3.ZERO
	_thrust = G
	_anchor = Vector3.INF
	_bank = 0.0
	var d := aim - at
	_yaw = atan2(-d.x, -d.z)
	_pitch = atan2(d.y, Vector2(d.x, d.z).length())
	look = clampf(rad_to_deg(_pitch), -85.0, 45.0)
	attitude = Quaternion(Vector3.UP, _yaw)


func set_easy(on: bool) -> void:
	if on == easy:
		return
	if on:
		var f := camera_basis() * Vector3.FORWARD
		_yaw = atan2(-f.x, -f.z)
		_pitch = asin(clampf(f.y, -1.0, 1.0))
		look = clampf(rad_to_deg(_pitch), -85.0, 45.0)
		_bank = 0.0
		_anchor = Vector3.INF
	else:
		velocity = _over_ground()
		# Tipped so that the tilted camera goes on looking where it looked.
		attitude = Quaternion(Vector3.UP, _yaw) * Quaternion(Vector3.RIGHT, _pitch - deg_to_rad(tilt))
		_omega = Vector3.ZERO
		_thrust = G
	easy = on


func set_locked(on: bool) -> void:
	if locked and not on:
		velocity = _over_ground()
		look = clampf(rad_to_deg(_pitch), -85.0, 45.0)
	locked = on
	_anchor = Vector3.INF


func _over_ground() -> Vector3:
	return velocity + _car_v if easy and locked else velocity


## sticks: x roll/strafe, y pitch/forward, z yaw, w climb, all -1..1 (right, forward, right, up).
## car: where the car is drawn, car_v: how fast the picture of it moves [m/s]. ground: height under a point.
func step(delta: float, sticks: Vector4, car: Transform3D, car_v: Vector3, ground: Callable) -> void:
	delta = minf(delta, 0.1)
	_car_v = car_v
	if easy and locked:
		_follow(delta, car.origin, car_v)
	var n := maxi(ceili(delta / STEP), 1)
	for k in n:                             # equal parts of this frame, none longer than STEP
		if easy:
			_easy(sticks, car, delta / n)
		else:
			_acro(sticks, delta / n)
	_keep_clear(car, ground)


func _acro(s: Vector4, h: float) -> void:
	var want := Vector3(-rate(s.y, RATE_MAX.x), -rate(s.z, RATE_MAX.y), -rate(s.x, RATE_MAX.z)) * (PI / 180.0)
	_omega += (want - _omega) * (1.0 - exp(-h / TURN_TAU))
	var turn := _omega.length() * h
	if turn > 1e-9:
		attitude = (attitude * Quaternion(_omega.normalized(), turn)).normalized()
	_thrust += (thrust_for(s.w) - _thrust) * (1.0 - exp(-h / MOTOR_TAU))
	velocity += (attitude * Vector3.UP * _thrust + Vector3.DOWN * G - velocity * (DRAG * velocity.length() + DRAG_LOW)) * h
	position += velocity * h


func _easy(s: Vector4, car: Transform3D, h: float) -> void:
	var fwd := Vector3(-sin(_yaw), 0.0, -cos(_yaw))
	var right := Vector3(cos(_yaw), 0.0, -sin(_yaw))
	var want := (right * s.x + fwd * s.y) * EASY_SPEED * pace + Vector3.UP * s.w * EASY_CLIMB * pace
	var push := ((want - velocity) * 4.0).limit_length(EASY_ACCEL)
	velocity += push * h
	if locked:
		var r := _offset.slide(Vector3.UP).length()
		_offset += velocity * h
		var flat := _offset.slide(Vector3.UP)
		if absf(s.y) < 0.05 and r > 0.5 and flat.length() > 0.1:       # sideways is round the car, not away from it
			_offset = flat.normalized() * r + Vector3.UP * _offset.y
		_offset = _offset.limit_length(REACH)
		position = _anchor + _offset
		var aim := car.origin + Vector3.UP * 0.6 - position
		var soft := 1.0 - exp(-h * 9.0)
		if aim.slide(Vector3.UP).length() > 0.3:
			_yaw += wrapf(atan2(-aim.x, -aim.z) - _yaw, -PI, PI) * soft
		_pitch += (atan2(aim.y, aim.slide(Vector3.UP).length()) - _pitch) * soft
	else:
		_yaw -= deg_to_rad(EASY_YAW) * s.z * absf(s.z) * lerpf(pace, 1.0, 0.3) * h
		_pitch += (deg_to_rad(look) - _pitch) * (1.0 - exp(-h * 10.0))
		position += velocity * h
	_bank += (clampf(-push.dot(right) / G * 0.16 - (0.0 if locked else s.z * 0.10), -0.25, 0.25) * pace - _bank) * (1.0 - exp(-h * 5.0))


func _follow(delta: float, car: Vector3, car_v: Vector3) -> void:
	if _anchor == Vector3.INF:
		_anchor = car
		_offset = position - car
		return
	if _anchor.distance_to(car) > 6.0 + LOCK_LAG * car_v.length() * 2.0:
		_anchor = car                       # the car was put somewhere else, or the replay jumped
		return
	_anchor += (car - _anchor) * (1.0 - exp(-delta / LOCK_LAG))


func _keep_clear(car: Transform3D, ground: Callable) -> void:
	var was := position
	var p := car.affine_inverse() * position
	var e := Vector3(p.x / CAR_HALF.x, (p.y - 0.35) / CAR_HALF.y, p.z / CAR_HALF.z)
	var k := e.length()
	if k < 1.0:
		e = e / k if k > 0.05 else Vector3.UP
		position = car * Vector3(e.x * CAR_HALF.x, e.y * CAR_HALF.y + 0.35, e.z * CAR_HALF.z)
		var out := (car.basis * (e / CAR_HALF)).normalized()
		velocity -= out * minf(velocity.dot(out), 0.0)
	var y: float = ground.call(position)
	touching = position.y < y + CLEAR
	if touching:                            # it bumps along and rights itself; a camera drone never breaks here
		position.y = y + CLEAR
		velocity.y = maxf(velocity.y, -0.25 * velocity.y)
		if not easy:
			velocity *= 0.94
			var f := attitude * Vector3.FORWARD
			var level := Quaternion(Vector3.UP, atan2(-f.x, -f.z))
			attitude = attitude.slerp(level, 0.12).normalized()
	elif position.y > y + CEILING:
		position.y = y + CEILING
		velocity.y = minf(velocity.y, 0.0)
	if easy and locked:
		_offset += position - was


func camera_basis() -> Basis:
	if easy:
		return Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, _pitch) * Basis(Vector3.BACK, _bank + deg_to_rad(roll_extra))
	return Basis(attitude) * Basis(Vector3.RIGHT, deg_to_rad(tilt))


## [m/s] over the ground, for the display.
func speed() -> float:
	return _over_ground().length()
