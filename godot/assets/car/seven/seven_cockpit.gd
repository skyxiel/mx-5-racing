extends RefCounted
## The Seven's cockpit: carbon dash with round dials, seats, harnesses, tunnel, pedals and steering wheel. Built by
## SevenBody, whose frame it uses. Every size here is ASSUMED (visual only).
##
## The speedometer, rev counter, shift light, gear lever and steering wheel follow the simulated car. The four small
## dials (oil, water, fuel, battery) are not simulated, so their needles stay at rest.

const X := SevenBody.DRIVER_X
const FLOOR := SevenBody.FLOOR_Y + 0.02
const TO_Z := SevenBody.TO_Z
const DASH_Z := -0.070
const SWEEP := deg_to_rad(270.0)
const RIM_R := 0.133
const GATE := {-1: Vector2(0.035, 0.03), 0: Vector2(0, 0), 1: Vector2(-0.03, -0.03), 2: Vector2(-0.03, 0.03), 3: Vector2(0, -0.03), 4: Vector2(0, 0.03), 5: Vector2(0.03, -0.03), 6: Vector2(0.03, 0.03)}

var rev_limit_rpm := 7600.0: set = _set_limit
var seat: MeshInstance3D

var _body: SevenBody
var _wheel: Node3D
var _rim: MeshInstance3D                 ## the wheel itself, on _wheel
var _passenger: MeshInstance3D
var _lever: Node3D
var _tach: Node3D
var _speedo: Node3D
var _speed_marks: Node3D
var _red_line: MeshInstance3D
var _shift: StandardMaterial3D
var _mph := false
var _top := 260.0


func build(body: SevenBody) -> void:
	_body = body
	var k := body.kit()
	_dash(k)
	_tunnel(k)
	_pedals(k)
	body.mesh(body, k, "Interior")
	_dials()
	_steering()
	_gear_lever()


## Seats, belts and steering wheel as fitted. parts: the garage's {slot: option id}.
func dress(parts: Dictionary) -> void:
	for n: Node in [seat, _passenger, _rim]:
		if n != null:
			n.queue_free()
	var leather := parts.has("driver_seat")
	var six := parts.has("harness")
	var made: Array[MeshInstance3D] = []
	for x: float in [X, -X]:
		var k := _body.kit()
		var p := SevenParts.new(k)
		if leather:
			p.leather_seat(x)
		else:
			_seat(k, x)
		p.harness(x, six, 0.045 if leather else 0.0)
		made.append(_body.mesh(_body, k, "Seat" if x > 0.0 else "PassengerSeat"))
	seat = made[0]
	_passenger = made[1]
	var w := _body.kit()
	if parts.has("steering_wheel"):
		SevenParts.new(w).suede_wheel(RIM_R)
	else:
		_standard_wheel(w)
	_rim = _body.mesh(_wheel, w, "Rim")


func apply(s: VehicleState, wheel_angle: float) -> void:
	_wheel.rotation.z = wheel_angle
	var mph := _wants_mph()
	if mph != _mph:
		_mph = mph
		_mark_speeds()
	var v := absf(s.speed) * (1.0 / 0.44704 if _mph else 3.6)
	_speedo.rotation.z = _angle(v / _top)
	_tach.rotation.z = _angle(s.engine_rpm / 9000.0)
	_shift.emission_energy_multiplier = 1.6 if s.engine_rpm > rev_limit_rpm * 0.955 else 0.0
	var g: Vector2 = GATE.get(clampi(s.gear, -1, 6), Vector2.ZERO)
	_lever.rotation = Vector3(g.y * 6.0, 0, -g.x * 6.0)


## Same source as the HUD.
## See Mx5Car.driver_fit.
func driver_fit() -> Dictionary:
	return {"hip": Vector3(X, 0.315, 0.600), "eye": SevenBody.EYE, "lean": 0.16, "wheel": _wheel, "rim_r": RIM_R,
		"lever": Vector3(0, FLOOR + 0.392, 0.229), "paddles": false, "elbows": 0.08,
		"pedals": [Vector3(X - 0.075, FLOOR + 0.120, -0.412), Vector3(X + 0.005, FLOOR + 0.120, -0.412), Vector3(X + 0.080, FLOOR + 0.120, -0.400)]}


func _wants_mph() -> bool:
	var game := _wheel.get_node_or_null(^"/root/Game") if _wheel.is_inside_tree() else null
	var settings: Variant = game.get(&"settings") if game != null else null
	return settings != null and settings.mph()


