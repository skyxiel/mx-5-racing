class_name DriveSelftestBase
extends Node
## Shared helpers of the drive self-test (`-- --selftest`).

var drive: DriveScene
var _failures := PackedStringArray()


func _init(scene: DriveScene) -> void:
	drive = scene


func _check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		_failures.append(what)


## Waits n physics ticks and n rendered frames (sim input is sampled per physics tick).
func _frames(n: int) -> void:
	for k in n:
		await get_tree().physics_frame
		await get_tree().process_frame


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout
