class_name Session
extends RefCounted
## What the player is about to drive: the kind of session and, for each kind, the place picked last.
## The one list of places the menus show, whichever file they come from.

const MODES := ["drive", "time_trial", "race", "rally", "drift", "touge", "kart"]
const START_TEXT := {"drive": "Start driving", "time_trial": "Start time trial", "race": "Start the race", "rally": "Start the stage", "drift": "Start drifting", "touge": "Start the battle", "kart": "Start karting"}
const ICONS := {"drive": "wheel", "time_trial": "watch", "race": "flag", "rally": "rally", "drift": "drift", "touge": "corner", "kart": "kart"}
const VALE_ROADS := "res://track/geometry/vale_pg_v1_roads.csv"
const FIRST := {"drive": "vale", "time_trial": "vale", "race": "uk_brands_hatch", "rally": "vale_rally_v1", "drift": "vale", "touge": "tg_rokko_down", "kart": "kt_daytona_mk"}


static func mode() -> String:
	var m := String(Game.settings.get_value("session", "mode"))
	return m if m in MODES else "drive"


static func place(in_mode: String) -> String:
	var id := String(Game.settings.get_value("session", in_mode))
	return id if not find(in_mode, id).is_empty() else String(FIRST[in_mode])


static func choose(in_mode: String, id: String) -> void:
	Game.settings.set_value("session", in_mode, id)


## [[id, title], ...] of the lists of places a mode offers.
static func groups(in_mode: String) -> Array:
	var own := [] if MyTracks.ids().is_empty() else [["own", "Track builder"]]
	match in_mode:
		"drive": return [["vale", "Vale and test tracks"], ["uk", "British circuits"], ["street", "Street circuits"], ["kart", "Kart tracks"]] + own
		"time_trial": return [["vale", "Vale"], ["uk", "British circuits"], ["street", "Street circuits"], ["kart", "Kart tracks"]] + own
		"kart": return [["kart", "Kart tracks"], ["uk", "British circuits"], ["street", "Street circuits"]] + own
		"drift": return [["vale", "Drift tracks"], ["touge", "Mountain passes"], ["uk", "British circuits"], ["street", "Street circuits"]] + own
		"touge": return [["touge", "Mountain passes"]]
		"rally": return [["vale", "Vale stages"], ["rally", "British rally stages"], ["hill", "British hill climbs"], ["touge", "Mountain passes"]]
	return [["uk", "British circuits"], ["street", "Street circuits"], ["kart", "Kart tracks"]] + own


## Places of a mode: {id, group, title, sub, csv, course, zoom, pills: [[icon, text]], desc, best_key}.
static func places(in_mode: String) -> Array:
	var out: Array = []
	match in_mode:
		"drive":
			for m: Dictionary in Game.MAPS:
				out.append(_place(m.id, "vale", m.title, {"vale": "Open roads", "mini": "Test track", "custom": "Circuit"}.get(m.id, ""), {"vale": VALE_ROADS,
					"mini": "res://track/geometry/mini_test_track.csv", "custom": "res://track/geometry/custom_circuit_v1.csv"}[m.id], m.desc,
					{"vale": [["length", "173 roads"]], "mini": [["length", "675 m"]], "custom": [["length", "5.3 km"]]}[m.id]))
		"time_trial":
			var c := Courses.TIME_TRIAL
			var p := _place("vale", "vale", "Vale custom circuit", "Vale Proving Ground", VALE_ROADS, "A circuit on tarmac inside Vale. Drive through the yellow start box and across the line.", _facts(c.json))
			p.course = c.csv
			p.best_key = c.id
			out.append(p)
		"rally":
			for s: Dictionary in Courses.STAGES:
				var p := _place(s.id, "vale", String(s.title), "Vale Proving Ground", VALE_ROADS, "Standing start, two splits. Your best run drives along as a ghost.", _facts(s.json))
				p.course = s.csv
				p.best_key = s.id
				out.append(p)
			for r: Dictionary in UkStages.rows():
				out.append(_stage(r, true))
		"drift":
			out.append(_place("vale", "vale", "Vale round pad", "Vale Proving Ground", VALE_ROADS, "A wide flat pad with cones in the middle.", [["watch", "%d s" % int(DriftSession.PAD_S)]]))
			for o: Array in UkCircuits.drift_places():
				var r := UkCircuits.own(o[0])
				out.append(_place(o[0], "vale", o[1], String(r.layout), UkCircuits.csv(o[0]), String(r.about), [["length", "%.2f km" % (float(r.length_m) / 1000.0)],
					["corner", "%d corners" % int(r.corners)], ["watch", "%d s" % int(DriftSession.CIRCUIT_S)]]))
			out.append_array(_passes())
		"touge":
			out.append_array(_passes())
	if in_mode not in ["rally", "touge"]:
		for id in UkCircuits.ids():
			var r := UkCircuits.row(id)
			var street := id.begins_with("st_")
			var kart := id.begins_with("kt_")
			if kart and in_mode == "drift":
				continue
			var p := _place(id, "street" if street else "kart" if kart else "uk", String(r.title), String(r.layout), UkCircuits.csv(id), String(r.about) if street or kart else "", [["length", "%.2f km" % (float(r.length_m) / 1000.0)],
				["corner", "%d corners" % int(r.corners)], ["hill", "%d m" % roundi(float(r.height_range_m))]])
			p.best_key = Courses.for_circuit(id).id if in_mode in ["drive", "time_trial", "kart"] else ""
			out.append(p)
		for id: String in MyTracks.ids():
			var f := MyTracks.facts(MyTracks.find(id))
			var p := _place(id, "own", String(MyTracks.find(id).name), "Your own track" if not MyTracks.shipped(id) else "Built in the track builder", MyTracks.csv(id), "",
				[["length", "%.2f km" % (f.length / 1000.0)], ["corner", "%d corners" % f.corners], ["hill", "%d m" % roundi(f.range)]])
			p.best_key = Courses.for_circuit(id).id if in_mode in ["drive", "time_trial", "kart"] else ""
			out.append(p)
	return out


