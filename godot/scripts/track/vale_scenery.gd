class_name ValeScenery
extends Node3D
## Low-poly scenery for Vale: roadside trees and hedges, woodland, bushes and rocks, plus grass tufts round the camera.
## Everything stands on grass only (checked on the sim's own surface map, so nothing lands on a road, the bowl, the
## pad, the car park or the time-trial course) and is drawn with MultiMesh in chunks, detailed near and simple far
## away. Trunks and hedges go into the world's ObstacleField (car contact, KL-044) when one is given. Fixed seed.
##
## Density (graphics setting "foliage"): low / medium / high = 0.35 / 0.65 / 1.0 of the woodland, and shorter grass range.

const CHUNK := 160.0
const NEAR_RANGE := 170.0            ## detailed mesh up to here, simple mesh beyond
const TREE_RANGE := 2600.0
const HEDGE_RANGE := 650.0
const SMALL_RANGE := 260.0           ## bushes' and rocks' own range
const TREE_STEP := 10                ## road samples (2 m) between roadside tree candidates
const HEDGE_STEP := 3
const WOOD_CELL := 9.5               ## woodland lattice [m], one candidate per cell
const DENSITY := {"low": 0.35, "medium": 0.65, "high": 1.0}
const GRASS := {"low": [0, 0.0], "medium": [110, 45.0], "high": [170, 70.0]}   ## [lattice side, half extent m]
const KINDS := ["round", "conifer", "poplar", "birch"]

var tree_count := 0
var hedge_count := 0
var draw_items := 0
var foliage := "high"

var _chunks := {}                    ## Vector2i -> {kind: Array[[Transform3D, Color]]}
var _keep_out: Array[Vector3] = []   ## x, z, radius: buildings and the garage


func build(roads: ValeRoads, sim: Node, world: Dictionary, obstacles: RefCounted = null, vale: Node = null) -> void:
	if roads == null or sim == null:
		return
	var props: Dictionary = world.get("furniture", {})   # keep boards, signs and tyre walls clear of trees
	for list: String in ["boards", "stops"]:
		for b: Dictionary in props.get(list, []):
			var at: Variant = b.get("xy", b.get("sign"))
			if at != null:
				_keep_out.append(Vector3(-float(at[1]), -float(at[0]), 6.0))
	for tw: Dictionary in props.get("tyre_walls", []):
		for i in range(0, tw.stacks.size(), 8):
			_keep_out.append(Vector3(-float(tw.stacks[i][1]), -float(tw.stacks[i][0]), 5.0))
	var garage: Dictionary = world.get("garage", {})
	if not garage.is_empty():
		_keep_out.append(Vector3(-float(garage.centre_xy[1]), -float(garage.centre_xy[0]), 70.0))
	for b: Dictionary in world.get("buildings", []):
		_keep_out.append(Vector3(-float(b.centre_xy[1]), -float(b.centre_xy[0]), 0.5 * Vector2(b.length_m, b.width_m).length() + 4.0))
	_roadside(roads, sim, obstacles)
	var wood := _wood_noise()
	if vale != null:
		_woodland(sim, vale, wood, obstacles)
		_hand_over_forest_map(vale, wood)
		_grass_field(vale)
	_commit()
	print("SCENERY %d trees, %d hedge segments, %d multimeshes" % [tree_count, hedge_count, draw_items])


## Trees beside the roads and hedges along town and service roads.
func _roadside(roads: ValeRoads, sim: Node, obstacles: RefCounted) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261219
	for id: String in roads.ids:
		var group := String((roads.meta.get(id, {}) as Dictionary).get("group", ""))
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
					if rng.randf() < 0.22:
						continue
					var off := w[i] * 0.5 + (rng.randf_range(10.0, 22.0) if rng.randf() < 0.6 else rng.randf_range(24.0, 55.0))
					var p := a[i] + left * side * off + t * rng.randf_range(-6.0, 6.0)
					var roll := rng.randf()
					var kind := "conifer" if roll < 0.3 else ("round" if roll < 0.66 else ("poplar" if roll < 0.74 else ("birch" if roll < 0.88 else "bush")))
					var s := rng.randf_range(0.75, 1.35)
					if _grass(sim, p, 6.0) and not _blocked(p):
						_plant(sim, p, kind, s, rng, obstacles)
			if hedges and i % HEDGE_STEP == 0:
				for side: float in [-1.0, 1.0]:
					var q := a[i] + left * side * (w[i] * 0.5 + 4.0)
					if not _hedge_fits(sim, q, t):
						continue
					q.y = sim.FieldHeightAt(q)
					var yaw := atan2(-t.x, -t.z)
					var pitch := atan2(float(sim.FieldHeightAt(q + t * 3.0)) - float(sim.FieldHeightAt(q - t * 3.0)), 6.0)
					_add(q, "hedge", Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch), q), Color(1, 1, 1))
					hedge_count += 1
					if obstacles != null:
						obstacles.AddHedge(q, yaw, 3.15)


