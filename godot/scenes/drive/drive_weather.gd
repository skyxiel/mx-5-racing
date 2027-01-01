class_name DriveWeather
extends Node
## Weather in the drive scene: hands it to the physics, and shows the sky, the wet road and the rain. An approximation:
## one wetness for the whole map and one for the racing line of a circuit. Circuits have puddles in heavy rain (ADR-070).
## The two changing weathers (ADR-065) move the same numbers while driving; DayCycle then paints the sky.

const RAIN_SHADER := preload("res://godot/assets/track/rain.gdshader")
const STREAKS := 5000

var drive: DriveScene
var id := "dry"
var rain := 0.0                      ## now, 0 none .. 1 heavy
var wetness := 0.0
var start_wet := 0.0                 ## wetness when the drive begins
var line_wet := 0.0                  ## the racing line, which dries first
var changes := false
var heat: TrackHeatScript = null      ## warmth of the road (ADR-190); null without a time of day, and in the self-test
var _rain: MultiMeshInstance3D
var _sky: RefCounted
var _due := 0.0
var _clear := {}
var _told := ""
var _panel: WeatherPanel
var _advice := ""                     ## title of the tyres worth a stop now
var _asked := 0.0

const SkyScript := preload("res://godot/scripts/WeatherSky.cs")
const TrackHeatScript := preload("res://godot/scripts/TrackHeat.cs")
const STEP := 0.25
const ASK_S := 4.0                   ## [s] between two looks at whether a tyre stop pays
const FORECAST_S := 240.0            ## [s] a change is announced this long before
## What the sky, haze and light turn towards: light cloud, and rain.
const LOOKS := {
	"damp": {"top": Color(0.36, 0.49, 0.66), "horizon": Color(0.72, 0.78, 0.83), "cloud_lit": Color(0.88, 0.90, 0.93), "cloud_shade": Color(0.60, 0.65, 0.72), "cover": 0.36,
		"ambient": Color(0.74, 0.79, 0.84), "ambient_e": 0.85, "fog": Color(0.70, 0.76, 0.82), "fog_density": 0.0007, "saturation": 0.98, "sun_e": 0.75, "sun": Color(1.0, 0.97, 0.92)},
	"rain": {"top": Color(0.36, 0.41, 0.47), "horizon": Color(0.60, 0.64, 0.68), "cloud_lit": Color(0.62, 0.65, 0.69), "cloud_shade": Color(0.42, 0.45, 0.50), "cover": 0.22,
		"ambient": Color(0.74, 0.79, 0.84), "ambient_e": 0.85, "fog": Color(0.58, 0.62, 0.66), "fog_density": 0.0022, "saturation": 0.86, "sun_e": 0.28, "sun": Color(0.86, 0.91, 1.0)},
}


func _init(scene: DriveScene, weather: String) -> void:
	drive = scene
	id = weather
	var w := Conditions.row(id)
	rain = w.rain
	wetness = w.wetness
	line_wet = w.wetness
	changes = bool(w.get("changes", false))
	if changes:
		_sky = SkyScript.new()
		var rng := randi() % 100000
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--weather-seed="):
				rng = int(a.trim_prefix("--weather-seed="))
		_sky.Begin(rng, id == "drying" or (id == "surprise" and rng % 2 == 1))
		rain = _sky.Rain
		wetness = _sky.Wetness
		line_wet = wetness
	start_wet = wetness


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set(&"wetness", 0.0)
	RenderingServer.global_shader_parameter_set(&"line_wetness", 0.0)


## Before the ground is loaded.
func to_sim() -> void:
	var w := Conditions.row(id)
	drive.sim.SetWeather(start_wet, w.air_c, String(Game.settings.get_value("conditions", "tyre_temp")))
	if drive.day != null:
		heat = TrackHeatScript.new()
		settle_heat()
		drive.sim.SetHeat(heat)


## The road as the sun and this weather have left it by now.
func settle_heat() -> void:
	if heat != null:
		heat.Settle(drive.day.hour, Conditions.air_c(id), _cloud(), wetness, rain)


func _cloud() -> float:
	return _sky.Cloud if _sky != null else float(Conditions.CLOUD.get(id, 0.2))


func _warm_road(dt: float) -> void:
	if heat == null:
		return
	var clock: bool = drive.day.passing > 0.0
	heat.Step(dt * drive.day.passing * 3600.0 if clock else dt, drive.day.hour, clock, _cloud(), line_wet, rain)


