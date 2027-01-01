class_name GaragePlan
extends RefCounted
## The garage floor seen from above: where a car may stand. A footprint is {at: Vector2, half: Vector2, yaw}.

const GAP := 0.12                        ## kept clear round every car [m]
const WALL := Vector2(0.35, 0.35)        ## from the free floor to the wall

var room := Vector2(12.6, 8.6)           ## half size of the free floor
var fixed: Array[Dictionary] = []        ## benches, shelves, posts


static func print_of(at: Vector2, half: Vector2, yaw := 0.0) -> Dictionary:
	return {"at": at, "half": half, "yaw": yaw}


## Its two directions on the floor (x, z), as a Node3D turned by yaw has them.
static func _axes(p: Dictionary) -> Array[Vector2]:
	return [Vector2(cos(p.yaw), -sin(p.yaw)), Vector2(sin(p.yaw), cos(p.yaw))]


static func _reach(p: Dictionary, along: Vector2) -> float:
	var a := _axes(p)
	return absf(a[0].dot(along)) * p.half.x + absf(a[1].dot(along)) * p.half.y


static func overlap(a: Dictionary, b: Dictionary) -> bool:
	for axis: Vector2 in _axes(a) + _axes(b):
		if absf((b.at - a.at).dot(axis)) >= _reach(a, axis) + _reach(b, axis):
			return false
	return true


static func contains(p: Dictionary, at: Vector2) -> bool:
	var a := _axes(p)
	return absf((at - p.at).dot(a[0])) <= p.half.x and absf((at - p.at).dot(a[1])) <= p.half.y


## How far a point is outside a footprint, and the nearest point `r` away from it.
static func gap(p: Dictionary, at: Vector2) -> float:
	var a := _axes(p)
	var q := Vector2((at - p.at).dot(a[0]), (at - p.at).dot(a[1]))
	return (q - q.clamp(-p.half, p.half)).length()


static func out_of(p: Dictionary, at: Vector2, r: float) -> Vector2:
	var a := _axes(p)
	var q := Vector2((at - p.at).dot(a[0]), (at - p.at).dot(a[1]))
	var out := q - q.clamp(-p.half, p.half)
	if out.length() >= r:
		return at
	if out.length() > 1e-4:
		q = q - out + out.normalized() * r
	elif p.half.x - absf(q.x) < p.half.y - absf(q.y):
		q.x = (p.half.x + r) * (1.0 if q.x >= 0.0 else -1.0)
	else:
		q.y = (p.half.y + r) * (1.0 if q.y >= 0.0 else -1.0)
	return p.at + a[0] * q.x + a[1] * q.y


## The free point near `at` for somebody of radius r, or null where it is too narrow.
func clear(at: Vector2, r: float, others: Array) -> Variant:
	var things := fixed + others
	for i in 8:
		var was := at
		for o: Dictionary in things:
			at = out_of(o, at, r)
		at = at.clamp(-room - WALL + Vector2(r, r), room + WALL - Vector2(r, r))
		if at.distance_to(was) < 0.002:
			return at
	return null


## Keeps the whole footprint inside the walls.
func inside(p: Dictionary) -> Vector2:
	var r := Vector2(_reach(p, Vector2.RIGHT), _reach(p, Vector2.DOWN))
	return p.at.clamp(r - room, room - r)


func fits(p: Dictionary, others: Array) -> bool:
	var wide := print_of(p.at, p.half + Vector2(GAP, GAP), p.yaw)
	return inside(p).is_equal_approx(p.at) and not (fixed + others).any(func(o: Dictionary) -> bool: return overlap(wide, o))


## The free spot nearest to p, or null when the floor is full.
func free_spot(p: Dictionary, others: Array) -> Variant:
	var best: Variant = null
	var step := 0.4
	for ix in range(-ceili(room.x / step), ceili(room.x / step) + 1):
		for iz in range(-ceili(room.y / step), ceili(room.y / step) + 1):
			var at := Vector2(ix, iz) * step
			if (best == null or at.distance_squared_to(p.at) < (best as Vector2).distance_squared_to(p.at)) and fits(print_of(at, p.half, p.yaw), others):
				best = at
	return best
