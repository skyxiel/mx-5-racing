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
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = p.verts
		arrays[Mesh.ARRAY_NORMAL] = p.normals
		arrays[Mesh.ARRAY_INDEX] = p.idx
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var s := mesh.get_surface_count() - 1
		mesh.surface_set_name(s, String(k))
		if materials.has(k):
			mesh.surface_set_material(s, materials[k])
	return mesh