static func _angle(share: float) -> float:
	return SWEEP * 0.5 - SWEEP * clampf(share, 0.0, 1.03)


# --------------------------------------------------------------------------- dash --

func _dash(k: CarMeshKit) -> void:
	# Flat carbon panel under the scuttle, with a rolled lower edge.
	var rows := []
	for i in 25:
		var x := lerpf(-0.462, 0.462, i / 24.0)
		var top := SevenBody.top_y(x, SevenBody.SCUTTLE_Z) - 0.006
		rows.append(PackedVector3Array([Vector3(x, top, SevenBody.SCUTTLE_Z), Vector3(x, top - 0.002, DASH_Z - 0.006), Vector3(x, top - 0.010, DASH_Z), Vector3(x, 0.500, DASH_Z), Vector3(x, 0.488, DASH_Z - 0.012), Vector3(x, 0.488, DASH_Z - 0.06)]))
	k.grid(&"carbon", rows)
	var pad := PackedVector3Array()
	for i in 25:
		var x := lerpf(-0.470, 0.470, i / 24.0)
		pad.append(Vector3(x, SevenBody.top_y(x, SevenBody.SCUTTLE_Z) - 0.004, DASH_Z - 0.012))
	k.tube(&"suede", pad, 0.013, 10)
	# Rocker switches in two rows, the start button and the battery key.
	for i in 6:
		var at := Vector3(-0.115 + i * 0.036, 0.555, DASH_Z + 0.004)
		k.rbox(&"satin", Vector3(0.026, 0.040, 0.010), 0.004, Transform3D(Basis.IDENTITY, at))
		k.rbox(&"fascia", Vector3(0.017, 0.028, 0.008), 0.003, Transform3D(Basis.from_euler(Vector3(0.18, 0, 0)), at + Vector3(0, 0, 0.005)), 1)
		k.box([&"green", &"blue", &"yellow", &"red", &"green", &"yellow"][i], Vector3(0.010, 0.003, 0.001), Transform3D(Basis.IDENTITY, at + Vector3(0, 0.026, 0.002)))
	k.lathe(&"lip", PackedVector2Array([Vector2(0.019, 0.0), Vector2(0.019, 0.006), Vector2(0.015, 0.008)]), 20, Transform3D(TO_Z, Vector3(0.405, 0.560, DASH_Z)))
	k.cylinder(&"red", 0.014, 0.012, 18, Transform3D(TO_Z, Vector3(0.405, 0.560, DASH_Z + 0.006)))
	k.cylinder(&"alu", 0.012, 0.012, 14, Transform3D(TO_Z, Vector3(0.405, 0.618, DASH_Z + 0.004)))
	k.rbox(&"satin", Vector3(0.005, 0.026, 0.020), 0.002, Transform3D(Basis.IDENTITY, Vector3(0.405, 0.616, DASH_Z + 0.018)), 1)
	# Passenger's grab bar, side pockets and the harness bar.
	k.tube(&"suede", PackedVector3Array([Vector3(-0.36, 0.618, DASH_Z), Vector3(-0.35, 0.618, DASH_Z + 0.035), Vector3(-0.20, 0.618, DASH_Z + 0.035), Vector3(-0.19, 0.618, DASH_Z)]), 0.010, 10)
	for sgn: float in [-1.0, 1.0]:
		k.rbox(&"suede", Vector3(0.016, 0.16, 0.34), 0.007, Transform3D(Basis.IDENTITY, Vector3(0.452 * sgn, 0.42, 0.20)))
	k.tube(&"satin", PackedVector3Array([Vector3(-0.44, 0.665, 0.870), Vector3(0.44, 0.665, 0.870)]), 0.014, 10)


