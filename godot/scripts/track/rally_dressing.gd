class_name RallyDressing
extends Node3D
## What marks out the rally stage: start and finish arches, split boards, corner arrows, and tape
## across the trails that are not part of it. The arch legs and board posts stop the car; the tape is only tape.

const RANGE := 450.0           ## [m] visible from
const YELLOW := Color(0.95, 0.76, 0.08)
const BLACK := Color(0.05, 0.05, 0.06)
const RED := Color(0.80, 0.09, 0.10)
const WHITE := Color(0.93, 0.93, 0.91)

var _track: TrackGeometry
var _sim: Node
var _solid: RefCounted
var solids := 0                 ## legs and posts the car can hit
var _mats := {}
var placed_boards := 0
var _stage: StageDressing        ## the edges of a British stage; null on Vale


## stage: the edges of a British stage; its boards then stand behind them, where nobody can hit them.
func build(track: TrackGeometry, sim: Node, obstacles: RefCounted = null, stage: StageDressing = null) -> void:
	_track = track
	_stage = stage
	_solid = obstacles
	_sim = sim
	name = "RallyDressing"
	_arch(0.0, "START", Color(0.10, 0.45, 0.20))
	_arch(track.finish_s, "FINISH", RED)
	for k in range(1, track.sector_starts.size()):
		_split(track.sector_starts[k], "SPLIT %d" % k)
	for b: Dictionary in track.meta.get("boards", []) if not stage is TougeDressing else []:       # a pass has its own signs
		_corner_board(float(b.s_m), String(b.dir) == "right", bool(b.hairpin))
	for c: Dictionary in track.meta.get("closed_trails", []):
		_tape(TrackGeometry.iso_to_godot(Vector3(c.xy[0], c.xy[1], 0.0)), float(c.yaw_rad), float(c.half_width_m) + 0.4)


func _index(s: float) -> int:
	for i in _track.size():
		if _track.s_values[i] >= s:
			return i
	return _track.size() - 1


func _ground(p: Vector3) -> Vector3:
	var h: float = _sim.FieldHeightAt(p) if _sim != null else p.y
	return Vector3(p.x, h if not is_nan(h) else p.y, p.z)


## A node on the ground at p whose +z side faces back along `dir`, towards the arriving car.
func _stand(p: Vector3, dir: Vector3) -> Node3D:
	var n := Node3D.new()
	add_child(n)
	n.position = _ground(p)
	n.rotation.y = atan2(-dir.x, -dir.z)
	return n


func _box(parent: Node3D, size: Vector3, at: Vector3, col: Color, roll := 0.0) -> void:
	if not _mats.has(col):
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		m.roughness = 0.8
		_mats[col] = m
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = _mats[col]
	mi.position = at
	mi.rotation.z = roll
	mi.visibility_range_end = RANGE
	parent.add_child(mi)


func _text(parent: Node3D, text: String, at: Vector3, height: float, col: Color) -> void:
	for back in [false, true]:
		var l := Label3D.new()
		l.text = text
		l.font_size = 96
		l.pixel_size = height / 96.0
		l.outline_size = 0
		l.modulate = col
		l.double_sided = false
		l.position = at if not back else Vector3(at.x, at.y, -at.z)
		l.rotation.y = PI if back else 0.0
		l.visibility_range_end = RANGE
		parent.add_child(l)


func _arch(s: float, text: String, col: Color) -> void:
	var i := _index(s)
	var n := _stand(_track.points[i], _track.tangents[i])
	var half := _track.half_width_left[i] + (1.3 if _stage == null else maxf(_stage.verge_at(i, 1.0), _stage.verge_at(i, -1.0)) + 0.5)
	for side: float in [-1.0, 1.0]:
		var foot := _ground(n.to_global(Vector3(side * half, 0, 0))).y - n.position.y
		_box(n, Vector3(0.5, 4.6 - foot, 0.5), Vector3(side * half, (4.6 + foot) * 0.5, 0), col)
		_stop(n, side * half, 0.28)
	_box(n, Vector3(half * 2.0 + 0.5, 1.0, 0.5), Vector3(0, 4.4, 0), col)
	_text(n, text, Vector3(0, 4.4, 0.27), 0.75, WHITE)


