class_name CircuitDressing
extends Node3D
## Trackside of a British circuit. From the circuit's json: how far out the barriers and the level verge go, corner names,
## distances. From its scene file: fences, walls and bridges (map data). Made up: how things look, tyre walls, catch fences,
## distance boards, marshal posts. The start line, the pit lane and the race-day props are in StartLine, PitDressing, CircuitProps.
## barrier_*_m / verge_*_m: metres outside the road edge, every `barrier_every` samples, 0 = none.

const HEIGHT := 0.75          ## [m] ASSUMED, like a road-side steel barrier
const THICK := 0.5            ## [m] half-width of the solid part: thick, so a fast car cannot step over it in one tick
const PIECE_M := 240.0        ## what runs all round the lap is cut into meshes of about this length, so only the near ones are drawn
const PLAIN_FROM := 200.0     ## [m] further away a barrier is one plain board without a shadow
const GRASS := Color(0.17, 0.27, 0.10)   ## the same as TerrainBuilder.cs
const GREY := Color(0.62, 0.64, 0.66)
const DARK := Color(0.12, 0.12, 0.13)
const WHITE := Color(0.93, 0.93, 0.92)
const RED := Color(0.78, 0.13, 0.11)
const ORANGE := Color(0.90, 0.42, 0.08)

var solids := 0
var boards := 0
var tyre_walls := 0
var posts := 0
var marshal_at: Array = []       ## [lap sample, where a marshal stands] per post
var bridges := 0

var pit: PitLane
var start: StartLine
var props: CircuitProps
var pits: PitDressing

var _track: TrackGeometry
var _every := 2
var _stands: Array[Vector3] = []
var _deck := PackedByteArray()             ## 1 where the road lies on a bridge over itself; empty = none
var _curv := PackedFloat32Array()          ## 1/m, + = left


## ground: the circuit's TerrainBuilder, buildings: its CircuitBuildings; both may be null (tests, bare road).
func build(track: TrackGeometry, obstacles: RefCounted, ground: Node3D = null, buildings: Node3D = null, scene: Dictionary = {}) -> void:
	_track = track
	pit = PitLane.of(track)
	_every = int(track.meta.get("barrier_every", 2))
	_curv = curvature(track)
	for b: Dictionary in scene.get("buildings", []):
		if b.k == "stand":
			_stands.append(Vector3(-float(b.r[1]), 0, -float(b.r[0])))
	if not (track.meta.get("bridges", []) as Array).is_empty():
		_deck.resize(track.size())
		for b: Dictionary in track.meta.bridges:
			for i in range(int(b.from), int(b.to)):
				_deck[i % track.size()] = 1
			bridges += 1
		TrackBridge.build(self, track, track.meta.bridges, String(track.meta.get("bridge_look", "")))
	var look: Material = ground.TerrainMaterial if ground != null else null
	_verge(1.0, look, ground)
	_verge(-1.0, look, ground)
	_barrier(1.0, obstacles)
	_barrier(-1.0, obstacles)
	_catch_fence(1.0)
	_catch_fence(-1.0)
	_tyres(obstacles)
	for c: Dictionary in track.meta.get("corners", []):
		_board(c, obstacles)
	_distance_boards(obstacles)
	_marshals(ground, obstacles)
	start = StartLine.new()
	add_child(start)
	start.build(track, pit, obstacles)
	if pit != null:
		pits = PitDressing.new()
		add_child(pits)
		pits.build(pit, obstacles, ground, String(track.meta.get("name", "")) == "Dunsfold")
	if ground != null:
		_lines(scene.get("fence", []), ground, false, obstacles)
		_lines(scene.get("wall", []), ground, true, obstacles)
	if buildings != null:
		for b: Dictionary in scene.get("bridges", []):
			var i := int(b.i)
			var across := absf(sin(float(b.yaw) - atan2(-_track.tangents[i].x, -_track.tangents[i].z)))
			var half := (_track.half_width_left[i] + maxf(_offset(i, 1.0, "barrier"), _offset(i, -1.0, "barrier")) + 2.0) / maxf(across, 0.4)
			buildings.Bridge(_track.points[i], float(b.yaw), minf(half, 45.0), float(b.w))
			bridges += 1
		props = CircuitProps.new()
		add_child(props)
		props.build(self, pit, ground, buildings, scene, obstacles)


