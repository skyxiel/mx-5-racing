class_name Mx5Car
extends VehicleVisual
## Procedural ND-shape roadster (our own model, no third-party files, no logos).
## Pure display, like VehicleVisual: it copies pose, wheel spin, steering and
## suspension travel from a VehicleState and computes no dynamics.
##
## Frame: X right, Y up, -Z forward; origin = VehicleState.position = ground
## point midway between the axles at the design pose.
##
## Dimension sources (visual only; the physics never reads this file):
##   length 3.915 m        dimensions_mass.length_max        VERIFIED (limit) RR-001
##   wheelbase 2.310 m     dimensions_mass.wheelbase_max     VERIFIED (limit) RR-001
##   track 1.495/1.505 m   dimensions_mass.track_*_max       VERIFIED (limit) RR-001
##   width 1.735 m         dimensions_mass.width_max_outer_rim VERIFIED (limit) RR-001
##   height road 1.234 m   dimensions_mass.height_road (48.6 in, soft top up) VERIFIED RR-005
##   ride height >= 0.102 m dimensions_mass.ride_height_min_dry (4.0 in) VERIFIED (limit) RR-001
##   tyre r 0.305 m, w 0.20 m  tyre.radius_unloaded / tyre.width  ESTIMATED/ASSUMED RR-003
##   rim 17 x 7.5 in       wheels.rim_diameter / rim_width   VERIFIED RR-004
##   rear disc 11 in       brakes.rear_disc_diameter         ASSUMED RR-005; front disc UNKNOWN (G-07): same size drawn
##   steering ratio 15.5   steering.steering_ratio (constant) PUBLISHED road value RR-071, ADR-032
## ASSUMED (visual only, no register entry; proposed in the report): front/rear
## overhang split 0.840/0.765 m, every body section height, windscreen rake,
## seat, dash, cage and mirror positions. Shapes are ours, judged by eye.
## When the sim is present, configure_from_sim() moves the wheels to the sim's
## own corner points, so drawn and simulated wheels coincide.

const LENGTH := 3.915
const FRONT_OVERHANG := 0.840                ## ASSUMED (visual)
const Z_NOSE := -WHEELBASE * 0.5 - FRONT_OVERHANG
const Z_TAIL := Z_NOSE + LENGTH
const RIM_RADIUS := 17.0 * 0.0254 * 0.5      ## 0.216 m
const RIM_WIDTH := 7.5 * 0.0254              ## 0.191 m
const DISC_RADIUS := 11.0 * 0.0254 * 0.5     ## 0.140 m (rear ASSUMED, front UNKNOWN)
const ARCH_GAP := 0.045                      ## ASSUMED: tyre to arch lip
const COCKPIT_Z := Vector2(-0.30, 1.05)      ## ASSUMED: windscreen base .. rear bulkhead
const COCKPIT_HALF_WIDTH := 0.655            ## ASSUMED
const FLOOR_Y := 0.20                        ## ASSUMED
const SEAT_X := -0.36                        ## ASSUMED: left-hand drive, seat centreline

## Driver's eye point [m], body frame. ESTIMATED: hip point (x -0.36, y 0.36,
## z 0.72; seat on a 0.20 m floor) + 0.66 m sitting eye height above the hip
## point for a ~50th-percentile male, torso reclined ~10 deg (common SAE J826 /
## anthropometric figure, not measured in this car). Check against the owner's
## photos when the blueprint arrives; adjustable per driver later (PB stage 2).
const EYE_ESTIMATED := Vector3(SEAT_X, 1.02, 0.84)
## Bonnet camera mount: on the bonnet centreline just ahead of the windscreen.
const BONNET_MOUNT := Vector3(0.0, 0.93, -0.45)

const LIVERY_NUMBER := "42"

var driver_eye := EYE_ESTIMATED
var bonnet_eye := BONNET_MOUNT
var wheel_radius := WHEEL_RADIUS
## Steering-wheel angle / road-wheel angle (overwritten from the sim).
var steering_ratio := 15.5
var tri_count := 0

var _corner_base: Array[Vector3] = []
var _steer_wheel: Node3D
var _dash_label: Label3D
var _tail_mat: StandardMaterial3D
var _mats := {}


