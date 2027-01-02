class_name CarShell
extends RefCounted
## The MX-5's painted body: proportions of the ND roadster, drawn as clean, simple surfaces (our own mesh, no maker's
## files or badges). One smooth skin is lofted from the keys below; wheel arches, cockpit, lamps, grille and shut
## lines are then cut out of it, so their edges are crisp at any distance. Display only.
##
## Frame as Mx5Car. All keys are ASSUMED (visual only, judged by eye) inside the published length and width.

const Z_NOSE := -1.995
const Z_TAIL := 1.920
const ARCH_GAP := 0.045                      ## tyre to arch lip
const R_WHEEL := VehicleVisual.WHEEL_RADIUS
const AXLES := [VehicleVisual.FRONT_AXLE_Z, VehicleVisual.REAR_AXLE_Z]
const OPENING := Rect2(-0.655, -0.302, 1.310, 1.352)      ## cockpit: x, z
const FLOOR_Y := 0.20
const POINTS := 35                          ## in the half section

## [z, value], metres.
const KEY_W := [[-1.995, 0.40], [-1.988, 0.50], [-1.965, 0.60], [-1.92, 0.69], [-1.86, 0.738], [-1.78, 0.790], [-1.65, 0.830], [-1.45, 0.850],
	[-1.155, 0.852], [-0.85, 0.840], [-0.50, 0.823], [-0.10, 0.815], [0.30, 0.820], [0.65, 0.837], [0.90, 0.850], [1.155, 0.853], [1.40, 0.842],
	[1.60, 0.806], [1.74, 0.752], [1.83, 0.690], [1.88, 0.62], [1.91, 0.53], [1.92, 0.46]]
const KEY_SHOULDER := [[-1.995, 0.46], [-1.988, 0.49], [-1.965, 0.525], [-1.90, 0.580], [-1.80, 0.640], [-1.60, 0.732], [-1.35, 0.800], [-1.155, 0.820],
	[-0.90, 0.814], [-0.60, 0.800], [-0.30, 0.803], [0.30, 0.812], [0.70, 0.836], [0.95, 0.866], [1.155, 0.880], [1.35, 0.880], [1.55, 0.856],
	[1.70, 0.822], [1.80, 0.776], [1.87, 0.71], [1.91, 0.63], [1.92, 0.57]]
const KEY_TOP := [[-1.995, 0.465], [-1.988, 0.500], [-1.965, 0.530], [-1.90, 0.566], [-1.80, 0.603], [-1.60, 0.657], [-1.30, 0.718], [-1.00, 0.763],
	[-0.70, 0.795], [-0.40, 0.820], [-0.30, 0.826], [0.30, 0.832], [1.10, 0.868], [1.30, 0.876], [1.50, 0.872], [1.65, 0.868], [1.765, 0.878],
	[1.795, 0.858], [1.815, 0.790], [1.87, 0.720], [1.91, 0.64], [1.92, 0.58]]
const KEY_BOTTOM := [[-1.995, 0.345], [-1.988, 0.285], [-1.965, 0.215], [-1.92, 0.168], [-1.86, 0.145], [-1.60, 0.130], [1.50, 0.130], [1.70, 0.170],
	[1.82, 0.225], [1.88, 0.280], [1.91, 0.35], [1.92, 0.40]]

## Height of the crease along the flank, as a share of the height from sill to shoulder: high over the front wheel,
## falling through the door, and up again into the rear haunch.
const KEY_CREASE := [[-1.995, 0.70], [-1.60, 0.80], [-1.155, 0.86], [-0.70, 0.80], [-0.10, 0.70], [0.35, 0.655], [0.75, 0.70], [1.155, 0.80], [1.55, 0.76], [1.92, 0.66]]

