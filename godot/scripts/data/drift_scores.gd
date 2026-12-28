class_name DriftScores
## Saved drift runs (user://drift_scores.json): the ten best per place, weather and kind of car.

const PATH := "user://drift_scores.json"
const KEEP := 10


static func key(place: String, weather: String, car: String) -> String:
	return "%s|%s" % [Conditions.course_key(place, weather), car]


static func best(k: String, path := PATH) -> Array:
	return SaveStore.read(path).get(k, [])


## Returns the place in the list, 1 = a new best, 0 = not among them.
static func add(k: String, run: Dictionary, path := PATH) -> int:
	var d := SaveStore.read(path)
	var all: Array = d.get(k, [])
	var at := 0
	while at < all.size() and float(all[at].points) >= float(run.points):
		at += 1
	if at >= KEEP:
		return 0
	all.insert(at, run)
	d[k] = all.slice(0, KEEP)
	SaveStore.write(path, d)
	return at + 1