func _ready() -> void:
	_make_materials()
	_build_mx5_body()
	_build_interior()
	var x := [-FRONT_HALF_TRACK, FRONT_HALF_TRACK, -REAR_HALF_TRACK, REAR_HALF_TRACK]
	var z := [FRONT_AXLE_Z, FRONT_AXLE_Z, REAR_AXLE_Z, REAR_AXLE_Z]
	for i in VehicleState.WHEEL_COUNT:
		_corner_base.append(Vector3(x[i], 0.0, z[i]))
		_build_mx5_wheel(i)
	_place_wheels_static()


## Take wheel positions, tyre radius and steering ratio from the running sim
## (SimVehicleAdapter), so the drawn wheels sit on the simulated ones.
func configure_from_sim(sim: Node) -> void:
	var c: Array = sim.CornerPointsVisual()
	for i in VehicleState.WHEEL_COUNT:
		_corner_base[i] = c[i]
	wheel_radius = sim.UnloadedRadiusM
	steering_ratio = sim.SteeringRatio
	_place_wheels_static()


func apply_state(s: VehicleState) -> void:
	global_transform = Transform3D(Basis(s.orientation), s.position)
	for i in VehicleState.WHEEL_COUNT:
		var c := _corner[i]
		# Compression (positive travel) raises the wheel relative to the body.
		c.position = _corner_base[i] + Vector3(0.0, wheel_radius + s.suspension_travel[i], 0.0)
		c.rotation.y = s.steering_angle if i < 2 else 0.0
		# Forward rolling (-Z) is a negative rotation about +X.
		_spin[i].rotation.x = -fmod(s.wheel_spin_angle[i], TAU)
	# Steering wheel turns anticlockwise (seen by the driver) for a left turn.
	_steer_wheel.rotation.z = s.steering_angle * steering_ratio
	var g := "R" if s.gear < 0 else ("N" if s.gear == 0 else str(s.gear))
	_dash_label.text = "%s  %d" % [g, roundi(s.speed * 3.6)]


## Brake lights from the brake input (0..1).
func set_brake(b: float) -> void:
	_tail_mat.emission_energy_multiplier = 0.6 + 3.0 * clampf(b * 4.0, 0.0, 1.0)


func wheel_centre_global(i: int) -> Vector3:
	return _corner[i].global_position


func _place_wheels_static() -> void:
	for i in _corner.size():
		_corner[i].position = _corner_base[i] + Vector3(0.0, wheel_radius, 0.0)


# ------------------------------------------------------------------ materials --

func _make_materials() -> void:
	var body := ShaderMaterial.new()
	body.shader = preload("res://godot/assets/car/livery.gdshader")
	_mats[&"body"] = body
	_mats[&"black"] = _mat(Color(0.03, 0.03, 0.035), 0.5)
	_mats[&"under"] = _mat(Color(0.06, 0.06, 0.065), 0.9)
	_mats[&"interior"] = _mat(Color(0.12, 0.12, 0.13), 0.85)
	_mats[&"seat"] = _mat(Color(0.05, 0.06, 0.09), 0.9)
	_mats[&"cage"] = _mat(Color(0.55, 0.57, 0.6), 0.45, 0.6)
	_mats[&"tyre"] = _mat(Color(0.045, 0.045, 0.05), 0.92)
	_mats[&"rim"] = _mat(Color(0.42, 0.43, 0.45), 0.3, 0.85)
	_mats[&"disc"] = _mat(Color(0.42, 0.42, 0.43), 0.5, 0.9)
	_mats[&"caliper"] = _mat(Color(0.72, 0.08, 0.06), 0.4)
	_mats[&"caliper_rear"] = _mat(Color(0.2, 0.2, 0.22), 0.6, 0.5)
	_mats[&"mirror"] = _mat(Color(0.8, 0.85, 0.9), 0.02, 1.0)
	var glass := _mat(Color(0.55, 0.65, 0.7, 0.18), 0.05)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.metallic_specular = 0.9
	_mats[&"glass"] = glass
	var head := _mat(Color(0.9, 0.93, 1.0), 0.1)
	head.emission_enabled = true
	head.emission = Color(0.85, 0.9, 1.0)
	head.emission_energy_multiplier = 1.5
	_mats[&"head"] = head
	_tail_mat = _mat(Color(0.5, 0.02, 0.02), 0.2)
	_tail_mat.emission_enabled = true
	_tail_mat.emission = Color(1.0, 0.05, 0.03)
	_tail_mat.emission_energy_multiplier = 0.6
	_mats[&"tail"] = _tail_mat