## Outlines in the front or rear view, right-hand side (x, y).
const HEADLAMP := [[0.420, 0.502], [0.500, 0.488], [0.620, 0.490], [0.705, 0.508], [0.752, 0.540], [0.766, 0.580], [0.742, 0.592], [0.660, 0.572], [0.540, 0.544], [0.440, 0.520]]
const INTAKE := [[0.600, 0.235], [0.665, 0.240], [0.715, 0.300], [0.722, 0.385], [0.690, 0.388], [0.640, 0.320]]
const GRILLE := [[-0.395, 0.182], [0.395, 0.182], [0.455, 0.208], [0.498, 0.290], [0.503, 0.350], [0.480, 0.388], [0.440, 0.402], [-0.440, 0.402], [-0.480, 0.388], [-0.503, 0.350], [-0.498, 0.290], [-0.455, 0.208]]
const TAIL_ROUND := Vector2(0.608, 0.665)
const TAIL_R := 0.060
const VALANCE := [[-0.52, 0.05], [0.52, 0.05], [0.52, 0.255], [0.44, 0.330], [-0.44, 0.330], [-0.52, 0.255]]

const FRONT := AABB(Vector3(-1, 0, -2.1), Vector3(2, 1.5, 0.75))
const REAR := AABB(Vector3(-1, 0, 1.45), Vector3(2, 1.5, 0.7))

static var _outlines := {}                   ## z in half millimetres -> half outline
static var _ends := {}                       ## (x, y, front) -> z on the nose or tail
static var _made := {}                       ## new lamps (2024) or not -> the finished body, shared by every car


# --------------------------------------------------------------------- shape --

## Cubic Hermite through (z, value) keys with finite-difference tangents (C1, smooth).
static func curve(keys: Array, z: float) -> float:
	var n := keys.size()
	if z <= keys[0][0]:
		return keys[0][1]
	if z >= keys[n - 1][0]:
		return keys[n - 1][1]
	var k := 1
	while z > keys[k][0]:
		k += 1
	var z0: float = keys[k - 1][0]
	var z1: float = keys[k][0]
	var v0: float = keys[k - 1][1]
	var v1: float = keys[k][1]
	var h := z1 - z0
	var m0: float = (v1 - v0) / h if k == 1 else (v1 - keys[k - 2][1]) / (z1 - keys[k - 2][0])
	var m1: float = (v1 - v0) / h if k == n - 1 else (keys[k + 1][1] - v0) / (keys[k + 1][0] - z0)
	var t := (z - z0) / h
	var t2 := t * t
	var t3 := t2 * t
	return (2 * t3 - 3 * t2 + 1) * v0 + (t3 - 2 * t2 + t) * h * m0 + (-2 * t3 + 3 * t2) * v1 + (t3 - t2) * h * m1


## Right half of the section at z: from under the sill, over the shoulder, to the middle of the top. Always 35 points
## (POINTS), so a crease is one row of the mesh from end to end and stays sharp.
static func section(z: float) -> PackedVector2Array:
	var w := curve(KEY_W, z)
	var ys := curve(KEY_SHOULDER, z)
	var yt := curve(KEY_TOP, z)
	var yb := curve(KEY_BOTTOM, z)
	var h := ys - yb
	# Between the arches the flank is cut in under the crease and turns out again to a sill that catches the light.
	var cut_in := smoothstep(-1.02, -0.52, z) * (1.0 - smoothstep(0.52, 1.02, z)) * 0.052
	var fc := curve(KEY_CREASE, z)
	var ends := smoothstep(-1.93, -1.62, z) * (1.0 - smoothstep(1.62, 1.84, z))
	var open := smoothstep(-0.46, -0.32, z) * (1.0 - smoothstep(1.06, 1.24, z))      # along the cockpit the top stays plain
	var dip := 0.017 * ends * (1.0 - open)                      # valley between the wing crest and the bonnet or boot lid
	var bulge := 0.022 * smoothstep(-1.82, -1.45, z) * (1.0 - smoothstep(-0.44, -0.34, z))
	var bw := lerpf(0.27, 0.43, smoothstep(-1.80, -0.45, z))    # raised middle of the bonnet, narrower towards the nose
	var c := PackedVector2Array([Vector2(0.90 * w, yb), Vector2(0.968 * w, yb + 0.030 * h), Vector2(0.990 * w, yb + 0.095 * h),
		Vector2(0.988 * w, yb + 0.155 * h), Vector2(0.990 * w - 0.85 * cut_in, yb + 0.235 * h), Vector2(0.994 * w - cut_in, yb + 0.37 * h),
		Vector2(0.998 * w - 0.62 * cut_in, yb + (fc - 0.15) * h), Vector2(1.0 * w - 0.10 * cut_in, yb + (fc - 0.024) * h), Vector2(0.998 * w, yb + (fc + 0.009) * h),
		Vector2(0.978 * w, yb + lerpf(fc, 0.965, 0.55) * h), Vector2(0.940 * w, yb + 0.965 * h), Vector2(0.868 * w, ys + 0.10 * dip),
		Vector2(0.775 * w, lerpf(ys, yt, 0.42) - 0.75 * dip), Vector2(0.67 * w, lerpf(ys, yt, 0.80) - dip),
		Vector2((bw + 0.050) * w, lerpf(ys, yt, 0.97) - 0.25 * dip), Vector2(bw * w, yt + 0.80 * bulge),
		Vector2(bw * 0.72 * w, yt + bulge), Vector2(0.0, yt + 1.12 * bulge)])
	var o := PackedVector2Array()
	var n := c.size()
	for i in n - 1:
		var p0 := c[maxi(i - 1, 0)]
		var p3 := c[i + 2] if i + 2 < n else Vector2(-c[n - 2].x, c[n - 2].y)
		o.append(c[i])
		o.append((c[i] + c[i + 1]) * 0.5625 - (p0 + p3) * 0.0625)      # Catmull-Rom at the half-way point
	o.append(c[n - 1])
	# Flared lips round the arches.
	for i in 21:
		for axle: float in AXLES:
			var d := Vector2(z - axle, o[i].y - R_WHEEL).length() - (R_WHEEL + ARCH_GAP + 0.012)
			o[i].x += 0.014 * exp(-d * d / 0.0036)
	return o


