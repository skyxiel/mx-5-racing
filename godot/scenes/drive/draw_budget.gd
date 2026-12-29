class_name DrawBudget
extends Node
## Dev: `-- --circuit=NAME [--race] --budget[=PLACES]`: is this map light enough? Holds the camera at eye height at
## evenly spread places along the lap (first the start, where a race has every car in view), counts the triangles and draw
## calls of each, and for the heaviest place lists what they are spent on. Counting works without a graphics card.
## The limits are those of docs/performance-rules.md.

const MAX_TRIANGLES := 2_500_000     ## seen + in shadows, worst place of the lap
const MAX_DRAWS := 1500
const EYE := 1.2                     ## [m] above the road
const SETTLE := 3                    ## frames after a change before counting
const LISTED := 14

var drive: DriveScene
var places := 8


func _init(scene: DriveScene, places_: int) -> void:
	drive = scene
	places = maxi(places_, 1)


func run() -> void:
	drive.set_physics_process(false)
	drive.set_process(false)
	var cam := Camera3D.new()
	cam.fov = 65.0
	cam.far = 6000.0
	drive.add_child(cam)
	cam.make_current()
	var track := drive.track
	var worst := [0, 0]
	var worst_at := 0
	var most_draws := 0
	for k in places:
		var i := (k * track.size()) / places
		_look(cam, i)
		var n := await _count()
		print("BUDGET %s at %4.0f m: %.2f M triangles, %d draws" % [drive.circuit, track.length * i / track.size(), n[0] / 1e6, n[1]])
		most_draws = maxi(most_draws, n[1])
		if n[0] > worst[0]:
			worst = n
			worst_at = i
	_look(cam, worst_at)
	worst = await _count()
	var spent := []
	var groups := _groups(cam)
	for name_: String in groups:
		var undo := SpeedCosts._hide(groups[name_])
		var n := await _count()
		undo.call()
		spent.append([worst[0] - n[0], worst[1] - n[1], name_, (groups[name_] as Array).size()])
	spent.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	print("BUDGET heaviest place, %.0f m, spent on:" % (track.length * worst_at / track.size()))
	for s: Array in spent.slice(0, LISTED):
		print("BUDGET   %8d triangles %5d draws  %s (%d nodes)" % s)
	print("BUDGET %s: %s  worst %.2f M triangles (limit %.1f), %d draws (limit %d), graphics memory %.0f MB at this window size" % [
		drive.circuit, "OK  " if worst[0] <= MAX_TRIANGLES and most_draws <= MAX_DRAWS else "OVER", worst[0] / 1e6, MAX_TRIANGLES / 1e6, most_draws, MAX_DRAWS,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0])
	get_tree().quit()


func _look(cam: Camera3D, i: int) -> void:
	var t := drive.track.tangents[i]
	cam.look_at_from_position(drive.track.points[i] - t * 6.0 + Vector3.UP * EYE, drive.track.points[i] + t * 20.0 + Vector3.UP * EYE)
	if drive.race != null:
		drive.race.draw(1.0, 0.0)          # rivals choose between their full and their simple version


## [triangles, draws], shadows included.
func _count() -> Array:
	for k in SETTLE:
		await get_tree().process_frame
	var out := []
	for what: Viewport.RenderInfo in [Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME]:
		out.append(get_viewport().get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, what) + get_viewport().get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, what))
	return out


## Everything drawn, by where it hangs: "Scenery/Tree", "RaceSession/Mx5Car", ... Numbers at the end of a name do not count.
func _groups(cam: Node) -> Dictionary:
	var out := {}
	for top: Node in drive.get_children():
		if top == cam or not (top is Node3D or top.get_child_count() > 0) or top is CanvasLayer:
			continue
		var shown: Array = top.find_children("*", "GeometryInstance3D", true, false)
		if top is GeometryInstance3D:
			shown.append(top)
		for n: GeometryInstance3D in shown:
			var path := String(drive.get_path_to(n)).split("/")
			var key := _plain(top) + ("" if path.size() < 2 else "/" + _plain(drive.get_node("/".join(path.slice(0, 2)))))
			if path.size() == 2 or path.size() > 2 and top.get_child_count() < 12:
				key = _plain(top) + "/" + _plain(n if path.size() == 2 else drive.get_node("/".join(path.slice(0, 3))))
			if not out.has(key):
				out[key] = []
			(out[key] as Array).append(n)
	return out


static func _plain(n: Node) -> String:
	var s := String(n.name)
	if s.begins_with("@"):
		var script := n.get_script() as Script
		s = String(script.get_global_name()) if script != null and script.get_global_name() != &"" else s.split("@")[1]
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null or n is MultiMeshInstance3D:
			s += " " + _what(n)
	return s.rstrip("0123456789_-")


## A nameless multimesh is told apart by its mesh.
static func _what(n: Node) -> String:
	var mesh: Mesh = (n as MultiMeshInstance3D).multimesh.mesh if n is MultiMeshInstance3D else (n as MeshInstance3D).mesh
	var tris := 0
	for s in mesh.get_surface_count():
		var ar := mesh.surface_get_arrays(s)
		tris += ((ar[Mesh.ARRAY_INDEX] as PackedInt32Array).size() if ar[Mesh.ARRAY_INDEX] != null else (ar[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	return "of %d triangles." % tris
