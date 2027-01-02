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
var lane_walls := 0           ## pieces of wall beside the pit lane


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
	var kart: Dictionary = scene.get("kart", {})
	_lane_walls(kart.get("walls", []), ground, obstacles)
	_limit_lines(track.meta.get("lane", {}), ground)
	_entry_line((track.meta.get("lane", {}) as Dictionary).get("entry_line", []), ground)
	_white_fence(kart.get("white_fence", []), ground, obstacles)
	_gazebos(kart.get("gazebos", []), ground, obstacles)
	for q: Dictionary in kart.get("props", []):
		_prop(String(q.k), _stand(ground, float(q.x), float(q.y)), float(q.yaw), obstacles)
	for r: Array in kart.get("pit_building", []):
		_pit_building(r, ground, obstacles)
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


## A point on whatever is drawn there: the verge beside the road (level with it), else the land, which lies a little lower.
func _stand(ground: Node3D, x: float, y: float) -> Vector3:
	var p := _land(ground, x, y)
	var i := _track.nearest_index(p, -1)
	var lat := _track.lateral_offset(p, i)
	var off := absf(lat) - _track.half_width_left[i]
	if off <= _offset(i, signf(lat), "verge") + 0.6:
		p.y = _track.at(i, lat).y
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


## A beam with both ends closed.
static func _box(st: SurfaceTool, a: Vector3, b: Vector3, out: Vector3, lo: float, hi: float, deep: float, col: Color) -> void:
	_beam(st, a, b, out, lo, hi, deep, col)
	var along := (b - a).normalized()
	var l := Vector3.UP * lo
	var h := Vector3.UP * hi
	var d := out * deep
	_quad(st, [a + l, a + l + d, a + h + d, a + h], -along, col)
	_quad(st, [b + l, b + l + d, b + h + d, b + h], along, col)


## A wall `height` high along lines of [x, y] map points, solid, painted in lengths of two colours.
func _walls(lines: Array, ground: Node3D, obstacles: RefCounted, name_: String, height: float, deep: float, first: Color, second: Color, seen: float) -> int:
	var chunks := {}
	var count := 0
	for line: Array in lines:
		for k in line.size() - 1:
			var a := _stand(ground, line[k][0], line[k][1])
			var b := _stand(ground, line[k + 1][0], line[k + 1][1])
			var along := Vector3(b.x - a.x, 0, b.z - a.z)
			if along.length() < 0.2:
				continue
			var out := Vector3.UP.cross(along.normalized())
			if obstacles != null:
				obstacles.AddWall((a + b) * 0.5, atan2(along.x, along.z), along.length() * 0.5 + 0.05, deep * 0.5)
			var key := Vector2i(floori(a.x / PIECE_M), floori(a.z / PIECE_M))
			if not chunks.has(key):
				chunks[key] = _start()
			_beam(chunks[key], a - out * deep * 0.5, b - out * deep * 0.5, out, -0.5, height, deep, first if (k / 2) % 2 == 0 else second)
			count += 1
	for key: Vector2i in chunks:
		_finish(chunks[key], name_, _paint(Color.WHITE, 0.85), seen)
	return count


## Red and white plastic barriers down both sides of the pit lane.
func _lane_walls(lines: Array, ground: Node3D, obstacles: RefCounted) -> void:
	lane_walls = _walls(lines, ground, obstacles, "LaneWall", 0.5, 0.35, RED, WHITE, 250.0)


## The white fence along the long sides of the site.
func _white_fence(lines: Array, ground: Node3D, obstacles: RefCounted) -> void:
	_walls(lines, ground, obstacles, "WhiteFence", 1.4, 0.12, WHITE.darkened(0.08), WHITE.darkened(0.14), 500.0)


