class_name Career
## The career (ADR-080): which season belongs to which division and tier (config/race/career.json), which are open,
## and the best final place of every season finished (user://career.json). A finished season keeps its result here
## when a new one is started; the season being driven is RaceSeries'.

const LIST := "res://config/race/career.json"
const PATH := "user://career.json"

static var path := PATH               ## the self-test uses its own file
static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string(DataPath.at(LIST)))
	return _data


static func divisions() -> Array:
	return data().divisions


## Places that open the next tier.
static func top() -> int:
	return int(data().top)


## Ids of a tier's seasons that can be driven: a planned one, or one whose circuits are not in the game yet, is not there.
static func seasons(tier: Dictionary) -> Array:
	return tier.get("series", []).filter(func(id: String) -> bool: return not RaceSeries.of(id).is_empty())


## Ids of the seasons of a division that can be driven, lowest tier first.
static func series_of(division: Dictionary) -> Array:
	var out := []
	for t: Dictionary in division.tiers:
		out.append_array(seasons(t))
	return out


## {division, tier: number from 0} of a season; empty if it is not part of the career.
static func where(id: String) -> Dictionary:
	for d: Dictionary in divisions():
		for k in (d.tiers as Array).size():
			if id in seasons(d.tiers[k]):
				return {"division": d, "tier": k}
	return {}


## Best final place in a season, 0 if none was finished. Counts a finished season from before there was a career.
static func best(id: String) -> int:
	var b := int((SaveStore.read(path).get(id, {}) as Dictionary).get("best", 0))
	if RaceSeries.done(id):
		var p := RaceSeries.place(id)
		b = p if b == 0 else mini(b, p)
	return b


## Keeps the final place of a finished season.
static func record(id: String, place: int) -> bool:
	var d := SaveStore.read(path)
	var old: Dictionary = d.get(id, {})
	var b := int(old.get("best", 0))
	d[id] = {"best": place if b == 0 else mini(b, place), "seasons": int(old.get("seasons", 0)) + 1}
	return SaveStore.write(path, d)


static func recorded(id: String) -> bool:
	return SaveStore.read(path).has(id)


## Seasons of the tier below; empty for the lowest tier.
static func below(id: String) -> Array:
	var w := where(id)
	return [] if w.is_empty() or int(w.tier) == 0 else seasons(w.division.tiers[int(w.tier) - 1])


## Seasons of the tier above; empty for the highest tier.
static func above(id: String) -> Array:
	var w := where(id)
	return [] if w.is_empty() or int(w.tier) + 1 >= (w.division.tiers as Array).size() else seasons(w.division.tiers[int(w.tier) + 1])


## The lowest tier is always open, the others after a top place in any season of the tier below.
## A season that was already started or finished stays open.
static func is_open(id: String) -> bool:
	var under := below(id)
	return under.is_empty() or int(RaceSeries.progress(id).round) > 0 or best(id) > 0 \
		or under.any(func(x: String) -> bool: return best(x) > 0 and best(x) <= top())


static func locked_text(id: String) -> String:
	return "Locked. Finish in the top %d of %s to open it." % [top(), _titles(below(id), " or ")]


## One line about where the player stands in a season.
static func status(id: String) -> String:
	if not is_open(id):
		return "Locked"
	var b := best(id)
	var p := RaceSeries.progress(id)
	if int(p.round) > 0 and not RaceSeries.done(id):
		return "Round %d of %d, you are %s" % [int(p.round) + 1, (RaceSeries.of(id).rounds as Array).size(), RaceResults.ordinal(RaceSeries.place(id))]
	if b == 1:
		return "Champion"
	return "Best season: %s" % RaceResults.ordinal(b) if b > 0 else "Not started"


## What the end of a season means for the player.
static func season_text(id: String) -> String:
	var p := RaceSeries.place(id)
	var text := "You won the championship." if p == 1 else "You finished the season %s." % RaceResults.ordinal(p)
	var next := above(id)
	if p > top():
		return text + (" The top %d move up, so run the season again." % top() if not next.is_empty() and not is_open(next[0]) else "")
	return text + (" %s is open." % _titles(next, " and ") if not next.is_empty() else "")


## The season to go on with: one under way, else the first open one without a top place, else one not won yet.
static func next() -> String:
	var open := []
	for d: Dictionary in divisions():
		open.append_array(series_of(d).filter(is_open))
	for id: String in open:
		if int(RaceSeries.progress(id).round) > 0 and not RaceSeries.done(id):
			return id
	for id: String in open:
		var rest := above(id)
		if best(id) != 1 and (rest.is_empty() or not is_open(rest[0])):
			return id
	for id: String in open:
		if best(id) != 1:
			return id
	return open[-1]


## Divisions whose highest tier the player has won.
static func titles() -> int:
	return divisions().filter(func(d: Dictionary) -> bool:
		return seasons((d.tiers as Array)[-1]).any(func(x: String) -> bool: return best(x) == 1)).size()


static func _titles(ids: Array, word: String) -> String:
	return word.join(PackedStringArray(ids.map(func(x: String) -> String: return String(RaceSeries.of(x).title))))
