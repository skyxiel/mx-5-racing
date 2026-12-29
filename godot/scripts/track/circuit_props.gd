class_name CircuitProps
extends Node3D
## What fills a British circuit on a race day: spectators, trade boards on the barriers, flags, the paddock and camp site,
## cones at the corners, and what is typical for the place (THEMES: sheep on the hills, aeroplanes on the old airfields, a wind
## turbine by the sea). All made up, with invented names on the boards; the map only says where there is room.

const WHITE := Color(0.93, 0.93, 0.92)
const GREY := Color(0.62, 0.64, 0.66)
const PAINT := [Color(0.70, 0.12, 0.12), Color(0.13, 0.24, 0.50), Color(0.90, 0.90, 0.88), Color(0.15, 0.15, 0.17), Color(0.55, 0.57, 0.60), Color(0.12, 0.35, 0.24), Color(0.85, 0.55, 0.10), Color(0.38, 0.52, 0.66)]
const CLOTHES := [Color(0.75, 0.15, 0.14), Color(0.15, 0.28, 0.58), Color(0.88, 0.88, 0.86), Color(0.18, 0.18, 0.20), Color(0.90, 0.70, 0.15), Color(0.20, 0.45, 0.30), Color(0.55, 0.60, 0.68), Color(0.80, 0.42, 0.16)]
## [words, board, ink]: invented firms.
const FIRMS := [["VALE OILS", Color(0.05, 0.20, 0.42), WHITE], ["NORTHGATE TYRES", Color(0.93, 0.78, 0.12), Color(0.08, 0.08, 0.09)], ["HARROW BRAKES", Color(0.72, 0.11, 0.10), WHITE],
	["COPSE & SONS", Color(0.10, 0.36, 0.22), WHITE], ["PENNINE TOOLS", Color(0.92, 0.92, 0.90), Color(0.70, 0.10, 0.10)], ["APEX TEA", Color(0.90, 0.45, 0.10), WHITE], ["KESTREL RADIO", Color(0.16, 0.16, 0.18), Color(0.95, 0.80, 0.20)]]
const FLAG_OF := {"Knockhill": "scotland", "Anglesey": "wales"}
const THEMES := {
	"Silverstone": ["planes"], "Brands Hatch": [], "Donington Park": ["bales"], "Oulton Park": ["sheep"], "Cadwell Park": ["sheep", "bales"], "Snetterton": ["planes", "bales"],
	"Thruxton": ["planes"], "Knockhill": ["sheep"], "Croft": ["bales", "planes"], "Anglesey": ["sheep", "turbine"], "Castle Combe": ["bales"], "Goodwood": ["planes", "bales"], "Dunsfold": ["airliner"], "Brooklands": ["planes"],
}

var spectators := 0
var vehicles := 0
var boards := 0
var flags := 0
var animals := 0
var _track: TrackGeometry
var _dress: CircuitDressing
var _g: Node3D
var _pit: PitLane
var _rng := RandomNumberGenerator.new()


func build(dressing: CircuitDressing, pit: PitLane, ground: Node3D, buildings: Node3D, scene: Dictionary, obstacles: RefCounted) -> void:
	_dress = dressing
	_track = dressing._track
	_g = ground
	_pit = pit
	name = "Props"
	var title := String(_track.meta.get("name", ""))
	_rng.seed = hash(title)
	_crowd(buildings, title != "Dunsfold")
	_paddock(scene.get("parked", []), title != "Dunsfold", obstacles)
	_corner_cones()
	if title != "Dunsfold":
		_trade_boards()
		_flags(String(FLAG_OF.get(title, "england")))
	_theme(_track.meta.get("themes", THEMES.get(title, [])), obstacles)


func _pick(from: Array) -> Color:
	return from[_rng.randi() % from.size()]


func _on_ground(p: Vector3) -> Vector3:
	return Vector3(p.x, float(_g.FieldHeightAt(p)), p.z)


func _crowd(buildings: Node3D, fans: bool) -> void:
	var sitting: Array = []
	for v: Vector4 in buildings.Seated:
		sitting.append([Transform3D(Basis(Vector3.UP, v.w), Vector3(v.x, v.y, v.z)), _pick(CLOTHES)])
	# Real stands can hold thousands: thin them out evenly.
	var keep := mini(sitting.size(), 6500)
	var few: Array = []
	for k in keep:
		few.append(sitting[int(float(k) * sitting.size() / keep)])
	PropMesh.spread(self, TracksideModels.person(TracksideModels.Pose.SITTING, true), TracksideModels.person(TracksideModels.Pose.SITTING, false), few, 70.0, 260.0, false)
	# People on the bank behind the fence, in small groups, where a bend can be watched.
	var stood: Array = []
	var n := _track.size()
	if fans:
		for i in range(0, n, 9):
			var sign_ := -signf(_dress._curv[i])
			var off := _dress._offset(i, sign_, "barrier")
			if absf(_dress._curv[i]) < 1.0 / 300.0 or off < 6.0 or _rng.randf() < 0.25 or (_pit != null and _pit.is_front(i, sign_)):
				continue
			for q in _rng.randi_range(2, 7):
				var p := _dress._point(i, sign_, off + _rng.randf_range(4.0, 8.5)) + _track.tangents[i] * _rng.randf_range(-7.0, 7.0)
				if _g.FieldSurfaceAt(p) != 1 or float(_g.WoodAt(p)) > -1.0:
					continue
				var to := _track.points[i] - p
				stood.append([Transform3D(Basis(Vector3.UP, atan2(to.x, to.z)).scaled(Vector3.ONE * _rng.randf_range(0.9, 1.05)), _on_ground(p)), _pick(CLOTHES)])
	for pose: int in [TracksideModels.Pose.STANDING, TracksideModels.Pose.WAVING]:
		var these: Array = stood.filter(func(it: Array) -> bool: return (int(absf(it[0].origin.x) * 10.0) % 4 == 0) == (pose == TracksideModels.Pose.WAVING))
		PropMesh.spread(self, TracksideModels.person(pose, true), TracksideModels.person(pose, false), these, 85.0, 260.0, false)
	spectators = few.size() + stood.size()


func _paddock(rows: Array, camp: bool, obstacles: RefCounted) -> void:
	var lists: Array = [[], [], [], [], []]
	for r: Array in rows:
		var kind := int(r[3])
		if kind >= 3 and not camp:
			continue
		var p := _on_ground(Vector3(-float(r[1]), 0, -float(r[0])))
		var low := p.y                         # stand on the lowest corner's height, a little sunk rather than floating
		for d: Vector3 in [Vector3(1.5, 0, 1.5), Vector3(-1.5, 0, 1.5), Vector3(1.5, 0, -1.5), Vector3(-1.5, 0, -1.5)]:
			low = minf(low, float(_g.FieldHeightAt(p + d)))
		p.y = low + 0.5 * (p.y - low)
		var yaw := float(r[2])
		(lists[kind] as Array).append([Transform3D(Basis(Vector3.UP, yaw + PI), p), _pick(PAINT)])
		if obstacles != null and kind < 4:
			var half: Vector2 = [Vector2(2.1, 0.9), Vector2(2.7, 1.0), Vector2(6.0, 1.4), Vector2(3.0, 1.1)][kind]
			var at := p if kind != 2 else p + Basis(Vector3.UP, yaw + PI) * Vector3(-2.6, 0, 0)
			obstacles.AddBox(at, yaw, half.x, half.y)
	# Three kinds of car, mixed by where they stand.
	var by_kind: Array = [[], [], []]
	for it: Array in lists[0]:
		var o: Vector3 = (it[0] as Transform3D).origin
		(by_kind[int(absf(o.x * 3.1 + o.z * 1.7)) % 3] as Array).append(it)
	var near := TracksideVehicles.cars(true)
	var far := TracksideVehicles.cars(false)
	for k in 3:
		PropMesh.spread(self, near[k], far[k], by_kind[k], 90.0, 420.0)
	PropMesh.spread(self, TracksideVehicles.van(true), TracksideVehicles.van(false), lists[1], 95.0, 520.0)
	PropMesh.spread(self, TracksideVehicles.lorry(true), TracksideVehicles.lorry(false), lists[2], 130.0, 800.0)
	PropMesh.spread(self, TracksideVehicles.camper(true), TracksideVehicles.camper(false), lists[3], 95.0, 520.0)
	PropMesh.spread(self, TracksideModels.tent(true), TracksideModels.tent(false), lists[4], 85.0, 380.0)
	for l: Array in lists:
		vehicles += l.size()


