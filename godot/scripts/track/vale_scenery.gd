class_name ValeScenery
extends Node3D
## Cheap roadside scenery for Vale: low-poly trees (round and conifer) and hedges,
## placed along the road data on grass only (checked on the sim's own surface map,
## so nothing lands on a road, the bowl, the pad or the time-trial course), drawn
## with MultiMesh in 600 m chunks with a visibility range. Trunks and hedges are
## added to the world's ObstacleField (car contact, KL-044) when one is given. Fixed seed, so the same every run.

const CHUNK := 600.0
const TREE_RANGE := 1500.0
const HEDGE_RANGE := 650.0
const TREE_STEP := 10                ## road samples (2 m) between tree candidates
const HEDGE_STEP := 3

var tree_count := 0
var hedge_count := 0
var draw_items := 0


func build(roads: ValeRoads, sim: Node, world: Dictionary, obstacles: RefCounted = null) -> void:
	if roads == null or sim == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261219
	var chunks := {}   ## Vector2i -> {round: Array[Transform3D], conifer: [...], hedge: [...], colours...}
	var gar: Dictionary = world.get("garage", {})
	var gc: Array = gar.get("centre_xy", [0, 0])
	var garage_g := Vector2(-float(gc[1]), -float(gc[0]))
	for id: String in roads.ids:
		var m: Dictionary = roads.meta.get(id, {})
		var group := String(m.get("group", ""))
		if group == "bowl":
			continue
		var a: PackedVector3Array = roads.pts[id]
		var w: PackedFloat32Array = roads.widths[id]
		if a.size() < 4:
			continue
		var hedges := group in ["town", "service"]
		for i in range(2, a.size() - 2):
			var t := a[i + 1] - a[i - 1]
			t.y = 0.0
			if t.length() < 0.01:
				continue
			t = t.normalized()
			var left := Vector3(-t.z, 0.0, t.x)
			if i % TREE_STEP == 0:
				for side: float in [-1.0, 1.0]:
					if rng.randf() < 0.35:
						continue
					var off := w[i] * 0.5 + (rng.randf_range(10.0, 22.0) if rng.randf() < 0.6 else rng.randf_range(24.0, 55.0))
					var p := a[i] + left * side * off + t * rng.randf_range(-6.0, 6.0)
					if not _grass(sim, p, left * side) or Vector2(p.x, p.z).distance_to(garage_g) < 70.0:
						continue
					p.y = sim.FieldHeightAt(p) - 0.1
					var roll := rng.randf()
					var kind := "conifer" if roll < 0.3 else ("round" if roll < 0.62 else ("poplar" if roll < 0.76 else ("birch" if roll < 0.88 else "bush")))
					var s := rng.randf_range(0.75, 1.35)
					var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.9, 1.2), s)), p)
					_add(chunks, p, kind, xf, Color.from_hsv(rng.randf_range(0.22, 0.32), rng.randf_range(0.5, 0.8), rng.randf_range(0.75, 1.1)))
					if obstacles != null and kind != "bush":
						obstacles.AddTree(p, s * (0.7 if kind == "birch" else 1.0))
			if hedges and i % HEDGE_STEP == 0:
				for side: float in [-1.0, 1.0]:
					var off2 := w[i] * 0.5 + 4.0
					var q := a[i] + left * side * off2
					if not _grass(sim, q, left * side, 1.5):
						continue
					q.y = sim.FieldHeightAt(q)
					var xf2 := Transform3D(Basis(Vector3.UP, atan2(-t.x, -t.z)), q)
					_add(chunks, q, "hedge", xf2, Color(1, 1, 1))
					if obstacles != null:
						obstacles.AddHedge(q, atan2(-t.x, -t.z), 3.15)
	var meshes := {"hedge": _hedge_mesh()}
	for k: String in ["round", "conifer", "poplar", "birch", "bush"]:
		meshes[k] = _tree_mesh(k)
	for key: Vector2i in chunks:
		var c: Dictionary = chunks[key]
		for kind: String in c:
			var list: Array = c[kind]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.mesh = meshes[kind]
			mm.instance_count = list.size()
			for k in list.size():
				mm.set_instance_transform(k, list[k][0])
				mm.set_instance_color(k, list[k][1])
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			mi.visibility_range_end = HEDGE_RANGE if kind == "hedge" else TREE_RANGE
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if kind == "hedge" else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			add_child(mi)
			draw_items += 1
			if kind == "hedge":
				hedge_count += list.size()
			else:
				tree_count += list.size()
	print("SCENERY %d trees, %d hedge segments, %d multimesh chunks" % [tree_count, hedge_count, draw_items])


## Grass at p and around it (not on or next to any road): the sim's surface map, id 1 = grass.
static func _grass(sim: Node, p: Vector3, out: Vector3, margin := 6.0) -> bool:
	for q: Vector3 in [p, p - out * margin, p + out * 3.0, p + Vector3(margin, 0, 0), p - Vector3(margin, 0, 0)]:
		if int(sim.FieldSurfaceAt(q)) != 1:
			return false
	return not is_nan(float(sim.FieldHeightAt(p)))


