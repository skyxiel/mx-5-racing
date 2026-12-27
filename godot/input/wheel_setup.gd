class_name WheelSetup
extends RefCounted
## The steps and rules of "Set up wheel buttons", without any UI (WheelSetupScreen draws it,
## the headless test drives it with fake events).
##
## Works on its own ControlsStore, so nothing reaches the disk before finish().
## Steps: intro, four axes, every button action, summary.

signal changed                       ## redraw: new step, conflict, or note

enum Kind { INTRO, AXIS, BUTTON, DONE }

const PROFILE := "wheel"
const STEER_TRAVEL := 0.25           ## [raw] enough to recognise the wheel turning
const PEDAL_TRAVEL := 0.6            ## [raw]
const AXIS_PRESS := 0.7              ## [raw] a D-pad that a mapping reports as an axis
const AXIS_PROMPTS := {
	"steering": "Turn the wheel LEFT about half a turn, then bring it back to straight",
	"throttle": "Press the THROTTLE all the way down, then let go",
	"brake": "Press the BRAKE all the way down, then let go",
	"clutch": "Press the CLUTCH all the way down, then let go"}

var store: ControlsStore
var steps: Array[Dictionary] = []    ## {kind, id, title, prompt, use}
var index := 0
var note := ""                       ## result of the last capture
var edited := {}                     ## action name -> true for everything set or removed here
## A button that is already used, waiting for replace(): the binding and who has it.
var pending := {}
var pending_users: Array = []
var held := {}                       ## "device:button" -> readable name, buttons down now
var axis_capture: AxisCapture
var _axis_of := {}                   ## channel -> "device:axis" set in this run
var _axis_rest := {}                 ## "device:axis" -> {rest, first} for axis D-pads
var _now := 0


func _init(controls: ControlsStore) -> void:
	store = controls
	steps.append({"kind": Kind.INTRO, "id": "", "title": "Before you start", "prompt": ""})
	for ch: Array in ControlsStore.CHANNELS:
		if ch[2]:
			steps.append({"kind": Kind.AXIS, "id": ch[0], "title": ch[1], "prompt": AXIS_PROMPTS[ch[0]]})
	for a: Array in ControlsStore.button_actions():
		steps.append({"kind": Kind.BUTTON, "id": a[0], "title": a[1], "use": a[2], "channel": a[3],
			"prompt": "Pull the handbrake lever, or press its button. No handbrake? Skip this step" if a[0] == "handbrake" else "Press the button for: " + String(a[1])})
	steps.append({"kind": Kind.DONE, "id": "", "title": "Summary", "prompt": ""})


func step() -> Dictionary:
	return steps[index]


func current_binding() -> Dictionary:
	return binding_of(step())


func binding_of(s: Dictionary) -> Dictionary:
	match int(s.kind):
		Kind.AXIS:
			return store.device_binding(PROFILE, s.id)
		Kind.BUTTON:
			return store.device_binding(PROFILE, s.id) if s.channel else store.command_binding(PROFILE, s.id)
	return {}


func next() -> void:
	_go(index + 1)


## Leaves this action as it is.
func skip() -> void:
	note = "%s left as it was" % step().title if int(step().kind) in [Kind.AXIS, Kind.BUTTON] else ""
	next()


func back() -> void:
	note = ""
	_go(index - 1)


## Straight to the summary, keeping what was set so far.
func to_summary() -> void:
	note = ""
	_go(steps.size() - 1)


## Takes the button away from this action.
func remove() -> void:
	if int(step().kind) != Kind.BUTTON:
		return
	_clear(step().id, step().channel)
	note = "%s has no button" % step().title
	next()


## Gives the pending button to this action and takes it from the ones that had it.
func replace() -> void:
	if pending.is_empty():
		return
	var b := pending
	var names := PackedStringArray()
	for u: Array in pending_users:
		_clear(u[0], u[2])
		names.append(u[1])
	_assign(b, " (taken from %s)" % ", ".join(names))


func finish() -> bool:
	return store.save()


