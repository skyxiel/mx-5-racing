class_name DriverSeated
extends RefCounted
## The driver at the wheel: hands that hold the rim and change their grip on long turns, a hand to the gear lever and the
## handbrake, feet on the pedals. Works out a DriverPose from what the car shows; knows the cockpit only through
## `fit` (Mx5Car.driver_fit). Side 0 = left, 1 = right. Display only: it never touches the controls.

const HOME := [PI - 0.05, 0.05]                  ## quarter to three, anticlockwise from the right of the wheel
const REACH := 1.65                              ## [rad] a hand goes round with the wheel this far, then takes a new hold
const AHEAD := 0.55                              ## [rad] and reaches this far back past its place, for a longer pull
const REGRIP_S := 0.17
const TO_LEVER_S := 0.13
const AT_LEVER_S := 0.15
const PADDLE_S := 0.22
const RIM := 0.0165                              ## [m] half the thickness of the rim
const LEAN_FOLLOW := 0.55                        ## how much of the rim's turn the hand takes over: a wrist cannot do it all

var fit := {}

var _hold := [0.0, 0.0]                          ## where on the rim each hand is, turning with the wheel [rad]
var _from := [0.0, 0.0]                          ## changing hold: where it left, standing still [rad]
var _moving := [1.0, 1.0]                        ## 0..1, 1 = holding
var _away := 0.0                                 ## the lever hand: 0 on the wheel, 1 at the lever
var _stay := 0.0                                 ## [s] still to stay at the lever
var _brake_hand := 0.0                           ## 1 = that hand is on the handbrake
var _flick := [0.0, 0.0]                         ## paddles: finger pulls [s] left
var _gear := 0
var _pedal := Vector3.ZERO                       ## clutch, brake, throttle, smoothed
var _head_turn := 0.0
var _was := 0.0


func _init(cockpit: Dictionary, wheel_angle := 0.0) -> void:
	fit = cockpit
	reset(wheel_angle)


func reset(wheel_angle: float, gear := 0) -> void:
	for s in 2:
		_hold[s] = HOME[s] - wheel_angle
		_moving[s] = 1.0
	_away = 0.0
	_stay = 0.0
	_gear = gear
	_was = wheel_angle


## Which hand changes gear: the one on the lever's side.
func lever_side() -> int:
	return 1 if (fit.lever as Vector3).x > (fit.hip as Vector3).x else 0


## wheel: the steering wheel in the car's frame, unturned; angle: its turn, + = left [rad]. pedals: clutch, brake, throttle 0..1.
func step(wheel: Transform3D, angle: float, gear: int, pedals: Vector3, handbrake: float, delta: float) -> DriverPose:
	_change_gear(gear, handbrake, delta)
	_change_hold(angle, delta)
	var p := DriverPose.new()
	var hip: Vector3 = fit.hip
	var eye: Vector3 = fit.eye
	var lean: float = fit.lean
	_head_turn = lerpf(_head_turn, clampf(angle * 0.14, -0.35, 0.35), 1.0 - exp(-delta * 6.0))
	p.pelvis = Transform3D(Basis(Vector3.RIGHT, lean + 0.35), hip)
	p.chest = Transform3D(Basis(Vector3.RIGHT, lean), eye + Vector3(0, -0.208, 0.088))
	p.head = Basis(Vector3.UP, _head_turn)
	var lever := lever_side()
	for s in 2:
		var sgn := -1.0 if s == 0 else 1.0
		var on_rim := _rim_hand(s, wheel, angle)
		p.hand[s] = on_rim
		p.curl[s] = DriverPose.FIST
		if _moving[s] < 1.0:                       # open while it moves round
			p.curl[s] = DriverPose.FIST.lerp(DriverPose.RELAXED, sin(PI * float(_moving[s])))
		if bool(fit.paddles) and _flick[s] > 0.0:  # the fingers pull the paddle
			var k := sin(PI * clampf(float(_flick[s]) / PADDLE_S, 0.0, 1.0))
			p.curl[s] = DriverPose.FIST.lerp(Vector3(0.75, 0.55, 0.55), k)
		if s == lever and _away > 0.0:
			var k := smoothstep(0.0, 1.0, _away)
			var way := on_rim.interpolate_with(_lever_hand(s), k)
			way.origin += Vector3(0, 0.030 * sin(PI * k), 0.045 * sin(PI * k))      # up and back, clear of the rim
			p.hand[s] = way
			p.curl[s] = DriverPose.FIST.lerp(Vector3(0.95, 0.85, 0.50), k)
		p.elbow[s] = Vector3(float(fit.get("elbows", 0.62)) * sgn, -1.0, 0.10)
		p.knee[s] = Vector3(0.16 * sgn, 1.0, -0.2)
	_feet(p, pedals, delta)
	return p


