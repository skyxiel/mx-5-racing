class_name World
extends Node3D
## The practice field. Plain blocks with a one-metre grid on them, no lights, no shadows: all blocks are one mesh.
## Lines: thin every metre, thick every ten. Blocks change shade every five metres of height.

const HALF := 600.0                  ## [m] middle to edge
const GATE := 3.0                    ## [m] opening
const BAR := 0.3
## The course: where the middle of each opening is, and its heading [deg] (0 = flown towards -Z, 90 = towards -X).
const GATES := [
	[Vector3(0, 2.2, -25), 0.0], [Vector3(6, 2.6, -60), -15.0], [Vector3(30, 5.0, -92), -50.0], [Vector3(70, 9.0, -105), -90.0],
	[Vector3(108, 5.0, -85), -150.0], [Vector3(112, 2.2, -45), 180.0], [Vector3(95, 2.2, -5), 160.0], [Vector3(70, 6.0, 28), 135.0],
	[Vector3(35, 12.0, 45), 95.0], [Vector3(5, 3.0, 30), 20.0],
]
const START := Vector3(0, 1.5, 0)

var _st := SurfaceTool.new()
var _body := StaticBody3D.new()
var _mat := StandardMaterial3D.new()
var _gate_looks: Array[MeshInstance3D] = []
var _next_mat := StandardMaterial3D.new()
var _gate_mat := StandardMaterial3D.new()


func _ready() -> void:
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.vertex_color_use_as_albedo = true
	_mat.vertex_color_is_srgb = true
	_mat.albedo_texture = _grid()
	_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	for m: StandardMaterial3D in [_next_mat, _gate_mat]:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_next_mat.albedo_color = Color(1.0, 0.45, 0.0)
	_gate_mat.albedo_color = Color(0.93, 0.93, 0.95)
	add_child(_body)
	var floor_shape := CollisionShape3D.new()
	floor_shape.shape = WorldBoundaryShape3D.new()
	_body.add_child(floor_shape)
	_ground()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_blocks()
	_show(_st.commit())
	_markers()
	for g: Array in GATES:
		_gate(g[0], deg_to_rad(g[1]))
	light_gate(0)


func light_gate(which: int) -> void:
	for i in _gate_looks.size():
		_gate_looks[i].material_override = _next_mat if i == which else _gate_mat


static func gate_frame(i: int) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(GATES[i][1])), GATES[i][0])


## True when the move from a to b goes through the opening, the right way.
static func through(i: int, a: Vector3, b: Vector3) -> bool:
	var f := gate_frame(i).affine_inverse()
	var p := f * a
	var q := f * b
	if p.z < 0.0 or q.z >= 0.0:
		return false
	var x := p.lerp(q, p.z / (p.z - q.z))
	return absf(x.x) < GATE / 2 and absf(x.y) < GATE / 2


func _show(mesh: Mesh) -> void:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = _mat
	add_child(m)


## Ten metres of grid.
func _grid() -> Texture2D:
	var n := 512
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	for y in n:
		for x in n:
			var mx := fmod(x * 10.0 / n, 1.0)
			var my := fmod(y * 10.0 / n, 1.0)
			var v := 0.90 if (int(x * 10.0 / n) + int(y * 10.0 / n)) % 2 == 0 else 0.82
			if mx < 0.05 or my < 0.05:
				v = 0.66
			if x < 10 or y < 10:
				v = 0.30
			img.set_pixel(x, y, Color(v, v, v))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _ground() -> void:
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 24
	var w := HALF * 2.0 / n
	for i in n:
		for k in n:
			var a := Vector3(-HALF + i * w, 0, -HALF + k * w)
			var c := Color(0.50, 0.66, 0.42) if (i + k) % 2 == 0 else Color(0.60, 0.73, 0.48)
			_quad(a + Vector3(0, 0, w), a + Vector3(w, 0, w), a + Vector3(w, 0, 0), a, c, w, w, 0.0)
	_show(_st.commit())


