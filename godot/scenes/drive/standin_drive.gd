class_name DriveStandIn
extends Node
## The frame and fixed-step loop of the old stand-in model (use_sim_physics = false).

var drive: DriveScene


func _init(scene: DriveScene) -> void:
	drive = scene


func frame(delta: float) -> void:
	var c := drive.mapper.update(delta)
	if c.gear_up:
		drive._pending_shift = 1
	elif c.gear_down:
		drive._pending_shift = -1
	drive.accumulator += delta
	var steps := 0
	while drive.accumulator >= drive.fixed_dt and steps < drive.max_steps_per_frame:
		_tick(c)
		drive.accumulator -= drive.fixed_dt
		steps += 1
	if steps == drive.max_steps_per_frame:
		drive.accumulator = minf(drive.accumulator, drive.fixed_dt)
	drive.alpha = drive.accumulator / drive.fixed_dt
	drive.display_state = VehicleState.interpolate(drive.previous, drive.current, drive.alpha)
	drive.car_visual.apply_state(drive.display_state)
	drive.hud.apply_state(drive.display_state)
	drive.hud.apply_controls(c)
	drive.hud.set_status(drive.display._status_text())


## One fixed step: stand-in car, then timing. `c` is held for the whole frame.
func _tick(c: VehicleControls) -> void:
	drive.previous = drive.current
	drive.car.on_grass = not drive._on_asphalt(drive.current.position)
	drive.car.step(drive.fixed_dt, c, drive._pending_shift)
	drive._pending_shift = 0
	drive.current = drive.car.get_state()
	drive.timer.step(drive.fixed_dt, drive.current.position)
	drive.timer.write_into(drive.current)
