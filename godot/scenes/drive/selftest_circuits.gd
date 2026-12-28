class_name DriveSelftestCircuits
extends DriveSelftestVale
## Self-test part "uk" (or a third of it: uk1, uk2, uk3): every British circuit loads with its surroundings, is laid out as its file says and can be lapped by the
## autopilot between its barriers without touching them; the barriers stop a car.


static func part() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--part="):
			return a.trim_prefix("--part=")
	return ""


func _selftest_circuits() -> void:
	_check(UkCircuits.ids().size() == 13, "British circuits: 13 in the list (%d)" % UkCircuits.ids().size())
	var third := int(part().trim_prefix("uk"))              # 0 = all
	for k in UkCircuits.ids().size():
		if third > 0 and k % 3 != third - 1:
			continue
		var id := UkCircuits.ids()[k]
		var cc := UkCircuits.circuit(id)
		var card := UkCircuits.card(id)
		var t := TrackGeometry.load_files(cc.csv, cc.json)
		if not t.is_valid():
			_check(false, "%s: loads (%s)" % [id, ", ".join(t.problems)])
			continue
		var published := float(t.meta.get("published_length_m", 0.0))
		_check(absf(t.length / published - 1.0) < 0.04, "%s: %.0f m long, published %.0f m" % [card.title, t.length, published])
		_check(t.points[0].distance_to(t.points[t.size() - 1]) < 3.0 and absf(t.points[0].y) < 0.01, "%s: a closed loop from its start line" % card.title)
		var ground: Node3D = drive.TerrainBuilderScript.new()
		_check(ground.Build(cc.terrain) and String(ground.Attribution).contains("OpenStreetMap"), "%s: ground loads with its credits" % card.title)
		var field: RefCounted = drive.ObstacleFieldScript.new()
		var dressing := CircuitDressing.new()
		var scene: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DataPath.at(cc.scene)))
		var houses: Node3D = drive.CircuitBuildingsScript.new()
		houses.Build(scene, ground, field)
		dressing.build(t, field, ground, houses, scene)
		_check(houses.Buildings == (scene.buildings as Array).size() and houses.Buildings > 8, "%s: %d buildings, %d of them stands, %d bridges, %d marshal posts" % [card.title, houses.Buildings, houses.Stands, dressing.bridges, dressing.posts])
		_surroundings_clear(t, ground, String(card.title))
		_check((dressing.solids > 300) == (id != "uk_dunsfold"), "%s: %d barrier pieces, %d corner boards" % [card.title, dressing.solids, dressing.boards])
		dressing.free()
		houses.free()
		var log_path := "user://time_trials_selftest_%s.json" % id
		SaveStore.remove(log_path)
		var course := Courses.for_circuit(id)
		_autopilot_lap(cc, String(card.title), 45.0, field, 1, course.id, log_path)
		_lap_saved(course, log_path)
		if id == "uk_knockhill":
			_short_cut(t, course, log_path)
		SaveStore.remove(log_path)
		if id == "uk_goodwood":
			_ram_barrier(cc, t, field)
		if id == "uk_brands_hatch":
			_gravel_trap(cc, t, ground)
		if id == "uk_cadwell":                          # few woods: quick
			var sc := CircuitScenery.new()
			sc.build_circuit(ground, scene, null)
			_check(sc.tree_count > 500 and sc.hedge_count > 20, "%s: %d trees, %d bushes, %d hedge pieces" % [card.title, sc.tree_count, sc.bush_count, sc.hedge_count])
			sc.free()
		ground.free()


## The lap just driven is in the log, with its splits, under the circuit's name.
func _lap_saved(course: Dictionary, log_path: String) -> void:
	var laps := TimeTrial.laps(course.id, log_path)
	var l: Dictionary = laps[0] if laps.size() == 1 else {}
	var sum := 0.0
	for x: float in l.get("sector_times_s", []):
		sum += x
	_check(not l.is_empty() and l.valid and (l.sector_times_s as Array).size() == 3 and absf(sum - float(l.lap_time_s)) < 0.01
		and is_equal_approx(float(TimeTrial.best_times(log_path).get(course.id, 0.0)), float(l.lap_time_s)) and Courses.title(course.id) == course.title
		and Courses.title(Conditions.course_key(course.id, "rain")) == String(course.title) + ", rain",
		"%s: the lap is saved with its three splits (%s)" % [course.title, l.get("lap_time_s", "nothing saved")])


