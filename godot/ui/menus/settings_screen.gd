class_name SettingsScreen
extends MenuScreen
## Settings, one tab each: Controls, Force feedback, Camera, Graphics, HUD & units, Gameplay.
## Every tab writes its own user:// file (see GameSettings). Changes apply at once;
## Back (or Esc / the right paddle) saves them and shows a toast.

const CAMERAS := ["Driver", "Bonnet", "Chase", "FarChase", "Replay"]

var _tabs: TabContainer
var _cam: Dictionary = {}
var _cam_fov_label: Label
var _cam_dirty := false
var _store: ControlsStore
var _profile_option: OptionButton
var _wheel_info: Label
var _edit_profile := ""
var _controls_box: VBoxContainer
var _test_mapper: InputMapper
var _test_steer: HSlider
var _test_bars := {}
var _test_info: Label
var _gear_flash := {}
var _bind := {}            ## active capture: {kind: "axis"|"button"|"key"|"action"|"cmdkey", ...}
var _bind_label: Label
var _ffb_panel: FfbPanel
var _ffb_graph: FfbGraph


func build() -> void:
	var col := Ui.screen(self, 1180)
	Ui.title(col, "Settings")
	_tabs = TabContainer.new()
	_tabs.custom_minimum_size.y = 600
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(_tabs)
	_tab_controls()
	_tab_ffb()
	_tab_camera()
	_tab_graphics()
	_tab_hud()
	_tab_gameplay()
	var row := Ui.hbox(col)
	_first = back_button(row, "Save and back")
	Ui.label(row, "Saved to: " + ProjectSettings.globalize_path("user://"), 13, Ui.DIM)
	_tabs.tab_changed.connect(func(_i: int) -> void: _cancel_bind())


func focus_first() -> void:
	_tabs.get_tab_bar().grab_focus()


func back() -> void:
	if not _bind.is_empty():
		_cancel_bind()
		return
	MenuInput.apply()
	Game.save_settings()
	if _cam_dirty:
		_save_camera()
	if _ffb_panel != null and Game.ffb != null:
		Game.ffb.SaveSettings()
	Game.pop_screen()


func _page(title: String) -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.name = title
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tabs.add_child(sc)
	var v := Ui.vbox(sc)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return v


static func _section(parent: Node, text: String) -> void:
	var l := Ui.label(parent, text, 22, Ui.ACCENT)
	l.custom_minimum_size.y = 36


# ----------------------------------------------------------------- controls --

func _tab_controls() -> void:
	var v := _page("Controls")
	_store = ControlsStore.open()
	var names := _store.profile_names()
	var items: Array = [["auto", "Automatic (wheel when connected, else pad)"]]
	for n: String in names:
		items.append([n, n.capitalize()])
	var wp := Ui.panel(v, Ui.PANEL_LIGHT)
	var wr := Ui.hbox(wp, 20)
	Ui.button(wr, "Set up wheel buttons", func() -> void:
		_cancel_bind()
		Game.push_screen(WheelSetupScreen.new()), 260)
	_wheel_info = Ui.label(wr, "", 16, Ui.DIM)
	_profile_option = Ui.option_row(v, "Controls profile", items, Game.settings.get_value("controls", "profile"), func(id: Variant) -> void:
		Game.settings.set_value("controls", "profile", id)
		if id != "auto":
			_edit_profile = String(id)
			_rebuild_controls())
	var cur := String(Game.settings.get_value("controls", "profile"))
	_edit_profile = cur if names.has(cur) else ("wheel" if _wheel_connected() and names.has("wheel") else ("gamepad" if names.has("gamepad") else names[0]))
	Ui.option_row(v, "Edit bindings of", Array(names).map(func(n: String) -> Array: return [n, n.capitalize()]), _edit_profile, func(id: Variant) -> void:
		_edit_profile = String(id)
		_rebuild_controls())
	# Live test bars (what the car would receive, through the saved config).
	_section(v, "Test")
	var tp := Ui.panel(v, Ui.PANEL_LIGHT)
	var tv := Ui.vbox(tp, 6)
	_test_info = Ui.label(tv, "", 14, Ui.DIM)
	_test_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var r := Ui.hbox(tv)
	Ui.label(r, "Steering", 16).custom_minimum_size.x = 110
	_test_steer = HSlider.new()
	_test_steer.min_value = -1.0
	_test_steer.max_value = 1.0
	_test_steer.step = 0.0
	_test_steer.editable = false
	_test_steer.focus_mode = Control.FOCUS_NONE
	_test_steer.custom_minimum_size = Vector2(500, 22)
	r.add_child(_test_steer)
	for ch: String in ["throttle", "brake", "clutch"]:
		var rr := Ui.hbox(tv)
		Ui.label(rr, ch.capitalize(), 16).custom_minimum_size.x = 110
		var b := ProgressBar.new()
		b.max_value = 1.0
		b.show_percentage = false
		b.custom_minimum_size = Vector2(500, 14)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		rr.add_child(b)
		_test_bars[ch] = b
	var gr := Ui.hbox(tv)
	for g: String in ["gear_down", "gear_up"]:
		_gear_flash[g] = Ui.tag(gr, "Shift down" if g == "gear_down" else "Shift up", Ui.LINE)
	_test_mapper = InputMapper.new()
	_test_mapper.auto_update = false
	_test_mapper.config_path = ControlsStore.config_path()
	add_child(_test_mapper)
	_bind_label = Ui.label(v, "", 18, Ui.WARN)
	_controls_box = Ui.vbox(v)
	_rebuild_controls()


