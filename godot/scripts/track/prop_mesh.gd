class_name PropMesh
extends TrackMesh
## TrackMesh for the detailed props: every face also carries a material code (prop.gdshader), and there are tools for tapered,
## rounded and lofted shapes. Set `mat`, then add shapes. Flat shaded on purpose: clean low poly.

enum { PLAIN, PAINT, GLASS, METAL, LAMP, TROUSERS, SKIN, HAIR, SCREEN, LIT, CLOTH }

const CELL := 50.0                          ## [m] near and far copies are switched per square of this size

static var _shared: ShaderMaterial
static var _pane: StandardMaterial3D

var mat := PLAIN
var see_through := false                    ## GLASS faces become real, clear windows in a surface of their own
var _clear: SurfaceTool


static func material() -> ShaderMaterial:
	if _shared == null:
		_shared = ShaderMaterial.new()
		_shared.shader = load("res://godot/assets/track/prop.gdshader")
	return _shared


static func clear_material() -> StandardMaterial3D:
	if _pane == null:
		_pane = StandardMaterial3D.new()
		_pane.albedo_color = Color(0.74, 0.86, 0.92, 0.26)
		_pane.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_pane.roughness = 0.08
		_pane.metallic_specular = 0.8
	return _pane


## As TrackMesh.quad, but the light uses the face's real direction; `out` only says which side is outside.
func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, out: Vector3, col: Color) -> void:
	var n := (c - a).cross(d - b)
	if n.length_squared() < 1e-14:
		return
	n = n.normalized()
	if n.dot(out) < 0.0:
		n = -n
	var world := (at.basis * n).normalized()
	var to := st
	if see_through and mat == GLASS:
		if _clear == null:
			_clear = SurfaceTool.new()
			_clear.begin(Mesh.PRIMITIVE_TRIANGLES)
		to = _clear
	var v: Array[Vector3] = [at * a, at * b, at * c, at * d]
	for tri: Array in [[0, 1, 2], [0, 2, 3]]:
		var x := (v[tri[1]] - v[tri[0]]).cross(v[tri[2]] - v[tri[0]])
		if x.length_squared() < 1e-14:
			continue                        # two corners in one place: a three-sided face
		if x.dot(world) > 0.0:
			tri = [tri[0], tri[2], tri[1]]
		for k: int in tri:
			to.set_color(col)
			to.set_uv(Vector2(mat, 0.0))
			to.set_normal(world)
			to.add_vertex(v[k])
	count += 1


## A pane on the four-sided face a b c d (a-b the lower edge, d-c the upper): from u0 to u1 along it, v0 to v1 up it, 1 cm proud.
func pane(f: Array[Vector3], u0: float, u1: float, v0: float, v1: float, out: Vector3, col: Color, proud := 0.012) -> void:
	var n := (f[2] - f[0]).cross(f[3] - f[1]).normalized()
	n = n if n.dot(out) > 0.0 else -n
	var p := func(u: float, v: float) -> Vector3: return f[0].lerp(f[1], u).lerp(f[3].lerp(f[2], u), v) + n * proud
	quad(p.call(u0, v0), p.call(u1, v0), p.call(u1, v1), p.call(u0, v1), out, col)


## Box whose lower and upper ends differ: middles, and sizes as (x, z).
func slab(low: Vector3, low_size: Vector2, high: Vector3, high_size: Vector2, col: Color, under := false) -> void:
	var lo: Array[Vector3] = []
	var hi: Array[Vector3] = []
	for q: Vector2 in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)]:
		lo.append(low + Vector3(q.x * low_size.x, 0, q.y * low_size.y))
		hi.append(high + Vector3(q.x * high_size.x, 0, q.y * high_size.y))
	for i in 4:
		var j := (i + 1) % 4
		quad(lo[i], lo[j], hi[j], hi[i], (lo[i] + lo[j]) * 0.5 - low, col)
	quad(hi[0], hi[1], hi[2], hi[3], high - low, col)
	if under:
		quad(lo[0], lo[1], lo[2], lo[3], low - high, col)


