class_name RangeParts
extends RefCounted
## What the garage bolts onto a RangeBody car: lips, skirts, wide arches, wings, lamps, flaps; and the numbers and
## made-up sponsor names of the racing versions. Shapes are ours; sizes ASSUMED.

const SPONSORS := {"mini": ["PIPKIN", "TARNBECK TYRES"], "gti": ["QUILLMOOR", "PIPKIN"], "escort": ["TARNBECK TYRES", "QUILLMOOR OIL"], "evo": ["QUILLMOOR", "TARNBECK"], "s15": ["TARNBECK", "PIPKIN DRIFT"], "mustang": ["QUILLMOOR", "PIPKIN"], "gt3": ["TARNBECK", "QUILLMOOR OIL"]}
const NUMBERS := {"mini": "14", "gti": "20", "escort": "8", "evo": "6", "s15": "15", "mustang": "65", "gt3": "92"}

var b: RangeBody
var k: CarMeshKit


func _init(body: RangeBody, kit: CarMeshKit) -> void:
	b = body
	k = kit


func build(parts: Dictionary) -> void:
	var own := String(b.s.get("wing", ""))
	var wing := parts.has("rear_wing")
	if parts.has("front_splitter"):
		_lip(true)
		_lip(false)
		_skirts()
		if own != "evo" and not wing:
			_tail_lip(0.055)
	elif own == "lip" and not wing:
		_tail_lip(0.020)
	if own == "gt":
		_gt_wing()
		_splitter()
	elif wing:
		_wing(0.30, 0.30)
	elif own == "evo":
		_evo_wing()
	if parts.has("side_skirts"):
		_wide_arches()
	if parts.has("light_pod"):
		_lamp_pod()
	if parts.has("mud_flaps"):
		_flaps()
	if bool(b.s.get("vents", false)):
		_bonnet_vents()


## Ledge that follows the lower edge of the nose or the tail.
func _lip(front: bool) -> void:
	var z := b.nose() if front else b.tail()
	var y := b.floor_y(z) + 0.012
	var w := b.width(z + (0.15 if front else -0.15)) - 0.02
	var rows := [PackedVector3Array(), PackedVector3Array(), PackedVector3Array(), PackedVector3Array(), PackedVector3Array()]
	var dir := -1.0 if front else 1.0
	for i in 19:
		var u := lerpf(-1.0, 1.0, i / 18.0)
		var x := w * u
		var e := b.end_z(x, y, front) + dir * -0.01
		var out := (0.055 if front else 0.030) * (1.0 - 0.5 * pow(absf(u), 4.0))
		rows[0].append(Vector3(x, y + 0.075, b.end_z(x, y + 0.075, front) + dir * 0.002))
		rows[1].append(Vector3(x * 1.01, y - 0.015, e + dir * out * 0.7))
		rows[2].append(Vector3(x * 1.015, y - 0.045, e + dir * out))
		rows[3].append(Vector3(x * 1.015, y - 0.058, e + dir * out))
		rows[4].append(Vector3(x * 0.97, y - 0.055, e - dir * 0.12))
	k.grid(&"body", rows.slice(0, 3))
	k.grid(&"black", rows.slice(2))


func _skirts() -> void:
	var z0 := -b.half_base() + float(b.s.arch_front.r) + 0.03
	var z1 := b.half_base() - float(b.s.arch_rear.r) - 0.03
	for sgn: float in [-1.0, 1.0]:
		var rows := []
		for i in 13:
			var t := i / 12.0
			var z := lerpf(z0, z1, t)
			var y := b.floor_y(z)
			var x := b.skin_x(y + 0.08, z)
			var out := 0.030 + 0.012 * absf(2.0 * t - 1.0)
			rows.append(PackedVector3Array([Vector3(x - 0.004, y + 0.085, z), Vector3(x + out * 0.6, y + 0.045, z), Vector3(x + out, y - 0.010, z), Vector3(x + out - 0.006, y - 0.030, z), Vector3(x - 0.12, y - 0.028, z)]))
		k.grid(&"body", rows, RangeBody.mirrored(sgn))


