class_name NatureFeatures
extends Node3D
## What makes Vale's countryside varied: ponds with reeds and willows, wildflower drifts, bluebells and ferns in the woods,
## boulders and crags, fallen logs and stumps, old oaks, hawthorn in blossom and dead trees. Built by ValeScenery, on grass only.
##
## Cheap to draw: small plants are drawn close to the camera only, and further away a flower drift is just a colour on the
## ground (terrain.gdshader, bloom_map). Single trees have one mesh of under 200 triangles. Trunks, boulders, logs
## and stumps stop the car; the ponds are only looks (KL-085). Fixed seeds.

const PONDS := "res://track/geometry/vale_ponds.json"
const CELL := 2.0                      ## pond grid [m]
const SHORE := 3                       ## pond cells round the water that stay clear of trees
const BLOCK := 16.0                    ## drifts are looked for in blocks of this size first [m]
const DENSITY := {"low": 0.0, "medium": 0.55, "high": 1.0}        ## small plants; trees and rocks follow ValeScenery's
const BLOOM_SIZE := 512                ## [px] ground colour map
const FLORA_CHUNK := 64.0
const BIG_CHUNK := 320.0
const LOG_CHUNK := 160.0
const REACH := {"flower": 65.0, "fern": 55.0, "reed": 130.0, "lily": 110.0}
const BIG_RANGE := {"oak": 1500.0, "willow": 1500.0, "hawthorn": 1100.0, "snag": 900.0, "boulder": 550.0, "crag": 1300.0, "log": 240.0, "stump": 220.0}
## Drifts: the main flower and the one mixed in.
const DRIFTS := [
	[Color(0.86, 0.17, 0.11), Color(0.96, 0.95, 0.88)],       ## poppies, oxeye daisies
	[Color(0.97, 0.80, 0.12), Color(0.96, 0.95, 0.88)],       ## buttercups, oxeye daisies
	[Color(0.62, 0.36, 0.72), Color(0.93, 0.62, 0.78)],       ## knapweed, campion
	[Color(0.96, 0.95, 0.88), Color(0.28, 0.42, 0.86)],       ## oxeye daisies, cornflowers
]
const BLUEBELL := Color(0.38, 0.36, 0.84)
const MUD := Color(0.40, 0.34, 0.23)

var pond_count := 0
var flower_count := 0
var fern_count := 0
var big_count := 0                     ## single trees, boulders, logs and stumps
var solids := 0
var draw_items := 0

var _wet := {}                         ## Vector2i cell -> true: under water
var _shore := {}                       ## the same with a rim of SHORE cells
var _ponds: Array[Dictionary] = []     ## cells: Array[Vector2i], level: float
var _trunks := {}                      ## Vector2i (6 m) -> trees already standing
var _lists := {}                       ## [kind, chunk] -> Array of [Transform3D, Color]
var _bloom: Image
var _rect: Vector4
var _scenery: ValeScenery
var _sim: Node
var _obstacles: RefCounted
var _drift := FastNoiseLite.new()
var _sort := FastNoiseLite.new()


## Fills the hollows listed in PONDS. Call before anything is planted.
func find_ponds(sim: Node) -> void:
	_sim = sim
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(DataPath.at(PONDS)))
	if not data is Dictionary:
		push_error("NatureFeatures: cannot read " + PONDS)
		return
	for p: Dictionary in data.ponds:
		var level := float(p.level_m)
		var start := _cell(TrackGeometry.iso_to_godot(Vector3(p.xy[0], p.xy[1], 0.0)))
		var cells: Array[Vector2i] = [start]
		_wet[start] = true
		var next := 0
		while next < cells.size():
			for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var q := cells[next] + d
				if not _wet.has(q) and float(sim.FieldHeightAt(_at(q))) < level:
					_wet[q] = true
					cells.append(q)
			next += 1
		_ponds.append({"cells": cells, "level": level})
		for c in cells:
			for i in range(-SHORE, SHORE + 1):
				for k in range(-SHORE, SHORE + 1):
					_shore[c + Vector2i(i, k)] = true
	pond_count = _ponds.size()


## In a pond or on its shore.
func by_water(p: Vector3) -> bool:
	return _shore.has(_cell(p))


