class_name SingleBody
extends RangeBody
## The hill climb single-seater: open wheels, a narrow carbon tub, side pods, wings at both ends and the airbox behind the
## driver's head. Stands where the other cars have a RangeBody, so it answers the same questions. Our own design (RR-307):
## wheelbase, tracks and overall size come from the car's database, where they are ESTIMATED; every other size is ASSUMED.

const SingleCockpit := preload("res://godot/assets/car/range/single_cockpit.gd")
## Tub: [z, lowest, highest, half width, squareness (2 = oval)]
const TUB := [[-2.060, 0.225, 0.275, 0.045, 2.0], [-2.000, 0.205, 0.305, 0.085, 2.2], [-1.850, 0.190, 0.350, 0.120, 2.5], [-1.550, 0.170, 0.425, 0.155, 2.8], [-1.250, 0.150, 0.490, 0.185, 3.0],
	[-0.900, 0.125, 0.550, 0.235, 3.2], [-0.550, 0.100, 0.600, 0.290, 3.4], [-0.150, 0.085, 0.635, 0.335, 3.6], [0.250, 0.085, 0.650, 0.345, 3.6], [0.550, 0.085, 0.630, 0.325, 3.4],
	[0.900, 0.100, 0.540, 0.265, 3.0], [1.300, 0.140, 0.450, 0.185, 2.8], [1.700, 0.190, 0.400, 0.120, 2.6], [1.950, 0.220, 0.360, 0.085, 2.4]]
## Engine cover and airbox: [z, highest, half width at its foot, half width near the top]
const COVER := [[0.470, 0.965, 0.115, 0.112], [0.560, 0.972, 0.155, 0.105], [0.720, 0.950, 0.180, 0.085], [0.950, 0.860, 0.165, 0.060], [1.250, 0.700, 0.125, 0.038], [1.550, 0.560, 0.085, 0.024], [1.800, 0.440, 0.055, 0.014]]
## Side pods: [z, inner, outer, lowest, highest, undercut]
const PODS := [[-0.060, 0.290, 0.640, 0.190, 0.445, 0.05], [0.000, 0.290, 0.665, 0.170, 0.465, 0.07], [0.150, 0.290, 0.685, 0.120, 0.475, 0.09], [0.450, 0.270, 0.670, 0.085, 0.455, 0.08], [0.750, 0.220, 0.560, 0.080, 0.395, 0.05], [1.000, 0.150, 0.400, 0.085, 0.320, 0.03], [1.160, 0.120, 0.270, 0.090, 0.265, 0.01]]
const HOLE_FRONT := -0.400
const HOLE_REAR := 0.430
const INNER := 0.170                       ## where the suspension meets the car
const NUMBER := "71"

var _arms: Array[MeshInstance3D] = []


func eye() -> Vector3: return Vector3(0, 0.800, 0.235)
func bonnet_eye() -> Vector3: return Vector3(0, 1.060, 0.420)        ## on top of the airbox
func half_width() -> float: return float(s.half_width)
func number_at() -> Vector3: return Vector3(0.676, 0.300, 0.30)
func mirrors() -> Vector2: return Vector2.ZERO
func is_race(_parts: Dictionary) -> bool: return true


func underside() -> Array[Vector3]:
	return [Vector3(0.80, 0.085, -1.98), Vector3(0.18, 0.140, -1.25), Vector3(0.60, 0.058, -0.45), Vector3(0.68, 0.058, 0.90), Vector3(0.40, 0.150, 1.95)]


func build(mats: Dictionary) -> void:
	_mats = mats
	if not _made.has(key):
		var k := CarMeshKit.new()
		k.materials = mats
		_tub(k)
		_cover(k)
		_side_pods(k)
		_floor(k)
		_front_wing(k)
		_rear_wing(k)
		_details(k)
		for m: Array in [[&"satin", &"black"], [&"seam", &"black"]]:
			RangeBody._move(k, m[0], m[1])
		_made[key] = k
	_show(self, _made[key], "Body")
	for i in 4:
		var id := "%s/arms%d" % [key, i]
		if not _made.has(id):
			var k := CarMeshKit.new()
			k.materials = mats
			_suspension(k, i)
			_made[id] = k
		_arms.append(_show(self, _made[id], "Arms%d" % i))
	cockpit = SingleCockpit.new()
	cockpit.build(self, _mats)


