class_name StandInVehicle
extends RefCounted
## !!! STAND-IN DRIVING MODEL — NOT THE PHYSICS. DELETE WHEN THE C++ CORE LANDS. !!!
##
## Exists only so a controller can be tried on the test track before the C++
## physics library and its GDExtension binding exist. It turns VehicleControls
## into a VehicleState with a deliberately crude kinematic model:
##   - longitudinal: point mass, F = engine torque x overall ratio / r, minus
##     brake, rolling resistance and drag;
##   - lateral: kinematic bicycle (yaw rate = v tan(delta) / L), with the yaw
##     rate capped so lateral acceleration never exceeds a fixed limit.
## No tyres, no slip, no load transfer, no suspension. It cannot spin, slide or
## understeer realistically and must never be used for validation, tuning or
## lap-time comparison. Same interface idea as the future binding (ADR-003):
## controls in, VehicleState out, one fixed step at a time.
##
## Frame: Godot world (Y up, -Z forward); flat ground (y = 0).

# --- Values from docs/VEHICLE_SPECIFICATION.md (tag, register id) ---
const MASS := 1122.6                 ## [kg] ASSUMPTION, RR-001 3.13.1
const WHEELBASE := 2.310             ## [m] VERIFIED (limit), RR-001 3.4.4
const WHEEL_RADIUS := 0.305          ## [m] ASSUMPTION, RR-003 (unloaded)
## Overall ratios gear 1..6 [-]: ASSUMPTION, RR-002 (index 0 unused).
const OVERALL_RATIO: Array[float] = [0.0, 8.287, 6.354, 5.144, 4.382, 3.841, 3.455]
const LIMITER := 785.40              ## [rad/s] 7500 rpm, VERIFIED (road), RR-005
## Two published torque points [rad/s, N m], VERIFIED (road), RR-005/RR-006.
const TORQUE_PT_1 := Vector2(418.88, 204.73)
const TORQUE_PT_2 := Vector2(733.04, 184.1)
## Max road-wheel angle [rad]: road steering 2.7 turns lock-to-lock at 15.5:1
## (RR-005) -> 1.35 turns x 2 pi / 15.5 = 0.547 rad. Derived, ASSUMPTION for Cup.
const MAX_ROAD_WHEEL_ANGLE := 1.35 * TAU / 15.5

# --- Stand-in values: PLACEHOLDER, invented to make it drivable, no source ---
const IDLE := 94.25                  ## [rad/s] 900 rpm
const REVERSE_RATIO := 8.287         ## reuses 1st; real reverse ratio unknown
const DRIVELINE_EFFICIENCY := 0.9
const LOW_RPM_TORQUE_FACTOR := 0.7   ## torque at idle as fraction of point 1 (G-03 shape unknown)
const CDA := 0.75                    ## [m^2] drag area (G-08 open)
const AIR_DENSITY := 1.225           ## [kg/m^3] ISA sea level
const ROLLING_COEFF := 0.015
const GRASS_ROLLING_COEFF := 0.12
const MAX_BRAKE_DECEL := 11.0        ## [m/s^2] at full pedal (G-07 open)
const MAX_LAT_ACCEL := 12.0          ## [m/s^2] grip cap on asphalt (G-01 open)
const GRASS_LAT_ACCEL := 5.0         ## [m/s^2] grip cap on grass
const G := 9.81                      ## [m/s^2]

var on_grass := false                ## set by the scene each step from the track

var _s := VehicleState.new()
var _yaw := 0.0                      ## [rad] about +Y, + = left
var _v := 0.0                        ## [m/s] signed, along the heading
var _omega_e := IDLE                 ## [rad/s] engine speed (display)
var _a_long := 0.0
var _a_lat := 0.0


func reset(position: Vector3, yaw: float) -> void:
	_s = VehicleState.new()
	_s.position = Vector3(position.x, 0.0, position.z)
	_yaw = yaw
	_v = 0.0
	_omega_e = IDLE
	_s.gear = 1
	_write_pose()


