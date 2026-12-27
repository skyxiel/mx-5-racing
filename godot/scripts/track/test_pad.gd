class_name TestPad
extends Node3D
## Open asphalt test area next to the mini track: a cone circle for steady
## cornering, a slalom, and a straight lane for acceleration/braking runs.
## Layout is PLACEHOLDER (invented for testing). Cones are visual only: nothing
## collides yet, so "hitting" one does nothing.

## Pad rectangle in Godot world coordinates [m].
@export var pad_centre: Vector3 = Vector3(100.0, 0.0, -100.0)
@export var pad_size: Vector2 = Vector2(120.0, 200.0)   ## X by Z
@export var circle_centre: Vector3 = Vector3(100.0, 0.0, -160.0)
@export var circle_radius: float = 15.0
@export var slalom_x: float = 65.0
@export var lane_x: float = 135.0

## Where to put the car on the pad, facing -Z.
var spawn_position: Vector3:
	get: return Vector3(lane_x, 0.0, pad_centre.z + pad_size.y * 0.5 - 8.0)


func _ready() -> void:
	var pad := MeshInstance3D.new()
	pad.name = "Asphalt"
	var pm := PlaneMesh.new()
	pm.size = pad_size
	pad.mesh = pm
	pad.position = pad_centre + Vector3.UP * 0.015
	pad.material_override = _mat(Color(0.24, 0.24, 0.26))
	add_child(pad)

	var cone := _cone_mesh()
	# Circle: 16 cones around the inside of the cornering circle.
	for k in 16:
		var a := TAU * k / 16.0
		_cone(cone, circle_centre + Vector3(cos(a), 0, sin(a)) * circle_radius)
	# Slalom: cones every 15 m along X = slalom_x.
	var z0 := pad_centre.z + pad_size.y * 0.5 - 25.0
	for k in 8:
		_cone(cone, Vector3(slalom_x, 0, z0 - 15.0 * k))
	# Straight lane: cone pairs every 20 m, 4 m apart, plus a braking-zone line.
	for k in 9:
		var z := pad_centre.z + pad_size.y * 0.5 - 5.0 - 20.0 * k
		_cone(cone, Vector3(lane_x - 2.0, 0, z))
		_cone(cone, Vector3(lane_x + 2.0, 0, z))
	var brake_line := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(4.0, 0.01, 0.5)
	brake_line.mesh = bm
	brake_line.position = Vector3(lane_x, 0.03, pad_centre.z - 40.0)
	brake_line.material_override = _mat(Color(1.0, 0.85, 0.1))
	add_child(brake_line)
	var label := Label3D.new()
	label.text = "TEST PAD"
	label.font_size = 256
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = Vector3(pad_centre.x, 6.0, pad_centre.z + pad_size.y * 0.5 + 4.0)
	add_child(label)


## The tarmac in world x and z, for the physics.
func area() -> Rect2:
	return Rect2(pad_centre.x - pad_size.x * 0.5, pad_centre.z - pad_size.y * 0.5, pad_size.x, pad_size.y)


## True if `p` is on the pad's asphalt.
func contains(p: Vector3) -> bool:
	return absf(p.x - pad_centre.x) <= pad_size.x * 0.5 and absf(p.z - pad_centre.z) <= pad_size.y * 0.5


func _cone_mesh() -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = 0.03
	m.bottom_radius = 0.15
	m.height = 0.45
	m.material = _mat(Color(1.0, 0.45, 0.05))
	return m


func _cone(mesh: Mesh, at: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = at + Vector3.UP * 0.225
	add_child(mi)


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	return m
