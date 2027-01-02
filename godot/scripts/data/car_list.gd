class_name CarList
extends RefCounted
## The cars of the game for the menus (ADR-300): car > model > configuration. Cars and models come from
## config/garage/cars.json; the configurations of a model are the ready-made and the saved builds on its base.

const DATA := "res://config/garage/cars.json"

static var _cars: Array = []


## [{id, title, models: [{base, title, generation, kind}]}]. A base the file does not name is a car of its own.
static func all() -> Array:
	if _cars.is_empty():
		_cars = (JSON.parse_string(FileAccess.get_file_as_string(DataPath.at(DATA))) as Dictionary).cars
		for b: Dictionary in Game.garage.Builds():
			if of_base(b.selection.base).is_empty():
				_cars.append({"id": b.selection.base, "title": Game.car_title(b.selection), "models": [{"base": b.selection.base, "title": Game.car_title(b.selection)}]})
	return _cars


static func car(id: String) -> Dictionary:
	for c: Dictionary in all():
		if c.id == id:
			return c
	return {}


## {car, model} for a base, {} if the list does not have it.
static func of_base(base: String) -> Dictionary:
	for c: Dictionary in _cars if not _cars.is_empty() else all():
		for m: Dictionary in c.models:
			if m.base == base:
				return {"car": c, "model": m}
	return {}


## For a model that still drives on another one's figures ("physics_from"): a line that says so, else "".
static func borrowed(model: Dictionary) -> String:
	var from := of_base(String(model.get("physics_from", "")))
	if from.is_empty():
		return ""
	var g := String(from.model.get("generation", ""))
	return "Drives like the %s for now." % (String(from.model.title).to_lower() if g != "" and g == String(model.get("generation", "")) else String(from.model.title).get_slice(",", 0) if g == "" else g.get_slice(" ", 0))


## The builds of a model that can be used, the player's own first.
static func configurations(base: String) -> Array:
	var mine: Array = Game.garage.Builds().filter(func(b: Dictionary) -> bool: return bool(b.ok) and b.selection.base == base)
	return mine.filter(func(b: Dictionary) -> bool: return not bool(b.preset)) + mine.filter(func(b: Dictionary) -> bool: return bool(b.preset))


static func has_name(sel: Dictionary) -> bool:
	var id: String = Game.garage.SetupId(sel)
	return Game.garage.NameForSetupId(id) != id
