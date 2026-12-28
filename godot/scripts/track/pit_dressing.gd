class_name PitDressing
extends Node3D
## What you see of a pit lane: its surface and paint, the pit wall with its fence and timing stands, the numbered boxes,
## speed limit signs, exit lights, and what a team leaves in front of its garage. Where: PitLane (map data). Looks: made up.

const LANE := Color(0.33, 0.33, 0.35)
const WORK := Color(0.45, 0.45, 0.44)
const WHITE := Color(0.93, 0.93, 0.92)
const YELLOW := Color(0.95, 0.78, 0.10)
const CONCRETE := Color(0.70, 0.69, 0.66)
const DARK := Color(0.12, 0.12, 0.13)
const GREY := Color(0.62, 0.64, 0.66)
const TEAMS := [Color(0.75, 0.13, 0.12), Color(0.12, 0.28, 0.56), Color(0.93, 0.78, 0.12), Color(0.10, 0.42, 0.26), Color(0.88, 0.45, 0.10), Color(0.45, 0.16, 0.45)]
const PAINT_Y := 0.045         ## [m] above the ground: paint over surface over verge
const WALL_H := 1.05

var lane: PitLane
var walls := 0
var props := 0
var _rng := RandomNumberGenerator.new()


## obstacles may be null (looks only). ground: TerrainBuilder or null.
func build(pit: PitLane, obstacles: RefCounted, ground: Node3D, cones_only := false) -> void:
	lane = pit
	name = "Pits"
	_rng.seed = 41 + lane.size()
	_surface()
	_paint_lines()
	if cones_only:
		_cone_line()
	else:
		_wall(obstacles)
	_boxes(ground)
	_signs()


func _strip(st: SurfaceTool, k: int, a0: float, a1: float, b0: float, b1: float, y: float, col: Color) -> void:
	var up := Vector3.UP * y
	CircuitDressing._quad(st, [lane.point(k, a0) + up, lane.point(k, a1) + up, lane.point(k + 1, b1) + up, lane.point(k + 1, b0) + up], Vector3.UP, col)


func _surface() -> void:
	var st := CircuitDressing._start()
	for k in lane.size() - 1:
		var e0 := lane.road_edge(k)
		var e1 := lane.road_edge(k + 1)
		var a0 := maxf(lane.mid(k) - lane.half, e0 - 0.05)
		var b0 := maxf(lane.mid(k + 1) - lane.half, e1 - 0.05)
		var a1 := maxf(minf(lane.mid(k) + lane.half, lane.outer(k)), a0)
		var b1 := maxf(minf(lane.mid(k + 1) + lane.half, lane.outer(k + 1)), b0)
		_strip(st, k, a0, a1, b0, b1, 0.024, LANE)
		if lane.outer(k) - a1 > 0.3 or lane.outer(k + 1) - b1 > 0.3:
			_strip(st, k, a1, maxf(lane.outer(k), a1), b1, maxf(lane.outer(k + 1), b1), 0.024, WORK if lane.outer(k) - a1 > 1.5 else LANE)
	_add(st, "Lane")


