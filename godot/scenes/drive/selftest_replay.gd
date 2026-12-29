class_name ReplaySelftest
extends DriveSelftestBase
## Self-test part "replay": a scripted drift on Vale's pad goes on the tape; the drone and photo mode play it back.
## With `--drone-shots=FOLDER` (needs a window) it saves pictures as well.


func run() -> PackedStringArray:
	drive.set_physics_process(false)          # stepped here
	drive.garage._apply_garage_at_load()
	_flight()
	var driver := DriftSelftest.new(drive)
	drive.drift.start()
	driver.slide(28.0, 14.0)
	driver.free()
	var tape: RefCounted = drive.tape
	var us := Time.get_ticks_usec()
	for k in 400:
		tape.Record(0.0)
	print("replay: recording costs %.1f us per physics tick" % ((Time.get_ticks_usec() - us) / 400.0))
	tape.Drop(100)
	_check(absf(tape.LengthS - 14.0) < 0.1, "replay: 14 s of driving are on the tape (%.2f)" % tape.LengthS)
	var s := VehicleState.new()
	tape.Fill(s, -1, tape.EndS)
	var end := drive.current
	_check(s.position.distance_to(end.position) < 0.5 and s.orientation.angle_to(end.orientation) < 0.05 and absf(s.engine_rpm - end.engine_rpm) < 200.0,
		"replay: the tape ends where the car is (%.2f m off)" % s.position.distance_to(end.position))
	var fuel: float = drive.sim.FuelL
	drive.start_replay()
	var r := drive.replay
	_check(r != null and r.cam.current and not drive.hud.visible and not Game.paused, "replay: the drone starts and has the picture")
	if r == null:
		return _failures
	if _shots() != "":
		await _wait(2.0)                      # until the loading screen has faded
		PadDevice.on_pad = true
	r.t = tape.StartS + 6.0
	r._jumped = true
	r._pose(0.0)
	r.bring_back()
	var t0 := r.t
	var worst := 0.0
	var off := 0.0
	for k in 180:
		r.frame(1.0 / 60.0)
		var to := drive.car_visual.global_position + Vector3.UP * 0.6 - r.cam.global_position
		if k > 40:
			worst = maxf(worst, rad_to_deg((-r.cam.global_basis.z).angle_to(to)))
			off = maxf(off, to.length())
	_check(absf(r.t - t0 - 3.0) < 0.02, "replay: plays at real speed (%.2f s in 3 s)" % (r.t - t0))
	_check(worst < 12.0 and off < 14.0, "replay: locked on, the drone keeps the drifting car in the picture (at most %.1f deg off, %.1f m away)" % [worst, off])
	_check(drive.effects.Alive > 40, "replay: with its tyre smoke (%d puffs)" % drive.effects.Alive)
	var marks: MultiMesh = drive.effects.Marks.multimesh
	var some := marks.visible_instance_count
	_check(some > 0 and some < drive.effects.Marks.Laid, "replay: the tyre marks grow with it (%d of %d so far)" % [some, drive.effects.Marks.Laid])
	r.press("slow")
	t0 = r.t
	for k in 60:
		r.frame(1.0 / 60.0)
	_check(absf(r.t - t0 - 0.5) < 0.02, "replay: half speed (%.2f s in 1 s)" % (r.t - t0))
	r.press("play")
	t0 = r.t
	r.frame(0.05)
	_check(r.t == t0, "replay: held")
	await _shot(r, "locked")
	r.press("mode")
	_check(not r.flight.easy and rad_to_deg((-r.cam.global_basis.z).angle_to(r.flight.camera_basis() * Vector3.FORWARD)) < 1.0, "replay: over to real FPV, looking the same way")
	r.sticks_override = Vector4(0.0, 0.0, 0.0, 1.0)
	for k in 20:
		r.frame(1.0 / 60.0)
	r.sticks_override = Vector4(0.5, 0.0, 0.0, 0.0)
	for k in 9:
		r.frame(1.0 / 60.0)
	await _shot(r, "fpv")
	r.press("photo")
	r.press("photo")
	r.bring_back()
	r.press("photo")
	_check(r.photo and r.flight.easy and not r.playing and r.cam.attributes != null, "photo: the moment is held, background soft")
	r.sticks_override = Vector4(-1.0, 0.0, 0.0, 0.0)
	r.press("lock")
	for k in 150:
		r.frame(1.0 / 60.0)
	r.sticks_override = Vector4.ZERO
	r.fov = 42.0
	r._ui.visible = false
	await _shot(r, "photo")
	r.press("mode")
	_check(r.cam.environment != null, "photo: another look")
	r.press("leave")
	_check(drive.replay == null and drive.hud.visible and Game.paused and Game.top_screen() is PauseMenu, "replay: leaving goes back to the pause menu")
	_check(drive.current == end and drive.car_visual.global_position.distance_to(end.position) < 0.2 and drive.sim.FuelL == fuel, "replay: the drive itself was not touched")
	_check(marks.visible_instance_count == mini(drive.effects.Marks.Laid, 6000), "replay: all tyre marks are back")
	Game.close_pause()
	await get_tree().process_frame
	return _failures


