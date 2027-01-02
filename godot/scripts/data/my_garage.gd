class_name MyGarage
extends RefCounted
## The cars in the player's garage: which car, its parts and colours, and where it stands (ADR-095).
## Each car has its own parts and colours, so two of the same model can differ. Saved after every change.

const PATH := "user://my_garage.json"
const TEST_PATH := "user://my_garage_selftest.json"
const MOST := 12                         ## cars at once: as many as a full race grid, which the graphics card manages
const FIRST := ["cup_spec", "road_stock", "seven_stock"]     ## ready-made cars in a new garage, beside the car in use
const NO_COLOURS := {"paint": "", "rims": "", "livery": "", "design": []}

## {id, name, sel (as Game.garage_selection), colours {paint, rims, livery, design}, x, z [m], yaw [rad]}
var cars: Array[Dictionary] = []
var path := PATH
var _next := 1


static func open(from := "") -> MyGarage:
	var g := MyGarage.new()
	g.path = from if from != "" else (TEST_PATH if Game.selftest else PATH)
	var known := SaveStore.exists(g.path)
	var data := SaveStore.read(g.path)
	if data.get("cars") is Array:
		for c: Variant in data.cars:
			if c is Dictionary and c.get("sel") is Dictionary and g.cars.size() < MOST:
				g._take(c)
	elif not known:
		g._fill_new()
	return g


## A car from the file. One whose parts the game no longer accepts is left out, with a message.
func _take(c: Dictionary) -> void:
	var title := String(c.get("name", "Car"))
	if not bool(Game.garage.Evaluate(c.sel).get("ok", false)):
		SaveStore.notices.append("%s could not be put in the garage: its parts no longer fit this version of the game." % title)
		return
	var e := add(title, c.sel, c.colours if c.get("colours") is Dictionary else {})
	e.x = float(c.get("x", 0.0))
	e.z = float(c.get("z", 0.0))
	e.yaw = float(c.get("yaw", 0.0))


func _fill_new() -> void:
	add(Game.setup_name(), Game.garage_selection, Game.colours[Game.car_key_of(Game.garage_selection)])
	for b: Dictionary in Game.garage.Builds():
		if bool(b.preset) and bool(b.ok) and String(Game.garage.PresetId(b.name)) in FIRST and not is_in_use_sel(b.selection):
			add(b.name, b.selection)
	for i in cars.size():
		cars[i].x = (float(i) - (cars.size() - 1) * 0.5) * 4.2
		cars[i].yaw = PI + deg_to_rad(20.0)


## Colours left out: the ones the player gave that kind of car under Parts and paint.
func add(title: String, sel: Dictionary, colours := {}) -> Dictionary:
	var c: Dictionary = NO_COLOURS.duplicate(true)
	c.merge(colours if not colours.is_empty() else Game.colours.get(Game.car_key_of(sel), {}), true)
	c.design = CarDesign.clean(c.design)
	var e := {"id": _next, "name": title, "sel": sel.duplicate(true), "colours": c, "x": 0.0, "z": 0.0, "yaw": PI}
	_next += 1
	cars.append(e)
	return e


## Another model or configuration in the same place. The same model keeps its colours.
func change(e: Dictionary, title: String, sel: Dictionary) -> void:
	if Game.car_key_of(sel) != Game.car_key_of(e.sel):
		var c: Dictionary = NO_COLOURS.duplicate(true)
		c.merge(Game.colours.get(Game.car_key_of(sel), {}), true)
		c.design = CarDesign.clean(c.design)
		e.colours = c.duplicate(true)
	e.name = title
	e.sel = sel.duplicate(true)


func remove(e: Dictionary) -> void:
	cars.erase(e)


func save() -> void:
	SaveStore.write(path, {"version": 1, "cars": cars})


static func look(e: Dictionary) -> Dictionary:
	return Game.car_look(e.sel, {Game.car_key_of(e.sel): e.colours})


static func is_in_use_sel(sel: Dictionary) -> bool:
	return Game.garage.SetupId(sel) == Game.garage.SetupId(Game.garage_selection)


## The car the player drives now, with the same parts and colours.
static func is_in_use(e: Dictionary) -> bool:
	return is_in_use_sel(e.sel) and Game.colours[Game.car_key_of(e.sel)] == e.colours


## Makes this the car for the next drive. Returns "" or why not.
func use(e: Dictionary) -> String:
	if not cars.any(func(c: Dictionary) -> bool: return is_in_use_sel(c.sel)):
		var err := Game.keep_unsaved_car()
		if err != "":
			return err
	var no := Game.set_garage_selection(e.sel)
	if no == "":
		var all := Game.colours.duplicate(true)
		all[Game.car_key_of(e.sel)] = e.colours.duplicate(true)
		Game.set_colours(all)
	return no