func _mat(c: Color, rough: float, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _kit() -> CarMeshKit:
	var k := CarMeshKit.new()
	k.materials = _mats
	return k


func _add_mesh(parent: Node3D, k: CarMeshKit, node_name: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = k.commit()
	parent.add_child(mi)
	tri_count += k.triangle_count()
	return mi


# ----------------------------------------------------------------------- body --

## Cubic Hermite through (z, value) keys with finite-difference tangents (C1, smooth).
static func _curve(keys: Array, z: float) -> float:
	var n := keys.size()
	if z <= keys[0][0]:
		return keys[0][1]
	if z >= keys[n - 1][0]:
		return keys[n - 1][1]
	var k := 1
	while z > keys[k][0]:
		k += 1
	var z0: float = keys[k - 1][0]
	var z1: float = keys[k][0]
	var v0: float = keys[k - 1][1]
	var v1: float = keys[k][1]
	var h := z1 - z0
	var m0: float = (v1 - v0) / h if k - 1 == 0 else (v1 - keys[k - 2][1]) / (z1 - keys[k - 2][0])
	var m1: float = (v1 - v0) / h if k == n - 1 else (keys[k + 1][1] - v0) / (keys[k + 1][0] - z0)
	var t := (z - z0) / h
	var t2 := t * t
	var t3 := t2 * t
	return (2 * t3 - 3 * t2 + 1) * v0 + (t3 - 2 * t2 + t) * h * m0 + (-2 * t3 + 3 * t2) * v1 + (t3 - t2) * h * m1


# Plan and section keys (z [m], value [m]); ASSUMED shapes, judged by eye.
const KEY_W := [[-1.995, 0.60], [-1.96, 0.74], [-1.88, 0.815], [-1.70, 0.855], [-1.30, 0.8675],
	[-1.00, 0.866], [-0.70, 0.852], [-0.30, 0.835], [0.25, 0.832], [0.70, 0.848], [1.10, 0.8675],
	[1.40, 0.858], [1.65, 0.825], [1.80, 0.77], [1.88, 0.70], [1.92, 0.60]]
const KEY_SHOULDER := [[-1.995, 0.47], [-1.95, 0.56], [-1.85, 0.63], [-1.60, 0.71], [-1.25, 0.775],
	[-1.00, 0.775], [-0.70, 0.765], [-0.30, 0.79], [0.30, 0.81], [0.90, 0.845], [1.30, 0.865],
	[1.60, 0.855], [1.78, 0.83], [1.88, 0.78], [1.92, 0.70]]
const KEY_TOP := [[-1.995, 0.45], [-1.95, 0.54], [-1.85, 0.60], [-1.60, 0.655], [-1.25, 0.70],
	[-0.90, 0.745], [-0.55, 0.785], [-0.30, 0.815], [0.30, 0.83], [1.10, 0.86], [1.50, 0.875],
	[1.70, 0.86], [1.84, 0.82], [1.92, 0.70]]
const KEY_BOTTOM := [[-1.995, 0.30], [-1.95, 0.17], [-1.88, 0.12], [-1.60, 0.11], [1.60, 0.11],
	[1.80, 0.17], [1.92, 0.30]]


## Arch height at z (or -1 when z is not over a wheel), and the liner x.
func _arch(z: float) -> Vector2:
	var ra := WHEEL_RADIUS + ARCH_GAP
	for axle in [FRONT_AXLE_Z, REAR_AXLE_Z]:
		var dz: float = z - axle
		if absf(dz) < ra:
			var half_track := FRONT_HALF_TRACK if axle < 0.0 else REAR_HALF_TRACK
			return Vector2(WHEEL_RADIUS + sqrt(ra * ra - dz * dz), half_track - WHEEL_WIDTH * 0.5 - 0.04)
	return Vector2(-1.0, 0.0)


## Right-half section at z: [bottom strip, side+top strip, cockpit tub] as Vector2 (x, y).
func _section(z: float) -> Array:
	var w := _curve(KEY_W, z)
	var ys := _curve(KEY_SHOULDER, z)
	var yt := _curve(KEY_TOP, z)
	var yb := _curve(KEY_BOTTOM, z)
	var a := _arch(z)
	var bottom: PackedVector2Array
	var s0: Vector2
	var s1y: float
	if a.x > 0.0:
		bottom = PackedVector2Array([Vector2(0, yb), Vector2(a.y, yb), Vector2(a.y, a.x), Vector2(0.985 * w, a.x)])
		s1y = maxf(yb + 0.55 * (ys - yb), a.x + 0.02)
	else:
		bottom = PackedVector2Array([Vector2(0, yb), Vector2(0.80 * w, yb), Vector2(0.95 * w, yb + 0.05),
			Vector2(w, yb + 0.25 * (ys - yb))])
		s1y = yb + 0.55 * (ys - yb)
	s0 = bottom[3]
	var top := PackedVector2Array([s0, Vector2(w, s1y), Vector2(0.975 * w, ys - 0.035), Vector2(0.925 * w, ys),
		Vector2(0.75 * w, lerpf(ys, yt, 0.55)), Vector2(0.50 * w, lerpf(ys, yt, 0.85)), Vector2(0.25 * w, yt), Vector2(0, yt)])
	var cockpit := z > COCKPIT_Z.x and z < COCKPIT_Z.y
	var tub: PackedVector2Array
	if cockpit:
		var cw := COCKPIT_HALF_WIDTH
		var y_cw := yt
		for i in range(3, top.size() - 1):
			if top[i].x >= cw and top[i + 1].x <= cw:
				y_cw = lerpf(top[i].y, top[i + 1].y, (top[i].x - cw) / (top[i].x - top[i + 1].x))
				break
		for i in range(4, top.size()):
			if top[i].x < cw:
				top[i] = Vector2(cw, y_cw)
		var floor_y := FLOOR_Y if a.x < 0.0 else maxf(FLOOR_Y, a.x + 0.02)
		tub = PackedVector2Array([Vector2(cw, y_cw), Vector2(cw - 0.025, y_cw - 0.02), Vector2(cw - 0.03, floor_y), Vector2(0, floor_y)])
	else:
		tub = PackedVector2Array([Vector2(0, yt), Vector2(0, yt), Vector2(0, yt), Vector2(0, yt)])
	return [bottom, top, tub]


func _body_stations() -> PackedFloat32Array:
	var zs := PackedFloat32Array()
	var n := 110
	for i in n + 1:
		zs.append(lerpf(Z_NOSE, Z_TAIL, float(i) / n))
	# Crisp edges at the arch ends and the cockpit opening.
	var ra := WHEEL_RADIUS + ARCH_GAP
	for e in [FRONT_AXLE_Z - ra, FRONT_AXLE_Z + ra, REAR_AXLE_Z - ra, REAR_AXLE_Z + ra, COCKPIT_Z.x, COCKPIT_Z.y]:
		zs.append(e - 0.0015)
		zs.append(e + 0.0015)
	zs.sort()
	return zs


func _build_mx5_body() -> void:
	var k := _kit()
	var zs := _body_stations()
	var strips := [[], [], []]
	var keys := [&"under", &"body", &"interior"]
	var end_rings := []
	for z in zs:
		var sec := _section(z)
		for s in 3:
			var row := PackedVector3Array()
			for p: Vector2 in sec[s]:
				row.append(Vector3(p.x, p.y, z))
			strips[s].append(row)
		if z == zs[0] or z == zs[zs.size() - 1]:
			end_rings.append(sec)
	var mirror := Transform3D(Basis.from_scale(Vector3(-1, 1, 1)), Vector3.ZERO)
	for s in 3:
		k.grid(keys[s], strips[s])
		k.grid(keys[s], strips[s], mirror)
	# Nose and tail caps: closed outline of the end sections.
	for e in 2:
		var sec: Array = end_rings[e]
		var z: float = zs[0] if e == 0 else zs[zs.size() - 1]
		var ring := PackedVector3Array()
		var half := PackedVector2Array()
		half.append_array(sec[0])
		for i in range(1, (sec[1] as PackedVector2Array).size()):
			half.append(sec[1][i])
		for p in half:
			ring.append(Vector3(p.x, p.y, z))
		for i in range(half.size() - 2, 0, -1):
			ring.append(Vector3(-half[i].x, half[i].y, z))
		k.cap(&"body", ring, Vector3(0, 0, -1.0 if e == 0 else 1.0))
	_build_arch_liners(k)
	_build_screen_and_trim(k)
	_add_mesh(self, k, "Body")
	_add_numbers()


## Dark half-cylinders over each wheel and a flat inner wall, so the open arches
## show a wheel well instead of the hollow body.
func _build_arch_liners(k: CarMeshKit) -> void:
	var ra := WHEEL_RADIUS + ARCH_GAP - 0.005
	for i in 4:
		var axle := FRONT_AXLE_Z if i < 2 else REAR_AXLE_Z
		var ht := FRONT_HALF_TRACK if i < 2 else REAR_HALF_TRACK
		var sgn := -1.0 if i % 2 == 0 else 1.0
		var x_in := ht - WHEEL_WIDTH * 0.5 - 0.04
		var x_out := 0.86
		var xf := Transform3D(Basis.IDENTITY, Vector3(0, WHEEL_RADIUS, axle))
		if sgn < 0.0:
			xf = Transform3D(Basis.from_scale(Vector3(-1, 1, 1)), Vector3.ZERO) * xf
		# Angle from +Y towards +Z: -90..90 deg covers the top half.
		k.lathe(&"under", PackedVector2Array([Vector2(ra, x_in), Vector2(ra, x_out)]), 16, xf, -PI * 0.5, PI * 0.5)
		k.lathe(&"under", PackedVector2Array([Vector2(0.0, x_in), Vector2(ra, x_in)]), 16, xf, -PI * 0.5, PI * 0.5)


func _build_screen_and_trim(k: CarMeshKit) -> void:
	# Windscreen: base z -0.30 y 0.835, top z 0.18 y 1.13 (ASSUMED rake ~31 deg).
	var base := PackedVector3Array()
	var topr := PackedVector3Array()
	var cols := 10
	for c in cols + 1:
		var u := lerpf(-1.0, 1.0, float(c) / cols)
		base.append(Vector3(u * 0.70, 0.835, -0.30 + 0.07 * u * u))
		topr.append(Vector3(u * 0.62, 1.13, 0.18 + 0.06 * u * u))
	k.grid(&"glass", [base, topr])
	# Frame: A-pillars and header (black), part of the cage in the Cup car.
	var frame := PackedVector3Array()
	for p in [base[0], topr[0]]:
		frame.append(p)
	for c in range(1, cols):
		frame.append(topr[c])
	frame.append(topr[cols])
	frame.append(base[cols])
	k.tube(&"black", frame, 0.022, 8)
	# Cowl strip under the screen.
	k.tube(&"black", base, 0.018, 6)
	# Grille, headlights, tail lights, exhausts, mirrors, roll cage.
	k.box(&"black", Vector3(0.80, 0.17, 0.06), Transform3D(Basis.IDENTITY, Vector3(0, 0.31, Z_NOSE + 0.02)))
	for sgn in [-1.0, 1.0]:
		var hb := Basis.from_euler(Vector3(deg_to_rad(-18.0), deg_to_rad(-22.0 * sgn), 0.0))
		k.box(&"head", Vector3(0.26, 0.045, 0.16), Transform3D(hb, Vector3(0.54 * sgn, 0.57, -1.84)))
		k.box(&"tail", Vector3(0.26, 0.075, 0.03), Transform3D(Basis.IDENTITY, Vector3(0.40 * sgn, 0.60, Z_TAIL)))
		k.cylinder(&"rim", 0.035, 0.12, 12, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0.22 * sgn, 0.20, Z_TAIL - 0.03)))
		# Mirror: stalk, housing, glass facing the driver.
		k.tube(&"black", PackedVector3Array([Vector3(0.80 * sgn, 0.83, -0.20), Vector3(0.90 * sgn, 0.90, -0.19)]), 0.012, 6)
		k.box(&"black", Vector3(0.15, 0.085, 0.06), Transform3D(Basis.IDENTITY, Vector3(0.95 * sgn, 0.92, -0.20)))
		k.box(&"mirror", Vector3(0.13, 0.07, 0.005), Transform3D(Basis.IDENTITY, Vector3(0.95 * sgn, 0.92, -0.168)))
	# Roll cage: main hoop behind the seats, back stays, diagonal, door bars (tube r 22 mm ASSUMED).
	var hz := 1.02
	var hoop := PackedVector3Array([Vector3(-0.60, FLOOR_Y, hz), Vector3(-0.60, 1.02, hz), Vector3(-0.57, 1.14, hz),
		Vector3(-0.48, 1.205, hz), Vector3(-0.36, 1.22, hz), Vector3(0.36, 1.22, hz), Vector3(0.48, 1.205, hz),
		Vector3(0.57, 1.14, hz), Vector3(0.60, 1.02, hz), Vector3(0.60, FLOOR_Y, hz)])
	k.tube(&"cage", hoop, 0.022, 10)
	for sgn in [-1.0, 1.0]:
		k.tube(&"cage", PackedVector3Array([Vector3(0.45 * sgn, 1.21, hz), Vector3(0.45 * sgn, 0.87, 1.55)]), 0.02, 8)
		k.tube(&"cage", PackedVector3Array([Vector3(0.60 * sgn, 0.52, hz), Vector3(0.62 * sgn, 0.55, 0.35),
			Vector3(0.63 * sgn, 0.50, -0.25)]), 0.02, 8)
	k.tube(&"cage", PackedVector3Array([Vector3(0.60, 0.30, hz), Vector3(-0.40, 1.21, hz)]), 0.02, 8)


