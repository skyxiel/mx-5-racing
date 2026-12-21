class_name GarageScreen
extends MenuScreen
## Garage (docs/GARAGE.md, GarageBridge): base car, Cup / Open mode, one choice per
## category (tyres, ARBs, fuel, ballast, open-mode parts). Every ESTIMATED / ASSUMED
## item is flagged "ESTIMATE" with its range and RR id; legality reasons are shown
## live; named setups save/load (user://garage_setups.json).
## Applying: from the main menu it becomes the car for the next drive; while
## driving it rebuilds the car only when it is stopped in the Vale garage bay,
## otherwise the car is moved to the garage first.
## All numbers shown come from the garage data files; none are written here.

var _context := "menu"
var _sel: Dictionary = {}
var _cats_box: VBoxContainer
var _summary: VBoxContainer
var _base_opt: OptionButton
var _mode_opt: OptionButton
var _saved_opt: OptionButton
var _name_edit: LineEdit
var _apply_btn: Button
var _info: Dictionary = {}


func _init(context := "menu") -> void:
	_context = context


func build() -> void:
	var col := Ui.screen(self, 1300)
	if not Game.garage_ok:
		Ui.title(col, "Garage", "The garage data did not load: " + String(Game.garage.LoadError))
		_first = back_button(col)
		return
	_sel = Game.garage_selection.duplicate(true)
	Ui.title(col, "Garage", "Car in use: %s.  %s" % [Game.setup_name(), _context_note()])
	var top := Ui.hbox(col, 14)
	_base_opt = OptionButton.new()
	_base_opt.custom_minimum_size = Vector2(330, 40)
	top.add_child(_base_opt)
	for b: Dictionary in Game.garage.Bases():
		_base_opt.add_item(String(b.title))
		_base_opt.set_item_metadata(_base_opt.item_count - 1, b)
	_base_opt.item_selected.connect(func(i: int) -> void:
		var b: Dictionary = _base_opt.get_item_metadata(i)
		var m: String = _sel.mode if (b.modes as Array).has(_sel.mode) else String(b.modes[0])
		_sel = Game.garage.DefaultSelection(String(b.id), m)
		_refresh(true))
	_mode_opt = OptionButton.new()
	_mode_opt.custom_minimum_size = Vector2(230, 40)
	top.add_child(_mode_opt)
	_mode_opt.item_selected.connect(func(i: int) -> void:
		var m := String(_mode_opt.get_item_metadata(i))
		var keep: Dictionary = _sel.options
		_sel = Game.garage.DefaultSelection(String(_sel.base), m)
		_sel.options = keep
		_refresh(true))
	var presets := OptionButton.new()
	presets.custom_minimum_size = Vector2(280, 40)
	presets.add_item("Load a preset...")
	for p: Dictionary in Game.garage.Presets():
		presets.add_item(String(p.title))
		presets.set_item_metadata(presets.item_count - 1, p.selection)
	presets.item_selected.connect(func(i: int) -> void:
		if i > 0:
			_sel = (presets.get_item_metadata(i) as Dictionary).duplicate(true)
			presets.select(0)
			_refresh(true))
	top.add_child(presets)
	Ui.button(top, "Cup-spec", func() -> void:
		_sel = Game.garage.DefaultSelection("cup_2026", "cup")
		_refresh(true), 130)
	var mid := Ui.hbox(col, 18)
	mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var left := ScrollContainer.new()
	left.custom_minimum_size = Vector2(760, 520)
	left.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	mid.add_child(left)
	_cats_box = Ui.vbox(left, 8)
	_cats_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var rp := Ui.panel(mid, Ui.PANEL_LIGHT)
	rp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var rs := ScrollContainer.new()
	rs.custom_minimum_size = Vector2(440, 500)
	rs.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rp.add_child(rs)
	_summary = Ui.vbox(rs, 6)
	_summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Saved setups.
	var srow := Ui.hbox(col, 12)
	_saved_opt = OptionButton.new()
	_saved_opt.custom_minimum_size = Vector2(320, 40)
	srow.add_child(_saved_opt)
	Ui.button(srow, "Load", _load_saved, 90)
	Ui.button(srow, "Delete", _delete_saved, 100)
	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "Setup name"
	_name_edit.custom_minimum_size = Vector2(260, 40)
	srow.add_child(_name_edit)
	Ui.button(srow, "Save setup", _save_named, 140)
	var brow := Ui.hbox(col, 12)
	_apply_btn = Ui.button(brow, "Apply", _apply, 360)
	_first = _apply_btn
	Ui.button(brow, "Revert", func() -> void:
		_sel = Game.garage_selection.duplicate(true)
		_refresh(true), 120)
	back_button(brow)
	_fill_saved()
	_refresh(true)


