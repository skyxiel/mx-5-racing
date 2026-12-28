class_name TracksideVehicles
extends RefCounted
## Parked vehicles round a circuit: everyday shapes, no real make or badge. +z = front, wheels on y = 0, driver on the right.
## near = the detailed model (clear windows, seats, wheel arches), otherwise the plain one drawn far away with the same outline.
## All dimensions [m] are made up to look right.

const TRIM := Color(0.15, 0.16, 0.17)
const INSIDE := Color(0.24, 0.25, 0.27)
const SEAT := Color(0.38, 0.39, 0.42)
const PANE := Color(0.55, 0.67, 0.74)        ## far away the windows are pale and solid
const RIM := Color(0.72, 0.74, 0.76)
const HEAD := Color(0.95, 0.95, 0.90)
const TAIL := Color(0.72, 0.09, 0.08)
const AMBER := Color(0.92, 0.50, 0.10)
const PLATE_FRONT := Color(0.94, 0.94, 0.92)
const PLATE_REAR := Color(0.95, 0.80, 0.20)
const STEEL := Color(0.62, 0.64, 0.66)
const W := Color.WHITE

## body: rows of [z, half width, underside, crease, waist, half width there, top]. axles: z. r: tyre radius.
## cabin: windscreen foot z, its top z, rear window's top z, its foot z, foot height, roof height, half widths below and above.
## sides: windows along the side, 0 = front, 1 = back.
const HATCH := {
	"body": [[-2.00, 0.76, 0.32, 0.52, 0.80, 0.72, 0.86], [-1.88, 0.85, 0.25, 0.56, 0.90, 0.80, 0.93], [-1.00, 0.88, 0.20, 0.56, 0.92, 0.82, 0.94], [0.95, 0.88, 0.20, 0.55, 0.90, 0.81, 0.93],
		[1.50, 0.87, 0.22, 0.55, 0.85, 0.76, 0.90], [1.82, 0.84, 0.23, 0.53, 0.79, 0.71, 0.83], [2.00, 0.73, 0.25, 0.49, 0.71, 0.62, 0.74]],
	"axles": [-1.28, 1.27], "r": 0.315, "cabin": [1.05, 0.28, -1.50, -1.86, 0.90, 1.44, 0.80, 0.61], "sides": [[0.05, 0.47], [0.52, 0.93]]}
const SALOON := {
	"body": [[-2.32, 0.74, 0.34, 0.54, 0.84, 0.70, 0.92], [-2.20, 0.84, 0.27, 0.58, 0.92, 0.78, 0.98], [-1.50, 0.89, 0.21, 0.58, 0.94, 0.82, 0.98], [-0.90, 0.90, 0.20, 0.57, 0.93, 0.83, 0.95], [0.95, 0.90, 0.20, 0.55, 0.90, 0.82, 0.92],
		[1.70, 0.88, 0.22, 0.55, 0.84, 0.76, 0.89], [2.10, 0.85, 0.23, 0.53, 0.78, 0.70, 0.82], [2.30, 0.73, 0.25, 0.49, 0.70, 0.61, 0.73]],
	"axles": [-1.38, 1.40], "r": 0.325, "cabin": [1.05, 0.22, -1.02, -1.68, 0.90, 1.42, 0.81, 0.60], "sides": [[0.06, 0.49], [0.54, 0.90]]}
const TALL := {
	"body": [[-2.18, 0.80, 0.44, 0.66, 0.96, 0.78, 1.02], [-2.08, 0.89, 0.36, 0.70, 1.06, 0.85, 1.09], [-1.00, 0.92, 0.32, 0.70, 1.08, 0.87, 1.10], [0.90, 0.92, 0.32, 0.68, 1.06, 0.86, 1.09],
		[1.60, 0.91, 0.34, 0.68, 1.02, 0.82, 1.07], [1.98, 0.88, 0.34, 0.66, 0.97, 0.77, 1.02], [2.16, 0.78, 0.37, 0.62, 0.88, 0.69, 0.92]],
	"axles": [-1.32, 1.36], "r": 0.365, "cabin": [1.02, 0.40, -1.88, -2.06, 1.06, 1.66, 0.85, 0.69], "sides": [[0.04, 0.36], [0.40, 0.68], [0.72, 0.95]], "rails": true}
