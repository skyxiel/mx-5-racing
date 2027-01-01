class_name KartDressing
extends CircuitDressing
## Trackside of a kart track: low painted tyre walls close to the road instead of steel barriers, corner boards, marshals, the
## railway beside it with its wires, and the big top. Where things stand comes from tools/track/build_kart_tracks.py (map
## data); how they look is made up.

const WALL := 0.55            ## [m] height of the tyre walls
const WIRE := 6.2             ## [m] height of the railway's wires over the rails
const SPAN := 48.0            ## [m] from one railway mast to the next

var rails := 0
var masts := 0


## Same arguments as for a circuit, so the drive scene treats both alike.
func build(track: TrackGeometry, obstacles: RefCounted, ground: Node3D = null, buildings: Node3D = null, scene: Dictionary = {}) -> void:
	_track = track
	_every = int(track.meta.get("barrier_every", 2))
	_curv = curvature(track)
	var look: Material = ground.TerrainMaterial if ground != null else null
	for sign_: float in [1.0, -1.0]:
		_verge(sign_, look, ground)
		_barrier(sign_, obstacles)
	_marshals(ground, obstacles)
	start = StartLine.new()
	add_child(start)
	start.build(track, null, obstacles)
	if ground == null:
		return
	_lines(scene.get("fence", []), ground, false, obstacles)
	_railway(scene.get("rails", []), ground)
	for t: Array in scene.get("tents", []):
		_big_top(_land(ground, float(t[0]), float(t[1])), float(t[2]))
	if buildings != null:
		props = CircuitProps.new()
		add_child(props)
		props.build(self, null, ground, buildings, scene, obstacles)


static func _land(ground: Node3D, x: float, y: float) -> Vector3:
	var p := Vector3(-y, 0, -x)
	p.y = float(ground.FieldHeightAt(p))
	return p


## Three rows of tyres bolted together: dark, with painted lengths, red and white outside the bends.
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
		var k := i / _every
		var col := DARK.lightened(0.02 * (k % 3))
		if _risky(i, sign_):
			col = (RED if (k / 2) % 2 == 0 else WHITE).darkened(0.08)
		elif k % 12 < 2:
			col = WHITE.darkened(0.15)
		var st := _piece(near, i)
		for r in 3:
			var lo := WALL * r / 3.0
			_beam(st, a + out * (0.03 * (r % 2)), b + out * (0.03 * (r % 2)), out, lo + 0.015, lo + WALL / 3.0 - 0.015, 0.50, col)
		_beam(_piece(far, i), a, b, out, 0.0, WALL, 0.50, col)
		_solid(obstacles, a, b, out)
	var rubber := _paint(Color.WHITE, 0.9)
	for at: int in near:
		_finish(near[at], "TyreWall", rubber, 90.0)
		_finish(far[at], "TyreWallFar", rubber, 0.0, false, 90.0)


## Two steel rails per track, and a mast gantry over all of them every SPAN metres with a wire over each.
func _railway(lines: Array, ground: Node3D) -> void:
	if lines.is_empty():
		return
	var steel := {}
	var wires := {}
	var longest: Array = lines[0]
	for line: Array in lines:
		if line.size() > longest.size():
			longest = line
		for k in line.size() - 1:
			var a := _land(ground, line[k][0], line[k][1])
			var b := _land(ground, line[k + 1][0], line[k + 1][1])
			var along := b - a
			along.y = 0.0
			if along.length() < 0.5:
				continue
			var side := Vector3.UP.cross(along.normalized())
			var key := int(a.x / PIECE_M) + 100 * int(a.z / PIECE_M)
			if not steel.has(key):
				steel[key] = _start()
				wires[key] = _start()
			for s: float in [-0.72, 0.72]:
				_beam(steel[key], a + side * s, b + side * s, side, 0.02, 0.20, 0.07, Color(0.50, 0.47, 0.44))
			_beam(wires[key], a, b, side, WIRE, WIRE + 0.05, 0.05, DARK)
		rails += 1
	var metal := _paint(Color.WHITE, 0.5, 0.3)
	for key: int in steel:
		_finish(steel[key], "Rails", metal, 260.0, false)
		_finish(wires[key], "Wires", metal, 160.0, false)
	# Gantries across every line that runs beside the longest one.
	var st := _start()
	var gone := SPAN * 0.5
	for k in range(1, longest.size()):
		var a := _land(ground, longest[k - 1][0], longest[k - 1][1])
		var b := _land(ground, longest[k][0], longest[k][1])
		var f := b - a
		f.y = 0.0
		gone += f.length()
		if gone < SPAN or f.length() < 0.5:
			continue
		gone = 0.0
		f = f.normalized()
		var side := Vector3.UP.cross(f)
		var lo := 0.0
		var hi := 0.0
		for line: Array in lines:
			for p: Array in line:
				var d := _land(ground, p[0], p[1]) - b
				if absf(d.dot(f)) < 5.0 and absf(d.dot(side)) < 30.0:
					lo = minf(lo, d.dot(side))
					hi = maxf(hi, d.dot(side))
		var l := b + side * (lo - 3.2)
		var r := b + side * (hi + 3.2)
		for foot: Vector3 in [l, r]:
			_beam(st, foot - f * 0.14, foot + f * 0.14, side, -1.0, WIRE + 1.6, 0.28, GREY.darkened(0.25))
		for up: float in [0.6, 1.3]:
			_beam(st, l, r, f, WIRE + up, WIRE + up + 0.14, 0.14, GREY.darkened(0.25))
		masts += 1
	if masts > 0:
		_finish(st, "Gantries", metal, 700.0, false)


## Round tent in red and white stripes on a low wall, with a peak.
func _big_top(at: Vector3, r: float) -> void:
	var st := _start()
	const SIDES := 32
	for k in SIDES:
		var a0 := TAU * k / SIDES
		var a1 := TAU * (k + 1) / SIDES
		var col := WHITE if (k / 2) % 2 == 0 else Color(0.78, 0.30, 0.26)
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		var out := (d0 + d1).normalized()
		var rings := [[r * 0.93, -1.0], [r * 0.93, 3.2], [r, 3.0], [r * 0.60, 6.2], [r * 0.28, 9.2], [0.35, 13.0]]
		for q in rings.size() - 1:
			var lo: Array = rings[q]
			var hi: Array = rings[q + 1]
			_quad(st, [at + d0 * lo[0] + Vector3.UP * lo[1], at + d1 * lo[0] + Vector3.UP * lo[1], at + d1 * hi[0] + Vector3.UP * hi[1], at + d0 * hi[0] + Vector3.UP * hi[1]], out + Vector3.UP * (0.0 if q == 0 else 0.9), WHITE.darkened(0.12) if q == 0 else col)
	_beam(st, at + Vector3.LEFT * 0.06, at + Vector3.RIGHT * 0.06, Vector3.BACK, 12.9, 15.0, 0.12, GREY)
	_finish(st, "BigTop", _paint(Color.WHITE, 0.85), 900.0)
