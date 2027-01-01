class_name Flight
extends RefCounted
## How the drone flies. No scene, input or drawing in here, so it can go back into the racing game as it is.
##
## SI units. Steps of 1/240 s whatever the frame rate; the picture is drawn between the last two steps, so it stays smooth.
## Figures marked GUIDE follow a UK drone shop's guide to 5-inch freestyle drones (thrust 8 to 10 times the weight, about
## 150 km/h flat out, read 2027-01-01). Everything else is ASSUMED, chosen for feel on a pad.

const STEP := 1.0 / 240.0
const G := 9.81
const RADIUS := 0.16                 ## [m] the drone against walls
const CRASH_SPEED := 9.0             ## [m/s] straight into something: harder than this is a crash, softer is a bump
const LEVEL_ANGLE := 55.0            ## [deg] self-levelling, full stick
const RATE_MID := 70.0               ## [deg/s] per full stick, near the middle
const RATE_MAX := Vector3(480.0, 300.0, 520.0)    ## [deg/s] full stick: pitch, yaw, roll
const RATE_EXPO := 0.35

## gravity: times the real one. power: full thrust, in real drone weights. fade: [m/s] airflow through the propellers at which
## they stop pushing (0 = never). edge, flat: air drag [1/m] edge on and flat on. slow: drag [1/s] at low speed.
## cut: how sharply the lift goes as the stick comes down from the middle (1 = evenly). motor, turn: [s] to answer.
const FEELS := {
	"Floaty (racing game)": {"gravity": 1.0, "power": 4.5, "fade": 0.0, "edge": 0.022, "flat": 0.022, "slow": 0.12, "cut": 1.0, "motor": 0.05, "turn": 0.045},
	"Real": {"gravity": 1.0, "power": 9.0, "fade": 60.0, "edge": 0.016, "flat": 0.020, "slow": 0.02, "cut": 2.2, "motor": 0.03, "turn": 0.03},
	"Heavy": {"gravity": 1.5, "power": 9.0, "fade": 60.0, "edge": 0.016, "flat": 0.020, "slow": 0.02, "cut": 2.2, "motor": 0.03, "turn": 0.03},
}

var feel: Dictionary = (FEELS["Heavy"] as Dictionary).duplicate()
var stick_speed := 1.0               ## times the turn rates
var self_level := false
var position := Vector3.ZERO
var velocity := Vector3.ZERO
var attitude := Quaternion.IDENTITY
var omega := Vector3.ZERO            ## [rad/s] in the drone's own axes
var thrust := G                      ## [m/s2]
var crashed := false
var touching := false
var hits := 0                        ## bumps and crashes so far
var space: PhysicsDirectSpaceState3D ## null: open air
var on_step := Callable()            ## called with (from, to) after every step
var _was_at := Vector3.ZERO
var _was_turned := Quaternion.IDENTITY
var _left := 0.0
var _ball := PhysicsShapeQueryParameters3D.new()


func _init() -> void:
	var s := SphereShape3D.new()
	s.radius = RADIUS
	_ball.shape = s


func place(at: Vector3, heading: float) -> void:
	position = at
	attitude = Quaternion(Vector3.UP, heading)
	velocity = Vector3.ZERO
	omega = Vector3.ZERO
	thrust = weight()
	crashed = false
	touching = false
	_left = 0.0
	_was_at = position
	_was_turned = attitude


func weight() -> float:
	return G * float(feel.gravity)


## [deg/s] for a stick at -1..1: gentle in the middle, fast at the end.
static func rate(stick: float, most: float) -> float:
	var a := absf(stick)
	var curve := a * (pow(a, 5.0) * RATE_EXPO + a * (1.0 - RATE_EXPO))
	return signf(stick) * (a * RATE_MID + maxf(most - RATE_MID, 0.0) * curve)


## [m/s2] A pad's stick springs to the middle, so the middle carries the weight of a level drone, whatever gravity is set to.
func thrust_for(stick: float) -> float:
	var w := weight()
	if stick < 0.0:
		return w * pow(1.0 + stick, float(feel.cut))
	return w + maxf(G * float(feel.power) - w, 0.0) * (0.45 * stick + 0.55 * stick * stick)


