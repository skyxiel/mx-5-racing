class_name DriftSession
extends Node3D
## Drift mode (ADR-064): a run against the clock for points, on Vale's round pad, the night docks (ADR-110) or a British circuit. The clock starts with
## the first drift. Scoring is sim/Drift/DriftScore through DriftJudge.

const JudgeScript := preload("res://godot/scripts/drift/DriftJudge.cs")
const PAD_S := 90.0
const CIRCUIT_S := 150.0
const ROAD_S := 300.0                 ## on a road from A to B, where the run also ends at the finish
const RING := 16.0                    ## [m] radius of the cones in the middle of the pad
const CLOSE := 9.0                    ## [m] outside them still "on the line"
const CLOSE_WORTH := 1.5

var drive: DriveScene
var judge: RefCounted = JudgeScript.new()
var left := PAD_S
var started := false
var over := false
var rank := 0
var scores_path := DriftScores.PATH
var _panel: DriftPanel
var _centre := Vector3.INF             ## of the pad
var clips: Array[Vector3] = []         ## clipping points of a drift circuit, 2 m inside the edge of the road
var _limit := PAD_S
var _close := false


func _init(scene: DriveScene) -> void:
	drive = scene
	name = "DriftSession"


func _ready() -> void:
	_panel = DriftPanel.new()
	drive.hud.add_top_widget(_panel)
	if drive.vale != null:
		var pad: Dictionary = drive.vale.WorldData().pad
		_centre = Vector3(-float(pad.centre_xy[1]), 0.0, -float(pad.centre_xy[0]))
		_cones()
	else:
		_limit = CIRCUIT_S if drive.track.closed else ROAD_S
		for c: Dictionary in drive.track.meta.get("clips", []):
			var i := drive._index_at_s(float(c.s_m))
			clips.append(drive.track.at(i, drive.track.half_width_left[i] - 2.0 if c.side == "left" else 2.0 - drive.track.half_width_right[i]))


## A ring of cones to slide round, in the middle of the pad. They fall over for nobody: no contact.
func _cones() -> void:
	var y: float = drive.sim.FieldHeightAt(_centre)
	var at := []
	for k in 12:
		var a := TAU * k / 12.0
		at.append([Transform3D(Basis.IDENTITY, Vector3(_centre.x + RING * cos(a), y, _centre.z + RING * sin(a))), Color.WHITE])
	TrackMesh.scatter(self, PitDressing.cone_mesh(), at, 260.0)


## To the start of a run.
func start() -> void:
	if _centre != Vector3.INF:
		drive.spawner._place_yaw(_centre + Vector3(38.0, 0.0, 30.0), 0.0)
	else:
		var before := float(drive._circuit.grid_before)
		var i := drive._index_at_s(drive.track.length - before if drive.track.closed else -before)
		drive.spawner._place(drive.track.points[i], drive.track.tangents[i])
	judge.Restart(drive.sim)
	left = _limit
	started = false
	over = false
	drive.hud.show_message("The clock starts with your first drift", 4.0)


func step(dt: float) -> void:
	if over:
		return
	var p := drive.current.position
	_close = false
	if _centre != Vector3.INF:
		var r := Vector2(p.x - _centre.x, p.z - _centre.z).length()
		_close = r > RING and r < RING + CLOSE
	for c in clips:
		_close = _close or Vector2(p.x - c.x, p.z - c.z).length_squared() < CLOSE * CLOSE
	match String(judge.Step(drive.sim, CLOSE_WORTH if _close else 1.0, dt)):
		"lost":
			drive.hud.show_message("Lost it", 1.2)
		"banked":
			drive.hud.show_message("Banked", 0.8)
	started = started or judge.Drifting
	if not drive.track.closed and drive.vale == null and drive.timer.s >= drive.track.finish_s:
		_end()
		return
	if started:
		left -= dt
		if left <= 0.0 and (not judge.Drifting or left < -10.0):     # a drift going on may be finished
			_end()


func _end() -> void:
	over = true
	judge.Finish()
	var weather := drive.weather.id if drive.weather != null else "dry"
	var points := roundi(judge.Banked)
	if points > 0:
		rank = DriftScores.add(DriftScores.key(place_id(), weather, Game.car_key_of(Game.garage_selection)), {"points": points, "best_drift": roundi(judge.BestDrift),
			"angle_deg": roundi(judge.BestAngleDeg), "longest_s": snappedf(judge.LongestS, 0.1), "spins": judge.Spins, "setup": Game.setup_name(),
			"date": Time.get_datetime_string_from_system()}, scores_path)
	drive.hud.show_lap_panel([["%d points" % points, 34, Ui.BEST if rank == 1 else Ui.TEXT],
		["New best" if rank == 1 else ("%s best run here in this kind of car" % RaceResults.ordinal(rank) if rank > 0 else "Not among your ten best"), 18, Ui.DIM],
		["Best drift %d   widest %d°   longest %.1f s   spins %d" % [roundi(judge.BestDrift), roundi(judge.BestAngleDeg), judge.LongestS, judge.Spins], 17, Ui.DIM],
		["Press %s to go again" % PadDevice.prompt(&"restart_lap"), 15, Ui.DIM]], 20.0)


func place_id() -> String:
	return "vale_pad" if drive.vale != null else drive.circuit


func draw() -> void:
	_panel.show_score(judge.Banked, judge.Pending, judge.Times, judge.AngleDeg, maxf(left, 0.0), _close and judge.Drifting)
