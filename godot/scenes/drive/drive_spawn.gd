class_name DriveSpawn
extends Node
## Putting the car somewhere: start, reset to the road, restart, test pad, teleports.

var drive: DriveScene


func _init(scene: DriveScene) -> void:
	drive = scene


func reset_to_grid() -> void:
	if drive.rally != null:
		drive.rally.start()
		return
	if drive.race != null:
		drive.race.start()
		return
	if drive.event != null:
		drive.event.start()
		return
	if drive.drift != null:
		drive.drift.start()
		return
	if drive.vale != null:
		_spawn_vale("carpark")
		return
	var i := drive._index_at_s(drive.track.length - float(drive._circuit.grid_before))
	_place(drive.track.points[i], drive.track.tangents[i])


## Puts the car back on the nearest road point, facing along the road (Vale: the direction
## closest to the car's heading, one-way roads their own way; circuits: the race direction).
func reset_to_road() -> void:
	if drive.rally != null and drive.rally.recover():
		drive.pit.placed(false)
		return
	if drive.event != null and drive.event.recover():
		drive.pit.placed(false)
		return
	var fwd := -Basis(drive.current.orientation).z
	if drive.roads != null:
		var r := drive.roads.nearest(drive.current.position, fwd, drive.sim)
		if not r.is_empty():
			_place(r.pos, r.forward, false)
			return
	var i := drive.track.nearest_index(drive.current.position)
	_place(drive.track.points[i], drive.track.tangents[i], false)


## Restart: time trial -> the start box (re-arms); free drive -> the start (Vale car park / circuit grid).
func restart_lap() -> void:
	if drive.coach.practising >= 0:
		drive.coach.practise(drive.coach.practising)
	elif drive.race != null:
		Game.restart_session()
	elif drive.vale != null and drive._mode == "time_trial":
		_spawn_vale("tt")
		drive.hud.show_message("Restart: drive through the start box", 2.5)
	else:
		reset_to_grid()


func reset_to_pad() -> void:
	_place(drive.pad.spawn_position, Vector3.FORWARD)


## Into the player's pit box, the middle one.
func to_pit_box() -> void:
	var at := drive.pit.lane.box_at(drive.pit.lane.boxes.size() / 2)
	_place(at[0], at[1])


func _place(at: Vector3, forward: Vector3, whole := true) -> void:
	_place_yaw(at, atan2(-forward.x, -forward.z), whole)


## Vale spawn points: "carpark" (central car park, the start of a free drive), "garage" (apron), "tt" (time-trial start box), "bowl" (lane 3), "pad" (round pad).
func _spawn_vale(where: String) -> void:
	var sp: Array = drive.vale.SpawnTimeTrial() if where == "tt" else (drive.vale.SpawnBowl() if where == "bowl" else (drive.vale.SpawnCarPark() if where == "carpark" else drive.vale.SpawnGarage()))
	if where == "pad":
		var pd: Dictionary = drive.vale.WorldData().get("pad", {})
		var c: Array = pd.get("centre_xy", [0, 0])
		sp = [Vector3(-float(c[1]), 0.0, -float(c[0])), 0.0]
	_place_yaw(sp[0], sp[1])


## whole: a fresh start, with the tank filled as at the start.
func _place_yaw(at: Vector3, yaw: float, whole := true) -> void:
	if drive.tt != null:
		drive.tt.on_reset()
	if drive.rally != null:
		drive.rally.cancel()
	if drive.event != null:
		drive.event.moved()
	drive.laps._rec_on = false
	_move(at, yaw)
	drive.timer.reset(drive.current.position)
	if drive.race != null and drive.race.grid.Racing:
		drive.race.grid.PlayerMoved()
	drive.pit.placed(whole)
	if whole and drive.weather != null:
		drive.weather.restart()
	drive.timer.write_into(drive.current)


## Puts the car down without touching the timing.
func _move(at: Vector3, yaw: float) -> void:
	drive.on_foot.placed()
	drive.coach.moved()
	if drive.effects != null:
		drive.effects.Clear()
	if drive.use_sim_physics:
		drive.sim.ResetCar(at, yaw)
		drive.current = VehicleState.new()
		drive.sim.FillState(drive.current)
	else:
		drive.car.reset(at, yaw)
		drive.current = drive.car.get_state()
	drive.previous = drive.current.copy()
	drive.display_state = drive.current
	drive.accumulator = 0.0
	drive._pending_shift = 0


# ------------------------------------------------------------------ teleport --

## Named places for the pause menu: [{id, title}].
func teleport_targets() -> Array:
	var out: Array = []
	if drive.vale != null:
		out.append({"id": "carpark", "title": "Car park (start)"})
		out.append({"id": "garage", "title": "Garage (workshop apron)"})
		out.append({"id": "tt", "title": "Time-trial start box"})
		out.append({"id": "bowl", "title": "Vale Bowl (lane 3)"})
		out.append({"id": "pad", "title": "Round Pad"})
		var routes: Dictionary = drive.vale.WorldData().get("routes", {})
		for rid: String in routes:
			out.append({"id": "route:" + rid, "title": String(routes[rid].get("name", rid))})
	else:
		out.append({"id": "grid", "title": "Start line"})
		if drive.pit.lane != null:
			out.append({"id": "pit", "title": "Pit box"})
		if drive._circuit.pad:
			out.append({"id": "testpad", "title": "Test pad"})
	return out


func teleport(id: String) -> void:
	drive.coach.practising = -1
	if id == "grid":
		reset_to_grid()
	elif id == "pit":
		to_pit_box()
	elif id == "testpad":
		reset_to_pad()
	elif id.begins_with("route:") and drive.roads != null:
		var r: Dictionary = (drive.vale.WorldData().get("routes", {}) as Dictionary).get(id.trim_prefix("route:"), {})
		var first: Array = (r.get("roads", []) as Array)[0] if not (r.get("roads", []) as Array).is_empty() else []
		if not first.is_empty():
			var st := drive.roads.road_start(String(first[0]), String(first[1]))
			if not st.is_empty():
				_place(st.pos, st.forward)
				drive.hud.show_message(String(r.get("name", "")), 2.5)
	elif drive.vale != null:
		_spawn_vale(id)
