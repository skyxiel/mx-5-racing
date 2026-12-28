class_name AutotestSession
extends EventSession
## Autotest: single runs between cones on Vale's round pad. The course is data: gates to drive through in order, boxes to
## stop in, and a finish line to stop across. The clock runs from the first movement until the front wheels cross the finish.

const GO_M := 0.4                  ## [m] of movement that starts the clock
const STILL := 0.25                ## [m/s] counts as stopped
const CONE_R := 0.2
const CONE_SCALE := 1.5
const NEXT_RUN_S := 5.0
const ARROW_Y := 2.6

enum { READY, RUNNING, STOPPING, DONE }

var steps: Array
var runs: Array = []               ## [seconds with penalties, counts, text]
var state := READY
var at := 0                        ## the step to do next
var clock := 0.0
var hit := 0
var rules: Dictionary
var wheelbase := 2.31
var _cones: Array = []             ## {node, home: Transform3D, p: Vector2, down, v: Vector3, spin: Vector3}
var _origin: Vector3
var _from: Vector2
var _was: Vector2
var _next := 0.0
var _panel: EventPanel
var _arrow: Node3D
var _half: Array
var _bob := 0.0


func uses_time_trial() -> bool:
	return false


func make_timer() -> LapTimer:
	return NoLapTimer.new(drive.track)


func ready_to_drive() -> void:
	steps = ev.steps
	rules = MotorEvents.data().autotest
	wheelbase = drive.sim.WheelbaseM
	_half = drive.sim.BodyHalf()
	var c: Array = drive.vale.WorldData().pad.centre_xy
	_origin = Vector3(-float(c[1]), 0.0, -float(c[0]))
	_origin.y = drive.sim.FieldHeightAt(_origin)
	_panel = EventPanel.new()
	drive.hud.add_top_widget(_panel)
	drive.hud.own_clock = true
	_build()


## Course metres to the world, on the ground.
func world(p: Vector2, up := 0.0) -> Vector3:
	var w := _origin + Vector3(p.x, 0.0, -p.y)
	w.y = drive.sim.FieldHeightAt(w) + up
	return w


func course(p: Vector3) -> Vector2:
	return Vector2(p.x - _origin.x, _origin.z - p.z)


func heading() -> Vector2:
	var f := -Basis(drive.current.orientation).z
	return Vector2(f.x, -f.z).normalized()


func start() -> void:
	super.start()
	runs = []
	_to_start()


func _to_start() -> void:
	state = READY
	at = 0
	clock = 0.0
	hit = 0
	_next = 0.0
	for c: Dictionary in _cones:
		c.down = false
		c.v = Vector3.ZERO
		c.node.transform = c.home
	var s: Array = ev.start
	drive.spawner._place_yaw(world(Vector2(s[0], s[1])), -deg_to_rad(float(s[2])))
	_from = course(drive.current.position)
	_was = _from
	_point()
	drive.hud.show_message("Run %d of %d. Go when you are ready" % [runs.size() + 1, int(ev.runs)], 4.0)


func step(dt: float) -> void:
	super.step(dt)
	_fly(dt)
	var p := course(drive.current.position)
	if _next > 0.0:
		_next -= dt
		if _next <= 0.0:
			_to_start()
			return
	if state == READY and p.distance_to(_from) > GO_M and not over:
		state = RUNNING
	if state == RUNNING or state == STOPPING:
		_hits(p)
	if state == RUNNING:
		clock += dt
		_follow(p)
	elif state == STOPPING:
		_stopping(p)
	_was = p


## Does the way from a to b cross the gate [left, right], in its own direction?
static func crosses(a: Vector2, b: Vector2, gate: Array) -> bool:
	var l := Vector2(gate[0], gate[1])
	var r := Vector2(gate[2], gate[3])
	var ahead := (r - l).orthogonal() * -1.0          # left hand to right hand, turned a quarter left
	if (b - a).dot(ahead) <= 0.0:
		return false
	return Geometry2D.segment_intersects_segment(a, b, l, r) != null


func _follow(p: Vector2) -> void:
	var s: Dictionary = steps[at]
	if s.has("gate"):
		if crosses(_was, p, s.gate):
			_advance()
	elif s.has("box"):
		if drive.current.speed < STILL and _inside(p, s.box):
			_advance()
	var last: Dictionary = steps[-1]
	var nose := heading() * wheelbase * 0.5
	if crosses(_was + nose, p + nose, last.finish):
		if at < steps.size() - 1:
			_run_over(false, "missed a gate")
			return
		state = STOPPING


func _advance() -> void:
	at += 1
	if drive.sound != null:
		drive.sound.Beep(880.0, 0.08)
	_point()


