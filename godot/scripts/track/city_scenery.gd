class_name CityScenery
extends CircuitScenery
## Street trees and park trees of a street circuit: one where the map has one, none made up. Palms where the city has palms.


func build_city(ground: Node3D, scene: Dictionary, city: String) -> void:
	_rng.seed = 20261228
	var palms: Array = []
	for q: Array in scene.get("trees", []):
		var p := Vector3(-float(q[1]), 0, -float(q[0]))
		if city == "monaco":
			p.y = float(ground.FieldHeightAt(p)) - 0.1
			palms.append([Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * _rng.randf_range(0.8, 1.25)), p), Color.WHITE])
		else:
			_plant(ground, p, _broadleaf(_rng.randf() * 0.8), _rng.randf_range(0.9, 1.4), _rng, null)
	tree_count += palms.size()
	PropMesh.spread(self, _palm(9), _palm(5), palms, 60.0, 600.0)
	_commit()
	print("SCENERY %d trees, %d multimeshes" % [tree_count, draw_items])


static func _palm(leaves: int) -> Mesh:
	var t := PropMesh.new()
	var bark := Color(0.47, 0.38, 0.28)
	t.bar(Vector3(0, -0.3, 0), Vector3(0.15, 4.0, 0), 0.24, 0.18, bark, 5, false)
	t.bar(Vector3(0.15, 4.0, 0), Vector3(0.4, 7.4, 0), 0.18, 0.15, bark, 5, false)
	var top := Vector3(0.4, 7.4, 0)
	for k in leaves:
		var a := TAU * k / leaves
		var o := Vector3(cos(a), 0, sin(a))
		var w := Vector3(-o.z, 0, o.x)
		var col := Color(0.34, 0.47, 0.20) if k % 2 == 0 else Color(0.42, 0.54, 0.24)
		var m := top + o * 1.4 + Vector3.UP * (0.7 if k % 2 == 0 else 0.3)
		var e := top + o * 2.9 + Vector3.DOWN * (0.5 if k % 2 == 0 else 1.2)
		t.quad(top, m - w * 0.42, e, m + w * 0.42, Vector3.UP, col)
	return t.mesh()