func _change_gear(gear: int, handbrake: float, delta: float) -> void:
	if gear != _gear:
		if bool(fit.paddles):
			_flick[1 if gear > _gear else 0] = PADDLE_S
		else:
			_stay = TO_LEVER_S + AT_LEVER_S
		_gear = gear
	for s in 2:
		_flick[s] = maxf(float(_flick[s]) - delta, 0.0)
	_stay = maxf(_stay - delta, 0.0)
	var pull := handbrake > 0.1 and fit.has("handbrake")
	if pull and _away < 0.05:
		_brake_hand = 1.0
	elif _away <= 0.0:
		_brake_hand = 0.0
	elif pull or _stay > 0.0:                    # from one to the other without the wheel in between
		_brake_hand = move_toward(_brake_hand, 1.0 if pull else 0.0, delta / TO_LEVER_S)
	_away = move_toward(_away, 1.0 if pull or _stay > 0.0 else 0.0, delta / TO_LEVER_S)


func _change_hold(angle: float, delta: float) -> void:
	var turning := signf(angle - _was)
	_was = angle
	var lever := lever_side()
	for s in 2:
		if s == lever and _away > 0.0:           # comes back to where a hand belongs
			_hold[s] = float(HOME[s]) - angle
			_moving[s] = 1.0
			continue
		if _moving[s] < 1.0:
			_moving[s] = minf(float(_moving[s]) + delta / REGRIP_S, 1.0)
			continue
		var off: float = float(_hold[s]) + angle - float(HOME[s])
		var other_busy: bool = _moving[1 - s] < 1.0 or (1 - s == lever and _away > 0.0)
		if absf(off) > REACH + 0.6 or (absf(off) > REACH and not other_busy) or (absf(off) > 0.35 and absf(angle) < 0.15 and not other_busy):
			_from[s] = float(_hold[s]) + angle
			_hold[s] = float(HOME[s]) - (turning if absf(angle) > 0.15 else 0.0) * AHEAD - angle
			_moving[s] = 0.0


## The hand on the rim, in the car's frame.
func _rim_hand(s: int, wheel: Transform3D, angle: float) -> Transform3D:
	var at: float = float(_hold[s]) + angle
	var lift := 0.0
	if _moving[s] < 1.0:
		var k := smoothstep(0.0, 1.0, float(_moving[s]))
		at = lerpf(float(_from[s]), at, k)
		lift = sin(PI * k)
	var r: float = fit.rim_r
	var out := Vector3(cos(at), sin(at), 0)
	var turned: float = float(HOME[s]) + (at - float(HOME[s])) * LEAN_FOLLOW
	var o := Vector3(cos(turned), sin(turned), 0)
	var thumb := Vector3.BACK.cross(o) if s == 1 else o.cross(Vector3.BACK)
	var hand := DriverPose.grip(s, out * (r + 0.004) + Vector3(0, 0, 0.055 * lift), RIM, -o * 0.80 - Vector3.BACK * 0.60, thumb)
	return wheel * hand


func _lever_hand(s: int) -> Transform3D:
	var sgn := -1.0 if s == 0 else 1.0
	var at: Vector3 = fit.lever
	at.z += 0.018 * (1.0 if _gear % 2 == 0 else -1.0)    # odd gears forward, even back
	var knob := DriverPose.grip(s, at, 0.022, Vector3(0.15 * -sgn, -0.95, -0.25), Vector3(-sgn, 0, -0.25))
	if _brake_hand <= 0.0 or not fit.has("handbrake"):
		return knob
	return knob.interpolate_with(DriverPose.grip(s, fit.handbrake, 0.015, Vector3(-0.35 * sgn, -0.94, 0.0), Vector3(-0.8 * sgn, 0.0, -0.6)), _brake_hand)


func _feet(p: DriverPose, pedals: Vector3, delta: float) -> void:
	if not bool(fit.paddles) and _stay > 0.0:
		pedals.x = 1.0                             # the clutch goes down for a gear change
	var k := 1.0 - exp(-delta * 22.0)
	_pedal = _pedal.lerp(pedals, k)
	var pads: Array = fit.pedals
	var rest: Vector3 = (pads[0] as Vector3) + Vector3(-0.085, -0.01, 0.02)
	var left := rest.lerp(pads[0], smoothstep(0.0, 0.25, _pedal.x)) + Vector3(0, -0.3, -1.0) * (0.020 * _pedal.x)
	var braking := smoothstep(0.02, 0.15, _pedal.y)
	var right := (pads[2] as Vector3).lerp(pads[1], braking) + Vector3(0, -0.3, -1.0) * (0.022 * maxf(_pedal.y, _pedal.z * (1.0 - braking)))
	right.z += 0.03 * sin(PI * braking)          # over the edge of the pedal between the two
	if fit.get("left_brake", false):             # a kart: one foot for each pedal
		left = (pads[1] as Vector3) + Vector3(0, -0.3, -1.0) * (0.022 * _pedal.y)
		right = (pads[2] as Vector3) + Vector3(0, -0.3, -1.0) * (0.022 * _pedal.z)
	for s in 2:
		var tilt := Basis(Vector3.RIGHT, 0.80 - 0.10 * (_pedal.x if s == 0 else maxf(_pedal.y, _pedal.z)))
		p.foot[s] = Transform3D(tilt, (left if s == 0 else right) - tilt * Vector3(0, -DriverMesh.ANKLE_Y, -0.115))