## All of the car in the box [x0, y0, x1, y1].
func _inside(p: Vector2, box: Array) -> bool:
	var h := heading()
	var side := Vector2(h.y, -h.x)
	for k in 4:
		var c: Vector2 = p + h * float(_half[0]) * (1.0 if k < 2 else -1.0) + side * float(_half[1]) * (1.0 if k % 2 == 0 else -1.0)
		if c.x < box[0] or c.x > box[2] or c.y < box[1] or c.y > box[3]:
			return false
	return true


## Over the line: the car must come to rest before the back wheels cross it too.
func _stopping(p: Vector2) -> void:
	var g: Array = steps[-1].finish
	var tail := p - heading() * wheelbase * 0.5
	var past := crosses(_was - heading() * wheelbase * 0.5, tail, g)
	if past:
		_run_over(true, "", true)
	elif drive.current.speed < STILL:
		_run_over(true, "")


func _run_over(ok: bool, why: String, ran_on := false) -> void:
	state = DONE
	var extra_s := hit * float(rules.cone_s) + (float(rules.line_s) if ran_on else 0.0)
	var text := "%s" % Ui.time(clock)
	if hit > 0:
		text += "   +%d s, %d cone%s" % [roundi(hit * float(rules.cone_s)), hit, "" if hit == 1 else "s"]
	if ran_on:
		text += "   +%d s, past the line" % int(rules.line_s)
	runs.append([snappedf(clock + extra_s, 0.001), ok, text if ok else why])
	drive.hud.show_message("%s%s" % [Ui.time(clock + extra_s), "   (%d s of penalties)" % roundi(extra_s) if extra_s > 0.0 else ""] if ok else "Does not count: " + why, 4.0)
	_arrow.visible = false
	if runs.size() >= int(ev.runs):
		end()
	else:
		_next = NEXT_RUN_S


## A reset in the middle of a run gives it up.
func recover() -> bool:
	if over or _next > 0.0:
		return true
	if state == READY:
		_to_start()
		return true
	_run_over(false, "reset")
	if not over:
		_to_start()
	return true


# ---------------------------------------------------------------- cones --

func _hits(p: Vector2) -> void:
	var h := heading()
	var side := Vector2(h.y, -h.x)
	for c: Dictionary in _cones:
		if c.down:
			continue
		var d: Vector2 = c.p - p
		if absf(d.dot(h)) < float(_half[0]) + CONE_R and absf(d.dot(side)) < float(_half[1]) + CONE_R:
			c.down = true
			hit += 1
			var v := drive.current.velocity
			var out: Vector2 = d.normalized()
			c.v = v * 1.1 + Vector3(out.x, 0.0, -out.y) * 1.5 + Vector3.UP * minf(1.0 + v.length() * 0.25, 3.5)
			c.spin = Vector3(-v.z, 0.0, v.x) * -1.2 + Vector3(0.5, 0.0, 0.3)
			drive.hud.show_message("Cone: +%d seconds" % int(rules.cone_s), 1.5)


## Knocked-down cones tumble and come to rest. For the eye only: they do not slow the car.
func _fly(dt: float) -> void:
	for c: Dictionary in _cones:
		if not c.down or c.v == Vector3.ZERO:
			continue
		var n: Node3D = c.node
		c.v.y -= 9.81 * dt
		n.position += c.v * dt
		if c.spin.length() > 0.01:
			n.basis = (Basis(c.spin.normalized(), c.spin.length() * dt) * n.basis)
		var ground := world(course(n.position), 0.12).y
		if n.position.y < ground and c.v.y < 0.0:
			n.position.y = ground
			c.v = Vector3(c.v.x * 0.5, -c.v.y * 0.3, c.v.z * 0.5)
			c.spin *= 0.5
			if c.v.length() < 0.6:
				c.v = Vector3.ZERO
				n.transform = Transform3D(Basis(Vector3.UP, n.position.x) * Basis(Vector3.RIGHT, 1.45).scaled(Vector3.ONE * CONE_SCALE), n.position)


# ---------------------------------------------------------------- what is shown --

