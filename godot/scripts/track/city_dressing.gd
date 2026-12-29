class_name CityDressing
extends CircuitDressing
## Both sides of a street circuit (tools/track/build_street_circuits.py): pavement, wall with a catch fence, lamps, lane lines, arrows at
## the corners, spectators, and the road's own tunnels, trenches and bridges. All made up except where they stand. Everything runs in
## pieces of PIECE samples, so that what is behind the camera is not drawn, and what repeats is drawn as copies of one mesh.

const PIECE := 120                     ## samples: 240 m
const SEEN := 1100.0
const ROOM := 5.6                      ## [m] headroom in a tunnel, as in build_street_circuits.py
const CONCRETE := Color(0.68, 0.67, 0.64)
const STONE := Color(0.70, 0.68, 0.64)
const LINER := Color(0.80, 0.80, 0.77)
const LOOKS := {
	"london": {"wall": CONCRETE, "pave": Color(0.64, 0.61, 0.56), "lamp": 34.0, "tall": 7.2, "range": 17.0, "light": Color(1.0, 0.80, 0.52), "water": 0.0},
	"monaco": {"wall": Color(0.80, 0.80, 0.79), "pave": Color(0.72, 0.66, 0.58), "lamp": 30.0, "tall": 7.0, "range": 17.0, "light": Color(1.0, 0.84, 0.60), "water": 0.0},
	"tokyo": {"wall": Color(0.62, 0.63, 0.64), "pave": Color(0.40, 0.40, 0.42), "lamp": 42.0, "tall": 10.5, "range": 21.0, "light": Color(1.0, 0.74, 0.42), "water": 0.0},
}

var city := ""
var lamps := 0
var people := 0
var works: CityWorks
var _look: Dictionary
var _kind := PackedStringArray()        ## per sample: grade, trench, tunnel, bridge or gallery


func build(track: TrackGeometry, obstacles: RefCounted, ground: Node3D = null, buildings: Node3D = null, scene: Dictionary = {}) -> void:
	_track = track
	_every = int(track.meta.get("barrier_every", 2))
	_curv = curvature(track)
	city = String(track.meta.city)
	_look = LOOKS[city]
	_kind.resize(track.size())
	_kind.fill("grade")
	for s: Dictionary in track.meta.get("sections", []):
		for i in range(int(s.from_i), int(s.to_i)):
			_kind[posmod(i, track.size())] = String(s.kind)
	for sign_: float in [1.0, -1.0]:
		_side(sign_, obstacles)
	_lane_lines()
	_arrows()
	_posts()
	start = StartLine.new()
	add_child(start)
	start.build(track, null, null)
	_put_lamps(buildings, ground)
	if ground != null:
		_crowd()
		works = CityWorks.new()
		add_child(works)
		works.build(self, ground, buildings, scene)


func kind_at(i: int) -> String:
	return _kind[posmod(i, _track.size())]


func covered(i: int) -> bool:
	return kind_at(i) in ["tunnel", "gallery"]


