class_name Courses
extends RefCounted
## The timed courses: one row per game mode on the Vale map, every British circuit, hill climb and stage. The id is the key of the saved
## times (user://time_trials.json) and of the reference run, so it never changes.

const TIME_TRIAL := {"id": "vale_custom_circuit_v1", "title": "Vale Proving Ground: custom circuit v1", "word": "lap",
	"csv": "res://track/geometry/vale_tt_custom_v1.csv", "json": "res://track/geometry/vale_tt_custom_v1.json"}
const RALLY := {"id": "vale_rally_v1", "title": "Vale rally stage", "word": "run",
	"csv": "res://track/geometry/vale_rally_v1.csv", "json": "res://track/geometry/vale_rally_v1.json"}

## Every rally stage on the Vale map, made by tools/track/build_vale_rally.py (ADR-063).
const STAGES: Array[Dictionary] = [
	RALLY,
	{"id": "vale_rally_back_v1", "title": "Vale rally stage, other way round", "word": "run",
		"csv": "res://track/geometry/vale_rally_back_v1.csv", "json": "res://track/geometry/vale_rally_back_v1.json"},
	{"id": "vale_rally_sprint_v1", "title": "Woodland sprint", "word": "run",
		"csv": "res://track/geometry/vale_rally_sprint_v1.csv", "json": "res://track/geometry/vale_rally_sprint_v1.json"},
	{"id": "vale_rally_hill_v1", "title": "Beacon Hill tarmac stage", "word": "run",
		"csv": "res://track/geometry/vale_rally_hill_v1.csv", "json": "res://track/geometry/vale_rally_hill_v1.json"},
]
static var stage := 0                 ## the one picked in the menu


static func for_mode(mode: String) -> Dictionary:
	return STAGES[stage] if mode == "rally" else TIME_TRIAL


## A British circuit as a timed course. "_v1" is the version of its road: raise it if the road changes enough that old times no longer compare.
static func for_circuit(circuit: String) -> Dictionary:
	return {"id": MyTracks.course_id(circuit) if MyTracks.mine(circuit) else circuit + "_v1", "title": String(UkCircuits.card(circuit).get("title", circuit)), "word": "lap"}


## A British hill climb or rally stage: one run from A to B.
static func for_stage(stage_id: String) -> Dictionary:
	var c := UkStages.circuit(stage_id)
	return {"id": stage_id + "_v1", "title": String(UkStages.card(stage_id).get("title", stage_id)), "word": "run", "csv": c.csv, "json": c.json}


static func title(id: String) -> String:
	var part := id.split("@")   # "<course>@<weather>": see Conditions.course_key
	for c: Dictionary in [TIME_TRIAL] + STAGES:
		if c.id == part[0]:
			return c.title if part.size() < 2 else "%s, %s" % [c.title, String(Conditions.row(part[1]).title).to_lower()]
	for c: String in UkCircuits.ids() + UkStages.ids() + UkStages.ids("touge") + UkCircuits.drift_places().map(func(p: Array) -> String: return p[0]):
		if part[0] == c + "_v1":
			var name := String((UkStages.card(c) if UkStages.has(c) else UkCircuits.card(c)).title)
			return name if part.size() < 2 else "%s, %s" % [name, String(Conditions.row(part[1]).title).to_lower()]
	var event := MyTracks.course_title(part[0]) if MyTracks.mine(part[0]) else MotorEvents.course_title(part[0])
	if event != "":
		return event if part.size() < 2 else "%s, %s" % [event, String(Conditions.row(part[1]).title).to_lower()]
	return id


## Main heading of a game mode, for the loading and pause screens.
static func mode_title(mode: String) -> String:
	if mode == "event":
		return MotorEvents.full_title(MotorEvents.current())
	return {"time_trial": "Time trial", "rally": "Rally and hill climb", "race": "Race", "drift": "Drift", "touge": "Touge"}.get(mode, "Free drive")


static func is_timed(mode: String) -> bool:
	return mode in ["time_trial", "rally"]
