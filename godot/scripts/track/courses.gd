class_name Courses
extends RefCounted
## The timed courses on the Vale map: one row per game mode. The id is the key of the saved
## times (user://time_trials.json) and of the reference run, so it never changes.

const TIME_TRIAL := {"id": "vale_custom_circuit_v1", "title": "Vale Proving Ground: custom circuit v1", "word": "lap",
	"csv": "res://track/geometry/vale_tt_custom_v1.csv", "json": "res://track/geometry/vale_tt_custom_v1.json"}
const RALLY := {"id": "vale_rally_v1", "title": "Vale rally stage", "word": "run",
	"csv": "res://track/geometry/vale_rally_v1.csv", "json": "res://track/geometry/vale_rally_v1.json"}


static func for_mode(mode: String) -> Dictionary:
	return RALLY if mode == "rally" else TIME_TRIAL


static func title(id: String) -> String:
	var part := id.split("@")   # "<course>@<weather>": see Conditions.course_key
	for c: Dictionary in [TIME_TRIAL, RALLY]:
		if c.id == part[0]:
			return c.title if part.size() < 2 else "%s, %s" % [c.title, String(Conditions.row(part[1]).title).to_lower()]
	return id


## Main heading of a game mode, for the loading and pause screens.
static func mode_title(mode: String) -> String:
	return {"time_trial": "Time trial", "rally": "Rally stage"}.get(mode, "Free drive")


static func is_timed(mode: String) -> bool:
	return mode in ["time_trial", "rally"]
