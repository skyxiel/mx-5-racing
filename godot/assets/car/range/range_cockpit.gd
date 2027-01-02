extends RefCounted
## Cockpit of a RangeBody car: tub, dash with working dials, steering wheel, seats, pedals, lever and, in racing cars, the
## cage. One builder; the car's table says where the driver sits and which kind of cabin it is. All sizes ASSUMED (visual).
## Speedometer, rev counter, gear lever and steering wheel follow the simulated car.

const TO_Z := Basis(Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(-1, 0, 0))
const SWEEP := deg_to_rad(260.0)
const RPM_TOP := {"mini": 8, "gti": 8, "escort": 11, "evo": 9, "s15": 9, "mustang": 8, "gt3": 10, "mx5_na": 8, "mx5_nb": 8, "mx5_nc": 8, "mx5_na94": 8, "mx5_nb01": 8, "mx5_nc09": 8, "mx5_nc13": 8, "s13": 9, "s14": 9, "s14k": 9}
const SPEED_TOP := {"mini": 200, "gti": 240, "escort": 240, "evo": 260, "s15": 260, "mustang": 300, "gt3": 320, "mx5_na": 240, "mx5_nb": 240, "mx5_nc": 240, "mx5_na94": 240, "mx5_nb01": 240, "mx5_nc09": 240, "mx5_nc13": 240, "s13": 260, "s14": 260, "s14k": 260}
const LEAN := 0.24                          ## of the seat back, rearwards [rad]

static var _made := {}

var rev_limit_rpm := 7000.0

var _b: RangeBody
var _mats := {}
var _q := {}                                ## seat table
var _x := 0.0
var _eye := Vector3.ZERO
var _hip := Vector3.ZERO
var _dash_z := 0.0
var _hood := 0.0                            ## top of the dash in front of the driver
var _wheel: Node3D
var _hub := Vector3.ZERO
var _lever: Node3D
var _tach: Node3D
var _speedo: Node3D
var _gear: Label3D
var _seats: Node3D
var _pedals: Array[Vector3] = []


func build(body: RangeBody, mats: Dictionary) -> void:
	_b = body
	_mats = mats
	_q = body.s.seat
	_eye = _q.eye
	_x = _eye.x
	_hip = _eye + Vector3(0, -0.64, -0.10)
	_dash_z = _eye.z - 0.72
	_hood = _eye.y - 0.225
	_hub = Vector3(_x, _eye.y - 0.335, _eye.z - 0.43)
	for p: Array in [[-0.115, 0.0], [0.0, 0.0], [0.115, 0.015]]:
		_pedals.append(Vector3(_x + float(p[0]) * 0.8, float(_q.floor) + 0.135, _hip.z - 0.80 + float(p[1])))
	var inside := _shared("inside", func(k: CarMeshKit) -> void:
		_tub(k)
		_dash(k)
		_console(k)
		_pedal_box(k)
		if bool(_q.get("back", false)):
			_bench(k))
	_add(body, inside, "Interior", 45.0)
	var faces := _shared("dials", _dials, false)
	_add(body, faces, "Dials", 6.0)
	_tach = _needle(_dial_at(0))
	_speedo = _needle(_dial_at(1))
	_steering()
	_gear_stick()
	if _q.kind == "gt":
		_gear = Label3D.new()
		_gear.font_size = 64
		_gear.pixel_size = 0.0008
		_gear.modulate = Color(1.0, 0.75, 0.15)
		_gear.outline_size = 0
		_gear.position = _dial_at(0) + Vector3(0, 0, 0.006)
		_gear.visibility_range_end = 6.0
		body.add_child(_gear)
		_tach.visible = false
		_speedo.visible = false


func dress(parts: Dictionary, race: bool) -> void:
	if _seats != null:
		_seats.queue_free()
	_seats = Node3D.new()
	_b.add_child(_seats)
	_add(_seats, _shared("seats_race" if race else "seats", func(k: CarMeshKit) -> void:
		_seat(k, _x, race)
		if not race:
			_seat(k, -_x, false)
		else:
			_cage(k)), "Seats", 45.0)


func apply(s: VehicleState, wheel_angle: float) -> void:
	_wheel.rotation.z = wheel_angle
	var kmh := absf(s.speed) * 3.6
	_speedo.rotation.z = _angle(kmh / float(SPEED_TOP[_b.key]))
	_tach.rotation.z = _angle(s.engine_rpm / (float(RPM_TOP[_b.key]) * 1000.0))
	if _lever != null:
		var g := clampi(s.gear, -1, 6)
		var side : float = 0.0 if g == 0 else (0.10 if g < 0 else [-0.10, -0.10, 0.0, 0.0, 0.10, 0.10][g - 1])
		_lever.rotation = Vector3(0.0 if g == 0 else (0.16 if g % 2 == 0 or g < 0 else -0.16), 0, -side)
	if _gear != null:
		_gear.text = "R" if s.gear < 0 else ("N" if s.gear == 0 else str(s.gear))