func _tail_lip(h: float) -> void:
	var rows := [PackedVector3Array(), PackedVector3Array(), PackedVector3Array(), PackedVector3Array()]
	var w := b.width(b.tail() - 0.1) - 0.12
	for i in 17:
		var u := lerpf(-1.0, 1.0, i / 16.0)
		var x := w * u
		var z := b.end_z(x, b.top(b.tail()) - 0.02, false) - 0.055
		var y := b.skin_y(x, z)
		var hh := h * (1.0 - pow(absf(u), 6.0)) + 0.004
		rows[0].append(Vector3(x, b.skin_y(x, z - 0.10) - 0.002, z - 0.10))
		rows[1].append(Vector3(x, y + hh * 0.9, z + 0.030))
		rows[2].append(Vector3(x, y + hh * 0.85, z + 0.044))
		rows[3].append(Vector3(x, y - 0.022, z + 0.030))
	k.grid(&"body", rows)


## Wing section swept across: chord, thickness, tilt (nose down) and ends.
func _aerofoil(mat: StringName, at: Vector3, half: float, chord: float, tilt: float, bend := 0.0) -> void:
	var rows := []
	for i in 13:
		var u := lerpf(-1.0, 1.0, i / 12.0)
		var row := PackedVector3Array()
		for n in 16:
			var a := TAU * n / 16.0
			var c := cos(a) * 0.5
			var t := sin(a) * 0.055 * sqrt(maxf(0.0, 1.0 - 4.0 * c * c * 0.9)) * (1.15 if a > PI else 0.75) - 0.045 * (1.0 - 4.0 * c * c)
			var p := Vector2(c * chord, t * chord).rotated(-tilt)
			row.append(at + Vector3(half * u, p.y - bend * u * u, p.x))
		rows.append(row)
	k.grid(mat, rows, Transform3D.IDENTITY, true)


func _plates(at: Vector3, half: float, chord: float, h: float, mat := &"black") -> void:
	for sgn: float in [-1.0, 1.0]:
		k.rbox(mat, Vector3(0.008, h, chord * 1.12), 0.003, Transform3D(Basis.IDENTITY, at + Vector3(half * sgn, -h * 0.18, 0)), 1)


func _wing(up: float, chord: float) -> void:
	var z := b.tail() - 0.16
	var y := b.top(z) + up
	if b.key in ["gti", "mini"]:               # hatchback: over the rear window
		z = float(b.s.cab.roof.y) + 0.26
		y = b.house(2, 0.0, 1.0).y + 0.10
	var half := b.half_width() - 0.10
	_aerofoil(&"black", Vector3(0, y, z), half, chord, 0.16)
	_plates(Vector3(0, y, z), half, chord, 0.15)
	for sgn: float in [-1.0, 1.0]:
		var foot := Vector3(0.42 * sgn, 0, z - 0.05)
		foot.y = b.skin_y(foot.x, foot.z) - 0.01
		if b.key in ["gti", "mini"]:
			foot = b.house(2, 0.55 * sgn, 0.93)
		k.sweep(&"alu", PackedVector3Array([foot, foot.lerp(Vector3(foot.x, y - 0.02, z), 0.6) + Vector3(0, 0, -0.02), Vector3(foot.x, y - 0.012, z)]), CarMeshKit.rounded_rect(0.004, 0.045, 0.003, 1), Vector3(0, 0, 1))


## The tall two-legged wing of the saloon.
func _evo_wing() -> void:
	var z := b.tail() - 0.17
	var base := b.top(z)
	var half := b.half_width() - 0.155
	_aerofoil(&"body", Vector3(0, base + 0.215, z), half, 0.20, 0.12)
	_aerofoil(&"body", Vector3(0, base + 0.105, z - 0.03), half - 0.04, 0.13, 0.10)
	for sgn: float in [-1.0, 1.0]:
		var rows := []
		for t: float in [0.0, 0.35, 0.7, 1.0]:
			var y := lerpf(b.skin_y(half - 0.02, z) - 0.02, base + 0.222, t)
			var c := lerpf(0.20, 0.14, t)
			var row := PackedVector3Array()
			for q in CarMeshKit.rounded_rect(0.016, c * 0.5, 0.014, 2):
				row.append(Vector3((half - 0.012 + q.x) * sgn, y, z + q.y - 0.01 * (1.0 - t)))
			rows.append(row)
		k.grid(&"body", rows, Transform3D.IDENTITY, true)
	k.box(&"tail", Vector3(0.22, 0.008, 0.004), Transform3D(Basis.IDENTITY, Vector3(0, base + 0.208, z + 0.105)))


