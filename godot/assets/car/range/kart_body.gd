class_name KartBody
extends RangeBody
## A go-kart: a frame of tubes with a seat in it, plastic fairings round it and the engine beside the driver. Two of them, by
## RangeShapes' "kart": "hire" (wide guards all round, lamps, a boxy four-stroke) and "race" (slim fairings, radiator and a
## two-stroke with its expansion chamber). Stands where the other cars have a RangeBody. Our own shapes (ADR-260): overall
## size, wheelbase, tracks, frame tubes, axle and disc are the published ones (RR-330, RR-331) where there are any; every
## other size is ASSUMED, judged by eye. No maker's badges or names.

const KartCockpit := preload("res://godot/assets/car/range/kart_cockpit.gd")
const TUBE := 0.0175                       ## 35 mm frame tubes
const AXLE := 0.020                        ## 40 mm rear axle

var hire := false


func eye() -> Vector3: return Vector3(0, 0.760, 0.410)
func bonnet_eye() -> Vector3: return Vector3(0, 0.640, -0.420)
func number_at() -> Vector3: return Vector3(float(s.half_width) - 0.03, 0.17, 0.02)
func mirrors() -> Vector2: return Vector2.ZERO
func is_race(_parts: Dictionary) -> bool: return true


func underside() -> Array[Vector3]:
	return [Vector3(0.50, 0.075, nose() + 0.05), Vector3(0.28, 0.034, -0.50), Vector3(0.58, 0.060, -0.25), Vector3(0.58, 0.060, 0.25), Vector3(0.28, 0.034, 0.40), Vector3(0.52, 0.090, tail() - 0.04)]


func build(mats: Dictionary) -> void:
	_mats = mats
	hire = s.kart == "hire"
	if not _made.has(key):
		var k := CarMeshKit.new()
		k.materials = mats
		_frame(k)
		_nose(k)
		_front_panel(k)
		for sgn: float in [-1.0, 1.0]:
			_side(k, RangeBody.mirrored(sgn))
		_rear(k)
		_seat(k)
		if hire:
			_four_stroke(k)
		else:
			_two_stroke(k)
		for m: Array in [[&"satin", &"black"], [&"seam", &"black"]]:
			RangeBody._move(k, m[0], m[1])
		_made[key] = k
	_show(self, _made[key], "Body")
	cockpit = KartCockpit.new()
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
	mi.visibility_range_end = 50.0


## A kart's wheel: a small alloy rim in two halves on a three-armed hub.
static func wheel(k: CarMeshKit, style: Dictionary) -> void:
	var r: float = style.rim_r
	var w: float = float(style.width) * 0.0254 * 0.5
	k.lathe(&"rim", PackedVector2Array([Vector2(r + 0.004, -w), Vector2(r - 0.008, -w + 0.008), Vector2(r - 0.012, 0.0), Vector2(r - 0.008, w - 0.012), Vector2(r + 0.004, w), Vector2(r - 0.004, w + 0.002), Vector2(r - 0.014, w - 0.020), Vector2(0.030, w - 0.030), Vector2(0.0, w - 0.030)]), 24)
	k.cylinder(&"black", 0.021, 0.030, 12, Transform3D(Basis.IDENTITY, Vector3(w - 0.018, 0, 0)))
	for i in 3:
		var b := Basis(Vector3.RIGHT, TAU * i / 3.0)
		k.cylinder(&"alu", 0.007, 0.014, 6, Transform3D(b, b * Vector3(w - 0.026, 0.038, 0)))


# ----------------------------------------------------------------------- parts --

