class_name TracksideModels
extends RefCounted
## People, animals and what stands about round a circuit (vehicles: TracksideVehicles). Clean low poly, all made up, +z = front.
## PAINT and CLOTH faces take each copy's own colour; trousers, skin and hair are picked per copy by the shader (PropMesh).
## near = the detailed model, otherwise the plain one for far away.

const GLASS := Color(0.55, 0.67, 0.74)
const TYRE := Color(0.09, 0.09, 0.10)
const GREY := Color(0.62, 0.64, 0.66)
const DARK := Color(0.16, 0.16, 0.17)
const OFF_WHITE := Color(0.93, 0.93, 0.91)
const W := Color.WHITE

enum Pose { SITTING, STANDING, WAVING }


## Ridge tent with a porch: a rounded tunnel in the owner's colour, a dark doorway, poles and guy lines.
static func tent(near: bool) -> Mesh:
	var t := PropMesh.new()
	var arc := func(z: float, wide: float, high: float) -> Array[Vector3]:
		var o: Array[Vector3] = []
		var n := 6 if near else 4
		for k in n + 1:
			var a := PI * k / n
			o.append(Vector3(-cos(a) * wide, pow(sin(a), 0.8) * high, z))
		return o
	var rows: Array = [arc.call(-1.75, 0.55, 0.45), arc.call(-1.25, 0.98, 1.05), arc.call(0.0, 1.15, 1.38), arc.call(1.0, 1.10, 1.30), arc.call(1.45, 1.00, 1.18)]
	t.mat = PropMesh.CLOTH
	for i in rows.size() - 1:
		for k in rows[0].size() - 1:
			var a: Vector3 = rows[i][k]
			t.quad(a, rows[i][k + 1], rows[i + 1][k + 1], rows[i + 1][k], a + rows[i][k + 1] - Vector3(0, 0.4, 0), W if i != 2 else Color(0.80, 0.80, 0.80))
	for e: Array in [[rows[0], -1.0, PropMesh.CLOTH, Color(0.85, 0.85, 0.85)], [rows[3], 1.0, PropMesh.PLAIN, Color(0.20, 0.20, 0.22)]]:
		t.mat = e[2]
		for k in range(1, rows[0].size() - 1):
			t.quad(e[0][0], e[0][k], e[0][k + 1], e[0][0], Vector3(0, 0, e[1]), e[3])
	t.mat = PropMesh.PLAIN
	t.box(Vector3(1.9, 0.03, 0.6), Vector3(0, 0.015, 1.25), Color(0.45, 0.47, 0.50))
	if near:
		for i: int in [1, 2, 4]:
			for k in rows[i].size() - 1:
				t.bar(rows[i][k] * 1.006, rows[i][k + 1] * 1.006, 0.016, 0.016, GREY, 3, false)
		for q: Vector3 in [Vector3(-1.75, 0, -1.4), Vector3(1.75, 0, -1.4), Vector3(-1.8, 0, 1.9), Vector3(1.8, 0, 1.9)]:
			t.bar(q, Vector3(signf(q.x) * 0.85, 0.95, signf(q.z) * 1.2), 0.008, 0.008, OFF_WHITE, 3, false)
	return t.mesh()


