class_name CircuitScenery
extends ValeScenery
## Trees, bushes, hedges and grass of a British circuit, with Vale's own plants. Woods, single trees and hedges stand where
## the map has them (cover map and scene file); which kind of tree, bushes along the edges, and the copses beyond the mapped
## area are made up.

const MARGIN_CELL := 9.5
const HEDGE_PIECE := 6.3

var _rng := RandomNumberGenerator.new()


## ground: the TerrainBuilder of this circuit; scene: its uk_*_scene.json.
func build_circuit(ground: Node3D, scene: Dictionary, obstacles: RefCounted) -> void:
	_rng.seed = 20261228
	for b: Dictionary in scene.get("buildings", []):
		var r: Array = b.r
		_keep_out.append(Vector3(-float(r[1]), -float(r[0]), 0.5 * Vector2(r[3], r[4]).length() + 2.5))
	for w: Array in scene.get("water", []):
		var box := Rect2(-float(w[0][1]), -float(w[0][0]), 0, 0)
		for q: Array in w:
			box = box.expand(Vector2(-float(q[1]), -float(q[0])))
		_keep_out.append(Vector3(box.get_center().x, box.get_center().y, box.size.length() * 0.5 + 2.0))
	_plant_woods(ground, obstacles)
	for q: Array in scene.get("trees", []):
		var p := Vector3(-float(q[1]), 0, -float(q[0]))
		if ground.FieldSurfaceAt(p) == 1:
			_plant(ground, p, _broadleaf(_rng.randf()), _rng.randf_range(0.9, 1.4), _rng, obstacles)
	for line: Array in scene.get("hedge", []):
		_hedge_line(ground, line, obstacles)
	var kart: Dictionary = scene.get("kart", {})              # the kart track's own hedge, trees and bushes (build_kart_tracks.py)
	simple_plants = not kart.is_empty()
	for q: Array in kart.get("bushes", []):
		_plant(ground, Vector3(-float(q[1]), 0, -float(q[0])), "bush", float(q[2]), _rng, null)
	for q: Array in kart.get("trees", []):
		_plant(ground, Vector3(-float(q[1]), 0, -float(q[0])), _broadleaf(_rng.randf()), float(q[2]), _rng, obstacles)
	_far_woods(ground, 1100.0 if kart.is_empty() else 320.0)
	_grass_field(ground)
	var tufts := get_node_or_null("Grass") as MultiMeshInstance3D
	var look: Dictionary = scene.get("look", {})
	if tufts != null and not look.is_empty():                  # straw-coloured tufts where the ground is straw
		var m := tufts.multimesh.mesh.surface_get_material(0) as ShaderMaterial
		for pair: Array in [["base_col", "grass_a"], ["tip_col", "grass_b"], ["dry_col", "grass_dry"]]:
			if look.has(pair[1]):
				m.set_shader_parameter(pair[0], TrackBuilder._colour(look, pair[1], Color.BLACK))
	_commit()
	print("SCENERY %d trees, %d bushes, %d hedge segments, %d multimeshes" % [tree_count, bush_count, hedge_count, draw_items])


static func _broadleaf(roll: float) -> String:
	return "round" if roll < 0.70 else ("birch" if roll < 0.92 else "poplar")


func _plant_woods(ground: Node3D, obstacles: RefCounted) -> void:
	var stand := _wood_noise()
	var r: Vector4 = ground.GroundRect()
	var dens: float = DENSITY.get(foliage, 1.0)
	for i in int(r.z / MARGIN_CELL):
		for k in int(r.w / MARGIN_CELL):
			var p := Vector3(r.x + (i + _rng.randf()) * MARGIN_CELL, 0.0, r.y + (k + _rng.randf()) * MARGIN_CELL)
			var roll := _rng.randf()
			var pick := _rng.randf()
			var deep: float = ground.WoodAt(p)
			if deep < -7.0 and roll > 0.03 * dens:
				continue
			if not _grass(ground, p, 3.0) or _blocked(p):
				continue
			var s := _rng.randf_range(0.8, 1.4)
			if deep > 0.5:
				if roll < 0.95 * dens:
					var con := stand.get_noise_2d(p.x * 0.8 + 900.0, p.z * 0.8) > 0.12
					_plant(ground, p, "conifer" if con and pick < 0.8 else _broadleaf(pick), s, _rng, obstacles)
				if deep < 6.0 and roll < 0.55 * dens:
					_clump(ground, p + Vector3(3.0, 0, 2.0), _rng, 1 + int(pick * 2.0))
			elif deep > -7.0:
				if roll < 0.30 * dens:
					_clump(ground, p, _rng, 1 + int(pick * 3.0))
			elif roll < 0.006 * dens:
				_plant(ground, p, _broadleaf(pick), s, _rng, obstacles)
			else:
				_clump(ground, p, _rng, 1 + int(pick * 2.0))


## A map hedge has a point about every 5 m: pieces of Vale's hedge along it.
func _hedge_line(ground: Node3D, line: Array, obstacles: RefCounted) -> void:
	for k in line.size() - 1:
		var a := Vector3(-float(line[k][1]), 0, -float(line[k][0]))
		var b := Vector3(-float(line[k + 1][1]), 0, -float(line[k + 1][0]))
		var q := (a + b) * 0.5
		var t := b - a
		if t.length() < 1.0 or ground.FieldSurfaceAt(q) != 1:
			continue
		a.y = ground.FieldHeightAt(a)
		b.y = ground.FieldHeightAt(b)
		q.y = ground.FieldHeightAt(q)
		var yaw := atan2(-t.x, -t.z)
		var basis_ := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, atan2(b.y - a.y, t.length())) * Basis.from_scale(Vector3(1, 1, t.length() / HEDGE_PIECE * 1.04))
		_add(q, "hedge", Transform3D(basis_, q), Color(1, 1, 1))
		hedge_count += 1
		if obstacles != null:
			obstacles.AddHedge(q, yaw, t.length() * 0.5)


## Copses on the land beyond the map, so that the horizon is not bare. Only looks; nobody drives there.
func _far_woods(ground: Node3D, out: float) -> void:
	var copse := _wood_noise()
	copse.seed = 77
	copse.frequency = 0.0035
	var r: Vector4 = ground.GroundRect()
	var dens: float = DENSITY.get(foliage, 1.0)
	var cell := 19.0
	for i in int((r.z + 2.0 * out) / cell):
		for k in int((r.w + 2.0 * out) / cell):
			var p := Vector3(r.x - out + (i + _rng.randf()) * cell, 0, r.y - out + (k + _rng.randf()) * cell)
			var roll := _rng.randf()
			var pick := _rng.randf()
			if p.x > r.x - 15.0 and p.x < r.x + r.z + 15.0 and p.z > r.y - 15.0 and p.z < r.y + r.w + 15.0:
				continue
			var wood := smoothstep(0.22, 0.36, copse.get_noise_2d(p.x, p.z))
			if roll > maxf(0.9 * wood, 0.02) * dens:
				continue
			var h: float = ground.FarHeightAt(p)
			if h < float(ground.SeaLevel) + 1.5:
				continue
			var s := _rng.randf_range(1.1, 1.7)
			var col := Color.from_hsv(_rng.randf_range(0.20, 0.31), _rng.randf_range(0.10, 0.30), _rng.randf_range(0.82, 1.0))
			p.y = h - 0.5
			_add(p, _broadleaf(pick) if pick < 0.7 else "conifer", Transform3D(Basis(Vector3.UP, pick * TAU).scaled(Vector3(s, s, s)), p), col)
			tree_count += 1
