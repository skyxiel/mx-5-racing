class_name CityWorks
extends Node3D
## What stands in only some street circuits: tunnels, trenches, bridges and quays under and beside the road, the water, and the landmarks
## the scene file asks for ("marks"). The road line and the quays are map data; the shapes are our own simple models of kinds of
## building (a clock tower, a wheel, a harbour bridge), not surveys of the real ones, and carry no names.

const WHITE := Color(0.93, 0.93, 0.92)
const DARK := Color(0.12, 0.12, 0.13)
const GOLD := Color(0.72, 0.60, 0.38)
const LAMP := Color(1.0, 0.88, 0.66)

var tunnel_m := 0.0
var _d: CityDressing
var _t: TrackGeometry
var _g: Node3D
var _rng := RandomNumberGenerator.new()


func build(dressing: CityDressing, ground: Node3D, buildings: Node3D, scene: Dictionary) -> void:
	name = "CityWorks"
	_d = dressing
	_t = dressing._track
	_g = ground
	_rng.seed = 1666
	_water(ground)
	_quays(scene.get("quay", []))
	for s: Dictionary in _t.meta.get("sections", []):
		match String(s.kind):
			"tunnel": _tunnel(int(s.from_i), int(s.to_i), false)
			"gallery": _tunnel(int(s.from_i), int(s.to_i), true)
			"trench": _trench(int(s.from_i), int(s.to_i))
			"bridge": _bridge(int(s.from_i), int(s.to_i))
	for m: Dictionary in scene.get("marks", []):
		var at := Vector3.ZERO
		if m.has("at"):
			at = Vector3(-float(m.at[1]), 0, -float(m.at[0]))
		match String(m.k):
			"clock_tower": _clock_tower(at)
			"wheel": _wheel(at, float(m.yaw))
			"column": _column(at)
			"gate": _gate(int(m.i))
			"yachts": _yachts(scene.get("quay", []))
			"bay_bridge": _bay_bridge(at, float(m.yaw))
			"red_tower": _red_tower(at)
	match _d.city:
		"london": _kerbside(buildings)
		"tokyo": _gantries()


func _look() -> Material:
	return CircuitDressing._paint(Color.WHITE, 0.85)


