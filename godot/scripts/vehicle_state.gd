class_name VehicleState
extends RefCounted
## Plain-data snapshot of the vehicle, as the display layer sees it.
##
## This is the shape the future C++ physics library (through the GDExtension)
## will fill once per fixed step. Godot only READS it to draw the car, move the
## cameras and update the HUD; it never computes vehicle dynamics (§19, CLAUDE.md).
##
## Units: SI throughout (m, m/s, rad, s). Conversions (km/h, degrees) happen only
## at the display boundary, e.g. in the HUD.
##
## Frame: Godot world frame (Y up, -Z forward, metres). The physics library's own
## convention (e.g. ISO 8855: x forward, y left, z up) is not decided yet; when it
## is, the conversion belongs in the GDExtension binding, not here.
##
## Wheel arrays are indexed FL, FR, RL, RR (see WHEEL_* constants).

const WHEEL_FL := 0
const WHEEL_FR := 1
const WHEEL_RL := 2
const WHEEL_RR := 3
const WHEEL_COUNT := 4

## Body reference point in the world [m].
var position: Vector3 = Vector3.ZERO
## Body orientation in the world (unit quaternion).
var orientation: Quaternion = Quaternion.IDENTITY
## Body velocity in the world [m/s].
var velocity: Vector3 = Vector3.ZERO
## Magnitude of velocity [m/s]. Kept separately because physics may define it
## differently (e.g. along the body's longitudinal axis).
var speed: float = 0.0
## Engine speed [rev/min]. Stays in rpm because that is how engines are specified;
## rad/s = rpm * TAU / 60.
var engine_rpm: float = 0.0
## Selected gear: -1 = reverse, 0 = neutral, 1..n = forward gears.
var gear: int = 0
## Accumulated wheel spin angle about each axle [rad]. Not wrapped, so
## interpolating between two steps never jumps across 2*pi.
var wheel_spin_angle: PackedFloat64Array = PackedFloat64Array([0.0, 0.0, 0.0, 0.0])
## Suspension travel per corner [m], positive = compression (bump).
var suspension_travel: PackedFloat64Array = PackedFloat64Array([0.0, 0.0, 0.0, 0.0])
## Road-wheel steering angle [rad], positive = left (Godot: rotation about +Y).
var steering_angle: float = 0.0

## Timing. Lap 1 is the first lap; sectors are 0-based.
var lap_number: int = 1
var lap_time: float = 0.0          ## Current lap elapsed [s]
var sector_index: int = 0
var sector_time: float = 0.0       ## Current sector elapsed [s]
var last_lap_time: float = -1.0    ## Previous lap [s]; negative = none yet

## Simulation time of this snapshot [s].
var sim_time: float = 0.0


func copy() -> VehicleState:
	var s := VehicleState.new()
	s.position = position
	s.orientation = orientation
	s.velocity = velocity
	s.speed = speed
	s.engine_rpm = engine_rpm
	s.gear = gear
	s.wheel_spin_angle = wheel_spin_angle.duplicate()
	s.suspension_travel = suspension_travel.duplicate()
	s.steering_angle = steering_angle
	s.lap_number = lap_number
	s.lap_time = lap_time
	s.sector_index = sector_index
	s.sector_time = sector_time
	s.last_lap_time = last_lap_time
	s.sim_time = sim_time
	return s


## Blend two physics snapshots for display. `alpha` in [0, 1] is how far the
## render time lies between step `a` (older) and step `b` (newer).
## Continuous quantities are interpolated; discrete ones (gear, lap, sector)
## come from `b`. Timers are only blended inside the same lap/sector, otherwise
## they would sweep backwards across a reset.
static func interpolate(a: VehicleState, b: VehicleState, alpha: float) -> VehicleState:
	var s := b.copy()
	s.position = a.position.lerp(b.position, alpha)
	s.orientation = a.orientation.slerp(b.orientation, alpha)
	s.velocity = a.velocity.lerp(b.velocity, alpha)
	s.speed = lerpf(a.speed, b.speed, alpha)
	s.engine_rpm = lerpf(a.engine_rpm, b.engine_rpm, alpha)
	s.steering_angle = lerpf(a.steering_angle, b.steering_angle, alpha)
	s.sim_time = lerpf(a.sim_time, b.sim_time, alpha)
	for i in WHEEL_COUNT:
		s.wheel_spin_angle[i] = lerpf(a.wheel_spin_angle[i], b.wheel_spin_angle[i], alpha)
		s.suspension_travel[i] = lerpf(a.suspension_travel[i], b.suspension_travel[i], alpha)
	if a.lap_number == b.lap_number:
		s.lap_time = lerpf(a.lap_time, b.lap_time, alpha)
		if a.sector_index == b.sector_index:
			s.sector_time = lerpf(a.sector_time, b.sector_time, alpha)
	return s
