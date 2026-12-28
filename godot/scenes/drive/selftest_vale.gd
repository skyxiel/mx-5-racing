class_name DriveSelftestVale
extends DriveSelftestRally
## Self-test: Vale world, triggers, scenery, obstacle contact, surfaces, autopilot laps.


# ------------------------------------------------------------ Vale self-test --

## Vale Proving Ground, headless: the world builds, triggers fire, and autopilot laps of
## the bowl (lane 3) and of the time-trial course run on the sim's drive surface with no
## NaN, no wheel on grass, sim/mesh height within 0.1 m; the timing gates log a lap.
func _selftest_vale(with_rally: bool) -> void:
	var vc: Dictionary = drive.CIRCUITS.vale
	var w: Node3D = drive.ValeWorldScript.new()
	drive.add_child(w)
	var t0 := Time.get_ticks_msec()
	var ok: bool = w.Build(vc.world)
	_check(ok, "Vale: world builds (%d ms) %s" % [Time.get_ticks_msec() - t0, w.LoadError])
	if not ok:
		return
	_check(w.RoadCount >= 168, "Vale: %d road meshes (173 roads; the 3 bowl pieces are one annulus), %d triangles (terrain near LOD %d)" % [w.RoadCount, w.TriangleCount, w.TerrainTriangleCount])
	var garage_hits := [0]
	var box_hits := [0]
	w.GarageEntered.connect(func() -> void: garage_hits[0] += 1)
	w.TimeTrialStartEntered.connect(func() -> void: box_hits[0] += 1)
	w.UpdateTriggers(w.SpawnGarage()[0])
	w.UpdateTriggers(w.GarageBayCentre())
	w.UpdateTriggers(w.SpawnGarage()[0])
	w.UpdateTriggers(w.StartBoxCentre())
	_check(garage_hits[0] == 1 and not w.InGarageBay, "Vale: garage bay trigger fires once on entry (%d)" % garage_hits[0])
	_check(box_hits[0] == 1, "Vale: time-trial start box trigger fires (%d)" % box_hits[0])
	var s2: Node = drive.SimAdapter.new()
	ok = s2.Setup() and s2.UseHeightfield(w.GroundJson)
	_check(ok, "Vale: sim drive surface loads %s" % w.GroundJson)
	if not ok:
		s2.free()
		return
	_check(s2.FieldSurfaceAt(w.SpawnGarage()[0]) == 3, "Vale: garage spawn is on the concrete apron")
	_check(s2.FieldSurfaceAt(w.SpawnCarPark()[0]) == 0, "Vale: car park spawn is on asphalt")
	_check(s2.SurfacesActive, "Vale: per-wheel ground surfaces from the surface map are active (dirt-physics hook)")
	# Menus/QoL on Vale: road data for reset/teleport/minimap; teleport targets on drivable ground; scenery on grass.
	var rd := ValeRoads.load_world(w.WorldData())
	_check((w.WorldData().get("unreachable_road_groups", ["missing"]) as Array).is_empty(), "Vale: every road can be driven to")
	_check(rd.ids.size() == 173, "Vale: road centre lines for reset/teleport/minimap (%d roads)" % rd.ids.size())
	var gs: Vector3 = w.SpawnGarage()[0]
	var nr := rd.nearest(gs + Vector3(25, 0, 0), Vector3.FORWARD, s2)
	_check(not nr.is_empty() and nr.dist < 60.0 and s2.FieldSurfaceAt(nr.pos) != 1, "Vale: reset finds the nearest road (%s, %.1f m away, surface %d)" % [nr.get("road"), nr.get("dist", -1.0), s2.FieldSurfaceAt(nr.get("pos", gs))])
	var bad := PackedStringArray()
	var routes: Dictionary = w.WorldData().get("routes", {})
	for rid: String in routes:
		var first: Array = (routes[rid].roads as Array)[0]
		var stp := rd.road_start(String(first[0]), String(first[1]))
		if stp.is_empty() or s2.FieldSurfaceAt(stp.pos) == 1:
			bad.append(rid)
	_check(bad.is_empty(), "Vale: all %d route teleports land on a road %s" % [routes.size(), bad])
	var t_sc := Time.get_ticks_msec()
	var sc := ValeScenery.new()
	drive.add_child(sc)
	sc.build(rd, s2, w.WorldData(), w.Obstacles, w)
	var on_road := 0
	for mi in sc.get_children() + sc.nature.get_children():
		if mi.name == &"Grass" or not mi is MultiMeshInstance3D:
			continue   # grass is placed in the shader from the grass mask; ponds are plain meshes
		var mm: MultiMesh = (mi as MultiMeshInstance3D).multimesh
		for k in mm.instance_count:
			if s2.FieldSurfaceAt(mm.get_instance_transform(k).origin) != 1:
				on_road += 1
	_check(sc.tree_count > 500 and sc.bush_count > 1000 and on_road == 0, "Vale scenery: %d trees, %d bushes, %d hedge segments, %d chunks, none on a road surface (%d), %d ms" % [sc.tree_count, sc.bush_count, sc.hedge_count, sc.draw_items, on_road, Time.get_ticks_msec() - t_sc])
	_selftest_nature(sc.nature, s2)
	var obs: RefCounted = w.Obstacles
	_check(obs.Count > 1000, "Vale obstacles: garage, sheds, trunks and hedges in the contact field (%d shapes)" % obs.Count)
	sc.queue_free()
	_selftest_obstacles(s2, w)
	_selftest_no_clipping(s2, w)
	_selftest_every_car_hits_walls(w)
	_selftest_surfaces(s2)
	if with_rally:
		_selftest_rally(s2, w)
	# Bowl: lane 3 circle, anticlockwise.
	var bowl_pts := PackedVector3Array()
	for k in 1440:
		var a := TAU * k / 1440.0 - PI / 2.0
		var gp := Vector3(-511.0 * sin(a), 0.0, -511.0 * cos(a))
		gp.y = s2.FieldHeightAt(gp)
		bowl_pts.append(gp)
	var sp: Array = w.SpawnBowl()
	var r := _autopilot_path(s2, w, bowl_pts, sp[0], sp[1], 26.8, null, null, 1.0)
	print("INFO  Vale bowl autopilot: %s" % r)
	_check(r.finite, "Vale bowl: no NaN/Inf")
	_check(r.loops >= 1, "Vale bowl: a full lap of lane 3 at ~60 mph (%.1f s, top %.1f m/s)" % [r.time, r.top])
	_check(r.off == 0, "Vale bowl: no wheel on grass (%d ticks)" % r.off)
	_check(r.dh < 0.1 and r.dh_n > 0, "Vale bowl: max |sim height - road mesh| at the wheels %.3f m (< 0.1, incl. display lift; %d samples)" % [r.dh, r.dh_n])
	# Time trial: start box -> line -> one full timed lap, logged to a self-test file.
	var t := TrackGeometry.load_files(vc.csv, vc.json)
	var lt := LapTimer.new(t)
	var log_path := "user://time_trials_selftest.json"
	if FileAccess.file_exists(log_path):
		SaveStore.remove(log_path)
	var trial := TimeTrial.new(lt, Courses.TIME_TRIAL.id, log_path)
	sp = w.SpawnTimeTrial()
	trial.arm()
	r = _autopilot_path(s2, w, t.points, sp[0], sp[1], 18.0, lt, trial, 5.0)
	print("INFO  Vale time-trial autopilot: %s" % r)
	_check(r.finite, "Vale time trial: no NaN/Inf")
	_check(r.off == 0, "Vale time trial: no wheel on grass (%d ticks)" % r.off)
	_check(r.dh < 0.1 and r.dh_n > 0, "Vale time trial: max |sim height - road mesh| at the wheels %.3f m (< 0.1; %d samples)" % [r.dh, r.dh_n])
	var laps: Array = TimeTrial.laps(Courses.TIME_TRIAL.id, log_path)
	_check(laps.size() >= 1, "Vale time trial: timing gates logged %d lap(s) to %s" % [laps.size(), log_path])
	if laps.size() >= 1:
		var l: Dictionary = laps[0]
		var sum := 0.0
		for x: float in l.sector_times_s:
			sum += x
		_check(l.valid and (l.sector_times_s as Array).size() == 3 and absf(sum - float(l.lap_time_s)) < 0.01,
			"Vale time trial: lap %.2f s valid=%s, 3 sectors %s sum to the lap" % [l.lap_time_s, l.valid, l.sector_times_s])
		_check(not TimeTrial.best_lap(Courses.TIME_TRIAL.id, log_path).is_empty() and TimeTrial.best_sectors(Courses.TIME_TRIAL.id, log_path).size() == 3,
			"Vale time trial: read API best_lap / best_sectors")
	trial.on_reset()
	s2.free()
	w.queue_free()