const VAN := {
	"body": [[-2.70, 0.93, 0.40, 0.64, 1.10, 0.92, 1.12], [-2.62, 0.97, 0.34, 0.66, 1.12, 0.94, 1.14], [0.95, 0.97, 0.32, 0.66, 1.12, 0.94, 1.14], [1.75, 0.96, 0.32, 0.65, 1.06, 0.90, 1.12],
		[2.40, 0.92, 0.33, 0.62, 0.94, 0.80, 0.99], [2.62, 0.81, 0.36, 0.57, 0.84, 0.72, 0.88]],
	"axles": [-1.72, 1.72], "r": 0.345, "cabin": [1.92, 1.12, 0.45, 0.45, 1.10, 2.02, 0.92, 0.80], "sides": [[0.10, 0.88]], "load": [-2.66, 0.45, 2.12]}
const CAMPER := {
	"body": [[-2.75, 0.95, 0.40, 0.62, 0.90, 0.95, 0.92], [0.95, 0.98, 0.34, 0.66, 1.10, 0.94, 1.12], [1.85, 0.96, 0.32, 0.65, 1.06, 0.90, 1.12],
		[2.52, 0.92, 0.33, 0.62, 0.94, 0.80, 0.99], [2.74, 0.81, 0.36, 0.57, 0.84, 0.72, 0.88]],
	"axles": [-1.75, 1.85], "r": 0.345, "cabin": [2.02, 1.25, 0.75, 0.75, 1.10, 1.95, 0.92, 0.80], "sides": [[0.10, 0.88]]}


static func cars(near: bool) -> Array[Mesh]:
	return [car(HATCH, near), car(SALOON, near), car(TALL, near)]


static func car(s: Dictionary, near: bool) -> Mesh:
	var t := PropMesh.new()
	_body(t, s, near, W, PropMesh.PAINT)
	_cabin(t, s, near, W, PropMesh.PAINT)
	if s.has("rails") and near:
		for x: float in [-0.66, 0.66]:
			t.mat = PropMesh.METAL
			t.slab(Vector3(x, 1.72, -0.7), Vector2(0.04, 1.8), Vector3(x, 1.76, -0.7), Vector2(0.03, 1.7), STEEL, true)
	return t.mesh()


static func van(near: bool) -> Mesh:
	var t := PropMesh.new()
	_body(t, VAN, near, W, PropMesh.PAINT)
	_cabin(t, VAN, near, W, PropMesh.PAINT)
	# The load space: straight sides, a little narrower at the top, with a raised middle on the roof.
	var z0: float = VAN.load[0]
	var z1: float = VAN.load[1]
	var top: float = VAN.load[2]
	var mid := (z0 + z1) * 0.5
	var long := z1 - z0
	t.mat = PropMesh.PAINT
	t.slab(Vector3(0, 1.10, mid), Vector2(1.88, long), Vector3(0, top - 0.10, mid), Vector2(1.72, long - 0.06), W)
	t.slab(Vector3(0, top - 0.10, mid), Vector2(1.72, long - 0.06), Vector3(0, top, mid), Vector2(1.44, long - 0.24), W)
	if near:
		t.mat = PropMesh.PLAIN
		for s: float in [-1.0, 1.0]:
			t.box(Vector3(0.02, 0.05, 2.0), Vector3(s * 0.915, 1.42, -1.3), TRIM)                 # sliding door rail
			t.box(Vector3(0.03, 0.05, 0.16), Vector3(s * 0.955, 1.02, 0.25), TRIM)
			t.box(Vector3(0.015, 1.5, 0.03), Vector3(s * 0.02, 1.25, z0 - 0.02), TRIM)               # back doors
			t.mat = PropMesh.GLASS
			t.box(Vector3(0.52, 0.42, 0.03), Vector3(s * 0.40, 1.62, z0 + 0.01), PANE)
			t.mat = PropMesh.PLAIN
	return t.mesh()