func build(scenery: ValeScenery, roads: ValeRoads, sim: Node, vale: Node, wood: FastNoiseLite, obstacles: RefCounted) -> void:
	var t0 := Time.get_ticks_msec()
	_scenery = scenery
	_sim = sim
	_obstacles = obstacles
	_rect = vale.GroundRect()
	_bloom = Image.create_empty(BLOOM_SIZE, BLOOM_SIZE, false, Image.FORMAT_RGBA8)
	_drift.seed = 61
	_drift.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_drift.frequency = 0.013
	_drift.fractal_octaves = 2
	_sort.seed = 62
	_sort.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_sort.frequency = 0.004
	_sort.fractal_type = FastNoiseLite.FRACTAL_NONE
	_note_trunks()
	_waterside()
	_crags(roads)
	_single_trees(wood)
	_rocks_and_logs(wood)
	_paint_ground(wood)
	_small_plants(wood)
	_verge_flowers(roads)
	_commit()
	var mat: ShaderMaterial = vale.TerrainMaterial
	mat.set_shader_parameter("bloom_map", ImageTexture.create_from_image(_bloom))
	_trunks.clear()
	print("NATURE %d ponds, %d flower patches, %d ferns, %d trees, rocks and logs, %d multimeshes, %d ms" % [
		pond_count, flower_count, fern_count, big_count, draw_items, Time.get_ticks_msec() - t0])


static func _cell(p: Vector3) -> Vector2i:
	return Vector2i(roundi(p.x / CELL), roundi(p.z / CELL))


static func _at(c: Vector2i) -> Vector3:
	return Vector3(c.x * CELL, 0.0, c.y * CELL)


# ------------------------------------------------------------------- places --

func _note_trunks() -> void:
	for chunk: Dictionary in _scenery._chunks.values():
		for kind: String in ValeScenery.KINDS:
			for t: Array in chunk.get(kind, []):
				_trunks[Vector2i(((t[0] as Transform3D).origin / 6.0).floor().x, ((t[0] as Transform3D).origin / 6.0).floor().z)] = true


## No other trunk within about 6 m, open grass `margin` metres round, no water.
func _free(p: Vector3, margin: float) -> bool:
	var c := Vector2i(floori(p.x / 6.0), floori(p.z / 6.0))
	for i in range(-1, 2):
		for k in range(-1, 2):
			if _trunks.has(c + Vector2i(i, k)):
				return false
	return ValeScenery._grass(_sim, p, margin) and not _scenery._blocked(p)


## Something large at p; `solid`: collision radius at scale 1 [m], 0 = none.
func _big(kind: String, p: Vector3, s: float, rng: RandomNumberGenerator, solid: float, sink := 0.12) -> void:
	p.y = float(_sim.FieldHeightAt(p)) - sink
	var shade := rng.randf_range(0.85, 1.0)
	var col := Color(shade, shade * rng.randf_range(0.96, 1.0), shade * rng.randf_range(0.90, 1.0))
	if kind == "hawthorn" and rng.randf() < 0.35:                 # some blossom pink
		col = Color(shade, shade * 0.76, shade * 0.85)
	_put(kind, LOG_CHUNK if kind == "stump" else BIG_CHUNK, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.92, 1.1), s)), p), col)
	_trunks[Vector2i(floori(p.x / 6.0), floori(p.z / 6.0))] = true
	big_count += 1
	if _obstacles != null and solid > 0.0:
		_obstacles.AddCircle(p, solid * s)
		solids += 1


