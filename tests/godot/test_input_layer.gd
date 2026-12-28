extends SceneTree
## Headless self-test of the input layer (godot/input). No devices needed.
## Run from the repo root:
##   godot --headless --path . --script res://tests/godot/test_input_layer.gd
## Exit code 0 = all passed, 1 = a check failed.

var _failures: int = 0
var _checks: int = 0
## A GDScript runtime error aborts the current test function but not the run,
## so each test bumps this at its end and a missing bump counts as a failure.
var _completed: int = 0


func _initialize() -> void:
	_test_calibration()
	_test_default_config()
	_test_bad_config()
	_test_mapper()
	_test_command_list()
	_test_old_file()
	_test_store_rules()
	_test_menu_input()
	_test_hat_axis()
	_test_handbrake()
	_test_presets_and_clashes()
	_test_pad_layout()
	_test_pad_choice()
	# From here on the tree runs, so fake events travel through Input like real ones.
	await process_frame
	await _test_wizard_events()
	await _test_wizard_screen()
	_true("all 15 test functions ran to the end (no script errors)", _completed == 15)
	print("input layer tests: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _near(name: String, got: float, want: float, tol: float = 1e-5) -> void:
	_checks += 1
	if absf(got - want) > tol:
		_failures += 1
		printerr("FAIL %s: got %f, want %f" % [name, got, want])


func _true(name: String, cond: bool) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("FAIL " + name)


func _test_calibration() -> void:
	var pedal := AxisCalibration.new()
	pedal.load_from({"min": 1.0, "max": -1.0}, false)
	_near("reversed pedal at rest", pedal.apply(1.0), 0.0)
	_near("reversed pedal half", pedal.apply(0.0), 0.5)
	_near("reversed pedal full", pedal.apply(-1.0), 1.0)
	_near("pedal beyond range clamps", pedal.apply(-1.2), 1.0)

	var shaped := AxisCalibration.new()
	shaped.load_from({"min": 0.0, "max": 1.0, "deadzone": 0.1, "curve": 2.0}, false)
	_near("inside dead zone", shaped.apply(0.05), 0.0)
	_near("dead zone rescale + curve", shaped.apply(0.55), 0.25)  # ((0.55-0.1)/0.9)^2
	_near("full travel still 1", shaped.apply(1.0), 1.0)

	var steer := AxisCalibration.new()
	steer.load_from({"min": -1.0, "max": 1.0, "deadzone": 0.1}, true)
	_near("steer centre", steer.apply(0.0), 0.0)
	_near("steer left lock", steer.apply(-1.0), -1.0)
	_near("steer right lock", steer.apply(1.0), 1.0)
	_near("steer symmetric", steer.apply(-0.5), -steer.apply(0.5))

	var inv := AxisCalibration.new()
	inv.load_from({"min": -1.0, "max": 1.0, "invert": true}, true)
	_near("inverted steer", inv.apply(1.0), -1.0)

	var bad := AxisCalibration.new()
	var problems := bad.load_from({"min": 0.0, "max": 0.0, "deadzone": 2.0, "curve": -1.0}, false)
	_true("bad calibration reports 3 problems", problems.size() == 3)
	_near("degenerate range gives 0", bad.apply(0.5), 0.0)
	_completed += 1


func _test_default_config() -> void:
	var cfg := ControlsConfig.load_file("res://config/controls/default_controls.json")
	for p: String in cfg.problems:
		printerr("  config problem: " + p)
	_true("default config loads without problems", cfg.problems.is_empty())
	_true("default config valid", cfg.is_valid())
	_true("three profiles", cfg.profiles.size() == 3)
	for pname: String in cfg.profiles:
		for ch: StringName in ControlsConfig.ANALOG_CHANNELS + ControlsConfig.BUTTON_CHANNELS:
			_true("%s.%s has a binding" % [pname, ch], not (cfg.profiles[pname] as ControlsConfig.Profile).bindings(ch).is_empty())
	_completed += 1


func _test_bad_config() -> void:
	var path := "user://test_bad_controls.json"
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string('{"schema_version": 1, "active_profile": "nope", "profiles": {"p": {'
		+ '"steering": [{"type": "joy_axis", "index": 99}, {"type": "teleport"}],'
		+ '"throttle": [{"type": "action", "action": "not_an_action"}]}}}')
	f.close()
	var cfg := ControlsConfig.load_file(path)
	_true("bad config reports problems", cfg.problems.size() >= 5)
	_true("bad config falls back to first profile", cfg.active_profile == "p")
	_true("bad bindings dropped", cfg.active().bindings(&"steering").is_empty())
	var missing := ControlsConfig.load_file("res://does/not/exist.json")
	_true("missing file is invalid", not missing.is_valid() and not missing.problems.is_empty())
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	_completed += 1


func _test_mapper() -> void:
	var m := InputMapper.new()
	m.auto_update = false
	m.load_config()  # what _ready does; the tree isn't running inside _initialize
	_true("mapper profile keyboard", m.config.active_profile == "keyboard")

	var c := m.update(0.1)
	_near("idle steering", c.steering, 0.0)
	_near("idle throttle", c.throttle, 0.0)

	Input.action_press(&"steer_right")
	c = m.update(0.1)
	_near("key steer slews at 2.5/s", c.steering, 0.25)
	for i: int in 10:
		c = m.update(0.1)
	_near("key steer reaches full lock", c.steering, 1.0)
	Input.action_release(&"steer_right")
	Input.action_press(&"steer_left")
	c = m.update(0.1)
	_near("key steer reverses through rate", c.steering, 0.75)
	Input.action_release(&"steer_left")

	Input.action_press(&"throttle")
	Input.action_press(&"brake")
	c = m.update(1.0)
	_near("key throttle full", c.throttle, 1.0)
	_near("key brake full", c.brake, 1.0)
	Input.action_release(&"throttle")
	Input.action_release(&"brake")

	Input.action_press(&"gear_up")
	c = m.update(0.01)
	_true("gear up fires on press", c.gear_up)
	c = m.update(0.01)
	_true("gear up fires once while held", not c.gear_up)
	Input.action_release(&"gear_up")
	c = m.update(0.01)
	Input.action_press(&"gear_up")
	c = m.update(0.01)
	_true("gear up fires again after release", c.gear_up)
	Input.action_release(&"gear_up")

	_true("switch to gamepad profile", m.set_profile("gamepad"))
	c = m.update(0.01)
	_near("gamepad profile with no pad: steering 0", c.steering, 0.0)
	_near("gamepad profile with no pad: throttle 0", c.throttle, 0.0)
	_true("unknown profile rejected", not m.set_profile("nope"))
	m.cycle_profile()
	_true("cycle gamepad -> wheel", m.config.active_profile == "wheel")
	m.free()
	_completed += 1


# ------------------------------------------------- wheel set-up (2026-12-25) --

const TMX := "44F B67F"


func _store(name: String) -> ControlsStore:
	var path := "user://%s.json" % name
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	return ControlsStore.open(path)


func _tmx_button(i: int) -> Dictionary:
	return {"type": "joy_button", "device": -1, "device_name": TMX, "index": i}


func _test_command_list() -> void:
	var names := ControlsConfig.COMMANDS
	_true("command names are unique", names.all(func(n: StringName) -> bool: return names.count(n) == 1))
	_true("every command has a title", ControlsStore.COMMAND_TITLES.size() == names.size())
	_true("every menu command feeds an action", ControlsConfig.COMMAND_INFO.all(func(c: Array) -> bool:
		return c[2] != ControlsConfig.Use.MENU or MenuInput.ACTIONS.has(String(c[0]))))
	_true("names: paddle, D-pad, plain, pad", ControlsStore.describe(_tmx_button(0)) == "Left paddle (button 0)"
		and ControlsStore.describe(_tmx_button(11)) == "D-pad up" and ControlsStore.describe(_tmx_button(7)) == "Button 7"
		and ControlsStore.describe({"type": "joy_button", "index": 0}) == "A / Cross (button 0)")
	# A button shared by driving and menu commands fires only the driving one from the mapper.
	var m := InputMapper.new()
	m.auto_update = false
	m.load_config()
	m.set_profile("wheel")
	var raw := RawInputState.new()
	var j := RawInputState.Joypad.new()
	j.name = TMX
	j.buttons.resize(JOY_BUTTON_MAX)
	raw.joypads.append(j)
	m.commands_from(raw)
	j.buttons[12] = 1
	_true("shared D-pad down fires reset_car only", m.commands_from(raw) == [&"reset_car"])
	# Hold commands.
	m.config.active().commands[&"look_left"] = [InputBinding.from_dict(_tmx_button(12), false, PackedStringArray())]
	m._snapshot = raw
	_true("look_left held", m.command_held(&"look_left"))
	j.buttons[12] = 0
	_true("look_left released", not m.command_held(&"look_left"))
	m.free()
	_completed += 1


## A controls.json saved before the new commands existed.
func _test_old_file() -> void:
	var path := "user://test_old_controls.json"
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ControlsStore.DEFAULT_PATH))
	for p: String in d.profiles:
		if d.profiles[p].has("commands"):
			for cmd: String in MenuInput.ACTIONS:
				d.profiles[p].commands.erase(cmd)
	d.profiles.wheel.commands.pause[0].index = 6
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()
	_true("old file loads without problems", ControlsConfig.load_file(path).problems.is_empty())
	var s := ControlsStore.open(path)
	_true("old file keeps its own buttons", int(s.command_binding("wheel", "pause").index) == 6)
	_true("old file gets the menu defaults", int(s.command_binding("wheel", "menu_back").get("index", -1)) == 1)
	s.clear_command_binding("wheel", "menu_back")
	s.clear_command_binding("wheel", "garage")
	s.save()
	_true("cleared stays cleared after reload", ControlsStore.open(path).command_binding("wheel", "menu_back").is_empty())
	_true("file with cleared commands loads", ControlsConfig.load_file(path).problems.is_empty())
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	_completed += 1


