class_name AxisCalibration
extends RefCounted
## Turns one raw axis reading into a normalised value (MASTER_PROMPT §15).
##
## Pipeline, in this order:
##   1. range:    raw_min..raw_max -> 0..1   (raw_min may be larger than raw_max:
##                that is how a pedal that rests at +1 and reads -1 when pressed
##                is described)
##   2. invert:   t -> 1 - t
##   3. bipolar:  0..1 -> -1..1             (steering only)
##   4. dead zone on the magnitude, then rescaled so the output still reaches 1
##   5. saturation: the travel at which the output reaches 1 (1 = the end of the travel)
##   6. response curve: out = in ^ curve    (1 = linear, >1 = finer near rest/centre)
##
## Pure maths, no device access, so it can be unit-tested headless.

var raw_min: float = -1.0
var raw_max: float = 1.0
var invert: bool = false
## Fraction of the normalised travel (0..1 magnitude) ignored around rest/centre.
var deadzone: float = 0.0
## Fraction of the travel (0..1 magnitude) where the output is already full. Must be above the dead zone.
var saturation: float = 1.0
## Exponent of the response curve. Must be > 0.
var curve: float = 1.0
## true for a centred axis (steering, -1..1), false for a pedal (0..1).
var bipolar: bool = false


func apply(raw: float) -> float:
	var span: float = raw_max - raw_min
	if is_zero_approx(span):
		return 0.0
	var t: float = clampf((raw - raw_min) / span, 0.0, 1.0)
	if invert:
		t = 1.0 - t
	if bipolar:
		var x: float = t * 2.0 - 1.0
		return signf(x) * shape(absf(x))
	return shape(t)


## Dead zone + response curve on a magnitude in 0..1. Also used for digital
## sources, where it is the identity for 0 and 1.
func shape(magnitude: float) -> float:
	var m: float = clampf(magnitude, 0.0, 1.0)
	if m <= deadzone:
		return 0.0
	if m >= saturation:
		return 1.0
	var u: float = (m - deadzone) / (saturation - deadzone)
	return clampf(pow(u, curve), 0.0, 1.0)


## Fills the fields from a config dictionary; returns a list of problems found.
func load_from(d: Dictionary, is_bipolar: bool) -> PackedStringArray:
	var problems := PackedStringArray()
	bipolar = is_bipolar
	raw_min = float(d.get("min", -1.0 if is_bipolar else 0.0))
	raw_max = float(d.get("max", 1.0))
	invert = bool(d.get("invert", false))
	deadzone = float(d.get("deadzone", 0.0))
	saturation = float(d.get("saturation", 1.0))
	curve = float(d.get("curve", 1.0))
	if is_equal_approx(raw_min, raw_max):
		problems.append("min and max are equal (%s)" % raw_min)
	if deadzone < 0.0 or deadzone >= 0.95:
		problems.append("deadzone %s outside 0..0.95, clamped" % deadzone)
		deadzone = clampf(deadzone, 0.0, 0.95)
	if saturation > 1.0 or saturation < deadzone + 0.05:
		problems.append("saturation %s must be between the dead zone and 1, set to 1" % saturation)
		saturation = 1.0
	if curve <= 0.0:
		problems.append("curve %s must be > 0, set to 1" % curve)
		curve = 1.0
	return problems