## Trees, houses and tunnels keep the sun off the road. Once the map stands.
func find_shade() -> void:
	if heat == null:
		return
	var t0 := Time.get_ticks_msec()
	var sc := drive.get_node_or_null("Scenery") as ValeScenery
	if sc != null:
		heat.AddTrees(sc.crowns)
	if drive.vale != null:
		heat.AddWalls(drive.vale.Obstacles, drive.sim)
	elif drive.get_node_or_null("Terrain") != null and drive._circuit.has("scene"):
		var scene: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DataPath.at(drive._circuit.scene)))
		heat.AddBuildings(scene.get("buildings", []), drive.get_node("Terrain"))
	for s: Dictionary in drive.track.meta.get("sections", []):
		if s.kind in ["tunnel", "gallery"]:
			for i in range(int(s.from_i), int(s.to_i), 4):
				var k := mini(i + 4, int(s.to_i))
				var up := Vector3.UP * 5.0
				heat.AddRoof(_edge(i, 1.0) + up, _edge(k, 1.0) + up, _edge(k, -1.0) + up, _edge(i, -1.0) + up)
	print("SHADE %d trees, buildings and roofs, %d ms" % [heat.ShadeCount, Time.get_ticks_msec() - t0])


func _edge(i: int, side: float) -> Vector3:
	var n := drive.track.size()
	var j := posmod(i, n)
	return drive.track.at(j, side * ((drive.track.half_width_left[j] if side > 0.0 else drive.track.half_width_right[j]) + 1.0))


func show_it(we: WorldEnvironment, sun: DirectionalLight3D) -> void:
	var w := Conditions.row(id)
	if drive._circuit.has("sketch") and has_puddles(id):
		puddles_to(drive.sim, id, drive._circuit.csv)
		var csv: String = drive._circuit.csv
		drive.track_builder.show_puddles(RaceSession.RaceGridScript.PuddleRows(csv), RaceSession.RaceGridScript.LengthOf(csv))
	RenderingServer.global_shader_parameter_set(&"wetness", start_wet)
	if id == "dry":
		return
	if changes:
		_make_rain()
		return            # DayCycle holds the sky; start_changes() takes over once it is set up
	var env := we.environment.duplicate() as Environment
	env.sky = env.sky.duplicate()
	var sky := env.sky.sky_material.duplicate() as ShaderMaterial
	env.sky.sky_material = sky
	var l: Dictionary = LOOKS.rain if id == "rain" else LOOKS.damp
	for k: String in ["top", "horizon", "cloud_lit", "cloud_shade", "cover"]:
		sky.set_shader_parameter(k, l[k])
	env.ambient_light_color = l.ambient
	env.ambient_light_energy = l.ambient_e
	env.fog_light_color = l.fog
	env.fog_density = l.fog_density
	env.adjustment_saturation = l.saturation
	we.environment = env
	sun.light_energy = l.sun_e
	sun.light_color = l.sun
	sun.shadow_blur = 2.5
	for m: MeshInstance3D in drive.track_builder.find_children("*", "MeshInstance3D", true, false):   # the two small tracks
		var mat := m.material_override as StandardMaterial3D
		if mat != null and mat.vertex_color_use_as_albedo:
			mat.albedo_color = Color.WHITE.darkened(0.45 * w.wetness)
			mat.roughness = lerpf(mat.roughness, 0.25, w.wetness)
	if rain > 0.0:
		_make_rain()


## Can the road get wet enough for standing water?
static func has_puddles(weather: String) -> bool:
	var w := Conditions.row(weather)
	return float(w.wetness) > 0.55 or bool(w.get("changes", false))


## Any car that drives on this circuit in this weather: the player's, a rival's, the computer's lap.
static func puddles_to(sim: Node, weather: String, csv: String) -> void:
	if has_puddles(weather):
		sim.SetPuddles(csv)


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


## Changing weather, after DayCycle.start: remembers the clear sky it works from.
func start_changes() -> void:
	if not changes:
		return
	_clear = drive.day.looks()
	if drive._circuit.has("sketch"):
		drive.sim.SetDryLine(drive._circuit.csv)
		drive.track_builder.show_line(preload("res://godot/scripts/race/RaceGrid.cs").LineOffsets(drive._circuit.csv))
	if drive.race != null and drive._circuit.has("sketch"):
		_sky.PlanFor(drive.race.grid.ExpectedS)       # the change falls inside the race, however short or long
	_panel = WeatherPanel.new()
	drive.hud.add_weather(_panel)
	restart()