## Rounded box swept through sections [middle, half depth across the path, half height, corner]; the path lies flat.
func _sweep(k: CarMeshKit, mat: StringName, path: Array, m := Transform3D.IDENTITY) -> void:
	var rows := []
	for i in path.size():
		var along: Vector3 = (path[mini(i + 1, path.size() - 1)][0] as Vector3) - (path[maxi(i - 1, 0)][0] as Vector3)
		along.y = 0.0
		var out := along.normalized().cross(Vector3.UP)
		var row := PackedVector3Array()
		for p in CarMeshKit.rounded_rect(path[i][1], path[i][2], path[i][3], 3):
			row.append((path[i][0] as Vector3) + out * p.x + Vector3.UP * p.y)
		rows.append(row)
	k.grid(mat, rows, m, true)
	var first: Vector3 = (path[0][0] as Vector3) - (path[1][0] as Vector3)
	k.cap(mat, rows[0], first.normalized(), m)
	var last: Vector3 = (path[-1][0] as Vector3) - (path[-2][0] as Vector3)
	k.cap(mat, rows[-1], last.normalized(), m)


func _frame(k: CarMeshKit) -> void:
	var zf := -half_base()
	var zr := half_base()
	var front := half_track(true)
	var up: float = s.wheel_rear.tyre_r
	for sgn: float in [-1.0, 1.0]:
		var m := RangeBody.mirrored(sgn)
		k.tube(&"black", PackedVector3Array([Vector3(0.16, 0.060, zf - 0.18), Vector3(0.20, 0.060, zf + 0.02), Vector3(0.33, 0.060, -0.18), Vector3(0.34, 0.060, 0.12), Vector3(0.30, 0.070, zr - 0.06), Vector3(0.29, 0.100, zr + 0.14)]), TUBE, 8, m)
		k.tube(&"black", PackedVector3Array([Vector3(0.20, 0.060, zf + 0.05), Vector3(front - 0.15, 0.085, zf + 0.01)]), TUBE, 8, m)
		k.rbox(&"alu", Vector3(0.045, 0.100, 0.035), 0.008, m * Transform3D(Basis.IDENTITY, Vector3(front - 0.125, 0.115, zf)))
		k.tube(&"alu", PackedVector3Array([Vector3(front - 0.13, 0.127, zf), Vector3(front + 0.02, 0.127, zf)]), 0.010, 8, m)
		k.tube(&"alu", PackedVector3Array([Vector3(0.030, 0.155, -0.345), Vector3(front - 0.14, 0.120, zf + 0.085)]), 0.007, 6, m)      # track rod
		k.rbox(&"alu", Vector3(0.030, 0.090, 0.080), 0.010, m * Transform3D(Basis.IDENTITY, Vector3(0.300, up - 0.005, zr)))           # axle bearing
	for z: Array in [[zf - 0.18, 0.16], [-0.20, 0.33], [zr + 0.10, 0.29]]:
		k.tube(&"black", PackedVector3Array([Vector3(-z[1], 0.060 if z[0] < 0.3 else 0.090, z[0]), Vector3(z[1], 0.060 if z[0] < 0.3 else 0.090, z[0])]), TUBE, 8)
	k.box(&"alu", Vector3(0.40, 0.004, 0.62), Transform3D(Basis.IDENTITY, Vector3(0, 0.040, zf + 0.13)))        # floor tray
	# Solid axle with its brake disc on the left and the sprocket on the right.
	var half := half_track(false)
	k.tube(&"disc", PackedVector3Array([Vector3(-half, up, zr), Vector3(half, up, zr)]), AXLE, 12)
	k.cylinder(&"disc", float(s.disc_r), 0.012, 28, Transform3D(Basis.IDENTITY, Vector3(-0.215, up, zr)))
	k.rbox(&"caliper", Vector3(0.050, 0.060, 0.085), 0.012, Transform3D(Basis.IDENTITY, Vector3(-0.215, up + 0.055, zr - 0.055)))
	k.cylinder(&"disc", 0.088 if hire else 0.098, 0.006, 32, Transform3D(Basis.IDENTITY, Vector3(0.235, up, zr)))