## Feeds a joypad event. Returns true if a step used it, so the menu must not see it.
func handle(event: InputEvent, now_ms: int) -> bool:
	_now = now_ms
	var b := event as InputEventJoypadButton
	var m := event as InputEventJoypadMotion
	if b == null and m == null:
		return false
	if b != null:
		var key := "%d:%d" % [b.device, b.button_index]
		if b.pressed:
			held[key] = ControlsStore.button_name(b.button_index, _device_name(b.device))
		else:
			held.erase(key)
	var hat := _axis_button(m) if m != null else {}
	match int(step().kind):
		Kind.AXIS:
			if m != null:
				axis_capture.feed(m, now_ms)
			return true
		Kind.BUTTON:
			if b != null and b.pressed:
				_captured({"type": "joy_button", "device": -1, "device_name": _device_name(b.device), "index": int(b.button_index)})
			elif not hat.is_empty():
				_captured(hat)
			return true
	return false


## Call every frame: completes an axis step once the control is back at rest.
func tick(now_ms: int) -> void:
	_now = now_ms
	if int(step().kind) != Kind.AXIS:
		return
	var ch := String(step().id)
	if not axis_capture.is_done(now_ms, STEER_TRAVEL if ch == "steering" else PEDAL_TRAVEL):
		return
	var a := axis_capture.best()
	var b := AxisCapture.binding(a, ch, current_binding(), true)
	b["device_name"] = _device_name(a.device)
	store.set_device_binding(PROFILE, ch, b)
	_axis_of[ch] = AxisCapture.axis_key(a.device, a.axis)
	edited[ch] = true
	note = "%s = %s" % [step().title, ControlsStore.describe(b)]
	next()


func _go(i: int) -> void:
	index = clampi(i, 0, steps.size() - 1)
	pending = {}
	pending_users = []
	if int(step().kind) == Kind.AXIS:
		axis_capture = AxisCapture.new(_now)
		for ch: String in _axis_of:
			if ch != step().id:
				axis_capture.ignore.append(_axis_of[ch])
	changed.emit()


func _captured(b: Dictionary) -> void:
	if not pending.is_empty() and ControlsStore.same_control(pending, b):
		replace()
		return
	var users := store.users_of(PROFILE, b, step().id)
	if users.is_empty():
		_assign(b, "")
		return
	pending = b
	pending_users = users
	note = ""
	changed.emit()


func _assign(b: Dictionary, extra: String) -> void:
	var s := step()
	if s.channel:
		store.set_device_binding(PROFILE, s.id, b)
	else:
		store.set_command_binding(PROFILE, s.id, b)
	edited[s.id] = true
	note = "%s = %s%s" % [s.title, ControlsStore.describe(b), extra]
	next()


func _clear(id: String, is_channel: bool) -> void:
	if is_channel:
		store.clear_device_binding(PROFILE, id)
	else:
		store.clear_command_binding(PROFILE, id)
	edited[id] = true


## A D-pad normally arrives as buttons 11-14, but a mapped device can report it as an axis that
## jumps from 0 to +1 or -1. Returns its binding on a press, {} otherwise. Steering and pedal axes
## never count.
func _axis_button(m: InputEventJoypadMotion) -> Dictionary:
	var key := AxisCapture.axis_key(m.device, m.axis)
	var dev := _device_name(m.device)
	for ch: Array in ControlsStore.CHANNELS:
		var b := store.device_binding(PROFILE, ch[0])
		if b.get("type") == "joy_axis" and int(b.get("index", -1)) == int(m.axis) and dev.to_lower().contains(String(b.get("device_name", "")).to_lower()):
			return {}
	var v := m.axis_value
	var press := 0.0
	if not _axis_rest.has(key):
		_axis_rest[key] = {"rest": 0.0 if absf(v) > 0.9 else v, "known": absf(v) <= 0.9, "down": absf(v) > 0.9, "first": v}
		return {}
	var r: Dictionary = _axis_rest[key]
	if not r.known:
		# The first reading was at an end: a D-pad press (it now drops to 0) or a control that rests there.
		if absf(v) < 0.1:
			press = signf(r.first)
			r.down = false
			r.known = true
	elif absf(v - r.rest) < 0.3:
		r.down = false
	elif absf(v - r.rest) >= AXIS_PRESS and not r.down:
		r.down = true
		press = signf(v - r.rest)
	if press == 0.0:
		return {}
	return {"type": "joy_axis", "device": -1, "device_name": dev, "index": int(m.axis),
		"min": snappedf(r.rest, 0.01), "max": press, "deadzone": 0.0, "curve": 1.0}


static func _device_name(device: int) -> String:
	return Input.get_joy_name(device)
