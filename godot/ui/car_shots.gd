class_name CarShots
extends Node
## Small pictures of cars for the menu cards. One hidden studio takes them one after the other and keeps only the
## pictures, so a page full of cars costs no more graphics memory than one.

const CarScene := preload("res://godot/assets/car/mx5_car.tscn")
const PX := Vector2i(720, 400)

static var _done := {}               ## look -> Texture2D

var _queue: Array = []               ## [look, TextureRect]
var _vp: SubViewport
var _car: Mx5Car


## Shows the car on `on`, now or as soon as its picture is taken.
func take(look: Dictionary, on: TextureRect) -> void:
	var key := JSON.stringify(look)
	if _done.has(key):
		on.texture = _done[key]
		return
	if DisplayServer.get_name() == "headless":
		return
	_queue.append([look, on])
	if _queue.size() == 1:
		_work()


## The picture area of a card, filled in when the picture is there.
func picture(parent: Node, look: Dictionary) -> TextureRect:
	var r := TextureRect.new()
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	parent.add_child(r)
	take(look, r)
	return r


func _work() -> void:
	while not _queue.is_empty():
		var job: Array = _queue[0]
		var key := JSON.stringify(job[0])
		if not _done.has(key):
			if _vp == null:
				_studio()
			_car.set_look(job[0])
			_car.stand()
			_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
			await RenderingServer.frame_post_draw
			_done[key] = ImageTexture.create_from_image(_vp.get_texture().get_image())
		if is_instance_valid(job[1]):
			(job[1] as TextureRect).texture = _done[key]
		_queue.pop_front()
		await get_tree().process_frame
	if _vp != null:
		_vp.queue_free()             # the studio's memory goes back once the pictures are taken
		_vp = null


func _studio() -> void:
	_vp = SubViewport.new()
	_vp.size = PX
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.125, 0.135, 0.155)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.82, 0.95)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true               # floor and wall melt into one backdrop
	env.fog_light_color = Color(0.125, 0.135, 0.155)
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 8.0
	env.fog_depth_end = 17.0
	env.fog_density = 1.0
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.17, 0.18, 0.205)
	floor_mat.roughness = 0.9
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 60)
	plane.material = floor_mat
	var ground := MeshInstance3D.new()
	ground.mesh = plane
	_vp.add_child(ground)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-52, 150, 0)
	key.light_energy = 1.25
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 20.0
	_vp.add_child(key)
	var rim := OmniLight3D.new()
	rim.position = Vector3(3.5, 3.0, -4.0)
	rim.omni_range = 12.0
	rim.light_energy = 2.2
	rim.light_specular = 0.0
	rim.light_color = Color(1.0, 0.82, 0.68)
	_vp.add_child(rim)
	_car = CarScene.instantiate()
	_vp.add_child(_car)
	var cam := Camera3D.new()
	cam.fov = 24.0
	_vp.add_child(cam)
	cam.look_at_from_position(Vector3(-4.6, 1.55, -6.0), Vector3(0, 0.52, 0))
	cam.make_current()
