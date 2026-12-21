class_name ReplayCamera
extends Camera3D
## TV-style trackside camera: cuts to whichever fixed mount is nearest the car,
## aims at it and zooms so the car keeps roughly the same size on screen.
## (Live for now; a true replay needs recorded telemetry, §17 — later.)

@export var target: Node3D
## Trackside mount points in world space [m]. Set per track in the scene.
@export var mounts: PackedVector3Array = PackedVector3Array()
## Width of the region to keep in frame [m]; drives the zoom.
@export var framing_size: float = 9.0
@export var min_fov: float = 8.0   ## [deg]
@export var max_fov: float = 60.0  ## [deg]

var mount_index := -1


func _ready() -> void:
	process_priority = 10   # after the car has been moved this frame


func _process(_delta: float) -> void:
	if target == null or mounts.is_empty():
		return
	var car := target.global_position
	var best := 0
	for i in mounts.size():
		if mounts[i].distance_squared_to(car) < mounts[best].distance_squared_to(car):
			best = i
	mount_index = best
	global_position = mounts[best]
	var aim := car + Vector3.UP * 0.8
	var d := global_position.distance_to(aim)
	if d > 1.0e-3:
		look_at(aim, Vector3.UP)
		# Vertical FOV that spans `framing_size` at distance d.
		fov = clampf(rad_to_deg(2.0 * atan(framing_size / (2.0 * d))), min_fov, max_fov)