func dress(_parts: Dictionary) -> void:
	if _dressed != null:
		return
	_dressed = Node3D.new()
	add_child(_dressed)
	var d := key + "/stickers"
	if not _made.has(d):
		var k := CarMeshKit.new()
		k.materials = _mats
		k.coarser = false
		_stickers(k)
		_made[d] = k
	var mi := _show(_dressed, _made[d], "Stickers")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 60.0


## The arms end at the wheels: each corner's tubes lean with its wheel's travel.
func pose(corners: Array) -> void:
	for i in _arms.size():
		var at: Vector3 = (corners[i] as Node3D).position
		var x := half_track(i < 2)
		var up := (at.y - float((s.wheel if i < 2 else s.wheel_rear).tyre_r)) / (x - INNER)
		var sgn := -1.0 if i % 2 == 0 else 1.0
		_arms[i].transform = Transform3D(Basis(Vector3(1, up * sgn, 0), Vector3.UP, Vector3.BACK), Vector3(0, -up * INNER, 0))


# ------------------------------------------------------------------------ body --

static func _at(table: Array, col: int, z: float) -> float:
	var keys := []
	for r: Array in table:
		keys.append([r[0], r[col]])
	return CarShell.curve(keys, z)


static func _steps(a: float, b: float, n: int) -> PackedFloat32Array:
	var o := PackedFloat32Array()
	for i in n + 1:
		o.append(lerpf(a, b, float(i) / n))
	return o


## Ring of the tub at z, `in_` metres inside the skin.
func tub_ring(z: float, in_ := 0.0, n := 32) -> PackedVector3Array:
	var lo := _at(TUB, 1, z) + in_
	var hi := _at(TUB, 2, z) - in_
	var w := _at(TUB, 3, z) - in_
	var p := 2.0 / _at(TUB, 4, z)
	var o := PackedVector3Array()
	for i in n:
		var a := TAU * i / n
		o.append(Vector3(w * signf(cos(a)) * pow(absf(cos(a)), p), (lo + hi) * 0.5 + (hi - lo) * 0.5 * signf(sin(a)) * pow(absf(sin(a)), p), z))
	return o


## Height of the tub's skin above the middle line.
func skin_y(x: float, z: float) -> float:
	var lo := _at(TUB, 1, z)
	var hi := _at(TUB, 2, z)
	var n := _at(TUB, 4, z)
	return (lo + hi) * 0.5 + (hi - lo) * 0.5 * pow(maxf(0.0, 1.0 - pow(minf(absf(x) / _at(TUB, 3, z), 1.0), n)), 1.0 / n)


## Edge of the cockpit opening, clockwise from the front, seen from above: x, z.
func hole(grow := 0.0) -> PackedVector2Array:
	var o := PackedVector2Array()
	var mid := (HOLE_FRONT + HOLE_REAR) * 0.5
	var half := (HOLE_REAR - HOLE_FRONT) * 0.5 + grow
	for i in 36:
		var a := TAU * i / 36.0
		var c := cos(a)
		var z := mid - half * signf(c) * pow(absf(c), 0.75)
		var w := lerpf(0.205, 0.262, smoothstep(HOLE_FRONT, 0.10, z)) * (1.0 - 0.28 * smoothstep(0.20, HOLE_REAR, z)) + grow
		o.append(Vector2(w * signf(sin(a)) * pow(absf(sin(a)), 0.75), z))
	return o


