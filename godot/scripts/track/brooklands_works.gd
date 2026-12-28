class_name BrooklandsWorks
extends Node3D
## What only Brooklands has: the Finishing Straight, which left the lap at the Fork and climbed to the foot of the Members'
## Banking, and the Members' Bridge over that banking. Places: tools/track/build_brooklands.py. The bridge's looks are made up.
## Looks only: the barrier of the Outer Circuit runs in front of both.

const IRON := Color(0.22, 0.34, 0.26)
const DECK := Color(0.46, 0.38, 0.30)
const CONCRETE := Color(0.60, 0.58, 0.53)


func build(track: TrackGeometry, ground: Node3D) -> void:
	name = "BrooklandsWorks"
	_finishing_straight(track.meta.finishing_straight)
	_members_bridge(track, ground)


func _finishing_straight(d: Dictionary) -> void:
	var pts: Array = d.xyz_m
	var half := float(d.half_m)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var a := TrackGeometry.iso_to_godot(Vector3(pts[0][0], pts[0][1], pts[0][2]))
	var e := TrackGeometry.iso_to_godot(Vector3(pts[-1][0], pts[-1][1], pts[-1][2]))
	var left := Vector3.UP.cross((e - a) * Vector3(1, 0, 1)).normalized() * half
	var rng := RandomNumberGenerator.new()
	rng.seed = 1908
	for k in pts.size() - 1:
		var p := TrackGeometry.iso_to_godot(Vector3(pts[k][0], pts[k][1], pts[k][2]))
		var q := TrackGeometry.iso_to_godot(Vector3(pts[k + 1][0], pts[k + 1][1], pts[k + 1][2]))
		var col := CONCRETE.darkened(rng.randf_range(0.0, 0.12))
		for v: Vector3 in [p - left, p + left, q + left, p - left, q + left, q - left]:
			st.set_color(col)
			st.set_normal(Vector3.UP)
			st.add_vertex(v + Vector3.DOWN * 0.03)             # just under the lap where the two meet
	var mi := MeshInstance3D.new()
	mi.name = "FinishingStraight"
	mi.mesh = st.commit()
	mi.material_override = TrackBuilder._road_material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## Footbridge of iron lattice, 5 m clear of the lip, from the hill inside to the bank outside.
func _members_bridge(track: TrackGeometry, ground: Node3D) -> void:
	var i := posmod(roundi(float(track.meta.members_bridge_s_m) / (track.length / track.size())), track.size())
	var lip := track.at(i, -track.half_width_right[i])
	var y := lip.y + 5.0
	var out := -track.left_normal(i)
	var x0 := -track.half_width_left[i] - 13.0
	var x1 := track.half_width_right[i] + 9.0
	var t := TrackMesh.new()
	t.stand(Vector3(track.points[i].x, 0.0, track.points[i].z), track.tangents[i])       # x runs across the road
	var s := signf((t.at.basis * Vector3.RIGHT).dot(out))
	t.box(Vector3(x1 - x0, 0.25, 2.6), Vector3(s * (x0 + x1) * 0.5, y, 0), DECK, true)
	var bays := 14
	for z: float in [-1.35, 1.35]:
		for h: float in [0.1, 1.7]:
			t.box(Vector3(x1 - x0, 0.14, 0.12), Vector3(s * (x0 + x1) * 0.5, y + h, z), IRON, true)
		for b in bays:
			var a := s * lerpf(x0, x1, float(b) / bays)
			var e := s * lerpf(x0, x1, float(b + 1) / bays)
			t.bar(Vector3(a, y + 0.1, z), Vector3(e, y + 1.7, z), 0.05, 0.05, IRON, 4, false)
			t.bar(Vector3(a, y + 1.7, z), Vector3(e, y + 0.1, z), 0.05, 0.05, IRON, 4, false)
	for x: float in [x0 + 0.6, x1 - 0.6]:
		var foot := float(ground.FieldHeightAt(t.at * Vector3(s * x, 0, 0)))
		for z: float in [-1.2, 1.2]:
			t.box(Vector3(0.5, y - foot + 1.0, 0.5), Vector3(s * x, (y + foot) * 0.5 - 0.5, z), CONCRETE)
	t.finish(self, "MembersBridge")