## A material that shines by itself, day and night: tunnel lights.
static func _glow(c: Color, power: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = power
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _water(ground: Node3D) -> void:
	if ground.TerrainMaterial == null:
		return
	var m := ShaderMaterial.new()
	m.shader = load("res://godot/assets/track/city_water.gdshader")
	for k: String in ["cover", "cover_rect"]:
		m.set_shader_parameter(k, ground.TerrainMaterial.get_shader_parameter(k))
	var r: Vector4 = ground.GroundRect()
	var mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(r.z + 6400.0, r.w + 6400.0)
	mi.name = "Water"
	mi.mesh = plane
	mi.material_override = m
	mi.position = Vector3(r.x + r.z * 0.5, float(ground.SeaLevel), r.y + r.w * 0.5)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## Stone walls where the land meets the water.
func _quays(lines: Array) -> void:
	var sea := float(_g.SeaLevel)
	var chunks := {}
	for line: Array in lines:
		for k in line.size() - 1:
			var a := Vector3(-float(line[k][1]), 0, -float(line[k][0]))
			var b := Vector3(-float(line[k + 1][1]), 0, -float(line[k + 1][0]))
			var along := b - a
			if along.length() < 0.2:
				continue
			var key := Vector2i(floori(a.x / 250.0), floori(a.z / 250.0))
			if not chunks.has(key):
				chunks[key] = CircuitDressing._start()
			var st: SurfaceTool = chunks[key]
			a.y = maxf(float(_g.FieldHeightAt(a)), sea + 0.6)
			b.y = maxf(float(_g.FieldHeightAt(b)), sea + 0.6)
			var out := Vector3.UP.cross(along).normalized()
			var col := CityDressing.STONE
			CircuitDressing._quad(st, [Vector3(a.x, sea - 1.0, a.z), Vector3(b.x, sea - 1.0, b.z), b, a], out, col.darkened(0.12))
			CircuitDressing._beam(st, a - out * 0.6, b - out * 0.6, out, 0.0, 0.28, 1.2, col)
	for key: Vector2i in chunks:
		var mi := MeshInstance3D.new()
		mi.name = "Quay"
		mi.mesh = (chunks[key] as SurfaceTool).commit()
		mi.material_override = _look()
		mi.visibility_range_end = 1200.0
		add_child(mi, true)


func _edge(i: int, sign_: float, more: float) -> Vector3:
	var k := posmod(i, _t.size())
	return _d._point(k, sign_, _d._offset(k, sign_, "barrier") + more)


## A lined tube with strip lights, in pieces. A gallery is open to the sea on the left between its columns.
func _tunnel(from: int, to: int, gallery: bool) -> void:
	var room := CityDressing.ROOM
	var liner := CityDressing.LINER
	tunnel_m += (to - from) * _t.length / _t.size()
	var strip := _glow(Color(1.0, 0.90, 0.72) if gallery else Color(1.0, 0.72, 0.38), 2.4)
	var wall := CircuitDressing._paint(Color.WHITE, 0.6)
	wall.emission_enabled = true                             # the light of the strips on the walls, without real lamps all the way
	wall.emission = Color(0.20, 0.18, 0.15) if gallery else Color(0.36, 0.23, 0.05)
	var pool := StandardMaterial3D.new()                     # their light on the road: a thin sheet that only adds
	pool.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pool.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	pool.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pool.albedo_color = Color(0.10, 0.09, 0.07) if gallery else Color(0.24, 0.17, 0.06)
	pool.vertex_color_use_as_albedo = true
	pool.cull_mode = BaseMaterial3D.CULL_DISABLED
	for first in range(from, to, CityDressing.PIECE):
		var last := mini(first + CityDressing.PIECE, to)
		var st := CircuitDressing._start()
		var lit := CircuitDressing._start()
		var shine := CircuitDressing._start()
		for i in range(first, last, 2):
			var j := mini(i + 2, last)
			var up := Vector3.UP * room
			var la := _edge(i, 1.0, 0.34)
			var lb := _edge(j, 1.0, 0.34)
			var ra := _edge(i, -1.0, 0.34)
			var rb := _edge(j, -1.0, 0.34)
			var across := (ra - la).normalized()
			for w: Array in [[la, lb, across, 1.0], [ra, rb, -across, -1.0]]:
				var a: Vector3 = w[0]
				var b: Vector3 = w[1]
				if gallery and w[3] > 0.0:
					CircuitDressing._quad(st, [a + up * 0.86, b + up * 0.86, b + up, a + up], w[2], liner)
					if (i / 2) % 3 == 0:
						CircuitDressing._beam(st, a - Vector3(across) * 0.5, a - Vector3(across) * 0.5 + (b - a).normalized() * 0.8, across, -0.3, room, 0.5, CityDressing.CONCRETE)
				else:
					CircuitDressing._quad(st, [a, b, b + up * 0.45, a + up * 0.45], w[2], liner)
					CircuitDressing._quad(st, [a + up * 0.45, b + up * 0.45, b + up, a + up], w[2], liner.darkened(0.35))
				if (i / 2) % 3 != 2:
					var s := (w[2] as Vector3) * 1.1 - Vector3.UP * 0.06
					var e := (w[2] as Vector3) * 1.35 - Vector3.UP * 0.06
					CircuitDressing._quad(lit, [a + up + s, b + up + s, b + up + e, a + up + e], Vector3.DOWN, WHITE)
			var above := Vector3.UP * (TrackBuilder.ROAD_Y + 0.02)
			CircuitDressing._quad(shine, [la + above, lb + above, rb + above, ra + above], Vector3.UP, Color.WHITE if (i / 2) % 3 != 2 else Color(0.72, 0.72, 0.72))
			CircuitDressing._quad(st, [la + up, lb + up, rb + up, ra + up], Vector3.DOWN, liner.darkened(0.45))
			if gallery:                                        # the slab over it
				var top := Vector3.UP * (room + 1.3)
				CircuitDressing._quad(st, [la + top - across * 1.0, lb + top - across * 1.0, rb + top + across * 3.0, ra + top + across * 3.0], Vector3.UP, CityDressing.STONE)
				CircuitDressing._quad(st, [la + up * 0.86 - across * 1.0, lb + up * 0.86 - across * 1.0, lb + top - across * 1.0, la + top - across * 1.0], -across, WHITE)
				CircuitDressing._quad(st, [la + up * 0.86 - across * 1.0, lb + up * 0.86 - across * 1.0, lb + up * 0.86, la + up * 0.86], Vector3.DOWN, liner.darkened(0.3))
		for part: Array in [[st, wall, "Tunnel"], [lit, strip, "TunnelLights"], [shine, pool, "TunnelShine"]]:
			var mi := MeshInstance3D.new()
			mi.name = part[2]
			mi.mesh = (part[0] as SurfaceTool).commit()
			mi.material_override = part[1]
			mi.visibility_range_end = 700.0
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if part[2] == "Tunnel" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi, true)
	var step := maxi(1, int(36.0 / (_t.length / _t.size())))
	for i in range(from + step / 2, to, step):               # real lamps on the road, day and night
		var l := SpotLight3D.new()
		l.position = _t.points[posmod(i, _t.size())] + Vector3.UP * (room - 0.3)
		l.rotation.x = -PI / 2
		l.spot_range = 13.0
		l.spot_angle = 74.0
		l.spot_attenuation = 0.7
		l.light_color = Color(1.0, 0.88, 0.70) if gallery else Color(1.0, 0.70, 0.36)
		l.light_energy = 9.0
		l.light_specular = 0.2
		l.distance_fade_enabled = true
		l.distance_fade_begin = 120.0
		l.distance_fade_length = 30.0
		add_child(l)
	_portal(from, -1.0, gallery)
	_portal(to, 1.0, gallery)


