class_name TrackMesh
extends RefCounted
## One batch of simple coloured shapes that becomes a single mesh, for things beside a track. Work in a local frame:
## set `at` (x right, y up, z towards the reader), then add shapes. Painted text comes from labels, kept apart.

var st := SurfaceTool.new()
var at := Transform3D.IDENTITY
var count := 0


func _init() -> void:
	st.begin(Mesh.PRIMITIVE_TRIANGLES)


## Stand at p, looking along `face`.
func stand(p: Vector3, face: Vector3) -> TrackMesh:
	at = Transform3D(Basis(Vector3.UP, atan2(face.x, face.z)), p)
	return self


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, out: Vector3, col: Color) -> void:
	CircuitDressing._quad(st, [at * a, at * b, at * c, at * d], at.basis * out, col)
	count += 1


## Box with its middle at `mid`.
func box(size: Vector3, mid: Vector3, col: Color, under := false) -> void:
	var h := size * 0.5
	for ax in 3:
		for s: float in [1.0, -1.0]:
			if ax == 1 and s < 0.0 and not under:
				continue
			var u := (ax + 1) % 3
			var w := (ax + 2) % 3
			var n := Vector3.ZERO
			n[ax] = s
			var v: Array[Vector3] = []
			for q: Array in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
				var p := mid
				p[ax] += s * h[ax]
				p[u] += q[0] * h[u]
				p[w] += q[1] * h[w]
				v.append(p)
			quad(v[0], v[1], v[2], v[3], n, col)


## Upright or lying round bar: from a to b, radii ra and rb.
func bar(a: Vector3, b: Vector3, ra: float, rb: float, col: Color, sides := 6, cap := true) -> void:
	var d := (b - a).normalized()
	var u := d.cross(Vector3.RIGHT if absf(d.x) < 0.8 else Vector3.UP).normalized()
	var w := d.cross(u)
	for k in sides:
		var p := u * cos(TAU * k / sides) + w * sin(TAU * k / sides)
		var q := u * cos(TAU * (k + 1) / sides) + w * sin(TAU * (k + 1) / sides)
		quad(a + p * ra, a + q * ra, b + q * rb, b + p * rb, p + q, col)
		if cap and rb > 0.0:
			quad(b, b + p * rb, b + q * rb, b, d, col)


## Flat round disc facing `out`, e.g. a sign.
func disc(mid: Vector3, r: float, out: Vector3, col: Color, sides := 16) -> void:
	var u := out.cross(Vector3.UP).normalized()
	var w := out.cross(u).normalized()
	for k in range(0, sides, 2):
		var p: Array[Vector3] = []
		for j in 3:
			var t := TAU * (k + j) / sides
			p.append(mid + (u * cos(t) + w * sin(t)) * r)
		quad(mid, p[0], p[1], p[2], out, col)


func mesh() -> ArrayMesh:
	return st.commit()


## Adds the batch to `parent`. seen = how far away it is still drawn, from its middle; 0 = always.
func finish(parent: Node3D, name_: String, seen := 0.0, shadow := true, mat: Material = null) -> MeshInstance3D:
	if count == 0:
		return null
	var mi := MeshInstance3D.new()
	mi.name = name_
	mi.mesh = st.commit()
	mi.material_override = mat if mat != null else CircuitDressing._paint(Color.WHITE, 0.8)
	mi.visibility_range_end = seen
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi, true)
	return mi


## Lettering on a board (facing +z of `where`) or, laid flat, on the road.
static func text(parent: Node3D, words: String, where: Transform3D, high: float, ink: Color, seen := 250.0) -> Label3D:
	var l := Label3D.new()
	l.text = words
	l.font_size = 64
	l.pixel_size = high / 64.0
	l.outline_size = 0
	l.shaded = true
	l.double_sided = false
	l.modulate = ink
	l.transform = where
	l.visibility_range_end = seen
	parent.add_child(l)
	return l


## Many copies of one mesh, split into 250 m squares so that far ones are not drawn. items: [Transform3D, Color].
static func scatter(parent: Node3D, what: Mesh, items: Array, seen: float, shadow := true, rough := 0.8) -> void:
	var cells := {}
	for it: Array in items:
		var o: Vector3 = (it[0] as Transform3D).origin
		var key := Vector2i(floori(o.x / 250.0), floori(o.z / 250.0))
		if not cells.has(key):
			cells[key] = []
		(cells[key] as Array).append(it)
	var mat := CircuitDressing._paint(Color.WHITE, rough)
	for key: Vector2i in cells:
		var list: Array = cells[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = what
		mm.instance_count = list.size()
		for k in list.size():
			mm.set_instance_transform(k, list[k][0])
			mm.set_instance_color(k, list[k][1])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = mat
		mi.visibility_range_end = seen
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