## The white lines where the pit lane's speed limit starts and ends, each with its sign.
func _limit_lines(lane: Dictionary, ground: Node3D) -> void:
	var pts: Array = lane.get("points", [])
	if pts.size() < 40:
		return
	var st := _start()
	var half := float(lane.half_m)
	for k: int in [18, pts.size() - 19]:                  # about 27 m in from each end
		var a := _stand(ground, pts[k][0], pts[k][1])
		var f := _stand(ground, pts[k + 1][0], pts[k + 1][1]) - a
		f.y = 0.0
		f = f.normalized()
		var side := Vector3.UP.cross(f)
		var y := Vector3.UP * 0.05
		_quad(st, [a - side * half + y, a + side * half + y, a + side * half + y + f * 0.3, a - side * half + y + f * 0.3], Vector3.UP, WHITE)
		var foot := a + side * (half + 0.9)
		_box(st, foot - f * 0.04, foot + f * 0.04, side, -0.2, 1.3, 0.08, GREY)
		_box(st, foot - f * 0.04 - side * 0.3, foot + f * 0.04 - side * 0.3, side, 1.3, 1.8, 0.7, WHITE)
		for face: float in [-1.0, 1.0]:
			var text := Label3D.new()
			text.text = "%d MPH" % int(lane.limit_mph)
			text.font_size = 64
			text.pixel_size = 0.0035
			text.outline_size = 0
			text.modulate = DARK
			text.position = foot + side * 0.05 + f * 0.06 * face + Vector3.UP * 1.55
			text.basis = Basis.looking_at(-f * face)
			text.visibility_range_end = 80.0
			add_child(text)
	_finish(st, "PitLimit", _paint(Color.WHITE, 0.9), 200.0, false)


## The white line on the road that leads into the pits.
func _entry_line(pts: Array, ground: Node3D) -> void:
	if pts.size() < 2:
		return
	var st := _start()
	for k in pts.size() - 1:
		var a := _stand(ground, pts[k][0], pts[k][1])
		var b := _stand(ground, pts[k + 1][0], pts[k + 1][1])
		var f := b - a
		f.y = 0.0
		var side := Vector3.UP.cross(f.normalized()) * 0.09
		var y := Vector3.UP * 0.045
		_quad(st, [a - side + y, a + side + y, b + side + y, b - side + y], Vector3.UP, WHITE)
	_finish(st, "PitEntryLine", _paint(Color.WHITE, 0.9), 200.0, false)


## Open tents in the paddock. [x, y, heading].
func _gazebos(list: Array, ground: Node3D, obstacles: RefCounted) -> void:
	if list.is_empty():
		return
	var st := _start()
	var n := 0
	for g: Array in list:
		var at := _stand(ground, g[0], g[1])
		var f := Vector3(-sin(float(g[2])), 0, -cos(float(g[2])))
		var side := Vector3.UP.cross(f)
		var corners: Array[Vector3] = [at + (f + side) * 1.5, at + (f - side) * 1.5, at - (f + side) * 1.5, at - (f - side) * 1.5]
		var top := at + Vector3.UP * 3.2
		for k in 4:
			var a := corners[k]
			var b := corners[(k + 1) % 4]
			_box(st, a, a + f * 0.06, side, -0.2, 2.3, 0.06, GREY)
			var out := ((a + b) * 0.5 - at).normalized()
			_quad(st, [a + Vector3.UP * 2.3, b + Vector3.UP * 2.3, top, top], out + Vector3.UP, RED if n % 2 == 0 else WHITE)
		if obstacles != null:
			obstacles.AddWall(at, atan2(f.x, f.z), 1.5, 1.5)
		n += 1
	_finish(st, "Gazebos", _paint(Color.WHITE, 0.85), 220.0)


