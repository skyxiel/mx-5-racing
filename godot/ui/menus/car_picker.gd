class_name CarPicker
extends MenuScreen
## Choosing a car in three steps (ADR-300): the car, its model, and a configuration of that model: the player's saved
## ones first, then the ready-made ones. A car with one model goes straight to its configurations.
## The go-kart page shows all karts at once.

const TILE := Vector2(486, 390)
const TILE_LOW := Vector2(486, 384)        ## cars and models have less to say

var _here := "home"               ## entry of the side menu
var _pick := Callable()           ## called with the build instead of making it the car in use (the garage)
var _for := {}                    ## a selection: only this car's models and configurations (a car standing in the garage)
var _car := ""                    ## CarList id, "" = step 1
var _base := ""                   ## the model, "" = step 2
var _shots: CarShots
var _ready_once := false


func _init(here := "home", pick := Callable(), only_for := {}) -> void:
	_here = here
	_pick = pick
	_for = only_for


## The selection that is marked and has the focus at first.
func _now() -> Dictionary:
	return _for if not _for.is_empty() else Game.garage_selection


func build() -> void:
	_first = null
	if not Game.garage_ok:
		var c := page(_here)
		Ui.title(c, "Choose a car")
		_first = back_button(c)
		return
	if not _ready_once:
		_ready_once = true
		if not _for.is_empty():
			_base = _for.base
			_car = CarList.of_base(_base).car.id
	var col := page(_here)
	_shots = CarShots.new()
	add_child(_shots)
	if _here == "kart":
		Ui.title(col, "Choose a kart")
		var all: Array = []
		for m: Dictionary in CarList.car("kart").models:
			all.append_array(CarList.configurations(m.base))
		_configurations(PlacePicker.tile_grid(col, 3), all)
	else:
		var step := 1 if _car == "" else (2 if _base == "" else 3)
		var car := CarList.car(_car)
		Ui.title(col, ["Choose a car" if not _pick.is_valid() else "Add a car to the garage", car.get("title", ""), car.get("title", "")][step - 1],
			["", "Choose the model.", ("%s. Choose the configuration. %s" % [CarList.of_base(_base).model.title, CarList.borrowed(CarList.of_base(_base).model)]).strip_edges() if step == 3 else ""][step - 1])
		_trail(col, step)
		match step:
			1: _cars(PlacePicker.tile_grid(col, 3))
			2: _models(col, car)
			3: _step_configurations(col)
	var foot := Ui.hbox(col, Ui.SPACE_M)
	var back_b := back_button(foot)
	if not _pick.is_valid():
		Ui.icon_button(foot, "bolt", "Upgrade and tune", func() -> void: Game.push_screen(TuneScreen.new()))
	if _first == null:
		_first = back_b


## Where you are, and a way back to the earlier steps.
func _trail(col: Node, step: int) -> void:
	var row := Ui.hbox(col, Ui.SPACE_XS)
	var texts := ["1  Car", "2  Model", "3  Configuration"]
	for i in 3:
		var b := Ui.button(row, texts[i], _go_to.bind(i + 1), 200)
		UiStyle.tab_button(b, i + 1 == step)
		b.disabled = i + 1 > step or i + 1 < _lowest() or (i == 1 and step == 3 and not _has_models())
		b.focus_mode = Control.FOCUS_NONE if b.disabled else Control.FOCUS_ALL


func _has_models() -> bool:
	return (CarList.car(_car).models as Array).size() > 1


## The first step this page may show: a car that stands in the garage stays the same car.
func _lowest() -> int:
	return 1 if _for.is_empty() else (2 if _has_models() else 3)


func _tile(grid: Node, sel: Dictionary, title: String, sub: String, on: bool, cb: Callable) -> PickTile:
	var t := PickTile.new(TILE if _base != "" or _here == "kart" else TILE_LOW, 250, on)
	grid.add_child(t)
	_shots.picture(t.picture, Game.car_look(sel))
	t.words(title, sub)
	t.pressed.connect(cb)
	if _first == null or on:
		_first = t
	return t


