class_name UkStages
## Hill climbs and rally stages on real British roads, made by tools/track/build_uk_stages.py (ADR-084). They run from A to B.
## The list is a data file, so a new one needs no code. A stage's id is "uks_" and its name in the list.

const LIST := "res://track/geometry/uk_stages.json"
const PASSES := "res://track/geometry/touge.json"       ## mountain passes, from tools/track/build_touge.py (ADR-130): kind "touge", with their id as "key"
const PASS_MODES := ["touge", "drift"]                  ## what a pass can be driven in besides against the clock
const GROUND := {"asphalt": "tarmac", "gravel": "gravel"}

static var _rows: Array = []


## [{id, title, kind ("hill" | "rally"), area, surface, length_m, rise_m, height_range_m, corners, basis}]
static func rows() -> Array:
	if _rows.is_empty():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(DataPath.at(LIST)))
		if d is Dictionary:
			_rows = (d as Dictionary).get("stages", [])
			var p: Variant = JSON.parse_string(FileAccess.get_file_as_string(DataPath.at(PASSES)))
			_rows += (p as Dictionary).get("stages", []) if p is Dictionary else []
		else:
			push_error("cannot read " + LIST)
	return _rows


static func id_of(r: Dictionary) -> String:
	return String(r.get("key", "uks_" + String(r.id)))


static func is_pass(id: String) -> bool:
	return String(row(id).get("kind", "")) == "touge"


## The mode a stage is driven in when this one is asked for: against the clock, and on a pass also for battles and drifting.
static func mode_for(id: String, wanted: String) -> String:
	return wanted if wanted in PASS_MODES and is_pass(id) else "rally"


## kind: "hill", "rally", "touge", or "" for all British ones.
static func ids(kind := "") -> Array[String]:
	var out: Array[String] = []
	for r: Dictionary in rows():
		if String(r.kind) == kind or (kind == "" and r.kind != "touge"):
			out.append(id_of(r))
	return out


static func row(id: String) -> Dictionary:
	for r: Dictionary in rows():
		if id_of(r) == id:
			return r
	return {}


static func has(id: String) -> bool:
	return not row(id).is_empty()


static func csv(id: String) -> String:
	return "res://track/geometry/%s.csv" % id


## The entry the drive scene loads (see DriveScene.CIRCUITS).
static func circuit(id: String) -> Dictionary:
	var land := String(row(id).get("road", id))             # both ways along a pass share the land and what stands on it
	return {"csv": csv(id), "json": "res://track/geometry/%s.json" % id, "terrain": "res://track/terrain/%s_ground.json" % land,
		"grid_before": 2.4, "pad": false, "stage": true, "scene": "res://track/geometry/%s_scene.json" % land}


## Title and text for the menus and the loading screen; {} if unknown.
static func card(id: String) -> Dictionary:
	var r := row(id)
	if r.is_empty():
		return {}
	var rise := roundi(float(r.rise_m))
	var climb := "%d m higher at the finish" % rise if rise > 0 else "%d m lower at the finish" % -rise
	return {"id": id, "title": String(r.title), "tt": false, "area": String(r.area),
		"facts": "%.2f km of %s, %s" % [float(r.length_m) / 1000.0, String(GROUND.get(r.surface, r.surface)), climb],
		"desc": "%s, %s. %.2f km of %s, %s. The road and its hills are real; how wide it is and what stands beside it are partly our own." % [
			{"hill": "Hill climb", "touge": "Mountain pass"}.get(r.kind, "Rally stage"), r.area, float(r.length_m) / 1000.0, GROUND.get(r.surface, r.surface), climb]}
