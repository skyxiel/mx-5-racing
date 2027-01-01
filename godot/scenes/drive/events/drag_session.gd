class_name DragSession
extends EventSession
## Drag racing on Vale's Long Mile: eight drivers, three knock-out rounds, two cars at a time from a standing start.
## The other cars are real cars of the player's kind, driven by DragDriver. Every driver's run is driven once while loading, and
## those times decide the pairs the player does not see.

const LINE_M := 0.3                ## [m] the car may roll before it has left the start
const STAGE_S := 3.0               ## [s] on the line before the first amber
const NEXT_ROUND_S := 7.0
const NAMES := ["Quarter-final", "Semi-final", "Final"]

enum { STAGED, RUNNING, DONE }

var rules: Dictionary
var length := 402.336
var state := STAGED
var round_no := 0
var clock := 0.0                   ## [s] from green, negative before it
var mine := {}                     ## the run going on: {react, sixty, half, et, trap, foul}
var theirs := {}
var runs: Array = []               ## finished rounds: [text]
var best_et := -1.0
var out_at := -1                   ## the round the player lost, 3 = won the event
var field: Array = []              ## [{name, skill, react, et, sixty, out}], the seven others
var rival: Dictionary = {}
var other: Node                    ## the other car's SimVehicleAdapter
var other_state: VehicleState
var other_was: VehicleState
var driver := DragDriver.new()
var _car: Mx5Car
var _sound: RivalSound
var _rng := RandomNumberGenerator.new()
var _pool: Array = []
var _origin: Vector3
var _ahead: Vector3
var _left: Vector3
var _next := 0.0
var _panel: EventPanel
var _lamps: Array = []
var _react := 0.3                  ## the other driver's, this round
var _shown_lamps := -1


func uses_time_trial() -> bool:
	return false


func make_timer() -> LapTimer:
	return NoLapTimer.new(drive.track)


func ready_to_drive() -> void:
	rules = MotorEvents.data().drag
	length = float(ev.length_m)
	var a := Vector3(-float(rules.start_xy[1]), 0.0, -float(rules.start_xy[0]))
	var b := Vector3(-float(rules.end_xy[1]), 0.0, -float(rules.end_xy[0]))
	_ahead = (b - a).normalized()
	_left = Vector3.UP.cross(_ahead)
	_origin = a
	_panel = EventPanel.new()
	drive.hud.add_top_widget(_panel)
	drive.hud.own_clock = true
	_build()
	_add_other()
	_make_field()


## A point of the strip: metres from the start line and metres to the left of its middle.
func world(s: float, left := 0.0, up := 0.0) -> Vector3:
	var w := _origin + _ahead * s + _left * left
	w.y = drive.sim.FieldHeightAt(w) + up
	return w


func along(p: Vector3) -> float:
	return (p - _origin).dot(_ahead)


func _yaw() -> float:
	return atan2(-_ahead.x, -_ahead.z)


## The nose stands on the line.
func _back() -> float:
	return float(drive.sim.BodyHalf()[0])


func _add_other() -> void:
	other = drive.SimAdapter.new()
	other.Substeps = RaceSession.RaceGridScript.RivalSteps()
	add_child(other)
	other.Setup()
	if drive.weather != null:
		var w := Conditions.row(drive.weather.id)
		other.SetWeather(drive.weather.start_wet, w.air_c, "off")
	other.UseHeightfield(drive.vale.GroundJson)
	if Game.garage_ok:
		var err: String = Game.garage.ApplyTo(other, Game.garage_selection)
		if err != "":
			push_error("Drag rival's car: " + err)
	var look := Game.car_look()
	var parts: Dictionary = look.get("parts", {})
	other.SetTyres(String(parts.get("tyre", "")), String(parts.get("tyre_rear", "")))
	look["paint"] = RaceSession.PAINTS[1]
	_car = drive.CarScene.instantiate()
	add_child(_car)
	_car.set_look(look)
	_car.configure_from_sim(other)
	RaceSession._lighten(_car)
	_sound = RivalSound.new()
	_sound.open_exhaust = drive.open_exhaust(look)
	_sound.engine = drive.engine_kind(look)
	_car.add_child(_sound)


func _place_other() -> void:
	other.FitNewTyres()
	other.ResetCar(world(-_back(), -float(rules.lane_m)), _yaw())
	other_state = VehicleState.new()
	other.FillState(other_state)
	other_was = other_state
	driver.restart(other_state)


func _step_other(dt: float, go: bool, finished: bool) -> void:
	var shift := 0
	if go:
		shift = driver.drive(other_state, other, (other_state.position - _origin).dot(_left) + float(rules.lane_m), _ahead, dt, finished)
	other.StepTick(driver.controls() if go else driver.wait_controls(other_state, other), shift)
	other_was = other_state
	other_state = VehicleState.new()
	other.FillState(other_state)


