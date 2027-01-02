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
	_check(UkCircuits.british_ids().size() == 14, "British circuits: 14 in the list (%d)" % UkCircuits.british_ids().size())
	var third := int(part().trim_prefix("uk"))              # 0 = all
	for k in UkCircuits.british_ids().size():
		if third > 0 and k % 3 != third - 1:
			continue
		var id := UkCircuits.british_ids()[k]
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
		_check(ground.Build(cc.terrain) and String(ground.Attribution).contains("OpenStreetMap" if id != "uk_brooklands" else "published dimensions"), "%s: ground loads with its credits" % card.title)
		var field: RefCounted = drive.ObstacleFieldScript.new()
		var dressing := CircuitDressing.new()
		var scene: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DataPath.at(cc.scene)))
		var houses: Node3D = drive.CircuitBuildingsScript.new()
		houses.Build(scene, ground, field)
		dressing.build(t, field, ground, houses, scene)
		_check(houses.Buildings == (scene.buildings as Array).size() and houses.Buildings > 8, "%s: %d buildings, %d of them stands, %d bridges, %d marshal posts" % [card.title, houses.Buildings, houses.Stands, dressing.bridges, dressing.posts])
		_surroundings_clear(t, ground, String(card.title))
		_check((dressing.solids > 300) == (id != "uk_dunsfold"), "%s: %d barrier pieces, %d corner boards" % [card.title, dressing.solids, dressing.boards])
		_check(dressing.props.vehicles > 60 and dressing.props.spectators > (500 if id != "uk_dunsfold" else -1), "%s: %d spectators, %d parked vehicles and tents, %d trade boards, %d flags" % [
			card.title, dressing.props.spectators, dressing.props.vehicles, dressing.props.boards, dressing.props.flags])
		dressing.free()
		houses.free()
		_through_the_pits(cc, t, field, String(card.title))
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
	var under := {}
	for q: Dictionary in t.meta.get("sections", []):
		for i in range(int(q.from_i), int(q.to_i)):
			under[i % t.size()] = q.kind
	for i in range(0, t.size(), 1 if t.meta.has("city") else 3):
		for f: float in [-0.9, -0.45, 0.0, 0.45, 0.9]:
			var p := t.at(i, f * t.half_width_left[i])
			if String(under.get(i, "grade")) == "tunnel" or ground.HoleAt(p):     # a street circuit's own tunnel or cutting: the ground is overhead or cut out
				continue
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


