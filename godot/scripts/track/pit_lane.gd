class_name PitLane
extends RefCounted
## The pit lane of a circuit, from the "pit" entry of its json (tools/track/uk_pits.py). Everything is measured from the
## centre line of the lap, so any point is a lap sample plus metres sideways; `k` counts the lane's own samples from its entry.

const GRACE := 0.8            ## [m/s] over the limit before anyone minds

var side := 1.0               ## +1 = left of the road, -1 = right
var half := 4.0               ## [m] half the width of the fast lane
var limit := 60.0 / 3.6       ## [m/s]
var boxes: Array = []         ## [m] along the lap, one per box
var has_building: Array = []  ## 1 = a real building stands behind that box
var basis := ""
var from_i := 0
var wall_a := 0               ## first and last k beside the pit wall: here the speed limit counts
var wall_b := 0

var _t: TrackGeometry
var _mid: Array = []
var _outer: Array = []


## null when the track has none.
static func of(track: TrackGeometry) -> PitLane:
	var d: Dictionary = track.meta.get("pit", {})
	if d.is_empty():
		return null
	var p := PitLane.new()
	p._t = track
	p.side = float(d.side)
	p.half = float(d.half_width_m)
	p.limit = float(d.limit_kph) / 3.6
	p.boxes = d.boxes_s_m
	p.has_building = d.box_has_building
	p.basis = String(d.basis)
	p.from_i = int(d.from_i)
	p._mid = d.mid_m
	p._outer = d.outer_m
	p.wall_a = int(d.wall_i[0]) - p.from_i
	p.wall_b = int(d.wall_i[1]) - p.from_i
	return p


func size() -> int:
	return _mid.size()


## Lane sample beside lap sample i, or -1 where there is no lane.
func k_at(i: int) -> int:
	var n := _t.size()
	var k := posmod(i - from_i, n)
	return k if k < _mid.size() else -1


func lap_index(k: int) -> int:
	return posmod(from_i + k, _t.size())


func k_of_s(s: float) -> int:
	return clampi(roundi(s / (_t.length / _t.size())) - from_i, 0, size() - 1)


func road_edge(k: int) -> float:
	var i := lap_index(k)
	return _t.half_width_left[i] if side > 0.0 else _t.half_width_right[i]


func mid(k: int) -> float:
	return float(_mid[clampi(k, 0, size() - 1)])


func outer(k: int) -> float:
	return float(_outer[clampi(k, 0, size() - 1)])


## Metres from the centre line to the pit wall.
func wall(k: int) -> float:
	var edge := road_edge(k)
	return edge + clampf((mid(k) - half - edge) * 0.5, 0.45, 2.5)


## A point `off` metres from the centre line on the pit side (Godot frame).
func point(k: int, off: float) -> Vector3:
	var i := lap_index(k)
	return _t.points[i] + _t.left_normal(i) * side * off


func forward(k: int) -> Vector3:
	return _t.tangents[lap_index(k)]


## Away from the track.
func out(k: int) -> Vector3:
	return _t.left_normal(lap_index(k)) * side


## Metres from the centre line towards the pits.
func across(p: Vector3, i: int) -> float:
	return _t.lateral_offset(p, i) * side


## On the pit lane or its ramps, beside lap sample i.
func on_lane(p: Vector3, i: int) -> bool:
	var k := k_at(i)
	return k >= 0 and across(p, i) > 0.0 and across(p, i) < outer(k) + 0.6


## Behind the pit wall, where the speed limit counts.
func behind_wall(p: Vector3, i: int) -> bool:
	var k := k_at(i)
	return k >= wall_a and k <= wall_b and k >= 0 and across(p, i) > wall(k) and across(p, i) < outer(k) + 1.0


## Middle of box b, in the working lane next to the garages, and the direction the car faces.
func box_at(b: int) -> Array:
	var s := float(boxes[clampi(b, 0, boxes.size() - 1)])
	var k := k_of_s(s)
	return [point(k, box_offset(k)), forward(k)]


func box_offset(k: int) -> float:
	return outer(k) - minf(1.7, maxf(outer(k) - mid(k) - half, 2.6) * 0.5)


## The box the car stands in, or -1.
func box_of(p: Vector3, i: int) -> int:
	var k := k_at(i)
	if k < 0 or across(p, i) < mid(k) + half - 0.9 or across(p, i) > outer(k) + 0.6:
		return -1
	var s := (from_i + k) * _t.length / _t.size()
	for b in boxes.size():
		if absf(float(boxes[b]) - s) < 4.6:
			return b
	return -1


## True where garages or awnings stand in the place of the outer barrier (pit side only).
func is_front(i: int, sign_: float) -> bool:
	var k := k_at(i)
	return sign_ == side and k >= 0 and not boxes.is_empty() and k >= k_of_s(float(boxes[0]) - 6.0) and k <= k_of_s(float(boxes[-1]) + 6.0)
