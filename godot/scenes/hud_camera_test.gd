extends Node3D
## Test scene for cameras + HUD, driven by MockVehicleState (FAKE data).
##
## Fixed-step loop with render interpolation (the pattern the real physics
## will use, §8 "fixed timestep decoupled from render rate"):
##   accumulator += frame delta
##   while accumulator >= FIXED_DT: previous = current; step(FIXED_DT)
##   alpha = accumulator / FIXED_DT       (0..1: how far into the next step)
##   draw interpolate(previous, current, alpha)
## Drawing is therefore up to one step behind the newest physics state, in
## exchange for smooth motion at any frame rate.
##
## Self-test: run with `-- --selftest` to check camera cycling and HUD updates
## automatically; exits with code 0 on pass, 1 on fail.

## Mock step [s]. ASSUMPTION for this display test only; the real physics
## timestep is chosen by the simulation-engineer (PHYSICS_MODEL.md).
@export var fixed_dt: float = 1.0 / 120.0
## Cap on steps per frame so a long hitch can't freeze the game ("spiral of death").
@export var max_steps_per_frame: int = 8

@onready var car: VehicleVisual = $Car
@onready var hud: Hud = $Hud
@onready var rig: CameraRig = $CameraRig

var mock := MockVehicleState.new()
var previous: VehicleState
var current: VehicleState
var accumulator := 0.0
var alpha := 0.0
var display_state: VehicleState

var _selftest := false
var _frame := 0
var _failures: PackedStringArray = []
var _snap := {}


func _ready() -> void:
	current = mock.get_state()
	previous = current.copy()
	display_state = current
	_build_track_markers()
	rig.camera_changed.connect(hud.set_camera_name)
	hud.set_camera_name(rig.active_camera_name())
	_selftest = "--selftest" in OS.get_cmdline_user_args()


func _process(delta: float) -> void:
	accumulator += delta
	var steps := 0
	while accumulator >= fixed_dt and steps < max_steps_per_frame:
		previous = current
		mock.step(fixed_dt)
		current = mock.get_state()
		accumulator -= fixed_dt
		steps += 1
	if steps == max_steps_per_frame:
		accumulator = minf(accumulator, fixed_dt)   # drop the backlog
	alpha = accumulator / fixed_dt
	display_state = VehicleState.interpolate(previous, current, alpha)
	car.apply_state(display_state)
	hud.apply_state(display_state)
	if _selftest:
		_run_selftest()


## Posts around the path so motion is visible on the plain ground.
func _build_track_markers() -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.3, 1.2, 0.3)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.85, 0.1)
	for i in 36:
		var a := TAU * i / 36.0
		for r in [MockVehicleState.CIRCLE_RADIUS - 6.0, MockVehicleState.CIRCLE_RADIUS + 6.0]:
			var post := MeshInstance3D.new()
			post.mesh = mesh
			post.material_override = mat
			post.position = Vector3(r * cos(a), 0.6, -r * sin(a))
			add_child(post)


# ---------------------------------------------------------------- self-test --

func _check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		_failures.append(what)


func _press_cycle() -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = CameraRig.CYCLE_KEY
	ev.keycode = CameraRig.CYCLE_KEY
	ev.pressed = true
	Input.parse_input_event(ev)
	var up := ev.duplicate() as InputEventKey
	up.pressed = false
	Input.parse_input_event(up)


func _run_selftest() -> void:
	_frame += 1
	match _frame:
		10:
			_snap.cam = rig.active_camera_name()
			_snap.speed_text = hud.speed_label.text
			_snap.lap_text = hud.lap_label.text
			_snap.pos = car.global_position
			_snap.sim = current.sim_time
			_snap.wheel = car._spin[0].rotation.x  # front-left wheel spin
			_check(get_viewport().get_camera_3d() == rig.cameras[0], "first camera is current at start")
			_press_cycle()
		12:
			_check(rig.active_index == 1, "Cycle key switches to camera 2 (%s)" % rig.active_camera_name())
			_check(get_viewport().get_camera_3d() == rig.cameras[1], "viewport renders camera 2")
			_check(hud.camera_label.text.contains(rig.active_camera_name()), "HUD shows camera name")
			_press_cycle()
		14:
			_check(rig.active_index == 2, "Cycle key switches to camera 3 (%s)" % rig.active_camera_name())
			_check(get_viewport().get_camera_3d() == rig.cameras[2], "viewport renders camera 3")
			_press_cycle()
		16:
			_check(rig.active_index == 0, "Cycle key wraps back to camera 1")
		120:
			_check(current.sim_time > _snap.sim, "mock advanced (sim_time %.3f -> %.3f s)" % [_snap.sim, current.sim_time])
			var n := current.sim_time / fixed_dt
			_check(absf(n - roundf(n)) < 1e-6, "sim_time is a whole number of fixed steps")
			_check(alpha >= 0.0 and alpha <= 1.0, "interpolation alpha in [0,1] (%.3f)" % alpha)
			_check(car.global_position.distance_to(_snap.pos) > 0.1, "car moved")
			_check(car._spin[0].rotation.x != _snap.wheel, "wheel spin changed")
			_check(hud.lap_label.text != _snap.lap_text, "HUD lap timer updated (%s)" % hud.lap_label.text)
			var expect := "%3d km/h" % roundi(display_state.speed * 3.6)
			_check(hud.speed_label.text == expect, "HUD speed = state m/s x 3.6 (%s)" % hud.speed_label.text)
			_check(hud.gear_label.text == str(display_state.gear), "HUD gear matches state (%s)" % hud.gear_label.text)
			_check(is_equal_approx(hud.rpm_bar.value, minf(display_state.engine_rpm, hud.rpm_bar.max_value)), "RPM bar matches state")
			_mock_timing_check()
			print("SELFTEST %s (%d failures)" % ["PASSED" if _failures.is_empty() else "FAILED", _failures.size()])
			get_tree().quit(0 if _failures.is_empty() else 1)


## Steps a separate mock for 40 s of sim time to check laps and sectors roll over.
func _mock_timing_check() -> void:
	var m := MockVehicleState.new()
	var sectors_seen := {}
	for i in int(40.0 / fixed_dt):
		m.step(fixed_dt)
		sectors_seen[m.get_state().sector_index] = true
	var s := m.get_state()
	_check(s.lap_number >= 2 and s.last_lap_time > 0.0, "mock completes a lap (lap %d, last %.3f s)" % [s.lap_number, s.last_lap_time])
	_check(sectors_seen.size() == MockVehicleState.SECTOR_COUNT, "all %d sectors visited" % MockVehicleState.SECTOR_COUNT)
	_check(Hud.format_time(83.4567) == "1:23.457", "format_time(83.4567) = 1:23.457")
