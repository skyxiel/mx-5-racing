class_name PitStop
extends Node
## Fuel and the pit lane while driving: speed limit, the stop in a box (fuel, parts, setup), running dry.
## On the open map the garage bay fills the tank. No pit lane or no fuel (self-test): it does nothing.

const STOP_S := 0.6           ## [s] standing still in a box before the pit menu opens
const HELD := 0.3             ## [m/s] slower than this is standing still
const SPLASH_L := 4.0         ## (as RaceField.SplashL) put in when the car ran dry and is reset
const SERVICE_MIN_S := 2.0    ## [s] a stop never takes less
const TYRES_S := 12.0         ## [s] four wheels changed, at the same time as the fuel (a game rule)

var drive: DriveScene
var lane: PitLane = null
var in_lane := false          ## behind the pit wall
var speeding := 0.0           ## [s] over the limit in this visit
var service_left := 0.0       ## [s] of work still to do; the car is held
var fuel_target := 0.0
var stops := 0
var new_tyres := false        ## ordered for this stop
var repair := false           ## the bodywork as well
var tyre_set := -1            ## which of race.sets; -1 = the same kind again
var fitted := 0               ## which of race.sets is on the car
var per_lap := 0.0            ## [L] burned on the last whole lap

var _still := 0.0
var _moved := false           ## since the last menu or placement: it opens once per stop
var _lap := -1
var _lap_fuel := 0.0
var _dry_told := false


func _init(scene: DriveScene) -> void:
	drive = scene


## How fast fuel goes: 0 = off, 1 = real. A player setting, unless the race has its own.
static func rate() -> float:
	return float(Game.race_setup.fuel_rate) if Game.race_setup.has("fuel_rate") else float(Game.settings.get_value("gameplay", "fuel_rate"))


## How fast tyres wear: 0 = off, 1 = real. With tyre temperatures off the tyres are always at their best.
static func wear_rate() -> float:
	return 0.0 if String(Game.settings.get_value("conditions", "tyre_temp")) == "off" else float(Game.race_setup.get("wear_rate", Game.settings.get_value("gameplay", "wear_rate")))


## A tank for the car as it now is, filled as a drive starts.
func fit_tank() -> void:
	if drive.sim == null or drive._selftest and not Game.race_setup.has("fuel_rate"):
		return
	drive.sim.SetWearRate(wear_rate())
	drive.sim.FitTank(Game.car_key_of(Game.garage_selection), option_litres(Game.garage_selection), rate())
	per_lap = 0.0
	_lap = -1


## The garage's fuel load option in litres: "plus20l" = 20, "minus10l" = -10.
static func option_litres(sel: Dictionary) -> float:
	var o: Dictionary = sel.get("options", {})
	for key: String in ["fuel", "seven_fuel"]:
		var id := String(o.get(key, ""))
		if id.begins_with("plus"):
			return float(id.trim_prefix("plus").trim_suffix("l"))
		if id.begins_with("minus"):
			return -float(id.trim_prefix("minus").trim_suffix("l"))
	return 0.0


## After the car was put somewhere. whole = a fresh start (grid, garage): fill up as at the start.
func placed(whole: bool) -> void:
	service_left = 0.0
	speeding = 0.0
	_still = 0.0
	_moved = false
	in_lane = false
	_lap = -1
	drive.crash.placed(whole)
	repair = false
	if whole and drive.sim != null:
		drive.sim.FitNewTyres()
	if drive.sim == null or not drive.sim.HasFuel:
		return
	if whole:
		drive.sim.SetFuel(drive.sim.FuelStartL)
	elif drive.sim.FuelEmpty:
		drive.sim.SetFuel(SPLASH_L)
		drive.hud.show_message("%d litres put in. Refuel soon" % roundi(SPLASH_L), 3.0)
	_dry_told = false


## Before the car moves this tick: held during a stop, no throttle over the limit.
func hold(c: VehicleControls) -> void:
	if service_left > 0.0:
		c.throttle = 0.0
		c.brake = 1.0
		c.clutch = 1.0
	elif in_lane and drive.current.speed > lane.limit - 0.4 and bool(Game.settings.get_value("gameplay", "pit_limiter")):
		c.throttle = 0.0