## Ponds, flowers and the rest (ADR-075): all there, and no water on or beside a road.
func _selftest_nature(n: NatureFeatures, s2: Node) -> void:
	var hard := 0
	var most := 0.0
	for pond in n._ponds:
		for c: Vector2i in pond.cells:
			var p := NatureFeatures._at(c)
			most = maxf(most, float(pond.level) - float(s2.FieldHeightAt(p)))
			if not ValeScenery._grass(s2, p, 6.0):
				hard += 1
	_check(n.pond_count >= 10 and hard == 0 and most < 0.9, "Vale nature: %d ponds, %d cells near a road, deepest %.2f m" % [n.pond_count, hard, most])
	_check(n.flower_count > 5000 and n.fern_count > 2000 and n.big_count > 500 and n.solids > 500 and n.draw_items < 2500,
		"Vale nature: %d flower patches, %d ferns, %d trees, rocks and logs, %d of them solid, %d multimeshes" % [n.flower_count, n.fern_count, n.big_count, n.solids, n.draw_items])


## Pure-pursuit autopilot along a closed Godot-frame polyline on the sim.
## Speed limited by curvature ahead (a_lat 5 m/s^2) and v_max. Stops after one loop
## (no timer) or when the time trial has logged a lap. Returns a summary dictionary.
## Ground surfaces (ADR-033, dirt-physics hook): a dirt trail reads dirt and lower grip; asphalt runs are
## bit-identical with the surface layer on and off (Vale bowl and the custom circuit road).
## Car-obstacle contact (KL-044, Godot-side impulse): full throttle from the garage spawn into a wall and
## into a tree placed ahead; the car's plan rectangle must not pass the obstacle and must come to rest.
func _selftest_obstacles(s2: Node, w: Node) -> void:
	var sp: Array = w.SpawnGarage()
	var yaw: float = sp[1]
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var side := Vector3(fwd.z, 0.0, -fwd.x)
	var half_len := 3.915 / 2.0
	for case in [["wall", 0.0], ["tree", 0.4]]:
		var field := drive.ObstacleFieldScript.new()
		var target: Vector3 = sp[0] + fwd * 14.0 + side * float(case[1])
		if case[0] == "wall":
			field.AddBox(target, yaw + PI / 2.0, 6.0, 0.5)    # 12 m wide, 1 m thick, across the path
		else:
			field.AddTree(target, 1.0)
		s2.Obstacles = field
		s2.ResetCar(sp[0], yaw)
		var c := VehicleControls.new()
		var st := VehicleState.new()
		var reach := -1e9
		for k in 240 * 6:
			var touched: bool = s2.ObstacleContactTicks > 0   # full throttle until the impact, then brake
			c.throttle = 0.0 if touched else 1.0
			c.brake = 0.8 if touched else 0.0
			s2.StepTick(c, 0)
			s2.FillState(st)
			reach = maxf(reach, (st.position - target).dot(fwd) + half_len)
		var face := -0.5 if case[0] == "wall" else -0.3
		_check(s2.ObstacleContactTicks > 0 and reach < face + 0.1 and st.speed < 1.0 and s2.StateFinite(),
			"obstacle contact (%s): impact %.1f m/s, car front reached %.2f m (face at %.2f), end speed %.2f m/s, %d contact ticks" % [
				case[0], s2.ObstacleMaxImpactMs, reach, face, st.speed, s2.ObstacleContactTicks])
	s2.Obstacles = null


