class_name Walker
extends Node3D
## Walking about on foot, in first or third person. Reusable: the drive scene and the garage both use it.
##
##   var w := Walker.new(); add_child(w)
##   w.ground = func(p: Vector3) -> float: return 0.0        # height of the floor at p
##   w.field = ObstacleField (C#), or null                   # walls, trees
##   w.solids = [{"node": car, "half": Vector2(0.87, 1.96)}] # things that can move: half width (x), half length (z)
##   w.place(position, yaw); w.start(); ... w.stop()
##
## start() makes its camera current; stop() lets go of it, and the caller makes another one current. frozen = true while a
## menu is open. Controller: left stick walk, right stick look, right trigger run, Y first or third person, A use.
## Keyboard: the driving keys walk, mouse look, Shift run, V view, F use. B, X, LB, RB and the d-pad are left to the caller.
## A caller that reads the commands itself (the drive scene) sets own_buttons = false.

signal used                                      ## A or F was pressed
signal view_changed(first_person: bool)

const WALK := 1.6                                ## [m/s] a brisk walk
const RUN := 4.8
const RADIUS := 0.30                             ## [m] kept clear of walls
const PICK_UP := 9.0                             ## [1/s] how fast the speed follows the stick
const TURN := 11.0                               ## [1/s] third person: how fast the body turns to where it goes
const LOOK_PAD := Vector2(2.9, 1.9)              ## [rad/s] at full stick
const LOOK_MOUSE := 0.0024                       ## [rad] per pixel
const PITCH := Vector2(-1.35, 1.25)
const DEAD := 0.16
const STEEPEST := 1.15                           ## [m/m] a bank steeper than this cannot be climbed
const BACK := 3.1                                ## [m] third person camera behind the driver
const SIDE := 0.38                               ## and beside the shoulder
const UP := 1.52
const FEEL := 0.4                                ## [m] how far ahead the slope is felt
const STEP := 0.05                               ## [s] longest step worked out in one go

var ground := func(_p: Vector3) -> float: return 0.0
var field: RefCounted = null
var solids: Array[Dictionary] = []
var first_person := false: set = set_first_person
var frozen := false
var own_buttons := true
var active := false
var carried := false                             ## someone else moves the figure (climbing out of a car): the camera follows its head
var figure := DriverFigure.new()
var camera := Camera3D.new()
var velocity := Vector3.ZERO                     ## over the ground [m/s]
var look_yaw := 0.0                              ## where the camera looks [rad]
var look_pitch := -0.12
## Walk from code instead of the controller (tests): x right, y ahead, 0..1; null = the player.
var stick: Variant = null

var _cycle := 0.0
var _time := 0.0
var _mouse := Vector2.ZERO
var _distance := BACK
var _was_y := false
var _was_a := false


func _init() -> void:
	name = "Walker"
	add_child(figure)
	add_child(camera)
	camera.top_level = true
	camera.fov = 65.0
	camera.near = 0.05
	camera.far = 6000.0
	camera.doppler_tracking = Camera3D.DOPPLER_TRACKING_IDLE_STEP
	visible = false
	process_priority = 5


## Stand at this place (its height comes from the ground) looking this way (yaw as rotation.y, 0 = -Z).
func place(at: Vector3, yaw: float) -> void:
	position = Vector3(at.x, ground.call(at), at.z)
	rotation = Vector3(0, yaw, 0)
	look_yaw = yaw
	look_pitch = -0.12
	velocity = Vector3.ZERO
	_distance = BACK
	_pose(0.0)
	aim(0.0)


func start() -> void:
	active = true
	visible = true
	figure.from_inside = first_person
	camera.make_current()
	_was_y = true                                # a button still held from before is not a new press
	_was_a = true
	_mouse = Vector2.ZERO


func stop() -> void:
	active = false
	visible = false
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func set_first_person(on: bool) -> void:
	if on == first_person:
		return
	first_person = on
	figure.from_inside = on
	if on:
		rotation.y = look_yaw
	camera.near = 0.03 if on else 0.05
	view_changed.emit(on)


func _exit_tree() -> void:
	if active and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _input(event: InputEvent) -> void:
	if active and not frozen and event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_mouse += (event as InputEventMouseMotion).relative


