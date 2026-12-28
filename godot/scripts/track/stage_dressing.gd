class_name StageDressing
extends CircuitDressing
## Both sides of a British hill climb or rally stage: a level verge, then what stops the car: an earth bank, a dry stone wall,
## a hedge or straw bales, one kind per stage. Where it stands comes from the stage's json (map data and the room there is);
## what it looks like is made up. The physics keeps the road's height beside the road, so the edge is solid all the way.

const STEP_CHUNK := 60                ## pieces of edge in one mesh (240 m), so that what is out of sight is not drawn
const SEEN := 1300.0
const TALL := {"bank": 0.95, "wall": 1.15, "hedge": 1.45, "bales": 0.95}
const STONE := Color(0.60, 0.58, 0.53)
const LEAF := Color(0.27, 0.38, 0.15)
const STRAW := Color(0.80, 0.68, 0.38)

var edge := "bank"
var gates := 0
var _rng := RandomNumberGenerator.new()


## Same arguments as for a circuit, so the drive scene treats both alike.
func build(track: TrackGeometry, obstacles: RefCounted, ground: Node3D = null, _buildings: Node3D = null, scene: Dictionary = {}) -> void:
	_track = track
	_every = int(track.meta.get("barrier_every", 2))
	edge = String(track.meta.get("edge", "bank"))
	_rng.seed = 20261228
	var look: Material = ground.TerrainMaterial if ground != null else null
	for sign_: float in [1.0, -1.0]:
		_side(sign_, obstacles, look)
	_end(0, -1.0, obstacles)
	_end(track.size() - 1, 1.0, obstacles)
	if ground != null:
		_lines(scene.get("fence", []), ground, false, obstacles)
		_lines(scene.get("wall", []), ground, true, obstacles)


## Metres from the road edge to the solid edge at sample i.
func verge_at(i: int, sign_: float) -> float:
	return _offset(mini(i, _track.size() - 1), sign_, "verge")


func tall() -> float:
	return float(TALL.get(edge, 1.0))


func _side(sign_: float, obstacles: RefCounted, look: Material) -> void:
	var closed := {}
	for k: Variant in _track.meta.get("gates_left" if sign_ > 0.0 else "gates_right", []):
		closed[int(k)] = true
	var last := _track.size() - 1
	var k := 0
	var verge: SurfaceTool = null
	var solid: SurfaceTool = null
	var lift := 0.0
	for i in range(0, last, _every):
		if k % STEP_CHUNK == 0:
			_close(verge, solid, look)
			verge = _start()
			solid = _start()
		var j := mini(i + _every, last)
		var a := _point(i, sign_, verge_at(i, sign_))
		var b := _point(j, sign_, verge_at(j, sign_))
		var along := Vector3(b.x - a.x, 0, b.z - a.z)
		var out_a := _track.left_normal(i) * sign_
		var out_b := _track.left_normal(j) * sign_
		_sheet(verge, _point(i, sign_, -0.3), _point(j, sign_, -0.3), b + out_b * 0.2, a + out_a * 0.2)
		if along.length() > 0.15:
			var out := _away(i, sign_, along)
			_solid(obstacles, a, b, out)
			if closed.has(k):
				_blocks(solid, a, b, out)
				gates += 1
				_sheet(verge, a, b, b + out_b * 3.0 + Vector3.DOWN * 0.9, a + out_a * 3.0 + Vector3.DOWN * 0.9)
			else:
				var next := _rng.randf_range(-0.12, 0.12)
				match edge:
					"wall": _stones(solid, a, b, out)
					"hedge": _leaves(solid, a, b, out_a, out_b, lift, next)
					"bales": _straw(solid, a, b, out)
					_: _earth(verge, a, b, out_a, out_b, lift, next)
				lift = next
				if edge != "bank":
					_sheet(verge, a, b, b + out_b * 2.0 + Vector3.DOWN * 1.2, a + out_a * 2.0 + Vector3.DOWN * 1.2)
		k += 1
	_close(verge, solid, look)


func _close(verge: SurfaceTool, solid: SurfaceTool, look: Material) -> void:
	if verge == null:
		return
	_finish(verge, "Verge", look if look != null else _paint(GRASS, 1.0), SEEN, edge == "bank")
	_finish(solid, "Edge", _paint(Color.WHITE, 0.95), SEEN)