func _split(s: float, text: String) -> void:
	var i := _index(s)
	var side := _free_side(i, _track.left_normal(i))
	if side == Vector3.INF:
		return
	var n := _stand(side, _track.tangents[i])
	_posts(n)
	_box(n, Vector3(1.9, 0.6, 0.05), Vector3(0, 1.5, 0), WHITE)
	_text(n, text, Vector3(0, 1.5, 0.04), 0.4, BLACK)


## Yellow board with arrows on the outside of the corner, facing the car on its way in.
func _corner_board(s: float, right: bool, hairpin: bool) -> void:
	var i := _index(s)
	var at := _free_side(i, _track.left_normal(i) * (1.0 if right else -1.0))
	if at == Vector3.INF:
		return
	var from := _track.points[_index(maxf(s - 22.0, 0.0))]
	var n := _stand(at, Vector3(at.x - from.x, 0, at.z - from.z).normalized())
	_posts(n)
	_box(n, Vector3(1.9, 0.75, 0.05), Vector3(0, 1.45, 0), YELLOW)
	var dir := 1.0 if right else -1.0
	var count := 3 if hairpin else 2
	for k in count:
		var x := (k - (count - 1) * 0.5) * 0.5
		for up: float in [-1.0, 1.0]:
			_box(n, Vector3(0.42, 0.12, 0.03), Vector3(x, 1.45 + up * 0.135, 0.035), BLACK, -up * dir * 0.72)
	placed_boards += 1


## The car hits something round of this radius, x to the side of n.
func _stop(n: Node3D, x: float, radius: float) -> void:
	if _solid == null:
		return
	_solid.AddCircle(n.to_global(Vector3(x, 0, -0.07)), radius)
	solids += 1


func _posts(n: Node3D) -> void:
	for x: float in [-0.7, 0.7]:
		_box(n, Vector3(0.08, 1.9, 0.08), Vector3(x, 0.75, -0.07), WHITE)
		_stop(n, x, 0.05)


## A place beside sample i on grass, on the side `out` points to, clear of every part of the stage.
func _free_side(i: int, out: Vector3) -> Vector3:
	if _stage != null:
		var beside := _stage.verge_at(i, signf(out.dot(_track.left_normal(i)))) + 1.0
		var at := _track.points[i] + out * (_track.half_width_left[i] + beside)
		var near := _track.nearest_index(at)
		var gap := Vector2(at.x - _track.points[near].x, at.z - _track.points[near].z).length()
		return at + Vector3.UP * (_stage.tall() - 0.75) if gap > _track.half_width_left[near] + 0.9 else Vector3.INF
	for off: float in [1.8, 2.6, 3.6, 5.0]:
		var p := _track.points[i] + out * (_track.half_width_left[i] + off)
		if _sim != null and int(_sim.FieldSurfaceAt(p)) != 1:
			continue
		var j := _track.nearest_index(p)
		if Vector2(p.x - _track.points[j].x, p.z - _track.points[j].z).length() > _track.half_width_left[j] + 1.2:
			return p
	return Vector3.INF


## Red and white tape between two posts across a side trail (yaw in the map's own frame).
func _tape(p: Vector3, yaw_iso: float, half: float) -> void:
	var dir := TrackGeometry.iso_to_godot(Vector3(cos(yaw_iso), sin(yaw_iso), 0.0))
	var n := _stand(p, dir)
	var n_seg := 8
	var foot: Array[float] = []
	for side: float in [-1.0, 1.0]:
		foot.append(_ground(n.to_global(Vector3(side * half, 0, 0))).y - n.position.y)
		_box(n, Vector3(0.09, 1.3, 0.09), Vector3(side * half, foot[-1] + 0.55, 0), WHITE)
	var seg := 2.0 * half / n_seg
	for k in n_seg:
		var x := -half + (k + 0.5) * seg
		var y := lerpf(foot[0], foot[1], (k + 0.5) / n_seg) + 0.95
		_box(n, Vector3(seg, 0.14, 0.02), Vector3(x, y, 0), RED if k % 2 == 0 else WHITE, atan2(foot[1] - foot[0], 2.0 * half))