## Closed half outline of the car at z, from the middle of the floor to the middle of the top (cached to 0.5 mm).
static func outline(z: float) -> PackedVector2Array:
	var key := roundi(z * 2000.0)
	if not _outlines.has(key):
		var o := PackedVector2Array([Vector2(0, curve(KEY_BOTTOM, key / 2000.0))])
		o.append_array(section(key / 2000.0))
		_outlines[key] = o
	return _outlines[key]


## Height of the skin at (x, z), as if the cockpit were closed.
static func skin_y(x: float, z: float) -> float:
	var o := outline(z)
	x = absf(x)
	for i in range(o.size() - 1, 17, -1):
		if o[i - 1].x >= x and o[i].x <= x:
			return lerpf(o[i].y, o[i - 1].y, (x - o[i].x) / maxf(o[i - 1].x - o[i].x, 1e-6))
	return o[19].y


## Outermost x of the skin at height y, station z.
static func skin_x(y: float, z: float) -> float:
	var o := outline(z)
	var x := 0.0
	for i in o.size() - 1:
		if (o[i].y - y) * (o[i + 1].y - y) <= 0.0 and not is_equal_approx(o[i].y, o[i + 1].y):
			x = maxf(x, lerpf(o[i].x, o[i + 1].x, (y - o[i].y) / (o[i + 1].y - o[i].y)))
	return x


## z of the nose (front) or tail skin at (x, y): the first section, from the end inwards, that contains the point.
static func end_z(x: float, y: float, front: bool) -> float:
	const STEP := 0.008
	var p := Vector2(clampf(absf(x), 0.001, 10.0), y)
	var key := Vector3i(roundi(p.x * 1e4), roundi(p.y * 1e4), int(front))
	if _ends.has(key):
		return _ends[key]
	var end := Z_NOSE if front else Z_TAIL
	var dir := 1.0 if front else -1.0
	var z := end + dir * STEP * 60
	for i in 60:
		if Geometry2D.is_point_in_polygon(p, outline(end + dir * STEP * i)):
			var lo := STEP * maxi(i - 1, 0)
			var hi := STEP * i
			for b in 4:
				var mid := (lo + hi) * 0.5
				if Geometry2D.is_point_in_polygon(p, outline(end + dir * mid)):
					hi = mid
				else:
					lo = mid
			z = end + dir * hi
			break
	_ends[key] = z
	return z


# ---------------------------------------------------------------------- mesh --

## The whole body as a kit with these materials. Built once, then shared.
## new_lamps: the lamps of 2024 (RR-322): running lights in the headlamps instead of the bumper, and bars of light at the back.
static func kit(mats: Dictionary, new_lamps := false) -> CarMeshKit:
	if not _made.has(new_lamps):
		_made[new_lamps] = CarMeshKit.new()
		_build(_made[new_lamps], new_lamps)
	return _made[new_lamps].share(mats)


