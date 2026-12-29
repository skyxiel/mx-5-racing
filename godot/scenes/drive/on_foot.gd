class_name OnFoot
extends Node
## Getting out of the car, walking about and getting back in (ADR-120). The walking itself is Walker; this part knows the
## car: when the driver may leave it, the way over the door, and that it stays parked meanwhile.

enum { IN_CAR, GETTING_OUT, WALKING, GETTING_IN }

const STILL := 0.4                               ## [m/s] the car stands
const REACH := 1.4                               ## [m] from the bodywork: near enough to get in
const PROMPT_AFTER := 1.2                        ## [s] standing still before the car says how to get out
const PROMPT_FOR := 7.0
const FADE := 0.16                               ## [s] each way, where nobody can climb over the door
const CLIMB: Array[float] = [0.55, 0.42, 0.48]   ## [s] up, over the door, down

var drive: DriveScene
var walker: Walker
var state := IN_CAR
var active: bool:
	get: return state != IN_CAR

var _layer: CanvasLayer
var _prompt: Label
var _dark: ColorRect
var _still := 0.0
var _poses: Array[DriverPose] = []               ## the climb, in the car's frame: seated, standing on the seat, over the door, beside the car
var _climb := 0.0
var _track_hint := -1
var _fading: Tween
var _beside := Transform3D.IDENTITY              ## where the driver stands beside the car, in its frame


func _init(scene: DriveScene) -> void:
	drive = scene
	name = "OnFoot"
	process_priority = 6                         # after the car is drawn


func _ready() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 5
	add_child(_layer)
	_dark = ColorRect.new()
	_dark.color = Color(0, 0, 0, 0)
	_dark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_dark)
	_prompt = Label.new()
	_prompt.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_prompt.offset_top = -96.0
	_prompt.offset_bottom = -44.0
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.add_theme_font_size_override("font_size", 24)
	_prompt.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	_prompt.add_theme_constant_override("outline_size", 8)
	_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_prompt)


func car() -> Mx5Car:
	return drive.car_visual as Mx5Car


## Why the driver cannot get out here at all; "" = they can.
func forbidden() -> String:
	if drive.sim == null or drive.speed_test_running():
		return "Not possible here"
	if drive.race != null:
		return "Stay in the car during a race"
	if drive.rally != null:
		return "Stay in the car on a stage"
	if drive.event != null:
		return "Stay in the car during an event"
	return ""


## The command: out if in, in if near the car.
func press() -> void:
	if drive.replay != null:             # the car stands still in a replay or photo
		return
	match state:
		IN_CAR:
			var why := forbidden()
			if why == "" and drive.current.speed > STILL:
				why = "Stop the car to get out"
			if why == "" and drive.pit.service_left > 0.0:
				why = "Wait until the pit stop is done"
			if why != "":
				drive.hud.show_message(why, 2.0, 40)
			else:
				get_out()
		WALKING:
			if near_car():
				get_in()


func near_car() -> bool:
	return gap() < REACH


## From the driver on foot to the bodywork [m].
func gap() -> float:
	var q := car().global_transform.affine_inverse() * walker.global_position
	var half := _half()
	return Vector2(maxf(absf(q.x) - half.x, 0.0), maxf(absf(q.z) - half.y, 0.0)).length()


func _half() -> Vector2:
	var h: Array = drive.sim.BodyHalf()
	return Vector2(h[1], h[0])


## Commands of the player while on foot; the rest of the driving commands wait for the car.
func command(cmd: StringName) -> void:
	match cmd:
		&"camera_next":
			walker.first_person = not walker.first_person
			if not drive._selftest:
				Game.settings.set_value("gameplay", "walk_first_person", walker.first_person)
				Game.settings.save()
		&"get_out":
			press()
		&"reset_car":
			if state == WALKING:
				_fade(_seat)
		&"pause", &"screenshot", &"fps_counter", &"headlights":
			drive.run_command(cmd)


## The car stays where it was left.
func hold_car(c: VehicleControls) -> void:
	if active:
		c.steering = 0.0
		c.throttle = 0.0
		c.clutch = 0.0
		c.brake = 1.0
		c.handbrake = 1.0
		c.gear_up = false
		c.gear_down = false


# ---------------------------------------------------------------- out and in --

func get_out() -> void:
	if walker == null:
		walker = Walker.new()
		walker.own_buttons = false
		walker.ground = ground_at
		drive.add_child(walker)
	walker.field = drive.sim.Obstacles
	walker.solids = [{"node": car(), "half": _half()}] as Array[Dictionary]
	_track_hint = -1
	drive.hud.visible = false
	drive.rig.set_process_unhandled_input(false)      # V is the walker's now
	_plan_climb(_door_side(true))
	state = GETTING_OUT
	if _closed():
		_fade(func() -> void:
			_take_over()
			_stand())
		return
	_take_over()
	_climb = 0.0
	_show_climb(0.0)