static func camper(near: bool) -> Mesh:
	var t := PropMesh.new()
	var cream := Color(0.93, 0.92, 0.88)
	_body(t, CAMPER, near, cream, PropMesh.PLAIN)
	_cabin(t, CAMPER, near, cream, PropMesh.PLAIN)
	t.mat = PropMesh.PLAIN
	t.box(Vector3(2.16, 1.85, 3.45), Vector3(0, 1.72, -1.0), cream, true)
	t.slab(Vector3(0, 2.02, 0.95), Vector2(2.16, 2.0), Vector3(0, 2.64, 0.72), Vector2(2.16, 1.5), cream, true)       # bed over the cab
	t.slab(Vector3(0, 2.62, -0.70), Vector2(2.16, 4.18), Vector3(0, 2.72, -0.70), Vector2(1.90, 3.9), cream.darkened(0.06))
	t.mat = PropMesh.PAINT
	for s: float in [-1.0, 1.0]:                                          # stripes in the van's own colour
		t.box(Vector3(0.02, 0.16, 3.5), Vector3(s * 1.085, 1.16, -1.02), W)
		if near:
			t.box(Vector3(0.02, 0.05, 3.5), Vector3(s * 1.085, 1.34, -1.02), W)
	for w: Array in [[1.0, -1.9, 0.9], [1.0, -0.2, 0.8], [-1.0, -1.7, 1.1]]:
		t.mat = PropMesh.PLAIN
		if near:
			t.box(Vector3(0.05, 0.64, float(w[2]) + 0.1), Vector3(w[0] * 1.08, 1.90, w[1]), TRIM)
		t.mat = PropMesh.LIT
		t.box(Vector3(0.05, 0.54, w[2]), Vector3(w[0] * 1.092, 1.90, w[1]), PANE)
	t.mat = PropMesh.PLAIN
	if near:
		t.box(Vector3(0.04, 1.68, 0.62), Vector3(-1.085, 1.70, -0.35), cream.darkened(0.12))        # the door, its step, a rolled awning
		t.box(Vector3(0.35, 0.05, 0.6), Vector3(-1.15, 0.52, -0.35), TRIM, true)
		t.bar(Vector3(-1.14, 2.50, -2.6), Vector3(-1.14, 2.50, 0.4), 0.075, 0.075, Color(0.80, 0.81, 0.81), 7)
		t.box(Vector3(0.8, 0.10, 0.7), Vector3(0, 2.76, -1.3), Color(0.82, 0.86, 0.88))
		for x: float in [-0.28, 0.28]:                                                        # ladder
			t.box(Vector3(0.03, 1.6, 0.03), Vector3(x + 0.55, 1.85, -2.86), STEEL)
		for k in 5:
			t.box(Vector3(0.56, 0.03, 0.03), Vector3(0.55, 1.2 + 0.30 * k, -2.86), STEEL)
	return t.mesh()


