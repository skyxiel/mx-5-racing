class_name TrackEditor
extends MenuScreen
## The track builder: the drawing (TrackCanvas) with everything else in a panel on the right. Worked with a pad alone, or mouse and keys.

const PANEL_W := 430.0

static var wanted := ""               ## the track to open when no other is given (coming back from a test drive)
static var last := ""                 ## for the list: the one worked on last

var track: Dictionary
var canvas: TrackCanvas
var changed := false
var _dialog: ConfirmDialog
var _name: LineEdit
var _facts: Label
var _wrong: Label
var _point: Label
var _height: HSlider
var _width: HSlider
var _dirt: CheckBox
var _run_off: OptionButton
var _drive: Button
var _race: Button
var _undo: Button
var _view: Button
var _bridge: Button
var _bridge_look: OptionButton
var _redo: Button
var _filling := false                 ## the panel is being brought up to date, not used


func _init(t := {}) -> void:
	track = t if not t.is_empty() else MyTracks.find(wanted).duplicate(true)
	if track.is_empty():
		track = MyTracks.starter("club")
	wanted = ""


func build() -> void:
	last = String(track.get("id", ""))
	var bg := ColorRect.new()
	bg.color = Ui.BG_SOLID
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	canvas = TrackCanvas.new(track)
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.offset_right = -PANEL_W
	add_child(canvas)
	canvas.edited.connect(func() -> void:
		changed = true
		_show())
	canvas.picked.connect(_show)
	canvas.view_changed.connect(_show)
	canvas.panel_wanted.connect(func() -> void: (_drive if not _drive.disabled else _name as Control).grab_focus())
	_panel()
	_first = canvas
	_show()


func _panel() -> void:
	var side := PanelContainer.new()
	side.add_theme_stylebox_override("panel", Ui.box(Ui.PANEL, 0, Ui.SPACE_M, Ui.LINE))
	side.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	side.offset_left = -PANEL_W
	side.offset_bottom = -40            # the pad's button strip
	add_child(side)
	var v := Ui.scroll(side, 100)
	(v.get_parent() as ScrollContainer).follow_focus = true
	_name = LineEdit.new()
	_name.max_length = MyTracks.NAME_LENGTH
	_name.text = track.name
	_name.custom_minimum_size.y = 44
	_name.text_changed.connect(func(n: String) -> void:
		track.name = MyTracks.tidy_name(n)
		changed = true)
	v.add_child(_name)
	_facts = Ui.para(v, "", Ui.SIZE_BODY, Ui.TEXT)
	_wrong = Ui.para(v, "", Ui.SIZE_BODY, Ui.WARN)
	_wrong.custom_minimum_size.y = 52
	_drive = Ui.primary(Ui.icon_button(v, "wheel", "Test drive", _go))
	_drive.custom_minimum_size.y = 52
	var two := Ui.hbox(v)
	_race = Ui.icon_button(two, "flag", "Race here", _go_race, 195)
	Ui.icon_button(two, "save", "Save", func() -> void: _save(), 195)
	two = Ui.hbox(v)
	_undo = Ui.icon_button(two, "undo", "Undo", func() -> void: canvas.undo(), 195)
	_redo = Ui.button(two, "Redo", func() -> void: canvas.redo(), 195)
	_view = Ui.button(v, "", func() -> void: canvas.set_flat(not TrackCanvas.flat))
	_point = Ui.section(v, "Point")
	_height = Ui.slider_row(v, "Height", -100, 100, 1, 0, "%+d m", func(x: float) -> void: _change(2, x), 80)
	_width = Ui.slider_row(v, "Width", 7, 18, 0.5, 10, "%.1f m", func(x: float) -> void: _change(3, x), 80)
	for s: HSlider in [_height, _width]:
		s.custom_minimum_size.x = 150      # the usual 240 is wider than this panel
	_dirt = Ui.check_row(v, "Dirt from here to the next point", false, func(on: bool) -> void: _change(4, 1.0 if on else 0.0))
	two = Ui.hbox(v)
	Ui.button(two, "Start the lap here", func() -> void: canvas.start_here(), 195)
	Ui.button(two, "Remove point", func() -> void: canvas.remove(), 195)
	Ui.section(v, "Bridge")
	_bridge = Ui.button(v, "", _make_bridge)
	_bridge_look = Ui.option_row(v, "Look", TrackBridge.LOOKS.keys().map(func(k: String) -> Array: return [k, TrackBridge.LOOKS[k]]), track.get("bridge", "concrete"), func(id: Variant) -> void:
		canvas.remember()
		track.bridge = String(id)
		canvas.refresh(), 190)
	_bridge_look.custom_minimum_size.x = 190
	Ui.section(v, "Track")
	_run_off = Ui.option_row(v, "Space beside the road", [["narrow", "Narrow"], ["normal", "Normal"], ["wide", "Wide"]], track.run_off, func(id: Variant) -> void:
		canvas.remember()
		track.run_off = String(id)
		canvas.refresh(), 190)
	_run_off.custom_minimum_size.x = 190
	Ui.button(v, "Drive it the other way round", func() -> void: canvas.turn_round())
	two = Ui.hbox(v)
	Ui.button(two, "Save as a copy", _copy, 195)
	Ui.button(two, "Save as a file", _export, 195)
	two = Ui.hbox(v)
	Ui.button(two, "Delete track", _delete, 195)
	Ui.button(two, "All tracks", leave_editor, 195)


