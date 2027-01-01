class_name CoachSession
extends Node
## The driving line, the next corner on the display and the driving tips (ADR-180). Runs wherever a road is driven for time:
## circuits, races, stages, the touge pass and the Vale time trial. What is right for the car comes from DrivingLine (C#);
## this puts it into words, remembers the best time through every corner, and brings the car back to a corner to practise it.

const LineScript := preload("res://godot/scripts/race/DrivingLine.cs")
const BESTS := "user://corner_bests.json"
const LINES := [["full", "Whole line"], ["brakes", "Braking only"], ["off", "Off"]]
## [id, title, throttle, lift, brake]
const COLOURS := [["lights", "Green, amber, red", Color(0.10, 0.78, 0.30), Color(1.0, 0.72, 0.10), Color(0.95, 0.13, 0.10)],
	["blue", "Blue, white, orange", Color(0.13, 0.50, 1.0), Color(0.95, 0.95, 0.95), Color(1.0, 0.45, 0.0)]]
const NAME_M := 90.0           ## [m] a named corner of the track file this close to a slowest point gives it its name
const LEAD_S := 4.0            ## [s] before the brakes that practising a corner begins
const WORTH_S := 0.06          ## [s] less than this to find at a corner is nothing to talk about

var drive: DriveScene
var line: MeshInstance3D = null
var panel: CoachPanel = null
var corners: Array = []              ## DrivingLine.Corners with "name"
var last: Dictionary = {}            ## corner number -> DrivingLine.Result of the last time through, with "clock" (session time)
var bests: Dictionary = {}           ## corner name -> best time through it in this car [s]
var bests_path := BESTS
var practising := -1                 ## corner being practised
var tries: Array = []                ## times through it since practice began
var in_test := false
var _key := ""
var _clock := 0.0
var _wait := 0.0
var _dirty := false


func _init(scene: DriveScene) -> void:
	drive = scene
	name = "CoachSession"


## The line makes sense here: a road with one right way round, and a car to measure.
static func fits(scene: DriveScene) -> bool:
	if scene.sim == null or scene.drift != null:
		return false
	if scene.event != null and not scene.event.uses_time_trial():
		return false
	return scene.vale == null or scene._mode in ["time_trial", "rally"] or (scene._mode == "drive" and scene.tt != null)


## When everything else of the drive is ready. The racing line itself may take another second, beside the game.
func begin() -> void:
	if not fits(drive) or (drive._selftest and not in_test):
		return
	line = LineScript.new()
	line.name = "DrivingLine"
	drive.add_child(line)
	var csv: String = drive.course.csv if drive.vale != null else drive._circuit.csv
	line.Begin(drive.sim, csv, drive.track.finish_s if not drive.track.closed else -1.0, TrackBuilder.ROAD_Y, drive.vale)
	panel = CoachPanel.new()
	drive.hud._root.add_child(panel)
	settings_changed()


func active() -> bool:
	return line != null and line.Ready and not corners.is_empty()


func line_shown() -> bool:
	return line != null and line.Mode > 0


func settings_changed() -> void:
	if line == null:
		return
	line.Mode = {"full": 1, "brakes": 2}.get(String(Game.settings.get_value("gameplay", "driving_line")), 0)
	for c: Array in COLOURS:
		if c[0] == String(Game.settings.get_value("gameplay", "line_colours")):
			line.SetColours(c[2], c[3], c[4])


func cycle_line() -> void:
	if line == null:
		Game.toast("No driving line here")
		return
	var ids: Array = LINES.map(func(l: Array) -> String: return l[0])
	var k := (ids.find(String(Game.settings.get_value("gameplay", "driving_line"))) + 1) % ids.size()
	Game.settings.set_value("gameplay", "driving_line", ids[k])
	Game.settings_changed.emit()
	Game.toast("Driving line: " + String(LINES[k][1]).to_lower())


## The car was put down somewhere.
func moved() -> void:
	if line != null:
		line.Moved()


