class_name Main
extends Node3D
## The game: reads the sticks, moves the drone, draws it from its own camera, keeps lap times and settings.
## Options after "--": --selftest, --shots=FOLDER, --bench (times drawing, then quits).

const SETTINGS := "user://settings.cfg"
const DEADZONE := 0.08
const SCALES := [1.0, 0.75, 0.6, 0.5]
## name: [pad button, key]
const BUTTONS := {
	"back": [JOY_BUTTON_A, KEY_R], "feel": [JOY_BUTTON_X, KEY_F], "level": [JOY_BUTTON_Y, KEY_L], "menu": [JOY_BUTTON_START, KEY_ESCAPE],
	"hide": [JOY_BUTTON_BACK, KEY_TAB], "less": [JOY_BUTTON_DPAD_LEFT, KEY_G], "more": [JOY_BUTTON_DPAD_RIGHT, KEY_H],
	"up": [JOY_BUTTON_DPAD_UP, KEY_PAGEUP], "down": [JOY_BUTTON_DPAD_DOWN, KEY_PAGEDOWN],
}

var flight := Flight.new()
var world := World.new()
var cam := Camera3D.new()
var hud := Hud.new()
var menu := Menu.new()
var tilt := 25.0                     ## [deg] the camera looks up from the drone by this much
var lens := 105.0                    ## [deg] across the picture
var mph := true
var volume := 0.5
var sharpness := -1                  ## index in SCALES, -1: by itself
var gate := 0
var lap := -1.0                      ## [s], below zero until the first gate
var best := 0.0
var _auto := 0                       ## index in SCALES
var _slow_for := 0.0
var _aim_fps := 50.0
var _good := Vector4(0, 1.5, 0, 0)   ## where to go back to after a crash: place and heading
var _before := Vector4(0, 1.5, 0, 0)
var _mark := 0.0
var _down_for := 0.0
var _held := {}
var _motor := AudioStreamPlayer.new()
var _wind := AudioStreamPlayer.new()
var _testing := false


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		_testing = _testing or a == "--selftest" or a == "--bench" or a.begins_with("--shots=")
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.53, 0.74, 0.93)
	add_child(env)
	add_child(world)
	cam.near = 0.05
	cam.far = 1600.0
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	add_child(cam)
	var layer := CanvasLayer.new()
	add_child(layer)
	hud.main = self
	menu.main = self
	layer.add_child(hud)
	layer.add_child(menu)
	var screen := DisplayServer.screen_get_refresh_rate()
	if screen > 0.0:
		_aim_fps = minf(50.0, screen * 0.85)
	_sounds()
	if not _testing:
		_load()
	flight.on_step = _stepped
	get_window().focus_exited.connect(func() -> void:
		if not _testing:
			open_menu())
	Input.joy_connection_changed.connect(func(_id: int, on: bool) -> void:
		if not on and not _testing:
			open_menu())
	restart()
	open_menu()
	await get_tree().physics_frame          # the blocks can be hit from here on
	flight.space = get_world_3d().direct_space_state
	if _testing:
		menu.visible = false
		set_process(false)
		add_child((load("res://tests.gd") as GDScript).new(self))


func _process(delta: float) -> void:
	_watch_speed(delta)
	_buttons(delta)
	if menu.visible:
		_aim()
		return
	flight.advance(delta, sticks())
	after_flying(delta)


## Everything but the sticks.
func after_flying(delta: float) -> void:
	if lap >= 0.0:
		lap += delta
	_mark += delta
	if _mark > 1.0 and not flight.crashed and not flight.touching:
		_mark = 0.0
		_good = _before
		_before = Vector4(flight.position.x, flight.position.y, flight.position.z, _heading())
	_down_for = _down_for + delta if flight.crashed else 0.0
	if _down_for > 1.2 or Vector2(flight.position.x, flight.position.z).length() > World.HALF - 20.0:
		put_back()
	_aim()
	var run := flight.thrust / (Flight.G * float(flight.feel.power))
	_motor.pitch_scale = 0.55 + 1.5 * sqrt(clampf(run, 0.0, 1.0))
	_motor.volume_linear = volume * (0.0 if flight.crashed else 0.25 + 0.35 * run)
	_wind.volume_linear = volume * clampf(flight.velocity.length() / 45.0, 0.0, 1.0) ** 1.5
	_wind.pitch_scale = 0.7 + flight.velocity.length() / 60.0


