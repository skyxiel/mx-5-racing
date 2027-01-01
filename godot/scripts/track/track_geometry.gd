class_name TrackGeometry
extends RefCounted
## Track centreline loaded from the ADR-006 files (CSV samples + JSON metadata).
##
## The files are in the physics earth frame (ISO 8855: x forward, y left, z up).
## This loader converts each point to Godot axes with PHYSICS_MODEL.md §1.3.3:
##   (X, Y, Z)_godot = (-y, z, -x)_iso
## Everything this class returns is in Godot world coordinates [m].
##
## Dev-only loading: `track/` is .gdignore'd, so res:// reads work in editor and
## command-line runs but not in an exported build (same situation as ADR-008).

var name: String = ""
var length: float = 0.0
var points: PackedVector3Array = []        ## centreline [m], Godot frame
var tangents: PackedVector3Array = []      ## unit direction of travel
var s_values: PackedFloat64Array = []      ## distance along track [m]
var half_width_left: PackedFloat32Array = []
var half_width_right: PackedFloat32Array = []
var bowl: PackedFloat32Array = []          ## [m] curved banking: how far the high edge rises, + = left; empty = none (RoadSurface.cs)
var surface := PackedStringArray()         ## ground of the road per sample; empty = asphalt all round
var sector_starts: PackedFloat64Array = [] ## [m], first is 0 = start/finish
var problems := PackedStringArray()
var closed := true                         ## false: a point-to-point stage
var finish_s := 0.0                        ## [m] finish line of a stage; a lap ends at length
var meta: Dictionary = {}                  ## the whole JSON file (stage notes, boards...)


static func iso_to_godot(v: Vector3) -> Vector3:
	return Vector3(-v.y, v.z, -v.x)


static func load_files(csv_path: String, json_path: String) -> TrackGeometry:
	var t := TrackGeometry.new()
	var meta: Variant = JSON.parse_string(FileAccess.get_file_as_string(DataPath.at(json_path)))
	if meta is Dictionary:
		t.meta = meta
		t.closed = bool(meta.get("closed", true))
		t.name = String(meta.get("name", ""))
		t.length = float(meta.get("length_m", 0.0))
		for s: Variant in meta.get("sector_start_s_m", [0.0]):
			t.sector_starts.append(float(s))
	else:
		t.problems.append("cannot read " + json_path)
	var f := FileAccess.open(DataPath.at(csv_path), FileAccess.READ)
	if f == null:
		t.problems.append("cannot open " + csv_path)
		return t
	var header := f.get_csv_line()
	var col := {}
	for i in header.size():
		col[header[i].strip_edges()] = i
	for key in ["s_m", "x_m", "y_m", "z_m", "width_left_m", "width_right_m"]:
		if not col.has(key):
			t.problems.append("CSV missing column " + key)
			return t
	while not f.eof_reached():
		var row := f.get_csv_line()
		if row.size() < header.size():
			continue
		t.s_values.append(float(row[col["s_m"]]))
		t.points.append(iso_to_godot(Vector3(float(row[col["x_m"]]), float(row[col["y_m"]]), float(row[col["z_m"]]))))
		t.half_width_left.append(float(row[col["width_left_m"]]))
		t.half_width_right.append(float(row[col["width_right_m"]]))
		if col.has("bowl_m"):
			t.bowl.append(float(row[col["bowl_m"]]))
		if col.has("surface"):
			t.surface.append(row[col["surface"]])
	var n := t.points.size()
	if n < 3:
		t.problems.append("too few samples")
		return t
	if t.length <= 0.0:
		t.length = t.s_values[n - 1] + t.points[n - 1].distance_to(t.points[0])
	t.finish_s = float(t.meta.get("finish_s_m", t.length))
	for i in n:
		var a := i - 1 if t.closed else maxi(i - 1, 0)
		var b := (i + 1) % n if t.closed else mini(i + 1, n - 1)
		t.tangents.append((t.points[b] - t.points[a]).normalized())
	return t


func is_valid() -> bool:
	return problems.is_empty() and points.size() >= 3


func is_loose(i: int) -> bool:
	return not surface.is_empty() and surface[posmod(i, surface.size())] != "asphalt"


func size() -> int:
	return points.size()


## Unit vector pointing to the driver's left at sample i (Godot frame).
func left_normal(i: int) -> Vector3:
	return Vector3.UP.cross(tangents[i]).normalized()


## Height of the road's surface against the centre line, `lateral` metres left of it. The same curve as RoadSurface.BowlAt.
func rise(i: int, lateral: float) -> float:
	if bowl.is_empty() or bowl[i] == 0.0:
		return 0.0
	var high := signf(bowl[i])
	var low := half_width_right[i] if high > 0.0 else half_width_left[i]
	var w := half_width_left[i] + half_width_right[i]
	var u := (low + high * lateral) / w
	return absf(bowl[i]) * ((0.0 if u <= 0.0 else (u * u if u <= 1.0 else 2.0 * u - 1.0)) - low * low / (w * w))


