class_name CameraPage
extends SettingsPage
## Camera: start camera, field of view, screen-based FOV calculator, head movement.

const CAMERAS := ["Driver", "Bonnet", "Chase", "FarChase", "Replay", "Drone"]

var _cam: Dictionary = {}
var _fov_label: Label
var _dirty := false


func page_title() -> String:
	return "Camera"


func build() -> void:
	_cam = CameraRig.load_settings() if not Game.selftest else CameraRig.default_settings()
	var items: Array = [["", "Last used"]]
	for c: String in CAMERAS:
		items.append([c, c])
	Ui.option_row(body, "Start with camera", items, String(_cam.get("default", "")), func(id: Variant) -> void:
		_cam["default"] = id
		_changed())
	Ui.section(body, "Field of view (vertical)")
	var fovs: Dictionary = _cam.get("fov", {})
	for c: String in ["Driver", "Bonnet", "Chase", "FarChase", "Drone"]:
		var cur := float(fovs.get(c, {"Chase": 65.0, "Drone": 78.0}.get(c, CameraRig.DEFAULT_DRIVER_FOV)))
		Ui.slider_row(body, c, 30.0, 100.0, 1.0, cur, "%.0f deg", func(x: float) -> void:
			(_cam["fov"] as Dictionary)[c] = x
			_changed())
	_build_calculator()
	Ui.section(body, "Head movement")
	Ui.check_row(body, "Head moves with g-forces (driver view)", bool(_cam.get("head_motion", true)), func(on: bool) -> void:
		_cam["head_motion"] = on
		_changed())
	Ui.slider_row(body, "Head movement amount", 0.0, 2.0, 0.05, float(_cam.get("head_motion_gain", 1.0)), "%.2f x", func(x: float) -> void:
		_cam["head_motion_gain"] = x
		_changed())
	Ui.section(body, "Driver")
	Ui.check_row(body, "Show the driver in the car (arms and hands in the driver view)", bool(Game.settings.get_value("gameplay", "show_driver")), func(on: bool) -> void:
		Game.settings.set_value("gameplay", "show_driver", on))
	_changed(false)


## Driver view at true size: vertical FOV = 2 atan(screen height / 2 / distance) (PROJECT_BRIEF stage 2).
func _build_calculator() -> void:
	Ui.section(body, "FOV calculator (driver view)")
	Ui.para(body, "Enter your screen size and how far your eyes are from it: the driver view then shows the world at its true size. Diagonal 0 = off (use the Driver slider).")
	var sc: Dictionary = _cam.get("screen", {})
	Ui.slider_row(body, "Screen diagonal", 0.0, 65.0, 0.5, float(sc.get("diagonal_in", 0.0)), "%.1f in", func(x: float) -> void:
		(_cam["screen"] as Dictionary)["diagonal_in"] = x
		_changed())
	Ui.option_row(body, "Aspect ratio", [["16:9", "16:9"], ["16:10", "16:10"], ["21:9", "21:9 (ultrawide)"], ["32:9", "32:9"], ["4:3", "4:3"]],
		"%d:%d" % [int(sc.get("aspect_w", 16)), int(sc.get("aspect_h", 9))], func(id: Variant) -> void:
		var p := String(id).split(":")
		(_cam["screen"] as Dictionary)["aspect_w"] = float(p[0])
		(_cam["screen"] as Dictionary)["aspect_h"] = float(p[1])
		_changed())
	Ui.slider_row(body, "Eye to screen distance", 0.0, 200.0, 1.0, float(sc.get("distance_cm", 0.0)), "%.0f cm", func(x: float) -> void:
		(_cam["screen"] as Dictionary)["distance_cm"] = x
		_changed())
	_fov_label = Ui.label(body, "", Ui.SIZE_BODY, Ui.ACCENT)


func _changed(dirty := true) -> void:
	_dirty = _dirty or dirty
	var vf := CameraRig.fov_from_screen(_cam.get("screen", {}))
	if _fov_label != null:
		if vf > 0.0:
			var sc: Dictionary = _cam.screen
			var hf := rad_to_deg(2.0 * atan(tan(deg_to_rad(vf) / 2.0) * float(sc.aspect_w) / float(sc.aspect_h)))
			_fov_label.text = "Calculated driver FOV: %.1f deg vertical (%.1f deg horizontal); the Driver slider is ignored." % [vf, hf]
		else:
			_fov_label.text = "Calculator off: the driver view uses the Driver slider."
	if dirty and Game.drive != null and Game.drive.get("rig") != null:
		var rig: CameraRig = Game.drive.rig
		rig.settings.merge(_cam, true)
		rig.apply_settings()


func save_page() -> void:
	if not _dirty or Game.selftest:
		return
	var s := CameraRig.load_settings()
	s.merge(_cam, true)
	if Game.drive != null and Game.drive.get("rig") != null:
		s["active"] = (Game.drive.rig as CameraRig).active_camera_name()
	CameraRig.write_settings(s)
