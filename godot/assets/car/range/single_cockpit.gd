extends RefCounted
## Cockpit of the single-seater: a small wheel with a screen on it (gear, speed, a row of lights for the revs), paddles, a
## moulded seat, belts and two pedals. All sizes ASSUMED (visual). Gear, speed, lights and wheel follow the simulated car.

const LIGHTS := 10
const RIM_R := 0.125
const HUB := Vector3(0, 0.580, -0.165)
const TILT := deg_to_rad(14.0)

static var _made := {}

var rev_limit_rpm := 10200.0

var _b: RangeBody
var _mats := {}
var _wheel: Node3D
var _gear: Label3D
var _speed: Label3D
var _lights: Array[MeshInstance3D] = []


func build(body: RangeBody, mats: Dictionary) -> void:
	_b = body
	_mats = mats
	var pivot := Node3D.new()
	pivot.name = "SteeringColumn"
	pivot.position = HUB
	pivot.rotation.x = -TILT
	body.add_child(pivot)
	_wheel = Node3D.new()
	_wheel.name = "SteeringWheel"
	pivot.add_child(_wheel)
	_add(_wheel, _shared("wheel", _rim), "Rim", 25.0)
	_add(body, _shared("inside", _inside), "Interior", 45.0)
	_gear = _label(Vector3(0, 0.012, 0.0165), 72, Color(1.0, 0.95, 0.85))
	_speed = _label(Vector3(0, -0.022, 0.0165), 26, Color(0.55, 0.85, 1.0))
	var dot := BoxMesh.new()
	dot.size = Vector3(0.0075, 0.005, 0.002)
	for i in LIGHTS:
		var mi := MeshInstance3D.new()
		var mat := StandardMaterial3D.new()
		var c := Color(0.1, 1.0, 0.2) if i < 4 else (Color(1.0, 0.12, 0.05) if i < 8 else Color(0.2, 0.4, 1.0))
		mat.albedo_color = c
		mat.emission_enabled = true
		mat.emission = c
		mat.emission_energy_multiplier = 2.0
		mi.mesh = dot
		mi.material_override = mat
		mi.position = Vector3((i - (LIGHTS - 1) * 0.5) * 0.0105, 0.046, 0.0165)
		mi.visibility_range_end = 6.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		_wheel.add_child(mi)
		_lights.append(mi)


func dress(_parts: Dictionary, _race: bool) -> void:
	pass


func apply(s: VehicleState, wheel_angle: float) -> void:
	_wheel.rotation.z = wheel_angle
	_gear.text = "R" if s.gear < 0 else ("N" if s.gear == 0 else str(s.gear))
	_speed.text = str(roundi(absf(s.speed) * (1.0 / 0.44704 if _wants_mph() else 3.6)))
	var lit := int(clampf((s.engine_rpm / rev_limit_rpm - 0.72) / 0.25, 0.0, 1.0) * LIGHTS)
	for i in LIGHTS:
		_lights[i].visible = i < lit


func driver_fit() -> Dictionary:
	return {"eye": _b.eye(), "closed": false, "hip": Vector3(0, 0.225, 0.060), "lean": 0.34, "wheel": _wheel, "rim_r": RIM_R, "lever": HUB + Vector3(0.10, 0, 0.02), "paddles": true, "elbows": 0.10,
		"pedals": [Vector3(-0.085, 0.290, -0.800), Vector3(-0.060, 0.290, -0.800), Vector3(0.090, 0.290, -0.800)]}


func _wants_mph() -> bool:
	var game := _wheel.get_node_or_null(^"/root/Game") if _wheel.is_inside_tree() else null
	var settings: Variant = game.get(&"settings") if game != null else null
	return settings != null and settings.mph()


func _label(at: Vector3, size: int, c: Color) -> Label3D:
	var l := Label3D.new()
	l.font_size = size
	l.pixel_size = 0.0006
	l.modulate = c
	l.outline_size = 0
	l.position = at
	l.visibility_range_end = 6.0
	_wheel.add_child(l)
	return l


