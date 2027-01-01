class_name DebugTools
extends Node
## What the debug menu does to the drive that is running (ADR-081). Made the first time it is needed; no normal drive has one.
## Anything that changes the car, the road or the race also stops this drive from being saved among the real results.

const TICK := 1.0 / 240.0
const SLICE_MS := 40                    ## [ms] of race worked out per picture while skipping ahead
const FLAG_S := 10.0
const STOPPED_S := 15.0
const HAND_OVER_S := 3.0                ## [s] the computer keeps the wheel after skipping ahead
const HURRY_S := 15.0
const TIMES := "user://debug_times.json"
const SCORES := "user://debug_drift.json"

var drive: DriveScene
var skipping := false
var _flag_left := 0.0
var _parked := -1                       ## the rival that has broken down
var _parked_left := 0.0
var _hand_over := 0.0


static func of(scene: DriveScene) -> DebugTools:
	var t := scene.get_node_or_null("DebugTools") as DebugTools
	if t == null:
		t = DebugTools.new()
		t.name = "DebugTools"
		t.drive = scene
		scene.add_child(t)
	return t


## From now on nothing of this drive goes into the player's records.
func off_the_record() -> void:
	if drive.race != null:
		drive.race.counts = false
	if drive.tt != null:
		drive.tt.path = TIMES
	if drive.drift != null:
		drive.drift.scores_path = SCORES


func _exit_tree() -> void:
	if skipping:
		get_viewport().disable_3d = false


func _physics_process(delta: float) -> void:
	if not drive.paused:
		step(delta)


func step(delta: float) -> void:
	var race := drive.race
	if race == null:
		return
	if _flag_left > 0.0:
		_flag_left -= delta
		if _flag_left <= 0.0:
			race.grid.ShownFlag = -1
	if _parked >= 0:
		_parked_left -= delta
		if _parked_left <= 0.0 or not race.grid.Racing:
			_parked = -1
		else:
			race.grid.Hold(_parked)
	if _hand_over > 0.0:
		var was := ceili(_hand_over)
		_hand_over -= delta
		if _hand_over <= 0.0:
			computer_drives(false)
			drive.hud.show_message("You drive", 1.5, 60)
		elif ceili(_hand_over) != was or was == ceili(HAND_OVER_S):
			drive.hud.show_message("You drive in %d" % ceili(_hand_over), 1.0, 60)


# ---------------------------------------------------------------- the race --

## Through the start lights, if they are still on.
func skip_lights() -> void:
	var g: Node = drive.race.grid
	var n := 0
	while not g.Racing and n < 240 * 20:
		drive.race.step(TICK)
		n += 1
	drive.race._refresh()


## Lets the computer drive the race on until the player has done this many more laps. told(text) hears how far it is.
func skip_laps(laps: int, told: Callable) -> void:
	off_the_record()
	skip_lights()
	computer_drives(true)
	var g: Node = drive.race.grid
	var to: int = mini(_player_row().laps + laps, g.Laps - 1)
	skipping = true
	get_viewport().disable_3d = true          # only the menu is on screen: all the time for the race
	while skipping and not g.Over and int(_player_row().laps) < to:
		var t0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < SLICE_MS and not g.Over:
			drive.race.step(TICK)
			if drive.weather != null:
				drive.weather.step(TICK)
		drive.race._refresh()
		var row := _player_row()
		told.call("Skipping ahead: lap %d of %d, place %d" % [int(row.laps) + 1, g.Laps, drive.race.place])
		await get_tree().process_frame
	skipping = false
	get_viewport().disable_3d = false
	_read_car()
	_hand_over = HAND_OVER_S


func _player_row() -> Dictionary:
	for r: Dictionary in drive.race.grid.Table():
		if r.player:
			return r
	return {}


## The computer drives the player's car, or gives it back.
func computer_drives(on: bool) -> void:
	off_the_record()
	_hand_over = 0.0
	if on == drive.race.auto:
		return
	if on:
		drive.race.grid.DrivePlayer("hard")
	else:
		drive.race.grid.TakeBack()
	drive.race.auto = on


## The drive scene catches up with a car that was moved while the scene stood still.
func _read_car() -> void:
	drive.current = VehicleState.new()
	drive.sim.FillState(drive.current)
	drive.timer.reset(drive.current.position)
	drive.timer.write_into(drive.current)
	drive.previous = drive.current.copy()
	drive.display_state = drive.current
	drive.pit._lap = -1


