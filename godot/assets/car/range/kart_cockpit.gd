extends "res://godot/assets/car/range/single_cockpit.gd"
## What the driver of a kart holds: a flat-topped wheel with a small screen (hire kart) or a round one of the published
## 320 mm with a lap timer on it (race kart), the column, and two pedals, one for each foot.

const KART_RIM := 0.145
const KART_HUB := Vector3(0, 0.455, 0.020)
const KART_TILT := deg_to_rad(38.0)


func build(body: RangeBody, mats: Dictionary) -> void:
	_b = body
	_mats = mats
	var hire: bool = (body as KartBody).hire
	var pivot := Node3D.new()
	pivot.name = "SteeringColumn"
	pivot.position = KART_HUB
	pivot.rotation.x = -KART_TILT
	body.add_child(pivot)
	_wheel = Node3D.new()
	_wheel.name = "SteeringWheel"
	pivot.add_child(_wheel)
	_add(_wheel, _shared(body.key + "/wheel", _hire_rim if hire else _round_rim), "Rim", 25.0)
	_add(body, _shared("kart/inside", _pedals), "Interior", 45.0)
	_speed = _label(Vector3(0, 0.020, 0.0215), 44, Color(0.55, 0.95, 1.0))
	_gear = _label(Vector3(0, -0.006, 0.0215), 18, Color(1.0, 0.95, 0.85))


func apply(s: VehicleState, wheel_angle: float) -> void:
	_wheel.rotation.z = wheel_angle
	_speed.text = str(roundi(absf(s.speed) * (1.0 / 0.44704 if _wants_mph() else 3.6)))
	_gear.text = "%d rpm" % (roundi(s.engine_rpm / 50.0) * 50)


func driver_fit() -> Dictionary:
	return {"eye": _b.eye(), "closed": false, "hip": Vector3(0, 0.175, 0.265), "lean": 0.30, "wheel": _wheel, "rim_r": KART_RIM, "lever": KART_HUB + Vector3(0.10, 0, 0.02), "paddles": true, "elbows": 0.45, "left_brake": true, "belts": false,
		"pedals": [Vector3(-0.165, 0.190, -0.600), Vector3(-0.165, 0.190, -0.600), Vector3(0.165, 0.190, -0.600)]}


func _screen(k: CarMeshKit) -> void:
	k.rbox(&"carbon", Vector3(0.120, 0.090, 0.026), 0.010, Transform3D(Basis.IDENTITY, Vector3(0, 0.008, 0.002)))
	k.rbox(&"black", Vector3(0.096, 0.064, 0.006), 0.003, Transform3D(Basis.IDENTITY, Vector3(0, 0.010, 0.0165)), 1)
	k.tube(&"black", PackedVector3Array([Vector3(0, 0, -0.01), Vector3(0, 0, -0.42)]), 0.011, 8)
	for sgn: float in [-1.0, 1.0]:
		k.rbox(&"black", Vector3(KART_RIM - 0.045, 0.030, 0.008), 0.003, Transform3D(Basis.IDENTITY, Vector3((KART_RIM * 0.5 + 0.020) * sgn, 0, -0.004)), 1)


func _round_rim(k: CarMeshKit) -> void:
	k.arc(&"suede", KART_RIM, 0.0145, 0.0, TAU, 32, 8)
	k.rbox(&"black", Vector3(0.030, KART_RIM - 0.030, 0.008), 0.003, Transform3D(Basis.IDENTITY, Vector3(0, -KART_RIM * 0.5 - 0.010, -0.004)), 1)
	_screen(k)


func _hire_rim(k: CarMeshKit) -> void:
	for sgn: float in [-1.0, 1.0]:
		var grip := PackedVector3Array()
		for i in 13:
			var a := lerpf(-1.05, 1.05, i / 12.0)
			grip.append(Vector3(KART_RIM * cos(a) * sgn, KART_RIM * sin(a) * 0.84, 0))
		k.tube(&"suede", grip, 0.0165, 9)
		for i in 2:
			k.cylinder([&"red", &"yellow", &"blue", &"green"][i + (2 if sgn > 0.0 else 0)], 0.007, 0.010, 10, Transform3D(RangeBody.TO_Z, Vector3(0.083 * sgn, 0.024 - 0.034 * i, 0.008)))
	for y: float in [-1.0, 1.0]:
		k.rbox(&"carbon", Vector3(0.160, 0.026, 0.020), 0.009, Transform3D(Basis.IDENTITY, Vector3(0, y * KART_RIM * 0.735, 0)))
	_screen(k)


func _pedals(k: CarMeshKit) -> void:
	for sgn: float in [-1.0, 1.0]:
		k.tube(&"alu", PackedVector3Array([Vector3(0.165 * sgn, 0.065, -0.560), Vector3(0.165 * sgn, 0.150, -0.610), Vector3(0.165 * sgn, 0.230, -0.625)]), 0.008, 7)
		k.tube(&"alu", PackedVector3Array([Vector3(0.120 * sgn, 0.205, -0.620), Vector3(0.210 * sgn, 0.205, -0.620)]), 0.010, 7)
