class_name TougeDressing
extends StageDressing
## Both sides of a mountain pass (ADR-098): a white guard rail over the drop, a concrete wall holding the slope on the other side, yellow
## and white lines, arrow boards, mirrors, reflectors and a few lamps at the hairpins, and the lights of a city far below.
## Where wall and rail stand comes from the road's json; what they look like is made up. Everything is cut into pieces of 240 m,
## with one mesh for what is lit and one for what shines, because hairpins bring the whole road close to the car.

const PIECE := 120                    ## samples of road in one piece
const RAIL_SEEN := 480.0
const SIGN_SEEN := 420.0
const LINE := Color(0.90, 0.90, 0.88)
const YELLOW := Color(0.93, 0.70, 0.10)
const CONCRETE := Color(0.60, 0.60, 0.57)
const WALL_H := 2.3
const LAMP_H := 6.4
const LAMP_REACH := 17.0
const REFLECTOR_EVERY := 12           ## samples between reflectors on the straights; four times as many in tight bends

var lamps := 0
var chevrons := 0
var wall_pieces := 0
var _lit: Array[TrackMesh] = []       ## per piece of road
var _glow: Array[TrackMesh] = []
var _cells := {}                      ## Vector2i of 10 m -> road samples there


func build(track: TrackGeometry, obstacles: RefCounted, ground: Node3D = null, buildings: Node3D = null, _scene: Dictionary = {}) -> void:
	_track = track
	_every = int(track.meta.get("barrier_every", 2))
	edge = "rail"
	_curv = curvature(track)
	_rng.seed = 20261229
	for i in track.size():
		var key := _cell_of(track.points[i])
		if not _cells.has(key):
			_cells[key] = []
		(_cells[key] as Array).append(i)
	for k in ceili(float(track.size()) / PIECE):
		_lit.append(TrackMesh.new())
		_glow.append(TrackMesh.new())
	var look: Material = ground.TerrainMaterial if ground != null else null
	for sign_: float in [1.0, -1.0]:
		_edge_side(sign_, obstacles, look)
	_end(0, -1.0, obstacles)
	_end(track.size() - 1, 1.0, obstacles)
	_paint_road()
	for b: Dictionary in track.meta.get("boards", []):
		_bend(b, buildings, ground)
	for s: float in [0.0, track.finish_s]:
		_lamp(_at_s(s), 1.0, buildings)
	for k in _lit.size():
		if _lit[k].count > 0:
			_show(_lit[k], "Things", _paint(Color.WHITE, 0.85), SIGN_SEEN)
		if _glow[k].count > 0:
			_show(_glow[k], "Shine", _shine(), SIGN_SEEN)
	if ground != null:
		_city(ground)


func tall() -> float:
	return 0.85


func _cell_of(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / 10.0), floori(p.z / 10.0))


func _at_s(s: float) -> int:
	for i in _track.size():
		if _track.s_values[i] >= s:
			return i
	return _track.size() - 1


## Metres from p to the middle of another stretch of the road than the one round sample i; INF if none is near.
func _other_road(p: Vector3, i: int) -> float:
	var best := INF
	var c := _cell_of(p)
	for x in range(-1, 2):
		for z in range(-1, 2):
			for j: int in _cells.get(c + Vector2i(x, z), []):
				if absi(j - i) > 12:
					best = minf(best, Vector2(_track.points[j].x - p.x, _track.points[j].z - p.z).length())
	return best


func _edge_side(sign_: float, obstacles: RefCounted, look: Material) -> void:
	var walls: Array = _track.meta.get("wall_left" if sign_ > 0.0 else "wall_right", [])
	var last := _track.size() - 1
	var verge: SurfaceTool = null
	var solid: SurfaceTool = null
	var k := 0
	for i in range(0, last, _every):
		if i % PIECE == 0:
			_close_piece(verge, solid, look)
			verge = _start()
			solid = _start()
		var j := mini(i + _every, last)
		var a := _point(i, sign_, verge_at(i, sign_))
		var b := _point(j, sign_, verge_at(j, sign_))
		var along := Vector3(b.x - a.x, 0, b.z - a.z)
		var oa := _track.left_normal(i) * sign_
		var ob := _track.left_normal(j) * sign_
		var wall := k < walls.size() and int(walls[k]) == 1
		_sheet(verge, _point(i, sign_, -0.3), _point(j, sign_, -0.3), b + ob * 0.2, a + oa * 0.2)
		if along.length() > 0.15:
			var out := _away(i, sign_, along)
			_solid(obstacles, a, b, out)
			var room := minf(_other_road(a + oa * 3.0, i), _other_road(b + ob * 6.0, i)) - _track.half_width_left[i]      # how far this may reach
			if wall:
				wall_pieces += 1
				var n0 := k == 0 or int(walls[k - 1]) == 0
				var n1 := k + 1 >= walls.size() or int(walls[k + 1]) == 0
				_wall(solid, verge, a, b, oa, ob, out, 0.9 if n0 else WALL_H, 0.9 if n1 else WALL_H, room, k)
			else:
				_rail(solid, a, b, out, k)
				if room > 3.2:
					_sheet(verge, a, b, b + ob * 2.6 + Vector3.DOWN * 1.8, a + oa * 2.6 + Vector3.DOWN * 1.8)
				else:
					_sheet(verge, a, b, b + ob * 0.6 + Vector3.DOWN * 1.8, a + oa * 0.6 + Vector3.DOWN * 1.8)
				var tight := absf(_curv[i]) > 1.0 / 60.0
				if k % (REFLECTOR_EVERY / _every / (3 if tight else 1)) == 0:
					_reflector(a, out, i)
		k += 1
	_close_piece(verge, solid, look)


