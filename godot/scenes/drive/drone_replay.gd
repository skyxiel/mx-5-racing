class_name DroneReplay
extends Node
## The drone and photo mode (ADR-098), from the pause menu. The drive stands still; the ReplayTape plays the last minutes again
## and the player flies a camera drone round it (DroneFlight), or holds one moment and takes photos of it.
## Reads the pad and keyboard itself: no driving command runs while this is on.

const SETTINGS := "user://drone.json"
const LEAST_S := 2.0                 ## [s] driven before there is anything to show
const START_S := 20.0                ## [s] a replay starts this far back
const SPEEDS := [1.0, 0.5, 0.25, 0.125]
const DEADZONE := 0.10
const WIND := 4.0                    ## times real speed, trigger fully in
const SOUND_MS := 343.0
## name: [pad button, keys]
const BUTTONS := {
	"play": [JOY_BUTTON_A, [KEY_SPACE]], "leave": [JOY_BUTTON_B, [KEY_ESCAPE]], "lock": [JOY_BUTTON_X, [KEY_X]], "mode": [JOY_BUTTON_Y, [KEY_M]],
	"slow": [JOY_BUTTON_LEFT_SHOULDER, [KEY_Z]], "back": [JOY_BUTTON_RIGHT_SHOULDER, [KEY_C]], "help": [JOY_BUTTON_BACK, [KEY_H]],
	"photo": [JOY_BUTTON_START, [KEY_P]], "shot": [JOY_BUTTON_RIGHT_STICK, [KEY_F10]],
	"tilt_up": [JOY_BUTTON_DPAD_UP, [KEY_PAGEUP]], "tilt_down": [JOY_BUTTON_DPAD_DOWN, [KEY_PAGEDOWN]],
	"wide": [JOY_BUTTON_DPAD_LEFT, [KEY_MINUS]], "zoom": [JOY_BUTTON_DPAD_RIGHT, [KEY_EQUAL]],
}
## Looks of a photo: [title, saturation, contrast, brightness], multiplied into the picture of the day.
const LOOKS := [["As it is", 1.0, 1.0, 1.0], ["Vivid", 1.25, 1.08, 1.0], ["Soft", 0.8, 0.92, 1.06], ["Black and white", 0.0, 1.15, 1.0]]

var drive: DriveScene
var flight := DroneFlight.new()
var cam := Camera3D.new()
var t := 0.0                         ## [s] on the tape
var playing := true
var slow := 0                        ## index in SPEEDS
var photo := false
var look_at := 0                     ## index in LOOKS
var blur := true                     ## photo: soft background
var fov := 80.0                      ## [deg] vertical
var sticks_override: Variant = null  ## self-test: Vector4 in place of the pad
var _easy_wanted := true
var _state := VehicleState.new()
var _rivals: Array[VehicleState] = []
var _held := {}
var _was: Camera3D
var _hidden: Array[Node3D] = []
var _car_at := Vector3.INF
var _jumped := true
var _ground: Node3D
var _env: Environment
var _ui: DronePanel
var _shooting := false


func _init(scene: DriveScene, as_photo := false) -> void:
	drive = scene
	photo = as_photo
	name = "DroneReplay"


func _ready() -> void:
	if not drive._selftest:
		var s := SaveStore.read(SETTINGS)
		_easy_wanted = bool(s.get("easy", true))
		flight.tilt = clampf(float(s.get("tilt", 25.0)), 0.0, 60.0)
		fov = clampf(float(s.get("fov", 80.0)), 20.0, 110.0)
	_ground = drive.get_node_or_null("Terrain")
	_was = get_viewport().get_camera_3d()
	cam.near = 0.05
	cam.far = 6000.0
	cam.doppler_tracking = Camera3D.DOPPLER_TRACKING_IDLE_STEP
	add_child(cam)
	cam.make_current()
	for n: Node3D in drive.laps.ghosts + [drive.laps.computer._line if drive.laps.computer != null else null]:
		if n != null and n.visible:
			n.visible = false
			_hidden.append(n)
	drive.hud.visible = false
	if drive.ffb != null:
		drive.ffb.Paused = true
	for k in drive.tape.Cars:
		_rivals.append(VehicleState.new())
	for b: String in BUTTONS:                # what is still down from the menu is not a press here
		_held[b] = _down(b)
	drive.tape.Begin()
	t = drive.tape.EndS if photo else maxf(drive.tape.StartS, drive.tape.EndS - START_S)
	playing = not photo
	_ui = DronePanel.new(self)
	add_child(_ui)
	_pose(0.0)
	bring_back()
	_set_photo(photo)