## Reeds along the shore, lily pads on the water, willows on the bank.
func _waterside() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261228
	var dens: float = DENSITY.get(_scenery.foliage, 1.0)
	for pond in _ponds:
		var cells: Array[Vector2i] = pond.cells
		var level: float = pond.level
		_water(cells, level)
		var willows := 0
		var most := clampi(int(sqrt(cells.size()) / 5.0), 2, 7)
		for c in cells:
			var p := _at(c)
			var deep := level - float(_sim.FieldHeightAt(p))
			var roll := rng.randf()
			var off := Vector3(rng.randf_range(-1.0, 1.0), 0, rng.randf_range(-1.0, 1.0))
			if deep < 0.22 and roll < 0.75 * dens and _drift.get_noise_2d(p.x * 3.0, p.z * 3.0) > -0.12:
				_small("reed", p + off, rng, Color(0.32, 0.24, 0.16), rng.randf_range(0.8, 1.35))
			elif deep > 0.3 and roll < 0.16 * dens and _drift.get_noise_2d(p.x * 2.0 + 500.0, p.z * 2.0) > 0.05:
				var q := p + off
				q.y = level + 0.015
				var s := rng.randf_range(0.8, 1.4)
				_put("lily", FLORA_CHUNK, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), q), Color(0.97, 0.86, 0.92))
			if willows < most and rng.randf() < 0.05:
				var out := p + Vector3.FORWARD.rotated(Vector3.UP, rng.randf() * TAU) * rng.randf_range(7.0, 12.0)
				if not _wet.has(_cell(out)) and _bank_free(out):
					_big("willow", out, rng.randf_range(0.8, 1.15), rng, 0.45)
					willows += 1


## Like _free, but the shore is where a willow belongs.
func _bank_free(p: Vector3) -> bool:
	var c := Vector2i(floori(p.x / 6.0), floori(p.z / 6.0))
	for i in range(-1, 2):
		for k in range(-1, 2):
			if _trunks.has(c + Vector2i(i, k)):
				return false
	return ValeScenery._grass(_sim, p, 7.0)


## One jittered candidate per `size` metres over the whole ground.
func _lattice(size: float, seed_: int, each: Callable) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	for i in int(_rect.z / size):
		for k in int(_rect.w / size):
			var p := Vector3(_rect.x + (i + rng.randf()) * size, 0.0, _rect.y + (k + rng.randf()) * size)
			each.call(p, rng.randf(), rng)


func _single_trees(wood: FastNoiseLite) -> void:
	var dens: float = ValeScenery.DENSITY.get(_scenery.foliage, 1.0)
	_lattice(72.0, 101, func(p: Vector3, roll: float, rng: RandomNumberGenerator) -> void:
		if roll < 0.55 * dens and ValeScenery._wood(wood, p.x, p.z) < 0.3 and _free(p, 11.0):
			_big("oak", p, rng.randf_range(0.8, 1.25), rng, 0.5))
	_lattice(58.0, 102, func(p: Vector3, roll: float, rng: RandomNumberGenerator) -> void:
		if roll < 0.5 * dens and ValeScenery._wood(wood, p.x, p.z) < 0.6 and _free(p, 7.0):
			_big("hawthorn", p, rng.randf_range(0.75, 1.2), rng, 0.22))
	_lattice(120.0, 103, func(p: Vector3, roll: float, rng: RandomNumberGenerator) -> void:
		if roll < 0.5 * dens and _free(p, 8.0):
			_big("snag", p, rng.randf_range(0.8, 1.2), rng, 0.3))


## Tall faceted rocks beside the roads, with a few boulders at the foot.
func _crags(roads: ValeRoads) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 108
	for id: String in roads.ids:
		if String((roads.meta.get(id, {}) as Dictionary).get("group", "")) in ["bowl", "town"]:
			continue
		var a: PackedVector3Array = roads.pts[id]
		var w: PackedFloat32Array = roads.widths[id]
		for i in range(20, a.size() - 20, 32):
			var roll := rng.randf()
			var t := a[i + 1] - a[i - 1]
			var left := Vector3(-t.z, 0.0, t.x).normalized()
			var side := 1.0 if rng.randf() < 0.5 else -1.0
			var s := rng.randf_range(0.7, 1.35)
			var p := a[i] + left * side * (w[i] * 0.5 + rng.randf_range(13.0, 28.0))
			if roll > 0.6 or not _free(p, 11.0) or not ValeScenery._grass(_sim, p, 5.0):
				continue
			_big("crag", p, s, rng, 2.3, 0.3)
			for n in rng.randi_range(1, 3):
				var q := p + Vector3.FORWARD.rotated(Vector3.UP, rng.randf() * TAU) * rng.randf_range(3.6, 6.0) * s
				if ValeScenery._grass(_sim, q, 7.0) and not _scenery._blocked(q):
					_big("boulder", q, rng.randf_range(0.5, 1.2), rng, 0.95, 0.25)


