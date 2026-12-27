class_name DriveWeather
extends Node
## Weather in the drive scene: hands it to the physics, and shows the sky, the wet road and the rain. An approximation:
## one wetness for the whole map, no puddles to avoid, no spray.

const RAIN_SHADER := preload("res://godot/assets/track/rain.gdshader")
const STREAKS := 5000

var drive: DriveScene
var id := "dry"
var _rain: MultiMeshInstance3D


func _init(scene: DriveScene, weather: String) -> void:
	drive = scene
	id = weather


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set(&"wetness", 0.0)


## Before the ground is loaded.
func to_sim() -> void:
	var w := Conditions.row(id)
	drive.sim.SetWeather(w.wetness, w.air_c, String(Game.settings.get_value("conditions", "tyre_temp")))


func show_it(we: WorldEnvironment, sun: DirectionalLight3D) -> void:
	var w := Conditions.row(id)
	RenderingServer.global_shader_parameter_set(&"wetness", w.wetness)
	if id == "dry":
		return
	var rain := id == "rain"
	var env := we.environment.duplicate() as Environment
	env.sky = env.sky.duplicate()
	var sky := env.sky.sky_material.duplicate() as ShaderMaterial
	env.sky.sky_material = sky
	sky.set_shader_parameter("top", Color(0.36, 0.41, 0.47) if rain else Color(0.36, 0.49, 0.66))
	sky.set_shader_parameter("horizon", Color(0.60, 0.64, 0.68) if rain else Color(0.72, 0.78, 0.83))
	sky.set_shader_parameter("cloud_lit", Color(0.62, 0.65, 0.69) if rain else Color(0.88, 0.90, 0.93))
	sky.set_shader_parameter("cloud_shade", Color(0.42, 0.45, 0.50) if rain else Color(0.60, 0.65, 0.72))
	sky.set_shader_parameter("cover", 0.22 if rain else 0.36)
	env.ambient_light_color = Color(0.74, 0.79, 0.84)
	env.ambient_light_energy = 0.85
	env.fog_light_color = Color(0.58, 0.62, 0.66) if rain else Color(0.70, 0.76, 0.82)
	env.fog_density = 0.0022 if rain else 0.0007
	env.adjustment_saturation = 0.86 if rain else 0.98
	we.environment = env
	sun.light_energy = 0.28 if rain else 0.75
	sun.light_color = Color(0.86, 0.91, 1.0) if rain else Color(1.0, 0.97, 0.92)
	sun.shadow_blur = 2.5
	for m: MeshInstance3D in drive.track_builder.find_children("*", "MeshInstance3D", true, false):   # the two small tracks
		var mat := m.material_override as StandardMaterial3D
		if mat != null and mat.vertex_color_use_as_albedo:
			mat.albedo_color = Color.WHITE.darkened(0.45 * w.wetness)
			mat.roughness = lerpf(mat.roughness, 0.25, w.wetness)
	if rain:
		_make_rain()


## Streaks in a box round the camera; the shader moves and wraps them, so nothing is updated per frame here.
func _make_rain() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(0.012, 0.55)
	var mat := ShaderMaterial.new()
	mat.shader = RAIN_SHADER
	quad.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = quad
	mm.instance_count = STREAKS
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in STREAKS:
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(rng.randf(), rng.randf(), rng.randf())))
	_rain = MultiMeshInstance3D.new()
	_rain.multimesh = mm
	_rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rain.custom_aabb = AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5)
	add_child(_rain)