func last_lap() -> void:
	off_the_record()
	skip_lights()
	drive.race.grid.MakeLastLap()
	drive.race._refresh()


## Ends the race with the player in this place and opens the result. In a season it counts there, so the unlocks can be seen.
func finish(place: int) -> void:
	off_the_record()
	if String(drive.race._setup.get("series", "")) != "":
		DebugCareer.keep_real()
	drive.race.auto = false
	_hand_over = 0.0
	drive.race.grid.TakeBack()
	drive.race.grid.FinishNow(place)
	drive.race._finish()


## A flag on the screen and in the marshals' hands for a while. The red flag really stops the race.
func flag(kind: int) -> void:
	off_the_record()
	skip_lights()
	if kind == FlagLook.RED:
		_flag_left = 0.0
		drive.race.grid.ShownFlag = -1
		if not drive.race.grid.ThrowRed():
			Game.toast("The race can not be stopped now", 3.0, Ui.WARN)
	else:
		drive.race.grid.ShownFlag = kind
		_flag_left = FLAG_S
	drive.race._refresh()


## The next car in front stops on the road, so the real yellow flags come out.
func park_car_ahead() -> void:
	off_the_record()
	skip_lights()
	_parked = drive.race.grid.CarAhead()
	_parked_left = STOPPED_S


func send_car_ahead_to_pits() -> void:
	off_the_record()
	skip_lights()
	var k: int = drive.race.grid.CarAhead()
	if k >= 0:
		drive.race.grid.CallIn(k)


## "cut", "contact", "hit" or "pitspeed".
func stewards(what: String) -> void:
	off_the_record()
	skip_lights()
	drive.race.grid.Decide(what)


# ------------------------------------------------------- the car and the road --

func pit_stop() -> void:
	off_the_record()
	if drive.race != null:
		skip_lights()
	drive.spawner.to_pit_box()
	Game.open_pit()


func low_fuel() -> void:
	off_the_record()
	drive.sim.SetFuel(2.0)


func worn_tyres() -> void:
	off_the_record()
	drive.sim.WearTyres(0.9)


## Time of day at once, without loading again. The road is as warm as it then would be.
func set_time(id: String) -> void:
	var d := drive.day
	if d._env == null:                  # it was the plain daytime picture until now
		d.still_day = false
		d.start(drive.get_node("WorldEnvironment") as WorldEnvironment, drive.get_node("Sun") as DirectionalLight3D)
	d.hour = float(Conditions.TIMES[id].hour)
	d.show_hour()
	drive.weather.settle_heat()


## The road this much warmer or colder at once; the sun and the air stay. Until the next restart.
func shift_road(by: float) -> void:
	off_the_record()
	drive.weather.heat.Shift(by)


## Changing weather only: the next change comes soon, to watch it happen.
func hurry_weather() -> void:
	off_the_record()
	drive.weather._sky.Hurry(HURRY_S)


## Changing weather only: runs its clock on until it rains on a wet road, or until the road is dry. False: it never got there.
func run_weather(to_rain: bool) -> bool:
	off_the_record()
	var sky: RefCounted = drive.weather._sky
	var there := false
	for k in 4 * 3 * 3600:
		sky.Step(DriveWeather.STEP)
		there = (sky.Rain > 0.4 and sky.Wetness > 0.5) if to_rain else (sky.Rain == 0.0 and sky.Wetness < 0.05)
		if there:
			break
	drive.weather._told = "rain" if to_rain else ""
	drive.weather.apply()
	return there


## "front", "side", "rear", "wheel", "roll" or "repair".
func crash(what: String) -> void:
	off_the_record()
	match what:
		"front":
			for k in 3:
				drive.sim.Dent(k, 0.45)
		"side":
			for k in 3:
				drive.sim.Dent(3 + k, [0.08, 0.22, 0.12][k])
		"rear":
			for k in 3:
				drive.sim.Dent(6 + k, 0.35)
		"wheel":
			drive.sim.Dent(9, 0.24)
		"roll":
			drive.sim.Throw(3.2, 4.5)
		"repair":
			drive.sim.RepairDamage()