## The face round the mouth of a tunnel: from its ceiling up to the land above.
func _portal(i: int, away: float, gallery: bool) -> void:
	var k := posmod(i, _t.size())
	var l := _edge(k, 1.0, 0.34)
	var r := _edge(k, -1.0, 0.34)
	var face := _t.tangents[k] * Vector3(1, 0, 1) * away
	var across := (r - l).normalized()
	var t := TrackMesh.new()
	t.stand((l + r) * 0.5, face)
	var half := l.distance_to(r) * 0.5
	var high := CityDressing.ROOM + (1.6 if gallery else 3.0)
	t.box(Vector3(half * 2.0 + 3.0, high - CityDressing.ROOM, 0.9), Vector3(0, (high + CityDressing.ROOM) * 0.5, -0.3), CityDressing.CONCRETE, true)
	for x: float in [-1.0, 1.0]:
		t.box(Vector3(1.5, high + 0.6, 0.9), Vector3(x * (half + 0.75), high * 0.5 - 0.3, -0.3), CityDressing.CONCRETE)
	t.box(Vector3(half * 2.0, 0.28, 0.06), Vector3(0, CityDressing.ROOM + 0.25, 0.18), Color(0.95, 0.80, 0.12))
	t.finish(self, "Portal", 1500.0)
	assert(across.length() > 0.0)


## Retaining walls from the sunken road up to the street.
func _trench(from: int, to: int) -> void:
	for first in range(from, to, CityDressing.PIECE):
		var st := CircuitDressing._start()
		var last := mini(first + CityDressing.PIECE, to)
		for i in range(first, last, 2):
			var j := mini(i + 2, last)
			for s: float in [1.0, -1.0]:
				var a := _edge(i, s, 0.30)
				var b := _edge(j, s, 0.30)
				var out := _t.left_normal(posmod(i, _t.size())) * s
				var ha := maxf(float(_g.FieldHeightAt(a + out * 1.0)), a.y + 0.5)
				var hb := maxf(float(_g.FieldHeightAt(b + out * 1.0)), b.y + 0.5)
				var ta := Vector3(a.x, ha + 0.9, a.z)
				var tb := Vector3(b.x, hb + 0.9, b.z)
				CircuitDressing._quad(st, [a, b, tb, ta], -out, CityDressing.CONCRETE.darkened(0.10 if (i / 2) % 6 else 0.22))
				CircuitDressing._quad(st, [ta, tb, tb + out * 0.4, ta + out * 0.4], Vector3.UP, CityDressing.CONCRETE)
				CircuitDressing._quad(st, [ta + out * 0.4, tb + out * 0.4, tb + out * 0.4 + Vector3.DOWN * 1.2, ta + out * 0.4 + Vector3.DOWN * 1.2], out, CityDressing.CONCRETE)
		var mi := MeshInstance3D.new()
		mi.name = "Trench"
		mi.mesh = st.commit()
		mi.material_override = _look()
		mi.visibility_range_end = 1000.0
		add_child(mi, true)


func _bridge(from: int, to: int) -> void:
	var st := CircuitDressing._start()
	var steel := Color(0.42, 0.56, 0.62) if _d.city == "tokyo" else CityDressing.STONE
	for i in range(from - 4, to + 4, 2):
		var l0 := _edge(i, 1.0, 0.5)
		var l1 := _edge(i + 2, 1.0, 0.5)
		var r0 := _edge(i, -1.0, 0.5)
		var r1 := _edge(i + 2, -1.0, 0.5)
		var across := (r0 - l0).normalized()
		var deep := Vector3.DOWN * 1.9
		CircuitDressing._quad(st, [l0 + deep, l1 + deep, l1, l0], -across, steel)
		CircuitDressing._quad(st, [r0 + deep, r1 + deep, r1, r0], across, steel)
		CircuitDressing._quad(st, [l0 + deep, l1 + deep, r1 + deep, r0 + deep], Vector3.DOWN, steel.darkened(0.3))
		if (i - from) % 20 == 10:
			var mid := (l0 + r0) * 0.5
			var along := (l1 - l0).normalized()
			CircuitDressing._beam(st, mid - across * 4.0, mid + across * 4.0, along, float(_g.SeaLevel) - 1.5 - mid.y, -1.8, 1.8, CityDressing.CONCRETE)
	var mi := MeshInstance3D.new()
	mi.name = "Bridge"
	mi.mesh = st.commit()
	mi.material_override = _look()
	add_child(mi, true)


