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
const RACES := ["endurance", "rallycross"]     ## types driven as a race against other cars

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
	var race := race_setup(e, extra)
	Game.start_drive(String(e.venue), "event" if race.is_empty() else "race", {"id": id, "extra": extra})
	Game.race_setup = race


## Endurance and rallycross are races against other cars (RaceSession): what is chosen for one, {} for the other types.
static func race_setup(e: Dictionary, extra := {}) -> Dictionary:
	if not RACES.has(e.type):
		return {}
	var out := {"laps": int(e.get("laps", 1)), "rivals": int(e.rivals), "cars": "same", "start": "back", "level": String(Game.settings.get_value("race", "level"))}
	for k: String in ["minutes", "fuel_rate", "wear_rate"]:
		if e.has(k):
			out[k] = e[k]
	if extra.has("seed"):
		out["seed"] = int(extra.seed)
	if extra.has("rivals"):
		out["grid"] = extra.rivals
		out["rivals"] = (extra.rivals as Array).size()
	return out


## The flag of an event that is a race: RaceSession's table becomes the result.
static func finish_race(race: RaceSession, path := PATH) -> Dictionary:
	var e := current()
	var timed := e.has("minutes")
	var lap_m := float(race.grid.LapM)
	var rows := []
	for r: Dictionary in race.rows:
		var row := _row(String(r.name), bool(r.player), String(r.car), -1.0)
		var home := float(r.finish) > 0.0
		var gone := maxf(int(r.laps) * lap_m if home else float(r.distance), 1.0)
		var time := float(r.finish) if home else float(race.grid.TimeS)
		# Over a time the average speed is what compares [m/s], over laps the time. Who is still on the way gets what the pace so far gives.
		row.score = gone / time if timed else time * maxf(race.grid.Laps * lap_m / gone, 1.0)
		row.merge({"valid": home or not r.player, "best": r.best, "finish": r.finish, "laps": r.laps, "penalty": r.penalty, "laps_down": r.laps_down, "gap": r.gap}, true)
		rows.append(row)
	var me: Dictionary = rows[race.place - 1]
	var lines := ["%d laps in %s" % [int(me.laps), Ui.time(float(me.finish))]] if me.valid else []
	if float(me.best) > 0.0:
		lines.append("Best lap  %s" % Ui.time(float(me.best)))
	if race.drive.pit.stops > 0:
		lines.append("%d pit stop%s" % [race.drive.pit.stops, "" if race.drive.pit.stops == 1 else "s"])
	if float(me.penalty) > 0.0:
		lines.append("%d seconds of penalties" % int(me.penalty))
	var result := _result(e, me.valid, float(me.score), not timed, race.place, rows, String(race._setup.level), race.drive, lines)
	if race.grid.Player >= 0 or Game.selftest:      # not when the computer drove for the player
		save(result, path)
	Game.finish_event(result)
	return result


static func _result(e: Dictionary, valid: bool, score: float, lower: bool, place: int, rows: Array, level: String, drive: DriveScene, lines: Array) -> Dictionary:
	return {"event": e.id, "type": e.type, "title": full_title(e), "valid": valid, "score": score, "lower_is_better": lower,
		"place": place, "cars": rows.size(), "rows": rows, "extra": Game.event_run.get("extra", {}), "level": level,
		"weather": drive.weather.id if drive.weather != null else "dry", "car": Game.car_key_of(Game.garage_selection), "setup": Game.setup_name(),
		"date": Time.get_datetime_string_from_system(), "lines": lines}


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


## A score as text: a time, or the average speed of an endurance race.
static func score_text(score: float, type := "") -> String:
	if score < 0.0:
		return "no time"
	return "%.1f %s" % [Game.settings.speed_value(score), Game.settings.speed_unit()] if type == "endurance" else Ui.time(score)
