class_name EventSession
extends Node3D
## An event in the drive scene (ADR-090). Each type is a subclass; this holds what they share: who else takes part,
## and the way to the result. DriveScene calls the methods in the order they stand here.

const END_WAIT_S := 3.0            ## [s] after the last run before the result screen

var drive: DriveScene
var ev: Dictionary
var extra: Dictionary
var over := false
var result: Dictionary = {}
var results_path := MotorEvents.PATH
var _wait := 0.0
var _told := false


static func create(scene: DriveScene) -> EventSession:
	var s: EventSession = null
	match String(MotorEvents.current().get("type", "")):
		"time_attack":
			s = TimeAttackSession.new()
		"sprint":
			s = SprintSession.new()
		_:
			push_error("Unknown event: %s" % [Game.event_run])
			return null
	s.drive = scene
	s.ev = MotorEvents.current()
	s.extra = Game.event_run.get("extra", {})
	s.name = "Event"
	return s


## Before the lap timer is made: an event may drive on its own piece of the track.
func prepare() -> void:
	pass


## The event's own timer, or null for the usual one.
func make_timer() -> LapTimer:
	return null


## Laps or runs are timed and saved by TimeTrial, under drive.course.
func uses_time_trial() -> bool:
	return true


## Everything is built.
func ready_to_drive() -> void:
	pass


## From the beginning, with the car at the start.
func start() -> void:
	over = false
	_wait = 0.0
	_told = false


## Before each physics step.
func hold_car(_c: VehicleControls) -> void:
	pass


## After each physics step.
func step(dt: float) -> void:
	if over and result.is_empty():
		_wait += dt
		if _wait > END_WAIT_S:
			_try_result()


## "Reset car" was pressed. True: the event has dealt with it.
func recover() -> bool:
	return false


## The car was put somewhere.
func moved() -> void:
	pass


## A lap or run is being timed now.
func timing() -> bool:
	return true


## One line for the timing panel.
func state_text() -> String:
	return ""


func draw(_alpha: float, _delta: float) -> void:
	pass


# --------------------------------------------------------------------- the end --

## The player's best so far, -1 = none.
func score() -> float:
	return -1.0


func end() -> void:
	over = true
	result = {}
	_wait = 0.0


## The computer's time in this car on this course, 0 = not known yet, -1 = there is none.
func reference() -> float:
	var c := drive.laps.computer
	if c == null:
		return -1.0
	if c.busy():
		return 0.0
	return float(c.lap.lap_time) if not c.lap.is_empty() else -1.0


func _try_result() -> void:
	var r := reference()
	if r == 0.0:
		if not _told:
			_told = true
			drive.hud.show_message("Waiting for the other times", 30.0)
		return
	drive.hud.show_message("", 0.0)
	var level := String(Game.settings.get_value("race", "level"))
	finish(MotorEvents.times(ev, r, level, extra) if r > 0.0 else [], level)


## others: [[name, score]].
func finish(others: Array, level: String, lower := true) -> void:
	var s := score()
	var rows := MotorEvents.table(others, s, Game.car_title(Game.garage_selection), lower)
	result = {"event": ev.id, "type": ev.type, "title": MotorEvents.full_title(ev), "valid": s >= 0.0, "score": s, "lower_is_better": lower,
		"place": MotorEvents.place_in(rows), "cars": rows.size(), "rows": rows, "extra": extra, "level": level,
		"weather": drive.weather.id if drive.weather != null else "dry", "car": Game.car_key_of(Game.garage_selection), "setup": Game.setup_name(),
		"date": Time.get_datetime_string_from_system(), "lines": result_lines()}
	MotorEvents.save(result, results_path)
	Game.finish_event(result)


## Details for the result screen: one text per line.
func result_lines() -> Array:
	return []