## Pavement, wall and fence along one side.
func _side(sign_: float, obstacles: RefCounted) -> void:
	var n := _track.size()
	var wall: Color = _look.wall
	for first in range(0, n, PIECE):
		var flat := _start()
		var solid := _start()
		var net := _start()
		var nets := false
		for i in range(first, mini(first + PIECE, n), _every):
			var j := i + _every if i + _every < n else 0
			var o := _offset(i, sign_, "barrier")
			var a := _point(i, sign_, o)
			var b := _point(j, sign_, _offset(j, sign_, "barrier"))
			var along := Vector3(b.x - a.x, 0, b.z - a.z)
			var oa := _track.left_normal(i) * sign_
			var ob := _track.left_normal(j) * sign_
			_quad(flat, [_point(i, sign_, -0.1), _point(j, sign_, -0.1), b + ob * 0.2, a + oa * 0.2], Vector3.UP, _look.pave)
			if along.length() < 0.2:
				continue
			var out := _away(i, sign_, along)
			_solid(obstacles, a, b, out)
			var kind := kind_at(i)
			if city == "monaco" and kind != "gallery":
				_beam(solid, a, b, out, -0.1, 0.16, 0.30, CONCRETE)
				_beam(solid, a, b, out, 0.24, 0.52, 0.09, GREY)
				_beam(solid, a, b, out, 0.60, 0.88, 0.09, GREY)
				_beam(solid, a + out * 0.09, a + out * 0.09 + along.normalized() * 0.14, out, 0.0, 0.95, 0.12, GREY.darkened(0.25))
			else:
				var band := _risky(i, sign_) and not covered(i)
				_beam(solid, a, b, out, -0.1, 0.72, 0.34, wall)
				_beam(solid, a, b, out, 0.72, 0.95, 0.34, (RED if (i / _every) % 4 < 2 else WHITE) if band else wall.lightened(0.10))
			if city == "tokyo" and not covered(i):                 # a steel rail on the parapet
				_beam(solid, a + out * 0.10, b + out * 0.10, out, 1.18, 1.27, 0.09, GREY)
				_beam(solid, a + out * 0.10, a + out * 0.10 + along.normalized() * 0.09, out, 0.9, 1.2, 0.09, GREY.darkened(0.2))
			if kind in ["grade", "bridge"] and city != "tokyo":
				_quad(flat, [a + oa * 0.2, b + ob * 0.2, b + ob * 2.6 + Vector3.DOWN * 0.7, a + oa * 2.6 + Vector3.DOWN * 0.7], Vector3.UP, _look.pave)
				if _risky(i, sign_) or i < 60 or i > n - 100:
					nets = true
					var pa := a + out * 0.36
					var pb := b + out * 0.36
					var up := Vector3.UP * 3.2
					for v: Vector3 in [pa, pb, pb + up, pa, pb + up, pa + up]:
						net.set_normal(-out)
						net.add_vertex(v)
					_beam(solid, pa, pb, out, 3.16, 3.22, 0.05, GREY.darkened(0.2))
					_beam(solid, pa, pa + along.normalized() * 0.08, out, 0.6, 3.25, 0.08, GREY.darkened(0.2))
			elif kind == "grade":
				_quad(flat, [a + oa * 0.2, b + ob * 0.2, b + ob * 2.6 + Vector3.DOWN * 0.7, a + oa * 2.6 + Vector3.DOWN * 0.7], Vector3.UP, _look.pave)
		_finish(flat, "Pavement", _paint(Color.WHITE, 0.95), SEEN, false)
		_finish(solid, "Wall", _paint(Color.WHITE, 0.8), SEEN)
		if nets:
			var m := _paint(Color(0.55, 0.58, 0.60, 0.16), 0.7)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_finish(net, "CatchNet", m, 260.0, false)


## Broken lines between the lanes: this is a street the rest of the year.
func _lane_lines() -> void:
	var n := _track.size()
	var rows: Array = [0.0] if city != "tokyo" else [-1.0 / 3.0, 1.0 / 3.0]
	var gap := 5 if city != "tokyo" else 10
	for first in range(0, n - 2, PIECE):
		var st := _start()
		for i in range(first - first % gap + (gap if first % gap else 0), mini(first + PIECE, n - 3), gap):
			for r: float in rows:
				for k in (2 if city != "tokyo" else 4):
					var a := _track.at(i + k, r * _track.half_width_left[i])
					var b := _track.at(mini(i + k + 1, n - 1), r * _track.half_width_left[i])
					var side := _track.left_normal(i) * 0.07
					var up := Vector3.UP * (TrackBuilder.ROAD_Y + 0.007)
					_quad(st, [a - side + up, b - side + up, b + side + up, a + side + up], Vector3.UP, Color(0.80, 0.80, 0.78))
		var mi := MeshInstance3D.new()
		mi.name = "Lanes"
		mi.mesh = st.commit()
		mi.material_override = TrackBuilder._road_material()
		mi.visibility_range_end = 500.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi, true)


