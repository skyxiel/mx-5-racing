extends RefCounted
## Cockpit of the procedural car: dash, binnacle and display, centre stack, door
## cards, seat, pedals and steering wheel. Built by Mx5Car, whose frame it uses
## (X right, Y up, -Z forward). Every size here is ASSUMED (visual only).
##
## Sight lines from the driver's eye (y 1.02, z 0.84) fix the layout. Measured
## below the horizontal: bonnet and scuttle down to 9.5 deg, then the display
## (10 to 17 deg) inside the upper half of the steering wheel, then the hub at
## 20 deg. Nothing on the dash may rise above the 9.3 deg line.

const SEAT_X := -0.36
const FLOOR_Y := 0.20
const DASH_HALF_WIDTH := 0.632
const RIM_R := 0.175                          ## 350 mm wheel (free choice)
const SCREEN := Vector2(0.250, 0.085)
const TO_Z := Basis(Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(-1, 0, 0))   ## lathe axis X -> +Z

var rev_limit_rpm := 7500.0                   ## overwritten from the sim
var tri_count := 0

var _mats := {}
var _wheel: Node3D
var _screen_mat: ShaderMaterial
var _gear: Label3D
var _speed: Label3D
var _unit: Label3D
var _rpm: Label3D


func build(car: Node3D, mats: Dictionary) -> void:
	_mats = mats
	var k := _kit()
	_dash(k)
	_binnacle(k)
	_centre(k)
	for sgn: float in [-1.0, 1.0]:
		_door(k, sgn)
	_seat(k)
	_pedals(k)
	# Interior mirror under the header, above the horizon from the driver's eye.
	k.rbox(&"black", Vector3(0.21, 0.052, 0.022), 0.010, Transform3D(Basis.from_euler(Vector3(0.05, -0.30, 0)), Vector3(0, 1.082, 0.215)))
	k.rbox(&"mirror", Vector3(0.195, 0.040, 0.004), 0.002, Transform3D(Basis.from_euler(Vector3(0.05, -0.30, 0)), Vector3(-0.0035, 1.0815, 0.2262)))
	k.tube(&"black", PackedVector3Array([Vector3(0, 1.13, 0.185), Vector3(0, 1.085, 0.208)]), 0.008, 6)
	_commit(car, k, "Interior")
	_display(car)
	_steering(car)


func apply(s: VehicleState, wheel_angle: float) -> void:
	_wheel.rotation.z = wheel_angle
	_gear.text = "R" if s.gear < 0 else ("N" if s.gear == 0 else str(s.gear))
	_speed.text = str(roundi(_shown_speed(s.speed)))
	_rpm.text = str(roundi(s.engine_rpm / 10.0) * 10)
	_screen_mat.set_shader_parameter(&"revs", s.engine_rpm / rev_limit_rpm)


## km/h, or mph when the player's setting says so (same source as the HUD).
func _shown_speed(mps: float) -> float:
	var game := _wheel.get_node_or_null(^"/root/Game")
	var settings: Variant = game.get(&"settings") if game != null else null
	var mph: bool = settings != null and settings.mph()
	_unit.text = "mph" if mph else "km/h"
	return mps / 0.44704 if mph else mps * 3.6


func _kit() -> CarMeshKit:
	var k := CarMeshKit.new()
	k.materials = _mats
	return k


func _commit(parent: Node3D, k: CarMeshKit, node_name: String) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = k.commit()
	parent.add_child(mi)
	tri_count += k.triangle_count()


# ----------------------------------------------------------------------- dash --