## A person: shirt in the copy's colour. Sitting ones have their origin on the seat, the others at their feet.
## overalls: trousers in the same colour, with a pale band round the chest.
static func person(pose: int, near: bool, overalls := false) -> Mesh:
	var t := PropMesh.new()
	var legs := PropMesh.CLOTH if overalls else PropMesh.TROUSERS
	var hip := 0.0
	if pose == Pose.SITTING:
		t.mat = legs
		for x: float in [-0.10, 0.10]:
			if near:
				t.bar(Vector3(x, 0.08, -0.05), Vector3(x * 1.2, 0.09, 0.40), 0.085, 0.065, W, 5)
				t.bar(Vector3(x * 1.2, 0.09, 0.40), Vector3(x * 1.2, -0.36, 0.44), 0.062, 0.05, W, 5, false)
		if not near:
			t.box(Vector3(0.34, 0.15, 0.50), Vector3(0, 0.08, 0.15), W)
	else:
		hip = 0.86
		t.mat = legs
		if near:
			for x: float in [-0.10, 0.10]:
				t.bar(Vector3(x * 1.15, 0.06, 0), Vector3(x, 0.90, 0), 0.062, 0.092, W, 5, false)
			t.mat = PropMesh.PLAIN
			for x: float in [-0.115, 0.115]:
				t.slab(Vector3(x, 0, 0.045), Vector2(0.10, 0.27), Vector3(x, 0.09, 0.01), Vector2(0.09, 0.16), Color(0.24, 0.22, 0.21))
		else:
			t.box(Vector3(0.30, 0.88, 0.18), Vector3(0, 0.44, 0), W)
	var lean := 0.03 if pose == Pose.SITTING else 0.0
	t.mat = PropMesh.CLOTH
	var neck := Vector3(0, hip + 0.56, lean)
	if not near:
		t.box(Vector3(0.44, 0.56, 0.23), Vector3(0, hip + 0.29, 0), W)
		t.mat = PropMesh.SKIN
		t.box(Vector3(0.18, 0.20, 0.19), Vector3(0, hip + 0.69, lean + 0.01), W)
		t.mat = PropMesh.HAIR
		t.box(Vector3(0.20, 0.08, 0.21), Vector3(0, hip + 0.81, lean - 0.01), W)
		return t.mesh()
	t.slab(Vector3(0, hip, 0), Vector2(0.32, 0.21), Vector3(0, hip + 0.40, lean * 0.7), Vector2(0.43, 0.24), W)
	t.slab(Vector3(0, hip + 0.40, lean * 0.7), Vector2(0.43, 0.24), neck, Vector2(0.17, 0.13), W)
	if overalls:
		t.mat = PropMesh.PLAIN
		t.slab(Vector3(0, hip + 0.24, 0.01), Vector2(0.41, 0.25), Vector3(0, hip + 0.30, 0.01), Vector2(0.42, 0.26), OFF_WHITE)
	for s: float in [-1.0, 1.0]:
		var top := Vector3(s * 0.215, hip + 0.45, lean)
		var elbow := Vector3(s * 0.27, hip + 0.19, 0.0)
		var hand := Vector3(s * 0.25, hip - 0.04, 0.10)
		if pose == Pose.SITTING:
			hand = Vector3(s * 0.11, hip + 0.17, 0.27)
		elif pose == Pose.WAVING and s > 0.0:
			elbow = Vector3(0.42, hip + 0.56, 0.05)
			hand = Vector3(0.37, hip + 0.86, 0.08)
		elif pose == Pose.WAVING:                          # the other hand on the hip
			elbow = Vector3(-0.38, hip + 0.22, -0.05)
			hand = Vector3(-0.19, hip + 0.07, 0.08)
		t.mat = PropMesh.CLOTH
		t.bar(top, elbow, 0.058, 0.045, W, 5, false)
		t.mat = PropMesh.SKIN
		t.bar(elbow, hand, 0.042, 0.036, W, 5)
	t.mat = PropMesh.SKIN
	var head := neck + Vector3(0, 0.155, 0.015)
	t.bar(neck - Vector3(0, 0.02, 0), neck + Vector3(0, 0.07, 0.01), 0.05, 0.05, W, 5, false)
	t.slab(head - Vector3(0, 0.105, -0.015), Vector2(0.105, 0.12), head - Vector3(0, 0.02, 0), Vector2(0.165, 0.195), W, true)
	t.slab(head - Vector3(0, 0.02, 0), Vector2(0.165, 0.195), head + Vector3(0, 0.075, 0), Vector2(0.155, 0.185), W)
	t.mat = PropMesh.HAIR
	t.slab(head + Vector3(0, 0.045, -0.012), Vector2(0.180, 0.205), head + Vector3(0, 0.125, -0.012), Vector2(0.125, 0.145), W)
	t.box(Vector3(0.172, 0.10, 0.05), head + Vector3(0, 0.0, -0.085), W)
	return t.mesh()


