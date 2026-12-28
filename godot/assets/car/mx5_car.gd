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
const BIG_DISC_RADIUS := 12.19 * 0.0254 * 0.5   ## 0.155 m, published for the big kit (RR-217)
const ARCH_GAP := 0.045                      ## ASSUMED: tyre to arch lip
const MIRRORS := Vector2(1.022, 0.17)         ## half the width over the mirrors, and how far ahead of the middle they are
const BODY_HALF_WIDTH := 0.868                ## widest part of the skin, without mirrors
## Lowest points of the body from nose to tail, right side; measured on the finished mesh.
const UNDERSIDE: Array[Vector3] = [Vector3(0.31, 0.207, -1.97), Vector3(0.683, 0.109, -1.71), Vector3(0.682, 0.106, -0.714), Vector3(0.679, 0.101, 0.71), Vector3(0.648, 0.128, 1.706), Vector3(0.357, 0.237, 1.872)]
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

const Cockpit := preload("res://godot/assets/car/car_cockpit.gd")

const LIVERY_NUMBER := "42"
## Paint for {paint: ""}: the race car's livery white, the road car's red.
const PAINT_CUP := Color(0.90, 0.91, 0.93)
const LIVERIES := ["plain", "race", "rally"]
const CAR_KEYS := ["cup", "road", "seven"]      ## colour sets (Game.colours), in menu order
const BARE_ALUMINIUM := Color(0.60, 0.61, 0.63)
const PAINT_ROAD := Color(0.42, 0.015, 0.025)

## What is fitted and its colours: GarageBridge.Look() + {paint, rims} as "#rrggbb" or "" (the standard colour).
var look := {}

## How far the drawn road lies above the simulated ground under each wheel [m] (DriveSeat).
var road_lift := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])

var driver_eye := EYE_ESTIMATED
var bonnet_eye := BONNET_MOUNT
var wheel_radius := WHEEL_RADIUS
var rear_wheel_radius := WHEEL_RADIUS         ## differs only with wide rear tyres
## Steering-wheel angle / road-wheel angle (overwritten from the sim).
var steering_ratio := 15.5
var tri_count := 0

var _corner_base: Array[Vector3] = []
var _cockpit: RefCounted                     ## car_cockpit.gd: wheel and instruments
var _end_sections := {}                      ## cached outlines for _end_z
var _tail_mat: StandardMaterial3D
var _tail_base := 0.6
var _head_mat: StandardMaterial3D
var _head_idle := 0.0
var _mats := {}
var _extras: Node3D                          ## cage, roof, splitter ... (CarBodyParts) and race numbers
var _wheel_nodes: Array[Node] = []           ## wheel and caliper meshes, rebuilt with the wheel style
var _from_sim := false                       ## wheel size comes from the running sim, not from the look
var _seven: SevenBody                        ## the other car's body, built when it is first shown
var _mx5_nodes: Array[Node] = []             ## the MX-5's body and cockpit, hidden while the Seven is shown
var _drop := Vector2.ZERO                    ## ride-height change front, rear [m], drawn only


func _ready() -> void:
	_make_materials()
	_build_mx5_body()
	_build_interior()
	_mx5_nodes = get_children()
	var x := [-FRONT_HALF_TRACK, FRONT_HALF_TRACK, -REAR_HALF_TRACK, REAR_HALF_TRACK]
	var z := [FRONT_AXLE_Z, FRONT_AXLE_Z, REAR_AXLE_Z, REAR_AXLE_Z]
	for i in VehicleState.WHEEL_COUNT:
		_corner_base.append(Vector3(x[i], 0.0, z[i]))
		_build_corner(i)
	var first := look if not look.is_empty() else {"road": false, "parts": {}}
	look = {}
	set_look(first)


