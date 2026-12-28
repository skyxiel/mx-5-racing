class_name RaceSeries
## Race series (ADR-063): the list in config/race/series.json and the player's progress in user://series.json.

const LIST := "res://config/race/series.json"
const PATH := "user://series.json"

static var path := PATH               ## the self-test uses its own file
static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string(DataPath.at(LIST)))
	return _data


## The seasons that can be driven. One on a circuit that is not in the game yet is left out (ADR-097).
static func all() -> Array:
	return (data().series as Array).filter(func(s: Dictionary) -> bool:
		return (s.rounds as Array).all(func(c: Variant) -> bool: return not (c is String) or UkCircuits.has(c)))


## Laps of round n (from 0): the season's number, or as many as come closest to its race distance on that circuit.
static func laps(s: Dictionary, n: int) -> int:
	if not s.has("race_km"):
		return int(s.laps)
	var road: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DataPath.at(UkCircuits.circuit(String(s.rounds[n])).json)))
	return maxi(1, roundi(1000.0 * float(s.race_km) / float(road.length_m)))


## Time of day of round n, "" if the player picks it.
static func time_of(s: Dictionary, n: int) -> String:
	return String(s.times[n]) if s.has("times") else ""


static func of(id: String) -> Dictionary:
	for s: Dictionary in all():
		if s.id == id:
			return s
	return {}


## Rivals of a series, quickest first: always the same people with the same talent.
static func rivals(s: Dictionary) -> Array:
	var names: Array = Array(RaceSession.RaceGridScript.Names())
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(String(s.id))
	for k in range(names.size() - 1, 0, -1):
		var j := rng.randi_range(0, k)
		var t: Variant = names[k]
		names[k] = names[j]
		names[j] = t
	var out := []
	for k in int(s.rivals):
		out.append([names[k], lerpf(1.0, -1.0, float(k) / maxf(int(s.rivals) - 1, 1))])
	return out


static func points_for(place: int) -> int:
	var t: Array = data().points.table
	return int(t[place - 1]) if place <= t.size() else int(data().points.others)


## {round: rounds done, points: {name: points}, places: [the player's]}; empty at the start of a season.
static func progress(id: String) -> Dictionary:
	var p: Dictionary = SaveStore.read(path).get(id, {})
	if p.is_empty():
		return {"round": 0, "points": {}, "places": []}
	return p


static func done(id: String) -> bool:
	return int(progress(id).round) >= (of(id).rounds as Array).size()


static func reset(id: String) -> void:
	if done(id) and not Career.recorded(id):   # finished before there was a career
		Career.record(id, place(id))
	var d := SaveStore.read(path)
	d.erase(id)
	SaveStore.write(path, d)


## Points table: [{name, points, player}], best first; level on points: the better driver of the grid order.
static func standings(id: String) -> Array:
	var p: Dictionary = progress(id).points
	var rows := [{"name": "You", "points": int(p.get("You", 0)), "player": true, "k": -1}]
	var r := rivals(of(id))
	for k in r.size():
		rows.append({"name": r[k][0], "points": int(p.get(r[k][0], 0)), "player": false, "k": k})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.points > b.points if a.points != b.points else a.k < b.k)
	return rows


## The player's place in the points table.
static func place(id: String) -> int:
	var table := standings(id)
	for k in table.size():
		if table[k].player:
			return k + 1
	return table.size()


## What RaceSession needs for the next round. The first grid has the player in the middle, later ones follow the table.
static func setup(id: String) -> Dictionary:
	var s := of(id)
	var n := int(progress(id).round)
	var talent := {}
	for r: Array in rivals(s):
		talent[r[0]] = r[1]
	var grid := []
	var start := 0
	var table := standings(id)
	for k in table.size():
		if table[k].player:
			start = k
		else:
			grid.append([table[k].name, talent[table[k].name]])
	if n == 0:
		start = grid.size() / 2
	var out := {"laps": laps(s, mini(n, (s.rounds as Array).size() - 1)), "rivals": int(s.rivals), "level": s.level, "start": start, "cars": s.cars, "seed": hash("%s %d" % [id, n]), "grid": grid, "series": id, "round": n}
	if s.has("times"):
		out["time"] = time_of(s, mini(n, (s.times as Array).size() - 1))
	return out


static func circuit(id: String) -> String:
	return String(of(id).rounds[int(progress(id).round)])


## Adds a finished round. A round that is no longer the next one (an old race run again) does not count.
static func add_result(id: String, round_no: int, rows: Array) -> bool:
	var p := progress(id)
	if int(p.round) != round_no or done(id):
		return false
	var fastest := INF
	for r: Dictionary in rows:
		if float(r.best) > 0.0:
			fastest = minf(fastest, float(r.best))
	for k in rows.size():
		var r: Dictionary = rows[k]
		var got := points_for(k + 1) + (int(data().points.fastest_lap) if is_equal_approx(float(r.best), fastest) else 0)
		p.points[r.name] = int(p.points.get(r.name, 0)) + got
		if r.player:
			p.places.append(k + 1)
	p.round = round_no + 1
	var d := SaveStore.read(path)
	d[id] = p
	var ok := SaveStore.write(path, d)
	if ok and done(id):
		Career.record(id, place(id))
	return ok
