class_name CockpitCamera
extends Camera3D
## Camera fixed to a point in the car body frame: the driver's eyes ("Driver")
## or the bonnet ("Bonnet"). The head moves with the chassis (rigid), so body
## roll, pitch and bumps show as the world tilting.
##
## Optional g-force head movement (driver view, setting "head_motion"): the eye
## shifts against the body-frame acceleration, offset = -k * gain * a_body,
## k = 0.0025 m per m/s^2 (ASSUMED: ~2.5 cm at 1 g, a gentle neck), clamped to
## MAX_HEAD_OFFSET and followed by a critically damped spring (omega 12 rad/s)
## so it never jitters. Acceleration comes from the drawn car's own motion.

@export var target: Node3D
## Property of the target holding the mount point (e.g. "driver_eye",
## "bonnet_eye"); empty or missing -> eye_offset below.
@export var mount := &"driver_eye"
## Fallback mount point in the target's local frame [m].
@export var eye_offset: Vector3 = VehicleVisual.DRIVER_EYE
## Small downward pitch so the road ahead is in view [rad].
@export var pitch_down: float = deg_to_rad(4.0)
## True for the driver's-eye view: FOV calculator and head motion apply.
@export var is_driver_view := false
@export var head_motion := false
@export var head_motion_gain := 1.0

const HEAD_K := 0.0025          ## [m / (m/s^2)] ASSUMED
const MAX_HEAD_OFFSET := 0.04   ## [m]
const HEAD_OMEGA := 12.0        ## [rad/s]

const LOOK_BACK_SHIFT := Vector3(0.0, 0.15, 0.75)   ## [m] past the seat back, which fills the view
var look_yaw := 0.0   ## [rad] look left (+) / right (-) / back, set by CameraRig.look
var head_offset := Vector3.ZERO
var _head_vel := Vector3.ZERO
var _p_prev := Vector3.ZERO
var _v_prev := Vector3.ZERO
var _a_filt := Vector3.ZERO
var _samples := 0


func _ready() -> void:
	process_priority = 10   # after the car has been moved this frame


## Mount point in the target frame [m].
func mount_point() -> Vector3:
	if target != null and mount != &"":
		var v: Variant = target.get(mount)
		if v is Vector3:
			return v
	return eye_offset


## Karts look further down, so that the low wheel and the hands are in view; not while looking back.
func _pitch() -> float:
	var extra: Variant = target.get(&"driver_pitch") if is_driver_view and absf(look_yaw) < 2.0 else null
	return pitch_down + (extra if extra is float else 0.0)


func _process(delta: float) -> void:
	if target == null:
		return
	var t := target.global_transform
	if head_motion and is_driver_view and delta > 0.0:
		_update_head(t, delta)
	else:
		head_offset = Vector3.ZERO
	global_transform = Transform3D(t.basis * Basis(Vector3.UP, look_yaw) * Basis(Vector3.RIGHT, -_pitch()), t * (mount_point() + head_offset + (LOOK_BACK_SHIFT if absf(look_yaw) > 2.0 else Vector3.ZERO)))


func _update_head(t: Transform3D, dt: float) -> void:
	var p := t.origin
	var v := (p - _p_prev) / dt
	_p_prev = p
	if _samples < 2 or v.length() > 150.0:   # start or teleport (reset)
		_samples += 1
		_v_prev = v if v.length() <= 150.0 else Vector3.ZERO
		_a_filt = Vector3.ZERO
		return
	var a := (v - _v_prev) / dt
	_v_prev = v
	_a_filt = _a_filt.lerp(a, 1.0 - exp(-8.0 * dt))
	var a_body := t.basis.inverse() * _a_filt
	var want := (-HEAD_K * head_motion_gain * a_body).limit_length(MAX_HEAD_OFFSET)
	# Critically damped spring towards `want` (semi-implicit Euler, stable at any frame rate here).
	var acc := (want - head_offset) * HEAD_OMEGA * HEAD_OMEGA - _head_vel * 2.0 * HEAD_OMEGA
	_head_vel += acc * dt
	head_offset += _head_vel * dt
	head_offset = head_offset.limit_length(MAX_HEAD_OFFSET)