## Woods and copses over the rest of the ground: one jittered candidate per lattice cell, kept where the wood noise is
## high (dense inside, thinning at the edge), plus a few lone trees, bushes and rocks in the open.
func _woodland(sim: Node, vale: Node, wood: FastNoiseLite, obstacles: RefCounted) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261225
	var r: Vector4 = vale.GroundRect()      # Godot x, z origin and size
	var dens: float = DENSITY.get(foliage, 1.0)
	for i in int(r.z / WOOD_CELL):
		for k in int(r.w / WOOD_CELL):
			var p := Vector3(r.x + (i + rng.randf()) * WOOD_CELL, 0.0, r.y + (k + rng.randf()) * WOOD_CELL)
			var chance := _wood(wood, p.x, p.z)
			var roll := rng.randf()
			var pick := rng.randf()
			var s := rng.randf_range(0.8, 1.45)
			if roll > maxf(chance * 0.92, 0.035) * dens:
				continue
			if not _grass(sim, p, 9.0) or _blocked(p):
				continue
			var kind := ""
			if chance > 0.25:
				# Stands: conifers where a second, slower noise says so, broadleaf elsewhere.
				var con := wood.get_noise_2d(p.x * 0.45 + 900.0, p.z * 0.45) > 0.05
				kind = ("conifer" if pick < 0.82 else "birch") if con else ("round" if pick < 0.68 else ("birch" if pick < 0.84 else ("poplar" if pick < 0.89 else "conifer")))
			else:
				kind = "bush" if pick < 0.5 else ("rock" if pick < 0.68 else "round")
			_plant(sim, p, kind, s, rng, obstacles)


func _plant(sim: Node, p: Vector3, kind: String, s: float, rng: RandomNumberGenerator, obstacles: RefCounted) -> void:
	p.y = float(sim.FieldHeightAt(p)) - 0.12
	var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.9, 1.2), s)), p)
	var col := Color.from_hsv(rng.randf_range(0.20, 0.31), rng.randf_range(0.10, 0.30), rng.randf_range(0.82, 1.0))
	if kind == "rock":
		col = Color(1, 1, 1).darkened(rng.randf_range(0.0, 0.2))
	_add(p, kind, xf, col)
	if kind != "rock":
		tree_count += 1
	if obstacles != null and kind in KINDS:
		obstacles.AddTree(p, s * (0.7 if kind == "birch" else 1.0))


static func _wood_noise() -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = 5
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = 0.0042
	n.fractal_octaves = 3
	return n


## 0 open ground .. 1 middle of a wood.
static func _wood(n: FastNoiseLite, x: float, z: float) -> float:
	return smoothstep(0.02, 0.24, n.get_noise_2d(x, z))


## Darker ground under the woods.
func _hand_over_forest_map(vale: Node, wood: FastNoiseLite) -> void:
	var r: Vector4 = vale.GroundRect()
	var n := 256
	var img := Image.create(n, n, false, Image.FORMAT_R8)
	for j in n:
		for i in n:
			var f: float = _wood(wood, r.x + (i + 0.5) / n * r.z, r.y + (j + 0.5) / n * r.w) * float(DENSITY.get(foliage, 1.0))
			img.set_pixel(i, j, Color(f, f, f))
	var mat: ShaderMaterial = vale.TerrainMaterial
	mat.set_shader_parameter("forest_map", ImageTexture.create_from_image(img))
	mat.set_shader_parameter("forest_rect", r)


