class_name DataPath
extends RefCounted
## Where the game's data files are (ADR-044). `config/` and `track/` are hidden from Godot, so an exported game has
## them in a `data` folder beside the program; in the project they are read from the project folder.
## The C# side is DataPaths.cs; the self-test checks that both give the same answer.


## Folder that holds config/ and track/, as an ordinary disk path.
static func root() -> String:
	if OS.has_feature("template"):
		return OS.get_executable_path().get_base_dir().path_join("data")
	return ProjectSettings.globalize_path("res://").trim_suffix("/")


## Disk path for a data file given as res://config/..., res://track/..., res://VERSION or res://CREDITS.md.
## Anything else (user://, a full path) is returned as it is.
static func at(path: String) -> String:
	return root().path_join(path.trim_prefix("res://")) if path.begins_with("res://") else path