static func _add(chunks: Dictionary, p: Vector3, kind: String, xf: Transform3D, col: Color) -> void:
	var key := Vector2i(floori(p.x / CHUNK), floori(p.z / CHUNK))
	if not chunks.has(key):
		chunks[key] = {}
	var c: Dictionary = chunks[key]
	if not c.has(kind):
		c[kind] = []
	(c[kind] as Array).append([xf, col])


## One-surface tree per kind: trunk + crown blobs with vertex colours (the instance colour tints it). Several
## offset blobs / tiers give a broken silhouette instead of a single sphere or cone.
static func _tree_mesh(kind: String) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bark := Color(0.45, 0.36, 0.28)
	var leaf := Color(0.7, 0.85, 0.6)
	match kind:
		"conifer":
			_trunk(st, 0.22, 0.13, 3.0, bark)
			for k in 3:   # three tiers, each narrower and higher
				var cone := CylinderMesh.new()
				cone.top_radius = 0.0
				cone.bottom_radius = 2.7 - 0.7 * k
				cone.height = 4.2 - 0.6 * k
				cone.radial_segments = 9
				cone.rings = 1
				_append(st, cone, Transform3D(Basis(Vector3.UP, 0.6 * k), Vector3(0, 3.6 + 2.2 * k, 0)), Color(0.5, 0.7, 0.52).darkened(0.08 * k))
		"poplar":
			_trunk(st, 0.2, 0.12, 3.0, bark)
			_blob(st, Vector3(0, 7.4, 0), Vector3(1.3, 4.6, 1.3), leaf.darkened(0.05))
			_blob(st, Vector3(0.3, 10.6, 0.2), Vector3(0.9, 2.2, 0.9), leaf)
		"birch":
			_trunk(st, 0.16, 0.08, 6.0, Color(0.86, 0.85, 0.8))
			_blob(st, Vector3(0.3, 6.2, 0), Vector3(2.0, 2.4, 1.8), leaf.lightened(0.1))
			_blob(st, Vector3(-0.8, 5.0, 0.6), Vector3(1.4, 1.5, 1.3), leaf.lightened(0.05))
			_blob(st, Vector3(0.5, 7.8, -0.4), Vector3(1.2, 1.3, 1.2), leaf.lightened(0.15))
		"bush":
			_blob(st, Vector3(0, 0.8, 0), Vector3(1.6, 1.1, 1.4), leaf.darkened(0.1))
			_blob(st, Vector3(1.1, 0.6, 0.4), Vector3(1.0, 0.8, 1.0), leaf.darkened(0.05))
			_blob(st, Vector3(-0.9, 0.6, -0.5), Vector3(1.1, 0.8, 0.9), leaf.darkened(0.15))
		_:   # round broadleaf: main crown + side lobes
			_trunk(st, 0.28, 0.16, 3.4, bark)
			_blob(st, Vector3(0, 5.4, 0), Vector3(2.9, 2.5, 2.7), leaf)
			_blob(st, Vector3(1.8, 4.6, 0.6), Vector3(1.8, 1.6, 1.7), leaf.darkened(0.06))
			_blob(st, Vector3(-1.5, 4.9, -1.0), Vector3(1.9, 1.7, 1.8), leaf.darkened(0.1))
			_blob(st, Vector3(0.3, 7.0, 0.8), Vector3(1.7, 1.4, 1.6), leaf.lightened(0.08))
	st.generate_normals()
	var mesh := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(0.42, 0.55, 0.36)
	mat.roughness = 0.95
	mesh.surface_set_material(0, mat)
	return mesh


static func _trunk(st: SurfaceTool, r0: float, r1: float, h: float, col: Color) -> void:
	var trunk := CylinderMesh.new()
	trunk.top_radius = r1
	trunk.bottom_radius = r0
	trunk.height = h
	trunk.radial_segments = 6
	trunk.rings = 1
	trunk.cap_top = false
	trunk.cap_bottom = false
	_append(st, trunk, Transform3D(Basis(), Vector3(0, h * 0.5, 0)), col)


## Ellipsoid blob (low-poly sphere scaled per axis).
static func _blob(st: SurfaceTool, at: Vector3, size: Vector3, col: Color) -> void:
	var s := SphereMesh.new()
	s.radius = 1.0
	s.height = 2.0
	s.radial_segments = 8
	s.rings = 4
	_append(st, s, Transform3D(Basis().scaled(size), at), col)


static func _hedge_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var b := BoxMesh.new()
	b.size = Vector3(1.3, 1.6, 6.3)
	_append(st, b, Transform3D(Basis(), Vector3(0, 0.7, 0)), Color(0.55, 0.7, 0.45))
	st.generate_normals()
	var mesh := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(0.34, 0.47, 0.27)
	mat.roughness = 1.0
	mesh.surface_set_material(0, mat)
	return mesh


static func _append(st: SurfaceTool, m: PrimitiveMesh, xf: Transform3D, col: Color) -> void:
	var arr := m.get_mesh_arrays()
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	for k in idx.size():
		st.set_color(col)
		st.add_vertex(xf * v[idx[k]])
