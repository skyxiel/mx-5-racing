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

var car: Mx5Car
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
	vp.msaa_3d = Viewport.MSAA_4X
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
	_cam.fov = 30.0
	vp.add_child(_cam)
	_place()


func show_look(look: Dictionary) -> void:
	car.set_look(look)
	car.stand()


## key: a slot or shelf id of VIEWS; unknown = the whole car.
func look_at_part(key: String) -> void:
	var views := VIEWS_SEVEN if car.is_seven() else VIEWS
	_want = (views.get(key, views[""]) as Array).duplicate()
	_want[0] = _now[0] + wrapf(float(_want[0]) - float(_now[0]), -180.0, 180.0)   # the short way round
	_idle = not views.has(key) or key == ""


## Swings the camera to {turn, height angle, distance, aim} as in VIEWS and leaves it there.
func look_from(view: Array) -> void:
	_want = view.duplicate()
	_want[0] = _now[0] + wrapf(float(_want[0]) - float(_now[0]), -180.0, 180.0)
	_idle = false


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if _idle and not _drag:
		_want[0] = float(_want[0]) + delta * 7.0
	var f := 1.0 - exp(-delta * 5.0)
	for i in 4:
		_now[i] = lerp(_now[i], _want[i], f)
	_place()


func _place() -> void:
	var a := deg_to_rad(_now[0])
	var e := deg_to_rad(_now[1])
	_cam.position = _now[3] + Vector3(sin(a) * cos(e), sin(e), cos(a) * cos(e)) * float(_now[2])
	_cam.position.y = clampf(_cam.position.y, 0.12, CarWorkshop.CAMERA_TOP)
	_cam.look_at(_now[3])


## A pad's right stick (turn -1..1) and triggers (zoom -1..1, + = nearer).
func pad(turn: float, zoom: float, delta: float) -> void:
	if turn != 0.0:
		_idle = false
		_want[0] = float(_want[0]) + turn * 150.0 * delta
	if zoom != 0.0:
		_want[2] = clampf(float(_want[2]) * exp(-zoom * 1.2 * delta), 2.8, CarWorkshop.CAMERA_RADIUS)


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_LEFT:
			_drag = e.pressed
			_idle = false
			accept_event()
		elif e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_want[2] = clampf(float(_want[2]) * (0.9 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1.11), 2.8, CarWorkshop.CAMERA_RADIUS)
			accept_event()
	elif e is InputEventMouseMotion and _drag:
		_want[0] = float(_want[0]) - e.relative.x * 0.45
		_want[1] = clampf(float(_want[1]) + e.relative.y * 0.3, 1.0, 60.0)
		accept_event()