# ----------------------------------------------------------------------------------------------- landmarks --

func _stand(at: Vector3, yaw := 0.0) -> PropMesh:
	var t := PropMesh.new()
	t.at = Transform3D(Basis(Vector3.UP, yaw), Vector3(at.x, float(_g.FieldHeightAt(at)), at.z))
	return t


## A tall gothic clock tower with four lit faces.
func _clock_tower(at: Vector3) -> void:
	var t := _stand(at, 0.06)
	var stone := Color(0.78, 0.67, 0.46)
	t.slab(Vector3(0, -2, 0), Vector2(13.5, 13.5), Vector3(0, 52, 0), Vector2(12.4, 12.4), stone)
	for k in 5:                                            # ribs up the shaft, a band at every stage
		for s: float in [-1.0, 1.0]:
			for q: Array in [[Vector3(-5.6 + 2.8 * k, 26, s * 6.5), Vector3(0.5, 52, 0.9)], [Vector3(s * 6.5, 26, -5.6 + 2.8 * k), Vector3(0.9, 52, 0.5)]]:
				t.box(q[1], q[0], stone.lightened(0.12))
	for y: float in [12.0, 25.0, 38.0, 52.0, 65.0]:
		t.box(Vector3(14.4, 0.8, 14.4), Vector3(0, y, 0), stone.lightened(0.2), true)
	t.box(Vector3(13.8, 13, 13.8), Vector3(0, 58.5, 0), stone.darkened(0.05))
	for f in 4:
		var turn := Transform3D(Basis(Vector3.UP, f * PI / 2.0), Vector3(0, 58.5, 0))
		var was := t.at
		t.at = was * turn
		t.mat = PropMesh.LIT
		t.disc(Vector3(0, 0, 7.0), 3.9, Vector3.BACK, Color(0.97, 0.95, 0.86), 24)
		t.mat = PropMesh.PLAIN
		for k in 12:
			var a := TAU * k / 12.0
			var p := Vector3(sin(a), cos(a), 0)
			t.bar(p * 3.1 + Vector3(0, 0, 7.03), p * 3.7 + Vector3(0, 0, 7.03), 0.10, 0.10, DARK, 4, false)
		t.bar(Vector3(0, 0, 7.06), Vector3(-1.5, 1.4, 7.06), 0.17, 0.08, DARK, 4)
		t.bar(Vector3(0, 0, 7.06), Vector3(0.7, 3.0, 7.06), 0.13, 0.06, DARK, 4)
		t.at = was
	for k in 4:                                            # the open bell stage
		var q := Vector2(-1 if k % 2 == 0 else 1, -1 if k < 2 else 1) * 5.6
		t.box(Vector3(1.6, 8, 1.6), Vector3(q.x, 69, q.y), stone)
	var roof := Color(0.30, 0.34, 0.36)
	t.slab(Vector3(0, 73, 0), Vector2(14, 14), Vector3(0, 82, 0), Vector2(7.0, 7.0), roof, true)
	t.box(Vector3(6.4, 3.4, 6.4), Vector3(0, 83.4, 0), GOLD)
	t.slab(Vector3(0, 85, 0), Vector2(7.4, 7.4), Vector3(0, 97, 0), Vector2(0.4, 0.4), roof)
	t.finish(self, "ClockTower")


## A great observation wheel on the far bank.
func _wheel(at: Vector3, yaw: float) -> void:
	var t := _stand(at, yaw)
	var r := 58.0
	var hub := Vector3(0, r + 8.0, 0)
	const N := 48
	for k in N:
		var a := TAU * k / N
		var b := TAU * (k + 1) / N
		var p := Vector3(0, cos(a), sin(a))
		var q := Vector3(0, cos(b), sin(b))
		for x: float in [-1.6, 1.6]:
			t.bar(hub + p * r + Vector3(x, 0, 0), hub + q * r + Vector3(x, 0, 0), 0.35, 0.35, WHITE, 4, false)
		t.bar(hub + p * (r - 3.0), hub + q * (r - 3.0), 0.3, 0.3, WHITE, 4, false)
		if k % 2 == 0:
			t.bar(hub, hub + p * r, 0.09, 0.09, Color(0.75, 0.78, 0.80), 3, false)
		if k % 3 == 0:
			t.mat = PropMesh.LIT
			t.box(Vector3(3.4, 2.6, 4.6), hub + p * (r + 2.6), Color(0.62, 0.74, 0.86), true)
			t.mat = PropMesh.PLAIN
	t.bar(hub - Vector3(7, 0, 0), hub + Vector3(7, 0, 0), 1.6, 1.6, WHITE, 8)
	for z: float in [-22.0, 22.0]:
		t.bar(Vector3(9, 0, z), hub + Vector3(6, 0, 0), 1.3, 0.8, WHITE, 6)
	t.finish(self, "Wheel")


