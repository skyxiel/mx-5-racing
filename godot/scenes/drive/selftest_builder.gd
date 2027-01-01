class_name BuilderSelftest
extends RefCounted
## Self-test part "builder" (ADR-140): the ready-made drawings are sound, become tracks that load like a British circuit and
## can be lapped without touching a barrier; tracks survive being saved, changed, passed on as a file, and damaged.


static func run(t: DriveSelftest) -> void:
	MyTracks.dir = "user://tracks_selftest"
	MyTracks.cache = "user://track_cache_selftest"
	_files(t)
	for kind: String in MyTracks.STARTERS:
		_one(t, kind)
	for id: String in MyTracks.all():
		MyTracks.remove(id)
	t._check(MyTracks.all().keys().all(MyTracks.shipped), "builder: deleted tracks are gone")


static func _files(t: DriveSelftest) -> void:
	for id: String in MyTracks.all():
		MyTracks.remove(id)
	var a := MyTracks.starter("club")
	a.name = "  Mr \"Quote\" / Ünal  "
	t._check(MyTracks.save(a) and MyTracks.find(a.id).name == "Mr \"Quote\" / Ünal" and MyTracks.has(a.id) and UkCircuits.has(a.id), "builder: a saved track is in the list (%s)" % a.id)
	var course: String = Courses.for_circuit(a.id).id
	t._check(Courses.title(course) == "Mr \"Quote\" / Ünal" and Courses.title(course + "@rain").ends_with(", rain"), "builder: lap times carry the track's name")
	for mode: String in ["drive", "time_trial", "race", "drift"]:
		t._check(not Session.find(mode, a.id).is_empty(), "builder: listed under %s" % mode)
	var old_csv := MyTracks.csv(a.id)
	a.points[3][0] += 5.0
	MyTracks.save(a)
	t._check(Courses.for_circuit(a.id).id != course and Courses.title(course).ends_with("(older layout)") and MyTracks.csv(a.id) != old_csv and not FileAccess.file_exists(old_csv),
		"builder: a changed road starts new lap times and leaves nothing old behind")
	var folder := ProjectSettings.globalize_path("user://tracks_selftest/out")
	DirAccess.make_dir_recursive_absolute(folder)
	var file := MyTracks.export_to(a, folder)
	t._check(file.get_file() == "mr_quote_nal.mx5track" and MyTracks.import_from(folder).is_empty(), "builder: saved as a file (%s), and not taken in twice" % file.get_file())
	MyTracks.remove(a.id)
	t._check(Courses.title(course) == "A track that was deleted" and MyTracks.import_from(folder).size() == 1, "builder: taken in again after it was deleted")
	DirAccess.remove_absolute(file)
	for bad: String in ["", "{", "[]", "{\"format\":\"mx5-track\"}", "{\"format\":\"mx5-track\",\"points\":[1,2,3,4,5]}", "{\"format\":\"mx5-track\",\"points\":[[0,0],[1e999,\"x\"],[null,3],[{},4]],\"name\":7,\"run_off\":[],\"changed\":\"\"}"]:
		var f := FileAccess.open(folder.path_join("bad.mx5track"), FileAccess.WRITE)
		f.store_string(bad)
		f.close()
		var got := MyTracks.read_file(folder.path_join("bad.mx5track"))
		t._check(got.is_empty() or MyTracks.problem(got) != "", "builder: a damaged file is refused or marked, not driven (%s)" % bad.left(30))
	DirAccess.remove_absolute(folder.path_join("bad.mx5track"))
	DirAccess.remove_absolute(folder)


static func _one(t: DriveSelftest, kind: String) -> void:
	var track := MyTracks.starter(kind)
	var what := "builder: " + String(track.name)
	var wrong := MyTracks.problem(track)
	t._check(wrong == "", "%s can be driven as it is (%s)" % [what, wrong])
	if wrong != "" or not MyTracks.save(track):
		return
	var t0 := Time.get_ticks_msec()
	var road := MyTracks.csv(track.id)
	var t1 := Time.get_ticks_msec()
	var err := MyTracks.make_ground(track.id)
	var t2 := Time.get_ticks_msec()
	var cc := UkCircuits.circuit(track.id)
	var g := TrackGeometry.load_files(cc.csv, cc.json)
	t._check(err == "" and g.is_valid() and FileAccess.file_exists(road), "%s: %.0f m, road made in %d ms, land in %d ms" % [what, g.length, t1 - t0, t2 - t1])
	var ground: Node3D = t.drive.TerrainBuilderScript.new()
	t._check(ground.Build(cc.terrain), what + ": the land loads")
	var field: RefCounted = t.drive.ObstacleFieldScript.new()
	var scene: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(cc.scene))
	var houses: Node3D = t.drive.CircuitBuildingsScript.new()
	houses.Build(scene, ground, field)
	var dressing := CircuitDressing.new()
	dressing.build(g, field, ground, houses, scene)
	t._check(houses.Stands >= 1 and houses.Buildings >= 5 and dressing.solids > 200, "%s: %d buildings, %d of them stands, %d barrier pieces, %d parked cars" % [what, houses.Buildings, houses.Stands, dressing.solids, dressing.props.vehicles])
	t._surroundings_clear(g, ground, what)
	var sc := CircuitScenery.new()
	sc.build_circuit(ground, scene, null)
	t._check(sc.tree_count > 300 and sc.tree_count < 9000 and sc.hedge_count > 5, "%s: %d trees, %d bushes, %d hedge pieces" % [what, sc.tree_count, sc.bush_count, sc.hedge_count])
	sc.free()
	dressing.free()
	houses.free()
	ground.free()
	if kind == "bridge":
		_levels(t, g, field, what)
	if kind != "dirt":                       # the autopilot plans for tarmac
		t._autopilot_lap(cc, what, 45.0, field, 1)


## Where the road crosses itself: nothing of one level is in the way on the other, and a car is found on the level it is on.
static func _levels(t: DriveSelftest, g: TrackGeometry, field: RefCounted, what: String) -> void:
	var b: Dictionary = g.meta.bridges[0]
	var gap: float = g.points[b.over].y - g.points[b.under].y
	var found: bool = absi(g.nearest_index(g.points[b.over]) - int(b.over)) <= 1 and absi(g.nearest_index(g.points[b.under]) - int(b.under)) <= 1
	t._check(gap > 5.5 and found, "%s: one bridge, road %.1f m above road, both levels told apart" % [what, gap])
