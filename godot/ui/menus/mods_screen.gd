class_name ModsScreen
extends MenuScreen
## Mods and garage: choose parts, adjust the car, keep builds and compare them (MODIFICATION_BRIEF §E, §G, §H).
## Works on a copy of Game.garage_selection; Apply makes it the car. While driving, Apply rebuilds the car when it
## is stopped in the Vale garage bay and otherwise moves it there first.
## Every number comes from GarageBridge; none are written here.

const TABS := ["Parts", "Paint", "Setup", "Builds", "Compare"]
## Paint and wheel colours: our own mixes with plain names.
const PAINTS := [["Deep red", "#6b0a10"], ["Bright red", "#b3121a"], ["Orange", "#c4500a"], ["Yellow", "#d1a106"], ["Racing green", "#0c3b24"], ["Teal", "#0b5a5c"], ["Sky blue", "#4f8fc0"],
	["Blue", "#123f8c"], ["Navy", "#0c1a38"], ["Purple", "#3a1650"], ["White", "#e4e6ea"], ["Silver", "#9a9ea5"], ["Grey", "#3f444c"], ["Sand", "#a08d6c"], ["Black", "#0b0c0e"]]
const RIMS := [["Silver", "#999ba3"], ["White", "#dcdde0"], ["Gunmetal", "#2c2e33"], ["Black", "#0d0d0f"], ["Bronze", "#6b451f"], ["Gold", "#9a7420"], ["Red", "#a01018"], ["Blue", "#17458f"]]
const STATES := {"fitted": ["FITTED", Ui.ACCENT], "available": ["", Ui.DIM], "blocked": ["DOES NOT FIT THIS BUILD", Ui.BAD], "locked": ["NOT SIMULATED YET", Ui.DIM]}

var _context := "menu"
var _sel: Dictionary = {}
var _tab := 0
var _shelf := "engine"
var _slot_id := ""                ## part shown on the right: "slot/option"
var _show_detail := false
var _name := ""                   ## name of the build last loaded or saved
var _armed := ""                  ## build waiting for a second press on Delete
var _status: Dictionary = {}
var _focus := ""                  ## meta "key" of the control to focus after a rebuild

var _head: HBoxContainer
var _tabs: HBoxContainer
var _warn: VBoxContainer
var _body: HBoxContainer
var _foot: HBoxContainer
var _side: VBoxContainer
var _asking := false
var _view: CarView
var _view_note: Label
var _right: VBoxContainer
var _colours: Dictionary = {}


func _init(context := "menu") -> void:
	_context = context


func build() -> void:
	var col := Ui.screen(self, 1780)
	Ui.title(col, "Mods and garage")
	if not Game.garage_ok:
		Ui.para(col, "The parts data did not load: " + String(Game.garage.LoadError), 20, Ui.BAD)
		_first = back_button(col)
		return
	_sel = Game.garage_selection.duplicate(true)
	_colours = Game.colours.duplicate(true)
	_name = Game.setup_name()
	_head = Ui.hbox(col, 14)
	_warn = Ui.vbox(col, 4)
	_tabs = Ui.hbox(col, 8)
	var mid := Ui.hbox(col, 18)
	mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body = Ui.hbox(mid, 18)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# The car stays put on the right while the lists change; its details are underneath.
	_right = Ui.vbox(mid, 6)
	_right.custom_minimum_size.x = 790
	_view = CarView.new()
	_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_view.size_flags_stretch_ratio = 1.25
	_right.add_child(_view)
	_view_note = Ui.label(_right, "", 16, Ui.DIM)
	var rp := Ui.panel(_right, Ui.PANEL_LIGHT)
	rp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_side = _column(rp, 740)
	_foot = Ui.hbox(col, 14)
	refresh()
	_first = _tabs.get_child(0)


func changed() -> bool:
	return JSON.stringify(_sel) != JSON.stringify(Game.garage_selection) or _colours != Game.colours


