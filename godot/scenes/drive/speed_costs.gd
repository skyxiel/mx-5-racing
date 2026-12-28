class_name SpeedCosts
extends Node
## Dev: `-- --circuit=vale --speed-costs[=quick]`: what each part of the picture costs on this graphics card. Holds the
## camera at the middle of every speed-test scene, switches one thing off at a time and prints the GPU time and the
## primitives it saves. `quick` counts primitives only (for a PC without a graphics card).

const SETTLE := 20            ## frames after a change before measuring
const FRAMES := 60

var drive: DriveScene
var quick := false
var _vp: RID


func _init(scene: DriveScene, quick_: bool) -> void:
	drive = scene
	quick = quick_


func run() -> void:
	drive.set_physics_process(false)
	drive.set_process(false)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_vp = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_vp, true)
	var route := SpeedRoute.new(drive)
	var cam := Camera3D.new()
	cam.fov = 65.0
	cam.far = 6000.0
	drive.add_child(cam)
	cam.make_current()
	var window := DisplayServer.window_get_size()
	print("COSTS %s, %s, window %d x %d, settings %s" % [RenderingServer.get_video_adapter_name(), RenderingServer.get_current_rendering_driver_name(), window.x, window.y, Game.settings.data.graphics])
	for i in SpeedRoute.SCENES.size():
		drive.car_visual.apply_state(route.pose(i, 0.5, cam))
		var base := await _measure()
		print("COSTS %s: %.2f ms, %d primitives (%d of them shadows), %d draws (%d shadows)" % [SpeedRoute.SCENES[i], base[0], base[1] + base[2], base[2], base[3] + base[4], base[4]])
		for part: Array in _parts():
			var undo: Callable = (part[1] as Callable).call()
			var now := await _measure()
			undo.call()
			print("COSTS   without %-22s %+6.2f ms, %+8d seen, %+8d in shadows, %+5d draws" % [part[0], now[0] - base[0], now[1] - base[1], now[2] - base[2], now[3] + now[4] - base[3] - base[4]])
	print("COSTS DONE")
	get_tree().quit()


## [GPU ms, primitives seen, in shadows, draws seen, in shadows]
func _measure() -> Array:
	for k in 3 if quick else SETTLE:
		await get_tree().process_frame
	var ms := 0.0
	if not quick:
		for k in FRAMES:
			await get_tree().process_frame
			ms += RenderingServer.viewport_get_measured_render_time_gpu(_vp) / FRAMES
	var out := [ms]
	for what: Viewport.RenderInfo in [Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME]:
		for pass_: Viewport.RenderInfoType in [Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_TYPE_SHADOW]:
			out.append(get_viewport().get_render_info(pass_, what))
	return out


## [name, switch off -> how to put it back]
func _parts() -> Array:
	var env: Environment = ($"../WorldEnvironment" as WorldEnvironment).environment
	var sun := $"../Sun" as DirectionalLight3D
	var scenery := drive.get_node_or_null("Scenery")
	var vp := get_viewport()
	return [
		["shadows", _switch.bind(sun, "shadow_enabled", false)],
		["split blending", _switch.bind(sun, "directional_shadow_blend_splits", false)],
		["2 of 4 shadow splits", _switch.bind(sun, "directional_shadow_mode", DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS)],
		["ambient shading (SSAO)", _switch.bind(env, "ssao_enabled", false)],
		["bloom", _switch.bind(env, "glow_enabled", false)],
		["colour adjustment", _switch.bind(env, "adjustment_enabled", false)],
		["FXAA", _switch.bind(vp, "screen_space_aa", Viewport.SCREEN_SPACE_AA_DISABLED)],
		["grass", _hide.bind([scenery.get_node_or_null("Grass")] if scenery != null else [])],
		["trees, hedges, bushes", _hide.bind(scenery.get_children().filter(func(n: Node) -> bool: return n.name != "Grass") if scenery != null else [])],
		["their shadows", _no_shadow.bind(scenery)],
		["terrain", _hide.bind(drive.vale.find_children("Chunk_*", "", true, false))],
		["terrain shadows", _no_shadow.bind(drive.vale)],
		["the car", _hide.bind([drive.car_visual])],
		["the car's shadow", _no_shadow.bind(drive.car_visual)],
		["HUD", _hide.bind([drive.hud])],
		["45 % of the pixels", _switch.bind(vp, "scaling_3d_scale", 0.67)],
	]


static func _switch(on: Object, key: String, v: Variant) -> Callable:
	var was: Variant = on.get(key)
	on.set(key, v)
	return func() -> void: on.set(key, was)


static func _hide(nodes: Array) -> Callable:
	var was := nodes.filter(func(n: Node) -> bool: return n != null and n.visible)
	for n: Node in was:
		n.visible = false
	return func() -> void:
		for n: Node in was:
			n.visible = true


static func _no_shadow(root: Node) -> Callable:
	var was: Array = [] if root == null else root.find_children("*", "GeometryInstance3D", true, false).filter(func(n: GeometryInstance3D) -> bool: return n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
	for n: GeometryInstance3D in was:
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return func() -> void:
		for n: GeometryInstance3D in was:
			n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
