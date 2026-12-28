class_name BindingCapture
extends Node
## Waits for the key, button or axis to bind, then stores it.

const WAIT_MS := 8000            ## a pad has no Esc key: without a press the question goes away
const STICK_PRESS := 0.7         ## [raw] a stick or trigger pushed this far counts as a button

var bind: Dictionary = {}    ## active capture: {kind: "axis"|"button"|"key"|"action"|"cmdkey", ...}
var _page: ControlsPage
var _label: Label


func _init(page: ControlsPage, label: Label) -> void:
	_page = page
	_label = label


func start(b: Dictionary) -> void:
	bind = b
	bind["t0"] = Time.get_ticks_msec()
	bind["capture"] = AxisCapture.new(bind.t0)
	var what := {"axis": "Move the control through its full travel, then let go (5 s).",
		"button": "Press the button.", "cmd": "Press the wheel or pad button.", "action": "Press a key.", "cmdkey": "Press a key."}
	_label.text = "Binding %s: %s  (%s)" % [b.title, what.get(b.kind, ""), "Esc or any pad button cancels" if b.kind in ["action", "cmdkey"] else "Esc cancels, or wait %d s" % (WAIT_MS / 1000)]
	_page.ensure_control_visible(_label)


func stop() -> void:
	bind = {}
	_label.text = ""


func _input(event: InputEvent) -> void:
	if bind.is_empty():
		return
	var kind := String(bind.kind)
	if event is InputEventKey and event.pressed and not event.echo:
		var code := int((event as InputEventKey).physical_keycode)
		get_viewport().set_input_as_handled()
		if code == KEY_ESCAPE:
			stop()
			return
		if kind in ["action", "cmdkey"]:
			_take_key(code)
		return
	if event is InputEventJoypadButton and event.pressed and kind in ["button", "cmd"]:
		get_viewport().set_input_as_handled()
		_take_button(event as InputEventJoypadButton, kind)
		return
	if event is InputEventJoypadButton and event.pressed and kind in ["action", "cmdkey"]:
		get_viewport().set_input_as_handled()
		stop()
		return
	if event is InputEventJoypadMotion and kind in ["button", "cmd"]:
		get_viewport().set_input_as_handled()
		var m := event as InputEventJoypadMotion
		if _page.edit_profile == "gamepad" and not RawInputState.wheels.has(m.device) and absf(m.axis_value) > STICK_PRESS:
			_take({"type": "joy_axis", "device": -1, "index": int(m.axis), "min": 0.0, "max": signf(m.axis_value), "deadzone": 0.1}, kind)
		return
	if event is InputEventJoypadMotion and kind == "axis":
		get_viewport().set_input_as_handled()
		(bind.capture as AxisCapture).feed(event as InputEventJoypadMotion, Time.get_ticks_msec())


func _take_button(e: InputEventJoypadButton, kind: String) -> void:
	var p := _page.edit_profile
	var nb := {"type": "joy_button", "device": -1, "index": int(e.button_index)}
	if p == "wheel":
		nb["device_name"] = Input.get_joy_name(e.device)
	_take(nb, kind)


func _take(nb: Dictionary, kind: String) -> void:
	var p := _page.edit_profile
	var id := String(bind.get("channel", bind.get("command", "")))
	var store := _page.store
	var users := store.users_of(p, nb, id)
	var set_it := func() -> void:
		if kind == "button":
			store.set_device_binding(p, id, nb)
		else:
			store.set_command_binding(p, id, nb)
	var free_it := func() -> void:
		for u: Array in users:
			if u[2]:
				store.clear_device_binding(p, u[0])
			else:
				store.clear_command_binding(p, u[0])
	_apply(ControlsStore.describe(nb), users, set_it, free_it)


func _take_key(code: int) -> void:
	var id := String(bind.get("action", bind.get("command", "")))
	var users := ControlsStore.key_users(code, id, Game.settings)
	var driving: bool = bind.kind == "action"
	var set_it := func() -> void:
		if driving:
			ControlsStore.save_keybind(id, code)
		else:
			Game.settings.set_key(id, code)
	var free_it := func() -> void:
		for u: Array in users:
			if u[2]:
				ControlsStore.free_key(u[0], code)
			else:
				Game.settings.set_key(u[0], KEY_NONE)
	_apply(OS.get_keycode_string(code), users, set_it, free_it)


## Stores the binding, asking first if something else already uses it. The pause control is never
## taken away: there must always be a way out of the car.
func _apply(control: String, users: Array, set_it: Callable, free_it: Callable) -> void:
	var title := String(bind.title)
	var done := func() -> void:
		set_it.call()
		Game.toast("%s = %s" % [title, control])
		_finish()
	if users.is_empty():
		done.call()
		return
	stop()
	var names := ", ".join(PackedStringArray(users.map(func(u: Array) -> String: return u[1])))
	var pause := users.any(func(u: Array) -> bool: return String(u[0]).begins_with("pause"))
	var text := "It is already used for: %s. Keep both and one press does both." % names
	text += " Pause cannot lose its control, so give it another one first if you want this." if pause else " Replace takes it away from the other."
	_page.screen.confirm("%s is in use" % control, text, "" if pause else "Replace", func() -> void:
		free_it.call()
		done.call(), "Keep both", done)


func _process(_delta: float) -> void:
	if bind.is_empty():
		return
	InputMapper.hold_commands()   # the drive scene must not act on the button being bound
	if String(bind.kind) == "axis":
		var now := Time.get_ticks_msec()
		var cap: AxisCapture = bind.capture
		if cap.is_done(now, 0.6) or now - int(bind.t0) > 5000:
			_finish_axis(cap.best())
	elif Time.get_ticks_msec() - int(bind.t0) > WAIT_MS:
		stop()


func _finish_axis(a: Dictionary) -> void:
	if AxisCapture.travel(a) < 0.3:
		_label.text = "Nothing moved enough. Try again."
		bind = {}
		return
	var p := _page.edit_profile
	var ch := String(bind.channel)
	var nb := AxisCapture.binding(a, ch, _page.store.device_binding(p, ch))
	if p == "wheel":
		nb["device_name"] = Input.get_joy_name(int(a.device))
	_page.store.set_device_binding(p, ch, nb)
	Game.toast("%s = axis %d (%.2f -> %.2f)" % [bind.title, a.axis, nb.min, nb.max])
	_finish()


func _finish() -> void:
	stop()
	_page.save_controls(true)
