class_name Updates
extends Node
## Looks once per run whether GitHub has a newer published version, and offers it in the main menu (ADR-190).
## The work of updating stays with the players' launcher (ADR-072): "Update" starts it, and fetches it first if this PC
## does not have it. Owned by Game. Only asks for the public list of releases and sends nothing about the player.

signal changed

const FEED := "https://api.github.com/repos/skyxiel/mx-5-racing/releases?per_page=30"
const LAUNCHER := "MX-5-Racing-Launcher.exe"
const MAX_LAUNCHER_BYTES := 20_000_000

var feed := FEED          ## the tests use their own server
var found := {}           ## the newer version: {version, launcher_url, sha256}; {} = none
var problem := ""         ## why the last "Update" did not work
var busy := false
var _asked := false


## Only the finished Windows game can be updated this way.
static func possible() -> bool:
	return OS.has_feature("template") and OS.has_feature("windows")


static func here() -> String:
	return FileAccess.get_file_as_string(DataPath.at("res://VERSION")).strip_edges()


## Where the launcher keeps itself (Shortcuts.cs, GameLibrary.DefaultRoot).
static func launcher_path() -> String:
	return OS.get_environment("LOCALAPPDATA").path_join("MX-5 Racing").path_join(LAUNCHER)


func look() -> void:
	if _asked or not bool(Game.settings.get_value("gameplay", "look_for_updates")):
		return
	_asked = true
	var reply := await _download(feed, 8.0)
	if reply.is_empty():
		return    # no internet: nothing to offer, and nothing worth a message
	found = newest((reply as PackedByteArray).get_string_from_utf8(), here())
	if not found.is_empty():
		changed.emit()


func start() -> void:
	if busy or found.is_empty():
		return
	busy = true
	problem = ""
	changed.emit()
	var path := launcher_path()
	if not FileAccess.file_exists(path):
		problem = await _fetch_launcher(path)
	if problem == "" and OS.create_process(path, []) <= 0:
		problem = "The launcher could not be started."
	busy = false
	if problem == "":
		get_tree().quit()     # the launcher can only replace a game that is closed
	else:
		changed.emit()


## "" when the launcher is at `path`, else what went wrong. It is only kept if it matches the checksum GitHub gives.
func _fetch_launcher(path: String) -> String:
	var file := await _download(found.launcher_url, 60.0)
	if file.is_empty():
		return "GitHub could not be reached. Check your internet connection."
	if sha256(file) != found.sha256:
		return "The download was damaged. Try again."
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return "Windows would not let the game save the launcher."
	var ok := f.store_buffer(file)
	f.close()
	if not ok:
		DirAccess.remove_absolute(path)
		return "The launcher could not be saved. Is the disk full?"
	return ""


func _download(url: String, timeout_s: float) -> PackedByteArray:
	var http := HTTPRequest.new()
	http.timeout = timeout_s
	http.body_size_limit = MAX_LAUNCHER_BYTES
	add_child(http)
	var reply: Array = [0, 0, null, PackedByteArray()]
	if http.request(url, ["User-Agent: MX-5-Racing", "Accept: */*"]) == OK:
		reply = await http.request_completed
	http.queue_free()
	return reply[3] if reply[0] == HTTPRequest.RESULT_SUCCESS and reply[1] == 200 else PackedByteArray()


static func sha256(bytes: PackedByteArray) -> String:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(bytes)
	return h.finish().hex_encode()


## The newest published version in GitHub's answer that is newer than `current` and can be installed, or {}.
## The same rules as the launcher's ReleaseFeed.cs.
static func newest(json: String, current: String) -> Dictionary:
	var reader := JSON.new()
	var best := {}
	if reader.parse(json) != OK or not reader.data is Array:    # such as the login page of a public Wi-Fi
		return best
	var list: Array = reader.data
	for r: Variant in list:
		if not r is Dictionary or bool(r.get("draft", false)):
			continue
		var version := String(r.get("tag_name", "")).trim_prefix("v")
		if compare(version, String(best.get("version", current))) <= 0:
			continue
		var files := {}
		for a: Variant in r.get("assets", []):
			files[String(a.get("name", ""))] = a
		var sha := String((files.get(LAUNCHER, {}) as Dictionary).get("digest", "")).trim_prefix("sha256:")
		if files.has("MX-5-Racing-%s-windows.zip" % version) and sha.length() == 64:
			best = {"version": version, "launcher_url": String(files[LAUNCHER].browser_download_url), "sha256": sha}
	return best


## -1, 0 or 1, as semantic versioning orders them: 0.3.0-alpha < 0.3.0-alpha.2 < 0.3.0 < 0.3.1-alpha.
## Anything that is not a version counts as older than every version.
static func compare(a: String, b: String) -> int:
	var x := _parts(a)
	var y := _parts(b)
	if x.is_empty() or y.is_empty():
		return signi(x.size() - y.size())
	for i in 3:
		if x[i] != y[i]:
			return signi(x[i] - y[i])
	var p: PackedStringArray = x[3]
	var q: PackedStringArray = y[3]
	if p.is_empty() or q.is_empty():
		return signi(q.size() - p.size())
	for i in mini(p.size(), q.size()):
		if p[i] == q[i]:
			continue
		if p[i].is_valid_int() and q[i].is_valid_int():
			return signi(int(p[i]) - int(q[i]))
		if p[i].is_valid_int() != q[i].is_valid_int():
			return -1 if p[i].is_valid_int() else 1
		return -1 if p[i] < q[i] else 1
	return signi(p.size() - q.size())


## [major, minor, patch, pre-release parts], or [] when it is not a version.
static func _parts(text: String) -> Array:
	var shape := RegEx.create_from_string("^([0-9]{1,6})\\.([0-9]{1,6})\\.([0-9]{1,6})(?:-([0-9A-Za-z.]+))?$")
	var m := shape.search(text)
	if m == null:
		return []
	return [int(m.get_string(1)), int(m.get_string(2)), int(m.get_string(3)), m.get_string(4).split(".", false)]
