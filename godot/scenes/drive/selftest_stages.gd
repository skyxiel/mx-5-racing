class_name DriveSelftestStages
extends DriveSelftestCircuits
## Self-test part "stages" (or a third of it: stages1, stages2, stages3): every British hill climb and rally stage loads with its
## surroundings, is as long as its file says, and a rally car gets from the start to the finish without touching its edges.


func _selftest_stages() -> void:
	var ids := UkStages.ids()
	_check(UkStages.ids("hill").size() == 5 and UkStages.ids("rally").size() == 6, "British stages: 5 hill climbs and 6 rally stages in the list (%d)" % ids.size())
	var third := int(part().trim_prefix("stages"))              # 0 = all
	for k in ids.size():
		if third == 0 or k % 3 == third - 1:
			_one_stage(ids[k])


func _one_stage(id: String) -> void:
	var cc := UkStages.circuit(id)
	var row := UkStages.row(id)
	var title := String(row.title)
	var t := TrackGeometry.load_files(cc.csv, cc.json)
	if not t.is_valid():
		_check(false, "%s: loads (%s)" % [id, ", ".join(t.problems)])
		return
	var far := t.points[0].distance_to(t.points[t.size() - 1])
	_check(not t.closed and far > 200.0 and t.s_values[0] < -5.0 and absf(_at(t, 0.0).y) < 0.6 and t.length > t.finish_s + 100.0,
		"%s: from A to B, %.0f m timed and %.0f m to stop in" % [title, t.finish_s, t.length - t.finish_s])
	var published := float(t.meta.get("published_length_m", 0.0))
	_check(is_equal_approx(float(row.length_m), t.finish_s) and (published == 0.0 or absf(t.finish_s / published - 1.0) < 0.01), "%s: as long as published (%.0f m) or as our own route says" % [title, published])
	_check(Courses.title(id + "_v1") == title and String(UkStages.card(id).desc).contains("km"), "%s: has its name and text in the menus" % title)
	var ground: Node3D = drive.TerrainBuilderScript.new()
	_check(ground.Build(cc.terrain) and String(ground.Attribution).contains("OpenStreetMap"), "%s: ground loads with its credits" % title)
	_surroundings_clear(t, ground, title)
	var field: RefCounted = drive.ObstacleFieldScript.new()
	var scene: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DataPath.at(cc.scene)))
	var houses: Node3D = drive.CircuitBuildingsScript.new()
	houses.Build(scene, ground, field)
	var edges := StageDressing.new()
	edges.build(t, field, ground, houses, scene)
	_check(edges.solids > 0.9 * t.size(), "%s: a solid %s along both sides (%d pieces, %d across side roads)" % [title, edges.edge, edges.solids, edges.gates])
	var signs := RallyDressing.new()
	drive.add_child(signs)
	signs.build(t, null, field, edges)
	var boards: int = (t.meta.get("boards", []) as Array).size()
	_check(signs.placed_boards * 2 >= boards, "%s: %d of %d corner boards have a place" % [title, signs.placed_boards, boards])
	var s2: Node = drive.SimAdapter.new()
	_check(s2.Setup() and s2.UseRoad(cc.csv), "%s: the car drives on this road %s" % [title, s2.LoadError])
	var tarmac := String(row.surface) == "asphalt"
	var car := "rally_tarmac" if tarmac else "rally_road"
	_check(String(Game.garage.ApplyTo(s2, Game.garage.Preset(car))) == "", "%s: %s goes on the car" % [title, car])
	_rally_run(s2, field, t, "%s, %s" % [car, title], Courses.for_stage(id), 3.2 if tarmac else 2.1)       # carefully on gravel: some of it falls 1 in 6
	_check(String(s2.WheelSurfaceNames()[0]) == ("asphalt" if tarmac else "gravel"), "%s: the wheels are on %s (%s)" % [title, "tarmac" if tarmac else "gravel", s2.WheelSurfaceNames()[0]])
	if id in ["uks_great_orme", "uks_grizedale"]:          # a tarmac car (Cup body) and a gravel car (road body)
		_ram_edge(s2, t, field, edges, title)
	if id == "uks_rest":                                   # few woods: quick
		var sc := StageScenery.new()
		sc.build_stage(t, ground, scene)
		_check(sc.tree_count > 300, "%s: %d trees, %d bushes" % [title, sc.tree_count, sc.bush_count])
		sc.free()
	s2.free()
	signs.free()
	edges.free()
	houses.free()
	ground.free()


## Flat out into the edge, and into the blocks behind the finish: the car must not get past either.
func _ram_edge(s2: Node, t: TrackGeometry, field: RefCounted, edges: StageDressing, title: String) -> void:
	for spot: Array in [[t.size() / 2, t.left_normal(t.size() / 2), t.half_width_left[0] + edges.verge_at(t.size() / 2, 1.0)], [t.size() - 12, t.tangents[t.size() - 12], 24.0]]:
		var from: Vector3 = t.points[spot[0]]
		var out: Vector3 = spot[1]
		s2.Obstacles = field
		s2.ResetCar(from, atan2(-out.x, -out.z))
		var c := VehicleControls.new()
		c.throttle = 1.0
		var st := VehicleState.new()
		var far := 0.0
		for k in 240 * 5:
			s2.StepTick(c, 0)
			s2.FillState(st)
			far = maxf(far, (st.position - from).dot(out))
		_check(far < float(spot[2]) and s2.ObstacleContactTicks > 0, "%s: driven flat out into what stands %.1f m away, the car's middle gets %.1f m" % [title, spot[2], far])