func _test_store_rules() -> void:
	var s := _store("test_rules")
	var ids := func(b: Dictionary, except: String) -> Array: return s.users_of("wheel", b, except).map(func(u: Array) -> String: return u[0])
	_true("paddle is used by gear_down", ids.call(_tmx_button(0), "camera_next") == ["gear_down"])
	_true("driving button is free for the menus", ids.call(_tmx_button(12), "menu_left") == ["menu_down"])
	_true("pause clashes with driving and menu buttons", ids.call(_tmx_button(12), "pause") == ["reset_car", "menu_down"])
	_true("same number on another device is free", ids.call({"type": "joy_button", "device_name": "Shifter", "index": 0}, "camera_next").is_empty())
	_completed += 1


func _button(device: int, i: int, pressed: bool) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.device = device
	e.button_index = i as JoyButton
	e.pressed = pressed
	return e


func _motion(device: int, axis: int, v: float) -> InputEventJoypadMotion:
	var e := InputEventJoypadMotion.new()
	e.device = device
	e.axis = axis as JoyAxis
	e.axis_value = v
	return e


func _test_menu_input() -> void:
	var s := _store("test_menu")
	MenuInput.apply(s, {0: TMX, 1: "Xbox Controller"})
	_true("left paddle selects", _button(0, 0, true).is_action_pressed(&"ui_accept"))
	_true("right paddle goes back", _button(0, 1, true).is_action_pressed(&"ui_cancel"))
	_true("wheel D-pad moves", _button(0, 11, true).is_action_pressed(&"ui_up") and _button(0, 14, true).is_action_pressed(&"ui_right"))
	_true("steering does not move the menu", not _motion(0, 0, 1.0).is_action(&"ui_right") and not _motion(0, 0, -1.0).is_action(&"ui_left"))
	_true("brake does not move the menu", not _motion(0, 1, 1.0).is_action(&"ui_down") and not _motion(0, 1, -1.0).is_action(&"ui_up"))
	_true("pad stick and A still work", _motion(1, 0, 1.0).is_action(&"ui_right") and _button(1, 0, true).is_action_pressed(&"ui_accept"))
	s.set_command_binding("wheel", "menu_accept", _tmx_button(5))
	MenuInput.apply(s, {0: TMX})
	_true("rebound select replaces the paddle", _button(0, 5, true).is_action_pressed(&"ui_accept") and not _button(0, 0, true).is_action_pressed(&"ui_accept"))
	var key := InputEventKey.new()
	key.keycode = KEY_ENTER
	key.pressed = true
	_true("keyboard Enter still selects", key.is_action_pressed(&"ui_accept"))
	_completed += 1