func _show() -> void:
	_filling = true
	var s := canvas.shape
	var ok := canvas.ok()
	_facts.text = "%.2f km  ·  %d corners  ·  %d m high  ·  steepest %d %%" % [s.length / 1000.0, s.corners, roundi(s.range), roundi(s.steepest)]
	var n := (s.problems as Array).size()
	_wrong.text = "Ready to drive." if ok else String(s.problems[0].text) + ("" if n == 1 else " (and %d more)" % (n - 1))
	_wrong.add_theme_color_override("font_color", Ui.GOOD if ok else Ui.WARN)
	_drive.disabled = not ok
	_race.disabled = not ok
	_undo.disabled = not canvas.can_undo()
	_redo.disabled = not canvas.can_redo()
	var p: Array = track.points[canvas.chosen]
	_point.text = "Point %d of %d%s" % [canvas.chosen + 1, (track.points as Array).size(), ", start line" if canvas.chosen == 0 else ""]
	_height.value = p[2]
	_width.value = p[3]
	_dirt.set_pressed_no_signal(p[4] > 0.5)
	_view.text = "Show as a 3D model" if TrackCanvas.flat else "Show from above"
	var c := canvas.crossing()
	_bridge.text = "Swap over and under" if c.get("ok", false) else "Make a bridge"
	for k in _bridge_look.item_count:
		if _bridge_look.get_item_metadata(k) == track.get("bridge", ""):
			_bridge_look.select(k)
	for k in _run_off.item_count:
		if _run_off.get_item_metadata(k) == track.run_off:
			_run_off.select(k)
	_filling = false


func _make_bridge() -> void:
	if not canvas.bridge():
		Game.toast("Draw the road across itself first. Then this button lifts one part over the other.", 5.0)


func _change(what: int, value: float) -> void:
	if not _filling:
		canvas.set_value(what, value)


func _save(quiet := false) -> bool:
	if not changed and String(track.get("id", "")) != "":
		if not quiet:
			Game.toast("Saved")
		return true
	track.name = MyTracks.tidy_name(_name.text)
	if not MyTracks.save(track):
		return false
	changed = false
	last = track.id
	if not quiet:
		Game.toast("Track saved: " + track.name)
	return true


func _go() -> void:
	if canvas.ok() and _save(true):
		Session.choose("time_trial", track.id)
		Game.start_drive(track.id, "time_trial")


func _go_race() -> void:
	if canvas.ok() and _save(true):
		Session.choose("race", track.id)
		Game.push_screen(SessionScreen.new("race"))


func _copy() -> void:
	track.id = ""
	track.name = MyTracks.free_name(MyTracks.tidy_name(_name.text))
	_name.text = track.name
	changed = true
	_save()


func _export() -> void:
	if not canvas.ok():
		Game.toast("Put the marked places right first.", 4.0, Ui.WARN)
		return
	track.name = MyTracks.tidy_name(_name.text)
	var path := MyTracks.export_to(track, MyTracks.share_folder())
	Game.toast("Could not write to your Downloads folder." if path == "" else "Saved in Downloads: " + path.get_file(), 6.0, Ui.WARN if path == "" else Ui.TEXT)


func _delete() -> void:
	if not String(track.get("id", "")).begins_with("my_"):
		changed = false
		Game.pop_screen()
		return
	_dialog = ConfirmDialog.ask(self, "Delete %s?" % track.name, "The track is gone for good. Lap times driven on it stay in the records.", "Delete", func() -> void:
		MyTracks.remove(track.id)
		changed = false
		Game.pop_screen())


## Asks first when something is not saved.
func leave_editor() -> void:
	if not changed:
		Game.pop_screen()
		return
	_dialog = ConfirmDialog.ask(self, "Save %s?" % track.name, "There are changes that are not saved yet.", "Save", func() -> void:
		if _save():
			Game.pop_screen(), "Don't save", func() -> void:
			changed = false
			Game.pop_screen())


## B: close the question, put the point back, go from the panel to the drawing, and only then leave.
func back() -> void:
	if is_instance_valid(_dialog) and _dialog.is_inside_tree():
		_dialog.cancel()
	elif canvas.carrying:
		canvas.put_back()
	elif not canvas.has_focus():
		canvas.grab_focus()
	else:
		leave_editor()


func pad_look(look: Vector2, zoom: float, delta: float) -> void:
	canvas.look(look, zoom, delta)


func pad_hints() -> Array:
	if not canvas.has_focus():
		return []
	return [["Left stick", "Move"], ["A", "Put down" if canvas.carrying else "Pick up / add a point"], ["D-pad", "Height, width"], ["X", "Remove"], ["LB / RB", "Undo / redo"], ["Y", "Test drive, save, more"], ["Right stick, LT / RT", "Look, zoom"], ["Click it", "3D / from above"]]
