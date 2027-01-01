class_name TuneScreen
extends MenuScreen
## Upgrade and tune (ADR-280): the car fills the screen, the choices stand beside it, and the camera glides to the part
## being changed. First the areas of the car, then, in the same place, the parts and the settings of one area.
## Like the other car pages it works on a copy of the car in use until "Use this car".

## id, title, icon, view, part slots, words in the ids of its settings (SetupRows). What fits nowhere goes to the last.
const AREAS := [
	["engine", "Engine", "bolt", "engine", ["engine", "ecu", "intake_exhaust", "exhaust_tip", "cooling"], []],
	["drive", "Gearbox and drive", "gear", "gearbox", ["gearbox", "final_drive", "clutch", "differential", "propshaft"], ["final_drive", "diff_"]],
	["tyres", "Tyres and wheels", "tyre", "tyres", ["tyre", "tyre_rear", "wheels"], ["tyre_pressure"]],
	["brakes", "Brakes", "disc", "brakes", ["brake_front", "brake_bias", "handbrake"], ["brake"]],
	["suspension", "Suspension", "spring", "suspension", ["springs", "sway_bars"],
		["ride_height", "coilover", "springs", "spring_balance", "rake", "arb", "_bar", "damper", "bump_all", "rebound_all"]],
	["steering", "Steering and wheel angles", "wheel", "steering", ["steering", "steering_wheel"], ["steering", "toe", "camber"]],
	["aero", "Wings and airflow", "wing", "rear_wing", ["front_splitter", "canards", "side_skirts", "rear_wing", "rear_diffuser", "wishbones", "aero", "floor"], ["wing_"]],
	["body", "Body and weight", "weight", "above", [], []],
]
## Where the camera goes for a slot or setting whose own id is not a view. The first word found in the id counts.
const LOOK := [["wing_front", "front_splitter"], ["wing_rear", "rear_wing"], ["_front_bar", "springs_front"], ["_rear_bar", "springs_rear"], ["tyre_pressure_rear", "tyre_rear"], ["pressure_13_rear", "tyre_rear"], ["tyre", "tyres"],
	["brake_bias", "brakes_rear"], ["handbrake", "brakes_rear"], ["brake", "brakes"], ["ride_height_front", "springs_front"], ["ride_height_rear", "springs_rear"],
	["ride_height", "side"], ["coilover", "side"], ["rake", "side"], ["toe_front", "toe_front"], ["toe_rear", "toe_rear"], ["toe", "toe_front"], ["front_arb", "springs_front"],
	["rear_arb", "springs_rear"], ["_front", "springs_front"], ["_rear", "springs_rear"], ["spring", "springs_front"], ["damp", "springs_front"], ["bump_all", "springs_front"],
	["rebound_all", "springs_rear"], ["sway", "springs_front"], ["diff", "differential"], ["final_drive", "differential"], ["propshaft", "gearbox"], ["clutch", "gearbox"],
	["ecu", "engine"], ["cooling", "engine"], ["steering", "steering"], ["wishbones", "springs_front"], ["floor", "side"], ["fuel", "fuel_tank"], ["weight_reduction", "above"], ["ballast", "above"]]
const LEFT_W := 620.0
const INFO_H := 286.0

var _context := "menu"
var _from: Array = []                ## [camera, aim, fov]: where the room's camera was, in the car's frame
var _sel: Dictionary = {}
var _was: Dictionary = {}            ## the car in use when this page last looked
var _rules := ""                     ## "cup" when the car came under the race rules
var _area := ""                      ## the open area, "" = the list of areas
var _shown := ""                     ## the line explained at the bottom
var _asking := false
var _rows: Array = []                ## every line of the car: {id, area, title, options: [{id, title, ok, why, text, standard}], index, part}
var _lines := {}                     ## id -> Stepper of the open area, or area id -> Button
var _view: CarView
var _head: Label
var _sub: Label
var _list: VBoxContainer
var _info: VBoxContainer
var _figures: VBoxContainer
var _note: Label
var _use: Button
var _undo: Button
var _back: Button
var _foot: HBoxContainer
var _ask: HBoxContainer


func _init(context := "menu", from: Array = []) -> void:
	_context = context
	_from = from