static func sheep(near: bool) -> Mesh:
	var t := PropMesh.new()
	var wool := Color(0.90, 0.88, 0.82)
	if not near:
		t.box(Vector3(0.50, 0.50, 1.0), Vector3(0, 0.62, 0), wool, true)
		t.box(Vector3(0.18, 0.22, 0.32), Vector3(0, 0.80, 0.62), DARK)
		t.box(Vector3(0.36, 0.38, 0.70), Vector3(0, 0.19, 0), DARK)
		return t.mesh()
	t.hull([[Vector3(0, 0.68, -0.58), 0.10, 0.12], [Vector3(0, 0.66, -0.46), 0.25, 0.25], [Vector3(0, 0.64, -0.10), 0.32, 0.31], [Vector3(0, 0.65, 0.28), 0.29, 0.29], [Vector3(0, 0.74, 0.50), 0.17, 0.19]], 8, wool)
	t.hull([[Vector3(0, 0.82, 0.46), 0.10, 0.12], [Vector3(0, 0.86, 0.60), 0.095, 0.105], [Vector3(0, 0.78, 0.80), 0.055, 0.06]], 6, DARK)
	t.slab(Vector3(0, 0.90, 0.52), Vector2(0.17, 0.17), Vector3(0, 0.99, 0.50), Vector2(0.09, 0.10), wool)
	for s: float in [-1.0, 1.0]:
		t.slab(Vector3(s * 0.13, 0.88, 0.57), Vector2(0.13, 0.07), Vector3(s * 0.16, 0.92, 0.55), Vector2(0.09, 0.03), DARK, true)
		for z: float in [-0.34, 0.30]:
			t.bar(Vector3(s * 0.15, 0.0, z), Vector3(s * 0.16, 0.45, z), 0.032, 0.050, DARK, 5, false)
	return t.mesh()


## Round straw bale in its net, the coiled ends paler and darker in turn.
static func bale(near: bool) -> Mesh:
	var t := PropMesh.new()
	var straw := Color(0.84, 0.70, 0.38)
	var sides := 16 if near else 9
	if not near:
		t.bar(Vector3(-0.6, 0.65, 0), Vector3(0.6, 0.65, 0), 0.65, 0.65, straw, sides)
		t.bar(Vector3(0.6, 0.65, 0), Vector3(-0.6, 0.65, 0), 0.64, 0.64, straw.darkened(0.06), sides)
		return t.mesh()
	for k in 4:
		var x := -0.6 + 0.3 * k
		t.bar(Vector3(x, 0.65, 0), Vector3(x + 0.3, 0.65, 0), 0.65 if k % 2 == 0 else 0.635, 0.635 if k % 2 == 0 else 0.65, straw.darkened(0.05 * (k % 2)), sides, false)
	for s: float in [-1.0, 1.0]:
		for k in 5:
			t.disc(Vector3(s * (0.6 + 0.012 * k), 0.65, 0), 0.65 - 0.13 * k, Vector3(s, 0, 0), straw.darkened(0.16 if k % 2 == 0 else 0.04), sides)
	return t.mesh()