## A D-pad that a device mapping reports as an axis.
func _test_hat_axis() -> void:
	var w := WheelSetup.new(_store("test_hat"))
	while w.step().id != "look_left":
		w.next()
	w.handle(_motion(0, 6, -1.0), 0)       # first event ever: could also be a resting pedal
	_true("first end reading waits", w.step().id == "look_left")
	w.handle(_motion(0, 6, 0.0), 0)
	_true("hat axis binds its negative half", w.step().id == "look_right" and w.store.command_binding("wheel", "look_left").max == -1.0)
	w.handle(_motion(0, 6, 1.0), 0)
	_true("then a press binds at once", w.step().id == "look_back" and w.store.command_binding("wheel", "look_right").max == 1.0)
	w.handle(_motion(0, 6, 0.0), 0)
	w.handle(_motion(0, 6, 1.0), 0)
	_true("same half again is a clash", w.pending_users.size() == 1 and w.pending_users[0][0] == "look_right")
	_completed += 1


class Forwarder:
	extends Node
	var setup: WheelSetup
	var now := 0

	func _input(event: InputEvent) -> void:
		setup.handle(event, now)


func _send(e: InputEvent) -> void:
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	await process_frame


func _press(i: int) -> void:
	await _send(_button(0, i, true))
	await _send(_button(0, i, false))