func _aim() -> void:
	cam.transform = Transform3D(Basis(flight.drawn_attitude()) * Basis(Vector3.RIGHT, deg_to_rad(tilt)), flight.drawn_position())
	cam.fov = lens


func _heading() -> float:
	var f := flight.attitude * Vector3.FORWARD
	return atan2(-f.x, -f.z)


func _stepped(a: Vector3, b: Vector3) -> void:
	if not World.through(gate, a, b):
		return
	if gate == 0:
		if lap > 0.0 and (best <= 0.0 or lap < best):
			best = lap
			_save()
		lap = 0.0
	gate = (gate + 1) % World.GATES.size()
	world.light_gate(gate)


## To where it was a second or two ago, hovering.
func put_back() -> void:
	flight.place(Vector3(_good.x, maxf(_good.y, 1.5), _good.z), _good.w)
	_before = _good
	_mark = 0.0
	_down_for = 0.0


func restart() -> void:
	gate = 0
	lap = -1.0
	world.light_gate(0)
	_good = Vector4(World.START.x, World.START.y, World.START.z, 0.0)
	put_back()
	_aim()


# ---------------------------------------------------------------- settings --

func feel_name() -> String:
	for n: String in Flight.FEELS:
		if Flight.FEELS[n] == flight.feel:
			return n
	return "Your own"


func next_feel(d := 1) -> void:
	var names := Flight.FEELS.keys()
	var i := names.find(feel_name())
	flight.feel = (Flight.FEELS[names[posmod(i + d, names.size())] if i >= 0 else "Heavy"] as Dictionary).duplicate()
	best = 0.0                              # times with another feel cannot be compared


func change_gravity(d: int) -> void:
	flight.feel.gravity = clampf(snappedf(flight.feel.gravity + d * 0.05, 0.01), 0.5, 3.0)
	best = 0.0


func change_power(d: int) -> void:
	flight.feel.power = clampf(snappedf(flight.feel.power + d * 0.5, 0.1), 3.0, 14.0)
	best = 0.0


func toggle_level() -> void:
	flight.self_level = not flight.self_level


func speed_text(v: float) -> String:
	return "%d mph" % roundi(v * 2.23694) if mph else "%d km/h" % roundi(v * 3.6)


func full_screen() -> bool:
	return get_window().mode == Window.MODE_FULLSCREEN


func toggle_screen() -> void:
	get_window().mode = Window.MODE_WINDOWED if full_screen() else Window.MODE_FULLSCREEN


func sharpness_name() -> String:
	return "By itself (now %d %%)" % roundi(SCALES[_auto] * 100) if sharpness < 0 else "%d %%" % roundi(SCALES[sharpness] * 100)


func change_sharpness(d: int) -> void:
	sharpness = posmod(sharpness + 1 + d, SCALES.size() + 1) - 1
	_auto = 0
	_slow_for = 0.0
	get_viewport().scaling_3d_scale = SCALES[maxi(sharpness, 0)]


## On a weak graphics card the picture gets coarser by itself until it runs at 50 frames a second or more.
func _watch_speed(delta: float) -> void:
	if sharpness >= 0 or _auto == SCALES.size() - 1 or delta > 0.5:
		return
	# Forgives a hiccup: only steady slowness counts, and never a screen that shows fewer pictures itself.
	_slow_for = clampf(_slow_for + (delta if delta > 1.0 / _aim_fps else -2.0 * delta), 0.0, 2.0)
	if _slow_for >= 2.0:
		_slow_for = 0.0
		_auto += 1
		get_viewport().scaling_3d_scale = SCALES[_auto]


func _save() -> void:
	if _testing:
		return
	var c := ConfigFile.new()
	for k: String in flight.feel:
		c.set_value("feel", k, flight.feel[k])
	for k: String in ["tilt", "lens", "mph", "volume", "sharpness", "best"]:
		c.set_value("game", k, get(k))
	c.set_value("game", "stick_speed", flight.stick_speed)
	c.set_value("game", "self_level", flight.self_level)
	c.set_value("game", "full_screen", full_screen())
	c.save(SETTINGS)


func _load() -> void:
	var c := ConfigFile.new()
	if c.load(SETTINGS) != OK:
		return
	for k: String in flight.feel:
		flight.feel[k] = float(c.get_value("feel", k, flight.feel[k]))
	for k: String in ["tilt", "lens", "mph", "volume", "sharpness", "best"]:
		set(k, c.get_value("game", k, get(k)))
	flight.stick_speed = c.get_value("game", "stick_speed", 1.0)
	flight.self_level = c.get_value("game", "self_level", false)
	get_viewport().scaling_3d_scale = SCALES[maxi(sharpness, 0)]
	if not c.get_value("game", "full_screen", true):
		get_window().mode = Window.MODE_WINDOWED


