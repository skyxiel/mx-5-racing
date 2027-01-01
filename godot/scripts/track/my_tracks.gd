class_name MyTracks
extends RefCounted
## Circuits drawn in the track builder (ADR-140). A track is one small file with its points; the road, the land and the
## scenery are made from it by TrackMaker (sim/Road/TrackPlan.cs) into a cache, in the same files as a British circuit,
## and then driven through the same code (UkCircuits asks here).
##   my_<n>    the player's own, user://tracks/my_<n>.json
##   own_<n>   put into the game: track/player/<n>.mx5track. Adding a track to the game is adding that one file.

const FORMAT := "mx5-track"
const SHIPPED := "res://track/player"
const ENDING := ".mx5track"
const RUN_OFF := {"narrow": 6.0, "normal": 11.0, "wide": 17.0}
const MAX_FILE := 200000              ## [bytes] a real one has about 4000
const NAME_LENGTH := 32
const TrackMakerScript := preload("res://godot/scripts/track/TrackMaker.cs")

## To start from: [title, points as x, y, height, width, dirt]. Metres; x east, y north; the lap starts at the first point.
const STARTERS := {
	"club": ["Club circuit", [[0, 0, 0, 11, 0], [0, 130, 0, 11, 0], [0, 270, 2, 11, 0], [40, 345, 3, 11, 0], [120, 350, 3, 11, 0], [165, 285, 2, 11, 0], [215, 225, 2, 11, 0], [300, 235, 4, 11, 0],
		[370, 180, 5, 11, 0], [350, 90, 4, 11, 0], [255, 60, 2, 11, 0], [215, -20, 0, 11, 0], [235, -120, -1, 11, 0], [170, -185, -1, 11, 0], [70, -180, 0, 11, 0], [10, -115, 0, 11, 0]]],
	"fast": ["Fast circuit", [[0, 0, 0, 13, 0], [0, 260, 0, 13, 0], [0, 520, 0, 13, 0], [90, 680, 2, 13, 0], [270, 700, 4, 13, 0], [410, 580, 5, 13, 0], [560, 510, 5, 13, 0], [720, 420, 3, 13, 0],
		[740, 220, 1, 13, 0], [610, 90, 0, 13, 0], [560, -90, 0, 13, 0], [520, -290, 0, 13, 0], [340, -370, 0, 13, 0], [140, -330, 0, 13, 0], [20, -200, 0, 13, 0]]],
	"hills": ["Hill circuit", [[0, 0, 0, 10, 0], [0, 120, 4, 10, 0], [-10, 240, 12, 10, 0], [50, 340, 19, 10, 0], [150, 350, 24, 10, 0], [220, 280, 26, 10, 0], [310, 300, 22, 10, 0], [400, 260, 14, 10, 0],
		[410, 160, 6, 10, 0], [320, 110, 3, 10, 0], [230, 130, 6, 10, 0], [150, 80, 7, 10, 0], [170, -20, 3, 10, 0], [260, -80, -2, 10, 0], [220, -180, -5, 10, 0], [110, -190, -4, 10, 0], [20, -120, -2, 10, 0]]],
	"bridge": ["Bridge circuit", [[0, 0, 0, 12, 0], [0, 130, 0, 12, 0], [20, 250, 0, 12, 0], [110, 310, 0, 12, 0], [210, 260, 1, 12, 0], [290, 170, 6, 12, 0], [308.7, 149.7, 6.5, 12, 0], [380, 80, 2, 12, 0], [490, 20, 2, 12, 0],
		[590, 60, 3, 12, 0], [620, 170, 3, 12, 0], [550, 270, 1, 12, 0], [440, 260, 0, 12, 0], [340, 180, 0, 12, 0], [250, 80, 0, 12, 0], [190, -30, 0, 12, 0], [140, -130, -1, 12, 0], [60, -150, -1, 12, 0], [10, -90, 0, 12, 0]]],
	"dirt": ["Rallycross circuit", [[0, 0, 0, 12, 0], [0, 80, 0, 12, 0], [-20, 135, 1, 12, 0], [-75, 145, 2, 12, 1], [-120, 105, 2, 12, 1], [-110, 45, 1, 12, 1], [-150, 0, 0, 12, 0], [-210, 0, 0, 12, 0],
		[-245, -50, 1, 12, 1], [-215, -110, 2, 12, 1], [-150, -125, 2, 12, 0], [-80, -115, 1, 12, 0], [-20, -80, 0, 12, 0]]],
}

static var dir := "user://tracks"     ## the self-test has its own
static var cache := "user://track_cache"
static var _all := {}                 ## id -> track
static var _read := ""                ## the folder _all was read from
static var _maker: RefCounted


static func maker() -> RefCounted:
	if _maker == null:
		_maker = TrackMakerScript.new()
	return _maker


# ------------------------------------------------------------------ the tracks --

## Is this one of ours, whether it still exists or not.
static func mine(id: String) -> bool:
	return id.begins_with("my_") or id.begins_with("own_")


