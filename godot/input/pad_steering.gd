class_name PadSteering
extends RefCounted
## Turns the thumb stick into steering a driver can hold. A stick has a few millimetres of travel for what a wheel does
## in 900 degrees, so passed on directly, full stick at speed is full lock: the front tyres slide and the car runs wide.
##   1. The stick is followed at a limited speed, faster on the way back to the centre.
##   2. Full stick means the most the front tyres can use (SimVehicleAdapter.PadSteerRange). It opens up on the side the
##      car slides to, so a slide can always be caught. The game never steers by itself: a centred stick is straight ahead.
## A driving aid for the pad only; wheel and keyboard do not go through it. The rates are comfort values (ASSUMPTION).

const QUICK := 25.0                  ## [1/s] stick followed almost at once (smoothing 0)
const SLOW := 3.0                    ## [1/s] third of a second from the centre to the end (smoothing 1)
const RETURN := 1.6                  ## the way back to the centre is this much faster
const RANGE_RATE := 3.0              ## [1/s] the usable range changes no faster than this (kerbs, grass edges)

var _stick := 0.0
var _range := Vector2.ONE            ## share of full lock at full stick: x = left, y = right


func reset() -> void:
	_stick = 0.0
	_range = Vector2.ONE


## stick -1..1 (+ = right); usable = PadSteerRange; help and smooth 0..1 from the settings. Returns steering -1..1.
func step(stick: float, usable: Vector2, help: float, smooth: float, delta: float) -> float:
	var rate := lerpf(QUICK, SLOW, smooth)
	if absf(stick) < absf(_stick) or stick * _stick < 0.0:
		rate *= RETURN
	_stick = move_toward(_stick, stick, rate * delta)
	var want := Vector2.ONE.lerp(usable, help)
	_range.x = move_toward(_range.x, want.x, RANGE_RATE * delta)
	_range.y = move_toward(_range.y, want.y, RANGE_RATE * delta)
	return clampf(_stick * (_range.y if _stick > 0.0 else _range.x), -1.0, 1.0)