func _process(delta: float) -> void:
	if not active:
		return
	_hold_mouse()
	if frozen or carried:
		_mouse = Vector2.ZERO
		_was_y = true
		_was_a = true
		return
	if own_buttons:
		_buttons()
	var pad := _pad()
	var look := _stick(pad, JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y)
	look *= look.length()                        # fine near the middle
	look_yaw = wrapf(look_yaw - look.x * LOOK_PAD.x * delta - _mouse.x * LOOK_MOUSE, -PI, PI)
	look_pitch = clampf(look_pitch - look.y * LOOK_PAD.y * delta - _mouse.y * LOOK_MOUSE, PITCH.x, PITCH.y)
	_mouse = Vector2.ZERO
	var left := delta
	while left > 0.0:
		step(minf(left, STEP), _wish(pad), _running(pad))
		left -= STEP
	_pose(delta)
	aim(delta)


## One step of walking. wish: x right, y ahead as the camera looks, length up to 1.
func step(dt: float, wish: Vector2, run: bool) -> void:
	var want := Basis(Vector3.UP, look_yaw) * Vector3(wish.x, 0, -wish.y) * (RUN if run else WALK)
	velocity = velocity.lerp(want, 1.0 - exp(-PICK_UP * dt))
	if velocity.length() < 0.03 and wish == Vector2.ZERO:
		velocity = Vector3.ZERO
	var from := position
	var to := _clear(from + velocity * dt)
	var high: float = ground.call(to)
	var way := Vector3(to.x - from.x, 0, to.z - from.z)
	if way.length_squared() > 1e-10 and float(ground.call(from + way.normalized() * FEEL)) - from.y > STEEPEST * FEEL:      # a kerb is less than that
		to = from
		high = ground.call(from)
	if dt > 0.0:                                  # what was really covered: feet do not run on the spot against a wall
		var real := Vector3(to.x - from.x, 0, to.z - from.z) / dt
		velocity = velocity.lerp(real, 0.5) if real.length() < velocity.length() else velocity
	position = Vector3(to.x, lerpf(from.y, high, 1.0 - exp(-18.0 * dt)) if absf(high - from.y) < 1.5 else high, to.z)
	if first_person:
		rotation.y = look_yaw
	elif velocity.length() > 0.15:
		rotation.y = lerp_angle(rotation.y, atan2(-velocity.x, -velocity.z), 1.0 - exp(-TURN * dt))
	_cycle = fposmod(_cycle + velocity.length() * dt / DriverPose.stride(velocity.length()), 1.0)


## Out of walls and cars.
func _clear(p: Vector3) -> Vector3:
	for s: Dictionary in solids:
		var n: Node3D = s.node
		if is_instance_valid(n) and n.is_visible_in_tree():
			p = _out_of(n.global_transform, s.half, p, RADIUS)
	return field.PushOut(p, RADIUS) if field != null else p


static func _out_of(box: Transform3D, half: Vector2, p: Vector3, r: float) -> Vector3:
	var yaw := box.basis.get_euler().y
	var frame := Transform3D(Basis(Vector3.UP, yaw), box.origin)
	var q := frame.affine_inverse() * p
	var near := Vector2(clampf(q.x, -half.x, half.x), clampf(q.z, -half.y, half.y))
	var out := Vector2(q.x, q.z) - near
	if out.length() >= r or absf(q.y) > 2.0:
		return p
	if out.length() > 1e-4:
		out = near + out.normalized() * r
	elif half.x - absf(q.x) < half.y - absf(q.z):
		out = Vector2((half.x + r) * (1.0 if q.x >= 0.0 else -1.0), q.z)
	else:
		out = Vector2(q.x, (half.y + r) * (1.0 if q.z >= 0.0 else -1.0))
	return frame * Vector3(out.x, q.y, out.y)


func _pose(delta: float) -> void:
	_time += delta
	var v := velocity * Basis(Vector3.UP, rotation.y)      # into the figure's own frame
	var k := smoothstep(0.05, 0.6, v.length())
	var p := DriverPose.idle(_time)
	if k > 0.0:
		p = p.mix(DriverPose.gait(v, _cycle), k)
	var turn := clampf(wrapf(look_yaw - rotation.y, -PI, PI), -1.1, 1.1) if absf(wrapf(look_yaw - rotation.y, -PI, PI)) < 2.2 else 0.0
	p.head = Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, clampf(look_pitch, -0.6, 0.5) * 0.7)      # looks where the camera looks
	figure.show_pose(p)