## Red and white arrows on the wall outside every tight bend, lit by the headlights and the lamps.
func _arrows() -> void:
	var t := PropMesh.new()
	t.quad(Vector3(-0.9, 1.0, 0), Vector3(0.9, 1.0, 0), Vector3(0.9, 1.9, 0), Vector3(-0.9, 1.9, 0), Vector3.BACK, WHITE)
	for k in 2:
		var x := -0.45 + 0.8 * k
		t.quad(Vector3(x + 0.3, 1.08, 0.01), Vector3(x + 0.55, 1.08, 0.01), Vector3(x + 0.05, 1.45, 0.01), Vector3(x - 0.2, 1.45, 0.01), Vector3.BACK, RED)
		t.quad(Vector3(x - 0.2, 1.45, 0.01), Vector3(x + 0.05, 1.45, 0.01), Vector3(x + 0.55, 1.82, 0.01), Vector3(x + 0.3, 1.82, 0.01), Vector3.BACK, RED)
	var left := t.mesh()
	var items: Array = [[], []]
	var n := _track.size()
	for sign_: float in [1.0, -1.0]:
		var last := -99
		for i in n:
			var bend := -_curv[posmod(i - 4, n)] * sign_
			if bend > 1.0 / 60.0 and i - last > 4:
				last = i
				var at := _point(i, sign_, _offset(i, sign_, "barrier") - 0.03)
				var face := (-_track.left_normal(i) * sign_ - _track.tangents[i] * 0.8).normalized()
				(items[0 if sign_ < 0.0 else 1] as Array).append([Transform3D(Basis(Vector3.UP, atan2(face.x, face.z)), at), Color.WHITE])
	boards = items[0].size() + items[1].size()
	PropMesh.spread(self, left, null, items[0], 0.0, 350.0, false)          # the road turns left
	for it: Array in items[1]:
		it[0] = (it[0] as Transform3D) * Transform3D(Basis(Vector3.BACK, PI), Vector3(0, 2.9, 0))
	PropMesh.spread(self, left, null, items[1], 0.0, 350.0, false)


## Marshals behind the wall about every 350 m, where the road is under the open sky.
func _posts() -> void:
	var n := _track.size()
	var step := int(350.0 / (_track.length / n))
	for i in range(step / 2, n - 8, step):
		if kind_at(i) != "grade":
			continue
		var side := 1.0 if posts % 2 == 0 else -1.0
		marshal_at.append([i, _point(i, side, _offset(i, side, "barrier") + 0.95)])
		posts += 1