func _add_numbers() -> void:
	var spots := [
		[Vector3(0.842, 0.50, 0.30), Vector3(0, PI * 0.5, 0)],
		[Vector3(-0.842, 0.50, 0.30), Vector3(0, -PI * 0.5, 0)],
		[Vector3(0, _curve(KEY_TOP, -1.50) + 0.004, -1.50), Vector3(-PI * 0.5 - 0.17, 0, 0)],
	]
	for s in spots:
		var disc := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.17
		cm.bottom_radius = 0.17
		cm.height = 0.004
		cm.radial_segments = 32
		disc.mesh = cm
		disc.material_override = _mat(Color(0.97, 0.97, 0.97), 0.4)
		disc.position = s[0]
		disc.rotation = s[1]
		disc.rotate_object_local(Vector3.RIGHT, PI * 0.5)   # cylinder axis Y -> label normal
		add_child(disc)
		var l := Label3D.new()
		l.text = LIVERY_NUMBER
		l.font_size = 150
		l.outline_size = 0
		l.pixel_size = 0.0016
		l.modulate = Color(0.05, 0.05, 0.05)
		l.position = s[0] + Basis.from_euler(s[1]) * Vector3(0, 0, 0.004)
		l.rotation = s[1]
		l.double_sided = false
		add_child(l)


