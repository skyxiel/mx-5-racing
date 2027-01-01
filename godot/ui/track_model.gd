class_name TrackModel
extends SubViewport
## The track in the track builder as a model to look round (ADR-185): land, road, barriers, bridges, trees and buildings. The road
## follows every change at once; the land is worked out on a thread a moment after the last one, and until then the road is drawn
## over the old land. Simple shapes without textures, and a picture is only drawn when something has moved.
## x = east, y = up, z = south [m].

const FOV := 50.0
const WAIT_MS := 250                  ## after the last change before the land is made again
const ROAD := Color(0.22, 0.22, 0.24)
const DIRT := Color(0.46, 0.33, 0.21)
const LINE := Color(0.88, 0.88, 0.86)
const WOOD := Color(0.20, 0.33, 0.15)

signal drawn                          ## the land is new

var camera := Camera3D.new()
var fresh := false                    ## the land belongs to the road as it is now
var _road := MeshInstance3D.new()
var _land := Node3D.new()
var _mat: StandardMaterial3D
var _road_mat: StandardMaterial3D
var _track: Dictionary = {}
var _shape: Dictionary = {}
var _due := 0
var _task := -1
var _got: Dictionary = {}
var _asked := ""


func _init() -> void:
	own_world_3d = true
	msaa_3d = Viewport.MSAA_4X
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.56, 0.70, 0.80)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.80, 0.90)
	env.ambient_light_energy = 0.55
	env.fog_enabled = true
	env.fog_light_color = Color(0.56, 0.70, 0.80)
	env.fog_density = 0.0001
	camera.environment = env
	camera.fov = FOV
	camera.near = 2.0
	camera.far = 9000.0
	add_child(camera)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, 35, 0)
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 2500.0
	add_child(sun)
	_mat = CircuitDressing._paint(Color.WHITE, 1.0)
	_road_mat = CircuitDressing._paint(Color.WHITE, 0.9)
	_road.material_override = _road_mat
	add_child(_road)
	add_child(_land)


func _exit_tree() -> void:
	if _task >= 0:                        # never leave a thread behind that still writes here
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


## The track has changed.
func show_track(track: Dictionary, shape: Dictionary) -> void:
	_track = track
	_shape = shape
	_lay_road()
	_stale(true)
	_due = Time.get_ticks_msec() + WAIT_MS
	redraw()


func redraw() -> void:
	render_target_update_mode = SubViewport.UPDATE_ONCE


func _stale(yes: bool) -> void:
	fresh = not yes
	_road_mat.no_depth_test = yes
	_road_mat.render_priority = 1 if yes else 0
	_road_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if yes else BaseMaterial3D.TRANSPARENCY_DISABLED      # drawn after the land


func _process(_delta: float) -> void:
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		if _asked == MyTracks.shape_key(_track) and not _got.is_empty():
			_put_land(_got)
			_stale(false)
			redraw()
			drawn.emit()
	elif _due > 0 and Time.get_ticks_msec() >= _due:
		_due = 0
		if (_shape.problems as Array).is_empty():
			_start()


func _start() -> void:
	_asked = MyTracks.shape_key(_track)
	var points: Array = (_track.points as Array).duplicate(true)
	var run_off: float = MyTracks.RUN_OFF[_track.run_off]
	var maker := MyTracks.maker()
	_got = {}
	_task = WorkerThreadPool.add_task(func() -> void: _got = maker.Preview(points, run_off))


## For tests and pictures: everything now, without waiting for the thread.
func finish_now() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	_due = 0
	if (_shape.problems as Array).is_empty():
		_got = MyTracks.maker().Preview(_track.points, MyTracks.RUN_OFF[_track.run_off])
		_put_land(_got)
		_stale(false)
	redraw()


func _at(i: int) -> Vector3:
	var p: Vector2 = _shape.line[i]
	return Vector3(p.x, _shape.z[i], p.y)


func _left(i: int) -> Vector3:
	var n := (_shape.line as PackedVector2Array).size()
	var d: Vector2 = (_shape.line[(i + 1) % n] - _shape.line[posmod(i - 1, n)]).normalized()
	return Vector3(d.y, 0, -d.x)


