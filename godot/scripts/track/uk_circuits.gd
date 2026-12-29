class_name UkCircuits
## The British circuits, made by tools/track/build_uk_circuits.py and build_brooklands.py. The list is a data file, so a new
## circuit needs no code. A circuit's id is "uk_" and its name in the list.

const LIST := "res://track/geometry/uk_circuits.json"
## Our own circuits by the start of their id: rallycross events and the night drift map. Not in the menus' list of British circuits.
const OWN := {"rx_": "res://track/geometry/rx_circuits.json", "dr_": "res://track/geometry/dr_circuits.json"}

static var _rows: Array = []
static var _own_rows := {}


## [{id, title, layout, length_m, height_range_m, corners}]
static func rows() -> Array:
	if _rows.is_empty():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(DataPath.at(LIST)))
		if d is Dictionary:
			_rows = (d as Dictionary).get("circuits", [])
		else:
			push_error("cannot read " + LIST)
	return _rows


static func ids() -> Array[String]:
	var out: Array[String] = []
	for r: Dictionary in rows():
		out.append("uk_" + String(r.id))
	return out


static func has(id: String) -> bool:
	return id in ids() or not own(id).is_empty()


static func _own_list(start: String) -> Array:
	if not _own_rows.has(start):
		_own_rows[start] = JSON.parse_string(FileAccess.get_file_as_string(DataPath.at(OWN[start]))).circuits
	return _own_rows[start]


## The row of one of our own circuits; {} if it is none.
static func own(id: String) -> Dictionary:
	for start: String in OWN:
		if id.begins_with(start):
			for r: Dictionary in _own_list(start):
				if start + String(r.id) == id:
					return r
	return {}


## Circuits made for drift mode: [[id, title]].
static func drift_places() -> Array:
	return _own_list("dr_").map(func(r: Dictionary) -> Array: return ["dr_" + String(r.id), String(r.title)])


static func csv(id: String) -> String:
	return "res://track/geometry/%s.csv" % id


## The entry the drive scene loads (see DriveScene.CIRCUITS).
static func circuit(id: String) -> Dictionary:
	return {"csv": csv(id), "json": "res://track/geometry/%s.json" % id, "terrain": "res://track/terrain/%s_ground.json" % id,
		"grid_before": 12.0, "pad": false, "sketch": true, "scene": "res://track/geometry/%s_scene.json" % id}


## Title and text for the map list and the loading screen; {} if unknown.
static func card(id: String) -> Dictionary:
	var rx := own(id)
	if rx.has("about"):
		return {"id": id, "title": String(rx.title), "tt": false, "desc": String(rx.about)}
	if not rx.is_empty():
		return {"id": id, "title": String(rx.title), "tt": false,
			"desc": "Rallycross, %d m, %d %% of it dirt. Our own circuit." % [int(rx.length_m), roundi(100.0 * float(rx.dirt_share))]}
	for r: Dictionary in rows():
		if "uk_" + String(r.id) == id:
			return {"id": id, "title": String(r.title), "tt": false,
				"desc": String(r.get("about", "")) if r.has("about") else "%s, %.2f km, %d m between the lowest and highest point. Woods, buildings and gravel traps are where the map has them." % [
					r.layout, float(r.length_m) / 1000.0, roundi(float(r.height_range_m))]}
	return {}
