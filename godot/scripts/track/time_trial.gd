class_name TimeTrial
extends RefCounted
## Timed laps on a closed course (Vale: the owner's custom circuit; the British circuits), on top of LapTimer.
##
## Flow: drive into the yellow start box (ValeWorld signal TimeTrialStartEntered -> arm()),
## cross the start/finish line -> lap 1 starts; every lap completed while armed is
## saved. Disarmed by a reset/teleport, or after OFF_COURSE_DISARM_S away from the course.
##
## British circuits: `always` is set, so it is armed from the start and stays so. Every lap counts.
##
## Lap log (every completed lap, not just the best), file `user://time_trials.json`:
##   {"version": 1, "courses": {"<course id>": {"laps": [
##       {"lap_time_s", "sector_times_s": [..], "date" (ISO local), "unix_time",
##        "setup_id" ("base" until the garage exists), "valid", "invalid_reason", "driver" ("" = no name given),
##        "physics" (version of the driving physics; missing = 1, up to 0.3.3)}]}}}
## A lap from older physics is kept and listed, but is no best time and is not ranked against newer laps.
## A lap is invalid if the car centre went more than LapTimer.OFF_TRACK_MARGIN beyond
## an edge ("off_track"), a sector was skipped ("missed_sector"), or the car was reset
## during the lap ("reset" - the lap is then aborted and logged as invalid, lap time
## = time until the reset, no sector list beyond what was reached).
## Best times are per car (ADR-060): which car drove a lap is the start of its setup_id. The log keeps every car's laps together.
## Read API, car = "cup" | "road" | "seven", "" = any: best_lap(course), best_sectors(course),
## laps(course), courses(). Static helpers read the file; no node needed.

const FILE_VERSION := 1
const DEFAULT_PATH := "user://time_trials.json"
const OFF_COURSE_DISARM_S := 5.0
const PHYSICS_FILE := "res://config/sim/physics_version.json"

static var _physics := 0

var course_id: String
var timer: LapTimer
var path: String
var setup_id := "base"
var setup_name := ""            ## readable setup name saved with each lap (menus session, 2026-12-19)
var armed := false
var always := false            ## every lap is timed; nothing disarms it
var recorded_laps := 0
## Splits of the lap in progress: lap time when each sector (1..n-1) was entered.
var _splits: PackedFloat64Array = []
var _last_lap_number := 0
var _last_sector := 0
var _lap_armed := false        ## the lap in progress started while armed
var _away := 0.0
var _last_sector_times: PackedFloat64Array = []
var last_sector_deltas: PackedFloat64Array = []   ## last lap's sectors minus best sectors (before this lap)
var last_lap: Dictionary = {}  ## the record just saved (end-of-lap panel)
var best_lap_time := -1.0      ## best valid lap in the log for this course (cached; refreshed when a lap is saved)


func _init(t: LapTimer, id: String, file_path: String = DEFAULT_PATH) -> void:
	timer = t
	course_id = id
	path = file_path
	_refresh_best()


func _refresh_best() -> void:
	var b := TimeTrial.best_lap(course_id, path, car_of(setup_id))
	best_lap_time = float(b.lap_time_s) if not b.is_empty() else -1.0


## The car and setup driven from now on. A lap in progress belongs to the old one: it ends as a reset.
func set_setup(id: String, name: String) -> void:
	if id != setup_id:
		on_reset()
	setup_id = id
	setup_name = name
	_refresh_best()


## Which car a setup id belongs to; ids start with the garage's name for the car, "base" is the race car.
static func car_of(id: String) -> String:
	return Game.car_key_of({"base": id if id.rfind("-") < 0 else id.left(id.rfind("-"))})   # "<base>-<hash>", or just "base"


static func _is_car(lap: Dictionary, car: String) -> bool:
	return car == "" or car_of(String(lap.get("setup_id", "base"))) == car


func arm() -> void:
	armed = true
	_away = 0.0


## Call after a reset/teleport. A timed lap in progress is logged as invalid ("reset").
func on_reset() -> void:
	if armed and _lap_armed and timer.lap_number > 0 and timer.lap_time > 0.0:
		_record(timer.lap_time, _sectors_so_far(timer.lap_time, false), false, "reset")
	armed = always
	_lap_armed = false
	_splits.clear()
	_last_lap_number = 0
	_last_sector = 0


## Call after every LapTimer.step().
func observe(dt: float) -> void:
	if not timer.near_track:
		_away += dt
		if _away > OFF_COURSE_DISARM_S and not always:
			armed = false
	else:
		_away = 0.0
	if timer.lap_number != _last_lap_number:
		if timer.lap_number > _last_lap_number and _last_lap_number > 0 and _lap_armed:
			var lt := timer.last_lap_time
			var secs := _sectors_so_far(lt, true)
			var reason := ""
			if timer.invalid_reason != "":
				reason = timer.invalid_reason
			elif not timer.last_lap_valid:
				reason = "missed_sector" if _splits.size() < timer.track.sector_starts.size() - 1 else "off_track"
			_record(lt, secs, timer.last_lap_valid, reason)
		_last_lap_number = timer.lap_number
		_lap_armed = armed
		_splits.clear()
		_last_sector = 0
	if timer.sector_index != _last_sector:
		if timer.sector_index == _last_sector + 1:
			_splits.append(timer.lap_time)
		_last_sector = timer.sector_index


func _sectors_so_far(lap_time: float, complete: bool) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	var prev := 0.0
	for s in _splits:
		out.append(s - prev)
		prev = s
	if complete:
		out.append(lap_time - prev)
	return out