func _rocks_and_logs(wood: FastNoiseLite) -> void:
	# Boulders in small groups, mostly on the slopes.
	_lattice(80.0, 104, func(p: Vector3, roll: float, rng: RandomNumberGenerator) -> void:
		var rise := absf(float(_sim.FieldHeightAt(p + Vector3(4, 0, 0))) - float(_sim.FieldHeightAt(p - Vector3(4, 0, 0)))) + absf(float(_sim.FieldHeightAt(p + Vector3(0, 0, 4))) - float(_sim.FieldHeightAt(p - Vector3(0, 0, 4))))
		if is_nan(rise) or roll > 0.14 + 0.25 * rise:
			return
		for n in rng.randi_range(2, 4):
			var q := p + Vector3.FORWARD.rotated(Vector3.UP, rng.randf() * TAU) * (0.0 if n == 0 else rng.randf_range(2.0, 5.0))
			if ValeScenery._grass(_sim, q, 8.0) and not _scenery._blocked(q):
				_big("boulder", q, rng.randf_range(0.5, 1.5), rng, 0.95, 0.25))
	_lattice(34.0, 105, func(p: Vector3, roll: float, rng: RandomNumberGenerator) -> void:
		if roll > 0.5 or ValeScenery._wood(wood, p.x, p.z) < 0.4 or not _free(p, 7.0):
			return
		if roll < 0.2:
			_big("stump", p, rng.randf_range(0.8, 1.3), rng, 0.36)
			return
		p.y = float(_sim.FieldHeightAt(p)) - 0.05
		var yaw := rng.randf() * TAU
		var t := Vector3(sin(yaw), 0, cos(yaw))
		var s := rng.randf_range(0.8, 1.2)
		var pitch := atan2(float(_sim.FieldHeightAt(p - t * 2.0)) - float(_sim.FieldHeightAt(p + t * 2.0)), 4.0)
		_put("log", LOG_CHUNK, Transform3D((Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)).scaled(Vector3(s, s, s)), p), Color(1, 1, 1))
		big_count += 1
		if _obstacles != null:
			_obstacles.AddBox(p, yaw, 2.4 * s, 0.32 * s)
			solids += 1)


# ------------------------------------------------------------- small plants --

## 0 .. 1: how thick the wildflowers stand here (open ground), and bluebells (woods).
func _meadow(p: Vector3, inside: float) -> float:
	return smoothstep(0.30, 0.42, _drift.get_noise_2d(p.x, p.z)) * (1.0 - smoothstep(0.1, 0.4, inside))


func _bells(p: Vector3, inside: float) -> float:
	return smoothstep(0.27, 0.40, _drift.get_noise_2d(p.x + 3000.0, p.z)) * smoothstep(0.45, 0.8, inside)


func _drift_of(p: Vector3) -> Array:
	return DRIFTS[clampi(int((_sort.get_noise_2d(p.x, p.z) + 0.6) / 1.2 * DRIFTS.size()), 0, DRIFTS.size() - 1)]


func _paint_ground(wood: FastNoiseLite) -> void:
	for j in BLOOM_SIZE:
		for i in BLOOM_SIZE:
			var p := Vector3(_rect.x + (i + 0.5) / BLOOM_SIZE * _rect.z, 0.0, _rect.y + (j + 0.5) / BLOOM_SIZE * _rect.w)
			if _shore.has(_cell(p)):
				_bloom.set_pixel(i, j, Color(MUD, 0.85 if _wet.has(_cell(p)) else 0.25))
				continue
			var inside := ValeScenery._wood(wood, p.x, p.z)
			var m := _meadow(p, inside)
			var b := _bells(p, inside)
			var col: Color = BLUEBELL if b > m else _drift_of(p)[0]
			_bloom.set_pixel(i, j, Color(col, maxf(0.42 * m, 0.34 * b)))      # the colour is kept where a = 0: no dark rims


