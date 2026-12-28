class_name CarModParts
extends RefCounted
## Bolt-on parts that each have their own slot: canards, side skirts, rear diffuser, ducktail, tow hook, exhaust
## tip, bucket seat, harness and the rally parts. Product names are real; shapes and positions are ours, judged by eye. Display only.

var car: Mx5Car
var k: CarMeshKit


func _init(owner: Mx5Car, kit: CarMeshKit) -> void:
	car = owner
	k = kit


## parts: GarageBridge.Look().parts (slot id -> option id).
func build(parts: Dictionary) -> void:
	if parts.has("canards"):
		for sgn: float in [-1.0, 1.0]:
			_canard(sgn)
	if parts.has("side_skirts"):
		for sgn: float in [-1.0, 1.0]:
			_skirt(sgn)
	if parts.has("rear_diffuser"):
		_diffuser()
	if parts.get("rear_wing", "") == "aerodynamics.carbonmiata_ducktail":
		_ducktail()
	if parts.has("tow_hook"):
		_tow_hook()
	if parts.has("sump_guard"):
		_sump_guard()
	if parts.has("light_pod"):
		_light_pod()
	if parts.has("mud_flaps"):
		_mud_flaps()
	if parts.has("driver_seat"):
		_bucket_seat()
	if parts.has("harness"):
		_harness(parts.has("driver_seat"))


## A solid lofted through closed cross-sections: smooth along the length, hard at the section's corners, capped.
func _solid(key: StringName, rings: Array, cap_ends := true) -> void:
	var n: int = (rings[0] as PackedVector3Array).size()
	for j in n:
		var rows := []
		for r: PackedVector3Array in rings:
			rows.append(PackedVector3Array([r[j], r[(j + 1) % n]]))
		k.grid(key, rows)
	if cap_ends:
		var last := rings.size() - 1
		var a: Vector3 = _mean(rings[0]) - _mean(rings[1])
		var b: Vector3 = _mean(rings[last]) - _mean(rings[last - 1])
		k.cap(key, rings[0], a.normalized())
		k.cap(key, rings[last], b.normalized())


static func _mean(r: PackedVector3Array) -> Vector3:
	var c := Vector3.ZERO
	for p in r:
		c += p
	return c / r.size()


## Outermost x of the body skin at height y, station z.
func _skin_x(y: float, z: float) -> float:
	var o: PackedVector2Array = car._outline(z)
	var x := 0.0
	for i in o.size() - 1:
		var a := o[i]
		var b := o[i + 1]
		if (a.y - y) * (b.y - y) <= 0.0 and not is_equal_approx(a.y, b.y):
			x = maxf(x, lerpf(a.x, b.x, (y - a.y) / (b.y - a.y)))
	return x


# -------------------------------------------------------------------------- aero --

## Dive plane wrapped round the front corner, rising towards the arch.
func _canard(sgn: float) -> void:
	var rings := []
	for i in 17:
		var t := i / 16.0
		var z := lerpf(-1.945, -1.60, t)
		var y := lerpf(0.305, 0.425, t * t * 0.5 + t * 0.5)
		var reach := 0.004 + 0.085 * pow(sin(PI * (0.04 + 0.92 * t)), 0.7)
		var x0 := _skin_x(y, z) - 0.008
		var x1 := _skin_x(y, z) + reach
		# The outer edge sweeps a little forward of the root and lifts, as a moulded vane does.
		var tip := Vector3(x1 * sgn, y + 0.012, z - reach * 0.35)
		rings.append(PackedVector3Array([Vector3(x0 * sgn, y, z), tip, tip + Vector3(0, -0.007, 0), Vector3(x0 * sgn, y - 0.010, z)]))
	_solid(&"carbon", rings)