## Rounded body along a line. rings: [middle, half width, half height], in the plane at right angles to z.
func hull(rings: Array, sides: int, col: Color, caps := true) -> void:
	var ring := func(r: Array, k: int) -> Vector3:
		var a := TAU * (k + 0.5) / sides
		return (r[0] as Vector3) + Vector3(sin(a) * float(r[1]), cos(a) * float(r[2]), 0)
	for i in rings.size() - 1:
		var mid := ((rings[i][0] as Vector3) + (rings[i + 1][0] as Vector3)) * 0.5
		for k in sides:
			var a: Vector3 = ring.call(rings[i], k)
			var b: Vector3 = ring.call(rings[i], k + 1)
			var c: Vector3 = ring.call(rings[i + 1], k + 1)
			var d: Vector3 = ring.call(rings[i + 1], k)
			quad(a, b, c, d, (a + b + c + d) * 0.25 - mid, col)
	if caps:
		for e: Array in [[rings[0], rings[1]], [rings[-1], rings[-2]]]:
			var out := (e[0][0] as Vector3) - (e[1][0] as Vector3)
			for k in range(1, sides - 1):
				quad(ring.call(e[0], 0), ring.call(e[0], k), ring.call(e[0], k + 1), ring.call(e[0], 0), out, col)


## Wing, fin or blade from a (root) to b (tip): middles, chords along z, thicknesses along `thick`.
func plank(a: Vector3, b: Vector3, chord_a: float, chord_b: float, ta: float, tb: float, thick: Vector3, col: Color) -> void:
	var ring := func(p: Vector3, c: float, t: float) -> Array[Vector3]:
		return [p + Vector3(0, 0, c * 0.5), p + Vector3(0, 0, c * 0.12) + thick * t * 0.5, p - Vector3(0, 0, c * 0.5), p + Vector3(0, 0, c * 0.12) - thick * t * 0.5]
	var ra: Array[Vector3] = ring.call(a, chord_a, ta)
	var rb: Array[Vector3] = ring.call(b, chord_b, tb)
	for k in 4:
		var j := (k + 1) % 4
		quad(ra[k], ra[j], rb[j], rb[k], (ra[k] + ra[j]) * 0.5 - a, col)
	quad(rb[0], rb[1], rb[2], rb[3], b - a, col)


## Road wheel with its axle along x; `out` = -1 or 1, the side that shows. The rim's ten wedges alternate, which reads as five spokes.
func wheel(mid: Vector3, r: float, wide: float, out: float, rim: Color, near: bool) -> void:
	var was := mat
	mat = PLAIN
	var half := Vector3(wide * 0.5, 0, 0)
	bar(mid - half * out, mid + half * out, r, r * (0.96 if near else 1.0), Color(0.09, 0.09, 0.10), 14 if near else 7)
	mat = METAL
	var face := mid + (half + Vector3(0.006, 0, 0)) * out
	var sides := 20 if near else 6
	for k in sides:
		var a := TAU * k / sides
		var b := TAU * (k + 1) / sides
		var col := rim if not near or k % 4 < 2 else rim.darkened(0.72)
		quad(face, face + Vector3(0, cos(a), sin(a)) * r * 0.66, face + Vector3(0, cos(b), sin(b)) * r * 0.66, face, Vector3(out, 0, 0), col)
	mat = was


func mesh() -> ArrayMesh:
	st.set_material(material())
	var m := st.commit()
	if _clear != null:
		_clear.set_material(clear_material())
		_clear.commit(m)
	return m


func finish(parent: Node3D, name_: String, seen := 0.0, shadow := true, _look: Material = null) -> MeshInstance3D:
	if count == 0:
		return null
	var mi := MeshInstance3D.new()
	mi.name = name_
	mi.mesh = mesh()
	mi.visibility_range_end = seen
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi, true)
	return mi


## Many copies in small squares: `near` up to about `switch` metres, the plain `far` without a shadow beyond it and out to `seen`.
## items: [Transform3D, paint]. Without `far` the near mesh is used all the way.
static func spread(parent: Node3D, near: Mesh, far: Mesh, items: Array, switch: float, seen: float, shadow := true) -> void:
	var cells := {}
	for it: Array in items:
		var o: Vector3 = (it[0] as Transform3D).origin
		var key := Vector2i(floori(o.x / CELL), floori(o.z / CELL))
		if not cells.has(key):
			cells[key] = []
		(cells[key] as Array).append(it)
	for key: Vector2i in cells:
		var list: Array = cells[key]
		for part: Array in ([[near, 0.0, seen, shadow]] if far == null else [[near, 0.0, switch, shadow], [far, switch, seen, false]]):
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = part[0]
			mm.instance_count = list.size()
			for k in list.size():
				var where: Transform3D = list[k][0]
				var c: Color = list[k][1]
				mm.set_instance_transform(k, where)
				mm.set_instance_custom_data(k, Color(c.r, c.g, c.b, fposmod(where.origin.x * 0.731 + where.origin.z * 0.417, 1.0)))
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			mi.visibility_range_begin = part[1]
			mi.visibility_range_end = part[2]
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if part[3] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(mi)
