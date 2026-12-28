class_name SevenBody
extends Node3D
## The Caterham Seven 420R's bodywork, lamps, screen, cage, exhaust and open suspension (our own model, no maker's
## files or badges). Shown by Mx5Car in place of the MX-5 body when the look says so; it owns no wheels and no physics.
##
## Frame as Mx5Car: X right, Y up, -Z forward, origin on the ground midway between the axles.
## Dimensions (visual only; the physics never reads this file), from the maker's handbook, RR-245, VERIFIED:
##   length 3.100 m, width 1.575 m, height 0.990 m hood down, wheelbase 2.225 m, tracks 1.336 m, cockpit 0.930 m wide.
## ASSUMED, judged by eye: overhangs, every section height, wing and lamp shapes, pick-up points of the suspension,
## exhaust on the left, right-hand drive.

const HALF_BASE := 2.225 * 0.5
const HALF_TRACK := 1.336 * 0.5
const HALF_WIDTH_ALL := 0.844                ## over the rear wings
## Lowest points of the body from nose to tail, right side; measured on the finished mesh.
const UNDERSIDE: Array[Vector3] = [Vector3(0.32, 0.145, -0.80), Vector3(0.47, 0.132, -0.12), Vector3(0.465, 0.132, 0.90), Vector3(0.22, 0.163, 1.964)]
const HALF_WIDTH := 1.575 * 0.5
const TOP := 0.985
const Z_NOSE := -1.60
const Z_TAIL := 1.50
const HUB_Y := 0.288
const SIDE := 0.485                       ## half width of the tub outside
const SCUTTLE_Z := -0.12
const BACK_Z := 0.86
const FLOOR_Y := 0.135
const DRIVER_X := 0.225
const EYE := Vector3(DRIVER_X, 0.90, 0.50)
const BONNET_EYE := Vector3(0.0, 0.86, -0.30)
const LAMPS: Array[Vector3] = [Vector3(-0.405, 0.615, -1.13), Vector3(0.405, 0.615, -1.13)]
const PAINT := Color(0.012, 0.085, 0.045)
const TO_Z := Basis(Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(-1, 0, 0))    ## lathe axis X -> +Z
const TO_FRONT := Basis(Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0))   ## lathe axis X -> -Z

const FRONT_ARMS := 4                      ## the first links of each side are its front wishbones
const LINKS_PER_SIDE := 13

const Cockpit := preload("res://godot/assets/car/seven/seven_cockpit.gd")

# Nose and bonnet sections by z: half width, crown height, shoulder height, underside, lower corner radius.
const STATIONS := [
	[-1.600, 0.150, 0.455, 0.350, 0.245, 0.075], [-1.590, 0.172, 0.474, 0.350, 0.224, 0.082], [-1.560, 0.194, 0.494, 0.352, 0.205, 0.082],
	[-1.500, 0.215, 0.516, 0.360, 0.190, 0.072], [-1.400, 0.236, 0.545, 0.378, 0.176, 0.055], [-1.280, 0.255, 0.573, 0.400, 0.165, 0.040],
	[-1.140, 0.274, 0.602, 0.426, 0.156, 0.028], [-1.000, 0.294, 0.628, 0.455, 0.150, 0.020], [-0.996, 0.294, 0.628, 0.455, 0.150, 0.020],
	[-0.800, 0.336, 0.663, 0.500, 0.145, 0.015], [-0.600, 0.380, 0.698, 0.548, 0.140, 0.012], [-0.360, 0.433, 0.739, 0.602, 0.136, 0.012],
	[-0.356, 0.434, 0.739, 0.603, 0.136, 0.012], [-0.220, 0.464, 0.762, 0.630, 0.134, 0.012], [SCUTTLE_Z, SIDE, 0.778, 0.652, 0.132, 0.012]]

var cockpit: RefCounted
var tri_count := 0

var _mats := {}
var _dressed: MeshInstance3D               ## everything dress() draws
var _links: Array[Dictionary] = []         ## suspension tubes that follow the wheels


func build(mats: Dictionary) -> void:
	_mats = mats
	var k := kit()
	_bonnet(k)
	_tub(k)
	_boot(k)
	for sgn: float in [-1.0, 1.0]:
		_rear_lamp(k, sgn)
	_manifold(k)
	_details(k)
	mesh(self, k, "SevenPanels")
	_suspension()
	cockpit = Cockpit.new()
	cockpit.build(self)