## Where a driver figure goes. Frame of the car.
func driver_fit() -> Dictionary:
	return {"eye": _eye, "closed": not _b.is_open(), "hip": _hip, "lean": LEAN, "wheel": _wheel, "rim_r": float(_q.wheel_r), "lever": _lever_top(), "paddles": _q.kind == "gt", "pedals": _pedals}


func _angle(share: float) -> float:
	return SWEEP * 0.5 - SWEEP * clampf(share, 0.0, 1.02)


func _shared(what: String, fill: Callable, coarser := true) -> CarMeshKit:
	var id := _b.key + "/" + what
	if not _made.has(id):
		var k := CarMeshKit.new()
		k.materials = _mats
		k.coarser = coarser
		fill.call(k)
		if coarser:
			for m: Array in [[&"fascia", &"dash"], [&"doorcard", &"interior"], [&"satin", &"black"], [&"gauge", &"black"], [&"screen", &"black"]]:
				RangeBody._move(k, m[0], m[1])
		_made[id] = k
	return _made[id]


func _add(parent: Node3D, k: CarMeshKit, name_: String, reach := 0.0) -> MeshInstance3D:
	var mi := k.share(_mats).node(name_)
	if reach > 0.0:
		mi.visibility_range_end = reach
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	_b.tri_count += k.triangle_count()
	return mi


# ---------------------------------------------------------------------- tub --

func _wall(z: float) -> float:
	var w := _b.width(z) - _b.tuck(z) - 0.085
	var near := minf(absf(z - _b.half_base()), absf(z + _b.half_base()))
	return lerpf(_b.width(z) - 0.46, w, smoothstep(float(_b.s.arch_rear.r) + 0.02, float(_b.s.arch_rear.r) + 0.10, near))


func _tub(k: CarMeshKit) -> void:
	var fl: float = _q.floor
	var z0 := -_b.half_base() + float(_b.s.arch_front.r) + 0.03
	var z1 := float(_b.s.cab.base.y) - 0.10
	var bench := _hip.z + 0.80
	for sgn: float in [-1.0, 1.0]:
		var rows := []
		for i in 25:
			var z := lerpf(z0, z1, i / 24.0)
			var w := _wall(z)
			var y := _b.belt(z) + 0.012
			var under_dash := z < float(_b.s.cab.base.x) + 0.10
			var f := fl if z < bench else fl + 0.12
			rows.append(PackedVector3Array([Vector3(0, f, z), Vector3(w - 0.03, f, z), Vector3(w, f + 0.03, z), Vector3(w, lerpf(f, y, 0.55), z), Vector3(w + 0.012, lerpf(f, y, 0.62), z), Vector3(w + 0.012, y - 0.05, z),
				Vector3(w + 0.035, y, z), Vector3(w + (0.035 if under_dash else 0.075), y + 0.004, z)]))
		k.grid(&"interior", rows, RangeBody.mirrored(sgn))
		# Armrest and door pull.
		var ax := _wall(_hip.z)
		k.rbox(&"doorcard", Vector3(0.05, 0.045, 0.42), 0.018, Transform3D(Basis.IDENTITY, Vector3((ax - 0.018) * sgn, lerpf(fl, _b.belt(_hip.z), 0.60), _hip.z - 0.16)))
		k.rbox(&"satin", Vector3(0.012, 0.018, 0.10), 0.005, Transform3D(Basis.IDENTITY, Vector3((ax - 0.004) * sgn, lerpf(fl, _b.belt(_hip.z), 0.80), _hip.z - 0.34)))
	for z: float in [z0, z1]:
		var w := _wall(z) + 0.03
		k.grid(&"interior", [PackedVector3Array([Vector3(-w, fl, z), Vector3(w, fl, z)]), PackedVector3Array([Vector3(-w, _b.belt(z), z), Vector3(w, _b.belt(z), z)])])
	# Shelf under the rear window.
	var zs := maxf(bench + 0.10, z1 - 0.55)
	var ws := _wall(z1) + 0.08
	if _b.is_open():                         # the well for the folded top, from edge to edge right behind the seats
		var rows := []
		for i in 9:
			var z := lerpf(_b.half_base() - float(_b.s.arch_rear.r) - 0.12, float(_b.s.cab.base.y), i / 8.0)
			var w := _b.width(z) - _b.tuck(z) - 0.02
			w = minf(w, _b.house(2, 1.0, 0.0).x + 1.6 * maxf(0.0, _b.house(2, 1.0, 0.0).z - z) + 0.01) if z < _b.house(2, 1.0, 0.0).z else _b.house(2, 1.0, 0.0).x * sqrt(maxf(0.0, (float(_b.s.cab.base.y) - z) / float(_b.s.cab.bow.z)))
			rows.append(PackedVector3Array([Vector3(-w, _b.belt(z) - 0.012, z), Vector3(w, _b.belt(z) - 0.012, z)]))
		k.grid(&"carpet", rows)
	else:
		k.grid(&"carpet", [PackedVector3Array([Vector3(-ws, _b.belt(zs) - 0.02, zs), Vector3(ws, _b.belt(zs) - 0.02, zs)]), PackedVector3Array([Vector3(-ws, _b.belt(z1) - 0.005, float(_b.s.cab.base.y) - 0.01), Vector3(ws, _b.belt(z1) - 0.005, float(_b.s.cab.base.y) - 0.01)])])
	k.rbox(&"satin", Vector3(0.20, 0.055, 0.020), 0.012, Transform3D(Basis(Vector3.RIGHT, 0.15), _b.house(0, 0.0, 0.86) + Vector3(0, 0, 0.055)))
	k.rbox(&"mirror", Vector3(0.18, 0.042, 0.004), 0.002, Transform3D(Basis(Vector3.RIGHT, 0.15), _b.house(0, 0.0, 0.86) + Vector3(0, 0, 0.067)), 1)