## Lofted across the car from (z, y) profiles: soft top pad, a metal trim line
## and the fascia below it. The rear edge curves back to meet the doors.
func _dash(k: CarMeshKit) -> void:
	var strips := {
		&"pad": [Vector2(-0.300, 0.798), Vector2(-0.20, 0.806), Vector2(-0.08, 0.804), Vector2(0.01, 0.795),
			Vector2(0.055, 0.780), Vector2(0.075, 0.760), Vector2(0.075, 0.742), Vector2(0.060, 0.730)],
		&"alu": [Vector2(0.060, 0.730), Vector2(0.066, 0.727), Vector2(0.066, 0.715), Vector2(0.058, 0.712)],
		&"fascia": [Vector2(0.058, 0.712), Vector2(0.056, 0.66), Vector2(0.045, 0.60), Vector2(0.020, 0.565), Vector2(-0.04, 0.55), Vector2(-0.20, 0.55)],
	}
	for key: StringName in strips:
		var rows := []
		for i in 25:
			var u := lerpf(-1.0, 1.0, i / 24.0)
			var row := PackedVector3Array()
			for p: Vector2 in strips[key]:
				var back := smoothstep(-0.30, 0.05, p.x)   # the scuttle edge stays put
				row.append(Vector3(u * DASH_HALF_WIDTH, p.y, p.x + back * 0.045 * pow(absf(u), 4.0)))
			rows.append(row)
		k.grid(key, rows)
	_vent(k, Vector3(-0.565, 0.668, 0.092), 0.040)
	_vent(k, Vector3(0.565, 0.668, 0.092), 0.040)
	_vent(k, Vector3(-0.062, 0.668, 0.066), 0.036)
	_vent(k, Vector3(0.062, 0.668, 0.066), 0.036)
	# Passenger side: knee panel with a pull handle.
	k.rbox(&"doorcard", Vector3(0.30, 0.085, 0.020), 0.007, Transform3D(Basis.IDENTITY, Vector3(0.305, 0.655, 0.060)))
	k.rbox(&"accent", Vector3(0.30, 0.006, 0.022), 0.002, Transform3D(Basis.IDENTITY, Vector3(0.305, 0.694, 0.0605)), 1)


## Round vent facing the seats: bright ring, dark well, vanes.
func _vent(k: CarMeshKit, at: Vector3, r: float) -> void:
	var xf := Transform3D(TO_Z, at)
	k.lathe(&"alu", PackedVector2Array([Vector2(r + 0.006, -0.02), Vector2(r + 0.006, 0.004), Vector2(r + 0.002, 0.008),
		Vector2(r - 0.004, 0.006), Vector2(r - 0.005, -0.006)]), 24, xf)
	k.lathe(&"black", PackedVector2Array([Vector2(r - 0.004, -0.006), Vector2(0.0, -0.010)]), 24, xf)
	for v in [-0.5, 0.0, 0.5]:
		var half := sqrt(1.0 - v * v) * (r - 0.005)
		k.box(&"fascia", Vector3(half * 2.0, 0.004, 0.010), Transform3D(Basis.from_euler(Vector3(0.4, 0, 0)), at + Vector3(0, v * r, -0.002)))
	k.cylinder(&"alu", 0.007, 0.012, 10, Transform3D(TO_Z, at))


## Hooded pod behind the wheel; the display sits recessed in its mouth.
func _binnacle(k: CarMeshKit) -> void:
	var outer := []
	for r in [[-0.17, 0.60, 0.800], [-0.11, 0.86, 0.852], [-0.04, 0.97, 0.876], [0.04, 1.0, 0.885], [0.088, 1.0, 0.884]]:
		outer.append(_arch_ring(0.158 * r[1], r[2], r[0]))
	k.grid(&"pad", outer)
	var lip := [outer[4], _arch_ring(0.156, 0.8825, 0.094), _arch_ring(0.147, 0.878, 0.092), _arch_ring(0.142, 0.875, 0.055)]
	k.grid(&"fascia", lip)
	# Lower lip closing the pod under the screen.
	k.rbox(&"pad", Vector3(0.312, 0.022, 0.050), 0.009, Transform3D(Basis.IDENTITY, Vector3(SEAT_X, 0.780, 0.068)))
	k.rbox(&"black", Vector3(0.285, 0.104, 0.012), 0.005, Transform3D(Basis.from_euler(Vector3(deg_to_rad(-13.0), 0, 0)), Vector3(SEAT_X, 0.8315, 0.052)))


## Half outline of the pod: straight sides, rounded shoulders, flat top at y_top.
func _arch_ring(hw: float, y_top: float, z: float) -> PackedVector3Array:
	var o := PackedVector3Array()
	var y0 := 0.775
	var r := minf(0.045, (y_top - y0) * 0.9)
	o.append(Vector3(SEAT_X + hw, y0, z))
	for s in 6:
		var a := PI * 0.5 * s / 5.0
		o.append(Vector3(SEAT_X + hw - r + r * cos(a), y_top - r + r * sin(a), z))
	for s in 6:
		var a := PI * 0.5 * (1.0 + s / 5.0)
		o.append(Vector3(SEAT_X - hw + r + r * cos(a), y_top - r + r * sin(a), z))
	o.append(Vector3(SEAT_X - hw, y0, z))
	return o