## Draws everything the garage can change. parts: the garage's {slot: option id}.
func dress(parts: Dictionary) -> void:
	if _dressed != null:
		_dressed.queue_free()
	var k := kit()
	var p := SevenParts.new(k)
	var nose := String(parts.get("nosecone", ""))
	_nose(k, &"carbon" if nose.contains("carbon") else &"body", nose.contains("mesh"))
	for sgn: float in [-1.0, 1.0]:
		_rear_wing(k, sgn, &"carbon" if parts.has("wings") else &"body")
		_headlamp(k, sgn, parts.has("light_pod"))
	var pipe := String(parts.get("exhaust_tip", ""))
	if pipe.contains("track"):
		p.track_silencer()
	elif pipe.contains("rear_exit"):
		p.rear_exit()
	else:
		_silencer(k)
	if String(parts.get("roof", "")) == "chassis.seven_aero_screen":
		_aero_screen(k)
	else:
		_windscreen(k)
	var bar := String(parts.get("roll_bar", ""))
	if bar.contains("track_bar"):
		p.track_bar()
	else:
		_roll_bar(k)
		if bar != "":
			_roll_cage(k)
		if bar.contains("race"):
			p.race_extras()
	if parts.has("rear_wing"):
		p.rear_wing()
	_dressed = mesh(self, k, "Dressed")
	for i in FRONT_ARMS:                       # aero wishbones: the same arms, flat and deep like a wing
		for side: int in [0, 1]:
			(_links[side * LINKS_PER_SIDE + i].node as Node3D).set_meta("section", Vector2(3.0, 0.62) if parts.has("wishbones") else Vector2.ONE)
	cockpit.dress(parts)


func kit() -> CarMeshKit:
	var k := CarMeshKit.new()
	k.materials = _mats
	return k