func build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if not Game.garage_ok:
		var col := Ui.screen(self, 1100)
		Ui.title(col, "Upgrade and tune")
		Ui.para(col, "The parts data did not load: " + String(Game.garage.LoadError), Ui.SIZE_BODY, Ui.BAD)
		_first = back_button(col)
		return
	_sel = Game.garage_selection.duplicate(true)
	_was = _sel.duplicate(true)
	_rules = String(_sel.mode)
	_view = CarView.new()
	_view.full = true
	_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_view)
	_view.show_look(Game.car_look(_sel))
	if _from.size() == 3:
		_view.start_at(_from[0], _from[1], _from[2])
	_build_left()
	_build_info()
	resized.connect(_centre)
	_centre()
	_read()
	_open("")
	# The car covers the whole screen, so the room or the road behind it need not be drawn.
	get_tree().create_timer(0.3, true).timeout.connect(func() -> void:
		if is_inside_tree() and not is_queued_for_deletion():
			get_tree().root.disable_3d = true)


func _exit_tree() -> void:
	get_tree().root.disable_3d = false


func _build_left() -> void:
	var p := Ui.panel(self, Color(Ui.BG_SOLID, 0.90))
	p.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	p.offset_left = Ui.SPACE_XXL
	p.offset_right = Ui.SPACE_XXL + LEFT_W
	p.offset_top = 40
	p.offset_bottom = -48
	var col := Ui.vbox(p, Ui.SPACE_M)
	_head = Ui.label(col, "", 30)
	_sub = Ui.label(col, "", Ui.SIZE_BODY, Ui.DIM)
	_sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_list = ModsScreen._column(col, LEFT_W - 40)
	_list.add_theme_constant_override("separation", Ui.SPACE_S)
	(_list.get_parent() as MarginContainer).add_theme_constant_override("margin_left", 4)
	_note = Ui.para(col, "", Ui.SIZE_BODY, Ui.WARN)
	_foot = Ui.hbox(col, Ui.SPACE_S)
	_use = Ui.primary(Ui.icon_button(_foot, "check", "Use this car", _apply))
	_undo = Ui.icon_button(_foot, "undo", "Undo changes", func() -> void:
		_change(_was.duplicate(true))
		focus_first())
	_back = back_button(_foot)
	_ask = Ui.hbox(col, Ui.SPACE_S)
	_ask.visible = false
	Ui.primary(Ui.button(_ask, "Keep the changes", _apply, 180))
	Ui.button(_ask, "Throw them away", Game.pop_screen, 180)
	Ui.button(_ask, "Stay here", back, 120)


func _build_info() -> void:
	var p := Ui.panel(self, Color(Ui.BG_SOLID, 0.86))
	p.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	p.offset_left = Ui.SPACE_XXL + LEFT_W + Ui.SPACE_L
	p.offset_right = -Ui.SPACE_XXL
	p.offset_top = -48 - INFO_H
	p.offset_bottom = -48
	var row := Ui.hbox(p, Ui.SPACE_XL)
	_info = ModsScreen._column(row, 520, true)
	_figures = ModsScreen._column(row, 520)


## The car stands in the middle of the part of the screen that is free.
func _centre() -> void:
	if size.y > 0.0:
		var x0 := Ui.SPACE_XXL + LEFT_W
		_view.shift = Vector2(((x0 + size.x) * 0.5 - size.x * 0.5) / size.y, -(INFO_H + 48.0) * 0.5 / size.y)


# ------------------------------------------------------------------- the car --

## A race car leaves the race rules while something on it is against them, and comes back under them without it.
func _ruled(sel: Dictionary) -> Dictionary:
	if _rules != "cup":
		return sel
	var cup: Dictionary = Game.garage.WithMode(sel, "cup")
	return cup if bool(Game.garage.Status(cup).ok) else Game.garage.WithMode(sel, "open")


static func area_of(id: String, is_part: bool) -> String:
	for a: Array in AREAS:
		if (is_part and id in a[4]) or (not is_part and (a[5] as Array).any(func(w: String) -> bool: return id.contains(w))):
			return a[0]
	return "body"


static func view_of(id: String, seven := false) -> String:
	if CarView.has_view(id, seven):
		return id
	for l: Array in LOOK:
		if id.contains(l[0]):
			return l[1]
	return ""