func _paint_lines() -> void:
	var st := CircuitDressing._start()
	var first := lane.k_of_s(float(lane.boxes[0]) - 5.0)
	var last := lane.k_of_s(float(lane.boxes[-1]) + 5.0)
	for k in lane.size() - 1:
		var e := lane.road_edge(k)
		var inner := lane.mid(k) - lane.half
		var inner2 := lane.mid(k + 1) - lane.half
		var far := lane.mid(k) + lane.half
		var far2 := lane.mid(k + 1) + lane.half
		if inner > e + 0.1:
			_strip(st, k, inner + 0.15, inner + 0.30, inner2 + 0.15, inner2 + 0.30, PAINT_Y, WHITE)
		if far > e + 0.4 and (k < first or k > last or k % 3 != 0):
			_strip(st, k, far - 0.30, far - 0.15, far2 - 0.30, far2 - 0.15, PAINT_Y, WHITE if k < first or k > last else YELLOW)
	# Speed limit starts and ends here: a line right across the lane.
	for k: int in [lane.wall_a, lane.wall_b]:
		_across(st, k, lane.mid(k) - lane.half, lane.mid(k) + lane.half, 0.5, WHITE)
	# Out of the lane: a solid line on the road edge that must not be crossed.
	for k in range(lane.wall_b, mini(lane.wall_b + 45, lane.size() - 1)):
		_strip(st, k, lane.road_edge(k) - 0.95, lane.road_edge(k) - 0.75, lane.road_edge(k + 1) - 0.95, lane.road_edge(k + 1) - 0.75, PAINT_Y, WHITE)
	for b in lane.boxes.size():
		var k := lane.k_of_s(float(lane.boxes[b]))
		var c := lane.point(k, 0.0) + Vector3.UP * (PAINT_Y + 0.002)
		var f := lane.forward(k)
		var o := lane.out(k)
		var lo := lane.mid(k) + lane.half + 0.12
		var hi := lane.outer(k) - 0.15
		for d: float in [-3.6, 3.6]:
			_line(st, c + f * d + o * lo, c + f * d + o * hi, f, 0.12, WHITE)
		_line(st, c + f * 2.5 + o * (lane.box_offset(k) - 0.9), c + f * 2.5 + o * (lane.box_offset(k) + 0.9), f, 0.18, YELLOW)     # stop here
		var flat := Basis(-o, f, Vector3.UP) if (-o).cross(f).dot(Vector3.UP) > 0.0 else Basis(o, f, Vector3.UP)
		TrackMesh.text(self, str(b + 1), Transform3D(flat, c + o * lane.box_offset(k) - f * 2.6), 1.1, WHITE, 120.0)
	_add(st, "PitPaint")
	for w: Array in [[lane.wall_a + 4, "PIT"], [lane.wall_a + 9, "%d" % roundi(lane.limit * 3.6)]]:
		var k: int = w[0]
		var o := lane.out(k)
		var f := lane.forward(k)
		var flat := Basis(-o, f, Vector3.UP) if (-o).cross(f).dot(Vector3.UP) > 0.0 else Basis(o, f, Vector3.UP)
		TrackMesh.text(self, w[1], Transform3D(flat.scaled_local(Vector3(1, 2.2, 1)), lane.point(k, lane.mid(k)) + Vector3.UP * (PAINT_Y + 0.003)), 1.7, WHITE, 160.0)


func _across(st: SurfaceTool, k: int, a: float, b: float, wide: float, col: Color) -> void:
	var up := Vector3.UP * PAINT_Y
	_line(st, lane.point(k, a) + up, lane.point(k, b) + up, lane.forward(k), wide, col)


func _line(st: SurfaceTool, a: Vector3, b: Vector3, along: Vector3, wide: float, col: Color) -> void:
	var h := along * wide * 0.5
	CircuitDressing._quad(st, [a - h, b - h, b + h, a + h], Vector3.UP, col)


func _add(st: SurfaceTool, name_: String) -> void:
	var mi := MeshInstance3D.new()
	mi.name = name_
	mi.mesh = st.commit()
	mi.material_override = TrackBuilder._road_material()
	add_child(mi)


