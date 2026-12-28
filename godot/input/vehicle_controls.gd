class_name VehicleControls
extends RefCounted
## Normalised driver commands handed to the physics library (MASTER_PROMPT §15).
##
## This is the ONLY thing the vehicle simulation should see from the input layer.
## It holds no device details: a value of 0.5 throttle means "half pedal travel"
## whether it came from a keyboard, a gamepad trigger or a load-cell pedal.
##
## Conventions (dimensionless, so no SI conversion applies here):
##   steering  -1 .. +1  fraction of the steering wheel's lock. +1 = full lock
##                       clockwise as seen by the driver (car turns right).
##                       The physics binding must map this to its own axis
##                       convention (e.g. ISO 8855 has positive steer = left).
##   throttle   0 .. 1   accelerator pedal travel, 0 = released.
##   brake      0 .. 1   brake pedal travel, 0 = released. (Pedal travel, not force.)
##   clutch     0 .. 1   clutch pedal travel, 0 = released (clutch engaged),
##                       1 = fully pressed (clutch disengaged).
##   handbrake  0 .. 1   handbrake lever travel, 0 = released. Rear wheels only, and only on
##                       a car that has one (PHYSICS_MODEL §7.13).
##   gear_up / gear_down true for exactly one update (one physics tick) per press.

var steering: float = 0.0
var throttle: float = 0.0
var brake: float = 0.0
var clutch: float = 0.0
var handbrake: float = 0.0
var gear_up: bool = false
var gear_down: bool = false


func reset() -> void:
	steering = 0.0
	throttle = 0.0
	brake = 0.0
	clutch = 0.0
	handbrake = 0.0
	gear_up = false
	gear_down = false


func to_dict() -> Dictionary:
	return {
		"steering": steering,
		"throttle": throttle,
		"brake": brake,
		"clutch": clutch,
		"handbrake": handbrake,
		"gear_up": gear_up,
		"gear_down": gear_down,
	}