## Nose: one plastic piece across the front, low in the middle and rising in front of the tyres.
func _nose(k: CarMeshKit) -> void:
	var wide := 0.600 if hire else 0.560
	var tall := 1.18 if hire else 1.0
	var rows := []
	for i in 25:
		var x := lerpf(-wide, wide, i / 24.0)
		var u := absf(x) / wide
		var bow := 0.170 * pow(u, 2.8)
		var h := tall * (1.0 + 0.16 * smoothstep(0.42, 0.72, u) - 0.20 * exp(-pow((u - 0.40) / 0.12, 2.0)) - 0.25 * pow(u, 12.0))
		var row := PackedVector3Array()
		for p: Vector2 in [Vector2(0.105, 0.072), Vector2(0.018, 0.070), Vector2(0.000, 0.088), Vector2(0.004, 0.120), Vector2(0.030, 0.155), Vector2(0.090, 0.190), Vector2(0.170, 0.218), Vector2(0.240, 0.232), Vector2(0.262, 0.222), Vector2(0.255, 0.190)]:
			row.append(Vector3(x, 0.070 + (p.y - 0.070) * h, nose() + bow + p.x * (1.0 - 0.45 * pow(u, 5.0))))
		rows.append(row)
	k.grid(&"body", rows)
	for e in [0, 24]:
		k.cap(&"body", rows[e], Vector3.LEFT if e == 0 else Vector3.RIGHT)
	# Dark lower lip, and the bumper bar behind the plastic.
	var lip := PackedVector3Array()
	for r: PackedVector3Array in rows:
		lip.append(r[2] + Vector3(0, -0.008, 0.004))
	k.tube(&"black", lip, 0.013, 6)
	k.tube(&"black", PackedVector3Array([Vector3(-0.30, 0.150, nose() + 0.17), Vector3(0.30, 0.150, nose() + 0.17)]), 0.010, 6)
	if hire:
		for sgn: float in [-1.0, 1.0]:
			k.rbox(&"head", Vector3(0.110, 0.022, 0.012), 0.005, Transform3D(Basis(Vector3.UP, -0.16 * sgn) * Basis(Vector3.RIGHT, 0.5), Vector3(0.385 * sgn, 0.158, nose() + 0.050)))


## Panel between the driver's feet and the wheel; the nose runs up into it.
func _front_panel(k: CarMeshKit) -> void:
	for side: Array in [[&"body", 0.0], [&"black", 0.010]]:
		var rows := []
		for i in 11:
			var t := i / 10.0
			var half := lerpf(0.135, 0.105, smoothstep(0.0, 1.0, t)) * (1.0 - 0.55 * pow(t, 9.0))
			var y := lerpf(0.215, 0.535, t)
			var z := lerpf(nose() + 0.205, -0.315, pow(t, 0.80))
			var row := PackedVector3Array()
			for j in 11:
				var u := j / 5.0 - 1.0
				row.append(Vector3(half * u, y - 0.012 * u * u - float(side[1]), z + 0.055 * u * u + float(side[1])))
			rows.append(row)
		k.grid(side[0], rows)
	for sgn: float in [-1.0, 1.0]:
		k.tube(&"black", PackedVector3Array([Vector3(0.05 * sgn, 0.060, -0.43), Vector3(0.05 * sgn, 0.440, -0.335)]), 0.008, 6)


func _side(k: CarMeshKit, m: Transform3D) -> void:
	var out: float = float(s.half_width) - (0.0 if hire else 0.045)
	var zs := [-0.365, -0.345, -0.28, -0.12, 0.08, 0.24, 0.325, 0.345]
	var path := []
	for i in zs.size():
		var t := i / float(zs.size() - 1)
		var full := 1.0 - pow(absf(2.0 * t - 1.0), 6.0)
		var h := (lerpf(0.090, 0.110, t) if hire else lerpf(0.058, 0.082, t)) * lerpf(0.62, 1.0, full)
		var d := (0.095 if hire else 0.080) * lerpf(0.60, 1.0, full)
		path.append([Vector3(out - 0.095 + 0.012 * sin(PI * t) - (0.028 * (1.0 - full)), 0.070 + h, zs[i]), d, h, minf(h, d) * 0.55])
	path.reverse()                         # travelling forwards, the outside is on the right
	_sweep(k, &"body", path, m)
	for z: float in [-0.20, 0.17]:
		k.tube(&"black", PackedVector3Array([Vector3(0.33, 0.062, z), Vector3(out - 0.12, 0.085, z)]), 0.010, 6, m)
	if hire:                               # soft rubbing strip along the guard
		k.rbox(&"black", Vector3(0.014, 0.040, 0.56), 0.006, m * Transform3D(Basis.IDENTITY, Vector3(out + 0.006, 0.135, -0.02)))


