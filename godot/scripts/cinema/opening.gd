class_name Opening
extends Node3D
## The scene when the game starts, inside main_menu.tscn: the player's own car wakes up in the dark workshop, drives along a
## real road from the game, and comes back as the menu's picture. The menu follows it without a cut.
## Another road or car: change ROAD and the drives below. Any id of UkStages works; the car is the one from the garage.

const MUSIC := "res://godot/assets/audio/opening.ogg"
const ROAD := "uks_great_orme"
const TerrainBuilderScript := preload("res://godot/scripts/track/TerrainBuilder.cs")
const CircuitBuildingsScript := preload("res://godot/scripts/track/CircuitBuildings.cs")
const ObstacleFieldScript := preload("res://godot/scripts/track/ObstacleField.cs")
const CarAudioScript := preload("res://godot/scripts/audio/CarAudio.cs")
const DARK := 0.08                   ## share of the workshop's light left when the lamps are off
const LAMPS_AT := 1.7                 ## [s] into the first shot
const ENGINE_AT := 0.9
## The drives: [start on the road (m), speed (m/s), first and last rpm].
const PASS := [1530.0, 27.0, 5200.0, 6300.0]
const CHASE := [560.0, 27.0, 4700.0, 6000.0]
const COAST := [1590.0, 29.0, 5200.0, 6200.0]

static var _done := false             ## once per start of the game
static var _asked := false

var menu: Node3D                      ## main_menu.tscn
var scene: Cutscene
var car: Mx5Car
var _world := Node3D.new()
var _track: TrackGeometry
var _puppet: CarPuppet
var _sound: Node
var _lights: CarLights
var _workshop: CarWorkshop
var _lamps := {}                      ## Light3D -> its own energy
var _room_env: Environment
var _road_env: Environment
var _dim := 1.0


## Should it play now? Not in tests or developer runs, unless `-- --cutscenes` asks for it.
static func due() -> bool:
	if _asked:
		_asked = false
		return true
	if _done:
		return false
	_done = true
	var args := OS.get_cmdline_user_args()
	return bool(Game.settings.get_value("cutscenes", "opening")) and (args.is_empty() or "--cutscenes" in args)


## Plays the next time the main menu opens, whatever the settings say.
static func again() -> void:
	_asked = true


## Plays over the menu's scene; then calls `after` (the menu appears).
static func start(menu_scene: Node3D, after: Callable) -> void:
	var o := Opening.new()
	o.menu = menu_scene
	menu_scene.add_child(o)
	o._run(after)


func _run(after: Callable) -> void:
	name = "Opening"
	car = menu.get_node("Turntable/Car") as Mx5Car
	_workshop = menu.get_node("Workshop") as CarWorkshop
	menu.set_process(false)                      # the turntable waits
	_room_env = (menu.get_node("WorldEnvironment") as WorldEnvironment).environment
	for l: Light3D in _workshop.find_children("*", "Light3D", true, false):
		_lamps[l] = l.light_energy
	add_child(_world)
	_world.visible = false
	_lights = CarLights.new(car)
	car.add_child(_lights)
	scene = Cutscene.new()
	add_child(scene)
	scene.finished.connect(_over.bind(after))
	# Black, while the road is built one part per frame. The workshop is lit meanwhile: its reflections are drawn once, now.
	var black: Array[Dictionary] = [{"s": 3600.0, "at": PackedVector3Array([Vector3(-0.6, 1.7, 8.2)]), "look": PackedVector3Array([Vector3(-2.3, 0.45, 0.0)]), "fade_in": 1e6}]
	scene.play(black, load(MUSIC) if ResourceLoader.exists(MUSIC) else null)
	for part: Callable in _parts():
		await get_tree().process_frame
		if not is_inside_tree() or not scene.running:
			return
		part.call()
	await get_tree().process_frame
	if not is_inside_tree() or not scene.running:
		return
	_sound = CarAudioScript.new()
	add_child(_sound)
	_sound.OpenExhaust = DriveScene.open_exhaust(Game.car_look())
	_sound.OpenCar = car.is_seven()
	_sound.Engine = DriveScene.engine_kind(Game.car_look())
	var list := _shots()
	var end := Cutscene.length_of(list)
	scene.title("MX-5 RACING", "", scene._age + end - 3.4, scene._age + end - 0.2, 104)
	scene.change(list)


