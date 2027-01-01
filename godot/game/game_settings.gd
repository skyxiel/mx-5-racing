class_name GameSettings
extends RefCounted
## Player settings (not car data): units, HUD elements, graphics, gameplay aids and
## the keyboard command keys. Saved to user://settings.json; anything missing in the
## file takes the default below, so old files keep working.
## Other settings files (each owned by its system): camera -> user://camera_settings.json
## (CameraRig), force feedback -> user://ffb_settings.json (ForceFeedback),
## controls -> user://controls.json (ControlsStore), garage -> user://garage_*.json.

const PATH := "user://settings.json"
const VERSION := 1

## Keyboard keys for game commands (physical keycodes). Rebindable on the Controls tab.
## Car controls (steer/throttle/brake/clutch/shift) are project input actions, also rebindable.
const DEFAULT_KEYS := {
	"pause": KEY_ESCAPE,
	"pause_alt": KEY_P,
	"camera_next": KEY_V,
	"reset_car": KEY_R,
	"restart_lap": KEY_BACKSPACE,
	"garage": KEY_G,
	"ffb_settings": KEY_F3,
	"test_pad": KEY_T,
	"screenshot": KEY_F10,
	"debug_overlay": KEY_F12,
	"fps_counter": KEY_F11,
	"look_minimap_zoom": KEY_M,
	"headlights": KEY_L,
	"get_out": KEY_F,
}
const KEY_TITLES := {
	"pause": "Pause menu", "pause_alt": "Pause (second key)", "camera_next": "Next camera",
	"reset_car": "Reset car to the road", "restart_lap": "Restart lap", "garage": "Garage",
	"ffb_settings": "Force-feedback panel", "test_pad": "Test pad / time-trial start",
	"screenshot": "Screenshot", "debug_overlay": "Debug overlay", "fps_counter": "Frame-rate counter", "look_minimap_zoom": "Minimap zoom",
	"headlights": "Headlights", "get_out": "Get out of the car, get in",
}

const HUD_ITEMS := [
	["speed", "Speed and gear"], ["rpm", "Rev bar and shift lights"], ["timing", "Lap timing"],
	["tt", "Time-trial delta and sectors"], ["minimap", "Minimap"], ["inputs", "Input bars"], ["tyres", "Tyre temperatures and pressures"], ["fuel", "Fuel"], ["weather", "Changing weather: road and forecast"],
	["hint", "Controls hint"], ["setup", "Setup badge (MODIFIED / estimates)"], ["ffb_graph", "Force-feedback graph"],
	["debug", "Debug overlay (F12)"],
]

const DEFAULTS := {
	"version": VERSION,
	"units": "kmh",
	"hud": {"speed": true, "rpm": true, "timing": true, "tt": true, "minimap": true, "inputs": true, "tyres": true, "fuel": true, "weather": true, "damage": true,
		"hint": true, "setup": true, "ffb_graph": false, "debug": false},
	"minimap_rotate": true,
	"graphics": {"window_mode": "windowed", "resolution": "1600x900", "vsync": "on", "aa": "fxaa",
		"shadows": "medium", "render_scale": 1.0, "fps_cap": 0, "fps_counter": "off", "scenery": true, "foliage": "high"},
	"conditions": {"weather": "dry", "tyre_temp": "warm", "time": "day", "time_pass": "off", "day": "normal", "headlights": "auto"},
	"sound": {"master": 0.8, "engine": 1.0, "tyres": 1.0, "wind": 1.0, "music": 0.7},
	"cutscenes": {"opening": true, "maps": true},
	"gameplay": {"auto_pause": true, "ghost": true, "brake_line": true, "fuel_rate": 1.0, "wear_rate": 1.0, "pit_limiter": true, "damage": "normal", "debug_menu": true, "show_driver": true, "walk_first_person": false, "against": "best", "look_for_updates": true},
	"player": {"name": "", "first_name": ""},
	"session": {"mode": "drive", "drive": "vale", "time_trial": "vale", "race": "uk_brands_hatch", "rally": "vale_rally_v1", "drift": "vale", "touge": "tg_rokko_down", "kart": "kt_daytona_mk"},
	"kart": {"event": "race", "kart": "sr5", "before": "", "laps": 5, "rivals": 7, "level": "medium", "start": "back"},
	"touge": {"rival": "hayase", "first": "chase", "cars": "same"},
	"race": {"laps": 5, "rivals": 11, "level": "medium", "start": "back", "cars": "same", "skill": 55, "challenge": "even", "aggression": 50, "patience": 50, "clean": 50},
	"ui": {"reduce_motion": false},
	"controls": {"profile": "auto", "pad_help": 1.0, "pad_smooth": 0.5, "vibration": 0.8},
	"keys": {},
	"teleport_last": "",
}

const RESOLUTIONS := ["1280x720", "1366x768", "1600x900", "1920x1080", "2560x1440", "3840x2160"]
const FPS_CAPS := [0, 30, 60, 75, 120, 144, 165, 240]
## Shift lights: light the bar from this share of the rev limit up to the last one at SHIFT_LIGHT_TOP.
## Driver-display preference (where the lights start), not car data: the limit itself comes from the sim.
const SHIFT_LIGHT_FROM := 0.82
const SHIFT_LIGHT_TOP := 0.97

