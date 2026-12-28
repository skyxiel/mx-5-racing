class_name StageScenery
extends CircuitScenery
## Trees and hedges of a British stage. The map is several kilometres across but the car only ever sees it from one road, so
## the woods are full beside the road and thin out with distance: a tenth of the trees, and it looks the same from the car.

const CELL := 24.0
const REACH := 420.0                  ## [m] from the road: beyond it only a few trees stand in for a wood

var _near := {}                       ## Vector2i -> metres to the road, in CELL steps


func build_stage(track: TrackGeometry, ground: Node3D, scene: Dictionary) -> void:
	var n := int(REACH / CELL)
	var step := maxi(1, int(CELL * 0.8 / (track.length / track.size())))
	for i in range(0, track.size(), step):
		var c := Vector2i(floori(track.points[i].x / CELL), floori(track.points[i].z / CELL))
		for x in range(-n, n + 1):
			for z in range(-n, n + 1):
				var key := c + Vector2i(x, z)
				var d := Vector2(x, z).length() * CELL
				if d < float(_near.get(key, INF)):
					_near[key] = d
	build_circuit(ground, scene, null)       # nothing here to hit: the edge of the stage stops the car first


func _share(p: Vector3) -> float:
	var d := float(_near.get(Vector2i(floori(p.x / CELL), floori(p.z / CELL)), INF))
	return 0.9 if d < 60.0 else (0.40 if d < 130.0 else (0.12 if d < REACH else 0.015))


func _plant_woods(ground: Node3D, _obstacles: RefCounted) -> void:
	var stand := _wood_noise()
	var r: Vector4 = ground.GroundRect()
	var dens: float = DENSITY.get(foliage, 1.0)
	for i in int(r.z / MARGIN_CELL):
		for k in int(r.w / MARGIN_CELL):
			var p := Vector3(r.x + (i + _rng.randf()) * MARGIN_CELL, 0.0, r.y + (k + _rng.randf()) * MARGIN_CELL)
			var roll := _rng.randf()
			var share := _share(p) * dens
			if roll > share:
				continue
			roll /= share
			var deep: float = ground.WoodAt(p)
			if deep < -7.0 and roll > 0.035 or not _grass(ground, p, 3.0) or _blocked(p):
				continue
			var pick := _rng.randf()
			var s := _rng.randf_range(0.8, 1.4)
			if deep > 0.5:
				var conifers := stand.get_noise_2d(p.x * 0.8 + 900.0, p.z * 0.8) > -0.25      # British forestry: mostly spruce
				_plant(ground, p, "conifer" if conifers and pick < 0.92 else _broadleaf(pick), s, _rng, null)
				if deep < 6.0 and roll < 0.4:
					_clump(ground, p + Vector3(3.0, 0, 2.0), _rng, 1 + int(pick * 2.0))
			elif deep > -7.0:
				if roll < 0.30:
					_clump(ground, p, _rng, 1 + int(pick * 3.0))
			elif roll < 0.006:
				_plant(ground, p, _broadleaf(pick), s, _rng, null)
			else:
				_clump(ground, p, _rng, 1 + int(pick * 2.0))