## Redraws everything from _sel and puts the focus back where it was.
func refresh(focus_key := "") -> void:
	if focus_key != "":
		_focus = focus_key
	_status = Game.garage.Status(_sel)
	_draw_head()
	_draw_tabs()
	for c in _body.get_children():
		c.queue_free()
	_clear(_side)
	_right.visible = TABS[_tab] != "Compare"
	_show_car()
	match TABS[_tab]:
		"Parts": _draw_parts()
		"Paint": _draw_paint()
		"Setup": _draw_setup()
		"Builds": _draw_builds()
		"Compare": _body.add_child(ModsCompare.new(_sel))
	_draw_foot()
	_link_foot()
	_restore_focus.call_deferred()


## Down from the last row of a list always finds the buttons at the bottom, also when most of them are greyed out.
func _link_foot() -> void:
	var on := _foot.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return not b.disabled)
	var rows := _body.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return not b.disabled)
	if on.is_empty() or rows.is_empty():
		return
	var last: Node = rows.back().get_parent()
	for b: Button in rows:
		if b.get_parent() == last:
			b.focus_neighbor_bottom = b.get_path_to(on[0])


## The car as built, or with one more part on trial.
func _show_car(trial := {}, note := "") -> void:
	_view.show_look(Game.car_look(_sel if trial.is_empty() else trial, _colours))
	_view_note.text = note if note != "" else ("Your car. Right stick turns it, LT and RT zoom." if PadDevice.on_pad else "Your car. Drag to turn it, scroll to zoom.")
	_view_note.add_theme_color_override("font_color", Ui.DIM if note == "" else Ui.WARN)


## LB / RB: the next tab.
func switch_tab(step: int) -> void:
	if _asking or not Game.garage_ok:
		return
	_tab = posmod(_tab + step, TABS.size())
	refresh("tab/%d" % _tab)


## Right stick: turns the car and scrolls its details. Triggers: nearer and further.
func pad_look(stick: Vector2, zoom: float, delta: float) -> void:
	if _view == null or not _right.visible:
		return
	_view.pad(stick.x, zoom, delta)
	PadMenus.scroll(_side.get_parent().get_parent(), stick.y, delta)


func pad_hints() -> Array:
	return [["Right stick", "Turn the car, scroll its details"], ["LT / RT", "Zoom"]] if _right != null and _right.visible else []


func _restore_focus() -> void:
	if _focus == "":
		return
	for c: Control in find_children("*", "Control", true, false):
		if c.has_meta("key") and c.get_meta("key") == _focus and not c.is_queued_for_deletion() and c.is_visible_in_tree():
			c.grab_focus()
			break
	_focus = ""


static func _clear(n: Node) -> void:
	for c in n.get_children():
		n.remove_child(c)
		c.queue_free()


func _keyed(c: Control, key: String) -> Control:
	c.set_meta("key", key)
	return c


# --------------------------------------------------------------------- frame --

func _draw_head() -> void:
	_clear(_head)
	var bases: Array = Game.garage.Bases()
	bases.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return Mx5Car.CAR_KEYS.find(Game.car_key_of({"base": a.id})) < Mx5Car.CAR_KEYS.find(Game.car_key_of({"base": b.id})))
	for b: Dictionary in bases:
		var on := String(b.id) == String(_sel.base)
		var t := _toggle(_head, Game.car_title({"base": b.id}), on, func() -> void:
			if not on:
				_sel = Game.garage.DefaultSelection(String(b.id), String(b.modes[0]))
				_name = ""
				_slot_id = ""
				refresh("base/" + String(b.id)))
		_keyed(t, "base/" + String(b.id))
	if String(_sel.base).begins_with("cup"):
		_keyed(Ui.check_row(_head, "Race rules (only legal Cup parts)", String(_sel.mode) == "cup", func(want: bool) -> void:
			_sel = Game.garage.WithMode(_sel, "cup" if want else "open")
			refresh("rules")), "rules")
	Ui.spring(_head)
	var n := (_sel.options as Dictionary).size()
	Ui.label(_head, _name if _name != "" and not changed() else ("Standard car" if n == 0 else "%d change%s from standard" % [n, "" if n == 1 else "s"]), 20).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if changed():
		Ui.tag(_head, "NOT APPLIED YET", Ui.WARN)
	if int(_status.get("estimates", 0)) > 0:
		Ui.tag(_head, "%d ESTIMATED" % int(_status.estimates), Ui.WARN)
	_clear(_warn)
	for e: String in _status.get("errors", []):
		Ui.para(_warn, "This car is not ready: " + e, 18, Ui.BAD)
	for w: String in _status.get("warnings", []):
		Ui.para(_warn, w, 18, Ui.WARN)
	if String(_sel.mode) == "cup" and not bool(_status.ok) and (_status.errors as Array).any(func(e: String) -> bool: return e.contains("Cup class")):
		_keyed(Ui.button(_warn, "Turn race rules off", func() -> void:
			_sel = Game.garage.WithMode(_sel, "open")
			refresh("rules"), 220), "rules_off").size_flags_horizontal = Control.SIZE_SHRINK_BEGIN