func _context_note() -> String:
	if _context == "menu":
		return "Apply makes it the car for your next drive."
	if Game.drive != null and Game.drive.has_method("can_apply_garage") and Game.drive.can_apply_garage():
		return "Car is stopped in the garage bay: Apply rebuilds it here."
	return "Apply moves the car to the Vale garage and rebuilds it (on other maps: at the start)."


func _refresh(rebuild_categories: bool) -> void:
	for i in _base_opt.item_count:
		if String((_base_opt.get_item_metadata(i) as Dictionary).id) == String(_sel.base):
			_base_opt.select(i)
			_mode_opt.clear()
			for m: String in (_base_opt.get_item_metadata(i) as Dictionary).modes:
				_mode_opt.add_item("Cup mode (legal Cup car)" if m == "cup" else "Open mode (any part)")
				_mode_opt.set_item_metadata(_mode_opt.item_count - 1, m)
				if m == String(_sel.mode):
					_mode_opt.select(_mode_opt.item_count - 1)
	if rebuild_categories:
		_build_categories()
	_info = Game.garage.Evaluate(_sel)
	_show_summary()


func _build_categories() -> void:
	for c in _cats_box.get_children():
		c.queue_free()
	for cat: Dictionary in Game.garage.Categories(String(_sel.base), String(_sel.mode)):
		var p := Ui.panel(_cats_box, Ui.PANEL_LIGHT)
		var v := Ui.vbox(p, 6)
		var row := Ui.hbox(v)
		var t := Ui.label(row, String(cat.title), 19)
		t.custom_minimum_size.x = 300
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var o := OptionButton.new()
		o.custom_minimum_size = Vector2(330, 40)
		row.add_child(o)
		var detail := Ui.vbox(v, 2)
		var active: String = Game.garage.ActiveOption(_sel, String(cat.id))
		for opt: Dictionary in cat.options:
			var label := String(opt.title)
			if bool(opt.is_default):
				label += "  (base)"
			if bool(opt.estimate):
				label += "  [estimate]"
			o.add_item(label)
			o.set_item_metadata(o.item_count - 1, opt)
			if String(opt.id) == active:
				o.select(o.item_count - 1)
		_show_option(detail, o.get_item_metadata(o.selected) if o.selected >= 0 else {})
		o.item_selected.connect(func(i: int) -> void:
			var opt: Dictionary = o.get_item_metadata(i)
			if bool(opt.is_default):
				(_sel.options as Dictionary).erase(String(cat.id))
			else:
				_sel.options[String(cat.id)] = String(opt.id)
			for c in detail.get_children():
				c.queue_free()
			_show_option(detail, opt)
			_refresh(false))


## Option details: status tag, each entry's value and range, caveat.
func _show_option(parent: VBoxContainer, opt: Dictionary) -> void:
	if opt.is_empty():
		return
	var tags := Ui.hbox(parent, 6)
	if bool(opt.estimate):
		Ui.tag(tags, "ESTIMATE · %s" % opt.weakest, Ui.WARN)
	elif (opt.entries as Array).is_empty():
		Ui.tag(tags, "BASE CAR", Ui.LINE.lightened(0.3))
	else:
		Ui.tag(tags, String(opt.weakest), Ui.GOOD)
	if not bool(opt.cup_legal):
		Ui.tag(tags, "NOT CUP-LEGAL", Ui.BAD)
	for e: Dictionary in opt.entries:
		var r: Array = e.range
		var val := ""
		match String(e.op):
			"scale":
				val = "x %s (range %s to %s)" % [_num(e.value), _num(r[0]), _num(r[1])]
			"add":
				val = "%s%s %s (range %s to %s)" % ["+" if float(e.value) >= 0.0 else "", _num(e.value), e.unit, _num(r[0]), _num(r[1])]
			_:
				val = "= %s %s (range %s to %s)" % [_num(e.value), e.unit, _num(r[0]), _num(r[1])]
		var line := Ui.label(parent, "%s  %s   %s %s" % [String(e.key), val, String(e.status), String(e.ref)], 16,
			Ui.WARN if bool(e.estimate) else Ui.DIM)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if String(opt.caveat) != "":
		Ui.para(parent, String(opt.caveat), 15, Ui.WARN.lerp(Ui.DIM, 0.4))


static func _num(x: Variant) -> String:
	var v := float(x)
	if absf(v) >= 1000.0:
		return str(roundi(v))
	return str(snappedf(v, 0.0001))