func _rear(k: CarMeshKit) -> void:
	var z := tail() - (0.065 if hire else 0.050)
	var wide := 0.625 if hire else 0.600
	var path := []
	for i in 19:
		var u := i / 9.0 - 1.0
		var a := absf(u)
		var h := (0.085 if hire else 0.060) * (1.0 - 0.30 * pow(a, 8.0))
		path.append([Vector3(wide * u, 0.178 if hire else 0.165, z - 0.085 * pow(a, 6.0)), (0.060 if hire else 0.045) * (1.0 - 0.25 * pow(a, 8.0)), h, h * 0.5])
	_sweep(k, &"body" if hire else &"black", path)
	for sgn: float in [-1.0, 1.0]:
		k.tube(&"black", PackedVector3Array([Vector3(0.29 * sgn, 0.095, half_base() + 0.12), Vector3(0.29 * sgn, 0.160, z - 0.02)]), 0.012, 6)
	k.rbox(&"tail", Vector3(0.300 if hire else 0.120, 0.026, 0.012), 0.005, Transform3D(Basis.IDENTITY, Vector3(0, 0.205 if hire else 0.190, tail() - 0.002)))


## The seat, one glass-fibre shell: [z, y, half width, how high its sides stand].
func _seat(k: CarMeshKit) -> void:
	for side: Array in [[&"cloth", 0.0], [&"black", 0.012]]:
		var rows := []
		for q: Array in [[-0.020, 0.150, 0.150, 0.030], [0.060, 0.105, 0.175, 0.080], [0.170, 0.075, 0.185, 0.135], [0.290, 0.085, 0.190, 0.180], [0.385, 0.150, 0.195, 0.190], [0.450, 0.270, 0.200, 0.160], [0.500, 0.400, 0.200, 0.110], [0.540, 0.510, 0.185, 0.050], [0.552, 0.545, 0.140, 0.0]]:
			var row := PackedVector3Array()
			var back := smoothstep(0.25, 0.48, q[0])
			for u: float in [-1.0, -0.97, -0.86, -0.60, -0.30, 0.0, 0.30, 0.60, 0.86, 0.97, 1.0]:
				var rise := pow(absf(u), 4.0) * float(q[3])
				row.append(Vector3((float(q[2]) + float(side[1])) * u, float(q[1]) + rise * (1.0 - 0.85 * back) - float(side[1]) * (1.0 - back), float(q[0]) - rise * 0.95 * back + float(side[1]) * back))
			rows.append(row)
		k.grid(side[0], rows)
	for sgn: float in [-1.0, 1.0]:
		k.tube(&"alu", PackedVector3Array([Vector3(0.19 * sgn, 0.330, 0.430), Vector3(0.29 * sgn, 0.150, half_base())]), 0.009, 6)