## Who takes part, how good they are, and what each one's run takes: driven here, without the picture.
func _make_field() -> void:
	field = []
	_rng.seed = int(extra.get("seed", hash(String(ev.id))))
	var level: Dictionary = rules.levels.get(String(Game.settings.get_value("race", "level")), rules.levels.medium)
	var who := MotorEvents.rivals(ev, extra)
	var dt := 1.0 / Engine.physics_ticks_per_second
	for k in 7:
		var r: Array = who[k % who.size()]
		var talent := float(r[1])
		driver.skill = clampf(float(level.skill) + talent * float(rules.skill_spread), 0.0, 1.0)
		_place_other()
		for n in 480:
			_step_other(dt, false, false)
		var s0 := along(other_state.position)
		var t := 0.0
		var left_at := -1.0
		var sixty := 0.0
		while along(other_state.position) - s0 < length and t < 40.0:
			_step_other(dt, true, false)
			t += dt
			var gone := along(other_state.position) - s0
			if left_at < 0.0 and gone > LINE_M:
				left_at = t
			if sixty == 0.0 and gone > float(rules.sixty_m):
				sixty = t - left_at
		field.append({"name": r[0], "skill": driver.skill, "react": float(level.react_s) - talent * float(rules.react_spread_s), "et": t - left_at, "leave": left_at, "sixty": sixty, "out": -1})


# ---------------------------------------------------------------- the rounds --

func start() -> void:
	super.start()
	round_no = 0
	runs = []
	best_et = -1.0
	out_at = -1
	_rng.seed = int(extra.get("seed", hash(String(ev.id)))) + 1
	for f: Dictionary in field:
		f.out = -1
	# The quickest are kept apart: the player meets a slower half first.
	_pool = field.duplicate()
	_pool.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.et + a.react > b.et + b.react)
	_line_up()


## The player's next opponent; the other pairs of this round are decided on paper.
func _line_up() -> void:
	rival = _pool.pop_front()
	_paper_round()
	driver.skill = rival.skill
	_react = _reaction(rival)
	drive.spawner._place_yaw(world(-_back(), float(rules.lane_m)), _yaw())
	_place_other()
	state = STAGED
	clock = -(STAGE_S + 3.0 * float(rules.amber_s) + _rng.randf_range(0.0, 0.6))
	mine = {"react": 0.0, "sixty": 0.0, "half": 0.0, "et": -1.0, "trap": 0.0, "foul": "", "from": along(drive.current.position), "left": -1.0}
	theirs = {"react": 0.0, "et": -1.0, "from": along(other_state.position), "left": -1.0}
	_next = 0.0
	drive.hud.show_message("%s against %s" % [NAMES[round_no], rival.name], 2.5)


func _reaction(f: Dictionary) -> float:
	return maxf(float(f.react) + _rng.randf_range(-1.0, 1.0) * float(rules.react_luck_s), 0.02)


func _paper_round() -> void:
	var through := []
	while _pool.size() >= 2:
		var a: Dictionary = _pool.pop_front()
		var b: Dictionary = _pool.pop_back()
		var a_wins := _reaction(a) + float(a.leave) + float(a.et) < _reaction(b) + float(b.leave) + float(b.et)
		(b if a_wins else a).out = round_no
		through.append(a if a_wins else b)
	through.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.et + a.react > b.et + b.react)
	_pool = through


## With brake and throttle together the clutch is held for the player, so the revs can rise.
func hold_car(c: VehicleControls) -> void:
	if state == STAGED and c.brake > 0.3:
		c.clutch = 1.0
	elif state == STAGED and c.throttle < 0.05:
		c.brake = 1.0                   # nobody rolls off the line by accident


func step(dt: float) -> void:
	super.step(dt)
	if _next > 0.0:
		_next -= dt
		if _next <= 0.0:
			_line_up()
			return
	clock += dt
	_step_other(dt, clock >= _react, theirs.et >= 0.0)
	_lights()
	if state == STAGED or state == RUNNING:
		_watch(mine, along(drive.current.position), drive.current.speed)
		_watch(theirs, along(other_state.position), other_state.speed)
		if state == STAGED and clock >= 0.0:
			state = RUNNING
		if state == RUNNING and (drive.current.position - _origin).dot(_left) < 0.0 and mine.et < 0.0:
			mine.foul = "crossed into the other lane"
		if mine.foul != "" or (mine.et >= 0.0 and theirs.et >= 0.0) or clock > 60.0:
			_round_over()
		elif theirs.et >= 0.0 and clock > float(theirs.done) + 12.0:
			_round_over()