static func shipped(id: String) -> bool:
	return id.begins_with("own_")


## {id: track}, newest first, then those that came with the game.
static func all() -> Dictionary:
	if _read != dir:
		_read = dir
		_all = {}
		var rows: Array = []
		for f in DirAccess.get_files_at(dir) if DirAccess.dir_exists_absolute(dir) else PackedStringArray():
			if f.begins_with("my_") and f.ends_with(".json"):
				var t := clean(SaveStore.read(dir.path_join(f)))
				if not t.is_empty():
					t.id = f.trim_suffix(".json")
					rows.append(t)
		rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.changed > b.changed)
		var ours := DataPath.at(SHIPPED)
		for f in DirAccess.get_files_at(ours) if DirAccess.dir_exists_absolute(ours) else PackedStringArray():
			var t := read_file(ours.path_join(f)) if f.ends_with(ENDING) else {}
			if not t.is_empty():
				t.id = "own_" + f.trim_suffix(ENDING)
				rows.append(t)
		for t: Dictionary in rows:
			_all[t.id] = t
	return _all


static func find(id: String) -> Dictionary:
	return all().get(id, {}) if mine(id) else {}


## Can be driven: it exists and nothing is wrong with it.
static func has(id: String) -> bool:
	var t := find(id)
	return not t.is_empty() and problem(t) == ""


static func ids() -> Array:
	return all().keys().filter(has)


## A track from a file, with everything unexpected put right or left out; {} if it is none.
static func clean(d: Dictionary) -> Dictionary:
	if String(str(d.get("format", ""))) != FORMAT or not d.get("points") is Array:
		return {}
	var points: Array = []
	for p: Variant in d.points:
		if not p is Array or (p as Array).size() < 2 or points.size() >= 80:
			continue
		var q: Array = []
		for k in 5:
			var v: Variant = p[k] if k < (p as Array).size() else ([0.0, 0.0, 0.0, 10.0, 0.0] as Array)[k]
			q.append(clampf(float(v), -10000.0, 10000.0) if (v is float or v is int) and is_finite(float(v)) else 0.0)
		q[2] = clampf(q[2], -200.0, 200.0)
		q[3] = clampf(q[3], 7.0, 18.0)
		points.append(q)
	if points.size() < 4:
		return {}
	var changed: Variant = d.get("changed", 0)
	return {"format": FORMAT, "version": 1, "name": tidy_name(str(d.get("name", ""))), "run_off": str(d.get("run_off", "")) if RUN_OFF.has(str(d.get("run_off", ""))) else "normal",
		"points": points, "bridge": str(d.get("bridge", "")) if TrackBridge.LOOKS.has(str(d.get("bridge", ""))) else "concrete", "changed": float(changed) if changed is float or changed is int else 0.0}


static func tidy_name(n: String) -> String:
	var out := ""
	for ch in n.strip_edges():
		if ch.unicode_at(0) >= 32:
			out += ch
	return out.left(NAME_LENGTH) if out != "" else "My track"


static func starter(kind: String) -> Dictionary:
	var s: Array = STARTERS[kind]
	return clean({"format": FORMAT, "name": free_name(s[0]), "points": (s[1] as Array).duplicate(true)})


static func free_name(n: String) -> String:
	var used := all().values().map(func(t: Dictionary) -> String: return t.name)
	var out := n
	var k := 2
	while out in used:
		out = "%s %d" % [n.left(NAME_LENGTH - 4), k]
		k += 1
	return out


## Writes the track and gives it an id if it has none. False: it could not be written (SaveStore tells the player).
static func save(t: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(dir)
	if String(t.get("id", "")) == "" or shipped(t.id):
		var n := int(Time.get_unix_time_from_system())
		while FileAccess.file_exists(dir.path_join("my_%d.json" % n)):
			n += 1
		t.id = "my_%d" % n
	t.changed = Time.get_unix_time_from_system()
	var data := clean(t)
	if data.is_empty() or not SaveStore.write(dir.path_join(t.id + ".json"), data):
		return false
	_read = ""
	return true


static func remove(id: String) -> void:
	if not id.begins_with("my_"):
		return
	SaveStore.remove(dir.path_join(id + ".json"))
	_clear(id)
	_read = ""


# ----------------------------------------------------------------- as one file --

## Where the player finds and puts track files.
static func share_folder() -> String:
	return OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)


## Writes the track as one file to pass on, or to be put into the game. Returns its path, "" if that failed.
static func export_to(t: Dictionary, folder: String) -> String:
	var base := ""
	for ch in String(t.name).to_lower():
		base += ch if ch in "abcdefghijklmnopqrstuvwxyz0123456789" else ("_" if not base.ends_with("_") else "")
	base = base.trim_suffix("_").trim_prefix("_")
	base = "track" if base == "" else base
	var path := folder.path_join(base + ENDING)
	var k := 2
	while FileAccess.file_exists(path):          # never over another file
		path = folder.path_join("%s_%d%s" % [base, k, ENDING])
		k += 1
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return ""
	f.store_string(JSON.stringify(clean(t), " "))
	f.close()
	return path