func mesh(parent: Node3D, k: CarMeshKit, node_name: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = k.commit()
	parent.add_child(mi)
	tri_count += k.triangle_count()
	return mi


static func mirrored(sgn: float) -> Transform3D:
	return Transform3D(Basis.from_scale(Vector3(sgn, 1, 1)), Vector3.ZERO)


# ------------------------------------------------------------ nose and bonnet --

## Station values at any z on the bonnet (straight between keys).
static func station(z: float) -> Array:
	for i in range(1, STATIONS.size()):
		if z <= STATIONS[i][0]:
			var t := inverse_lerp(STATIONS[i - 1][0], STATIONS[i][0], z)
			var o := [z]
			for j in range(1, 6):
				o.append(lerpf(STATIONS[i - 1][j], STATIONS[i][j], t))
			return o
	return STATIONS[STATIONS.size() - 1]


## Height of the panel at (x, z): the crown is a soft arch between the shoulders.
static func top_y(x: float, z: float) -> float:
	var s := station(z)
	var u := clampf(absf(x) / float(s[1]), 0.0, 1.0)
	return float(s[3]) + (float(s[2]) - float(s[3])) * pow(1.0 - pow(u, 3.2), 1.0 / 2.2)


## Right half of a section from the underside's middle, up the flat side and over to the crown.
static func _half(s: Array) -> PackedVector3Array:
	var o := PackedVector3Array()
	var hw: float = s[1]
	var rb: float = s[5]
	o.append(Vector3(0, s[4], s[0]))
	for i in 5:
		var a := PI * 0.5 * i / 4.0
		o.append(Vector3(hw - rb + rb * sin(a), float(s[4]) + rb - rb * cos(a), s[0]))
	for i in 17:
		var a := PI * 0.5 * i / 16.0
		var u := pow(cos(a), 2.0 / 3.2)
		o.append(Vector3(hw * u, float(s[3]) + (float(s[2]) - float(s[3])) * pow(sin(a), 2.0 / 2.2), s[0]))
	return o


func _bonnet(k: CarMeshKit) -> void:
	var tail := []
	for s: Array in STATIONS:
		if s[0] > -0.999:
			tail.append(_half(s))
	for sgn: float in [-1.0, 1.0]:
		k.grid(&"tub", tail, mirrored(sgn))
		# Panel gaps: nose to bonnet, bonnet to scuttle, bonnet to side.
		for z: float in [-0.998, -0.358]:
			var gap := _half(station(z)).slice(6)
			for i in gap.size():
				gap[i] += Vector3(0.001, 0.001, 0)
			k.tube(&"seam", gap, 0.0028, 5, mirrored(sgn))
		var edge := PackedVector3Array()
		for i in 9:
			var s := station(lerpf(-0.996, -0.36, i / 8.0))
			edge.append(Vector3(float(s[1]) + 0.0005, s[3], s[0]))
		k.tube(&"seam", edge, 0.0026, 5, mirrored(sgn))
		# Two banks of louvres.
		for bank in 2:
			for i in 9:
				var z := -0.86 + i * 0.030 + bank * 0.0
				var x := (0.105 if bank == 0 else 0.215) * sgn
				var y := top_y(x, z)
				var tilt := atan2(top_y(x, z + 0.05) - top_y(x, z - 0.05), 0.1)
				var roll := atan2(top_y(x + 0.02, z) - top_y(x - 0.02, z), 0.04)
				k.rbox(&"tub", Vector3(0.082, 0.007, 0.020), 0.003, Transform3D(Basis.from_euler(Vector3(-tilt - 0.20, 0, roll)), Vector3(x, y + 0.002, z)), 1)
				k.box(&"gloss", Vector3(0.074, 0.004, 0.003), Transform3D(Basis.from_euler(Vector3(-tilt, 0, roll)), Vector3(x, y + 0.0025, z + 0.011)))
		# Rubber bonnet catches.
		for z: float in [-0.93, -0.42]:
			var s := station(z)
			k.rbox(&"black", Vector3(0.010, 0.062, 0.020), 0.004, Transform3D(Basis.IDENTITY, Vector3((float(s[1]) + 0.004) * sgn, float(s[3]) - 0.006, z)))
			k.cylinder(&"alu", 0.008, 0.008, 10, Transform3D(Basis.IDENTITY, Vector3((float(s[1]) + 0.010) * sgn, float(s[3]) - 0.030, z)))


## The nosecone and its grille: a rolled lip, a dark well and bars, or the fine mesh of the 420 Cup's.
func _nose(k: CarMeshKit, mat: StringName, fine: bool) -> void:
	var rows := []
	for s: Array in STATIONS:
		if s[0] <= -0.999:
			rows.append(_half(s))
	for sgn: float in [-1.0, 1.0]:
		k.grid(mat, rows, mirrored(sgn))
	var ring := _closed(_half(STATIONS[0]))
	var well := [ring]
	for step: Array in [[0.965, -1.603], [0.930, -1.598], [0.915, -1.560]]:
		well.append(_shrunk(ring, step[0], step[1]))
	k.grid(mat, well.slice(0, 3), Transform3D.IDENTITY, true)
	k.grid(&"black", well.slice(2), Transform3D.IDENTITY, true)
	k.cap(&"under", _shrunk(ring, 0.915, -1.555), Vector3(0, 0, -1))
	if fine:
		SevenParts.new(k).mesh_grille(Vector3(0, 0.350, -1.577))
		return
	for i in range(-6, 7):
		var x := i * 0.021
		var h := 0.090 * sqrt(maxf(0.0, 1.0 - pow(absf(x) / 0.148, 3.0)))
		k.box(&"alu", Vector3(0.0035, h * 2.0, 0.003), Transform3D(Basis.IDENTITY, Vector3(x, 0.350, -1.575)))
	for i in range(-4, 5):
		var y := i * 0.021
		var w := 0.140 * sqrt(maxf(0.0, 1.0 - pow(absf(y) / 0.098, 3.0)))
		k.box(&"alu", Vector3(w * 2.0, 0.0035, 0.003), Transform3D(Basis.IDENTITY, Vector3(0, 0.350 + y, -1.578)))


static func _closed(half: PackedVector3Array) -> PackedVector3Array:
	var o := half.duplicate()
	for i in range(half.size() - 2, 0, -1):
		o.append(Vector3(-half[i].x, half[i].y, half[i].z))
	return o


static func _shrunk(ring: PackedVector3Array, f: float, z: float) -> PackedVector3Array:
	var o := PackedVector3Array()
	for p in ring:
		o.append(Vector3(p.x * f, 0.350 + (p.y - 0.350) * f, z))
	return o


# ------------------------------------------------------------------ tub and boot --

## Top edge of the side: full height at the dash, cut away for the elbow, rising to the rear bulkhead.
static func rail(z: float) -> float:
	return 0.652 - 0.085 * smoothstep(-0.02, 0.22, z) + 0.118 * smoothstep(0.52, 0.84, z)


func _tub(k: CarMeshKit) -> void:
	for sgn: float in [-1.0, 1.0]:
		var m := mirrored(sgn)
		var outer := []
		var inner := []
		var edge := PackedVector3Array()
		for i in 29:
			var z := lerpf(SCUTTLE_Z, BACK_Z, i / 28.0)
			var y := rail(z)
			outer.append(PackedVector3Array([Vector3(0, 0.132, z), Vector3(SIDE - 0.012, 0.132, z), Vector3(SIDE, 0.144, z), Vector3(SIDE, lerpf(0.144, y, 0.5), z), Vector3(SIDE, y, z)]))
			inner.append(PackedVector3Array([Vector3(0.462, y, z), Vector3(0.462, FLOOR_Y + 0.02, z), Vector3(0, FLOOR_Y + 0.02, z)]))
			edge.append(Vector3(SIDE - 0.011, y + 0.002, z))
		k.grid(&"tub", outer, m)
		k.grid(&"interior", inner, m)
		k.tube(&"suede", edge, 0.017, 10, m)
		# Rivet lines along the lower rail and at the bulkhead.
		for i in 22:
			k.cylinder(&"alu", 0.0032, 0.003, 6, m * Transform3D(Basis.IDENTITY, Vector3(SIDE + 0.001, 0.160, -0.08 + i * 0.042)))
	# Footwell ahead of the dash: it narrows with the bonnet and ends at the firewall.
	for sgn: float in [-1.0, 1.0]:
		var well := []
		for i in 7:
			var z := lerpf(SCUTTLE_Z, -0.60, i / 6.0)
			var s := station(z)
			var w := minf(0.462, float(s[1]) - 0.012)
			well.append(PackedVector3Array([Vector3(0, float(s[3]) - 0.03, z), Vector3(w, float(s[3]) - 0.03, z), Vector3(w, FLOOR_Y + 0.02, z), Vector3(0, FLOOR_Y + 0.02, z)]))
		k.grid(&"interior", well, mirrored(sgn))
	k.grid(&"alu", [PackedVector3Array([Vector3(-0.37, FLOOR_Y, -0.60), Vector3(0.37, FLOOR_Y, -0.60)]), PackedVector3Array([Vector3(-0.37, 0.53, -0.60), Vector3(0.37, 0.53, -0.60)])])
	k.grid(&"interior", [PackedVector3Array([Vector3(-0.47, FLOOR_Y, BACK_Z), Vector3(0.47, FLOOR_Y, BACK_Z)]), PackedVector3Array([Vector3(-0.47, 0.69, BACK_Z), Vector3(0.47, 0.69, BACK_Z)])])


func _boot(k: CarMeshKit) -> void:
	var rows := []
	var cover := []
	for i in 15:
		var t := i / 14.0
		var z := lerpf(BACK_Z, 1.425, t)
		var top := 0.685 - 0.055 * t * t
		var bottom := 0.132 + 0.170 * smoothstep(0.35, 1.0, t)
		rows.append(PackedVector3Array([Vector3(0, bottom, z), Vector3(SIDE - 0.020, bottom, z), Vector3(SIDE, bottom + 0.020, z), Vector3(SIDE, top - 0.02, z), Vector3(SIDE - 0.008, top, z)]))
		var c := PackedVector3Array()
		for j in 13:
			var u := lerpf(-1.0, 1.0, j / 12.0)
			c.append(Vector3(u * (SIDE - 0.008), top + 0.022 * (1.0 - pow(absf(u), 3.0)) * sin(PI * clampf(t * 0.92 + 0.08, 0, 1)), z))
		cover.append(c)
	for sgn: float in [-1.0, 1.0]:
		k.grid(&"tub", rows, mirrored(sgn))
	k.grid(&"cloth", cover)
	# Rear panel with a rolled lower edge.
	var back := []
	for j in 7:
		var u := lerpf(-1.0, 1.0, j / 6.0)
		back.append(PackedVector3Array([Vector3(u * (SIDE - 0.008), 0.630, 1.425), Vector3(u * SIDE, 0.600, 1.434), Vector3(u * SIDE, 0.360, 1.434), Vector3(u * SIDE, 0.318, 1.420), Vector3(u * SIDE, 0.302, 1.395)]))
	k.grid(&"tub", back)
	# Cover studs, straps and the filler cap.
	for i in 9:
		var x := lerpf(-0.44, 0.44, i / 8.0)
		k.cylinder(&"alu", 0.006, 0.005, 10, Transform3D(TO_Z, Vector3(x, 0.612, 1.434)))
	for x: float in [-0.24, 0.24]:
		k.rbox(&"suede", Vector3(0.024, 0.004, 0.50), 0.0015, Transform3D(Basis.from_euler(Vector3(0.06, 0, 0)), Vector3(x, 0.690, 1.12)), 1)
	k.lathe(&"lip", PackedVector2Array([Vector2(0.040, -0.004), Vector2(0.040, 0.010), Vector2(0.034, 0.015), Vector2(0.0, 0.016)]), 24, Transform3D(TO_Z, Vector3(0.33, 0.530, 1.434)))


# ------------------------------------------------------------------------- wings --

## Clamshell over the rear wheel, joined to the body side: an arc with a rolled outer edge.
func _rear_wing(k: CarMeshKit, sgn: float, mat: StringName) -> void:
	var rows := []
	for i in 33:
		var t := i / 32.0
		var a := lerpf(deg_to_rad(-98.0), deg_to_rad(99.0), t)        # 0 = above the hub, + = backwards
		var r := 0.372 + 0.050 * smoothstep(0.30, 0.0, t)             # the leading edge sweeps out towards the sill
		var b := Basis(Vector3.RIGHT, a)
		var row := PackedVector3Array()
		for p: Vector2 in [Vector2(SIDE - 0.010, r), Vector2(0.60, r + 0.004), Vector2(0.70, r + 0.002), Vector2(0.757, r - 0.006), Vector2(0.778, r - 0.020),
				Vector2(HALF_WIDTH, r - 0.042), Vector2(HALF_WIDTH - 0.004, r - 0.062), Vector2(HALF_WIDTH - 0.014, r - 0.064)]:
			row.append(b * Vector3(p.x, p.y, 0) + Vector3(0, HUB_Y, HALF_BASE))
		rows.append(row)
	k.grid(mat, rows, mirrored(sgn))
	# Black piping between wing and body, and a stone guard on the leading edge.
	var bead := PackedVector3Array()
	for i in range(3, 33):
		bead.append(rows[i][0] + Vector3(0.012, 0.0, 0.0))
	k.tube(&"suede", bead, 0.005, 6, mirrored(sgn))
	var guard := []
	for i in 7:
		var row := PackedVector3Array()
		for p: Vector3 in (rows[i] as PackedVector3Array).slice(0, 5):
			row.append(p + (p - Vector3(p.x, HUB_Y, HALF_BASE)).normalized() * 0.0015)
		guard.append(row)
	k.grid(&"carbon", guard, mirrored(sgn))


## The cycle wing over a front wheel, in the wheel's own frame: it rises and steers with the wheel.
static func front_wing(k: CarMeshKit, sgn: float, tyre_r: float, mat: StringName) -> void:
	var rows := []
	for i in 23:
		var a := lerpf(deg_to_rad(-32.0), deg_to_rad(112.0), i / 22.0)
		var b := Basis(Vector3.RIGHT, a)
		var row := PackedVector3Array()
		for p: Vector2 in [Vector2(-0.112, -0.020), Vector2(-0.108, 0.0), Vector2(-0.060, 0.010), Vector2(0.0, 0.013), Vector2(0.060, 0.010), Vector2(0.108, 0.0), Vector2(0.112, -0.020)]:
			row.append(b * Vector3(p.x, tyre_r + 0.034 + p.y, 0))
		rows.append(row)
	k.grid(mat, rows)
	for a: float in [-14.0, 62.0]:                    # stays from the upright, inboard of the tyre
		var b := Basis(Vector3.RIGHT, deg_to_rad(a))
		k.tube(&"satin", PackedVector3Array([Vector3(-0.075 * sgn, 0.03, 0.0), b * Vector3(-0.128 * sgn, tyre_r * 0.62, 0), b * Vector3(-0.124 * sgn, tyre_r + 0.020, 0), b * Vector3(-0.02 * sgn, tyre_r + 0.036, 0)]), 0.008, 8)


# ------------------------------------------------------------------ lamps, exhaust --

func _headlamp(k: CarMeshKit, sgn: float, led: bool) -> void:
	var at: Vector3 = LAMPS[1] * Vector3(sgn, 1, 1)
	var xf := Transform3D(TO_FRONT, at)
	k.lathe(&"satin", PackedVector2Array([Vector2(0.0, -0.125), Vector2(0.030, -0.120), Vector2(0.058, -0.095), Vector2(0.078, -0.050), Vector2(0.086, 0.0)]), 32, xf)
	k.lathe(&"lip", PackedVector2Array([Vector2(0.086, 0.0), Vector2(0.090, 0.004), Vector2(0.090, 0.014), Vector2(0.082, 0.020), Vector2(0.078, 0.014)]), 32, xf)
	if led:
		SevenParts.new(k).led_face(xf)
	else:
		k.lathe(&"lip", PackedVector2Array([Vector2(0.078, 0.012), Vector2(0.060, -0.022), Vector2(0.030, -0.040)]), 28, xf)
		k.lathe(&"head", PackedVector2Array([Vector2(0.034, -0.020), Vector2(0.026, -0.008), Vector2(0.0, -0.002)]), 20, xf)
	k.lathe(&"glass", PackedVector2Array([Vector2(0.080, 0.014), Vector2(0.055, 0.024), Vector2(0.0, 0.030)]), 24, xf)
	# Stalk to the chassis, with the indicator underneath.
	k.tube(&"satin", PackedVector3Array([Vector3(0.24 * sgn, 0.500, -1.06), Vector3(0.33 * sgn, 0.520, -1.07), Vector3(0.392 * sgn, 0.530, -1.075), Vector3(0.405 * sgn, 0.560, -1.08)]), 0.013, 10)
	k.lathe(&"satin", PackedVector2Array([Vector2(0.0, -0.030), Vector2(0.024, -0.022), Vector2(0.028, 0.0)]), 16, Transform3D(TO_FRONT, Vector3(0.352 * sgn, 0.480, -1.095)))
	k.lathe(&"accent", PackedVector2Array([Vector2(0.027, 0.0), Vector2(0.020, 0.012), Vector2(0.0, 0.016)]), 16, Transform3D(TO_FRONT, Vector3(0.352 * sgn, 0.480, -1.095)))
	k.tube(&"satin", PackedVector3Array([Vector3(0.352 * sgn, 0.49, -1.08), Vector3(0.352 * sgn, 0.522, -1.073)]), 0.006, 6)


func _rear_lamp(k: CarMeshKit, sgn: float) -> void:
	var xf := Transform3D(TO_Z, Vector3(0.640 * sgn, 0.480, 1.452))
	k.rbox(&"satin", Vector3(0.070, 0.180, 0.075), 0.020, Transform3D(Basis.IDENTITY, Vector3(0.640 * sgn, 0.452, 1.430)))
	k.lathe(&"tail", PackedVector2Array([Vector2(0.030, 0.012), Vector2(0.026, 0.024), Vector2(0.0, 0.028)]), 20, xf)
	k.lathe(&"accent", PackedVector2Array([Vector2(0.024, 0.012), Vector2(0.020, 0.022), Vector2(0.0, 0.025)]), 18, xf * Transform3D(Basis.IDENTITY, Vector3(0, -0.062, 0)))


## Four pipes out of the bonnet side into one collector (left side).
func _manifold(k: CarMeshKit) -> void:
	for i in 4:
		var z := -0.80 + i * 0.085
		var x := -float(station(z)[1])
		k.tube(&"lip", PackedVector3Array([Vector3(x + 0.03, 0.430, z), Vector3(x - 0.030, 0.425, z), Vector3(x - 0.066, 0.395, z + 0.03),
			Vector3(-0.468 - 0.010 * i, 0.330 + 0.012 * (i % 2), lerpf(z, -0.33, 0.62)), Vector3(-0.520, 0.300 + 0.020 * (i % 2), -0.33), Vector3(-0.535, 0.285, -0.24)]), 0.021, 12)
		k.rbox(&"gloss", Vector3(0.012, 0.075, 0.062), 0.005, Transform3D(Basis.from_euler(Vector3(0, 0.22, 0)), Vector3(x - 0.001, 0.430, z)))
	k.lathe(&"lip", PackedVector2Array([Vector2(0.030, -0.27), Vector2(0.046, -0.23), Vector2(0.040, -0.13), Vector2(0.034, -0.10)]), 20, Transform3D(TO_Z, Vector3(-0.540, 0.282, 0.0)))


## The standard silencer under the sill, with its guard.
func _silencer(k: CarMeshKit) -> void:
	k.lathe(&"alu", PackedVector2Array([Vector2(0.034, -0.10), Vector2(0.066, -0.07), Vector2(0.070, -0.06), Vector2(0.070, 0.50), Vector2(0.064, 0.52), Vector2(0.030, 0.535)]), 28, Transform3D(TO_Z, Vector3(-0.560, 0.255, 0.0)))
	for z: float in [-0.05, 0.46]:
		k.lathe(&"lip", PackedVector2Array([Vector2(0.072, z - 0.012), Vector2(0.073, z), Vector2(0.072, z + 0.012)]), 28, Transform3D(TO_Z, Vector3(-0.560, 0.255, 0.0)))
	k.tube(&"lip", PackedVector3Array([Vector3(-0.560, 0.255, 0.52), Vector3(-0.565, 0.252, 0.60), Vector3(-0.600, 0.245, 0.645), Vector3(-0.665, 0.238, 0.665)]), 0.029, 14)
	# Perforated guard over the silencer.
	var guard := []
	for i in 9:
		var a := deg_to_rad(lerpf(20.0, 160.0, i / 8.0))
		guard.append(PackedVector3Array([Vector3(-0.560 - 0.086 * sin(a), 0.255 + 0.086 * cos(a), -0.02), Vector3(-0.560 - 0.086 * sin(a), 0.255 + 0.086 * cos(a), 0.43)]))
	k.grid(&"satin", guard)
	for i in 9:
		for j in 3:
			var a := deg_to_rad(62.0 + j * 26.0)
			k.rbox(&"gloss", Vector3(0.002, 0.012, 0.034), 0.0008, Transform3D(Basis(Vector3.BACK, PI * 0.5 - a + PI * 0.5), Vector3(-0.560 - 0.0875 * sin(a), 0.255 + 0.0875 * cos(a), 0.015 + i * 0.048)), 1)


func _details(k: CarMeshKit) -> void:
	k.rbox(&"plate_rear", Vector3(0.52, 0.111, 0.005), 0.002, Transform3D(Basis.IDENTITY, Vector3(0, 0.420, 1.440)), 1)
	k.rbox(&"satin", Vector3(0.10, 0.020, 0.030), 0.006, Transform3D(Basis.IDENTITY, Vector3(0, 0.492, 1.445)))
	k.rbox(&"red", Vector3(0.055, 0.030, 0.020), 0.006, Transform3D(Basis.IDENTITY, Vector3(0.36, 0.375, 1.444)))        # rear fog lamp housing
	k.tube(&"red", PackedVector3Array([Vector3(-0.10, 0.24, -1.55), Vector3(-0.10, 0.235, -1.63), Vector3(-0.13, 0.235, -1.64), Vector3(-0.15, 0.24, -1.55)]), 0.006, 6)   # towing eye
	k.rbox(&"under", Vector3(0.26, 0.22, 0.26), 0.05, Transform3D(Basis.IDENTITY, Vector3(0, 0.285, HALF_BASE)), 3)      # differential


# --------------------------------------------------------------- screen, roll bar --

func _windscreen(k: CarMeshKit) -> void:
	var lo := Vector3(0.472, 0.735, -0.170)
	var hi := Vector3(0.452, TOP - 0.008, -0.100)
	var top_mid := Vector3(0, TOP - 0.002, -0.100)
	var bottom_mid := Vector3(0, 0.786, -0.170)
	var frame := PackedVector3Array([lo * Vector3(-1, 1, 1), hi * Vector3(-1, 1, 1), top_mid, hi, lo])
	k.tube(&"satin", frame, 0.010, 8)
	var foot := PackedVector3Array()
	for i in 17:
		var x := lerpf(-0.465, 0.465, i / 16.0)
		foot.append(Vector3(x, top_y(x, -0.17) + 0.010, -0.170))
	k.tube(&"satin", foot, 0.009, 8)
	var glass := []
	for i in 17:
		var x := lerpf(-0.455, 0.455, i / 16.0)
		glass.append(PackedVector3Array([Vector3(x, top_y(x, -0.17) + 0.010, -0.170), Vector3(x * 0.985, lerpf(TOP - 0.002, TOP - 0.008, absf(x) / 0.455), -0.100)]))
	k.grid(&"glass", glass)
	for sgn: float in [-1.0, 1.0]:
		k.rbox(&"satin", Vector3(0.012, 0.17, 0.045), 0.005, Transform3D(Basis.from_euler(Vector3(0.28, 0, 0)), Vector3(0.480 * sgn, 0.755, -0.155)))
		# Wiper: spindle, arm and blade lying at the foot of the glass.
		var x := 0.20 * sgn + 0.03
		k.cylinder(&"satin", 0.012, 0.020, 12, Transform3D(TO_FRONT, Vector3(x, bottom_mid.y - 0.004, -0.185)))
		k.tube(&"satin", PackedVector3Array([Vector3(x, bottom_mid.y, -0.195), Vector3(x - 0.13, 0.822, -0.172)]), 0.0035, 6)
		k.tube(&"suede", PackedVector3Array([Vector3(x - 0.02, 0.806, -0.173), Vector3(x - 0.235, 0.834, -0.166)]), 0.0045, 6)
		_mirror(k, Vector3(0.560 * sgn, 0.845, -0.06), Vector3(0.478 * sgn, 0.820, -0.145))
	k.rbox(&"black", Vector3(0.170, 0.046, 0.020), 0.009, Transform3D(Basis.from_euler(Vector3(0.05, 0.30, 0)), Vector3(0, 0.935, -0.070)))
	k.rbox(&"mirror", Vector3(0.158, 0.036, 0.004), 0.002, Transform3D(Basis.from_euler(Vector3(0.05, 0.30, 0)), Vector3(0.003, 0.935, -0.0590)))


func _mirror(k: CarMeshKit, at: Vector3, foot: Vector3) -> void:
	k.tube(&"satin", PackedVector3Array([foot, foot.lerp(at, 0.55) + Vector3(0, -0.004, 0), at]), 0.006, 8)
	var xf := Transform3D(TO_Z * Basis(Vector3.RIGHT, 0.0), at)
	k.lathe(&"satin", PackedVector2Array([Vector2(0.0, -0.034), Vector2(0.012, -0.0335), Vector2(0.026, -0.030), Vector2(0.038, -0.022), Vector2(0.046, -0.009), Vector2(0.048, 0.004), Vector2(0.044, 0.007)]), 24, xf)
	k.cylinder(&"mirror", 0.0445, 0.003, 28, xf * Transform3D(Basis.IDENTITY, Vector3(0.0045, 0, 0)))


## Low carbon deflector in two humps, one per seat.
func _aero_screen(k: CarMeshKit) -> void:
	var rows := []
	for i in 33:
		var x := lerpf(-0.470, 0.470, i / 32.0)
		var hump := 0.040 + 0.055 * pow(maxf(0.0, cos((absf(x) - DRIVER_X) / 0.235 * PI * 0.5)), 0.7)
		var y := top_y(x, -0.20)
		rows.append(PackedVector3Array([Vector3(x, y, -0.235), Vector3(x, y + hump * 0.35, -0.200), Vector3(x, y + hump * 0.75, -0.165), Vector3(x, y + hump, -0.120), Vector3(x, y + hump + 0.002, -0.114)]))
	k.grid(&"carbon", rows)
	for i in 7:
		var x := lerpf(-0.42, 0.42, i / 6.0)
		k.cylinder(&"alu", 0.006, 0.006, 8, Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(x, top_y(x, -0.225) + 0.003, -0.225)))
	for sgn: float in [-1.0, 1.0]:
		_mirror(k, Vector3(0.545 * sgn, 0.800, -0.05), Vector3(0.470 * sgn, 0.700, -0.13))