## Concrete wall with a mesh fence on top, solid from end to end; its first metres are striped.
func _wall(obstacles: RefCounted) -> void:
	var st := CircuitDressing._start()
	var net := CircuitDressing._start()
	for k in range(lane.wall_a, lane.wall_b):
		var a := lane.point(k, lane.wall(k))
		var b := lane.point(k + 1, lane.wall(k + 1))
		var o := lane.out(k)
		var c := CONCRETE
		if k < lane.wall_a + 4:
			c = CircuitDressing.RED if k % 2 == 0 else WHITE
		CircuitDressing._beam(st, a - o * 0.15, b - o * 0.15, o, -0.3, WALL_H, 0.3, c)
		CircuitDressing._beam(st, a - o * 0.17, b - o * 0.17, o, 0.62, 0.80, 0.02, TEAMS[(k / 12) % TEAMS.size()] if k >= lane.wall_a + 4 else c)
		walls += 1
		if k >= lane.wall_a + 6 and k < lane.wall_b - 6:
			var up := Vector3.UP * 1.5
			var y := Vector3.UP * WALL_H
			for v: Vector3 in [a + y, b + y, b + y + up, a + y, b + y + up, a + y + up]:
				net.set_color(Color.WHITE)
				net.set_normal(-o)
				net.add_vertex(v)
			CircuitDressing._beam(st, a, b, o, WALL_H + 1.46, WALL_H + 1.52, 0.04, GREY)
			if k % 2 == 0:
				CircuitDressing._beam(st, a, a + (b - a).normalized() * 0.07, o, WALL_H, WALL_H + 1.5, 0.07, GREY)
		if obstacles != null:
			var along := b - a
			obstacles.AddBox((a + b) * 0.5, atan2(along.x, along.z), along.length() * 0.5 + 0.05, 0.42)
	CircuitDressing._quad(st, [lane.point(lane.wall_a, lane.wall(lane.wall_a) - 0.15), lane.point(lane.wall_a, lane.wall(lane.wall_a) + 0.15),
		lane.point(lane.wall_a, lane.wall(lane.wall_a) + 0.15) + Vector3.UP * WALL_H, lane.point(lane.wall_a, lane.wall(lane.wall_a) - 0.15) + Vector3.UP * WALL_H], -lane.forward(lane.wall_a), CircuitDressing.RED)
	var mi := MeshInstance3D.new()
	mi.name = "PitWall"
	mi.mesh = st.commit()
	mi.material_override = CircuitDressing._paint(Color.WHITE, 0.85)
	add_child(mi)
	var m := CircuitDressing._paint(Color(0.55, 0.58, 0.60, 0.16), 0.7)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var ni := MeshInstance3D.new()
	ni.name = "PitNet"
	ni.mesh = net.commit()
	ni.material_override = m
	ni.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ni)
	# Timing stands against the wall, one for every third box: a bench, two screens and a small roof.
	var t := PropMesh.new()
	for b in range(1, lane.boxes.size(), 3):
		var k := lane.k_of_s(float(lane.boxes[b]))
		var room := lane.mid(k) - lane.half - lane.wall(k)
		if k <= lane.wall_a + 4 or k >= lane.wall_b - 4:
			continue
		var col: Color = TEAMS[b % TEAMS.size()]
		t.stand(lane.point(k, lane.wall(k) + 0.55), -lane.out(k))
		if room > 1.4:
			_perch(t, col)
		_screens(t)
		for x: float in [-1.35, 1.35]:
			t.box(Vector3(0.07, 2.6, 0.07), Vector3(x, 1.3, 0.35), GREY)
			t.bar(Vector3(x, 2.05, 0.35), Vector3(x, 2.56, -0.20), 0.025, 0.025, GREY, 5, false)
		t.slab(Vector3(0, 2.56, 0.12), Vector2(3.0, 1.15), Vector3(0, 2.68, 0.16), Vector2(2.8, 0.95), col, true)
		t.box(Vector3(3.02, 0.06, 1.17), Vector3(0, 2.58, 0.12), WHITE, true)
		props += 1
	t.finish(self, "TimingStands", 700.0)


## Bench with three stools and a desk, at the pit wall.
static func _perch(t: PropMesh, col: Color) -> void:
	t.slab(Vector3(0, 0, 0.14), Vector2(2.7, 0.66), Vector3(0, 0.42, 0.14), Vector2(2.6, 0.56), col)
	t.box(Vector3(2.62, 0.03, 0.58), Vector3(0, 0.435, 0.14), DARK)
	for x: float in [-0.85, 0.0, 0.85]:
		t.bar(Vector3(x, 0.44, -0.02), Vector3(x, 0.74, -0.02), 0.03, 0.03, GREY, 6, false)
		t.bar(Vector3(x, 0.74, -0.02), Vector3(x, 0.81, -0.02), 0.16, 0.17, DARK, 8)
	t.slab(Vector3(0, 0.95, 0.36), Vector2(2.6, 0.44), Vector3(0, 0.99, 0.36), Vector2(2.6, 0.44), DARK, true)
	for x: float in [-0.6, 0.6]:
		t.box(Vector3(0.40, 0.015, 0.14), Vector3(x, 1.0, 0.24), GREY)           # keyboards