func _lay_road() -> void:
	var n := (_shape.line as PackedVector2Array).size()
	if n < 4:
		_road.mesh = null
		return
	var v := PackedVector3Array()
	var c := PackedColorArray()
	var nor := PackedVector3Array()
	var idx := PackedInt32Array()
	for i in n:                                # across: line, road, line
		var p := _at(i) + Vector3.UP * 0.05
		var l := _left(i)
		var h: float = _shape.half[i]
		var dirt: bool = _shape.dirt[i] == 1
		var road := DIRT if dirt else ROAD
		for e: Array in [[h, LINE], [h - 0.5, LINE], [h - 0.5, road], [0.5 - h, road], [0.5 - h, LINE], [-h, LINE]]:
			v.append(p + l * float(e[0]))
			c.append(road if dirt else e[1])
			nor.append(Vector3.UP)
		var a := 6 * i
		var b := 6 * ((i + 1) % n)
		for k: int in [0, 2, 4]:
			idx.append_array([a + k, a + k + 1, b + k, a + k + 1, b + k + 1, b + k])
	for i in 3:                                # the start line, wide enough to be seen from far away
		var at := v.size()
		var mid := _at(0) + Vector3.UP * 0.12
		var l := _left(0) * float(_shape.half[0])
		var ahead := Vector3.UP.cross(l).normalized()
		if i < 2:
			for q: Vector3 in [l, -l, -l - ahead * 2.0, l - ahead * 2.0]:
				v.append(mid + q + ahead * (4.0 * i))
				c.append(Color.WHITE)
				nor.append(Vector3.UP)
			idx.append_array([at, at + 1, at + 2, at, at + 2, at + 3])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = nor
	arrays[Mesh.ARRAY_COLOR] = c
	arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_road.mesh = m


func _put_land(got: Dictionary) -> void:
	for old in _land.get_children():
		old.queue_free()
	var ground := ArrayMesh.new()
	ground.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, got.land)
	_add(ground)
	_add(_barriers(got))
	var pts := PackedVector3Array()
	for i in (_shape.line as PackedVector2Array).size():
		pts.append(_at(i))
	for b: Dictionary in got.bridges:
		_add(TrackBridge.mesh(pts, _shape.half, b, String(_track.get("bridge", ""))))
	var trees: PackedVector4Array = got.trees
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _tree()
	mm.instance_count = trees.size()
	for k in trees.size():
		var t := trees[k]
		mm.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3.ONE * t.w), Vector3(t.x, t.y, t.z)))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = _mat
	_land.add_child(mi)
	var houses := TrackMesh.new()
	for h: Array in got.houses:
		houses.at = Transform3D(Basis(Vector3.UP, float(h[2])), h[1])
		var tall := 7.0 if h[0] == "stand" else 5.0
		houses.box(Vector3(h[3], tall, h[4]), Vector3(0, tall * 0.5 - 0.5, 0), Color(0.78, 0.30, 0.24) if h[0] == "stand" else Color(0.80, 0.78, 0.72))
	houses.finish(_land, "Houses", 0.0, true, _mat)


func _add(m: Mesh) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = _mat
	_land.add_child(mi)


## Two thin walls and the level grass up to them.
func _barriers(got: Dictionary) -> Mesh:
	var st := CircuitDressing._start()
	var n := (_shape.line as PackedVector2Array).size()
	var deck := {}
	for b: Dictionary in got.bridges:
		for i in range(int(b.from), int(b.to)):
			deck[i % n] = true
	for s: float in [1.0, -1.0]:
		var off: PackedFloat32Array = got.left if s > 0.0 else got.right
		for i in range(0, n, 2):
			var j := (i + 2) % n if i + 2 < n else 0
			var li := _left(i) * s
			var lj := _left(j) * s
			var a := _at(i) + li * (float(_shape.half[i]) + off[i])
			var b := _at(j) + lj * (float(_shape.half[j]) + off[j])
			if not deck.has(i) and not deck.has(j):
				CircuitDressing._quad(st, [_at(i) + li * float(_shape.half[i]), _at(j) + lj * float(_shape.half[j]), b + lj * 0.8, a + li * 0.8], Vector3.UP, Color(0.33, 0.46, 0.20))
				CircuitDressing._quad(st, [a + li * 0.8, b + lj * 0.8, b + lj * 2.5 + Vector3.DOWN * 1.2, a + li * 2.5 + Vector3.DOWN * 1.2], Vector3.UP, Color(0.29, 0.41, 0.18))
			CircuitDressing._beam(st, a, b, li, 0.0, 1.0, 0.35, Color(0.72, 0.74, 0.76))
	return st.commit()


static var _tree_mesh: Mesh


static func _tree() -> Mesh:
	if _tree_mesh == null:
		var t := TrackMesh.new()
		t.bar(Vector3.ZERO, Vector3(0, 2.0, 0), 0.35, 0.3, Color(0.34, 0.26, 0.18), 4, false)
		t.bar(Vector3(0, 1.6, 0), Vector3(0, 9.0, 0), 2.7, 0.1, WOOD, 6, false)
		_tree_mesh = t.mesh()
	return _tree_mesh