## Bench in the back.
func _bench(k: CarMeshKit) -> void:
	var z := _hip.z + 0.74
	var w := minf(_wall(z), _wall(z + 0.35)) - 0.03
	var y := float(_q.floor) + 0.22
	var top := minf(_b.belt(z) + 0.02, _eye.y - 0.12)
	k.rbox(&"seat", Vector3(w * 2.0, 0.16, 0.46), 0.05, Transform3D(Basis(Vector3.RIGHT, -0.10), Vector3(0, y, z)))
	for sgn: float in [-1.0, 1.0]:
		k.rbox(&"seat", Vector3(w - 0.02, top - y, 0.13), 0.045, Transform3D(Basis(Vector3.RIGHT, 0.36), Vector3(w * 0.5 * sgn, (y + top) * 0.5 + 0.03, z + 0.28)))


# --------------------------------------------------------------------- dash --

func _dash(k: CarMeshKit) -> void:
	var base: float = _b.s.cab.base.x
	var ys := _b.skin_y(0.0, base) - 0.030
	var w := _wall(_dash_z) + 0.05
	var kind: String = _q.kind
	var low := ys - 0.27
	var flat := kind == "classic" or kind == "rally"
	var rows := []
	for i in 21:
		var x := lerpf(-w, w, i / 20.0)
		var bow := (x / w) * (x / w)
		var z := _dash_z - 0.05 * bow
		var zb := base + float(_b.s.cab.bow.x) * bow + 0.02
		var row := PackedVector3Array([Vector3(x, ys - 0.015 * bow, zb), Vector3(x, ys - 0.004, lerpf(zb, z, 0.5)), Vector3(x, ys - 0.012, z - 0.03), Vector3(x, ys - 0.035, z)])
		if flat:
			row.append_array([Vector3(x, ys - 0.12, z + 0.004), Vector3(x, ys - 0.135, z + 0.04), Vector3(x, ys - 0.155, z + 0.04), Vector3(x, ys - 0.165, z - 0.14)])
		else:
			row.append_array([Vector3(x, ys - 0.11, z + 0.015), Vector3(x, ys - 0.19, z - 0.010), Vector3(x, low, z - 0.07), Vector3(x, low - 0.01, z - 0.18)])
		rows.append(row)
	k.grid(&"dash", rows)
	# Hood over the dials.
	var dial := _dial_at(0).lerp(_dial_at(1), 0.5)
	if kind != "classic":
		var hood := []
		for i in 13:
			var u := lerpf(-1.0, 1.0, i / 12.0)
			var x := _x + u * 0.185
			var y := _hood + 0.012 - 0.045 * pow(absf(u), 3.5)
			hood.append(PackedVector3Array([Vector3(x, minf(y - 0.02, ys - 0.01), _dash_z - 0.16), Vector3(x, y, _dash_z - 0.05), Vector3(x, y, _dash_z + 0.055), Vector3(x, y - 0.010, _dash_z + 0.062), Vector3(x, y - 0.018, _dash_z + 0.04), Vector3(x, y - 0.03, dial.z - 0.004)]))
		k.grid(&"dash", hood)
		k.rbox(&"gauge", Vector3(0.345, 0.150, 0.010), 0.02, Transform3D(Basis.IDENTITY, dial + Vector3(0, -0.004, -0.012)))
		for sgn: float in [-1.0, 1.0]:
			k.rbox(&"dash", Vector3(0.022, 0.165, 0.10), 0.009, Transform3D(Basis.IDENTITY, dial + Vector3(0.182 * sgn, -0.020, 0.012)))
	else:
		k.cylinder(&"dash", 0.092, 0.07, 36, Transform3D(TO_Z, dial + Vector3(-0.0, 0, -0.037)))
	# Vents, centre stack and switches.
	if not flat:
		for x: float in [-w + 0.13, -0.075, 0.075, w - 0.13]:
			if _q.get("vents", "") == "round":    # turning eyeballs
				var vent := Transform3D(TO_Z, Vector3(x, ys - 0.085, _dash_z + 0.014 - 0.05 * pow(x / w, 2.0)))
				k.lathe(&"lip", PackedVector2Array([Vector2(0.041, -0.01), Vector2(0.041, 0.010), Vector2(0.036, 0.012), Vector2(0.035, 0.004)]), 20, vent)
				k.lathe(&"gauge", PackedVector2Array([Vector2(0.036, 0.003), Vector2(0.026, 0.011), Vector2(0.0, 0.013)]), 20, vent)
				continue
			k.rbox(&"gauge", Vector3(0.115, 0.058, 0.012), 0.010, Transform3D(Basis.IDENTITY, Vector3(x, ys - 0.085, _dash_z + 0.014 - 0.05 * pow(x / w, 2.0))))
			for n in 3:
				k.box(&"satin", Vector3(0.105, 0.004, 0.006), Transform3D(Basis(Vector3.RIGHT, 0.5), Vector3(x, ys - 0.100 + n * 0.015, _dash_z + 0.021 - 0.05 * pow(x / w, 2.0))))
		k.rbox(&"fascia", Vector3(0.24, 0.17, 0.05), 0.014, Transform3D(Basis(Vector3.RIGHT, -0.10), Vector3(0, ys - 0.215, _dash_z - 0.012)))
		k.rbox(&"screen", Vector3(0.185, 0.072 if kind != "modern" else 0.10, 0.006), 0.004, Transform3D(Basis(Vector3.RIGHT, -0.10), Vector3(0, ys - 0.180, _dash_z + 0.015)), 1)
		for n in 3:
			k.lathe(&"satin", PackedVector2Array([Vector2(0.021, 0.0), Vector2(0.018, 0.018), Vector2(0.0, 0.019)]), 16, Transform3D(TO_Z, Vector3((n - 1) * 0.066, ys - 0.262, _dash_z + 0.004)))
	else:
		for n in 7:
			k.cylinder(&"satin", 0.004, 0.022, 6, Transform3D(TO_Z, Vector3(-0.09 * signf(_x) + n * 0.03 * -signf(_x) + 0.06 * signf(_x), ys - 0.095, _dash_z + 0.012)))
			k.cylinder(&"lip", 0.008, 0.003, 8, Transform3D(TO_Z, Vector3(-0.09 * signf(_x) + n * 0.03 * -signf(_x) + 0.06 * signf(_x), ys - 0.095, _dash_z + 0.003)))