func _pedal(f: Forwarder, axis: int) -> void:
	f.now += 1000
	for v: float in [0.8, 0.0, -1.0, 0.0, 1.0]:
		await _send(_motion(0, axis, v))
	f.now += 1000
	f.setup.tick(f.now)


func _test_wizard_events() -> void:
	var s := _store("test_wizard")
	var f := Forwarder.new()
	f.setup = WheelSetup.new(s)
	root.add_child(f)
	var w := f.setup
	await _press(5)
	_true("intro does not take buttons", w.index == 0 and w.edited.is_empty())
	w.next()
	_true("steering first", w.step().id == "steering")
	for v: float in [0.02, 0.4, 0.03]:   # told to turn left, reads positive
		await _send(_motion(0, 0, v))
	w.tick(300)
	_true("steering waits until the wheel is still", w.step().id == "steering")
	f.now = 2000
	w.tick(f.now)
	_true("reversed steering detected", w.step().id == "throttle" and s.device_binding("wheel", "steering").get("invert") == true)
	await _send(_motion(0, 0, -1.0))   # steering again must not become the throttle
	await _send(_motion(0, 0, 0.0))
	await _pedal(f, 5)
	var t := s.device_binding("wheel", "throttle")
	_true("throttle axis, rest and full", w.step().id == "brake" and int(t.index) == 5 and t.min == 1.0 and t.max == -1.0)
	await _pedal(f, 6)
	w.skip()
	_true("skipped clutch keeps its axis", w.step().id == "handbrake" and int(s.device_binding("wheel", "clutch").index) == 2)
	await _send(_motion(0, 2, 1.0))
	await _send(_motion(0, 2, -1.0))
	_true("the clutch pedal is not taken as a handbrake", w.step().id == "handbrake")
	w.skip()
	await _send(_button(0, 4, true))
	_true("held button is shown", w.held.size() == 1)
	await _send(_button(0, 4, false))
	_true("gear_up bound, held cleared", w.step().id == "gear_down" and int(s.device_binding("wheel", "gear_up").index) == 4 and w.held.is_empty())
	await _press(4)
	_true("used button asks first", w.step().id == "gear_down" and w.pending_users.size() == 1 and int(s.device_binding("wheel", "gear_up").index) == 4)
	await _press(3)
	_true("another button instead resolves it", w.step().id == "pause" and w.pending.is_empty() and int(s.device_binding("wheel", "gear_down").index) == 3)
	await _press(3)
	await _press(3)
	_true("same button twice replaces", w.step().id == "reset_car" and int(s.command_binding("wheel", "pause").index) == 3 and s.device_binding("wheel", "gear_down").is_empty())
	w.back()
	_true("back returns to pause", w.step().id == "pause")
	w.remove()
	_true("no button for this", s.command_binding("wheel", "pause").is_empty())
	_true("nothing written before finish", not FileAccess.file_exists(s.path))
	w.to_summary()
	await _press(9)
	_true("summary does not take buttons", w.step().kind == WheelSetup.Kind.DONE)
	_true("finish writes", w.finish() and FileAccess.file_exists(s.path))
	var cfg := ControlsConfig.load_file(s.path)
	_true("saved file loads clean %s" % [cfg.problems], cfg.problems.is_empty())
	_true("gear_down keeps its key", cfg.profiles["wheel"].bindings(&"gear_down").size() == 1)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(s.path))
	f.queue_free()
	_completed += 1


