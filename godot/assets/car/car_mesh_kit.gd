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