## Track-day cones: where to turn in, the apex and the way out of every bend tighter than 90 m.
func _corner_cones() -> void:
	var at: Array = []
	var n := _track.size()
	var c := _dress._curv
	var i := 0
	while i < n:
		if absf(c[i]) < 1.0 / 90.0:
			i += 1
			continue
		var sign_ := signf(c[i])
		var j := i
		var apex := i
		while j < n and c[j] * sign_ > 1.0 / 120.0:
			if absf(c[j]) > absf(c[apex]):
				apex = j
			j += 1
		if (j - i) * _track.length / n > 14.0:
			for q: Array in [[i - 8, -sign_], [apex, sign_], [j + 7, -sign_]]:
				var k := posmod(q[0], n)
				if not (_pit != null and _pit.k_at(k) >= 0 and _pit.side == q[1]):
					at.append([Transform3D(Basis(), _dress._point(k, q[1], 0.75) + Vector3.UP * 0.01), Color.WHITE])
		i = maxi(j, i + 1)
	TrackMesh.scatter(self, PitDressing.cone_mesh(), at, 260.0)


## Boards on the track side of the barrier, in runs of three along the straights.
func _trade_boards() -> void:
	var t := TrackMesh.new()
	var n := _track.size()
	var step := int(210.0 / (_track.length / n))
	for start in range(step / 2, n - 12, step):
		for sign_: float in [1.0, -1.0]:
			var firm: Array = FIRMS[(boards / 3) % FIRMS.size()]
			for q in 3:
				var i := start + q * 3
				i -= i % 2
				var off := _dress._offset(i, sign_, "barrier")
				var off2 := _dress._offset(i + 2, sign_, "barrier")
				if off < 2.5 or off > 26.0 or absf(off - off2) > 0.7 or absf(_dress._curv[i]) > 1.0 / 160.0 or (_pit != null and _pit.side == sign_ and _pit.k_at(i) >= 0):
					continue
				var a := _dress._point(i, sign_, off - 0.07)
				var b := _dress._point(i + 2, sign_, off2 - 0.07)
				var face := -_dress._away(i, sign_, (b - a) * Vector3(1, 0, 1))
				t.stand((a + b) * 0.5, face)
				var wide := a.distance_to(b) - 0.1
				t.quad(Vector3(-wide * 0.5, 0.05, 0), Vector3(wide * 0.5, 0.05, 0), Vector3(wide * 0.5, 1.0, 0), Vector3(-wide * 0.5, 1.0, 0), Vector3.BACK, firm[1])
				if q == 1 or wide > 6.0:
					TrackMesh.text(self, firm[0], t.at * Transform3D(Basis(), Vector3(0, 0.52, 0.02)), minf(0.62, wide / (0.62 * String(firm[0]).length())), firm[2], 220.0)
				boards += 1
	t.finish(self, "TradeBoards", 0.0, false)


## The country's flag on poles by the start and at every third marshal post's distance.
func _flags(which: String) -> void:
	var t := TrackMesh.new()
	var n := _track.size()
	var sign_ := -_pit.side if _pit != null else 1.0
	var spots: Array = []
	for k in 6:
		spots.append(posmod(int((k - 2.5) * 9.0), n))
	for i in range(int(n / 7.0), n, int(n / 7.0)):
		spots.append(i)
	for i: int in spots:
		var off := _dress._offset(i, sign_, "barrier")
		if off < 4.0:
			continue
		var p := _dress._point(i, sign_, off + 2.6)
		t.stand(_on_ground(p), -_track.tangents[i])
		t.bar(Vector3(0, -0.3, 0), Vector3(0, 7.4, 0), 0.05, 0.035, Color(0.88, 0.88, 0.88), 6)
		_flag(t, which)
		flags += 1
	t.finish(self, "Flags", 0.0, false)


static func _flag(t: TrackMesh, which: String) -> void:
	const L := 2.1
	const H := 1.25
	const COLS := 14
	const ROWS := 9
	for c in COLS:
		for r in ROWS:
			var u := (c + 0.5) / COLS
			var v := (r + 0.5) / ROWS
			var col := WHITE
			match which:
				"scotland":
					col = Color(0.02, 0.24, 0.52) if minf(absf(u - v), absf(u - (1.0 - v))) > 0.10 else WHITE
				"wales":            # the white and green field; the dragon as a plain red mark
					col = WHITE if v > 0.5 else Color(0.05, 0.48, 0.24)
					if absf(u - 0.5) < 0.24 and absf(v - 0.5) < 0.26:
						col = Color(0.78, 0.08, 0.10)
				_:
					col = Color(0.80, 0.07, 0.10) if absf(u - 0.5) < 0.07 or absf(v - 0.5) < 0.12 else WHITE
			var pt := func(a: float, b: float) -> Vector3: return Vector3(0.05 + a * L, 6.05 + b * H - 0.10 * a * a, 0.16 * sin(a * 6.0) * a)
			var a0 := float(c) / COLS
			var a1 := float(c + 1) / COLS
			var b0 := float(r) / ROWS
			var b1 := float(r + 1) / ROWS
			t.quad(pt.call(a0, b0), pt.call(a1, b0), pt.call(a1, b1), pt.call(a0, b1), Vector3.BACK, col)