func _saved(bases: Array) -> int:
	return Game.garage.Builds().filter(func(b: Dictionary) -> bool: return not bool(b.preset) and b.selection.base in bases).size()


## The car in use stands for its model, otherwise the ready-made one nearest to standard does.
func _shown(base: String) -> Dictionary:
	if _now().base == base:
		return _now()
	var plain := {}
	for b: Dictionary in CarList.configurations(base):
		if bool(b.preset) and (plain.is_empty() or b.selection.options.size() < plain.options.size()):
			plain = b.selection
	return plain if not plain.is_empty() else Game.garage.DefaultSelection(base, "open")


func _cars(grid: Node) -> void:
	for c: Dictionary in CarList.all():
		var bases: Array = c.models.map(func(m: Dictionary) -> String: return m.base)
		var on: bool = _now().base in bases
		var sub := ", ".join(PackedStringArray(c.models.map(func(m: Dictionary) -> String: return m.title)))
		if bases.size() > 4:                     # too many to name
			sub = "%d models" % bases.size()
		var own: Array = c.models.filter(func(m: Dictionary) -> bool: return not m.has("physics_from"))
		var t := _tile(grid, _shown(_now().base if on else (bases[0] if own.is_empty() else own[0].base)), c.title, sub, on, func() -> void: _enter(c.id))
		_saved_fact(t, bases)
		if on and not _pick.is_valid():
			t.fact("check", "In use", Ui.ACCENT)


func _saved_fact(t: PickTile, bases: Array) -> void:
	var n := _saved(bases)
	if n > 0:
		t.fact("save", "%d saved" % n)


## Under a heading per generation once the car has more than one.
func _models(col: Node, car: Dictionary) -> void:
	var gens: Array = []
	for m: Dictionary in car.models:
		if not m.get("generation", "") in gens:
			gens.append(m.get("generation", ""))
	var list := Ui.scroll(col)
	(list.get_parent() as ScrollContainer).follow_focus = true
	for g: String in gens:
		if gens.size() > 1:
			Ui.section(list, g)
		var grid := _grid(list)
		for m: Dictionary in car.models:
			if m.get("generation", "") == g:
				var on: bool = _now().base == m.base
				var t := _tile(grid, _shown(m.base), m.title, ("%s %s" % [car.title, g]).strip_edges() + ("" if CarList.borrowed(m) == "" else "\n" + CarList.borrowed(m)), on, func() -> void:
					_base = m.base
					_show())
				t.fact("car", m.get("kind", "Road"))
				_saved_fact(t, [m.base])
				if on and not _pick.is_valid():
					t.fact("check", "In use", Ui.ACCENT)


func _grid(list: Node) -> GridContainer:
	var m := MarginContainer.new()         # room for the focus ring inside the scrolling area
	for side: String in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 5)
	list.add_child(m)
	var g := GridContainer.new()
	g.columns = 3
	g.add_theme_constant_override("h_separation", 14)
	g.add_theme_constant_override("v_separation", 14)
	m.add_child(g)
	return g