## Advance one fixed step. `shift` is the latched gear request for this step
## (+1 up, -1 down, 0 none), so a press is applied exactly once (ADR-003).
func step(dt: float, c: VehicleControls, shift: int) -> void:
	var s := _s
	s.sim_time += dt
	_shift(shift)

	var r := WHEEL_RADIUS
	var drive_engaged := s.gear != 0 and c.clutch < 0.5
	var ratio := REVERSE_RATIO if s.gear < 0 else (OVERALL_RATIO[s.gear] if s.gear > 0 else 0.0)

	# Engine speed: tied to wheel speed when engaged (never below idle: pretend
	# the clutch slips at low speed); free-revving with throttle otherwise.
	if drive_engaged:
		_omega_e = maxf(IDLE, absf(_v) / r * ratio)
	else:
		var target := IDLE + c.throttle * (LIMITER - IDLE)
		_omega_e = lerpf(_omega_e, target, 1.0 - exp(-dt / 0.15))

	var f_drive := 0.0
	if drive_engaged and _omega_e < LIMITER:
		var torque := _torque_at(_omega_e) * c.throttle
		f_drive = torque * ratio * DRIVELINE_EFFICIENCY / r * signf(s.gear)

	var crr := GRASS_ROLLING_COEFF if on_grass else ROLLING_COEFF
	var f_resist := crr * MASS * G + 0.5 * AIR_DENSITY * CDA * _v * _v + c.brake * MASS * MAX_BRAKE_DECEL
	# Resistances oppose the motion (or, at rest, the drive). They can stop the
	# car but never push it backwards: crossing zero clamps to rest.
	var v_old := _v
	var dir := signf(_v) if absf(_v) > 1.0e-4 else signf(f_drive)
	if dir == 0.0:
		_v = 0.0
	else:
		_v += (f_drive - dir * f_resist) / MASS * dt
		if signf(_v) != dir:
			_v = 0.0
	_a_long = (_v - v_old) / dt

	# Steering: controls +1 = right, VehicleState + = left (rotation about +Y).
	var delta := -c.steering * MAX_ROAD_WHEEL_ANGLE
	var yaw_rate := _v * tan(delta) / WHEELBASE
	var lat_cap := GRASS_LAT_ACCEL if on_grass else MAX_LAT_ACCEL
	if absf(_v) > 0.1:
		yaw_rate = clampf(yaw_rate, -lat_cap / absf(_v), lat_cap / absf(_v))
	_a_lat = _v * yaw_rate
	_yaw += yaw_rate * dt
	var fwd := Vector3(-sin(_yaw), 0.0, -cos(_yaw))
	s.position += fwd * _v * dt

	s.steering_angle = delta
	s.speed = absf(_v)
	s.velocity = fwd * _v
	s.engine_rpm = _omega_e * 60.0 / TAU
	for i in VehicleState.WHEEL_COUNT:
		s.wheel_spin_angle[i] += _v / r * dt
	# Cosmetic only: wheels move a little with acceleration so the display path
	# (state -> suspension visual) is exercised. Not a suspension model.
	for i in VehicleState.WHEEL_COUNT:
		var front := 1.0 if i < 2 else -1.0
		var left := 1.0 if i % 2 == 0 else -1.0
		s.suspension_travel[i] = clampf(-0.003 * _a_long * front + 0.003 * _a_lat * -left, -0.04, 0.04)
	_write_pose()


func get_state() -> VehicleState:
	return _s.copy()


func _shift(shift: int) -> void:
	if shift > 0:
		_s.gear = mini(_s.gear + 1, 6)
	elif shift < 0:
		# Reverse only when (almost) stopped.
		if _s.gear > 0 or absf(_v) < 1.0:
			_s.gear = maxi(_s.gear - 1, -1)


## Full-load torque [N m]: straight lines through the two published points,
## held flat above point 2, falling linearly to LOW_RPM_TORQUE_FACTOR at idle.
## The shape is a PLACEHOLDER (gap G-03).
func _torque_at(w: float) -> float:
	if w <= TORQUE_PT_1.x:
		var f := clampf((w - IDLE) / (TORQUE_PT_1.x - IDLE), 0.0, 1.0)
		return TORQUE_PT_1.y * lerpf(LOW_RPM_TORQUE_FACTOR, 1.0, f)
	if w <= TORQUE_PT_2.x:
		return lerpf(TORQUE_PT_1.y, TORQUE_PT_2.y, (w - TORQUE_PT_1.x) / (TORQUE_PT_2.x - TORQUE_PT_1.x))
	return TORQUE_PT_2.y


func _write_pose() -> void:
	_s.orientation = Quaternion(Vector3.UP, _yaw)
