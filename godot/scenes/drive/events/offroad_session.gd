class_name OffroadSession
extends EventSession
## An off-road challenge (ADR-210): one run over a stretch of the test ground. Time, plus seconds for every hard knock, and for the water lost
## when a tub is on board. Afterwards comes a report of what the suspension did, next to the run before; the car may be changed in between.

const BACK_M := 2.4                ## [m] car centre behind the line at the start
const ROOF_S := 1.5                ## lying on its roof or side this long ends the run

enum { READY, RUNNING, DONE }

var state := READY
var clock := 0.0
var gone := -BACK_M                ## [m] past the start line along the road
var length_m := 0.0
var start_m := 0.0
var rules: Dictionary
var tub := false
var runs_path := SuspensionRuns.PATH
var report: Dictionary = {}
var before: Dictionary = {}        ## the run before this one, {} = none
var _i := -1
var _s := 0.0
var _knocks := 0
var _roof := 0.0
var _panel: EventPanel
var _bars: SuspensionPanel


func uses_time_trial() -> bool:
	return false


func make_timer() -> LapTimer:
	return NoLapTimer.new(drive.track)


func car_may_change() -> bool:
	return true


func ready_to_drive() -> void:
	rules = MotorEvents.data().offroad
	var stretch: Dictionary = drive.track.meta.offroad[ev.stretch]
	start_m = float(stretch.start_m)
	length_m = float(stretch.length_m)
	tub = bool(ev.get("tub", false))
	_panel = EventPanel.new()
	drive.hud.add_top_widget(_panel)
	drive.hud.own_clock = true
	_bars = SuspensionPanel.new()
	drive.hud._root.add_child(_bars)
	_bars.grow_vertical = Control.GROW_DIRECTION_BOTH
	_bars.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT, Control.PRESET_MODE_MINSIZE, 16)
	_line(start_m, "START")
	_line(start_m + length_m, "FINISH")


func start() -> void:
	super.start()
	_to_start()


func _to_start() -> void:
	state = READY
	clock = 0.0
	gone = -BACK_M
	_knocks = 0
	_roof = 0.0
	var at := _at(start_m - BACK_M)
	drive.spawner._place(at[0], at[1])
	drive.sim.StopSuspensionLog()
	_i = drive.track.nearest_index(drive.current.position)
	_s = drive.track.s_at(drive.current.position, _i)
	drive.timer.index = _i
	drive.hud.show_message("Go when you are ready. The clock starts at the line", 4.0)


## [point, direction] of the road's middle at s.
func _at(s: float) -> Array:
	var t := drive.track
	var i := drive._index_at_s(fposmod(s, t.length))
	return [t.points[i] + t.tangents[i] * (fposmod(s, t.length) - t.s_values[i]), t.tangents[i]]


func step(dt: float) -> void:
	super.step(dt)
	var t := drive.track
	var p := drive.current.position
	_i = t.nearest_index(p, _i, 12)
	drive.timer.index = _i                     # the drawn wheels and the grass check look from here
	var s := t.s_at(p, _i)
	gone += wrapf(s - _s, -0.5 * t.length, 0.5 * t.length)
	_s = s
	if over:
		return
	if state == READY and gone >= 0.0:
		state = RUNNING
		drive.sim.StartSuspensionLog(tub)
	if state != RUNNING:
		return
	clock += dt
	if drive.sim.Knocks != _knocks:
		_knocks = drive.sim.Knocks
		drive.hud.show_message("Hard knock: +%d seconds" % int(rules.knock_s), 1.2)
		if drive.sound != null:
			drive.sound.Beep(220.0, 0.12)
	_roof = _roof + dt if Basis(drive.current.orientation).y.y < 0.35 else 0.0
	if _roof > ROOF_S:
		_to_start()
		drive.hud.show_message("The car rolled over. Back to the start", 4.0)
	elif gone >= length_m:
		_finished()


func _finished() -> void:
	state = DONE
	drive.sim.StopSuspensionLog()
	report = drive.sim.SuspensionReport()
	var old := SuspensionRuns.all(ev.id, runs_path)
	before = old[-1] if not old.is_empty() else {}
	SuspensionRuns.add(ev.id, {"score": score(), "time": snappedf(clock, 0.001), "setup": Game.setup_name(), "car": Game.car_key_of(Game.garage_selection),
		"weather": drive.weather.id if drive.weather != null else "dry", "date": Time.get_datetime_string_from_system(), "report": report}, runs_path)
	end()
	drive.hud.show_message(Ui.time(score()), 4.0)