## Middle of dial 0 (revs) and 1 (speed).
func _dial_at(i: int) -> Vector3:
	var y := _hood - 0.062
	if _q.kind == "classic":                 # one big one in the middle of the car, the rev counter beside the wheel
		return Vector3(_x * 0.50, y + 0.004, _dash_z + 0.030) if i == 0 else Vector3(0.0, y, _dash_z + 0.030)
	return Vector3(_x + (0.075 if i == 0 else -0.075), y, _dash_z + 0.012)


func _dial_r(i: int) -> float:
	return (0.040 if i == 0 else 0.075) if _q.kind == "classic" else 0.054


func _dials(k: CarMeshKit) -> void:
	if _q.kind == "gt":                      # one screen
		var c := _dial_at(0).lerp(_dial_at(1), 0.5)
		k.rbox(&"screen", Vector3(0.24, 0.115, 0.012), 0.006, Transform3D(Basis.IDENTITY, c))
		for n in 10:
			k.box([&"green", &"green", &"green", &"green", &"yellow", &"yellow", &"yellow", &"red", &"red", &"red"][n], Vector3(0.012, 0.006, 0.002), Transform3D(Basis.IDENTITY, c + Vector3(-0.099 + n * 0.022, 0.046, 0.007)))
		for r in 3:
			k.text(&"dial", ["OIL  92", "H2O  84", "FUEL 60"][r], 0.012, Transform3D(Basis.IDENTITY, c + Vector3(-0.075, 0.020 - r * 0.022, 0.0075)))
		return
	for i in 2:
		var at := _dial_at(i)
		var r := _dial_r(i)
		var xf := Transform3D(TO_Z, at)
		k.lathe(&"lip" if _q.kind in ["classic", "rally", "modern"] else &"satin", PackedVector2Array([Vector2(r + 0.004, -0.01), Vector2(r + 0.004, 0.006), Vector2(r, 0.007), Vector2(r - 0.002, 0.002)]), 32, xf)
		k.lathe(&"gauge", PackedVector2Array([Vector2(r - 0.001, 0.0015), Vector2(0.0, 0.0015)]), 32, xf)
		var steps: int = int(RPM_TOP[_b.key]) if i == 0 else int(SPEED_TOP[_b.key]) / 20
		for n in steps * 2 + 1:
			var b := Basis(Vector3.BACK, _angle(n / (steps * 2.0)))
			var h := r * (0.17 if n % 2 == 0 else 0.09)
			k.box(&"dial", Vector3(r * 0.03, h, 0.0005), Transform3D(b, at + b * Vector3(0, r * 0.93 - h * 0.5, 0.0025)))
			if n % 2 == 0 and (i == 0 or n % 4 == 0):
				k.text(&"dial", str(n / 2) if i == 0 else str(n * 10), r * (0.24 if i == 0 else 0.18), Transform3D(Basis.IDENTITY, at + b * Vector3(0, r * 0.63, 0) + Vector3(0, 0, 0.0025)))
		k.text(&"dial", "x1000" if i == 0 else "km/h", r * 0.15, Transform3D(Basis.IDENTITY, at + Vector3(0, -r * 0.36, 0.0025)))
	if _q.kind != "classic":                 # fuel and water, not simulated here: at rest
		for sgn: float in [-1.0, 1.0]:
			var at := _dial_at(0).lerp(_dial_at(1), 0.5) + Vector3(0.150 * sgn, -0.022, 0.0)
			k.lathe(&"satin", PackedVector2Array([Vector2(0.021, 0.0), Vector2(0.021, 0.004), Vector2(0.018, 0.002), Vector2(0.0, 0.002)]), 20, Transform3D(TO_Z, at))
			k.box(&"needle", Vector3(0.0018, 0.016, 0.0006), Transform3D(Basis(Vector3.BACK, 0.5), at + Vector3(-0.002, 0.004, 0.004)))


