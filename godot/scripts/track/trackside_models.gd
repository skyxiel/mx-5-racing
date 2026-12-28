class_name TracksideModels
extends RefCounted
## Simple solid models used many times round a circuit. White parts take each copy's own colour. All made up, +z = front.

const GLASS := Color(0.10, 0.13, 0.16)
const TYRE := Color(0.08, 0.08, 0.09)
const GREY := Color(0.62, 0.64, 0.66)
const DARK := Color(0.16, 0.16, 0.17)
const SKIN := Color(0.78, 0.60, 0.50)
const W := Color.WHITE


static func _wheels(t: TrackMesh, half: float, axles: Array, r: float) -> void:
	for z: float in axles:
		for x: float in [-half, half]:
			t.bar(Vector3(x - 0.1, r, z), Vector3(x + 0.1, r, z), r, r, TYRE, 10)


static func car() -> Mesh:
	var t := TrackMesh.new()
	t.box(Vector3(1.76, 0.50, 4.2), Vector3(0, 0.55, 0), W)
	t.box(Vector3(1.60, 0.08, 1.2), Vector3(0, 0.82, 1.35), W)
	var lo: Array[Vector3] = [Vector3(-0.80, 0.80, -1.75), Vector3(0.80, 0.80, -1.75), Vector3(0.80, 0.80, 0.95), Vector3(-0.80, 0.80, 0.95)]
	var hi: Array[Vector3] = [Vector3(-0.62, 1.38, -1.25), Vector3(0.62, 1.38, -1.25), Vector3(0.62, 1.38, 0.15), Vector3(-0.62, 1.38, 0.15)]
	for i in 4:
		var j := (i + 1) % 4
		t.quad(lo[i], lo[j], hi[j], hi[i], (lo[i] + lo[j]) * Vector3(1, 0, 1) + Vector3(0, 0.4, 0), GLASS)
	t.quad(hi[0], hi[1], hi[2], hi[3], Vector3.UP, W)
	for x: float in [-0.62, 0.62]:
		t.box(Vector3(0.34, 0.14, 0.05), Vector3(x, 0.66, 2.10), Color(0.92, 0.92, 0.86))
		t.box(Vector3(0.34, 0.14, 0.05), Vector3(x, 0.66, -2.10), Color(0.60, 0.06, 0.06))
	_wheels(t, 0.80, [-1.3, 1.3], 0.32)
	return t.mesh()


static func van() -> Mesh:
	var t := TrackMesh.new()
	t.box(Vector3(1.95, 1.75, 4.1), Vector3(0, 1.32, -0.65), W)
	t.box(Vector3(1.90, 0.75, 1.3), Vector3(0, 0.82, 2.0), W)
	t.quad(Vector3(-0.92, 1.2, 2.3), Vector3(0.92, 1.2, 2.3), Vector3(0.85, 2.1, 1.4), Vector3(-0.85, 2.1, 1.4), Vector3(0, 0.5, 1), GLASS)
	for x: float in [-0.93, 0.93]:
		t.quad(Vector3(x, 1.2, 2.25), Vector3(x, 1.2, 1.4), Vector3(x, 2.1, 1.4), Vector3(x, 1.2, 2.25), Vector3(x, 0, 0), GLASS)
		t.box(Vector3(0.3, 0.2, 0.05), Vector3(x * 0.75, 0.9, 2.66), Color(0.92, 0.92, 0.86))
	_wheels(t, 0.88, [-1.7, 1.75], 0.35)
	return t.mesh()


## Race lorry with its side awning out over a prepared work space.
static func lorry() -> Mesh:
	var t := TrackMesh.new()
	t.at = Transform3D(Basis(), Vector3(-2.6, 0, 0))
	t.box(Vector3(2.5, 2.9, 9.2), Vector3(0, 2.45, -1.6), W)
	t.box(Vector3(2.52, 0.5, 9.22), Vector3(0, 1.9, -1.6), DARK)
	t.box(Vector3(2.4, 2.5, 2.1), Vector3(0, 1.85, 4.6), W)
	t.box(Vector3(2.2, 0.9, 0.05), Vector3(0, 2.45, 5.66), GLASS)
	_wheels(t, 1.1, [-5.0, -3.8, 4.6], 0.5)
	t.box(Vector3(5.2, 0.10, 8.4), Vector3(3.8, 3.3, -1.6), W, true)
	for z: float in [-5.7, -1.6, 2.5]:
		t.box(Vector3(0.09, 3.2, 0.09), Vector3(6.3, 1.65, z), GREY)
	t.box(Vector3(4.8, 0.03, 8.0), Vector3(3.8, 0.12, -1.6), Color(0.42, 0.43, 0.45))
	t.box(Vector3(1.0, 1.0, 0.5), Vector3(1.8, 0.6, -5.0), Color(0.72, 0.12, 0.10))
	for j in 4:
		t.bar(Vector3(5.6, 0.14 + 0.22 * j, -5.0), Vector3(5.6, 0.34 + 0.22 * j, -5.0), 0.3, 0.3, TYRE, 10)
	return t.mesh()


