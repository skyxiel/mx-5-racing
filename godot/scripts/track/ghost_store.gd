class_name GhostStore
extends RefCounted
## The driven laps that can be raced as ghosts (ADR-170): one small file per lap beside the lap log, so that saving one at the
## finish line costs the same however many there are. Kept: each driver's best KEEP laps per car on every course,
## counted apart for each physics version, so that new laps never push out the ghosts of old ones.
##   user://time_trials_ghosts/<course>/<id>.json = {lap_time, setup_id, selection, s, t, ghost: [[x,y,z,qx,qy,qz,qw] @ 10 Hz]}

const KEEP := 3
const OLD := "user://tt_reference.json"     ## up to 0.2.4: the best lap of every course and car in one file

static var _looked_for_old := false


## Each log has its own folder, so laps off the record (debug menu, self-test) never mix with the player's.
static func folder(path: String, course := "") -> String:
	return path.get_basename() + "_ghosts" + ("/" + course.validate_filename() if course != "" else "")


static func id_of(lap: Dictionary) -> String:
	return "%d_%d" % [int(lap.get("unix_time", 0)), roundi(float(lap.get("lap_time_s", 0.0)) * 1000.0)]


static func file(path: String, course: String, lap: Dictionary) -> String:
	return "%s/%s.json" % [folder(path, course), id_of(lap)]


static func has(path: String, course: String, lap: Dictionary) -> bool:
	return FileAccess.file_exists(file(path, course, lap))


static func read(path: String, course: String, lap: Dictionary) -> Dictionary:
	return SaveStore.read(file(path, course, lap)) if has(path, course, lap) else {}


## Keeps a lap that was just logged if it is good enough, and drops the ones it pushes out. True = kept.
static func keep(path: String, course: String, lap: Dictionary, data: Dictionary) -> bool:
	var good := _best_ids(path, course)
	if not good.has(id_of(lap)):
		return false
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder(path, course)))
	var ok := SaveStore.write(file(path, course, lap), data, "")
	_tidy(path, course, good)
	return ok


## After a lap was deleted from the log: its ghost goes as well.
static func tidy(path: String, course: String) -> void:
	_tidy(path, course, _best_ids(path, course))


static func _best_ids(path: String, course: String) -> Dictionary:
	var by := {}
	for l: Dictionary in TimeTrial.laps(course, path):
		if l.valid:
			by.get_or_add("%s|%s|%d" % [Leaderboard.driver_of(l), TimeTrial.car_of(String(l.get("setup_id", "base"))), TimeTrial.physics_of(l)], []).append(l)
	var out := {}
	for k: String in by:
		(by[k] as Array).sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.lap_time_s) < float(b.lap_time_s))
		for l: Dictionary in (by[k] as Array).slice(0, KEEP):
			out[id_of(l)] = true
	return out


static func _tidy(path: String, course: String, good: Dictionary) -> void:
	var d := folder(path, course)
	if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(d)):
		return
	for f in DirAccess.get_files_at(d):
		if not good.has(f.get_slice(".", 0)):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(d + "/" + f))


## Once: the best laps saved by earlier versions become ghosts here. The old file is left alone.
static func bring_in_old(path: String, old := OLD) -> void:
	if old == OLD:
		if _looked_for_old or path != TimeTrial.DEFAULT_PATH or Game.selftest:
			return
		_looked_for_old = true
	var home := ProjectSettings.globalize_path(folder(path))
	if DirAccess.dir_exists_absolute(home):
		return
	DirAccess.make_dir_recursive_absolute(home)
	if not SaveStore.exists(old):
		return
	var refs := SaveStore.read(old)
	for key: String in refs:
		var r: Dictionary = refs[key]
		var cut := key.rfind("#")
		var course := key.substr(0, cut) if cut >= 0 else key
		var car := TimeTrial.car_of(String(r.get("setup_id", "base")))
		for l: Dictionary in TimeTrial.laps(course, path):
			if l.valid and TimeTrial._is_car(l, car) and absf(float(l.lap_time_s) - float(r.get("lap_time", 0.0))) < 0.002:
				if not has(path, course, l):
					keep(path, course, l, r)
				break


## The garage selection a lap was driven with; older laps do not say, so then the nearest thing: that build, or that kind of car.
static func selection_of(data: Dictionary) -> Dictionary:
	if not (data.get("selection", {}) as Dictionary).is_empty():
		return data.selection
	var id := String(data.get("setup_id", "base"))
	var like := {}
	if Game.garage_ok:
		for b: Dictionary in Game.garage.Builds():
			if b.ok and String(b.setup_id) == id:
				return b.selection
			if b.ok and like.is_empty() and Game.car_key_of(b.selection) == TimeTrial.car_of(id):
				like = b.selection
	return like