## A tall column with a figure on top, on a stepped base.
func _column(at: Vector3) -> void:
	var t := _stand(at)
	var stone := Color(0.72, 0.70, 0.64)
	t.box(Vector3(12, 1.6, 12), Vector3(0, 0.6, 0), stone)
	t.box(Vector3(6, 6.5, 6), Vector3(0, 4.6, 0), stone.lightened(0.1))
	t.bar(Vector3(0, 7.8, 0), Vector3(0, 42, 0), 1.75, 1.5, stone, 12)
	t.box(Vector3(4.2, 1.8, 4.2), Vector3(0, 42.6, 0), stone.lightened(0.1), true)
	t.bar(Vector3(0, 43.5, 0), Vector3(0, 48.0, 0), 0.9, 0.5, stone.darkened(0.25), 6)
	t.bar(Vector3(0, 48.0, 0), Vector3(0, 49.2, 0), 0.45, 0.35, stone.darkened(0.25), 6)
	t.finish(self, "Column")


## A stone gate across the road: a wide arch for the cars, smaller ones beside it, a storey over them.
func _gate(i: int) -> void:
	var t := PropMesh.new()
	t.stand(_t.points[i], _t.tangents[i] * Vector3(1, 0, 1))
	var stone := Color(0.82, 0.78, 0.69)
	var half := _t.half_width_left[i] + _d._offset(i, 1.0, "barrier") + 0.5
	const DEEP := 9.0
	const SPRING := 6.2
	const TOP := 13.5
	for s: float in [-1.0, 1.0]:
		t.box(Vector3(4.0, SPRING + 1.0, DEEP), Vector3(s * (half + 2.0), SPRING * 0.5 - 0.5, 0), stone)
		t.box(Vector3(4.0, SPRING + 1.0, DEEP), Vector3(s * (half + 11.0), SPRING * 0.5 - 0.5, 0), stone)
		t.box(Vector3(14.0, TOP - 4.8, DEEP), Vector3(s * (half + 6.5), (TOP + 4.8) * 0.5, 0), stone, true)
	const K := 12
	for k in K:                                            # the arch: flat faces down from the storey above to its curve
		var a := PI * k / K
		var b := PI * (k + 1) / K
		var p := Vector3(-cos(a) * half, SPRING + sin(a) * 4.0, 0)
		var q := Vector3(-cos(b) * half, SPRING + sin(b) * 4.0, 0)
		for z: float in [-DEEP * 0.5, DEEP * 0.5]:
			var o := Vector3(0, 0, z)
			t.quad(p + o, q + o, Vector3(q.x, TOP, z), Vector3(p.x, TOP, z), o, stone)
		t.quad(p - Vector3(0, 0, DEEP * 0.5), q - Vector3(0, 0, DEEP * 0.5), q + Vector3(0, 0, DEEP * 0.5), p + Vector3(0, 0, DEEP * 0.5), Vector3.DOWN, stone.darkened(0.12))
	var wide := (half + 13.5) * 2.0
	t.box(Vector3(wide + 1.0, 0.8, DEEP + 1.0), Vector3(0, TOP, 0), stone.lightened(0.15), true)
	t.box(Vector3(wide - 1.0, 4.6, DEEP - 1.0), Vector3(0, TOP + 2.6, 0), stone)
	t.box(Vector3(wide, 0.7, DEEP), Vector3(0, TOP + 5.0, 0), stone.lightened(0.15), true)
	t.mat = PropMesh.LIT
	for z: float in [-1.0, 1.0]:
		for k in int(wide / 3.4) - 1:
			var x := (k + 1) * 3.4 - wide * 0.5
			t.box(Vector3(1.3, 2.4, 0.1), Vector3(x, TOP + 2.7, z * (DEEP * 0.5 - 0.48)), Color(0.20, 0.26, 0.32))
	t.finish(self, "Gate")