## Blade under the sill, between the arches, with a ledge that stands proud of the door.
func _skirt(sgn: float) -> void:
	var rings := []
	for i in 29:
		var t := i / 28.0
		var z := lerpf(-0.80, 0.80, t)
		var w: float = car._curve(Mx5Car.KEY_W, z)
		var out := 0.038 * smoothstep(0.0, 0.14, t) * smoothstep(0.0, 0.14, 1.0 - t) + 0.004
		var ring := PackedVector3Array()
		for p: Vector2 in [Vector2(_skin_x(0.215, z) - 0.002, 0.215), Vector2(_skin_x(0.175, z) + 0.008, 0.172), Vector2(w + out, 0.120),
				Vector2(w + out, 0.102), Vector2(0.77 * w, 0.098), Vector2(0.77 * w, 0.114), Vector2(0.93 * w, 0.130)]:
			ring.append(Vector3(p.x * sgn, p.y, z))
		rings.append(ring)
	_solid(&"gloss", rings)


## Undertray behind the rear wheels, kicking up past the bumper, with four strakes and side plates up to the body.
func _diffuser() -> void:
	const HALF := 0.56
	var floor_at := func(t: float) -> Vector2:          # t 0 front .. 1 rear edge: (z, y)
		return Vector2(lerpf(1.50, 1.955, t), 0.104 + 0.046 * t * t)
	var rings := []
	for i in 13:
		var p: Vector2 = floor_at.call(i / 12.0)
		rings.append(PackedVector3Array([Vector3(-HALF, p.y, p.x), Vector3(HALF, p.y, p.x), Vector3(HALF, p.y - 0.008, p.x), Vector3(-HALF, p.y - 0.008, p.x)]))
	_solid(&"satin", rings)
	for x: float in [-0.34, -0.12, 0.12, 0.34]:
		var fin := []
		for i in 9:
			var t := 0.25 + 0.75 * i / 8.0
			var p: Vector2 = floor_at.call(t)
			var drop := 0.052 * smoothstep(0.25, 0.75, t) + 0.004
			fin.append(PackedVector3Array([Vector3(x - 0.003, p.y - 0.004, p.x), Vector3(x + 0.003, p.y - 0.004, p.x),
				Vector3(x + 0.003, p.y - drop, p.x), Vector3(x - 0.003, p.y - drop, p.x)]))
		_solid(&"satin", fin)
	# Back wall up under the bumper, behind the pipes' mouths: no daylight between tray and body.
	var wall := [PackedVector3Array(), PackedVector3Array()]
	for i in 17:
		var x := lerpf(-HALF, HALF, i / 16.0)
		wall[0].append(Vector3(x, floor_at.call(0.68).y - 0.004, floor_at.call(0.68).x))
		wall[1].append(Vector3(x, 0.245, minf(floor_at.call(0.68).x, car._end_z(x, 0.245, false) - 0.004)))
	k.grid(&"under", wall)
	for sgn: float in [-1.0, 1.0]:
		var x := sgn * HALF
		var side := []
		for i in 13:
			var t := i / 12.0
			var p: Vector2 = floor_at.call(t)
			var z := minf(p.x, car._end_z(HALF, 0.255, false) + 0.006)
			var top: float = maxf(car._curve(Mx5Car.KEY_BOTTOM, z) + 0.035, lerpf(0.16, 0.250, smoothstep(0.55, 0.95, t)))
			if p.x > z:
				top = lerpf(top, p.y + 0.02, clampf((p.x - z) / maxf(1.955 - z, 0.001), 0.0, 1.0))
			side.append(PackedVector3Array([Vector3(x - 0.004, top, p.x), Vector3(x + 0.004, top, p.x), Vector3(x + 0.004, p.y - 0.022, p.x), Vector3(x - 0.004, p.y - 0.022, p.x)]))
		_solid(&"satin", side)
		for bx: float in [0.12, 0.34]:            # hangers from the bumper's underside
			var z := car._end_z(bx, 0.235, false) - 0.02
			k.rbox(&"satin", Vector3(0.030, 0.095, 0.010), 0.003, Transform3D(Basis.IDENTITY, Vector3(bx * sgn, 0.185, z)))


