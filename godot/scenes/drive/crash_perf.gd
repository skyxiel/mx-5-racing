class_name CrashPerf
extends Node
## Dev: `-- --circuit=uk_brands_hatch [--race] --crash-perf[=SPEED]`: what a crash costs on this PC. Drives the car into a
## wall at SPEED m/s (default 20) with the throttle held, times the frames before, during and after, then switches the
## parts of the aftermath off one at a time. With --race every car of the field is then damaged as well. The force
## feedback stays off: nobody holds the wheel.

const S := 2.5                ## seconds per measurement

var drive: DriveScene
var speed := 20.0
var _vp: RID


func _init(scene: DriveScene, speed_: float) -> void:
	drive = scene
	speed = speed_ if speed_ > 0.0 else 20.0


func run() -> void:
	drive.sim.Ffb = null
	Game.settings.data.gameplay.auto_pause = false     # not saved: another window in front must not stop the test
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_vp = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_vp, true)
	if drive.intro != null:
		await get_tree().create_timer(1.0).timeout
	while drive.intro != null:
		await get_tree().process_frame
	await get_tree().create_timer(2.0).timeout
	var c: Dictionary = drive.crash.cars[0]
	var at := drive.current.position
	var yaw := Basis(drive.current.orientation).get_euler().y
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	print("CRASHPERF %s, window %s, camera %s, %s" % [RenderingServer.get_video_adapter_name(), DisplayServer.window_get_size(), drive.rig.active_camera_name(), Game.settings.data.graphics])
	var was: RefCounted = drive.sim.Obstacles
	var field := drive.ObstacleFieldScript.new()
	field.AddBox(at + fwd * 12.0, yaw + PI / 2.0, 6.0, 0.5)
	drive.sim.Obstacles = field
	drive.spawner._move(at + fwd * 9.0, yaw)
	Input.action_press(&"brake")
	await get_tree().create_timer(1.0).timeout
	await _measure("whole car at the wall", c)
	Input.action_release(&"brake")
	Input.action_press(&"throttle")
	drive.spawner._move(at, yaw)
	drive.pit.placed(true)
	drive.sim.ResetRolling(at, yaw, speed)
	await _measure("the blow, throttle held", c)
	await _measure("pushing against the wall", c)
	Input.action_release(&"throttle")
	Input.action_press(&"brake")
	await get_tree().create_timer(3.0).timeout
	await _measure("standing there damaged", c)
	var car: Mx5Car = c.car
	for part: Array in [["smoke", drive.effects], ["bits", drive.crash.bits], ["damage panel", drive.crash.panel], ["HUD", drive.hud], ["the car", car]]:
		part[1].visible = false
		await _measure("  without " + part[0], c)
		part[1].visible = true
	drive.crash.set_meta(&"held", true)
	await _measure("  without DriveCrash.frame", c)
	drive.crash.remove_meta(&"held")
	drive.sim.RepairDamage()
	await get_tree().create_timer(4.0).timeout
	await _measure("repaired", c)
	if drive.crash.cars.size() > 1:
		drive.sim.Obstacles = was
		drive.spawner._move(at, yaw)
		await get_tree().create_timer(1.0).timeout
		await _measure("the field, whole", c)
		for o in drive.crash.cars:
			for k in 3:
				o.sim.Dent(k, 0.45)
		await _measure("the field, all damaged at once", c)
		await _measure("the field, afterwards", c)
	print("CRASHPERF DONE")
	get_tree().quit()


func _measure(label: String, c: Dictionary) -> void:
	var ms := PackedFloat64Array()
	var gpu := 0.0
	var cpu := 0.0
	var v: int = c.sim.DamageVersion
	var physics := 0.0
	var t0 := Time.get_ticks_usec()
	var last := t0
	while last - t0 < S * 1e6:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		ms.append((now - last) / 1000.0)
		last = now
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(_vp)
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(_vp)
		physics = maxf(physics, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	var n := ms.size()
	var sorted := ms.duplicate()
	sorted.sort()
	print("CRASHPERF %-32s %5.1f fps, worst frame %5.1f ms, GPU %5.1f ms, CPU render %4.1f ms, physics up to %4.1f ms, %d new shapes, %d cars dented, dents %.1f + %.2f ms, %d puffs (%.1f screens), %d bits, %.0f MB, %d draws" % [label, n * 1e6 / (last - t0), sorted[n - 1],
		gpu / n, cpu / n, physics, c.sim.DamageVersion - v, drive.crash.cars.filter(func(o: Dictionary) -> bool: return o.sim.Damaged).size(), c.near.WorkMs, c.near.HandOverMs, drive.effects.Alive, drive.effects.Screens, drive.crash.bits.Alive, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