static func read_file(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() > MAX_FILE:
		return {}
	var j := JSON.new()
	return clean(j.data) if j.parse(f.get_as_text()) == OK and j.data is Dictionary else {}


## Takes in every track file in a folder that is not here yet. Returns the names.
static func import_from(folder: String) -> PackedStringArray:
	var out := PackedStringArray()
	for f in DirAccess.get_files_at(folder) if DirAccess.dir_exists_absolute(folder) else PackedStringArray():
		if not f.ends_with(ENDING):
			continue
		var t := read_file(folder.path_join(f))
		if t.is_empty() or all().values().any(func(o: Dictionary) -> bool: return o.name == t.name and shape_key(o) == shape_key(t)):
			continue
		t.name = free_name(t.name)
		if save(t):
			out.append(t.name)
	return out


# --------------------------------------------------------------------- driving --

## Changes when the road changes: an old lap time does not count on a new layout.
static func shape_key(t: Dictionary) -> String:
	return JSON.stringify([maker().Version(), t.run_off, t.points]).sha256_text().left(10)


static func shape(t: Dictionary) -> Dictionary:
	return maker().Shape(t.points, RUN_OFF[t.run_off])


## The track with a bridge at a crossing (one of shape().crossings): its points, `over` being the lap sample that goes on top.
static func with_bridge(t: Dictionary, over: int, under: int) -> Array:
	return maker().MakeBridge(t.points, RUN_OFF[t.run_off], over, under)


static var _checked := {}             ## shape key -> [first problem or "", facts]


static func _facts(t: Dictionary) -> Array:
	var key := shape_key(t)
	if not _checked.has(key):
		var s := shape(t)
		_checked[key] = ["" if (s.problems as Array).is_empty() else String(s.problems[0].text), {"length": s.length, "range": s.range, "corners": s.corners}]
	return _checked[key]


## The first thing that stops the track from being driven, or "".
static func problem(t: Dictionary) -> String:
	return _facts(t)[0]


static func facts(t: Dictionary) -> Dictionary:
	return _facts(t)[1]


static func _folder(t: Dictionary) -> String:
	return cache.path_join(t.id).path_join((shape_key(t) + t.name + t.bridge).sha256_text().left(12))


## The road file, made when it is not there.
static func csv(id: String) -> String:
	var t := find(id)
	if t.is_empty() or problem(t) != "":
		return ""
	var path := _folder(t).path_join(id + ".csv")
	if not FileAccess.file_exists(path):
		_clear(id)
		maker().WriteRoad(t.points, RUN_OFF[t.run_off], _folder(t), id, t.name, t.bridge)
	return path


## The land and scenery, made when they are not there: about a second, so Game does it on a thread while the loading screen shows.
static func make_ground(id: String) -> String:
	var road := csv(id)
	if road == "":
		return "This track cannot be driven yet."
	if FileAccess.file_exists(road.get_basename() + "_ground.json"):
		return ""
	var t := find(id)
	return maker().WriteGround(t.points, RUN_OFF[t.run_off], road.get_base_dir(), id)


## The entry the drive scene loads (see DriveScene.CIRCUITS).
static func circuit(id: String) -> Dictionary:
	make_ground(id)
	var base := csv(id).get_basename()
	return {"csv": base + ".csv", "json": base + ".json", "terrain": base + "_ground.json", "grid_before": 12.0, "pad": false, "sketch": true, "scene": base + "_scene.json"}


static func card(id: String) -> Dictionary:
	var t := find(id)
	if t.is_empty():
		return {}
	var f := facts(t)
	return {"id": id, "title": t.name, "tt": false, "desc": "%s, %.2f km, %d corners, %d m between the lowest and highest point." % [
		"Built in the track builder" if shipped(id) else "Your own track", f.length / 1000.0, f.corners, roundi(f.range)]}


## Key of the saved times.
static func course_id(id: String) -> String:
	return "%s_%s" % [id, shape_key(find(id))] if not find(id).is_empty() else id


## Title of a saved time's course, also when the track has changed or is gone; "" if it is not one of ours.
static func course_title(course: String) -> String:
	if not mine(course):
		return ""
	for id: String in all():
		if course.begins_with(id + "_"):
			return String(_all[id].name) + ("" if course == course_id(id) else " (older layout)")
	return "A track that was deleted"


## Empties the cache of one track. Only files that were made here.
static func _clear(id: String) -> void:
	var top := cache.path_join(id)
	for sub in DirAccess.get_directories_at(top) if DirAccess.dir_exists_absolute(top) else PackedStringArray():
		for f in DirAccess.get_files_at(top.path_join(sub)):
			if f.begins_with(id):
				DirAccess.remove_absolute(top.path_join(sub).path_join(f))
		DirAccess.remove_absolute(top.path_join(sub))
	if DirAccess.dir_exists_absolute(top):
		DirAccess.remove_absolute(top)
