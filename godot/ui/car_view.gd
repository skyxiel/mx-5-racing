class_name CarView
extends SubViewportContainer
## The car in 3D inside a menu, standing in the workshop. Drag to turn it, mouse wheel to zoom; it turns slowly by
## itself until touched. look_at_part() swings the camera to what is being changed.

const CarScene := preload("res://godot/assets/car/mx5_car.tscn")
## Camera: turn [deg] (0 = from behind, 180 = nose), height angle [deg], distance [m], aim point.
const VIEWS := {
	"": [218.0, 11.0, 7.2, Vector3(0, 0.55, 0)],
	"wheels": [246.0, 6.0, 4.3, Vector3(-0.45, 0.36, -0.75)],
	"tyres": [246.0, 6.0, 4.3, Vector3(-0.45, 0.36, -0.75)],
	"brakes": [246.0, 4.0, 3.4, Vector3(-0.55, 0.34, -0.95)],
	"suspension": [268.0, 3.0, 6.4, Vector3(0, 0.50, 0)],
	"front_splitter": [205.0, 9.0, 4.6, Vector3(0, 0.35, -1.3)],
	"bonnet": [205.0, 24.0, 5.0, Vector3(0, 0.55, -0.9)],
	"engine": [192.0, 9.0, 4.6, Vector3(0, 0.38, -1.4)],
	"rear_wing": [322.0, 14.0, 5.4, Vector3(0, 0.75, 1.0)],
	"intake_exhaust": [338.0, 6.0, 4.2, Vector3(0, 0.40, 1.5)],
	"roof": [304.0, 20.0, 5.6, Vector3(0, 0.75, 0.6)],
	"roll_bar": [304.0, 20.0, 4.6, Vector3(0, 0.85, 0.9)],
	"canards": [220.0, 8.0, 4.2, Vector3(-0.5, 0.35, -1.6)],
	"side_skirts": [262.0, 4.0, 5.2, Vector3(-0.8, 0.2, 0)],
	"rear_diffuser": [350.0, 3.0, 4.0, Vector3(0, 0.2, 1.8)],
	"exhaust_tip": [20.0, 8.0, 3.2, Vector3(0.24, 0.2, 1.9)],
	"tow_hook": [150.0, 8.0, 3.6, Vector3(0.5, 0.3, -1.9)],
	"sump_guard": [196.0, 2.0, 4.0, Vector3(0, 0.25, -1.6)],
	"light_pod": [205.0, 14.0, 4.4, Vector3(0, 0.75, -1.6)],
	"mud_flaps": [285.0, 6.0, 5.6, Vector3(-0.7, 0.3, 0)],
	"driver_seat": [290.0, 38.0, 3.4, Vector3(-0.36, 0.65, 0.8)],
	"harness": [290.0, 38.0, 3.4, Vector3(-0.36, 0.65, 0.8)],
	"gearbox": [262.0, 24.0, 4.2, Vector3(-0.1, 0.45, 0.1)],
	"differential": [342.0, 4.0, 3.4, Vector3(0, 0.34, 1.3)],
	"steering": [212.0, 8.0, 3.6, Vector3(-0.5, 0.34, -1.1)],
	"steering_wheel": [318.0, 40.0, 3.0, Vector3(0.3, 0.75, 0.2)],
	"tyre_rear": [300.0, 6.0, 3.4, Vector3(-0.6, 0.34, 1.15)],
	"brakes_rear": [292.0, 4.0, 2.8, Vector3(-0.6, 0.32, 1.15)],
	"springs_front": [226.0, 4.0, 3.0, Vector3(-0.55, 0.42, -1.1)],
	"springs_rear": [312.0, 4.0, 3.0, Vector3(-0.55, 0.42, 1.15)],
	"toe_front": [180.0, 12.0, 4.2, Vector3(0, 0.32, -1.2)],
	"toe_rear": [0.0, 10.0, 4.2, Vector3(0, 0.32, 1.3)],
	"side": [270.0, 5.0, 6.8, Vector3(0, 0.5, 0)],
	"fuel_tank": [320.0, 20.0, 4.4, Vector3(-0.3, 0.55, 1.2)],
	"engine_rear": [334.0, 24.0, 4.8, Vector3(0, 0.6, 1.1)],
	"above": [232.0, 30.0, 6.6, Vector3(0, 0.5, 0)],
}

