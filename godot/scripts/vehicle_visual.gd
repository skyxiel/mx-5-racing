class_name VehicleVisual
extends Node3D
## Draws the car from a VehicleState. Pure display: it copies pose, wheel spin,
## steering and suspension travel from the state and computes nothing itself.
##
## Geometry is a box plus four cylinders. Wheel positions and overall length come
## from docs/VEHICLE_SPECIFICATION.md (tag + register id per line); the box
## shape itself is a stand-in for a real body model.
##
## Node origin = VehicleState.position = ground point midway between the axles.
## (PLACEHOLDER reference point; the physics may choose the CG instead.)

const WHEELBASE := 2.310                       ## VERIFIED (limit), RR-001 3.4.4
const FRONT_HALF_TRACK := 1.495 * 0.5          ## VERIFIED (limit), RR-001 3.4.2
const REAR_HALF_TRACK := 1.505 * 0.5           ## VERIFIED (limit), RR-001 3.4.3
const WHEEL_RADIUS := 0.305                    ## ASSUMPTION (unloaded), RR-003
const WHEEL_WIDTH := 0.20                      ## ASSUMPTION, RR-003
const FRONT_AXLE_Z := -WHEELBASE * 0.5         ## -Z is forward in Godot
const REAR_AXLE_Z := WHEELBASE * 0.5
## Box: length = max length (VERIFIED limit, RR-001 3.4.5), centred on the
## wheelbase (PLACEHOLDER: real overhangs unknown). Width/height PLACEHOLDER,
## kept low so the cockpit eye sits above the box (open-top car).
const BODY_SIZE := Vector3(1.6, 0.5, 3.915)    ## width, height, length
const BODY_CENTRE_Y := 0.55                    ## body top 0.80 m
## Driver eye point in the body frame, used by the cockpit camera. Seat side
## (left, -X) is also a PLACEHOLDER until the spec settles it.
const DRIVER_EYE := Vector3(-0.35, 1.15, 0.25)

var _corner: Array[Node3D] = []   ## per wheel: suspension + steer pivot
var _spin: Array[Node3D] = []     ## per wheel: spin about the axle


func _ready() -> void:
	_build_body()
	var x := [-FRONT_HALF_TRACK, FRONT_HALF_TRACK, -REAR_HALF_TRACK, REAR_HALF_TRACK]
	var z := [FRONT_AXLE_Z, FRONT_AXLE_Z, REAR_AXLE_Z, REAR_AXLE_Z]
	for i in VehicleState.WHEEL_COUNT:
		_build_wheel(Vector3(x[i], WHEEL_RADIUS, z[i]))


## Copy one (interpolated) snapshot onto the visual.
func apply_state(s: VehicleState) -> void:
	global_transform = Transform3D(Basis(s.orientation), s.position)
	for i in VehicleState.WHEEL_COUNT:
		var c := _corner[i]
		# Compression (positive travel) raises the wheel relative to the body.
		c.position.y = WHEEL_RADIUS + s.suspension_travel[i]
		# Only the fronts steer.
		c.rotation.y = s.steering_angle if i < 2 else 0.0
		# Rotation about +X by +theta moves the tyre top towards +Z (backwards),
		# so forward rolling (-Z) is a negative angle.
		_spin[i].rotation.x = -fmod(s.wheel_spin_angle[i], TAU)


func _build_body() -> void:
	var mesh := BoxMesh.new()
	mesh.size = BODY_SIZE
	var mi := MeshInstance3D.new()
	mi.name = "Body"
	mi.mesh = mesh
	mi.position.y = BODY_CENTRE_Y
	mi.material_override = _material(Color(0.75, 0.1, 0.1))
	add_child(mi)
	# A small dark block on the nose so "forward" is obvious.
	var nose := MeshInstance3D.new()
	var nm := BoxMesh.new()
	nm.size = Vector3(BODY_SIZE.x * 0.6, 0.1, 0.4)
	nose.mesh = nm
	nose.position = Vector3(0.0, BODY_CENTRE_Y + BODY_SIZE.y * 0.5 + 0.05, FRONT_AXLE_Z)
	nose.material_override = _material(Color(0.1, 0.1, 0.1))
	add_child(nose)


func _build_wheel(at: Vector3) -> void:
	var corner := Node3D.new()
	corner.position = at
	add_child(corner)
	var spin := Node3D.new()
	corner.add_child(spin)
	var mesh := CylinderMesh.new()
	mesh.top_radius = WHEEL_RADIUS
	mesh.bottom_radius = WHEEL_RADIUS
	mesh.height = WHEEL_WIDTH
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.rotation.z = PI / 2.0   # cylinder axis Y -> axle along X
	mi.material_override = _material(Color(0.12, 0.12, 0.12))
	spin.add_child(mi)
	# A white stripe so wheel rotation is visible.
	var mark := MeshInstance3D.new()
	var mm := BoxMesh.new()
	mm.size = Vector3(WHEEL_WIDTH + 0.02, WHEEL_RADIUS * 1.6, 0.06)
	mark.mesh = mm
	mark.material_override = _material(Color(0.9, 0.9, 0.9))
	spin.add_child(mark)
	_corner.append(corner)
	_spin.append(spin)


func _material(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	return m
