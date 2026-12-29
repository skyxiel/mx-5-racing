class_name MapIntro
extends Node
## The scene that shows a map before the driving starts: about 11 seconds, any button skips it. DriveScene holds the car, the
## clocks and the lights until `drive.intro` is null again.
## Every map gets one: the shots are worked out from its road (auto_shots). A map with an entry in track/geometry/intro_shots.json
## gets those hand-placed shots instead; the format is in docs/CUTSCENES.md. The last shot, up and over the car, is always added.

const MUSIC := "res://godot/assets/audio/map_intro.ogg"
const PLACED := "res://track/geometry/intro_shots.json"
const CLEAR_M := 26.0                 ## [m] above the ground: over any tree
const EYE_M := 1.15                   ## [m] above the road in the low shot

static var skip_next := false         ## a restart does not show the map again

var drive: DriveScene
var scene := Cutscene.new()


func _init(d: DriveScene) -> void:
	drive = d


## Called when the map is ready. Sets drive.intro if a scene should play.
static func begin(d: DriveScene) -> void:
	var skip := skip_next
	skip_next = false
	var args := OS.get_cmdline_user_args()
	var asked := "--cutscenes" in args
	if d._selftest or Game.speed_test_waiting() or (not asked and (skip or not args.is_empty() or not bool(Game.settings.get_value("cutscenes", "maps")))):
		return
	play(d)


static func play(d: DriveScene) -> MapIntro:
	if d.intro != null or d.replay != null or d.on_foot.active:
		return null
	var list := shots_for(d)
	if list.is_empty():
		return null
	var m := MapIntro.new(d)
	m.name = "MapIntro"
	d.intro = m
	d.add_child(m)
	m._run(list)
	return m


func _run(list: Array[Dictionary]) -> void:
	add_child(scene)
	drive.hud.visible = false
	scene.finished.connect(_over)
	var words := facts(drive)
	scene.title(words[0], words[1], 0.5, 5.2)
	scene.play(list, load(MUSIC) if ResourceLoader.exists(MUSIC) else null)


## The camera stands at the car: its engine can be heard.
func at_the_car() -> bool:
	return scene.index == scene.shots.size() - 1


func stop() -> void:
	scene.end(true)


func _over(_skipped: bool) -> void:
	drive.hud.visible = true
	drive.intro = null
	queue_free()


## [the map's name, a line of facts]
static func facts(d: DriveScene) -> PackedStringArray:
	var title := String(Game._map_card(d.circuit).title)
	var line := PackedStringArray()
	if d.circuit == "vale":
		if d._mode in ["rally", "time_trial"]:
			line.append(String(d.course.title))
		else:
			line.append("Open proving ground")
	else:
		var row := UkStages.row(d.circuit)
		if not row.is_empty():
			line.append("%s, %s" % [{"hill": "Hill climb", "touge": "Mountain pass"}.get(row.kind, "Rally stage"), row.area])
		elif d.track.meta.has("layout"):
			line.append(String(d.track.meta.layout))
	if d.circuit != "vale" or d._mode in ["rally", "time_trial"]:
		line.append("%.2f km" % ((d.track.finish_s if not d.track.closed else d.track.length) / 1000.0))
	return PackedStringArray([title, "   |   ".join(line)])


# ---------------------------------------------------------------------- shots --

static func shots_for(d: DriveScene) -> Array[Dictionary]:
	var out := _placed(d)
	if out.is_empty():
		out = auto_shots(d)
	out[0]["fade_in"] = 0.5
	out.append(car_shot(d))
	return out


## Hand-placed shots of this map; [] = none.
static func _placed(d: DriveScene) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if d.circuit == "vale" and d._mode == "rally":
		return out                               # its own road, not the proving ground
	var all: Variant = JSON.parse_string(FileAccess.get_file_as_string(DataPath.at(PLACED)))
	if not all is Dictionary:
		push_error("cannot read " + PLACED)
		return out
	for row: Dictionary in ((all as Dictionary).get(d.circuit, []) as Array):
		var shot := {"s": float(row.seconds), "fov": row.get("fov", [50.0, 50.0]), "ease": bool(row.get("ease", false))}
		for key: String in ["at", "look"]:
			var points := PackedVector3Array()
			for p: Array in row[key]:
				points.append(_spot(d, p, row.get("on", "road") == "map"))
			shot[key] = points
		out.append(shot)
	return out


