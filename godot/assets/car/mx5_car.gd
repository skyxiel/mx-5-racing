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
const Z_NOSE := CarShell.Z_NOSE               ## front overhang 0.840 m, ASSUMED (visual)
const Z_TAIL := CarShell.Z_TAIL
const RIM_RADIUS := 17.0 * 0.0254 * 0.5      ## 0.216 m
const RIM_WIDTH := 7.5 * 0.0254              ## 0.191 m
const DISC_RADIUS := 11.0 * 0.0254 * 0.5     ## 0.140 m (rear ASSUMED, front UNKNOWN)
const BIG_DISC_RADIUS := 12.19 * 0.0254 * 0.5   ## 0.155 m, published for the big kit (RR-217)
const MIRRORS := Vector2(1.022, 0.17)         ## half the width over the mirrors, and how far ahead of the middle they are
const BODY_HALF_WIDTH := 0.867                ## widest part of the skin, without mirrors
## Lowest points of the body from nose to tail, right side; measured on the finished mesh.
const UNDERSIDE: Array[Vector3] = [Vector3(0.540, 0.215, -1.965), Vector3(0.664, 0.145, -1.86), Vector3(0.750, 0.126, -0.714), Vector3(0.757, 0.124, 0.71), Vector3(0.694, 0.170, 1.70), Vector3(0.558, 0.280, 1.88)]
const FLOOR_Y := CarShell.FLOOR_Y            ## ASSUMED
const SEAT_X := -0.36                        ## ASSUMED: left-hand drive, seat centreline

## Driver's eye point [m], body frame. ESTIMATED: hip point (x -0.36, y 0.36,
## z 0.72; seat on a 0.20 m floor) + 0.66 m sitting eye height above the hip
## point for a ~50th-percentile male, torso reclined ~10 deg (common SAE J826 /
## anthropometric figure, not measured in this car). Check against the owner's
## photos when the blueprint arrives; adjustable per driver later (PB stage 2).
const KART_PITCH := deg_to_rad(13.0)   ## chosen by eye
const EYE_ESTIMATED := Vector3(SEAT_X, 1.02, 0.84)
## Bonnet camera mount: on the bonnet centreline just ahead of the windscreen.
const BONNET_MOUNT := Vector3(0.0, 0.93, -0.45)

const Cockpit := preload("res://godot/assets/car/car_cockpit.gd")

## Paint for {paint: ""}: the race car's livery white, the road car's red.
const PAINT_CUP := Color(0.70, 0.025, 0.045)
const PAINT_RALLY := Color(0.90, 0.91, 0.93)     ## under the blue and orange bands
const LIVERIES := ["plain", "race", "rally"]
const RANGE_KEYS := ["mini", "gti", "escort", "evo", "s15", "mustang", "gt3", "single", "sr5", "dmax", "mx5_na", "mx5_nb", "mx5_nc", "mx5_na94", "mx5_nb01", "mx5_nc09", "mx5_nc13", "s13", "s14", "s14k"]   ## cars drawn by RangeBody, SingleBody and KartBody
const CAR_KEYS := ["cup", "road", "seven", "mini", "gti", "escort", "evo", "s15", "mustang", "gt3", "single", "sr5", "dmax", "mx5_na", "mx5_nb", "mx5_nc", "mx5_na94", "mx5_nb01", "mx5_nc09", "mx5_nc13", "s13", "s14", "s14k"]      ## colour sets (Game.colours), in menu order
const KARTS := ["sr5", "dmax"]
const BARE_ALUMINIUM := Color(0.60, 0.61, 0.63)
const PAINT_ROAD := Color(0.42, 0.015, 0.025)

## What is fitted and its colours: GarageBridge.Look() + {paint, rims} as "#rrggbb" or "" (the standard colour).
var look := {}

## How far the drawn road lies above the simulated ground under each wheel [m] (DriveSeat).
var road_lift := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])

## The person in the seat (seat_driver); null in the menus and on the ghost.
var driver: DriverFigure
var driver_eye := EYE_ESTIMATED
## Extra downward tilt of the driver's view [rad] (CockpitCamera).
var driver_pitch := 0.0
## SimVehicleAdapter.BentWheels() after a crash, else empty.
var bent := PackedFloat32Array()
var bonnet_eye := BONNET_MOUNT
var wheel_radius := WHEEL_RADIUS
var rear_wheel_radius := WHEEL_RADIUS         ## differs only with wide rear tyres
## Steering-wheel angle / road-wheel angle (overwritten from the sim).
var steering_ratio := 15.5
var tri_count := 0