## The real screen, on the running tree. Loaded by path: this script compiles before the autoloads exist.
func _test_wizard_screen() -> void:
	var game := root.get_node_or_null("Game")
	_true("Game autoload is there", game != null)
	var had_file := FileAccess.file_exists(ControlsStore.USER_PATH)
	var screen: Control = load("res://godot/ui/menus/wheel_setup_screen.gd").new()
	game.push_screen(screen)
	await process_frame
	await process_frame
	var w: WheelSetup = screen.setup
	while w.step().id != "camera_next":
		w.next()
	await _press(7)
	_true("screen: event binds and moves on", w.step().id == "look_left" and int(w.store.command_binding("wheel", "camera_next").index) == 7)
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.physical_keycode = KEY_ESCAPE
	esc.pressed = true
	await _send(esc)
	_true("screen: first Esc asks", game.top_screen() == screen)
	esc = esc.duplicate()
	esc.pressed = false
	await _send(esc)
	esc = esc.duplicate()
	esc.pressed = true
	await _send(esc)
	_true("screen: second Esc cancels", game.top_screen() == null)
	_true("screen: cancel wrote nothing", FileAccess.file_exists(ControlsStore.USER_PATH) == had_file)
	_completed += 1


# ------------------------------------------------ handbrake and presets (2026-12-27) --

func _pad(name: String) -> RawInputState.Joypad:
	var j := RawInputState.Joypad.new()
	j.name = name
	j.axes.resize(JOY_AXIS_MAX)
	j.buttons.resize(JOY_BUTTON_MAX)
	return j


func _test_handbrake() -> void:
	var m := InputMapper.new()
	m.auto_update = false
	m.load_config()
	_near("handbrake released", m.update(0.1).handbrake, 0.0)
	Input.action_press(&"handbrake")
	_near("handbrake key held for 0.1 s", m.update(0.1).handbrake, 0.8)
	_near("handbrake key held on", m.update(0.1).handbrake, 1.0)
	_near("the brake pedal is not touched", m.controls.brake, 0.0)
	Input.action_release(&"handbrake")
	m.update(0.1)
	_near("handbrake key released", m.update(0.1).handbrake, 0.0)
	m.config.active().handbrake_toggle = true
	for want: float in [1.0, 0.0]:
		Input.action_press(&"handbrake")
		m.update(0.01)
		_near("toggle: stays put while the key is held", m.update(0.01).handbrake, want)
		Input.action_release(&"handbrake")
		_near("toggle: stays put after release", m.update(0.01).handbrake, want)
	m.free()

	# A separate analogue lever, on its own device, with a dead zone and full force before the end of its travel.
	var problems := PackedStringArray()
	var lever := InputBinding.from_dict({"type": "joy_axis", "device_name": "USB Handbrake", "index": 2, "min": -1.0, "max": 1.0,
		"deadzone": 0.1, "saturation": 0.8}, false, problems)
	var raw := RawInputState.new()
	raw.joypads.append(_pad(TMX))
	_near("lever not plugged in", lever.read_value(raw, 0.01), 0.0)
	var j := _pad("Generic USB Handbrake")
	raw.joypads.append(j)
	_near("lever plugged in, not moved yet", lever.read_value(raw, 0.01), 0.0)
	j.axes[2] = -0.1
	_near("lever at 45 % travel", lever.read_value(raw, 0.01), 0.5)
	j.axes[2] = 0.6
	_near("lever at 80 % travel is full", lever.read_value(raw, 0.01), 1.0)
	raw.joypads.erase(j)
	_near("lever unplugged", lever.read_value(raw, 0.01), 0.0)
	j.axes[2] = 0.0
	raw.joypads.append(j)
	_near("plugged in again: released until it moves", lever.read_value(raw, 0.01), 0.0)
	_true("no problems reading a lever binding", problems.is_empty())
	var bad := AxisCalibration.new()
	_true("saturation below the dead zone is refused", bad.load_from({"deadzone": 0.5, "saturation": 0.4}, false).size() == 1 and bad.saturation == 1.0)

	# A controls file from before the handbrake existed: the key works, and a button in use is not taken.
	var s := _store("test_old_handbrake")
	for p: String in s.profile_names():
		s.profile(p).erase("handbrake")
	s.set_device_binding("gamepad", "gear_up", {"type": "joy_button", "device": -1, "index": 1})
	s.save()
	var cfg := ControlsConfig.load_file(s.path)
	_true("old file still loads cleanly, with the key", cfg.problems.is_empty() and cfg.profiles["wheel"].bindings(&"handbrake").size() == 1)
	var again := ControlsStore.open(s.path)
	_true("old file: the B button stays on shift up", again.device_binding("gamepad", "handbrake").is_empty() and (again.profile("gamepad").handbrake as Array).size() == 1)
	SaveStore.remove(s.path)
	_completed += 1


