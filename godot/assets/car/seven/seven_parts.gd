class_name SevenParts
extends RefCounted
## The Seven's optional parts that are more than another colour on a standard shape: silencers, roll bars and cage,
## rear wing, LED lamps, leather seats, six-point harness and the suede wheel. Shapes are ours, judged by eye. Display only.

const TOP := SevenBody.TOP
const TO_Z := SevenBody.TO_Z

var k: CarMeshKit


func _init(kit: CarMeshKit) -> void:
	k = kit


## Fine diagonal mesh in the nose opening, in place of the bars. centre: middle of the opening.
func mesh_grille(centre: Vector3) -> void:
	for dir: float in [-1.0, 1.0]:
		for i in range(-11, 12):
			var pts := PackedVector3Array()
			for t: float in [-1.0, 1.0]:
				# Walk the diagonal out to the edge of the oval opening.
				var u := 0.0
				while u < 0.20 and pow(absf(i * 0.021 + t * u * 0.7071) / 0.146, 3.0) + pow(absf(dir * t * u * 0.7071) / 0.096, 3.0) < 1.0:
					u += 0.004
				pts.append(centre + Vector3(i * 0.021 + t * u * 0.7071, dir * t * u * 0.7071, 0.002 * dir))
			if pts[0].distance_to(pts[1]) > 0.02:
				k.tube(&"satin", pts, 0.0018, 4)


## LED lamp face: black field, a light ring and two projector lenses. xf looks out of the bowl.
func led_face(xf: Transform3D) -> void:
	k.lathe(&"gloss", PackedVector2Array([Vector2(0.078, 0.008), Vector2(0.040, 0.004), Vector2(0.0, 0.004)]), 28, xf)
	k.lathe(&"head", PackedVector2Array([Vector2(0.074, 0.009), Vector2(0.070, 0.014), Vector2(0.065, 0.009)]), 32, xf)
	for y: float in [-0.030, 0.030]:
		var at := xf * Transform3D(Basis.IDENTITY, Vector3(0, y, 0))
		k.lathe(&"lip", PackedVector2Array([Vector2(0.027, 0.004), Vector2(0.027, 0.012), Vector2(0.022, 0.014)]), 18, at)
		k.lathe(&"head", PackedVector2Array([Vector2(0.021, 0.010), Vector2(0.013, 0.017), Vector2(0.0, 0.020)]), 16, at)


## Fatter silencer for noise-limited track days, ending like the standard one but longer.
func track_silencer() -> void:
	var at := Vector3(-0.575, 0.262, 0.0)
	k.lathe(&"satin", PackedVector2Array([Vector2(0.034, -0.12), Vector2(0.080, -0.08), Vector2(0.088, -0.06), Vector2(0.088, 0.56), Vector2(0.080, 0.58), Vector2(0.030, 0.60)]), 32, Transform3D(TO_Z, at))
	for z: float in [-0.04, 0.17, 0.38, 0.54]:
		k.lathe(&"lip", PackedVector2Array([Vector2(0.0885, z - 0.010), Vector2(0.0915, z), Vector2(0.0885, z + 0.010)]), 32, Transform3D(TO_Z, at))
	k.rbox(&"alu", Vector3(0.004, 0.055, 0.12), 0.0015, Transform3D(Basis.IDENTITY, at + Vector3(-0.0875, 0.0, 0.27)), 1)      # maker's plate, blank
	k.tube(&"lip", PackedVector3Array([at + Vector3(0, 0, 0.58), at + Vector3(-0.004, -0.002, 0.64), at + Vector3(-0.035, -0.008, 0.675), at + Vector3(-0.095, -0.014, 0.690)]), 0.033, 16)