# ------------------------------------------------------------------- interior --

func _build_interior() -> void:
	var k := _kit()
	# Dash and binnacle.
	k.box(&"black", Vector3(1.24, 0.26, 0.42), Transform3D(Basis.IDENTITY, Vector3(0, 0.63, -0.09)))
	k.box(&"black", Vector3(0.30, 0.07, 0.16), Transform3D(Basis.from_euler(Vector3(0.15, 0, 0)), Vector3(SEAT_X, 0.795, 0.05)))
	k.box(&"interior", Vector3(0.28, 0.12, 0.01), Transform3D(Basis.IDENTITY, Vector3(SEAT_X, 0.715, 0.125)))
	# Transmission tunnel and gear lever.
	k.box(&"interior", Vector3(0.26, 0.22, 1.00), Transform3D(Basis.IDENTITY, Vector3(0, FLOOR_Y + 0.11, 0.35)))
	k.tube(&"black", PackedVector3Array([Vector3(0, 0.42, 0.50), Vector3(0, 0.60, 0.53)]), 0.009, 6)
	k.lathe(&"rim", PackedVector2Array([Vector2(0, -0.025), Vector2(0.022, -0.015), Vector2(0.025, 0), Vector2(0.022, 0.015), Vector2(0, 0.025)]),
		12, Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(0, 0.62, 0.535)))
	# Race seat (bucket): cushion, back, bolsters, head wings.
	var sb := Basis.from_euler(Vector3(deg_to_rad(11.0), 0, 0))
	k.box(&"seat", Vector3(0.44, 0.10, 0.46), Transform3D(Basis.from_euler(Vector3(deg_to_rad(-8.0), 0, 0)), Vector3(SEAT_X, 0.27, 0.62)))
	k.box(&"seat", Vector3(0.46, 0.86, 0.07), Transform3D(sb, Vector3(SEAT_X, 0.70, 0.99)))
	for sgn in [-1.0, 1.0]:
		k.box(&"seat", Vector3(0.06, 0.62, 0.20), Transform3D(sb, Vector3(SEAT_X + 0.22 * sgn, 0.62, 0.92)))
		k.box(&"seat", Vector3(0.06, 0.12, 0.44), Transform3D(Basis.IDENTITY, Vector3(SEAT_X + 0.22 * sgn, 0.34, 0.64)))
		k.box(&"seat", Vector3(0.05, 0.16, 0.16), Transform3D(sb, Vector3(SEAT_X + 0.16 * sgn, 1.03, 0.96)))
	# Pedals (clutch, brake, throttle) and a footrest.
	for p in [[-0.48, 0.0], [-0.37, 0.0], [-0.27, -0.02]]:
		k.box(&"rim", Vector3(0.055, 0.09, 0.015), Transform3D(Basis.from_euler(Vector3(deg_to_rad(-25.0), 0, 0)), Vector3(p[0], 0.30, -0.22 + p[1])))
		k.tube(&"rim", PackedVector3Array([Vector3(p[0], 0.33, -0.21), Vector3(p[0], 0.52, -0.16)]), 0.007, 5)
	# Ballast box in the passenger footwell (Cup car has no passenger seat).
	k.box(&"interior", Vector3(0.34, 0.16, 0.40), Transform3D(Basis.IDENTITY, Vector3(0.36, FLOOR_Y + 0.08, 0.55)))
	_add_mesh(self, k, "Interior")
	# Steering wheel: column pivot tilted 22 deg (ASSUMED), 350 mm rim (ASSUMED: wheel is free choice).
	var pivot := Node3D.new()
	pivot.name = "SteeringColumn"
	pivot.position = Vector3(SEAT_X, 0.80, 0.30)
	pivot.rotation.x = deg_to_rad(-22.0)
	add_child(pivot)
	_steer_wheel = Node3D.new()
	_steer_wheel.name = "SteeringWheel"
	pivot.add_child(_steer_wheel)
	var w := _kit()
	var rim_r := 0.175
	var ring := PackedVector3Array()
	for s in 41:
		var a := TAU * s / 40
		ring.append(Vector3(rim_r * sin(a), rim_r * cos(a), 0))
	w.tube(&"seat", ring, 0.016, 8)
	for a in [PI * 0.5, -PI * 0.5, PI]:
		w.tube(&"rim", PackedVector3Array([Vector3.ZERO, Vector3(rim_r * sin(a), rim_r * cos(a), 0) * 0.92]), 0.012, 6)
	w.cylinder(&"black", 0.045, 0.05, 16, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, 0, -0.01)))
	# Top-centre marker so the wheel angle reads at a glance.
	w.box(&"caliper", Vector3(0.02, 0.03, 0.035), Transform3D(Basis.IDENTITY, Vector3(0, rim_r, 0)))
	_add_mesh(_steer_wheel, w, "Rim")
	var col := _kit()
	col.cylinder(&"black", 0.03, 0.30, 10, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, 0, -0.17)))
	_add_mesh(pivot, col, "Column")
	# Dash display (gear and km/h) behind the wheel.
	_dash_label = Label3D.new()
	_dash_label.name = "DashDisplay"
	_dash_label.font_size = 40
	_dash_label.pixel_size = 0.0011
	_dash_label.modulate = Color(0.4, 1.0, 0.6)
	_dash_label.outline_size = 0
	_dash_label.position = Vector3(SEAT_X, 0.80, 0.14)
	_dash_label.text = "N\n0"
	add_child(_dash_label)