func _tub(k: CarMeshKit) -> void:
	var rows := []
	for tip: Array in [[-2.092, 0.35], [-2.082, 0.75]]:       # rounded nose
		var r := PackedVector3Array()
		for p in tub_ring(-2.060):
			r.append(Vector3(p.x * float(tip[1]), 0.250 + (p.y - 0.250) * float(tip[1]), tip[0]))
		rows.append(r)
	for z in _steps(-2.060, 1.950, 46):
		rows.append(tub_ring(z))
	k.grid(&"body", rows, Transform3D.IDENTITY, true)
	k.cap(&"body", rows[0], Vector3.FORWARD)
	k.cap(&"black", rows[-1], Vector3.BACK)
	k.cut(&"body", 1, hole(), AABB(Vector3(-0.5, 0.42, -0.6), Vector3(1.0, 0.4, 1.3)))
	# Padded rim round the opening, and the dark inside of the tub.
	var rim := PackedVector3Array()
	var o := hole()
	for i in o.size() + 1:
		var q := o[i % o.size()]
		rim.append(Vector3(q.x, skin_y(q.x, q.y) + 0.004, q.y))
	k.tube(&"black", rim, 0.013, 6)
	var wall := []
	for down: float in [0.0, 0.5, 1.0]:
		var row := PackedVector3Array()
		for p in rim:
			if p.z < HOLE_FRONT + 0.10:          # open towards the feet
				p.y = lerpf(p.y, skin_y(p.x, p.z) - 0.05, down)
			else:
				p.y = lerpf(p.y, 0.125, down)
			row.append(p)
		wall.append(row)
	k.grid(&"interior", wall)
	var feet := []
	for z in _steps(-1.15, HOLE_FRONT + 0.12, 5):
		feet.append(tub_ring(z, 0.016, 20))
	k.grid(&"interior", feet, Transform3D.IDENTITY, true)
	k.cap(&"interior", feet[0], Vector3.BACK)
	k.grid(&"interior", [PackedVector3Array([Vector3(-0.30, 0.122, -0.45), Vector3(0.30, 0.122, -0.45)]), PackedVector3Array([Vector3(-0.30, 0.122, 0.50), Vector3(0.30, 0.122, 0.50)])])
	# Low clear screen round the front of the opening.
	var glass := []
	var edge := PackedVector3Array()
	for i in range(-9, 10):
		var q := o[(i + 36) % 36]
		var foot := Vector3(q.x, skin_y(q.x, q.y) + 0.010, q.y)
		var h := 0.085 * pow(cos(float(i) / 9.0 * PI * 0.5), 0.6) + 0.004
		var head := foot + Vector3(-q.x * 0.10, h, 0.55 * h)
		glass.append(PackedVector3Array([foot, head]))
		edge.append(head)
	k.grid(&"glass", glass)
	k.tube(&"black", edge, 0.004, 5)


func _cover(k: CarMeshKit) -> void:
	var rows := []
	for z in _steps(0.470, 1.800, 18):
		rows.append(_cover_ring(z))
	k.grid(&"body", rows)
	# The mouth above the helmet, and the head rest under it.
	var front: PackedVector3Array = rows[0]
	var lip := PackedVector3Array()
	for p in front:
		lip.append(p + Vector3(0, 0, -0.012))
	k.tube(&"body", lip, 0.013, 6)
	k.cap(&"black", front, Vector3.FORWARD)
	k.rbox(&"body", Vector3(0.215, 0.050, 0.050), 0.018, Transform3D(Basis.IDENTITY, Vector3(0, 0.800, 0.455)))
	k.rbox(&"cloth", Vector3(0.250, 0.170, 0.070), 0.030, Transform3D(Basis(Vector3.RIGHT, 0.18), Vector3(0, 0.690, 0.420)))


func _cover_ring(z: float) -> PackedVector3Array:
	var top_ := _at(COVER, 1, z)
	var foot := _at(COVER, 2, z)
	var head := _at(COVER, 3, z)
	var base := skin_y(foot, z) - 0.03
	var o := PackedVector3Array()
	for i in 25:
		var v := 1.0 - absf(i - 12) / 12.0
		v = 1.0 - pow(1.0 - v, 1.6)
		var w := lerpf(foot + 0.05, head, smoothstep(0.0, 0.55, v)) * sqrt(maxf(0.0, 1.0 - pow(v, 7.0)))
		o.append(Vector3(w * signf(i - 12), lerpf(base, top_, v), z))
	return o


func _pod_ring(z: float) -> PackedVector3Array:
	var a := _at(PODS, 1, z)
	var b := _at(PODS, 2, z)
	var lo := _at(PODS, 3, z)
	var hi := _at(PODS, 4, z)
	var cut := _at(PODS, 5, z)
	var o := PackedVector3Array()
	for p in CarMeshKit.rounded_rect((b - a) * 0.5, (hi - lo) * 0.5, minf((hi - lo) * 0.34, (b - a) * 0.40), 4):
		var low := clampf(0.5 - p.y / (hi - lo), 0.0, 1.0)
		o.append(Vector3((a + b) * 0.5 + p.x - (cut * low * low if p.x > 0.0 else 0.0), (lo + hi) * 0.5 + p.y - 0.03 * (p.x / (b - a) + 0.5), z))
	return o