func _wheel_connected() -> bool:
	return MenuInput.connected_wheel(_store) != ""


## Back from the wheel set-up screen, which saved its own copy of the config (or nothing).
func on_return() -> void:
	if _store == null:
		return
	_store = ControlsStore.open()
	_test_mapper.config_path = ControlsStore.config_path()
	for i in _profile_option.item_count:
		if _profile_option.get_item_metadata(i) == Game.settings.get_value("controls", "profile"):
			_profile_option.select(i)
	_rebuild_controls()


func _rebuild_controls() -> void:
	if _controls_box == null:
		return
	for c in _controls_box.get_children():
		c.queue_free()
	_test_mapper.load_config()
	_test_mapper.set_profile(_edit_profile)
	var p := _edit_profile
	_section(_controls_box, "Car controls: %s (wheel, pedals, pad)" % p.capitalize())
	var grid := GridContainer.new()
	grid.columns = 4
	_controls_box.add_child(grid)
	for ch: Array in ControlsStore.CHANNELS:
		var b := _store.device_binding(p, ch[0])
		Ui.label(grid, ch[1], 17).custom_minimum_size.x = 140
		var d := Ui.label(grid, ControlsStore.describe(b), 15, Ui.DIM)
		d.custom_minimum_size.x = 430
		var is_axis: bool = ch[2]
		Ui.button(grid, "Bind axis" if is_axis else "Bind button", func() -> void: _start_bind({"kind": "axis" if is_axis else "button", "channel": ch[0], "title": ch[1]}), 150)
		var extra := Ui.hbox(grid)
		if is_axis and not b.is_empty() and b.get("type") == "joy_axis":
			var dz := HSlider.new()
			dz.min_value = 0.0
			dz.max_value = 0.3
			dz.step = 0.01
			dz.value = float(b.get("deadzone", 0.0))
			dz.custom_minimum_size = Vector2(140, 26)
			dz.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			dz.tooltip_text = "Dead zone"
			extra.add_child(dz)
			var dzl := Ui.label(extra, "dz %.2f" % dz.value, 14, Ui.DIM)
			dz.value_changed.connect(func(x: float) -> void:
				b["deadzone"] = x
				dzl.text = "dz %.2f" % x
				d.text = ControlsStore.describe(b)
				_save_controls(false))
			if ch[0] == "steering":
				var inv := CheckBox.new()
				inv.text = "Invert"
				inv.button_pressed = bool(b.get("invert", false))
				inv.toggled.connect(func(on: bool) -> void:
					b["invert"] = on
					_save_controls(false))
				extra.add_child(inv)
	_section(_controls_box, "Game buttons: %s" % p.capitalize())
	_command_grid(p, false)
	_section(_controls_box, "Menu buttons: %s (only work in the menus)" % p.capitalize())
	_command_grid(p, true)
	_section(_controls_box, "Keyboard: driving")
	var g3 := GridContainer.new()
	g3.columns = 3
	_controls_box.add_child(g3)
	for a: Array in ControlsStore.KEY_ACTIONS:
		Ui.label(g3, a[1], 17).custom_minimum_size.x = 200
		Ui.label(g3, OS.get_keycode_string(ControlsStore.action_key(a[0])), 16, Ui.DIM).custom_minimum_size.x = 370
		Ui.button(g3, "Bind key", func() -> void: _start_bind({"kind": "action", "action": a[0], "title": a[1]}), 150)
	_section(_controls_box, "Keyboard: game")
	var g4 := GridContainer.new()
	g4.columns = 3
	_controls_box.add_child(g4)
	for cmd: String in GameSettings.DEFAULT_KEYS:
		Ui.label(g4, GameSettings.KEY_TITLES.get(cmd, cmd), 17).custom_minimum_size.x = 200
		Ui.label(g4, OS.get_keycode_string(Game.settings.key(cmd)), 16, Ui.DIM).custom_minimum_size.x = 370
		Ui.button(g4, "Bind key", func() -> void: _start_bind({"kind": "cmdkey", "command": cmd, "title": GameSettings.KEY_TITLES.get(cmd, cmd)}), 150)
	Ui.para(_controls_box, "Also fixed: 1-5 pick a camera directly, F1 next profile, F2 next map. Menus: arrows, Enter and Esc always work, next to the menu buttons above.", 14)
	var row := Ui.hbox(_controls_box)
	Ui.button(row, "Restore default controls", func() -> void:
		_store.restore_defaults()
		if FileAccess.file_exists(ControlsStore.KEYBINDS_PATH):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(ControlsStore.KEYBINDS_PATH))
		InputMap.load_from_project_settings()
		MenuInput.apply()
		Game.settings.data["keys"] = {}
		Game.toast("Controls restored to the defaults")
		_rebuild_controls(), 280)