## Signed bend of the centre line at every sample, smoothed over about 14 m.
static func curvature(t: TrackGeometry) -> PackedFloat32Array:
	var n := t.size()
	var out := PackedFloat32Array()
	out.resize(n)
	var ds := t.length / n
	for i in n:
		var a := t.tangents[posmod(i - 3, n)]
		var b := t.tangents[(i + 3) % n]
		out[i] = -Vector2(a.x, a.z).angle_to(Vector2(b.x, b.z)) / (6.0 * ds)
	return out


func _point(i: int, sign_: float, off: float) -> Vector3:
	var half := _track.half_width_left[i] if sign_ > 0.0 else _track.half_width_right[i]
	return _track.at(i, sign_ * (half + off))


## Metres from the road edge to the barrier or the end of the verge at sample i; 0 = none.
func _offset(i: int, sign_: float, what: String) -> float:
	var offs: Array = _track.meta.get(what + ("_left_m" if sign_ > 0.0 else "_right_m"), [])
	return float(offs[(posmod(i, _track.size()) / _every) % offs.size()]) if not offs.is_empty() else 0.0


## Ground from the road edge to just behind the barrier, at the height the physics uses there (level with the road edge),
## then down into the land, which is coarser and lies lower.
func _verge(sign_: float, look: Material, ground: Node3D = null) -> void:
	var n := _track.size()
	var rows: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array(), PackedVector3Array()]
	for i in n:
		var o := _offset(i, sign_, "verge")
		var p := _point(i, sign_, o + 0.6 if o > 0.0 else 1.5)
		var out := _track.left_normal(i) * sign_
		rows[0].append(_point(i, sign_, -0.3))
		rows[1].append(p)
		rows[2].append(p + out * 1.2 + Vector3.DOWN * 0.9 if ground == null or not _banked(i, sign_) else _foot(p, out, ground))
	var pieces := {}
	for i in n:
		if on_bridge(i):
			continue
		var j := (i + 1) % n
		var st := _piece(pieces, i)
		for r in 2:
			var quad: Array = [rows[r][i], rows[r + 1][i], rows[r + 1][j], rows[r][i], rows[r + 1][j], rows[r][j]]
			if sign_ < 0.0:                                   # the front of the sheet must face up, or the sun lights it from below
				quad.reverse()
			for v: Vector3 in quad:
				st.set_normal(Vector3.UP)
				st.add_vertex(v)
	for at: int in pieces:
		_finish(pieces[at], "Verge" + ("Left" if sign_ > 0.0 else "Right"), look if look != null else _paint(GRASS, 1.0), 0.0, false)


func on_bridge(i: int) -> bool:
	return not _deck.is_empty() and _deck[posmod(i, _deck.size())] == 1


## The mesh for the stretch of the lap that sample i is in.
func _piece(pieces: Dictionary, i: int) -> SurfaceTool:
	var at := int(i * _track.length / _track.size() / PIECE_M)
	if not pieces.has(at):
		pieces[at] = _start()
	return pieces[at]


## The high side of a curved banking.
func _banked(i: int, sign_: float) -> bool:
	return not _track.bowl.is_empty() and _track.bowl[i] * sign_ > 0.05


## Where the earth behind a banking, sloping at 1 in 1.4, meets the land.
static func _foot(p: Vector3, out: Vector3, ground: Node3D) -> Vector3:
	var d := 1.2
	while d < 30.0 and p.y - 0.7 * d > float(ground.FieldHeightAt(p + out * d)):
		d += 0.8
	return p + out * d + Vector3.DOWN * (0.7 * d + 0.5)