## Once a drawn frame, in place of the drive's own.
func frame(delta: float) -> void:
	delta = minf(delta, 0.1)
	_buttons(delta)
	if drive.replay != self:                 # left
		return
	var wind := 0.0 if _shooting else _trigger(JOY_AXIS_TRIGGER_RIGHT, KEY_E) - _trigger(JOY_AXIS_TRIGGER_LEFT, KEY_Q)
	var rate := 0.0
	if absf(wind) > 0.05:
		rate = wind * absf(wind) * (0.6 if photo else WIND)
	elif playing:
		rate = SPEEDS[slow]
	var to := clampf(t + rate * delta, drive.tape.StartS, drive.tape.EndS)
	if playing and to >= drive.tape.EndS:
		playing = false
	var gone := to - t
	t = to
	_pose(gone)
	var car := drive.car_visual.global_transform
	var car_v := (car.origin - _car_at) / delta if _car_at != Vector3.INF and delta > 0.0 and car.origin.distance_to(_car_at) < 12.0 else Vector3.ZERO
	_car_at = car.origin
	flight.step(delta, Vector4.ZERO if _shooting else _sticks(), car, car_v, ground_at)
	_aim_camera()
	_sound_and_smoke(gone, delta, rate if to > drive.tape.StartS and gone != 0.0 else 0.0)
	_ui.refresh()


## Focus lost or the controller unplugged.
func hold() -> void:
	playing = false


## The cars as they were at time t.
func _pose(gone: float) -> void:
	drive.tape.Fill(_state, -1, t)
	var car := drive.car_visual as Mx5Car
	drive.seat.settle(car, _state, absf(gone))
	car.apply_state(_state)
	car.set_brake(drive.tape.BrakeAt(-1, t))
	if drive.race == null:
		return
	for k in _rivals.size():
		var r: Variant = drive.race._rivals[k]
		if r == null:
			continue
		var s := _rivals[k]
		drive.tape.Fill(s, k, t)
		drive.seat.settle_simply(r.car, s)
		r.car.apply_state(s)
		r.car.set_brake(drive.tape.BrakeAt(k, t))
		s.engine_rpm *= SPEEDS[slow]
		(r.sound as RivalSound).update(s, cam.global_position.distance_to(s.position) if playing else INF, drive.tape.ThrottleAt(k, t))


func _sound_and_smoke(gone: float, delta: float, rate: float) -> void:
	var away := _state.position - cam.global_position
	var parting := 0.0
	if delta > 0.0 and _state.speed > 0.1:
		parting = (_state.velocity * rate - (flight._over_ground())).dot(away.normalized())
	var doppler := SOUND_MS / maxf(SOUND_MS + parting, 0.6 * SOUND_MS)
	var straight := gone > 0.0 and rate <= 1.01 and not _jumped
	# Standing still the smoke stands too, so it is made afresh only after a move that was not plain playing.
	drive.tape.Show(t, gone, not straight and (gone != 0.0 or _jumped), clampf(rate, 0.0, 1.0) * doppler if playing else 0.0, 9.0 / (6.0 + away.length()))
	_jumped = false