## Rows for the driving commands, or for the menu commands.
func _command_grid(p: String, menu: bool) -> void:
	var grid := GridContainer.new()
	grid.columns = 4
	_controls_box.add_child(grid)
	for c: Array in ControlsConfig.COMMAND_INFO:
		if (c[2] == ControlsConfig.Use.MENU) != menu:
			continue
		var cmd := String(c[0])
		var b := _store.command_binding(p, cmd)
		Ui.label(grid, c[1], 17).custom_minimum_size.x = 200
		Ui.label(grid, ControlsStore.describe(b), 15, Ui.DIM).custom_minimum_size.x = 370
		Ui.button(grid, "Bind button", func() -> void: _start_bind({"kind": "cmd", "command": cmd, "title": c[1]}), 150)
		Ui.button(grid, "Clear", func() -> void:
			_store.clear_command_binding(p, cmd)
			_save_controls(true), 90)


func _save_controls(rebuild: bool) -> void:
	_store.save()
	_test_mapper.config_path = ControlsStore.config_path()
	if rebuild:
		_rebuild_controls()
	else:
		_test_mapper.load_config()
		_test_mapper.set_profile(_edit_profile)
	if Game.drive != null and Game.drive.has_method("reload_controls"):
		Game.drive.reload_controls()


# -------------------------------------------------------------- rebinding --

func _start_bind(b: Dictionary) -> void:
	_bind = b
	_bind["t0"] = Time.get_ticks_msec()
	_bind["capture"] = AxisCapture.new(_bind.t0)
	var what := {"axis": "Move the control through its full travel, then let go (5 s).",
		"button": "Press the button.", "cmd": "Press the wheel or pad button.", "action": "Press a key.", "cmdkey": "Press a key."}
	_bind_label.text = "Binding %s: %s  (Esc cancels)" % [b.title, what.get(b.kind, "")]


func _cancel_bind() -> void:
	_bind = {}
	if _bind_label != null:
		_bind_label.text = ""


func _input(event: InputEvent) -> void:
	if _bind.is_empty():
		return
	var kind := String(_bind.kind)
	if event is InputEventKey and event.pressed and not event.echo:
		var code := int((event as InputEventKey).physical_keycode)
		get_viewport().set_input_as_handled()
		if code == KEY_ESCAPE:
			_cancel_bind()
			return
		if kind == "action":
			ControlsStore.save_keybind(String(_bind.action), code)
			Game.toast("%s = %s" % [_bind.title, OS.get_keycode_string(code)])
			_finish_bind()
		elif kind == "cmdkey":
			Game.settings.set_key(String(_bind.command), code)
			Game.toast("%s = %s" % [_bind.title, OS.get_keycode_string(code)])
			_finish_bind()
		return
	if event is InputEventJoypadButton and event.pressed and kind in ["button", "cmd"]:
		var e := event as InputEventJoypadButton
		get_viewport().set_input_as_handled()
		var nb := {"type": "joy_button", "device": -1, "index": int(e.button_index)}
		if _edit_profile == "wheel":
			nb["device_name"] = Input.get_joy_name(e.device)
		if kind == "button":
			_store.set_device_binding(_edit_profile, String(_bind.channel), nb)
		else:
			_store.set_command_binding(_edit_profile, String(_bind.command), nb)
		var used := PackedStringArray()
		for u: Array in _store.users_of(_edit_profile, nb, String(_bind.get("channel", _bind.get("command", "")))):
			used.append(u[1])
		var also := "" if used.is_empty() else "  (also used for %s)" % ", ".join(used)
		Game.toast("%s = %s%s" % [_bind.title, ControlsStore.describe(nb), also], 2.5 if used.is_empty() else 5.0, Ui.TEXT if used.is_empty() else Ui.WARN)
		_finish_bind()
		return
	if event is InputEventJoypadMotion and kind == "axis":
		get_viewport().set_input_as_handled()
		(_bind.capture as AxisCapture).feed(event as InputEventJoypadMotion, Time.get_ticks_msec())