## Grass tufts on a lattice that follows the camera (grass.gdshader does the rest).
func _grass_field(vale: Node) -> void:
	var g: Array = GRASS.get(foliage, GRASS.high)
	var n: int = g[0]
	if n == 0:
		return
	var half: float = g[1]
	var maps: Array = vale.GrassMaps()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://godot/assets/track/grass.gdshader")
	mat.set_shader_parameter("height_map", maps[0])
	mat.set_shader_parameter("grass_map", maps[1])
	mat.set_shader_parameter("map_rect", maps[2])
	mat.set_shader_parameter("extent", half)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b in 4:                           # four leaning blades per tuft
		var a := TAU * b / 4.0 + 0.4
		var out := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-out.z, 0, out.x) * 0.045
		for v: Array in [[out * 0.05 - side, 0.0], [out * 0.05 + side, 0.0], [out * 0.17 + Vector3(0, 0.24 + 0.05 * (b % 2), 0), 1.0]]:
			st.set_uv(Vector2(0, v[1]))
			st.set_normal(Vector3.UP)
			st.add_vertex(v[0])
	var mesh := st.commit()
	mesh.surface_set_material(0, mat)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = n * n
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var cell := 2.0 * half / n
	for i in n:
		for k in n:
			mm.set_instance_transform(i * n + k, Transform3D(Basis(), Vector3(-half + (i + rng.randf()) * cell, 0, -half + (k + rng.randf()) * cell)))
	var mi := MultiMeshInstance3D.new()
	mi.name = "Grass"
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-5000, -500, -5000), Vector3(10000, 1000, 10000))   # moved in the shader: never culled
	add_child(mi)


func _blocked(p: Vector3) -> bool:
	for k: Vector3 in _keep_out:
		if Vector2(p.x - k.x, p.z - k.y).length_squared() < k.z * k.z:
			return true
	return false


## Grass at p and on a ring round it (not on or next to any road): the sim's surface map, id 1 = grass.
static func _grass(sim: Node, p: Vector3, margin: float) -> bool:
	if int(sim.FieldSurfaceAt(p)) != 1 or is_nan(float(sim.FieldHeightAt(p))):
		return false
	for k in 8:
		var a := TAU * k / 8.0
		if int(sim.FieldSurfaceAt(p + Vector3(cos(a), 0, sin(a)) * margin)) != 1:
			return false
	return true


## The whole 6.3 m hedge piece stays on grass, 1.6 m clear on both sides.
static func _hedge_fits(sim: Node, q: Vector3, t: Vector3) -> bool:
	var side := Vector3(-t.z, 0, t.x) * 1.6
	for a: float in [-5.0, -2.5, 0.0, 2.5, 5.0]:
		for s: float in [-1.0, 1.0]:
			if int(sim.FieldSurfaceAt(q + t * a + side * s)) != 1:
				return false
	return not is_nan(float(sim.FieldHeightAt(q)))


func _add(p: Vector3, kind: String, xf: Transform3D, col: Color) -> void:
	var key := Vector2i(floori(p.x / CHUNK), floori(p.z / CHUNK))
	if not _chunks.has(key):
		_chunks[key] = {}
	var c: Dictionary = _chunks[key]
	if not c.has(kind):
		c[kind] = []
	(c[kind] as Array).append([xf, col])


func _commit() -> void:
	var near := {"hedge": _hedge_mesh(), "bush": _tree_mesh("bush"), "rock": _tree_mesh("rock")}
	var far := {}
	for k: String in KINDS:
		near[k] = _tree_mesh(k)
		far[k] = _tree_mesh(k, true)
	for key: Vector2i in _chunks:
		var c: Dictionary = _chunks[key]
		for kind: String in c:
			var list: Array = c[kind]
			if kind in KINDS:
				_multimesh(near[kind], list, 0.0, NEAR_RANGE, true)
				_multimesh(far[kind], list, NEAR_RANGE, TREE_RANGE, false)
			else:
				_multimesh(near[kind], list, 0.0, HEDGE_RANGE if kind == "hedge" else SMALL_RANGE, kind != "rock")
	_chunks.clear()


func _multimesh(mesh: Mesh, list: Array, from: float, to: float, shadow: bool) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = list.size()
	for k in list.size():
		mm.set_instance_transform(k, list[k][0])
		mm.set_instance_color(k, list[k][1])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.visibility_range_begin = from
	mi.visibility_range_end = to
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	draw_items += 1


# ------------------------------------------------------------------- meshes --

static var _mat: StandardMaterial3D = null


static func _foliage_material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.vertex_color_is_srgb = true
		_mat.roughness = 1.0
		_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return _mat