## A reset begins the run again; nothing is lost by it.
func recover() -> bool:
	if not over:
		_to_start()
	return true


func timing() -> bool:
	return state == RUNNING


func penalty() -> float:
	return _knocks * float(rules.knock_s) + (float(drive.sim.WaterLost) * float(rules.litre_s) if tub else 0.0)


func score() -> float:
	return snappedf(clock + penalty(), 0.001) if state == DONE else -1.0


## Times for gold, silver and bronze in this kind of car: a scripted driver's in the standard car, with something added.
func targets() -> Array:
	var par := float(ev.get("par_s", {}).get(Game.car_key_of(Game.garage_selection), 0.0))
	if par <= 0.0:
		return []
	par *= float(rules.wet.get(String(drive.weather.id) if drive.weather != null else "dry", 1.0))
	return ["Gold", "Silver", "Bronze"].map(func(m: String) -> Array: return [m, snappedf(par * float(rules.medals[m]), 0.01)])


func _try_result() -> void:
	drive.hud.show_message("", 0.0)
	finish(targets(), String(Game.settings.get_value("race", "level")))


func finish_rows(table: Array, level: String, lower := true) -> void:
	for r: Dictionary in table:                 # targets are not people with cars
		if not r.player:
			r.car = ""
	super.finish_rows(table, level, lower)


func result_lines() -> Array:
	var out := ["Driven in %s" % Ui.time(clock)]
	out.append("No hard knocks" if _knocks == 0 else "%d hard knock%s   +%d s" % [_knocks, "" if _knocks == 1 else "s", roundi(_knocks * float(rules.knock_s))])
	if tub:
		out.append("%.1f litres of %d lost   +%.1f s" % [drive.sim.WaterLost, int(drive.sim.WaterLeft + drive.sim.WaterLost), drive.sim.WaterLost * float(rules.litre_s)])
	return out


## The report goes along with the result, for the result screen.
func add_to(r: Dictionary) -> void:
	r["report"] = report
	r["before"] = before


func draw(_alpha: float, delta: float) -> void:
	_bars.show_it(drive.sim.SuspensionTravelNow(), delta)
	var line := "The clock starts at the line"
	if state != READY:
		line = "%d m to go" % roundi(maxf(length_m - gone, 0.0)) if state == RUNNING else "Finished"
		line += "   %d knock%s" % [_knocks, "" if _knocks == 1 else "s"]
		if tub:
			line += "   water %.1f l" % drive.sim.WaterLeft
	elif tub:
		line += "   full tub on board"
	_panel.show_it("%.2f" % clock, line)


## White line across the road, and a board on the left bank.
func _line(s: float, words: String) -> void:
	var t := drive.track
	var i := drive._index_at_s(fposmod(s, t.length))
	var n := t.size()
	var st := CircuitDressing._start()
	for k in 8:
		var a := t.half_width_left[i] * (k / 4.0 - 1.0)
		var b := t.half_width_left[i] * ((k + 1) / 4.0 - 1.0)
		var up := Vector3.UP * (TrackBuilder.ROAD_Y + 0.012)
		CircuitDressing._quad(st, [t.at(i, a) + up, t.at(i, b) + up, t.at((i + 1) % n, b) + up, t.at((i + 1) % n, a) + up], Vector3.UP, Color(0.94, 0.94, 0.93))
	var line := MeshInstance3D.new()
	line.mesh = st.commit()
	line.material_override = TrackBuilder._road_material()
	line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(line)
	var f := t.tangents[i]
	var where := Transform3D(Basis(Vector3.UP, atan2(-f.x, -f.z)), t.at(i, t.half_width_left[i] + 3.4) + Vector3.UP * OffroadDressing.TOP)
	var board := TrackMesh.new()
	board.box(Vector3(2.5, 0.8, 0.06), Vector3(0, 1.25, 0), Color(0.12, 0.14, 0.17), true)
	for x: float in [-1.0, 1.0]:
		board.box(Vector3(0.08, 1.4, 0.08), Vector3(x, 0.6, -0.07), Color(0.3, 0.3, 0.32))
	TrackMesh.scatter(self, board.mesh(), [[where, Color.WHITE]], 300.0, false)
	TrackMesh.text(self, words, where * Transform3D(Basis(), Vector3(0, 1.25, 0.04)), 0.5, Color.WHITE)
