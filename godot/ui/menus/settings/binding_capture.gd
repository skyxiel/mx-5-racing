class_name BindingCapture
extends Node
## Waits for the key, button or axis to bind, then stores it.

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
	_label.text = "Binding %s: %s  (Esc cancels)" % [b.title, what.get(b.kind, "")]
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
		if kind == "action":
			ControlsStore.save_keybind(String(bind.action), code)
			Game.toast("%s = %s" % [bind.title, OS.get_keycode_string(code)])
			_finish()
		elif kind == "cmdkey":
			Game.settings.set_key(String(bind.command), code)
			Game.toast("%s = %s" % [bind.title, OS.get_keycode_string(code)])
			_finish()
		return
	if event is InputEventJoypadButton and event.pressed and kind in ["button", "cmd"]:
		get_viewport().set_input_as_handled()
		_take_button(event as InputEventJoypadButton, kind)
		return
	if event is InputEventJoypadMotion and kind == "axis":
		get_viewport().set_input_as_handled()
		(bind.capture as AxisCapture).feed(event as InputEventJoypadMotion, Time.get_ticks_msec())


func _take_button(e: InputEventJoypadButton, kind: String) -> void:
	var p := _page.edit_profile
	var nb := {"type": "joy_button", "device": -1, "index": int(e.button_index)}
	if p == "wheel":
		nb["device_name"] = Input.get_joy_name(e.device)
	if kind == "button":
		_page.store.set_device_binding(p, String(bind.channel), nb)
	else:
		_page.store.set_command_binding(p, String(bind.command), nb)
	var used := PackedStringArray()
	for u: Array in _page.store.users_of(p, nb, String(bind.get("channel", bind.get("command", "")))):
		used.append(u[1])
	var also := "" if used.is_empty() else "  (also used for %s)" % ", ".join(used)
	Game.toast("%s = %s%s" % [bind.title, ControlsStore.describe(nb), also], 2.5 if used.is_empty() else 5.0, Ui.TEXT if used.is_empty() else Ui.WARN)
	_finish()


func _process(_delta: float) -> void:
	if bind.is_empty():
		return
	InputMapper.hold_commands()   # the drive scene must not act on the button being bound
	if String(bind.kind) == "axis":
		var now := Time.get_ticks_msec()
		var cap: AxisCapture = bind.capture
		if cap.is_done(now, 0.6) or now - int(bind.t0) > 5000:
			_finish_axis(cap.best())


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