## Every physics tick.
func step(delta: float) -> void:
	if line == null:
		return
	_clock += delta
	_wait -= delta
	if _wait <= 0.0:
		_wait = 0.5
		if line.Refresh():
			_new_corners()
	if drive.on_foot.active or (drive.race != null and drive.race.auto):
		return
	if line.Record(drive.current.position, _clock, drive.current.speed, drive._controls.throttle, drive._controls.brake):
		_corner_done(line.Result())


## The line is there, or the car is another one.
func _new_corners() -> void:
	_save()
	corners = named(line.Corners(), drive.track.meta.get("corners", []), drive.track.length if drive.track.closed else INF)
	last = {}
	var key := "%s#%s" % [drive.tt.course_id if drive.tt != null else drive.circuit, TimeTrial.car_of(String(Game.garage_info.get("setup_id", "base")))]
	if key != _key:
		practising = -1
	_key = key
	bests = (SaveStore.read(bests_path).get(_key, {}) as Dictionary).duplicate()


## Gives every corner its name from the track file, or a number. Two corners never share one name.
static func named(rows: Array, names: Array, length: float) -> Array:
	var out: Array = []
	for r: Dictionary in rows:
		out.append(r.merged({"name": ""}))
	for n: Dictionary in names:
		if String(n.name).contains("Straight"):
			continue
		var best := -1
		var least := NAME_M
		for k in out.size():
			var d := absf(float(out[k].apex) - float(n.s_m))
			d = minf(d, length - d)
			if d < least and out[k].name == "" and (String(n.get("dir", "")) == "left") == (int(out[k].side) > 0):
				least = d
				best = k
		if best >= 0:
			out[best].name = String(n.name)
	for k in out.size():
		if out[k].name == "":
			out[k].name = "Corner %d" % (k + 1)
	return out


func _corner_done(r: Dictionary) -> void:
	if int(r.corner) >= corners.size():
		return
	var c: Dictionary = corners[r.corner]
	r["clock"] = _clock
	var before := float(bests.get(c.name, INF))
	r["best"] = before
	r["record"] = float(r.wide) < 1.0 and float(r.time) < before - 0.0005
	last[int(r.corner)] = r
	if r.record and not (drive.race != null or drive.pit.in_lane):   # a tow or a push from another car is not your corner
		bests[c.name] = snappedf(float(r.time), 0.001)
		_dirty = true
	if int(r.corner) == practising:
		tries.append(float(r.time))
		drive.hud.show_message(practice_text(tries), 6.0, 30)
	if drive.race == null and bool(Game.settings.get_value("gameplay", "tips")):
		panel.show_tip(String(c.name), tip(r), float(r.lost), bool(r.record) and before < INF)


static func practice_text(times: Array) -> String:
	var best: float = times.min()
	var now: float = times.back()
	var text := "Try %d: %.2f s" % [times.size(), now]
	if times.size() > 1:
		text += ", your quickest so far" if now <= best else ", %.2f s off your best" % (now - best)
	return text + "\n%s goes back and tries again" % PadDevice.prompt(&"restart_lap")


## One sentence about a corner: what cost the most, and what to do about it.
static func tip(r: Dictionary) -> String:
	var a := float(r.amount)
	var m := "%d m" % maxi(roundi(a / 5.0) * 5, 5)
	match String(r.fault):
		"Wide":
			return "You ran off the road. Slow down a little earlier, and wait with the throttle until the car points the right way."
		"BrakedLate":
			return "You braked about %s too late, so the car could not reach the inside. Brake sooner and you come out faster." % m
		"BrakedEarly":
			return "You can brake about %s later here." % m
		"SlowMiddle":
			return "You can carry %s more through the middle. Let go of the brake more gently as you turn in." % speed_text(a)
		"MissedInside":
			return "You were %.1f m away from the inside. Look at the inside kerb before you turn in." % a
		"LateThrottle":
			return "You can be on the throttle about %s sooner. Squeeze it on as you straighten the wheel." % m
		"Coasted":
			return "You rolled for %s with no pedal pressed. Stay on the throttle until it is time to brake." % m
	return "Well driven." if float(r.lost) < WORTH_S else "No clear mistake. Use all the road on the way out."


