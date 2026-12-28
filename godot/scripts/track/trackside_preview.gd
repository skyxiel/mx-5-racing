extends Node3D
## Every trackside model on a plain floor (dev tool, needs a window, not headless):
##   Godot --path . res://godot/scripts/track/trackside_preview.tscn -- --out=C:/dir [--only=hatch,van]
## Saves NAME.png with the near model twice and the far one behind them, prints the triangle counts, then quits.

const PAINT := [Color(0.70, 0.14, 0.12), Color(0.16, 0.32, 0.56), Color(0.90, 0.90, 0.88)]


func _ready() -> void:
	var out := ""
	var only: PackedStringArray = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		elif a.begins_with("--only="):
			only = a.trim_prefix("--only=").split(",")
	if out != "":
		_run.call_deferred(out, only)


func _run(out: String, only: PackedStringArray) -> void:
	var V := TracksideVehicles
	var M := TracksideModels
	# name: [near, far or null, size in metres]
	var all := {
		"hatch": [V.car(V.HATCH, true), V.car(V.HATCH, false), 4.0], "saloon": [V.car(V.SALOON, true), V.car(V.SALOON, false), 4.5], "tall": [V.car(V.TALL, true), V.car(V.TALL, false), 4.5],
		"van": [V.van(true), V.van(false), 5.5], "camper": [V.camper(true), V.camper(false), 6.0], "lorry": [V.lorry(true), V.lorry(false), 12.0], "tent": [M.tent(true), M.tent(false), 3.5],
		"sitting": [M.person(M.Pose.SITTING, true), M.person(M.Pose.SITTING, false), 1.6], "standing": [M.person(M.Pose.STANDING, true), M.person(M.Pose.STANDING, false), 2.0], "waving": [M.person(M.Pose.WAVING, true), M.person(M.Pose.WAVING, false), 2.0],
		"sheep": [M.sheep(true), M.sheep(false), 1.6], "bale": [M.bale(true), M.bale(false), 1.8], "plane": [M.light_plane(), null, 10.0], "airliner": [M.airliner(), null, 62.0], "turbine": [M.turbine(), null, 46.0],
		"post": [CircuitDressing._marshal_hut(), null, 4.5], "pit": [_pit_kit(), null, 7.0]}
	for n: String in all:
		if not only.is_empty() and n not in only:
			continue
		var near: Mesh = all[n][0]
		var far: Mesh = all[n][1]
		var size: float = all[n][2]
		var stage := Node3D.new()
		add_child(stage)
		if far == null:
			PropMesh.spread(stage, near, null, [[Transform3D(Basis(Vector3.UP, -0.6), Vector3.ZERO), PAINT[0]]], 0.0, 4000.0)
		else:
			PropMesh.spread(stage, near, null, [[Transform3D(Basis(Vector3.UP, -0.6), Vector3(-size * 0.55, 0, 0)), PAINT[0]], [Transform3D(Basis(Vector3.UP, 2.6), Vector3(size * 0.55, 0, 0.3)), PAINT[1]]], 0.0, 4000.0)
			PropMesh.spread(stage, far, null, [[Transform3D(Basis(Vector3.UP, -0.6), Vector3(size * 0.2, 0, -size * 1.3)), PAINT[2]]], 0.0, 4000.0)
		var high := near.get_aabb().get_center().y
		($Camera as Camera3D).look_at_from_position(Vector3(0, high + size * 0.30, size * 1.75), Vector3(0, high * 0.9, 0))
		for f in 3:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, n])
		print("PROP %s: %d triangles near, %d far" % [n, _triangles(near), _triangles(far) if far != null else 0])
		stage.free()
	get_tree().quit()


## What stands at the pit wall and in front of a box, side by side.
static func _pit_kit() -> Mesh:
	var t := PropMesh.new()
	t.at = Transform3D(Basis(Vector3.UP, PI + 0.9), Vector3(-3.2, 0, 1.5))
	PitDressing._perch(t, PitDressing.TEAMS[1])
	PitDressing._screens(t)
	t.at = Transform3D(Basis(Vector3.UP, 0.6), Vector3(1.0, 0, 0))
	PitDressing._awning(t, PitDressing.TEAMS[0], 5.6, 3.6)
	t.at = Transform3D(Basis(Vector3.UP, 0.6), Vector3(0.6, 0, 3.4))
	TracksideVehicles.tyres(t, Vector3(-1.2, 0, 0), 4)
	TracksideVehicles.chest(t, Vector3.ZERO, PitDressing.TEAMS[4])
	PitDressing._drum(t, Vector3(1.2, 0, 0))
	return t.mesh()


static func _triangles(m: Mesh) -> int:
	return m.get_faces().size() / 3
