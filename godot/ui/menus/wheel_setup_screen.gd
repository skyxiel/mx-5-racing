class_name WheelSetupScreen
extends MenuScreen
## "Set up wheel buttons": one action at a time, press the button for it. Rules in WheelSetup.
## Mouse and keyboard work every control (Tab / arrows, Enter; Esc cancels); during a step the
## wheel's own buttons only answer the question. Nothing is saved before Finish.

var setup: WheelSetup
var _count: Label
var _progress: ProgressBar
var _prompt: Label
var _now_set: Label
var _warn: Label
var _note: Label
var _held: Label
var _axis_row: HBoxContainer
var _axis_bar: ProgressBar
var _axis_text: Label
var _summary_scroll: ScrollContainer
var _summary: GridContainer
var _buttons := {}
var _discard_armed := false


func build() -> void:
	setup = WheelSetup.new(ControlsStore.open())
	var col := Ui.screen(self, 1300)
	Ui.title(col, "Set up wheel buttons")
	_count = Ui.label(col, "", 17, Ui.DIM)
	_progress = ProgressBar.new()
	_progress.show_percentage = false
	_progress.custom_minimum_size.y = 8
	_progress.max_value = setup.steps.size() - 1
	col.add_child(_progress)
	var p := Ui.panel(col)
	p.custom_minimum_size.y = 430
	var v := Ui.vbox(p, 14)
	_prompt = Ui.para(v, "", 32, Ui.TEXT)
	_now_set = Ui.para(v, "", 18)
	_axis_row = Ui.hbox(v)
	_axis_bar = ProgressBar.new()
	_axis_bar.min_value = -1.0
	_axis_bar.max_value = 1.0
	_axis_bar.step = 0.0
	_axis_bar.show_percentage = false
	_axis_bar.custom_minimum_size = Vector2(500, 16)
	_axis_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_axis_row.add_child(_axis_bar)
	_axis_text = Ui.label(_axis_row, "", 16, Ui.DIM)
	_warn = Ui.para(v, "", 20, Ui.WARN)
	_summary_scroll = ScrollContainer.new()
	_summary_scroll.custom_minimum_size.y = 390
	_summary_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(_summary_scroll)
	_summary = GridContainer.new()
	_summary.columns = 4
	_summary.add_theme_constant_override("v_separation", 3)
	_summary_scroll.add_child(_summary)
	_note = Ui.label(col, "", 18, Ui.GOOD)
	_held = Ui.label(col, "", 18, Ui.ACCENT)
	var row := Ui.hbox(col)
	_add_button(row, "back", "Back", setup.back)
	_add_button(row, "start", "Start", setup.next)
	_add_button(row, "skip", "Skip (leave as it is)", setup.skip)
	_add_button(row, "remove", "No button for this", setup.remove)
	_add_button(row, "replace", "Use it here instead", setup.replace)
	_add_button(row, "summary", "Go to summary", setup.to_summary)
	_add_button(row, "finish", "Finish and save", _finish)
	_add_button(row, "cancel", "Cancel", back)
	setup.changed.connect(_refresh)
	_refresh()


func _add_button(row: Node, id: String, text: String, cb: Callable) -> void:
	_buttons[id] = Ui.button(row, text, cb, 110)


## Cancel button and Esc: a second press is needed once something was set.
func back() -> void:
	if not setup.edited.is_empty() and not _discard_armed:
		_discard_armed = true
		_buttons.cancel.text = "Discard changes?"
		_warn.text = "Nothing is saved yet. Press Cancel again to discard your changes."
		_warn.visible = true
		return
	Game.pop_screen()


func _finish() -> void:
	if not setup.finish():
		_warn.text = "Could not write %s" % ProjectSettings.globalize_path(setup.store.path)
		_warn.visible = true
		return
	MenuInput.apply()
	if not (String(Game.settings.get_value("controls", "profile")) in ["auto", WheelSetup.PROFILE]):
		Game.settings.set_value("controls", "profile", "auto")
		Game.settings.save()
	if Game.drive != null and Game.drive.has_method("reload_controls"):
		Game.drive.reload_controls()
	Game.toast("Wheel buttons saved")
	Game.pop_screen()