## The figure leaves the seat for the walker.
func _take_over() -> void:
	walker.figure.accent = suit_colour(Game.car_look())
	car().seat_driver(false)
	walker.look_yaw = _heading()
	walker.look_pitch = -0.12
	walker.velocity = Vector3.ZERO
	walker.first_person = bool(Game.settings.get_value("gameplay", "walk_first_person"))
	walker.start()


func _stand() -> void:
	var at := car().global_transform * _beside
	walker.carried = false
	walker.place(at.origin, at.basis.get_euler().y)
	walker.look_yaw = _heading()
	walker.aim(0.0)
	state = WALKING


func _heading() -> float:
	return Basis(car().global_transform.basis).get_euler().y


func get_in() -> void:
	var here := walker.global_position
	state = GETTING_IN
	_plan_climb(_door_side(false))
	var door := (car().global_transform * _beside).origin
	if _closed() or here.distance_to(door) > 1.7 or _blocked(door):
		_fade(_seat)
		return
	_poses.append(walker.figure.pose.moved(car().global_transform.affine_inverse() * walker.global_transform))      # from where they stand
	_climb = _climb_time()
	_show_climb(0.0)


## Back at the wheel, at once.
func _seat() -> void:
	if walker != null:
		walker.carried = false
		walker.stop()
	_poses.clear()
	state = IN_CAR
	_still = 0.0
	drive.show_driver()
	drive.hud.visible = true
	drive.rig.set_process_unhandled_input(true)
	drive.rig.active_camera().make_current()


## The car was put somewhere else (teleport, restart, garage): the driver goes with it.
func placed() -> void:
	if active:
		if _fading != null:
			_fading.kill()
			_dark.color.a = 0.0
		_seat()


func _fade(then: Callable) -> void:
	if _fading != null and _fading.is_running():
		return
	if drive._selftest:
		then.call()
		return
	_fading = create_tween()
	_fading.tween_property(_dark, "color:a", 1.0, FADE)
	_fading.tween_callback(then)
	_fading.tween_interval(0.05)
	_fading.tween_property(_dark, "color:a", 0.0, FADE * 1.5)


# ------------------------------------------------------------- over the door --

func _closed() -> bool:
	return bool(car().driver_fit().closed)


## +1 = out on the right. Normally the driver's own side; the other one if something stands there.
func _door_side(look_first: bool) -> float:
	var own := signf((car().driver_fit().hip as Vector3).x)
	if look_first and _blocked(_door_point(own)) and not _blocked(_door_point(-own)):
		return -own
	return own


func _door_point(side: float) -> Vector3:
	var hip: Vector3 = car().driver_fit().hip
	return car().global_transform * Vector3((_half().x + 0.48) * side, 0, hip.z - 0.30)


func _blocked(at: Vector3) -> bool:
	return walker.field != null and (walker.field.PushOut(at, Walker.RADIUS) as Vector3).distance_to(at) > 0.15


func _plan_climb(side: float) -> void:
	var c := car()
	var fit := c.driver_fit()
	var hip: Vector3 = fit.hip
	var own := signf(hip.x) == side
	var out := _door_point(side)
	out.y = ground_at(out)
	var turned := _heading() - side * 0.9
	_beside = c.global_transform.affine_inverse() * Transform3D(Basis(Vector3.UP, turned), out)
	var door := 0.62 if c.is_seven() else 0.86         # top of the side
	var seated: DriverPose
	if c.driver_seated():
		seated = c.driver.pose
	else:
		c.seat_driver(true)
		seated = c.driver.pose
		c.seat_driver(false)
	var x := hip.x if own else -hip.x
	var stand := func(pelvis: Vector3, yaw: float) -> DriverPose:
		return DriverPose.idle(0.0).moved(Transform3D(Basis(Vector3.UP, yaw), pelvis - Vector3(0, DriverMesh.HIP.y, 0)))
	var near := 1 if side > 0.0 else 0
	var up: DriverPose = stand.call(Vector3(x + 0.05 * side, hip.y + 0.56, hip.z - 0.12), -0.25 * side)
	up.chest = Transform3D(Basis(Vector3.RIGHT, -0.30) * up.chest.basis, up.chest.origin + Vector3(0.04 * side, -0.04, -0.14))
	for s in 2:
		up.foot[s] = Transform3D(Basis(Vector3.UP, -0.2 * side), Vector3(x + (0.09 if s == 1 else -0.09), hip.y + 0.02, hip.z - 0.20))
	up.hand[near] = DriverPose.grip(near, Vector3(0.74 * side, door + 0.02, hip.z - 0.42), 0.02, Vector3(0, -1, 0), Vector3(-side, 0, -0.3))
	var over: DriverPose = stand.call(Vector3(0.72 * side, door + 0.46, hip.z - 0.20), -0.7 * side)
	over.foot[near] = Transform3D(Basis(Vector3.UP, -0.9 * side), Vector3(1.02 * side, door - 0.30, hip.z - 0.26))
	over.foot[1 - near] = Transform3D(Basis(Vector3.UP, -0.7 * side) * Basis(Vector3.RIGHT, -0.4), Vector3(0.62 * side, door + 0.10, hip.z - 0.08))
	over.hand[1 - near] = DriverPose.grip(1 - near, Vector3(0.70 * side, door + 0.02, hip.z + 0.10), 0.02, Vector3(0, -1, 0), Vector3(side, 0, -0.3))
	_poses = [seated, up, over, DriverPose.idle(0.0).moved(_beside)] as Array[DriverPose]