func _close_piece(verge: SurfaceTool, solid: SurfaceTool, look: Material) -> void:
	if verge == null:
		return
	_finish(verge, "Verge", look if look != null else _paint(GRASS, 1.0), SEEN, false)
	_finish(solid, "Edge", _paint(Color.WHITE, 0.7), RAIL_SEEN, false)


## A folded white beam on grey posts.
func _rail(st: SurfaceTool, a: Vector3, b: Vector3, out: Vector3, k: int) -> void:
	var rows := [[0.44, 0.05], [0.55, 0.0], [0.62, 0.06], [0.69, 0.0], [0.80, 0.05]]
	for r in rows.size() - 1:
		var p: Array = rows[r]
		var q: Array = rows[r + 1]
		_quad(st, [a + out * p[1] + Vector3.UP * p[0], b + out * p[1] + Vector3.UP * p[0], b + out * q[1] + Vector3.UP * q[0], a + out * q[1] + Vector3.UP * q[0]],
			-out + Vector3.UP * (0.55 if q[1] > p[1] else -0.55), WHITE.darkened(0.06 * (r % 2)))
	_quad(st, [a + out * 0.08 + Vector3.UP * 0.44, b + out * 0.08 + Vector3.UP * 0.44, b + out * 0.08 + Vector3.UP * 0.80, a + out * 0.08 + Vector3.UP * 0.80], out, GREY)
	if k % 2 == 0:
		var w := (b - a).normalized() * 0.11
		var c := a + out * 0.09
		_quad(st, [c + Vector3.DOWN * 0.4, c + w + Vector3.DOWN * 0.4, c + w + Vector3.UP * 0.74, c + Vector3.UP * 0.74], -out, GREY)
		_quad(st, [c + Vector3.DOWN * 0.4, c + w + Vector3.DOWN * 0.4, c + w + Vector3.UP * 0.74, c + Vector3.UP * 0.74], out, GREY.darkened(0.2))


## Concrete in tall panels leaning into the hill, a kerb at its foot, and the slope it holds.
func _wall(st: SurfaceTool, verge: SurfaceTool, a: Vector3, b: Vector3, oa: Vector3, ob: Vector3, out: Vector3, ha: float, hb: float, room: float, k: int) -> void:
	var tone := CONCRETE.darkened(0.05 * float((k * 7) % 4) / 3.0 + (0.05 if k % 4 == 0 else 0.0))
	var mid := 0.62
	var pa := [a + Vector3.DOWN * 0.3, a + oa * 0.10 + Vector3.UP * ha * mid, a + oa * 0.18 + Vector3.UP * ha]
	var pb := [b + Vector3.DOWN * 0.3, b + ob * 0.10 + Vector3.UP * hb * mid, b + ob * 0.18 + Vector3.UP * hb]
	_quad(st, [pa[0], pb[0], pb[1], pa[1]], -out + Vector3.UP * 0.1, tone.darkened(0.12))         # damp and moss low down
	_quad(st, [pa[1], pb[1], pb[2], pa[2]], -out + Vector3.UP * 0.1, tone)
	_quad(st, [pa[2], pb[2], pb[2] + ob * 0.3, pa[2] + oa * 0.3], Vector3.UP, tone.lightened(0.15))
	if room > 7.5:
		var up := 0.5
		_sheet(verge, pa[2] + oa * 0.3, pb[2] + ob * 0.3, b + ob * 1.8 + Vector3.UP * (hb + up), a + oa * 1.8 + Vector3.UP * (ha + up))
		_sheet(verge, a + oa * 1.8 + Vector3.UP * (ha + up), b + ob * 1.8 + Vector3.UP * (hb + up), b + ob * 5.8 + Vector3.DOWN * 1.6, a + oa * 5.8 + Vector3.DOWN * 1.6)
	else:                                                     # the road's next stretch is right behind it
		_quad(st, [pa[2] + oa * 0.3, pb[2] + ob * 0.3, b + ob * 0.5 + Vector3.DOWN * 1.5, a + oa * 0.5 + Vector3.DOWN * 1.5], out, tone.darkened(0.1))