func _process(_delta: float) -> void:
	if not _bind.is_empty():
		InputMapper.hold_commands()   # the drive scene must not act on the button being bound
	if not _bind.is_empty() and String(_bind.kind) == "axis":
		var now := Time.get_ticks_msec()
		var cap: AxisCapture = _bind.capture
		if cap.is_done(now, 0.6) or now - int(_bind.t0) > 5000:
			_finish_axis(cap.best())
	_update_test()
	if _ffb_graph != null and Game.ffb != null and _ffb_graph.is_visible_in_tree():
		_ffb_graph.show_data(Game.ffb.GetHistory(), Game.ffb.GetRequestedHistory(), Game.ffb.MaxOutput, Game.ffb.ClipFraction(), "device: " + String(Game.ffb.DeviceStatus))


func _finish_axis(a: Dictionary) -> void:
	if AxisCapture.travel(a) < 0.3:
		_bind_label.text = "Nothing moved enough. Try again."
		_bind = {}
		return
	var ch := String(_bind.channel)
	var nb := AxisCapture.binding(a, ch, _store.device_binding(_edit_profile, ch))
	if _edit_profile == "wheel":
		nb["device_name"] = Input.get_joy_name(int(a.device))
	_store.set_device_binding(_edit_profile, ch, nb)
	Game.toast("%s = axis %d (%.2f -> %.2f)" % [_bind.title, a.axis, nb.min, nb.max])
	_finish_bind()


func _finish_bind() -> void:
	_bind = {}
	_bind_label.text = ""
	_save_controls(true)


func _update_test() -> void:
	if _test_mapper == null or not _test_steer.is_visible_in_tree():
		return
	_wheel_info.text = "Wheel connected. Goes through every control one at a time: press the button for each." if _wheel_connected() \
		else "No wheel found. Plug it in and this line changes."
	var c := _test_mapper.update(get_process_delta_time())
	_test_steer.value = c.steering
	_test_bars["throttle"].value = c.throttle
	_test_bars["brake"].value = c.brake
	_test_bars["clutch"].value = c.clutch
	for g: String in _gear_flash:
		var fired: bool = c.gear_up if g == "gear_up" else c.gear_down
		if fired:
			_gear_flash[g].modulate = Color(3, 3, 1)
		else:
			_gear_flash[g].modulate = _gear_flash[g].modulate.lerp(Color.WHITE, 0.1)
	var pads := Input.get_connected_joypads()
	var names := PackedStringArray()
	for id: int in pads:
		names.append("%d: %s" % [id, Input.get_joy_name(id)])
	_test_info.text = "Testing profile '%s'. Devices: %s" % [_edit_profile, ", ".join(names) if not names.is_empty() else "none (keyboard only)"]


# ---------------------------------------------------------- force feedback --

func _tab_ffb() -> void:
	var v := _page("Force feedback")
	if Game.ffb == null:
		Ui.para(v, "Force feedback is not available.")
		return
	Ui.para(v, "The wheel force comes from the front tyres' aligning moment through the steering (PHYSICS_MODEL 4.5). These are comfort settings. Test pushes work here with the wheel connected; nothing else is sent while a menu is open.", 15)
	var row := Ui.hbox(v, 20)
	_ffb_panel = FfbPanel.new()
	_ffb_panel.ffb = Game.ffb
	row.add_child(_ffb_panel)
	_ffb_panel.visible = true
	_ffb_panel.refresh.call_deferred()
	var gv := Ui.vbox(row)
	Ui.label(gv, "Live force (last 4 s)", 17)
	_ffb_graph = FfbGraph.new()
	gv.add_child(_ffb_graph)


