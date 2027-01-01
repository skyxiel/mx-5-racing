class_name FfbPanel
extends PanelContainer
## Force-feedback settings (F3 or the wheel's ffb_settings button). Changes
## apply at once; "Save" writes user://ffb_settings.json. Works while paused.
## The values are the driver's comfort choices, not car data.

## key, label, min, max, step, unit text
const SLIDERS := [
	["strength", "Strength", 0.0, 2.0, 0.05, "x"],
	["min_force", "Minimum force (feel small bumps)", 0.0, 0.3, 0.01, ""],
	["damping", "Damping", 0.0, 1.0, 0.05, ""],
	["steadiness", "Steadiness at speed", 0.0, 2.0, 0.05, "x"],
	["road_detail", "Road detail", 0.0, 1.0, 0.05, ""],
	["max_output", "Limit: never more than", 0.0, 1.0, 0.05, "of wheel max"],
	["full_scale_nm", "Full force at (when not scaled to the car)", 1.0, 60.0, 0.5, "N m"],
	["wheel_rotation_deg", "Wheel rotation, lock to lock", 180.0, 1080.0, 10.0, "deg"],
]

var ffb: Node = null   ## ForceFeedback (C#)
var _car_lock_text := "unknown"
var _values: Dictionary = {}
## key, text
const CHECKS := [
	["enabled", "Force feedback on"],
	["auto_scale", "Scale the force to each car"],
	["linear", "Linear (for direct drive wheels; off is better for gears and belts)"],
	["soften_parked", "Lighter wheel when parked"],
	["invert", "Push the other way (the direction check sets this)"],
]
var _checks: Dictionary = {}
var _result: Label
var _info: Label


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	var box := VBoxContainer.new()
	add_child(box)
	var title := Label.new()
	title.text = "Force feedback  (F3 closes)"
	title.add_theme_font_size_override("font_size", 18)
	box.add_child(title)
	var first := HBoxContainer.new()
	box.add_child(first)
	_button(first, "Check direction (hands off the wheel)", func() -> void: ffb.CheckDirection())
	_button(first, "Auto strength for this car", func() -> void:
		_result.text = ffb.AutoFromDriving()
		refresh())
	_result = Label.new()
	_result.add_theme_font_size_override("font_size", 14)
	box.add_child(_result)
	for c: Array in CHECKS:
		var cb := CheckBox.new()
		cb.text = c[1]
		cb.toggled.connect(func(v: bool) -> void: _apply_setting(StringName(c[0]), v))
		box.add_child(cb)
		_checks[c[0]] = cb
	for s: Array in SLIDERS:
		var row := HBoxContainer.new()
		box.add_child(row)
		var l := Label.new()
		l.text = s[1]
		l.custom_minimum_size.x = 330
		row.add_child(l)
		var sl := HSlider.new()
		sl.min_value = s[2]
		sl.max_value = s[3]
		sl.step = s[4]
		sl.custom_minimum_size.x = 180
		row.add_child(sl)
		var v := Label.new()
		v.custom_minimum_size.x = 120
		row.add_child(v)
		_values[s[0]] = [sl, v, s[5]]
		sl.value_changed.connect(func(x: float) -> void:
			v.text = "%.2f %s" % [x, s[5]]
			_apply_setting(StringName(s[0]), x))
	var buttons := HBoxContainer.new()
	box.add_child(buttons)
	for b: Array in [["Test push RIGHT", 1], ["Test push LEFT", -1]]:
		var dir: int = b[1]
		_button(buttons, b[0], func() -> void: ffb.TestPush(dir))
	_button(buttons, "Save", func() -> void:
		ffb.SaveSettings()
		_info.text = "Saved to " + ProjectSettings.globalize_path("user://ffb_settings.json"))
	_button(buttons, "Defaults", func() -> void:
		ffb.RestoreDefaults()
		refresh())
	_info = Label.new()
	_info.add_theme_font_size_override("font_size", 12)
	box.add_child(_info)
	set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)


func _button(row: Node, text: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.pressed.connect(func() -> void:
		if ffb != null:
			cb.call())
	row.add_child(b)


## The direction check runs for up to two seconds; show what it found.
func _process(_delta: float) -> void:
	if ffb == null or not is_visible_in_tree():
		return
	var found := String(ffb.CheckResult)
	if found != _found:
		_found = found
		_result.text = found
		refresh()


## Shown in the panel: the car's steering-wheel lock each side [deg].
func set_car_lock(deg: float) -> void:
	_car_lock_text = "%.0f deg each side (%.0f lock to lock; ASSUMED, road ND2 ratio)" % [deg, 2.0 * deg]


func toggle() -> void:
	visible = not visible
	if visible:
		refresh()


## Reads the current settings into the controls without writing them back.
func refresh() -> void:
	if ffb == null:
		return
	var d: Dictionary = ffb.GetSettings()
	_loading = true
	for k: String in _values:
		var sl: HSlider = _values[k][0]
		sl.value = float(d.get(k, sl.value))
		(_values[k][1] as Label).text = "%.2f %s" % [sl.value, _values[k][2]]
	for k: String in _checks:
		(_checks[k] as CheckBox).button_pressed = bool(d.get(k, false))
	_loading = false
	if _result.text == "" and bool(ffb.NeedsCheck):
		_result.text = "Do the direction check first: until then the force stays at half strength."
	_info.text = "Device: %s\nFull force at %.0f N m on the car's own wheel. Auto: %.0f %% of the driving it needs is done.\nWheel rotation must match the Thrustmaster Control Panel. Car lock %s." % [
		ffb.DeviceStatus, ffb.ScaleNm, 100.0 * ffb.AutoProgress, _car_lock_text]


var _loading := false
var _found := ""


func _apply_setting(key: StringName, value: Variant) -> void:
	if _loading or ffb == null:
		return
	ffb.SetSetting(String(key), value)