## Timing screens, seen from the lane: rows of lap times on the left, a course line on the right.
static func _screens(t: PropMesh) -> void:
	for x: float in [-0.88, 0.0, 0.88]:
		t.mat = PropMesh.PLAIN
		t.box(Vector3(0.80, 0.50, 0.06), Vector3(x, 1.45, 0.40), DARK, true)
		t.box(Vector3(0.10, 0.25, 0.04), Vector3(x, 1.10, 0.42), GREY)
		t.mat = PropMesh.SCREEN
		var glass := func(at: Vector2, size: Vector2, y: float, col: Color) -> void:
			t.quad(Vector3(x + at.x, 1.45 + at.y, y), Vector3(x + at.x + size.x, 1.45 + at.y, y), Vector3(x + at.x + size.x, 1.45 + at.y + size.y, y), Vector3(x + at.x, 1.45 + at.y + size.y, y), Vector3.FORWARD, col)
		glass.call(Vector2(-0.36, -0.21), Vector2(0.72, 0.42), 0.366, Color(0.07, 0.12, 0.20))
		for k in 5:
			var col: Color = [Color(0.75, 0.35, 0.85), Color(0.35, 0.85, 0.45), Color(0.92, 0.90, 0.55), Color(0.85, 0.88, 0.90), Color(0.85, 0.88, 0.90)][k]
			glass.call(Vector2(-0.32, 0.12 - 0.075 * k), Vector2(0.64 - 0.09 * ((k * 2 + int(x * 3.0)) % 4), 0.035), 0.362, col)
	t.mat = PropMesh.PLAIN


## Where nothing is built (the airfield), cones mark the lane.
func _cone_line() -> void:
	var at: Array = []
	for k in range(lane.wall_a, lane.wall_b + 1, 3):
		at.append([Transform3D(Basis(), lane.point(k, lane.wall(k))), Color.WHITE])
	TrackMesh.scatter(self, cone_mesh(), at, 400.0)


static func cone_mesh() -> Mesh:
	var t := TrackMesh.new()
	t.box(Vector3(0.36, 0.04, 0.36), Vector3(0, 0.02, 0), DARK)
	t.bar(Vector3(0, 0.04, 0), Vector3(0, 0.26, 0), 0.13, 0.085, Color(0.95, 0.35, 0.06), 8, false)
	t.bar(Vector3(0, 0.26, 0), Vector3(0, 0.38, 0), 0.085, 0.06, Color(0.95, 0.95, 0.95), 8, false)
	t.bar(Vector3(0, 0.38, 0), Vector3(0, 0.50, 0), 0.06, 0.03, Color(0.95, 0.35, 0.06), 8)
	return t.mesh()


## In front of every box: tyres, a tool chest, a jack, a fuel drum on a trolley, against the garage. An awning where nothing is built.
func _boxes(ground: Node3D) -> void:
	var t := PropMesh.new()
	var tall := PropMesh.new()
	for b in lane.boxes.size():
		var k := lane.k_of_s(float(lane.boxes[b]))
		var col: Color = TEAMS[(b * 5 + 2) % TEAMS.size()]
		var edge := lane.outer(k)
		var o := lane.out(k)
		var f := lane.forward(k)
		var base := lane.point(k, edge)
		t.stand(base, -o)
		var narrow := edge - lane.mid(k) - lane.half < 4.4        # keep the box itself clear
		if not narrow:
			for x: float in [-3.2, 3.1]:
				if _rng.randf() < 0.75:
					TracksideVehicles.tyres(t, Vector3(x, 0.02, 0.35), _rng.randi_range(2, 4))
			if _rng.randf() < 0.7:
				TracksideVehicles.chest(t, Vector3(-2.1, 0.02, 0.32), col)
			if _rng.randf() < 0.5:
				_drum(t, Vector3(2.2, 0.0, 0.35))
			props += 1
		if int(lane.has_building[b]) == 1:
			continue
		# Pop-up awning with a table, on the grass or concrete behind the lane.
		var c := base + o * 2.3
		if ground != null:
			c.y = minf(c.y, float(ground.FieldHeightAt(c)) + 0.5)
		tall.stand(c, -o)
		_awning(tall, col, 5.6, 3.6)
		props += 1
	t.finish(self, "BoxKit", 600.0)
	tall.finish(self, "Awnings", 900.0)