## Tall kick on the boot lid, in body colour, with a rolled edge.
func _ducktail() -> void:
	var rings := []
	for i in 29:
		var u := lerpf(-1.0, 1.0, i / 28.0)
		var x := u * 0.625
		var h := 0.088 * (1.0 - 0.62 * pow(absf(u), 4.0))
		var z1 := 1.850 - 0.06 * u * u
		var z0 := z1 - 0.19
		var top: float = car.skin_y(x, z1) + h
		var ring := PackedVector3Array()
		ring.append(Vector3(x, car.skin_y(x, z0) - 0.003, z0))
		for f: Array in [[0.30, 0.09], [0.58, 0.30], [0.82, 0.64]]:
			var z := lerpf(z0, z1, f[0])
			ring.append(Vector3(x, lerpf(car.skin_y(x, z), top, f[1]), z))
		ring.append(Vector3(x, top, z1))
		ring.append(Vector3(x, top - 0.006, z1 + 0.008))
		ring.append(Vector3(x, top - 0.016, z1 + 0.003))
		ring.append(Vector3(x, car.skin_y(x, z1 - 0.012) - 0.004, z1 - 0.022))
		rings.append(ring)
	for j in 7:                                   # one smooth skin, then the underside as its own face
		var rows := []
		for r: PackedVector3Array in rings:
			rows.append(PackedVector3Array([r[j], r[j + 1]]))
		k.grid(&"body", rows)
	var upper := []
	for r: PackedVector3Array in rings:
		upper.append(r.slice(0, 8))
	k.cap(&"body", upper[0], Vector3.LEFT)
	k.cap(&"body", upper[upper.size() - 1], Vector3.RIGHT)


# ------------------------------------------------------------------------- small --

## Threaded stem and ring in the right of the front bumper.
func _tow_hook() -> void:
	var z := car._end_z(0.52, 0.30, true)
	var along_z := Basis(Vector3.UP, PI * 0.5)
	k.cylinder(&"alu", 0.024, 0.008, 16, Transform3D(along_z, Vector3(0.52, 0.30, z - 0.002)))
	k.cylinder(&"alu", 0.012, 0.056, 12, Transform3D(along_z, Vector3(0.52, 0.30, z - 0.024)))
	k.arc(&"alu", 0.033, 0.0095, 0.0, TAU, 24, 8, Transform3D(along_z, Vector3(0.52, 0.30, z - 0.082)))


# ------------------------------------------------------------------------- rally --

## Plate that follows the chin back under the engine, with ribs and two rows of bolts.
func _sump_guard() -> void:
	var rows := []
	var under := []
	for q: Array in [[0.0, 0.215, 0.36], [0.045, 0.150, 0.40], [0.16, 0.112, 0.43], [0.75, 0.104, 0.43], [0.95, 0.120, 0.42]]:
		var row := PackedVector3Array()
		for i in 7:
			var x := lerpf(-1.0, 1.0, i / 6.0) * float(q[2])
			row.append(Vector3(x, q[1], car._end_z(absf(x), 0.21, true) - 0.012 + float(q[0])))
		rows.append(row)
		var low := row.duplicate()
		for i in low.size():
			low[i] += Vector3(0, -0.006, -0.004)
		under.append(low)
	k.grid(&"alu", under)
	k.grid(&"alu", rows)
	for x: float in [-0.27, 0.0, 0.27]:
		var rib := PackedVector3Array()
		for q: Array in [[0.03, 0.160], [0.16, 0.104], [0.75, 0.096]]:
			rib.append(Vector3(x, q[1], car._end_z(absf(x), 0.21, true) - 0.014 + float(q[0])))
		k.tube(&"alu", rib, 0.007, 6)
	for x: float in [-0.36, -0.13, 0.13, 0.36]:
		k.cylinder(&"black", 0.010, 0.008, 8, Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(x, 0.099, car._end_z(absf(x), 0.21, true) + 0.22)))


## Four round lamps on a bar that stands on the nose of the bonnet.
func _light_pod() -> void:
	const Z := -1.70
	const Y := 0.80
	var bar := PackedVector3Array()
	for i in 9:
		var u := lerpf(-1.0, 1.0, i / 8.0)
		bar.append(Vector3(u * 0.46, Y - 0.075 - 0.02 * u * u, Z + 0.05 + 0.05 * u * u))
	k.tube(&"black", bar, 0.013, 8)
	for x: float in [-0.36, -0.12, 0.12, 0.36]:
		var z := Z + 0.05 * pow(x / 0.46, 2.0)
		k.tube(&"black", PackedVector3Array([Vector3(x, car.skin_y(x, z + 0.05) - 0.01, z + 0.05), Vector3(x, Y - 0.07, z + 0.05)]), 0.010, 6)
		var fwd := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(x, Y, z))      # lathe axis X -> -Z (forward)
		k.lathe(&"black", PackedVector2Array([Vector2(0.0, -0.080), Vector2(0.045, -0.074), Vector2(0.080, -0.040), Vector2(0.092, 0.006), Vector2(0.092, 0.022), Vector2(0.084, 0.022), Vector2(0.080, 0.010)]), 24, fwd)
		k.lathe(&"head", PackedVector2Array([Vector2(0.081, 0.010), Vector2(0.050, 0.018), Vector2(0.0, 0.021)]), 24, fwd)