## Hire kart: upright four-stroke with a fan cover, its air filter, silencer and the belt guard; a tank on the other side.
func _four_stroke(k: CarMeshKit) -> void:
	k.rbox(&"alu", Vector3(0.200, 0.160, 0.200), 0.020, Transform3D(Basis.IDENTITY, Vector3(0.345, 0.165, 0.245)))
	for i in 6:
		k.rbox(&"alu", Vector3(0.155 - 0.006 * i, 0.007, 0.150), 0.003, Transform3D(Basis(Vector3.BACK, 0.30), Vector3(0.330 - 0.006 * i, 0.250 + i * 0.016, 0.225)), 1)
	k.rbox(&"black", Vector3(0.115, 0.055, 0.120), 0.015, Transform3D(Basis(Vector3.BACK, 0.30), Vector3(0.290, 0.358, 0.225)))
	k.lathe(&"black", PackedVector2Array([Vector2(0.110, -0.035), Vector2(0.116, 0.010), Vector2(0.100, 0.032), Vector2(0.060, 0.036), Vector2(0.0, 0.036)]), 24, Transform3D(Basis.IDENTITY, Vector3(0.445, 0.195, 0.240)))
	k.cylinder(&"alu", 0.040, 0.006, 16, Transform3D(Basis.IDENTITY, Vector3(0.484, 0.195, 0.240)))
	k.rbox(&"black", Vector3(0.130, 0.095, 0.100), 0.025, Transform3D(Basis.IDENTITY, Vector3(0.400, 0.345, 0.130)))        # air filter
	k.rbox(&"alu", Vector3(0.140, 0.100, 0.130), 0.030, Transform3D(Basis.IDENTITY, Vector3(0.345, 0.335, 0.370)))          # silencer
	k.tube(&"black", PackedVector3Array([Vector3(0.400, 0.350, 0.425), Vector3(0.400, 0.300, 0.520), Vector3(0.400, 0.300, 0.720)]), 0.016, 9)
	k.rbox(&"black", Vector3(0.050, 0.150, 0.400), 0.020, Transform3D(Basis(Vector3.RIGHT, 0.05), Vector3(0.236, 0.165, 0.400)))
	k.rbox(&"black", Vector3(0.150, 0.160, 0.260), 0.035, Transform3D(Basis.IDENTITY, Vector3(-0.330, 0.170, 0.160)))
	k.cylinder(&"red", 0.028, 0.022, 14, Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(-0.330, 0.260, 0.130)))