func _gt_wing() -> void:
	var z := b.tail() - 0.03
	var y := 1.235
	var half := 0.88
	_aerofoil(&"black", Vector3(0, y, z), half, 0.30, 0.17)
	_plates(Vector3(0, y, z), half, 0.30, 0.19)
	for sgn: float in [-1.0, 1.0]:             # hung from above
		var x := 0.36 * sgn
		var foot := Vector3(x, b.skin_y(x, z - 0.42) - 0.01, z - 0.42)
		k.sweep(&"black", PackedVector3Array([foot, foot + Vector3(0, 0.16, 0.06), Vector3(x, y - 0.02, z - 0.23), Vector3(x, y + 0.055, z - 0.12), Vector3(x, y + 0.045, z - 0.03), Vector3(x, y + 0.012, z)]), CarMeshKit.rounded_rect(0.006, 0.035, 0.004, 1), Vector3(0, 0.6, 1))
	_tail_lip(0.045)


func _splitter() -> void:
	var y := b.floor_y(b.nose()) - 0.008
	var w := b.width(b.nose() + 0.2) - 0.03
	var a := PackedVector3Array()
	var c := PackedVector3Array()
	for i in 21:
		var u := lerpf(-1.0, 1.0, i / 20.0)
		var x := w * u
		a.append(Vector3(x, y, b.end_z(x, 0.16, true) - 0.055))
		c.append(Vector3(x, y, b.nose() + 0.55))
	var down := PackedVector3Array()
	for p in a:
		down.append(p - Vector3(0, 0.014, 0))
	k.grid(&"black", [c, a, down])


## Riveted covers over the wheel arches.
func _wide_arches() -> void:
	for front: bool in [true, false]:
		var a: Dictionary = b.s.arch_front if front else b.s.arch_rear
		var z0 := -b.half_base() if front else b.half_base()
		var y0 := float(a.get("y", a.hub))
		var out := float(a.get("flare", 0.0)) + 0.050
		for sgn: float in [-1.0, 1.0]:
			var m := RangeBody.mirrored(sgn)
			var rows := []
			for i in 25:
				var t := lerpf(0.02, PI - 0.02, i / 24.0)
				var dir := Vector2(-cos(t), sin(t))
				var r := float(a.r)
				var p := Vector2(z0, y0) + dir * r * Vector2(1.0, float(a.get("flat", 1.0)))
				var far := p + dir * 0.105
				var x0 := b.skin_x(maxf(p.y, b.floor_y(z0) + 0.02), p.x)
				var xf := b.skin_x(maxf(far.y, b.floor_y(z0) + 0.02), far.x)
				var mid := (p + far) * 0.5
				rows.append(PackedVector3Array([Vector3(x0 - 0.02, p.y, p.x), Vector3(x0 + out, p.y, p.x), Vector3(x0 + out, p.y + dir.y * 0.010, p.x + dir.x * 0.010), Vector3(lerpf(x0, xf, 0.5) + out * 0.92, mid.y, mid.x), Vector3(xf + 0.014, far.y - dir.y * 0.012, far.x - dir.x * 0.012), Vector3(xf + 0.004, far.y, far.x)]))
				if i % 4 == 2:
					var q := p + dir * 0.092
					k.cylinder(&"alu", 0.006, 0.010, 8, m * Transform3D(Basis.IDENTITY, Vector3(b.skin_x(maxf(q.y, 0.25), q.x) + 0.018, q.y, q.x)))
			k.grid(&"body", rows, m)


## Four round lamps ahead of the grille.
func _lamp_pod() -> void:
	var y := 0.80 if b.key == "evo" else (0.70 if b.key == "escort" else 0.72)
	var r := 0.078
	for i in 4:
		var x := (i - 1.5) * (0.205 if b.key != "mini" else 0.175)
		var z := b.end_z(x, 0.62, true) - 0.10
		var xf := Transform3D(RangeBody.TO_FRONT, Vector3(x, y, z))
		k.lathe(&"black", PackedVector2Array([Vector2(0.0, -0.075), Vector2(r * 0.6, -0.065), Vector2(r * 0.95, -0.020), Vector2(r + 0.004, 0.012), Vector2(r - 0.004, 0.012)]), 22, xf)
		k.lathe(&"lip", PackedVector2Array([Vector2(r - 0.004, 0.006), Vector2(r * 0.6, -0.022), Vector2(0.0, -0.034)]), 20, xf)
		k.lathe(&"lamp", PackedVector2Array([Vector2(r * 0.45, -0.018), Vector2(0.0, 0.0)]), 14, xf)
		k.lathe(&"lens", PackedVector2Array([Vector2(r - 0.004, 0.010), Vector2(r * 0.5, 0.020), Vector2(0.0, 0.023)]), 20, xf)
		k.tube(&"satin", PackedVector3Array([Vector3(x, y - r, z + 0.03), Vector3(x, y - 0.16, z + 0.10)]), 0.008, 6)
	k.tube(&"satin", PackedVector3Array([Vector3(-0.40, y - 0.115, b.end_z(0.4, 0.62, true) - 0.055), Vector3(0, y - 0.115, b.end_z(0, 0.62, true) - 0.07), Vector3(0.40, y - 0.115, b.end_z(0.4, 0.62, true) - 0.055)]), 0.011, 8)


