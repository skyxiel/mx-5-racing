class_name RallyRounds
## Rounds of a rally season (ADR-094). A round is a rally: three or four stages, and the lowest total time wins. The rivals' times
## come from what the computer needs for the same stage in the same car (config/race/rally_times.json, made by
## godot/scripts/dev/make_rally_times.gd). The stages driven so far are kept with the season's progress.

const TIMES := "res://config/race/rally_times.json"
const ROADS := ["dry", "damp", "rain"]   ## the weathers that have times; changing weather takes the middle of dry and rain
const ME := "You"

static var _data: Dictionary = {}


static func is_rally(s: Dictionary) -> bool:
	return String(s.get("type", "")) == "rally"


## Ids of a round's stages: "uks_..." or one of Vale's own (Courses.STAGES).
static func stages(s: Dictionary, round_no: int) -> Array:
	return s.rounds[round_no].stages


## The car a round is meant for: the season's, unless the round has its own.
static func preset(s: Dictionary, round_no: int) -> String:
	return String((s.rounds[round_no] as Dictionary).get("preset", s.preset))


static func round_title(s: Dictionary, round_no: int) -> String:
	return String(s.rounds[round_no].title)


## The timed course of a stage; {} if there is none with that id.
static func course(stage: String) -> Dictionary:
	if UkStages.has(stage):
		return Courses.for_stage(stage)
	for c: Dictionary in Courses.STAGES:
		if c.id == stage:
			return c
	return {}


static func stage_title(stage: String) -> String:
	return String(course(stage).get("title", stage))


## "Myherin · Sweet Lamb · Myherin", or "Grizedale, 3 runs".
static func stage_list(s: Dictionary, round_no: int) -> String:
	var ids := stages(s, round_no)
	if ids.count(ids[0]) == ids.size():
		return "%s, %d runs" % [stage_title(ids[0]), ids.size()]
	return "  ·  ".join(PackedStringArray(ids.map(stage_title)))


## The car in use has the base and the engine of the round's car, so it is in the class the rivals' times are for. Tyres,
## suspension and settings are free.
static func car_fits(s: Dictionary, round_no: int, sel: Dictionary) -> bool:
	var want: Dictionary = Game.garage.Preset(preset(s, round_no))
	return String(sel.get("base", "")) == String(want.base) and _engine(sel) == _engine(want)


static func _engine(sel: Dictionary) -> String:
	return String((sel.get("options", {}) as Dictionary).get("engine", ""))


## Seconds the computer needs for a stage in a rally car; -1 if that was never worked out.
static func computer_time(stage: String, car: String, weather: String) -> float:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string(DataPath.at(TIMES)))
	var row: Dictionary = _data.times.get("%s|%s" % [stage, car], {})
	if weather in ROADS:
		return float(row.get(weather, -1.0))
	return (float(row.dry) + float(row.rain)) / 2.0 if row.has("dry") and row.has("rain") else -1.0


## {name: seconds} of the rivals on a stage. The same round and stage always gives the same times on the same road.
static func rival_times(s: Dictionary, round_no: int, stage_no: int, weather: String) -> Dictionary:
	var stage := String(stages(s, round_no)[stage_no])
	var ref := computer_time(stage, preset(s, round_no), weather)
	var d: Dictionary = RaceSeries.data().rally
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s %d %d" % [s.id, round_no, stage_no])
	var out := {}
	for r: Array in RaceSeries.rivals(s):
		var share := float(d.levels[s.level]) + float(d.spread) * (1.0 - float(r[1])) * 0.5 + float(d.luck) * rng.randf_range(-1.0, 1.0)
		out[r[0]] = snappedf(ref * share, 0.1)          # a rally is timed to a tenth of a second
	return out


## Stages of the current round that are done: [{name: seconds}].
static func driven(id: String) -> Array:
	return RaceSeries.progress(id).get("stages", [])


## Drives the next stage of the season.
static func start(id: String) -> void:
	var n := int(RaceSeries.progress(id).round)
	var k := driven(id).size()
	var stage := String(stages(RaceSeries.of(id), n)[k])
	if UkStages.has(stage):
		Game.start_drive(stage, "rally")
	else:
		Courses.stage = Courses.STAGES.find(course(stage))
		Game.start_drive("vale", "rally")
	Game.race_setup = {"rally": true, "series": id, "round": n, "stage": k}


## The player has finished a stage. After the last one of a round the points are added. Returns what RallyResults shows:
## {series, round, stage, last, stage_rows, rows}; {} if this stage was already scored.
static func add_stage(id: String, round_no: int, stage_no: int, seconds: float, weather: String) -> Dictionary:
	var s := RaceSeries.of(id)
	var p := RaceSeries.progress(id)
	var done: Array = p.get("stages", [])
	if RaceSeries.done(id) or int(p.round) != round_no or done.size() != stage_no:
		return {}
	var times := rival_times(s, round_no, stage_no, weather)
	times[ME] = floorf(seconds * 10.0 + 0.0001) / 10.0
	done.append(times)
	p["stages"] = done
	var last := done.size() == stages(s, round_no).size()
	var rows := table(done)
	RaceSeries.keep(id, p)
	if last:
		RaceSeries.add_result(id, round_no, rows)
	return {"series": id, "round": round_no, "stage": stage_no, "last": last, "stage_rows": table([times]), "rows": rows}


## Best total first: [{name, player, time, best}] over the given stages. Level: the player is behind.
static func table(times: Array) -> Array:
	var rows := []
	for who: String in (times[0] as Dictionary):
		var sum := 0.0
		for t: Dictionary in times:
			sum += float(t[who])
		rows.append({"name": who, "player": who == ME, "time": snappedf(sum, 0.1), "best": snappedf(sum, 0.1)})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.time < b.time if a.time != b.time else (b.player if a.player != b.player else a.name < b.name))
	return rows


## "4:07.3": rally times are to a tenth.
static func clock(seconds: float) -> String:
	var tenths := roundi(seconds * 10.0)
	return "%d:%02d.%d" % [tenths / 600, tenths / 10 % 60, tenths % 10]


static func place_in(rows: Array) -> int:
	for k in rows.size():
		if rows[k].player:
			return k + 1
	return rows.size()
