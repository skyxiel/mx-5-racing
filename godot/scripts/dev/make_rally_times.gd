extends SceneTree
## Starts rally_times.gd once the game's own nodes are there; how to run it is written in that file.


func _initialize() -> void:
	await process_frame
	root.add_child((load("res://godot/scripts/dev/rally_times.gd") as GDScript).new())