static func _build(k: CarMeshKit, new_lamps: bool) -> void:
	_skin(k)
	_tub(k)
	_arches(k)
	_nose(k, new_lamps)
	_tail(k, new_lamps)
	_shut_lines(k)


static func _skin(k: CarMeshKit) -> void:
	var zs: Array[float] = []
	for q: Array in [[0.0, 0.34, 15, 1.8], [0.34, 3.60, 72, 1.0], [3.60, 3.915, 14, 0.55]]:      # close together where the ends curve in
		for i in q[2]:
			zs.append(Z_NOSE + lerpf(q[0], q[1], pow(float(i) / q[2], q[3])))
	zs.append(Z_TAIL)
	var skin := []
	var floor_rows := []
	for z in zs:
		var s := section(z)
		var row := PackedVector3Array()
		for p in s:
			row.append(Vector3(p.x, p.y, z))
		for i in range(s.size() - 2, -1, -1):
			row.append(Vector3(-s[i].x, s[i].y, z))
		skin.append(row)
		floor_rows.append(PackedVector3Array([Vector3(s[0].x, s[0].y, z), Vector3(0, s[0].y, z), Vector3(-s[0].x, s[0].y, z)]))
	for end in 2:                               # close the ends with rings drawn in to a flat middle
		var last: PackedVector3Array = skin[0 if end == 0 else skin.size() - 1]
		var mid := (last[0].y + last[POINTS - 1].y) * 0.5
		for f: float in [0.72, 0.36, 0.0]:
			var row := PackedVector3Array()
			for p in last:
				row.append(Vector3(p.x * f, lerpf(mid, p.y, f), p.z + (-0.004 if end == 0 else 0.004) * (1.0 - f)))
			if end == 0:
				skin.push_front(row)
			else:
				skin.append(row)
		var chord := []                             # and the wedge between the rings and the floor
		for f: float in [1.0, 0.72, 0.36, 0.0]:
			var row := PackedVector3Array()
			for i in 9:
				row.append(Vector3(lerpf(last[0].x, last[(POINTS - 1) * 2].x, i / 8.0) * f, lerpf(mid, last[0].y, f), last[0].z + (-0.004 if end == 0 else 0.004) * (1.0 - f)))
			chord.append(row)
		k.grid(&"body", chord)
	k.grid(&"body", skin)
	k.grid(&"under", floor_rows)
	k.cut(&"body", 1, _rect(OPENING), AABB(Vector3(-1, 0.6, -0.5), Vector3(2, 1, 2)))
	for axle: float in AXLES:
		k.cut(&"body", 0, _arch_outline(axle), AABB(Vector3(-1, 0, axle - 0.6), Vector3(2, 1, 1.2)))
		var ra := R_WHEEL + ARCH_GAP
		for sgn: float in [-1.0, 1.0]:
			k.cut(&"under", 1, _rect(Rect2(0.612 if sgn > 0.0 else -1.0, axle - ra, 0.388, 2.0 * ra)), AABB(Vector3(-1, 0, axle - 0.6), Vector3(2, 0.5, 1.2)))


static func _rect(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])


## Wheel opening in the side view (z, y): a half circle that runs on straight down.
static func _arch_outline(axle: float, r := R_WHEEL + ARCH_GAP) -> PackedVector2Array:
	var o := PackedVector2Array([Vector2(axle - r, 0.0)])
	for i in 25:
		o.append(Vector2(axle, R_WHEEL) + Vector2.from_angle(PI - PI * i / 24.0) * r)
	o.append(Vector2(axle + r, 0.0))
	return o


## Lip of each arch turned inwards, and the dark wheel housing behind it.
static func _arches(k: CarMeshKit) -> void:
	for sgn: float in [-1.0, 1.0]:
		var side := Transform3D(Basis.from_scale(Vector3(sgn, 1, 1)), Vector3.ZERO)
		for axle: float in AXLES:
			var o := _arch_outline(axle)
			o[0].y = curve(KEY_BOTTOM, o[0].x) + 0.01
			o[o.size() - 1].y = curve(KEY_BOTTOM, o[o.size() - 1].x) + 0.01
			var inner := PackedVector3Array()
			var outer := PackedVector3Array()
			var deep := PackedVector3Array()
			for p in o:
				var x := skin_x(p.y, p.x)
				outer.append(Vector3(x, p.y, p.x))
				inner.append(Vector3(x - 0.026, p.y, p.x))
				deep.append(Vector3(0.612, p.y, p.x))
			k.grid(&"body", [outer, inner], side)
			k.grid(&"under", [inner, deep], side)
			deep.reverse()
			k.cap(&"under", deep, Vector3.RIGHT, side)