func _climb_time() -> float:
	var t := CLIMB[0] + CLIMB[1] + CLIMB[2]
	return t + (0.30 if _poses.size() > 4 else 0.0)


## Shows the climb at time _climb, moving on by dt (backwards when getting in).
func _show_climb(dt: float) -> void:
	_climb += dt if state == GETTING_OUT else -dt
	var t := maxf(_climb, 0.0)
	var i := 0
	var long := CLIMB[0]
	while i < _poses.size() - 2 and t > long:
		t -= long
		i += 1
		long = CLIMB[i] if i < CLIMB.size() else 0.30
	walker.carried = true
	walker.global_transform = car().global_transform
	walker.figure.show_pose(_poses[i].mix(_poses[i + 1], smoothstep(0.0, 1.0, t / long)))
	walker.aim(maxf(dt, 0.0001))
	if state == GETTING_OUT and _climb >= _climb_time():
		_stand()
	elif state == GETTING_IN and _climb <= 0.0:
		_seat()


# ------------------------------------------------------------------ per frame --

func _process(delta: float) -> void:
	if not drive._ready_done:
		return
	var menu: bool = drive.paused or (not drive._selftest and Game.menu_open()) or drive.speed_test_running()
	if walker != null:
		walker.frozen = menu or state != WALKING
	if menu:
		_prompt.text = ""
		return
	if (state == GETTING_OUT or state == GETTING_IN) and not _poses.is_empty() and walker != null and walker.carried:
		_show_climb(delta)
	_say(delta)


func _say(delta: float) -> void:
	var text := ""
	if state == IN_CAR:
		_still = _still + delta if drive.current != null and drive.current.speed < STILL else 0.0
		if _still > PROMPT_AFTER and _still < PROMPT_AFTER + PROMPT_FOR and drive.sim != null and forbidden() == "" and not drive._selftest and drive.pit.service_left <= 0.0:
			text = "%s: get out" % PadDevice.prompt(&"get_out")
	elif state == WALKING:
		var parts := PackedStringArray()
		if near_car():
			parts.append("%s: get in" % use_name())
		elif gap() > 25.0:
			parts.append("Car %d m away, %s: back to the car" % [roundi(gap()), PadDevice.prompt(&"reset_car")])
		parts.append("%s: %s view" % [PadDevice.prompt(&"camera_next"), "third person" if walker.first_person else "first person"])
		parts.append("%s: run" % ("RT" if PadDevice.on_pad else "Shift"))
		text = "     ".join(parts)
	_prompt.text = text
	_prompt.offset_top = -300.0 if state == IN_CAR else -96.0      # clear of the driving display
	_prompt.offset_bottom = _prompt.offset_top + 52.0


static func use_name() -> String:
	return "A" if PadDevice.on_pad else PadDevice.prompt(&"get_out")


## A on the pad gets in as well: the button players try first beside a car.
func _unhandled_input(event: InputEvent) -> void:
	var b := event as InputEventJoypadButton
	if state == WALKING and not walker.frozen and b != null and b.pressed and b.button_index == JOY_BUTTON_A and PadDevice.is_pad(b.device):
		press()


## The ground as it is drawn: roads lie a little above the land.
func ground_at(p: Vector3) -> float:
	var y: float = drive.sim.GroundHeightAt(p)
	if drive.vale != null:
		return y + float(drive.vale.DrawnLift(p))
	_track_hint = drive.track.nearest_index(p, _track_hint, 12) if _track_hint >= 0 else drive.track.nearest_index(p)
	var road := drive.track_builder.drawn_height_at(p, _track_hint)
	if is_nan(road):
		return y + (DriveSeat.PIT_Y if drive.pit.lane != null and drive.pit.lane.on_lane(p, _track_hint) else 0.0)
	return y + clampf(road - y, 0.0, 0.1)


## The suit's stripes match the car, bright enough to be seen on the dark suit.
static func suit_colour(look: Dictionary) -> Color:
	var paint := String(look.get("paint", ""))
	var c := Color(paint) if paint != "" else Mx5Car.standard_paint(Mx5Car.car_key(look))
	return Color.from_hsv(c.h, c.s, maxf(c.v, 0.55))