## Height of what is drawn under p [m].
func ground_at(p: Vector3) -> float:
	var y := -INF
	if drive.vale != null:
		y = float(drive.sim.FieldHeightAt(p))
	else:
		if _ground != null:
			y = float(_ground.FieldHeightAt(p))
		var i := drive.track.nearest_index(p)
		if _ground == null or drive.track.is_on_track(p, i):
			y = maxf(y, float(drive.sim.GroundHeightAt(p)))
	return y if is_finite(y) else _state.position.y


## The drone behind the car, looking at it.
func bring_back() -> void:
	var b := Basis(_state.orientation)
	var back := b.z.slide(Vector3.UP).normalized()
	var v := _state.velocity.slide(Vector3.UP)
	if v.length() > 5.0 and v.dot(back) < 0.0:       # behind where it is going, so a slide is seen from its side
		back = -v.normalized()
	var aim := _state.position + Vector3.UP * 0.7
	var at := aim + back * 4.6 + back.cross(Vector3.UP) * 1.4 + Vector3.UP * 0.7
	at.y = maxf(at.y, ground_at(at) + 0.6)
	flight.set_easy(true)
	flight.locked = true
	flight.place(at, aim)
	if not photo:
		flight.set_easy(_easy_wanted)
	_aim_camera()


func _set_photo(on: bool) -> void:
	photo = on
	flight.pace = 0.25 if on else 1.0
	flight.roll_extra = 0.0
	if on:
		playing = false
		flight.set_easy(true)
		flight.set_locked(false)
	else:
		flight.set_easy(_easy_wanted)
		flight.set_locked(true)
	_dress()


## Blur and look of a photo; a flying drone has neither, so it costs nothing extra.
func _dress() -> void:
	cam.attributes = null
	cam.environment = null
	if not photo:
		return
	if blur:
		cam.attributes = CameraAttributesPractical.new()
	if look_at > 0:
		var day := (drive.get_node("WorldEnvironment") as WorldEnvironment).environment
		_env = day.duplicate() as Environment
		_env.adjustment_enabled = true
		_env.adjustment_saturation = day.adjustment_saturation * float(LOOKS[look_at][1])
		_env.adjustment_contrast = day.adjustment_contrast * float(LOOKS[look_at][2])
		_env.adjustment_brightness = day.adjustment_brightness * float(LOOKS[look_at][3])
		cam.environment = _env


func _aim_camera() -> void:
	cam.global_transform = Transform3D(flight.camera_basis(), flight.position)
	cam.fov = fov
	var a := cam.attributes as CameraAttributesPractical
	if a != null:                            # sharp from the car's near side to its far side
		var d := cam.global_position.distance_to(_state.position + Vector3.UP * 0.6)
		a.dof_blur_amount = 0.09
		a.dof_blur_far_enabled = true
		a.dof_blur_far_distance = d + 2.6
		a.dof_blur_far_transition = maxf(d * 2.5, 6.0)
		a.dof_blur_near_enabled = d > 4.0
		a.dof_blur_near_distance = maxf(d - 2.6, 0.1)
		a.dof_blur_near_transition = maxf(d * 0.4, 0.5)


## Back to the pause menu, everything as the drive left it.
func leave() -> void:
	if not drive._selftest:
		SaveStore.write(SETTINGS, {"easy": _easy_wanted, "tilt": flight.tilt, "fov": fov})
	drive.tape.Finish()
	drive.hud.visible = true
	for n in _hidden:
		if is_instance_valid(n):
			n.visible = true
	if is_instance_valid(_was):
		_was.make_current()
	drive.seat.settle(drive.car_visual as Mx5Car, drive.current, 0.0)
	drive.car_visual.apply_state(drive.current)
	drive.replay = null
	queue_free()
	Game.open_pause()


# ------------------------------------------------------------------- controls --

