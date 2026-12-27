class_name CarView
extends SubViewportContainer
## The car in 3D inside a menu, in its own small studio. Drag to turn it, mouse wheel to zoom; it turns slowly by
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
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()      # soft studio: bright above, dark floor, no sun disc
	sm.sky_top_color = Color(0.50, 0.55, 0.62)
	sm.sky_horizon_color = Color(0.26, 0.29, 0.34)
	sm.ground_horizon_color = Color(0.16, 0.18, 0.21)
	sm.ground_bottom_color = Color(0.05, 0.055, 0.065)
	sm.sun_angle_max = 0.0
	sky.sky_material = sm
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.075, 0.088, 0.11)
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.75
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	for l: Array in [[Vector3(-52, 145, 0), 1.05, true], [Vector3(-25, -60, 0), 0.40, false], [Vector3(-20, 10, 0), 0.35, false]]:
		var d := DirectionalLight3D.new()
		d.rotation_degrees = l[0]
		d.light_energy = l[1]
		d.shadow_enabled = l[2]
		d.directional_shadow_max_distance = 16.0
		vp.add_child(d)
	var floor_mesh := CylinderMesh.new()
	floor_mesh.top_radius = 3.4
	floor_mesh.bottom_radius = 3.4
	floor_mesh.height = 0.04
	floor_mesh.radial_segments = 96
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.085, 0.095, 0.115)
	fm.roughness = 0.8
	fm.metallic_specular = 0.25
	floor_mesh.material = fm
	var disc := MeshInstance3D.new()
	disc.mesh = floor_mesh
	disc.position.y = -0.02
	vp.add_child(disc)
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
	_want = (VIEWS.get(key, VIEWS[""]) as Array).duplicate()
	_want[0] = _now[0] + wrapf(float(_want[0]) - float(_now[0]), -180.0, 180.0)   # the short way round
	_idle = not VIEWS.has(key) or key == ""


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
	_cam.position.y = maxf(_cam.position.y, 0.12)
	_cam.look_at(_now[3])


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_LEFT:
			_drag = e.pressed
			_idle = false
			accept_event()
		elif e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_want[2] = clampf(float(_want[2]) * (0.9 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1.11), 2.8, 9.0)
			accept_event()
	elif e is InputEventMouseMotion and _drag:
		_want[0] = float(_want[0]) - e.relative.x * 0.45
		_want[1] = clampf(float(_want[1]) + e.relative.y * 0.3, 1.0, 60.0)
		accept_event()
