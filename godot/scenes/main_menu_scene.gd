extends Node3D
## Main menu backdrop: the car turning slowly in the workshop. The menu itself is
## Game's UI (MainMenu screen); this scene only tells Game it is ready.

@onready var table: Node3D = $Turntable
@onready var cam: Camera3D = $Camera


func _ready() -> void:
	($WorldEnvironment as WorldEnvironment).environment = ($Workshop as CarWorkshop).environment()
	show_car()
	cam.look_at(Vector3(-2.3, 0.45, 0.0))
	Game.settings.apply_scene(get_tree())
	Game.on_menu_scene_ready(self)


## The car in use; called again when the player changes it.
func show_car() -> void:
	var car := $Turntable/Car as Mx5Car
	car.set_look(Game.car_look())
	car.stand()


func _process(delta: float) -> void:
	table.rotation.y += delta * 0.18