## In at the entry, a stop in the middle box, out at the end: on tarmac all the way, nothing touched, the lap counts as a pit lap.
func _through_the_pits(cc: Dictionary, t: TrackGeometry, field: RefCounted, title: String) -> void:
	var pit := PitLane.of(t)
	if pit == null:
		_check(false, title + ": has a pit lane")
		return
	var s2: Node = drive.SimAdapter.new()
	s2.Setup()
	s2.UseRoad(cc.csv)
	s2.Obstacles = field
	s2.FitTank("cup", 0.0, 1.0)
	s2.SetFuel(5.0)
	var lt := LapTimer.new(t)
	lt.pit = pit
	var st := VehicleState.new()
	s2.ResetCar(pit.point(0, 0.0), atan2(-pit.forward(0).x, -pit.forward(0).z))
	s2.FillState(st)
	lt.reset(st.position)
	var c := VehicleControls.new()
	var stop_k := pit.k_of_s(float(pit.boxes[pit.boxes.size() / 2]))
	var stopped := false
	var off := 0
	var left := 0
	var shifted := 0
	var touched_at := -1
	var pitted := false
	var k := 0
	var ds := t.length / t.size()
	var ticks := 0
	while k < pit.size() - 8 and ticks < 240 * 100:
		ticks += 1
		k = maxi(pit.k_at(lt.index), 0)
		var ahead := mini(k + 5, pit.size() - 1)
		var into := smoothstep(28.0, 14.0, absf((stop_k - ahead) * ds))           # swing into the working lane and out again
		var to := pit.point(ahead, lerpf(pit.mid(ahead), pit.box_offset(ahead), into)) - st.position
		var fwd := -Basis(st.orientation).z
		c.steering = clampf(Vector2(fwd.x, fwd.z).angle_to(Vector2(to.x, to.z)) * 2.2, -1.0, 1.0)
		var gap := (stop_k - k) * ds
		var want := 14.0 if stopped or gap < -4.0 else minf(14.0, sqrt(maxf(2.0 * 3.0 * (gap - 1.0), 0.0)))
		c.throttle = clampf((want - st.speed) * 0.3, 0.0, 0.6)
		c.brake = clampf((st.speed - want) * 0.25, 0.0, 0.8)
		if not stopped and st.speed < 0.3 and pit.box_of(st.position, lt.index) >= 0 and absf(gap) < 6.0:
			stopped = true
			s2.SetFuel(minf(s2.FuelL + 10.0, s2.FuelTankL))
		s2.StepTick(c, 1 if st.gear < 2 and st.speed > 9.0 and ticks - shifted > 200 else 0)
		if st.gear < 2 and st.speed > 9.0 and ticks - shifted > 200:
			shifted = ticks
		s2.FillState(st)
		lt.step(1.0 / 240.0, st.position)
		pitted = pitted or lt.pitted                   # the clock forgets it on crossing the line, which some lanes do
		if not lt.near_track:
			left += 1
		if ticks % 24 == 0 and "grass" in s2.WheelSurfaceNames():
			off += 1
		if s2.ObstacleContactTicks > 0 and touched_at < 0:
			touched_at = k
			print("  first touch at %s: k %d/%d lat %.1f mid %.1f box %.1f v %.1f pos %s" % [title, k, pit.size(), pit.side * t.lateral_offset(st.position, lt.index), pit.mid(k), pit.box_offset(k), st.speed, field.Near(st.position, 4.0)])
	_check(k >= pit.size() - 8 and stopped and left == 0 and s2.ObstacleContactTicks == 0 and off < 6 and pitted and s2.FuelL > 14.5,
		"%s: in, a stop in box %d of %d, and out of the pits in %.0f s (reached %d/%d, stopped %s, touched %d, on grass %d, fuel %.1f L)" % [
			title, pit.boxes.size() / 2 + 1, pit.boxes.size(), ticks / 240.0, k, pit.size(), stopped, s2.ObstacleContactTicks, off, s2.FuelL])
	s2.free()


## Self-test part "street" (or "street:london"): every street circuit loads with its city, its land stays off the road, its walls stop a car, and
## the autopilot laps it without touching them.
func _selftest_street() -> void:
	var only := part().trim_prefix("street").trim_prefix(":")
	for id in UkCircuits.street_ids():
		if only != "" and id != "st_" + only:
			continue
		var cc := UkCircuits.circuit(id)
		var title := String(UkCircuits.card(id).title)
		var t := TrackGeometry.load_files(cc.csv, cc.json)
		if not t.is_valid():
			_check(false, "%s: loads (%s)" % [id, ", ".join(t.problems)])
			continue
		_check(absf(t.length / float(t.meta.published_length_m) - 1.0) < 0.05 and t.points[0].distance_to(t.points[t.size() - 1]) < 3.0, "%s: a closed loop of %.0f m" % [title, t.length])
		var ground: Node3D = drive.TerrainBuilderScript.new()
		_check(ground.Build(cc.terrain) and String(ground.Attribution).contains("OpenStreetMap"), "%s: ground loads with its credits" % title)
		var field: RefCounted = drive.ObstacleFieldScript.new()
		var scene: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DataPath.at(cc.scene)))
		var houses: Node3D = drive.CityBuildingsScript.new()
		houses.Build(scene, ground, field)
		var dressing := CityDressing.new()
		dressing.build(t, field, ground, houses, scene)
		_check(houses.Buildings == (scene.buildings as Array).size() and dressing.solids > 1500 and dressing.lamps > 60 and houses.LampPoints.size() >= dressing.lamps,
			"%s: %d buildings, %d wall pieces, %d lamps, %d spectators, %.0f m of tunnel" % [title, houses.Buildings, dressing.solids, dressing.lamps, dressing.people, dressing.works.tunnel_m])
		_surroundings_clear(t, ground, title)
		_pit_lane_clear(t, field, ground, title)
		dressing.free()
		houses.free()
		var log_path := "user://time_trials_selftest_%s.json" % id
		SaveStore.remove(log_path)
		var course := Courses.for_circuit(id)
		_autopilot_lap(cc, title, 45.0, field, 1, course.id, log_path)
		_lap_saved(course, log_path)
		SaveStore.remove(log_path)
		_ram_barrier(cc, t, field)
		ground.free()