## Everything that can be changed on this car, parts first, without the race rules in the way.
static func rows_of(sel: Dictionary) -> Array:
	var free: Dictionary = Game.garage.WithMode(sel, "open")
	var out: Array = []
	var by_slot := {}
	for shelf: Dictionary in Game.garage.ModShelves(free):
		for it: Dictionary in shelf.items:
			if not by_slot.has(it.slot):
				by_slot[it.slot] = {"id": it.slot, "area": area_of(it.slot, true), "title": it.slot_title, "options": [], "index": -1, "part": true}
				out.append(by_slot[it.slot])
			var r: Dictionary = by_slot[it.slot]
			var o := {"id": it.id, "title": it.name, "ok": String(it.state) in ["available", "fitted"], "why": " ".join(PackedStringArray(it.reasons)),
				"text": it.description, "effect": it.effect if it.effect != it.description else "", "caveat": it.caveat, "standard": it.is_default, "on": it.state == "fitted"}
			if bool(it.is_default):
				r.options.push_front(o)
			else:
				r.options.append(o)
	for r: Dictionary in out:
		if not r.options.any(func(o: Dictionary) -> bool: return o.standard):
			r.options.push_front({"id": "", "title": "Standard", "ok": true, "why": "", "text": "As the car comes.", "effect": "", "caveat": "", "standard": true, "on": false})
	for s: Dictionary in Game.garage.SetupRows(free):
		var name := String(SetupHelp.of(s.id).name)
		var end := SetupHelp.end(s.id)
		var r := {"id": s.id, "area": area_of(s.id, false), "title": (name + (", " + end.to_lower() if end != "" and not name.begins_with(end) else "")) if name != "" else s.title, "options": [], "index": -1, "part": false}
		for o: Dictionary in SetupHelp.sorted(s.id, s.options):
			r.options.append({"id": o.id, "title": SetupScreen.short(o.title), "ok": bool(o.allowed) or o.id == s.value, "why": o.reason, "text": "", "effect": "", "caveat": o.caveat, "standard": o.is_default, "on": o.id == s.value})
		out.append(r)
	out = out.filter(func(r: Dictionary) -> bool: return r.options.size() > 1)
	for r: Dictionary in out:
		for i in r.options.size():
			if bool(r.options[i].standard) and r.index < 0 or bool(r.options[i].on):
				r.index = i
	return out


static func standard_of(r: Dictionary) -> int:
	for i in r.options.size():
		if bool(r.options[i].standard):
			return i
	return 0


## The car with this choice of a line.
static func with_choice(sel: Dictionary, r: Dictionary, i: int) -> Dictionary:
	var free: Dictionary = Game.garage.WithMode(sel, "open")
	return Game.garage.Unfit(free, r.id) if bool(r.options[i].standard) else Game.garage.Fit(free, r.id, r.options[i].id)


func _row(id: String) -> Dictionary:
	for r: Dictionary in _rows:
		if r.id == id:
			return r
	return {}


func _read() -> void:
	_rows = rows_of(_sel)


func _change(sel: Dictionary) -> void:
	_sel = _ruled(sel)
	_read()
	# Another part can bring settings with it, or take them away.
	if _area != "" and _mine().map(func(r: Dictionary) -> String: return r.id) != _lines.keys():
		var at := _shown
		_fill()
		if _lines.has(at):
			(_lines[at] as Control).grab_focus()
	_update()


func _mine() -> Array:
	return _rows.filter(func(r: Dictionary) -> bool: return r.area == _area)


# ------------------------------------------------------------------ the page --

## Opens an area in place, or the list of areas again. The car stays where it is; only the camera moves.
func _open(area: String) -> void:
	var was := _area
	_area = area
	_fill()
	_update()
	if area == "" and _lines.has(was):
		_first = _lines[was]
	Ui.fade_in(_list)
	if is_node_ready():
		focus_first()


func _fill() -> void:
	ModsScreen._clear(_list)
	_lines = {}
	_first = null
	if _area == "":
		_fill_areas()
		return
	var a: Array = AREAS.filter(func(x: Array) -> bool: return x[0] == _area)[0]
	_head.text = a[1]
	var heading := ""
	for r: Dictionary in _mine():
		var at := "Parts" if r.part else "Settings"
		if at != heading:
			heading = at
			Ui.section(_list, at)
		var s := Stepper.new()
		s.wide = true
		s.skip = true
		s.title = r.title
		s.stepped.connect(func(i: int) -> void: _change(with_choice(_sel, _row(r.id), i)))
		s.refused.connect(func(i: int) -> void: _explain(r.id, i))
		s.focus_entered.connect(_look.bind(r.id))
		_list.add_child(s)
		_lines[r.id] = s
		if _first == null:
			_first = s