func _draw_tabs() -> void:
	_clear(_tabs)
	for i in TABS.size():
		var b := _toggle(_tabs, TABS[i], i == _tab, func() -> void:
			_tab = i
			refresh("tab/%d" % i))
		b.custom_minimum_size.x = 150
		_keyed(b, "tab/%d" % i)


static func _toggle(parent: Node, text: String, on: bool, cb: Callable) -> Button:
	var b := Ui.button(parent, text, cb)
	if on:
		b.add_theme_stylebox_override("normal", Ui.box(Ui.SELECTED_BG, 6, 14, Ui.ACCENT))
	return b


func _draw_foot() -> void:
	_clear(_foot)
	if _asking:
		Ui.label(_foot, "Keep your changes?", 20).size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var yes := Ui.primary(Ui.button(_foot, "Apply them", _apply, 180))
		yes.disabled = not bool(_status.ok)
		_keyed(yes, "ask")
		_keyed(Ui.button(_foot, "Throw them away", Game.pop_screen, 200), "discard")
		Ui.button(_foot, "Stay here", back, 150)
		return
	var a := Ui.primary(Ui.button(_foot, apply_text(), _apply, 330))
	a.disabled = not bool(_status.ok) or not changed()
	_keyed(a, "apply")
	Ui.button(_foot, "Undo changes", func() -> void:
		_sel = Game.garage_selection.duplicate(true)
		_colours = Game.colours.duplicate(true)
		_name = Game.setup_name()
		refresh("tab/%d" % _tab), 170).disabled = not changed()
	Ui.button(_foot, "Back to standard", func() -> void:
		_sel = Game.garage.DefaultSelection(String(_sel.base), String(_sel.mode))
		_name = ""
		refresh("tab/%d" % _tab), 190).disabled = (_sel.options as Dictionary).is_empty()
	back_button(_foot)


func apply_text() -> String:
	if _context == "menu":
		return "Use this car"
	if Game.drive != null and Game.drive.can_apply_garage():
		return "Rebuild the car here"
	return "Go to the garage and rebuild"


func _apply() -> void:
	apply_car(_sel, _context, _colours)


## Makes sel the car and leaves the screen: straight away from the menu, by way of the garage bay while driving.
static func apply_car(sel: Dictionary, context: String, cols := {}) -> void:
	var err := Game.set_garage_selection(sel)
	if err != "":
		Game.toast("Not applied: " + err, 4.0, Ui.BAD)
		return
	if not cols.is_empty():
		Game.set_colours(cols)
	Game.toast("Car ready: " + Game.setup_name())
	if context == "drive" and Game.drive != null:
		var e2: String = Game.drive.apply_garage()
		if e2 != "":
			Game.toast("Car not rebuilt: " + e2, 4.0, Ui.BAD)
		Game.close_pause()
		return
	Game.pop_screen()


func back() -> void:
	if not Game.garage_ok:
		Game.pop_screen()
	elif _asking:
		_asking = false
		_draw_foot()
		_tabs.get_child(_tab).grab_focus()
	elif changed():
		_asking = true
		_draw_foot()
		_focus = "ask" if bool(_status.ok) else "discard"
		_restore_focus.call_deferred()
	else:
		Game.pop_screen()


