class_name DockDressing
extends CircuitDressing
## The container dockyard of the night drift map (ADR-110): barriers with reflectors, stacks of containers, lamp masts, quay
## cranes, a moored ship, the lights of a town across the water, and striped boxes at the clipping points. Where things
## stand comes from tools/track/build_drift_docks.py; how they look is made up.
## Cheap on purpose: repeated things are MultiMeshes, what glows is a colour and not a light, nothing throws a shadow.
## Only the masts carry real lights, as DayCycle makes them.

const PAINTS: Array[Color] = [Color(0.66, 0.20, 0.14), Color(0.13, 0.32, 0.52), Color(0.82, 0.48, 0.12), Color(0.16, 0.42, 0.34), Color(0.72, 0.72, 0.68), Color(0.42, 0.18, 0.22), Color(0.24, 0.46, 0.62)]
const BOX := Vector3(12.19, 2.59, 2.44)      ## [m] a 40-foot container (long side along local x)
const MAST := 9.5                            ## [m] height of a lamp mast
const LIGHT_REACH := 25.0
const AMBER := Color(1.0, 0.62, 0.20)
const CONCRETE := Color(0.46, 0.46, 0.45)
const CYAN := Color(0.25, 0.95, 1.0)

var containers := 0
var masts := 0


## Same arguments as for a circuit, so the drive scene treats both alike.
func build(track: TrackGeometry, obstacles: RefCounted, ground: Node3D = null, buildings: Node3D = null, scene: Dictionary = {}) -> void:
	_track = track
	if ground != null and ground.TerrainMaterial != null:          # the fields behind the yard: not a bright green in the dark
		for k: String in ["grass_a", "grass_b", "grass_dry", "mown", "crop", "soil", "hedge_col"]:
			ground.TerrainMaterial.set_shader_parameter(k, Color(0.15, 0.18, 0.17))
	_every = int(track.meta.get("barrier_every", 2))
	_curv = curvature(track)
	var look: Material = ground.TerrainMaterial if ground != null else null
	for sign_: float in [1.0, -1.0]:
		_verge(sign_, look, ground)
		_barrier(sign_, obstacles)
	_reflectors()
	_clips()
	start = StartLine.new()
	add_child(start)
	start.build(track, null, obstacles)
	_containers(scene.get("containers", []))
	_masts(scene.get("masts", []), buildings)
	_quay(float(scene.quay_x_m), float(scene.sea_m))
	for c: Array in scene.get("cranes", []):
		_crane(_iso(float(c[0]), float(c[1])))
	_ship(_iso(float(scene.quay_x_m) - 15.0, 20.0, float(scene.sea_m)))
	_town(scene.get("town", []), float(scene.sea_m))
	for n in find_children("*", "GeometryInstance3D", true, false):
		(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _iso(x: float, y: float, z := 0.0) -> Vector3:
	return Vector3(-y, z, -x)


# ------------------------------------------------------------------ what glows --

## Unlit colours, for lamps and windows that are seen but light nothing.
static func _glow_material(see_through := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if see_through:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	return m


## Small plates along the barrier that shine back at the headlights: amber, and red and white arrows' colours outside the bends.
func _reflectors() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://godot/assets/track/building.gdshader")
	var n := _track.size()
	for sign_: float in [1.0, -1.0]:
		var st := _start()
		st.set_uv2(Vector2(0, 7))                    # "reflector" in building.gdshader
		for i in range(0, n, 4):
			var bend := _risky(i, sign_)
			if not bend and i % 12 != 0:
				continue
			var p := _point(i, sign_, _offset(i, sign_, "barrier") - 0.03)
			var f := _track.tangents[i]
			var half := f * (0.45 if bend else 0.09)
			var col := AMBER if not bend else (RED.lightened(0.1) if (i / 4) % 2 == 0 else WHITE)
			var lo := Vector3.UP * (0.24 if bend else 0.56)
			var hi := Vector3.UP * (0.74 if bend else 0.72)
			_quad(st, [p - half + lo, p + half + lo, p + half + hi, p - half + hi], _track.left_normal(i) * -sign_, col)
		_finish(st, "Reflectors", mat, 0.0, false)


## Striped box on the road at every clipping point, and a lit post at each end of it.
func _clips() -> void:
	var paint := _start()
	var glow := _start()
	var n := _track.size()
	for c: Dictionary in _track.meta.get("clips", []):
		var sign_ := 1.0 if c.side == "left" else -1.0
		var mid := int(float(c.s_m) / (_track.length / n))
		for k in range(-9, 10, 2):
			var i := posmod(mid + k, n)
			var up := Vector3.UP * StartLine.Y
			var f := _track.tangents[i] * 0.45
			var a := _point(i, sign_, -0.4) + up
			var b := _point(i, sign_, -3.6) + up
			_quad(paint, [a - f, a + f, b + f, b - f], Vector3.UP, Color(0.95, 0.80, 0.16))
		for k: int in [-10, 10]:
			var i := posmod(mid + k, n)
			var p := _point(i, sign_, _offset(i, sign_, "barrier") - 0.12)
			var along := _track.tangents[i] * 0.16
			_beam(glow, p - along, p + along, _track.left_normal(i) * sign_, 0.78, 1.9, 0.12, CYAN)
	if not _track.meta.get("clips", []).is_empty():
		_finish(paint, "ClipBoxes", TrackBuilder._road_material(), 0.0, false)
		_finish(glow, "ClipPosts", _glow_material(), 0.0, false)


# ------------------------------------------------------------------ the yard --

static func _container(near: bool) -> Mesh:
	var t := PropMesh.new()
	t.mat = PropMesh.PAINT
	var mid := Vector3(0, BOX.y * 0.5, 0)
	if not near:
		t.box(BOX, mid, Color.WHITE)
		return t.mesh()
	var in_ := Vector3(0.10, 0.10, 0.10)
	t.box(BOX - in_, mid, Color(0.88, 0.88, 0.88))
	for y: float in [0.08, BOX.y - 0.08]:                  # frame
		for z: float in [-1.0, 1.0]:
			t.box(Vector3(BOX.x, 0.16, 0.08), Vector3(0, y, z * (BOX.z * 0.5 - 0.04)), Color.WHITE)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			t.box(Vector3(0.18, BOX.y, 0.18), Vector3(x * (BOX.x * 0.5 - 0.09), mid.y, z * (BOX.z * 0.5 - 0.09)), Color.WHITE)
	for z: float in [-1.0, 1.0]:                           # broad ribs
		for k in 13:
			var x := -BOX.x * 0.5 + 0.7 + k * (BOX.x - 1.4) / 12.0
			t.quad(Vector3(x - 0.2, 0.2, z * (BOX.z * 0.5 - 0.045)), Vector3(x + 0.2, 0.2, z * (BOX.z * 0.5 - 0.045)),
				Vector3(x + 0.2, BOX.y - 0.2, z * (BOX.z * 0.5 - 0.045)), Vector3(x - 0.2, BOX.y - 0.2, z * (BOX.z * 0.5 - 0.045)), Vector3(0, 0, z), Color(0.70, 0.70, 0.70))
	t.mat = PropMesh.METAL
	for z: float in [-0.75, -0.3, 0.3, 0.75]:              # bars of the doors
		t.box(Vector3(0.05, 2.3, 0.05), Vector3(BOX.x * 0.5 - 0.02, mid.y, z), GREY)
	return t.mesh()


## No contact shapes: the barrier keeps every car away from them.
func _containers(stacks: Array) -> void:
	var items := []
	for s: Array in stacks:
		var p := _iso(float(s[0]), float(s[1]))
		for k in int(s[2]):
			var pick := (int(s[3]) * 7 + k * 31) % 97
			var turn := Basis(Vector3.UP, PI * 0.5 + (PI if pick % 2 == 0 else 0.0))        # long side along ISO x
			var col := PAINTS[pick % PAINTS.size()].darkened(0.004 * (pick % 40))
			items.append([Transform3D(turn, p + Vector3.UP * (BOX.y + 0.02) * k), col])
	containers = items.size()
	PropMesh.spread(self, _container(true), _container(false), items, 70.0, 650.0, false)


func _masts(list: Array, buildings: Node3D) -> void:
	var t := PropMesh.new()
	var glow := _start()
	glow.set_uv2(Vector2(0, 5))                          # "lamp" in building.gdshader
	for m: Array in list:
		var p := _iso(float(m[0]), float(m[1]))
		var arm := _iso(cos(float(m[2])), sin(float(m[2])))         # towards the road
		t.at = Transform3D(Basis(), p)
		t.mat = PropMesh.PLAIN
		t.box(Vector3(0.7, 0.9, 0.7), Vector3(0, 0.3, 0), CONCRETE)
		t.mat = PropMesh.METAL
		t.bar(Vector3.ZERO, Vector3(0, MAST, 0), 0.13, 0.08, GREY.darkened(0.3), 6)
		t.bar(Vector3(0, MAST - 0.1, 0), arm * 2.6 + Vector3(0, MAST + 0.25, 0), 0.06, 0.05, GREY.darkened(0.3), 5)
		var head := p + arm * 2.9 + Vector3.UP * (MAST + 0.2)
		var side := arm.cross(Vector3.UP)
		_beam(glow, head - arm * 0.5 - side * 0.22, head + arm * 0.5 - side * 0.22, side, -0.10, -0.02, 0.44, WHITE)
		_quad(glow, [head - arm * 0.5 - side * 0.22 + Vector3.DOWN * 0.1, head + arm * 0.5 - side * 0.22 + Vector3.DOWN * 0.1, head + arm * 0.5 + side * 0.22 + Vector3.DOWN * 0.1,
			head - arm * 0.5 + side * 0.22 + Vector3.DOWN * 0.1], Vector3.DOWN, WHITE)
		t.at = Transform3D(Basis(side, Vector3.UP, -arm), head)
		t.box(Vector3(0.5, 0.10, 1.1), Vector3(0, 0.04, 0), DARK)
		if buildings != null:
			buildings.LampPoints.append(Vector4(head.x, head.y - 0.15, head.z, LIGHT_REACH))
			_pool(Vector3(head.x, p.y + 0.07, head.z))
		masts += 1
	t.finish(self, "Masts", 0.0, false)
	var lamp := ShaderMaterial.new()
	lamp.shader = load("res://godot/assets/track/building.gdshader")
	_finish(glow, "MastLamps", lamp, 0.0, false)


static var _disc: ArrayMesh


## Lamplight painted on the ground, seen from where the real light has faded out.
func _pool(p: Vector3) -> void:
	if _disc == null:
		var st := _start()
		for k in 20:
			for q: Array in [[0.0, 0.0], [k, 1.0], [k + 1, 1.0]]:
				var a := TAU * float(q[0]) / 20.0
				st.set_color(Color(1.0, 0.62, 0.30, 0.20 * (1.0 - float(q[1]))))
				st.set_normal(Vector3.UP)
				st.add_vertex(Vector3(cos(a), 0, sin(a)) * 15.0 * float(q[1]))
		st.set_material(_glow_material(true))
		_disc = st.commit()
	var mi := MeshInstance3D.new()
	mi.mesh = _disc
	mi.position = p
	mi.visibility_range_begin = DayCycle.LAMP_NEAR + DayCycle.LAMP_FADE * 0.5
	mi.visibility_range_begin_margin = DayCycle.LAMP_FADE * 0.5
	mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	add_child(mi)


# ------------------------------------------------------------------ the water side --

func _quay(x: float, sea: float) -> void:
	var t := PropMesh.new()
	var from := -330.0
	var to := 390.0
	# Covers the slope of the ground's coarse grid down to the water.
	t.quad(_iso(x - 8, from, 0.03), _iso(x - 8, to, 0.03), _iso(x + 7, to, 0.03), _iso(x + 7, from, 0.03), Vector3.UP, CONCRETE)
	t.quad(_iso(x - 8, from, 0.03), _iso(x - 8, to, 0.03), _iso(x - 8, to, sea - 1), _iso(x - 8, from, sea - 1), _iso(-1, 0), CONCRETE.darkened(0.4))
	t.quad(_iso(x - 7.6, from, 0.05), _iso(x - 7.6, to, 0.05), _iso(x - 7.1, to, 0.05), _iso(x - 7.1, from, 0.05), Vector3.UP, Color(0.85, 0.70, 0.15))
	for k in int((to - from) / 24.0):
		var p := _iso(x - 6.3, from + 12.0 + k * 24.0)
		t.bar(p, p + Vector3.UP * 0.55, 0.22, 0.30, DARK, 8)
	for r: float in [-5.5, 6.5]:                              # rails of the cranes
		t.quad(_iso(x + r, from, 0.06), _iso(x + r, to, 0.06), _iso(x + r + 0.14, to, 0.06), _iso(x + r + 0.14, from, 0.06), Vector3.UP, GREY.darkened(0.3))
	t.finish(self, "Quay", 0.0, false)


## Ship-to-shore crane over the quay, its boom out across the water. p: middle of its feet.
func _crane(p: Vector3) -> void:
	var t := PropMesh.new()
	var glow := _start()
	var red := Color(0.62, 0.20, 0.12)
	# local x = along the quay, z = towards the water
	t.at = Transform3D(Basis(Vector3(-1, 0, 0), Vector3.UP, Vector3(0, 0, 1)).orthonormalized(), p + Vector3(0, 0, 6.0))
	t.at.basis = Basis(Vector3.RIGHT, Vector3.UP, Vector3.BACK)
	for x: float in [-8.0, 8.0]:
		for z: float in [-6.0, 6.0]:
			t.bar(Vector3(x, 0.4, z), Vector3(x, 30.0, z * 0.9), 0.65, 0.5, red, 4)
			t.box(Vector3(3.0, 0.8, 1.0), Vector3(x, 0.5, z), DARK)
		t.bar(Vector3(x, 14.0, -5.7), Vector3(x, 14.0, 5.7), 0.4, 0.4, red, 4)
		t.bar(Vector3(x, 14.0, -5.7), Vector3(x, 29.0, 5.4), 0.25, 0.25, red, 4)
		t.bar(Vector3(x * 0.4, 30.0, 0), Vector3(x * 0.15, 45.0, 3.0), 0.4, 0.3, red, 4)
	for z: float in [-6.0, 6.0]:
		t.bar(Vector3(-8, 29.5, z * 0.9), Vector3(8, 29.5, z * 0.9), 0.5, 0.5, red, 4)
	for x: float in [-2.2, 2.2]:
		t.bar(Vector3(x, 30.5, -20), Vector3(x, 30.5, 44), 0.55, 0.45, red, 4)
		t.bar(Vector3(x * 0.4, 45, 3.0), Vector3(x, 30.8, 38), 0.12, 0.12, red, 4, false)
		t.bar(Vector3(x * 0.4, 45, 3.0), Vector3(x, 30.8, -18), 0.12, 0.12, red, 4, false)
	t.box(Vector3(6, 3.6, 7), Vector3(0, 33, -10), WHITE.darkened(0.2), true)
	t.finish(self, "Crane", 0.0, false)
	for q: Array in [[Vector3(0, 45.4, 3.0), Color(1.0, 0.12, 0.08), 0.35], [Vector3(0, 31.4, 43.5), Color(1.0, 0.12, 0.08), 0.3], [Vector3(-6, 28.4, 5.4), AMBER.lightened(0.5), 0.4],
			[Vector3(6, 28.4, 5.4), AMBER.lightened(0.5), 0.4], [Vector3(0, 29.6, 20.0), AMBER.lightened(0.5), 0.35]]:
		var c: Vector3 = t.at * (q[0] as Vector3)
		var r: float = q[2]
		_beam(glow, c - Vector3(r, 0, r), c + Vector3(r, 0, -r), Vector3.BACK, -r, r, 2.0 * r, q[1])
	_finish(glow, "CraneLamps", _glow_material(), 0.0, false)


## A container ship alongside, loaded, with a few lit windows. p: the middle of its hull at the water.
func _ship(p: Vector3) -> void:
	var t := PropMesh.new()
	# local x along the quay
	p += Vector3(0, 0, 9.5)
	t.at = Transform3D(Basis(), p)
	var hull := Color(0.12, 0.20, 0.30)
	var rows := [[-78.0, 4.0], [-66.0, 9.0], [60.0, 9.0], [84.0, 0.6]]
	for k in rows.size() - 1:
		for z: float in [-1.0, 1.0]:
			var a := Vector3(rows[k][0], 0, z * float(rows[k][1]))
			var b := Vector3(rows[k + 1][0], 0, z * float(rows[k + 1][1]))
			var h := Vector3.UP * 8.0
			var low := Vector3.UP * 1.2
			t.quad(a - low, b - low, b + low, a + low, Vector3(0, 0, z), Color(0.42, 0.12, 0.10))
			t.quad(a + low, b + low, b + h, a + h, Vector3(0, 0, z), hull)
		var c := float(rows[k][1])
		var d := float(rows[k + 1][1])
		t.quad(Vector3(rows[k][0], 7.9, -c), Vector3(rows[k + 1][0], 7.9, -d), Vector3(rows[k + 1][0], 7.9, d), Vector3(rows[k][0], 7.9, c), Vector3.UP, CONCRETE)
	t.quad(Vector3(-78, -1, -4), Vector3(-78, -1, 4), Vector3(-78, 8, 4), Vector3(-78, 8, -4), Vector3.LEFT, hull)
	t.box(Vector3(11, 17, 16), Vector3(-60, 16.5, 0), WHITE, false)
	t.box(Vector3(5, 7, 5), Vector3(-70, 12, 0), Color(0.62, 0.20, 0.12), false)
	t.finish(self, "Ship", 0.0, false)
	var glow := _start()
	for level in 5:
		for k in 7:
			if (level * 5 + k * 3) % 4 != 0:
				_beam(glow, p + Vector3(-54.5, 0, -6.6 + k * 2.0), p + Vector3(-54.5, 0, -5.6 + k * 2.0), Vector3.RIGHT, 11.0 + level * 2.9, 12.1 + level * 2.9, 0.06, Color(1.0, 0.80, 0.50))
				_beam(glow, p + Vector3(-64.5 + k * 1.45, 0, -8.05), p + Vector3(-63.7 + k * 1.45, 0, -8.05), Vector3.BACK, 11.0 + level * 2.9, 12.1 + level * 2.9, 0.06, Color(1.0, 0.80, 0.50))
	_finish(glow, "ShipWindows", _glow_material(), 0.0, false)
	var items := []
	for bay in 8:
		for row in 7:
			for k in 1 + (bay * 5 + row * 3) % 4:
				items.append([Transform3D(Basis(), p + Vector3(-44 + bay * 13.0, 8.0 + k * 2.6, -7.6 + row * 2.53)), PAINTS[(bay * 3 + row * 5 + k * 2) % PAINTS.size()]])
	PropMesh.spread(self, _container(false), null, items, 0.0, 900.0, false)


## Flats across the water: dark blocks with some windows lit, and their light lying on the water.
func _town(blocks: Array, sea: float) -> void:
	var walls := _start()
	var glow := _start()
	var shine := _start()
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261229
	for b: Array in blocks:
		var x := float(b[0])
		var y := float(b[1])
		var half := float(b[2])
		var high := maxf(float(b[3]), 7.0)
		_beam(walls, _iso(x, y - half), _iso(x, y + half), _iso(-1, 0), sea, high, 14.0, Color(0.05, 0.06, 0.09))
		var lit := 0
		for level in int(high / 3.2):
			for k in int(half * 2.0 / 3.6):
				if rng.randf() > 0.30:
					continue
				lit += 1
				var p := _iso(x + 0.3, y - half + 1.2 + k * 3.6, 1.2 + level * 3.2)
				var col := Color(1.0, 0.74, 0.40) if rng.randf() < 0.8 else Color(0.78, 0.88, 1.0)
				col = col.darkened(rng.randf_range(0.0, 0.45))
				_quad(glow, [p, p + _iso(0, 1.7), p + _iso(0, 1.7, 1.5), p + Vector3.UP * 1.5], _iso(1, 0), col)
		var bright := clampf(lit / 40.0, 0.1, 1.0) * 0.16
		var near := -330.0 + rng.randf_range(-60.0, 60.0)
		var warm := Color(1.0, 0.66, 0.32, bright)
		var none := Color(1.0, 0.66, 0.32, 0.0)
		var c: Array = [_iso(-560.0, y - half * 0.7, sea + 0.15), _iso(-560.0, y + half * 0.7, sea + 0.15), _iso(near, y + half * 0.35, sea + 0.15), _iso(near, y - half * 0.35, sea + 0.15)]
		for k: int in [0, 1, 2, 0, 2, 3]:
			shine.set_color(warm if k < 2 else none)
			shine.set_normal(Vector3.UP)
			shine.add_vertex(c[k])
	if blocks.is_empty():
		return
	_finish(walls, "Town", _glow_material(), 0.0, false)
	_finish(glow, "TownWindows", _glow_material(), 0.0, false)
	_finish(shine, "TownShine", _glow_material(true), 0.0, false)