var _corner_base: Array[Vector3] = []
var _cockpit: RefCounted                     ## car_cockpit.gd: wheel and instruments
static var _trim_kit: CarMeshKit             ## windscreen and mirrors, shared by every car
var _names: MeshInstance3D                   ## stickers of the race livery (CarDecals)
var _lamp_mat: StandardMaterial3D            ## the MX-5's headlamp projectors
var _tail_mat: StandardMaterial3D
var _tail_base := 0.6
var _head_mat: StandardMaterial3D
var _head_idle := 0.0
var _mats := {}
var _extras: Node3D                          ## cage, roof, splitter ... (CarBodyParts) and stickers
var _wheel_nodes: Array[Node] = []           ## wheel and caliper meshes, rebuilt with the wheel style
var _from_sim := false                       ## wheel size comes from the running sim, not from the look
var _seven: SevenBody                        ## the other car's body, built when it is first shown
var _range: RangeBody                        ## body of one of the other closed cars, built when it is first shown
var _mx5_nodes: Array[Node] = []             ## the MX-5's body and cockpit, hidden while another car is shown
var _shell_year := 2019                      ## model year of the MX-5 body now shown
var _drop := Vector2.ZERO                    ## ride-height change front, rear [m], drawn only
var _seated: DriverSeated                    ## moves the driver's arms and feet
var _pedal_in := Vector3.ZERO                ## clutch, brake, throttle as given by set_pedals
var _handbrake_in := 0.0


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
	body.set_shader_parameter(&"base_color", Color(paint) if paint != "" else PAINT_RALLY if car_key(look) == "cup" and livery_of(look) == 2 else standard_paint(car_key(look)))
	body.set_shader_parameter(&"livery", livery_of(look))
	(_mats[&"cage"] as StandardMaterial3D).albedo_color = Color(0.86, 0.87, 0.88) if livery_of(look) == 1 else Color(0.55, 0.57, 0.60)
	CarDecals.set_paint(_mats, body.get_shader_parameter(&"base_color"))
	(_mats[&"tub"] as ShaderMaterial).set_shader_parameter(&"base_color", BARE_ALUMINIUM if is_seven() and String(look.get("livery", "")) == "" else body.get_shader_parameter(&"base_color"))
	(_mats[&"tub"] as ShaderMaterial).set_shader_parameter(&"bare_metal", is_seven() and String(look.get("livery", "")) == "")
	for k: StringName in [&"tub", &"body"]:
		(_mats[k] as ShaderMaterial).set_shader_parameter(&"side_band", is_mx5())
		(_mats[k] as ShaderMaterial).set_shader_parameter(&"closed_roof", _range != null and not _range is SingleBody and not _range is KartBody and not _range.is_open())
	(_mats[&"tub"] as ShaderMaterial).set_shader_parameter(&"livery", livery_of(look))
	var design: Array = CarDesign.clean(look.get("design", []))
	for k: StringName in [&"tub", &"body"]:
		CarDesign.show_on(_mats[k], design)
	var style := _range.wheel_style(true, parts) if _range != null else CarWheelStyles.of(CarWheelStyles.in_year(String(parts.get("wheels", "")), year_of(look)))
	var rear_style := _range.wheel_style(false, parts) if _range != null else CarWheelStyles.rear_of(style, parts)
	if not _from_sim:
		wheel_radius = float(style.get("tyre_r", WHEEL_RADIUS))
		rear_wheel_radius = float(rear_style.get("tyre_r", WHEEL_RADIUS))
	var rims := String(look.get("rims", ""))
	var rim: StandardMaterial3D = _mats[&"rim"]
	rim.albedo_color = Color(rims) if rims != "" else style.color
	rim.metallic = style.metal
	rim.roughness = style.rough
	var brakes := String(parts.get("brake_front", ""))
	(_mats[&"caliper"] as StandardMaterial3D).albedo_color = Color(0.13, 0.13, 0.14) if (road or _range != null and not _range.is_race(parts)) and not is_seven() and not (brakes.contains("little_big") or brakes.contains("big_brake")) else Color(0.72, 0.08, 0.06)
	_cockpit.set_trim(road, is_mx5())
	_cockpit.seat.visible = road and is_mx5() and not parts.has("driver_seat")
	_drop = Vector2(float(look.get("drop_front", 0.0)), float(look.get("drop_rear", 0.0)))
	driver_pitch = KART_PITCH if _range is KartBody else 0.0
	driver_eye = (_range.eye() if _range != null else SevenBody.EYE if is_seven() else EYE_ESTIMATED) + Vector3(0, lerpf(_drop.x, _drop.y, 0.85), 0)
	bonnet_eye = (_range.bonnet_eye() if _range != null else SevenBody.BONNET_EYE if is_seven() else BONNET_MOUNT) + Vector3(0, _drop.x, 0)
	var swapped := was.is_empty() or car_key(was) != car_key(look) or year_of(was) != year_of(look)
	if swapped or was.get("parts") != parts:
		if _extras != null:
			_extras.queue_free()
		_names = null
		_extras = Node3D.new()
		_extras.name = "Extras"
		add_child(_extras)
		if is_seven():
			_seven.dress(parts)
		elif _range != null:
			_range.dress(parts)
		else:
			var k := _kit()
			CarBodyParts.new(self, k).build(look)
			_add_mesh(_extras, k, "Parts")
			if not road:
				_add_mesh(_extras, CarDecals.numbers(_mats), "Numbers").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				_names = _add_mesh(_extras, CarDecals.names(_mats), "Names")
				_names.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				_names.visibility_range_end = 50.0          # too small to read beyond that
	if _names != null:                          # a design of the player's own replaces the car's stickers
		_names.visible = livery_of(look) == 1 and is_mx5() and design.is_empty()
	if _extras.has_node("Numbers"):
		(_extras.get_node("Numbers") as Node3D).visible = design.is_empty()
	if _range != null:
		_range.show_stickers(design.is_empty())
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
				var wing := _add_mesh(_corner[i], k, "Wing")
				wing.set_instance_shader_parameter(&"design_on", 0.0)
				_wheel_nodes.append(wing)
	_place_wheels_static()
	_fit_driver()


