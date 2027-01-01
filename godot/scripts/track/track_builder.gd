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
var _kerbs: Array = []        ## drawn kerbs: [edges per sample, where there is one, height above the track]
## Where kerbs are drawn, one flag per track sample, and how far they reach from the road's edge [m, + = beyond it]: for the sound.
var kerb_left := PackedByteArray()
var kerb_right := PackedByteArray()
var kerb_span := Vector2(0.0, KERB_WIDTH)
var stage := false            ## a hill climb or rally stage: a road with two ends, tarmac or gravel
var racing := false           ## a British circuit: rubbered-in line, kerbs at the apex and the exit


func build(t: TrackGeometry) -> void:
	track = t
	if stage:
		_build_stage()
		return
	if t.meta.has("offroad"):
		_build_offroad()
		return
	if racing:
		_build_racing()
		return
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
	kerb_left = _flags(kerb_mask)
	kerb_right = kerb_left
	var kerb_colour := func(i: int) -> Color:
		if not kerb_mask[i]:
			return Color(0, 0, 0, 0)
		return Color(0.85, 0.1, 0.1) if (i / 2) % 2 == 0 else Color(0.95, 0.95, 0.95)
	_add_strip("LeftKerb", left_kerb, ROAD_Y + 0.01, kerb_colour, kerb_mask)
	_add_strip("RightKerb", right_kerb, ROAD_Y + 0.01, kerb_colour, kerb_mask)
	_kerbs = [[left_kerb, kerb_mask, ROAD_Y + 0.01], [right_kerb, kerb_mask, ROAD_Y + 0.01]]
	# Start/finish and sector lines with a board beside each.
	for k in t.sector_starts.size():
		var i := t.nearest_index(t.points[0], -1) if k == 0 else _index_at_s(t.sector_starts[k])
		var colour := Color(1, 1, 1) if k == 0 else Color(1.0, 0.85, 0.1)
		_add_line_marker(i, colour, "S/F" if k == 0 else "S%d" % (k + 1))


## Road with a darker driving line, edge lines, and red and white kerbs inside the bends and at their exits. The kerbs lie on
## the road's own edge, so they are tarmac for the physics too.
func _build_racing() -> void:
	var n := track.size()
	var curv := CircuitDressing.curvature(track)
	var line := PackedFloat32Array()                 # driving line: -1 right edge .. 1 left edge
	line.resize(n)
	for i in n:
		var c := curv[i]                             # inside at the apex, outside before and after it
		var around := 0.5 * (curv[posmod(i - 24, n)] + curv[(i + 24) % n])
		line[i] = clampf((c - 0.9 * around) * 60.0, -0.62, 0.62)
	for pass_ in 6:
		var was := line.duplicate()
		for i in n:
			line[i] = (was[posmod(i - 5, n)] + 2.0 * was[i] + was[(i + 5) % n]) / 4.0
	# The surface was laid in lengths of different age, and it is blacker where everyone brakes.
	var shade := PackedFloat32Array()
	shade.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = n
	var tone := 0.0
	var left := 0
	for i in n:
		if left == 0:
			tone = rng.randf_range(-0.03, 0.07)
			left = rng.randi_range(20, 130)
		left -= 1
		var ahead := 0.0
		for k in range(6, 40, 4):
			ahead = maxf(ahead, absf(curv[(i + k) % n]))
		shade[i] = tone + (0.07 if ahead > 1.0 / 90.0 and absf(curv[i]) < 1.0 / 200.0 else 0.0)
	if String(track.meta.get("surface_look", "")) == "concrete":
		_build_concrete()
		return
	const COLS := 10
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in n + 1:
		var i := row % n
		for k in COLS + 1:
			var f := 2.0 * k / COLS - 1.0
			var half := track.half_width_left[i] if f > 0.0 else track.half_width_right[i]
			var rubber := exp(-pow((f - line[i]) / 0.34, 2.0))
			var look := Color(0.36, 0.36, 0.38).darkened(clampf(0.24 * rubber + shade[i], 0.0, 0.5))
			if track.is_loose(i):                                  # packed where they drive, pale and loose beside it
				look = Color(0.60, 0.45, 0.31).darkened(clampf(0.26 * rubber + shade[i], 0.0, 0.5))
			st.set_color(look)
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(f * half, (row + 0.5) / n))          # metres left of the centre, share of the lap: for the drying line
			st.set_uv2(Vector2(track.half_width_left[i] - f * half, track.half_width_right[i] + f * half))     # metres to each edge
			st.add_vertex(_edge(i, f * half, ROAD_Y))
	for i in n:
		var a := i * (COLS + 1)
		var b := (i + 1) * (COLS + 1)
		for k in COLS:
			for v: int in [a + k, a + k + 1, b + k + 1, a + k, b + k + 1, b + k]:
				st.add_index(v)
	_surface("Road", st.commit())
	var laid := (get_node("Road") as MeshInstance3D).material_override as ShaderMaterial
	laid.set_shader_parameter("kind", 1)
	laid.set_shader_parameter("grain_strength", 0.10)
	laid.set_shader_parameter("lap_length", track.length)
	for side: float in [1.0, -1.0]:
		var name_ := "Left" if side > 0.0 else "Right"
		var ln: Array[Vector2] = []
		var kb: Array[Vector2] = []
		var mask: Array[bool] = []
		for i in n:
			var w := (track.half_width_left[i] if side > 0.0 else track.half_width_right[i]) * side
			ln.append(Vector2(minf(w - side * 0.18, w - side * 0.34), maxf(w - side * 0.18, w - side * 0.34)))
			kb.append(Vector2(minf(w, w - side * 1.1), maxf(w, w - side * 1.1)))
			var on := false
			for k in range(-3, 4):
				on = on or curv[posmod(i + k, n)] * side > 1.0 / 170.0               # inside of the bend
			for back in range(6, 20, 3):                                            # outside, where the bend opens
				on = on or (-curv[posmod(i - back, n)] * side > 1.0 / 120.0 and absf(curv[i]) < 1.0 / 200.0)
			mask.append(on and not track.is_loose(i) and not track.is_loose(i + 1))
		var sealed: Array = range(n).map(func(i: int) -> bool: return not track.is_loose(i) and not track.is_loose(i + 1)) if not track.surface.is_empty() else []
		_add_strip(name_ + "Line", ln, ROAD_Y + 0.006, func(_i: int) -> Color: return Color(0.90, 0.90, 0.90), sealed)
		_kerb(name_ + "Kerb", kb, mask)
		if side > 0.0:
			kerb_left = _flags(mask)
		else:
			kerb_right = _flags(mask)
	kerb_span = Vector2(-1.1, 0.0)
	for name_: String in ["LeftLine", "RightLine"]:
		(get_node(name_) as MeshInstance3D).material_override = _road_material()