# ------------------------------------------------------------------- camera --

func _tab_camera() -> void:
	var v := _page("Camera")
	_cam = CameraRig.load_settings() if not Game.selftest else CameraRig.default_settings()
	var items: Array = [["", "Last used"]]
	for c: String in CAMERAS:
		items.append([c, c])
	Ui.option_row(v, "Start with camera", items, String(_cam.get("default", "")), func(id: Variant) -> void:
		_cam["default"] = id
		_cam_changed())
	_section(v, "Field of view (vertical)")
	var fovs: Dictionary = _cam.get("fov", {})
	for c: String in ["Driver", "Bonnet", "Chase", "FarChase"]:
		var cur := float(fovs.get(c, CameraRig.DEFAULT_DRIVER_FOV if c != "Chase" else 65.0))
		Ui.slider_row(v, c, 30.0, 100.0, 1.0, cur, "%.0f deg", func(x: float) -> void:
			(_cam["fov"] as Dictionary)[c] = x
			_cam_changed())
	_section(v, "FOV calculator (driver view)")
	Ui.para(v, "Enter your screen and how far your eyes are from it: the driver view then shows the world at its true size, vertical FOV = 2 atan(screen height / 2 / distance) (PROJECT_BRIEF stage 2). Diagonal 0 = off (use the Driver slider).", 15)
	var sc: Dictionary = _cam.get("screen", {})
	Ui.slider_row(v, "Screen diagonal", 0.0, 65.0, 0.5, float(sc.get("diagonal_in", 0.0)), "%.1f in", func(x: float) -> void:
		(_cam["screen"] as Dictionary)["diagonal_in"] = x
		_cam_changed())
	Ui.option_row(v, "Aspect ratio", [["16:9", "16:9"], ["16:10", "16:10"], ["21:9", "21:9 (ultrawide)"], ["32:9", "32:9"], ["4:3", "4:3"]],
		"%d:%d" % [int(sc.get("aspect_w", 16)), int(sc.get("aspect_h", 9))], func(id: Variant) -> void:
		var p := String(id).split(":")
		(_cam["screen"] as Dictionary)["aspect_w"] = float(p[0])
		(_cam["screen"] as Dictionary)["aspect_h"] = float(p[1])
		_cam_changed())
	Ui.slider_row(v, "Eye to screen distance", 0.0, 200.0, 1.0, float(sc.get("distance_cm", 0.0)), "%.0f cm", func(x: float) -> void:
		(_cam["screen"] as Dictionary)["distance_cm"] = x
		_cam_changed())
	_cam_fov_label = Ui.label(v, "", 18, Ui.ACCENT)
	_section(v, "Head movement")
	Ui.check_row(v, "Head moves with g-forces (driver view)", bool(_cam.get("head_motion", true)), func(on: bool) -> void:
		_cam["head_motion"] = on
		_cam_changed())
	Ui.slider_row(v, "Head movement amount", 0.0, 2.0, 0.05, float(_cam.get("head_motion_gain", 1.0)), "%.2f x", func(x: float) -> void:
		_cam["head_motion_gain"] = x
		_cam_changed())
	_cam_changed(false)


func _cam_changed(dirty := true) -> void:
	_cam_dirty = _cam_dirty or dirty
	var vf := CameraRig.fov_from_screen(_cam.get("screen", {}))
	if _cam_fov_label != null:
		if vf > 0.0:
			var sc: Dictionary = _cam.screen
			var hf := rad_to_deg(2.0 * atan(tan(deg_to_rad(vf) / 2.0) * float(sc.aspect_w) / float(sc.aspect_h)))
			_cam_fov_label.text = "Calculated driver FOV: %.1f deg vertical (%.1f deg horizontal); the Driver slider is ignored." % [vf, hf]
		else:
			_cam_fov_label.text = "Calculator off: the driver view uses the Driver slider."
	if dirty and Game.drive != null and Game.drive.get("rig") != null:
		var rig: CameraRig = Game.drive.rig
		rig.settings.merge(_cam, true)
		rig.apply_settings()


func _save_camera() -> void:
	if Game.selftest:
		return
	var s := CameraRig.load_settings()
	s.merge(_cam, true)
	if Game.drive != null and Game.drive.get("rig") != null:
		s["active"] = (Game.drive.rig as CameraRig).active_camera_name()
	CameraRig.write_settings(s)


# ----------------------------------------------------------------- graphics --

