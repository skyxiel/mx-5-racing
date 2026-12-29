class_name CarMeshKit
extends RefCounted
## Small procedural mesh toolkit for the car model (no Blender in the project).
##
## Collects triangles per material key and commits them as one ArrayMesh with
## one surface per material, so a whole static part (body, interior) is a few
## draw calls. Everything is built from indexed grids (lofts, lathes, tubes,
## boxes) with area-weighted smooth normals; hard edges come from separate grids.
##
## Winding: Godot treats clockwise triangles as front faces, so a face normal is
## (c - a) x (b - a). The car materials are double-sided anyway (Godot flips the
## normal on back faces), so lighting stays right whichever way a grid runs.


class Part:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var idx := PackedInt32Array()


var _parts := {}          ## key -> Part
var materials := {}       ## key -> Material
var coarser := true                          ## make coarser versions for a distance (not for small letters: they fall apart)
var _origin: CarMeshKit   ## the kit this one shares its triangles with
var _shared: ArrayMesh    ## on an origin: the one mesh all its copies show


func _part(key: StringName) -> Part:
	if not _parts.has(key):
		_parts[key] = Part.new()
	return _parts[key]


## Append indexed triangles, transformed by xf (a mirroring xf flips the winding back).
func add_tris(key: StringName, verts: PackedVector3Array, normals: PackedVector3Array,
		idx: PackedInt32Array, xf := Transform3D.IDENTITY) -> void:
	var p := _part(key)
	var base := p.verts.size()
	var nb := xf.basis.inverse().transposed()
	for v in verts:
		p.verts.append(xf * v)
	for n in normals:
		p.normals.append((nb * n).normalized())
	var flip := xf.basis.determinant() < 0.0
	for t in range(0, idx.size(), 3):
		if flip:
			p.idx.append(base + idx[t]); p.idx.append(base + idx[t + 2]); p.idx.append(base + idx[t + 1])
		else:
			p.idx.append(base + idx[t]); p.idx.append(base + idx[t + 1]); p.idx.append(base + idx[t + 2])


## Grid of rows (each a PackedVector3Array of equal length) -> smooth-shaded triangles.
## close_u joins the last column back to the first (closed rings).
func grid(key: StringName, rows: Array, xf := Transform3D.IDENTITY, close_u := false) -> void:
	var nr := rows.size()
	if nr < 2:
		return
	var nc: int = (rows[0] as PackedVector3Array).size()
	var verts := PackedVector3Array()
	for r: PackedVector3Array in rows:
		verts.append_array(r)
	var idx := PackedInt32Array()
	var cols := nc if close_u else nc - 1
	for r in nr - 1:
		for c in cols:
			var c1 := (c + 1) % nc
			var a := r * nc + c
			var b := r * nc + c1
			var d := (r + 1) * nc + c
			var e := (r + 1) * nc + c1
			idx.append_array([a, b, e, a, e, d])
	add_tris(key, verts, smooth_normals(verts, idx), idx, xf)


static func smooth_normals(verts: PackedVector3Array, idx: PackedInt32Array) -> PackedVector3Array:
	var n := PackedVector3Array()
	n.resize(verts.size())
	for t in range(0, idx.size(), 3):
		var a := verts[idx[t]]
		var fn := (verts[idx[t + 2]] - a).cross(verts[idx[t + 1]] - a)
		n[idx[t]] += fn
		n[idx[t + 1]] += fn
		n[idx[t + 2]] += fn
	for i in n.size():
		n[i] = n[i].normalized() if n[i].length_squared() > 1e-14 else Vector3.UP
	return n


## Surface of revolution about the local X axis. profile: (radius, x) pairs.
## a0..a1: angle range [rad] measured from +Y towards +Z.
func lathe(key: StringName, profile: PackedVector2Array, segments: int, xf := Transform3D.IDENTITY,
		a0 := 0.0, a1 := TAU) -> void:
	var full := is_equal_approx(a1 - a0, TAU)
	var rows: Array = []
	var n := segments if full else segments + 1
	for s in n:
		var a := a0 + (a1 - a0) * s / segments
		var row := PackedVector3Array()
		for p in profile:
			row.append(Vector3(p.y, p.x * cos(a), p.x * sin(a)))
		rows.append(row)
	if full:
		rows.append(rows[0])
	grid(key, rows, xf)


