class_name FlagMarshals
extends Node3D
## The starter on the rostrum and a marshal in front of every post, each with the flag that belongs there (ADR-071).
## Where the posts stand is made up (CircuitDressing); which flag they wave comes from the race.

const OVERALLS := Color(0.90, 0.42, 0.08)
const DARK := Color(0.12, 0.12, 0.13)
const SIZE := Vector2(1.5, 1.05)       ## [m] larger than a real one, to be seen from a car

var _posts: Array[Dictionary] = []      ## {i: lap sample, starter, arm: Node3D, cloth: MeshInstance3D, kind}
var _looks := {}                        ## kind -> material
var _clock := 0.0


func build(track: TrackGeometry, dressing: CircuitDressing) -> void:
	name = "FlagMarshals"
	var people: Array = []
	_stand(people, track, 0, dressing.start.rostrum, true)
	for p: Array in dressing.marshal_at:
		_stand(people, track, p[0], p[1], false)
	PropMesh.spread(self, TracksideModels.person(TracksideModels.Pose.STANDING, true, true), TracksideModels.person(TracksideModels.Pose.STANDING, false, true), people, 100.0, 700.0)


func _stand(people: Array, track: TrackGeometry, i: int, at: Vector3, starter: bool) -> void:
	var face := -track.tangents[i]       # looks at the cars coming
	var stand := Transform3D(Basis(Vector3.UP, atan2(face.x, face.z)), at)
	people.append([stand, OVERALLS])
	var arm := Node3D.new()
	arm.transform = stand * Transform3D(Basis(), Vector3(0.26, 1.35, 0.12))
	add_child(arm)
	var swing := Node3D.new()
	arm.add_child(swing)
	var pole := TrackMesh.new()
	pole.bar(Vector3(0, -0.1, 0), Vector3(0, 1.75, 0), 0.02, 0.02, DARK, 5)
	pole.finish(swing, "Pole", 500.0, false)
	var cloth := MeshInstance3D.new()
	var m := QuadMesh.new()
	m.size = SIZE
	m.subdivide_width = 10
	cloth.mesh = m
	cloth.position = Vector3(SIZE.x * 0.5, 1.75 - SIZE.y * 0.5, 0)
	cloth.extra_cull_margin = 0.5
	cloth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	swing.add_child(cloth)
	arm.visible = false
	_posts.append({"i": i, "starter": starter, "arm": arm, "swing": swing, "cloth": cloth, "kind": FlagLook.NONE})


func posts() -> int:
	return _posts.size()


## How many hold out this flag now.
func showing(kind: int) -> int:
	return _posts.filter(func(p: Dictionary) -> bool: return p.kind == kind).size()


func refresh(grid: Node) -> void:
	for p in _posts:
		var kind: int = grid.FlagAt(p.i, p.starter)
		if kind == p.kind:
			continue
		p.kind = kind
		(p.arm as Node3D).visible = kind != FlagLook.NONE
		if kind != FlagLook.NONE:
			if not _looks.has(kind):
				_looks[kind] = FlagLook.material(FlagLook.WORLD, kind)
			(p.cloth as MeshInstance3D).material_override = _looks[kind]


func wave(delta: float) -> void:
	_clock += delta
	for p in _posts:
		if p.kind != FlagLook.NONE:
			(p.swing as Node3D).rotation.z = -0.35 + 0.45 * sin(_clock * 5.0 + float(p.i))