## Fuel drum strapped to a trolley, with a hand pump and its hose.
static func _drum(t: PropMesh, foot: Vector3) -> void:
	var red := Color(0.74, 0.13, 0.11)
	t.mat = PropMesh.PLAIN
	t.box(Vector3(0.66, 0.05, 0.62), foot + Vector3(0, 0.13, 0), GREY, true)
	for x: float in [-0.33, 0.33]:
		t.bar(foot + Vector3(x - 0.03, 0.10, 0.15), foot + Vector3(x + 0.03, 0.10, 0.15), 0.10, 0.10, DARK, 10)
		t.bar(foot + Vector3(x * 0.8, 0.13, -0.28), foot + Vector3(x * 0.8, 1.15, -0.34), 0.018, 0.018, GREY, 5, false)
	t.bar(foot + Vector3(-0.27, 1.15, -0.34), foot + Vector3(0.27, 1.15, -0.34), 0.018, 0.018, GREY, 5)
	t.bar(foot + Vector3(0, 0.16, 0), foot + Vector3(0, 1.0, 0), 0.27, 0.27, red, 12)
	for y: float in [0.17, 0.43, 0.70, 0.97]:
		t.bar(foot + Vector3(0, y, 0), foot + Vector3(0, y + 0.03, 0), 0.285, 0.285, red.darkened(0.15), 12)
	t.mat = PropMesh.METAL
	t.bar(foot + Vector3(0.10, 1.0, 0), foot + Vector3(0.10, 1.28, 0), 0.03, 0.03, GREY, 6)
	t.bar(foot + Vector3(0.10, 1.25, 0), foot + Vector3(0.28, 1.36, 0.05), 0.012, 0.012, GREY, 4)
	t.mat = PropMesh.PLAIN
	t.bar(foot + Vector3(0.10, 1.20, 0), foot + Vector3(-0.12, 1.12, 0.22), 0.018, 0.018, DARK, 5, false)
	t.bar(foot + Vector3(-0.12, 1.12, 0.22), foot + Vector3(-0.16, 0.55, 0.30), 0.018, 0.018, DARK, 5)


static func _awning(t: PropMesh, col: Color, wide: float, deep: float) -> void:
	var w := wide * 0.5
	var d := deep * 0.5
	for x: float in [-w + 0.05, w - 0.05]:
		for z: float in [-d + 0.05, d - 0.05]:
			t.box(Vector3(0.05, 2.7, 0.05), Vector3(x, 1.1, z), GREY)
	var top := Vector3(0, 3.25, 0)
	var ring: Array[Vector3] = [Vector3(-w, 2.4, -d), Vector3(w, 2.4, -d), Vector3(w, 2.4, d), Vector3(-w, 2.4, d)]
	for i in 4:
		var a := ring[i]
		var b := ring[(i + 1) % 4]
		var out := (a + b) * 0.5 * Vector3(1, 0, 1) + Vector3.UP * 2.0
		t.quad(a, b, top, top, out, col.lightened(0.08 * (i % 2)))
		t.quad(a, b, b - Vector3(0, 0.28, 0), a - Vector3(0, 0.28, 0), out * Vector3(1, 0, 1), WHITE)
	t.quad(ring[0], ring[1], ring[1] - Vector3(0, 2.6, 0), ring[0] - Vector3(0, 2.6, 0), Vector3(0, 0, -1), col.darkened(0.15))
	t.box(Vector3(1.8, 0.05, 0.7), Vector3(-0.9, 0.75, -d + 0.6), Color(0.84, 0.84, 0.82), true)
	for x: float in [-1.7, -0.1]:
		t.box(Vector3(0.04, 0.74, 0.6), Vector3(x, 0.37, -d + 0.6), GREY)
	t.box(Vector3(0.45, 0.26, 0.30), Vector3(-1.35, 0.90, -d + 0.55), Color(0.20, 0.36, 0.58))          # cool box, helmet, papers
	t.bar(Vector3(-0.70, 0.78, -d + 0.6), Vector3(-0.70, 0.98, -d + 0.6), 0.13, 0.12, col, 8)
	t.slab(Vector3(-0.70, 0.98, -d + 0.6), Vector2(0.20, 0.20), Vector3(-0.70, 1.05, -d + 0.6), Vector2(0.10, 0.10), col)
	t.box(Vector3(0.30, 0.02, 0.21), Vector3(-0.32, 0.79, -d + 0.6), WHITE)
	TracksideVehicles.chest(t, Vector3(1.4, 0.0, -d + 0.45), DARK.lightened(0.12))
	t.mat = PropMesh.PLAIN
	for x: float in [-w + 0.05, w - 0.05]:                  # braces under the roof
		for s: float in [-1.0, 1.0]:
			t.bar(Vector3(x, 1.9, s * (d - 0.05)), Vector3(x, 2.38, s * (d - 0.65)), 0.018, 0.018, GREY, 4, false)