## Black cabs, red buses and telephone boxes at the kerb behind the walls.
func _kerbside(buildings: Node3D) -> void:
	var cab: Array = []
	var bus: Array = []
	var box: Array = []
	var n := _t.size()
	var room := func(i: int, s: float, off: float, wide: float) -> bool:
		for k: float in [0.0, wide]:
			if int(_g.GroundKindAt(_d._point(i, s, off + k))) != 1 or float(_g.FieldHeightAt(_d._point(i, s, off + k))) < _t.points[i].y - 1.2:
				return false
		return true
	for i in range(20, n - 20, 7):
		var s := 1.0 if _rng.randf() < 0.5 else -1.0
		if _d.kind_at(i) != "grade" or absf(_d._curv[i]) > 1.0 / 150.0 or not room.call(i, s, 3.4, 2.5) or _built(i, s):
			continue
		var roll := _rng.randf()
		var at := _d._point(i, s, 4.8)
		at.y = float(_g.FieldHeightAt(at)) + 0.02
		var f := _t.tangents[i] * (1.0 if s > 0.0 else -1.0)
		if roll < 0.42:
			cab.append([Transform3D(Basis(Vector3.UP, atan2(-f.z, f.x)), at), Color(0.07, 0.07, 0.08)])
		elif roll < 0.55:
			bus.append([Transform3D(Basis(Vector3.UP, atan2(-f.z, f.x)), at), Color(0.78, 0.07, 0.07)])
		elif roll < 0.66:
			box.append([Transform3D(Basis(Vector3.UP, atan2(-f.z, f.x)), at), Color(0.78, 0.07, 0.07)])
	PropMesh.spread(self, TracksideVehicles.cars(true)[0], TracksideVehicles.cars(false)[0], cab, 70.0, 350.0)
	PropMesh.spread(self, _bus(), null, bus, 0.0, 600.0)
	PropMesh.spread(self, _phone_box(), null, box, 0.0, 250.0)
	assert(buildings != null)


## A building's front stands within 7 m of the wall here.
func _built(i: int, s: float) -> bool:
	for q: Rect2 in _fronts():
		if q.has_point(Vector2(_d._point(i, s, 6.4).x, _d._point(i, s, 6.4).z)):
			return true
	return false


var _boxes: Array[Rect2] = []


func _fronts() -> Array[Rect2]:
	if _boxes.is_empty():
		var scene: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DataPath.at("res://track/geometry/st_%s_scene.json" % _d.city)))
		for b: Dictionary in scene.buildings:
			if float(b.d) < 30.0:
				var r := Rect2(-float(b.p[0][1]), -float(b.p[0][0]), 0, 0)
				for q: Array in b.p:
					r = r.expand(Vector2(-float(q[1]), -float(q[0])))
				_boxes.append(r)
	return _boxes


## Two decks of windows. Drives along +x like the other vehicles.
static func _bus() -> Mesh:
	var t := PropMesh.new()
	t.mat = PropMesh.PAINT
	t.slab(Vector3(0, 0.4, 0), Vector2(10.4, 2.5), Vector3(0, 4.3, 0), Vector2(10.2, 2.4), WHITE)
	t.mat = PropMesh.LIT
	for y: float in [1.5, 3.25]:
		t.box(Vector3(9.4, 0.85, 2.56), Vector3(0, y + 0.1, 0), Color(0.16, 0.20, 0.24))
		t.box(Vector3(10.42, 0.85, 2.1), Vector3(0, y + 0.1, 0), Color(0.16, 0.20, 0.24))
	t.mat = PropMesh.PLAIN
	for x: float in [-3.2, 3.0]:
		for z: float in [-1.0, 1.0]:
			t.bar(Vector3(x, 0.5, z * 0.95), Vector3(x, 0.5, z * 1.29), 0.5, 0.5, DARK, 10)
	return t.mesh()


static func _phone_box() -> Mesh:
	var t := PropMesh.new()
	t.mat = PropMesh.PAINT
	t.box(Vector3(0.95, 2.35, 0.95), Vector3(0, 1.17, 0), WHITE)
	t.box(Vector3(1.05, 0.22, 1.05), Vector3(0, 2.40, 0), WHITE, true)
	t.mat = PropMesh.LIT
	t.box(Vector3(0.66, 1.6, 0.97), Vector3(0, 1.25, 0), Color(0.80, 0.82, 0.78))
	t.box(Vector3(0.97, 1.6, 0.66), Vector3(0, 1.25, 0), Color(0.80, 0.82, 0.78))
	return t.mesh()


## Boats moored stern to the quay.
func _yachts(lines: Array) -> void:
	var sea := float(_g.SeaLevel)
	var items: Array = []
	var taken := {}
	for line: Array in lines:
		for k in line.size() - 1:
			var a := Vector3(-float(line[k][1]), sea, -float(line[k][0]))
			var b := Vector3(-float(line[k + 1][1]), sea, -float(line[k + 1][0]))
			var along := (b - a).normalized()
			var at := 5.0
			while at < a.distance_to(b) - 4.0 and items.size() < 450:
				var size := _rng.randf_range(0.65, 1.25)
				var from := a + along * at
				at += 7.6 * size
				if _rng.randf() < 0.3:
					continue
				for out: Vector3 in [Vector3.UP.cross(along), -Vector3.UP.cross(along)]:
					var free := true
					var cells: Array[Vector2i] = []
					for m: float in [2.5, 7.0, 12.0, 17.0, 22.0, 27.0]:
						var p := from + out * m * size
						cells.append(Vector2i(roundi(p.x / 5.0), roundi(p.z / 5.0)))
						free = free and _g.HoleAt(p) and not taken.has(cells[-1])
					if free:
						for c in cells:
							taken[c] = true
						items.append([Transform3D(Basis(Vector3.UP, atan2(out.x, out.z)).scaled(Vector3.ONE * size), from + out * 13.0 * size), Color.WHITE])
						break
	print("CITY %d yachts" % items.size())
	PropMesh.spread(self, _yacht(true), _yacht(false), items, 130.0, 1300.0, false)


