class_name DriveSelftestCircuits
extends DriveSelftestVale
## Self-test part "uk" (or a third of it: uk1, uk2, uk3): every sketched British circuit loads, is laid out as its file says and can be lapped by the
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
		ground.free()
		var field: RefCounted = drive.ObstacleFieldScript.new()
		var dressing := CircuitDressing.new()
		dressing.build(t, field)
		_check((dressing.solids > 300) == (id != "uk_dunsfold"), "%s: %d barrier pieces, %d corner boards" % [card.title, dressing.solids, dressing.boards])
		dressing.free()
		_autopilot_lap(cc, String(card.title), 45.0, field, 1)
		if id == "uk_goodwood":
			_ram_barrier(cc, t, field)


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
