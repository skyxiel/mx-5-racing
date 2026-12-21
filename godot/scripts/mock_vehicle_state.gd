class_name MockVehicleState
extends RefCounted
## !!! FAKE DATA — FOR DISPLAY TESTING ONLY. THIS IS NOT PHYSICS. !!!
##
## Produces scripted VehicleState snapshots so the cameras and HUD can be built
## before the C++ physics library exists. The "car" follows a circle with a
## made-up speed profile; rpm, gear, steering and suspension are cosmetic
## formulas chosen only to make the instruments move. None of these numbers are
## Mazda data and none of them must ever be used for validation.
##
## Call step(dt) with a FIXED dt (the caller owns the accumulator), exactly as
## the real physics library will be driven.

# --- All values below: PLACEHOLDER (display test only, no RESEARCH_REGISTER id) ---
const CIRCLE_RADIUS := 60.0          ## [m] radius of the scripted path
const BASE_SPEED := 22.0             ## [m/s] mean speed of the scripted profile
const SPEED_SWING := 10.0            ## [m/s] +/- variation of the profile
const SPEED_PERIOD := 12.0           ## [s] period of the speed variation
const WHEEL_RADIUS := 0.30           ## [m] for the cosmetic spin angle only
const WHEELBASE := 2.3               ## [m] for the cosmetic steering angle only
const SECTOR_COUNT := 3
## Fake gear bands [m/s] and an rpm-per-(m/s) factor per gear. Invented so the
## gear and rpm displays exercise their full range. NOT MX-5 ratios.
const GEAR_UPSHIFT_SPEED: Array[float] = [0.0, 9.0, 15.0, 21.0, 27.0, 1.0e9]
const FAKE_RPM_PER_MPS: Array[float] = [0.0, 600.0, 380.0, 280.0, 225.0, 190.0]
const FAKE_IDLE_RPM := 900.0

var _state := VehicleState.new()
var _path_angle := 0.0   ## [rad] angle travelled round the circle


func _init() -> void:
	_update_pose()
	_state.gear = 1


## Advance the fake state by one fixed step of `dt` seconds.
func step(dt: float) -> void:
	var s := _state
	s.sim_time += dt

	s.speed = BASE_SPEED + SPEED_SWING * sin(TAU * s.sim_time / SPEED_PERIOD)
	var prev_angle := _path_angle
	_path_angle += s.speed * dt / CIRCLE_RADIUS
	_update_pose()

	# Cosmetic wheel spin: rolling without slip, theta += v/r * dt.
	for i in VehicleState.WHEEL_COUNT:
		s.wheel_spin_angle[i] += s.speed / WHEEL_RADIUS * dt
	# Cosmetic steering: kinematic (Ackermann-free) angle for the circle, left turn.
	s.steering_angle = atan(WHEELBASE / CIRCLE_RADIUS)
	# Cosmetic suspension: small out-of-phase bob so the wheels visibly move.
	for i in VehicleState.WHEEL_COUNT:
		s.suspension_travel[i] = 0.02 * sin(TAU * 1.3 * s.sim_time + i * 1.7)

	# Fake gearbox: pick a gear from speed bands, rpm proportional to speed.
	var g := 1
	while g < 5 and s.speed > GEAR_UPSHIFT_SPEED[g]:
		g += 1
	s.gear = g
	s.engine_rpm = maxf(FAKE_IDLE_RPM, s.speed * FAKE_RPM_PER_MPS[g])

	# Timing: one lap per full circle, sectors are equal arcs.
	s.lap_time += dt
	s.sector_time += dt
	if floori(_path_angle / TAU) > floori(prev_angle / TAU):
		s.last_lap_time = s.lap_time
		s.lap_number += 1
		s.lap_time = 0.0
	var sector := int(fposmod(_path_angle, TAU) / (TAU / SECTOR_COUNT))
	if sector != s.sector_index:
		s.sector_index = sector
		s.sector_time = 0.0


## Snapshot of the latest step (a copy, so callers can keep it).
func get_state() -> VehicleState:
	return _state.copy()


func _update_pose() -> void:
	# Counter-clockwise (left-hand) circle seen from above, centred on the origin.
	# Position on the circle, starting at (R, 0, 0).
	var a := _path_angle
	_state.position = Vector3(CIRCLE_RADIUS * cos(a), 0.0, -CIRCLE_RADIUS * sin(a))
	# Heading: the tangent direction. Godot's forward is -Z, so the yaw about +Y
	# that points -Z along the tangent (-sin a, 0, -cos a) is simply `a`.
	_state.orientation = Quaternion(Vector3.UP, a)
	_state.velocity = Vector3(-sin(a), 0.0, -cos(a)) * _state.speed