## Dresses the car. Only what changed is rebuilt, so a new colour costs nothing.
func set_look(to: Dictionary) -> void:
	if _corner.is_empty():
		look = to                               # before _ready: used there
		return
	if to == look:
		return
	var was := look
	look = to.duplicate(true)
	var road := bool(look.get("road", false))
	var parts: Dictionary = look.get("parts", {})
	var paint := String(look.get("paint", ""))
	_show_shell()
	var body: ShaderMaterial = _mats[&"body"]
	body.set_shader_parameter(&"base_color", Color(paint) if paint != "" else standard_paint(car_key(look)))
	body.set_shader_parameter(&"livery", livery_of(look))
	(_mats[&"tub"] as ShaderMaterial).set_shader_parameter(&"base_color", BARE_ALUMINIUM if is_seven() and String(look.get("livery", "")) == "" else body.get_shader_parameter(&"base_color"))
	(_mats[&"tub"] as ShaderMaterial).set_shader_parameter(&"bare_metal", is_seven() and String(look.get("livery", "")) == "")
	for k: StringName in [&"tub", &"body"]:
		(_mats[k] as ShaderMaterial).set_shader_parameter(&"side_band", not is_seven())
	(_mats[&"tub"] as ShaderMaterial).set_shader_parameter(&"livery", livery_of(look))
	var style := CarWheelStyles.of(String(parts.get("wheels", "")))
	var rear_style := CarWheelStyles.rear_of(style, parts)
	if not _from_sim:
		wheel_radius = float(style.get("tyre_r", WHEEL_RADIUS))
		rear_wheel_radius = float(rear_style.get("tyre_r", WHEEL_RADIUS))
	var rims := String(look.get("rims", ""))
	var rim: StandardMaterial3D = _mats[&"rim"]
	rim.albedo_color = Color(rims) if rims != "" else style.color
	rim.metallic = style.metal
	rim.roughness = style.rough
	var brakes := String(parts.get("brake_front", ""))
	(_mats[&"caliper"] as StandardMaterial3D).albedo_color = Color(0.13, 0.13, 0.14) if road and not is_seven() and not (brakes.contains("little_big") or brakes.contains("big_brake")) else Color(0.72, 0.08, 0.06)
	_cockpit.seat.visible = not is_seven() and not parts.has("driver_seat")
	_drop = Vector2(float(look.get("drop_front", 0.0)), float(look.get("drop_rear", 0.0)))
	driver_eye = (SevenBody.EYE if is_seven() else EYE_ESTIMATED) + Vector3(0, lerpf(_drop.x, _drop.y, 0.85), 0)
	bonnet_eye = (SevenBody.BONNET_EYE if is_seven() else BONNET_MOUNT) + Vector3(0, _drop.x, 0)
	var swapped := was.is_empty() or car_key(was) != car_key(look)
	if swapped or was.get("parts") != parts:
		if _extras != null:
			_extras.queue_free()
		_extras = Node3D.new()
		_extras.name = "Extras"
		add_child(_extras)
		if is_seven():
			_seven.dress(parts)
		else:
			var k := _kit()
			CarBodyParts.new(self, k).build(look)
			_add_mesh(_extras, k, "Parts")
			if not road:
				_add_numbers(_extras)
	var before: Dictionary = was.get("parts", {})
	if swapped or ["wheels", "brake_front", "tyre", "tyre_rear", "wings"].any(func(s: String) -> bool: return before.get(s, "") != parts.get(s, "")):
		for n in _wheel_nodes:
			n.queue_free()
		_wheel_nodes.clear()
		for i in VehicleState.WHEEL_COUNT:
			_build_mx5_wheel(i, style if i < 2 else rear_style, brakes, String(parts.get("tyre", "")).contains("slick"))
			if is_seven() and i < 2:                 # cycle wings ride and steer with the wheels
				var k := _kit()
				SevenBody.front_wing(k, -1.0 if i == 0 else 1.0, float(style.get("tyre_r", WHEEL_RADIUS)), &"carbon" if parts.has("wings") else &"body")
				_wheel_nodes.append(_add_mesh(_corner[i], k, "Wing"))
	_place_wheels_static()


func is_seven() -> bool:
	return car_key(look) == "seven"


## "road", "cup" or "seven": which car a look shows.
static func car_key(l: Dictionary) -> String:
	return "seven" if String(l.get("car", "")) == "seven" else ("road" if bool(l.get("road", false)) else "cup")


static func standard_paint(key: String) -> Color:
	return {"road": PAINT_ROAD, "cup": PAINT_CUP, "seven": SevenBody.PAINT}[key]


## Where the headlamps are, left and right [m].
func lamp_points() -> Array[Vector3]:
	return SevenBody.LAMPS if is_seven() else ([Vector3(-0.64, 0.55, -2.02), Vector3(0.64, 0.55, -2.02)] as Array[Vector3])


## Swaps the body and, in menus, the wheel positions, when the look is for the other car.
func _show_shell() -> void:
	if is_seven() and _seven == null:
		_seven = SevenBody.new()
		_seven.name = "Seven"
		add_child(_seven)
		_seven.build(_mats)
		_seven.mark_springs()
		tri_count += _seven.tri_count
	for n in _mx5_nodes:
		n.visible = not is_seven()
	if _seven != null:
		_seven.visible = is_seven()
	if not _from_sim:
		var x := SevenBody.HALF_TRACK if is_seven() else FRONT_HALF_TRACK
		var z := SevenBody.HALF_BASE if is_seven() else REAR_AXLE_Z
		for i in 4:
			_corner_base[i] = Vector3((x if is_seven() or i < 2 else REAR_HALF_TRACK) * (-1.0 if i % 2 == 0 else 1.0), 0.0, -z if i < 2 else z)


func _dash() -> RefCounted:
	return _seven.cockpit if is_seven() else _cockpit