# -------------------------------------------------------------------- the road --

func _parts() -> Array[Callable]:
	var c := UkStages.circuit(ROAD)
	var d := {}
	return [
		func() -> void:
			_track = TrackGeometry.load_files(c.csv, c.json)
			var road := TrackBuilder.new()
			road.stage = true
			_world.add_child(road)
			road.build(_track),
		func() -> void:
			d.ground = TerrainBuilderScript.new()
			d.ground.Shadows = false
			_world.add_child(d.ground)
			d.ground.Build(c.terrain),
		func() -> void:
			d.scene = JSON.parse_string(FileAccess.get_file_as_string(DataPath.at(c.scene)))
			d.stops = ObstacleFieldScript.new()
			d.buildings = CircuitBuildingsScript.new()
			_world.add_child(d.buildings)
			d.buildings.Build(d.scene, d.ground, d.stops),
		func() -> void:
			var dressing := StageDressing.new()
			_world.add_child(dressing)
			dressing.build(_track, d.stops, d.ground, d.buildings, d.scene),
		func() -> void:
			var plants := StageScenery.new()
			plants.foliage = String(Game.settings.get_value("graphics", "foliage"))
			_world.add_child(plants)
			plants.build_stage(_track, d.ground, d.scene),
		func() -> void:
			_puppet = CarPuppet.new(car, _track)
			_puppet.lateral = 1.2                 # British roads: on the left
			_sky(),
	]


## The driving scene's own sky and sun, on an early morning.
func _sky() -> void:
	var state := (load(Game.DRIVE_SCENE) as PackedScene).get_state()
	var sun := DirectionalLight3D.new()
	for n in state.get_node_count():
		for p in state.get_node_property_count(n):
			var what := state.get_node_property_name(n, p)
			if state.get_node_name(n) == &"WorldEnvironment" and what == &"environment":
				_road_env = (state.get_node_property_value(n, p) as Environment).duplicate()
			elif state.get_node_name(n) == &"Sun" and what != &"transform":
				sun.set(what, state.get_node_property_value(n, p))
	sun.add_to_group(&"sun")
	sun.basis = Basis.looking_at(-SUN.normalized())
	sun.light_color = DayCycle.PAL.sun[3]
	_world.add_child(sun)
	var sky := _road_env.sky.duplicate() as Sky
	var look := sky.sky_material.duplicate() as ShaderMaterial
	for k: String in ["top", "horizon", "cloud_lit", "cloud_shade"]:
		look.set_shader_parameter(k, DayCycle.PAL[k][3])
	sky.sky_material = look
	_road_env.sky = sky
	_road_env.fog_light_color = DayCycle.PAL.fog[3]
	_road_env.ambient_light_color = DayCycle.PAL.ambient[3]
	Game.settings.apply_scene(get_tree())


const SUN := Vector3(-0.75, 0.34, 0.55)      ## towards the sun on that morning


# ------------------------------------------------------------------- the shots --