func _display(car: Node3D) -> void:
	var root := Node3D.new()
	root.name = "DashDisplay"
	root.position = Vector3(SEAT_X, 0.8325, 0.0605)
	root.rotation.x = deg_to_rad(-13.0)
	car.add_child(root)
	var quad := QuadMesh.new()
	quad.size = SCREEN
	_screen_mat = ShaderMaterial.new()
	_screen_mat.shader = preload("res://godot/assets/car/dash_display.gdshader")
	_screen_mat.set_shader_parameter(&"aspect", SCREEN.x / SCREEN.y)
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	mi.material_override = _screen_mat
	root.add_child(mi)
	tri_count += 2
	var white := Color(0.95, 0.97, 1.0)
	var dim := Color(0.55, 0.62, 0.70)
	_gear = _label(root, Vector2(0.0, -0.011), 0.074, Color(1.0, 0.72, 0.12))
	_speed = _label(root, Vector2(-0.078, -0.006), 0.044, white)
	_unit = _label(root, Vector2(-0.078, -0.031), 0.015, dim)
	_rpm = _label(root, Vector2(0.078, -0.006), 0.036, white)
	_label(root, Vector2(0.078, -0.031), 0.015, dim).text = "rpm"


## Text of the given em height [m] on the display.
func _label(root: Node3D, at: Vector2, em: float, c: Color) -> Label3D:
	var l := Label3D.new()
	l.font_size = 96
	l.pixel_size = em / 96.0
	l.modulate = c
	l.outline_size = 0
	l.render_priority = 1   # after the windscreen, which is also transparent
	l.position = Vector3(at.x, at.y, 0.0015)
	root.add_child(l)
	return l


## Centre stack (switches, knobs, guarded main switch), tunnel and gear lever.
func _centre(k: CarMeshKit) -> void:
	var xf := Transform3D(Basis.from_euler(Vector3(deg_to_rad(-14.0), 0, 0)), Vector3(0, 0.535, 0.085))
	k.rbox(&"fascia", Vector3(0.27, 0.19, 0.07), 0.012, xf)
	k.rbox(&"alu", Vector3(0.235, 0.155, 0.006), 0.003, xf * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.034)))
	k.rbox(&"black", Vector3(0.225, 0.145, 0.006), 0.003, xf * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.0355)))
	for i in 5:
		var at := Vector3(-0.084 + 0.042 * i, 0.040, 0.040)
		k.cylinder(&"alu", 0.009, 0.006, 12, xf * Transform3D(TO_Z, at))
		k.tube(&"alu", PackedVector3Array([at, at + Vector3(0, 0.010 if i != 3 else -0.010, 0.020)]), 0.0035, 6, xf)
		k.box([&"green", &"green", &"yellow", &"red", &"blue"][i], Vector3(0.012, 0.004, 0.002), xf * Transform3D(Basis.IDENTITY, at + Vector3(0, -0.020, 0)))
	for x in [-0.078, -0.026]:
		k.cylinder(&"alu", 0.017, 0.016, 20, xf * Transform3D(TO_Z, Vector3(x, -0.030, 0.045)))
		k.box(&"accent", Vector3(0.003, 0.014, 0.002), xf * Transform3D(Basis.IDENTITY, Vector3(x, -0.025, 0.0535)))
	k.rbox(&"red", Vector3(0.034, 0.040, 0.018), 0.005, xf * Transform3D(Basis.IDENTITY, Vector3(0.032, -0.030, 0.046)))
	k.cylinder(&"green", 0.013, 0.014, 16, xf * Transform3D(TO_Z, Vector3(0.084, -0.030, 0.044)))
	# Tunnel, console plate, lever with gaiter.
	k.rbox(&"interior", Vector3(0.26, 0.24, 0.98), 0.035, Transform3D(Basis.IDENTITY, Vector3(0, FLOOR_Y + 0.11, 0.42)), 3)
	k.rbox(&"fascia", Vector3(0.17, 0.012, 0.42), 0.005, Transform3D(Basis.IDENTITY, Vector3(0, FLOOR_Y + 0.232, 0.40)))
	k.lathe(&"suede", PackedVector2Array([Vector2(0.050, 0.0), Vector2(0.040, 0.03), Vector2(0.018, 0.07), Vector2(0.010, 0.085)]), 12,
		Transform3D(Basis(Vector3.UP, Vector3.RIGHT, Vector3.FORWARD), Vector3(0, 0.436, 0.44)))
	k.tube(&"alu", PackedVector3Array([Vector3(0, 0.50, 0.44), Vector3(0, 0.625, 0.455)]), 0.008, 8)
	k.rbox(&"suede", Vector3(0.042, 0.060, 0.042), 0.018, Transform3D(Basis.IDENTITY, Vector3(0, 0.645, 0.457)), 3)
	k.rbox(&"accent", Vector3(0.030, 0.006, 0.030), 0.002, Transform3D(Basis.IDENTITY, Vector3(0, 0.676, 0.457)), 1)


