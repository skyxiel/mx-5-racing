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
	_true("all 4 test functions ran to the end (no script errors)", _completed == 4)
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
