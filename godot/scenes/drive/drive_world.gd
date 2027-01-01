class_name DriveWorld
extends Node
## Builds what the drive scene drives on: the map (Vale world or a circuit and its terrain),
## the sim adapter and the Vale trees and hedges.

var drive: DriveScene


func _init(scene: DriveScene) -> void:
	drive = scene


## Road mesh / world and terrain, in steps so the loading screen moves. False: it failed (already reported).
func build_map() -> bool:
	if drive._circuit.has("world"):
		drive.vale = drive.ValeWorldScript.new()
		drive.vale.name = "ValeWorld"
		drive.add_child(drive.vale)
		if not drive.vale.BuildBegin(drive._circuit.world):
			push_error("Vale world failed to build: %s" % drive.vale.LoadError)
			return false
		var n: int = drive.vale.BuildStepCount
		for k in n:
			drive._progress(0.05 + 0.6 * k / n, "Building: " + String(drive.vale.NextStepName))
			await get_tree().process_frame
			drive.vale.BuildStep()
		if drive.vale.LoadError != "":
			push_error("Vale world failed to build: %s" % drive.vale.LoadError)
			return false
		(drive.get_node("Ground") as Node3D).visible = false
		drive._attribution = drive.vale.Attribution
		drive.vale.GarageEntered.connect(drive.garage._on_garage_entered)
		drive.vale.GarageExited.connect(drive.garage._on_garage_exited)
		drive.vale.TimeTrialStartEntered.connect(drive.laps._on_time_trial_start)
		drive.roads = ValeRoads.load_world(drive.vale.WorldData())
	else:
		drive.track_builder.racing = drive._circuit.has("sketch")
		drive.track_builder.stage = drive._circuit.has("stage")
		drive.track_builder.build(drive.track)
	drive.pad.visible = drive._circuit.pad
	if drive._circuit.terrain != "":
		drive._progress(0.3, "Terrain")
		await get_tree().process_frame
		var tb: Node3D = drive.TerrainBuilderScript.new()
		tb.name = "Terrain"
		tb.Shadows = not drive._circuit.has("stage")
		drive.add_child(tb)
		if tb.Build(drive._circuit.terrain):
			(drive.get_node("Ground") as Node3D).visible = false
			drive._attribution = tb.Attribution
		else:
			push_error("Terrain failed to load: %s" % tb.LoadError)
		if drive._circuit.has("sketch") or drive._circuit.has("stage"):
			await _dress_circuit(tb)
	return true


## A British circuit or stage: buildings, stands, barriers and what stands beside them, trees and hedges.
func _dress_circuit(ground: Node3D) -> void:
	drive.dressing_obstacles = drive.ObstacleFieldScript.new()
	var scene: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DataPath.at(drive._circuit.scene)))
	drive._progress(0.4, "Buildings")
	await get_tree().process_frame
	var city := String(drive.track.meta.get("city", ""))       # a street circuit has its own buildings, walls and trees
	drive.circuit_buildings = drive.CityBuildingsScript.new() if city != "" else drive.CircuitBuildingsScript.new()
	drive.circuit_buildings.name = "Buildings"
	drive.add_child(drive.circuit_buildings)
	drive.circuit_buildings.Build(scene, ground, drive.dressing_obstacles)
	drive._progress(0.55, "Barriers and boards")
	await get_tree().process_frame
	var stage: bool = drive._circuit.has("stage")
	var docks := scene.has("containers")
	var dressing: CircuitDressing = CityDressing.new() if city != "" else TougeDressing.new() if stage and drive.track.meta.has("touge") else StageDressing.new() if stage else DockDressing.new() if docks else OffroadDressing.new() if drive.track.meta.has("offroad") else CircuitDressing.new()
	drive.dressing = dressing
	dressing.name = "Dressing"
	drive.add_child(dressing)
	dressing.build(drive.track, drive.dressing_obstacles, ground, drive.circuit_buildings, scene)
	if drive.track.meta.has("finishing_straight"):
		var extra := BrooklandsWorks.new()
		drive.add_child(extra)
		extra.build(drive.track, ground)
	if not docks and not drive._selftest and bool(Game.settings.get_value("graphics", "scenery")):
		drive._progress(0.65, "Trees and hedges")
		await get_tree().process_frame
		var sc: CircuitScenery = CityScenery.new() if city != "" else StageScenery.new() if stage else CircuitScenery.new()
		sc.name = "Scenery"
		drive.add_child(sc)
		sc.foliage = String(Game.settings.get_value("graphics", "foliage"))
		if city != "":
			(sc as CityScenery).build_city(ground, scene, city)
		elif stage:
			(sc as StageScenery).build_stage(drive.track, ground, scene)
		else:
			sc.build_circuit(ground, scene, drive.dressing_obstacles)


## The C# sim for this map; falls back to the stand-in if it cannot load.
func add_sim() -> void:
	drive.sim = drive.SimAdapter.new()
	drive.sim.name = "SimVehicleAdapter"
	drive.add_child(drive.sim)
	if not drive.sim.Setup():
		push_error("Sim failed to load (%s); falling back to the stand-in." % drive.sim.LoadError)
		drive.sim.queue_free()
		drive.sim = null
		drive.use_sim_physics = false
		return
	if drive.pad.visible:
		drive.sim.PadArea = drive.pad.area()
	if drive.weather != null:
		drive.weather.to_sim()
	if drive.vale != null and not drive.sim.UseHeightfield(drive.vale.GroundJson):
		push_error("Sim drive surface failed to load (%s)" % drive.sim.LoadError)
	elif drive.vale == null and not drive.sim.UseRoad(drive._circuit.csv):
		push_error("Sim road failed to load (%s)" % drive.sim.LoadError)
	elif Engine.physics_ticks_per_second != drive.sim.TickRateHz:
		push_error("Godot physics rate %d Hz != sim tick %d Hz (project.godot physics_ticks_per_second)" % [
			Engine.physics_ticks_per_second, drive.sim.TickRateHz])


func add_scenery() -> void:
	if drive.vale != null and not drive._selftest and bool(Game.settings.get_value("graphics", "scenery")):
		drive._progress(0.8, "Trees and hedges")
		await get_tree().process_frame
		var sc := ValeScenery.new()
		sc.name = "Scenery"
		drive.add_child(sc)
		sc.foliage = String(Game.settings.get_value("graphics", "foliage"))
		sc.build(drive.roads, drive.sim, drive.vale.WorldData(), drive.vale.Obstacles, drive.vale)


## Trackside camera mounts every ~70 m, 14 m outside the right-hand edge.
func replay_mounts() -> PackedVector3Array:
	var track := drive.track
	var out := PackedVector3Array()
	var step := maxi(1, int(70.0 / (track.length / track.size())))
	for i in range(0, track.size(), step):
		var side := 1.0 if not track.bowl.is_empty() and track.bowl[i] < 0.0 else -1.0      # from inside a banking, not from behind it
		var p := track.at(i, side * (track.half_width_right[i] + (1.4 if track.meta.has("city") else 5.3 if drive.dressing is DockDressing else 14.0 if track.closed else 7.0))) + Vector3.UP * 3.0
		var ground := drive.get_node_or_null("Terrain")
		if not track.closed and ground != null:       # beside a stage the hill can be higher than the road
			p.y = maxf(p.y, float(ground.FieldHeightAt(p)) + 2.5)
		out.append(p)
	return out