## Strips across the road that a curved banking is drawn with (TrackBuilder).
const BOWL_COLUMNS := 16


## A point of the road's surface, `lateral` metres left of the centre line.
func at(i: int, lateral: float) -> Vector3:
	return points[i] + left_normal(i) * lateral + Vector3.UP * rise(i, lateral)


## Nearest centreline sample to `p`. Searches +/- `window` samples around
## `hint`; pass hint < 0 for a full search (after a reset or teleport).
func nearest_index(p: Vector3, hint: int = -1, window: int = 40) -> int:
	var n := points.size()
	var best := 0
	var best_d := INF
	if hint < 0:
		var levels := 1.0 if not (meta.get("bridges", []) as Array).is_empty() else 0.0       # over or under: the height decides
		for i in n:
			var q := points[i]
			var d := Vector2(q.x - p.x, q.z - p.z).length_squared() + 9.0 * levels * (q.y - p.y) * (q.y - p.y)
			if d < best_d:
				best_d = d
				best = i
		return best
	for k in range(-window, window + 1):   # every tick: no helper calls in here
		var i := hint + k
		if closed:
			if i < 0 or i >= n:
				i = posmod(i, n)
		elif i < 0 or i >= n:
			continue
		var q := points[i]
		var d := Vector2(q.x - p.x, q.z - p.z).length_squared()
		if d < best_d:
			best_d = d
			best = i
	return best


## Where a car can be put down for sample i: i itself, or a little before a bridge, where a place on the map means only one road.
func clear_of_bridges(i: int) -> int:
	for b: Dictionary in meta.get("bridges", []):
		for k: String in ["over", "under"]:
			var away := (posmod(i - int(b[k]) + size() / 2, size()) - size() / 2) * length / size()
			if absf(away) < 35.0:
				return posmod(int(b[k]) - int(35.0 * size() / length), size())
	return i


## Signed lateral offset of `p` from the centreline at sample i [m], + = left.
func lateral_offset(p: Vector3, i: int) -> float:
	return (p - points[i]).dot(left_normal(i))


## True if `p` (near sample i) is within the road edges.
func is_on_track(p: Vector3, i: int) -> bool:
	var d := lateral_offset(p, i)
	return d <= half_width_left[i] and d >= -half_width_right[i]


## Distance along the track of `p` near sample i [m], in [0, length); a stage is negative before its start line.
func s_at(p: Vector3, i: int) -> float:
	var along := (p - points[i]).dot(tangents[i])
	return fposmod(s_values[i] + along, length) if closed else s_values[i] + along


## Sector index (0-based) for distance s.
func sector_at(s: float) -> int:
	var k := 0
	for j in sector_starts.size():
		if s >= sector_starts[j]:
			k = j
	return k


## Height of the ROAD MESH that TrackBuilder draws (flat quads between samples i and i+1, edges at the
## half widths, same triangles), without its small display lift; NAN if `p` is not over the quads near sample i.
## Used only to compare the mesh with the sim's road surface (self-test); the sim never reads the mesh.
func mesh_height_at(p: Vector3, i: int) -> float:
	var n := points.size()
	var columns := 1 if bowl.is_empty() else BOWL_COLUMNS
	for k in range(-2, 2):
		var a0 := posmod(i + k, n)
		var a1 := (a0 + 1) % n
		for col in columns:
			var f0 := float(col) / columns
			var f1 := float(col + 1) / columns
			var a := at(a0, lerpf(-half_width_right[a0], half_width_left[a0], f0))
			var b := at(a0, lerpf(-half_width_right[a0], half_width_left[a0], f1))
			var c := at(a1, lerpf(-half_width_right[a1], half_width_left[a1], f0))
			var d := at(a1, lerpf(-half_width_right[a1], half_width_left[a1], f1))
			for tri in [[a, b, d], [a, d, c]]:
				var y := _tri_height(p, tri[0], tri[1], tri[2])
				if not is_nan(y):
					return y
	return NAN


static func _tri_height(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> float:
	var v0 := Vector2(b.x - a.x, b.z - a.z)
	var v1 := Vector2(c.x - a.x, c.z - a.z)
	var v2 := Vector2(p.x - a.x, p.z - a.z)
	var den := v0.x * v1.y - v1.x * v0.y
	if absf(den) < 1e-9:
		return NAN
	var u := (v2.x * v1.y - v1.x * v2.y) / den
	var v := (v0.x * v2.y - v2.x * v0.y) / den
	if u < -1e-6 or v < -1e-6 or u + v > 1.0 + 1e-6:
		return NAN
	return a.y + u * (b.y - a.y) + v * (c.y - a.y)