func _needle(at: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = at + Vector3(0, 0, 0.005)
	_b.add_child(n)
	var r := _dial_r(1 if is_equal_approx(at.x, _dial_at(1).x) else 0)
	var k := CarMeshKit.new()
	k.materials = _mats
	k.box(&"needle", Vector3(0.0024, r * 0.92, 0.0008), Transform3D(Basis.IDENTITY, Vector3(0, r * 0.32, 0)))
	k.cylinder(&"needle", r * 0.11, 0.004, 12, Transform3D(TO_Z, Vector3.ZERO))
	var mi := _add(n, k, "Needle", 6.0)
	mi.name = "Needle"
	return n


# ------------------------------------------------ console, pedals, lever, wheel --

func _lever_base() -> Vector3:
	return Vector3(0.02 * signf(_x), _hip.y + (0.05 if _q.kind != "classic" else -0.16), _hip.z - 0.30)


func _lever_top() -> Vector3:
	return _lever_base() + (Vector3(0, 0.34, 0.04) if _q.kind == "classic" else Vector3(0, 0.15, 0.015))


func _console(k: CarMeshKit) -> void:
	var fl: float = _q.floor
	var h := _lever_base().y - fl
	var l := 0.95
	k.rbox(&"carpet" if _q.kind in ["classic", "rally"] else &"fascia", Vector3(0.17, maxf(h, 0.08), l), 0.035, Transform3D(Basis.IDENTITY, Vector3(0, fl + maxf(h, 0.08) * 0.5 - 0.005, _hip.z - 0.18)))
	if _q.kind != "gt":
		k.lathe(&"leather", PackedVector2Array([Vector2(0.050, -0.006), Vector2(0.040, 0.018), Vector2(0.018, 0.050), Vector2(0.009, 0.062)]), 14, Transform3D(Basis(Vector3.UP, Vector3.RIGHT, Vector3.FORWARD), _lever_base()))
	# Handbrake.
	var hb := Vector3(-0.045 * signf(_x), _lever_base().y + 0.005, _hip.z + 0.02)
	k.tube(&"leather", PackedVector3Array([hb, hb + Vector3(0, 0.030, -0.09), hb + Vector3(0, 0.055, -0.20)]), 0.014, 8)


func _pedal_box(k: CarMeshKit) -> void:
	for i in 3:
		var p := _pedals[i]
		if i == 0 and _q.kind == "gt":
			continue
		k.rbox(&"alu" if _q.kind in ["gt", "rally"] else &"black", Vector3(0.055 if i < 2 else 0.045, 0.070 if i < 2 else 0.115, 0.010), 0.004, Transform3D(Basis(Vector3.RIGHT, -0.35), p))
		k.tube(&"satin", PackedVector3Array([p + Vector3(0, 0.02, -0.01), p + Vector3(0, 0.20, -0.03)]), 0.008, 6)
	k.rbox(&"satin", Vector3(0.07, 0.15, 0.02), 0.006, Transform3D(Basis(Vector3.RIGHT, -0.45), _pedals[0] + Vector3(-0.11, -0.01, -0.02)))


func _gear_stick() -> void:
	if _q.kind == "gt":
		return
	_lever = Node3D.new()
	_lever.name = "GearLever"
	_lever.position = _lever_base()
	_b.add_child(_lever)
	var top := _lever_top() - _lever_base()
	var k := CarMeshKit.new()
	k.materials = _mats
	k.tube(&"alu", PackedVector3Array([Vector3.ZERO, top * 0.5, top]), 0.007, 8)
	k.lathe(&"leather", PackedVector2Array([Vector2(0.009, -0.024), Vector2(0.021, -0.010), Vector2(0.025, 0.006), Vector2(0.019, 0.021), Vector2(0.0, 0.026)]), 18, Transform3D(Basis(Vector3.UP, Vector3.RIGHT, Vector3.FORWARD), top))
	_add(_lever, k, "Lever", 12.0)


func _steering() -> void:
	var pivot := Node3D.new()
	pivot.name = "SteeringColumn"
	pivot.position = _hub
	pivot.rotation.x = -deg_to_rad(float(_q.wheel_tilt))
	_b.add_child(pivot)
	_wheel = Node3D.new()
	_wheel.name = "SteeringWheel"
	pivot.add_child(_wheel)
	var r: float = _q.wheel_r
	var kind: String = _q.kind
	var column := CarMeshKit.new()
	column.materials = _mats
	column.tube(&"satin", PackedVector3Array([Vector3(0, 0, -0.03), Vector3(0, 0, -0.28)]), 0.022, 10)
	if kind != "gt":
		column.rbox(&"fascia", Vector3(0.085, 0.075, 0.17), 0.025, Transform3D(Basis.IDENTITY, Vector3(0, -0.005, -0.145)))
		for sgn: float in [-1.0, 1.0]:
			column.tube(&"black", PackedVector3Array([Vector3(0.04 * sgn, 0.0, -0.085), Vector3(0.155 * sgn, 0.006, -0.070)]), 0.007, 6)
	_add(pivot, column, "Column", 25.0)
	var k := _shared("wheel", func(k: CarMeshKit) -> void:
		if kind == "gt":                       # flat top and bottom with grips
			var path := PackedVector3Array()
			for i in 41:
				var a := TAU * i / 40.0
				path.append(Vector3(r * sin(a) * 1.02, clampf(r * cos(a), -r * 0.72, r * 0.72), 0))
			k.tube(&"suede", path, 0.016, 10)
			k.rbox(&"carbon", Vector3(r * 1.35, r * 0.95, 0.022), 0.010, Transform3D.IDENTITY)
			for i in 8:
				k.cylinder([&"red", &"blue", &"yellow", &"green"][i % 4], 0.009, 0.008, 12, Transform3D(TO_Z, Vector3((-0.075 if i < 4 else 0.075), 0.045 - (i % 4) * 0.028, 0.013)))
			for sgn: float in [-1.0, 1.0]:
				k.rbox(&"carbon", Vector3(0.065, 0.075, 0.004), 0.002, Transform3D(Basis.IDENTITY, Vector3(0.105 * sgn, 0.010, -0.030)), 1)
			return
		k.arc(&"satin" if kind == "classic" else (&"suede" if kind == "rally" else &"leather"), r, 0.0105 if kind == "classic" else 0.0155, 0.0, TAU, 48, 10)
		var spokes: Array = {"classic": [-90.0, 90.0], "rally": [-90.0, 90.0, 180.0], "eighties": [-100.0, 100.0, 180.0], "nineties": [-95.0, 95.0, 180.0], "modern": [-95.0, 95.0, 160.0, -160.0]}[kind]
		for a: float in spokes:
			var b := Basis(Vector3.BACK, -deg_to_rad(a))
			k.rbox(&"alu" if kind in ["classic", "rally"] else &"fascia", Vector3(0.028 if kind != "eighties" else 0.05, r - 0.02, 0.006 if kind in ["classic", "rally"] else 0.018), 0.003, Transform3D(b, b * Vector3(0, r * 0.52, -0.010)))
		var pad := 0.042 if kind in ["classic", "rally"] else 0.075
		k.lathe(&"fascia", PackedVector2Array([Vector2(pad, -0.022), Vector2(pad, -0.004), Vector2(pad * 0.85, 0.010), Vector2(0.0, 0.016)]), 24, Transform3D(TO_Z, Vector3.ZERO)))
	_add(_wheel, k, "Rim", 25.0)


# ---------------------------------------------------------------- seats and cage --

## Seat along a line from the knees over the cushion up the back. The shell hugs a race seat; a road seat is thick.
func _seat(k: CarMeshKit, x: float, race: bool) -> void:
	var y := _hip.y - 0.095
	var z := _hip.z
	# z, y, half width, side height
	var path := [[-0.40, 0.055, 0.20, 0.020], [-0.33, 0.060, 0.225, 0.040], [-0.20, 0.030, 0.232, 0.060], [-0.05, 0.004, 0.235, 0.070], [0.06, 0.006, 0.235, 0.080], [0.115, 0.055, 0.232, 0.090],
		[0.145, 0.150, 0.235, 0.105], [0.175, 0.270, 0.240, 0.105], [0.205, 0.390, 0.238, 0.085], [0.232, 0.500, 0.215, 0.055], [0.250, 0.580, 0.170, 0.030], [0.262, 0.640, 0.125, 0.020], [0.282, 0.735, 0.118, 0.020], [0.292, 0.790, 0.095, 0.008]]
	var pad := []
	var shell := []
	var deep := 0.030 if race else 0.085
	for i in path.size():
		var p: Array = path[i]
		var a: Array = path[maxi(i - 1, 0)]
		var b: Array = path[mini(i + 1, path.size() - 1)]
		var along := Vector2(float(b[0]) - float(a[0]), float(b[1]) - float(a[1])).normalized()
		var n := Vector3(0, along.x, -along.y)
		var c := Vector3(x, y + float(p[1]), z + float(p[0]))
		var hw: float = p[2]
		var h: float = float(p[3]) * (1.25 if race else 0.75)
		pad.append(PackedVector3Array([c + Vector3(-hw, 0, 0) + n * h, c + Vector3(-hw + 0.035, 0, 0) + n * (h + 0.006), c + Vector3(-hw + 0.075, 0, 0) + n * 0.014, c + Vector3(-hw * 0.4, 0, 0) + n * 0.006, c + n * 0.004,
			c + Vector3(hw * 0.4, 0, 0) + n * 0.006, c + Vector3(hw - 0.075, 0, 0) + n * 0.014, c + Vector3(hw - 0.035, 0, 0) + n * (h + 0.006), c + Vector3(hw, 0, 0) + n * h]))
		shell.append(PackedVector3Array([c + Vector3(-hw, 0, 0) + n * h, c + Vector3(-hw - 0.012, 0, 0) + n * (h - 0.03), c + Vector3(-hw * 0.94, 0, 0) - n * deep, c + Vector3(hw * 0.94, 0, 0) - n * deep, c + Vector3(hw + 0.012, 0, 0) + n * (h - 0.03), c + Vector3(hw, 0, 0) + n * h]))
	k.grid(&"cloth" if race else &"seat", pad)
	k.grid(&"carbon" if race else &"doorcard", shell)
	k.rbox(&"satin", Vector3(0.36, 0.05, 0.34), 0.01, Transform3D(Basis.IDENTITY, Vector3(x, (y + float(_q.floor)) * 0.5 - 0.01, z - 0.10)), 1)
	if race:                                   # belts lying on the seat
		for sgn: float in [-1.0, 1.0]:
			var belt := PackedVector3Array()
			for q: Vector2 in [Vector2(0.245, 0.56), Vector2(0.195, 0.52), Vector2(0.150, 0.36), Vector2(0.105, 0.18), Vector2(0.045, 0.075)]:
				belt.append(Vector3(x + (0.085 - 0.06 * inverse_lerp(0.56, 0.075, q.y)) * sgn, y + q.y, z + q.x - 0.03))
			k.sweep(&"red", belt, CarMeshKit.rounded_rect(0.024, 0.002, 0.002, 1), Vector3(0, 0.3, -1))
		k.cylinder(&"alu", 0.026, 0.014, 16, Transform3D(Basis(Vector3.RIGHT, -0.5) * TO_Z, Vector3(x, y + 0.075, z + 0.02)))


func _cage(k: CarMeshKit) -> void:
	const R := 0.020
	var hoop_u := 0.60
	var z_hoop := _hip.z + 0.42
	for i in 20:                               # the share along the roof that stands above the hoop
		if _b.house(1, i / 20.0, 0.9).z >= z_hoop:
			hoop_u = i / 20.0
			break
	var side := func(u: float, v: float, in_: float) -> Vector3:
		var p := _b.house(1, u, v)
		return Vector3(p.x - in_, p.y, p.z)
	var foot := Vector3(_wall(z_hoop) - 0.05, float(_q.floor), z_hoop)
	var head: Vector3 = side.call(hoop_u, 0.95, 0.115)
	head.z = z_hoop
	head.y -= 0.045
	var mid: Vector3 = Vector3(minf(foot.x, _b.width(z_hoop) - _b.tuck(z_hoop) - 0.10), _b.belt(z_hoop), z_hoop)
	var roof_y := head.y + 0.015
	var hoop := PackedVector3Array([foot, mid, head, Vector3(head.x - 0.07, roof_y, z_hoop)])
	for i in range(3, -1, -1):
		hoop.append(Vector3(-hoop[i].x, hoop[i].y, hoop[i].z))
	k.tube(&"cage", hoop, R, 8)
	k.tube(&"cage", PackedVector3Array([Vector3(-foot.x, foot.y + 0.05, z_hoop), Vector3(head.x - 0.03, head.y - 0.03, z_hoop)]), R * 0.9, 8)
	k.tube(&"cage", PackedVector3Array([Vector3(-mid.x, mid.y - 0.16, z_hoop), Vector3(mid.x, mid.y - 0.16, z_hoop)]), R * 0.9, 8)
	var fz := -_b.half_base() + float(_b.s.arch_front.r) + 0.10
	for sgn: float in [-1.0, 1.0]:
		var m := RangeBody.mirrored(sgn)
		var a := PackedVector3Array([Vector3(head.x - 0.01, head.y, z_hoop)])
		for u: float in [0.35, 0.20, 0.08]:
			var p: Vector3 = side.call(u, 0.94, 0.105) - Vector3(0, 0.035, 0)
			if p.z < z_hoop - 0.05:
				a.append(p)
		for v: float in [0.75, 0.45, 0.15]:
			a.append(side.call(0.0, v, 0.040))
		a.append(Vector3(_wall(fz) - 0.03, float(_q.floor) + 0.02, fz))
		k.tube(&"cage", a, R * 0.85, 8, m)
		var door_z := float(_b.s.cab.base.x) + 0.12
		var dx := _wall(_hip.z) - 0.035
		k.tube(&"cage", PackedVector3Array([Vector3(foot.x, foot.y + 0.16, z_hoop), Vector3(dx, foot.y + 0.40, door_z)]), R * 0.9, 8, m)
		k.tube(&"cage", PackedVector3Array([Vector3(mid.x - 0.01, foot.y + 0.42, z_hoop), Vector3(dx, foot.y + 0.14, door_z)]), R * 0.9, 8, m)
		k.tube(&"cage", PackedVector3Array([Vector3(head.x - 0.06, head.y - 0.02, z_hoop), Vector3(_wall(z_hoop + 0.75) - 0.06, float(_q.floor) + 0.22, minf(z_hoop + 0.80, float(_b.s.cab.base.y) - 0.15))]), R * 0.9, 8, m)
	var front: Vector3 = side.call(0.05, 0.955, 0.105) - Vector3(0, 0.03, 0)
	k.tube(&"cage", PackedVector3Array([Vector3(front.x, front.y - 0.01, front.z), Vector3(0, front.y + 0.012, front.z - 0.05), Vector3(-front.x, front.y - 0.01, front.z)]), R * 0.9, 8)