## Free grass well away from the track; tries a number of times.
func _meadow(from: float, to: float) -> Vector3:
	for tries in 60:
		var i := _rng.randi() % _track.size()
		var sign_ := 1.0 if _rng.randf() < 0.5 else -1.0
		var p := _dress._point(i, sign_, _rng.randf_range(from, to))
		if _g.FieldSurfaceAt(p) != 1 or float(_g.WoodAt(p)) > -4.0:
			continue
		var near := _track.nearest_index(p)
		if absf(_track.lateral_offset(p, near)) < _track.half_width_left[near] + maxf(_dress._offset(near, 1.0, "verge"), _dress._offset(near, -1.0, "verge")) + 14.0:
			continue
		return _on_ground(p)
	return Vector3.INF


func _theme(what: Array, obstacles: RefCounted) -> void:
	if "sheep" in what:
		var list: Array = []
		for flock in 7:
			var c := _meadow(70.0, 230.0)
			if c == Vector3.INF:
				continue
			for k in _rng.randi_range(8, 16):
				var p := c + Vector3(_rng.randfn(0, 11.0), 0, _rng.randfn(0, 11.0))
				if _g.FieldSurfaceAt(p) == 1 and float(_g.WoodAt(p)) < -2.0:
					list.append([Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * _rng.randf_range(0.8, 1.05)), _on_ground(p)), Color.WHITE])
		animals = list.size()
		PropMesh.spread(self, TracksideModels.sheep(true), TracksideModels.sheep(false), list, 90.0, 420.0)
	if "bales" in what:
		var list: Array = []
		for field in 4:
			var c := _meadow(80.0, 240.0)
			if c == Vector3.INF:
				continue
			var turn := _rng.randf() * PI
			for a in 5:
				for b in 3:
					var p := c + Basis(Vector3.UP, turn) * Vector3(a * 17.0 + _rng.randf() * 5.0, 0, b * 21.0)
					if _g.FieldSurfaceAt(p) == 1 and float(_g.WoodAt(p)) < -2.0 and absf(_track.lateral_offset(p, _track.nearest_index(p))) > 45.0:
						list.append([Transform3D(Basis(Vector3.UP, turn + _rng.randfn(0, 0.2)), _on_ground(p)), Color.WHITE])
		PropMesh.spread(self, TracksideModels.bale(true), TracksideModels.bale(false), list, 95.0, 600.0)
	if "planes" in what:
		var c := _meadow(75.0, 200.0)
		if c != Vector3.INF:
			var list: Array = []
			var turn := _rng.randf() * TAU
			for k in 5:
				var p := c + Basis(Vector3.UP, turn) * Vector3(k * 14.0 - 28.0, 0, 0)
				if _g.FieldSurfaceAt(p) == 1 and float(_g.WoodAt(p)) < -4.0 and absf(_track.lateral_offset(p, _track.nearest_index(p))) > 50.0:
					list.append([Transform3D(Basis(Vector3.UP, turn), _on_ground(p)), _pick([Color(0.75, 0.15, 0.14), Color(0.15, 0.28, 0.58), WHITE])])
			PropMesh.spread(self, TracksideModels.light_plane(), null, list, 0.0, 1200.0)
	if "turbine" in what:
		var list: Array = []
		for k in 3:
			var c := _meadow(150.0, 250.0)
			if c != Vector3.INF:
				list.append([Transform3D(Basis(Vector3.UP, 0.6), c), WHITE])
		PropMesh.spread(self, TracksideModels.turbine(), null, list, 0.0, 4000.0)
	if "airliner" in what:
		var c := _meadow(75.0, 130.0)
		if c != Vector3.INF:
			PropMesh.spread(self, TracksideModels.airliner(), null, [[Transform3D(Basis(Vector3.UP, 0.8), c), WHITE]], 0.0, 4000.0)
			if obstacles != null:
				obstacles.AddBox(c, 0.8, 34.0, 4.5)