func _dials() -> void:
	_speed_marks = Node3D.new()
	_body.add_child(_speed_marks)
	var at_t := Vector3(X + 0.060, 0.672, DASH_Z)
	var at_s := Vector3(X - 0.068, 0.672, DASH_Z)
	var k := _body.kit()
	_face(k, at_t, 0.056)
	_face(k, at_s, 0.056)
	for n in 37:
		_tick(k, at_t, 0.056, n / 36.0, n % 4 == 0)
	for d: Array in [[-0.135, 0.690], [-0.060, 0.695], [0.015, 0.697], [-0.210, 0.682]]:
		var c := Vector3(d[0], d[1] - 0.040, DASH_Z)
		_face(k, c, 0.030)
		for n in 9:
			_tick(k, c, 0.030, n / 8.0, n % 4 == 0)
	_body.mesh(_body, k, "Dials")
	for n in 10:
		_number(_body, at_t, 0.036, n / 9.0, str(n), 0.0125)
	_text(_body, at_t + Vector3(0, -0.022, 0.003), "rpm x1000", 0.0065)
	for d: Array in [[-0.135, "OIL"], [-0.060, "WATER"], [0.015, "FUEL"], [-0.210, "VOLT"]]:
		var y: float = {-0.135: 0.690, -0.060: 0.695, 0.015: 0.697, -0.210: 0.682}[d[0]] - 0.040
		_text(_body, Vector3(d[0], y - 0.012, DASH_Z + 0.003), d[1], 0.0065)
		_needle(Vector3(d[0], y, DASH_Z), 0.021).rotation.z = _angle(0.0)
	_tach = _needle(at_t, 0.043)
	_speedo = _needle(at_s, 0.043)
	_set_limit(rev_limit_rpm)
	_speed_marks.position = at_s
	_mark_speeds()
	# Shift light above the rev counter.
	_shift = StandardMaterial3D.new()
	_shift.albedo_color = Color(0.35, 0.02, 0.02)
	_shift.emission_enabled = true
	_shift.emission = Color(1.0, 0.03, 0.01)
	_shift.emission_energy_multiplier = 0.0
	var lamp := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 0.0075
	ball.height = 0.015
	lamp.mesh = ball
	lamp.material_override = _shift
	lamp.position = Vector3(X - 0.004, 0.726, DASH_Z + 0.004)
	_body.add_child(lamp)


## Black face in a bright bezel, a little recessed.
func _face(k: CarMeshKit, at: Vector3, r: float) -> void:
	var xf := Transform3D(TO_Z, at)
	k.lathe(&"lip", PackedVector2Array([Vector2(r + 0.004, 0.0), Vector2(r + 0.004, 0.007), Vector2(r, 0.009), Vector2(r - 0.002, 0.004)]), 36, xf)
	k.lathe(&"gloss", PackedVector2Array([Vector2(r - 0.001, 0.0022), Vector2(0.0, 0.0022)]), 36, xf)


func _tick(k: CarMeshKit, at: Vector3, r: float, share: float, long: bool) -> void:
	var b := Basis(Vector3.BACK, _angle(share))
	var h := r * (0.16 if long else 0.09)
	k.box(&"dial", Vector3(r * (0.035 if long else 0.02), h, 0.0006), Transform3D(b, at + b * Vector3(0, r * 0.93 - h * 0.5, 0.0030)))


func _needle(at: Vector3, length: float) -> Node3D:
	var n := Node3D.new()
	n.position = at + Vector3(0, 0, 0.0055)
	_body.add_child(n)
	var k := _body.kit()
	k.box(&"needle", Vector3(0.0022, length * 1.2, 0.0008), Transform3D(Basis.IDENTITY, Vector3(0, length * 0.40, 0)))
	k.cylinder(&"satin", length * 0.12, 0.003, 14, Transform3D(TO_Z, Vector3.ZERO))
	_body.mesh(n, k, "Needle")
	return n


func _number(parent: Node3D, at: Vector3, r: float, share: float, text: String, em: float) -> void:
	_text(parent, at + Basis(Vector3.BACK, _angle(share)) * Vector3(0, r, 0) + Vector3(0, 0, 0.003), text, em)


func _text(parent: Node3D, at: Vector3, text: String, em: float) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = 64
	l.pixel_size = em / 64.0
	l.outline_size = 0
	l.modulate = Color(0.93, 0.94, 0.92)
	l.position = at
	l.double_sided = false
	parent.add_child(l)


## Speedometer figures in the player's units.
func _mark_speeds() -> void:
	for c in _speed_marks.get_children():
		c.queue_free()
	_top = 160.0 if _mph else 260.0
	var k := _body.kit()
	var steps := 16 if _mph else 13
	for n in steps * 2 + 1:
		_tick(k, Vector3.ZERO, 0.056, n / (steps * 2.0), n % 2 == 0)
	_body.mesh(_speed_marks, k, "Marks")
	for n in steps + 1:
		if n % 2 == 0:
			_number(_speed_marks, Vector3.ZERO, 0.036, n / float(steps), str(roundi(_top * n / steps)), 0.0095)
	_text(_speed_marks, Vector3(0, -0.022, 0.003), "mph" if _mph else "km/h", 0.0075)