## Steel barrier: two ribs on posts, solid for the car.
func _barrier(sign_: float, obstacles: RefCounted) -> void:
	var near := {}
	var far := {}
	var n := _track.size()
	for i in range(0, n, _every):
		var j := (i + _every) % n if i + _every < n else 0
		var o1 := _offset(i, sign_, "barrier")
		var o2 := _offset(j, sign_, "barrier")
		if o1 <= 0.0 or o2 <= 0.0 or absf(o1 - o2) > 3.0:
			continue
		var a := _point(i, sign_, o1)
		var b := _point(j, sign_, o2)
		var along := b - a
		along.y = 0.0
		if along.length() < 0.2:
			continue
		var out := _away(i, sign_, along)
		if pit != null and (pit.is_front(i, sign_) or pit.is_front(j, sign_)):       # garages stand here
			_solid(obstacles, a, b, out)
			continue
		var st := _piece(near, i)
		_beam(st, a, b, out, 0.22, 0.44, 0.07, GREY)
		_beam(st, a, b, out, 0.53, HEIGHT, 0.07, GREY)
		_beam(st, a + out * 0.05, b + out * 0.05, out, 0.44, 0.53, 0.02, GREY.darkened(0.45))
		_beam(st, a + out * 0.08, a + out * 0.08 + along.normalized() * 0.12, out, -0.4, HEIGHT - 0.04, 0.12, GREY.darkened(0.25))
		_beam(_piece(far, i), a, b, out, 0.22, HEIGHT, 0.07, GREY.darkened(0.06))
		_solid(obstacles, a, b, out)
	var steel := _paint(Color.WHITE, 0.55, 0.3)
	for at: int in near:
		_finish(near[at], "Barrier", steel, PLAIN_FROM)
		_finish(far[at], "BarrierFar", steel, 0.0, false, PLAIN_FROM)


func _solid(obstacles: RefCounted, a: Vector3, b: Vector3, out: Vector3) -> void:
	solids += 1
	if obstacles != null:
		var along := b - a
		var at := (a + b) * 0.5 + out * THICK
		if _deck.is_empty():
			obstacles.AddBox(at, atan2(along.x, along.z), Vector2(along.x, along.z).length() * 0.5 + 0.1, THICK)
		else:
			obstacles.AddBarrier(at, atan2(along.x, along.z), Vector2(along.x, along.z).length() * 0.5 + 0.1, THICK)


func _away(i: int, sign_: float, along: Vector3) -> Vector3:
	var out := Vector3.UP.cross(along.normalized()) * sign_
	return -out if out.dot(_track.left_normal(i)) * sign_ < 0.0 else out


## Where a car would fly off: the outside of a bend tighter than 220 m, and 60 m past it.
func _risky(i: int, sign_: float) -> bool:
	for back in range(0, 34, 4):
		if -_curv[posmod(i - back, _curv.size())] * sign_ > 1.0 / 220.0:
			return true
	return false


## Mesh fence on tall posts behind the barrier, on the outside of bends and in front of stands.
func _catch_fence(sign_: float) -> void:
	var posts_ := {}
	var nets := {}
	var n := _track.size()
	for i in range(0, n - _every, _every):
		var o1 := _offset(i, sign_, "barrier")
		var o2 := _offset(i + _every, sign_, "barrier")
		if o1 < 5.0 or o2 < 5.0 or absf(o1 - o2) > 3.0 or (pit != null and pit.side == sign_ and pit.k_at(i) >= 0):
			continue
		var a := _point(i, sign_, o1 + 1.0)
		var b := _point(i + _every, sign_, o2 + 1.0)
		var near := _risky(i, sign_)
		if not near:
			for s in _stands:
				near = near or Vector2(s.x - a.x, s.z - a.z).length_squared() < 90.0 * 90.0
		if not near:
			continue
		var st := _piece(posts_, i)
		var net := _piece(nets, i)
		var up := Vector3.UP * 3.4
		var out := _away(i, sign_, b - a)
		for v: Vector3 in [a, b, b + up, a, b + up, a + up]:
			net.set_color(Color.WHITE)
			net.set_normal(-out)
			net.set_uv(Vector2((v - a).length() if v.y < a.y + 1.0 else 0.0, v.y))
			net.add_vertex(v)
		_beam(st, a, b, out, 3.36, 3.42, 0.05, GREY.darkened(0.2))
		if (i / _every) % 2 == 0:
			_beam(st, a, a + (b - a).normalized() * 0.09, out, -0.4, 3.5, 0.09, GREY.darkened(0.2))
	var steel := _paint(Color.WHITE, 0.6, 0.3)
	var m := _paint(Color(0.55, 0.58, 0.60, 0.20), 0.7)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for at: int in nets:
		_finish(posts_[at], "FencePosts", steel, 900.0)
		_finish(nets[at], "CatchNet", m, 600.0, false)


