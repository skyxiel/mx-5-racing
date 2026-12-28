class_name DragDriver
extends RefCounted
## The other driver on a drag strip: throttle, gears and a hand on the wheel, on the same physics as the player's car.
## skill 0..1 says how close to the tyres' best slip it stays and how early or late it changes up.

const SHIFT_GAP_S := 0.3

var skill := 0.5
var _spin_was := 0.0
var _wait := 0.0
var _c := VehicleControls.new()


func restart(st: VehicleState) -> void:
	_spin_was = st.wheel_spin_angle[2] + st.wheel_spin_angle[3]
	_wait = 0.0


## At the lights: on the brake, holding the revs it leaves with, however long the lights take.
func wait_controls(st: VehicleState, sim: Node) -> VehicleControls:
	var revs := lerpf(0.5, 0.75, skill) * float(sim.RevLimitRpm)      # too few and the car bogs down
	_c.throttle = clampf((revs - st.engine_rpm) / 800.0 + 0.12, 0.0, 0.7)
	_c.brake = 1.0
	_c.clutch = 1.0
	_c.steering = 0.0
	return _c


## Full speed ahead. side: metres left of its lane; ahead: the way of the strip. Returns the gear change, controls() has the rest.
func drive(st: VehicleState, sim: Node, side: float, ahead: Vector3, dt: float, finished: bool) -> int:
	var spin := st.wheel_spin_angle[2] + st.wheel_spin_angle[3]
	var wheel := (spin - _spin_was) / dt * 0.5 * float(sim.UnloadedRadiusRearM)
	_spin_was = spin
	var fwd := -Basis(st.orientation).z
	var off := atan2(fwd.cross(ahead).y, fwd.dot(ahead))        # + = the strip runs to the left of the nose
	_c.steering = clampf(-(off * 1.2 - side * 0.04) / float(sim.SteerLockRad), -0.4, 0.4)
	_c.clutch = 0.0
	if finished:
		_c.throttle = 0.0
		_c.brake = 0.45 if st.speed > 0.5 else 1.0
		return -1 if st.engine_rpm < 2500.0 and st.gear > 1 else 0
	_c.brake = 0.0
	var slip := absf(wheel) - st.speed
	var most := lerpf(0.05, 0.11, skill) * maxf(st.speed, 5.0) + 0.4
	_c.throttle = clampf(1.0 - (slip - most) / most, 0.15, lerpf(0.86, 1.0, skill))
	_wait -= dt
	if st.engine_rpm > lerpf(0.86, 0.965, skill) * float(sim.RevLimitRpm) and slip < 1.5 * most and st.speed > 6.0 and _wait <= 0.0:   # not while the wheels or the clutch still slip
		_wait = SHIFT_GAP_S
		return 1
	return 0


func controls() -> VehicleControls:
	return _c
