class_name CameraRig
extends Node
## Owns the Camera3D children and cycles the active one.
##
## V key here (C is the clutch). Pad and wheel buttons come from the controls
## config ("commands.camera_next", per profile and device) via the scene, which
## calls cycle(); no joypad button is hard-coded, so a wheel's buttons cannot
## collide with a pad layout.
##
## Settings (persist = true): user://camera_settings.json keeps the last camera
## and each camera's settings (PB stage 2 "each view remembers its own settings"):
##   {"active": "Driver",
##    "fov": {"Bonnet": 60, ...},                  vertical FOV per camera [deg]
##    "screen": {"diagonal_in": 0, "aspect_w": 16, "aspect_h": 9, "distance_cm": 0},
##    "head_motion": true, "head_motion_gain": 1.0}
## Driver FOV: the FOV calculator gives the angle the screen really fills at the
## owner's eye, vertical FOV = 2 atan(screen height / 2 / distance). Until the
## owner enters a screen size and distance (0 = unknown) it stays at 60 deg.
## Replay sets its own FOV every frame (zoom), so its "fov" entry is unused.

signal camera_changed(camera_name: String)

const CYCLE_KEY := KEY_V
const SETTINGS_PATH := "user://camera_settings.json"
const DEFAULT_DRIVER_FOV := 60.0   ## [deg] placeholder until the owner's screen is known

## Load and save user://camera_settings.json (off in test scenes).
@export var persist := false
## Camera to start on when nothing is saved.
@export var default_camera := ""

var cameras: Array[Camera3D] = []
var active_index := 0
var settings := {}


func _ready() -> void:
	for c in get_children():
		if c is Camera3D:
			cameras.append(c)
			# Without this a car running beside the player sounds as if it drove away from a standing listener.
			(c as Camera3D).doppler_tracking = Camera3D.DOPPLER_TRACKING_IDLE_STEP
	settings = load_settings() if persist else default_settings()
	apply_settings()
	if cameras.is_empty():
		return
	var start := index_of(str(settings.get("default", "")))   # Settings > Camera "start with" (menus, 2026-12-19)
	if start < 0:
		start = index_of(str(settings.get("active", "")))
	if start < 0:
		start = maxi(index_of(default_camera), 0)
	_activate(start)


func _unhandled_input(event: InputEvent) -> void:
	if _is_cycle_key(event):
		cycle()
		get_viewport().set_input_as_handled()


## True in the driver's view, where the car sounds duller.
func inside_car() -> bool:
	return active_index < cameras.size() and cameras[active_index].name in [&"Driver"]


func cycle() -> void:
	if cameras.is_empty():
		return
	select((active_index + 1) % cameras.size())


## Make camera i current; remembers it when persist is on.
func select(i: int) -> void:
	_activate(i)
	if persist:
		settings["active"] = active_camera_name()
		save_settings()


## Held look buttons: 60 deg to a side, 180 deg back (back wins). Cameras without look_yaw ignore it.
func look(left: bool, right: bool, back: bool) -> void:
	var yaw := PI if back else (deg_to_rad(60.0) * (float(left) - float(right)))
	for c in cameras:
		if &"look_yaw" in c:
			c.set(&"look_yaw", yaw)


func index_of(camera_name: String) -> int:
	for i in cameras.size():
		if cameras[i].name == camera_name:
			return i
	return -1


func active_camera_name() -> String:
	return cameras[active_index].name if not cameras.is_empty() else ""


func active_camera() -> Camera3D:
	return cameras[active_index] if not cameras.is_empty() else null


func _activate(i: int) -> void:
	active_index = i
	cameras[i].make_current()
	camera_changed.emit(cameras[i].name)


# ------------------------------------------------------------------- settings --

static func default_settings() -> Dictionary:
	return {
		"active": "",
		"default": "",
		"fov": {},
		"screen": {"diagonal_in": 0.0, "aspect_w": 16.0, "aspect_h": 9.0, "distance_cm": 0.0},
		"head_motion": true,
		"head_motion_gain": 1.0,
	}


static func load_settings() -> Dictionary:
	var s := default_settings()
	s.merge(SaveStore.read(SETTINGS_PATH), true)
	return s


func save_settings() -> void:
	write_settings(settings)


## Writes a settings dictionary (the Settings screen uses this while not driving).
static func write_settings(s: Dictionary) -> void:
	SaveStore.write(SETTINGS_PATH, s)


## Vertical FOV [deg] the screen fills at the viewer's eye, or 0 if unknown.
static func fov_from_screen(screen: Dictionary) -> float:
	var diag := float(screen.get("diagonal_in", 0.0)) * 2.54
	var dist := float(screen.get("distance_cm", 0.0))
	var aw := float(screen.get("aspect_w", 16.0))
	var ah := float(screen.get("aspect_h", 9.0))
	if diag <= 0.0 or dist <= 0.0 or aw <= 0.0 or ah <= 0.0:
		return 0.0
	var h := diag * ah / sqrt(aw * aw + ah * ah)
	return rad_to_deg(2.0 * atan(h * 0.5 / dist))


## Push FOVs and head-motion settings onto the cameras.
func apply_settings() -> void:
	var fovs: Dictionary = settings.get("fov", {})
	for c in cameras:
		if fovs.has(String(c.name)):
			c.fov = float(fovs[String(c.name)])
		if c is CockpitCamera and (c as CockpitCamera).is_driver_view:
			var calc := fov_from_screen(settings.get("screen", {}))
			if calc > 0.0:
				c.fov = calc
			elif not fovs.has(String(c.name)):
				c.fov = DEFAULT_DRIVER_FOV
			(c as CockpitCamera).head_motion = bool(settings.get("head_motion", true))
			(c as CockpitCamera).head_motion_gain = float(settings.get("head_motion_gain", 1.0))


func _is_cycle_key(event: InputEvent) -> bool:
	var k := event as InputEventKey
	return k != null and k.pressed and not k.echo and k.physical_keycode == CYCLE_KEY
