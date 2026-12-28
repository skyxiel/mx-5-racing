class_name ControlsTest
extends PanelContainer
## Live bars: what the car would receive through the saved config.

var mapper: InputMapper
var _page: ControlsPage
var _wheel_info: Label
var _info: Label
var _steer: HSlider
var _bars := {}
var _gears := {}


func _init(page: ControlsPage, wheel_info: Label) -> void:
	_page = page
	_wheel_info = wheel_info
	add_theme_stylebox_override("panel", Ui.box(Ui.PANEL_LIGHT, Ui.RADIUS_CARD, Ui.SPACE_M, Ui.LINE))
	var v := Ui.vbox(self, Ui.SPACE_S)
	_info = Ui.para(v, "", Ui.SIZE_SMALL)
	_steer = HSlider.new()
	_steer.min_value = -1.0
	_steer.max_value = 1.0
	_steer.step = 0.0
	_steer.editable = false
	_steer.focus_mode = Control.FOCUS_NONE
	_steer.custom_minimum_size = Vector2(500, 22)
	_row(v, "Steering", _steer)
	for ch: String in ["throttle", "brake", "clutch", "handbrake"]:
		var b := ProgressBar.new()
		b.max_value = 1.0
		b.step = 0.0
		b.show_percentage = false
		b.custom_minimum_size = Vector2(500, 14)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.add_theme_stylebox_override("fill", Ui.box({"throttle": Ui.GOOD, "brake": Ui.BAD, "clutch": Ui.CLUTCH, "handbrake": Ui.ACCENT}[ch], Ui.RADIUS, 0))
		_row(v, ch.capitalize(), b)
		_bars[ch] = b
	var gr := Ui.hbox(v)
	for g: String in ["gear_down", "gear_up"]:
		_gears[g] = Ui.tag(gr, "Shift down" if g == "gear_down" else "Shift up", Ui.LINE)
	mapper = InputMapper.new()
	mapper.auto_update = false
	mapper.config_path = ControlsStore.config_path()
	add_child(mapper)


func _row(parent: Node, text: String, c: Control) -> void:
	var r := Ui.hbox(parent)
	Ui.label(r, text).custom_minimum_size.x = 110
	r.add_child(c)


func reload() -> void:
	mapper.load_config()
	mapper.set_profile(_page.edit_profile)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_wheel_info.text = "Wheel connected. Goes through every control one at a time: press the button for each." if MenuInput.connected_wheel(_page.store) != "" \
		else "No wheel found. Plug it in and this line changes."
	var c := mapper.update(delta)
	_steer.value = c.steering
	_bars["throttle"].value = c.throttle
	_bars["brake"].value = c.brake
	_bars["clutch"].value = c.clutch
	_bars["handbrake"].value = c.handbrake
	for g: String in _gears:
		var fired: bool = c.gear_up if g == "gear_up" else c.gear_down
		if fired:
			_gears[g].modulate = Color(3, 3, 1)
		else:
			_gears[g].modulate = _gears[g].modulate.lerp(Color.WHITE, 0.1)
	var names := PackedStringArray()
	for id: int in Input.get_connected_joypads():
		names.append("%d: %s" % [id, Input.get_joy_name(id)])
	_info.text = "Testing profile '%s'. Devices: %s" % [_page.edit_profile, ", ".join(names) if not names.is_empty() else "none (keyboard only)"]