func _tab_graphics() -> void:
	var v := _page("Graphics")
	var s := Game.settings
	var apply := func() -> void:
		s.apply_graphics(get_viewport())
		s.apply_scene(get_tree())
	var g := func(k: String) -> Variant: return s.get_value("graphics", k)
	var set_g := func(k: String, x: Variant) -> void:
		s.set_value("graphics", k, x)
		apply.call()
	Ui.option_row(v, "Window mode", [["windowed", "Windowed"], ["borderless", "Borderless fullscreen"], ["fullscreen", "Exclusive fullscreen"]], g.call("window_mode"), func(x: Variant) -> void: set_g.call("window_mode", x))
	Ui.option_row(v, "Window size (windowed)", GameSettings.RESOLUTIONS.map(func(r: String) -> Array: return [r, r.replace("x", " x ")]), g.call("resolution"), func(x: Variant) -> void: set_g.call("resolution", x))
	Ui.option_row(v, "V-sync", [["on", "On"], ["adaptive", "Adaptive"], ["off", "Off"]], g.call("vsync"), func(x: Variant) -> void: set_g.call("vsync", x))
	Ui.option_row(v, "Frame-rate cap", GameSettings.FPS_CAPS.map(func(f: int) -> Array: return [f, "None" if f == 0 else "%d fps" % f]), int(g.call("fps_cap")), func(x: Variant) -> void: set_g.call("fps_cap", x))
	Ui.option_row(v, "Anti-aliasing", [["off", "Off"], ["fxaa", "FXAA (cheap)"], ["msaa2", "MSAA 2x"], ["msaa4", "MSAA 4x"], ["msaa8", "MSAA 8x"], ["taa", "TAA"]], g.call("aa"), func(x: Variant) -> void: set_g.call("aa", x))
	Ui.option_row(v, "Shadow quality", [["off", "Off"], ["low", "Low"], ["medium", "Medium"], ["high", "High"]], g.call("shadows"), func(x: Variant) -> void: set_g.call("shadows", x))
	Ui.slider_row(v, "Render scale (3D)", 0.5, 1.0, 0.05, float(g.call("render_scale")), "%.2f x", func(x: float) -> void: set_g.call("render_scale", x))
	Ui.option_row(v, "Woodland and grass on Vale (next map load)", [["low", "Low (thin woods, no grass)"], ["medium", "Medium"], ["high", "High"]], g.call("foliage"), func(x: Variant) -> void: s.set_value("graphics", "foliage", x))
	Ui.check_row(v, "Trees and hedges on Vale (next map load)", bool(g.call("scenery")), func(on: bool) -> void: s.set_value("graphics", "scenery", on))
	Ui.para(v, "Render scale below 1 uses AMD FSR 1 upscaling. The physics always runs at 240 Hz whatever the frame rate.", 15)


# ------------------------------------------------------------- HUD & units --

func _tab_hud() -> void:
	var v := _page("HUD & units")
	var s := Game.settings
	Ui.option_row(v, "Speed units", [["kmh", "km/h"], ["mph", "mph"]], s.data.get("units", "kmh"), func(x: Variant) -> void:
		s.data["units"] = x
		Game.settings_changed.emit())
	_section(v, "Show on the HUD")
	for item: Array in GameSettings.HUD_ITEMS:
		Ui.check_row(v, item[1], s.hud_on(item[0]), func(on: bool) -> void:
			s.set_value("hud", item[0], on)
			Game.settings_changed.emit())
	Ui.check_row(v, "Minimap turns with the car (off: north up)", bool(s.data.get("minimap_rotate", true)), func(on: bool) -> void:
		s.data["minimap_rotate"] = on
		Game.settings_changed.emit())
	Ui.para(v, "The debug overlay holds the development lines (data source, controller, surface, FFB latency, map attribution). F12 shows or hides it while driving.", 15)


# ---------------------------------------------------------------- gameplay --

func _tab_gameplay() -> void:
	var v := _page("Gameplay")
	var s := Game.settings
	Ui.check_row(v, "Pause when the game window loses focus", bool(s.get_value("gameplay", "auto_pause")), func(on: bool) -> void: s.set_value("gameplay", "auto_pause", on))
	Ui.check_row(v, "Ghost car of the best time-trial lap", bool(s.get_value("gameplay", "ghost")), func(on: bool) -> void:
		s.set_value("gameplay", "ghost", on)
		Game.settings_changed.emit())
	Ui.para(v, "Force feedback always fades out on pause, reset, menus and focus loss (safety rule).", 15)