var data: Dictionary = {}
var path := PATH


static func load_from(file_path: String = PATH, use_file := true) -> GameSettings:
	var s := GameSettings.new()
	s.path = file_path
	s.data = DEFAULTS.duplicate(true)
	if use_file:
		_merge(s.data, SaveStore.read(file_path))
	return s


static func _merge(into: Dictionary, from: Dictionary) -> void:
	for k: Variant in from:
		if into.has(k) and into[k] is Dictionary and from[k] is Dictionary:
			_merge(into[k], from[k])
		else:
			into[k] = from[k]


func save() -> bool:
	return SaveStore.write(path, data)


func get_value(section: String, key: String) -> Variant:
	var sec: Variant = data.get(section)
	if sec is Dictionary:
		return (sec as Dictionary).get(key, (DEFAULTS[section] as Dictionary).get(key))
	return null


func set_value(section: String, key: String, v: Variant) -> void:
	if not (data.get(section) is Dictionary):
		data[section] = {}
	data[section][key] = v


func hud_on(item: String) -> bool:
	return bool(get_value("hud", item))


func mph() -> bool:
	return data.get("units", "kmh") == "mph"


## Speed for display: m/s -> km/h or mph (conversion at the display boundary only).
## 1 m/s = 3.6 km/h; 1 mph = 0.44704 m/s exactly (international mile / hour).
func speed_value(mps: float) -> float:
	return mps / 0.44704 if mph() else mps * 3.6


func speed_unit() -> String:
	return "mph" if mph() else "km/h"


func key(cmd: String) -> int:
	var k: Dictionary = data.get("keys", {})
	return int(k.get(cmd, DEFAULT_KEYS.get(cmd, KEY_NONE)))


func set_key(cmd: String, code: int) -> void:
	if not (data.get("keys") is Dictionary):
		data["keys"] = {}
	data["keys"][cmd] = code


## Command for a key press, or "" (physical keycodes).
func command_for_key(code: int) -> String:
	for cmd: String in DEFAULT_KEYS:
		if key(cmd) == code:
			return cmd
	return ""


# ---------------------------------------------------------------- graphics --

## Applies the graphics section to the window, the root viewport and the renderer.
func apply_graphics(vp: Viewport) -> void:
	var g: Dictionary = data["graphics"]
	var headless := DisplayServer.get_name() == "headless"
	if not headless:
		var mode := DisplayServer.WINDOW_MODE_WINDOWED
		match String(g.get("window_mode", "windowed")):
			"borderless":
				mode = DisplayServer.WINDOW_MODE_FULLSCREEN
			"fullscreen":
				mode = DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
		if DisplayServer.window_get_mode() != mode:
			DisplayServer.window_set_mode(mode)
		if mode == DisplayServer.WINDOW_MODE_WINDOWED:
			var r := String(g.get("resolution", "1600x900")).split("x")
			if r.size() == 2:
				var want := Vector2i(int(r[0]), int(r[1]))
				var screen := DisplayServer.screen_get_usable_rect()
				want = want.min(screen.size)
				if DisplayServer.window_get_size() != want:
					DisplayServer.window_set_size(want)
					DisplayServer.window_set_position(screen.position + (screen.size - want) / 2)
		var vs := DisplayServer.VSYNC_ENABLED
		match String(g.get("vsync", "on")):
			"off":
				vs = DisplayServer.VSYNC_DISABLED
			"adaptive":
				vs = DisplayServer.VSYNC_ADAPTIVE
		DisplayServer.window_set_vsync_mode(vs)
	Engine.max_fps = int(g.get("fps_cap", 0))
	var aa := String(g.get("aa", "fxaa"))
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if aa == "fxaa" else Viewport.SCREEN_SPACE_AA_DISABLED
	vp.use_taa = aa == "taa"
	vp.msaa_3d = {"msaa2": Viewport.MSAA_2X, "msaa4": Viewport.MSAA_4X, "msaa8": Viewport.MSAA_8X}.get(aa, Viewport.MSAA_DISABLED)
	var rs := clampf(float(g.get("render_scale", 1.0)), 0.5, 1.0)
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if rs < 0.999 else Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = rs
	var sh := String(g.get("shadows", "medium"))
	RenderingServer.directional_shadow_atlas_set_size({"low": 2048, "medium": 4096, "high": 8192}.get(sh, 4096), true)
	RenderingServer.directional_soft_shadow_filter_set_quality(
		{"low": RenderingServer.SHADOW_QUALITY_HARD, "medium": RenderingServer.SHADOW_QUALITY_SOFT_LOW,
		"high": RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM}.get(sh, RenderingServer.SHADOW_QUALITY_SOFT_LOW))


## Scene part of the graphics settings (sun shadows), for a scene with a DirectionalLight3D in group "sun".
func apply_scene(tree: SceneTree) -> void:
	var sh := String(get_value("graphics", "shadows"))
	for n: Node in tree.get_nodes_in_group(&"sun"):
		var l := n as DirectionalLight3D
		if l == null:
			continue
		l.shadow_enabled = sh != "off"
		l.directional_shadow_max_distance = {"low": 120.0, "medium": 200.0, "high": 320.0}.get(sh, 200.0)