func _small_plants(wood: FastNoiseLite) -> void:
	var dens: float = DENSITY.get(_scenery.foliage, 1.0)
	if dens <= 0.0:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 106
	var step := 2.0
	for bi in int(_rect.z / BLOCK):
		for bk in int(_rect.w / BLOCK):
			var mid := Vector3(_rect.x + (bi + 0.5) * BLOCK, 0.0, _rect.y + (bk + 0.5) * BLOCK)
			var inside := ValeScenery._wood(wood, mid.x, mid.z)
			var m := _meadow(mid, inside)
			var b := _bells(mid, inside)
			var fern := smoothstep(0.35, 0.8, inside) * smoothstep(-0.05, 0.25, _drift.get_noise_2d(mid.x, mid.z + 4000.0))
			if maxf(m, maxf(b, fern)) < 0.05:
				continue
			for i in int(BLOCK / step):
				for k in int(BLOCK / step):
					var roll := rng.randf()
					var p := mid + Vector3((i + rng.randf()) * step - BLOCK * 0.5, 0, (k + rng.randf()) * step - BLOCK * 0.5)
					if roll < maxf(m, b) * 0.85 * dens:
						if ValeScenery._grass(_sim, p, 2.0) and not _shore.has(_cell(p)):
							var pair := _drift_of(p)
							_small("flower", p, rng, BLUEBELL if b > m else (pair[1] if rng.randf() < 0.3 else pair[0]), rng.randf_range(0.8, 1.25))
					elif roll > 1.0 - 0.14 * fern * dens and ValeScenery._grass(_sim, p, 2.5) and not _shore.has(_cell(p)):
						_small("fern", p, rng, Color.WHITE, rng.randf_range(0.7, 1.3))


## Flowers on stretches of the verges, where the driver sees them.
func _verge_flowers(roads: ValeRoads) -> void:
	var dens: float = DENSITY.get(_scenery.foliage, 1.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 107
	for id: String in roads.ids:
		if String((roads.meta.get(id, {}) as Dictionary).get("group", "")) == "bowl":
			continue
		var a: PackedVector3Array = roads.pts[id]
		var w: PackedFloat32Array = roads.widths[id]
		for i in range(2, a.size() - 2):
			var t := a[i + 1] - a[i - 1]
			var left := Vector3(-t.z, 0.0, t.x).normalized()
			for side: float in [-1.0, 1.0]:
				var roll := rng.randf()
				var p := a[i] + left * side * (w[i] * 0.5 + rng.randf_range(2.6, 7.5))
				var here := smoothstep(0.08, 0.26, _drift.get_noise_2d(p.x * 1.5 - 2000.0, p.z * 1.5))
				if roll < 0.6 * here * dens and ValeScenery._grass(_sim, p, 1.4) and not _shore.has(_cell(p)):
					var pair := _drift_of(p)
					_small("flower", p, rng, pair[1] if rng.randf() < 0.4 else pair[0], rng.randf_range(0.7, 1.05))


func _small(kind: String, p: Vector3, rng: RandomNumberGenerator, petals: Color, s: float) -> void:
	p.y = float(_sim.FieldHeightAt(p)) - 0.03
	_put(kind, FLORA_CHUNK, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), p), petals.darkened(rng.randf_range(0.0, 0.12)))
	if kind == "flower":
		flower_count += 1
	elif kind == "fern":
		fern_count += 1


# ------------------------------------------------------------------ drawing --

func _put(kind: String, chunk: float, xf: Transform3D, col: Color) -> void:
	var key := [kind, Vector2i(floori(xf.origin.x / chunk), floori(xf.origin.z / chunk))]
	if not _lists.has(key):
		_lists[key] = []
	(_lists[key] as Array).append([xf, col])