## One flat-shaded mesh per kind, vertex colours darker at the bottom of the crown and lighter on top; `simple` is the
## far version (a few triangles, same outline).
static func _tree_mesh(kind: String, simple := false) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var bark := Color(0.42, 0.33, 0.25)
	var lo := Color(0.27, 0.40, 0.16)
	var hi := Color(0.50, 0.63, 0.25)
	match kind:
		"conifer":
			var a := Color(0.15, 0.29, 0.17)
			var b := Color(0.29, 0.46, 0.25)
			if simple:
				_cone(st, 5, 1.0, 9.6, 2.3, 0.0, a, b)
			else:
				_trunk(st, 0.22, 0.14, 1.8, bark)
				for k in 4:
					_cone(st, 8, 1.2 + 1.9 * k, 3.4 - 0.25 * k, 2.55 - 0.5 * k, 0.4 * k, a.lerp(b, 0.12 * k), b)
		"poplar":
			_trunk(st, 0.2, 0.14, 2.4, bark)
			_blob(st, Vector3(0, 6.6, 0), Vector3(1.35, 5.0, 1.35), lo, hi, 1, simple)
		"birch":
			_trunk(st, 0.14, 0.07, 5.0, Color(0.86, 0.85, 0.80))
			var bh := Color(0.62, 0.70, 0.30)
			_blob(st, Vector3(0.1, 5.7, 0), Vector3(1.9, 2.6, 1.8), lo.lightened(0.08), bh, 2, simple)
			if not simple:
				_blob(st, Vector3(-0.8, 4.5, 0.6), Vector3(1.3, 1.4, 1.2), lo.lightened(0.05), bh, 3, false)
				_blob(st, Vector3(0.5, 7.6, -0.4), Vector3(1.1, 1.3, 1.1), lo.lightened(0.15), bh, 4, false)
		"bush":
			_blob(st, Vector3(0, 0.6, 0), Vector3(1.4, 1.0, 1.3), lo, hi, 5, false)
			_blob(st, Vector3(1.0, 0.45, 0.4), Vector3(0.9, 0.7, 0.9), lo, hi, 6, false)
		"rock":
			_blob(st, Vector3(0, 0.15, 0), Vector3(0.75, 0.5, 0.6), Color(0.40, 0.39, 0.36), Color(0.62, 0.61, 0.57), 7, true)
		_:   # broadleaf
			_trunk(st, 0.28, 0.18, 3.2, bark)
			if simple:
				_blob(st, Vector3(0.1, 5.2, 0), Vector3(3.1, 2.9, 3.0), lo, hi, 8, true)
			else:
				_blob(st, Vector3(0, 5.3, 0), Vector3(2.8, 2.5, 2.7), lo, hi, 8, false)
				_blob(st, Vector3(1.7, 4.4, 0.6), Vector3(1.7, 1.5, 1.6), lo, hi, 9, false)
				_blob(st, Vector3(-1.5, 4.7, -0.9), Vector3(1.8, 1.6, 1.7), lo, hi, 10, false)
				_blob(st, Vector3(0.2, 7.0, 0.5), Vector3(1.7, 1.4, 1.6), lo.lerp(hi, 0.35), hi.lightened(0.06), 11, false)
	st.generate_normals()
	var mesh := st.commit()
	mesh.surface_set_material(0, _foliage_material())
	return mesh


static func _hedge_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var lo := Color(0.20, 0.32, 0.14)
	var hi := Color(0.40, 0.54, 0.23)
	var n := 6
	var rows: Array = []
	for i in n + 1:                       # rounded cross-section, a little uneven along its length
		var z := -3.15 + 6.3 * i / n
		var e := rng.randf_range(-0.08, 0.08) if i > 0 and i < n else 0.0
		rows.append([Vector3(-0.68, -0.4, z), Vector3(-0.66 - e, 0.9, z), Vector3(-0.36, 1.42 + e, z), Vector3(0.36, 1.42 + e, z), Vector3(0.66 + e, 0.9, z), Vector3(0.68, -0.4, z)])
	for i in n:
		for k in 5:
			_quad(st, rows[i][k], rows[i][k + 1], rows[i + 1][k + 1], rows[i + 1][k], lo, hi, 0.0, 1.4)
	for e in [0, n]:
		for k in range(1, 5):
			_tri(st, rows[e][0], rows[e][k], rows[e][k + 1], lo, hi, 0.0, 1.4, Vector3(0, 0, -1 if e == 0 else 1))
	st.generate_normals()
	var mesh := st.commit()
	mesh.surface_set_material(0, _foliage_material())
	return mesh


