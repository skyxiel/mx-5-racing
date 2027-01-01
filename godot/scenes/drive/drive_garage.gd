class_name DriveGarage
extends Node
## Garage in the drive scene: applying a setup, the Vale garage bay, the setup badge.

var drive: DriveScene

var _in_bay_still := 0.0
var _garage_shown := false


func _init(scene: DriveScene) -> void:
	drive = scene


# -------------------------------------------------------------------- garage --

## In-game garage changes only when the car is stopped in the Vale garage bay or in a pit box.
func can_apply_garage() -> bool:
	if drive.pit.in_box():
		return true
	return drive.vale != null and drive.vale.InGarageBay and drive.current != null and drive.current.speed < 0.5


## Rebuilds the car from Game.garage_selection. Not in the bay: moves the car to the garage (Vale) or the start.
func apply_garage() -> String:
	if drive.sim == null:
		return "no sim"
	var here := can_apply_garage()
	var err: String = Game.garage.ApplyTo(drive.sim, Game.garage_selection)
	if err != "":
		return err
	drive.tape.Clear()                      # the replay is drawn with the car now in use
	if drive.weather != null:
		drive.weather_tyres()
	drive.apply_sound()
	(drive.car_visual as Mx5Car).set_look(Game.car_look())
	(drive.car_visual as Mx5Car).configure_from_sim(drive.sim)
	fit_body()
	drive.crash.refit()
	drive.show_driver()
	drive.hud.set_rev_limit(drive.sim.RevLimitRpm)
	_update_tt_setup()
	_update_setup_badge()
	drive.pit.fit_tank()
	if here:
		drive.spawner._place_yaw(drive.current.position, Basis(drive.current.orientation).get_euler().y)
	elif drive.pit.lane != null:
		drive.spawner.to_pit_box()
	else:
		drive.spawner.reset_to_grid()
	return ""


## What the player sees touch a wall or the ground is what touches.
func fit_body() -> void:
	(drive.car_visual as Mx5Car).give_shape(drive.sim)
	for c: Camera3D in drive.rig.cameras:
		if c is ChaseCamera:
			(c as ChaseCamera).closeness = 0.66 if (drive.car_visual as Mx5Car).range_body() is KartBody else 1.0


func _apply_garage_at_load() -> void:
	if not Game.garage_ok:
		drive.pit.fit_tank()
		return
	var sel := Game.garage_selection
	if bool(Game.garage_info.get("modified", false)) or String(sel.get("base", "cup_2026")) != "cup_2026":
		var err: String = Game.garage.ApplyTo(drive.sim, sel)
		if err != "":
			push_error("Garage setup not applied: " + err)
			Game.toast("Garage setup not applied: " + err, 5.0, Ui.BAD)
	if drive.weather != null:
		drive.weather_tyres()
	drive.pit.fit_tank()


func _update_tt_setup() -> void:
	if drive.tt != null and Game.garage_ok:
		drive.tt.set_setup(String(Game.garage_info.get("setup_id", "base")), Game.setup_name())
		drive.laps._load_reference()      # another car has its own best lap and ghost


func _update_setup_badge() -> void:
	var flag := String(Game.garage_info.get("hud_flag", ""))
	drive.hud.set_setup(("%s · %s" % [String(Game.garage_info.get("badge", "")), flag]) if flag != "" else "")
	drive.hud.handbrake_fitted = drive.sim == null or drive.sim.HasHandbrake


func _on_garage_entered() -> void:
	_garage_shown = false
	_in_bay_still = 0.0
	drive.hud.show_message("Garage bay: stop here to open the garage", 3.0)


func _on_garage_exited() -> void:
	_garage_shown = false
	drive.hud.show_message("", 0.0)


func _garage_stop_check(delta: float) -> void:
	if drive._selftest or _garage_shown or drive.on_foot.active or not drive.vale.InGarageBay:
		return
	_in_bay_still = _in_bay_still + delta if drive.current.speed < 0.3 else 0.0
	if _in_bay_still >= drive.GARAGE_STOP_S:
		_garage_shown = true
		drive.pit.placed(true)               # the workshop fills the tank as well
		Game.open_garage.call_deferred("drive")