func _record(lap_time: float, sectors: PackedFloat64Array, valid: bool, reason: String) -> void:
	var data := TimeTrial.load_file(path)
	var best_before := TimeTrial.best_sectors_in(data, course_id, car_of(setup_id))
	var courses: Dictionary = data["courses"]
	if not courses.has(course_id):
		courses[course_id] = {"laps": []}
	(courses[course_id]["laps"] as Array).append({
		"lap_time_s": snappedf(lap_time, 0.001),
		"sector_times_s": Array(sectors).map(func(x: float) -> float: return snappedf(x, 0.001)),
		"date": Time.get_datetime_string_from_system(false, true),
		"unix_time": int(Time.get_unix_time_from_system()),
		"setup_id": setup_id,
		"setup_name": setup_name,
		"physics": TimeTrial.physics_version(),
		"driver": Leaderboard.name_now(),
		"valid": valid,
		"invalid_reason": reason,
	})
	if not SaveStore.write(path, data, " "):
		return
	recorded_laps += 1
	last_lap = (courses[course_id]["laps"] as Array).back()
	_refresh_best()
	_last_sector_times = sectors
	last_sector_deltas.clear()
	if valid and best_before.size() == sectors.size():
		for k in sectors.size():
			last_sector_deltas.append(sectors[k] - float(best_before[k]))


# ------------------------------------------------------------------ read API --

## The version of the driving physics now (config/sim/physics_version.json, also read by the measuring bench).
static func physics_version() -> int:
	if _physics == 0:
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(DataPath.at(PHYSICS_FILE)))
		_physics = int(d.physics_version) if d is Dictionary else 1
	return _physics


static func physics_of(lap: Dictionary) -> int:
	return int(lap.get("physics", 1))


## Driven with the physics of today, so it counts for best times and places.
static func is_current(lap: Dictionary) -> bool:
	return physics_of(lap) == physics_version()

static func load_file(file_path: String = DEFAULT_PATH) -> Dictionary:
	var empty := {"version": FILE_VERSION, "courses": {}}
	var d := SaveStore.read(file_path)
	if d.is_empty():
		return empty
	if int(d.get("version", 0)) != FILE_VERSION or not d.has("courses"):
		push_warning("TimeTrial: %s has an unknown format; starting a new log (old file kept as .old)" % file_path)
		DirAccess.copy_absolute(ProjectSettings.globalize_path(file_path), ProjectSettings.globalize_path(file_path + ".old"))
		return empty
	return d


static func courses(file_path: String = DEFAULT_PATH) -> PackedStringArray:
	return PackedStringArray((load_file(file_path)["courses"] as Dictionary).keys())


static func laps(course: String, file_path: String = DEFAULT_PATH) -> Array:
	var c: Dictionary = load_file(file_path)["courses"]
	return c[course]["laps"] if c.has(course) else []


## Best valid lap (the whole record) or {} if none.
static func best_lap(course: String, file_path: String = DEFAULT_PATH, car := "") -> Dictionary:
	var best := {}
	for l: Dictionary in laps(course, file_path):
		if l.valid and is_current(l) and _is_car(l, car) and (best.is_empty() or float(l.lap_time_s) < float(best.lap_time_s)):
			best = l
	return best


## Best time of each sector over all valid laps (the "ideal lap" parts).
static func best_sectors(course: String, file_path: String = DEFAULT_PATH, car := "") -> PackedFloat64Array:
	return best_sectors_in(load_file(file_path), course, car)


## Sum of the best sectors (the "ideal lap"), or -1 without a complete set.
static func theoretical_best(course: String, file_path: String = DEFAULT_PATH, car := "") -> float:
	var b := best_sectors(course, file_path, car)
	if b.is_empty():
		return -1.0
	var t := 0.0
	for x in b:
		if is_inf(x):
			return -1.0
		t += x
	return t


## The best valid lap time of every course, from one read of the file: {course id: seconds}.
static func best_times(file_path: String = DEFAULT_PATH, car := "") -> Dictionary:
	var out := {}
	var c: Dictionary = load_file(file_path)["courses"]
	for id: String in c:
		for l: Dictionary in c[id]["laps"]:
			if l.valid and is_current(l) and _is_car(l, car) and float(l.lap_time_s) < float(out.get(id, INF)):
				out[id] = float(l.lap_time_s)
	return out


## Removes lap `index` (position in laps(course)) from the log. Returns false if there is no such lap.
static func delete_lap(course: String, index: int, file_path: String = DEFAULT_PATH) -> bool:
	var data := load_file(file_path)
	var c: Dictionary = data["courses"]
	if not c.has(course) or index < 0 or index >= (c[course]["laps"] as Array).size():
		return false
	(c[course]["laps"] as Array).remove_at(index)
	if not SaveStore.write(file_path, data, " "):
		return false
	GhostStore.tidy(file_path, course)
	return true


static func best_sectors_in(data: Dictionary, course: String, car := "") -> PackedFloat64Array:
	var out := PackedFloat64Array()
	var c: Dictionary = data["courses"]
	if not c.has(course):
		return out
	for l: Dictionary in c[course]["laps"]:
		if not l.valid or not is_current(l) or not _is_car(l, car):
			continue
		var s: Array = l.sector_times_s
		if out.is_empty():
			out.resize(s.size())
			out.fill(INF)
		if s.size() != out.size():
			continue
		for k in s.size():
			out[k] = minf(out[k], float(s[k]))
	return out