## What is drawn does not sink into what it touches (ADR-079): the MX-5's nose and mirrors stop at a wall, its tyres stand on the
## drawn road, and its nose stays out of a bank it is driven into.
func _selftest_no_clipping(s2: Node, w: Node) -> void:
	var car := Mx5Car.new()
	drive.add_child(car)
	car.configure_from_sim(s2)
	car.give_shape(s2)
	var shape := car.body_shape()
	_check_body_shape(car, shape)
	var st := VehicleState.new()
	var c := VehicleControls.new()
	var sp: Array = w.SpawnGarage()
	for case: Array in [["nose", 0.0, shape.front], ["tail", PI, shape.rear], ["mirror", PI / 2.0, shape.mirrors.x]]:
		var yaw: float = sp[1]
		var to := Vector3(-sin(yaw), 0.0, -cos(yaw))
		var field := drive.ObstacleFieldScript.new()
		field.AddWall(sp[0] + to * 4.0, yaw + PI / 2.0, 6.0, 0.5)
		s2.Obstacles = field
		s2.ResetCar(sp[0] + to * (3.5 - case[2] + 0.2), yaw + case[1])        # 20 cm in already: pushed out again
		for k in 24:
			s2.StepTick(c, 0)
		s2.FillState(st)
		var gap: float = 3.5 - (st.position - sp[0]).dot(to) - case[2]
		_check(gap > -0.01 and gap < 0.1, "no clipping: the drawn %s ends %.0f mm short of a wall" % [case[0], gap * 1000.0])
	s2.Obstacles = null
	sp = w.SpawnTimeTrial()
	s2.ResetCar(sp[0], sp[1])
	for k in 240:
		s2.StepTick(c, 0)
	s2.FillState(st)
	for k in 4:
		car.road_lift[k] = w.DrawnLift(Transform3D(Basis(st.orientation), st.position) * car.corner_point(k))
	car.apply_state(st)
	var worst := 0.0
	for k in 4:
		var at := car.wheel_centre_global(k)
		worst = maxf(worst, absf(at.y - car.wheel_radius - w.MeshHeightAt(at)))
	_check(worst < 0.01, "no clipping: tyres stand on the drawn course within %.1f mm (%.0f mm above the physics ground)" % [worst * 1000.0, car.road_lift[0] * 1000.0])
	# Across country at a few places: with the underside solid it does not go deep.
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var deep := 0.0
	var ticks := 0
	var finite := true
	for run in 20:
		var p := Vector3(rng.randf_range(-900, 900), 0, rng.randf_range(-900, 900))
		p.y = s2.FieldHeightAt(p)
		s2.ResetCar(p, rng.randf() * TAU)
		c.throttle = 0.6
		for k in 240 * 8:
			s2.StepTick(c, 1 if k == 500 else 0)
			if k < 60 or k % 8 != 0:                       # put down on a slope it may start in the ground
				continue
			s2.FillState(st)
			var body := Transform3D(Basis(st.orientation), st.position)
			for q: Vector3 in shape.under:
				var g := body * q
				deep = maxf(deep, s2.FieldHeightAt(g) - g.y)
		ticks += s2.BodyGroundTicks
		finite = finite and s2.StateFinite()
	_check(finite and ticks > 0 and deep < 0.06, "no clipping: 20 drives over rough land, the body goes %.0f mm into the ground at most (%d ticks of contact)" % [deep * 1000.0, ticks])
	s2.UseBody("config/vehicle/mx5_cup_2026.json")
	car.free()