static func speed_text(ms: float) -> String:
	return ("%d mph" if Game.settings.mph() else "%d km/h") % maxi(roundi(Game.settings.speed_value(ms)), 1)


## Once per picture.
func draw(delta: float) -> void:
	if line == null:
		return
	var show := not drive.on_foot.active and not (drive.race != null and drive.race.auto) and (drive.rally == null or drive.rally.timer.state != StageTimer.State.FINISHED)
	if drive.vale != null and drive._mode == "drive":
		show = show and drive.tt.armed           # free driving: only once the time trial has been begun
	if show:
		line.Draw(drive.display_state.position, drive.display_state.speed, delta)
	else:
		line.visible = false
	panel.visible = show and active() and drive.race == null and drive.hud._hud("coach")
	if not panel.visible:
		return
	panel.place_under(drive.hud._timing)
	var n: Vector3 = line.Next(drive.display_state.position)
	if int(n.x) < 0 or int(n.x) >= corners.size():
		panel.show_next({}, 0.0, 0.0, "")
	else:
		var c: Dictionary = corners[int(n.x)]
		panel.show_next(c, n.y, n.z, "%s, %s" % [RaceResults.ordinal(int(c.gear)) + " gear", speed_text(float(c.speed))])


# ------------------------------------------------------------------- the review --

## Corners of the last time round with the most time to find, the worst first: [[corner number, result], ...].
func worst(since := -INF) -> Array:
	var out: Array = []
	for k: int in last:
		if float(last[k].clock) > since and float(last[k].lost) > WORTH_S:
			out.append([k, last[k]])
	out.sort_custom(func(a: Array, b: Array) -> bool: return float(a[1].lost) > float(b[1].lost))
	return out


## For the panel at the end of a lap: where the most time is.
func lap_lines(lap_time: float) -> Array:
	_save()
	if not active() or not bool(Game.settings.get_value("gameplay", "tips")):
		return []
	var w := worst(_clock - lap_time)
	if w.is_empty():
		return []
	return [["Most time to find: %s (%.1f s)" % [corners[w[0][0]].name, float(w[0][1].lost)], 18, Ui.ACCENT]]


## The best time through every corner put together, or -1 while one is missing. Closed circuits only: there the corners add up to a lap.
func ideal_lap() -> float:
	if not drive.track.closed:
		return -1.0
	var t := 0.0
	for c: Dictionary in corners:
		if not bests.has(c.name):
			return -1.0
		t += float(bests[c.name])
	return t


func can_practise() -> bool:
	return active() and drive.track.closed and drive.race == null and drive.event == null


## Rolls up to a corner again and again: the restart button comes back here until practice is stopped.
func practise(corner: int) -> void:
	if not can_practise() or corner < 0 or corner >= corners.size():
		return
	if corner != practising:
		tries = []
	practising = corner
	drive.spawner._place(drive.track.points[0], drive.track.tangents[0], false)     # ends a lap in progress, as any reset does
	line.RollUpTo(corner, LEAD_S)
	drive.current = VehicleState.new()
	drive.sim.FillState(drive.current)
	drive.previous = drive.current.copy()
	drive.display_state = drive.current
	drive.timer.reset(drive.current.position)
	if drive.tt != null and drive.vale != null:
		drive.tt.arm()
	drive.hud.show_message("Practise %s" % corners[corner].name, 2.0)


func stop_practice() -> void:
	practising = -1
	drive.spawner.restart_lap()


func _save() -> void:
	if not _dirty or _key == "":
		return
	_dirty = false
	var d := SaveStore.read(bests_path)
	d[_key] = bests
	SaveStore.write(bests_path, d, "")


func _exit_tree() -> void:
	_save()