## Triangle facing `out`, vertex colours by height between y0 (lo) and y1 (hi).
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, lo: Color, hi: Color, y0: float, y1: float, out: Vector3) -> void:
	var v := [a, b, c] if (c - a).cross(b - a).dot(out) >= 0.0 else [a, c, b]
	for p: Vector3 in v:
		st.set_color(lo.lerp(hi, clampf((p.y - y0) / (y1 - y0), 0.0, 1.0)))
		st.add_vertex(p)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, lo: Color, hi: Color, y0: float, y1: float) -> void:
	var m := (a + b + c + d) / 4.0
	var out := m - Vector3(0, 0.5, m.z)
	_tri(st, a, b, c, lo, hi, y0, y1, out)
	_tri(st, a, c, d, lo, hi, y0, y1, out)


static func _trunk(st: SurfaceTool, r0: float, r1: float, h: float, col: Color) -> void:
	for k in 5:
		var a := Vector3(cos(TAU * k / 5), 0, sin(TAU * k / 5))
		var b := Vector3(cos(TAU * (k + 1) / 5), 0, sin(TAU * (k + 1) / 5))
		var up := Vector3(0, h, 0)
		_tri(st, a * r0, b * r0, b * r1 + up, col, col, 0, 1, a + b)
		_tri(st, a * r0, b * r1 + up, a * r1 + up, col, col, 0, 1, a + b)


static func _cone(st: SurfaceTool, seg: int, y: float, h: float, r: float, turn: float, lo: Color, hi: Color) -> void:
	for k in seg:
		var a0 := turn + TAU * k / seg
		var a1 := turn + TAU * (k + 1) / seg
		var a := Vector3(cos(a0) * r, y, sin(a0) * r)
		var b := Vector3(cos(a1) * r, y, sin(a1) * r)
		_tri(st, a, b, Vector3(0, y + h, 0), lo, hi, y, y + h, a + b - Vector3(0, 2 * y, 0))
		_tri(st, a, b, Vector3(0, y + 0.35, 0), lo.darkened(0.25), lo.darkened(0.25), 0, 1, Vector3.DOWN)


## Lumpy ellipsoid: an icosahedron (simple, 20 triangles) or its first subdivision (80), corners pushed in and out.
static func _blob(st: SurfaceTool, at: Vector3, size: Vector3, lo: Color, hi: Color, seed_: int, simple: bool) -> void:
	var g := (1.0 + sqrt(5.0)) / 2.0
	var v := [Vector3(-1, g, 0), Vector3(1, g, 0), Vector3(-1, -g, 0), Vector3(1, -g, 0), Vector3(0, -1, g), Vector3(0, 1, g),
		Vector3(0, -1, -g), Vector3(0, 1, -g), Vector3(g, 0, -1), Vector3(g, 0, 1), Vector3(-g, 0, -1), Vector3(-g, 0, 1)]
	var f := [0,11,5, 0,5,1, 0,1,7, 0,7,10, 0,10,11, 1,5,9, 5,11,4, 11,10,2, 10,7,6, 7,1,8, 3,9,4, 3,4,2, 3,2,6, 3,6,8, 3,8,9, 4,9,5, 2,4,11, 6,2,10, 8,6,7, 9,8,1]
	for i in range(0, f.size(), 3):
		var a: Vector3 = v[f[i]].normalized()
		var b: Vector3 = v[f[i + 1]].normalized()
		var c: Vector3 = v[f[i + 2]].normalized()
		var tris := [[a, b, c]]
		if not simple:
			var ab := (a + b).normalized()
			var bc := (b + c).normalized()
			var ca := (c + a).normalized()
			tris = [[a, ab, ca], [ab, b, bc], [ca, bc, c], [ab, bc, ca]]
		for t: Array in tris:
			var q := []
			for d: Vector3 in t:
				var bump := 1.0 + 0.13 * sin(d.x * 5.1 + seed_ * 1.7) * cos(d.z * 4.3 + seed_) + 0.06 * sin(d.y * 7.0 + seed_ * 2.3)
				q.append(at + d * bump * size)
			_tri(st, q[0], q[1], q[2], lo, hi, at.y - size.y, at.y + size.y, t[0] + t[1] + t[2])