## The same for the Seven, where its parts sit elsewhere.
const VIEWS_SEVEN := {
	"": [218.0, 11.0, 6.2, Vector3(0, 0.45, 0)],
	"wheels": [246.0, 6.0, 3.6, Vector3(-0.40, 0.32, -0.75)],
	"tyres": [246.0, 6.0, 3.6, Vector3(-0.40, 0.32, -0.75)],
	"springs": [212.0, 16.0, 3.2, Vector3(-0.35, 0.36, -1.05)],
	"suspension": [212.0, 16.0, 3.2, Vector3(-0.35, 0.36, -1.05)],
	"gearbox": [330.0, 44.0, 3.2, Vector3(0, 0.45, 0.2)],
	"roof": [222.0, 18.0, 4.2, Vector3(0, 0.75, -0.1)],
	"roll_bar": [304.0, 20.0, 4.4, Vector3(0, 0.75, 0.5)],
	"nosecone": [200.0, 10.0, 3.4, Vector3(0, 0.40, -1.35)],
	"light_pod": [205.0, 10.0, 3.0, Vector3(0, 0.58, -1.15)],
	"wings": [240.0, 14.0, 4.8, Vector3(0, 0.45, 0)],
	"wishbones": [212.0, 16.0, 3.0, Vector3(-0.35, 0.32, -1.10)],
	"aerodynamics": [212.0, 16.0, 3.0, Vector3(-0.35, 0.32, -1.10)],
	"rear_wing": [318.0, 14.0, 4.6, Vector3(0, 0.80, 0.8)],
	"tyre_rear": [310.0, 8.0, 4.0, Vector3(-0.30, 0.34, 1.0)],
	"brakes": [246.0, 4.0, 2.8, Vector3(-0.55, 0.30, -1.0)],
	"exhaust_tip": [282.0, 8.0, 3.8, Vector3(-0.45, 0.32, 0.35)],
	"intake_exhaust": [262.0, 14.0, 4.0, Vector3(-0.30, 0.40, -0.2)],
	"driver_seat": [250.0, 50.0, 3.0, Vector3(0, 0.45, 0.45)],
	"harness": [235.0, 46.0, 2.7, Vector3(0.05, 0.45, 0.5)],
	"steering_wheel": [350.0, 50.0, 2.4, Vector3(0.15, 0.55, 0.2)],
	"steering": [350.0, 50.0, 2.4, Vector3(0.15, 0.55, 0.2)],
	"engine": [205.0, 24.0, 4.2, Vector3(0, 0.50, -0.7)],
}

const REAR_ENGINE := ["single"]
const FOV := 30.0
const NEAR := 0.08
const MOVE_S := 0.34                 ## how long a move to another part takes to settle, about a third of it [s]
const HAND_S := 0.07                 ## the same while the player turns the car
const WHEELS := Vector3(0.75, 0, 1.15)   ## where the wheels are on the car the views were made for [m]
const WHEELS_SEVEN := Vector3(0.70, 0, 1.13)

var car: Mx5Car
var full := false                    ## fills the screen behind the menu: fewer samples per pixel
var shift := Vector2.ZERO            ## how far the middle of the view is moved, in heights of the view, + = right and down
var _speed := [0.0, 0.0, 0.0, Vector3.ZERO]
var _by_hand := false
var _cam: Camera3D
var _now := [218.0, 11.0, 7.2, Vector3(0, 0.55, 0)]
var _want := _now.duplicate()
var _idle := true
var _drag := false


func _init() -> void:
	stretch = true
	custom_minimum_size = Vector2(760, 400)
	mouse_filter = Control.MOUSE_FILTER_STOP
	tooltip_text = "Drag to turn the car, scroll to zoom"


func _ready() -> void:
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_2X if full else Viewport.MSAA_4X
	vp.handle_input_locally = false
	add_child(vp)
	var room := CarWorkshop.new()
	vp.add_child(room)
	var we := WorldEnvironment.new()
	we.environment = room.environment()
	vp.add_child(we)
	car = CarScene.instantiate()
	vp.add_child(car)
	car.stand()
	_cam = Camera3D.new()
	_cam.near = NEAR
	vp.add_child(_cam)
	_place()


func show_look(look: Dictionary) -> void:
	car.set_look(look)
	car.stand()


static func has_view(key: String, seven: bool) -> bool:
	return VIEWS.has(key) or (seven and VIEWS_SEVEN.has(key))


