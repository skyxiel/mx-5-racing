class_name ComputerLap
extends Node
## The fastest lap the computer finds in the player's own car (ADR-069): worked out beside the game, then a ghost, a target
## time and a line on the road (green = throttle, amber = neither, red = brake). British circuits, steady weather.

const FinderScript := preload("res://godot/scripts/race/LapFinder.cs")
const PATH := "user://computer_laps.json"
const KEEP := 60

var drive: DriveScene
var lap: Dictionary = {}              ## as LapSession._ref, with path and pedals; empty = none yet
var shown := false                    ## it is the ghost and the time to beat now
var path := PATH
var quiet := false                    ## the search is for an event's times to beat: nothing is shown
var run: Array = []                   ## [start, length, metres before the line]: a sprint from rest in place of a lap
var _finder: RefCounted
var _sim: Node
var _line: MeshInstance3D
var _for := ""                        ## the key being worked on


func _init(scene: DriveScene) -> void:
	drive = scene
	name = "ComputerLap"


func possible() -> bool:
	return drive.tt != null and (drive.tt.always or not run.is_empty()) and drive.race == null and drive.sim != null and (drive.weather == null or not drive.weather.changes)


func busy() -> bool:
	return _finder != null


## The physics version is part of it. The last figure goes up when the driving itself changes, so old laps are worked out again (2: puddles).
func key() -> String:
	return "%s|%s|%s|2.%d" % [drive.tt.course_id, drive.tt.setup_id, FileAccess.get_file_as_string(DataPath.at("res://VERSION")).strip_edges(), TimeTrial.physics_version()]


## What the pause menu offers now.
func button_text() -> String:
	if busy():
		return "Computer's lap: practising, %d of %d" % [_finder.LapsDone, _finder.LapsAll]
	return "Race my own best lap again" if shown else "Race the computer's lap in this car"


func press() -> void:
	if busy():
		return
	if shown:
		hide_it()
		return
	if lap.is_empty():
		lap = SaveStore.read(path).get("laps", {}).get(key(), {})
	if lap.is_empty():
		_search()
	else:
		show_it()


## It is the lap picked to race against: shown if it is not yet.
func want() -> void:
	if possible() and not shown and not busy():
		press()


## The lap for an event's times to beat, from the file or searched for beside the game. Changing weather: for the road as it is at the start.
func find_quietly() -> void:
	if drive.tt == null or drive.sim == null or busy():
		return
	if lap.is_empty():
		lap = SaveStore.read(path).get("laps", {}).get(key(), {})
	if lap.is_empty():
		quiet = true
		_search()


func _search() -> void:
	_sim = drive.SimAdapter.new()
	_sim.Substeps = RaceSession.RaceGridScript.RivalSteps()
	add_child(_sim)
	var ok: bool = _sim.Setup()
	if ok and drive.weather != null:
		var w := Conditions.row(drive.weather.id)
		_sim.SetWeather(drive.weather.start_wet, w.air_c, "off")
		DriveWeather.puddles_to(_sim, drive.weather.id, drive._circuit.csv)
	ok = ok and _sim.UseRoad(drive._circuit.csv)
	if ok and Game.garage_ok:
		ok = Game.garage.ApplyTo(_sim, Game.garage_selection) == ""
		var parts: Dictionary = Game.car_look().get("parts", {})
		_sim.SetTyres(String(parts.get("tyre", "")), String(parts.get("tyre_rear", "")))
	if not ok:
		_drop()
		quiet = false
		Game.toast("The computer cannot drive this car here", 4.0, Ui.BAD)
		return
	_for = key()
	_finder = FinderScript.new()
	if run.is_empty():
		_finder.Begin(_sim, drive._circuit.csv)
	else:
		_finder.BeginRun(_sim, drive._circuit.csv, run[0], run[1], run[2])
	if not quiet:
		drive.hud.show_message("The computer is practising in your car", 3.0)


func _process(_delta: float) -> void:
	if _finder != null and _finder.Ready:
		finish()


## The search has ended: keep the lap and show it.
func finish() -> void:
	var found: Dictionary = _finder.Result()
	if _finder.Error != "":
		push_error("Computer's lap: " + _finder.Error)
	_drop()
	var hidden := quiet
	quiet = false
	if found.is_empty():
		if hidden:
			return
		Game.toast("The computer found no clean lap in this car", 4.0, Ui.BAD)
		return
	lap = found
	lap["selection"] = Game.garage_selection.duplicate(true)
	lap["physics"] = TimeTrial.physics_version()
	var d := SaveStore.read(path)
	var laps: Dictionary = d.get("laps", {})
	laps[_for] = lap
	while laps.size() > KEEP:
		laps.erase(laps.keys()[0])
	d["laps"] = laps
	SaveStore.write(path, d, "")
	if not hidden:
		show_it()


func show_it() -> void:
	shown = true
	drive.laps.new_ghost()
	_draw_line()
	drive.hud.show_message("The computer's lap: %s" % Hud.format_time(float(lap.lap_time)), 4.0)


func hide_it() -> void:
	shown = false
	drive.laps.new_ghost()
	if _line != null:
		_line.queue_free()
		_line = null


## Another car or setup: its lap is another one.
func car_changed() -> void:
	if _for == key() or (not busy() and lap.is_empty()):
		return
	if busy():
		_drop()
	lap = {}
	if shown:
		hide_it()


func settings_changed() -> void:
	if _line != null:
		_line.visible = bool(Game.settings.get_value("gameplay", "brake_line"))


func _drop() -> void:
	if _finder != null:
		_finder.Stop()
		_finder = null
	if _sim != null:
		_sim.queue_free()
		_sim = null


func _exit_tree() -> void:
	if _finder != null:
		_finder.Stop()
		_finder = null


static func colour(pedal: float) -> Color:
	return Color(0.85, 0.13, 0.10) if pedal < -0.05 else (Color(0.16, 0.62, 0.25) if pedal > 0.35 else Color(0.90, 0.62, 0.10))


## A dashed strip along the lap.
func _draw_line() -> void:
	if _line != null:
		_line.queue_free()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var p: Array = lap.path
	for i in p.size() - 1:
		if i % 3 == 2:
			continue
		var a := Vector3(p[i][0], p[i][1], p[i][2])
		var b := Vector3(p[i + 1][0], p[i + 1][1], p[i + 1][2])
		var side := (b - a).cross(Vector3.UP).normalized() * 0.13
		var up := Vector3.UP * 0.045
		st.set_color(colour(float(lap.pedals[i])))
		st.set_normal(Vector3.UP)
		for v: Vector3 in [a - side, a + side, b + side, a - side, b + side, b - side]:
			st.add_vertex(v + up)
	_line = MeshInstance3D.new()
	_line.name = "BrakeLine"
	_line.mesh = st.commit()
	_line.material_override = TrackBuilder._road_material()
	(_line.material_override as ShaderMaterial).set_shader_parameter("depth_pull", 0.002)
	_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	drive.add_child(_line)
	settings_changed()