## Race lorry with its side awning out over a prepared work space.
static func lorry(near: bool) -> Mesh:
	var t := PropMesh.new()
	t.at = Transform3D(Basis(), Vector3(-2.6, 0, 0))
	t.mat = PropMesh.PAINT
	t.box(Vector3(2.5, 2.75, 9.2), Vector3(0, 2.52, -1.6), W, true)
	t.mat = PropMesh.PLAIN
	t.box(Vector3(2.52, 0.10, 9.24), Vector3(0, 3.90, -1.6), STEEL)
	t.box(Vector3(2.52, 0.08, 9.24), Vector3(0, 1.17, -1.6), STEEL, true)
	t.box(Vector3(0.9, 0.35, 10.4), Vector3(0, 0.92, 0.0), TRIM, true)                    # frame
	for s: float in [-1.0, 1.0]:
		t.box(Vector3(0.06, 0.55, 3.6), Vector3(s * 1.2, 0.78, 0.6), STEEL, true)          # side guard
		for z: float in ([-5.0, -3.8, 4.6] if near else [-4.4, 4.6]):
			t.wheel(Vector3(s * 1.08, 0.5, z), 0.5, 0.32, s, RIM, near)
	# The cab: a waist-high front, windows all round, a wind deflector.
	t.mat = PropMesh.PAINT
	t.slab(Vector3(0, 0.75, 4.65), Vector2(2.42, 2.0), Vector3(0, 2.05, 4.65), Vector2(2.42, 1.96), W, true)
	var cab := {"cabin": [5.62, 5.46, 3.68, 3.68, 2.05, 3.05, 1.20, 1.14], "sides": [[0.08, 0.62]]}
	_cabin(t, cab, near, W, PropMesh.PAINT)
	t.mat = PropMesh.PAINT
	t.slab(Vector3(0, 3.08, 4.45), Vector2(2.2, 1.6), Vector3(0, 3.85, 3.95), Vector2(2.1, 0.5), W)
	t.mat = PropMesh.PLAIN
	t.box(Vector3(2.44, 0.42, 0.16), Vector3(0, 0.72, 5.66), TRIM, true)
	for k in (3 if near else 1):
		t.box(Vector3(1.5, 0.10 if near else 0.45, 0.05), Vector3(0, 1.32 + 0.17 * k, 5.66), TRIM)
	for s: float in [-1.0, 1.0]:
		t.mat = PropMesh.LAMP
		t.box(Vector3(0.40, 0.20, 0.08), Vector3(s * 0.92, 0.78, 5.72), HEAD)
		t.box(Vector3(0.34, 0.16, 0.05), Vector3(s * 0.95, 1.02, -6.22), TAIL)
		t.mat = PropMesh.PLAIN
		if near:
			t.box(Vector3(0.10, 0.50, 0.16), Vector3(s * 1.36, 2.62, 5.55), TRIM)
			t.bar(Vector3(s * 0.62, 0.70, -6.15), Vector3(s * 0.62, 1.10, -6.15), 0.05, 0.05, STEEL, 6)
	# Awning, its legs, floor and the team's things under it.
	t.mat = PropMesh.CLOTH
	t.slab(Vector3(3.8, 3.28, -1.6), Vector2(5.2, 8.4), Vector3(3.6, 3.42, -1.6), Vector2(4.7, 8.2), W, true)
	t.box(Vector3(0.04, 0.35, 8.4), Vector3(6.4, 3.10, -1.6), W, true)
	t.mat = PropMesh.PLAIN
	for z: float in [-5.7, -1.6, 2.5]:
		t.box(Vector3(0.08, 3.2, 0.08), Vector3(6.3, 1.65, z), STEEL)
	t.box(Vector3(4.8, 0.03, 8.0), Vector3(3.8, 0.12, -1.6), Color(0.46, 0.47, 0.49))
	if near:
		chest(t, Vector3(1.9, 0.13, -5.0), Color(0.72, 0.12, 0.10))
		tyres(t, Vector3(5.6, 0.13, -5.0), 4)
		tyres(t, Vector3(4.9, 0.13, -5.1), 3)
		t.mat = PropMesh.PLAIN
		t.box(Vector3(1.9, 0.05, 0.75), Vector3(3.4, 0.88, 1.7), Color(0.84, 0.84, 0.82), true)       # table and folding chairs
		for x: float in [2.6, 4.2]:
			t.box(Vector3(0.05, 0.75, 0.6), Vector3(x, 0.50, 1.7), STEEL)
		for x: float in [2.9, 3.9]:
			t.box(Vector3(0.45, 0.05, 0.45), Vector3(x, 0.55, 0.9), Color(0.18, 0.30, 0.52), true)
			t.box(Vector3(0.45, 0.45, 0.04), Vector3(x, 0.85, 0.68), Color(0.18, 0.30, 0.52))
			for q: float in [-0.2, 0.2]:
				t.box(Vector3(0.03, 0.42, 0.42), Vector3(x + q, 0.34, 0.9), STEEL)
	else:
		t.box(Vector3(1.0, 1.0, 0.5), Vector3(1.9, 0.6, -5.0), Color(0.72, 0.12, 0.10))
	return t.mesh()