## Small high-wing aeroplane, parked.
static func light_plane() -> Mesh:
	var t := PropMesh.new()
	t.hull([[Vector3(0, 1.20, 2.35), 0.24, 0.24], [Vector3(0, 1.22, 2.15), 0.42, 0.38], [Vector3(0, 1.26, 1.30), 0.52, 0.46], [Vector3(0, 1.36, 0.95), 0.55, 0.56], [Vector3(0, 1.36, -0.70), 0.54, 0.56],
		[Vector3(0, 1.42, -1.70), 0.34, 0.36], [Vector3(0, 1.55, -4.60), 0.09, 0.14]], 10, OFF_WHITE)
	# Cabin glass between nose and wing.
	t.mat = PropMesh.GLASS
	t.slab(Vector3(0, 1.62, 0.55), Vector2(1.02, 1.55), Vector3(0, 2.02, 0.30), Vector2(0.86, 0.95), GLASS)
	t.mat = PropMesh.PAINT
	for s: float in [-1.0, 1.0]:
		t.plank(Vector3(0, 2.08, 0.35), Vector3(s * 3.0, 2.12, 0.35), 1.50, 1.50, 0.20, 0.18, Vector3.UP, OFF_WHITE)
		t.plank(Vector3(s * 3.0, 2.12, 0.35), Vector3(s * 5.4, 2.18, 0.30), 1.50, 1.05, 0.18, 0.10, Vector3.UP, W)
		t.plank(Vector3(0, 1.62, -4.15), Vector3(s * 1.65, 1.62, -4.25), 0.95, 0.62, 0.09, 0.05, Vector3.UP, OFF_WHITE)
	t.plank(Vector3(0, 1.60, -4.20), Vector3(0, 2.75, -4.62), 1.15, 0.62, 0.10, 0.06, Vector3.RIGHT, W)
	t.mat = PropMesh.PAINT
	for s: float in [-1.0, 1.0]:                      # a stripe down each side
		t.quad(Vector3(s * 0.550, 1.22, 1.0), Vector3(s * 0.550, 1.22, -0.70), Vector3(s * 0.550, 1.38, -0.70), Vector3(s * 0.550, 1.38, 1.0), Vector3(s, 0, 0), W)
		t.mat = PropMesh.METAL
		t.bar(Vector3(s * 0.50, 1.02, 0.35), Vector3(s * 2.6, 2.04, 0.40), 0.035, 0.035, GREY, 5, false)
		t.bar(Vector3(s * 0.40, 0.95, 0.10), Vector3(s * 1.10, 0.26, 0.10), 0.045, 0.03, GREY, 5, false)
		t.mat = PropMesh.PAINT
		t.slab(Vector3(s * 1.12, 0.20, 0.02), Vector2(0.17, 0.62), Vector3(s * 1.12, 0.42, 0.06), Vector2(0.13, 0.34), W, true)       # wheel fairing
		t.mat = PropMesh.PLAIN
		t.bar(Vector3(s * 1.12 - 0.06, 0.17, 0.05), Vector3(s * 1.12 + 0.06, 0.17, 0.05), 0.17, 0.17, TYRE, 10)
	t.bar(Vector3(0, 0.95, 1.90), Vector3(0, 0.25, 1.98), 0.04, 0.03, GREY, 5, false)
	t.bar(Vector3(-0.06, 0.16, 1.98), Vector3(0.06, 0.16, 1.98), 0.16, 0.16, TYRE, 10)
	t.hull([[Vector3(0, 1.20, 2.34), 0.17, 0.17], [Vector3(0, 1.20, 2.62), 0.03, 0.03]], 8, Color(0.78, 0.14, 0.12))
	for s: float in [-1.0, 1.0]:
		t.slab(Vector3(0, 1.20, 2.46), Vector2(0.09, 0.05), Vector3(0, 1.20 + s * 0.92, 2.46), Vector2(0.11, 0.02), DARK)
	return t.mesh()