## Closed cylinder along local X (hard edges at the caps).
func cylinder(key: StringName, r: float, length: float, segments: int, xf := Transform3D.IDENTITY) -> void:
	var h := length * 0.5
	lathe(key, PackedVector2Array([Vector2(r, -h), Vector2(r, h)]), segments, xf)
	lathe(key, PackedVector2Array([Vector2(0.0, h), Vector2(r, h)]), segments, xf)
	lathe(key, PackedVector2Array([Vector2(r, -h), Vector2(0.0, -h)]), segments, xf)


## Tube of radius r along a polyline (parallel-transport frames, open ends).
func tube(key: StringName, path: PackedVector3Array, r: float, sides := 8, xf := Transform3D.IDENTITY) -> void:
	var rows: Array = []
	var prev_n := Vector3.ZERO
	for i in path.size():
		var t := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		var nrm: Vector3
		if prev_n == Vector3.ZERO:
			nrm = t.cross(Vector3.UP if absf(t.y) < 0.9 else Vector3.RIGHT).normalized()
		else:
			nrm = (prev_n - t * prev_n.dot(t)).normalized()
		prev_n = nrm
		var bn := t.cross(nrm)
		var row := PackedVector3Array()
		for s in sides + 1:
			var a := TAU * s / sides
			row.append(path[i] + (nrm * cos(a) + bn * sin(a)) * r)
		rows.append(row)
	grid(key, rows, xf)


## Box of the given size centred on xf's origin (6 flat faces).
func box(key: StringName, size: Vector3, xf := Transform3D.IDENTITY) -> void:
	var h := size * 0.5
	var faces := [
		[Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)],
		[Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0)],
		[Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(1, 0, 0)],
		[Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1)],
		[Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)],
		[Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0)],
	]
	for f in faces:
		var n: Vector3 = f[0]
		var u: Vector3 = f[1]
		var v: Vector3 = f[2]
		var c := n * h
		var hu := u * h
		var hv := v * h
		grid(key, [PackedVector3Array([c - hu - hv, c + hu - hv]), PackedVector3Array([c - hu + hv, c + hu + hv])], xf)


## Box with bevelled/rounded edges (bevel radius b, `seg` steps per quarter turn; 1 = chamfer).
func rbox(key: StringName, size: Vector3, b: float, xf := Transform3D.IDENTITY, seg := 2) -> void:
	var h := size * 0.5
	b = minf(b, minf(h.x, minf(h.y, h.z)) * 0.98)
	var core := h - Vector3(b, b, b)
	var verts := PackedVector3Array()
	var nrm := PackedVector3Array()
	var nc := 4 * (seg + 1)
	for half in 2:
		var sz := 1.0 if half == 0 else -1.0
		for r in seg + 1:
			var phi := PI * 0.5 * r / seg if half == 0 else PI * 0.5 * (1.0 + float(r) / seg)
			for q in 4:
				var cx := 1.0 if q == 0 or q == 3 else -1.0
				var cy := 1.0 if q < 2 else -1.0
				for s in seg + 1:
					var th := PI * 0.5 * (q + float(s) / seg)
					var n := Vector3(sin(phi) * cos(th), sin(phi) * sin(th), cos(phi))
					nrm.append(n)
					verts.append(Vector3(cx * core.x, cy * core.y, sz * core.z) + n * b)
	var tris := PackedInt32Array()
	var rows := 2 * (seg + 1)
	for r in rows - 1:
		for c in nc:
			var a := r * nc + c
			var bb := r * nc + (c + 1) % nc
			tris.append_array([a, bb, bb + nc, a, bb + nc, a + nc])
	for row in [0, rows - 1]:   # end faces: the ring of a pole row is the flat face's four corners
		var o: int = row * nc
		var st := seg + 1
		tris.append_array([o, o + st, o + 2 * st, o, o + 2 * st, o + 3 * st])
	# Drop degenerate triangles, wind the rest so the front face is the outside.
	var idx := PackedInt32Array()
	for t in range(0, tris.size(), 3):
		var fn := (verts[tris[t + 2]] - verts[tris[t]]).cross(verts[tris[t + 1]] - verts[tris[t]])
		if fn.length_squared() < 1e-16:
			continue
		if fn.dot(nrm[tris[t]] + nrm[tris[t + 1]] + nrm[tris[t + 2]]) >= 0.0:
			idx.append_array([tris[t], tris[t + 1], tris[t + 2]])
		else:
			idx.append_array([tris[t], tris[t + 2], tris[t + 1]])
	add_tris(key, verts, nrm, idx, xf)