func _step_configurations(col: Node) -> void:
	# A car in use without a name would be missing from the list: it can be saved here.
	if _for.is_empty() and not _pick.is_valid() and Game.garage_selection.base == _base and not CarList.has_name(Game.garage_selection):
		var row := Ui.hbox(Ui.card(col), Ui.SPACE_M)
		Ui.label(row, "The car you are using is not saved yet. Save it as", Ui.SIZE_BODY).size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var edit := LineEdit.new()
		edit.text = Game.garage.FreeBuildName("My " + String(CarList.of_base(_base).model.title))
		edit.max_length = 40
		edit.custom_minimum_size = Vector2(360, 44)
		row.add_child(edit)
		Ui.icon_button(row, "save", "Save", func() -> void: _save(edit.text))
		edit.text_submitted.connect(_save)
	var all := CarList.configurations(_base)
	var list := Ui.scroll(col)
	(list.get_parent() as ScrollContainer).follow_focus = true
	for own: bool in [true, false]:
		Ui.section(list, "Your configurations" if own else "Ready-made")
		var some := all.filter(func(b: Dictionary) -> bool: return bool(b.preset) != own)
		if some.is_empty():
			Ui.para(list, "None saved for this model yet. Change the car under Upgrade and tune, then save it here.", Ui.SIZE_BODY)
		else:
			_configurations(_grid(list), some)


func _configurations(grid: Node, builds: Array) -> void:
	var now: String = Game.garage.SetupId(_now())
	for b: Dictionary in builds:
		var on := String(b.setup_id) == now and (not _pick.is_valid() or not _for.is_empty())
		var n := (b.selection.options as Dictionary).size()
		var t := _tile(grid, b.selection, b.name, "Standard" if n == 0 else "%d change%s from standard" % [n, "" if n == 1 else "s"], on, func() -> void: _take(b))
		for f: Array in SessionScreen.car_facts(b.selection):
			t.fact(f[0], f[1])
		if on:
			t.fact("check", "In use" if _for.is_empty() else "This one", Ui.ACCENT)


func _save(text: String) -> void:
	var n := text.strip_edges()
	var err := "Type a name first." if n == "" else ""
	if err == "" and Game.garage.Builds().any(func(b: Dictionary) -> bool: return String(b.name) == n):
		err = "There is already a configuration called %s. Choose another name." % n
	if err == "":
		err = Game.garage.SaveSetup(n, Game.garage_selection)
	Game.toast(err if err != "" else "Saved: " + n, 4.0, Ui.WARN if err != "" else Ui.TEXT)
	if err == "":
		_show()


func _take(b: Dictionary) -> void:
	if _pick.is_valid():
		Game.pop_screen()
		_pick.call(b)
		return
	var err := ""
	if bool(b.preset):
		err = Game.use_preset(Game.garage.PresetId(b.name))
	else:
		err = Game.keep_unsaved_car()
		if err == "":
			err = Game.set_garage_selection(b.selection)
	if err != "":
		Game.toast("Not changed: " + err, 4.0, Ui.BAD)
		return
	Game.pop_screen()


# ------------------------------------------------------------------ steps --

func _enter(id: String) -> void:
	_car = id
	_base = "" if _has_models() else String(CarList.car(id).models[0].base)
	_show()


func _go_to(step: int) -> void:
	if step < 3:
		_base = ""
	if step < 2:
		_car = ""
	_show()


func back() -> void:
	var step := 1 if _car == "" else (2 if _base == "" else 3)
	if _here == "kart" or not Game.garage_ok or step <= _lowest():
		Game.pop_screen()
	elif step == 3 and _has_models():
		_go_to(2)
	else:
		var was := _car
		_go_to(1)
		_focus_car(was)


## Back from a car: the focus is on that car, not on the one in use.
func _focus_car(id: String) -> void:
	var at := CarList.all().find(CarList.car(id))
	var tiles := find_children("*", "PickTile", true, false)
	if at >= 0 and at < tiles.size():
		_first = tiles[at]


## LB / RB: the next model, through all cars.
func switch_tab(step: int) -> void:
	if _here == "kart" or _base == "":
		return
	var bases: Array = []
	for c: Dictionary in CarList.all() if _for.is_empty() else [CarList.car(_car)]:
		for m: Dictionary in c.models:
			bases.append(m.base)
	_base = bases[posmod(bases.find(_base) + step, bases.size())]
	_car = CarList.of_base(_base).car.id
	_show()


func _show() -> void:
	on_return()
	focus_first.call_deferred()


func on_return() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	build()