## Tyre stacks in front of the barrier on the outside of the tight bends, red and white at the ends.
func _tyres(obstacles: RefCounted) -> void:
	var spots: Array = []
	var n := _track.size()
	for sign_: float in [1.0, -1.0]:
		var run := 0
		for i in range(0, n, 1):
			var o := _offset(i, sign_, "barrier")
			var hit := false
			for back in range(4, 26, 3):
				hit = hit or -_curv[posmod(i - back, n)] * sign_ > 1.0 / 75.0
			if not hit or o < 7.0:
				run = 0
				continue
			run += 1
			var j := (i + 1) % n
			var a := _point(i, sign_, o - 0.75)
			var b := _point(j, sign_, _offset(j, sign_, "barrier") - 0.75)
			var pieces := maxi(1, int(a.distance_to(b) / 0.72))
			for k in pieces:
				var p := a.lerp(b, float(k) / pieces)
				spots.append([p, RED if run % 8 < 2 else (WHITE if run % 8 < 4 else DARK)])
			if obstacles != null:                  # one box along the row: single stacks would let a corner of the car in between
				var along := b - a
				obstacles.AddBox((a + b) * 0.5, atan2(along.x, along.z), Vector2(along.x, along.z).length() * 0.5 + 0.35, 0.36)
	tyre_walls = spots.size()
	if spots.is_empty():
		return
	var st := _start()
	for k in 3:                                          # three tyres high
		for f in 8:
			var a0 := TAU * f / 8.0
			var a1 := TAU * (f + 1) / 8.0
			var lo := 0.31 * k
			for ring: Array in [[0.31, lo, 0.35, lo + 0.08], [0.35, lo + 0.08, 0.35, lo + 0.22], [0.35, lo + 0.22, 0.30, lo + 0.30]]:
				var v: Array = []
				for q: Array in [[a0, ring[0], ring[1]], [a1, ring[0], ring[1]], [a1, ring[2], ring[3]], [a0, ring[2], ring[3]]]:
					v.append(Vector3(cos(q[0]) * q[1], q[2], sin(q[0]) * q[1]))
				_quad(st, v, Vector3(cos((a0 + a1) * 0.5), 0.2, sin((a0 + a1) * 0.5)), Color.WHITE)
			if k == 2:
				_quad(st, [Vector3(cos(a0) * 0.30, 0.92, sin(a0) * 0.30), Vector3(cos(a1) * 0.30, 0.92, sin(a1) * 0.30), Vector3(cos(a1) * 0.17, 0.90, sin(a1) * 0.17), Vector3(cos(a0) * 0.17, 0.90, sin(a0) * 0.17)], Vector3.UP, Color.WHITE)
	var mesh := st.commit()
	mesh.surface_set_material(0, _paint(Color.WHITE, 0.9))
	var chunks := {}
	for s: Array in spots:
		var key := Vector2i(floori(s[0].x / 200.0), floori(s[0].z / 200.0))
		if not chunks.has(key):
			chunks[key] = []
		(chunks[key] as Array).append(s)
	for key: Vector2i in chunks:
		var list: Array = chunks[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = mesh
		mm.instance_count = list.size()
		for k in list.size():
			mm.set_instance_transform(k, Transform3D(Basis(), list[k][0]))
			mm.set_instance_color(k, list[k][1])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.visibility_range_end = 600.0
		add_child(mi)


## Name board before the corner, behind the barrier on the outside, facing the cars that arrive.
func _board(c: Dictionary, obstacles: RefCounted) -> void:
	var i := posmod(int((float(c.s_m) - 40.0) / (_track.length / _track.size())), _track.size())
	var sign_ := -1.0 if String(c.dir) == "left" else 1.0
	var off := _offset(i, sign_, "barrier")
	if off > 0.0 and off < 6.0:
		return                                     # another stretch of road is right behind it
	var name_ := String(c.name)
	if _sign(i, sign_, minf(maxf(off, 5.0), 24.0) + 2.0, name_, Vector2(maxf(1.6, 0.28 * name_.length() + 0.6), 0.9), 2.4, Color(0.05, 0.18, 0.32), WHITE, 72, obstacles):
		boards += 1


## 200, 150, 100 and 50 m before every bend tighter than 80 m that follows a straight.
func _distance_boards(obstacles: RefCounted) -> void:
	var n := _track.size()
	var ds := _track.length / n
	var straight := 0.0
	for i in range(-n / 2, n):                     # half a lap early, so that the line does not break a straight
		if absf(_curv[posmod(i, n)]) < 1.0 / 260.0:
			straight += ds
			continue
		if absf(_curv[posmod(i, n)]) > 1.0 / 80.0 or _tight_soon(i, n):
			if i >= 0 and straight > 150.0:
				var sign_ := -signf(_curv[posmod(i + 6, n)])
				for m: int in [200, 150, 100, 50]:
					if m < straight:
						var k := posmod(i - int(m / ds), n)
						var off := _offset(k, sign_, "barrier")
						if _sign(k, sign_, minf(maxf(off - 1.6, 2.5), 7.0), str(m), Vector2(0.9, 0.7), 1.1, WHITE, DARK, 90, obstacles):
							boards += 1
		straight = 0.0


func _tight_soon(i: int, n: int) -> bool:
	for k in range(4, 24, 4):
		if absf(_curv[posmod(i + k, n)]) > 1.0 / 80.0:
			return true
	return false


func _sign(i: int, sign_: float, off: float, words: String, size: Vector2, low: float, back: Color, ink: Color, font: int, obstacles: RefCounted) -> bool:
	if on_bridge(i):
		return false
	var t := _track.tangents[i]
	var at := _point(i, sign_, off)
	var near := _track.nearest_index(at)
	if absf(_track.lateral_offset(at, near)) < maxf(_track.half_width_left[near], _track.half_width_right[near]) + 1.0 or (pit != null and pit.on_lane(at, near)):
		return false                               # where the lap or the pit lane passes close by, that spot is road
	var board := Node3D.new()
	board.transform = Transform3D(Basis(Vector3.UP, atan2(-t.x, -t.z)), at)
	var text := Label3D.new()
	text.text = words
	text.font_size = font
	text.pixel_size = 0.007
	text.outline_size = 0
	text.shaded = true
	text.modulate = ink
	text.position = Vector3(0, low, 0.06)
	text.visibility_range_end = 400.0
	_part(board, Vector3(size.x, size.y, 0.08), Vector3(0, low, 0), back)
	for x: float in [-0.4 * size.x, 0.4 * size.x]:
		_part(board, Vector3(0.08, low + 0.5, 0.08), Vector3(x, (low - 0.5) * 0.5, -0.06), GREY)
		if obstacles != null:
			obstacles.AddCircle(board.transform * Vector3(x, 0, -0.06), 0.06)
	board.add_child(text)
	add_child(board)
	return true


static var _hut: Mesh


## Open cabin on legs: panels to the waist, posts, a sloping roof, steps at the back, a rack of furled flags, an extinguisher.
static func _marshal_hut() -> Mesh:
	if _hut != null:
		return _hut
	var t := PropMesh.new()
	var wood := Color(0.56, 0.46, 0.34)
	for x: float in [-1.0, 1.0]:
		for z: float in [-0.8, 0.8]:
			t.box(Vector3(0.10, 1.35, 0.10), Vector3(x, 0.05, z), GREY.darkened(0.25))
			t.box(Vector3(0.08, 1.75, 0.08), Vector3(x, 1.60, z), GREY)
		t.bar(Vector3(x, 0.05, -0.8), Vector3(x, 0.68, 0.8), 0.025, 0.025, GREY.darkened(0.25), 4, false)
		t.box(Vector3(0.05, 0.95, 1.65), Vector3(x * 1.04, 1.24, 0), WHITE, true)
	t.box(Vector3(2.2, 0.10, 1.8), Vector3(0, 0.73, 0), wood, true)
	t.box(Vector3(2.2, 0.95, 0.05), Vector3(0, 1.24, 0.84), WHITE, true)
	t.box(Vector3(2.14, 0.45, 0.03), Vector3(0, 1.35, 0.885), ORANGE, true)
	t.box(Vector3(1.2, 0.95, 0.05), Vector3(-0.44, 1.24, -0.84), WHITE, true)
	t.box(Vector3(2.24, 0.05, 0.14), Vector3(0, 1.74, 0.84), wood, true)
	var lo: Array[Vector3] = [Vector3(-1.3, 2.62, 1.25), Vector3(1.3, 2.62, 1.25), Vector3(1.3, 2.38, -1.1), Vector3(-1.3, 2.38, -1.1)]
	var up := Vector3(0, 0.09, 0)
	t.quad(lo[0] + up, lo[1] + up, lo[2] + up, lo[3] + up, Vector3.UP, WHITE)
	t.quad(lo[0], lo[1], lo[2], lo[3], Vector3.DOWN, GREY)
	for k in 4:
		t.quad(lo[k], lo[(k + 1) % 4], lo[(k + 1) % 4] + up, lo[k] + up, lo[k] + lo[(k + 1) % 4] - Vector3(0, 5.0, 0), ORANGE if k == 0 else WHITE)
	for k in 4:
		t.box(Vector3(0.75, 0.05, 0.26), Vector3(0.62, 0.52 - 0.21 * k, -1.05 - 0.26 * k), wood, true)
	var flags: Array[Color] = [Color(0.95, 0.80, 0.12), Color(0.12, 0.55, 0.28), RED, Color(0.16, 0.32, 0.66)]
	for k in 4:
		var x := -0.75 + 0.16 * k
		t.bar(Vector3(x, 0.80, 0.70), Vector3(x, 1.95, 0.78), 0.014, 0.014, DARK, 4, false)
		t.bar(Vector3(x, 1.45, 0.745), Vector3(x, 1.98, 0.785), 0.035, 0.055, flags[k], 6)
	t.bar(Vector3(0.80, 0.78, 0.62), Vector3(0.80, 1.28, 0.62), 0.08, 0.08, RED, 8)
	_hut = t.mesh()
	return _hut


## Marshal posts about every 350 m, outside the barrier: a small raised cabin with an orange front.
func _marshals(ground: Node3D, obstacles: RefCounted) -> void:
	var n := _track.size()
	var step := int(350.0 / (_track.length / n))
	for i in range(step / 2, n - 8, step):
		for sign_: float in [1.0, -1.0]:
			var off := _offset(i, sign_, "barrier")
			var p := _point(i, sign_, off + 4.0)
			if off < 8.0 or (ground != null and ground.FieldSurfaceAt(p) != 1):
				continue
			var hut := Node3D.new()
			var to := _track.left_normal(i) * -sign_
			p.y = float(ground.FieldHeightAt(p)) if ground != null else p.y
			hut.transform = Transform3D(Basis(Vector3.UP, atan2(to.x, to.z)), p)
			var look := MeshInstance3D.new()
			look.mesh = _marshal_hut()
			look.visibility_range_end = 900.0
			hut.add_child(look)
			var num := Label3D.new()
			num.text = str(posts + 1)
			num.font_size = 60
			num.pixel_size = 0.006
			num.outline_size = 0
			num.modulate = WHITE
			num.position = Vector3(0, 1.36, 0.96)
			num.visibility_range_end = 200.0
			hut.add_child(num)
			add_child(hut)
			if obstacles != null:
				obstacles.AddWall(p, hut.rotation.y, 0.95, 1.12)
			marshal_at.append([i, p + to * 1.9])
			posts += 1
			break


## Fences (three rails on posts) and low walls where the map has them.
func _lines(lines: Array, ground: Node3D, wall: bool, obstacles: RefCounted) -> void:
	var chunks := {}
	for line: Array in lines:
		for k in line.size() - 1:
			var a := Vector3(-float(line[k][1]), 0, -float(line[k][0]))
			var b := Vector3(-float(line[k + 1][1]), 0, -float(line[k + 1][0]))
			a.y = ground.FieldHeightAt(a)
			b.y = ground.FieldHeightAt(b)
			var along := Vector3(b.x - a.x, 0, b.z - a.z)
			if along.length() < 0.3:
				continue
			var out := Vector3.UP.cross(along.normalized())
			if obstacles != null:
				var deep := 0.22 if wall else 0.1
				obstacles.AddWall((a + b) * 0.5 + out * deep * 0.5, atan2(along.x, along.z), along.length() * 0.5, deep * 0.5)
			var key := Vector2i(floori(a.x / 250.0), floori(a.z / 250.0))
			if not chunks.has(key):
				chunks[key] = _start()
			var st: SurfaceTool = chunks[key]
			if wall:
				_beam(st, a, b, out, -0.4, 1.3, 0.22, Color(0.60, 0.56, 0.50))
				continue
			for h: float in [0.45, 0.85, 1.2]:
				_beam(st, a, b, out, h, h + 0.09, 0.04, Color(0.50, 0.42, 0.33))
			for q: Vector3 in [a, a.lerp(b, 0.5)]:
				_beam(st, q, q + along.normalized() * 0.1, out, -0.4, 1.32, 0.1, Color(0.42, 0.35, 0.28))
	for key: Vector2i in chunks:
		_finish(chunks[key], "Wall" if wall else "Fence", _paint(Color.WHITE, 0.95), 800.0 if wall else 380.0)


# ------------------------------------------------------------------ mesh helpers --

static func _start() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


func _finish(st: SurfaceTool, name_: String, mat: Material, seen := 0.0, shadow := true, from := 0.0) -> void:
	var mi := MeshInstance3D.new()
	mi.name = name_
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.visibility_range_begin = from
	mi.visibility_range_end = seen          # counted from the middle of the mesh: only for pieces, not for what runs all round the lap
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi, true)