## The pipe carries on inside the rear wheel and leaves under the tail.
func rear_exit() -> void:
	k.lathe(&"satin", PackedVector2Array([Vector2(0.034, -0.10), Vector2(0.066, -0.07), Vector2(0.070, -0.06), Vector2(0.070, 0.42), Vector2(0.064, 0.44), Vector2(0.030, 0.455)]), 28, Transform3D(TO_Z, Vector3(-0.560, 0.250, 0.0)))
	for z: float in [-0.05, 0.40]:
		k.lathe(&"lip", PackedVector2Array([Vector2(0.071, z - 0.010), Vector2(0.074, z), Vector2(0.071, z + 0.010)]), 28, Transform3D(TO_Z, Vector3(-0.560, 0.250, 0.0)))
	k.tube(&"lip", PackedVector3Array([Vector3(-0.560, 0.250, 0.44), Vector3(-0.530, 0.222, 0.56), Vector3(-0.440, 0.190, 0.70), Vector3(-0.400, 0.178, 0.95), Vector3(-0.395, 0.200, 1.25), Vector3(-0.395, 0.235, 1.42)]), 0.027, 12)
	k.lathe(&"lip", PackedVector2Array([Vector2(0.028, 1.40), Vector2(0.040, 1.42), Vector2(0.042, 1.50), Vector2(0.038, 1.505), Vector2(0.036, 1.43)]), 24, Transform3D(TO_Z, Vector3(-0.395, 0.238, 0.0)))


## Taller, thicker hoop with a diagonal and long stays to the tail.
func track_bar() -> void:
	k.tube(&"satin", _raised(0.440, 0.60, 0.895, 0.055), 0.0245, 16)
	k.tube(&"satin", PackedVector3Array([Vector3(-0.375, TOP + 0.010, 0.895), Vector3(0.405, 0.66, 0.895)]), 0.018, 12)
	for sgn: float in [-1.0, 1.0]:
		k.tube(&"satin", PackedVector3Array([Vector3(0.40 * sgn, 0.955, 0.900), Vector3(0.40 * sgn, 0.690, 1.320)]), 0.018, 12)
		k.rbox(&"satin", Vector3(0.10, 0.008, 0.09), 0.003, Transform3D(Basis.IDENTITY, Vector3(0.40 * sgn, 0.688, 1.32)), 1)


static func _raised(half: float, foot_y: float, z: float, up: float) -> PackedVector3Array:
	var p := SevenBody._hoop(half, foot_y, z)
	for i in range(1, p.size() - 1):
		p[i].y += up
	return p


## What the race cage has over the sports cage: second side bars, a cross behind the seats, a dash bar and gussets.
func race_extras() -> void:
	k.tube(&"satin", PackedVector3Array([Vector3(0.36, TOP - 0.05, 0.895), Vector3(-0.40, 0.66, 0.895)]), 0.016, 10)
	k.tube(&"satin", PackedVector3Array([Vector3(-0.440, 0.735, -0.055), Vector3(0.440, 0.735, -0.055)]), 0.014, 10)
	k.tube(&"satin", PackedVector3Array([Vector3(-0.375, TOP - 0.034, 0.42), Vector3(0.375, TOP - 0.034, 0.42)]), 0.016, 10)
	for sgn: float in [-1.0, 1.0]:
		k.tube(&"satin", PackedVector3Array([Vector3(0.440 * sgn, 0.80, -0.055), Vector3(0.500 * sgn, 0.785, 0.14), Vector3(0.505 * sgn, 0.780, 0.60), Vector3(0.430 * sgn, 0.82, 0.895)]), 0.018, 12)
		k.tube(&"satin", PackedVector3Array([Vector3(0.500 * sgn, 0.665, 0.14), Vector3(0.504 * sgn, 0.780, 0.60)]), 0.014, 10)
		k.tube(&"satin", PackedVector3Array([Vector3(0.36 * sgn, 0.925, 0.900), Vector3(0.36 * sgn, 0.690, 1.330)]), 0.016, 10)
		k.rbox(&"satin", Vector3(0.05, 0.05, 0.005), 0.002, Transform3D(Basis(Vector3.BACK, PI * 0.25), Vector3(0.395 * sgn, TOP - 0.075, 0.895)), 1)