## Corners anticlockwise from bottom left, seen from outside.
func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, w: float, h: float, v0: float) -> void:
	var uv := [Vector2(0, -v0), Vector2(w, -v0), Vector2(w, -v0 - h), Vector2(0, -v0 - h)]
	var p := [a, b, c, d]
	for i: int in [0, 2, 1, 0, 3, 2]:
		_st.set_color(col)
		_st.set_uv(uv[i] / 10.0)
		_st.add_vertex(p[i])


## A solid block: middle of its underside, size, colour.
func _box(at: Vector3, size: Vector3, col: Color, turn := 0.0) -> void:
	var b := Basis(Vector3.UP, turn)
	var s := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	s.shape = bs
	s.transform = Transform3D(b, at + Vector3.UP * size.y / 2)
	_body.add_child(s)
	var x := size.x / 2
	var z := size.z / 2
	var y := 0.0
	var at_ := func(px: float, py: float, pz: float) -> Vector3: return at + b * Vector3(px, py, pz)
	while y < size.y - 0.001:               # bands that end at every fifth metre above the ground
		var top := minf((floorf((at.y + y) / 5.0 + 0.001) + 1.0) * 5.0 - at.y, size.y)
		var band := col if int((at.y + y) / 5.0 + 0.001) % 2 == 0 else col.darkened(0.28)
		var h := top - y
		_quad(at_.call(-x, y, z), at_.call(x, y, z), at_.call(x, top, z), at_.call(-x, top, z), band.darkened(0.10), size.x, h, at.y + y)
		_quad(at_.call(x, y, -z), at_.call(-x, y, -z), at_.call(-x, top, -z), at_.call(x, top, -z), band.darkened(0.18), size.x, h, at.y + y)
		_quad(at_.call(x, y, z), at_.call(x, y, -z), at_.call(x, top, -z), at_.call(x, top, z), band.darkened(0.30), size.z, h, at.y + y)
		_quad(at_.call(-x, y, -z), at_.call(-x, y, z), at_.call(-x, top, z), at_.call(-x, top, -z), band.darkened(0.36), size.z, h, at.y + y)
		y = top
	_quad(at_.call(-x, size.y, z), at_.call(x, size.y, z), at_.call(x, size.y, -z), at_.call(-x, size.y, -z), col.lightened(0.15), size.x, size.z, 0.0)
	_quad(at_.call(-x, 0, -z), at_.call(x, 0, -z), at_.call(x, 0, z), at_.call(-x, 0, z), col.darkened(0.5), size.x, size.z, 0.0)