func is_seven() -> bool:
	return car_key(look) == "seven"


func is_mx5() -> bool:
	return car_key(look) in ["road", "cup"]


## Body of the shown car when it is one of RANGE_KEYS, else null.
func range_body() -> RangeBody:
	return _range


## "road", "cup", "seven" or one of RANGE_KEYS: which car a look shows.
static func car_key(l: Dictionary) -> String:
	return String(l.car) if String(l.get("car", "")) == "seven" or RANGE_KEYS.has(l.get("car", "")) else ("road" if bool(l.get("road", false)) else "cup")


## The ND's model year, for its lamps and wheels.
static func year_of(l: Dictionary) -> int:
	return int(l.get("year", 2019))


static func standard_paint(key: String) -> Color:
	return RangeShapes.PAINTS[key] if RangeShapes.PAINTS.has(key) else {"road": PAINT_ROAD, "cup": PAINT_CUP, "seven": SevenBody.PAINT}[key]


## Where the headlamps are, left and right [m].
func lamp_points() -> Array[Vector3]:
	return _range.lamps() if _range != null else SevenBody.LAMPS if is_seven() else ([Vector3(-0.64, 0.55, -2.02), Vector3(0.64, 0.55, -2.02)] as Array[Vector3])


## Swaps the body and, in menus, the wheel positions, when the look is for the other car.
func _show_shell() -> void:
	if is_seven() and _seven == null:
		_seven = SevenBody.new()
		_seven.name = "Seven"
		add_child(_seven)
		_seven.build(_mats)
		_seven.mark_springs()
		tri_count += _seven.tri_count
	var key := car_key(look)
	if _range != null and _range.key != key:
		_range.queue_free()
		_range = null
	if _range == null and RANGE_KEYS.has(key):
		_range = (SingleBody.new() if key == "single" else KartBody.new() if key in KARTS else RangeBody.new()).setup(key)
		_range.name = "Range"
		add_child(_range)
		_range.build(_mats)
		tri_count += _range.tri_count
	if is_mx5() and _shell_year != year_of(look):
		_shell_year = year_of(look)
		var to := CarShell.kit(_mats, _shell_year >= 2024).node("Body")
		var body := get_node("Body") as MeshInstance3D
		body.mesh = to.mesh
		for i in to.mesh.get_surface_count():
			body.set_surface_override_material(i, to.get_surface_override_material(i))
		to.free()
	for n in _mx5_nodes:
		n.visible = is_mx5()
	if _seven != null:
		_seven.visible = is_seven()
	if not _from_sim and _range != null:
		for i in 4:
			_corner_base[i] = Vector3(_range.half_track(i < 2) * (-1.0 if i % 2 == 0 else 1.0), 0.0, _range.half_base() * (-1.0 if i < 2 else 1.0))
	elif not _from_sim:
		var x := SevenBody.HALF_TRACK if is_seven() else FRONT_HALF_TRACK
		var z := SevenBody.HALF_BASE if is_seven() else REAR_AXLE_Z
		for i in 4:
			_corner_base[i] = Vector3((x if is_seven() or i < 2 else REAR_HALF_TRACK) * (-1.0 if i % 2 == 0 else 1.0), 0.0, -z if i < 2 else z)