## A stack of racing tyres on their rims, standing on `foot`.
static func tyres(t: PropMesh, foot: Vector3, high: int) -> void:
	for j in high:
		var y := foot + Vector3(0, 0.235 * j, 0)
		t.mat = PropMesh.PLAIN
		t.bar(y + Vector3(0, 0.01, 0), y + Vector3(0, 0.05, 0), 0.265, 0.30, Color(0.10, 0.10, 0.11), 12, false)
		t.bar(y + Vector3(0, 0.05, 0), y + Vector3(0, 0.18, 0), 0.30, 0.30, Color(0.13, 0.13, 0.14), 12, false)
		t.bar(y + Vector3(0, 0.18, 0), y + Vector3(0, 0.22, 0), 0.30, 0.265, Color(0.10, 0.10, 0.11), 12, j == high - 1)
	t.mat = PropMesh.METAL
	t.disc(foot + Vector3(0, 0.235 * high - 0.008, 0), 0.20, Vector3.UP, RIM, 12)
	t.disc(foot + Vector3(0, 0.235 * high - 0.004, 0), 0.07, Vector3.UP, TRIM, 8)


## Tool chest on wheels with its drawers towards +z.
static func chest(t: PropMesh, foot: Vector3, col: Color) -> void:
	t.mat = PropMesh.PLAIN
	for x: float in [-0.38, 0.38]:
		t.bar(foot + Vector3(x - 0.03, 0.06, 0), foot + Vector3(x + 0.03, 0.06, 0), 0.06, 0.06, TRIM, 8)
	t.box(Vector3(0.95, 0.82, 0.50), foot + Vector3(0, 0.53, 0), col, true)
	t.box(Vector3(0.99, 0.04, 0.54), foot + Vector3(0, 0.96, 0), TRIM, true)
	t.mat = PropMesh.METAL
	for k in 5:
		t.box(Vector3(0.85, 0.022, 0.02), foot + Vector3(0, 0.25 + 0.15 * k, 0.255), RIM)
	t.bar(foot + Vector3(0.50, 0.80, -0.2), foot + Vector3(0.50, 0.80, 0.2), 0.02, 0.02, RIM, 5)


# ---------------------------------------------------------------- body and cabin --

## Row values at any z along the body.
static func _row(body: Array, z: float) -> Array:
	for i in range(1, body.size()):
		if z <= body[i][0]:
			var f := clampf(inverse_lerp(body[i - 1][0], body[i][0], z), 0.0, 1.0)
			var o: Array = [z]
			for j in range(1, 7):
				o.append(lerpf(body[i - 1][j], body[i][j], f))
			return o
	return body[-1]


