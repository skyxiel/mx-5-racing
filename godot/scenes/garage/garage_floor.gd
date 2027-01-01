class_name GarageFloor
extends RefCounted
## What stops somebody on foot in the garage (Walker.field): walls, furniture and cars. Cars are as high as CAR_TOP, so the
## camera behind the driver looks over them.

const CAR_TOP := 1.3                     ## [m]

var room: GarageRoom
var _last := Vector2.INF                 ## the last free place, for a gap too narrow to walk through


func _init(garage_room: GarageRoom) -> void:
	room = garage_room


## The nearest free point to p for something of this radius. The name is ObstacleField's, which Walker calls too.
func PushOut(p: Vector3, radius: float) -> Vector3:
	var at := Vector2(p.x, p.z)
	var low := p.y < CAR_TOP
	var free: Variant = room.hall.plan.clear(at, radius, room.garage.cars.map(room.print_of) if low else [])
	if free == null:
		free = _last if low and _last.distance_to(at) < 0.6 else at
	elif low:
		_last = free
	return Vector3(free.x, p.y, free.y)