## Straight carbon wing, 225 mm deep, on two alloy blades clamped to the roll bar.
func rear_wing() -> void:
	const CHORD := 0.225
	var section := PackedVector2Array()                   # (z, y): along the chord, cambered downwards
	for i in 13:
		var t := i / 12.0
		section.append(Vector2(t * CHORD, 0.016 * sin(PI * pow(t, 0.7)) - 0.020 * sin(PI * t) + 0.050 * t * t))
	for i in range(11, 0, -1):
		var t := i / 12.0
		section.append(Vector2(t * CHORD, -0.012 * sin(PI * pow(t, 0.6)) - 0.026 * sin(PI * t) + 0.050 * t * t))
	var o := Vector3(0, TOP + 0.135, 0.985)
	var rows := []
	for x: float in [-0.60, 0.60]:
		var ring := PackedVector3Array()
		for p in section:
			ring.append(o + Vector3(x, p.y, p.x))
		rows.append(ring)
	k.grid(&"carbon", rows, Transform3D.IDENTITY, true)
	for sgn: float in [-1.0, 1.0]:
		k.rbox(&"carbon", Vector3(0.005, 0.130, 0.270), 0.002, Transform3D(Basis.IDENTITY, o + Vector3(0.602 * sgn, 0.005, CHORD * 0.5)), 1)
		var blade := []
		for step: Array in [[0.0, 0.925, 0.880, 0.055], [0.35, 0.985, 0.930, 0.075], [0.7, 1.055, 1.010, 0.085], [1.0, 1.102, 1.035, 0.100]]:
			blade.append(PackedVector3Array([Vector3(0.300 * sgn - 0.004, step[1], step[2]), Vector3(0.300 * sgn + 0.004, step[1], step[2]), Vector3(0.300 * sgn + 0.004, step[1], float(step[2]) + float(step[3])), Vector3(0.300 * sgn - 0.004, step[1], float(step[2]) + float(step[3]))]))
		k.grid(&"satin", blade, Transform3D.IDENTITY, true)
		k.rbox(&"alu", Vector3(0.030, 0.060, 0.060), 0.008, Transform3D(Basis.IDENTITY, Vector3(0.300 * sgn, TOP - 0.024, 0.897)))


## A padded leather chair: thick rolled edges and stitched flutes. x: seat centre.
func leather_seat(x: float) -> void:
	var path := [[0.300, 0.300, 0.190], [0.34, 0.318, 0.198], [0.44, 0.292, 0.200], [0.56, 0.272, 0.200], [0.660, 0.275, 0.200], [0.715, 0.330, 0.200], [0.738, 0.430, 0.202], [0.758, 0.560, 0.202], [0.780, 0.680, 0.196], [0.800, 0.765, 0.178], [0.822, 0.800, 0.140]]
	var skin := []
	var rolls := [PackedVector3Array(), PackedVector3Array()]
	var seams := []
	for n in 6:
		seams.append(PackedVector3Array())
	for i in path.size():
		var p: Array = path[i]
		var a: Array = path[maxi(i - 1, 0)]
		var b: Array = path[mini(i + 1, path.size() - 1)]
		var along := Vector2(float(b[0]) - float(a[0]), float(b[1]) - float(a[1])).normalized()
		var n := Vector3(0, along.x, -along.y)
		var c := Vector3(x, p[1], p[0])
		var hw: float = p[2]
		skin.append(PackedVector3Array([c + Vector3(-hw, 0, 0) - n * 0.05, c + Vector3(-hw + 0.02, 0, 0), c + Vector3(-0.09, 0, 0) - n * 0.012, c - n * 0.014, c + Vector3(0.09, 0, 0) - n * 0.012, c + Vector3(hw - 0.02, 0, 0), c + Vector3(hw, 0, 0) - n * 0.05]))
		rolls[0].append(c + Vector3(-hw + 0.018, 0, 0) + n * 0.004)
		rolls[1].append(c + Vector3(hw - 0.018, 0, 0) + n * 0.004)
		if i > 0 and i < path.size() - 2:
			for s in 6:
				seams[s].append(c + Vector3(lerpf(-0.125, 0.125, s / 5.0), 0, 0) - n * 0.009)
	k.grid(&"seat", skin)
	for r: PackedVector3Array in rolls:
		k.tube(&"seat", r, 0.032, 12)
	for s: PackedVector3Array in seams:
		k.tube(&"seam", s, 0.003, 5)