func _shot(r: DroneReplay, file: String) -> void:
	if _shots() == "":
		return
	r._ui._due = 0
	r.frame(0.0001)
	for k in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_shots(), file])


static func _shots() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--drone-shots="):
			return a.trim_prefix("--drone-shots=")
	return ""


## In a race (called by part "debug"): the other cars are played back too, and stand where they stood afterwards.
func rivals() -> PackedStringArray:
	var race := drive.race
	var k := 1 if int(race.grid.Player) == 0 else 0
	drive.tape.Clear()
	for n in 4 * 240:
		race.step(1.0 / 240.0)
		drive.tape.Record(0.0)
	drive.current = VehicleState.new()
	drive.sim.FillState(drive.current)
	var there: Vector3 = race.grid.PositionOf(k)
	drive.start_replay()
	var r := drive.replay
	_check(r != null, "replay: starts in a race")
	if r == null:
		return _failures
	r.t = drive.tape.StartS + 1.0
	r.frame(1.0 / 60.0)
	var a: Vector3 = race._rivals[k].car.global_position
	for n in 120:
		r.frame(1.0 / 60.0)
	var b: Vector3 = race._rivals[k].car.global_position
	_check(a.distance_to(b) > 5.0 and b.distance_to(there) > 1.0, "replay: the other cars drive in it (%.0f m in 2 s)" % a.distance_to(b))
	r.leave()
	_check(race.grid.PositionOf(k).distance_to(there) < 0.001, "replay: and the race itself waited")
	Game.close_pause()
	return _failures


## The flight model on its own, over flat ground.
func _flight() -> void:
	var flat := func(_p: Vector3) -> float: return 0.0
	var far := Transform3D(Basis.IDENTITY, Vector3(0, 0, 500))
	var f := DroneFlight.new()
	f.set_locked(false)
	f.tilt = 0.0
	f.place(Vector3(0, 20, 0), Vector3(0, 20, -10))
	f.set_easy(false)
	for k in 120:
		f.step(1.0 / 60.0, Vector4.ZERO, far, Vector3.ZERO, flat)
	_check(f.position.distance_to(Vector3(0, 20, 0)) < 0.05, "drone: sticks in the middle, it hovers (%.3f m in 2 s)" % f.position.distance_to(Vector3(0, 20, 0)))
	for k in 12:
		f.step(1.0 / 60.0, Vector4(0, 0.5, 0, 0), far, Vector3.ZERO, flat)
	var nose := (f.attitude * Vector3.FORWARD).y
	for k in 30:
		f.step(1.0 / 60.0, Vector4.ZERO, far, Vector3.ZERO, flat)
	_check(nose < -0.1 and absf((f.attitude * Vector3.FORWARD).y - nose) < 0.12 and f.velocity.z < -1.0, "drone: real FPV tips forward, stays tipped and flies off (%.1f m/s)" % -f.velocity.z)
	var g := DroneFlight.new()
	g.set_locked(false)
	g.tilt = 0.0
	g.place(Vector3(0, 20, 0), Vector3(0, 20, -10))
	g.set_easy(false)
	for k in 60:
		g.step(1.0 / 60.0, Vector4(1, 0, 0, 0), far, Vector3.ZERO, flat)
	var a := g.attitude
	g.place(Vector3(0, 20, 0), Vector3(0, 20, -10))
	for k in 240:
		g.step(1.0 / 240.0, Vector4(1, 0, 0, 0), far, Vector3.ZERO, flat)
	_check(rad_to_deg(a.angle_to(g.attitude)) < 0.5, "drone: a roll ends the same at 60 and 240 pictures a second (%.2f deg apart)" % rad_to_deg(a.angle_to(g.attitude)))
	for k in 600:
		g.step(1.0 / 60.0, Vector4(0, 0, 0, -1), far, Vector3.ZERO, flat)
	_check(g.position.y >= DroneFlight.CLEAR - 0.001 and (g.attitude * Vector3.UP).y > 0.9, "drone: it lands the right way up and not under the ground")
	_check(is_equal_approx(DroneFlight.rate(1.0, 480.0), 480.0) and is_equal_approx(DroneFlight.rate(-1.0, 480.0), -480.0), "drone: full stick gives the full rate")
