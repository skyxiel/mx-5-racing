class_name GarageRoom
extends Node3D
## The garage in 3D: the hall, the cars of MyGarage standing in it, and the camera. What the buttons do is in GarageScreen.

const CarScene := preload("res://godot/assets/car/mx5_car.tscn")
const MARK := preload("res://godot/scenes/garage/floor_mark.gdshader")
const MARK_MARGIN := 0.7
const DIST := Vector2(3.0, 15.0)         ## nearest and furthest camera [m]
const PITCH := Vector2(0.03, 1.35)       ## lowest and highest camera angle [rad]
const EYE_FOV := 68.0
const FOV := 38.0

var garage: MyGarage
var hall: GarageHall
var cam: Camera3D
var focus := Vector2.ZERO                ## the point of the floor the camera looks at (x, z)
var yaw := 0.55
var pitch := 0.30
var dist := 9.5
var inside: Dictionary = {}              ## the car the camera sits in, else {}
var look_yaw := 0.0
var look_pitch := 0.0

var _nodes := {}                         ## car id -> Mx5Car
var _half := {}                          ## car id -> footprint: half width, half length [m]
var _mid := {}                           ## car id -> how far the footprint's middle is behind the car's own
var _queue: Array[Dictionary] = []
var _mark: MeshInstance3D
var _now := []                           ## smoothed [focus x, focus z, yaw, pitch, dist]


func _ready() -> void:
	garage = MyGarage.open()
	hall = GarageHall.new()
	add_child(hall)
	var we := WorldEnvironment.new()
	we.environment = hall.environment()
	add_child(we)
	cam = Camera3D.new()
	cam.fov = FOV
	add_child(cam)
	cam.make_current()
	_mark = _floor_mark(1.0)
	add_child(_mark)
	_mark.visible = false
	_queue = garage.cars.duplicate()
	var used := garage.cars.filter(MyGarage.is_in_use)
	if not used.is_empty():
		focus = Vector2(used[0].x, used[0].z)
	_now = [focus.x, focus.y, yaw, pitch, dist]
	Game.on_garage_ready(self)


func _process(delta: float) -> void:
	if not _queue.is_empty():            # one car a frame, so the room shows at once
		show_car(_queue.pop_front())
	_camera(delta)


# --------------------------------------------------------------------- cars --

## True once every car stands in the room.
func ready_now() -> bool:
	return _queue.is_empty()


## Builds the car, or dresses it again after a change.
func show_car(e: Dictionary) -> void:
	if e not in garage.cars:
		return
	var car: Mx5Car = _nodes.get(e.id)
	if car == null:
		car = CarScene.instantiate()
		add_child(car)
		_nodes[e.id] = car
		car.add_child(_floor_mark(0.0))
	car.transform = Transform3D.IDENTITY
	car.set_look(MyGarage.look(e))
	car.stand()
	var shade := car.get_child(car.get_children().find_custom(func(n: Node) -> bool: return n.has_meta("shade"))) as MeshInstance3D
	shade.visible = false                # not part of the car's size
	var b := car.body_shape()            # from the model itself, so a new car needs nothing here
	var wide := maxf(float(b.half_width), (b.mirrors as Vector2).x)
	_half[e.id] = Vector2(wide, (float(b.front) + float(b.rear)) * 0.5)
	_mid[e.id] = (float(b.rear) - float(b.front)) * 0.5
	shade.visible = true
	_size_mark(shade, e.id)
	shade.position = Vector3(0, 0.008, _mid[e.id])
	place(e)


func hide_car(e: Dictionary) -> void:
	if _nodes.has(e.id):
		(_nodes[e.id] as Node).queue_free()
		_nodes.erase(e.id)


func node_of(e: Dictionary) -> Mx5Car:
	return _nodes.get(e.get("id", -1))


## Puts the drawn car where its entry says.
func place(e: Dictionary) -> void:
	var car := node_of(e)
	if car != null:
		var b := Basis(Vector3.UP, float(e.yaw))
		car.stand(Transform3D(b, Vector3(e.x, 0, e.z) - b * Vector3(0, 0, _mid[e.id])))


## The floor a car covers. x, z of an entry are the middle of it.
func print_of(e: Dictionary) -> Dictionary:
	return GaragePlan.print_of(Vector2(e.x, e.z), _half.get(e.id, Vector2(1.02, 1.96)), e.yaw)


func others(e: Dictionary) -> Array:
	return garage.cars.filter(func(c: Dictionary) -> bool: return c.id != e.id).map(print_of)


func fits(e: Dictionary) -> bool:
	return hall.plan.fits(print_of(e), others(e))


## Keeps a car that is being moved inside the walls.
func hold_inside(e: Dictionary) -> void:
	var at := hall.plan.inside(print_of(e))
	e.x = at.x
	e.z = at.y