## Livery number for the shader: 0 plain, 1 race stripes, 2 rally. "" = the car's own: plain on the road car, stripes on
## the race car, rally once the gravel suspension is on it.
static func livery_of(l: Dictionary) -> int:
	var i := LIVERIES.find(String(l.get("livery", "")))
	if i >= 0:
		return i
	if car_key(l) != "cup":
		return 0
	return 2 if String((l.get("parts", {}) as Dictionary).get("springs", "")) == "suspension.rally_long_travel" else 1


## The body sits lower on its springs: the car moves down and the wheels up by the same amount, so they stay on the road.
func _lowered() -> Transform3D:
	if _drop == Vector2.ZERO:
		return Transform3D.IDENTITY
	var pitch := atan2(_drop.x - _drop.y, WHEELBASE)      # front lower: nose down (-Z down = rotation about -X)
	return Transform3D(Basis(Vector3.RIGHT, pitch), Vector3(0, (_drop.x + _drop.y) * 0.5, 0))


## Take wheel positions, tyre radius and steering ratio from the running sim
## (SimVehicleAdapter), so the drawn wheels sit on the simulated ones.
func configure_from_sim(sim: Node) -> void:
	var c: Array = sim.CornerPointsVisual()
	for i in VehicleState.WHEEL_COUNT:
		_corner_base[i] = c[i]
	wheel_radius = sim.UnloadedRadiusM
	rear_wheel_radius = sim.UnloadedRadiusRearM
	_from_sim = true
	steering_ratio = sim.SteeringRatio
	_dash().rev_limit_rpm = sim.RevLimitRpm
	_place_wheels_static()


func apply_state(s: VehicleState) -> void:
	var low := _lowered()
	var up := low.affine_inverse()
	var lift := 0.25 * (road_lift[0] + road_lift[1] + road_lift[2] + road_lift[3])
	global_transform = Transform3D(Basis(s.orientation), s.position + Vector3.UP * lift) * low
	for i in VehicleState.WHEEL_COUNT:
		var c := _corner[i]
		# Compression (positive travel) raises the wheel relative to the body.
		c.position = up * (_corner_base[i] + Vector3(0.0, (wheel_radius if i < 2 else rear_wheel_radius) + s.suspension_travel[i] + road_lift[i] - lift, 0.0))
		c.rotation.y = s.steering_angle if i < 2 else 0.0
		# Forward rolling (-Z) is a negative rotation about +X.
		_spin[i].rotation.x = -fmod(s.wheel_spin_angle[i], TAU)
	# Steering wheel turns anticlockwise (seen by the driver) for a left turn.
	if is_seven():
		_seven.pose(_corner)
	_dash().apply(s, s.steering_angle * steering_ratio)


## Brake lights from the brake input (0..1).
func set_brake(b: float) -> void:
	_tail_mat.emission_energy_multiplier = _tail_base + 3.0 * clampf(b * 4.0, 0.0, 1.0)


## Headlamps lit or not; the tail lamps glow with them.
func set_lamps(on: bool) -> void:
	_tail_base = 1.5 if on else 0.6
	_head_mat.emission_energy_multiplier = 5.0 if on else _head_idle


## Where wheel i meets the ground at the design pose, before lowering (frame of VehicleState).
func corner_point(i: int) -> Vector3:
	return _corner_base[i]


## The car as drawn, for contact: reach to the nose and the tail from the middle of the wheelbase, half the width without
## mirrors, and the points of the underside that meet the ground first (frame of VehicleState).
func body_shape() -> Dictionary:
	var box := AABB()
	var inv := global_transform.affine_inverse()
	for mi: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or not mi.is_visible_in_tree() or mi.get_parent().is_queued_for_deletion() or _corner.any(func(c: Node3D) -> bool: return c.is_ancestor_of(mi)):
			continue
		box = box.merge((inv * mi.global_transform) * mi.mesh.get_aabb())
	var under := PackedVector3Array()
	var low := _lowered()
	for p: Vector3 in SevenBody.UNDERSIDE if is_seven() else UNDERSIDE:
		under.append(low * p)
		under.append(low * Vector3(-p.x, p.y, p.z))
	return {"front": -box.position.z, "rear": box.end.z, "half_width": SevenBody.HALF_WIDTH_ALL if is_seven() else BODY_HALF_WIDTH, "under": under,
		"mirrors": Vector2.ZERO if is_seven() else MIRRORS}


## Tells the sim's adapter what to test against walls and the ground. After every UseSpec or change of parts.
func give_shape(sim: Node) -> void:
	var b := body_shape()
	sim.SetBodyShape(b.front, b.rear, b.half_width, b.mirrors, b.under)


func wheel_centre_global(i: int) -> Vector3:
	return _corner[i].global_position


func _place_wheels_static() -> void:
	var up := _lowered().affine_inverse()
	for i in _corner.size():
		_corner[i].position = up * (_corner_base[i] + Vector3(0.0, wheel_radius if i < 2 else rear_wheel_radius, 0.0))
	if is_seven() and _seven != null:
		_seven.pose(_corner)