## Lower body with round wheel arches, lamps, bumpers, plates and wheels.
static func _body(t: PropMesh, s: Dictionary, near: bool, col: Color, paint: int) -> void:
	var body: Array = s.body
	var r: float = s.r
	var arch := r + 0.065
	var rows: Array = body.duplicate(true)
	if near:
		rows = rows.filter(func(q: Array) -> bool: return s.axles.all(func(a: float) -> bool: return absf(q[0] - a) > arch + 0.01))
		for a: float in s.axles:
			for e: float in [-1.0, 1.0]:                # straight down from the hub's height to the sill
				rows.append(_row(body, a + e * (arch + 0.004)))
			for k in 9:
				var g := PI * k / 8.0
				var q := _row(body, a - arch * cos(g))
				q[2] = r + arch * sin(g)
				rows.append(q)
		rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var half := func(q: Array) -> Array[Vector3]:
		var crease := maxf(q[3], float(q[2]) + 0.015)
		var waist := maxf(q[4], crease + 0.015)
		var bulge := lerpf(q[1], q[5], clampf((crease - float(q[3])) / (waist - float(q[3])), 0.0, 1.0))      # over an arch the crease moves up the side
		return [Vector3(bulge - 0.035 * clampf((crease - float(q[2])) / 0.3, 0.0, 1.0), q[2], q[0]), Vector3(bulge, crease, q[0]), Vector3(q[5], waist, q[0]), Vector3(float(q[5]) - 0.10, maxf(q[6], waist), q[0]), Vector3(0, maxf(q[6], waist) + 0.015, q[0])]
	var cabin: Array = s.cabin
	for i in rows.size() - 1:
		var a: Array[Vector3] = half.call(rows[i])
		var b: Array[Vector3] = half.call(rows[i + 1])
		var z := (float(rows[i][0]) + float(rows[i + 1][0])) * 0.5
		var under_cabin: bool = z < cabin[0] and z > cabin[3]
		for m: float in [1.0, -1.0]:
			var f := Vector3(m, 1, 1)
			for k in 4:
				t.mat = PropMesh.PLAIN if k == 3 and under_cabin else paint
				t.quad(a[k] * f, b[k] * f, b[k + 1] * f, a[k + 1] * f, Vector3(m, 0.1, 0) if k < 3 else Vector3.UP, INSIDE if k == 3 and under_cabin else col)
	t.mat = paint
	for e: Array in [[rows[0], -1.0], [rows[-1], 1.0]]:
		var a: Array[Vector3] = half.call(e[0])
		for k in 4:
			t.quad(a[k], a[k + 1], a[k + 1] * Vector3(-1, 1, 1), a[k] * Vector3(-1, 1, 1), Vector3(0, 0, e[1]), col)
	# Dark inside the arches and underneath.
	t.mat = PropMesh.PLAIN
	var tail: float = body[0][0]
	var nose: float = body[-1][0]
	var w: float = body[2][1]
	var low: float = body[2][2]
	var in_z: float = arch * 2.0 + float(s.axles[1]) - float(s.axles[0])         # from arch to arch
	var in_y := (r + arch if near else r + 0.12) - low
	t.box(Vector3((w - 0.25) * 2.0, in_y, in_z), Vector3(0, low + 0.02 + in_y * 0.5, (float(s.axles[0]) + float(s.axles[1])) * 0.5), Color(0.07, 0.07, 0.08), true)
	for m: float in [1.0, -1.0]:
		for a: float in s.axles:
			t.wheel(Vector3(m * (w - 0.125), r, a), r, 0.215, m, RIM, near)
		if near:
			var from: float = s.axles[0] + arch + 0.02
			var to: float = s.axles[1] - arch - 0.02
			t.mat = PropMesh.PLAIN
			t.box(Vector3(0.05, 0.09, to - from), Vector3(m * (w - 0.03), low + 0.045, (from + to) * 0.5), TRIM, true)      # sill
			var seam := _row(body, 0.0)
			for z: float in ([float(cabin[0]) - 0.22, lerpf(cabin[0], cabin[3], 0.50)] if s.sides.size() > 1 else [float(cabin[0]) - 0.25, cabin[3]]):      # door gaps
				var p: Array[Vector3] = half.call(_row(body, z))
				for k in 2:
					var lo := p[k] + Vector3(0.003, 0.09 if k == 0 else 0.0, 0)
					var hi := p[k + 1] + Vector3(0.003, 0, 0)
					var f := Vector3(m, 1, 1)
					t.quad(lo * f, (lo + Vector3(0, 0, 0.014)) * f, (hi + Vector3(0, 0, 0.014)) * f, hi * f, Vector3(m, 0, 0), TRIM)
			t.box(Vector3(0.03, 0.035, 0.15), Vector3(m * lerpf(seam[1], seam[5], 0.7), lerpf(seam[3], seam[4], 0.72), lerpf(cabin[0], cabin[3], 0.42)), TRIM)      # handle
		# Lamps sit in the corners.
		var f_y: float = lerpf(body[-1][3], body[-1][4], 0.75)
		var r_y: float = lerpf(body[0][3], body[0][4], 0.80)
		var f_x: float = float(body[-1][1]) - 0.15
		var r_x: float = float(body[0][1]) - 0.13
		t.mat = PropMesh.LAMP
		t.slab(Vector3(m * f_x, f_y - 0.075, nose - 0.045), Vector2(0.32, 0.14), Vector3(m * f_x, f_y + 0.06, nose - 0.075), Vector2(0.32, 0.14), HEAD, true)
		t.box(Vector3(0.26, 0.15, 0.10), Vector3(m * r_x, r_y, tail + 0.03), TAIL, true)
		if near:
			t.box(Vector3(0.08, 0.10, 0.12), Vector3(m * (f_x + 0.13), f_y - 0.005, nose - 0.075), AMBER, true)
			t.box(Vector3(0.24, 0.04, 0.10), Vector3(m * r_x, r_y - 0.04, tail + 0.025), AMBER, true)
	t.mat = PropMesh.PLAIN
	var f_low: float = body[-1][2]
	var wide: float = body[-1][1] * 2.0
	t.box(Vector3(wide - 0.10, 0.12, 0.10), Vector3(0, f_low + 0.07, nose - 0.02), TRIM, true)
	t.box(Vector3(wide * 0.52, 0.09, 0.05), Vector3(0, lerpf(body[-1][3], body[-1][4], 0.72), nose), TRIM)
	t.box(Vector3(float(body[0][1]) * 2.0 - 0.10, 0.13, 0.10), Vector3(0, float(body[0][2]) + 0.075, tail + 0.02), TRIM, true)
	if near:
		t.box(Vector3(0.52, 0.11, 0.03), Vector3(0, lerpf(f_low + 0.14, body[-1][3], 0.6), nose + 0.02), PLATE_FRONT, true)
		t.box(Vector3(0.52, 0.11, 0.03), Vector3(0, lerpf(body[0][3], body[0][4], 0.45), tail - 0.01), PLATE_REAR, true)