func _side_pods(k: CarMeshKit) -> void:
	for sgn: float in [-1.0, 1.0]:
		var m := RangeBody.mirrored(sgn)
		var rows := []
		for z in _steps(-0.060, 1.160, 16):
			rows.append(_pod_ring(z))
		k.grid(&"body", rows, m, true)
		k.cap(&"black", rows[-1], Vector3.BACK, m)
		# Mouth: a rolled lip, a dark duct, and the radiator a hand's width inside.
		var mid := Vector3.ZERO
		for p: Vector3 in rows[0]:
			mid += p / rows[0].size()
		var ins := []
		for d: Array in [[0.0, 1.0], [-0.014, 0.97], [-0.010, 0.91], [0.030, 0.88], [0.140, 0.86]]:
			var r := PackedVector3Array()
			for p: Vector3 in rows[0]:
				r.append(mid + (p - mid) * float(d[1]) + Vector3(0, 0, d[0]))
			ins.append(r)
		k.grid(&"body", ins.slice(0, 3), m, true)
		k.grid(&"black", ins.slice(2), m, true)
		k.cap(&"fascia", ins[4], Vector3.FORWARD, m)
		for i in 5:
			k.box(&"alu", Vector3(0.27, 0.004, 0.004), m * Transform3D(Basis.IDENTITY, mid + Vector3(-0.01, (i - 2) * 0.036, 0.132)))


func _floor(k: CarMeshKit) -> void:
	# Flat floor, cut in ahead of the rear wheels, then the diffuser between them.
	var up := []
	var down := []
	for q: Array in [[-0.48, 0.30], [-0.40, 0.56], [-0.25, 0.68], [0.10, 0.715], [0.80, 0.715], [0.90, 0.68], [0.97, 0.52], [1.02, 0.50]]:
		up.append(PackedVector3Array([Vector3(-q[1], 0.078, q[0]), Vector3(0, 0.078, q[0]), Vector3(q[1], 0.078, q[0])]))
		down.append(PackedVector3Array([Vector3(-q[1], 0.058, q[0]), Vector3(0, 0.058, q[0]), Vector3(q[1], 0.058, q[0])]))
	k.grid(&"carbon", up)
	k.grid(&"black", down)
	for sgn: float in [-1.0, 1.0]:
		var edge := PackedVector3Array()
		for r: PackedVector3Array in up:
			edge.append(Vector3(r[2].x * sgn, 0.068, r[2].z))
		k.tube(&"carbon", edge, 0.010, 6)
	var roof := []
	for t in _steps(0.0, 1.0, 8):
		var y := 0.058 + 0.215 * pow(t, 1.5)
		var w := lerpf(0.50, 0.47, t)
		roof.append(PackedVector3Array([Vector3(-w, y, lerpf(1.02, 2.00, t)), Vector3(w, y, lerpf(1.02, 2.00, t))]))
	k.grid(&"carbon", roof)
	for x: float in [-0.47, -0.28, -0.10, 0.10, 0.28, 0.47]:
		var fin := []
		for t in _steps(0.0, 1.0, 6):
			var z := lerpf(1.10, 2.00, t)
			fin.append(PackedVector3Array([Vector3(x, 0.060 + 0.215 * pow((z - 1.02) / 0.98, 1.5), z), Vector3(x, 0.060 + 0.030 * t, z)]))
		k.grid(&"carbon", fin)


## Wing element between two x positions. at: its middle; tilt: nose down [rad]; tip: how much higher it ends.
static func _foil(k: CarMeshKit, mat: StringName, x0: float, x1: float, at: Vector2, chord: float, tilt: float, tip := 0.0, grow := 1.0) -> void:
	var rows := []
	for i in 9:
		var t := i / 8.0 if x1 > x0 else 1.0 - i / 8.0      # always left to right, so that the outside stays outside
		var c := chord * lerpf(1.0, grow, t)
		var row := PackedVector3Array()
		for n in 16:
			var a := TAU * n / 16.0
			var u := cos(a) * 0.5
			var v := sin(a) * 0.055 * sqrt(maxf(0.0, 1.0 - 3.6 * u * u)) * (1.15 if a > PI else 0.75) - 0.055 * (1.0 - 4.0 * u * u)
			var p := Vector2(u * c, v * c).rotated(-tilt)
			row.append(Vector3(lerpf(x0, x1, t), at.x + p.y + tip * t * t, at.y + p.x))
		rows.append(row)
	k.grid(mat, rows, Transform3D.IDENTITY, true)