## Door card on the tub wall: roll pad, light insert, pull strap, bin and catch.
func _door(k: CarMeshKit, sgn: float) -> void:
	var m := Transform3D(Basis.from_scale(Vector3(sgn, 1, 1)), Vector3.ZERO)
	k.rbox(&"fascia", Vector3(0.022, 0.46, 0.76), 0.008, m * Transform3D(Basis.IDENTITY, Vector3(0.619, 0.50, 0.42)))
	k.rbox(&"doorcard", Vector3(0.062, 0.056, 0.86), 0.022, m * Transform3D(Basis.from_euler(Vector3(-0.045, 0, 0)), Vector3(0.627, 0.795, 0.42)), 3)
	k.rbox(&"doorcard", Vector3(0.012, 0.17, 0.62), 0.005, m * Transform3D(Basis.IDENTITY, Vector3(0.605, 0.635, 0.42)))
	k.rbox(&"accent", Vector3(0.013, 0.006, 0.62), 0.002, m * Transform3D(Basis.IDENTITY, Vector3(0.6045, 0.545, 0.42)), 1)
	k.tube(&"red", PackedVector3Array([Vector3(0.600, 0.665, 0.29), Vector3(0.578, 0.668, 0.31), Vector3(0.572, 0.668, 0.37),
		Vector3(0.578, 0.668, 0.43), Vector3(0.600, 0.665, 0.45)]), 0.009, 8, m)
	k.rbox(&"alu", Vector3(0.012, 0.030, 0.085), 0.005, m * Transform3D(Basis.IDENTITY, Vector3(0.598, 0.675, 0.19)))
	k.rbox(&"interior", Vector3(0.035, 0.11, 0.42), 0.012, m * Transform3D(Basis.IDENTITY, Vector3(0.600, 0.36, 0.36)))


func _seat(k: CarMeshKit) -> void:
	var sb := Basis.from_euler(Vector3(deg_to_rad(11.0), 0, 0))
	k.rbox(&"seat", Vector3(0.44, 0.10, 0.46), 0.035, Transform3D(Basis.from_euler(Vector3(deg_to_rad(-8.0), 0, 0)), Vector3(SEAT_X, 0.27, 0.62)))
	k.rbox(&"seat", Vector3(0.44, 0.86, 0.07), 0.03, Transform3D(sb, Vector3(SEAT_X, 0.70, 0.99)))
	k.rbox(&"grip", Vector3(0.24, 0.60, 0.02), 0.009, Transform3D(sb, Vector3(SEAT_X, 0.66, 0.948)))
	for sgn: float in [-1.0, 1.0]:
		k.rbox(&"seat", Vector3(0.06, 0.62, 0.20), 0.025, Transform3D(sb, Vector3(SEAT_X + 0.21 * sgn, 0.62, 0.92)))
		k.rbox(&"seat", Vector3(0.06, 0.12, 0.44), 0.025, Transform3D(Basis.IDENTITY, Vector3(SEAT_X + 0.21 * sgn, 0.34, 0.64)))
		k.rbox(&"seat", Vector3(0.05, 0.17, 0.16), 0.02, Transform3D(sb, Vector3(SEAT_X + 0.17 * sgn, 1.03, 0.97)))
		# Harness straps over the seat back.
		k.rbox(&"red", Vector3(0.050, 0.56, 0.006), 0.002, Transform3D(sb, Vector3(SEAT_X + 0.075 * sgn, 0.68, 0.930)), 1)
	# Ballast box in the passenger footwell (Cup car has no passenger seat).
	k.rbox(&"fascia", Vector3(0.34, 0.16, 0.40), 0.012, Transform3D(Basis.IDENTITY, Vector3(0.36, FLOOR_Y + 0.08, 0.55)))


## Clutch, brake, throttle and a footrest.
func _pedals(k: CarMeshKit) -> void:
	for p: Array in [[-0.48, 0.0, 0.09], [-0.37, 0.0, 0.09], [-0.27, -0.02, 0.15]]:
		var xf := Transform3D(Basis.from_euler(Vector3(deg_to_rad(-25.0), 0, 0)), Vector3(p[0], 0.30, -0.18 + p[1]))
		k.rbox(&"alu", Vector3(0.058, p[2], 0.010), 0.004, xf)
		for i in 3:
			k.box(&"black", Vector3(0.044, 0.006, 0.003), xf * Transform3D(Basis.IDENTITY, Vector3(0, (i - 1) * 0.024, 0.006)))
		k.tube(&"rim", PackedVector3Array([Vector3(p[0], 0.33, -0.18 + p[1]), Vector3(p[0], 0.54, -0.14)]), 0.007, 5)
	k.rbox(&"alu", Vector3(0.075, 0.18, 0.010), 0.004, Transform3D(Basis.from_euler(Vector3(deg_to_rad(-35.0), 0, 0)), Vector3(-0.57, 0.30, -0.17)))