func _shots() -> Array[Dictionary]:
	var v := func(list: Array) -> PackedVector3Array: return PackedVector3Array(list)
	return [
		{"s": 3.6, "at": v.call([Vector3(2.5, 0.42, -4.7), Vector3(1.6, 0.46, -4.5)]), "look": v.call([Vector3(0.2, 0.50, -1.6), Vector3(0.0, 0.52, -1.6)]), "fov": [38, 34],
			"fade_in": 0.9, "on": func() -> void:
				_driver(true)
				_to_room(DARK), "frame": _wake},
		{"s": 2.0, "at": v.call([Vector3(-2.15, 0.34, -2.35), Vector3(-1.95, 0.40, -1.95)]), "look": v.call([Vector3(-0.75, 0.34, -1.10), Vector3(-0.75, 0.36, -0.95)]), "fov": [34, 32],
			"frame": func(_u: float, _t: float) -> void: _idle(950.0, 0.0)},
		{"s": 2.4, "at": v.call([Vector3(-0.02, 1.16, 1.02), Vector3(-0.12, 1.10, 0.86)]), "look": v.call([Vector3(-0.30, 0.78, -0.2), Vector3(-0.34, 0.76, -0.2)]), "fov": [52, 48],
			"frame": func(_u: float, t: float) -> void: _idle(_blip(t, 0.7), 0.9 if t > 0.7 and t < 1.0 else 0.0)},
		{"s": 1.7, "at": v.call([Vector3(1.7, 0.42, 3.5), Vector3(1.3, 0.42, 3.7)]), "look": v.call([Vector3(0.1, 0.52, 1.6), Vector3(0.1, 0.52, 1.6)]), "fov": [40, 38], "fade_out": 0.25,
			"on": func() -> void: car.set_brake(1.0),
			"frame": func(_u: float, t: float) -> void: _idle(_blip(t, 0.5), 0.9 if t > 0.5 and t < 0.8 else 0.0)},
		_beside(),
		{"s": 3.3, "follow": car, "at": v.call([Vector3(-2.4, 1.0, -4.8), Vector3(-2.7, 1.35, -3.0), Vector3(-2.4, 1.9, 4.2)]), "look": v.call([Vector3(0.0, 0.62, -0.6), Vector3(0.0, 0.62, -0.4), Vector3(0.0, 0.7, -2.0)]), "fov": [50, 52],
			"frame": _drive.bind(CHASE, 3.3)},
		_along_the_sea(),
		{"s": 4.2, "at": v.call([Vector3(2.6, 0.9, 6.4), Vector3(-0.6, 1.7, 8.2)]), "look": v.call([Vector3(0.0, 0.6, 0.0), Vector3(-2.3, 0.45, 0.0)]), "fov": [34, 38], "ease": true, "fade_in": 0.3,
			"on": func() -> void:
				_driver(false)
				_to_room(DARK),
			"frame": _lights_up},
	]


## Low beside the road as the car comes past.
func _beside() -> Dictionary:
	var way := float(PASS[1]) * 2.9
	var at := _road(PASS[0] + 0.62 * way, -1.9, 0.55)
	return {"s": 2.9, "at": PackedVector3Array([at]), "look": PackedVector3Array([Vector3.ZERO]), "fov": [42, 58], "on": _to_road,
		"frame": func(u: float, t: float) -> void:
			_drive(u, t, PASS, 2.9)
			scene.shots[scene.index].look = PackedVector3Array([car.global_position + Vector3.UP * 0.55])}


## Over the road, climbing behind the car until the sea opens up beside it.
func _along_the_sea() -> Dictionary:
	var s := 4.0
	return {"s": s, "at": PackedVector3Array([Vector3.ZERO]), "look": PackedVector3Array([Vector3.ZERO]), "fov": [48, 54], "fade_out": 0.35,
		"frame": func(u: float, t: float) -> void:
			_drive(u, t, COAST, s)
			var k := smoothstep(0.0, 1.0, u)
			var here := float(COAST[0]) + float(COAST[1]) * t
			var shot := scene.shots[scene.index]
			shot.at = PackedVector3Array([_puppet.point(here - 13.0 - 30.0 * k) + Vector3.UP * (4.0 + 30.0 * k)])
			shot.look = PackedVector3Array([_puppet.point(here + 14.0 + 40.0 * k) + SEA * 34.0 * k + Vector3.UP * 0.8])}


const SEA := Vector3(-0.87, 0.0, -0.5)       ## from the road towards the water at COAST


func _road(s: float, left: float, up: float) -> Vector3:
	return _track.at(clampi(roundi((s - _track.s_values[0]) / (_track.s_values[1] - _track.s_values[0])), 0, _track.size() - 1), left) + Vector3.UP * up


func _drive(u: float, t: float, plan: Array, _s: float) -> void:
	var rpm := lerpf(plan[2], plan[3], u)
	_puppet.place(float(plan[0]) + float(plan[1]) * t, plan[1], rpm)
	var away := scene.camera.global_position.distance_to(car.global_position)
	var near := clampf(7.0 / maxf(away, 7.0), 0.12, 1.0) * float(Game.settings.get_value("sound", "engine"))
	_sound.SetVolumes(near, float(Game.settings.get_value("sound", "tyres")), 0.5 * float(Game.settings.get_value("sound", "wind")))
	_sound.Say(rpm, 0.8, float(plan[1]), true, 3)