## Inside of the cockpit opening: edge roll, side walls, floor, both ends.
static func _tub(k: CarMeshKit) -> void:
	var z0 := OPENING.position.y
	var z1 := OPENING.end.y
	for sgn: float in [-1.0, 1.0]:
		var side := Transform3D(Basis.from_scale(Vector3(sgn, 1, 1)), Vector3.ZERO)
		var lip := []
		var wall := []
		for i in 13:
			var z := lerpf(z0, z1, i / 12.0)
			var y := skin_y(0.655, z)
			lip.append(PackedVector3Array([Vector3(0.655, y, z), Vector3(0.642, y - 0.004, z), Vector3(0.634, y - 0.022, z)]))
			var x := 0.628 if z < 0.79 else 0.605
			wall.append(PackedVector3Array([Vector3(0.634, y - 0.022, z), Vector3(x, y - 0.05, z), Vector3(x, FLOOR_Y, z), Vector3(0, FLOOR_Y, z)]))
		k.grid(&"black", lip, side)
		k.grid(&"interior", wall, side)
		for z: float in [z0, z1]:
			var y := skin_y(0.0, z)
			k.grid(&"interior", [PackedVector3Array([Vector3(0, y, z), Vector3(0.655, skin_y(0.655, z), z)]), PackedVector3Array([Vector3(0, FLOOR_Y, z), Vector3(0.655, FLOOR_Y, z)])], side)


# ------------------------------------------------------------------ nose, tail --

static func _poly(points: Array, sgn := 1.0) -> PackedVector2Array:
	var o := PackedVector2Array()
	for p: Array in points:
		o.append(Vector2(p[0] * sgn, p[1]))
	return o


## Cuts an opening into the nose or tail and lines it: walls straight back, a rear wall `deep` behind the skin.
## cover: the cut-out skin is kept as this material (a lens), or thrown away.
static func _pocket(k: CarMeshKit, o: PackedVector2Array, deep: float, front: bool, wall: StringName, cover := &"") -> void:
	k.cut(&"body", 2, o, FRONT if front else REAR, cover)
	var dir := 1.0 if front else -1.0
	var fine := PackedVector2Array()
	for i in o.size():                          # follow the curved skin between the corners
		var a := o[i]
		var b := o[(i + 1) % o.size()]
		var n := maxi(1, ceili(a.distance_to(b) / 0.05))
		for s in n:
			fine.append(a.lerp(b, float(s) / n))
	var edge := PackedVector3Array()
	var back := PackedVector3Array()
	for p in fine:
		var z := end_z(p.x, p.y, front)
		edge.append(Vector3(p.x, p.y, z))
		back.append(Vector3(p.x, p.y, z + deep * dir))
	k.grid(wall, [edge, back], Transform3D.IDENTITY, true)
	k.cap(wall, back, Vector3(0, 0, -dir))


## Line across the nose or tail, `off` metres in front of the skin (negative: behind it).
static func _across(points: Array, off: float, front: bool, n := 12) -> PackedVector3Array:
	var path := PackedVector3Array()
	for s in points.size() - 1:
		for i in n + (1 if s == points.size() - 2 else 0):
			var p := (points[s] as Vector2).lerp(points[s + 1], float(i) / n)
			path.append(Vector3(p.x, p.y, end_z(p.x, p.y, front) + (-off if front else off)))
	return path


