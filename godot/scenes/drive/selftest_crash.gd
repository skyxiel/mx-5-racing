class_name CrashSelftest
extends DriveSelftestBase
## Self-test part "crash" (ADR-240): walls, dents on the drawn car, rolling over, repairs and the settings, on the test pad.

var sim: Node
var car: Mx5Car


func run() -> PackedStringArray:
	sim = drive.sim
	car = drive.car_visual as Mx5Car
	drive.set_physics_process(false)          # stepped here
	drive.set_process(false)
	_check(DriveCrash.level() == "normal" and sim.CanBreak and not sim.Damaged, "crash: damage is on and the car is whole")
	_wall()
	_repair()
	_roll()
	_levels()
	await drive.get_tree().process_frame
	return _failures


func _go(seconds: float, brake := 0.0) -> void:
	var c := VehicleControls.new()
	c.brake = brake
	for k in int(seconds * 240.0):
		sim.StepTick(c, 0)
	drive.current = VehicleState.new()
	sim.FillState(drive.current)
	drive.previous = drive.current
	drive.display_state = drive.current


func _draw() -> void:
	car.apply_state(drive.current)
	drive.crash.frame(0.016)
	drive.crash.cars[0].near.Settle()
	car.apply_state(drive.current)


## Foremost point of the drawn body. [m]
func _nose() -> float:
	var z := INF
	var home := car.global_transform.affine_inverse()
	for mi: MeshInstance3D in car.dent_parts():
		for s in mi.mesh.get_surface_count():
			for v: Vector3 in mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
				z = minf(z, (home * mi.global_transform * v).z)
	return z


func _wall() -> void:
	car.apply_state(drive.current)
	var whole := _nose()
	var body: Mesh = (car.get_node("Body") as MeshInstance3D).mesh
	var at := drive.pad.spawn_position
	var field := drive.ObstacleFieldScript.new()
	field.AddBox(at + Vector3.FORWARD * 8.0, PI / 2.0, 6.0, 0.5)
	sim.Obstacles = field
	var n: int = sim.CrashCount
	sim.ResetRolling(at, 0.0, 15.0)
	_go(0.45)
	_go(1.5, 0.5)
	var d: PackedFloat32Array = sim.Dents()
	_check(sim.CrashCount == n + 1 and absf(sim.CrashMs - 15.0) < 1.5, "crash: one blow at %.1f m/s (%d)" % [sim.CrashMs, sim.CrashCount - n])
	_check(d[1] > 0.35 and d[1] < 0.70 and absf(d[0] - d[2]) < 0.1 and d[7] == 0.0, "crash: the front is pushed in evenly, %.2f m" % d[1])
	_check(sim.StateFinite() and drive.current.speed < 2.5, "crash: the car stops there (%.1f m/s)" % drive.current.speed)
	_draw()
	var dents: RefCounted = drive.crash.cars[0].near
	var now := _nose()
	_check((car.get_node("Body") as MeshInstance3D).mesh != body and dents.Moved > 3000, "crash: the drawn body is bent, %d points in %.1f ms beside the game" % [dents.Moved, dents.WorkMs])
	_check(absf(now - whole - d[1]) < 0.10, "crash: its nose is drawn %.2f m further back, the physics says %.2f m" % [now - whole, d[1]])
	var face := (at + Vector3.FORWARD * 7.5).z
	_check((car.global_transform * Vector3(0, 0.4, now)).z > face - 0.12, "crash: and does not stand in the wall")
	_check(car.bent.size() == 8 and car.bent[1] > 0.3 and sim.Leaking, "crash: bent wheels (%.2f) and a broken radiator" % car.bent[1])
	_check(drive.crash.panel.damaged and drive.crash.bits.Made > 10, "crash: damage on screen and %d bits on the road" % drive.crash.bits.Made)
	sim.Obstacles = null
	# The steam once cost the game a third of its frame rate: a cloud right in front of the eye.
	var eye := drive.get_viewport().get_camera_3d()
	if eye != null:
		for k in 30:
			for i in 10:
				drive.effects.Burst(2, eye.global_position - eye.global_basis.z * (0.5 + 0.3 * i), Vector3.ZERO, DriveCrash.STEAM, 1.0, 1)
			drive.effects.Step(0.02)
		_check(drive.effects.Alive > 200 and drive.effects.Drawn > 0 and drive.effects.Screens < 3.0, "crash: %d puffs in front of the eye cover the screen %.1f times (%d drawn)" % [drive.effects.Alive, drive.effects.Screens, drive.effects.Drawn])
	drive.effects.Clear()


func _repair() -> void:
	var s: float = sim.RepairS
	var t := drive.pit.work_s(0.0, false, true)
	_check(s > 4.0 and t >= s, "crash: the pit crew needs %.0f s for it" % t)
	drive.pit.serve(0.0, false, -1, true)
	drive.pit._service(t + 0.1)
	_draw()
	_check(not sim.Damaged and car.bent.is_empty() and drive.crash.cars[0].near.Bent == 0 and not drive.crash.panel.damaged, "crash: as new after the stop")
	sim.Dent(1, 0.5)
	drive.pit.placed(false)
	_check(not sim.Damaged, "crash: outside a contest a reset repairs the car")


func _roll() -> void:
	sim.ResetCar(drive.pad.spawn_position, 0.0)
	_go(0.5, 1.0)
	sim.Throw(4.5, 5.5)   # well over what dents a roof, so that small changes to the springs do not decide the result
	var low := 1.0
	for k in 16:
		_go(0.25)
		low = minf(low, sim.Upright())
	var height: float = drive.current.position.y - sim.GroundHeightAt(drive.current.position)
	_check(low < 0.3 and sim.ShellTicks > 5 and sim.StateFinite(), "crash: thrown over, it lies on its body (%.2f, %d ticks)" % [low, sim.ShellTicks])
	_check(height > -0.2 and height < 1.6, "crash: on the ground, not in it (%.2f m)" % height)
	_check(float(sim.Dents()[12]) > 0.0 or sim.Upright() > 0.5, "crash: the roof is dented (%.3f m)" % sim.Dents()[12])
	sim.ResetCar(drive.pad.spawn_position, 0.0)
	drive.pit.placed(false)
	_go(1.0, 1.0)
	_check(sim.Upright() > 0.99 and not sim.Damaged, "crash: the reset puts it back on its wheels")


func _levels() -> void:
	sim.SetDamage("looks")
	sim.Dent(0, 0.6)
	_check(sim.Damaged and absf(float(sim.BentWheels()[0])) < 1e-9 and sim.EnginePower == 1.0, "crash: with only looks the car drives as before")
	sim.SetDamage("full")
	_check(absf(float(sim.BentWheels()[0])) > 0.02, "crash: with full damage the wheel points elsewhere")
	sim.SetDamage("off")
	_check(not sim.CanBreak and not sim.Damaged, "crash: and it can be switched off")
	sim.SetDamage("normal")
	for what: String in ["front", "side", "rear", "wheel", "repair"]:
		DebugTools.of(drive).crash(what)
		_check(sim.Damaged == (what != "repair"), "crash: debug menu, %s" % what)