## A place from the file: [metres along the road, metres left of it, metres above it], or on the map [x east, y north, metres above the ground].
static func _spot(d: DriveScene, p: Array, map: bool) -> Vector3:
	if map:
		var at := TrackGeometry.iso_to_godot(Vector3(p[0], p[1], 0.0))
		return Vector3(at.x, ground(d, at) + float(p[2]), at.z)
	return d.track.at(_index(d.track, float(p[0])), float(p[1])) + Vector3.UP * float(p[2])


## Three shots from the road alone: over its highest part, low through its best corner, and in over the start.
static func auto_shots(d: DriveScene) -> Array[Dictionary]:
	var t := d.track
	var last := t.finish_s if not t.closed else t.length
	var top := 0.0
	var best := -INF
	for i in range(0, t.size(), 5):
		var s := t.s_values[i]
		if s > 0.12 * last and s < 0.88 * last and t.points[i].y > best + 0.5:
			best = t.points[i].y
			top = s
	var out: Array[Dictionary] = []
	var reach := minf(110.0, 0.12 * last)
	var from := PackedVector3Array()
	var to := PackedVector3Array()
	for k in 4:
		from.append(_above(d, top - reach * (1.2 - 0.25 * k), CLEAR_M + 14.0 - 3.0 * k))
		to.append(_point(t, top + reach * (0.25 + 0.3 * k), 0.0))
	out.append({"s": 3.6, "at": from, "look": to, "fov": [52.0, 46.0]})
	var turn := best_corner(t)
	from = PackedVector3Array()
	to = PackedVector3Array()
	for k in 9:
		var s := turn - 62.0 + 9.0 * k
		from.append(_point(t, s, 0.0) + Vector3.UP * EYE_M)
		to.append(_point(t, s + 24.0, 0.0) + Vector3.UP * 0.9)
	out.append({"s": 2.7, "at": from, "look": to, "fov": [66.0, 66.0]})
	from = PackedVector3Array()
	to = PackedVector3Array()
	for k in 3:
		from.append(_above(d, 95.0 - 18.0 * k, CLEAR_M - 5.0 * k) if t.closed else _above(d, last - 95.0 + 18.0 * k, CLEAR_M - 5.0 * k))
		to.append(_point(t, 5.0, 0.0) if t.closed else _point(t, last, 0.0))
	out.append({"s": 2.6, "at": from, "look": to, "fov": [48.0, 44.0]})
	return out


## Up and over the car, ending behind it: nothing beside the road, and no car on the grid, can be in the way.
static func car_shot(d: DriveScene) -> Dictionary:
	return {"s": 3.0, "follow": d.car_visual, "at": PackedVector3Array([Vector3(1.5, 0.85, -4.4), Vector3(2.0, 1.7, -2.6), Vector3(1.2, 2.5, 1.4), Vector3(0.0, 1.9, 5.8)]),
		"look": PackedVector3Array([Vector3(0.0, 0.55, -0.8), Vector3(0.0, 0.55, -0.5), Vector3(0.0, 0.6, -1.6), Vector3(0.0, 0.9, -1.5)]), "fov": [48.0, 62.0], "ease": true}


## Distance [m] of the corner that turns the most within 60 m, away from the start and the end.
static func best_corner(t: TrackGeometry) -> float:
	var step := maxi(1, roundi(60.0 / (t.length / t.size())))
	var best := -1.0
	var at := 0.5 * t.length
	for i in range(step, t.size() - step, 4):
		if t.s_values[i] < 100.0 or t.s_values[i] > t.length - 100.0:
			continue
		var turn := t.tangents[i - step / 2].slide(Vector3.UP).angle_to(t.tangents[i + step / 2].slide(Vector3.UP))
		if minf(turn, 1.7) > best + 0.02:         # a hairpin is not better than a right angle
			best = minf(turn, 1.7)
			at = t.s_values[i]
	return at


static func _index(t: TrackGeometry, s: float) -> int:
	var x := fposmod(s, t.length) if t.closed else s
	return clampi(roundi((x - t.s_values[0]) / (t.s_values[1] - t.s_values[0])), 0, t.size() - 1)


static func _point(t: TrackGeometry, s: float, left: float) -> Vector3:
	return t.at(_index(t, s), left)


## Over the road at s, and that far above the land there as well.
static func _above(d: DriveScene, s: float, up: float) -> Vector3:
	var p := _point(d.track, s, 0.0)
	p.y = maxf(p.y, ground(d, p)) + up
	return p


static func ground(d: DriveScene, p: Vector3) -> float:
	if d.vale != null and d.sim != null:
		return d.sim.FieldHeightAt(p)
	var land := d.get_node_or_null("Terrain")
	return float(land.FieldHeightAt(p)) if land != null else d.track.points[d.track.nearest_index(p)].y