func _plate(k: CarMeshKit, mat: StringName, x: float, o: PackedVector2Array, thick := 0.010) -> void:      # o: z, y
	var tri := Geometry2D.triangulate_polygon(o)
	for side: float in [-1.0, 1.0]:
		var v := PackedVector3Array()
		var n := PackedVector3Array()
		for p in o:
			v.append(Vector3(x + thick * 0.5 * side, p.y, p.x))
			n.append(Vector3(side, 0, 0))
		var idx := tri.duplicate()
		var turned := (o[tri[1]] - o[tri[0]]).cross(o[tri[2]] - o[tri[0]]) * side < 0.0
		for i in range(0, idx.size(), 3):
			if turned:
				idx[i] = tri[i + 1]
				idx[i + 1] = tri[i]
		k.add_tris(mat, v, n, idx)
	var rim := [PackedVector3Array(), PackedVector3Array()]
	for i in o.size() + 1:
		var p := o[i % o.size()]
		rim[0].append(Vector3(x - thick * 0.5, p.y, p.x))
		rim[1].append(Vector3(x + thick * 0.5, p.y, p.x))
	k.grid(mat, rim)


func _front_wing(k: CarMeshKit) -> void:
	for sgn: float in [-1.0, 1.0]:
		_foil(k, &"carbon", 0.0, 0.860 * sgn, Vector2(0.125, -1.930), 0.30, 0.06, -0.010)
		_foil(k, &"body", 0.150 * sgn, 0.860 * sgn, Vector2(0.172, -1.735), 0.155, 0.34, 0.0, 0.85)
		_foil(k, &"body", 0.170 * sgn, 0.860 * sgn, Vector2(0.232, -1.635), 0.120, 0.62, 0.0, 0.75)
		_plate(k, &"body", 0.868 * sgn, PackedVector2Array([Vector2(-2.085, 0.085), Vector2(-2.095, 0.150), Vector2(-1.900, 0.245), Vector2(-1.560, 0.300), Vector2(-1.545, 0.085)]))
		k.box(&"carbon", Vector3(0.050, 0.008, 0.46), Transform3D(Basis.IDENTITY, Vector3(0.890 * sgn, 0.085, -1.80)))
		_plate(k, &"carbon", 0.085 * sgn, PackedVector2Array([Vector2(-2.010, 0.115), Vector2(-1.965, 0.260), Vector2(-1.760, 0.260), Vector2(-1.820, 0.115)]), 0.014)


func _rear_wing(k: CarMeshKit) -> void:
	const HALF := 0.700
	_foil(k, &"carbon", -HALF, HALF, Vector2(0.845, 1.960), 0.340, 0.14)
	_foil(k, &"body", -HALF, HALF, Vector2(0.905, 2.130), 0.180, 0.52)
	_foil(k, &"body", -HALF, HALF, Vector2(0.965, 2.205), 0.110, 0.85)
	_foil(k, &"carbon", -HALF, HALF, Vector2(0.420, 2.030), 0.210, 0.22)
	for sgn: float in [-1.0, 1.0]:
		_plate(k, &"body", (HALF + 0.006) * sgn, PackedVector2Array([Vector2(1.760, 0.790), Vector2(1.770, 0.960), Vector2(1.810, 0.990), Vector2(2.250, 0.995), Vector2(2.265, 0.970), Vector2(2.215, 0.560), Vector2(2.150, 0.340), Vector2(1.930, 0.340), Vector2(1.900, 0.620)]), 0.012)
		_plate(k, &"carbon", 0.075 * sgn, PackedVector2Array([Vector2(1.690, 0.330), Vector2(1.860, 0.800), Vector2(2.060, 0.815), Vector2(1.930, 0.560), Vector2(1.900, 0.310)]), 0.012)