static func camper() -> Mesh:
	var t := TrackMesh.new()
	t.box(Vector3(2.2, 2.2, 5.2), Vector3(0, 1.65, -0.7), Color(0.93, 0.93, 0.91))
	t.box(Vector3(2.0, 1.4, 1.3), Vector3(0, 1.15, 2.4), Color(0.93, 0.93, 0.91))
	t.box(Vector3(2.22, 0.25, 5.22), Vector3(0, 1.15, -0.7), W)
	t.quad(Vector3(-0.95, 1.4, 3.06), Vector3(0.95, 1.4, 3.06), Vector3(0.9, 2.2, 1.95), Vector3(-0.9, 2.2, 1.95), Vector3(0, 0.6, 1), GLASS)
	for x: float in [-1.11, 1.11]:
		t.box(Vector3(0.03, 0.6, 1.2), Vector3(x, 2.0, -1.2), GLASS)
	_wheels(t, 1.0, [-2.0, 2.2], 0.36)
	return t.mesh()


static func tent() -> Mesh:
	var t := TrackMesh.new()
	var top := 1.5
	for i in 8:
		for j in 3:
			var ring := func(q: int, n: int) -> Vector3:
				var a := TAU * q / 8.0
				var up := sin(PI * 0.5 * n / 3.0)
				var r := cos(PI * 0.5 * n / 3.0)
				return Vector3(cos(a) * 1.7 * r, up * top, sin(a) * 1.3 * r)
			var a: Vector3 = ring.call(i, j)
			t.quad(a, ring.call(i + 1, j), ring.call(i + 1, j + 1), ring.call(i, j + 1), a + Vector3.UP * 0.3, W if i % 4 != 1 else Color(0.35, 0.36, 0.38))
	return t.mesh()


## Someone sitting (feet left out: hidden by the row in front) or standing.
static func person(standing := false) -> Mesh:
	var t := TrackMesh.new()
	var y := 0.0
	if standing:
		t.box(Vector3(0.30, 0.82, 0.20), Vector3(0, 0.41, 0), Color(0.16, 0.18, 0.26))
		y = 0.80
	else:
		t.box(Vector3(0.34, 0.16, 0.45), Vector3(0, 0.08, 0.15), Color(0.16, 0.18, 0.26))
	t.box(Vector3(0.42, 0.55, 0.24), Vector3(0, y + 0.32, 0), W)
	t.box(Vector3(0.20, 0.24, 0.21), Vector3(0, y + 0.73, 0.01), SKIN)
	t.box(Vector3(0.21, 0.09, 0.22), Vector3(0, y + 0.85, -0.01), Color(0.20, 0.13, 0.08))
	return t.mesh()


static func sheep() -> Mesh:
	var t := TrackMesh.new()
	t.box(Vector3(0.50, 0.55, 1.0), Vector3(0, 0.62, 0), Color(0.86, 0.84, 0.78), true)
	t.box(Vector3(0.40, 0.12, 0.85), Vector3(0, 0.93, 0), Color(0.88, 0.86, 0.80))
	t.box(Vector3(0.20, 0.24, 0.34), Vector3(0, 0.78, 0.62), DARK, true)
	for x: float in [-0.16, 0.16]:
		for z: float in [-0.34, 0.34]:
			t.box(Vector3(0.09, 0.40, 0.09), Vector3(x, 0.18, z), DARK)
	return t.mesh()


static func bale() -> Mesh:
	var t := TrackMesh.new()
	t.bar(Vector3(-0.6, 0.65, 0), Vector3(0.6, 0.65, 0), 0.65, 0.65, Color(0.78, 0.66, 0.36), 12)
	t.bar(Vector3(0.6, 0.65, 0), Vector3(-0.6, 0.65, 0), 0.60, 0.60, Color(0.70, 0.58, 0.30), 12)
	return t.mesh()


