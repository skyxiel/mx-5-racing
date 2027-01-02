class_name GhostSelftest
extends DriveSelftestBase
## Self-test part "ghosts": laps by two drivers in different cars are saved, ranked and raced as ghosts on Vale's custom circuit.
## With `--ghost-shots=FOLDER` (needs a window) it saves pictures as well.

const LOG := "user://time_trials_selftest_ghosts.json"
const PC := "user://computer_laps_selftest_ghosts.json"
const DT := 1.0 / 60.0

var _at := 0.0                            ## [m] along the lap


func run() -> PackedStringArray:
	drive.set_physics_process(false)          # stepped here
	drive.garage._apply_garage_at_load()
	_clean()
	var course := String(Courses.TIME_TRIAL.id)
	var was := Game.settings.data.duplicate(true)
	drive.tt = TimeTrial.new(drive.timer, course, LOG)
	drive.laps.ghosts_in_test = true
	_use("")
	_lap(36.0)
	_check(Leaderboard.rows(course, LOG).size() == 1 and Leaderboard.rows(course, LOG)[0].driver == "You", "ghosts: a lap without a name is yours")
	Leaderboard.take_name("Anna")
	_check(Leaderboard.rows(course, LOG)[0].driver == "Anna", "ghosts: the first name given takes the laps from before")
	for v: float in [37.0, 35.0, 38.0, 34.0]:
		_lap(v)
	_check(_files(course) == GhostStore.KEEP, "ghosts: of 5 laps by one driver in one car the best %d are kept (%d)" % [GhostStore.KEEP, _files(course)])
	_check(absf(float(drive.laps._ref.lap_time) - drive.tt.best_lap_time) < 0.002, "ghosts: the best lap is the one to beat")
	drive.laps._update_timing_hud()
	_check(drive.laps.ghosts.size() == 1 and drive.laps.ghosts[0].lap == drive.laps._ref, "ghosts: and it drives along")
	_use("seven_stock")
	Leaderboard.take_name("Ben")
	_check(drive.laps._shown_laps().is_empty(), "ghosts: a car without a lap has no ghost of its own")
	_lap(40.0)
	_lap(33.0)
	_use("mini_club")
	_lap(39.0)
	var rows := Leaderboard.rows(course, LOG)
	_check(rows.size() == 3 and rows[0].driver == "Ben" and rows[0].car == "seven" and rows[1].car == "mini" and rows[2].driver == "Anna" and rows.all(func(r: Dictionary) -> bool: return r.ghost),
		"leaderboard: one line per driver and car, fastest first (%s)" % ", ".join(rows.map(func(r: Dictionary) -> String: return "%s %s %.2f" % [r.driver, r.car, r.time])))
	_check(Leaderboard.rows(course, LOG, "cup").size() == 1 and Leaderboard.place_of(course, LOG, rows[1].time) == [2, 3], "leaderboard: by car, and the place of a time")
	# All three at once.
	Game.settings.set_value("gameplay", "against", "three")
	drive.laps.choose_rivals()
	var us := Time.get_ticks_usec()
	_start()
	drive.laps._update_timing_hud()
	print("ghosts: triangles %s" % [drive.laps.ghosts.map(func(c: GhostCar) -> int: return (c.get_child(0) as MeshInstance3D).mesh.get_faces().size() / 3)])
	print("ghosts: making three ghosts took %.0f ms" % ((Time.get_ticks_usec() - us) / 1000.0))
	_check(drive.laps.ghosts.size() == 3 and drive.laps.rivals[0].driver == "Ben", "ghosts: the three fastest drive along")
	_go(30.0, 6.0)
	drive.laps._update_timing_hud()
	var g := drive.laps.ghosts[0]
	var ahead := drive.track.s_values[drive.track.nearest_index(g.global_position, -1)] - drive.track.s_values[drive.timer.index]
	_check(g.visible and absf(ahead - 6.0 * 10.0) < 4.0, "ghosts: after 6 s the one at 40 m/s is %.0f m ahead of a car at 30 m/s" % ahead)
	_check(drive.laps.ghosts.all(func(c: GhostCar) -> bool: return (c.get_child(0) as MeshInstance3D).mesh.get_surface_count() == 1 and c.get_child_count() == 2), "ghosts: each is one simple mesh without a shadow")
	_check(drive.laps.ghosts[0].get_child(0).mesh != drive.laps.ghosts[1].get_child(0).mesh, "ghosts: each in the shape of its own car")
	_check(drive.laps._ref_time_at(drive.track.s_values[drive.timer.index]) < drive.timer.lap_time, "ghosts: the time gap is to the fastest of them")
	us = Time.get_ticks_usec()
	for k in 200:
		drive.laps._update_ghosts(true)
	print("ghosts: moving three costs %.0f us per picture" % ((Time.get_ticks_usec() - us) / 200.0))
	await _pictures()
	# One picked from the leaderboard.
	Leaderboard.picked = {"course": course, "row": rows[2]}
	drive.laps.choose_rivals()
	drive.laps._update_timing_hud()
	_check(drive.laps.ghosts.size() == 1 and drive.laps.rivals[0].driver == "Anna", "ghosts: the lap picked on the leaderboard is raced")
	_lap(39.5)
	_check(drive.laps.rivals.size() == 1 and drive.laps.rivals[0].driver == "Anna", "ghosts: it stays the one to beat after a faster lap")
	_check(drive.laps._board_lines(20.0).size() == 2 and String(drive.laps._board_lines(20.0)[1][0]).begins_with("1st"), "ghosts: the end of a lap says who was beaten and the place (%s)" % [drive.laps._board_lines(20.0)])
	Leaderboard.picked = {}
	# A deleted lap takes its ghost with it.
	var n := _files(course)
	var laps := TimeTrial.laps(course, LOG)
	TimeTrial.delete_lap(course, laps.find(laps.filter(func(l: Dictionary) -> bool: return GhostStore.id_of(l) == rows[0].id)[0]), LOG)
	_check(_files(course) == n - 1, "ghosts: a deleted lap takes its ghost along")
	_old_file(course)
	_computer(course)
	Game.settings.data = was
	_clean()
	return _failures


