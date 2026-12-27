class_name SaveStore
extends RefCounted
## Every player file (settings, controls, laps, colours) is read and written here (ADR-045).
##   write: a temporary file first, then swapped in; the version before it is kept as FILE.bak
##   read:  a damaged or missing file is replaced by its .bak; the damaged one is kept as FILE.damaged
## so a crash, a full disk or a bad edit never silently costs the player their data.

## Plain-English lines for the player ("settings.json was damaged..."). Game shows and clears them.
static var notices := PackedStringArray()


static func exists(path: String) -> bool:
	return FileAccess.file_exists(path) or FileAccess.file_exists(path + ".bak")


## The parsed JSON object of a file, or {} if there is none (or nothing readable).
static func read(path: String) -> Dictionary:
	var main: Variant = _parse(path)
	if main is Dictionary:
		return main
	var damaged := FileAccess.file_exists(path)
	if damaged:
		DirAccess.copy_absolute(_abs(path), _abs(path + ".damaged"))
	var back: Variant = _parse(path + ".bak")
	if back is Dictionary:
		notices.append("%s could not be read. The last good copy was used instead." % path.get_file())
		return back
	if damaged:
		notices.append("%s could not be read, so it starts fresh. The old file is kept as %s.damaged." % [path.get_file(), path.get_file()])
	return {}


## Returns false (and leaves the old file alone) if the new one could not be written in full.
static func write(path: String, data: Dictionary, indent := "  ") -> bool:
	var tmp := path + ".tmp"
	var text := JSON.stringify(data, indent)
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return _failed(path)
	f.store_string(text)
	f.flush()
	var ok := f.get_error() == OK
	f.close()
	if not ok or FileAccess.get_file_as_string(tmp) != text:
		DirAccess.remove_absolute(_abs(tmp))
		return _failed(path)
	if _parse(path) is Dictionary:      # never replace a good backup with a damaged file
		DirAccess.copy_absolute(_abs(path), _abs(path + ".bak"))
	if DirAccess.rename_absolute(_abs(tmp), _abs(path)) != OK:
		return _failed(path)
	return true


## Deletes a file on purpose (restore defaults): the backup goes too, or it would come back.
static func remove(path: String) -> void:
	for p: String in [path, path + ".bak", path + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(_abs(p))


static func _failed(path: String) -> bool:
	push_error("SaveStore: cannot write %s" % path)
	notices.append("%s could not be saved. Check for free disk space." % path.get_file())
	return false


static func _parse(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var j := JSON.new()      # parse() rather than parse_string(): no engine error for a file we recover from
	return j.data if j.parse(FileAccess.get_file_as_string(path)) == OK else null


static func _abs(path: String) -> String:
	return ProjectSettings.globalize_path(path)