## A kart track's pit lane: nothing solid in it from end to end, and it is tarmac.
func _pit_lane_clear(t: TrackGeometry, field: RefCounted, ground: Node3D, title: String) -> void:
	var pts: Array = (t.meta.get("lane", {}) as Dictionary).get("points", [])
	if pts.is_empty():
		return
	var blocked := 0
	var grass := 0
	var step := 0.0               ## [m] most the drawn ground lies below where the physics drives, away from the verge
	for q: Array in pts:
		var p := Vector3(-float(q[1]), 0, -float(q[0]))
		p.y = float(ground.FieldHeightAt(p))
		if (field.PushOut(p, 0.9) as Vector3).distance_to(p) > 0.05:
			blocked += 1
		if int(ground.FieldSurfaceAt(p)) != 0:
			grass += 1
		var i := t.nearest_index(p, -1)
		var lat := t.lateral_offset(p, i)
		var verge: Array = t.meta.get("verge_left_m" if lat > 0.0 else "verge_right_m", [])
		if absf(lat) - t.half_width_left[i] > float(verge[(i / int(t.meta.barrier_every)) % verge.size()]) + 0.6:
			step = maxf(step, absf(t.at(i, lat).y - p.y))
	_check(blocked == 0 and grass == 0 and step < 0.25, "%s: the pit lane is clear, tarmac and level (%d points, %d blocked, %d on grass, off by %.2f m)" % [title, pts.size(), blocked, grass, step])


## Self-test part "karts": every kart track loads with its surroundings, its land and things stay off the road, its tyre walls stop a car, and a lap can be driven.
func _selftest_karts() -> void:
	_check(not UkCircuits.kart_ids().is_empty(), "kart tracks: %d in the list" % UkCircuits.kart_ids().size())
	for id in UkCircuits.kart_ids():
		var cc := UkCircuits.circuit(id)
		var title := String(UkCircuits.card(id).title)
		var t := TrackGeometry.load_files(cc.csv, cc.json)
		if not t.is_valid():
			_check(false, "%s: loads (%s)" % [id, ", ".join(t.problems)])
			continue
		_check(t.points[0].distance_to(t.points[t.size() - 1]) < 3.0, "%s: a closed loop of %.0f m" % [title, t.length])
		var ground: Node3D = drive.TerrainBuilderScript.new()
		_check(ground.Build(cc.terrain) and String(ground.Attribution).contains("OpenStreetMap"), "%s: ground loads with its credits" % title)
		var field: RefCounted = drive.ObstacleFieldScript.new()
		var scene: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DataPath.at(cc.scene)))
		var houses: Node3D = drive.CircuitBuildingsScript.new()
		houses.Build(scene, ground, field)
		var dressing := KartDressing.new()
		dressing.build(t, field, ground, houses, scene)
		_check(dressing.solids > 300 and dressing.rails > 0, "%s: %d tyre wall pieces, %d buildings, %d railway tracks, %d masts" % [title, dressing.solids, houses.Buildings, dressing.rails, dressing.masts])
		_surroundings_clear(t, ground, title)
		_pit_lane_clear(t, field, ground, title)
		dressing.free()
		houses.free()
		var log_path := "user://time_trials_selftest_%s.json" % id
		SaveStore.remove(log_path)
		var course := Courses.for_circuit(id)
		_autopilot_lap(cc, title, 45.0, field, 1, course.id, log_path)
		_lap_saved(course, log_path)
		SaveStore.remove(log_path)
		_ram_barrier(cc, t, field)
		ground.free()