## Rounded-rectangle outline (half sizes hx, hy, corner radius r), closed, for lofts with grid(close_u).
static func rounded_rect(hx: float, hy: float, r: float, seg := 3) -> PackedVector2Array:
	r = minf(r, minf(hx, hy))
	var o := PackedVector2Array()
	for q in 4:
		var c := Vector2((hx - r) * (1.0 if q == 0 or q == 3 else -1.0), (hy - r) * (1.0 if q < 2 else -1.0))
		for s in seg + 1:
			o.append(c + Vector2.from_angle(PI * 0.5 * (q + float(s) / seg)) * r)
	return o


## Ring of a 2D outline (scaled) placed at height z, for lofts along local Z.
static func ring_at(o: PackedVector2Array, z: float, scale := 1.0, shift := Vector2.ZERO) -> PackedVector3Array:
	var r := PackedVector3Array()
	for p in o:
		r.append(Vector3(p.x * scale + shift.x, p.y * scale + shift.y, z))
	return r


## Tube of radius r bent round the local Z axis at radius ring_r, angles from +Y towards +X.
func arc(key: StringName, ring_r: float, r: float, a0: float, a1: float, steps: int, sides := 8,
		xf := Transform3D.IDENTITY) -> void:
	var path := PackedVector3Array()
	for s in steps + 1:
		var a := lerpf(a0, a1, float(s) / steps)
		path.append(Vector3(ring_r * sin(a), ring_r * cos(a), 0.0))
	tube(key, path, r, sides, xf)


## Flat cap: fan from the ring's centroid (degenerate second row).
## normal: the cap's flat normal (smoothing a fan over a concave outline would shade badly).
func cap(key: StringName, ring: PackedVector3Array, normal: Vector3, xf := Transform3D.IDENTITY) -> void:
	var c := Vector3.ZERO
	for p in ring:
		c += p
	c /= ring.size()
	var verts := ring.duplicate()
	verts.append(c)
	var ci := ring.size()
	var idx := PackedInt32Array()
	var nrm := PackedVector3Array()
	# Wind the fan so its front face (clockwise) is the side `normal` points to.
	var area := Vector3.ZERO
	for i in ring.size():
		area += (c - ring[i]).cross(ring[(i + 1) % ring.size()] - ring[i])
	var fwd := area.dot(normal) >= 0.0
	for i in ring.size():
		nrm.append(normal)
		if fwd:
			idx.append_array([i, (i + 1) % ring.size(), ci])
		else:
			idx.append_array([i, ci, (i + 1) % ring.size()])
	nrm.append(normal)
	add_tris(key, verts, nrm, idx, xf)


## Cuts a hole into a part, exactly along the outline (no jagged edge, however coarse the mesh).
## axis: the direction the outline is projected along; hole is in (z, y) for 0, (x, z) for 1, (x, y) for 2.
## zone: only triangles whose middle lies in it are touched. into: where the cut-out pieces go ("" = thrown away).
func cut(key: StringName, axis: int, hole: PackedVector2Array, zone: AABB, into := &"") -> void:
	if not _parts.has(key):
		return
	var p: Part = _parts[key]
	var keep := PackedInt32Array()
	var box := _bounds(hole)
	for t in range(0, p.idx.size(), 3):
		_cut_tri(p, [p.idx[t], p.idx[t + 1], p.idx[t + 2]], axis, hole, box, zone, keep, into, 0)
	p.idx = keep
	_drop_unused(p)


