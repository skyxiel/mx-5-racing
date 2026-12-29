class_name RallySession
extends Node
## The rally stage in the drive scene (ADR-051): start line, countdown, recovery after getting stuck,
## pace notes and end-of-run details. Timing is StageTimer; times, reference run and ghost are LapSession's.

const COUNTDOWN_S := 5.0
const START_BACK := 2.4        ## [m] car centre behind the line: the nose is just short of it
const NOTE_LEAD_S := 4.0       ## [s] at the current speed a note is shown before its corner
const NOTE_MIN_M := 45.0
const WRONG_WAY_S := 2.0
const RESULTS_S := 3.0         ## [s] from the finish of a season's stage to its results

var drive: DriveScene
var timer: StageTimer
var pace := PaceNote.new()
var notes: Array = []
var _hold := 0.0               ## [s] left of the countdown; the car is held on the brakes
var _shown := -1               ## countdown number on screen
var _note := 0
var _wrong := 0.0
var season: Dictionary = {}    ## the season's stage being driven (RallyRounds.start); {} = a run for its own sake
var result: Dictionary = {}    ## what the season's stage gave, once it is finished
var _wait := 0.0


func _init(scene: DriveScene) -> void:
	drive = scene
	timer = scene.timer
	notes = scene.track.meta.get("notes", [])
	if Game.race_setup.get("rally", false):
		season = Game.race_setup
	name = "RallySession"


func _ready() -> void:
	drive.hud.add_top_widget(pace)
	drive.hud.run_word = "Stage"
	var dressing := RallyDressing.new()
	add_child(dressing)
	dressing.build(drive.track, drive.sim, drive.vale.Obstacles if drive.vale != null else drive.dressing_obstacles, drive.dressing as StageDressing)


## To the start line, then the countdown.
func start() -> void:
	var track := drive.track
	var i := track.nearest_index(track.points[0])
	while i < track.size() - 1 and track.s_values[i + 1] <= -START_BACK:
		i += 1
	var at := track.points[i] + track.tangents[i] * (-START_BACK - track.s_values[i])
	drive.spawner._place(at, track.tangents[i])
	drive.tt.arm()
	_hold = COUNTDOWN_S
	_shown = -1
	_note = 0


## The car was put somewhere else: no run until the next start.
func cancel() -> void:
	_hold = 0.0


func counting() -> bool:
	return _hold > 0.0


## Before each physics step: held on the brakes until GO. Revs and gear stay with the driver.
func hold_car(c: VehicleControls) -> void:
	if counting():
		c.brake = 1.0


func count_down(dt: float) -> void:
	if timer.state == StageTimer.State.FINISHED:
		if drive.tt.armed and not season.is_empty() and timer.last_lap_valid:
			score()
		drive.tt.armed = false   # the run is saved; what comes after it is not timed
	if _wait > 0.0:
		_wait -= dt
		if _wait <= 0.0:
			Game.open_rally_results(result)
	if not counting():
		return
	_hold -= dt
	var n := ceili(_hold)
	if _hold <= 0.0:
		_hold = 0.0
		timer.go()
		drive.hud.show_message("GO", 1.2, 110)
		if drive.sound != null:
			drive.sound.Beep(1320.0, 0.6)
	elif n != _shown:
		_shown = n
		drive.hud.show_message(str(n) if n <= 3 else "Wait for GO", 1.5, 110 if n <= 3 else Hud.MESSAGE_SIZE)
		if n <= 3 and drive.sound != null:
			drive.sound.Beep(660.0, 0.18)


## The stage counts for the season, once; its results come up a moment later.
func score() -> void:
	var got := RallyRounds.add_stage(season.series, int(season.round), int(season.stage), timer.last_lap_time, drive.weather.id if drive.weather != null else "dry")
	if not got.is_empty():
		result = got
		_wait = RESULTS_S


## R during a run: back on the stage where the car left it, for a time penalty. False: not on a run.
func recover() -> bool:
	if counting():
		return true
	if not timer.running():
		return false
	var i := timer.recover()
	var t := drive.track.tangents[i]
	drive.spawner._move(drive.track.points[i], atan2(-t.x, -t.z))
	drive.hud.show_message("Back on the stage: +%d s" % roundi(StageTimer.RECOVERY_S), 2.5)
	return true


func state_text() -> String:
	if counting():
		return "Get ready"
	match timer.state:
		StageTimer.State.RUNNING:
			var left := maxf(drive.track.finish_s - timer.s, 0.0)
			var text := "%.1f km to go" % (left / 1000.0)
			if timer.recoveries > 0:
				text += "  ·  +%d s" % roundi(timer.recoveries * StageTimer.RECOVERY_S)
			return text if timer.lap_valid else text + "  ·  cut, will not count"
		StageTimer.State.FINISHED:
			if not result.is_empty():
				return "Finished. You are %s in the rally" % RaceResults.ordinal(RallyRounds.place_in(result.rows))
			return "Finished. Press %s to run it again" % _restart_key()
	return "Press %s for the start line" % _restart_key()


## Extra lines of the end-of-run panel.
func finish_lines() -> Array:
	var out: Array = []
	if timer.recoveries > 0:
		out.append(["Put back on the stage %d time%s: +%d s" % [timer.recoveries, "" if timer.recoveries == 1 else "s", roundi(timer.recoveries * StageTimer.RECOVERY_S)], 15, Ui.WARN])
	if season.is_empty() or not timer.last_lap_valid:
		out.append(["Press %s to run it again" % _restart_key(), 15, Ui.DIM])
	else:
		out.append(["%s, stage %d of %d" % [RallyRounds.round_title(RaceSeries.of(season.series), int(season.round)), int(season.stage) + 1,
			RallyRounds.stages(RaceSeries.of(season.series), int(season.round)).size()], 15, Ui.DIM])
	return out


func update_hud() -> void:
	var speed := drive.current.speed
	var note := {} if timer.state == StageTimer.State.FINISHED else _next_note(speed)
	if note.is_empty():
		pace.visible = false
	else:
		var after: Dictionary = notes[_note + 1] if _note + 1 < notes.size() else {}
		if not after.is_empty() and float(after.s_m) - float(note.end_s_m) > 40.0:
			after = {}
		pace.show_note(note, maxf(float(note.s_m) - timer.s, 0.0), after)
	_check_direction(speed)


## The corner the car is in or coming up to, {} while it is still far away.
func _next_note(speed: float) -> Dictionary:
	_note = 0
	while _note < notes.size() and float(notes[_note].end_s_m) < timer.s:
		_note += 1
	if _note >= notes.size():
		return {}
	var n: Dictionary = notes[_note]
	return n if float(n.s_m) - timer.s < maxf(speed * NOTE_LEAD_S, NOTE_MIN_M) else {}


func _check_direction(speed: float) -> void:
	var back := timer.running() and speed > 3.0 and drive.current.gear > 0 and timer.on_track \
			and (-Basis(drive.current.orientation).z).dot(drive.track.tangents[timer.index]) < -0.6
	_wrong = _wrong + get_process_delta_time() if back else 0.0
	if _wrong > WRONG_WAY_S:
		drive.hud.show_message("WRONG WAY", 0.6)


func _restart_key() -> String:
	return PadDevice.prompt(&"restart_lap")