func _fill_areas() -> void:
	_head.text = "Upgrade and tune"
	if not UpgradeSteps.areas(_sel).is_empty():
		var s := Stepper.new()
		s.wide = true
		s.title = "Whole car"
		s.values = [{"text": "Standard", "ok": true}, {"text": "Street", "ok": true}, {"text": "Track", "ok": true}, {"text": "Your own choice", "ok": true}]
		s.stepped.connect(func(i: int) -> void:
			if i < 3:
				_change(UpgradeSteps.at_level(Game.garage.WithMode(_sel, "open"), [0, 1, 99][i])))
		s.focus_entered.connect(_look.bind("whole"))
		_list.add_child(s)
		_lines["whole"] = s
	for a: Array in AREAS:
		if _rows.any(func(r: Dictionary) -> bool: return r.area == a[0]):
			var b := _entry(a[2], a[1], _open.bind(a[0]))
			b.focus_entered.connect(_look.bind(a[0]))
			_lines[a[0]] = b
			if _first == null:
				_first = b
	Ui.section(_list, "More")
	_entry("pencil", "Design and paint", func() -> void: Game.push_screen(DesignScreen.new())).focus_entered.connect(_look.bind("design"))
	_entry("wrench", "Parts list, saved builds and compare", func() -> void: Game.push_screen(ModsScreen.new(_context))).focus_entered.connect(_look.bind("builds"))
	if _first == null:
		_first = _list.get_child(_list.get_child_count() - 2)


func _entry(icon: String, text: String, cb: Callable) -> Button:
	var b := Ui.icon_button(_list, icon, text, cb)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size.y = 52
	var l := Ui.label(b, "", Ui.SIZE_BODY, Ui.DIM)
	l.name = "State"
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.offset_right = -Ui.SPACE_M
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b


func _update() -> void:
	for r: Dictionary in _rows:
		if _area == "" or not _lines.has(r.id):
			continue
		var s: Stepper = _lines[r.id]
		s.values = r.options.map(func(o: Dictionary) -> Dictionary: return {"text": o.title, "ok": o.ok})
		s.index = r.index
		s.standard = standard_of(r)
		s.changed = s.index != s.standard
		s.queue_redraw()
	if _area == "":
		for a: Array in AREAS:
			if _lines.has(a[0]):
				var n := _rows.filter(func(r: Dictionary) -> bool: return r.area == a[0] and r.index != standard_of(r)).size()
				var l: Label = _lines[a[0]].get_node("State")
				l.text = "Standard" if n == 0 else ("1 change" if n == 1 else "%d changes" % n)
				l.add_theme_color_override("font_color", Ui.DIM if n == 0 else Ui.ACCENT)
		if _lines.has("whole"):
			var w: Stepper = _lines["whole"]
			w.index = _level()
			w.changed = w.index > 0
			w.queue_redraw()
	_sub.text = Game.setup_name() + (". Everything is free." if _area == "" else "")
	var dirty := changed()
	var status: Dictionary = Game.garage.Status(_sel)
	_use.disabled = not dirty or not bool(status.ok)
	_undo.disabled = not dirty
	_back.text = "Back" if _area == "" else "All areas"
	_note.text = ""
	if not bool(status.ok):
		_note.text = " ".join(PackedStringArray(status.errors))
	elif _rules == "cup" and String(_sel.mode) != "cup":
		_note.text = "This car has left the race rules. Races with Cup rules need it without these changes."
	_note.visible = _note.text != ""
	_view.show_look(Game.car_look(_sel))
	ModsScreen._clear(_figures)
	Ui.label(_figures, "Before, and with your changes" if dirty else "Nothing changed yet", Ui.SIZE_BODY, Ui.TEXT if dirty else Ui.DIM)
	if dirty:
		ModsCompare.changes(_figures, Game.garage.Figures(_was), Game.garage.Figures(_sel), "No calculated figure changes. You will feel it on the road, or see it on the car.")
	_explain(_shown)


## 0 standard, 1 street, 2 track, 3 anything else.
func _level() -> int:
	var free: Dictionary = Game.garage.WithMode(_sel, "open")
	for i in 3:
		if JSON.stringify(UpgradeSteps.at_level(free, [0, 1, 99][i]).options) == JSON.stringify(free.options) and (i > 0 or (free.options as Dictionary).is_empty()):
			return i
	return 3


## The line in focus: the camera goes to it and the text below says what it is.
func _look(id: String) -> void:
	_shown = id
	var v := ""
	for a: Array in AREAS:
		if _area == "" and a[0] == id:
			v = a[3]
	_view.look_at_part(view_of(id, _view.car.is_seven()) if _area != "" else v)
	_explain(id)