## Stands the car on the ground at its ride height without a sim (menus): `at` is the ground point.
func stand(at := Transform3D.IDENTITY) -> void:
	transform = at * _lowered()
	_place_wheels_static()


# ------------------------------------------------------------------ materials --

func _make_materials() -> void:
	var body := ShaderMaterial.new()
	body.shader = preload("res://godot/assets/car/livery.gdshader")
	_mats[&"body"] = body
	_mats[&"tub"] = body.duplicate()             # the Seven's aluminium panels: bare or painted
	for lit: Array in [[&"dial", Color(0.85, 0.87, 0.85)], [&"needle", Color(1.0, 0.36, 0.04)]]:   # lit instruments
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = lit[1]
		_mats[lit[0]] = m
	_mats[&"spring"] = _mat(Color(0.75, 0.62, 0.05), 0.45)
	_mats[&"black"] = _mat(Color(0.03, 0.03, 0.035), 0.5)
	_mats[&"under"] = _mat(Color(0.06, 0.06, 0.065), 0.9)
	_mats[&"seam"] = _mat(Color(0.05, 0.05, 0.055), 0.9)
	_mats[&"interior"] = _mat(Color(0.12, 0.12, 0.13), 0.85)
	_mats[&"pad"] = _mat(Color(0.15, 0.15, 0.16), 0.95)          # soft dash top, no glare
	_mats[&"fascia"] = _mat(Color(0.21, 0.22, 0.24), 0.8)
	_mats[&"doorcard"] = _mat(Color(0.30, 0.31, 0.33), 0.85)
	_mats[&"alu"] = _mat(Color(0.62, 0.64, 0.67), 0.38, 0.6)
	_mats[&"suede"] = _mat(Color(0.055, 0.055, 0.06), 1.0)
	_mats[&"grip"] = _mat(Color(0.17, 0.18, 0.20), 0.95)
	_mats[&"accent"] = _mat(Color(0.95, 0.42, 0.04), 0.5)          # the livery's orange
	_mats[&"red"] = _mat(Color(0.75, 0.05, 0.04), 0.45)
	_mats[&"green"] = _mat(Color(0.08, 0.55, 0.18), 0.45)
	_mats[&"blue"] = _mat(Color(0.05, 0.25, 0.70), 0.45)
	_mats[&"yellow"] = _mat(Color(0.90, 0.72, 0.05), 0.45)
	_mats[&"seat"] = _mat(Color(0.09, 0.10, 0.13), 0.9)
	_mats[&"cage"] = _mat(Color(0.55, 0.57, 0.6), 0.45, 0.6)
	_mats[&"tyre"] = _mat(Color(0.045, 0.045, 0.05), 0.92)
	_mats[&"rim"] = _mat(Color(0.60, 0.61, 0.64), 0.35, 0.65)
	_mats[&"lip"] = _mat(Color(0.80, 0.81, 0.83), 0.16, 0.95)
	_mats[&"satin"] = _mat(Color(0.045, 0.045, 0.05), 0.45, 0.2)
	_mats[&"gloss"] = _mat(Color(0.012, 0.012, 0.015), 0.18)
	_mats[&"cloth"] = _mat(Color(0.035, 0.035, 0.04), 1.0)
	_mats[&"plate_front"] = _mat(Color(0.88, 0.88, 0.86), 0.5)
	_mats[&"plate_rear"] = _mat(Color(0.90, 0.70, 0.08), 0.5)
	var carbon := ShaderMaterial.new()
	carbon.shader = preload("res://godot/assets/car/carbon.gdshader")
	_mats[&"carbon"] = carbon
	_mats[&"disc"] = _mat(Color(0.42, 0.42, 0.43), 0.5, 0.9)
	_mats[&"caliper"] = _mat(Color(0.72, 0.08, 0.06), 0.4)
	_mats[&"caliper_rear"] = _mat(Color(0.2, 0.2, 0.22), 0.6, 0.5)
	_mats[&"mirror"] = _mat(Color(0.8, 0.85, 0.9), 0.02, 1.0)
	for soft in [&"pad", &"fascia", &"doorcard", &"suede", &"grip", &"seam"]:
		(_mats[soft] as StandardMaterial3D).metallic_specular = 0.2
	var glass := _mat(Color(0.55, 0.65, 0.7, 0.18), 0.05)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.metallic_specular = 0.9
	_mats[&"glass"] = glass
	var head := _mat(Color(0.9, 0.93, 1.0), 0.1)
	head.emission_enabled = true
	head.emission = Color(0.85, 0.9, 1.0)
	head.emission_energy_multiplier = 1.5
	_mats[&"head"] = head
	_head_mat = head
	_head_idle = head.emission_energy_multiplier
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
	# The base row sits on the scuttle, so the bonnet edge stays visible above it.
	var base := PackedVector3Array()
	var topr := PackedVector3Array()
	var cols := 10
	for c in cols + 1:
		var u := lerpf(-1.0, 1.0, float(c) / cols)
		var bz := -0.305 + 0.075 * u * u
		base.append(Vector3(u * 0.70, skin_y(u * 0.70, bz if absf(u) > 0.95 else minf(bz, -0.302)) + 0.004, bz))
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
	k.tube(&"black", base, 0.011, 6)
	# Scuttle panel closing the gap between the bonnet's rear edge and the curved screen base.
	var scuttle := PackedVector3Array()
	for p in base:
		scuttle.append(Vector3(p.x, skin_y(p.x, -0.312) + 0.005, -0.312))
	k.grid(&"black", [scuttle, base])
	for p in [base[0], base[cols]]:
		k.rbox(&"black", Vector3(0.056, 0.030, 0.075), 0.013, Transform3D(Basis.IDENTITY, p + Vector3(0, 0.002, 0.008)))
	_build_lights_and_grille(k)
	_build_shut_lines(k)
	for sgn in [-1.0, 1.0]:
		_build_mirror(k, sgn)