func _show_summary() -> void:
	for c in _summary.get_children():
		c.queue_free()
	var ok := bool(_info.get("ok", false))
	if not ok:
		Ui.label(_summary, "Not allowed", 24, Ui.BAD)
		for e: String in _info.get("errors", []):
			Ui.para(_summary, e, 16, Ui.BAD)
		_apply_btn.disabled = true
		_apply_btn.text = "Apply (fix the problems first)"
		return
	_apply_btn.disabled = false
	_apply_btn.text = _apply_text()
	var hr := Ui.hbox(_summary, 8)
	Ui.tag(hr, String(_info.badge), Ui.ACCENT)
	if String(_info.hud_flag) != "":
		Ui.tag(hr, String(_info.hud_flag), Ui.WARN)
	Ui.label(_summary, "Setup id " + String(_info.setup_id), 14, Ui.DIM)
	if String(_info.setup_id) == String(Game.garage_info.get("setup_id", "")):
		Ui.label(_summary, "= the car in use", 14, Ui.GOOD)
	var est: Array = _info.get("estimates", [])
	if not est.is_empty():
		Ui.label(_summary, "Estimates in this setup (%d)" % est.size(), 18, Ui.WARN)
		for e: Dictionary in est:
			Ui.para(_summary, "%s: %s" % [e.title, e.status], 16, Ui.WARN)
	var ch: Array = _info.get("changes", [])
	Ui.label(_summary, "Changes from the base car (%d)" % ch.size(), 18)
	if ch.is_empty():
		Ui.para(_summary, "None: this is the base car as delivered.", 14)
	for c: Dictionary in ch:
		var txt := ""
		if is_nan(float(c.old)):
			txt = "%s (table) %s" % [c.key, c.op]
		else:
			txt = "%s: %s -> %s %s" % [c.key, _num(c.old), _num(c.new), "" if String(c.unit) == "none" else String(c.unit)]
		Ui.para(_summary, "%s  [%s, %s]" % [txt, c.status, c.ref], 16, Ui.WARN if c.status in ["ESTIMATED", "ASSUMED", "UNKNOWN"] else Ui.DIM)
	Ui.para(_summary, "Damper coefficients stay at the base car's values (ADR-033). Limits: KL-041...043.", 13)


func _apply_text() -> String:
	if _context == "menu":
		return "Apply (car for the next drive)"
	if Game.drive != null and Game.drive.can_apply_garage():
		return "Apply (rebuild the car here)"
	return "Apply and move the car to the garage"


func _apply() -> void:
	var err := Game.set_garage_selection(_sel)
	if err != "":
		Game.toast("Not applied: " + err, 4.0, Ui.BAD)
		return
	Game.toast("Setup applied: %s %s" % [Game.setup_name(), String(Game.garage_info.get("hud_flag", ""))])
	if _context == "drive" and Game.drive != null:
		var e2: String = Game.drive.apply_garage()
		if e2 != "":
			Game.toast("Car not rebuilt: " + e2, 4.0, Ui.BAD)
		Game.close_pause()
		return
	Game.pop_screen()


func _fill_saved() -> void:
	_saved_opt.clear()
	var list: Array = Game.garage.SavedSetups()
	if list.is_empty():
		_saved_opt.add_item("No saved setups")
		_saved_opt.disabled = true
		return
	_saved_opt.disabled = false
	for s: Dictionary in list:
		_saved_opt.add_item(String(s.name) + ("  (data changed since saved)" if bool(s.changed) else ""))
		_saved_opt.set_item_metadata(_saved_opt.item_count - 1, s)


func _load_saved() -> void:
	if _saved_opt.disabled or _saved_opt.selected < 0:
		return
	var s: Dictionary = _saved_opt.get_item_metadata(_saved_opt.selected)
	_sel = (s.selection as Dictionary).duplicate(true)
	_name_edit.text = String(s.name)
	if bool(s.changed):
		Game.toast("'%s': the data behind this setup changed since it was saved; its old laps are not comparable." % s.name, 5.0, Ui.WARN)
	_refresh(true)


func _delete_saved() -> void:
	if _saved_opt.disabled or _saved_opt.selected < 0:
		return
	var s: Dictionary = _saved_opt.get_item_metadata(_saved_opt.selected)
	if Game.garage.DeleteSetup(String(s.name)):
		Game.toast("Deleted setup '%s'" % s.name)
	_fill_saved()


func _save_named() -> void:
	var n := _name_edit.text.strip_edges()
	if n == "":
		Game.toast("Type a name for the setup first", 3.0, Ui.WARN)
		_name_edit.grab_focus()
		return
	var err: String = Game.garage.SaveSetup(n, _sel)
	if err != "":
		Game.toast("Not saved: " + err, 4.0, Ui.BAD)
		return
	Game.toast("Setup saved: " + n)
	_fill_saved()