## Best laps saved by earlier versions come along.
func _old_file(course: String) -> void:
	const OLD := "user://tt_reference_selftest.json"
	var best := TimeTrial.best_lap(course, LOG, "cup")
	var d := GhostStore.read(LOG, course, best)
	d.erase("selection")
	SaveStore.write(OLD, {course + "#cup": d, course: {"lap_time": 1.0, "setup_id": "base"}})
	_drop_ghosts()
	_check(not GhostStore.has(LOG, course, best), "ghosts: none left")
	GhostStore.bring_in_old(LOG, OLD)
	_check(GhostStore.has(LOG, course, best) and _files(course) == 1, "ghosts: the best lap saved by an earlier version comes along")
	_check(not GhostStore.selection_of(GhostStore.read(LOG, course, best)).is_empty(), "ghosts: and finds its car")
	SaveStore.remove(OLD)


func _computer(course: String) -> void:
	var now := TimeTrial.physics_version()
	SaveStore.write(PC, {"laps": {course + "|caterham_x-1|0.1|2": {"lap_time": 70.0, "ghost": [], "physics": now}, course + "|base|0.1|2": {"lap_time": 80.0, "physics": now},
		course + "|base|0.2|2": {"lap_time": 79.0, "physics": now}, "other|base|0.2|2": {"lap_time": 10.0, "physics": now}, course + "|base|0.0|2": {"lap_time": 60.0}}})
	var r := Leaderboard.computer(course, PC)
	_check(r.size() == 2 and r.any(func(x: Dictionary) -> bool: return x.car == "cup" and x.time == 79.0), "leaderboard: the computer's best per car (%d)" % r.size())
	_check(float(Leaderboard.ghost(course, r[0].merged({"place": 1})).lap_time) == float(r[0].time), "leaderboard: and its ghost")