func _commit() -> void:
	var meshes := {}
	for key: Array in _lists:
		var kind: String = key[0]
		if not meshes.has(kind):
			meshes[kind] = _flora_mesh(kind) if REACH.has(kind) else _big_mesh(kind)
		var small := REACH.has(kind)
		var list: Array = _lists[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = not small
		mm.use_custom_data = small
		mm.mesh = meshes[kind]
		mm.instance_count = list.size()
		for k in list.size():
			mm.set_instance_transform(k, list[k][0])
			if small:
				mm.set_instance_custom_data(k, list[k][1])
			else:
				mm.set_instance_color(k, list[k][1])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		# The range counts from the middle of the chunk, the plants' own reach from the plant.
		mi.visibility_range_end = (float(REACH[kind]) + FLORA_CHUNK * 0.75) if small else float(BIG_RANGE[kind])
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if small else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(mi)
		draw_items += 1
	_lists.clear()


func _water(cells: Array[Vector2i], level: float) -> void:
	var squares := {}                  # every square of the grid with a corner under water
	for c in cells:
		for d: Vector2i in [Vector2i.ZERO, Vector2i.LEFT, Vector2i.UP, Vector2i(-1, -1)]:
			squares[c + d] = true
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	for q: Vector2i in squares:
		for d: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
			var p := _at(q + d)
			st.set_color(Color(clampf((level - float(_sim.FieldHeightAt(p))) / 0.6, 0.0, 1.0), 0, 0))
			p.y = level
			st.add_vertex(p)
	st.index()
	var mesh := st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://godot/assets/track/water.gdshader")
	mesh.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.name = "Pond%d" % get_child_count()
	mi.mesh = mesh
	mi.visibility_range_end = 1600.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


# ------------------------------------------------------------------- meshes --

static func _flora_mesh(kind: String) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var green := Color(0.34, 0.46, 0.20)
	match kind:
		"flower":                      # five stems in a loose bunch, each with a four-cornered head
			for k in 5:
				var a := k * 2.39996
				var foot := Vector3(cos(a), 0, sin(a)) * 0.24 * sqrt(k + 0.4)
				var head := foot + Vector3(rng.randf_range(-0.07, 0.07), rng.randf_range(0.30, 0.52), rng.randf_range(-0.07, 0.07))
				_leaf(st, foot - Vector3(0.02, 0, 0), foot + Vector3(0.02, 0, 0.01), head, green, 0.0)
				var u := Vector3(cos(a * 1.7), 0.35, sin(a * 1.7)) * 0.125
				var v := Vector3(-sin(a * 1.7), 0.2, cos(a * 1.7)) * 0.125
				_leaf(st, head - u, head + v, head + u, Color.WHITE, 1.0)
				_leaf(st, head - u, head + u, head - v, Color.WHITE, 1.0)
		"fern":                        # eight fronds arching out
			for k in 8:
				var a := TAU * k / 8.0 + rng.randf_range(-0.2, 0.2)
				var out := Vector3(cos(a), 0, sin(a))
				var side := Vector3(-out.z, 0, out.x) * 0.15
				var top := out * 0.42 + Vector3(0, rng.randf_range(0.42, 0.58), 0)
				var tip := out * rng.randf_range(0.80, 0.98) + Vector3(0, 0.24, 0)
				var c := green.lerp(Color(0.44, 0.58, 0.24), rng.randf())
				_leaf(st, Vector3.ZERO, top - side, top + side, c.darkened(0.2), 0.0)
				_leaf(st, top - side, tip, top + side, c, 0.0)
		"reed":                        # tall blades and three bulrushes
			for k in 10:
				var a := k * 2.39996
				var foot := Vector3(cos(a), 0, sin(a)) * 0.20 * sqrt(k)
				var tall := rng.randf_range(1.1, 1.8)
				_leaf(st, foot - Vector3(0.05, 0, 0.03), foot + Vector3(0.05, 0, -0.03), foot * 1.35 + Vector3(0, tall, 0), Color(0.45, 0.53, 0.27).darkened(rng.randf() * 0.25), 0.0)
				if k % 3 == 0:
					var h := foot * 1.2 + Vector3(0, tall * 0.92, 0)
					for d: Vector3 in [Vector3(0.05, 0, 0), Vector3(0, 0, 0.05)]:
						_leaf(st, h - d, h + d, h + Vector3(0, 0.34, 0), Color.WHITE, 1.0)
		"lily":                        # five pads and one flower
			for k in 5:
				var a := k * 2.39996
				var mid := Vector3(cos(a), 0, sin(a)) * 0.42 * sqrt(k)
				var r := rng.randf_range(0.20, 0.32)
				var c := Color(0.30, 0.45, 0.20).lerp(Color(0.42, 0.52, 0.24), rng.randf())
				for n in 5:               # a wedge is missing, as on the real leaf
					var b0 := a + TAU * n / 6.0
					var b1 := a + TAU * (n + 1) / 6.0
					_leaf(st, mid, mid + Vector3(cos(b0), 0, sin(b0)) * r, mid + Vector3(cos(b1), 0, sin(b1)) * r, c, 0.0)
			for n in 5:
				var b := TAU * n / 5.0
				var o := Vector3(cos(b), 0, sin(b))
				_leaf(st, Vector3(-o.z, 0, o.x) * 0.05, Vector3(o.z, 0, -o.x) * 0.05, o * 0.13 + Vector3(0, 0.12, 0), Color.WHITE, 1.0)
	var mesh := st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://godot/assets/track/flora.gdshader")
	mat.set_shader_parameter("reach", REACH[kind])
	mat.set_shader_parameter("sway", 0.0 if kind == "lily" else 0.06)
	mesh.surface_set_material(0, mat)
	return mesh


static func _leaf(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color, petal: float) -> void:
	st.set_color(col)
	st.set_uv(Vector2(0, petal))
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)


