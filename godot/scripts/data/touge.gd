class_name Touge
extends RefCounted
## Touge battles on a mountain pass (ADR-130): the rivals, how a battle is counted, and which ones are won. The roads are in UkStages
## with kind "touge", made by tools/track/build_touge.py. Rivals and rules are data: config/race/touge.json.

const RULES := "res://config/race/touge.json"
const RESULTS := "user://touge_results.json"
const FIRST := [["chase", "Start behind"], ["lead", "Start in front"]]
const CARS := [["same", "The same as mine"], ["own", "Their own MX-5"]]

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string(DataPath.at(RULES)))
	return _data


static func rival(id: String) -> Dictionary:
	for r: Dictionary in data().rivals:
		if r.id == id:
			return r
	return data().rivals[0]


## Seconds the player won (+) or lost (-) in a run. Times with penalties, -1 = never got there.
static func run_gap(mine: float, theirs: float) -> float:
	var cap := float(data().cap_s)
	if mine < 0.0 and theirs < 0.0:
		return 0.0
	if mine < 0.0:
		return -cap
	return cap if theirs < 0.0 else clampf(theirs - mine, -cap, cap)


## 1 = the player won, -1 = lost, 0 = dead heat.
static func verdict(gaps: Array) -> int:
	var sum := 0.0
	for g: float in gaps:
		sum += g
	return 0 if absf(sum) < float(data().dead_heat_s) else (1 if sum > 0.0 else -1)


## Keeps a finished battle: best total and wins for each road and rival.
static func save(road: String, rival_id: String, gaps: Array, path := RESULTS) -> void:
	var d := SaveStore.read(path)
	var all: Dictionary = d.get("battles", {})
	var key := road + "|" + rival_id
	var row: Dictionary = all.get(key, {"driven": 0, "won": 0})
	var sum: float = gaps.reduce(func(a: float, b: float) -> float: return a + b, 0.0)
	row.driven = int(row.driven) + 1
	row.won = int(row.won) + (1 if verdict(gaps) > 0 else 0)
	row.best = maxf(float(row.get("best", -INF)), snappedf(sum, 0.01))
	all[key] = row
	d["battles"] = all
	SaveStore.write(path, d)


static func record(road: String, rival_id: String, path := RESULTS) -> Dictionary:
	return (SaveStore.read(path).get("battles", {}) as Dictionary).get(road + "|" + rival_id, {})


## "won by 1.32 s" as a signed figure: "+1.32 s".
static func signed(s: float) -> String:
	return "%s%.2f s" % ["+" if s >= 0.0 else "-", absf(s)]