## Every ready-made car stops at a wall and has a solid underside, whatever its database leaves out.
func _selftest_every_car_hits_walls(w: Node) -> void:
	var s2: Node = drive.SimAdapter.new()
	s2.Setup()
	s2.UseHeightfield(w.GroundJson)
	var sp: Array = w.SpawnGarage()
	var yaw: float = sp[1]
	var to := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var st := VehicleState.new()
	var c := VehicleControls.new()
	for id: String in ["cup_spec", "road_stock", "drift_starter", "rally_road", "rally_car_turbo", "seven_stock"]:
		var err := String(Game.garage.ApplyTo(s2, Game.garage.Preset(id)))
		var car := Mx5Car.new()
		drive.add_child(car)
		car.configure_from_sim(s2)
		car.give_shape(s2)
		var front: float = car.body_shape().front
		var field := drive.ObstacleFieldScript.new()
		field.AddWall(sp[0] + to * 4.0, yaw + PI / 2.0, 6.0, 0.5)
		s2.Obstacles = field
		s2.ResetCar(sp[0] + to * (3.5 - front + 0.2), yaw)
		for k in 24:
			s2.StepTick(c, 0)
		s2.FillState(st)
		var gap: float = 3.5 - (st.position - sp[0]).dot(to) - front
		_check(err == "" and gap > -0.01 and gap < 0.1 and s2.ObstacleContactTicks > 0, "no clipping: %s stops at a wall (%.0f mm short) %s" % [id, gap * 1000.0, err])
		car.free()
	s2.free()