## A large airliner, plain white (the airfield at Dunsfold).
static func airliner() -> Mesh:
	var t := PropMesh.new()
	var c := Color(0.93, 0.93, 0.92)
	var blue := Color(0.16, 0.30, 0.55)
	t.hull([[Vector3(0, 5.1, 32.0), 0.25, 0.25], [Vector3(0, 5.2, 31.2), 1.1, 1.1], [Vector3(0, 5.4, 29.0), 2.2, 2.2], [Vector3(0, 5.55, 26.0), 2.95, 2.95], [Vector3(0, 5.6, 22.0), 3.2, 3.2], [Vector3(0, 5.6, -16.0), 3.2, 3.2],
		[Vector3(0, 6.1, -25.0), 2.4, 2.6], [Vector3(0, 6.9, -33.0), 1.1, 1.3], [Vector3(0, 7.3, -37.0), 0.35, 0.45]], 18, c)
	t.hull([[Vector3(0, 6.6, 27.6), 0.4, 0.4], [Vector3(0, 7.6, 24.6), 2.0, 1.4], [Vector3(0, 7.8, 21.0), 2.3, 1.6], [Vector3(0, 7.8, 9.0), 2.3, 1.6], [Vector3(0, 7.0, 3.0), 2.0, 1.2]], 14, c)
	t.mat = PropMesh.GLASS
	for s: float in [-1.0, 1.0]:
		for k in 38:
			t.quad(Vector3(s * 3.21, 5.95, 21 - k), Vector3(s * 3.21, 5.95, 20.62 - k), Vector3(s * 3.15, 6.45, 20.62 - k), Vector3(s * 3.15, 6.45, 21 - k), Vector3(s, 0, 0), Color(0.28, 0.35, 0.42))
	t.box(Vector3(1.9, 0.55, 0.9), Vector3(0, 8.05, 25.7), Color(0.28, 0.35, 0.42))
	t.mat = PropMesh.PLAIN
	for s: float in [-1.0, 1.0]:
		t.plank(Vector3(s * 2.2, 4.3, 2.0), Vector3(s * 12.0, 5.1, -4.5), 14.5, 8.2, 1.5, 0.9, Vector3.UP, c)
		t.plank(Vector3(s * 12.0, 5.1, -4.5), Vector3(s * 30.0, 6.5, -15.0), 8.2, 3.0, 0.9, 0.3, Vector3.UP, c)
		t.plank(Vector3(s * 30.0, 6.5, -15.0), Vector3(s * 31.0, 8.6, -16.8), 3.0, 1.1, 0.3, 0.12, Vector3.RIGHT, blue)
		t.plank(Vector3(s * 0.8, 7.3, -30.5), Vector3(s * 11.0, 8.2, -36.0), 6.5, 2.6, 0.7, 0.25, Vector3.UP, c)
		for e: Array in [[11.5, 4.2], [20.5, -3.0]]:
			var m := Vector3(s * e[0], 3.5, e[1])
			t.hull([[m + Vector3(0, 0, 3.0), 1.15, 1.15], [m + Vector3(0, 0, 2.2), 1.38, 1.38], [m + Vector3(0, 0, -0.6), 1.28, 1.28], [m + Vector3(0, 0, -2.2), 0.85, 0.85]], 14, c, false)
			t.hull([[m + Vector3(0, 0, 2.7), 1.14, 1.14], [m + Vector3(0, 0, 2.6), 1.14, 1.14]], 14, DARK)
			t.hull([[m + Vector3(0, 0, 3.0), 0.12, 0.12], [m + Vector3(0, 0, 2.6), 0.40, 0.40]], 8, GREY)
			t.hull([[m + Vector3(0, 0, -1.9), 0.80, 0.80], [m + Vector3(0, 0, -3.4), 0.35, 0.35]], 10, GREY)
			t.slab(m + Vector3(0, 1.0, -1.2), Vector2(0.35, 4.0), m + Vector3(0, 2.1, -2.6), Vector2(0.25, 4.0), c)
		for z: float in [0.6, -1.0, -2.6]:
			for x: float in [2.9, 4.1]:
				t.bar(Vector3(s * x - 0.28, 0.65, z), Vector3(s * x + 0.28, 0.65, z), 0.65, 0.65, TYRE, 12)
				t.disc(Vector3(s * x + s * 0.30, 0.65, z), 0.32, Vector3(s, 0, 0), GREY, 10)
		t.box(Vector3(0.35, 3.8, 0.35), Vector3(s * 3.5, 2.6, -1.0), GREY)
		t.box(Vector3(0.25, 0.25, 3.8), Vector3(s * 3.5, 0.75, -1.0), GREY, true)
		t.bar(Vector3(s * 0.25, 0.55, 23), Vector3(s * 0.65, 0.55, 23), 0.55, 0.55, TYRE, 12)
		t.quad(Vector3(s * 3.23, 5.1, 22), Vector3(s * 3.23, 5.1, -16), Vector3(s * 3.23, 5.4, -16), Vector3(s * 3.23, 5.4, 22), Vector3(s, 0, 0), blue)
	t.box(Vector3(0.3, 3.0, 0.3), Vector3(0, 1.8, 23), GREY)
	t.plank(Vector3(0, 7.8, -29.0), Vector3(0, 18.5, -37.0), 10.0, 4.0, 0.9, 0.35, Vector3.RIGHT, blue)
	return t.mesh()