## A motor yacht 23 m long, bow along +z.
static func _yacht(near: bool) -> Mesh:
	var t := PropMesh.new()
	var hull := WHITE
	var rings := [[Vector3(0, 0.4, -11.0), 2.5, 1.5], [Vector3(0, 0.4, 2.0), 2.8, 1.6], [Vector3(0, 0.6, 8.0), 1.6, 1.7], [Vector3(0, 1.4, 12.2), 0.1, 0.5]]
	t.hull(rings, 8 if near else 6, hull)
	t.slab(Vector3(0, 1.7, -1.5), Vector2(4.4, 13.0), Vector3(0, 3.7, -2.4), Vector2(3.8, 9.6), WHITE, true)
	t.slab(Vector3(0, 3.8, -2.6), Vector2(4.0, 8.6), Vector3(0, 5.2, -3.2), Vector2(3.0, 5.6), WHITE, true)
	if near:
		t.box(Vector3(4.6, 0.14, 4.4), Vector3(0, 1.62, -8.6), Color(0.62, 0.44, 0.28), true)       # teak deck at the stern
		t.box(Vector3(3.4, 0.12, 4.0), Vector3(0, 6.6, -4.0), WHITE)
		for x: float in [-1.4, 1.4]:
			t.bar(Vector3(x, 5.1, -5.4), Vector3(x, 6.6, -5.2), 0.06, 0.06, WHITE, 4, false)
		t.bar(Vector3(0, 6.6, -4.2), Vector3(0, 9.0, -4.8), 0.10, 0.03, WHITE, 4, false)
	t.mat = PropMesh.LIT
	for x: float in [-1.0, 1.0]:
		t.box(Vector3(0.1, 0.75, 9.0), Vector3(x * 2.14, 2.7, -2.0), Color(0.13, 0.17, 0.21))
		if near:
			t.box(Vector3(0.1, 0.6, 5.4), Vector3(x * 1.86, 4.5, -2.9), Color(0.13, 0.17, 0.21))
	return t.mesh()


## A white suspension bridge across the harbour, seen from the expressway: two decks, two towers, its cables strung with lights.
func _bay_bridge(at: Vector3, yaw: float) -> void:
	var t := PropMesh.new()
	t.at = Transform3D(Basis(Vector3.UP, yaw), Vector3(at.x, float(_g.SeaLevel), at.z))
	const HALF := 285.0                                    # between the towers; the side spans are 115 m
	const DECK := 52.0
	const TOP := 126.0
	for y: float in [DECK, DECK - 9.0]:
		t.box(Vector3(26, 2.2, (HALF + 115.0) * 2.0), Vector3(0, y, 0), WHITE)
	for z: float in [-HALF, HALF]:
		for x: float in [-15.0, 15.0]:
			t.slab(Vector3(x, -3, z), Vector2(8, 10), Vector3(x * 0.94, TOP, z), Vector2(4.5, 6), WHITE)
		for y: float in [DECK - 13.0, DECK + 28.0, TOP - 5.0]:
			t.box(Vector3(30, 5.0, 5.0), Vector3(0, y, z), WHITE)
	var sag := func(z: float) -> float:
		var a := absf(z)
		return lerpf(DECK + 4.0, TOP, (a / HALF) ** 2) if a < HALF else lerpf(TOP, DECK + 1.0, (a - HALF) / 115.0)
	const STEP := 28.5
	var lights: Array = [WHITE, Color(0.72, 1.0, 0.82), Color(0.75, 0.85, 1.0)]
	var z := -HALF - 114.0
	while z < HALF + 113.0:
		for x: float in [-13.0, 13.0]:
			var p := Vector3(x, sag.call(z), z)
			var q := Vector3(x, sag.call(z + STEP), z + STEP)
			t.mat = PropMesh.PLAIN
			t.bar(p, q, 0.55, 0.55, WHITE, 4, false)
			t.bar(Vector3(x, DECK, z), p, 0.16, 0.16, WHITE, 3, false)
			t.mat = PropMesh.LIT
			for k in 2:
				t.box(Vector3(1.5, 1.5, 1.5), p.lerp(q, k * 0.5) + Vector3(signf(x), 0.9, 0), lights[posmod(int(z / STEP) + k, 3)])
		z += STEP
	t.box(Vector3(26.4, 0.7, (HALF + 115.0) * 2.0), Vector3(0, DECK - 1.6, 0), Color(1.0, 0.86, 0.62))
	t.finish(self, "BayBridge")


