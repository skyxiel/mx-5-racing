class_name FfbPanel
extends PanelContainer
## Force-feedback settings (F3 or the wheel's ffb_settings button). Changes
## apply at once; "Save" writes user://ffb_settings.json. Works while paused.
## The values are the driver's comfort choices, not car data.

## key, label, min, max, step, unit text
const SLIDERS := [
	["strength", "Strength", 0.0, 2.0, 0.05, "x"],
	["max_output", "Torque cap (hard limit)", 0.0, 1.0, 0.05, "of wheel max"],
	["full_scale_nm", "Full scale (car wheel torque at 100 %)", 1.0, 30.0, 0.5, "N m"],
	["damping", "Damping", 0.0, 1.0, 0.05, ""],
	["road_detail", "Road detail", 0.0, 1.0, 0.05, ""],
	["min_force", "Minimum force", 0.0, 0.3, 0.01, ""],
	["wheel_rotation_deg", "Wheel rotation, lock to lock", 180.0, 1080.0, 10.0, "deg"],
]

var ffb: Node = null   ## ForceFeedback (C#)
var _car_lock_text := "unknown"
var _values: Dictionary = {}
var _invert: CheckBox
var _enabled: CheckBox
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
	_enabled = CheckBox.new()
	_enabled.text = "Force feedback on"
	_enabled.toggled.connect(func(v: bool) -> void: _apply_setting(&"enabled", v))
	box.add_child(_enabled)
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
	_invert = CheckBox.new()
	_invert.text = "Invert direction (only if the test push goes the wrong way)"
	_invert.toggled.connect(func(v: bool) -> void: _apply_setting(&"invert", v))
	box.add_child(_invert)
	var buttons := HBoxContainer.new()
	box.add_child(buttons)
	for b: Array in [["Test push RIGHT", 1], ["Test push LEFT", -1]]:
		var tb := Button.new()
		tb.text = b[0]
		var dir: int = b[1]
		tb.pressed.connect(func() -> void:
			if ffb != null:
				ffb.TestPush(dir))
		buttons.add_child(tb)
	var save := Button.new()
	save.text = "Save"
	save.pressed.connect(func() -> void:
		if ffb != null:
			ffb.SaveSettings()
			_info.text = "Saved to " + ProjectSettings.globalize_path("user://ffb_settings.json"))
	buttons.add_child(save)
	var defaults := Button.new()
	defaults.text = "Defaults"
	defaults.pressed.connect(func() -> void:
		if ffb != null:
			ffb.RestoreDefaults()
			refresh())
	buttons.add_child(defaults)
	_info = Label.new()
	_info.add_theme_font_size_override("font_size", 12)
	box.add_child(_info)
	set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)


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
	_invert.button_pressed = bool(d.get("invert", false))
	_enabled.button_pressed = bool(d.get("enabled", true))
	_loading = false
	_info.text = "Device: %s\nSettings: %s\nWheel rotation must match the Thrustmaster Control Panel. Car lock %s." % [
		ffb.DeviceStatus, ffb.SettingsSource, _car_lock_text]


var _loading := false


func _apply_setting(key: StringName, value: Variant) -> void:
	if _loading or ffb == null:
		return
	ffb.SetSetting(String(key), value)