## Orange over the drop: seen in the headlights long before the rail is.
func _reflector(a: Vector3, out: Vector3, i: int) -> void:
	var g := _glow[mini(i / PIECE, _glow.size() - 1)]
	g.stand(a + Vector3.UP * 0.80, -out)
	g.quad(Vector3(-0.05, 0, 0), Vector3(0.05, 0, 0), Vector3(0.05, 0.13, 0), Vector3(-0.05, 0.13, 0), Vector3.BACK, Color(1.0, 0.52, 0.10))


## Yellow line down the middle, white ones at the edges, and bars across the road on the way into the hairpins.
func _paint_road() -> void:
	var y := TrackBuilder.ROAD_Y + 0.008
	for first in range(0, _track.size() - 1, PIECE):
		var last := mini(first + PIECE, _track.size() - 1)
		var st := _start()
		for l: Array in [[-0.075, 0.075, YELLOW], [_track.half_width_left[0] - 0.42, _track.half_width_left[0] - 0.29, LINE], [0.29 - _track.half_width_right[0], 0.42 - _track.half_width_right[0], LINE]]:
			for i in range(first, last):
				_flat(st, _track.at(i, l[0]), _track.at(i, l[1]), _track.at(i + 1, l[1]), _track.at(i + 1, l[0]), y, l[2])
		for b: Dictionary in _track.meta.get("boards", []):
			var at := _at_s(maxf(float(b.s_m) - 42.0, 4.0))
			if not bool(b.hairpin) or at < first or at >= last:
				continue
			for n in 6:
				var i := mini(at + n * 2, _track.size() - 2)
				var fwd := _track.tangents[i] * 0.35
				var r := _track.at(i, 0.55 - _track.half_width_right[i])
				var m := _track.at(i, _track.half_width_left[i] - 0.55)
				_flat(st, r, m, m + fwd, r + fwd, y - 0.002, LINE)
		var mi := MeshInstance3D.new()
		mi.name = "Paint"
		mi.mesh = st.commit()
		mi.material_override = TrackBuilder._road_material()
		mi.visibility_range_end = 380.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi, true)


static func _flat(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, y: float, col: Color) -> void:
	_quad(st, [a + Vector3.UP * y, b + Vector3.UP * y, c + Vector3.UP * y, d + Vector3.UP * y], Vector3.UP, col)


## What stands on the outside of a tight bend: arrow boards along it; at a hairpin also a mirror and a lamp.
func _bend(b: Dictionary, buildings: Node3D, _ground: Node3D) -> void:
	var right := String(b.dir) == "right"
	var out_sign := 1.0 if right else -1.0
	var mid := _at_s(float(b.s_m))
	var hairpin := bool(b.hairpin)
	for step: int in ([-5, 0, 5] if hairpin else [0]):
		var i := clampi(mid + step, 0, _track.size() - 1)
		var out := _track.left_normal(i) * out_sign
		var at := _point(i, out_sign, verge_at(i, out_sign) + 0.45)
		if _other_road(at, i) < _track.half_width_left[i] + 0.8:
			continue
		var from := _track.points[maxi(i - 9, 0)]
		var face := Vector3(from.x - at.x, 0, from.z - at.z).normalized()
		_arrow_board(at + Vector3.UP * 0.95, face, right, i)
		if hairpin and step == 0:
			_mirror(at + out * 0.15, face, i)
	if hairpin:
		_lamp(mid, out_sign, buildings)


func _arrow_board(p: Vector3, face: Vector3, right: bool, i: int) -> void:
	var piece := mini(i / PIECE, _lit.size() - 1)
	var g := _glow[piece].stand(p, face)
	var red := Color(0.62, 0.06, 0.05)
	g.quad(Vector3(-0.45, 0, 0.02), Vector3(0.45, 0, 0.02), Vector3(0.45, 0.62, 0.02), Vector3(-0.45, 0.62, 0.02), Vector3.BACK, Color(0.60, 0.60, 0.58))
	var d := 1.0 if right else -1.0
	for k in 2:
		var x := (-0.26 + 0.36 * k) * d
		for half: float in [-1.0, 1.0]:
			var tip := 0.31
			g.quad(Vector3(x - 0.10 * d, tip + half * 0.26, 0.03), Vector3(x + 0.06 * d, tip + half * 0.26, 0.03), Vector3(x + 0.26 * d, tip, 0.03), Vector3(x + 0.10 * d, tip, 0.03), Vector3.BACK, red)
	var t := _lit[piece].stand(p, face)
	t.quad(Vector3(-0.45, 0, 0), Vector3(0.45, 0, 0), Vector3(0.45, 0.62, 0), Vector3(-0.45, 0.62, 0), Vector3.FORWARD, GREY)
	t.box(Vector3(0.06, 1.5, 0.05), Vector3(0, -0.72, -0.04), GREY)
	chevrons += 1