func _use(preset: String) -> void:
	if preset != "":
		_check(Game.set_garage_selection(Game.garage.Preset(preset)) == "" and Game.garage.ApplyTo(drive.sim, Game.garage_selection) == "", "ghosts: takes the %s" % preset)
	drive.garage._update_tt_setup()


## To just before the line, with the clock not running.
func _start() -> void:
	drive.tt.on_reset()
	drive.tt.arm()
	_at = drive.track.length - 20.0
	_put()
	drive.timer.reset(drive.current.position)
	_go(40.0, 0.6)


func _lap(v: float) -> void:
	_start()
	_go(v, drive.track.length / v + 0.3)


func _go(v: float, seconds: float) -> void:
	for k in roundi(seconds / DT):
		_at = fposmod(_at + v * DT, drive.track.length)
		_put()
		drive.timer.step(DT, drive.current.position)
		drive.tt.observe(DT)
		drive.laps._record_trace()


func _put() -> void:
	var t := drive.track
	var i := clampi(t.s_values.bsearch(_at) - 1, 0, t.size() - 1)
	var s := VehicleState.new()
	s.position = t.points[i] + t.tangents[i] * (_at - t.s_values[i])
	s.orientation = Basis.looking_at(t.tangents[i]).get_rotation_quaternion()
	drive.current = s


func _files(course: String) -> int:
	return Array(DirAccess.get_files_at(GhostStore.folder(LOG, course))).filter(func(f: String) -> bool: return f.ends_with(".json")).size()


func _drop_ghosts() -> void:
	var home := GhostStore.folder(LOG)
	if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(home)):
		return
	for d in DirAccess.get_directories_at(home):
		for f in DirAccess.get_files_at(home + "/" + d):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(home + "/" + d + "/" + f))
		DirAccess.remove_absolute(ProjectSettings.globalize_path(home + "/" + d))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(home))


func _clean() -> void:
	_drop_ghosts()
	SaveStore.remove(LOG)
	SaveStore.remove(PC)


## The ghosts just ahead of the car, and the pages.
func _pictures() -> void:
	var to := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--ghost-shots="):
			to = a.trim_prefix("--ghost-shots=")
	if to == "":
		return
	DirAccess.make_dir_recursive_absolute(to)
	await _wait(5.0)                          # until the loading screen has faded
	drive.set_process(false)
	drive.hud.visible = false
	var cam := Camera3D.new()
	cam.fov = 60.0
	drive.add_child(cam)
	cam.make_current()
	var me: Vector3 = GhostCar.at(drive.laps.ghosts[2].lap.ghost, float(drive.laps.ghosts[2].lap.lap_time) * 0.29)[0]
	for k in 3:                               # closer together than they really were
		drive.laps.ghosts[k].pose(float(drive.laps.ghosts[k].lap.lap_time) * (0.30 + 0.0016 * (3 - k)), drive.laps._lift, me)
	var last := drive.laps.ghosts[2].global_transform
	cam.look_at_from_position(last * Vector3(1.6, 2.2, 9.0), last * Vector3(-0.3, 0.6, -8.0))
	await _save(to + "/ghosts.png")
	for p: Array in [["leaderboard", LeaderboardScreen.new(drive.tt.course_id, LOG)], ["time-trial", SessionScreen.new("time_trial")]]:
		var d: Node = Game.drive
		Game.drive = null                     # as from the main menu
		Game.push_screen(p[1])
		await _wait(1.5)
		await _save("%s/%s.png" % [to, p[0]])
		Game.pop_screen()
		Game.drive = d
	Game.open_pause()
	await _wait(1.0)
	await _save(to + "/pause.png")
	Game.close_pause()
	cam.queue_free()


func _save(file: String) -> void:
	for k in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(file)