## Four corners round, facing up whichever way round they come.
static func _sheet(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for t: Array in [[a, b, c], [a, c, d]]:
		var n := ((t[2] - t[0]) as Vector3).cross(t[1] - t[0])
		if n.length_squared() < 1e-8:
			continue
		if n.y < 0.0:
			t = [t[0], t[2], t[1]]
			n = -n
		for v: Vector3 in t:
			st.set_normal(n.normalized())
			st.add_vertex(v)


## Grassy earth bank: up, a rounded top, and down behind into the land.
func _earth(st: SurfaceTool, a: Vector3, b: Vector3, oa: Vector3, ob: Vector3, la: float, lb: float) -> void:
	var rows: Array = [[0.0, 0.0], [0.55, 0.75], [1.05, 0.95], [1.7, 0.85], [4.6, -2.2]]
	for r in rows.size() - 1:
		var p: Array = rows[r]
		var q: Array = rows[r + 1]
		var wa := la if r > 0 else 0.0
		var wb := lb if r > 0 else 0.0
		_sheet(st, a + oa * p[0] + Vector3.UP * (p[1] + wa), b + ob * p[0] + Vector3.UP * (p[1] + wb),
			b + ob * q[0] + Vector3.UP * (q[1] + lb), a + oa * q[0] + Vector3.UP * (q[1] + la))


## Dry stone wall, a few stones' width at a time, with a paler top row.
func _stones(st: SurfaceTool, a: Vector3, b: Vector3, out: Vector3) -> void:
	_beam(st, a + out * 0.03, b + out * 0.03, out, -0.6, 0.96, 0.40, STONE.darkened(0.45))           # dark joints show between the stones
	var n := maxi(2, roundi(a.distance_to(b) / 0.72))
	for row in 3:
		var from := 0.0
		for k in n + 1:
			var to := minf((k + (1.0 if row == 1 else 0.5) + _rng.randf_range(-0.12, 0.12)) / n, 1.0) if k < n else 1.0
			if to > from + 0.02:
				var p := a.lerp(b, from) - out * _rng.randf_range(0.0, 0.05)
				var q := a.lerp(b, to - 0.03 / a.distance_to(b)) - out * _rng.randf_range(0.0, 0.05)
				var lift := Vector3.UP * (0.32 * row + 0.02)
				var tall_ := Vector3.UP * 0.285
				_quad(st, [p + lift, q + lift, q + lift + tall_, p + lift + tall_], -out, STONE.darkened(_rng.randf_range(0.0, 0.26)))
			from = maxf(to, from)
	for half in 2:
		var p := a.lerp(b, 0.5 * half)
		var q := a.lerp(b, 0.5 * half + 0.48)
		_beam(st, p - out * 0.05, q - out * 0.05, out, 0.96, TALL.wall - _rng.randf_range(0.0, 0.07), 0.5, STONE.lightened(_rng.randf_range(0.0, 0.14)))


## Clipped hedge, narrower at the top.
func _leaves(st: SurfaceTool, a: Vector3, b: Vector3, oa: Vector3, ob: Vector3, la: float, lb: float) -> void:
	const N := 3
	var low := Vector3.DOWN * 0.5
	var ua := la
	var in_a := 0.0
	for k in N:
		var ub := lb if k == N - 1 else _rng.randf_range(-0.16, 0.16)
		var in_b := 0.0 if k == N - 1 else _rng.randf_range(-0.02, 0.16)
		var p := a.lerp(b, float(k) / N)
		var q := a.lerp(b, (k + 1.0) / N)
		var o := oa.lerp(ob, (k + 0.5) / N)
		var mid := [p + o * (in_a - 0.04) + Vector3.UP * 0.7, q + o * (in_b - 0.04) + Vector3.UP * 0.7]
		var top := [p + o * (0.22 + in_a) + Vector3.UP * (TALL.hedge + ua), q + o * (0.22 + in_b) + Vector3.UP * (TALL.hedge + ub)]
		var back := [p + o * 0.85 + Vector3.UP * (TALL.hedge - 0.05 + ua), q + o * 0.85 + Vector3.UP * (TALL.hedge - 0.05 + ub)]
		var col := LEAF.darkened(_rng.randf_range(0.0, 0.16))
		_quad(st, [p + o * 0.08 + low, q + o * 0.08 + low, mid[1], mid[0]], -o + Vector3.DOWN * 0.1, col.darkened(0.22))
		_quad(st, [mid[0], mid[1], top[1], top[0]], -o + Vector3.UP * 0.35, col)
		_quad(st, [top[0], top[1], back[1], back[0]], Vector3.UP, col.lightened(0.12))
		_quad(st, [p + o * 1.05 + low, q + o * 1.05 + low, back[1], back[0]], o + Vector3.UP * 0.2, col.darkened(0.1))
		ua = ub
		in_a = in_b


## Straw bales, two long and two high, not quite in line.
func _straw(st: SurfaceTool, a: Vector3, b: Vector3, out: Vector3) -> void:
	for half in 2:
		var p := a.lerp(b, 0.5 * half + 0.01)
		var q := a.lerp(b, 0.5 * half + 0.49)
		for row in 2:
			var push := out * _rng.randf_range(0.0, 0.08)
			_beam(st, p + push, q + push, out, -0.1 if row == 0 else 0.48, 0.46 if row == 0 else TALL.bales, 0.62, STRAW.darkened(_rng.randf_range(0.0, 0.14)))


## Red and white blocks across a side road or the end of the stage.
func _blocks(st: SurfaceTool, a: Vector3, b: Vector3, out: Vector3) -> void:
	var n := maxi(1, roundi(a.distance_to(b) / 1.3))
	for k in n:
		_beam(st, a.lerp(b, (k + 0.02) / n), a.lerp(b, (k + 0.98) / n), out, -0.3, 0.85, 0.4, RED if (k + roundi(a.x)) % 2 == 0 else WHITE)


## Blocks right across the road at one of its ends: the road is not drawn any further.
func _end(i: int, way: float, obstacles: RefCounted) -> void:
	var out := _track.tangents[i] * way
	out.y = 0.0
	out = out.normalized()
	var l := _track.left_normal(i)
	var a := _track.points[i] - l * (_track.half_width_right[i] + verge_at(i, -1.0) + 0.5) - out * 0.5
	var b := _track.points[i] + l * (_track.half_width_left[i] + verge_at(i, 1.0) + 0.5) - out * 0.5
	var st := _start()
	_blocks(st, a, b, out)
	_finish(st, "End", _paint(Color.WHITE, 0.8), 600.0)
	_solid(obstacles, a, b, out)