func _input(event: InputEvent) -> void:
	# A pad only works the buttons on this screen, or a player without a wheel could not leave it.
	if (event is InputEventJoypadButton or event is InputEventJoypadMotion) and PadDevice.is_pad(event.device):
		return
	if is_visible_in_tree() and setup.handle(event, Time.get_ticks_msec()):
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	InputMapper.hold_commands()   # the drive scene keeps polling its commands behind this screen
	setup.tick(Time.get_ticks_msec())
	_held.text = "Held now: " + (", ".join(PackedStringArray(setup.held.values())) if not setup.held.is_empty() else "-")
	if _axis_row.visible:
		var a := setup.axis_capture.best()
		_axis_bar.value = 0.0 if a.is_empty() else a.last
		_axis_text.text = "nothing moving yet" if a.is_empty() else "Axis %d: %+.2f   travel %.2f" % [a.axis, a.last, AxisCapture.travel(a)]
	if int(setup.step().kind) == WheelSetup.Kind.INTRO:
		_now_set.text = _intro_text()


func _intro_text() -> String:
	var wheel := MenuInput.connected_wheel(setup.store)
	var pads := PackedStringArray()
	for id: int in Input.get_connected_joypads():
		pads.append(Input.get_joy_name(id))
	var found := "Wheel found: %s" % wheel if wheel != "" else (
		"No known wheel. Connected: " + ", ".join(pads) if not pads.is_empty() else "No wheel connected: plug it in, this page notices it.")
	return found + "\n\nFirst the steering and pedals, then one button at a time. Skip anything you do not want to change. " \
		+ "Buttons used while driving can be used again for the menus.\n\nUse the mouse, or Tab / arrows and Enter. Nothing is saved until you press Finish."


func _refresh() -> void:
	var s := setup.step()
	var kind := int(s.kind)
	var conflict := not setup.pending.is_empty()
	_discard_armed = false
	_buttons.cancel.text = "Cancel"
	_count.text = "Step %d of %d" % [setup.index, setup.steps.size() - 2] if kind in [WheelSetup.Kind.AXIS, WheelSetup.Kind.BUTTON] else String(s.title)
	_progress.value = setup.index
	_prompt.text = s.prompt
	_prompt.visible = s.prompt != ""
	_now_set.visible = kind != WheelSetup.Kind.DONE
	if kind != WheelSetup.Kind.INTRO:
		var where := "  (only works in the menus)" if int(s.get("use", 0)) == ControlsConfig.Use.MENU else ""
		_now_set.text = "Set to now: %s%s" % [ControlsStore.describe(setup.current_binding()), where]
	_axis_row.visible = kind == WheelSetup.Kind.AXIS
	_warn.visible = conflict
	if conflict:
		var names := PackedStringArray()
		for u: Array in setup.pending_users:
			names.append(u[1])
		_warn.text = "%s is already used for %s. Press it again to use it here instead (%s will have no button), or press a different one." % [
			ControlsStore.describe(setup.pending), " and ".join(names), " and ".join(names)]
	_note.text = setup.note
	_summary_scroll.visible = kind == WheelSetup.Kind.DONE
	if kind == WheelSetup.Kind.DONE:
		_fill_summary()
	var capture := kind in [WheelSetup.Kind.AXIS, WheelSetup.Kind.BUTTON]
	_buttons.back.visible = kind != WheelSetup.Kind.INTRO
	_buttons.start.visible = kind == WheelSetup.Kind.INTRO
	_buttons.skip.visible = capture
	_buttons.remove.visible = kind == WheelSetup.Kind.BUTTON
	_buttons.replace.visible = conflict
	_buttons.summary.visible = capture
	_buttons.finish.visible = kind == WheelSetup.Kind.DONE
	_first = _buttons.start if kind == WheelSetup.Kind.INTRO else (_buttons.finish if kind == WheelSetup.Kind.DONE else (_buttons.replace if conflict else _buttons.skip))
	focus_first()


func _fill_summary() -> void:
	for c in _summary.get_children():
		_summary.remove_child(c)
		c.queue_free()
	for s: Dictionary in setup.steps:
		if not (int(s.kind) in [WheelSetup.Kind.AXIS, WheelSetup.Kind.BUTTON]):
			continue
		var b := setup.binding_of(s)
		Ui.label(_summary, s.title, 16).custom_minimum_size.x = 200
		var text := "no button" if b.is_empty() else ControlsStore.describe(b)
		var l := Ui.label(_summary, text, 15, Ui.WARN if b.is_empty() else (Ui.GOOD if setup.edited.has(s.id) else Ui.DIM))
		l.custom_minimum_size.x = 300