## Height of the outer body skin at (x, z): the same section the body mesh is lofted from.
func skin_y(x: float, z: float) -> float:
	var top: PackedVector2Array = _section(z)[1]
	x = absf(x)
	for i in range(1, top.size() - 1):
		if top[i].x >= x and top[i + 1].x <= x and top[i].x > top[i + 1].x:
			return lerpf(top[i].y, top[i + 1].y, (top[i].x - x) / (top[i].x - top[i + 1].x))
	return top[1].y


## Wing mirror: painted shell, dark bezel, glass, and an arm lofted from a foot
## whose lower edge follows skin_y() and is sunk 8 mm, so it always meets the door top.
func _build_mirror(k: CarMeshKit, sgn: float) -> void:
	var side := Transform3D(Basis.from_scale(Vector3(sgn, 1, 1)), Vector3.ZERO)
	var foot := Vector3(0.742, 0.0, -0.155)
	foot.y = skin_y(foot.x, foot.z)
	# Centre line, tangent, half width across, half length along Z.
	var line := [
		[foot, Vector3.UP, 0.030, 0.062],
		[foot + Vector3(0.0, 0.012, 0.0), Vector3.UP, 0.029, 0.060],
		[foot + Vector3(0.006, 0.030, -0.010), Vector3(0.45, 1.0, 0).normalized(), 0.019, 0.042],
		[foot + Vector3(0.032, 0.062, -0.026), Vector3(1.0, 0.95, 0).normalized(), 0.014, 0.032],
		[foot + Vector3(0.072, 0.088, -0.050), Vector3(1.0, 0.45, 0).normalized(), 0.013, 0.024],
		[foot + Vector3(0.130, 0.105, -0.068), Vector3(1.0, 0.25, 0).normalized(), 0.012, 0.018],
	]
	var rows := []
	for i in line.size():
		var row := PackedVector3Array()
		var across: Vector3 = (line[i][1] as Vector3).cross(Vector3.BACK)
		for s in 14:
			var a := TAU * s / 14
			var p: Vector3 = line[i][0] + across * (line[i][2] * cos(a)) + Vector3(0, 0, line[i][3] * sin(a))
			if i == 0:
				p.y = skin_y(p.x, p.z) - 0.008
			elif i == 1:
				p.y = skin_y(p.x, p.z) + 0.010
			row.append(p)
		rows.append(row)
	k.grid(&"black", rows, side, true)
	# Housing: local +Z is the glass side, yawed towards the cockpit.
	var hx := side * Transform3D(Basis.from_euler(Vector3(deg_to_rad(-3.0), deg_to_rad(-9.0), 0)), Vector3(0.925, foot.y + 0.118, -0.18))
	var o := CarMeshKit.rounded_rect(0.100, 0.060, 0.034, 4)
	var shell := []
	for r in [[-0.082, 0.12, 0.012], [-0.078, 0.42, 0.010], [-0.064, 0.68, 0.007], [-0.040, 0.87, 0.003], [-0.008, 0.97, 0.0], [0.028, 1.0, 0.0]]:
		shell.append(CarMeshKit.ring_at(o, r[0], r[1], Vector2(-r[2], -r[2])))
	k.grid(&"body", shell, hx, true)
	k.cap(&"body", shell[0], Vector3(0, 0, -1), hx)
	k.grid(&"black", [shell[5], CarMeshKit.ring_at(o, 0.036, 0.985), CarMeshKit.ring_at(o, 0.036, 0.90), CarMeshKit.ring_at(o, 0.028, 0.88)], hx, true)
	k.cap(&"mirror", CarMeshKit.ring_at(o, 0.030, 0.90), Vector3(0, 0, 1), hx)


