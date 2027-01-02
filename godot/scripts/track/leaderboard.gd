class_name Leaderboard
extends RefCounted
## The times of one course in order (ADR-170): the best lap of every driver in every car, and the computer's laps. All on this PC.

const COMPUTER := "Computer"

## The one lap picked to race against: {course, row}. Until another is picked or the game closes.
static var picked := {}

static var _computer := {}               ## course -> [row]
static var _computer_time := -1


## Who drove a lap. Laps from before there were names belong to the first name given.
static func driver_of(lap: Dictionary) -> String:
	var n := String(lap.get("driver", ""))
	if n == "":
		n = String(Game.settings.get_value("player", "first_name"))
	return n if n != "" else "You"


static func name_now() -> String:
	return String(Game.settings.get_value("player", "name"))


static func take_name(text: String) -> void:
	var n := text.strip_edges()
	Game.settings.set_value("player", "name", n)
	if String(Game.settings.get_value("player", "first_name")) == "":
		Game.settings.set_value("player", "first_name", n)
	if not Game.selftest:
		Game.settings.save()


## [{place, driver, car, title, setup, time, behind, date, id, computer, ghost, older}], fastest first. car = "" for all cars.
## Laps from older physics come after the others, with older = true and place 0: kept, not ranked.
static func rows(course: String, path := TimeTrial.DEFAULT_PATH, car := "") -> Array[Dictionary]:
	GhostStore.bring_in_old(path)
	var best := {}
	for l: Dictionary in TimeTrial.laps(course, path):
		if not l.valid or not TimeTrial._is_car(l, car):
			continue
		var setup := String(l.get("setup_id", "base"))
		var older := not TimeTrial.is_current(l)
		var who := driver_of(l) + "|" + TimeTrial.car_of(setup) + ("|older" if older else "")
		if not best.has(who) or float(l.lap_time_s) < float(best[who].time):
			best[who] = {"driver": driver_of(l), "car": TimeTrial.car_of(setup), "setup": String(l.get("setup_name", "")), "time": float(l.lap_time_s),
				"date": String(l.get("date", "")).get_slice("T", 0).get_slice(" ", 0), "id": GhostStore.id_of(l), "computer": false, "older": older, "lap": l, "path": path}
	var out: Array[Dictionary] = []
	out.assign(best.values())
	if path == TimeTrial.DEFAULT_PATH:
		out.append_array(computer(course).filter(func(r: Dictionary) -> bool: return car == "" or r.car == car))
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.time) < float(b.time) if a.older == b.older else b.older)
	for k in out.size():
		var r := out[k]
		r["place"] = 0 if r.older else k + 1
		r["behind"] = 0.0 if r.older else float(r.time) - float(out[0].time)
		r["title"] = Game.car_title({"base": r.car if r.car != "seven" else "caterham"})
		r["ghost"] = r.computer or GhostStore.has(path, course, r.lap)
	return out


## The computer's best lap on a course in each car it has driven there. The file is large, so it is read again only when it changes.
static func computer(course: String, path := ComputerLap.PATH) -> Array[Dictionary]:
	var at := int(FileAccess.get_modified_time(path)) if FileAccess.file_exists(path) else 0
	if at != _computer_time:
		_computer_time = at
		_computer = {}
		var laps: Dictionary = SaveStore.read(path).get("laps", {}) if at > 0 else {}
		for key: String in laps:
			var p := key.split("|")
			if TimeTrial.physics_of(laps[key]) != TimeTrial.physics_version():
				continue                                        # worked out again when it is next asked for
			var car := TimeTrial.car_of(p[1])
			var t := float(laps[key].get("lap_time", 0.0))
			var here: Dictionary = _computer.get_or_add(p[0], {})
			if t > 0.0 and (not here.has(car) or t < float(here[car].time)):
				here[car] = {"driver": COMPUTER, "car": car, "setup": "", "time": t, "date": "", "id": key, "computer": true, "older": false, "lap": {}, "path": path}
	var out: Array[Dictionary] = []
	for r: Dictionary in (_computer.get(course, {}) as Dictionary).values():
		out.append(r.duplicate())
	return out


## What is needed to race a row as a ghost: as LapSession._ref, with driver, place and computer; {} = there is none.
static func ghost(course: String, row: Dictionary) -> Dictionary:
	var d: Dictionary
	if row.computer:
		d = (SaveStore.read(row.path).get("laps", {}) as Dictionary).get(row.id, {})
		if not d.is_empty():
			d["setup_id"] = String(row.id).get_slice("|", 1)
	else:
		d = GhostStore.read(row.path, course, row.lap)
	if not d.is_empty():
		d["driver"] = row.driver
		d["place"] = row.place
		d["computer"] = row.computer
	return d


## Where a time stands on a course: [place, how many].
static func place_of(course: String, path: String, time: float) -> Array:
	var all := rows(course, path)
	return [all.filter(func(r: Dictionary) -> bool: return not r.older and float(r.time) < time - 0.0005).size() + 1,
		all.filter(func(r: Dictionary) -> bool: return not r.older).size()]
