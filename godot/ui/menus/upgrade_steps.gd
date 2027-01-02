class_name UpgradeSteps
extends RefCounted
## Upgrades in big steps (ADR-096): for each area of a car, sets of parts from standard to the strongest, from
## config/garage/upgrades.json. TuneScreen uses them for its "Whole car" line.

const DATA := "res://config/garage/upgrades.json"

static var _data := {}


## The lines for a car: [{id, title, slots, steps: [{title, parts}]}]; [] = none for this kind of car.
static func areas(sel: Dictionary) -> Array:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string(DataPath.at(DATA)))
	return (_data.bases as Dictionary).get(Game.garage.PartsOf(String(sel.get("base", ""))), [])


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