# ------------------------------------------------------------- steering wheel --

func _steering(car: Node3D) -> void:
	var pivot := Node3D.new()
	pivot.name = "SteeringColumn"
	pivot.position = Vector3(SEAT_X, 0.78, 0.30)
	pivot.rotation.x = deg_to_rad(-22.0)
	car.add_child(pivot)
	_wheel = Node3D.new()
	_wheel.name = "SteeringWheel"
	pivot.add_child(_wheel)
	var w := _kit()
	w.arc(&"suede", RIM_R, 0.0155, 0.0, TAU, 56, 10)
	w.arc(&"accent", RIM_R, 0.0165, -0.075, 0.075, 4, 10)      # top-centre mark
	for sgn: float in [-1.0, 1.0]:
		w.arc(&"grip", RIM_R, 0.0185, sgn * deg_to_rad(55.0), sgn * deg_to_rad(118.0), 14, 10)
		for a in [54.0, 119.0]:
			w.arc(&"alu", RIM_R, 0.0190, sgn * deg_to_rad(a - 1.0), sgn * deg_to_rad(a + 1.0), 1, 10)
		w.rbox(&"alu", Vector3(0.125, 0.030, 0.005), 0.002, Transform3D(Basis.IDENTITY, Vector3(0.102 * sgn, 0, -0.004)))
		w.rbox(&"grip", Vector3(0.030, 0.012, 0.004), 0.0015, Transform3D(Basis.IDENTITY, Vector3(0.118 * sgn, 0, -0.001)), 1)
		# Shift paddle behind the spoke.
		w.rbox(&"fascia", Vector3(0.046, 0.082, 0.005), 0.002, Transform3D(Basis.from_euler(Vector3(0, 0.15 * sgn, -0.18 * sgn)), Vector3(0.118 * sgn, 0.012, -0.036)))
	w.rbox(&"alu", Vector3(0.032, 0.125, 0.005), 0.002, Transform3D(Basis.IDENTITY, Vector3(0, -0.102, -0.004)))
	# Flat hub plate with buttons.
	w.rbox(&"interior", Vector3(0.158, 0.070, 0.014), 0.006, Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.002)))
	w.cylinder(&"alu", 0.026, 0.006, 24, Transform3D(TO_Z, Vector3(0, 0, 0.011)))
	w.cylinder(&"suede", 0.022, 0.006, 24, Transform3D(TO_Z, Vector3(0, 0, 0.013)))
	var keys := [&"red", &"blue", &"green", &"yellow"]
	for i in 4:
		var at := Vector3(0.056 * (-1.0 if i % 2 == 0 else 1.0), 0.017 if i < 2 else -0.017, 0.011)
		w.cylinder(&"black", 0.0115, 0.005, 16, Transform3D(TO_Z, at))
		w.cylinder(keys[i], 0.0085, 0.010, 16, Transform3D(TO_Z, at))
	_commit(_wheel, w, "Rim")
	# Column and its shroud (do not turn).
	var col := _kit()
	var o := CarMeshKit.rounded_rect(0.045, 0.036, 0.018)
	col.grid(&"interior", [CarMeshKit.ring_at(o, -0.052, 0.75), CarMeshKit.ring_at(o, -0.060, 0.95), CarMeshKit.ring_at(o, -0.16, 1.15), CarMeshKit.ring_at(o, -0.30, 1.35)],
		Transform3D.IDENTITY, true)
	col.cap(&"interior", CarMeshKit.ring_at(o, -0.052, 0.75), Vector3(0, 0, 1))
	col.cylinder(&"alu", 0.022, 0.06, 14, Transform3D(TO_Z, Vector3(0, 0, -0.03)))
	for sgn: float in [-1.0, 1.0]:   # indicator and wiper stalks
		col.tube(&"black", PackedVector3Array([Vector3(0.03 * sgn, -0.012, -0.085), Vector3(0.115 * sgn, -0.030, -0.075)]), 0.006, 6)
	_commit(pivot, col, "Column")