# --------------------------------------------------------------------- wheels --

func _build_mx5_wheel(i: int) -> void:
	var left := i % 2 == 0
	var corner := Node3D.new()
	corner.name = ["WheelFL", "WheelFR", "WheelRL", "WheelRR"][i]
	add_child(corner)
	var spin := Node3D.new()
	corner.add_child(spin)
	var holder := Node3D.new()
	holder.rotation.y = PI if left else 0.0   # outer face of the wheel to the outside
	spin.add_child(holder)
	var k := _kit()
	var r := WHEEL_RADIUS
	var hw := WHEEL_WIDTH * 0.5
	# Tyre section (radius, x), outer side +X.
	k.lathe(&"tyre", PackedVector2Array([Vector2(RIM_RADIUS + 0.002, -hw + 0.005), Vector2(0.26, -hw - 0.002),
		Vector2(r - 0.013, -hw), Vector2(r - 0.002, -hw + 0.014), Vector2(r, -hw + 0.04), Vector2(r, hw - 0.04),
		Vector2(r - 0.002, hw - 0.014), Vector2(r - 0.013, hw), Vector2(0.26, hw + 0.002), Vector2(RIM_RADIUS + 0.002, hw - 0.005)]), 40)
	# Rim barrel and lip.
	var rw := RIM_WIDTH * 0.5
	k.lathe(&"rim", PackedVector2Array([Vector2(RIM_RADIUS - 0.004, -rw), Vector2(RIM_RADIUS - 0.004, rw - 0.02),
		Vector2(RIM_RADIUS + 0.004, rw), Vector2(RIM_RADIUS - 0.012, rw + 0.002), Vector2(RIM_RADIUS - 0.018, rw - 0.012)]), 32)
	# Six spokes on the outer face and the hub.
	var face_x := rw - 0.035
	for s in 6:
		var a := TAU * s / 6.0
		var b := Basis(Vector3.RIGHT, a)
		k.box(&"rim", Vector3(0.025, 0.15, 0.04), Transform3D(b, b * Vector3(face_x, 0.125, 0)))
	k.cylinder(&"rim", 0.07, 0.045, 18, Transform3D(Basis.IDENTITY, Vector3(face_x - 0.005, 0, 0)))
	k.cylinder(&"black", 0.028, 0.02, 12, Transform3D(Basis.IDENTITY, Vector3(face_x + 0.025, 0, 0)))
	# Brake disc and hat, inboard of the spokes.
	k.cylinder(&"disc", DISC_RADIUS, 0.025, 32, Transform3D(Basis.IDENTITY, Vector3(-0.02, 0, 0)))
	k.cylinder(&"rim", 0.085, 0.04, 16, Transform3D(Basis.IDENTITY, Vector3(0.01, 0, 0)))
	_add_mesh(holder, k, "Wheel")
	# Caliper: on the upright (steers, does not spin), behind the axle.
	var ck := _kit()
	var phi := deg_to_rad(35.0)
	var key := &"caliper" if i < 2 else &"caliper_rear"
	var cx := (0.02 if left else -0.02)
	ck.box(key, Vector3(0.06, 0.13 if i < 2 else 0.09, 0.05),
		Transform3D(Basis(Vector3.RIGHT, -phi), Vector3(cx, (DISC_RADIUS - 0.02) * sin(phi), (DISC_RADIUS - 0.02) * cos(phi))))
	_add_mesh(corner, ck, "Caliper")
	_corner.append(corner)
	_spin.append(spin)