func _dash() -> RefCounted:
	return _range.cockpit if _range != null else _seven.cockpit if is_seven() else _cockpit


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
	var pitch := atan2(_drop.x - _drop.y, _range.half_base() * 2.0 if _range != null else WHEELBASE)      # front lower: nose down (-Z down = rotation about -X)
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
		if bent.size() == 8:                     # after a crash: knocked back, turned and leaning
			var hurt := bent[2 * i + 1]
			c.rotation.y += bent[2 * i]
			c.rotation.z = (-0.22 if i % 2 == 0 else 0.22) * hurt
			c.position.z += (0.10 if i < 2 else -0.10) * hurt
		elif c.rotation.z != 0.0:
			c.rotation.z = 0.0
		# Forward rolling (-Z) is a negative rotation about +X.
		_spin[i].rotation.x = -fmod(s.wheel_spin_angle[i], TAU)
	# Steering wheel turns anticlockwise (seen by the driver) for a left turn.
	if is_seven():
		_seven.pose(_corner)
	elif _range != null:
		_range.pose(_corner)
	_dash().apply(s, s.steering_angle * steering_ratio)


# --------------------------------------------------------------------- driver --

## Where a driver sits and what they hold, in the car's frame. Every car body that wants a driver gives this:
##   hip      hip joint; eye: the eyes; lean: how far the back leans rearwards [rad]
##   wheel    the node that turns with the steering, rim in its XY plane, +Z towards the driver; rim_r: middle of the rim
##   lever    centre of the gear knob; paddles: gears change at the wheel, so the hand stays there; handbrake: optional
##   pedals   [clutch, brake, throttle], centre of each pad
##   elbows   optional: how far the elbows point outwards (0.62; near 0 in a narrow car)
##   left_brake  optional: the left foot brakes and the right one stays on the throttle; belts: false for none
##   closed   a roof or a cage in the way of climbing over the door
func driver_fit() -> Dictionary:
	var parts: Dictionary = look.get("parts", {})
	if is_seven():
		var f := _seven.cockpit.driver_fit() as Dictionary
		f.closed = String(parts.get("roll_bar", "")).contains("cage")
		return f
	if _range != null:
		return _range.driver_fit()
	var road := bool(look.get("road", false))
	var f := {"hip": Vector3(SEAT_X, 0.385, 0.800), "eye": EYE_ESTIMATED, "lean": 0.17, "wheel": _cockpit.wheel_node(), "rim_r": Cockpit.RIM_R,
		"lever": Vector3(0, 0.598, 0.318) if road else Vector3(-0.036, 0.712, 0.357), "paddles": not road,
		"pedals": [Vector3(-0.48, 0.300, -0.110), Vector3(-0.37, 0.300, -0.110), Vector3(-0.27, 0.290, 0.040)],
		"closed": not road or String(parts.get("roof", "")) in ["rf", "chassis.rally_hardtop"] or parts.has("roll_bar")}
	if road:
		f.handbrake = Vector3(0.068, 0.484, 0.385)
	return f