## A red and white lattice tower, lit at night.
func _red_tower(at: Vector3) -> void:
	var t := _stand(at, 0.5)
	var red := Color(0.92, 0.27, 0.10)
	var wide := func(y: float) -> float: return 40.0 * exp(-y / 62.0) + 2.4
	var levels: Array[float] = [0, 22, 44, 66, 90, 115, 140, 168, 198, 230]
	t.mat = PropMesh.LIT
	for k in levels.size() - 1:
		var a: float = levels[k]
		var b: float = levels[k + 1]
		var ra: float = wide.call(a)
		var rb: float = wide.call(b)
		var col: Color = red if k % 3 != 2 else Color(0.95, 0.90, 0.84)
		for c in 4:
			var u := Vector3([-1, 1, 1, -1][c], 0, [-1, -1, 1, 1][c])
			var v := Vector3([1, 1, -1, -1][c], 0, [-1, 1, 1, -1][c])
			var thick := 1.5 - 0.11 * k
			t.bar(u * ra + Vector3(0, a, 0), u * rb + Vector3(0, b, 0), thick, thick * 0.92, col, 4, false)
			t.bar(u * ra + Vector3(0, a, 0), v * rb + Vector3(0, b, 0), thick * 0.45, thick * 0.45, col, 3, false)
			t.bar(v * ra + Vector3(0, a, 0), u * rb + Vector3(0, b, 0), thick * 0.45, thick * 0.45, col, 3, false)
			t.bar(u * rb + Vector3(0, b, 0), v * rb + Vector3(0, b, 0), thick * 0.6, thick * 0.6, col, 4, false)
	t.box(Vector3(27, 11, 27), Vector3(0, 134, 0), Color(1.0, 0.93, 0.80), true)
	t.box(Vector3(9, 7, 9), Vector3(0, 224, 0), Color(1.0, 0.93, 0.80), true)
	t.bar(Vector3(0, 228, 0), Vector3(0, 300, 0), 1.6, 0.4, red, 6)
	t.finish(self, "RedTower")


## Green direction signs over the lanes every 450 m or so, with arrows and lane numbers: no real place names or shields.
func _gantries() -> void:
	var n := _t.size()
	var step := int(450.0 / (_t.length / n))
	var green := Color(0.02, 0.36, 0.20)
	for i in range(step / 3, n - step / 4, step):
		if _d.kind_at(i) != "grade" or absf(_d._curv[i]) > 1.0 / 150.0:
			continue
		var t := TrackMesh.new()
		var back := _t.tangents[i] * Vector3(1, 0, 1) * -1.0
		t.stand(_t.points[i], back)
		var half := _t.half_width_left[i] + _d._offset(i, 1.0, "barrier") + 0.6
		var steel := Color(0.62, 0.65, 0.67)
		for x: float in [-half, half]:
			t.box(Vector3(0.36, 8.6, 0.36), Vector3(x, 3.8, 0), steel)
		for y: float in [6.6, 7.9]:
			t.box(Vector3(half * 2.0, 0.24, 0.24), Vector3(0, y, 0), steel)
		for k in 2:
			var x := -3.2 + 6.4 * k
			t.box(Vector3(5.4, 2.6, 0.12), Vector3(x, 7.25, 0.24), green)
			t.box(Vector3(5.1, 0.07, 0.03), Vector3(x, 8.42, 0.31), WHITE)
			t.box(Vector3(5.1, 0.07, 0.03), Vector3(x, 6.08, 0.31), WHITE)
			t.box(Vector3(0.22, 1.0, 0.03), Vector3(x + 1.7, 7.1, 0.31), WHITE)
			t.box(Vector3(0.75, 0.22, 0.03), Vector3(x + 1.7, 7.65, 0.31), WHITE)
		t.finish(self, "Gantry", 700.0)
		for k in 2:
			var l := Label3D.new()
			l.text = ["BAYSIDE\nCITY LOOP", "TUNNEL\nHARBOUR"][k]
			l.font_size = 96
			l.pixel_size = 0.0072
			l.outline_size = 0
			l.modulate = Color(0.95, 0.96, 0.95)
			l.shaded = false
			l.visibility_range_end = 220.0
			l.transform = Transform3D(Basis.looking_at(-back.normalized(), Vector3.UP), _t.points[i] + Vector3.UP * 7.25) * Transform3D(Basis.IDENTITY, Vector3(-3.2 + 6.4 * k - 0.55, 0, 0.34))
			add_child(l)