## A country road from A to B: tarmac or gravel, with two wheel tracks worn into it. In pieces of 240 m, so that what is out of
## sight is not drawn.
func _build_stage() -> void:
	const COLS := 8
	const PIECE := 120
	var gravel := String(track.meta.get("surface", "asphalt")) == "gravel"
	var base := Color(0.60, 0.53, 0.42) if gravel else Color(0.37, 0.37, 0.385)
	var rng := RandomNumberGenerator.new()
	rng.seed = track.size()
	var tone := PackedFloat32Array()                 # lengths of different age
	var now := 0.0
	var left := 0
	for i in track.size():
		if left == 0:
			now = rng.randf_range(-0.05, 0.06)
			left = rng.randi_range(25, 140)
		left -= 1
		tone.append(now)
	kerb_left.resize(track.size())
	kerb_right.resize(track.size())
	var n := track.size()
	for first in range(0, n - 1, PIECE):
		var last := mini(first + PIECE, n - 1)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in range(first, last + 1):
			for k in COLS + 1:
				var f := 2.0 * k / COLS - 1.0
				var off := f * (track.half_width_left[i] if f > 0.0 else track.half_width_right[i])
				var worn := exp(-pow((absf(off) - 0.78) / 0.34, 2.0))
				var edge := smoothstep(0.72, 1.0, absf(f))
				var col := base.darkened(clampf(0.06 + tone[i], 0.0, 0.3))
				if gravel:
					col = col.lightened(0.16 * worn).lerp(Color(0.40, 0.40, 0.24), 0.45 * edge)       # grass and moss creep in at the edge
				else:
					col = col.darkened(0.12 * worn).lerp(Color(0.42, 0.40, 0.33), 0.55 * edge)        # dirt gathers there
				st.set_color(col)
				st.set_normal(Vector3.UP)
				st.set_uv(Vector2(off, float(i) / n))
				st.add_vertex(_edge(i, off, ROAD_Y))
		for i in last - first:
			var a := i * (COLS + 1)
			var b := (i + 1) * (COLS + 1)
			for k in COLS:
				for v: int in [a + k, a + k + 1, b + k + 1, a + k, b + k + 1, b + k]:
					st.add_index(v)
		_surface("Road" if first == 0 else "Road%d" % first, st.commit())
	for s: float in [0.0, track.finish_s]:                    # white line across the road
		var i := _index_at_s(s)
		var line := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(track.half_width_left[i] + track.half_width_right[i], 0.01, 0.35)
		line.mesh = lm
		line.material_override = _mat(Color(0.92, 0.92, 0.91))
		line.transform = Transform3D(Basis.looking_at(track.tangents[i], Vector3.UP), track.points[i] + track.tangents[i] * (s - track.s_values[i]) + Vector3.UP * (ROAD_Y + 0.006))
		add_child(line)