static func _big_mesh(kind: String) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bark := Color(0.38, 0.31, 0.24)
	match kind:
		"oak":                         # short thick trunk, crown far wider than it is tall
			var lo := Color(0.22, 0.33, 0.13)
			var hi := Color(0.46, 0.56, 0.22)
			ValeScenery._trunk(st, 0.55, 0.38, 3.4, bark)
			for k in 4:
				var a := TAU * k / 4.0 + 0.5
				ValeScenery._stem(st, Vector3(0, 2.4, 0), Vector3(cos(a) * 3.4, 5.2, sin(a) * 3.4), 0.22, bark)
			ValeScenery._blob(st, Vector3(0, 7.2, 0), Vector3(4.6, 3.2, 4.4), lo, hi, 51, false)
			for k in 4:
				var a := TAU * k / 4.0 + 0.5
				ValeScenery._blob(st, Vector3(cos(a) * 3.9, 5.7 + 0.5 * (k % 2), sin(a) * 3.9), Vector3(2.6, 1.8, 2.5), lo, hi.darkened(0.06), 52 + k, true)
		"willow":                      # a bell of hanging branches with a ragged hem
			var lo := Color(0.30, 0.41, 0.17)
			var hi := Color(0.52, 0.62, 0.28)
			ValeScenery._trunk(st, 0.45, 0.32, 4.4, bark)
			var seg := 14
			for k in seg:
				var ring: Array[Array] = [[], []]
				for e in 2:
					var n := (k + e) % seg
					var out := Vector3(cos(TAU * n / seg), 0, sin(TAU * n / seg))
					var bulge := 1.0 + 0.10 * (n % 2) + 0.05 * sin(n * 2.3)
					ring[e] = [Vector3(0, 7.9, 0), out * 2.3 * bulge + Vector3(0, 7.2, 0), out * 3.5 * bulge + Vector3(0, 5.2, 0),
						out * 3.8 * bulge + Vector3(0, 1.1 + 1.5 * (n % 2), 0), Vector3(0, 4.6, 0)]
				var mid := Vector3(cos(TAU * (k + 0.5) / seg), 0.25, sin(TAU * (k + 0.5) / seg))
				ValeScenery._tri(st, ring[0][0], ring[0][1], ring[1][1], lo, hi, 1.0, 7.5, Vector3.UP)
				for h: int in [1, 2]:
					ValeScenery._tri(st, ring[0][h], ring[1][h], ring[1][h + 1], lo, hi, 1.0, 7.5, mid)
					ValeScenery._tri(st, ring[0][h], ring[1][h + 1], ring[0][h + 1], lo, hi, 1.0, 7.5, mid)
				ValeScenery._tri(st, ring[0][3], ring[1][3], ring[0][4], lo.darkened(0.35), lo.darkened(0.35), 0.0, 1.0, Vector3.DOWN)
		"hawthorn":                    # small tree, blossom on the upper side of each branch
			var lo := Color(0.24, 0.35, 0.14)
			var hi := Color(0.93, 0.92, 0.84)
			ValeScenery._trunk(st, 0.2, 0.13, 2.0, bark)
			ValeScenery._blob(st, Vector3(0, 3.0, 0), Vector3(1.9, 1.5, 1.8), lo, lo.lerp(hi, 0.8), 71, false)
			for k in 5:
				var a := TAU * k / 5.0
				ValeScenery._blob(st, Vector3(cos(a) * 1.25, 2.7 + 0.45 * (k * 2 % 3), sin(a) * 1.25), Vector3(1.05, 0.75, 1.0), lo, hi, 72 + k, true)
			ValeScenery._blob(st, Vector3(0.2, 4.2, -0.1), Vector3(1.1, 0.75, 1.0), lo, hi, 78, true)
		"snag":                        # dead tree: bare pale limbs
			var pale := Color(0.58, 0.54, 0.48)
			ValeScenery._trunk(st, 0.34, 0.14, 5.6, pale)
			for k in 7:
				var a := k * 2.39996
				var y := 2.3 + 0.55 * k
				var tip := Vector3(cos(a), 0, sin(a)) * (2.3 - 0.2 * k) + Vector3(0, y + 1.5, 0)
				ValeScenery._stem(st, Vector3(0, y, 0), tip, 0.11, pale)
				var from := tip * 0.55 + Vector3(0, y * 0.45, 0)
				ValeScenery._stem(st, from, from + Vector3(cos(a + 1.1) * 0.8, 0.9, sin(a + 1.1) * 0.8), 0.06, pale)
		"boulder":                     # one stone and a smaller one against it
			ValeScenery._blob(st, Vector3(0, 0.45, 0), Vector3(1.05, 0.85, 0.9), Color(0.38, 0.38, 0.37), Color(0.68, 0.68, 0.64), 81, true)
			ValeScenery._blob(st, Vector3(0.95, 0.2, 0.45), Vector3(0.55, 0.45, 0.5), Color(0.38, 0.38, 0.37), Color(0.62, 0.62, 0.58), 82, true)
		"crag":                        # a leaning group of tall stones
			var lo := Color(0.34, 0.34, 0.35)
			var hi := Color(0.68, 0.67, 0.63)
			ValeScenery._blob(st, Vector3(0, 1.6, 0), Vector3(1.7, 3.0, 1.4), lo, hi, 91, true)
			ValeScenery._blob(st, Vector3(1.35, 0.9, 0.5), Vector3(1.4, 2.0, 1.3), lo, hi.darkened(0.06), 92, true)
			ValeScenery._blob(st, Vector3(-1.3, 0.7, -0.4), Vector3(1.5, 1.7, 1.5), lo, hi.darkened(0.10), 93, true)
			ValeScenery._blob(st, Vector3(0.2, 0.4, -1.3), Vector3(1.6, 1.2, 1.2), lo, hi.darkened(0.04), 94, true)
		"log", "stump":
			var cut := Color(0.72, 0.58, 0.40)
			var moss := Color(0.34, 0.43, 0.20)
			var lying := kind == "log"
			var half := 2.4
			var r := 0.32
			for k in 8:
				var a0 := TAU * k / 8.0
				var a1 := TAU * (k + 1) / 8.0
				if lying:
					var a := Vector3(cos(a0) * r, sin(a0) * r + r, -half)
					var b := Vector3(cos(a1) * r, sin(a1) * r + r, -half)
					var along := Vector3(0, 0, 2.0 * half)
					var out := Vector3(cos(a0) + cos(a1), sin(a0) + sin(a1), 0)
					var c := moss if out.y > 1.2 else bark
					ValeScenery._tri(st, a, b, b + along, c, c, 0, 1, out)
					ValeScenery._tri(st, a, b + along, a + along, c, c, 0, 1, out)
					for z: float in [-half, half]:
						var mid := Vector3(0, r, z)
						ValeScenery._tri(st, mid, Vector3(a.x, a.y, z), Vector3(b.x, b.y, z), cut, cut, 0, 1, Vector3(0, 0, z))
				else:
					var a := Vector3(cos(a0), 0, sin(a0))
					var b := Vector3(cos(a1), 0, sin(a1))
					var up := Vector3(0, 0.55, 0)
					ValeScenery._tri(st, a * 0.52, b * 0.52, b * 0.36 + up, bark, bark, 0, 1, a + b)
					ValeScenery._tri(st, a * 0.52, b * 0.36 + up, a * 0.36 + up, bark, bark, 0, 1, a + b)
					ValeScenery._tri(st, up, a * 0.36 + up, b * 0.36 + up, cut, cut, 0, 1, Vector3.UP)
			if lying:
				ValeScenery._stem(st, Vector3(0, 0.4, 0.8), Vector3(0.7, 1.2, 1.2), 0.09, bark)
	var mesh := st.commit()
	mesh.surface_set_material(0, ValeScenery._foliage_material())
	return mesh