# --------------------------------------------------------------- the workshop --

func _to_road() -> void:
	_workshop.visible = false
	_world.visible = true
	_beams(0.0)
	(menu.get_node("WorldEnvironment") as WorldEnvironment).environment = _road_env
	car.set_brake(0.0)


func _to_room(light: float) -> void:
	_world.visible = false
	_workshop.visible = true
	(menu.get_node("WorldEnvironment") as WorldEnvironment).environment = _room_env
	car.set_brake(0.0)
	_beams(3.5)
	_light(light)
	_idle(950.0, 0.0)


## The driver sits in the car until it is parked again.
func _driver(on: bool) -> void:
	if on and bool(Game.settings.get_value("gameplay", "show_driver")):
		car.seat_driver(true)
	elif not on and car.driver != null:
		car.seat_driver(false)
		car.driver.queue_free()
		car.driver = null


## The beams are made for a dark road: in the room they are turned down, in the sun they cannot be seen.
func _beams(energy: float) -> void:
	for b in _lights._beams:
		b.light_energy = energy


## The first shot: silence, the engine catches, the headlamps come on.
func _wake(_u: float, t: float) -> void:
	_lights.mode = "on" if t > LAMPS_AT else "off"
	_lights.update(0.0, false)
	if t < ENGINE_AT:
		car.stand()
		return
	var since := t - ENGINE_AT
	_idle(lerpf(300.0, 1750.0, smoothstep(0.0, 0.35, since)) if since < 0.35 else lerpf(1750.0, 950.0, smoothstep(0.35, 1.3, since)), 0.35 if since < 0.4 else 0.0)


static func _blip(t: float, at: float) -> float:
	return 950.0 + 3900.0 * smoothstep(at, at + 0.28, t) * (1.0 - smoothstep(at + 0.30, at + 1.0, t))


func _idle(rpm: float, throttle: float) -> void:
	var s := VehicleState.new()
	s.engine_rpm = rpm
	car.apply_state(s)
	car.set_pedals(1.0, 0.0, throttle, 0.0)
	car.move_driver(s, get_process_delta_time())
	if _sound != null:
		_sound.SetVolumes(float(Game.settings.get_value("sound", "engine")), 1.0, 0.0)
		_sound.Say(rpm, throttle, 0.0, true, 0)


## The last shot: the strip lights come on, and the engine goes quiet under the title.
func _lights_up(_u: float, t: float) -> void:
	var k := smoothstep(0.5, 0.62, t) * 0.35 + smoothstep(0.85, 0.95, t) * 0.25 + smoothstep(1.15, 1.5, t) * 0.4
	_light(lerpf(DARK, 1.0, k))
	_sound.SetVolumes((1.0 - smoothstep(0.2, 1.6, t)) * float(Game.settings.get_value("sound", "engine")), 0.0, 0.0)


func _light(k: float) -> void:
	_dim = k
	for l: Light3D in _lamps:
		l.light_energy = _lamps[l] * k
	_room_env.ambient_light_energy = 0.42 * maxf(k, 0.12)
	(_workshop._mats["tube"] as StandardMaterial3D).emission_energy_multiplier = 3.2 * k
	(_workshop._mats["tube"] as StandardMaterial3D).albedo_color = Color(1.0, 0.985, 0.95) * maxf(k, 0.12)
	(_workshop._mats["sky"] as StandardMaterial3D).emission_energy_multiplier = 1.25 * maxf(k, 0.05)
	(_workshop._mats["sky"] as StandardMaterial3D).albedo_color = Color(0.70, 0.83, 0.97) * maxf(k, 0.08)
	for p: ReflectionProbe in _workshop.find_children("*", "ReflectionProbe", true, false):
		p.intensity = maxf(k, 0.08)


## Finished or skipped: everything as the menu expects it, and the road's memory given back.
func _over(_skipped: bool, after: Callable) -> void:
	_to_room(1.0)
	_lights.queue_free()
	_driver(false)
	car.set_lamps(false)
	car.set_brake(0.0)
	car.stand()
	(menu.get_node("Camera") as Camera3D).make_current()
	menu.set_process(true)
	after.call()
	queue_free()