## One car's times, from its place on the strip.
func _watch(run: Dictionary, s: float, speed: float) -> void:
	var gone := s - float(run.from)
	if run.left < 0.0:
		if gone > LINE_M:
			run.left = clock
			run.react = clock
			if clock < 0.0 and run.has("foul"):
				run.foul = "red light, %.3f s too early" % -clock
		return
	var t := clock - float(run.left)
	if run.has("sixty") and run.sixty == 0.0 and gone >= float(rules.sixty_m):
		run.sixty = t
	if run.has("half") and run.half == 0.0 and gone >= length * 0.5:
		run.half = t
	if run.et < 0.0 and gone >= length:
		run.et = t
		run.done = clock
		run["trap"] = speed


func _round_over() -> void:
	state = DONE
	var won: bool = mine.foul == "" and mine.et >= 0.0 and (theirs.et < 0.0 or float(mine.done) <= float(theirs.done))
	if mine.foul == "" and mine.et >= 0.0 and (best_et < 0.0 or mine.et < best_et):
		best_et = snappedf(mine.et, 0.001)
	var text := "%s: %s %s" % [NAMES[round_no], "beat" if won else "lost to", rival.name]
	runs.append("%s   %s" % [text, mine.foul if mine.foul != "" else ("no time" if mine.et < 0.0 else "%.3f s" % mine.et)])
	var lines := [["You win" if won else "%s wins" % rival.name, 34, Ui.BEST if won else Ui.TEXT]]
	if mine.foul != "":
		lines.append([String(mine.foul).capitalize() if not String(mine.foul).begins_with("red") else "Red light: you left too early", 20, Ui.BAD])
	elif mine.et >= 0.0:
		lines.append(["%.3f s at %d %s" % [mine.et, roundi(Game.settings.speed_value(mine.trap)), Game.settings.speed_unit()], 26, Ui.TEXT])
		lines.append(["Reaction %.3f   60 ft %.3f   halfway %.3f" % [mine.react, mine.sixty, mine.half], 17, Ui.DIM])
	if theirs.et >= 0.0:
		lines.append(["%s: %.3f s, reaction %.3f" % [rival.name, theirs.et, theirs.react], 17, Ui.DIM])
	drive.hud.show_lap_panel(lines, 6.0)
	if won:
		rival.out = round_no
		round_no += 1
		if round_no >= NAMES.size():
			out_at = NAMES.size()
			end()
		else:
			_next = NEXT_ROUND_S
	else:
		out_at = round_no
		_pool.append(rival)                # goes on in the player's place
		_play_out()
		end()


## The rounds after the player is out.
func _play_out() -> void:
	round_no += 1
	while _pool.size() >= 2:
		_paper_round()
		round_no += 1


func recover() -> bool:
	if state != DONE and clock > -STAGE_S:
		mine.foul = "gave up"
		_round_over()
	return true


func moved() -> void:
	drive.sim.FitNewTyres()


func score() -> float:
	return best_et


func reference() -> float:
	return -1.0


## Order: the winner, the beaten finalist, then by the round lost and the quicker time.
func finish(_others: Array, level: String, _lower := true) -> void:
	var rows := [MotorEvents._row("You", true, Game.car_title(Game.garage_selection), best_et)]
	rows[0]["out"] = out_at
	for f: Dictionary in field:
		var r := MotorEvents._row(String(f.name), false, Game.car_title(Game.garage_selection), snappedf(float(f.et), 0.001))
		r["out"] = f.out if f.out >= 0 else NAMES.size()
		rows.append(r)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.out > b.out if a.out != b.out else (a.valid and (not b.valid or a.score < b.score)))
	finish_rows(rows, level)


func result_lines() -> Array:
	return runs


# ---------------------------------------------------------------- what is shown --

