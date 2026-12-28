class_name DebugCareer
## The championship half of the debug menu (ADR-081): seasons filled in without racing them. The player's real progress is
## copied first, once, and can be put back.

const KEPT := "user://debug_real_progress.json"

static var kept := KEPT                ## the self-test uses its own file


## Copies the real progress, unless that was done already.
static func keep_real() -> void:
	if not SaveStore.exists(kept):
		SaveStore.write(kept, {"date": Time.get_datetime_string_from_system().get_slice("T", 0), "series": SaveStore.read(RaceSeries.path), "career": SaveStore.read(Career.path)})


## Test progress is in use, and the real one is waiting.
static func testing() -> bool:
	return SaveStore.exists(kept)


static func put_back() -> bool:
	var d := SaveStore.read(kept)
	if not (d.get("series") is Dictionary and d.get("career") is Dictionary):
		return false                    # nothing readable: keep what is there
	if not (SaveStore.write(RaceSeries.path, d.series) and SaveStore.write(Career.path, d.career)):
		return false
	SaveStore.remove(kept)
	return true


## The season as if this many rounds were done, the player in the same place in each.
static func fill(id: String, rounds: int, place: int) -> void:
	keep_real()
	RaceSeries.reset(id)
	_forget(id)
	var names: Array = RaceSeries.rivals(RaceSeries.of(id)).map(func(r: Array) -> String: return r[0])
	names.insert(clampi(place - 1, 0, names.size()), "You")
	var rows := []
	for k in names.size():
		rows.append({"name": names[k], "player": names[k] == "You", "best": 60.0 + 0.1 * k})
	for k in rounds:
		RaceSeries.add_result(id, k, rows)


static func rounds(id: String) -> int:
	return (RaceSeries.of(id).rounds as Array).size()


## Every season has a place that opens the next one.
static func open_all() -> void:
	keep_real()
	for s: Dictionary in RaceSeries.all():
		if Career.best(s.id) == 0 or Career.best(s.id) > Career.top():
			Career.record(s.id, Career.top())


## As a new player finds it.
static func lock_all() -> void:
	keep_real()
	SaveStore.write(RaceSeries.path, {})
	SaveStore.write(Career.path, {})


static func _forget(id: String) -> void:
	var d := SaveStore.read(Career.path)
	d.erase(id)
	SaveStore.write(Career.path, d)