func _flaps() -> void:
	for front: bool in [true, false]:
		var z := (-b.half_base() + float(b.s.arch_front.r) + 0.02) if front else (b.half_base() + float(b.s.arch_rear.r) + 0.02)
		for sgn: float in [-1.0, 1.0]:
			var x := b.width(z) - 0.14
			k.rbox(&"red", Vector3(0.25, 0.26, 0.007), 0.003, Transform3D(Basis(Vector3.RIGHT, -0.10), Vector3(x * sgn, 0.215, z)), 1)


func _bonnet_vents() -> void:
	for sgn: float in [-1.0, 1.0]:
		for i in 4:
			var z := -1.42 + i * 0.045
			var x := 0.36 * sgn
			var tilt := atan2(b.top(z - 0.05) - b.top(z + 0.05), 0.1)
			k.rbox(&"black", Vector3(0.26, 0.012, 0.022), 0.004, Transform3D(Basis(Vector3.RIGHT, tilt + 0.35), Vector3(x, b.skin_y(x, z) + 0.003, z)), 1)
	var zc := -1.10
	k.rbox(&"black", Vector3(0.34, 0.018, 0.11), 0.007, Transform3D(Basis(Vector3.RIGHT, 0.08), Vector3(0, b.skin_y(0, zc) + 0.003, zc)), 1)


# ------------------------------------------------------------------ stickers --

func stickers() -> void:
	var n := b.number_at()
	var names: Array = SPONSORS[b.key]
	for sgn: float in [-1.0, 1.0]:
		var flank := func(p: Vector2) -> Vector3:       # p.x to the reader's right
			var z := n.z - p.x * sgn
			return Vector3((b.skin_x(n.y + p.y, z) + 0.004) * sgn, n.y + p.y, z)
		_disc(flank, 0.155)
		_text(flank, NUMBERS[b.key], 0.25, Vector2.ZERO, CarDecals.DARK)
		_text(flank, names[0], 0.085, Vector2(0.0, -0.235), CarDecals.INK)
	var lid := func(p: Vector2) -> Vector3:
		var z := float(b.s.cab.base.x) - 0.42 + p.y      # read from in front of the car
		return Vector3(-p.x, b.skin_y(p.x, z) + 0.004, z)
	if not bool(b.s.get("vents", false)):
		_text(lid, names[1], 0.095, Vector2.ZERO, CarDecals.INK)
	var band := func(p: Vector2) -> Vector3:          # across the top of the windscreen
		return b.house(0, -p.x / float(b.s.cab.half) * 0.94, 0.86 + p.y * 0.9) + Vector3(0, 0.003, -0.006)
	_quad(band, Rect2(-0.40, -0.055, 0.80, 0.11), CarDecals.DARK)
	_text(func(p: Vector2) -> Vector3: return band.call(p) + Vector3(0, 0.001, -0.004), names[0], 0.070, Vector2(0, 0.0), CarDecals.WHITE)


func _quad(at: Callable, r: Rect2, key: StringName) -> void:
	var rows := []
	for j in 3:
		var row := PackedVector3Array()
		for i in 15:
			row.append(at.call(r.position + r.size * Vector2(i / 14.0, j / 2.0)))
		rows.append(row)
	k.grid(key, rows)


func _disc(at: Callable, r: float) -> void:
	var rows := []
	for f: float in [0.0, 0.5, 1.0]:
		var row := PackedVector3Array()
		for i in 33:
			row.append(at.call(Vector2.from_angle(TAU * i / 32.0) * r * f))
		rows.append(row)
	k.grid(CarDecals.WHITE, rows)


func _text(at: Callable, what: String, height: float, centre: Vector2, key: StringName) -> void:
	var a := CarMeshKit.text_arrays(what, height)
	var v := PackedVector3Array()
	var lift: Vector3 = at.call(centre + Vector2(0.0, 0.01))
	for p: Vector3 in a[0]:
		var q: Vector3 = at.call(centre + Vector2(p.x, p.y))
		q.x += signf(q.x) * 0.0015 if absf(lift.x) > 0.3 else 0.0
		v.append(q)
	k.add_tris(key, v, CarMeshKit.smooth_normals(v, a[2]), a[2])