func _signs() -> void:
	var t := TrackMesh.new()
	# The limit: a red ring on both sides where the lane begins, struck out where it ends.
	for q: Array in [[lane.wall_a, true], [lane.wall_b, false]]:
		var k: int = q[0]
		var f := lane.forward(k)
		for off: float in [lane.wall(k) + 0.1, lane.outer(k) + 0.25]:
			t.stand(lane.point(k, off), -f)
			t.box(Vector3(0.07, 2.5, 0.07), Vector3(0, 1.2, -0.05), GREY)
			t.disc(Vector3(0, 2.3, 0), 0.42, Vector3.BACK, CircuitDressing.RED if q[1] else DARK)
			t.disc(Vector3(0, 2.3, 0.012), 0.33, Vector3.BACK, WHITE)
			TrackMesh.text(self, "%d" % roundi(lane.limit * 3.6), t.at * Transform3D(Basis(), Vector3(0, 2.3, 0.03)), 0.42, DARK if q[1] else GREY, 160.0)
	# "PIT" board with an arrow on the way in, 60 m before the lane leaves the road.
	var k0 := lane.wall_a
	t.stand(lane.point(k0, lane.wall(k0) + 0.1) - lane.forward(k0) * 0.4, -lane.forward(k0))
	t.box(Vector3(1.6, 0.8, 0.06), Vector3(0, 3.3, 0), Color(0.05, 0.18, 0.32), true)
	t.box(Vector3(0.09, 3.4, 0.09), Vector3(0, 1.7, -0.08), GREY)
	TrackMesh.text(self, ("PIT  >" if lane.side < 0.0 else "<  PIT"), t.at * Transform3D(Basis(), Vector3(0, 3.3, 0.05)), 0.62, WHITE, 300.0)
	# Exit lights, green over red.
	var k1 := lane.wall_b
	t.stand(lane.point(k1, lane.outer(k1) + 0.45) + lane.forward(k1) * 1.2, -lane.forward(k1))
	t.box(Vector3(0.09, 2.9, 0.09), Vector3(0, 1.4, -0.12), GREY)
	t.box(Vector3(0.42, 0.95, 0.22), Vector3(0, 2.6, 0), DARK)
	t.finish(self, "PitSigns", 700.0)
	for q: Array in [[2.84, Color(0.25, 0.03, 0.03), 0.0], [2.38, Color(0.10, 0.95, 0.35), 2.5]]:
		var l := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = 0.14
		s.height = 0.28
		s.radial_segments = 12
		s.rings = 6
		l.mesh = s
		var m := StandardMaterial3D.new()
		m.albedo_color = q[1]
		m.emission_enabled = q[2] > 0.0
		m.emission = q[1]
		m.emission_energy_multiplier = q[2]
		l.material_override = m
		l.transform = t.at * Transform3D(Basis(), Vector3(0, q[0], 0.08))
		add_child(l)