## The written sizes in body_shape() still belong to the mesh: a new body needs new ones.
func _check_body_shape(car: Mx5Car, shape: Dictionary) -> void:
	var low := INF
	var wide := 0.0
	var over_mirrors := 0.0
	var inv := car.global_transform.affine_inverse()
	for mi: MeshInstance3D in car.find_children("*", "MeshInstance3D", true, false):
		if not mi.is_visible_in_tree() or String(car.get_path_to(mi)).begins_with("Wheel"):
			continue
		for k in mi.mesh.get_surface_count():
			for v: Vector3 in mi.mesh.surface_get_arrays(k)[Mesh.ARRAY_VERTEX]:
				var p := inv * (mi.global_transform * v)
				low = minf(low, p.y)
				over_mirrors = maxf(over_mirrors, absf(p.x))
				if p.y < 0.7:
					wide = maxf(wide, absf(p.x))
	var low_said := INF
	for p: Vector3 in shape.under:
		low_said = minf(low_said, p.y)
	_check(absf(low - low_said) < 0.015 and absf(wide - shape.half_width) < 0.015 and absf(over_mirrors - shape.mirrors.x) < 0.015,
		"no clipping: the contact shape fits the drawn body (lowest %.3f / %.3f m, half width %.3f / %.3f, mirrors %.3f / %.3f)" % [low_said, low, shape.half_width, wide, shape.mirrors.x, over_mirrors])


func _selftest_surfaces(s2: Node) -> void:
	# Scrubland Trails (R086, design surface "dirt"; no Vale road is tagged gravel in the design or OSM).
	var p := Vector3(722.65, 0.0, 23.36)          # ISO (-23.36, -722.65), heading -y
	p.y = s2.FieldHeightAt(p)
	_check(s2.FieldSurfaceAt(p) == 4, "surfaces: R086 Scrubland Trails is dirt in the surface map")
	var r := _open_loop(s2, p, -PI / 2.0, 480, 0.4, 0.0)
	var names: PackedStringArray = s2.WheelSurfaceNames()
	var mu: PackedFloat64Array = s2.WheelMuScale()
	var all_dirt := true
	for k in 4:
		all_dirt = all_dirt and names[k] == "dirt" and mu[k] < 0.95
	_check(r.finite and all_dirt, "surfaces: on the dirt trail every wheel reports dirt with lower grip (%s, mu scale %s)" % [names, mu])
	# Asphalt unchanged: same inputs with the layer on and off, Vale bowl lane 3 and the custom circuit.
	var b := Vector3(511.0, 0.0, 0.0)             # ISO (0, -511), heading +x
	b.y = s2.FieldHeightAt(b)
	var on := _open_loop(s2, b, 0.0, 720, 0.5, 0.0)
	var names_b: PackedStringArray = s2.WheelSurfaceNames()
	s2.SurfacesActive = false
	var off := _open_loop(s2, b, 0.0, 720, 0.5, 0.0)
	s2.SurfacesActive = true
	_check(on.pos == off.pos and on.v == off.v and Array(names_b).count("asphalt") == 4,
		"surfaces: 3 s on the Vale bowl (asphalt) identical with the layer on/off (%s vs %s)" % [on.pos, off.pos])
	var cc: Dictionary = drive.CIRCUITS.custom
	var s3: Node = drive.SimAdapter.new()
	if not (s3.Setup() and s3.UseRoad(cc.csv)):
		_check(false, "surfaces: custom circuit road loads")
		s3.free()
		return
	var t := TrackGeometry.load_files(cc.csv, cc.json)
	var i0 := 0
	var yaw := atan2(-t.tangents[i0].x, -t.tangents[i0].z)
	var on2 := _open_loop(s3, t.points[i0], yaw, 720, 0.5, 0.0)
	var names_c: PackedStringArray = s3.WheelSurfaceNames()
	s3.SurfacesActive = false
	var off2 := _open_loop(s3, t.points[i0], yaw, 720, 0.5, 0.0)
	_check(on2.pos == off2.pos and on2.v == off2.v and Array(names_c).count("asphalt") == 4,
		"surfaces: 3 s on the custom circuit (asphalt) identical with the layer on/off (%s vs %s)" % [on2.pos, off2.pos])
	s3.free()


## Fixed inputs from a reset: final position and speed (for repeatability comparisons).
func _open_loop(s2: Node, at: Vector3, yaw: float, ticks: int, throttle: float, steer: float) -> Dictionary:
	s2.ResetCar(at, yaw)
	var st := VehicleState.new()
	var c := VehicleControls.new()
	c.throttle = throttle
	c.steering = steer
	var finite := true
	for i in ticks:
		s2.StepTick(c, 0)
		if not s2.StateFinite():
			finite = false
			break
	s2.FillState(st)
	return {"pos": st.position, "v": st.speed, "finite": finite}