# ------------------------------------------------ pad layout 2 (2026-12-28) --

func _old_pad_store(name: String) -> ControlsStore:
	var s := _store(name)
	s.raw.erase("pad_layout")
	var cmds: Dictionary = s.profile("gamepad").commands
	for c: String in cmds.keys():
		if not c.begins_with("menu_") or c.begins_with("menu_tab"):
			cmds.erase(c)
	for c: String in ControlsStore.OLD_PAD:
		s.set_command_binding("gamepad", c, {"type": "joy_button", "device": -1, "index": ControlsStore.OLD_PAD[c]})
	return s


func _pad_index(s: ControlsStore, cmd: String) -> int:
	return int(s.command_binding("gamepad", cmd).get("index", -1))


## A controls file saved with the first pad layout: Start becomes pause, unless the player had made it their own.
func _test_pad_layout() -> void:
	var s := _old_pad_store("test_pad_layout")
	s.set_command_binding("wheel", "pause", _tmx_button(6))
	s.save()
	var n := ControlsStore.open(s.path)
	_true("old pad layout: pause moves to Start", n.upgraded and _pad_index(n, "pause") == 6)
	_true("old pad layout: the rest follows", _pad_index(n, "headlights") == 12 and _pad_index(n, "look_back") == 2 and n.command_binding("gamepad", "test_pad").is_empty())
	_true("old pad layout: the wheel is not touched", int(n.command_binding("wheel", "pause").index) == 6)
	_true("old pad layout: tabs on LB and RB", _pad_index(n, "menu_tab_prev") == 9 and _pad_index(n, "menu_tab_next") == 10)
	n.save()
	_true("moved once only", not ControlsStore.open(s.path).upgraded and ControlsConfig.load_file(s.path).problems.is_empty())
	SaveStore.remove(s.path)
	s = _old_pad_store("test_pad_own")
	s.set_command_binding("gamepad", "pause", {"type": "joy_button", "device": -1, "index": 7})
	s.save()
	n = ControlsStore.open(s.path)
	_true("own pad buttons stay", _pad_index(n, "pause") == 7 and _pad_index(n, "test_pad") == 6)
	_true("free buttons get the new actions, used ones do not", _pad_index(n, "look_back") == 2 and _pad_index(n, "headlights") == 12 and _pad_index(n, "restart_lap") == 14)
	SaveStore.remove(s.path)
	s = _old_pad_store("test_pad_start")
	s.set_device_binding("gamepad", "gear_up", {"type": "joy_button", "device": -1, "index": 6})
	s.save()
	n = ControlsStore.open(s.path)
	_true("Start used for shifting: pause stays where it was", _pad_index(n, "pause") == 12)
	SaveStore.remove(s.path)
	_completed += 1