## z of the nose (front) or tail skin at (x, y): first section, from the end inwards, that contains the point.
func _end_z(x: float, y: float, front: bool) -> float:
	const STEP := 0.008
	var p := Vector2(clampf(absf(x), 0.001, 10.0), y)
	var end := Z_NOSE if front else Z_TAIL
	var dir := 1.0 if front else -1.0
	for i in 60:
		var key := i if front else -i - 1
		if not _end_sections.has(key):
			_end_sections[key] = _outline(end + dir * STEP * i)
		if Geometry2D.is_point_in_polygon(p, _end_sections[key]):
			if i == 0:
				return end
			var lo := STEP * (i - 1)
			var hi := STEP * i
			for b in 4:
				var mid := (lo + hi) * 0.5
				if Geometry2D.is_point_in_polygon(p, _outline(end + dir * mid)):
					hi = mid
				else:
					lo = mid
			return end + dir * hi
	return end + dir * STEP * 60


func _outline(z: float) -> PackedVector2Array:
	var sec := _section(z)
	var o: PackedVector2Array = (sec[0] as PackedVector2Array).duplicate()
	for i in range(1, (sec[1] as PackedVector2Array).size()):
		o.append(sec[1][i])
	return o


## Panel wrapped onto the nose or tail skin: q = four (x, y) corners in order round
## the outline, stood off by `off` metres.
func _patch(k: CarMeshKit, key: StringName, q: Array, nx: int, ny: int, off: float, front := true) -> void:
	var rows := []
	for j in ny + 1:
		var row := PackedVector3Array()
		var v := float(j) / ny
		for i in nx + 1:
			var u := float(i) / nx
			var p: Vector2 = (q[0] as Vector2).lerp(q[1], u).lerp((q[3] as Vector2).lerp(q[2], u), v)
			row.append(Vector3(p.x, p.y + off * 0.4, _end_z(p.x, p.y, front) + (-off if front else off)))
		rows.append(row)
	k.grid(key, rows)


func _build_lights_and_grille(k: CarMeshKit) -> void:
	# Wide low mouth with three slats, and a chin strip under it.
	_patch(k, &"black", [Vector2(-0.47, 0.205), Vector2(0.47, 0.205), Vector2(0.40, 0.375), Vector2(-0.40, 0.375)], 18, 6, 0.006)
	for y in [0.245, 0.290, 0.335]:
		var hw: float = 0.445 - (y - 0.205) * 0.41
		_patch(k, &"rim", [Vector2(-hw, y - 0.005), Vector2(hw, y - 0.005), Vector2(hw, y + 0.005), Vector2(-hw, y + 0.005)], 18, 1, 0.012)
	for sgn: float in [-1.0, 1.0]:
		# Slim swept headlight: dark housing, lamp, running-light strip.
		_patch(k, &"black", [Vector2(0.43 * sgn, 0.455), Vector2(0.765 * sgn, 0.505), Vector2(0.775 * sgn, 0.575), Vector2(0.45 * sgn, 0.510)], 10, 4, 0.007)
		_patch(k, &"head", [Vector2(0.60 * sgn, 0.496), Vector2(0.70 * sgn, 0.511), Vector2(0.705 * sgn, 0.548), Vector2(0.605 * sgn, 0.529)], 5, 3, 0.012)
		_patch(k, &"head", [Vector2(0.445 * sgn, 0.462), Vector2(0.58 * sgn, 0.483), Vector2(0.58 * sgn, 0.491), Vector2(0.446 * sgn, 0.470)], 5, 1, 0.012)
		# Tail light: dark housing, outer lamp and an inboard bar.
		_patch(k, &"black", [Vector2(0.30 * sgn, 0.575), Vector2(0.70 * sgn, 0.560), Vector2(0.715 * sgn, 0.675), Vector2(0.32 * sgn, 0.640)], 10, 3, 0.006, false)
		_patch(k, &"tail", [Vector2(0.50 * sgn, 0.580), Vector2(0.68 * sgn, 0.574), Vector2(0.69 * sgn, 0.660), Vector2(0.505 * sgn, 0.645)], 6, 3, 0.012, false)
		_patch(k, &"tail", [Vector2(0.325 * sgn, 0.598), Vector2(0.48 * sgn, 0.592), Vector2(0.48 * sgn, 0.622), Vector2(0.33 * sgn, 0.618)], 5, 1, 0.012, false)
	# Rear valance.
	_patch(k, &"black", [Vector2(-0.50, 0.235), Vector2(0.50, 0.235), Vector2(0.46, 0.345), Vector2(-0.46, 0.345)], 14, 3, 0.006, false)