func _autopilot_path(s2: Node, w: Node3D, pts: PackedVector3Array, at: Vector3, yaw: float, v_max: float,
		lt: LapTimer, trial: TimeTrial, ds_hint: float) -> Dictionary:
	var n := pts.size()
	var seg := 0.0
	for i in n:
		seg += Vector2(pts[(i + 1) % n].x - pts[i].x, pts[(i + 1) % n].z - pts[i].z).length()
	var ds := seg / n
	var kappa := PackedFloat32Array()
	kappa.resize(n)
	for i in n:
		var a := Vector2(pts[i].x - pts[i - 1].x, pts[i].z - pts[i - 1].z).normalized()
		var b := Vector2(pts[(i + 1) % n].x - pts[i].x, pts[(i + 1) % n].z - pts[i].z).normalized()
		kappa[i] = absf(a.angle_to(b)) / ds
	s2.ResetCar(at, yaw)
	var st := VehicleState.new()
	s2.FillState(st)
	if lt != null:
		lt.reset(st.position)
	var c := VehicleControls.new()
	var wheelbase: float = s2.WheelbaseM
	var lock: float = s2.SteerLockRad
	var idx := 0
	var best_d := INF
	for i in n:
		var d := Vector2(pts[i].x - at.x, pts[i].z - at.z).length_squared()
		if d < best_d:
			best_d = d
			idx = i
	var start_idx := idx
	var travelled := 0
	var res := {"finite": true, "off": 0, "dh": 0.0, "dh_n": 0, "top": 0.0, "time": 0.0, "loops": 0, "ticks": 0}
	var dt := 1.0 / 240.0
	var ticks := 0
	while ticks < int(900.0 / dt):
		var prev := idx
		for k in range(0, 40):   # advance the nearest index (forward search)
			var j := (idx + 1) % n
			if Vector2(pts[j].x - st.position.x, pts[j].z - st.position.z).length() < Vector2(pts[idx].x - st.position.x, pts[idx].z - st.position.z).length():
				idx = j
			else:
				break
		travelled += (idx - prev + n) % n
		var v := st.speed
		var v_t := v_max
		var look := int((v * v / 8.0 + 20.0) / ds)
		for k in look:
			var j := (idx + k) % n
			v_t = minf(v_t, sqrt(sqrt(5.0 / maxf(kappa[j], 1e-4)) ** 2 + 8.0 * k * ds))
		c.throttle = clampf((v_t - v) * 0.5, 0.0, 1.0)
		c.brake = clampf((v - v_t) * 0.25, 0.0, 1.0)
		var ld := clampf(0.5 * v + 4.0, 5.0, 20.0)
		var target := pts[(idx + int(ld / ds)) % n]
		var to := target - st.position
		var fwd := -Basis(st.orientation).z
		var alpha := atan2(fwd.cross(to).y, fwd.dot(to))
		var delta := atan(2.0 * wheelbase * sin(alpha) / maxf(Vector2(to.x, to.z).length(), 1.0))
		c.steering = clampf(-delta / lock, -1.0, 1.0)
		var shift := 0
		if st.engine_rpm > 6500.0 and st.gear < 5:
			shift = 1
		elif st.engine_rpm < 2800.0 and st.gear > 1:
			shift = -1
		s2.StepTick(c, shift)
		s2.FillState(st)
		ticks += 1
		if not s2.StateFinite():
			res.finite = false
			break
		res.top = maxf(res.top, st.speed)
		var contacts: PackedVector3Array = s2.WheelContacts()
		var surf: PackedInt32Array = s2.WheelSurfaces()
		var off := false
		for k in 4:
			if surf[k] != 0:
				off = true
			var hm: float = w.MeshHeightAt(contacts[k])
			if not is_nan(hm):
				res.dh = maxf(res.dh, absf(contacts[k].y - hm))
				res.dh_n += 1
		if off:
			res.off += 1
		if lt != null:
			lt.step(dt, st.position)
			trial.observe(dt)
			if trial.recorded_laps >= 1:
				break
		elif travelled >= n:
			res.loops = 1
			break
	res.time = ticks * dt
	res.ticks = ticks
	return res