static func _column(parent: Node, width: float, expand := false) -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.custom_minimum_size.x = width
	sc.follow_focus = true
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if expand:
		sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(sc)
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_right", 14)
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(m)
	return Ui.vbox(m, 10)


# --------------------------------------------------------------------- parts --

func _draw_parts() -> void:
	var shelves: Array = Game.garage.ModShelves(_sel)
	var left := _column(_body, 250)
	var mid := _column(_body, 640, true)
	for s: Dictionary in shelves:
		if (s.items as Array).is_empty():
			continue
		var b := _toggle(left, ("•  " if bool(s.changed) else "") + String(s.title), String(s.id) == _shelf, func() -> void:
			_shelf = String(s.id)
			_slot_id = ""
			refresh("shelf/" + String(s.id)))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if bool(s.changed):
			b.add_theme_color_override("font_color", Ui.ACCENT)
		_keyed(b, "shelf/" + String(s.id))
	var shown: Dictionary = {}
	for s: Dictionary in shelves:
		if String(s.id) != _shelf:
			continue
		var slot := ""
		for it: Dictionary in s.items:
			if String(it.slot) != slot:
				slot = String(it.slot)
				Ui.label(mid, String(it.slot_title), 22, Ui.ACCENT)
				if not (s.items as Array).any(func(x: Dictionary) -> bool: return x.slot == it.slot and x.state == "fitted"):
					Ui.para(mid, "Nothing fitted.", 17)
			_part_card(mid, it)
			var key := "%s/%s" % [it.slot, it.id]
			if key == _slot_id or (shown.is_empty() and String(it.state) == "fitted"):
				shown = it
		if shown.is_empty() and not (s.items as Array).is_empty():
			shown = s.items[0]
	_draw_side(shown)


func _part_card(parent: Node, it: Dictionary) -> void:
	var key := "%s/%s" % [it.slot, it.id]
	var fitted: bool = it.state == "fitted"
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", Ui.box(Ui.PANEL_LIGHT, 8, 18, Ui.ACCENT if fitted else Ui.LINE))
	parent.add_child(card)
	var row := Ui.hbox(card, 16)
	var v := Ui.vbox(row, 4)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var dead: bool = it.state in ["blocked", "locked"]
	Ui.para(v, String(it.name), 20, Ui.DIM if dead else Ui.TEXT)
	if String(it.effect) != "" and not bool(it.is_default):
		Ui.para(v, String(it.effect), 17)
	var tags := Ui.hbox(v, 6)
	if STATES[it.state][0] != "":
		Ui.tag(tags, STATES[it.state][0], STATES[it.state][1])
	if bool(it.is_default):
		Ui.tag(tags, "STANDARD", Ui.DIM)
	if bool(it.estimate):
		Ui.tag(tags, "ESTIMATED", Ui.WARN)
	for r: String in it.reasons:
		Ui.para(v, r, 17, Ui.BAD if it.state == "blocked" else Ui.DIM)
	var text := "Details"
	var act := func() -> void:
		_slot_id = key
		_draw_side(it)
	if it.state == "available":
		text = "Fit"
		act = func() -> void:
			_slot_id = key
			_sel = Game.garage.Fit(_sel, String(it.slot), String(it.id))
			refresh("part/" + key)
	elif fitted and not bool(it.is_default):
		text = "Remove"
		act = func() -> void:
			_slot_id = key
			_sel = Game.garage.Unfit(_sel, String(it.slot))
			refresh("part/" + key)
	var b := Ui.button(row, text, act, 120)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.focus_entered.connect(func() -> void:
		_slot_id = key
		_draw_side(it))
	_keyed(b, "part/" + key)