## Flaps hung from the rear edge of each wheel arch.
func _mud_flaps() -> void:
	for sgn: float in [-1.0, 1.0]:
		for z: float in [Mx5Car.FRONT_AXLE_Z + 0.400, Mx5Car.REAR_AXLE_Z + 0.400]:
			k.rbox(&"accent", Vector3(0.225, 0.235, 0.008), 0.003, Transform3D(Basis(Vector3.RIGHT, -0.10), Vector3(0.735 * sgn, 0.185, z)))
			k.box(&"black", Vector3(0.225, 0.022, 0.014), Transform3D(Basis(Vector3.RIGHT, -0.10), Vector3(0.735 * sgn, 0.292, z - 0.010)))


# -------------------------------------------------------------------------- seat --

## Side profile of the bucket shell's inner face: z, y, half width, how far the sides stand out.
const SEAT := [[0.385, 0.305, 0.205, 0.030], [0.47, 0.318, 0.228, 0.075], [0.62, 0.292, 0.240, 0.090], [0.80, 0.270, 0.240, 0.115],
	[0.895, 0.305, 0.238, 0.135], [0.948, 0.42, 0.222, 0.130], [0.968, 0.55, 0.205, 0.090], [0.988, 0.70, 0.222, 0.100],
	[1.008, 0.82, 0.262, 0.105], [1.022, 0.91, 0.252, 0.070], [1.034, 0.98, 0.172, 0.085], [1.042, 1.06, 0.170, 0.090],
	[1.045, 1.115, 0.135, 0.040]]


## Direction out of the seat's face at station i, towards the driver.
static func _seat_normal(i: int) -> Vector3:
	var a: Array = SEAT[maxi(i - 1, 0)]
	var b: Array = SEAT[mini(i + 1, SEAT.size() - 1)]
	var t := Vector2(b[0] - a[0], b[1] - a[1]).normalized()
	return Vector3(0, t.x, -t.y)


