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
		"autotest":
			s = AutotestSession.new()
		"offroad":
			s = OffroadSession.new()
		"drag":
			s = DragSession.new()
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


## The car may be changed from the pause menu; the event then starts again.
func car_may_change() -> bool:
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
	finish(MotorEvents.times(ev, r, level, extra) if r > 0.0 else [], level)   # drag racing has its own table


## others: [[name, score]].
func finish(others: Array, level: String, lower := true) -> void:
	finish_rows(MotorEvents.table(others, score(), Game.car_title(Game.garage_selection), lower), level, lower)


## rows: the whole table, best first.
func finish_rows(rows: Array, level: String, lower := true) -> void:
	var s := score()
	result = MotorEvents._result(ev, s >= 0.0, s, lower, MotorEvents.place_in(rows), rows, level, drive, result_lines())
	result["extra"] = extra
	add_to(result)
	MotorEvents.save(result, results_path)
	Game.finish_event(result)


## More for the result screen than every event has.
func add_to(_result: Dictionary) -> void:
	pass


## Details for the result screen: one text per line.
func result_lines() -> Array:
	return []