## Dark lines standing 1-2 mm proud of the skin for the bonnet, boot and doors.
func _build_shut_lines(k: CarMeshKit) -> void:
	var r := 0.0035
	for span in [[-1.74, -0.36, 0.60, 0.66], [1.18, 1.80, 0.56, 0.52]]:
		var across := [PackedVector3Array(), PackedVector3Array()]
		for i in 15:
			var u := lerpf(-1.0, 1.0, i / 14.0)
			for e in 2:
				var x: float = u * span[2 + e]
				across[e].append(Vector3(x, skin_y(x, span[e]), span[e]))
		for e in 2:
			k.tube(&"seam", across[e], r, 5)
		for sgn: float in [-1.0, 1.0]:
			var along := PackedVector3Array()
			for i in 25:
				var z := lerpf(span[0], span[1], i / 24.0)
				var x: float = lerpf(span[2], span[3], i / 24.0) * sgn
				along.append(Vector3(x, skin_y(x, z), z))
			k.tube(&"seam", along, r, 5)
	for sgn: float in [-1.0, 1.0]:
		var sill := PackedVector3Array()
		for z: float in [-0.255, 0.765]:
			var edge := PackedVector3Array()
			var top: PackedVector2Array = _section(z)[1]
			for i in [4, 3, 2, 1]:
				edge.append(Vector3(top[i].x * sgn, top[i].y, z))
			edge.append(Vector3(top[1].x * sgn, 0.285, z))
			k.tube(&"seam", edge, r, 5)
		for i in 13:
			var z := lerpf(-0.255, 0.765, i / 12.0)
			sill.append(Vector3(_curve(KEY_W, z) * sgn, 0.285, z))
		k.tube(&"seam", sill, r, 5)
		k.rbox(&"black", Vector3(0.016, 0.022, 0.13), 0.007, Transform3D(Basis.IDENTITY, Vector3(0.836 * sgn, 0.70, 0.64)))


func _add_numbers(parent: Node3D) -> void:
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
		parent.add_child(disc)
		var l := Label3D.new()
		l.text = LIVERY_NUMBER
		l.font_size = 150
		l.outline_size = 0
		l.pixel_size = 0.0016
		l.modulate = Color(0.05, 0.05, 0.05)
		l.position = s[0] + Basis.from_euler(s[1]) * Vector3(0, 0, 0.004)
		l.rotation = s[1]
		l.double_sided = false
		parent.add_child(l)


# ------------------------------------------------------------------- interior --

func _build_interior() -> void:
	_cockpit = Cockpit.new()
	_cockpit.build(self, _mats)
	tri_count += _cockpit.tri_count


# --------------------------------------------------------------------- wheels --

## Fixed frame of one wheel: corner (travel, steer) > spin.
func _build_corner(i: int) -> void:
	var corner := Node3D.new()
	corner.name = ["WheelFL", "WheelFR", "WheelRL", "WheelRR"][i]
	add_child(corner)
	var spin := Node3D.new()
	corner.add_child(spin)
	_corner.append(corner)
	_spin.append(spin)


func _build_mx5_wheel(i: int, style: Dictionary, brakes: String, slick := false) -> void:
	var left := i % 2 == 0
	var corner := _corner[i]
	var holder := Node3D.new()
	holder.rotation.y = PI if left else 0.0   # outer face of the wheel to the outside
	_spin[i].add_child(holder)
	var k := _kit()
	var r := float(style.get("tyre_r", WHEEL_RADIUS))
	var rim_r := float(style.get("rim_r", RIM_RADIUS))
	var hw := float(style.get("tyre_w", WHEEL_WIDTH)) * 0.5
	var bead: float = float(style.width) * 0.0254 * 0.5   # the sidewall meets the rim: a wide rim stretches it
	# Tyre section (radius, x), outer side +X, with two grooves.
	var wall := r - rim_r
	var half := [Vector2(rim_r + 0.002, bead - 0.004), Vector2(rim_r + wall * 0.33, lerpf(bead, hw, 0.55) + 0.003), Vector2(rim_r + wall * 0.63, hw + 0.002),
		Vector2(r - 0.013, hw), Vector2(r - 0.003, hw - 0.012), Vector2(r, hw - 0.028), Vector2(r, 0.030), Vector2(r - 0.006, 0.027), Vector2(r - 0.006, 0.019), Vector2(r, 0.016)]
	if slick and is_seven():
		half = half.slice(0, 7)                 # no grooves
	var section := PackedVector2Array()
	for p: Vector2 in half:
		section.append(Vector2(p.x, -p.y))
	for n in range(half.size() - 1, -1, -1):
		section.append(half[n])
	k.lathe(&"tyre", section, 48)
	if style.has("blocks"):
		for n in 30:                          # open tread: staggered blocks standing 7 mm proud
			for row in 3:
				var b := Basis(Vector3.RIGHT, TAU * (n + 0.5 * (row % 2)) / 30.0)
				k.box(&"tyre", Vector3(0.050, 0.014, 0.040), Transform3D(b, b * Vector3((row - 1) * 0.064, r - 0.001, 0)))
	CarWheelStyles.build(k, style, rim_r)
	# Brake disc and hat, inboard of the spokes.
	var disc_r := float(style.get("disc_r", DISC_RADIUS))
	var big := brakes.contains("big_brake") and not brakes.contains("little")
	if big and i < 2:
		_big_disc(k)
	else:
		k.cylinder(&"disc", disc_r, 0.012 if brakes.contains("solid") else 0.025, 32, Transform3D(Basis.IDENTITY, Vector3(-0.02, 0, 0)))
		k.cylinder(&"disc", 0.075, 0.03, 20, Transform3D(Basis.IDENTITY, Vector3(0.0, 0, 0)))
	_add_mesh(holder, k, "Wheel")
	# Caliper: on the upright (steers, does not spin), behind the axle.
	var ck := _kit()
	var phi := deg_to_rad(35.0)
	var key := &"caliper" if i < 2 or big else &"caliper_rear"
	var cx := (0.02 if left else -0.02)
	if big:
		_piston_caliper(ck, key, BIG_DISC_RADIUS if i < 2 else DISC_RADIUS, cx, -1.0 if left else 1.0, phi, 2 if i < 2 else 1)
	elif (brakes.contains("little_big") or is_seven()) and i < 2:
		_piston_caliper(ck, key, disc_r, cx, -1.0 if left else 1.0, phi, 1 if brakes.contains("solid") else 2)
	else:
		ck.box(key, Vector3(0.06, 0.13 if i < 2 else 0.09, 0.05),
			Transform3D(Basis(Vector3.RIGHT, -phi), Vector3(cx, (disc_r - 0.02) * sin(phi), (disc_r - 0.02) * cos(phi))))
	_wheel_nodes.append_array([holder, _add_mesh(corner, ck, "Caliper")])


