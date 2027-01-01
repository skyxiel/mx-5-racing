class_name SetupScreen
extends MenuScreen
## Adjusting the car: one line per setting in tabs, what the chosen one does on the right, and what it changes.
## Like the garage it works on a copy; "Use this setup" makes it the car.

var _context := "menu"
var _sel: Dictionary = {}
var _tab := ""
var _rows: Array = []                ## GarageBridge.SetupRows(_sel)
var _lines := {}                     ## setting id -> Stepper
var _shown := ""                     ## setting explained on the right
var _asking := false
var _tabs: Array = []

var _list: VBoxContainer
var _help: VBoxContainer
var _figures: VBoxContainer
var _check: HBoxContainer
var _use: Button
var _undo: Button
var _standard: Button
var _foot: HBoxContainer
var _ask: HBoxContainer


func _init(context := "menu") -> void:
	_context = context


func build() -> void:
	var col := page("setup")
	if not Game.garage_ok:
		Ui.title(col, "Setup")
		Ui.para(col, "The parts data did not load: " + String(Game.garage.LoadError), Ui.SIZE_BODY, Ui.BAD)
		_first = back_button(col)
		return
	if _sel.is_empty():
		_sel = Game.garage_selection.duplicate(true)
	Ui.title(col, "Setup", Game.setup_name())
	_rows = Game.garage.SetupRows(_sel)
	_tabs = SetupHelp.TABS.filter(func(t: Array) -> bool: return _rows.any(func(r: Dictionary) -> bool: return SetupHelp.of(r.id).tab == t[0]))
	if _tabs.is_empty():
		Ui.para(col, "The parts on this car have nothing to adjust. Fit adjustable suspension or anti-roll bars under Parts and paint, or take the Cup race car.", Ui.SIZE_BODY)
		var go := Ui.hbox(col, Ui.SPACE_M)
		_first = Ui.primary(Ui.icon_button(go, "wrench", "Parts and paint", func() -> void: Game.open_garage(_context)))
		back_button(go)
		return
	if _tab == "" or not _tabs.any(func(t: Array) -> bool: return t[0] == _tab):
		_tab = _tabs[0][0]
	PlacePicker.tab_row(col, _tabs, _tab, func(id: String) -> void: _show(id))
	var mid := Ui.hbox(col, Ui.SPACE_L)
	mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list = ModsScreen._column(mid, 900, true)
	(_list.get_parent() as MarginContainer).add_theme_constant_override("margin_left", 4)
	var side := Ui.vbox(mid, Ui.SPACE_M)
	side.custom_minimum_size.x = 530
	_help = Ui.vbox(Ui.card(side), Ui.SPACE_S)
	(_help.get_parent() as Control).custom_minimum_size.y = 372
	var fig := Ui.card(side)
	fig.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_figures = ModsScreen._column(fig, 490)
	_check = Ui.hbox(Ui.card(side), Ui.SPACE_M)
	_draw_list()
	_foot = Ui.hbox(col, Ui.SPACE_M)
	_use = Ui.primary(Ui.icon_button(_foot, "check", _use_text(), _apply))
	_undo = Ui.icon_button(_foot, "undo", "Undo changes", func() -> void: _load(Game.garage_selection.duplicate(true)))
	_standard = Ui.button(_foot, "All settings to standard", _to_standard, 220)
	back_button(_foot)
	_ask = Ui.hbox(col, Ui.SPACE_M)
	_ask.visible = false
	Ui.label(_ask, "Keep your changes?", Ui.SIZE_BODY).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	Ui.primary(Ui.button(_ask, "Use this setup", _apply, 180))
	Ui.button(_ask, "Throw them away", Game.pop_screen, 180)
	Ui.button(_ask, "Stay here", back, 140)
	_update()


func _draw_list() -> void:
	_lines = {}
	var heading := ""
	var mine := _rows.filter(func(r: Dictionary) -> bool: return SetupHelp.of(r.id).tab == _tab)
	for part: String in ["Front", "Rear", ""]:
		for r: Dictionary in mine:
			if SetupHelp.end(r.id) != part:
				continue
			var at := part if part != "" else "Whole car"
			if at != heading:
				heading = at
				if mine.any(func(x: Dictionary) -> bool: return SetupHelp.end(x.id) != ""):
					Ui.section(_list, at)
			var s := Stepper.new()
			s.title = SetupHelp.of(r.id).name if SetupHelp.of(r.id).name != "" else String(r.title)
			s.stepped.connect(func(i: int) -> void:
				_sel = Game.garage.Fit(_sel, r.id, _options(r.id)[i].id)
				_update())
			s.refused.connect(func(i: int) -> void: _explain(r.id, _options(r.id)[i]))
			s.focus_entered.connect(func() -> void: _explain(r.id))
			_list.add_child(s)
			_lines[r.id] = s
			if _first == null or not is_instance_valid(_first) or _lines.size() == 1:
				_first = s
				_shown = r.id


func _options(id: String) -> Array:
	for r: Dictionary in _rows:
		if r.id == id:
			return SetupHelp.sorted(id, r.options)
	return []


