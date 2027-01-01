class_name CarPicker
extends MenuScreen
## Every car ready to drive as a card: the ready-made ones by kind, and the player's own builds.

const TABS := [["cup", "Cup race car"], ["road", "Road MX-5"], ["seven", "Caterham Seven"], ["hatch", "Hatchbacks"], ["coupe", "Coupes"], ["rally", "Rally cars"], ["gt", "GT and hill climb"], ["kart", "Go-karts"], ["mine", "Your builds"]]

## The tab a car key stands under, when it is not its own.
const GROUPS := {"mini": "hatch", "gti": "hatch", "s15": "coupe", "mustang": "coupe", "escort": "rally", "evo": "rally", "gt3": "gt", "single": "gt", "sr5": "kart", "dmax": "kart"}

var _tab := ""
var _here := "home"               ## entry of the side menu


var _pick := Callable()           ## called with the build instead of making it the car in use (the garage)


func _init(here := "home", pick := Callable()) -> void:
	_here = here
	_pick = pick


func build() -> void:
	_first = null
	var now := String(Game.garage_info.get("setup_id", ""))
	if _tab == "":
		_tab = tab_of(Game.garage_selection)
	var col := page(_here)
	Ui.title(col, "Choose a kart" if _here == "kart" else "Choose a car" if not _pick.is_valid() else "Add a car to the garage")
	if _here == "kart":                    # karts only, ready-made and the player's own together
		_tab = "kart"
	else:
		PlacePicker.tab_row(col, TABS, _tab, func(id: String) -> void: _show(id))
	var grid := PlacePicker.tile_grid(col, 3)
	var shots := CarShots.new()
	add_child(shots)
	var builds: Array = Game.garage.Builds() if Game.garage_ok else []
	for b: Dictionary in builds:
		if not bool(b.ok) or ((_tab == "mine") == bool(b.preset) and _here != "kart") or (_tab != "mine" and tab_of(b.selection) != _tab):
			continue
		var on := String(b.setup_id) == now and not _pick.is_valid()
		var t := PickTile.new(Vector2(486, 390), 250, on)
		grid.add_child(t)
		shots.picture(t.picture, Game.car_look(b.selection))
		for f: Array in SessionScreen.car_facts(b.selection):
			t.fact(f[0], f[1])
		if on:
			t.fact("check", "In use", Ui.ACCENT)
		var n := (b.selection.options as Dictionary).size()
		t.words(b.name, "Standard" if n == 0 else "%d change%s from standard" % [n, "" if n == 1 else "s"])
		t.pressed.connect(func() -> void: _take(b))
		if _first == null or on:
			_first = t
	if grid.get_child_count() == 0:
		Ui.para(col, "None yet. Build one under Parts and paint, and save it there.", Ui.SIZE_BODY)
	var foot := Ui.hbox(col, Ui.SPACE_M)
	var back_b := back_button(foot)
	if not _pick.is_valid():
		Ui.icon_button(foot, "wrench", "Parts and paint", func() -> void: Game.open_garage("menu"))
	if _first == null:
		_first = back_b


static func tab_of(sel: Dictionary) -> String:
	return GROUPS.get(Game.car_key_of(sel), Game.car_key_of(sel))


func _take(b: Dictionary) -> void:
	if _pick.is_valid():
		Game.pop_screen()
		_pick.call(b)
		return
	var err := ""
	if bool(b.preset):
		var id: String = Game.garage.PresetId(b.name)
		err = Game.use_preset(id)
	else:
		err = Game.set_garage_selection(b.selection)
	if err != "":
		Game.toast("Not changed: " + err, 4.0, Ui.BAD)
		return
	Game.pop_screen()


func switch_tab(step: int) -> void:
	if _here == "kart":
		return
	var ids := TABS.map(func(t: Array) -> String: return t[0])
	_show(ids[posmod(ids.find(_tab) + step, ids.size())])


func _show(id: String) -> void:
	_tab = id
	on_return()
	focus_first.call_deferred()


func on_return() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	build()