## Round traffic mirror on an orange pole.
func _mirror(p: Vector3, face: Vector3, i: int) -> void:
	var t := _lit[mini(i / PIECE, _lit.size() - 1)].stand(p, face)
	t.bar(Vector3(0.75, -0.4, 0), Vector3(0.75, 2.5, 0), 0.05, 0.05, ORANGE, 5, false)
	t.bar(Vector3(0.75, 2.75, -0.05), Vector3(0.75, 2.75, 0.02), 0.46, 0.42, ORANGE, 10)
	t.bar(Vector3(0.75, 2.75, 0.02), Vector3(0.75, 2.75, 0.03), 0.37, 0.37, Color(0.46, 0.56, 0.62), 10)


## A lamp on a post outside the rail: the head glows, a pale pool is painted on the road, and one real light without shadows
## (DayCycle makes it out of LampPoints) lights the cars that pass.
func _lamp(i: int, sign_: float, buildings: Node3D) -> void:
	var p := _point(i, sign_, verge_at(i, sign_) + 0.4)
	if _other_road(p, i) < _track.half_width_left[i] + 0.6:
		return
	var piece := mini(i / PIECE, _lit.size() - 1)
	var to_road := -_track.left_normal(i) * sign_
	var t := _lit[piece].stand(p, to_road)
	t.bar(Vector3(0, -0.6, 0), Vector3(0, LAMP_H, 0), 0.09, 0.06, GREY.darkened(0.35), 6, false)
	t.bar(Vector3(0, LAMP_H, 0), Vector3(0, LAMP_H + 0.25, 1.9), 0.045, 0.045, GREY.darkened(0.35), 5, false)
	t.box(Vector3(0.26, 0.10, 0.62), Vector3(0, LAMP_H + 0.28, 2.0), GREY.darkened(0.45))
	var g := _glow[piece].stand(p, to_road)
	g.quad(Vector3(-0.11, LAMP_H + 0.22, 1.72), Vector3(0.11, LAMP_H + 0.22, 1.72), Vector3(0.11, LAMP_H + 0.22, 2.28), Vector3(-0.11, LAMP_H + 0.22, 2.28), Vector3.DOWN, Color(1.0, 0.84, 0.56))
	lamps += 1
	if buildings != null:
		var head := g.at * Vector3(0, LAMP_H + 0.1, 2.0)
		buildings.LampPoints.append(Vector4(head.x, head.y, head.z, LAMP_REACH))


## Things that shine by themselves, or throw the headlights straight back.
static func _shine() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _show(t: TrackMesh, name_: String, mat: Material, seen: float) -> void:
	_finish(t.st, name_, mat, seen, false)


## The city at the foot of the mountain, only as lights: one mesh of small points, drawn in one go. It lies to the south, between the
## foot of the slope and the harbour.
func _city(ground: Node3D) -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var mat := _shine()
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.disable_fog = true
	quad.material = mat
	var spots: Array = []
	for k in 2600:
		var south := 1500.0 + 2300.0 * sqrt(_rng.randf())
		var east := _rng.randf_range(-3600.0, 3600.0)
		if k % 3 == 0:                                       # streets
			east = roundf(east / 260.0) * 260.0 + south * 0.12
		elif k % 3 == 1:
			south = roundf(south / 210.0) * 210.0
		var p := Vector3(south, 0.0, -east)
		p.y = float(ground.FarHeightAt(p)) + _rng.randf_range(6.0, 26.0)
		var tone: Color = [Color(1.0, 0.78, 0.46), Color(1.0, 0.88, 0.68), Color(0.80, 0.90, 1.0), Color(1.0, 0.62, 0.30)][mini(_rng.randi_range(0, 5), 3)]
		if k % 90 == 0:
			tone = Color(1.0, 0.16, 0.10)                      # on the tall buildings
			p.y += 60.0
		spots.append([p, _rng.randf_range(4.0, 8.5), tone * _rng.randf_range(0.45, 1.0)])
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = quad
	mm.instance_count = spots.size()
	for k in spots.size():
		mm.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3.ONE * float(spots[k][1])), spots[k][0]))
		mm.set_instance_color(k, spots[k][2])
	var mi := MultiMeshInstance3D.new()
	mi.name = "City"
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