## Puts the driver in the seat, or takes them out.
func seat_driver(on: bool, accent := Color(0, 0, 0, 0)) -> void:
	if on and driver == null:
		driver = DriverFigure.new()
		add_child(driver)
	if driver == null:
		return
	driver.visible = on
	if accent.a > 0.0:
		driver.accent = accent
	_seated = null
	_fit_driver()


func driver_seated() -> bool:
	return driver != null and driver.visible


func _fit_driver() -> void:
	if not driver_seated():
		return
	_seated = DriverSeated.new(driver_fit())
	driver.helmet = _range.is_race(look.get("parts", {})) if _range != null else car_key(look) != "road"
	driver.belted = driver.helmet and bool(_seated.fit.get("belts", true))
	pose_driver(0.0, 0, 0.0)


## What the driver's feet and the handbrake do (0..1 each).
func set_pedals(clutch: float, brake: float, throttle: float, handbrake: float) -> void:
	_pedal_in = Vector3(clutch, brake, throttle)
	_handbrake_in = handbrake


## The driver as they sit now. wheel_angle: steering wheel, + = left [rad].
func pose_driver(wheel_angle: float, gear: int, delta: float) -> DriverPose:
	var column: Node3D = _seated.fit.wheel.get_parent()
	var at := column.transform
	var up := column.get_parent()
	while up != self:                            # step by step: far from the map's middle the global way is too coarse
		at = (up as Node3D).transform * at
		up = up.get_parent()
	var p := _seated.step(at, wheel_angle, gear, _pedal_in, _handbrake_in, delta)
	driver.show_pose(p)
	return p


## Once a frame, after apply_state.
func move_driver(s: VehicleState, delta: float) -> void:
	if driver_seated() and _seated != null:
		pose_driver(s.steering_angle * steering_ratio, s.gear, delta)


## Brake lights from the brake input (0..1).
func set_brake(b: float) -> void:
	_tail_mat.emission_energy_multiplier = _tail_base + 3.0 * clampf(b * 4.0, 0.0, 1.0)


## Headlamps lit or not; the tail lamps glow with them.
func set_lamps(on: bool) -> void:
	if _range != null:
		_range.raise_lamps(on)
	_tail_base = 1.5 if on else 0.6
	_head_mat.emission_energy_multiplier = 5.0 if on else _head_idle
	_lamp_mat.emission_energy_multiplier = 6.0 if on else 0.15


## Where wheel i meets the ground at the design pose, before lowering (frame of VehicleState).
func corner_point(i: int) -> Vector3:
	return _corner_base[i]


## The car as drawn, for contact: reach to the nose and the tail from the middle of the wheelbase, half the width without
## mirrors, and the points of the underside that meet the ground first (frame of VehicleState).
func body_shape() -> Dictionary:
	var box := AABB()
	var inv := global_transform.affine_inverse()
	for mi: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or (driver != null and driver.is_ancestor_of(mi)) or not mi.is_visible_in_tree() or mi.get_parent().is_queued_for_deletion() or _corner.any(func(c: Node3D) -> bool: return c.is_ancestor_of(mi)):
			continue
		box = box.merge((inv * mi.global_transform) * mi.mesh.get_aabb())
	var under := PackedVector3Array()
	var low := _lowered()
	for p: Vector3 in _range.underside() if _range != null else SevenBody.UNDERSIDE if is_seven() else UNDERSIDE:
		under.append(low * p)
		under.append(low * Vector3(-p.x, p.y, p.z))
	return {"front": -box.position.z, "rear": box.end.z, "half_width": _range.half_width() if _range != null else SevenBody.HALF_WIDTH_ALL if is_seven() else BODY_HALF_WIDTH, "under": under, "height": box.end.y,
		"mirrors": _range.mirrors() if _range != null else Vector2.ZERO if is_seven() else MIRRORS}


## Tells the sim's adapter what to test against walls and the ground. After every UseSpec or change of parts.
func give_shape(sim: Node) -> void:
	var b := body_shape()
	sim.SetBodyShape(b.front, b.rear, b.half_width, b.mirrors, b.under, b.height)


## For CarFar: a material by its key, wheel i's frame without its spin, and what belongs to the wheels.
func material(key: StringName) -> Material:
	return _mats.get(key)


func wheel_frame(i: int) -> Transform3D:
	return _corner[i].global_transform