## Slotted two-piece front disc: larger friction ring on a black bell with its bolts.
func _big_disc(k: CarMeshKit) -> void:
	k.cylinder(&"disc", BIG_DISC_RADIUS, 0.028, 48, Transform3D(Basis.IDENTITY, Vector3(-0.022, 0, 0)))
	k.cylinder(&"satin", 0.092, 0.012, 32, Transform3D(Basis.IDENTITY, Vector3(-0.003, 0, 0)))
	k.cylinder(&"satin", 0.066, 0.030, 24, Transform3D(Basis.IDENTITY, Vector3(0.004, 0, 0)))
	for n in 10:
		var b := Basis(Vector3.RIGHT, TAU * n / 10.0)
		k.cylinder(&"alu", 0.0065, 0.006, 8, Transform3D(b, b * Vector3(0.004, 0.081, 0)))
		k.box(&"under", Vector3(0.002, 0.052, 0.006), Transform3D(b * Basis(Vector3.RIGHT, 0.55), b * Vector3(-0.0075, 0.124, 0.006)))


## Curved caliper straddling the disc edge. disc_r: disc radius; cx: caliper centre; out: +1 or -1, the wheel's
## outer side in x; pistons: bosses shown per side.
func _piston_caliper(ck: CarMeshKit, key: StringName, disc_r: float, cx: float, out: float, phi: float, pistons: int) -> void:
	var half := 0.40 if pistons > 1 else 0.28          # half the arc [rad]
	var section := [Vector2(-0.042, -0.030), Vector2(-0.042, 0.020), Vector2(-0.030, 0.032), Vector2(0.006, 0.034), Vector2(0.019, 0.022), Vector2(0.019, -0.022), Vector2(0.006, -0.032)]
	var rings := []
	for s in 11:
		var t := s / 10.0
		var a := phi + lerpf(-half, half, t)
		var taper := 1.0 - 0.45 * pow(absf(2.0 * t - 1.0), 4.0)
		var ring := PackedVector3Array()
		for p: Vector2 in section:        # (radius from the disc edge, x towards the wheel face)
			var r := disc_r - 0.012 + (p.x + 0.012) * taper
			ring.append(Vector3(cx + p.y * out, r * sin(a), r * cos(a)))
		rings.append(ring)
	for j in section.size():
		var rows := []
		for r: PackedVector3Array in rings:
			rows.append(PackedVector3Array([r[j], r[(j + 1) % section.size()]]))
		ck.grid(key, rows)
	ck.cap(key, rings[0], Vector3(0, -cos(phi - half), sin(phi - half)))
	ck.cap(key, rings[10], Vector3(0, cos(phi + half), -sin(phi + half)))
	for n in pistons:
		var a := phi + (0.0 if pistons == 1 else lerpf(-0.18, 0.18, float(n)))
		var at := Vector3(cx + 0.034 * out, (disc_r - 0.018) * sin(a), (disc_r - 0.018) * cos(a))
		ck.cylinder(key, 0.019, 0.008, 14, Transform3D(Basis.IDENTITY, at))
		ck.cylinder(&"alu", 0.006, 0.012, 8, Transform3D(Basis.IDENTITY, at))
