class_name AxisCapture
extends RefCounted
## Watches joypad axes while the player moves one control, and turns the one that moved most
## into a joy_axis binding. Used by the Settings rows and the wheel set-up screen.
## Times are passed in [ms] so tests need no clock.

const RETURN_BAND := 0.15   ## [raw axis units] how near its start the control must come back
const SETTLE_MS := 250      ## [ms] it must then stay still
const MIN_MS := 800         ## [ms] shortest capture

var start_ms := 0
## Axes to ignore, as "device:axis" (a control that is already set).
var ignore: Array[String] = []
var _axes := {}   # "device:axis" -> {device, axis, first, lo, hi, last, dir, ms}


func _init(now_ms: int = 0) -> void:
	start_ms = now_ms


static func axis_key(device: int, axis: int) -> String:
	return "%d:%d" % [device, axis]


func feed(m: InputEventJoypadMotion, now_ms: int) -> void:
	var key := axis_key(m.device, m.axis)
	if ignore.has(key):
		return
	var v := m.axis_value
	if not _axes.has(key):
		_axes[key] = {"device": m.device, "axis": int(m.axis), "first": v, "lo": v, "hi": v, "last": v, "dir": 0.0, "ms": now_ms}
	var a: Dictionary = _axes[key]
	a.lo = minf(a.lo, v)
	a.hi = maxf(a.hi, v)
	a.last = v
	a.ms = now_ms
	if a.dir == 0.0 and absf(v - a.first) > RETURN_BAND:
		a.dir = signf(v - a.first)


## The axis that moved most, or {}.
func best() -> Dictionary:
	var out: Dictionary = {}
	for a: Dictionary in _axes.values():
		if out.is_empty() or a.hi - a.lo > out.hi - out.lo:
			out = a
	return out


static func travel(a: Dictionary) -> float:
	return 0.0 if a.is_empty() else float(a.hi) - float(a.lo)


## The end of the recorded travel the control started from. The first event can come partway
## through a fast press, so this is not simply the first reading.
static func rest_of(a: Dictionary) -> float:
	return a.lo if absf(a.lo - a.first) <= absf(a.hi - a.first) else a.hi


## True once a control moved at least min_travel, came back and stayed there.
func is_done(now_ms: int, min_travel: float) -> bool:
	var a := best()
	if travel(a) < min_travel or now_ms - start_ms < MIN_MS or now_ms - int(a.ms) < SETTLE_MS:
		return false
	return absf(a.last - a.first) < RETURN_BAND or absf(a.last - rest_of(a)) < RETURN_BAND


## The config entry for a channel. `old` keeps its response curve. With left_first the player was
## asked to steer left first, so a reading that went up means the axis is reversed.
static func binding(a: Dictionary, channel: String, old: Dictionary, left_first := false) -> Dictionary:
	var b := {"type": "joy_axis", "device": -1, "index": int(a.axis), "deadzone": 0.02, "curve": 1.0}
	if channel == "steering":
		b.min = -1.0
		b.max = 1.0
		b.deadzone = 0.0
		if left_first and a.dir > 0.0:
			b.invert = true
	else:
		var rest := rest_of(a)
		b.min = snappedf(rest, 0.01)
		b.max = snappedf(a.lo if rest == a.hi else a.hi, 0.01)
	if old.has("curve"):
		b.curve = old.curve
	return b