## The off-road test ground: bare earth whose ripples and humps are lit by their own slope, paler on the crests, damp and dark in the
## hollows. In pieces of about 200 m.
func _build_offroad() -> void:
	const COLS := 8
	const PIECE := 400
	var n := track.size()
	var smooth := PackedFloat32Array()               # height of the road without its bumps, over 12 m each way
	smooth.resize(n)
	var sum := 0.0
	for k in range(-24, 25):
		sum += track.points[posmod(k, n)].y
	for i in n:
		smooth[i] = sum / 49.0
		sum += track.points[(i + 25) % n].y - track.points[posmod(i - 24, n)].y
	var tone := FastNoiseLite.new()
	tone.seed = 5
	tone.frequency = 0.06
	for first in range(0, n, PIECE):
		var last := mini(first + PIECE, n)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for row in range(first, last + 1):
			var i := row % n
			for k in COLS + 1:
				var off := (2.0 * k / COLS - 1.0) * track.half_width_left[i]
				var p := _edge(i, off, ROAD_Y)
				var along := track.at((i + 1) % n, off) - track.at(posmod(i - 1, n), off)
				var across := track.at(i, off + 0.5) - track.at(i, off - 0.5)
				var up := along.cross(across)
				var high := clampf((p.y - ROAD_Y - smooth[i]) / 0.35, -1.0, 1.0)
				var worn := exp(-pow((absf(off) - 0.75) / 0.4, 2.0))
				var col := Color(0.57, 0.44, 0.30).darkened(clampf(0.10 - 0.05 * tone.get_noise_2d(p.x, p.z), 0.0, 0.3))
				col = col.lightened(0.20 * high) if high > 0.0 else col.darkened(-0.34 * high)
				st.set_color(col.lightened(0.08 * worn))
				st.set_normal((up if up.y > 0.0 else -up).normalized())
				st.set_uv(Vector2(off, (row + 0.5) / n))
				st.add_vertex(p)
		for i in last - first:
			var a := i * (COLS + 1)
			var b := a + COLS + 1
			for k in COLS:
				for v: int in [a + k, a + k + 1, b + k + 1, a + k, b + k + 1, b + k]:
					st.add_index(v)
		var name_ := "Road" if first == 0 else "Road%d" % first
		_surface(name_, st.commit())
		((get_node(name_) as MeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("kind", 3)
	kerb_left.resize(n)
	kerb_right.resize(n)


## Brooklands: bare concrete laid in bays, darker where cars run, with tar in the joints, and the dotted line down the middle that
## drivers had to pass on the outside of. No kerbs, no edge lines. The bankings are lit by their own slope.
func _build_concrete() -> void:
	const COLS := TrackGeometry.BOWL_COLUMNS
	const LANES := 4
	const BAY := 6                                   # samples: about 12 m
	var n := track.size()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1907
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base := 0
	for bay in ceili(float(n) / BAY):                # bays do not share points, so each keeps its own shade
		for lane in LANES:
			var tone := Color(0.63, 0.61, 0.56).darkened(rng.randf_range(0.0, 0.11))
			var first := bay * BAY
			var last := mini(first + BAY, n)
			for row in range(first, last + 1):
				var i := row % n
				for k in COLS / LANES + 1:
					var f := 2.0 * (lane * COLS / LANES + k) / COLS - 1.0
					var off := f * track.half_width_left[i]
					var worn := 0.10 * exp(-pow((f + 0.25) / 0.45, 2.0))
					st.set_color(tone.darkened(worn))
					st.set_normal(_up(i, off))
					st.set_uv(Vector2(off, (row + 0.5) / n))
					st.add_vertex(_edge(i, off, ROAD_Y))
			var wide := COLS / LANES + 1
			for r in last - first:
				for k in COLS / LANES:
					var a := base + r * wide + k
					for v: int in [a, a + 1, a + wide + 1, a, a + wide + 1, a + wide]:
						st.add_index(v)
			base += (last - first + 1) * wide
	_surface("Road", st.commit())
	var dots := SurfaceTool.new()
	dots.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(0, n, 4):
		var j := (i + 1) % n
		for v: Array in [[i, -0.12], [i, 0.12], [j, 0.12], [i, -0.12], [j, 0.12], [j, -0.12]]:
			dots.set_color(Color(0.10, 0.10, 0.11))
			dots.set_normal(_up(v[0], v[1]))
			dots.add_vertex(_edge(v[0], v[1], ROAD_Y + 0.012))
	for i in range(0, n, BAY):                       # tar in the joints across the track
		var along := track.tangents[i] * 0.06
		for k in COLS:
			var from := (2.0 * k / COLS - 1.0) * track.half_width_left[i]
			var to := (2.0 * (k + 1) / COLS - 1.0) * track.half_width_left[i]
			var a := _edge(i, from, ROAD_Y + 0.008)
			var b := _edge(i, to, ROAD_Y + 0.008)
			for v: Array in [[a - along, from], [b - along, to], [b + along, to], [a - along, from], [b + along, to], [a + along, from]]:
				dots.set_color(Color(0.36, 0.35, 0.33))
				dots.set_normal(_up(i, v[1]))
				dots.add_vertex(v[0])
	_surface("FiftyFootLine", dots.commit())
	kerb_left.resize(n)
	kerb_right.resize(n)


## The way the road's surface faces.
func _up(i: int, lateral: float) -> Vector3:
	var across := track.at(i, lateral + 0.5) - track.at(i, lateral - 0.5)
	return track.tangents[i].cross(-across).normalized() if track.tangents[i].cross(-across).y > 0.0 else track.tangents[i].cross(across).normalized()


static func _flags(mask: Array[bool]) -> PackedByteArray:
	var out := PackedByteArray()
	for on in mask:
		out.append(1 if on else 0)
	return out


## Red and white blocks, one sample (2 m) for each pair.
func _kerb(node_name: String, offs: Array[Vector2], mask: Array[bool]) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var y := ROAD_Y + 0.014
	_kerbs.append([offs, mask, y])
	for i in track.size():
		if not mask[i]:
			continue
		var j := (i + 1) % track.size()
		for half in 2:
			st.set_color(Color(0.76, 0.12, 0.10) if half == 0 else Color(0.92, 0.92, 0.91))
			st.set_normal(Vector3.UP)
			var r0 := _edge(i, offs[i].x, y).lerp(_edge(j, offs[j].x, y), 0.5 * half)
			var l0 := _edge(i, offs[i].y, y).lerp(_edge(j, offs[j].y, y), 0.5 * half)
			var r1 := _edge(i, offs[i].x, y).lerp(_edge(j, offs[j].x, y), 0.5 * half + 0.5)
			var l1 := _edge(i, offs[i].y, y).lerp(_edge(j, offs[j].y, y), 0.5 * half + 0.5)
			for v: Vector3 in [r0, l0, l1, r0, l1, r1]:
				st.add_vertex(v)
	_surface(node_name, st.commit())


## Drawn height of the road or kerb at p near sample i, or NAN beside them.
func drawn_height_at(p: Vector3, i: int) -> float:
	var road := track.mesh_height_at(p, i)
	var off := track.lateral_offset(p, i)
	for k: Array in _kerbs:
		if k[1][i] and off > k[0][i].x and off < k[0][i].y:
			return (track.points[i].y if is_nan(road) else road) + k[2]
	return road + ROAD_Y


## The racing line dries before the rest of the road. offsets: metres left of the centre, per sample.
func show_line(offsets: PackedFloat32Array) -> void:
	var road := get_node_or_null("Road") as MeshInstance3D
	if road == null or offsets.is_empty():
		return
	var img := Image.create_from_data(offsets.size(), 1, false, Image.FORMAT_RF, offsets.to_byte_array())
	var m := road.material_override as ShaderMaterial
	m.set_shader_parameter("line_at", ImageTexture.create_from_image(img))
	m.set_shader_parameter("dry_line", true)


## Standing water in heavy rain. rows: as RaceGrid.PuddleRows gives them, length: metres round the lap.
func show_puddles(rows: PackedFloat32Array, length: float) -> void:
	var road := get_node_or_null("Road") as MeshInstance3D
	if road == null or rows.is_empty():
		return
	var n := rows.size() / 8
	var img := Image.create_from_data(n, 2, false, Image.FORMAT_RGBAF, rows.to_byte_array())
	var m := road.material_override as ShaderMaterial
	m.set_shader_parameter("puddle_at", ImageTexture.create_from_image(img))
	m.set_shader_parameter("puddles", n)
	m.set_shader_parameter("lap_length", length)


func _surface(node_name: String, mesh: Mesh) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = _road_material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # flat on the ground
	add_child(mi)


static func _road_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://godot/assets/track/world_surface.gdshader")
	m.set_shader_parameter("detail", load("res://godot/assets/track/road_detail.png"))
	return m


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
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _edge(i: int, lateral: float, y: float) -> Vector3:
	var p := track.at(i, lateral)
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
