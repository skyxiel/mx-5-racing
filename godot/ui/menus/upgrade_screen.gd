class_name UpgradeScreen
extends MenuScreen
## Upgrades in big steps (ADR-096): one line per area of the car, from standard to the strongest parts, with the car and
## its figures beside it. The steps are sets of parts in config/garage/upgrades.json; single parts are under "Parts and
## paint", fine adjustment under "Setup". Everything is free. Like those pages it works on a copy of the car in use.

const DATA := "res://config/garage/upgrades.json"
const LEVELS := [["Standard", 0], ["Street", 1], ["Track", 99]]
const OWN := "Your own choice"

static var _data := {}

var _sel: Dictionary = {}
var _areas: Array = []
var _rules := ""                     ## "cup" when the car came under the race rules
var _lines: Array[Stepper] = []
var _asking := false
var _view: CarView
var _figures: VBoxContainer
var _note: Label
var _use: Button
var _undo: Button
var _foot: HBoxContainer
var _ask: HBoxContainer


## The lines for a car: [{id, title, slots, steps: [{title, parts}]}]; [] = none for this kind of car.
static func areas(sel: Dictionary) -> Array:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string(DataPath.at(DATA)))
	return (_data.bases as Dictionary).get(String(sel.get("base", "")), [])


## Which step of an area is fitted: 0 = standard, -1 = other parts than any step has.
static func step_of(sel: Dictionary, area: Dictionary) -> int:
	var now := {}
	for s: String in area.slots:
		if (sel.options as Dictionary).has(s):
			now[s] = sel.options[s]
	if now.is_empty():
		return 0
	for k in (area.steps as Array).size():
		if area.steps[k].parts == now:
			return k + 1
	return -1


## The car with this step of an area, and nothing else changed.
static func with_step(sel: Dictionary, area: Dictionary, step: int) -> Dictionary:
	var out := sel
	for s: String in area.slots:
		out = Game.garage.Unfit(out, s)
	if step > 0:
		for s: String in area.steps[step - 1].parts:
			out = Game.garage.Fit(out, s, area.steps[step - 1].parts[s])
	return out


## Every area at this step, or its highest.
static func at_level(sel: Dictionary, level: int) -> Dictionary:
	var out := sel
	for a: Dictionary in areas(sel):
		out = with_step(out, a, mini(level, (a.steps as Array).size()))
	return out


## A race car leaves the race rules while an upgrade is on it, and comes back under them without one.
func _ruled(sel: Dictionary) -> Dictionary:
	if _rules != "cup":
		return sel
	return Game.garage.WithMode(sel, "cup" if bool(Game.garage.Status(Game.garage.WithMode(sel, "cup")).ok) else "open")


func build() -> void:
	_sel = Game.garage_selection.duplicate(true)
	_areas = areas(_sel)
	_rules = String(_sel.mode)
	var col := page("garage_room", 1700)
	Ui.title(col, "Upgrades", Game.setup_name() + ". Everything is free.")
	var quick := Ui.hbox(col, Ui.SPACE_S)
	Ui.label(quick, "Whole car", Ui.SIZE_BODY, Ui.DIM).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for l: Array in LEVELS:
		Ui.button(quick, l[0], func() -> void: _change(at_level(_sel, l[1])), 150)
	var mid := Ui.hbox(col, Ui.SPACE_L)
	mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var list := ModsScreen._column(mid, 840, true)
	(list.get_parent() as MarginContainer).add_theme_constant_override("margin_left", 4)
	for a: Dictionary in _areas:
		var s := Stepper.new()
		s.title = a.title
		s.standard = 0
		s.stepped.connect(func(i: int) -> void:
			if i <= (a.steps as Array).size():
				_change(with_step(_sel, a, i)))
		s.refused.connect(func(i: int) -> void:
			_note.text = "" if i > (a.steps as Array).size() else " ".join(PackedStringArray(Game.garage.Status(_ruled(with_step(_sel, a, i))).errors)))
		s.focus_entered.connect(func() -> void: _look(a))
		list.add_child(s)
		_lines.append(s)
	_first = _lines[0]
	var side := Ui.vbox(mid, Ui.SPACE_M)
	side.custom_minimum_size.x = 780
	_view = CarView.new()
	_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(_view)
	var card := Ui.card(side)
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_figures = ModsScreen._column(card, 730)
	_note = Ui.para(col, "", Ui.SIZE_BODY, Ui.WARN)
	_foot = Ui.hbox(col, Ui.SPACE_M)
	_use = Ui.primary(Ui.icon_button(_foot, "check", "Fit these upgrades", _apply))
	_undo = Ui.icon_button(_foot, "undo", "Undo changes", func() -> void:
		_change(Game.garage_selection.duplicate(true))
		focus_first())
	back_button(_foot)
	_ask = Ui.hbox(col, Ui.SPACE_M)
	_ask.visible = false
	Ui.label(_ask, "Keep your changes?", Ui.SIZE_BODY).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	Ui.primary(Ui.button(_ask, "Fit these upgrades", _apply, 180))
	Ui.button(_ask, "Throw them away", Game.pop_screen, 180)
	Ui.button(_ask, "Stay here", back, 140)
	_update()