func _set_limit(rpm: float) -> void:
	rev_limit_rpm = rpm
	if _tach == null:
		return
	if _red_line != null:
		_red_line.queue_free()
	var k := _body.kit()
	var a0 := -_angle(rpm / 9000.0)
	k.arc(&"red", 0.0495, 0.0016, a0, -_angle(1.0), 12, 6, Transform3D(Basis.IDENTITY, Vector3(X + 0.060, 0.672, DASH_Z + 0.0025)))
	_red_line = _body.mesh(_body, k, "RedLine")


# ------------------------------------------------------- tunnel, seats, pedals, wheel --

func _tunnel(k: CarMeshKit) -> void:
	k.rbox(&"suede", Vector3(0.130, 0.270, 0.96), 0.030, Transform3D(Basis.IDENTITY, Vector3(0, FLOOR + 0.125, 0.37)), 3)
	k.rbox(&"carbon", Vector3(0.105, 0.006, 0.40), 0.002, Transform3D(Basis.IDENTITY, Vector3(0, FLOOR + 0.262, 0.17)), 1)
	k.lathe(&"suede", PackedVector2Array([Vector2(0.040, 0.0), Vector2(0.034, 0.018), Vector2(0.016, 0.045), Vector2(0.010, 0.055)]), 14, Transform3D(Basis(Vector3.UP, Vector3.RIGHT, Vector3.FORWARD), Vector3(0, FLOOR + 0.264, 0.215)))
	# Handbrake on the passenger's side of the tunnel.
	k.tube(&"alu", PackedVector3Array([Vector3(-0.045, FLOOR + 0.262, 0.52), Vector3(-0.045, FLOOR + 0.300, 0.40)]), 0.008, 8)
	k.tube(&"suede", PackedVector3Array([Vector3(-0.045, FLOOR + 0.300, 0.40), Vector3(-0.045, FLOOR + 0.330, 0.30)]), 0.014, 10)
	for sgn: float in [-1.0, 1.0]:
		k.rbox(&"cloth", Vector3(0.30, 0.008, 0.52), 0.003, Transform3D(Basis.IDENTITY, Vector3(X * sgn, FLOOR + 0.004, 0.10)), 1)


## One-piece carbon shell with thin pads.
func _seat(k: CarMeshKit, x: float) -> void:
	var shell := []
	var pad := []
	# Along the seat: from the thigh edge, down into the base, up the back to the shoulders. (z, y, half width, side height)
	var path := [[0.335, 0.262, 0.170, 0.030], [0.40, 0.232, 0.176, 0.060], [0.50, 0.212, 0.180, 0.090], [0.60, 0.206, 0.182, 0.105], [0.675, 0.226, 0.184, 0.110], [0.722, 0.290, 0.186, 0.105],
		[0.750, 0.390, 0.188, 0.090], [0.774, 0.500, 0.190, 0.080], [0.796, 0.610, 0.188, 0.070], [0.814, 0.700, 0.170, 0.050], [0.830, 0.780, 0.120, 0.030], [0.838, 0.830, 0.095, 0.014]]
	for i in path.size():
		var p: Array = path[i]
		var a: Array = path[maxi(i - 1, 0)]
		var b: Array = path[mini(i + 1, path.size() - 1)]
		var along := Vector2(float(b[0]) - float(a[0]), float(b[1]) - float(a[1])).normalized()
		var n := Vector3(0, along.x, -along.y)            # towards the sitter
		var c := Vector3(x, p[1], p[0])
		var hw: float = p[2]
		var h: float = p[3]
		shell.append(PackedVector3Array([c + Vector3(-hw - 0.012, 0, 0) + n * (h - 0.012), c + Vector3(-hw, 0, 0) + n * h, c + Vector3(-hw + 0.004, 0, 0) + n * h * 0.5, c + Vector3(-hw + 0.034, 0, 0), c,
			c + Vector3(hw - 0.034, 0, 0), c + Vector3(hw - 0.004, 0, 0) + n * h * 0.5, c + Vector3(hw, 0, 0) + n * h, c + Vector3(hw + 0.012, 0, 0) + n * (h - 0.012)]))
		if i > 0 and i < path.size() - 1:
			var w := hw - 0.030
			pad.append(PackedVector3Array([c + Vector3(-w, 0, 0) + n * 0.006, c + Vector3(-w + 0.012, 0, 0) + n * 0.022, c + n * 0.026, c + Vector3(w - 0.012, 0, 0) + n * 0.022, c + Vector3(w, 0, 0) + n * 0.006]))
	k.grid(&"carbon", shell)
	k.grid(&"cloth", pad)