## Moves the car to the free place nearest to where it is. False when there is none.
func find_place(e: Dictionary) -> bool:
	var p := print_of(e)
	for turn: float in [0.0, PI * 0.5]:
		p.yaw = float(e.yaw) + turn
		var at: Variant = hall.plan.free_spot(p, others(e))
		if at != null:
			e.x = at.x
			e.z = at.y
			e.yaw = p.yaw
			return true
	return false


## The car nearest to a point of the floor, or {}.
func near(at: Vector2, within := 3.2) -> Dictionary:
	var best := {}
	var d := within
	for e: Dictionary in garage.cars:
		var r := Vector2(e.x, e.z).distance_to(at)
		if r < d:
			d = r
			best = e
	return best


## The car under the mouse, or {}.
func car_at(screen: Vector2) -> Dictionary:
	for h: float in [1.0, 0.6, 0.2]:
		var p: Variant = floor_at(screen, h)
		if p != null:
			for e: Dictionary in garage.cars:
				if GaragePlan.contains(print_of(e), p):
					return e
	return {}


## Where the mouse points on the floor (or on a level above it), or null.
func floor_at(screen: Vector2, level := 0.0) -> Variant:
	var p: Variant = Plane(Vector3.UP, level).intersects_ray(cam.project_ray_origin(screen), cam.project_ray_normal(screen))
	return null if p == null else Vector2(p.x, p.z)


# ------------------------------------------------------------------- marks --

func _floor_mark(outline: float) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = PlaneMesh.new()
	var sm := ShaderMaterial.new()
	sm.shader = MARK
	sm.set_shader_parameter(&"outline", outline)
	m.material_override = sm
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.set_meta("shade", true)
	return m


func _size_mark(m: MeshInstance3D, id: int) -> void:
	var h: Vector2 = _half[id]
	(m.mesh as PlaneMesh).size = (h + Vector2(MARK_MARGIN, MARK_MARGIN)) * 2.0
	(m.material_override as ShaderMaterial).set_shader_parameter(&"half_size", h)


## The outline round the chosen car; {} = none.
func mark(e: Dictionary, color := Color.WHITE) -> void:
	_mark.visible = _nodes.has(e.get("id", -1)) and inside.is_empty()
	if _mark.visible:
		_size_mark(_mark, e.id)
		(_mark.material_override as ShaderMaterial).set_shader_parameter(&"tint", color)
		_mark.position = Vector3(e.x, 0.012, e.z)
		_mark.rotation.y = e.yaw


# ------------------------------------------------------------------ camera --

func turn_view(by: Vector2) -> void:
	if inside.is_empty():
		yaw -= by.x
		pitch = clampf(pitch + by.y, PITCH.x, PITCH.y)
	else:
		look_yaw = clampf(look_yaw - by.x, -2.6, 2.6)
		look_pitch = clampf(look_pitch - by.y, -1.0, 0.7)


func zoom_view(factor: float) -> void:
	dist = clampf(dist * factor, DIST.x, DIST.y)


## A stick direction (right, down on the screen) as a direction on the floor.
func on_floor(stick: Vector2) -> Vector2:
	return stick.rotated(-yaw)


func sit_in(e: Dictionary) -> void:
	inside = e
	look_yaw = 0.0
	look_pitch = -0.12


func _camera(delta: float) -> void:
	focus = focus.clamp(-hall.plan.room, hall.plan.room)
	var want := [focus.x, focus.y, yaw, pitch, dist]
	var f := 1.0 - exp(-delta * 9.0)
	for i in want.size():
		_now[i] = lerpf(_now[i], want[i], f)
	var car := node_of(inside)
	cam.near = 0.05
	cam.fov = FOV if car == null else EYE_FOV
	if car != null:
		cam.global_transform = car.global_transform * Transform3D(Basis(Vector3.UP, look_yaw) * Basis(Vector3.RIGHT, look_pitch), car.driver_eye)
		hall.roof.visible = true
		return
	var aim := Vector3(_now[0], 0.55, _now[1])
	var back := Vector3(sin(_now[2]) * cos(_now[3]), sin(_now[3]), cos(_now[2]) * cos(_now[3]))
	var away: float = _now[4]
	for axis in [0, 2]:                  # a wall shortens the view instead of hiding it
		var wall := (GarageHall.SIZE.x if axis == 0 else GarageHall.SIZE.z) - 0.35
		if absf(back[axis]) > 0.001:
			away = minf(away, (wall * signf(back[axis]) - aim[axis]) / back[axis])
	cam.look_at_from_position(aim + back * maxf(away, 1.2), aim)
	hall.roof.visible = cam.position.y < GarageHall.SIZE.y - 0.5
