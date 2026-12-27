class_name ValeRoads
extends RefCounted
## Vale road centre lines from the road data file (track/geometry/vale_pg_v1_roads.csv,
## the same file the meshes and the drive surface come from), for the minimap,
## teleports, "reset to the nearest road" and the roadside scenery.
## Godot frame: ISO (x east, y north, z up) -> Godot (-y, z, -x).

const DRIVABLE := ["asphalt", "concrete", "kerb", "dirt", "gravel"]

static var _cache: ValeRoads = null

var ids: PackedStringArray = []
var pts: Dictionary = {}        ## road id -> PackedVector3Array (Godot)
var widths: Dictionary = {}     ## road id -> PackedFloat32Array (left + right, m)
var meta: Dictionary = {}       ## road id -> world-file road entry (name, group, oneway, surface...)
var world: Dictionary = {}


static func load_world(world: Dictionary) -> ValeRoads:
	if _cache != null:
		return _cache
	var r := ValeRoads.new()
	r.world = world
	for m: Dictionary in world.get("roads", []):
		r.meta[String(m.id)] = m
	var f := FileAccess.open(DataPath.at("res://" + String(world.get("roads_csv", ""))), FileAccess.READ)
	if f == null:
		return r
	var head := f.get_csv_line()
	var ix := head.find("x_m")
	var iy := head.find("y_m")
	var iz := head.find("z_m")
	var iwl := head.find("width_left_m")
	var iwr := head.find("width_right_m")
	var cur := ""
	var p := PackedVector3Array()
	var w := PackedFloat32Array()
	while not f.eof_reached():
		var c := f.get_csv_line()
		if c.size() < 6:
			continue
		if c[0] != cur:
			if cur != "":
				r.pts[cur] = p
				r.widths[cur] = w
			cur = c[0]
			r.ids.append(cur)
			p = PackedVector3Array()
			w = PackedFloat32Array()
		p.append(Vector3(-float(c[iy]), float(c[iz]), -float(c[ix])))
		w.append(float(c[iwl]) + float(c[iwr]))
	if cur != "":
		r.pts[cur] = p
		r.widths[cur] = w
	_cache = r
	return r


func is_drivable(id: String) -> bool:
	return String((meta.get(id, {}) as Dictionary).get("surface", "asphalt")) in DRIVABLE


func is_oneway(id: String) -> bool:
	return bool((meta.get(id, {}) as Dictionary).get("oneway", false))


## Nearest centre-line point of any drivable road to p, facing along the road in the
## direction closest to `forward` (one-way roads: their own direction).
## With `sim` (SimVehicleAdapter) only points whose drive surface is not grass count
## (a few yard roads are in the data but not paved in the surface map).
## Returns {pos: Vector3, forward: Vector3, road: id, dist: m}.
func nearest(p: Vector3, forward: Vector3, sim: Node = null) -> Dictionary:
	var best_d := INF
	var best_id := ""
	var best_i := -1
	for id: String in ids:
		if not is_drivable(id):
			continue
		var a: PackedVector3Array = pts[id]
		for i in range(0, a.size()):
			var d := Vector2(a[i].x - p.x, a[i].z - p.z).length_squared()
			if d < best_d:
				if sim != null and int(sim.FieldSurfaceAt(a[i])) == 1:
					continue
				best_d = d
				best_id = id
				best_i = i
	if best_id == "":
		return {}
	var a: PackedVector3Array = pts[best_id]
	var i0 := clampi(best_i, 0, a.size() - 2)
	var t := a[i0 + 1] - a[i0]
	t.y = 0.0
	t = t.normalized()
	if not is_oneway(best_id) and t.dot(forward) < 0.0:
		t = -t
	return {"pos": a[best_i], "forward": t, "road": best_id, "dist": sqrt(best_d)}


## Start of a road (sign "+": first sample, "-": last sample, driving along the route).
func road_start(id: String, sign: String) -> Dictionary:
	if not pts.has(id):
		return {}
	var a: PackedVector3Array = pts[id]
	var k := mini(8, a.size() - 1)   # a few metres in, clear of the junction
	if sign == "-":
		var t := a[a.size() - 1 - k - 1] - a[a.size() - 1 - k]
		t.y = 0.0
		return {"pos": a[a.size() - 1 - k], "forward": t.normalized()}
	var t2 := a[k + 1] - a[k]
	t2.y = 0.0
	return {"pos": a[k], "forward": t2.normalized()}


## Minimap lines: [PackedVector2Array, width_m, colour] per road (every 3rd sample).
func minimap_lines() -> Array:
	var out: Array = []
	for id: String in ids:
		var a: PackedVector3Array = pts[id]
		var l := PackedVector2Array()
		for i in range(0, a.size(), 3):
			l.append(Vector2(a[i].x, a[i].z))
		l.append(Vector2(a[a.size() - 1].x, a[a.size() - 1].z))
		var surf := String((meta.get(id, {}) as Dictionary).get("surface", "asphalt"))
		var col := Color(0.85, 0.87, 0.9, 0.85)
		var w := 9.0
		if surf in ["dirt", "gravel"]:
			col = Color(0.75, 0.6, 0.4, 0.75)
			w = 6.0
		elif String((meta.get(id, {}) as Dictionary).get("group", "")) == "bowl":
			w = 22.0
		out.append([l, w, col])
	return out