## Right column: the part in focus, then the whole car against the standard one.
func _draw_side(it: Dictionary) -> void:
	_clear(_side)
	if it.is_empty():
		_view.look_at_part(_shelf)
		_show_car()
	else:
		_view.look_at_part(String(it.slot) if CarView.VIEWS.has(String(it.slot)) else _shelf)
		if String(it.state) in ["available", "blocked"]:
			_show_car(Game.garage.Fit(_sel, String(it.slot), String(it.id)), "Shown with: %s  (not fitted)" % it.name)
		else:
			_show_car()
	if not it.is_empty():
		Ui.para(_side, String(it.name), 24, Ui.TEXT)
		for t: String in [it.description, it.effect]:
			if t != "" and not (t == it.effect and t == it.description):
				Ui.para(_side, t, 18, Ui.TEXT.lerp(Ui.DIM, 0.4))
		if String(it.state) == "available":
			var trial: Dictionary = Game.garage.Fit(_sel, String(it.slot), String(it.id))
			Ui.label(_side, "If you fit it", 18, Ui.ACCENT)
			ModsCompare.changes(_side, Game.garage.Figures(_sel), Game.garage.Figures(trial), "No change in the calculated figures.")
		if String(it.caveat) != "":
			Ui.para(_side, "Good to know: " + String(it.caveat), 16)
		if String(it.cost) != "":
			Ui.para(_side, "Published price: " + String(it.cost), 16)
		if String(it.install) != "":
			Ui.para(_side, "Fitting: " + String(it.install), 16)
		if not (it.detail as Array).is_empty():
			Ui.check_row(_side, "Engineering detail", _show_detail, func(on: bool) -> void:
				_show_detail = on
				_draw_side(it)).focus_mode = Control.FOCUS_ALL
			if _show_detail:
				detail_lines(_side, it.detail)
	_side.add_child(HSeparator.new())
	Ui.label(_side, "Your build against the standard car", 18, Ui.ACCENT)
	var base: Dictionary = Game.garage.DefaultSelection(String(_sel.base), String(_sel.mode))
	ModsCompare.changes(_side, Game.garage.Figures(base), Game.garage.Figures(_sel), "Nothing changed yet." if bool(_status.ok) else "Fix the problem above to see the figures.")


## Name, value, evidence tag and source of every number behind a part.
static func detail_lines(parent: Node, lines: Array) -> void:
	for d: Dictionary in lines:
		Ui.para(parent, "%s: %s" % [d.name, d.value], 16, Ui.TEXT)
		Ui.para(parent, "%s, %s. %s" % [String(d.status).to_lower().replace("-", " "), d.ref, d.notes], 14, Ui.WARN.lerp(Ui.DIM, 0.4) if bool(d.estimate) else Ui.DIM)


# --------------------------------------------------------------------- paint --

func _draw_paint() -> void:
	var car_key: String = Game.car_key_of(_sel)
	_view.look_at_part("")
	var col := _column(_body, 900, true)
	_swatches(col, "Body colour", "paint", PAINTS, {"road": "Standard red", "cup": "Race white", "seven": "Standard green"}[car_key])
	_swatches(col, "Wheel colour", "rims", RIMS, "As supplied")
	Ui.label(col, "Design", 22, Ui.ACCENT)
	var designs := Ui.hbox(col, 12)
	var choices := [["Standard", ""], ["Plain", "plain"], ["Race stripes", "race"], ["Rally", "rally"]]
	if car_key == "seven":
		choices = [["Bare aluminium", ""], ["All painted", "plain"], ["Race stripes", "race"]]
	for d: Array in choices:
		_keyed(_toggle(designs, d[0], _colours[car_key].livery == d[1], func() -> void:
			_colours[car_key].livery = d[1]
			refresh("livery/" + String(d[0]))), "livery/" + String(d[0]))
	Ui.para(col, "Colours only change the look. Each car keeps its own, whichever build is loaded." + {"road": "", "cup": " Standard means stripes on the race car and the rally design once gravel suspension is fitted. The number always stays.", "seven": " Bare aluminium leaves the bonnet, sides and tail unpainted and colours the nose and wings."}[car_key], 17)
	Ui.para(_side, "The windscreen, aero screen and roll cage are on the Parts tab, under Body." if car_key == "seven" else "Wheels, lip, splitter, spoiler, wing, bonnet, roof and roll bar are on the Parts tab, under Wheels, Aerodynamics and Body.", 18)