func _buttons(delta: float) -> void:
	for b: String in BUTTONS:
		var on := _down(b)
		var hit: bool = on and not _held.get(b, false)
		_held[b] = on
		if on and b in ["tilt_up", "tilt_down", "wide", "zoom"]:
			_turn_dial(b, delta)
		elif on and photo and b in ["slow", "back"]:
			flight.roll_extra = clampf(flight.roll_extra + (25.0 if b == "slow" else -25.0) * delta, -90.0, 90.0)
		elif hit:
			press(b)
			if drive.replay != self:
				return


func press(b: String) -> void:
	if _shooting:
		return
	match b:
		"leave":
			leave()
		"play":
			if photo:
				shoot()
			elif not playing and t >= drive.tape.EndS - 0.05:      # again
				t = maxf(drive.tape.StartS, drive.tape.EndS - START_S)
				_jumped = true
				playing = true
			else:
				playing = not playing
		"shot":
			if photo:
				blur = not blur
				_dress()
			else:
				shoot()
		"photo":
			_set_photo(not photo)
		"help":
			_ui.next_view()
		"lock":
			if flight.easy:
				flight.set_locked(not flight.locked)
		"mode":
			if photo:
				look_at = (look_at + 1) % LOOKS.size()
				_dress()
			else:
				_easy_wanted = not _easy_wanted
				flight.set_easy(_easy_wanted)
		"slow":
			slow = (slow + 1) % SPEEDS.size()
		"back":
			bring_back()


func _turn_dial(b: String, delta: float) -> void:
	match b:
		"wide":
			fov = minf(fov + 35.0 * delta, 110.0)
		"zoom":
			fov = maxf(fov - 35.0 * delta, 20.0)
		"tilt_up", "tilt_down":
			var by := (30.0 if b == "tilt_up" else -30.0) * delta
			if flight.easy:
				flight.look = clampf(flight.look + by, -85.0, 45.0)
			else:
				flight.tilt = clampf(flight.tilt + by, 0.0, 60.0)


## One picture without anything written over it.
func shoot() -> void:
	if _shooting:
		return
	_shooting = true
	var was := playing
	playing = false
	_ui.visible = false
	await get_tree().process_frame
	await Game.screenshot()
	_ui.visible = true
	playing = was
	_shooting = false


static func _down(b: String) -> bool:
	var pad := PadRumble.pad_id()
	if pad >= 0 and Input.is_joy_button_pressed(pad, BUTTONS[b][0]):
		return true
	return (BUTTONS[b][1] as Array).any(func(k: Key) -> bool: return Input.is_physical_key_pressed(k))


static func _trigger(axis: JoyAxis, key: Key) -> float:
	var pad := PadRumble.pad_id()
	return maxf(clampf(Input.get_joy_axis(pad, axis), 0.0, 1.0) if pad >= 0 else 0.0, 1.0 if Input.is_physical_key_pressed(key) else 0.0)


## x right stick across, y right stick up, z left stick across, w left stick up.
func _sticks() -> Vector4:
	if sticks_override != null:
		return sticks_override
	var out := Vector4.ZERO
	var pad := PadRumble.pad_id()
	if pad >= 0:
		out = Vector4(ease_stick(Input.get_joy_axis(pad, JOY_AXIS_RIGHT_X)), -ease_stick(Input.get_joy_axis(pad, JOY_AXIS_RIGHT_Y)),
			ease_stick(Input.get_joy_axis(pad, JOY_AXIS_LEFT_X)), -ease_stick(Input.get_joy_axis(pad, JOY_AXIS_LEFT_Y)))
	out += Vector4(_keys(KEY_LEFT, KEY_RIGHT), _keys(KEY_DOWN, KEY_UP), _keys(KEY_A, KEY_D), _keys(KEY_S, KEY_W))
	return out.clamp(-Vector4.ONE, Vector4.ONE)


static func ease_stick(x: float) -> float:
	return signf(x) * clampf((absf(x) - DEADZONE) / (0.98 - DEADZONE), 0.0, 1.0)


static func _keys(less: Key, more: Key) -> float:
	return float(Input.is_physical_key_pressed(more)) - float(Input.is_physical_key_pressed(less))