static func _nose(k: CarMeshKit, new_lamps: bool) -> void:
	_pocket(k, _poly(GRILLE), 0.070, true, &"black")
	for i in 5:
		var y := 0.222 + i * 0.034
		var hw := minf(0.494, 0.448 + (y - 0.208) * 0.55)
		k.tube(&"satin", _across([Vector2(-hw, y), Vector2(hw, y)], -0.022, true, 18), 0.0055, 6)
	k.cut(&"body", 2, _rect(Rect2(-0.62, 0.05, 1.24, 0.118)), FRONT, &"satin")          # dark lip under the mouth
	for sgn: float in [-1.0, 1.0]:
		_pocket(k, _poly(HEADLAMP, sgn), 0.055, true, &"gloss", &"lens")
		for l: Array in [[0.660, 0.533, 0.026], [0.575, 0.516, 0.017]]:                     # two projectors
			var at := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(l[0] * sgn, l[1], end_z(l[0], l[1], true) + 0.036))
			var r: float = l[2]
			k.lathe(&"lip", PackedVector2Array([Vector2(r, -0.018), Vector2(r, 0.004), Vector2(r * 0.86, 0.006), Vector2(r * 0.80, -0.002)]), 20, at)
			k.lathe(&"lamp", PackedVector2Array([Vector2(r * 0.82, -0.002), Vector2(r * 0.55, 0.007), Vector2(0.0, 0.010)]), 20, at)
		if new_lamps:
			k.tube(&"drl", _across([Vector2(0.448 * sgn, 0.509), Vector2(0.52 * sgn, 0.4965), Vector2(0.615 * sgn, 0.4985), Vector2(0.700 * sgn, 0.516), Vector2(0.743 * sgn, 0.545)], -0.012, true, 4), 0.0060, 6)
		_pocket(k, _poly(INTAKE, sgn), 0.035, true, &"black")
		for i in 0 if new_lamps else 4:                                                    # a row of small lights in the bumper
			var p := Vector2(0.680, 0.290).lerp(Vector2(0.702, 0.368), i / 3.0)
			k.cylinder(&"drl", 0.0085, 0.008, 12, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(p.x * sgn, p.y, end_z(p.x, p.y, true) + 0.012)))


static func _tail(k: CarMeshKit, new_lamps: bool) -> void:
	k.cut(&"body", 2, _poly(VALANCE), REAR, &"satin")
	for sgn: float in [-1.0, 1.0]:
		# A round lamp with a pointed wing towards the middle, as one opening.
		var o := PackedVector2Array()
		for i in 21:
			var a := deg_to_rad(lerpf(-142.0, 142.0, i / 20.0))
			o.append(Vector2((TAIL_ROUND.x + TAIL_R * cos(a)) * sgn, TAIL_ROUND.y + TAIL_R * sin(a)))
		o.append(Vector2(0.470 * sgn, 0.694))
		o.append(Vector2(0.375 * sgn, 0.684))
		o.append(Vector2(0.470 * sgn, 0.648))
		_pocket(k, o, 0.045, false, &"gloss", &"lens_red")
		var rim: Array = Array(o)
		rim.append(o[0])
		k.tube(&"black", _across(rim, 0.0005, false, 2), 0.0045, 5)          # dark surround, so the lamp shows on red paint
		var ring := PackedVector3Array()
		for i in 25:
			var p := TAIL_ROUND + Vector2.from_angle(TAU * i / 24.0) * 0.042
			ring.append(Vector3(p.x * sgn, p.y, end_z(p.x, p.y, false) - 0.016))
		k.tube(&"tail", ring, 0.0105 if new_lamps else 0.0075, 8)
		var c := end_z(TAIL_ROUND.x, TAIL_ROUND.y, false)
		k.cylinder(&"tail", 0.017, 0.012, 16, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(TAIL_ROUND.x * sgn, TAIL_ROUND.y, c - 0.022)))
		for y: float in [0.681, 0.666] if new_lamps else [0.680]:
			k.tube(&"tail", _across([Vector2((0.415 if y > 0.67 else 0.455) * sgn, y), Vector2(0.540 * sgn, y - (0.004 if new_lamps else 0.009))], -0.016, false, 6), 0.0050 if new_lamps else 0.0065, 6)
		# Reflectors in the bumper.
		k.tube(&"tail_dim", _across([Vector2(0.555 * sgn, 0.300), Vector2(0.640 * sgn, 0.318)], 0.002, false, 4), 0.008, 6)


# ----------------------------------------------------------------- shut lines --