## Meshes that a crash can bend: the body with what is bolted to it, not wheels, driver, or what a hand turns.
func dent_parts() -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for mi: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or not mi.is_visible_in_tree() or mi.name == &"Far" or CarFar._under_deletion(mi, self) or CarFar._in_driver(mi, self) or _corner.any(func(c: Node3D) -> bool: return c.is_ancestor_of(mi)):
			continue
		if mi.get_parent() == self or _extras.is_ancestor_of(mi) or mi.get_parent() == _range or mi.get_parent() == _seven:
			out.append(mi)
	return out


func paint_colour() -> Color:
	return (_mats[&"body"] as ShaderMaterial).get_shader_parameter(&"base_color")


func is_wheel_part(n: Node) -> bool:
	return _corner.any(func(c: Node3D) -> bool: return c.is_ancestor_of(n)) and n.name != &"Wing"


func wheel_centre_global(i: int) -> Vector3:
	return _corner[i].global_position


func _place_wheels_static() -> void:
	var up := _lowered().affine_inverse()
	for i in _corner.size():
		_corner[i].position = up * (_corner_base[i] + Vector3(0.0, wheel_radius if i < 2 else rear_wheel_radius, 0.0))
	if is_seven() and _seven != null:
		_seven.pose(_corner)
	elif _range != null:
		_range.pose(_corner)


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
	# Cockpit cloths and leathers: colour, roughness, sheen, size of the pattern [m], depth, kind (trim.gdshader).
	for t: Array in [[&"dash", Color(0.066, 0.066, 0.071), 0.88, 0.20, 0.0010, 0.14, 0], [&"roll", Color(0.078, 0.074, 0.075), 0.62, 0.32, 0.0014, 0.14, 0],
			[&"leather", Color(0.070, 0.067, 0.068), 0.52, 0.38, 0.0014, 0.13, 0], [&"leather_mid", Color(0.088, 0.085, 0.088), 0.72, 0.28, 0.0040, 0.30, 1],
			[&"doorcard", Color(0.082, 0.082, 0.087), 0.72, 0.25, 0.0014, 0.14, 0], [&"carpet", Color(0.055, 0.055, 0.059), 1.0, 0.10, 0.0030, 0.40, 2],
			[&"suede", Color(0.060, 0.060, 0.065), 1.0, 0.15, 0.0020, 0.20, 2], [&"seat", Color(0.085, 0.090, 0.105), 0.92, 0.18, 0.0035, 0.35, 1],
			[&"grip", Color(0.15, 0.155, 0.17), 0.95, 0.18, 0.0035, 0.35, 1]]:
		var m := ShaderMaterial.new()
		m.shader = preload("res://godot/assets/car/trim.gdshader")
		var names := [&"color", &"rough", &"spec", &"grain", &"depth", &"kind"]
		for i in names.size():
			m.set_shader_parameter(names[i], t[i + 1])
		_mats[t[0]] = m
	_mats[&"amber"] = _mat(Color(0.90, 0.36, 0.02), 0.2)
	_mats[&"stitch"] = _mat(Color(0.55, 0.06, 0.06), 0.8)
	_mats[&"gauge"] = _mat(Color(0.012, 0.012, 0.014), 0.7)
	_mats[&"screen"] = _mat(Color(0.010, 0.013, 0.020), 0.12)
	var lit_accent := StandardMaterial3D.new()
	lit_accent.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lit_accent.albedo_color = Color(0.85, 0.16, 0.10)
	_mats[&"accent_lit"] = lit_accent
	_mats[&"interior"] = _mat(Color(0.12, 0.12, 0.13), 0.85)
	_mats[&"pad"] = _mat(Color(0.15, 0.15, 0.16), 0.95)          # soft dash top, no glare
	_mats[&"fascia"] = _mat(Color(0.085, 0.086, 0.092), 0.75)
	_mats[&"alu"] = _mat(Color(0.62, 0.64, 0.67), 0.38, 0.6)
	_mats[&"accent"] = _mat(Color(0.95, 0.42, 0.04), 0.5)          # the livery's orange
	_mats[&"red"] = _mat(Color(0.75, 0.05, 0.04), 0.45)
	_mats[&"green"] = _mat(Color(0.08, 0.55, 0.18), 0.45)
	_mats[&"blue"] = _mat(Color(0.05, 0.25, 0.70), 0.45)
	_mats[&"yellow"] = _mat(Color(0.90, 0.72, 0.05), 0.45)
	_mats[&"cage"] = _mat(Color(0.55, 0.57, 0.6), 0.40)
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
	for soft in [&"pad", &"fascia", &"seam"]:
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
	_mats[&"tail_dim"] = _mat(Color(0.45, 0.02, 0.02), 0.25)
	_lamp_mat = _mat(Color(0.80, 0.86, 0.92), 0.06, 0.3)
	_lamp_mat.emission_enabled = true
	_lamp_mat.emission = Color(1.0, 0.96, 0.88)
	_lamp_mat.emission_energy_multiplier = 0.15
	_mats[&"lamp"] = _lamp_mat
	var drl := _mat(Color(0.92, 0.95, 1.0), 0.2)       # running lights: always on
	drl.emission_enabled = true
	drl.emission = Color(0.90, 0.95, 1.0)
	drl.emission_energy_multiplier = 1.4
	_mats[&"drl"] = drl
	for l: Array in [[&"lens", Color(0.85, 0.92, 0.95, 0.10)], [&"lens_red", Color(0.22, 0.005, 0.01, 0.50)]]:
		var m := _mat(l[1], 0.05)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.metallic_specular = 0.7
		_mats[l[0]] = m
	CarDecals.materials(_mats)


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
	var mi := k.node(node_name)
	parent.add_child(mi)
	tri_count += k.triangle_count()
	return mi