func _build() -> void:
	var lane := float(rules.lane_m)
	var basis_ := Basis(-_left, Vector3.UP, -_ahead).orthonormalized()
	var white := StandardMaterial3D.new()
	white.albedo_color = Color(0.95, 0.95, 0.95)
	for s: float in [0.0, length]:
		_bar(white, Vector3(4.0 * lane, 0.02, 0.4), Transform3D(basis_, world(s, 0.0, 0.03)))
	var cones := []
	for s: float in [0.0, float(rules.sixty_m), length * 0.5, length]:
		for side: float in [2.0 * lane + 0.4, -2.0 * lane - 0.4]:
			cones.append([Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 1.4), world(s, side)), Color.WHITE])
	var s := 12.0
	while s < length:                      # the lanes are kept apart by low marks, not by a wall
		cones.append([Transform3D(Basis.IDENTITY.scaled(Vector3(0.6, 0.35, 0.6)), world(s, 0.0)), Color.WHITE])
		s += 24.0
	TrackMesh.scatter(self, PitDressing.cone_mesh(), cones, 260.0)
	var sign_ := TrackMesh.new()
	sign_.box(Vector3(2.6, 0.8, 0.06), Vector3(0, 1.5, 0), Color(0.12, 0.14, 0.17))
	sign_.box(Vector3(0.08, 1.1, 0.08), Vector3(-1.1, 0.55, 0), Color(0.3, 0.3, 0.32))
	sign_.box(Vector3(0.08, 1.1, 0.08), Vector3(1.1, 0.55, 0), Color(0.3, 0.3, 0.32))
	var where := Transform3D(basis_, world(length, -2.0 * lane - 2.4))
	TrackMesh.scatter(self, sign_.mesh(), [[where, Color.WHITE]], 700.0)
	TrackMesh.text(self, "FINISH", where * Transform3D(Basis.IDENTITY, Vector3(0, 1.5, 0.04)), 0.5, Color.WHITE)
	# The tree: a post between the lanes with three ambers, green and red for each side.
	var tree := Transform3D(basis_, world(9.0))
	var post := StandardMaterial3D.new()
	post.albedo_color = Color(0.10, 0.11, 0.12)
	_bar(post, Vector3(0.12, 2.3, 0.12), tree * Transform3D(Basis.IDENTITY, Vector3(0, 1.15, 0)))
	_bar(post, Vector3(0.62, 1.5, 0.08), tree * Transform3D(Basis.IDENTITY, Vector3(0, 1.6, 0)))
	var ball := SphereMesh.new()
	ball.radius = 0.11
	ball.height = 0.22
	ball.radial_segments = 12
	ball.rings = 6
	for k in 5:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_lamps.append(m)
		for x: float in [-0.17, 0.17]:
			var l := MeshInstance3D.new()
			l.mesh = ball
			l.material_override = m
			l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			l.transform = tree * Transform3D(Basis.IDENTITY, Vector3(x, 2.2 - 0.29 * k, 0.06))
			add_child(l)


func _bar(mat: Material, size: Vector3, where: Transform3D) -> void:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	m.mesh = b
	m.material_override = mat
	m.transform = where
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)


## 0 = dark, 1..3 = that amber, 4 = green, 5 = red.
func lamp() -> int:
	if mine.foul != "" and String(mine.foul).begins_with("red"):
		return 5
	if clock >= 0.0:
		return 4
	return maxi(3 - floori(-clock / float(rules.amber_s)), 0) if clock > -3.0 * float(rules.amber_s) else 0


func _lights() -> void:
	var on := lamp()
	if on == _shown_lamps:
		return
	_shown_lamps = on
	const LIT := [Color(1.0, 0.72, 0.1), Color(1.0, 0.72, 0.1), Color(1.0, 0.72, 0.1), Color(0.15, 1.0, 0.3), Color(1.0, 0.12, 0.08)]
	for k in 5:
		_lamps[k].albedo_color = LIT[k] if k == on - 1 else LIT[k] * Color(0.16, 0.16, 0.16)
	if drive.sound != null and on > 0:
		drive.sound.Beep(1320.0 if on == 4 else (330.0 if on == 5 else 660.0), 0.35 if on >= 4 else 0.12)
	if on == 4:
		drive.hud.show_message("GO", 0.8, 110)
	elif on in [1, 2, 3]:
		drive.hud.show_message("●  ".repeat(on).strip_edges(), 0.6, 60)


func draw(alpha: float, _delta: float) -> void:
	var st := VehicleState.interpolate(other_was, other_state, alpha)
	_car.apply_state(st)
	_car.set_brake(driver.controls().brake)
	_sound.update(st, drive.display_state.position.distance_to(st.position), driver.controls().throttle)
	var line := "%s against %s" % [NAMES[mini(round_no, 2)], rival.name]
	if state == STAGED:
		line += "   hold the brake, build revs"
	elif state == RUNNING and mine.et < 0.0:
		var gap := along(drive.current.position) - along(other_state.position)
		line = "%.1f m %s" % [absf(gap), "ahead" if gap >= 0.0 else "behind"]
	elif _next > 0.0:
		line = "Next: the %s in %d s" % [NAMES[round_no].to_lower(), ceili(_next)]
	var t: float = mine.et if mine.et >= 0.0 else (maxf(clock - float(mine.left), 0.0) if mine.left >= 0.0 else 0.0)
	_panel.show_it("%.2f" % t, line)