static func turbine() -> Mesh:
	var t := PropMesh.new()
	t.bar(Vector3(0, -0.5, 0), Vector3(0, 0.5, 0), 1.9, 1.7, Color(0.68, 0.67, 0.64), 14)
	for k in 3:
		t.bar(Vector3(0, 0.5 + 10.5 * k, 0), Vector3(0, 11.0 + 10.5 * k, 0), 1.05 - 0.16 * k, 0.89 - 0.16 * k, OFF_WHITE, 14, false)
	t.box(Vector3(0.8, 1.9, 0.1), Vector3(0, 1.6, 1.02), GREY)
	t.hull([[Vector3(0, 32.7, -2.2), 0.50, 0.55], [Vector3(0, 32.7, -1.4), 0.80, 0.85], [Vector3(0, 32.7, 1.3), 0.85, 0.90], [Vector3(0, 32.7, 1.8), 0.62, 0.65]], 8, OFF_WHITE)
	t.hull([[Vector3(0, 32.7, 1.8), 0.62, 0.62], [Vector3(0, 32.7, 2.5), 0.50, 0.50], [Vector3(0, 32.7, 2.95), 0.12, 0.12]], 10, OFF_WHITE)
	var home := t.at
	for k in 3:
		t.at = home * Transform3D(Basis(Vector3.BACK, TAU * k / 3.0 + 0.3), Vector3(0, 32.7, 2.25))
		t.bar(Vector3(0, 0.3, 0), Vector3(0, 1.2, 0), 0.24, 0.24, GREY, 8, false)
		# Broad near the hub, thin and flatter to the wind at the tip.
		var line: Array = [[1.2, 0.45, 0.40, 0.9], [3.2, 1.35, 0.30, 0.55], [9.0, 0.80, 0.16, 0.25], [14.5, 0.25, 0.06, 0.08]]
		for i in 3:
			var f := func(q: Array) -> Array[Vector3]:
				var along := Vector3(cos(q[3]), 0, sin(q[3]))
				var thick := Vector3(-sin(q[3]), 0, cos(q[3]))
				var m := Vector3(0, q[0], 0)
				return [m + along * q[1] * 0.35, m + thick * q[2] * 0.5, m - along * q[1] * 0.65, m - thick * q[2] * 0.5]
			var a: Array[Vector3] = f.call(line[i])
			var b: Array[Vector3] = f.call(line[i + 1])
			for q in 4:
				t.quad(a[q], a[(q + 1) % 4], b[(q + 1) % 4], b[q], (a[q] + a[(q + 1) % 4]) * 0.5 - Vector3(0, line[i][0], 0), OFF_WHITE if i < 2 else Color(0.86, 0.30, 0.20))
	t.at = home
	return t.mesh()