func _details(k: CarMeshKit) -> void:
	# Gearbox end with the rain light, exhausts out of the cover's flanks, mirrors, and an aerial.
	k.rbox(&"alu", Vector3(0.150, 0.150, 0.16), 0.02, Transform3D(Basis.IDENTITY, Vector3(0, 0.290, 1.99)))
	k.rbox(&"black", Vector3(0.090, 0.075, 0.13), 0.012, Transform3D(Basis.IDENTITY, Vector3(0, 0.300, 2.105)))
	k.rbox(&"tail", Vector3(0.072, 0.052, 0.010), 0.004, Transform3D(Basis.IDENTITY, Vector3(0, 0.302, 2.172)))
	for sgn: float in [-1.0, 1.0]:
		var pipe := PackedVector3Array([Vector3(0.13 * sgn, 0.43, 1.20), Vector3(0.21 * sgn, 0.475, 1.32), Vector3(0.25 * sgn, 0.50, 1.48), Vector3(0.26 * sgn, 0.515, 1.66)])
		k.tube(&"alu", pipe, 0.038, 12)
		k.cylinder(&"black", 0.034, 0.004, 14, Transform3D(Basis(Vector3.UP, -PI * 0.5), pipe[3]))
		var at := Vector3(0.455 * sgn, 0.705, -0.215)
		k.tube(&"black", PackedVector3Array([Vector3(0.265 * sgn, skin_y(0.265, -0.18) - 0.01, -0.18), at + Vector3(-0.03 * sgn, -0.02, 0.01)]), 0.006, 6)
		k.rbox(&"body", Vector3(0.135, 0.058, 0.055), 0.022, Transform3D(Basis.IDENTITY, at))
		k.rbox(&"mirror", Vector3(0.115, 0.042, 0.004), 0.002, Transform3D(Basis(Vector3.UP, -0.14 * sgn), at + Vector3(0, 0, 0.030)))
	k.tube(&"black", PackedVector3Array([Vector3(0, 0.515, -1.02), Vector3(0, 0.660, -0.99)]), 0.0025, 5)


## Wishbones, rod to the spring, and the rear's driveshaft of wheel i, in the car's frame with the wheels at rest.
func _suspension(k: CarMeshKit, i: int) -> void:
	var front := i < 2
	var m := RangeBody.mirrored(-1.0 if i % 2 == 0 else 1.0)
	var z := half_base() * (-1.0 if front else 1.0)
	var out := half_track(front) - float((s.wheel if front else s.wheel_rear).tyre_w) * 0.5 + 0.02
	var hub: float = float((s.wheel if front else s.wheel_rear).tyre_r)
	var low := hub - 0.105
	var high := hub + 0.105
	var arm := func(a: Vector3, b: Vector3, r: float) -> void:
		k.tube(&"black", PackedVector3Array([a, b]), r, 7, m)
	var splay := Vector2(-0.16, 0.24) if front else Vector2(-0.34, 0.12)
	for dz: float in [splay.x, splay.y]:
		arm.call(Vector3(INNER - 0.02, low + 0.025, z + dz), Vector3(out, low, z), 0.011)
		arm.call(Vector3(INNER - 0.02, high - 0.010, z + dz * 0.9), Vector3(out, high, z), 0.010)
	arm.call(Vector3(INNER - 0.03, high + 0.040 if front else high + 0.060, z + 0.03), Vector3(out - 0.03, low + 0.02, z), 0.010)
	arm.call(Vector3(INNER - 0.02, hub + 0.02, z - 0.10 if front else z + 0.20), Vector3(out, hub + 0.01, z - 0.10 if front else z + 0.13), 0.008)
	if not front:
		k.tube(&"alu", PackedVector3Array([Vector3(0.08, hub, z), Vector3(out + 0.03, hub, z)]), 0.018, 9, m)
	k.rbox(&"alu", Vector3(0.05, 0.25, 0.08), 0.012, m * Transform3D(Basis.IDENTITY, Vector3(out + 0.015, hub, z)))


func _stickers(k: CarMeshKit) -> void:
	for sgn: float in [-1.0, 1.0]:
		var pod := func(p: Vector2) -> Vector3:
			var z := 0.40 - p.x * sgn
			var y := 0.300 + p.y
			var x := 0.0
			var ring_ := _pod_ring(z)
			for i in ring_.size():
				var a := ring_[i]
				var b := ring_[(i + 1) % ring_.size()]
				if (a.y - y) * (b.y - y) <= 0.0 and not is_equal_approx(a.y, b.y):
					x = maxf(x, lerpf(a.x, b.x, (y - a.y) / (b.y - a.y)))
			return Vector3((x + 0.004) * sgn, y, z)
		CarDecals._text(k, CarDecals.WHITE, pod, "TARNBECK", 0.085, Vector2(0.0, 0.02), 0.0)
		var plate := func(p: Vector2) -> Vector3:
			return Vector3(0.717 * sgn, 0.800 + p.y, 2.02 - p.x * sgn)
		CarDecals._text(k, CarDecals.WHITE, plate, NUMBER, 0.200, Vector2.ZERO, 0.0)
	var nose_ := func(p: Vector2) -> Vector3:
		var z := -1.18 + p.y
		return Vector3(-p.x, skin_y(p.x, z) + 0.004, z)
	CarDecals._text(k, CarDecals.WHITE, nose_, NUMBER, 0.170, Vector2.ZERO, 0.0)
