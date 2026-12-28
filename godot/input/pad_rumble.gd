class_name PadRumble
extends Node
## Pad vibration while driving: what SimVehicleAdapter.PadRumble reads from the physics, sent to the pad in use.
## Every command to the pad runs out by itself, so a stall or a crash can never leave it buzzing.

const EVERY := 1.0 / 30.0            ## [s] between commands
const LASTS := 0.15                  ## [s] a command runs without a new one
const FADE := 7.0                    ## [1/s] how fast a bump dies away

var drive: DriveScene
var level := Vector2.ZERO            ## x = heavy motor, y = light motor, 0..1
var sent := 0                        ## commands sent since the map loaded
var _due := 0.0
var _pad := -1


func _init(scene: DriveScene) -> void:
	drive = scene


func strength() -> float:
	return clampf(float(Game.settings.get_value("controls", "vibration")), 0.0, 1.0)


func wanted() -> bool:
	return drive._ready_done and drive.sim != null and drive.replay == null and not drive.paused and not Game.menu_open() and not drive.speed_test_running() \
		and drive.pad_driving() and strength() > 0.0


func _process(delta: float) -> void:
	if drive._selftest:
		return
	if not wanted():
		stop()
		return
	var now: Vector2 = drive.sim.PadRumble(delta)
	level = Vector2(maxf(now.x, level.x - FADE * delta), maxf(now.y, level.y - FADE * delta))
	_due -= delta
	if _due > 0.0:
		return
	_due = EVERY
	var pad := pad_id()
	if pad != _pad:
		stop()
		_pad = pad
	if pad < 0:
		return
	if level.x < 0.02 and level.y < 0.02:
		Input.stop_joy_vibration(pad)
		return
	Input.start_joy_vibration(pad, level.y * strength(), level.x * strength(), LASTS)
	sent += 1


## The pad that steers. Never a wheel: its motors belong to the force feedback.
static func pad_id() -> int:
	var ids := Input.get_connected_joypads()
	if ids.has(RawInputState.preferred) and not RawInputState.wheels.has(RawInputState.preferred):
		return RawInputState.preferred
	for id: int in ids:
		if not RawInputState.wheels.has(id):
			return id
	return -1


## A short buzz, for the button in Settings.
static func buzz(amount: float) -> void:
	var id := pad_id()
	if id >= 0:
		Input.start_joy_vibration(id, 0.6 * amount, 0.8 * amount, 0.4)


func stop() -> void:
	level = Vector2.ZERO
	_due = 0.0
	if _pad >= 0 and Input.get_connected_joypads().has(_pad):
		Input.stop_joy_vibration(_pad)
	_pad = -1


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_EXIT_TREE or what == NOTIFICATION_WM_CLOSE_REQUEST:
		stop()