func _pedals(k: CarMeshKit) -> void:
	for p: Array in [[X - 0.075, 0.0], [X + 0.005, 0.0], [X + 0.080, 0.012]]:
		var xf := Transform3D(Basis.from_euler(Vector3(deg_to_rad(-20.0), 0, 0)), Vector3(p[0], FLOOR + 0.120, -0.42 + p[1]))
		k.rbox(&"alu", Vector3(0.048, 0.072, 0.008), 0.003, xf)
		for i in 3:
			k.box(&"black", Vector3(0.038, 0.005, 0.003), xf * Transform3D(Basis.IDENTITY, Vector3(0, (i - 1) * 0.020, 0.005)))
		k.tube(&"satin", PackedVector3Array([Vector3(p[0], FLOOR + 0.14, -0.43 + p[1]), Vector3(p[0], FLOOR + 0.33, -0.44)]), 0.007, 6)


func _gear_lever() -> void:
	_lever = Node3D.new()
	_lever.name = "GearLever"
	_lever.position = Vector3(0, FLOOR + 0.270, 0.215)
	_body.add_child(_lever)
	var k := _body.kit()
	k.tube(&"alu", PackedVector3Array([Vector3(0, 0, 0), Vector3(0, 0.105, 0.012)]), 0.0065, 10)
	k.lathe(&"lip", PackedVector2Array([Vector2(0.008, -0.022), Vector2(0.018, -0.012), Vector2(0.023, 0.002), Vector2(0.018, 0.016), Vector2(0.0, 0.022)]), 20, Transform3D(Basis(Vector3.UP, Vector3.RIGHT, Vector3.FORWARD), Vector3(0, 0.122, 0.014)))
	_body.mesh(_lever, k, "Lever")


func _steering() -> void:
	var pivot := Node3D.new()
	pivot.name = "SteeringColumn"
	pivot.position = Vector3(X, 0.578, 0.185)
	pivot.rotation.x = deg_to_rad(-20.0)
	_body.add_child(pivot)
	_wheel = Node3D.new()
	_wheel.name = "SteeringWheel"
	pivot.add_child(_wheel)
	var k := _body.kit()
	k.cylinder(&"alu", 0.030, 0.018, 20, Transform3D(TO_Z, Vector3(0, 0, -0.018)))             # quick release
	k.tube(&"satin", PackedVector3Array([Vector3(0, 0, -0.02), Vector3(0, 0, -0.30)]), 0.016, 12)
	k.rbox(&"satin", Vector3(0.07, 0.05, 0.09), 0.014, Transform3D(Basis.IDENTITY, Vector3(0, -0.005, -0.12)))
	for sgn: float in [-1.0, 1.0]:
		k.tube(&"black", PackedVector3Array([Vector3(0.03 * sgn, 0, -0.12), Vector3(0.095 * sgn, -0.012, -0.105)]), 0.005, 6)
	_body.mesh(pivot, k, "Column")

## Round rim on three flat drilled spokes.
func _standard_wheel(k: CarMeshKit) -> void:
	k.arc(&"suede", RIM_R, 0.0145, 0.0, TAU, 56, 12)
	k.arc(&"accent", RIM_R, 0.0152, -0.070, 0.070, 4, 12)
	for a: float in [90.0, 180.0, 270.0]:                 # three flat drilled spokes
		var b := Basis(Vector3.BACK, deg_to_rad(-a))
		k.rbox(&"satin", Vector3(0.030, 0.095, 0.004), 0.0015, Transform3D(b, b * Vector3(0, 0.078, -0.004)), 1)
		for i in 3:
			k.cylinder(&"alu", 0.0075 - i * 0.001, 0.0048, 14, Transform3D(TO_Z, b * Vector3(0, 0.060 + i * 0.020, -0.004)))
	k.lathe(&"satin", PackedVector2Array([Vector2(0.040, -0.008), Vector2(0.040, 0.004), Vector2(0.034, 0.010), Vector2(0.0, 0.012)]), 28, Transform3D(TO_Z, Vector3.ZERO))
	for i in 6:
		var a := TAU * i / 6.0
		k.cylinder(&"alu", 0.0032, 0.004, 8, Transform3D(TO_Z, Vector3(cos(a) * 0.029, sin(a) * 0.029, 0.011)))