static func _hoop(half: float, foot_y: float, z: float, r := 0.13) -> PackedVector3Array:
	var p := PackedVector3Array([Vector3(-half, foot_y, z)])
	for i in 9:
		var a := PI * 0.5 * i / 8.0
		p.append(Vector3(-half + r - r * cos(a), TOP - 0.022 - r + r * sin(a), z))
	for i in 9:
		var a := PI * 0.5 * i / 8.0
		p.append(Vector3(half - r + r * sin(a), TOP - 0.022 - r + r * cos(a), z))
	p.append(Vector3(half, foot_y, z))
	return p


func _roll_bar(k: CarMeshKit) -> void:
	k.tube(&"satin", _hoop(0.430, 0.62, 0.895), 0.022, 14)
	for sgn: float in [-1.0, 1.0]:
		k.tube(&"satin", PackedVector3Array([Vector3(0.36 * sgn, 0.925, 0.900), Vector3(0.36 * sgn, 0.690, 1.200)]), 0.016, 10)
		k.rbox(&"satin", Vector3(0.09, 0.008, 0.08), 0.003, Transform3D(Basis.IDENTITY, Vector3(0.36 * sgn, 0.692, 1.20)), 1)


## Front hoop, side rails, door bars and a diagonal.
func _roll_cage(k: CarMeshKit) -> void:
	k.tube(&"satin", _hoop(0.445, 0.60, -0.055, 0.10), 0.019, 12)
	k.tube(&"satin", PackedVector3Array([Vector3(-0.36, TOP - 0.05, 0.895), Vector3(0.40, 0.66, 0.895)]), 0.016, 10)
	for sgn: float in [-1.0, 1.0]:
		k.tube(&"satin", PackedVector3Array([Vector3(0.385 * sgn, TOP - 0.034, -0.055), Vector3(0.380 * sgn, TOP - 0.030, 0.42), Vector3(0.372 * sgn, TOP - 0.034, 0.895)]), 0.019, 12)
		k.tube(&"satin", PackedVector3Array([Vector3(0.448 * sgn, 0.70, -0.055), Vector3(0.500 * sgn, 0.665, 0.12), Vector3(0.505 * sgn, 0.655, 0.60), Vector3(0.435 * sgn, 0.72, 0.895)]), 0.018, 12)
		k.tube(&"pad", PackedVector3Array([Vector3(0.379 * sgn, TOP - 0.030, 0.38), Vector3(0.374 * sgn, TOP - 0.033, 0.78)]), 0.030, 10)