## Race kart: water-cooled two-stroke, intake silencer, expansion chamber, chain guard and the radiator on the left.
func _two_stroke(k: CarMeshKit) -> void:
	k.rbox(&"alu", Vector3(0.140, 0.120, 0.150), 0.025, Transform3D(Basis.IDENTITY, Vector3(0.320, 0.140, 0.300)))
	k.rbox(&"alu", Vector3(0.115, 0.120, 0.115), 0.018, Transform3D(Basis(Vector3.RIGHT, -0.20), Vector3(0.320, 0.250, 0.290)))
	k.rbox(&"black", Vector3(0.105, 0.040, 0.105), 0.012, Transform3D(Basis(Vector3.RIGHT, -0.20), Vector3(0.320, 0.325, 0.274)))
	k.tube(&"black", PackedVector3Array([Vector3(0.320, 0.345, 0.270), Vector3(0.315, 0.390, 0.240), Vector3(0.270, 0.400, 0.330)]), 0.007, 6)
	k.lathe(&"black", PackedVector2Array([Vector2(0.0, -0.060), Vector2(0.052, -0.055), Vector2(0.058, 0.0), Vector2(0.052, 0.040), Vector2(0.0, 0.042)]), 20, Transform3D(Basis.IDENTITY, Vector3(0.440, 0.140, 0.300)))
	k.rbox(&"alu", Vector3(0.050, 0.055, 0.080), 0.014, Transform3D(Basis.IDENTITY, Vector3(0.320, 0.215, 0.185)))           # carburettor
	k.rbox(&"black", Vector3(0.120, 0.140, 0.200), 0.035, Transform3D(Basis.IDENTITY, Vector3(0.335, 0.245, 0.050)))         # intake silencer
	# Chamber: out of the cylinder's back, swelling and narrowing across behind the seat.
	var line := PackedVector3Array([Vector3(0.330, 0.235, 0.355), Vector3(0.345, 0.245, 0.440), Vector3(0.350, 0.275, 0.560), Vector3(0.300, 0.290, 0.680), Vector3(0.190, 0.290, 0.745), Vector3(0.060, 0.285, 0.760), Vector3(-0.050, 0.280, 0.760), Vector3(-0.110, 0.280, 0.760), Vector3(-0.240, 0.280, 0.760)])
	var fat := [0.022, 0.030, 0.044, 0.056, 0.058, 0.050, 0.026, 0.016, 0.034]
	var rows := []
	for i in line.size():
		var along := (line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]).normalized()
		var side := along.cross(Vector3.UP).normalized()
		var up := side.cross(along)
		var row := PackedVector3Array()
		for n in 14:
			var a := TAU * n / 14.0
			row.append(line[i] + (side * cos(a) + up * sin(a)) * float(fat[i]))
		rows.append(row)
	k.grid(&"disc", rows, Transform3D.IDENTITY, true)
	k.cap(&"black", rows[-1], Vector3.LEFT)
	k.rbox(&"black", Vector3(0.022, 0.110, 0.300), 0.009, Transform3D(Basis(Vector3.RIGHT, 0.04), Vector3(0.235, 0.190, 0.430)))
	# Radiator, leaning back, with its hose.
	var rad := Transform3D(Basis(Vector3.RIGHT, 0.45), Vector3(-0.345, 0.285, 0.190))
	k.rbox(&"alu", Vector3(0.190, 0.300, 0.034), 0.006, rad, 1)
	k.box(&"black", Vector3(0.160, 0.240, 0.037), rad)
	for i in 7:
		k.box(&"alu", Vector3(0.160, 0.003, 0.039), rad * Transform3D(Basis.IDENTITY, Vector3(0, (i - 3) * 0.033, 0)))
	k.tube(&"black", PackedVector3Array([Vector3(-0.270, 0.390, 0.250), Vector3(-0.235, 0.370, 0.420), Vector3(-0.120, 0.345, 0.590), Vector3(0.160, 0.345, 0.590), Vector3(0.285, 0.330, 0.340)]), 0.013, 7)


# -------------------------------------------------------------------- stickers --

func _stickers(k: CarMeshKit) -> void:
	var number: String = s.number_text
	# Number on a dark field on the front panel: readable on any paint.
	var panel := func(p: Vector2) -> Vector3:
		var t := clampf((p.y + 0.335 - 0.215) / 0.320, 0.0, 1.0)
		var u := p.x / lerpf(0.135, 0.105, smoothstep(0.0, 1.0, t))
		return Vector3(p.x, p.y + 0.335 - 0.012 * u * u + 0.003, lerpf(nose() + 0.205, -0.315, pow(t, 0.80)) + 0.055 * u * u - 0.004)
	var field := []
	for i in 7:
		var row := PackedVector3Array()
		for j in 7:
			row.append((panel.call(Vector2((j / 6.0 - 0.5) * 0.170, (i / 6.0 - 0.5) * 0.130)) as Vector3) + Vector3(0, -0.001, 0.0015))
		field.append(row)
	k.grid(&"black", field)
	var facing := func(p: Vector2) -> Vector3: return panel.call(Vector2(-p.x, p.y))
	CarDecals._text(k, CarDecals.WHITE, facing, number, 0.090, Vector2.ZERO, 0.0, false)
	for sgn: float in [-1.0, 1.0]:
		var x := float(s.half_width) + (0.016 if hire else -0.045)
		var side := func(p: Vector2) -> Vector3:
			return Vector3(x * sgn, 0.135 + p.y, -0.02 - p.x * sgn)
		k.box(&"black", Vector3(0.002, 0.066, 0.300), Transform3D(Basis.IDENTITY, Vector3((x - 0.002) * sgn, 0.135, -0.02)))
		CarDecals._text(k, CarDecals.WHITE, side, s.sponsor, 0.036, Vector2.ZERO, 0.0)