static func _passes() -> Array:
	return UkStages.rows().filter(func(r: Dictionary) -> bool: return r.kind == "touge").map(func(r: Dictionary) -> Dictionary: return _stage(r, false))


static func _stage(r: Dictionary, timed: bool) -> Dictionary:
	var id := UkStages.id_of(r)
	var p := _place(id, String(r.kind), String(r.title), String(r.area), UkStages.csv(id), String(UkStages.card(id).facts), [["length", "%.1f km" % (float(r.length_m) / 1000.0)],
		["hill", "%+d m" % roundi(float(r.rise_m))], ["rally", String(UkStages.GROUND.get(r.surface, r.surface)).capitalize()]])
	p.best_key = Courses.for_stage(id).id if timed else ""
	return p


static func _place(id: String, group: String, title: String, sub: String, csv: String, desc: String, pills: Array) -> Dictionary:
	return {"id": id, "group": group, "title": title, "sub": sub, "csv": csv, "course": "", "desc": desc, "pills": pills, "best_key": ""}


## Length, climb and surface out of a course file.
static func _facts(json: String) -> Array:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(DataPath.at(json)))
	if not d is Dictionary:
		return []
	var out := [["length", "%.1f km" % (float(d.get("finish_s_m", d.length_m)) / 1000.0)], ["hill", "%d m" % roundi(float(d.get("height_range_m", 0.0)))]]
	if d.has("surface"):
		out.append(["rally", {"dirt": "Dirt", "asphalt": "Tarmac"}.get(d.surface, String(d.surface).capitalize())])
	return out


static func find(in_mode: String, id: String) -> Dictionary:
	for p: Dictionary in places(in_mode):
		if p.id == id:
			return p
	return {}


## Best time at a place in the car and weather chosen; 0 = none.
static func best(p: Dictionary) -> float:
	if String(p.best_key) == "":
		return 0.0
	return float(TimeTrial.best_times(TimeTrial.DEFAULT_PATH, Game.car_key_of(Game.garage_selection)).get(Conditions.course_key(p.best_key, Conditions.weather()), 0.0))


## Where a timed course is driven: [mode, place id, weather], or [] when no menu leads there (an event, a track that is gone).
static func of_course(course: String) -> Array:
	var part := course.split("@")
	for m: String in ["time_trial", "rally"]:
		for p: Dictionary in places(m):
			if p.best_key == part[0]:
				return [m, p.id, part[1] if part.size() > 1 else "dry"]
	return []


static func start(in_mode: String) -> void:
	var id := place(in_mode)
	Game.settings.set_value("session", "mode", in_mode)
	if not Game.selftest:
		Game.settings.save()
	match in_mode:
		"race":
			Game.start_race(id)
		"touge":
			Game.start_touge(id)
		"kart":
			KartScreen.take()
			if String(Game.settings.get_value("kart", "event")) == "race":
				Game.start_race(id, KartScreen.race())
			else:
				Game.start_drive(id, "time_trial")
		"rally":
			for k in Courses.STAGES.size():
				if Courses.STAGES[k].id == id:
					Courses.stage = k
			Game.start_drive(id if UkStages.has(id) else "vale", "rally")
		_:
			Game.start_drive(id, in_mode)
