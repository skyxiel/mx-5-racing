class_name StartLine
extends Node3D
## Start and finish of a British circuit: chequered line, numbered grid, lights on a truss across the road, the starter's
## rostrum. The place of the line is the map's; everything else is made up. The lights can be run by a race (set_lights).

const WHITE := Color(0.93, 0.93, 0.92)
const BLACK := Color(0.07, 0.07, 0.08)
const GREY := Color(0.62, 0.64, 0.66)
const DARK := Color(0.12, 0.12, 0.13)
const GRID := 20
const GAP := 8.0              ## [m] between one grid place and the next
const FIRST := 6.0            ## [m] from the line to the front of the first place
const Y := 0.040              ## [m] paint above the road's own surface

var rostrum: Vector3          ## where the starter stands

var _track: TrackGeometry
var _lamps: Array[StandardMaterial3D] = []


## Where grid place `n` (0 = pole) is: [middle of the car, direction]. Pole is on the left, places alternate.
static func grid_place(track: TrackGeometry, n: int) -> Array:
	var g: Dictionary = track.meta.get("grid", {})            # a track's own grid (karts); the car's middle is half a car behind its box
	var back := float(g.get("first_m", FIRST)) + float(g.get("gap_m", GAP)) * n + float(g.get("car_half_len_m", 2.1))
	var i := posmod(-roundi(back / (track.length / track.size())), track.size())
	return [track.points[i] + track.left_normal(i) * _grid_side(track, i, n), track.tangents[i]]


static func _grid_side(track: TrackGeometry, i: int, n: int) -> float:
	return (1.0 if n % 2 == 0 else -1.0) * track.half_width_left[i] * 0.45


func build(track: TrackGeometry, pit: PitLane, obstacles: RefCounted) -> void:
	_track = track
	name = "StartFinish"
	_paint_line()
	_paint_grid()
	_gantry(pit, obstacles)


func _at(i: int, off: float, y: float) -> Vector3:
	return _track.points[i] + _track.left_normal(i) * off + Vector3.UP * y


func _paint_line() -> void:
	var st := CircuitDressing._start()
	var f := _track.tangents[0]
	var l := _track.left_normal(0)
	var half := _track.half_width_left[0]
	var n := int(half * 2.0 / 0.55)
	var w := half * 2.0 / n
	for row in 3:
		for k in n:
			var c := _track.points[0] + l * (-half + k * w) + f * (0.45 + row * 0.5) + Vector3.UP * Y
			CircuitDressing._quad(st, [c, c + l * w, c + l * w + f * 0.5, c + f * 0.5], Vector3.UP, WHITE if (row + k) % 2 == 0 else BLACK)
	_road(st, "Chequers")


func _paint_grid() -> void:
	var st := CircuitDressing._start()
	var ds := _track.length / _track.size()
	for n in GRID:
		var g: Dictionary = _track.meta.get("grid", {})
		var i := posmod(-roundi((float(g.get("first_m", FIRST)) + float(g.get("gap_m", GAP)) * n) / ds), _track.size())
		var wide := float(g.get("box_half_width_m", 1.25))
		var size := wide / 1.25                                    # a kart's box is the same shape, smaller
		var f := _track.tangents[i]
		var l := _track.left_normal(i)
		var c := _at(i, _grid_side(_track, i, n), Y)
		var thick := maxf(0.14 * size, 0.08)
		for bar: Array in [[c - l * wide, c + l * wide, f * thick], [c - l * wide, c - l * (wide - thick), -f * 1.3 * size], [c + l * (wide - thick), c + l * wide, -f * 1.3 * size]]:
			CircuitDressing._quad(st, [bar[0], bar[1], bar[1] + bar[2], bar[0] + bar[2]], Vector3.UP, WHITE)
		TrackMesh.text(self, str(n + 1), Transform3D(Basis(-l, f, Vector3.UP), c + f * 0.75 * size + Vector3.UP * 0.004), 0.75 * size, WHITE, 90.0)
	_road(st, "Grid")


func _road(st: SurfaceTool, name_: String) -> void:
	var mi := MeshInstance3D.new()
	mi.name = name_
	mi.mesh = st.commit()
	mi.material_override = TrackBuilder._road_material()
	add_child(mi)


