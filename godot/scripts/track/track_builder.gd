class_name TrackBuilder
extends Node3D
## Builds the road mesh and markings FROM the track geometry file, so what you
## see is exactly the surface the timing/off-track logic (and later the physics)
## uses. No hand-modelled road. Flat for now (the mini track has z = 0).

const ROAD_Y := 0.02          ## [m] lift above the grass to avoid z-fighting
const LINE_WIDTH := 0.25      ## [m] painted edge line, PLACEHOLDER
const KERB_WIDTH := 0.9       ## [m] PLACEHOLDER
const KERB_CURVATURE := 1.0 / 45.0  ## [1/m] kerbs where radius < 45 m (cosmetic)

var track: TrackGeometry


func build(t: TrackGeometry) -> void:
	track = t
	var n := t.size()
	var road: Array[Vector2] = []
	var left_line: Array[Vector2] = []
	var right_line: Array[Vector2] = []
	var left_kerb: Array[Vector2] = []
	var right_kerb: Array[Vector2] = []
	for i in n:
		var wl := t.half_width_left[i]
		var wr := t.half_width_right[i]
		road.append(Vector2(-wr, wl))
		left_line.append(Vector2(wl - 0.1 - LINE_WIDTH, wl - 0.1))
		right_line.append(Vector2(-wr + 0.1, -wr + 0.1 + LINE_WIDTH))
		left_kerb.append(Vector2(wl, wl + KERB_WIDTH))
		right_kerb.append(Vector2(-wr - KERB_WIDTH, -wr))
	_add_strip("Road", road, ROAD_Y, func(_i: int) -> Color: return Color(0.2, 0.2, 0.22))
	_add_strip("LeftLine", left_line, ROAD_Y + 0.005, func(_i: int) -> Color: return Color(0.92, 0.92, 0.92))
	_add_strip("RightLine", right_line, ROAD_Y + 0.005, func(_i: int) -> Color: return Color(0.92, 0.92, 0.92))
	# Kerbs only in corners, on both sides; red/white every 2 samples (~2 m).
	var kerb_mask := _corner_mask()
	var kerb_colour := func(i: int) -> Color:
		if not kerb_mask[i]:
			return Color(0, 0, 0, 0)
		return Color(0.85, 0.1, 0.1) if (i / 2) % 2 == 0 else Color(0.95, 0.95, 0.95)
	_add_strip("LeftKerb", left_kerb, ROAD_Y + 0.01, kerb_colour, kerb_mask)
	_add_strip("RightKerb", right_kerb, ROAD_Y + 0.01, kerb_colour, kerb_mask)
	# Start/finish and sector lines with a board beside each.
	for k in t.sector_starts.size():
		var i := t.nearest_index(t.points[0], -1) if k == 0 else _index_at_s(t.sector_starts[k])
		var colour := Color(1, 1, 1) if k == 0 else Color(1.0, 0.85, 0.1)
		_add_line_marker(i, colour, "S/F" if k == 0 else "S%d" % (k + 1))


## Index of the sample nearest distance s.
func _index_at_s(s: float) -> int:
	var best := 0
	for i in track.size():
		if absf(track.s_values[i] - s) < absf(track.s_values[best] - s):
			best = i
	return best


func _corner_mask() -> Array[bool]:
	var n := track.size()
	var mask: Array[bool] = []
	mask.resize(n)
	for i in n:
		var ds := track.points[(i + 1) % n].distance_to(track.points[i - 1])
		var dtheta := track.tangents[i - 1].angle_to(track.tangents[(i + 1) % n])
		mask[i] = ds > 0.0 and dtheta / ds > KERB_CURVATURE
	# Widen each kerb by a few samples so it starts before the turn-in.
	var widened := mask.duplicate()
	for i in n:
		if mask[i]:
			for k in range(-4, 5):
				widened[posmod(i + k, n)] = true
	return widened


## Closed strip between lateral offsets (x = right edge, y = left edge, + = left).
## `include` (optional) drops quads whose start sample is false.
func _add_strip(node_name: String, offsets: Array[Vector2], y: float, colour: Callable, include: Array = []) -> void:
	var n := track.size()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n:
		if not include.is_empty() and not include[i]:
			continue
		var j := (i + 1) % n
		var c: Color = colour.call(i)
		var a := _edge(i, offsets[i].x, y)
		var b := _edge(i, offsets[i].y, y)
		var c2 := _edge(j, offsets[j].x, y)
		var d := _edge(j, offsets[j].y, y)
		for v in [a, b, d, a, d, c2]:
			st.set_color(c)
			st.set_normal(Vector3.UP)
			st.add_vertex(v)
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.9
	mi.material_override = m
	add_child(mi)


func _edge(i: int, lateral: float, y: float) -> Vector3:
	var p := track.points[i] + track.left_normal(i) * lateral
	p.y += y
	return p


func _add_line_marker(i: int, colour: Color, label: String) -> void:
	var basis := Basis.looking_at(track.tangents[i], Vector3.UP)
	var width := track.half_width_left[i] + track.half_width_right[i]
	var line := MeshInstance3D.new()
	var lm := BoxMesh.new()
	lm.size = Vector3(width, 0.01, 0.6)
	line.mesh = lm
	line.material_override = _mat(colour)
	line.transform = Transform3D(basis, track.points[i] + Vector3.UP * (ROAD_Y + 0.006))
	add_child(line)
	# Board on the right-hand side of the road.
	var board_pos := track.points[i] - track.left_normal(i) * (track.half_width_right[i] + 3.0)
	var board := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(2.0, 1.2, 0.1)
	board.mesh = bm
	board.material_override = _mat(colour)
	board.transform = Transform3D(basis, board_pos + Vector3.UP * 2.0)
	add_child(board)
	var text := Label3D.new()
	text.text = label
	text.font_size = 96
	text.modulate = Color(0, 0, 0)
	text.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	text.position = board_pos + Vector3.UP * 2.0
	add_child(text)


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	return m
