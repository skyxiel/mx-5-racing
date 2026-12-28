class_name DriveSeat
extends RefCounted
## Stands the drawn car on the drawn road. Roads, kerbs and pit lanes are drawn 2 to 11 cm above the ground the tyres stand on, so
## that the land never shows through them; without this the tyres are buried by that much (ADR-079). Display only.

const PIT_Y := 0.024           ## [m] PitDressing draws the lane this far above the track's own height
const SMOOTH_S := 0.04         ## [s] a road's edge or a kerb is taken like a small bump, not a jump

var drive: DriveScene


func _init(scene: DriveScene) -> void:
	drive = scene


## Before car.apply_state(s). dt = 0: at once.
func settle(car: Mx5Car, s: VehicleState, dt: float) -> void:
	var at := Transform3D(Basis(s.orientation), s.position)
	var k := 1.0 if dt <= 0.0 or s.position.distance_squared_to(car.position) > 25.0 else 1.0 - exp(-dt / SMOOTH_S)
	for w in VehicleState.WHEEL_COUNT:
		car.road_lift[w] = lerpf(car.road_lift[w], lift_at(at * car.corner_point(w)), k)


## The same for a car that is only looked at (rivals, the ghost): the height of the road under its middle, for all wheels.
func settle_simply(car: Mx5Car, s: VehicleState) -> void:
	car.road_lift.fill(drive.vale.DrawnLift(s.position) if drive.vale != null else TrackBuilder.ROAD_Y)


## How far the drawn surface lies above the physics ground at p [m].
func lift_at(p: Vector3) -> float:
	if drive.vale != null:
		return drive.vale.DrawnLift(p)
	var i := drive.track.nearest_index(p, drive.timer.index, 12) if drive.timer.index >= 0 else drive.track.nearest_index(p)
	var ground: float = drive.sim.GroundHeightAt(p)
	var y := drive.track_builder.drawn_height_at(p, i)
	if is_nan(y):
		return PIT_Y if drive.pit.lane != null and drive.pit.lane.on_lane(p, i) else 0.0
	return clampf(y - ground, 0.0, 0.1)