func _bucket_seat() -> void:
	const U: Array[float] = [-1.0, -0.90, -0.74, -0.55, -0.25, 0.0, 0.25, 0.55, 0.74, 0.90, 1.0]
	var inner := []
	var outer := []
	for i in SEAT.size():
		var s: Array = SEAT[i]
		var n := _seat_normal(i)
		var a := PackedVector3Array()
		var b := PackedVector3Array()
		for u in U:
			var side := smoothstep(0.45, 0.92, absf(u))
			var p: Vector3 = Vector3(Mx5Car.SEAT_X + u * s[2], s[1], s[0]) + n * (s[3] * side)
			a.append(p)
			b.append(p - n * (0.024 + 0.012 * side) + Vector3(0.010 * signf(u) * side, 0, 0))
		inner.append(a)
		outer.append(b)
	# Upholstery: bolsters and the centre panel in two cloths.
	for c: Array in [[0, 3, &"seat"], [3, 7, &"grip"], [7, 10, &"seat"]]:
		var rows := []
		for r: PackedVector3Array in inner:
			rows.append(r.slice(c[0], c[1] + 1))
		k.grid(c[2], rows)
	k.grid(&"gloss", outer)
	# Rolled edge all round, joining the face to the shell.
	var last := SEAT.size() - 1
	var edge_in := PackedVector3Array()
	var edge_out := PackedVector3Array()
	for i in SEAT.size():
		edge_in.append(inner[i][0])
		edge_out.append(outer[i][0])
	for j in range(1, U.size()):
		edge_in.append(inner[last][j])
		edge_out.append(outer[last][j])
	for i in range(last - 1, -1, -1):
		edge_in.append(inner[i][U.size() - 1])
		edge_out.append(outer[i][U.size() - 1])
	for j in range(U.size() - 2, -1, -1):
		edge_in.append(inner[0][j])
		edge_out.append(outer[0][j])
	k.grid(&"gloss", [edge_in, edge_out])
	k.tube(&"suede", edge_in, 0.011, 6)
	# Harness slots at the shoulders and between the legs, then side mounts down to the floor rails.
	for sgn: float in [-1.0, 1.0]:
		var at := Vector3(Mx5Car.SEAT_X + 0.075 * sgn, 0.905, 1.019)
		var slot := PackedVector3Array()
		for p: Vector2 in CarMeshKit.rounded_rect(0.042, 0.018, 0.017):
			slot.append(at + Vector3(p.x, p.y, -0.004 + p.y * 0.14))
		k.cap(&"under", slot, Vector3.FORWARD)
		slot.append(slot[0])
		k.tube(&"satin", slot, 0.006, 6)
		var x := Mx5Car.SEAT_X + 0.236 * sgn
		k.rbox(&"alu", Vector3(0.008, 0.14, 0.17), 0.003, Transform3D(Basis.IDENTITY, Vector3(x + 0.022 * sgn, 0.295, 0.82)))
		k.rbox(&"satin", Vector3(0.030, 0.030, 0.48), 0.006, Transform3D(Basis.IDENTITY, Vector3(x - 0.020 * sgn, 0.214, 0.66)))


## Flat strap through the points, `w` wide across x.
func _strap(points: Array, w: float) -> void:
	var rings := []
	for p: Vector3 in points:
		rings.append(PackedVector3Array([p + Vector3(-w * 0.5, 0, 0), p + Vector3(w * 0.5, 0, 0), p + Vector3(w * 0.5, 0.004, -0.005), p + Vector3(-w * 0.5, 0.004, -0.005)]))
	_solid(&"red", rings)


## Six points: two shoulder, two lap, two between the legs, into one buckle. Lies on the bucket seat, or on the
## standard seat (which sits about 40 mm further forward) when it is only being looked at.
func _harness(bucket: bool) -> void:
	var sx := Mx5Car.SEAT_X
	var f := 0.0 if bucket else -0.042
	var buckle := Vector3(sx, 0.385, 0.775 + f * 0.5)
	for sgn: float in [-1.0, 1.0]:
		var x := sx + 0.075 * sgn
		_strap([Vector3(x, 0.905, 1.075), Vector3(x, 0.915, 1.008 + f), Vector3(x, 0.85, 0.985 + f), Vector3(x, 0.70, 0.962 + f), Vector3(x, 0.56, 0.940 + f),
			Vector3(sx + 0.055 * sgn, 0.47, 0.885 + f), Vector3(sx + 0.030 * sgn, 0.40, 0.805 + f * 0.5)], 0.052)
		_strap([Vector3(sx + 0.215 * sgn, 0.345, 0.855 + f), Vector3(sx + 0.150 * sgn, 0.375, 0.815 + f), Vector3(sx + 0.040 * sgn, 0.383, 0.778 + f * 0.5)], 0.050)
		_strap([Vector3(sx + 0.022 * sgn, 0.378, 0.765 + f * 0.5), Vector3(sx + 0.036 * sgn, 0.338, 0.70), Vector3(sx + 0.040 * sgn, 0.332, 0.67)], 0.036)
		k.rbox(&"alu", Vector3(0.050, 0.008, 0.028), 0.003, Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-55.0)), Vector3(x, 0.66, 0.945 + f)))
	k.cylinder(&"alu", 0.040, 0.022, 20, Transform3D(Basis.from_euler(Vector3(deg_to_rad(-50.0), 0, 0)) * Basis(Vector3.UP, PI * 0.5), buckle))
	k.cylinder(&"red", 0.018, 0.026, 16, Transform3D(Basis.from_euler(Vector3(deg_to_rad(-50.0), 0, 0)) * Basis(Vector3.UP, PI * 0.5), buckle + Vector3(0, 0.002, -0.002)))