## Windows, pillars and roof over the waist, with seats, dash and wheel inside. Real openings with clear glass when near.
static func _cabin(t: PropMesh, s: Dictionary, near: bool, col: Color, paint: int) -> void:
	var c: Array = s.cabin
	var y0: float = c[4]
	var y1: float = c[5]
	var lo: float = c[6]
	var hi: float = c[7]
	t.see_through = near
	var straight: bool = is_equal_approx(c[2], c[3])           # a cab: solid back wall
	var front: Array[Vector3] = [Vector3(-lo, y0, c[0]), Vector3(lo, y0, c[0]), Vector3(hi, y1, c[1]), Vector3(-hi, y1, c[1])]
	var back: Array[Vector3] = [Vector3(-lo, y0, c[3]), Vector3(lo, y0, c[3]), Vector3(hi, y1, c[2]), Vector3(-hi, y1, c[2])]
	_window(t, front, [[0.05, 0.95]], Vector3(0, 0.3, 1), near, col, paint)
	_window(t, back, [] if straight else [[0.08, 0.92]], Vector3(0, 0.3, -1), near, col, paint)
	for m: float in [1.0, -1.0]:
		var side: Array[Vector3] = [Vector3(m * lo, y0, c[0]), Vector3(m * lo, y0, c[3]), Vector3(m * hi, y1, c[2]), Vector3(m * hi, y1, c[1])]
		_window(t, side, s.sides, Vector3(m, 0.2, 0), near, col, paint)
		if near:                                                   # door mirrors
			t.mat = paint
			t.slab(Vector3(m * (lo + 0.13), y0 + 0.06, float(c[0]) - 0.32), Vector2(0.20, 0.09), Vector3(m * (lo + 0.13), y0 + 0.20, float(c[0]) - 0.34), Vector2(0.18, 0.08), col, true)
			t.mat = PropMesh.PLAIN
			t.box(Vector3(0.12, 0.04, 0.05), Vector3(m * (lo + 0.03), y0 + 0.07, float(c[0]) - 0.32), TRIM, true)
	t.mat = paint
	var mid := (float(c[1]) + float(c[2])) * 0.5
	var long := float(c[1]) - float(c[2])
	t.slab(Vector3(0, y1, mid), Vector2(hi * 2.0, long), Vector3(0, y1 + 0.045, mid), Vector2(hi * 2.0 - 0.22, long - 0.22), col)
	t.see_through = false
	if not near:
		return
	# What shows through the glass. The floor is the dark deck at waist height, so seats start there.
	var deep := y1 - y0
	t.mat = PropMesh.PLAIN
	t.slab(Vector3(0, y0, float(c[0]) - 0.24), Vector2(lo * 1.8, 0.40), Vector3(0, y0 + 0.09, float(c[0]) - 0.34), Vector2(lo * 1.7, 0.18), INSIDE)
	var first := float(c[1]) - (0.50 if not straight else 0.38)
	for z: float in ([first] if straight else [first, first - 0.85]):
		for x: float in [-0.36 * lo / 0.80, 0.36 * lo / 0.80]:
			t.slab(Vector3(x, y0 - 0.02, z), Vector2(0.46, 0.14), Vector3(x, y0 + 0.50 * deep, z - 0.10), Vector2(0.40, 0.09), SEAT)
			t.box(Vector3(0.24, 0.16, 0.08), Vector3(x, y0 + 0.50 * deep + 0.10, z - 0.12), SEAT, true)
	var hub := Vector3(-0.36 * lo / 0.80, y0 + 0.10, float(c[0]) - 0.55)          # -x is the driver's right, facing +z
	for k in 8:
		var a := TAU * k / 8.0
		var b := TAU * (k + 1) / 8.0
		t.bar(hub + Vector3(cos(a), sin(a) * 0.92, sin(a) * 0.38) * 0.17, hub + Vector3(cos(b), sin(b) * 0.92, sin(b) * 0.38) * 0.17, 0.014, 0.014, TRIM, 4, false)


## One face of the cabin: frame, and windows from u0 to u1 along it.
static func _window(t: PropMesh, f: Array[Vector3], holes: Array, out: Vector3, near: bool, col: Color, paint: int) -> void:
	const V0 := 0.05
	const V1 := 0.90
	t.mat = paint
	if not near or holes.is_empty():
		t.quad(f[0], f[1], f[2], f[3], out, col)
		t.mat = PropMesh.GLASS
		for h: Array in holes:
			t.pane(f, h[0], h[1], V0, V1, out, PANE)
		return
	t.pane(f, 0.0, 1.0, 0.0, V0, out, col, 0.0)
	t.pane(f, 0.0, 1.0, V1, 1.0, out, col, 0.0)
	var u := 0.0
	for h: Array in holes:
		t.pane(f, u, h[0], V0, V1, out, col if u == 0.0 else TRIM, 0.0)
		u = h[1]
	t.pane(f, u, 1.0, V0, V1, out, col, 0.0)
	t.mat = PropMesh.GLASS
	for h: Array in holes:
		t.pane(f, h[0], h[1], V0, V1, out, PANE, -0.004)
