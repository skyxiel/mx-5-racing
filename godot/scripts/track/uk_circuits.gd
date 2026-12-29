class_name UkCircuits
## The British circuits, made by tools/track/build_uk_circuits.py and build_brooklands.py. The list is a data file, so a new
## circuit needs no code. A circuit's id is "uk_" and its name in the list. Tracks from the track builder (MyTracks) are circuits too.

const LIST := "res://track/geometry/uk_circuits.json"
const RALLYCROSS := "res://track/geometry/rx_circuits.json"   ## our own, for the rallycross events only: not in the menus' list

static var _rows: Array = []
static var _rx: Array = []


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
	return MyTracks.has(id) if MyTracks.mine(id) else id in ids() or not _rallycross(id).is_empty()


static func _rallycross(id: String) -> Dictionary:
	if _rx.is_empty():
		_rx = JSON.parse_string(FileAccess.get_file_as_string(DataPath.at(RALLYCROSS))).circuits
	for r: Dictionary in _rx:
		if "rx_" + String(r.id) == id:
			return r
	return {}


static func csv(id: String) -> String:
	return MyTracks.csv(id) if MyTracks.mine(id) else "res://track/geometry/%s.csv" % id


## The entry the drive scene loads (see DriveScene.CIRCUITS).
static func circuit(id: String) -> Dictionary:
	if MyTracks.mine(id):
		return MyTracks.circuit(id)
	return {"csv": csv(id), "json": "res://track/geometry/%s.json" % id, "terrain": "res://track/terrain/%s_ground.json" % id,
		"grid_before": 12.0, "pad": false, "sketch": true, "scene": "res://track/geometry/%s_scene.json" % id}


## Title and text for the map list and the loading screen; {} if unknown.
static func card(id: String) -> Dictionary:
	if MyTracks.mine(id):
		return MyTracks.card(id)
	var rx := _rallycross(id)
	if not rx.is_empty():
		return {"id": id, "title": String(rx.title), "tt": false,
			"desc": "Rallycross, %d m, %d %% of it dirt. Our own circuit." % [int(rx.length_m), roundi(100.0 * float(rx.dirt_share))]}
	for r: Dictionary in rows():
		if "uk_" + String(r.id) == id:
			return {"id": id, "title": String(r.title), "tt": false,
				"desc": String(r.get("about", "")) if r.has("about") else "%s, %.2f km, %d m between the lowest and highest point. Woods, buildings and gravel traps are where the map has them." % [
					r.layout, float(r.length_m) / 1000.0, roundi(float(r.height_range_m))]}
	return {}