## Wheel and pad both plugged in: the pad profile reads the pad, whichever came first.
func _test_pad_choice() -> void:
	var raw := RawInputState.new()
	for d: Array in [[0, TMX], [1, "Xbox Controller"], [2, "Xbox Controller"]]:
		var j := _pad(d[1])
		j.id = d[0]
		raw.joypads.append(j)
	MenuInput.apply(_store("test_choice"), {0: TMX, 1: "Xbox Controller", 2: "Xbox Controller"})
	_true("the wheel is passed over", raw.find_joypad(-1, "").id == 1)
	RawInputState.preferred = 2
	_true("the pad touched last is used", raw.find_joypad(-1, "").id == 2)
	RawInputState.preferred = 5
	_true("one that is gone is not", raw.find_joypad(-1, "").id == 1)
	RawInputState.preferred = -1
	RawInputState.wheels = {}
	# Right stick as a held button.
	var m := InputMapper.new()
	m.auto_update = false
	m.load_config()
	m.set_profile("gamepad")
	var one := RawInputState.new()
	one.joypads.append(_pad("Xbox Controller"))
	m._snapshot = one
	m.command_held(&"look_left")
	one.joypads[0].axes[JOY_AXIS_RIGHT_X] = -0.9
	_true("right stick to the left looks left", m.command_held(&"look_left") and not m.command_held(&"look_right"))
	one.joypads[0].axes[JOY_AXIS_LEFT_X] = 0.8
	one.joypads[0].buttons[JOY_BUTTON_START] = 1
	_true("Start fires pause", m.commands_from(one) == [&"pause"])
	_true("LB: name for the screen", PadDevice.label_of({"type": "joy_button", "index": 9}) == "LB" and PadDevice.label_of({"type": "joy_axis", "index": 2, "min": 0.0, "max": -1.0}) == "Right stick left")
	m.free()
	# Stick steering: follows at a limited speed, goes back faster, and keeps to the usable range.
	var p := PadSteering.new()
	var quarter := p.step(1.0, Vector2.ONE, 1.0, 1.0, 0.1)
	_near("smoothing: 3 per second", quarter, 0.3)
	_near("no smoothing: at once", PadSteering.new().step(1.0, Vector2.ONE, 1.0, 0.0, 0.1), 1.0)
	for k in 200:
		quarter = p.step(1.0, Vector2(0.5, 0.25), 1.0, 0.5, 0.01)
	_near("full stick right = the usable range", quarter, 0.25)
	for k in 200:
		quarter = p.step(-1.0, Vector2(0.5, 0.25), 1.0, 0.5, 0.01)
	_near("and to the side of a slide there is more", quarter, -0.5)
	for k in 200:
		quarter = p.step(1.0, Vector2(0.5, 0.25), 0.0, 0.5, 0.01)
	_near("help off: full lock", quarter, 1.0)
	_completed += 1


func _test_presets_and_clashes() -> void:
	var path := "user://test_presets.json"
	var binds := "user://test_preset_keys.json"
	SaveStore.remove(path)
	var s := _store("test_preset_controls")
	var g := GameSettings.load_from("user://test_preset_settings.json", false)
	_true("preset saved", ControlPresets.save_current("Drift", s, g, false, path) == "")
	_true("same name needs a yes", ControlPresets.save_current("Drift", s, g, false, path) != "" and ControlPresets.save_current("Drift", s, g, true, path) == "")
	_true("empty name refused", ControlPresets.save_current("  ", s, g, false, path) != "")
	s.set_device_binding("gamepad", "handbrake", {"type": "joy_button", "device": -1, "index": 7})
	g.set_key("pause", KEY_O)
	_true("preset put back", ControlPresets.load_into("Drift", s, g, path, binds) == "" and int(s.device_binding("gamepad", "handbrake").index) == 1 and g.key("pause") == KEY_ESCAPE)
	_true("copy and rename", ControlPresets.duplicate_as("Drift", "Wet", path) == "" and ControlPresets.rename("Wet", "Rain", path) == ""
		and ControlPresets.names(path) == PackedStringArray(["Drift", "Rain"]))
	_true("rename onto a used name refused", ControlPresets.rename("Rain", "Drift", path) != "")
	_true("deleted", ControlPresets.delete("Rain", path) == "" and ControlPresets.names(path) == PackedStringArray(["Drift"]))
	_true("key clash found across driving and game keys", ControlsStore.key_users(KEY_SPACE, "", g)[0][0] == "handbrake"
		and ControlsStore.key_users(KEY_R, "handbrake", g)[0][0] == "reset_car" and ControlsStore.key_users(KEY_SPACE, "handbrake", g).is_empty())
	var cfg := ControlsConfig.load_file("res://config/controls/default_controls.json")
	_true("a wheel profile is chosen for its own wheel only", ControlsStore.wheel_connected(cfg, PackedStringArray(["Xbox Controller", "Thrustmaster " + TMX]))
		and not ControlsStore.wheel_connected(cfg, PackedStringArray(["Logitech G29"])))
	s.set_device_binding("wheel", "steering", {"type": "joy_axis", "device_name": "Logitech G29", "index": 0, "min": -1.0, "max": 1.0})
	s.save()
	_true("after its set-up, another wheel is chosen too", ControlsStore.wheel_connected(ControlsConfig.load_file(s.path), PackedStringArray(["Logitech G29 Racing Wheel"])))
	for f: String in [path, binds, s.path, g.path]:
		SaveStore.remove(f)
	_completed += 1