## Reads the car again and shows it in the lines that are there; nothing is rebuilt, so the focus stays put.
func _update() -> void:
	_rows = Game.garage.SetupRows(_sel)
	for r: Dictionary in _rows:
		if not _lines.has(r.id):
			continue
		var s: Stepper = _lines[r.id]
		s.values = []
		var o := _options(r.id)
		for i in o.size():
			s.values.append({"text": short(o[i].title), "ok": o[i].allowed or o[i].id == r.value})
			if bool(o[i].is_default):
				s.standard = i
			if o[i].id == r.value:
				s.index = i
		s.changed = s.index != s.standard
		s.queue_redraw()
	var dirty := changed()
	var status: Dictionary = Game.garage.Status(_sel)
	_use.disabled = not dirty or not bool(status.ok)
	_undo.disabled = not dirty
	_standard.disabled = not _lines.values().any(func(s: Stepper) -> bool: return s.changed) and not _rows.any(func(r: Dictionary) -> bool: return (_sel.options as Dictionary).has(r.id))
	_draw_check(status, dirty)
	ModsScreen._clear(_figures)
	Ui.label(_figures, "Against the car you came with" if dirty else "Nothing changed yet", Ui.SIZE_BODY, Ui.TEXT if dirty else Ui.DIM)
	if dirty:
		ModsCompare.changes(_figures, Game.garage.Figures(Game.garage_selection), Game.garage.Figures(_sel), "No calculated figure changes. You will feel it on the road.")
	_explain(_shown)


func _draw_check(status: Dictionary, dirty: bool) -> void:
	ModsScreen._clear(_check)
	var ok := bool(status.ok)
	UiIcons.add(_check, "check" if ok else "warn", Ui.GOOD if ok else Ui.BAD, 28)
	var v := Ui.vbox(_check, 0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var cup := String(_sel.mode) == "cup"
	Ui.label(v, ("Passes the race rules" if cup else "Ready to drive") if ok else "Not ready", Ui.SIZE_BODY, Ui.GOOD if ok else Ui.BAD)
	Ui.para(v, " ".join(PackedStringArray(status.get("errors", []))) if not ok else ("Changed, not in use yet." if dirty else "This is the setup in use."), Ui.SIZE_SMALL)


## refused: the option that was asked for and is not allowed.
func _explain(id: String, refused := {}) -> void:
	_shown = id
	ModsScreen._clear(_help)
	var a := SetupHelp.of(id)
	var end := SetupHelp.end(id)
	Ui.label(_help, ("%s, %s" % [a.name, end.to_lower()]) if end != "" else String(a.name), Ui.SIZE_HEADING, Ui.ACCENT)
	Ui.para(_help, a.what, Ui.SIZE_BODY, Ui.TEXT)
	for x: Array in [["left", a.less], ["right", a.more]]:
		var row := Ui.hbox(_help, Ui.SPACE_S)
		var i := UiIcons.add(row, x[0], Ui.ACCENT, 20)
		i.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		Ui.para(row, x[1], Ui.SIZE_BODY, Ui.TEXT.lerp(Ui.DIM, 0.5)).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not refused.is_empty():
		Ui.para(_help, "%s is not allowed. %s" % [short(refused.title), refused.reason], Ui.SIZE_BODY, Ui.BAD)
		return
	if not _lines.has(id):
		return
	var o := _options(id)
	var now: Dictionary = o[(_lines[id] as Stepper).index]
	if String(now.caveat) != "" and not String(now.caveat).contains("DB "):   # those are notes on where a number comes from
		Ui.para(_help, "In this game: " + String(now.caveat).replace(" on the Compare tab", ""), Ui.SIZE_SMALL)


## Titles in the data say more than fits between two arrows.
static func short(title: String) -> String:
	return title.get_slice(" (", 0).get_slice(": ", 0).replace(" relative to base", "")


func changed() -> bool:
	return JSON.stringify(_sel) != JSON.stringify(Game.garage_selection)


func _load(sel: Dictionary) -> void:
	_sel = sel
	_update()
	focus_first()


func _to_standard() -> void:
	var s := _sel
	for r: Dictionary in _rows:
		s = Game.garage.Unfit(s, r.id)
	_load(s)


## LB / RB: the next tab.
func switch_tab(step: int) -> void:
	if _asking or _tabs.is_empty():
		return
	var ids := _tabs.map(func(t: Array) -> String: return t[0])
	_show(ids[posmod(ids.find(_tab) + step, ids.size())])


func _show(id: String) -> void:
	_tab = id
	on_return()
	focus_first.call_deferred()


func on_return() -> void:
	_first = null
	_asking = false
	for c in get_children():
		remove_child(c)
		c.queue_free()
	build()


func _use_text() -> String:
	if _context == "menu":
		return "Use this setup"
	if Game.drive != null and Game.drive.event != null:
		return "Use this setup and go again"
	return "Rebuild the car here" if Game.drive != null and Game.drive.can_apply_garage() else "Go to the garage and rebuild"


func _apply() -> void:
	ModsScreen.apply_car(_sel, _context)


## The side menu, too, asks before changes are lost.
func leave() -> bool:
	if not Game.garage_ok or not changed():
		return true
	if not _asking:
		back()
	return false


func back() -> void:
	if not Game.garage_ok or not changed():
		Game.pop_screen()
		return
	_asking = not _asking
	_foot.visible = not _asking
	_ask.visible = _asking
	if _asking:
		(_ask.get_child(1) as Button).grab_focus()
	else:
		focus_first()