# --------------------------------------------------------------------- suspension --

func _link(from: Vector3, wheel: int, at: Vector3, r: float, mat: StringName, steers := false) -> void:
	_tube({"from": from, "wheel": wheel, "at": at, "steers": steers}, r, mat)


func _tube(d: Dictionary, r: float, mat: StringName) -> void:
	var k := kit()
	k.tube(mat, PackedVector3Array([Vector3.ZERO, Vector3(0, 0, -0.5), Vector3(0, 0, -1)]), r, 10)
	d["node"] = mesh(self, k, "Link")
	_links.append(d)


## Tubes between the chassis and the uprights: they are placed again whenever the wheels move.
func _suspension() -> void:
	for side in 2:
		var s := -1.0 if side == 0 else 1.0
		var w := side
		for z: float in [-1.34, -0.90]:                                                 # lower wishbone
			_link(Vector3(0.235 * s, 0.190, z), w, Vector3(-0.055 * s, -0.105, 0), 0.0125, &"satin")
		for z: float in [-1.25, -1.00]:                                                 # upper wishbone
			_link(Vector3(0.250 * s, 0.420, z), w, Vector3(-0.060 * s, 0.105, 0.01), 0.0110, &"satin")
		_link(Vector3(0.230 * s, 0.235, -1.255), w, Vector3(-0.060 * s, -0.050, -0.105), 0.0080, &"alu", true)      # track rod
		_link(Vector3(0.290 * s, 0.505, -1.095), w, Vector3(-0.115 * s, -0.085, 0.005), 0.0130, &"alu")             # damper
		_link(Vector3(0.290 * s, 0.505, -1.095), w, Vector3(-0.115 * s, -0.085, 0.005), 0.0300, &"spring")          # its spring, drawn over the upper part
		w = side + 2
		_link(Vector3(0.480 * s, 0.215, 0.560), w, Vector3(-0.100 * s, -0.060, -0.02), 0.0120, &"satin")           # radius arms
		_link(Vector3(0.480 * s, 0.370, 0.640), w, Vector3(-0.100 * s, 0.070, -0.02), 0.0110, &"satin")
		_link(Vector3(0.120 * s, 0.290, HALF_BASE), w, Vector3(-0.060 * s, 0, 0), 0.0160, &"alu")                   # driveshaft
		_link(Vector3(0.440 * s, 0.600, HALF_BASE + 0.06), w, Vector3(-0.150 * s, -0.050, 0.06), 0.0140, &"alu")    # damper
		_link(Vector3(0.440 * s, 0.600, HALF_BASE + 0.06), w, Vector3(-0.150 * s, -0.050, 0.06), 0.0300, &"spring")
		_tube({"wheel": w, "at": Vector3(-0.080 * s, 0, 0.03), "to_wheel": w, "to_at": Vector3(-0.300 * s, -0.03, 0.17)}, 0.0280, &"satin")
	_tube({"wheel": 2, "at": Vector3(0.300, -0.03, 0.17), "to_wheel": 3, "to_at": Vector3(-0.300, -0.03, 0.17)}, 0.0280, &"satin")   # de Dion tube


## corners: Mx5Car's four wheel nodes, in this node's frame.
func pose(corners: Array[Node3D]) -> void:
	for l in _links:
		var c: Node3D = corners[l.wheel]
		var end: Vector3 = c.position + (c.basis * (l.at as Vector3) if bool(l.get("steers", false)) else l.at as Vector3)
		var start: Vector3 = l.from if l.has("from") else corners[l.to_wheel].position + (l.to_at as Vector3)
		var along := end - start
		var n: MeshInstance3D = l.node
		var length := along.length() * (0.56 if is_equal_approx(n.get_meta("coil", 0.0), 1.0) else 1.0)
		var section: Vector2 = n.get_meta("section", Vector2.ONE)
		var up := Vector3.UP if absf(along.normalized().y) < 0.95 else Vector3.RIGHT
		n.transform = Transform3D(Basis.looking_at(along, up) * Basis.from_scale(Vector3(section.x, section.y, length)), start)


## A spring covers only the upper part of its damper.
func mark_springs() -> void:
	for l in _links:
		var n: MeshInstance3D = l.node
		n.set_meta("coil", 1.0 if n.mesh.surface_get_material(0) == _mats[&"spring"] else 0.0)