func _build() -> void:
	var mesh := PitDressing.cone_mesh()
	var mat := CircuitDressing._paint(Color.WHITE, 0.8)
	var places: Array = (ev.cones as Array).duplicate()
	var f: Array = steps[-1].finish
	places.append_array([[f[0], f[1]], [f[2], f[3]]])
	for q: Array in places:
		var m := MeshInstance3D.new()
		m.mesh = mesh
		m.material_override = mat
		var p := Vector2(q[0], q[1])
		m.transform = Transform3D(Basis.from_scale(Vector3.ONE * CONE_SCALE), world(p))
		add_child(m)
		_cones.append({"node": m, "home": m.transform, "p": p, "down": false, "v": Vector3.ZERO, "spin": Vector3.ZERO})
	_stripe(Vector2(f[0], f[1]), Vector2(f[2], f[3]), Color(0.95, 0.95, 0.95))
	for s: Dictionary in steps:
		if s.has("box"):
			var b: Array = s.box
			for e: Array in [[b[0], b[1], b[0], b[3]], [b[2], b[1], b[2], b[3]], [b[0], b[3], b[2], b[3]]]:
				_stripe(Vector2(e[0], e[1]), Vector2(e[2], e[3]), Color(0.95, 0.8, 0.2))
	# The arrow: a flat head on a shaft, lit by itself so it reads against concrete and at night.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v: Vector3 in [Vector3(-0.75, 0, 0), Vector3(0, 0, -1.3), Vector3(0.75, 0, 0), Vector3(-0.25, 0, 0), Vector3(0.25, 0, 0), Vector3(0.25, 0, 1.0),
			Vector3(-0.25, 0, 0), Vector3(0.25, 0, 1.0), Vector3(-0.25, 0, 1.0)]:
		st.add_vertex(v)
	var head := MeshInstance3D.new()
	head.mesh = st.commit()
	var am := StandardMaterial3D.new()
	am.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	am.cull_mode = BaseMaterial3D.CULL_DISABLED
	am.albedo_color = Ui.ACCENT
	head.material_override = am
	head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	head.rotation.x = -0.5            # tipped up at the driver
	_arrow = Node3D.new()
	_arrow.add_child(head)
	add_child(_arrow)


func _stripe(a: Vector2, b: Vector2, col: Color) -> void:
	var m := MeshInstance3D.new()
	var q := BoxMesh.new()
	q.size = Vector3(0.12, 0.02, a.distance_to(b))
	m.mesh = q
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var d := world(b) - world(a)
	m.transform = Transform3D(Basis(Vector3.UP, atan2(d.x, d.z)), world((a + b) * 0.5, 0.02))
	add_child(m)


## Middle of a step, and the way through it.
func target(k: int) -> Array:
	var s: Dictionary = steps[k]
	if s.has("box"):
		return [Vector2((s.box[0] + s.box[2]) * 0.5, (s.box[1] + s.box[3]) * 0.5), Vector2(0, 1)]
	var g: Array = s.get("gate", s.get("finish", []))
	var l := Vector2(g[0], g[1])
	var r := Vector2(g[2], g[3])
	return [(l + r) * 0.5, ((r - l).orthogonal() * -1.0).normalized()]


func _point() -> void:
	_arrow.visible = at < steps.size()
	if at >= steps.size():
		return
	var t := target(at)
	_arrow.transform = Transform3D(Basis(Vector3.UP, -atan2(t[1].x, t[1].y)), world(t[0], ARROW_Y))


func _instruction() -> String:
	if state == READY:
		return "Run %d of %d   the clock starts when you move" % [runs.size() + 1, int(ev.runs)]
	if state == DONE:
		return "Finished" if over else "Next run in %d s" % ceili(maxf(_next, 0.0))
	if state == STOPPING:
		return "Stop"
	var s: Dictionary = steps[at]
	var what := "Gate %d of %d" % [at + 1, steps.size() - 1]
	if s.has("box"):
		what = "Stop inside the box"
	elif s.has("finish"):
		what = "Stop across the finish line"
	elif bool(s.get("reverse", false)):
		what = "Reverse out"
	return what + ("   +%d s" % roundi(hit * float(rules.cone_s)) if hit > 0 else "")


func draw(_alpha: float, delta: float) -> void:
	_panel.show_it("%.2f" % clock, _instruction())
	if _arrow.visible and at < steps.size():
		_bob += delta
		_arrow.position.y = world(target(at)[0], ARROW_Y).y + 0.15 * sin(_bob * 4.0)


# ---------------------------------------------------------------- result --

func score() -> float:
	var best := -1.0
	for r: Array in runs:
		if r[1] and (best < 0.0 or r[0] < best):
			best = r[0]
	return best


## A scripted driver's time in this kind of car; longer on a wet pad.
func reference() -> float:
	var par := float(ev.par_s.get(Game.car_key_of(Game.garage_selection), 0.0))
	var wetness := String(drive.weather.id) if drive.weather != null else "dry"
	return par * float(rules.wet.get(wetness, 1.0)) if par > 0.0 else -1.0


func result_lines() -> Array:
	var out := []
	for k in runs.size():
		out.append("Run %d   %s" % [k + 1, runs[k][2] if runs[k][1] else "does not count: " + runs[k][2]])
	return out