static func _drop_unused(p: Part) -> void:
	var at := {}
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	for i in p.idx.size():
		var old := p.idx[i]
		if not at.has(old):
			at[old] = v.size()
			v.append(p.verts[old])
			n.append(p.normals[old])
		p.idx[i] = at[old]
	p.verts = v
	p.normals = n


static func _bounds(poly: PackedVector2Array) -> Rect2:
	var r := Rect2(poly[0], Vector2.ZERO)
	for v in poly:
		r = r.expand(v)
	return r


static func _flat(v: Vector3, axis: int) -> Vector2:
	return Vector2(v.z, v.y) if axis == 0 else (Vector2(v.x, v.z) if axis == 1 else Vector2(v.x, v.y))


func _cut_tri(p: Part, i: Array, axis: int, hole: PackedVector2Array, box: Rect2, zone: AABB, keep: PackedInt32Array, into: StringName, depth: int) -> void:
	var a := _flat(p.verts[i[0]], axis)
	var b := _flat(p.verts[i[1]], axis)
	var c := _flat(p.verts[i[2]], axis)
	var tri := PackedVector2Array([a, b, c])
	if not box.intersects(_bounds(tri), true) or not zone.has_point((p.verts[i[0]] + p.verts[i[1]] + p.verts[i[2]]) / 3.0):
		keep.append_array(i)
		return
	var area := (b - a).cross(c - a)
	if absf(area) < 1e-8:                       # edge-on: in or out as a whole
		if not Geometry2D.is_point_in_polygon((a + b + c) / 3.0, hole):
			keep.append_array(i)
		return
	var out := Geometry2D.clip_polygons(tri, hole)
	for o in out:
		if Geometry2D.is_polygon_clockwise(o) and out.size() > 1 and depth < 4:   # the hole lies inside this triangle: quarter it
			var m := [_mid(p, i[0], i[1]), _mid(p, i[1], i[2]), _mid(p, i[2], i[0])]
			for q: Array in [[i[0], m[0], m[2]], [m[0], i[1], m[1]], [m[2], m[1], i[2]], [m[0], m[1], m[2]]]:
				_cut_tri(p, q, axis, hole, box, zone, keep, into, depth + 1)
			return
	for o in out:
		_emit(p, i, tri, area, o, p, keep)
	if into != &"":
		var q := _part(into)
		for o in Geometry2D.intersect_polygons(tri, hole):
			_emit(p, i, tri, area, o, q, q.idx)


func _mid(p: Part, a: int, b: int) -> int:
	p.verts.append((p.verts[a] + p.verts[b]) * 0.5)
	p.normals.append((p.normals[a] + p.normals[b]).normalized())
	return p.verts.size() - 1


## Adds the flat polygon `poly`, lying in triangle i of `from`, to `to`: heights and normals are interpolated.
func _emit(from: Part, i: Array, tri: PackedVector2Array, area: float, poly: PackedVector2Array, to: Part, idx: PackedInt32Array) -> void:
	var t := Geometry2D.triangulate_polygon(poly)
	if t.is_empty():
		return
	var base := to.verts.size()
	for v in poly:
		var w1 := (v - tri[0]).cross(tri[2] - tri[0]) / area
		var w2 := (tri[1] - tri[0]).cross(v - tri[0]) / area
		var w0 := 1.0 - w1 - w2
		to.verts.append(from.verts[i[0]] * w0 + from.verts[i[1]] * w1 + from.verts[i[2]] * w2)
		to.normals.append((from.normals[i[0]] * w0 + from.normals[i[1]] * w1 + from.normals[i[2]] * w2).normalized())
	for n in range(0, t.size(), 3):
		var turned := ((poly[t[n + 1]] - poly[t[n]]).cross(poly[t[n + 2]] - poly[t[n]]) > 0.0) != (area > 0.0)
		idx.append_array([base + t[n], base + t[n + 2 if turned else n + 1], base + t[n + 1 if turned else n + 2]])