## no: the choice that was asked for and cannot be had.
func _explain(id: String, no := -1) -> void:
	ModsScreen._clear(_info)
	var r := _row(id) if _area != "" else {}
	if r.is_empty():
		var text: Array = {"whole": ["Whole car", "Fits a matching set of parts all over the car. Change single parts afterwards as you like."],
			"design": ["Design and paint", "Colours, stripes, numbers and stickers."],
			"builds": ["Parts list, saved builds and compare", "Every part with its details. Save a build, load one, or put two cars side by side."]}.get(id, [])
		if text.is_empty() and _area == "":
			var n := _rows.filter(func(x: Dictionary) -> bool: return x.area == id)
			var title := ""
			for a: Array in AREAS:
				if a[0] == id:
					title = a[1]
			text = [title, ", ".join(PackedStringArray(n.map(func(x: Dictionary) -> String: return x.title))) + "."]
		if not text.is_empty():
			Ui.label(_info, text[0], Ui.SIZE_HEADING, Ui.ACCENT)
			Ui.para(_info, text[1], Ui.SIZE_BODY, Ui.TEXT)
		return
	var o: Dictionary = r.options[r.index if no < 0 else no]
	if r.part:
		Ui.para(_info, o.title, Ui.SIZE_HEADING, Ui.ACCENT)
		for t: String in [o.text, o.effect]:
			if t != "":
				Ui.para(_info, t, Ui.SIZE_BODY, Ui.TEXT)
		if String(o.caveat) != "" and not String(o.caveat).contains("DB "):
			Ui.para(_info, "Good to know: " + String(o.caveat))
	else:
		var h := SetupHelp.of(id)
		Ui.para(_info, r.title, Ui.SIZE_HEADING, Ui.ACCENT)
		if String(h.what) != "":
			Ui.para(_info, h.what, Ui.SIZE_BODY, Ui.TEXT)
			for x: Array in [["left", h.less], ["right", h.more]]:
				var row := Ui.hbox(_info, Ui.SPACE_S)
				UiIcons.add(row, x[0], Ui.ACCENT, 20).size_flags_vertical = Control.SIZE_SHRINK_BEGIN
				Ui.para(row, x[1], Ui.SIZE_BODY, Ui.TEXT.lerp(Ui.DIM, 0.5)).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if no >= 0:
		Ui.para(_info, "%s cannot be fitted now. %s" % [o.title, o.why], Ui.SIZE_BODY, Ui.BAD)


## LB / RB: the next area, without going back to the list.
func switch_tab(step: int) -> void:
	if _asking or not Game.garage_ok:
		return
	var ids := AREAS.map(func(a: Array) -> String: return a[0]).filter(func(id: String) -> bool: return _rows.any(func(r: Dictionary) -> bool: return r.area == id))
	if _area != "":
		_open(ids[posmod(ids.find(_area) + step, ids.size())])
	else:
		(_lines[ids[posmod(ids.find(_shown) + step, ids.size())]] as Control).grab_focus()


func pad_look(stick: Vector2, zoom: float, delta: float) -> void:
	if _view != null:
		_view.pad(stick.x, zoom, delta)


func pad_hints() -> Array:
	return [["Right stick", "Turn the car"], ["LT / RT", "Zoom"]] + ([["Left / right", "Change"]] if _area != "" else [])


# ----------------------------------------------------------- keeping changes --

func changed() -> bool:
	return Game.garage_ok and JSON.stringify(_sel) != JSON.stringify(_was)


func _apply() -> void:
	ModsScreen.apply_car(_sel, _context)


## From the paint or the builds page: a car chosen there is the one to go on with.
func on_return() -> void:
	if JSON.stringify(Game.garage_selection) != JSON.stringify(_was):
		_was = Game.garage_selection.duplicate(true)
		_rules = String(_was.mode)
		_sel = _was.duplicate(true)
		_read()
		_fill()
	_update()


func leave() -> bool:
	if not changed():
		return true
	if not _asking:
		_ask_now()
	return false


func back() -> void:
	if _asking:
		_asking = false
		_foot.visible = true
		_ask.visible = false
		focus_first()
	elif _area != "" and Game.garage_ok:
		_open("")
	elif changed():
		_ask_now()
	else:
		Game.pop_screen()


func _ask_now() -> void:
	_asking = true
	_foot.visible = false
	_ask.visible = true
	(_ask.get_child(0) as Button).grab_focus()
