class_name MotorEvents
## Motorsport events (ADR-090): the list in config/events/events.json, who else takes part, and the saved results.
## Start one with start(id, extra). When it ends, Game emits event_finished(result):
##   {event, type, title, valid, score, lower_is_better, place, cars, rows, extra, weather, car, setup, level, date, best, new_best}
##   rows: finishing order, [{name, player, car, score, valid, best, finish}], score = -1 without a result.
## extra is the caller's own and comes back untouched. MotorEvents reads two keys of it when they are there:
##   rivals: [[name, talent -1..1], ...], and seed.

const LIST := "res://config/events/events.json"
const PATH := "user://event_results.json"
const KEEP := 200

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string(DataPath.at(LIST)))
	return _data


static func types() -> Array:
	return data().types


static func type_of(id: String) -> Dictionary:
	for t: Dictionary in types():
		if t.id == id:
			return t
	return {}


## Events of one type, or all.
static func all(type := "") -> Array:
	return (data().events as Array).filter(func(e: Dictionary) -> bool: return type == "" or e.type == type)


static func of(id: String) -> Dictionary:
	for e: Dictionary in data().events:
		if e.id == id:
			return e
	return {}


## The event being driven, {} in every other mode.
static func current() -> Dictionary:
	return of(String(Game.event_run.get("id", "")))


## From a menu, or from the career.
static func start(id: String, extra := {}) -> void:
	var e := of(id)
	if e.is_empty():
		push_error("No such event: " + id)
		return
	Game.start_drive(String(e.venue), "event", {"id": id, "extra": extra})


static func full_title(e: Dictionary) -> String:
	return "%s: %s" % [type_of(String(e.type)).title, e.title]


## The timed course of a sprint. Raise _v1 when its start, finish or road changes.
static func course(e: Dictionary) -> Dictionary:
	return {"id": "event_%s_v1" % e.id, "title": full_title(e), "word": "run"}


## Title of a saved course that belongs to an event, "" for others.
static func course_title(course_id: String) -> String:
	for e: Dictionary in data().events:
		if course_id == "event_%s_v1" % e.id:
			return full_title(e)
	return ""


# ------------------------------------------------------------------ the others --

## [[name, talent -1..1]], quickest first: the caller's list, else the same people each time.
static func rivals(e: Dictionary, extra := {}) -> Array:
	if extra.has("rivals"):
		return extra.rivals
	var names: Array = Array(RaceSession.RaceGridScript.Names())
	var first := absi(hash(String(e.id))) % names.size()
	var n := int(data().field.entrants)
	var out := []
	for k in n:
		out.append([names[(first + k) % names.size()], lerpf(1.0, -1.0, float(k) / maxf(n - 1, 1))])
	return out


## Times for the others from the computer's own time in this car: [[name, seconds]].
static func times(e: Dictionary, reference: float, level: String, extra := {}) -> Array:
	var d := data()
	var rng := RandomNumberGenerator.new()
	rng.seed = int(extra.get("seed", hash(String(e.id))))
	var out := []
	for r: Array in rivals(e, extra):
		var share := float(d.levels.get(level, d.levels.medium)) + float(d.field.spread) * (1.0 - float(r[1])) * 0.5
		out.append([r[0], snappedf(reference * (share + rng.randf_range(-1.0, 1.0) * float(d.field.luck)), 0.001)])
	return out


## The result list, best first. others: [[name, score]]; a score below 0 is no result and comes last.
static func table(others: Array, score: float, car: String, lower := true) -> Array:
	var rows := [_row("You", true, car, score)]
	for o: Array in others:
		rows.append(_row(String(o[0]), false, car, float(o[1])))
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.valid != b.valid:
			return a.valid
		if a.score != b.score:
			return (a.score < b.score) == lower
		return a.player and not b.player)
	return rows


static func _row(who: String, player: bool, car: String, score: float) -> Dictionary:
	return {"name": who, "player": player, "car": car, "score": score, "valid": score >= 0.0, "best": score, "finish": score, "laps": 1, "penalty": 0.0}


static func place_in(rows: Array) -> int:
	for k in rows.size():
		if rows[k].player:
			return k + 1
	return rows.size()


# ---------------------------------------------------------------------- saves --

static func key(event_id: String, weather: String, car: String) -> String:
	return "%s|%s" % [Conditions.course_key(event_id, weather), car]


## The player's best in this kind of car and weather: {score, place, cars, level, date}, or {}.
static func best(event_id: String, weather: String, car: String, path := PATH) -> Dictionary:
	return (SaveStore.read(path).get("best", {}) as Dictionary).get(key(event_id, weather, car), {})


## Every best at once, by key(), from one read of the file.
static func all_best(path := PATH) -> Dictionary:
	return SaveStore.read(path).get("best", {})


## Keeps the result, and fills in best and new_best.
static func save(result: Dictionary, path := PATH) -> void:
	var d := SaveStore.read(path)
	var bests: Dictionary = d.get("best", {})
	var k := key(String(result.event), String(result.weather), String(result.car))
	var old: Dictionary = bests.get(k, {})
	var better: bool = result.valid and (old.is_empty() or (float(result.score) != float(old.score) and (float(result.score) < float(old.score)) == bool(result.lower_is_better)))
	var short := {"event": result.event, "score": result.score, "valid": result.valid, "place": result.place, "cars": result.cars, "level": result.level, "date": result.date, "setup": result.setup}
	if better:
		bests[k] = short
	result["new_best"] = better
	result["best"] = float(bests[k].score) if bests.has(k) else -1.0
	var runs: Array = d.get("runs", [])
	runs.append(short)
	d["best"] = bests
	d["runs"] = runs.slice(maxi(runs.size() - KEEP, 0))
	SaveStore.write(path, d)


## A score as text: a time, for every event so far.
static func score_text(score: float) -> String:
	return Ui.time(score) if score >= 0.0 else "no time"