## Puts the camera where it belongs. Also for whoever moves the figure themselves (climbing out of a car).
func aim(delta: float) -> void:
	var look := Basis(Vector3.UP, look_yaw) * Basis(Vector3.RIGHT, look_pitch)
	if first_person:
		var flat := Basis(Vector3.UP, look_yaw)
		var neck := figure.global_transform * figure.eye()
		if not carried:                             # on foot: the eyes stay over the body however far the head is turned
			neck = global_position + Vector3(0, figure.eye().y, 0) + flat * Vector3(0, 0, -0.13)
		camera.global_transform = Transform3D(look, neck)
		return
	var from := figure.global_transform * figure.pose.chest.origin
	from.y += UP - DriverMesh.SHOULDER.y
	var far := BACK * (1.0 - 0.45 * maxf(look_pitch, 0.0))
	var to := look * Vector3(SIDE, 0, far)
	var free := 1.0
	for k in range(1, 9):                          # not through a wall, nor under the ground
		var p := from + to * (k / 8.0)
		if p.y < float(ground.call(p)) + 0.18 or _inside(p):
			free = (k - 1) / 8.0
			break
	var want := maxf(free, 0.12)
	_distance = want if delta <= 0.0 or want < _distance else lerpf(_distance, want, 1.0 - exp(-5.0 * delta))
	var at := from + to * _distance
	at.y = maxf(at.y, float(ground.call(at)) + 0.18)
	camera.global_transform = Transform3D(look, at)


func _inside(p: Vector3) -> bool:
	if field == null or p.y > position.y + 3.5:
		return false
	return (field.PushOut(p, 0.12) as Vector3).distance_squared_to(p) > 1e-6


# ------------------------------------------------------------------- input --

static func _pad() -> int:
	var ids := Input.get_connected_joypads()
	if ids.has(RawInputState.preferred) and PadDevice.is_pad(RawInputState.preferred):
		return RawInputState.preferred
	for id: int in ids:
		if PadDevice.is_pad(id):
			return id
	return -1


static func _stick(pad: int, x: JoyAxis, y: JoyAxis) -> Vector2:
	if pad < 0:
		return Vector2.ZERO
	var v := Vector2(Input.get_joy_axis(pad, x), Input.get_joy_axis(pad, y))
	var n := v.length()
	return Vector2.ZERO if n < DEAD else v / n * minf((n - DEAD) / (1.0 - DEAD - 0.04), 1.0)


func _wish(pad: int) -> Vector2:
	if stick != null:
		return stick
	var s := _stick(pad, JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y)
	var keys := Vector2(Input.get_action_strength(&"steer_right") - Input.get_action_strength(&"steer_left"), Input.get_action_strength(&"throttle") - Input.get_action_strength(&"brake"))
	return (Vector2(s.x, -s.y) + keys).limit_length(1.0)


func _running(pad: int) -> bool:
	return Input.is_physical_key_pressed(KEY_SHIFT) or (pad >= 0 and Input.get_joy_axis(pad, JOY_AXIS_TRIGGER_RIGHT) > 0.35)


func _buttons() -> void:
	var pad := _pad()
	var y := Input.is_physical_key_pressed(KEY_V) or (pad >= 0 and Input.is_joy_button_pressed(pad, JOY_BUTTON_Y))
	var a := Input.is_physical_key_pressed(KEY_F) or (pad >= 0 and Input.is_joy_button_pressed(pad, JOY_BUTTON_A))
	if y and not _was_y:
		first_person = not first_person
	if a and not _was_a:
		used.emit()
	_was_y = y
	_was_a = a


## The mouse looks around while walking and belongs to the menus otherwise.
func _hold_mouse() -> void:
	var want := Input.MOUSE_MODE_CAPTURED if not frozen else Input.MOUSE_MODE_VISIBLE
	if frozen and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if Input.mouse_mode != want and DisplayServer.get_name() != "headless":
		Input.mouse_mode = want