func _swatches(parent: Node, title: String, field: String, list: Array, standard: String) -> void:
	var car_key: String = Game.car_key_of(_sel)
	Ui.label(parent, title, 22, Ui.ACCENT)
	var g := GridContainer.new()
	g.columns = 4
	g.add_theme_constant_override("h_separation", 12)
	g.add_theme_constant_override("v_separation", 12)
	parent.add_child(g)
	for c: Array in [[standard, ""]] + list:
		var on: bool = _colours[car_key][field] == c[1]
		var b := _toggle(g, "      " + String(c[0]), on, func() -> void:
			_colours[car_key][field] = c[1]
			refresh("%s/%s" % [field, c[0]]))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(212, 54)
		_keyed(b, "%s/%s" % [field, c[0]])
		var chip := Panel.new()
		var fill: Color = Color(c[1]) if c[1] != "" else Mx5Car.standard_paint(car_key) if field == "paint" else CarWheelStyles.of(String(Game.garage.Look(_sel).parts.get("wheels", ""))).color
		chip.add_theme_stylebox_override("panel", Ui.box(fill, 15, 0, Ui.CHIP_EDGE))
		chip.position = Vector2(12, 12)
		chip.size = Vector2(30, 30)
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(chip)


# --------------------------------------------------------------------- setup --

func _draw_setup() -> void:
	var list := _column(_body, 900, true)
	var rows: Array = Game.garage.SetupRows(_sel)
	if rows.is_empty():
		Ui.para(list, "The parts on this car have nothing to adjust. The Cup race car has adjustable dampers, ride height, toe, anti-roll bars, fuel and ballast.", 20)
	for r: Dictionary in rows:
		var row := Ui.hbox(Ui.panel(list, Ui.PANEL_LIGHT), 14)
		var t := Ui.para(row, String(r.title), 19, Ui.TEXT)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var opts: Array = r.options
		var o := OptionButton.new()
		o.custom_minimum_size = Vector2(430, 44)
		o.clip_text = true
		var now: Dictionary = {}
		for i in opts.size():
			o.add_item(String(opts[i].title) + ("  (standard)" if bool(opts[i].is_default) else ""))
			o.set_item_disabled(i, not bool(opts[i].allowed))
			if String(opts[i].reason) != "":
				o.set_item_tooltip(i, String(opts[i].reason))
			if opts[i].id == r.value:
				o.select(i)
				now = opts[i]
		row.add_child(o)
		_keyed(o, "setup/" + String(r.id))
		o.item_selected.connect(func(i: int) -> void:
			_sel = Game.garage.Fit(_sel, String(r.id), String(opts[i].id))
			refresh("setup/" + String(r.id)))
		o.focus_entered.connect(func() -> void: _setup_side(r, now))
	_setup_side(rows[0] if not rows.is_empty() else {}, {})


func _setup_side(r: Dictionary, now: Dictionary) -> void:
	_clear(_side)
	_view.look_at_part("suspension")
	if not now.is_empty():
		Ui.para(_side, String(r.title), 24, Ui.TEXT)
		if String(now.caveat) != "":
			Ui.para(_side, "Good to know: " + String(now.caveat), 16)
		detail_lines(_side, now.detail)
		_side.add_child(HSeparator.new())
	Ui.label(_side, "Your build against the standard car", 18, Ui.ACCENT)
	var base: Dictionary = Game.garage.DefaultSelection(String(_sel.base), String(_sel.mode))
	ModsCompare.changes(_side, Game.garage.Figures(base), Game.garage.Figures(_sel), "Nothing changed yet.")


# -------------------------------------------------------------------- builds --

