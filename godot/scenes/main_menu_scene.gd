extends Node3D
## Main menu backdrop: the car on a slowly turning turntable. The menu itself is
## Game's UI (MainMenu screen); this scene only tells Game it is ready.

@onready var table: Node3D = $Turntable
@onready var cam: Camera3D = $Camera


func _ready() -> void:
	var car := $Turntable/Car as Mx5Car
	if car != null:
		car.apply_state(VehicleState.new())
	cam.look_at(Vector3(-2.3, 0.45, 0.0))
	Game.settings.apply_scene(get_tree())
	Game.on_menu_scene_ready()


func _process(delta: float) -> void:
	table.rotation.y += delta * 0.18
