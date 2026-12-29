class_name TougeSelftest
extends DriveSelftestStages
## Self-test part "touge": both directions of every pass load with a solid rail or wall along them, the rules count right, and a
## whole battle of two runs is driven by the computer.

const SETUP := {"rival": "hayase", "first": "chase", "car": "same"}


func run() -> PackedStringArray:
	_rules()
	for id in UkStages.ids("touge"):
		_road(id)
	_battle()
	return _failures


func _rules() -> void:
	var cap := float(Touge.data().cap_s)
	_check(is_equal_approx(Touge.run_gap(200.0, 201.5), 1.5) and is_equal_approx(Touge.run_gap(203.0, 201.5), -1.5), "touge: the quicker car gains the time between them")
	_check(Touge.run_gap(200.0, 260.0) == cap and Touge.run_gap(200.0, -1.0) == cap and Touge.run_gap(-1.0, 200.0) == -cap, "touge: one run is worth %d s at most" % int(cap))
	_check(Touge.verdict([2.0, -1.5]) == 1 and Touge.verdict([-2.0, 1.5]) == -1 and Touge.verdict([1.0, -1.01]) == 0, "touge: the better total wins, and next to nothing is a dead heat")
	var p := "user://touge_selftest.json"
	SaveStore.remove(p)
	Touge.save("r", "x", [1.0, 0.5], p)
	Touge.save("r", "x", [-3.0, 0.5], p)
	var r := Touge.record("r", "x", p)
	_check(int(r.driven) == 2 and int(r.won) == 1 and is_equal_approx(float(r.best), 1.5), "touge: battles are kept (%s)" % r)
	SaveStore.remove(p)
	for v: Dictionary in Touge.data().rivals:
		_check(not (Game.garage.Preset(String(v.preset)) as Dictionary).is_empty(), "touge: %s has a car" % v.name)


func _road(id: String) -> void:
	var cc := UkStages.circuit(id)
	var t := TrackGeometry.load_files(cc.csv, cc.json)
	if not t.is_valid():
		_check(false, "%s: loads (%s)" % [id, ", ".join(t.problems)])
		return
	_check(not t.closed and t.finish_s > 2000.0 and t.s_values[0] < -100.0 and t.length > t.finish_s + 100.0, "%s: from A to B, %.0f m timed" % [id, t.finish_s])
	var ground: Node3D = drive.TerrainBuilderScript.new()
	_check(ground.Build(cc.terrain), "%s: ground loads" % id)
	_surroundings_clear(t, ground, id)
	var field: RefCounted = drive.ObstacleFieldScript.new()
	var scene: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DataPath.at(cc.scene)))
	var houses: Node3D = drive.CircuitBuildingsScript.new()
	houses.Build(scene, ground, field)
	var edges := TougeDressing.new()
	edges.build(t, field, ground, houses, scene)
	_check(edges.solids > 0.95 * t.size(), "%s: a rail or a wall along both sides (%d pieces, %d of them wall)" % [id, edges.solids, edges.wall_pieces])
	_check(edges.chevrons >= 10 and edges.lamps >= 4, "%s: %d arrow boards and %d lamps" % [id, edges.chevrons, edges.lamps])
	var s2: Node = drive.SimAdapter.new()
	_check(s2.Setup() and s2.UseRoad(cc.csv), "%s: the car drives on this road %s" % [id, s2.LoadError])
	_ram_edge(s2, t, field, edges, id)
	s2.free()
	edges.free()
	houses.free()
	ground.free()


func _battle() -> void:
	var b := drive.race as TougeSession
	_check(b != null and Game.mode == "touge", "touge: the battle is set up from the menu's choices")
	if b == null:
		return
	drive.set_physics_process(false)           # stepped here
	_check(b.rows.size() == 2 and b.place == 2 and not b.leading(), "touge: two cars, the player behind in the first run")
	_check(drive.day == null or drive.day.dark > 0.9, "touge: it is night")
	b.grid.DrivePlayer("easy")
	b.auto = true
	for n in 2:
		var ticks := 0
		while not b._scored and ticks < 240 * 420:
			b.step(1.0 / 240.0)
			ticks += 1
		_check(b._scored and b.gaps.size() == n + 1 and absf(b.gaps[-1]) < 10.0, "touge: run %d is decided after %.0f s (%s)" % [n + 1, ticks / 240.0, b.gaps])
		_check(b.grid.RunTimeOf(b._me) > 60.0 and b.grid.RunTimeOf(b._him) > 60.0, "touge: both cars get there")
		b.go_on()
		if n == 0:
			_check(b.leading() and b.grid.DistanceOf(b._me) > b.grid.DistanceOf(b._him), "touge: for the second run they swap places")
	_check(b.over_shown and b.run == 1, "touge: the battle ends after two runs")