func _draw_builds() -> void:
	_view.look_at_part("")
	Ui.label(_side, "Your build against the standard car", 18, Ui.ACCENT)
	ModsCompare.changes(_side, Game.garage.Figures(Game.garage.DefaultSelection(String(_sel.base), String(_sel.mode))), Game.garage.Figures(_sel), "Nothing changed yet.")
	var col := _column(_body, 900, true)
	var save := Ui.hbox(Ui.panel(col, Ui.PANEL_LIGHT), 14)
	Ui.label(save, "Save this car as", 19).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var edit := LineEdit.new()
	edit.text = Game.garage.FreeBuildName("My build")
	edit.max_length = 40
	edit.custom_minimum_size = Vector2(330, 44)
	save.add_child(edit)
	var sb := Ui.button(save, "Save", func() -> void: _save(edit.text), 120)
	sb.disabled = not bool(_status.ok)
	_keyed(sb, "save")
	edit.text_submitted.connect(_save)
	var builds: Array = Game.garage.Builds()
	Ui.label(col, "Your builds", 22, Ui.ACCENT)
	if not builds.any(func(b: Dictionary) -> bool: return not bool(b.preset)):
		Ui.para(col, "None yet. Fit some parts and save the car above.", 18)
	else:
		Ui.para(col, "Rename uses the name typed in the box above.", 16)
	for b: Dictionary in builds:
		if not bool(b.preset):
			_build_card(col, b, edit)
	Ui.label(col, "Ready-made", 22, Ui.ACCENT)
	for b: Dictionary in builds:
		if bool(b.preset):
			_build_card(col, b, edit)


func _build_card(parent: Node, b: Dictionary, edit: LineEdit) -> void:
	var n := String(b.name)
	var sel: Dictionary = b.selection
	var row := Ui.hbox(Ui.panel(parent, Ui.PANEL_LIGHT), 10)
	var v := Ui.vbox(row, 4)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Ui.para(v, n, 20, Ui.TEXT)
	var count := (sel.options as Dictionary).size()
	var kind: String = Game.car_title(sel, true)
	Ui.para(v, "%s  ·  %s%s" % [kind, "standard" if count == 0 else "%d change%s" % [count, "" if count == 1 else "s"], "" if String(b.notes) == "" else "\n" + String(b.notes)], 17)
	if bool(b.changed):
		Ui.para(v, "The data behind a part has changed since you saved this, so old lap times do not compare.", 16, Ui.WARN)
	if not bool(b.ok):
		Ui.para(v, "Cannot be used now: " + String(b.error), 16, Ui.BAD)
	var load_b := Ui.button(row, "Load", func() -> void:
		_sel = sel.duplicate(true)
		_name = n
		_armed = ""
		Game.toast("Loaded: " + n)
		refresh("load/" + n), 100)
	_keyed(load_b, "load/" + n)
	Ui.button(row, "Copy", func() -> void:
		var name_new: String = Game.garage.FreeBuildName(n + " copy")
		_report(Game.garage.SaveSetup(name_new, sel), "Copied to: " + name_new)
		refresh("load/" + name_new), 90).disabled = not bool(b.ok)
	if not bool(b.preset):
		Ui.button(row, "Rename", func() -> void:
			var to := edit.text.strip_edges()
			_report(Game.garage.RenameBuild(n, to), "Renamed to: " + to)
			refresh("load/" + to), 110).tooltip_text = "Uses the name in the box at the top"
		var d := Ui.button(row, "Sure?" if _armed == n else "Delete", func() -> void:
			if _armed != n:
				_armed = n
				refresh("delete/" + n)
				return
			_armed = ""
			if Game.garage.DeleteSetup(n):
				Game.toast("Deleted: " + n)
			refresh("save"), 100)
		_keyed(d, "delete/" + n)
	for x in row.get_children():
		if x is Button:
			x.size_flags_vertical = Control.SIZE_SHRINK_CENTER


func _save(text: String) -> void:
	var n := text.strip_edges()
	if n == "":
		Game.toast("Type a name first", 3.0, Ui.WARN)
		return
	if Game.garage.Builds().any(func(b: Dictionary) -> bool: return String(b.name) == n):
		Game.toast("There is already a build called %s. Choose another name." % n, 4.0, Ui.WARN)
		return
	if _report(Game.garage.SaveSetup(n, _sel), "Saved: " + n):
		_name = n
	refresh("load/" + n)


func _report(err: String, done: String) -> bool:
	Game.toast(done if err == "" else err, 3.0, Ui.TEXT if err == "" else Ui.BAD)
	return err == ""