## A lap that leaves the circuit altogether for 100 m is saved as invalid, its clock never stops, and the next lap counts again.
func _short_cut(t: TrackGeometry, course: Dictionary, log_path: String) -> void:
	SaveStore.remove(log_path)
	var lt := LapTimer.new(t)
	var trial := TimeTrial.new(lt, course.id, log_path)
	trial.always = true
	lt.reset(t.points[t.size() - 6])
	trial.on_reset()
	var ticks := 0
	for lap in 3:
		for i in t.size():
			var s := t.s_values[i]
			if lap == 0 and i < t.size() - 6:
				continue
			lt.step(0.02, t.points[i] + t.left_normal(i) * (25.0 if lap == 1 and s > 600.0 and s < 700.0 else 0.0))
			trial.observe(0.02)
			ticks += 1 if lap == 1 else 0
	lt.step(0.02, t.points[0])
	trial.observe(0.02)
	var laps := TimeTrial.laps(course.id, log_path)
	_check(laps.size() == 2 and not laps[0].valid and laps[0].invalid_reason == "off_track" and laps[1].valid and absf(float(laps[0].lap_time_s) - ticks * 0.02) < 0.05,
		"%s: a lap across the grass is saved as invalid, the next one counts" % course.title)


## The drawn land never shows through the road.
func _surroundings_clear(t: TrackGeometry, ground: Node3D, title: String) -> void:
	var poking := 0
	for i in range(0, t.size(), 3):
		for f: float in [-0.9, -0.45, 0.0, 0.45, 0.9]:
			var p := t.points[i] + t.left_normal(i) * f * t.half_width_left[i]
			if float(ground.FieldHeightAt(p)) > p.y + 0.01:
				poking += 1
	_check(poking == 0, "%s: the land stays under the road (%d spots above it)" % [title, poking])


## Brands Hatch, a gravel trap and a stretch of grass: the sim has the same ground there as the picture.
func _gravel_trap(cc: Dictionary, t: TrackGeometry, ground: Node3D) -> void:
	var lost := {}
	var s2: Node = drive.SimAdapter.new()
	s2.Setup()
	s2.UseRoad(cc.csv)
	for i in t.size():
		for sign_: float in [1.0, -1.0]:
			var p := t.points[i] + t.left_normal(i) * sign_ * (t.half_width_left[i] + 11.0)
			var what := "gravel" if ground.GroundKindAt(p) == 2 else "grass"
			if lost.has(what) or ground.GroundKindAt(p + t.tangents[i] * 12.0) != ground.GroundKindAt(p) or (what == "grass" and ground.GroundKindAt(p) != 0):
				continue
			s2.ResetCar(p, atan2(-t.tangents[i].x, -t.tangents[i].z))
			var c := VehicleControls.new()
			for k in 60:
				s2.StepTick(c, 0)
			lost[what] = String(s2.WheelSurfaceNames()[2])
	_check(lost.get("gravel", "") == "gravel" and lost.get("grass", "") == "grass", "gravel traps are gravel for the car too, grass is grass %s" % [lost])
	s2.free()


## Full throttle straight at the barrier beside the start line: the car must not get past it.
func _ram_barrier(cc: Dictionary, t: TrackGeometry, field: RefCounted) -> void:
	var s2: Node = drive.SimAdapter.new()
	s2.Setup()
	s2.UseRoad(cc.csv)
	s2.Obstacles = field
	var out := t.left_normal(20)
	var off := t.half_width_left[20] + float((t.meta.barrier_left_m as Array)[10])
	s2.ResetCar(t.points[20], atan2(-out.x, -out.z))
	var c := VehicleControls.new()
	c.throttle = 1.0
	var st := VehicleState.new()
	var far := 0.0
	for k in 240 * 5:
		s2.StepTick(c, 0)
		s2.FillState(st)
		far = maxf(far, (st.position - t.points[20]).dot(out))
	_check(s2.ObstacleContactTicks > 0 and far < off, "barrier: driven into flat out, the car's middle stops %.1f m short of it" % (off - far))
	s2.free()