## Small high-wing aeroplane, parked.
static func light_plane() -> Mesh:
	var t := TrackMesh.new()
	t.bar(Vector3(0, 1.25, 2.4), Vector3(0, 1.35, -0.6), 0.45, 0.58, Color(0.92, 0.92, 0.91), 8)
	t.bar(Vector3(0, 1.35, -0.6), Vector3(0, 1.55, -4.6), 0.58, 0.12, Color(0.92, 0.92, 0.91), 8)
	t.box(Vector3(10.8, 0.14, 1.5), Vector3(0, 2.1, 0.5), W, true)
	t.box(Vector3(3.3, 0.08, 0.9), Vector3(0, 1.6, -4.3), W, true)
	t.box(Vector3(0.08, 1.3, 1.0), Vector3(0, 2.2, -4.4), W)
	t.box(Vector3(1.0, 0.5, 1.4), Vector3(0, 1.80, 0.6), GLASS)
	t.box(Vector3(0.12, 1.9, 0.05), Vector3(0, 1.25, 2.45), DARK, true)
	for q: Vector3 in [Vector3(-1.1, 0.25, 0.2), Vector3(1.1, 0.25, 0.2), Vector3(0, 0.25, 2.0)]:
		t.bar(q - Vector3(0.07, 0, 0), q + Vector3(0.07, 0, 0), 0.24, 0.24, TYRE, 8)
		t.bar(q, Vector3(q.x * 0.3, 1.0, q.z), 0.04, 0.04, GREY, 4)
	return t.mesh()


## A large airliner, plain white (the airfield at Dunsfold).
static func airliner() -> Mesh:
	var t := TrackMesh.new()
	var c := Color(0.90, 0.90, 0.90)
	t.bar(Vector3(0, 5.6, 26), Vector3(0, 5.9, 31), 3.2, 1.0, c, 14)
	t.bar(Vector3(0, 5.6, 26), Vector3(0, 5.6, -18), 3.2, 3.2, c, 14, false)
	t.bar(Vector3(0, 5.6, -18), Vector3(0, 7.2, -35), 3.2, 0.5, c, 14)
	t.bar(Vector3(0, 8.3, 22), Vector3(0, 8.3, 6), 1.6, 1.4, c, 10)
	for s: float in [-1.0, 1.0]:
		t.quad(Vector3(s * 2.5, 4.4, 9), Vector3(s * 30, 6.4, -13), Vector3(s * 30, 6.4, -16.5), Vector3(s * 2.5, 4.4, -6), Vector3.UP, c)
		t.quad(Vector3(s * 0.8, 7.0, -27), Vector3(s * 11, 7.8, -35), Vector3(s * 11, 7.8, -37.5), Vector3(s * 0.8, 7.0, -34), Vector3.UP, c)
		for e: Array in [[11.5, 3.0], [20.5, -4.5]]:
			t.bar(Vector3(s * e[0], 3.4, e[1] + 4.0), Vector3(s * e[0], 3.4, e[1] - 1.0), 1.25, 0.9, GREY, 10)
		for z: float in [0.0, -3.0]:
			t.bar(Vector3(s * 3.6, 0.9, z), Vector3(s * 4.4, 0.9, z), 0.9, 0.9, TYRE, 10)
		t.box(Vector3(0.4, 4.0, 0.4), Vector3(s * 3.4, 2.4, -1.5), GREY)
		t.box(Vector3(0.05, 0.5, 42), Vector3(s * 3.18, 6.0, 4), DARK)
	t.box(Vector3(0.4, 4.0, 0.4), Vector3(0, 2.0, 23), GREY)
	t.bar(Vector3(-0.5, 0.7, 23), Vector3(0.5, 0.7, 23), 0.7, 0.7, TYRE, 10)
	t.quad(Vector3(0, 8.0, -24), Vector3(0, 18.5, -35), Vector3(0, 18.5, -38.5), Vector3(0, 7.2, -35), Vector3.RIGHT, Color(0.16, 0.30, 0.55))
	return t.mesh()


static func turbine() -> Mesh:
	var t := TrackMesh.new()
	t.bar(Vector3.ZERO, Vector3(0, 32, 0), 1.0, 0.55, W, 10)
	t.box(Vector3(1.4, 1.4, 3.6), Vector3(0, 32.6, 0.4), W, true)
	for k in 3:
		var a := TAU * k / 3.0 + 0.3
		var d := Vector3(sin(a), cos(a), 0)
		t.bar(Vector3(0, 32.6, 2.3), Vector3(0, 32.6, 2.3) + d * 14.0, 0.45, 0.10, W, 4)
	return t.mesh()