## sticks: x roll right, y pitch forward, z yaw right, w throttle up, all -1..1.
func advance(delta: float, sticks: Vector4) -> void:
	_left += minf(delta, 0.1)
	while _left >= STEP:
		_left -= STEP
		_was_at = position
		_was_turned = attitude
		_step(sticks)
		if on_step.is_valid():
			on_step.call(_was_at, position)


func drawn_position() -> Vector3:
	return _was_at.lerp(position, _left / STEP)


func drawn_attitude() -> Quaternion:
	return _was_turned.slerp(attitude, _left / STEP)


func _step(s: Vector4) -> void:
	if crashed:                             # motors off, it tumbles where it likes
		thrust = 0.0
	else:
		omega += (_wanted_turn(s) - omega) * (1.0 - exp(-STEP / float(feel.turn)))
		thrust += (thrust_for(s.w) - thrust) * (1.0 - exp(-STEP / float(feel.motor)))
	var turn := omega.length() * STEP
	if turn > 1e-9:
		attitude = (attitude * Quaternion(omega.normalized(), turn)).normalized()
	var v := attitude.inverse() * velocity  # the air, seen from the drone
	var push := thrust
	if feel.fade > 0.0:
		push *= clampf(1.0 - v.y / float(feel.fade), 0.0, 1.2)
	var drag := Vector3(v.x * feel.edge, v.y * feel.flat, v.z * feel.edge) * v.length() + v * float(feel.slow)
	velocity += (attitude * (Vector3.UP * push - drag) + Vector3.DOWN * weight()) * STEP
	_move(velocity * STEP)


func _wanted_turn(s: Vector4) -> Vector3:
	var yaw := -rate(s.z, RATE_MAX.y)
	if not self_level:
		return Vector3(-rate(s.y, RATE_MAX.x), yaw, -rate(s.x, RATE_MAX.z)) * (PI / 180.0) * stick_speed
	# Tip the drone's up towards where the stick asks, and turn about the real up.
	var f := attitude * Vector3.FORWARD
	if absf(f.y) > 0.95:                    # nose straight up or down: its back or belly gives the heading
		f = attitude * Vector3.UP * -signf(f.y)
	var heading := Quaternion(Vector3.UP, atan2(-f.x, -f.z))
	var lean := Vector2(s.x, s.y).limit_length() * deg_to_rad(LEVEL_ANGLE)
	var up := attitude.inverse() * (heading * (Quaternion(Vector3.FORWARD, lean.x) * Quaternion(Vector3.LEFT, lean.y)) * Vector3.UP)
	var axis := Vector3.UP.cross(up)
	if axis.length() < 1e-4:                # level, or exactly upside down
		axis = Vector3.ZERO if up.y > 0.0 else Vector3.RIGHT
	var turn := axis.normalized() * minf(Vector3.UP.angle_to(up) * 9.0, 9.0)
	return turn + attitude.inverse() * Vector3.UP * deg_to_rad(yaw) * stick_speed


func _move(by: Vector3) -> void:
	touching = false
	if space == null:
		position += by
		return
	_ball.transform = Transform3D(Basis.IDENTITY, position)
	_ball.motion = by
	_ball.margin = 0.0
	var free := space.cast_motion(_ball)
	position += by * free[0]
	if free[0] >= 1.0:
		return
	_ball.transform.origin = position
	_ball.motion = Vector3.ZERO
	_ball.margin = 0.03
	var at := space.get_rest_info(_ball)
	if at.is_empty():
		return
	touching = true
	var out: Vector3 = at.normal
	position += out * 0.002
	var into := -velocity.dot(out)
	if into <= 0.0:
		return
	if into > 1.0:
		hits += 1
	velocity += out * into * (1.35 if into > 1.0 else 1.0)
	velocity -= velocity.slide(out) * (0.25 if into > 1.0 else 0.02)
	if into > CRASH_SPEED and not crashed:
		crashed = true
		omega = Vector3(randf_range(-9, 9), randf_range(-4, 4), randf_range(-9, 9))
	elif out.y > 0.7:                       # on the ground it comes back onto its feet
		var f := attitude * Vector3.FORWARD
		attitude = attitude.slerp(Quaternion(Vector3.UP, atan2(-f.x, -f.z)), 0.06).normalized()