## Band of the given width along an open 2D line, as outlines for cut().
static func band(line: PackedVector2Array, width: float) -> Array[PackedVector2Array]:
	return Geometry2D.offset_polyline(line, width * 0.5, Geometry2D.JOIN_MITER, Geometry2D.END_BUTT)


## Section (x across, y out) swept along a path; `out` is the direction its y points to.
func sweep(key: StringName, path: PackedVector3Array, section: PackedVector2Array, out: Vector3, xf := Transform3D.IDENTITY) -> void:
	var rows := []
	for i in path.size():
		var t := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		var side := t.cross(out).normalized()
		var up := side.cross(t)
		var row := PackedVector3Array()
		for p in section:
			row.append(path[i] + side * p.x + up * p.y)
		rows.append(row)
	grid(key, rows, xf, true)


## Flat text standing on xf's plane (x right, y up, facing +z), `height` metres to the em, centred.
func text(key: StringName, what: String, height: float, xf := Transform3D.IDENTITY) -> void:
	for a: Array in [text_arrays(what, height)]:
		add_tris(key, a[0], a[1], a[2], xf)


static func text_arrays(what: String, height: float) -> Array:
	var tm := TextMesh.new()
	tm.text = what
	tm.font_size = 32
	tm.pixel_size = height / 32.0
	tm.depth = 0.0
	tm.curve_step = 4.0
	var arr := tm.get_mesh_arrays()
	return [arr[Mesh.ARRAY_VERTEX], arr[Mesh.ARRAY_NORMAL], arr[Mesh.ARRAY_INDEX]]


## A copy that shares the triangles, for the next car of the same kind: only its materials differ.
func share(mats: Dictionary) -> CarMeshKit:
	var k := CarMeshKit.new()
	k._parts = _parts
	k.materials = mats
	k._origin = self
	return k


## Node showing this kit. Equal parts all use one mesh in the graphics memory, whether the kits were made with share() or
## built again (the wheels of a car, the same build on every rival), with coarser versions that Godot picks by itself when
## the car is small on screen; the colours are set per node.
func node(node_name: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var from := self if _origin == null else _origin
	if from._shared == null:
		from._shared = from._common_mesh()
	mi.mesh = from._shared
	for s in mi.mesh.get_surface_count():
		mi.set_surface_override_material(s, materials.get(StringName(from._shared.surface_get_name(s))))
	return mi


static var _common := {}  ## fingerprint of the triangles -> WeakRef to the mesh that shows them


func _common_mesh() -> ArrayMesh:
	var print_ := [coarser]
	for k: StringName in _parts:
		var p: Part = _parts[k]
		if not p.idx.is_empty():
			print_.append_array([k, p.verts.size(), p.idx.size(), hash(p.verts), hash(p.normals), hash(p.idx)])
	var mesh: ArrayMesh = (_common[print_] as WeakRef).get_ref() if _common.has(print_) else null
	if mesh != null:
		return mesh
	var im := ImporterMesh.new()
	for k: StringName in _parts:
		if not (_parts[k] as Part).idx.is_empty():
			im.add_surface(Mesh.PRIMITIVE_TRIANGLES, _arrays(_parts[k]), [], {}, null, String(k))
	if coarser and im.get_surface_count() > 0:
		im.generate_lods(60.0, -1.0, [])
	mesh = im.get_mesh() if im.get_surface_count() > 0 else ArrayMesh.new()
	_common[print_] = weakref(mesh)
	return mesh


func triangle_count() -> int:
	var n := 0
	for k: StringName in _parts:
		n += (_parts[k] as Part).idx.size() / 3
	return n


func commit() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for k: StringName in _parts:
		var p: Part = _parts[k]
		if p.idx.is_empty():
			continue
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _arrays(p))
		var s := mesh.get_surface_count() - 1
		mesh.surface_set_name(s, String(k))
		if materials.has(k):
			mesh.surface_set_material(s, materials[k])
	return mesh


static func _arrays(p: Part) -> Array:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = p.verts
	arrays[Mesh.ARRAY_NORMAL] = p.normals
	arrays[Mesh.ARRAY_INDEX] = p.idx
	return arrays
