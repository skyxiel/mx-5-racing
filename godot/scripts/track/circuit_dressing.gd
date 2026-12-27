class_name CircuitDressing
extends Node3D
## Plain trackside for a sketched circuit: a steel barrier each side (solid) and a name board at each named corner.
## Where the barriers stand is in the circuit's json (barrier_left_m / barrier_right_m, metres outside the road edge, 0 = none).

const HEIGHT := 0.75          ## [m] ASSUMED, like a road-side steel barrier
const THICK := 0.5            ## [m] half-width of the solid part: thick, so a fast car cannot step over it in one tick
const OPEN_VERGE := 14.0      ## [m] where there are no barriers (Dunsfold, an airfield)
const GRASS := Color(0.17, 0.27, 0.10)   ## the same as TerrainBuilder.cs
const GREY := Color(0.62, 0.64, 0.66)

var solids := 0
var boards := 0


func build(track: TrackGeometry, obstacles: RefCounted) -> void:
	_verge(track, 1.0)
	_verge(track, -1.0)
	var every := int(track.meta.get("barrier_every", 2))
	for side: Array in [["barrier_left_m", 1.0], ["barrier_right_m", -1.0]]:
		_barrier(track, track.meta.get(side[0], []), every, side[1], obstacles)
	for c: Dictionary in track.meta.get("corners", []):
		_board(track, c, every)


func _point(track: TrackGeometry, i: int, sign_: float, off: float) -> Vector3:
	var half := track.half_width_left[i] if sign_ > 0.0 else track.half_width_right[i]
	return track.points[i] + track.left_normal(i) * sign_ * (half + off)


## Grass from the road edge to just behind the barrier, at the height the physics uses there (level with the road edge),
## then down into the land, which is coarser and lies lower.
func _verge(track: TrackGeometry, sign_: float) -> void:
	var offs: Array = track.meta.get("barrier_left_m" if sign_ > 0.0 else "barrier_right_m", [])
	var every := int(track.meta.get("barrier_every", 2))
	var n := track.size()
	var rows: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array(), PackedVector3Array()]
	for i in n:
		var o := float(offs[(i / every) % offs.size()]) if not offs.is_empty() else 0.0
		var w := o + 0.6 if o > 0.0 else (OPEN_VERGE if String(track.meta.get("name", "")) == "Dunsfold" else 1.5)
		var p := _point(track, i, sign_, w)
		var out := track.left_normal(i) * sign_
		rows[0].append(_point(track, i, sign_, -0.3))
		rows[1].append(p)
		rows[2].append(p + out * 1.2 + Vector3.DOWN * 0.9)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n:
		var j := (i + 1) % n
		for r in 2:
			var quad: Array = [rows[r][i], rows[r + 1][i], rows[r + 1][j], rows[r][i], rows[r + 1][j], rows[r][j]]
			if sign_ < 0.0:                                   # the front of the sheet must face up, or the sun lights it from below
				quad.reverse()
			for v: Vector3 in quad:
				st.set_normal(Vector3.UP)
				st.add_vertex(v)
	var mi := MeshInstance3D.new()
	mi.name = "Verge" + ("Left" if sign_ > 0.0 else "Right")
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.albedo_color = GRASS
	m.roughness = 1.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	add_child(mi)


func _barrier(track: TrackGeometry, offs: Array, every: int, sign_: float, obstacles: RefCounted) -> void:
	if offs.is_empty():
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var any := false
	for k in offs.size():
		var o1 := float(offs[k])
		var o2 := float(offs[(k + 1) % offs.size()])
		if o1 <= 0.0 or o2 <= 0.0 or absf(o1 - o2) > 3.0:
			continue
		var i := k * every
		var a := _point(track, i, sign_, o1)
		var b := _point(track, ((k + 1) % offs.size()) * every, sign_, o2)
		var along := b - a
		along.y = 0.0
		if along.length() < 0.2:
			continue
		var out := Vector3.UP.cross(along.normalized()) * sign_       # away from the road
		if out.dot(track.left_normal(i)) * sign_ < 0.0:
			out = -out
		_beam(st, a, b, out, 0.35, HEIGHT, 0.08)
		if k % 2 == 0:
			_beam(st, a + out * 0.08, a + out * 0.08 + along.normalized() * 0.12, out, -0.4, HEIGHT - 0.08, 0.12)
		any = true
		solids += 1
		if obstacles != null:
			obstacles.AddBox((a + b) * 0.5 + out * THICK, atan2(along.x, along.z), along.length() * 0.5 + 0.1, THICK)
	if not any:
		return
	var mi := MeshInstance3D.new()
	mi.name = "Barrier" + ("Left" if sign_ > 0.0 else "Right")
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.albedo_color = GREY
	m.metallic = 0.3
	m.roughness = 0.55
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	add_child(mi)


## A box between two ground points, from lo to hi above them and `deep` thick away from the road (no underside).
func _beam(st: SurfaceTool, a: Vector3, b: Vector3, out: Vector3, lo: float, hi: float, deep: float) -> void:
	var l := Vector3.UP * lo
	var h := Vector3.UP * hi
	var d := out * deep
	for f: Array in [[a + l, b + l, b + h, a + h, -out], [a + l + d, b + l + d, b + h + d, a + h + d, out], [a + h, b + h, b + h + d, a + h + d, Vector3.UP]]:
		for n: int in [0, 1, 2, 0, 2, 3]:
			st.set_normal(f[4])
			st.add_vertex(f[n])


## Name board before the corner, behind the barrier on the outside, facing the cars that arrive.
func _board(track: TrackGeometry, c: Dictionary, every: int) -> void:
	var ds := track.length / track.size()
	var i := posmod(int((float(c.s_m) - 40.0) / ds), track.size())
	var sign_ := -1.0 if String(c.dir) == "left" else 1.0
	var offs: Array = track.meta.get("barrier_left_m" if sign_ > 0.0 else "barrier_right_m", [])
	var off := float(offs[(i / every) % offs.size()]) if not offs.is_empty() else 0.0
	if off > 0.0 and off < 8.0:
		return                                     # another stretch of road is right behind it
	var t := track.tangents[i]
	var board := Node3D.new()
	board.transform = Transform3D(Basis(Vector3.UP, atan2(-t.x, -t.z)), _point(track, i, sign_, maxf(off, 5.0) + 2.0))
	var text := Label3D.new()
	text.text = String(c.name)
	text.font_size = 72
	text.pixel_size = 0.007
	text.outline_size = 0
	text.modulate = Color(0.95, 0.95, 0.95)
	text.position = Vector3(0, 2.0, 0.06)
	var w := maxf(1.6, 0.28 * text.text.length() + 0.6)
	_part(board, Vector3(w, 0.9, 0.08), Vector3(0, 2.0, 0), Color(0.05, 0.18, 0.32))
	for x: float in [-0.4 * w, 0.4 * w]:
		_part(board, Vector3(0.08, 2.4, 0.08), Vector3(x, 0.8, -0.06), GREY)
	board.add_child(text)
	add_child(board)
	boards += 1


func _part(parent: Node3D, size: Vector3, at: Vector3, colour: Color) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = at
	var m := StandardMaterial3D.new()
	m.albedo_color = colour
	mi.material_override = m
	parent.add_child(mi)