func open_menu() -> void:
	menu.open()
	_motor.stream_paused = true
	_wind.stream_paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close_menu() -> void:
	menu.visible = false
	for b: String in BUTTONS:                # the press that closed the page is not one for the drone
		_held[b] = 0.001 if _down(b) else 0.0
	_motor.stream_paused = false
	_wind.stream_paused = false
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	_save()


func quit() -> void:
	_save()
	get_tree().quit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_save()


# ------------------------------------------------------------------- input --

static func _down(b: String) -> bool:
	return Input.is_physical_key_pressed(BUTTONS[b][1]) or Input.get_connected_joypads().any(
		func(id: int) -> bool: return Input.is_joy_button_pressed(id, BUTTONS[b][0]))


func _buttons(delta: float) -> void:
	for b: String in BUTTONS:
		var on := _down(b)
		var was: float = _held.get(b, 0.0)
		_held[b] = was + delta if on else 0.0
		# Held down, the dials go on turning.
		var again: bool = b in ["less", "more", "up", "down"] and was > 0.4 and int(was * 8.0) != int((was + delta) * 8.0)
		if on and (was == 0.0 or again):
			press(b)


func press(b: String) -> void:
	if b == "menu":
		if menu.visible:
			close_menu()
		else:
			open_menu()
	if menu.visible:
		return
	match b:
		"back": put_back()
		"feel": next_feel()
		"level": toggle_level()
		"hide": hud.visible = not hud.visible
		"less": change_gravity(-1)
		"more": change_gravity(1)
		"up": tilt = minf(tilt + 5.0, 60.0)
		"down": tilt = maxf(tilt - 5.0, 0.0)


## x roll right, y pitch forward, z yaw right, w throttle up.
func sticks() -> Vector4:
	var out := Vector4(_keys(KEY_LEFT, KEY_RIGHT), _keys(KEY_DOWN, KEY_UP), _keys(KEY_A, KEY_D), _keys(KEY_S, KEY_W))
	for id in Input.get_connected_joypads():
		out += Vector4(_stick(id, JOY_AXIS_RIGHT_X), -_stick(id, JOY_AXIS_RIGHT_Y), _stick(id, JOY_AXIS_LEFT_X), -_stick(id, JOY_AXIS_LEFT_Y))
	return out.clamp(-Vector4.ONE, Vector4.ONE)


static func _stick(id: int, axis: JoyAxis) -> float:
	var x := Input.get_joy_axis(id, axis)
	return signf(x) * clampf((absf(x) - DEADZONE) / (0.98 - DEADZONE), 0.0, 1.0)


static func _keys(less: Key, more: Key) -> float:
	return float(Input.is_physical_key_pressed(more)) - float(Input.is_physical_key_pressed(less))


# ------------------------------------------------------------------- sound --

## Both sounds are made once at the start and then only change pitch and loudness, which costs next to nothing.
func _sounds() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var n := 22050
	var hum := PackedByteArray()
	var air := PackedByteArray()
	hum.resize(n * 2)
	air.resize(n * 2)
	var low := 0.0
	for i in n:
		var t := float(i) / n
		var x := 0.0
		for f: float in [180.0, 184.0, 191.0]:    # motors never turn quite alike
			x += sin(TAU * f * t) * 0.16 + sin(TAU * f * 2.0 * t) * 0.10 + sin(TAU * f * 3.0 * t) * 0.07
		hum.encode_s16(i * 2, int(clampf(x, -1, 1) * 32000))
		low += (rng.randf_range(-1, 1) - low) * 0.15
		air.encode_s16(i * 2, int(clampf(low * 1.6, -1, 1) * 32000 * minf(1.0, minf(i, n - i) / 300.0 + 0.3)))
	for pair: Array in [[_motor, hum], [_wind, air]]:
		var w := AudioStreamWAV.new()
		w.format = AudioStreamWAV.FORMAT_16_BITS
		w.mix_rate = n
		w.data = pair[1]
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = n
		pair[0].stream = w
		add_child(pair[0])
		pair[0].volume_linear = 0.0
		pair[0].play()