## key: a slot, shelf or setting id of VIEWS; unknown = the whole car.
func look_at_part(key: String) -> void:
	var seven := car.is_seven()
	if key in ["engine", "intake_exhaust"] and String(car.look.get("car", "")) in REAR_ENGINE:
		key = "engine_rear"
	var own := seven and VIEWS_SEVEN.has(key)
	var v: Array = (VIEWS_SEVEN[key] if own else VIEWS.get(key, VIEWS_SEVEN[""] if seven else VIEWS[""])) as Array
	v = v.duplicate()
	# The other cars are longer, shorter or wider: the point looked at moves with their wheels.
	var w := car.corner_point(0)
	var made := WHEELS_SEVEN if own else WHEELS
	var aim: Vector3 = v[3]
	v[3] = Vector3(aim.x * clampf(absf(w.x) / made.x, 0.8, 1.3), aim.y, aim.z * clampf(absf(w.z) / made.z, 0.7, 1.4))
	look_from(v)
	_idle = key == "" or not has_view(key, seven)


## Swings the camera to {turn, height angle, distance, aim} as in VIEWS and leaves it there.
func look_from(view: Array) -> void:
	_want = view.duplicate()
	_want[0] = _now[0] + wrapf(float(_want[0]) - float(_now[0]), -180.0, 180.0)   # the short way round
	_idle = false
	_by_hand = false


## Begins where another camera was, given in the car's own frame, so that the change of place does not show.
func start_at(cam: Vector3, aim: Vector3, fov: float) -> void:
	var d := cam - aim
	_now = [rad_to_deg(atan2(d.x, d.z)), rad_to_deg(asin(clampf(d.y / maxf(d.length(), 0.01), -1.0, 1.0))),
		minf(d.length() * tan(deg_to_rad(fov) * 0.5) / tan(deg_to_rad(FOV) * 0.5), CarWorkshop.CAMERA_RADIUS), aim]
	_speed = [0.0, 0.0, 0.0, Vector3.ZERO]


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if _idle and not _drag:
		_want[0] = float(_want[0]) + delta * 7.0
	advance(delta)


## Moves the camera on. It starts gently, and on a longer way it pulls back, goes round the car and comes in again.
func advance(delta: float) -> void:
	var to := _want.duplicate()
	if not _by_hand:
		var way := absf(float(_want[0]) - float(_now[0])) / 110.0 + (_want[3] as Vector3).distance_to(_now[3]) / 2.6
		to[2] = lerpf(float(to[2]), maxf(float(to[2]), 7.0), clampf(way - 0.15, 0.0, 1.0))
	if not Ui.motion_ok():
		_now = _want.duplicate()
	else:
		for i in 4:
			_ease(i, to[i], HAND_S if _by_hand and i != 3 else MOVE_S, minf(delta, 0.05))
	_place()


## A critically damped spring: no jerk at the start, no swinging past the end.
func _ease(i: int, to: Variant, time: float, delta: float) -> void:
	var w := 2.0 / time
	var x := w * delta
	var f := 1.0 / (1.0 + x + 0.48 * x * x + 0.235 * x * x * x)
	var off: Variant = _now[i] - to
	var t: Variant = (_speed[i] + off * w) * delta
	_speed[i] = (_speed[i] - t * w) * f
	_now[i] = to + (off + t) * f


func _place() -> void:
	var a := deg_to_rad(_now[0])
	var e := deg_to_rad(_now[1])
	_cam.position = _now[3] + Vector3(sin(a) * cos(e), sin(e), cos(a) * cos(e)) * float(_now[2])
	_cam.position.y = clampf(_cam.position.y, 0.12, CarWorkshop.CAMERA_TOP)
	_cam.look_at(_now[3])
	var h := 2.0 * NEAR * tan(deg_to_rad(FOV) * 0.5)
	_cam.set_frustum(h, Vector2(-shift.x, shift.y) * h, NEAR, 100.0)


## A pad's right stick (turn -1..1) and triggers (zoom -1..1, + = nearer).
func pad(turn: float, zoom: float, delta: float) -> void:
	if turn != 0.0:
		_idle = false
		_by_hand = true
		_want[0] = float(_want[0]) + turn * 150.0 * delta
	if zoom != 0.0:
		_by_hand = true
		_want[2] = clampf(float(_want[2]) * exp(-zoom * 1.2 * delta), 2.8, CarWorkshop.CAMERA_RADIUS)


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_LEFT:
			_drag = e.pressed
			_idle = false
			_by_hand = true
			accept_event()
		elif e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_want[2] = clampf(float(_want[2]) * (0.9 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1.11), 2.8, CarWorkshop.CAMERA_RADIUS)
			accept_event()
	elif e is InputEventMouseMotion and _drag:
		_want[0] = float(_want[0]) - e.relative.x * 0.45
		_want[1] = clampf(float(_want[1]) + e.relative.y * 0.3, 1.0, 60.0)
		accept_event()