static func _paint(c: Color, rough: float, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.vertex_color_use_as_albedo = c.r > 0.5 or c == Color.WHITE
	m.vertex_color_is_srgb = true
	m.metallic = metal
	m.roughness = rough
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


## Four corners in order round the face, seen from `out`: wound so that this side is the front.
static func _quad(st: SurfaceTool, v: Array, out: Vector3, col: Color) -> void:
	var order: Array = [0, 1, 2, 0, 2, 3]
	if ((v[1] - v[0]) as Vector3).cross(v[2] - v[0]).dot(out) > 0.0:
		order = [0, 2, 1, 0, 3, 2]
	for n: int in order:
		st.set_color(col)
		st.set_normal(out.normalized())
		st.add_vertex(v[n])


## A box between two ground points, from lo to hi above them and `deep` thick away from the road (no underside).
static func _beam(st: SurfaceTool, a: Vector3, b: Vector3, out: Vector3, lo: float, hi: float, deep: float, col: Color) -> void:
	var l := Vector3.UP * lo
	var h := Vector3.UP * hi
	var d := out * deep
	_quad(st, [a + l, b + l, b + h, a + h], -out, col)
	_quad(st, [a + l + d, b + l + d, b + h + d, a + h + d], out, col)
	_quad(st, [a + h, b + h, b + h + d, a + h + d], Vector3.UP, col)


static var _mats := {}


func _part(parent: Node3D, size: Vector3, at: Vector3, colour: Color) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = at
	if not _mats.has(colour):
		var m := StandardMaterial3D.new()
		m.albedo_color = colour
		m.roughness = 0.8
		_mats[colour] = m
	mi.material_override = _mats[colour]
	mi.visibility_range_end = 700.0
	parent.add_child(mi)