func step(delta: float) -> void:
	if drive.sim != null and drive.sim.HasFuel:
		_watch_fuel()
	if lane == null or drive.timer.track != drive.track:
		return
	var i := drive.timer.index
	var p := drive.current.position
	var was := in_lane
	in_lane = i >= 0 and lane.behind_wall(p, i)
	if in_lane and not was:
		speeding = 0.0
		if not drive._selftest:
			drive.hud.show_message("Pit lane: %s" % _limit_text(), 2.5)
	if in_lane and drive.current.speed > lane.limit + PitLane.GRACE:
		speeding += delta
		if not drive._selftest and speeding > 0.3:
			drive.hud.show_message("Too fast for the pit lane: %s" % _limit_text(), 1.0)
	if drive.current.speed > 1.5:
		_moved = true
	if service_left > 0.0:
		_service(delta)
		return
	_still = _still + delta if drive.current.speed < HELD and i >= 0 and lane.box_of(p, i) >= 0 else 0.0
	if _still > STOP_S and _moved and not drive._selftest:
		_moved = false
		Game.open_pit.call_deferred()


func in_box() -> bool:
	return lane != null and drive.timer != null and drive.timer.index >= 0 and drive.current.speed < 0.5 and lane.box_of(drive.current.position, drive.timer.index) >= 0


## The driver's order from the pit menu. Fuel can only go in, never out.
func serve(litres: float, tyres := false, set_ := -1, mend := false) -> void:
	tyre_set = set_
	fuel_target = clampf(litres, drive.sim.FuelL, drive.sim.FuelTankL) if drive.sim.HasFuel else 0.0
	new_tyres = tyres
	repair = mend
	service_left = work_s(litres, tyres, mend)
	stops += 1


## How long that takes. [s]
func work_s(litres: float, tyres: bool, mend := false) -> float:
	var fuel: float = (litres - drive.sim.FuelL) / drive.sim.RefuelLPerS if drive.sim.HasFuel else 0.0
	return maxf(maxf(fuel, TYRES_S if tyres else 0.0), SERVICE_MIN_S) + (float(drive.sim.RepairS) if mend else 0.0)


func _service(delta: float) -> void:
	service_left -= delta
	if drive.sim.HasFuel:
		drive.sim.SetFuel(minf(drive.sim.FuelL + drive.sim.RefuelLPerS * delta, fuel_target))
	if service_left > 0.0:
		drive.hud.show_message(("In the pits: %.0f litres   %.1f s" % [drive.sim.FuelL, service_left]) if drive.sim.HasFuel else "In the pits: %.1f s" % service_left, 0.3)
		return
	if drive.sim.HasFuel:
		drive.sim.SetFuel(maxf(drive.sim.FuelL, fuel_target))
	if new_tyres:
		if tyre_set >= 0 and drive.race != null:
			fit_set(tyre_set)
			drive.race.grid.PlayerFitted(String(drive.race.sets[tyre_set].id))
		else:
			drive.sim.FitNewTyres()
		new_tyres = false
	if repair:
		drive.sim.RepairDamage()
		repair = false
	drive.hud.show_message("Go", 1.5)


## Tyres of another kind, in a race.
func fit_set(k: int) -> void:
	fitted = k
	drive.sim.FitSet(drive.race.sets[k])


func _watch_fuel() -> void:
	if drive.timer.lap_number != _lap:
		if _lap > 0 and drive.timer.lap_number == _lap + 1 and stops == _stops_seen:
			per_lap = drive.sim.FuelBurnedL - _lap_fuel
		_lap = drive.timer.lap_number
		_lap_fuel = drive.sim.FuelBurnedL
		_stops_seen = stops
	if drive.sim.FuelEmpty and not _dry_told and not drive._selftest:
		_dry_told = true
		drive.hud.show_message("Out of fuel. Reset the car for a few litres", 5.0)


var _stops_seen := 0


## For the HUD: "22.4 L", with how many laps that lasts once a lap has been measured.
func fuel_text() -> String:
	if drive.sim == null or not drive.sim.HasFuel or rate() <= 0.0:
		return ""
	var t := "Fuel %.1f L" % drive.sim.FuelL
	if per_lap <= 0.05:
		return t
	t += "  ·  %.1f laps" % (drive.sim.FuelL / per_lap)
	return t + (" of %.1f" % drive.race.grid.PlayerToGo if drive.race != null and drive.race.grid.Player >= 0 and not drive.race.grid.PlayerFinished else "")


func _limit_text() -> String:
	return "%d %s" % [roundi(Game.settings.speed_value(lane.limit)), Game.settings.speed_unit()]
