class_name ControlsPage
extends SettingsPage
## Controls: wheel set-up, profile choice, live test, and every binding.

var store: ControlsStore
var edit_profile := ""
var test: ControlsTest
var capture: BindingCapture
var _list: ControlsBindings
var _profile_option: OptionButton
var _edit_option: OptionButton


func page_title() -> String:
	return "Controls"


func build() -> void:
	store = ControlsStore.open()
	var names := store.profile_names()
	var items: Array = [["auto", "Automatic (the wheel or pad you touched last)"]]
	for n: String in names:
		items.append([n, n.capitalize()])
	var wr := Ui.hbox(Ui.card(body), Ui.SPACE_L)
	Ui.button(wr, "Set up wheel buttons", func() -> void:
		cancel()
		Game.push_screen(WheelSetupScreen.new()), 260)
	var wheel_info := Ui.label(wr, "", Ui.SIZE_SMALL, Ui.DIM)
	_profile_option = Ui.option_row(body, "Controls profile", items, Game.settings.get_value("controls", "profile"), func(id: Variant) -> void:
		Game.settings.set_value("controls", "profile", id)
		if id != "auto":
			edit_profile = String(id)
			_edit_option.select(names.find(edit_profile))
			rebuild())
	var cur := String(Game.settings.get_value("controls", "profile"))
	edit_profile = cur if names.has(cur) else ("wheel" if MenuInput.connected_wheel(store) != "" and names.has("wheel") and not PadDevice.pad_last() else ("gamepad" if names.has("gamepad") else names[0]))
	_edit_option = Ui.option_row(body, "Edit bindings of", Array(names).map(func(n: String) -> Array: return [n, n.capitalize()]), edit_profile, func(id: Variant) -> void:
		edit_profile = String(id)
		rebuild())
	Ui.section(body, "Driving with a pad")
	for r: Array in [["pad_help", "Steering help at speed"], ["pad_smooth", "Steering smoothing"], ["vibration", "Vibration"]]:
		Ui.slider_row(body, r[1], 0.0, 100.0, 5.0, 100.0 * float(Game.settings.get_value("controls", r[0])), "%.0f %%", func(v: float) -> void:
			Game.settings.set_value("controls", r[0], v / 100.0))
	Ui.button(body, "Test vibration", func() -> void: PadRumble.buzz(float(Game.settings.get_value("controls", "vibration"))), 200).size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	Ui.para(body, "Steering help keeps full stick at the most the front tyres can use, so the car does not run wide at speed. It never steers for you. 0 % = full stick is always full lock.")
	Ui.section(body, "Test")
	test = ControlsTest.new(self, wheel_info)
	body.add_child(test)
	var bind_label := Ui.label(body, "", Ui.SIZE_BODY, Ui.WARN)
	capture = BindingCapture.new(self, bind_label)
	add_child(capture)
	Ui.section(body, "Your presets")
	body.add_child(ControlsPresets.new(self))
	_list = ControlsBindings.new(self)
	body.add_child(_list)
	rebuild()


func cancel() -> bool:
	if capture == null or capture.bind.is_empty():
		return false
	capture.stop()
	return true


## Back from the wheel set-up screen, which saved its own copy of the config (or nothing).
func on_return() -> void:
	store = ControlsStore.open()
	test.mapper.config_path = ControlsStore.config_path()
	for i in _profile_option.item_count:
		if _profile_option.get_item_metadata(i) == Game.settings.get_value("controls", "profile"):
			_profile_option.select(i)
	rebuild()


func rebuild() -> void:
	test.reload()
	_list.rebuild()


func save_controls(redraw: bool) -> void:
	store.save()
	test.mapper.config_path = ControlsStore.config_path()
	if redraw:
		rebuild()
	else:
		test.reload()
	if Game.drive != null and Game.drive.has_method("reload_controls"):
		Game.drive.reload_controls()


## A preset replaced every binding.
func controls_replaced() -> void:
	MenuInput.apply()
	on_return()
	if Game.drive != null and Game.drive.has_method("reload_controls"):
		Game.drive.reload_controls()


func ask_restore() -> void:
	cancel()
	screen.confirm("Restore default controls?", "This deletes every binding you have set, for wheel, pad and keyboard. It cannot be undone. Your saved presets are kept.", "Restore defaults", func() -> void:
		store.restore_defaults()
		SaveStore.remove(ControlsStore.KEYBINDS_PATH)
		InputMap.load_from_project_settings()
		MenuInput.apply()
		Game.settings.data["keys"] = {}
		Game.toast("Controls restored to the defaults")
		_list.focus_key = "restore"
		rebuild())