func _blocks() -> void:
	# Four tall towers, one colour each: seen from everywhere, they say which way is which.
	_box(Vector3(0, 0, -230), Vector3(12, 70, 12), Color(0.90, 0.25, 0.20))      # red: ahead of the start
	_box(Vector3(230, 0, 0), Vector3(12, 70, 12), Color(0.25, 0.45, 0.95))       # blue: right
	_box(Vector3(0, 0, 230), Vector3(12, 70, 12), Color(0.95, 0.80, 0.15))       # yellow: behind
	_box(Vector3(-230, 0, 0), Vector3(12, 70, 12), Color(0.70, 0.30, 0.85))      # purple: left
	# An open building to fly through: three floors, pillars every 8 m.
	var grey := Color(0.72, 0.72, 0.76)
	for f in 4:
		_box(Vector3(-70, f * 5.0 + 4.6, -60), Vector3(34, 0.4, 26), grey)
	for i in 5:
		for k in 4:
			if f_pillar(i, k):
				_box(Vector3(-70 + (i - 2) * 8.0, 0, -60 + (k - 1.5) * 8.0), Vector3(0.7, 19.6, 0.7), Color(0.85, 0.60, 0.35))
	# Two towers with a gap, for dives.
	_box(Vector3(-64, 0, 20), Vector3(8, 40, 8), Color(0.55, 0.70, 0.85))
	_box(Vector3(-50, 0, 20), Vector3(8, 40, 8), Color(0.55, 0.70, 0.85))
	_box(Vector3(-57, 30, 20), Vector3(6, 2, 8), Color(0.95, 0.55, 0.30))
	# Slalom poles, 12 m apart.
	for i in 9:
		_box(Vector3(-20, 0, 40 + i * 12.0), Vector3(0.5, 8, 0.5), Color(0.95, 0.35, 0.35) if i % 2 == 0 else Color(0.95, 0.95, 0.95))
	# A tunnel, 40 m long, 5 m wide, 4 m high.
	_box(Vector3(37.3, 0, 110), Vector3(0.6, 4, 40), Color(0.45, 0.75, 0.75))
	_box(Vector3(42.9, 0, 110), Vector3(0.6, 4, 40), Color(0.45, 0.75, 0.75))
	_box(Vector3(40.1, 4, 110), Vector3(6.2, 0.6, 40), Color(0.45, 0.75, 0.75))
	# A wall with windows: 3 m openings at two heights.
	for i in 5:
		_box(Vector3(-130 + i * 6.0, 0, 60), Vector3(3, 12, 1), Color(0.85, 0.75, 0.55))
	for i in 4:
		_box(Vector3(-127 + i * 6.0, 0, 60), Vector3(3, 1.5, 1), Color(0.75, 0.65, 0.45))
		_box(Vector3(-127 + i * 6.0, 4.5, 60), Vector3(3, 3, 1), Color(0.75, 0.65, 0.45))
		_box(Vector3(-127 + i * 6.0, 10.5, 60), Vector3(3, 1.5, 1), Color(0.75, 0.65, 0.45))
	# Loose blocks further out, always the same ones.
	var r := RandomNumberGenerator.new()
	r.seed = 5
	for i in 60:
		var a := r.randf() * TAU
		var d := r.randf_range(170, 420)
		var at := Vector3(cos(a) * d, 0, sin(a) * d)
		if absf(at.x) < 20 or absf(at.z) < 20:
			continue
		var s := r.randf_range(4, 14)
		_box(at, Vector3(s, r.randf_range(4, 25), s), Color.from_hsv(r.randf(), 0.25, 0.85), r.randf() * PI)


## The middle of the building is left open.
func f_pillar(i: int, k: int) -> bool:
	return i == 0 or i == 4 or k == 0 or k == 3


## Knee-high posts all over the field: they rush past, so speed and height can be seen near the ground. Nothing hits them.
func _markers() -> void:
	var box := BoxMesh.new()
	box.size = Vector3(0.15, 0.6, 0.15)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = box
	var n := 40
	mm.instance_count = n * n
	for i in n:
		for k in n:
			mm.set_instance_transform(i * n + k, Transform3D(Basis.IDENTITY, Vector3((i - n / 2) * 10.0 + 5.0, 0.3, (k - n / 2) * 10.0 + 5.0)))
	var m := MultiMeshInstance3D.new()
	m.multimesh = mm
	m.material_override = _gate_mat
	add_child(m)


func _gate(at: Vector3, turn: float) -> void:
	var frame := Transform3D(Basis(Vector3.UP, turn), at)
	var arm := GATE / 2 + BAR / 2
	var parts := [[Vector3(-arm, 0, 0), Vector3(BAR, GATE + BAR * 2, BAR)], [Vector3(arm, 0, 0), Vector3(BAR, GATE + BAR * 2, BAR)],
		[Vector3(0, arm, 0), Vector3(GATE, BAR, BAR)], [Vector3(0, -arm, 0), Vector3(GATE, BAR, BAR)]]
	var foot := at.y - arm - BAR / 2
	if foot > 0.3:                          # legs down to the ground
		for side: float in [-arm, arm]:
			parts.append([Vector3(side, -at.y + foot / 2, 0), Vector3(0.12, foot, 0.12)])
	var st := SurfaceTool.new()
	for p: Array in parts:
		var b := BoxMesh.new()
		b.size = p[1]
		st.append_from(b, 0, Transform3D(Basis.IDENTITY, p[0]))
		var s := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = p[1]
		s.shape = bs
		s.transform = frame * Transform3D(Basis.IDENTITY, p[0])
		_body.add_child(s)
	var m := MeshInstance3D.new()
	m.mesh = st.commit()
	m.transform = frame
	add_child(m)
	_gate_looks.append(m)
