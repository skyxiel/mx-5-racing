class_name SpeedRoute
extends RefCounted
## The fixed camera paths of the speed test on the Vale map. Same data files, same path,
## every run: position is a function of the time through the scene (u = 0..1) only.

const SCENES := ["Start car park", "Woodland", "Bowl", "Custom circuit (chase view)"]
## Heaviest woodland view: of eight well-wooded roads, this stretch draws the most primitives (R100, samples 0..100).
const WOOD_ROAD := "R100"
const WOOD_FROM := 0
const WOOD_TO := 100
const BOWL_RADIUS := 511.0      ## lane 3, as the self-test's bowl lap
const BOWL_LENGTH := 320.0      ## [m] travelled in the scene
const CHASE_LENGTH := 300.0     ## [m] of the custom circuit, from the start line

var drive: DriveScene
var car_park := Vector3.ZERO    ## where the car stands in the car park scene
var _car_height := 0.0          ## car state origin above the ground


func _init(scene: DriveScene) -> void:
	drive = scene
	drive.spawner.reset_to_grid()
	car_park = drive.current.position
	_car_height = car_park.y - float(drive.sim.FieldHeightAt(car_park))


## Places the camera for scene i at u; returns the car pose to draw.
func pose(i: int, u: float, cam: Camera3D) -> VehicleState:
	var car: VehicleState = drive.current.copy()
	match i:
		0:
			var a := u * TAU * 0.75
			var at := car_park + Vector3(12.0 * sin(a), 2.2, 12.0 * cos(a))
			cam.look_at_from_position(at, car_park + Vector3.UP * 0.3)
		1:
			var pts: PackedVector3Array = drive.roads.pts[WOOD_ROAD]
			var path := pts.slice(WOOD_FROM, mini(WOOD_TO + 1, pts.size()))
			var length := 0.0
			for k in path.size() - 1:
				length += path[k].distance_to(path[k + 1])
			var s := u * maxf(length - 15.0, 0.0)
			cam.look_at_from_position(_ground(_along(path, s), 1.6), _ground(_along(path, s + 15.0), 1.3))
		2:
			var a := -PI / 2.0 + u * BOWL_LENGTH / BOWL_RADIUS
			var b := a + 30.0 / BOWL_RADIUS
			cam.look_at_from_position(_ground(Vector3(-BOWL_RADIUS * sin(a), 0.0, -BOWL_RADIUS * cos(a)), 2.5),
				_ground(Vector3(-BOWL_RADIUS * sin(b), 0.0, -BOWL_RADIUS * cos(b)), 1.0))
		3:
			var path := drive.track.points
			var s := u * CHASE_LENGTH
			var at := _along(path, s)
			var fwd := (_along(path, s + 3.0) - at).normalized()
			car.position = _ground(at, _car_height)
			car.orientation = Basis.looking_at(fwd).get_rotation_quaternion()
			var flat := Vector3(fwd.x, 0.0, fwd.z).normalized()
			# Same framing as the Chase camera (drive_test.tscn: 5.8 m back, 1.9 m up).
			cam.look_at_from_position(car.position - flat * 5.8 + Vector3.UP * 1.9, car.position + flat * 1.5 + Vector3.UP * 0.9)
	return car


func _ground(p: Vector3, above: float) -> Vector3:
	return Vector3(p.x, float(drive.sim.FieldHeightAt(p)) + above, p.z)


## Point s metres along an open polyline (held at the last point).
static func _along(path: PackedVector3Array, s: float) -> Vector3:
	for k in path.size() - 1:
		var d := path[k].distance_to(path[k + 1])
		if s <= d and d > 0.0:
			return path[k].lerp(path[k + 1], s / d)
		s -= d
	return path[path.size() - 1]