static func _lamp_mesh(city_: String) -> Mesh:
	var t := PropMesh.new()
	var iron := Color(0.11, 0.13, 0.13) if city_ != "tokyo" else Color(0.60, 0.62, 0.63)
	if city_ == "tokyo":                     # a tall mast with an arm over the road
		t.bar(Vector3(0, -0.5, 0), Vector3(0, 9.6, 0), 0.13, 0.08, iron, 6)
		t.bar(Vector3(0, 9.6, 0), Vector3(0, 10.7, 2.6), 0.07, 0.05, iron, 5)
		t.box(Vector3(0.34, 0.12, 0.9), Vector3(0, 10.72, 2.9), iron)
		t.mat = PropMesh.LIT
		t.quad(Vector3(-0.15, 10.65, 2.5), Vector3(0.15, 10.65, 2.5), Vector3(0.15, 10.65, 3.3), Vector3(-0.15, 10.65, 3.3), Vector3.DOWN, Color(1.0, 0.92, 0.80))
		return t.mesh()
	t.bar(Vector3(0, -0.5, 0), Vector3(0, 0.9, 0), 0.17, 0.12, iron, 8)
	t.bar(Vector3(0, 0.9, 0), Vector3(0, 6.3, 0), 0.075, 0.055, iron, 6)
	if city_ == "london":                    # a lantern with a cap
		t.bar(Vector3(-0.45, 5.9, 0), Vector3(0.45, 5.9, 0), 0.025, 0.025, iron, 4)
		t.bar(Vector3(0, 7.2, 0), Vector3(0, 7.55, 0), 0.34, 0.05, iron, 6)
		t.mat = PropMesh.LIT
		t.bar(Vector3(0, 6.3, 0), Vector3(0, 7.2, 0), 0.17, 0.31, Color(1.0, 0.93, 0.78), 6)
	else:                                    # three globes
		t.bar(Vector3(-0.6, 6.2, 0), Vector3(0.6, 6.2, 0), 0.03, 0.03, iron, 4)
		t.mat = PropMesh.LIT
		for q: Vector3 in [Vector3(-0.6, 6.45, 0), Vector3(0.6, 6.45, 0), Vector3(0, 6.75, 0)]:
			t.hull([[q + Vector3(0, 0, -0.24), 0.06, 0.06], [q + Vector3(0, 0, -0.12), 0.21, 0.21], [q + Vector3(0, 0, 0.12), 0.21, 0.21], [q + Vector3(0, 0, 0.24), 0.06, 0.06]], 7, Color(1.0, 0.96, 0.88))
	return t.mesh()


## Lamps on both sides in turn. The nearest ones are real lights after dark (DayCycle), the rest only glow.
func _put_lamps(buildings: Node3D, ground: Node3D) -> void:
	var n := _track.size()
	var ds := _track.length / n
	var step := float(_look.lamp) / ds
	var list: Array = []
	var side := 1.0
	var at := step * 0.5
	while at < n - 1:
		var i := int(at)
		at += step
		side = -side
		if covered(i) or (i * ds < 6.0) or (n - i) * ds < 6.0:
			continue
		var p := _point(i, side, _offset(i, side, "barrier") + 0.75)
		var to := -_track.left_normal(i) * side
		if kind_at(i) == "trench" and ground != null:
			p.y = maxf(p.y, float(ground.FieldHeightAt(p + to * -3.0)))
		list.append([Transform3D(Basis(Vector3.UP, atan2(to.x, to.z)), p), Color.WHITE])
		if buildings != null:
			var head := p + Vector3.UP * float(_look.tall) + to * (2.9 if city == "tokyo" else 0.6)
			buildings.LampPoints.append(Vector4(head.x, head.y, head.z, float(_look.range)))
	lamps = list.size()
	PropMesh.spread(self, _lamp_mesh(city), null, list, 0.0, 800.0, city != "tokyo")


## People behind the fence at the bends and the start.
func _crowd() -> void:
	if city == "tokyo":
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(city)
	var list: Array = []
	var n := _track.size()
	for i in range(0, n, 3):
		var home := i < 70 or i > n - 110
		var sign_ := -signf(_curv[i])
		if kind_at(i) != "grade" or (absf(_curv[i]) < 1.0 / 120.0 and not home):
			continue
		for s: float in ([1.0, -1.0] if home else [sign_]):
			for q in rng.randi_range(0, 4):
				var p := _point(i, s, _offset(i, s, "barrier") + rng.randf_range(0.8, 1.35)) + _track.tangents[i] * rng.randf_range(-3.0, 3.0) + Vector3.DOWN * 0.15
				var to := _track.points[i] - p
				list.append([Transform3D(Basis(Vector3.UP, atan2(to.x, to.z)), p), CircuitProps.CLOTHES[rng.randi() % CircuitProps.CLOTHES.size()]])
	people = list.size()
	PropMesh.spread(self, TracksideModels.person(TracksideModels.Pose.STANDING, true), TracksideModels.person(TracksideModels.Pose.STANDING, false), list, 45.0, 180.0, false)