## A lattice truss on two towers. On the pit side the tower stands on the pit wall.
func _gantry(pit: PitLane, obstacles: RefCounted) -> void:
	var t := TrackMesh.new()
	t.stand(_track.points[0], -_track.tangents[0])
	var left := _track.half_width_left[0] + 2.4
	var right := _track.half_width_right[0] + 2.4
	var k := pit.k_at(0) if pit != null else -1
	if k >= pit_from(pit) and k >= 0:
		if pit.side > 0.0:
			left = pit.wall(k)
		else:
			right = pit.wall(k)
	# The frame looks back at the arriving cars: the drivers' left is its -x.
	var x0 := -left
	var x1 := right
	const LO := 5.7
	const HI := 6.9
	for x: float in [x0, x1]:
		for q: Array in [[-0.22, -0.22], [0.22, -0.22], [0.22, 0.22], [-0.22, 0.22]]:
			t.box(Vector3(0.07, HI + 0.6, 0.07), Vector3(x + q[0], (HI - 0.6) * 0.5, q[1]), GREY)
		for h in 7:
			t.bar(Vector3(x - 0.22, h * 0.95, 0.22), Vector3(x + 0.22, h * 0.95 + 0.95, 0.22), 0.02, 0.02, GREY, 4, false)
		t.box(Vector3(0.75, 0.5, 0.75), Vector3(x, 0.05, 0), Color(0.70, 0.69, 0.66))
		if obstacles != null and k < 0:
			obstacles.AddCircle(t.at * Vector3(x, 0, 0), 0.5)
	for y: float in [LO, HI]:
		for z: float in [-0.22, 0.22]:
			t.box(Vector3(x1 - x0, 0.07, 0.07), Vector3((x0 + x1) * 0.5, y, z), GREY, true)
	var bays := int((x1 - x0) / 1.2)
	for b in bays:
		var a := x0 + (x1 - x0) * b / bays
		var e := x0 + (x1 - x0) * (b + 1) / bays
		for z: float in [-0.22, 0.22]:
			t.bar(Vector3(a, LO if b % 2 == 0 else HI, z), Vector3(e, HI if b % 2 == 0 else LO, z), 0.02, 0.02, GREY, 4, false)
	const mid := 0.0
	# Name board to both sides, with a chequered band.
	var title := String(_track.meta.get("name", "")).to_upper()
	var wide := minf(maxf(4.5, 0.62 * title.length() + 1.2), x1 - x0 - 1.0)
	t.box(Vector3(wide, 0.95, 0.10), Vector3(mid, HI + 0.62, 0.0), Color(0.05, 0.18, 0.32), true)
	for c in int(wide / 0.25):
		for r in 2:
			for z: float in [0.056, -0.056]:
				t.quad(Vector3(mid - wide * 0.5 + c * 0.25, HI + 0.14 + r * 0.12, z), Vector3(mid - wide * 0.5 + c * 0.25 + 0.25, HI + 0.14 + r * 0.12, z),
					Vector3(mid - wide * 0.5 + c * 0.25 + 0.25, HI + 0.26 + r * 0.12, z), Vector3(mid - wide * 0.5 + c * 0.25, HI + 0.26 + r * 0.12, z), Vector3(0, 0, z), WHITE if (c + r) % 2 == 0 else BLACK)
	TrackMesh.text(self, title, t.at * Transform3D(Basis(), Vector3(mid, HI + 0.74, 0.07)), 0.62, WHITE, 500.0)
	TrackMesh.text(self, title, t.at * Transform3D(Basis(Vector3.UP, PI), Vector3(mid, HI + 0.74, -0.07)), 0.62, WHITE, 500.0)
	# Five pairs of start lights.
	for c in 5:
		t.box(Vector3(0.55, 1.05, 0.16), Vector3(mid + (c - 2) * 0.85, 5.05, 0.25), BLACK, true)
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.30, 0.04, 0.04)
		_lamps.append(m)
		for y: float in [5.28, 4.82]:
			var l := MeshInstance3D.new()
			var s := SphereMesh.new()
			s.radius = 0.16
			s.height = 0.20
			s.radial_segments = 12
			s.rings = 5
			l.mesh = s
			l.material_override = m
			l.transform = t.at * Transform3D(Basis(), Vector3(mid + (c - 2) * 0.85, y, 0.33))
			add_child(l)
	# Rostrum beside the line on the side away from the pits.
	var sx := x1 if pit != null and pit.side > 0.0 else x0
	var o := signf(sx)
	t.box(Vector3(1.6, 1.9, 1.6), Vector3(sx + o * 1.9, 0.5, -1.4), Color(0.70, 0.69, 0.66))
	for q: Array in [[-0.75, -0.75], [0.75, -0.75], [0.75, 0.75], [-0.75, 0.75]]:
		t.box(Vector3(0.05, 1.05, 0.05), Vector3(sx + o * 1.9 + q[0], 1.95, -1.4 + q[1]), GREY)
	t.box(Vector3(1.6, 0.05, 0.05), Vector3(sx + o * 1.9, 2.45, -0.65), GREY)
	rostrum = t.at * Vector3(sx + o * 1.9, 1.45, -1.4)
	t.finish(self, "Gantry")


static func pit_from(pit: PitLane) -> int:
	return pit.wall_a if pit != null else 0


## Lights 1..on lit, the rest dark.
func set_lights(on: int) -> void:
	for k in _lamps.size():
		var lit := k < on
		_lamps[k].albedo_color = Color(1.0, 0.10, 0.06) if lit else Color(0.30, 0.04, 0.04)
		_lamps[k].emission_enabled = lit
		_lamps[k].emission = Color(1.0, 0.08, 0.04)
		_lamps[k].emission_energy_multiplier = 3.0