# ----------------------------------------------------------------------- body --

func _build_mx5_body() -> void:
	_add_mesh(self, CarShell.kit(_mats), "Body")
	if _trim_kit == null:                        # the same for every car: built once, then shared
		_trim_kit = _kit()
		_build_screen(_trim_kit)
		for sgn: float in [-1.0, 1.0]:
			_build_mirror(_trim_kit, sgn)
	_add_mesh(self, _trim_kit.share(_mats), "Screen")


## Clear windscreen in a frame of body colour with a dark inner lining, cowl and wipers.
func _build_screen(k: CarMeshKit) -> void:
	# Glass: base z -0.30 y 0.835, top z 0.18 y 1.13 (ASSUMED rake ~31 deg).
	const COLS := 12
	var base := PackedVector3Array()
	var topr := PackedVector3Array()
	for c in COLS + 1:
		var u := lerpf(-1.0, 1.0, float(c) / COLS)
		var bz := -0.305 + 0.075 * u * u
		base.append(Vector3(u * 0.70, skin_y(u * 0.70, bz) + 0.004, bz))
		topr.append(Vector3(u * 0.62, 1.13, 0.18 + 0.06 * u * u))
	k.grid(&"glass", [base, topr])
	# One frame up the left pillar, across and down the right one, with bent corners.
	var frame := PackedVector3Array()
	for t: float in [-0.03, 0.3, 0.6, 0.85]:
		frame.append(base[0].lerp(topr[0], t))
	frame.append(base[0].lerp(topr[0], 0.95) + Vector3(0.004, 0, 0))
	frame.append(topr[0].lerp(topr[1], 0.30))
	for c in range(1, COLS):
		frame.append(topr[c])
	for i in range(5, -1, -1):
		frame.append(Vector3(-frame[i].x, frame[i].y, frame[i].z))
	var out := Vector3(0, 0.852, -0.523)          # square to the glass
	k.sweep(&"body", frame, CarMeshKit.rounded_rect(0.021, 0.012, 0.009, 2), out, Transform3D(Basis.IDENTITY, out * 0.007))
	k.sweep(&"black", frame, CarMeshKit.rounded_rect(0.018, 0.011, 0.008, 2), out, Transform3D(Basis.IDENTITY, out * -0.010))
	# Cowl between the bonnet and the glass, with the two wipers lying on it.
	var cowl := PackedVector3Array()
	for p in base:
		cowl.append(Vector3(p.x, skin_y(p.x, -0.352) + 0.002, -0.352))
	k.grid(&"black", [cowl, base])
	k.tube(&"black", base, 0.008, 6)
	for x: float in [-0.50, 0.04]:
		var foot := Vector3(x, skin_y(x, -0.335) + 0.012, -0.335)
		var blade := PackedVector3Array()
		for i in 6:
			var bx := x + 0.02 + i * 0.090
			var u := bx / 0.70
			var bz := -0.305 + 0.075 * u * u
			blade.append(Vector3(bx, skin_y(bx, bz) + 0.030, bz + 0.030) + out * 0.006)
		k.tube(&"satin", PackedVector3Array([foot, foot.lerp(blade[3], 0.5) + out * 0.010, blade[3]]), 0.005, 5)
		k.tube(&"black", blade, 0.005, 5)
		k.cylinder(&"satin", 0.012, 0.014, 10, Transform3D(Basis(Vector3.BACK, PI * 0.5), foot))