func _shared(what: String, fill: Callable) -> CarMeshKit:
	if not _made.has(what):
		var k := CarMeshKit.new()
		k.materials = _mats
		fill.call(k)
		_made[what] = k
	return _made[what]


func _add(parent: Node3D, k: CarMeshKit, name_: String, reach: float) -> void:
	var mi := k.share(_mats).node(name_)
	mi.visibility_range_end = reach
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	_b.tri_count += k.triangle_count()


## Flat top and bottom, grips at the sides, the screen in the middle.
func _rim(k: CarMeshKit) -> void:
	for sgn: float in [-1.0, 1.0]:
		var grip := PackedVector3Array()
		for i in 13:
			var a := lerpf(-1.0, 1.0, i / 12.0)
			grip.append(Vector3(RIM_R * cos(a) * sgn, RIM_R * sin(a) * 0.86, 0))
		k.tube(&"suede", grip, 0.0155, 9)
		k.rbox(&"carbon", Vector3(0.060, 0.070, 0.004), 0.002, Transform3D(Basis.IDENTITY, Vector3(0.085 * sgn, 0.015, -0.030)), 1)
		for i in 4:
			k.cylinder([&"red", &"blue", &"yellow", &"green"][i if sgn > 0.0 else 3 - i], 0.0065, 0.008, 10, Transform3D(RangeBody.TO_Z, Vector3((0.064 + 0.016 * (i % 2)) * sgn, 0.040 - i * 0.024, 0.013)))
	k.rbox(&"carbon", Vector3(RIM_R * 1.72, 0.150, 0.022), 0.010)
	k.rbox(&"black", Vector3(0.112, 0.088, 0.006), 0.003, Transform3D(Basis.IDENTITY, Vector3(0, 0.012, 0.0115)), 1)
	k.tube(&"black", PackedVector3Array([Vector3(0, 0, -0.02), Vector3(0, 0, -0.30)]), 0.020, 8)


func _inside(k: CarMeshKit) -> void:
	# Seat: one shell from under the knees up to the shoulders, [z, y, half width, side height].
	var pad := []
	for q: Array in [[-0.34, 0.300, 0.165, 0.02], [-0.22, 0.270, 0.180, 0.05], [-0.06, 0.160, 0.190, 0.10], [0.08, 0.135, 0.195, 0.14], [0.17, 0.190, 0.200, 0.15], [0.245, 0.330, 0.215, 0.13], [0.315, 0.480, 0.225, 0.09], [0.365, 0.590, 0.215, 0.04]]:
		var row := PackedVector3Array()
		for u: float in [-1.0, -0.86, -0.55, 0.0, 0.55, 0.86, 1.0]:
			var side := pow(absf(u), 5.0) * float(q[3])
			row.append(Vector3(float(q[2]) * u, float(q[1]) + side * (0.9 if q[0] < 0.12 else 0.45), float(q[0]) - side * (0.0 if q[0] < 0.12 else 0.8)))
		pad.append(row)
	k.grid(&"cloth", pad)
	for sgn: float in [-1.0, 1.0]:
		k.rbox(&"alu", Vector3(0.060, 0.085, 0.010), 0.003, Transform3D(Basis(Vector3.RIGHT, 0.25), Vector3(0.075 * sgn, 0.290, -0.812)), 1)
		k.tube(&"alu", PackedVector3Array([Vector3(0.075 * sgn, 0.250, -0.82), Vector3(0.075 * sgn, 0.130, -0.85)]), 0.007, 6)
	# Small panel under the front edge: switches and the brake balance knob.
	k.rbox(&"carbon", Vector3(0.300, 0.060, 0.012), 0.004, Transform3D(Basis(Vector3.RIGHT, -0.2), Vector3(0, 0.545, -0.325)), 1)
	for i in 5:
		k.cylinder(&"alu", 0.005, 0.018, 8, Transform3D(RangeBody.TO_Z, Vector3((i - 2) * 0.050, 0.545, -0.314)))