## Belts over a seat. six: wide black straps, two of them between the legs, with a bigger buckle.
func harness(x: float, six: bool, lift: float) -> void:
	var mat := &"cloth" if six else &"red"
	var w := 0.024 if six else 0.0
	var paths := []
	for sgn: float in [-1.0, 1.0]:
		paths.append([Vector3(0.075 * sgn, 0.668, 0.862), Vector3(0.070 * sgn, 0.700, 0.782), Vector3(0.060 * sgn, 0.560, 0.744), Vector3(0.040 * sgn, 0.380, 0.690), Vector3(0.014 * sgn, 0.275, 0.590)])
		paths.append([Vector3(0.165 * sgn, 0.300, 0.680), Vector3(0.110 * sgn, 0.290, 0.610), Vector3(0.020 * sgn, 0.265, 0.575)])
		if six:
			paths.append([Vector3(0.050 * sgn, 0.232, 0.430), Vector3(0.030 * sgn, 0.250, 0.500), Vector3(0.012 * sgn, 0.268, 0.570)])
	for p: Array in paths:
		var pts := PackedVector3Array()
		for v: Vector3 in p:
			pts.append(v + Vector3(x, lift, -lift * 0.4))
		if not six:
			k.tube(mat, pts, 0.011, 6)
			continue
		var rows := []                                    # flat webbing with a light edge
		for v in pts:
			rows.append(PackedVector3Array([v + Vector3(-w, 0.004, -0.004), v + Vector3(0, 0.009, -0.009), v + Vector3(w, 0.004, -0.004)]))
		k.grid(&"suede", rows)
		for e: int in [0, 2]:
			var edge := PackedVector3Array()
			for r: PackedVector3Array in rows:
				edge.append(r[e])
			k.tube(&"grip", edge, 0.0022, 4)
	var r0 := 0.040 if six else 0.030
	k.lathe(&"blue" if six else &"lip", PackedVector2Array([Vector2(r0, -0.006), Vector2(r0, 0.008), Vector2(r0 - 0.006, 0.013), Vector2(0.0, 0.013)]), 20, Transform3D(Basis(Vector3.UP, Vector3.RIGHT, Vector3.FORWARD), Vector3(x, 0.274 + lift, 0.578)))


## Flat-bottomed suede rim with two solid spokes and a quick-release collar. r: rim radius.
func suede_wheel(r: float) -> void:
	var rim := PackedVector3Array()
	for i in 65:
		var a := TAU * i / 64.0
		rim.append(Vector3(sin(a) * r, maxf(cos(a) * r, -r * 0.80), 0))
	k.tube(&"suede", rim, 0.0165, 12)
	k.arc(&"red", r, 0.0171, -0.070, 0.070, 4, 12)
	for sgn: float in [-1.0, 1.0]:
		k.rbox(&"suede", Vector3(0.030, 0.085, 0.040), 0.014, Transform3D(Basis(Vector3.BACK, -0.35 * sgn), Vector3(r * 0.965 * sgn, r * 0.22, 0.004)))      # thumb grips
		k.rbox(&"satin", Vector3(r - 0.030, 0.036, 0.005), 0.002, Transform3D(Basis.IDENTITY, Vector3((r + 0.030) * 0.5 * sgn, 0.002, -0.004)), 1)
	k.rbox(&"satin", Vector3(0.034, r * 0.62, 0.005), 0.002, Transform3D(Basis.IDENTITY, Vector3(0, -r * 0.46, -0.004)), 1)
	k.lathe(&"satin", PackedVector2Array([Vector2(0.046, -0.010), Vector2(0.046, 0.006), Vector2(0.038, 0.013), Vector2(0.0, 0.015)]), 28, Transform3D(TO_Z, Vector3.ZERO))
	k.lathe(&"red", PackedVector2Array([Vector2(0.038, -0.030), Vector2(0.044, -0.026), Vector2(0.044, -0.014), Vector2(0.038, -0.010)]), 28, Transform3D(TO_Z, Vector3.ZERO))