## A floodlight, a lamp, the small hut or one of the red pylons.
func _prop(kind: String, at: Vector3, yaw: float, obstacles: RefCounted) -> void:
	var st := _start()
	var f := Vector3(-sin(yaw), 0, -cos(yaw))
	var side := Vector3.UP.cross(f)
	var post := func(half: float, lo: float, hi: float, col: Color) -> void:
		_box(st, at - f * half - side * half, at + f * half - side * half, side, lo, hi, half * 2.0, col)
	var solid := 0.2
	var seen := 500.0
	match kind:
		"floodlight":
			post.call(0.12, -0.2, 9.0, GREY)
			_box(st, at - side * 0.9, at + side * 0.9, f, 9.0, 9.35, 0.25, DARK)
		"lamp":
			post.call(0.07, -0.2, 4.5, GREY)
			_box(st, at - side * 0.3, at + side * 0.3, f, 4.5, 4.75, 0.35, DARK)
		"pit_sign":
			for s: float in [-0.7, 0.7]:
				_box(st, at + side * s - f * 0.04, at + side * s + f * 0.04, side, -0.2, 1.0, 0.08, GREY)
			_box(st, at - side * 0.95 - f * 0.03, at + side * 0.95 - f * 0.03, f, 1.0, 1.55, 0.06, WHITE)
			var text := Label3D.new()
			text.text = "PIT LANE  →"
			text.font_size = 72
			text.pixel_size = 0.0036
			text.outline_size = 0
			text.modulate = DARK
			text.position = at - f * 0.05 + Vector3.UP * 1.28
			text.basis = Basis.looking_at(f)
			text.visibility_range_end = 120.0
			add_child(text)
			solid = 0.1
			seen = 250.0
		"tyre_stack":
			for layer in 3:
				post.call(0.28, -0.2 if layer == 0 else 0.17 * layer + 0.01, 0.17 * (layer + 1), DARK.lightened(0.03 * layer))
			solid = 0.28
			seen = 150.0
		"hut":
			post.call(1.3, -0.3, 2.2, Color(0.55, 0.50, 0.42))
			post.call(1.5, 2.2, 2.45, DARK)
			solid = 1.3
		"pylon":
			post.call(0.3, -0.2, 2.4, RED)
			post.call(0.34, 2.4, 2.55, WHITE)
			solid = 0.3
			seen = 300.0
	if obstacles != null:
		obstacles.AddWall(at, yaw, solid, solid)
	_finish(st, "Prop_" + kind, _paint(Color.WHITE, 0.8), seen)


## Two storeys with a band of windows on each and a tower at both ends. [x, y, heading of the long side, length, width].
func _pit_building(r: Array, ground: Node3D, obstacles: RefCounted) -> void:
	var at := _land(ground, r[0], r[1])
	var yaw := float(r[2])
	var f := Vector3(-sin(yaw), 0, -cos(yaw))
	var side := Vector3.UP.cross(f)
	var half := float(r[3]) * 0.5
	var wide := float(r[4])
	var st := _start()
	var block := func(from: float, to: float, deep: float, lo: float, hi: float, col: Color) -> void:
		_box(st, at + f * from - side * deep * 0.5, at + f * to - side * deep * 0.5, side, lo, hi, deep, col)
	block.call(-half + 4.0, half - 4.0, wide, -0.5, 6.0, WHITE.darkened(0.1))
	for floor_: float in [1.1, 4.0]:
		block.call(-half + 4.5, half - 4.5, wide + 0.08, floor_, floor_ + 1.2, Color(0.24, 0.30, 0.36))
	block.call(-half + 3.8, half - 3.8, wide + 0.4, 6.0, 6.25, DARK)
	for end: float in [-1.0, 1.0]:
		var inner := end * (half - 4.0)
		var outer := end * half
		block.call(minf(inner, outer), maxf(inner, outer), minf(wide, 6.0), -0.5, 9.0, WHITE.darkened(0.04))
		block.call(minf(inner, outer), maxf(inner, outer), minf(wide, 6.0) + 0.08, 7.0, 8.2, Color(0.24, 0.30, 0.36))
		block.call(minf(inner, outer) - 0.2, maxf(inner, outer) + 0.2, minf(wide, 6.0) + 0.4, 9.0, 9.3, RED)
	if obstacles != null:
		obstacles.AddWall(at, atan2(f.x, f.z), half, wide * 0.5)
	_finish(st, "PitBuilding", _paint(Color.WHITE, 0.9), 900.0)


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