## A fresh start of the drive: the same weather from its beginning, so runs can be compared.
func restart() -> void:
	if _sky != null:
		_sky.Restart()
		for a in OS.get_cmdline_user_args():     # dev: `--weather=showers --weather-seed=1 --weather-skip=300`
			if a.begins_with("--weather-skip="):
				for k in int(a.trim_prefix("--weather-skip=")) * 4:
					_sky.Step(0.25)
		_told = "rain" if _sky.Showering else ""
		_advice = ""
		_asked = 0.0
		apply()
	settle_heat()


## Every physics tick.
func step(delta: float) -> void:
	if _sky != null:
		_sky.Step(delta)
	_due += delta
	if _due < STEP:
		return
	_due = 0.0
	_warm_road(STEP)
	if _sky == null:
		return
	apply()
	var now := "rain" if _sky.Rain > 0.1 else ("cloud" if _sky.Cloud > 0.45 and not _sky.Showering and _sky.LeftS < 60.0 else "")
	if now != _told:
		var words := {"rain": "It starts to rain", "cloud": "Rain is coming", "": "The rain has stopped"}
		if not (now == "" and _told == "cloud"):
			drive.hud.show_message(words[now], 3.0)
		_told = now
	_asked += STEP
	if _asked >= ASK_S:
		_asked = 0.0
		_ask_tyres()


## In a race: would a stop for other tyres pay now? The same sum the computer drivers do before the pit entry.
func _ask_tyres() -> void:
	if drive.race == null or drive.pit.lane == null or drive.pit.in_lane or not drive.race.grid.Racing or drive.race.auto:
		_advice = ""
		return
	var want: String = drive.race.grid.PlayerShouldFit()
	var title := ""
	for s: Dictionary in drive.race.sets:
		if String(s.id) == want:
			title = String(s.title)
	if title != "" and title != _advice:
		drive.hud.show_message("%s would be faster now, even with the stop" % title, 4.0, 32)
	_advice = title


## What the road is like, for the driver: [word, wetness of the racing line in percent].
static func road_word(wet: float) -> String:
	return "Dry road" if wet < 0.05 else ("Damp road" if wet < 0.35 else ("Wet road" if wet < 0.75 else "Very wet road"))


## The next change in words. Surprise weather has no forecast, only the clouds.
func forecast() -> String:
	var left: float = _sky.LeftS
	if id == "surprise":
		return "Raining" if _sky.Showering else ("Clouds are building" if _sky.Cloud > 0.45 and left < 60.0 else "No forecast")
	var what := "Rain stops" if _sky.Showering else "Rain"
	if left > FORECAST_S:
		return "Rain for now" if _sky.Showering else "No rain in sight"
	return what + " very soon" if left < 30.0 else "%s in about %d min" % [what, maxi(roundi(left / 60.0), 1)]


## Hands the present weather to the cars, the road, the sky, the rain and the sound.
func apply() -> void:
	rain = _sky.Rain
	wetness = _sky.Wetness
	line_wet = _sky.LineWetness if drive._circuit.has("sketch") else wetness
	drive.sim.SetWetness(wetness, line_wet)
	if drive.race != null:
		drive.race.set_wetness(wetness, line_wet)
	RenderingServer.global_shader_parameter_set(&"wetness", wetness)
	RenderingServer.global_shader_parameter_set(&"line_wetness", line_wet)
	if drive.effects != null:
		drive.effects.Wet = wetness
	if drive.sound != null:
		drive.sound.Rain = rain
		drive.sound.Wet = wetness
	if _panel != null:
		_panel.show_weather(rain, _sky.Cloud, line_wet, forecast(), "Pit for %s" % _advice.to_lower() if _advice != "" else "")
	if _rain != null:
		_rain.multimesh.visible_instance_count = roundi(STREAKS * rain)
		_rain.visible = rain > 0.02
	if not _clear.is_empty():
		drive.day.set_looks(looks_at(_clear, _sky.Cloud), 0.8 * _sky.Cloud)


## Clear sky at 0, light cloud at 0.5, rain cloud at 1.
static func looks_at(clear: Dictionary, cloud: float) -> Dictionary:
	var out := {}
	for k: String in clear:
		out[k] = lerp(clear[k], LOOKS.damp[k], cloud * 2.0) if cloud < 0.5 else lerp(LOOKS.damp[k], LOOKS.rain[k], cloud * 2.0 - 1.0)
	return out