func _change(sel: Dictionary) -> void:
	_sel = _ruled(sel)
	_update()


func _update() -> void:
	for k in _areas.size():
		var a: Dictionary = _areas[k]
		var s := _lines[k]
		s.values = [{"text": "Standard", "ok": _fits(a, 0)}]
		for i in (a.steps as Array).size():
			s.values.append({"text": a.steps[i].title, "ok": _fits(a, i + 1)})
		s.index = step_of(_sel, a)
		if s.index < 0:                  # parts chosen one by one: a place of its own at the end
			s.values.append({"text": OWN, "ok": true})
			s.index = s.values.size() - 1
		s.changed = s.index > 0
		s.queue_redraw()
	var dirty := changed()
	var status: Dictionary = Game.garage.Status(_sel)
	_use.disabled = not dirty or not bool(status.ok)
	_undo.disabled = not dirty
	_note.text = "This car has left the race rules. Races with Cup rules need it without upgrades." if _rules == "cup" and String(_sel.mode) != "cup" else ""
	if not bool(status.ok):
		_note.text = " ".join(PackedStringArray(status.errors))
	_view.show_look(Game.car_look(_sel))
	ModsScreen._clear(_figures)
	Ui.label(_figures, "Now, and with these upgrades" if dirty else "Nothing changed yet", Ui.SIZE_BODY, Ui.TEXT if dirty else Ui.DIM)
	if dirty:
		ModsCompare.changes(_figures, Game.garage.Figures(Game.garage_selection), Game.garage.Figures(_sel), "No calculated figure changes. You will feel it on the road, or see it on the car.")


func _fits(area: Dictionary, step: int) -> bool:
	return bool(Game.garage.Status(_ruled(with_step(_sel, area, step))).ok)


## The camera goes to what is being changed.
func _look(area: Dictionary) -> void:
	if _view == null or _view.car == null:
		return
	for s: String in area.slots:
		if CarView.VIEWS.has(s) or CarView.VIEWS_SEVEN.has(s):
			_view.look_at_part(s)
			return
	_view.look_at_part({"tyre": "tyres", "brake_front": "brakes", "springs": "suspension", "sway_bars": "suspension"}.get(area.slots[0], ""))


func pad_look(stick: Vector2, zoom: float, delta: float) -> void:
	_view.pad(stick.x, zoom, delta)


func pad_hints() -> Array:
	return [["Left / right", "Change"], ["Right stick", "Turn the car"], ["LT / RT", "Zoom"]]


func changed() -> bool:
	return JSON.stringify(_sel) != JSON.stringify(Game.garage_selection)


func _apply() -> void:
	ModsScreen.apply_car(_sel, "menu")


func leave() -> bool:
	if not changed():
		return true
	if not _asking:
		back()
	return false


func back() -> void:
	if not changed():
		Game.pop_screen()
		return
	_asking = not _asking
	_foot.visible = not _asking
	_ask.visible = _asking
	if _asking:
		(_ask.get_child(1) as Button).grab_focus()
	else:
		focus_first()