## Height of the outer body skin at (x, z).
func skin_y(x: float, z: float) -> float:
	return CarShell.skin_y(x, z)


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


## z of the nose (front) or tail skin at (x, y).
func _end_z(x: float, y: float, front: bool) -> float:
	return CarShell.end_z(x, y, front)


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
	if slick and not is_mx5():
		half = half.slice(0, 7)                 # no grooves
	var section := PackedVector2Array()
	for p: Vector2 in half:
		section.append(Vector2(p.x, -p.y))
	for n in range(half.size() - 1, -1, -1):
		section.append(half[n])
	k.lathe(&"tyre", section, 48)
	if is_mx5() and not bool(look.get("road", false)) and not style.has("blocks"):
		CarDecals.tyre(k, half[1], half[2])
	if style.has("blocks"):
		for n in 30:                          # open tread: staggered blocks standing 7 mm proud
			for row in 3:
				var b := Basis(Vector3.RIGHT, TAU * (n + 0.5 * (row % 2)) / 30.0)
				k.box(&"tyre", Vector3(hw * 0.5, 0.014, 0.040), Transform3D(b, b * Vector3((row - 1) * hw * 0.64, r - 0.001, 0)))
	if _range is KartBody:                     # no brakes in the wheels: one disc on the rear axle
		KartBody.wheel(k, style)
		RangeBody._move(k, &"black", &"tyre")
		RangeBody._move(k, &"alu", &"rim")
		_add_mesh(holder, k, "Wheel")
		_wheel_nodes.append(holder)
		return
	CarWheelStyles.build(k, style, rim_r)
	# Brake disc and hat, inboard of the spokes.
	var disc_r := float(style.get("disc_r", DISC_RADIUS))
	var big := brakes.contains("big_brake") and not brakes.contains("little")
	if big and i < 2:
		_big_disc(k)
	else:
		k.cylinder(&"disc", disc_r, 0.012 if brakes.contains("solid") else 0.025, 32, Transform3D(Basis.IDENTITY, Vector3(-0.02, 0, 0)))
		k.cylinder(&"disc", 0.075, 0.03, 20, Transform3D(Basis.IDENTITY, Vector3(0.0, 0, 0)))
	if _range != null:                         # fewer materials, fewer draw calls
		for m: Array in [[&"black", &"tyre"], [&"alu", &"rim"]]:
			RangeBody._move(k, m[0], m[1])
	_add_mesh(holder, k, "Wheel")
	# Caliper: on the upright (steers, does not spin), behind the axle.
	var ck := _kit()
	var phi := deg_to_rad(35.0)
	var key := &"caliper" if i < 2 or big else &"caliper_rear"
	var cx := (0.02 if left else -0.02)
	if big:
		_piston_caliper(ck, key, BIG_DISC_RADIUS if i < 2 else DISC_RADIUS, cx, -1.0 if left else 1.0, phi, 2 if i < 2 else 1)
	elif i < 2 or not is_seven():
		var multi := is_seven() or brakes.contains("little_big") or brakes.contains("brembo")
		_piston_caliper(ck, key, disc_r, cx, -1.0 if left else 1.0, phi, 2 if i < 2 and multi and not brakes.contains("solid") else 1)
	else:
		ck.box(key, Vector3(0.06, 0.13 if i < 2 else 0.09, 0.05),
			Transform3D(Basis(Vector3.RIGHT, -phi), Vector3(cx, (disc_r - 0.02) * sin(phi), (disc_r - 0.02) * cos(phi))))
	if _range != null:
		RangeBody._move(ck, &"alu", key)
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