## Real gaps, 6 mm wide, with a dark channel behind them.
static func _shut_lines(k: CarMeshKit) -> void:
	var top := AABB(Vector3(-1, 0.5, -2.1), Vector3(2, 1, 4.2))
	var over := func(p: Vector2) -> Vector3: return Vector3(p.x, skin_y(p.x, p.y) - 0.0085, p.y)
	# Bonnet (the carbon one of car_body_parts.gd lies inside these lines) and boot lid.
	_gap(k, 1, _round([Vector2(-0.66, -0.36), Vector2(-0.60, -1.74), Vector2(0.60, -1.74), Vector2(0.66, -0.36)], 0.07), top, over)
	_gap(k, 1, _round([Vector2(-0.53, 1.80), Vector2(-0.565, 1.19), Vector2(0.565, 1.19), Vector2(0.53, 1.80)], 0.06), top, over)
	var on_tail := func(p: Vector2) -> Vector3: return Vector3(p.x, p.y, end_z(p.x, p.y, false) - 0.0085)
	_gap(k, 2, _round([Vector2(-0.53, skin_y(0.53, 1.80)), Vector2(-0.345, 0.585), Vector2(0.345, 0.585), Vector2(0.53, skin_y(0.53, 1.80))], 0.06), REAR, on_tail)
	for sgn: float in [-1.0, 1.0]:
		var flank := AABB(Vector3(0.45 if sgn > 0.0 else -1.0, 0, -2.1), Vector3(0.55, 1.2, 4.2))
		var beside := func(p: Vector2) -> Vector3: return Vector3((skin_x(p.y, p.x) - 0.0085) * sgn, p.y, p.x)
		var y0 := skin_y(0.80, -0.262)
		var y1 := skin_y(0.81, 0.775)
		_gap(k, 0, _round([Vector2(-0.262, y0), Vector2(-0.235, 0.262), Vector2(0.700, 0.262), Vector2(0.775, 0.52), Vector2(0.775, y1)], 0.09), flank, beside)
		_gap(k, 1, PackedVector2Array([Vector2(0.650 * sgn, -0.262), Vector2(0.80 * sgn, -0.262)]), top, over)
		_gap(k, 1, PackedVector2Array([Vector2(0.650 * sgn, 0.775), Vector2(0.81 * sgn, 0.775)]), top, over)
		# Bumper joints, from the arches to the lamps.
		_gap(k, 0, _round([Vector2(-1.468, 0.468), Vector2(-1.62, 0.535), Vector2(-1.80, 0.560)], 0.10), flank, beside)
		_gap(k, 0, _round([Vector2(1.468, 0.468), Vector2(1.62, 0.590), Vector2(1.765, 0.640)], 0.10), flank, beside)
		# Door handle: a shell in body colour over a dark hollow.
		var hx := skin_x(0.690, 0.63)
		k.rbox(&"black", Vector3(0.012, 0.036, 0.150), 0.005, Transform3D(Basis.IDENTITY, Vector3((hx - 0.004) * sgn, 0.690, 0.63)))
		k.rbox(&"body", Vector3(0.018, 0.020, 0.165), 0.008, Transform3D(Basis.IDENTITY, Vector3((hx + 0.010) * sgn, 0.694, 0.63)))


static func _gap(k: CarMeshKit, axis: int, line: PackedVector2Array, zone: AABB, place: Callable) -> void:
	for o in CarMeshKit.band(line, 0.006):
		k.cut(&"body", axis, o, zone)
	var path := PackedVector3Array()
	for i in line.size() - 1:
		var n := maxi(1, ceili(line[i].distance_to(line[i + 1]) / 0.06))
		for s in n + (1 if i == line.size() - 2 else 0):
			path.append(place.call(line[i].lerp(line[i + 1], float(s) / n)))
	k.tube(&"seam", path, 0.0075, 5)


## Corners of an open line cut round, `r` metres back from each corner.
static func _round(p: Array, r: float) -> PackedVector2Array:
	var o := PackedVector2Array([p[0]])
	for i in range(1, p.size() - 1):
		var c: Vector2 = p[i]
		var a := c.move_toward(p[i - 1], r)
		var b := c.move_toward(p[i + 1], r)
		for s in 6:
			var t := s / 5.0
			o.append(a.lerp(c, t).lerp(c.lerp(b, t), t))
	o.append(p[p.size() - 1])
	return o
