class_name OffroadDressing
extends CircuitDressing
## Beside the off-road test ground (ADR-210): a bank of earth along both sides in place of steel barriers, orange stakes, and a board
## with the name where each stretch begins. Cheap: pieces of 240 m, stakes as copies, no shadow from the banks.

const TOP := 0.85             ## [m] height of the earth bank
const EARTH := Color(0.50, 0.39, 0.27)
const TURF := Color(0.33, 0.40, 0.18)


## Same arguments as for a circuit, so the drive scene treats both alike.
func build(track: TrackGeometry, obstacles: RefCounted, ground: Node3D = null, _buildings: Node3D = null, _scene: Dictionary = {}) -> void:
	_track = track
	_every = int(track.meta.get("barrier_every", 8))
	_curv = curvature(track)
	for sign_: float in [1.0, -1.0]:
		_bank(sign_, ground)
		for i in range(0, track.size(), _every):
			var j := (i + _every) % track.size() if i + _every < track.size() else 0
			var a := _point(i, sign_, _offset(i, sign_, "barrier"))
			var b := _point(j, sign_, _offset(j, sign_, "barrier"))
			var along := b - a
			along.y = 0.0
			_solid(obstacles, a, b, _away(i, sign_, along))
	_stakes()
	for id: String in track.meta.offroad:
		if id != "lap":
			_name_board(track.meta.offroad[id])


## Level strip beside the road, the bank's face, its top, and its back down to the land.
func _bank(sign_: float, ground: Node3D) -> void:
	var n := _track.size()
	var rows: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array(), PackedVector3Array(), PackedVector3Array(), PackedVector3Array()]
	for i in range(0, n, 2):
		var o := _offset(i, sign_, "barrier")
		var out := _track.left_normal(i) * sign_
		var foot := _point(i, sign_, o)
		var top := -INF                                  # level over the bumps beside it
		for k in range(-12, 13, 4):
			top = maxf(top, _point(posmod(i + k, n), sign_, o).y)
		rows[0].append(_point(i, sign_, -0.1) + Vector3.UP * 0.01)
		rows[1].append(foot)
		rows[2].append(Vector3(foot.x, top + TOP, foot.z) + out * 0.55)
		rows[3].append(Vector3(foot.x, top + TOP - 0.05, foot.z) + out * 1.25)
		rows[4].append(_foot(rows[3][-1], out, ground) if ground != null else rows[3][-1] + out + Vector3.DOWN * 2.0)
	var cols: Array[Color] = [EARTH, EARTH.lightened(0.06), EARTH.darkened(0.10), TURF, TURF.darkened(0.2)]
	var pieces := {}
	var m := rows[0].size()
	for i in m:
		var j := (i + 1) % m
		var st := _piece(pieces, i * 2)
		for r in 4:
			var q: Array = [[r, i], [r + 1, i], [r + 1, j], [r, i], [r + 1, j], [r, j]]
			if sign_ < 0.0:
				q.reverse()
			var up := (rows[r + 1][i] - rows[r][i]).cross(rows[r][j] - rows[r][i]).normalized()
			up = up if up.y > 0.0 else -up
			for v: Array in q:
				st.set_color(cols[v[0]])
				st.set_normal(up)
				st.add_vertex(rows[v[0]][v[1]])
	for at: int in pieces:
		_finish(pieces[at], "Bank" + ("Left" if sign_ > 0.0 else "Right"), TrackBuilder._road_material(), 0.0, false)


## Thin stakes on the banks, orange and white by turns, to see where the road goes over the crests.
func _stakes() -> void:
	var items := []
	var k := 0
	for i in range(0, _track.size(), 32):
		k += 1
		for sign_: float in [1.0, -1.0]:
			var p := _point(i, sign_, _offset(i, sign_, "barrier") + 0.9)
			p.y += TOP - 0.1
			items.append([Transform3D(Basis(), p), ORANGE if k % 2 == 0 else WHITE])
	var t := TrackMesh.new()
	t.box(Vector3(0.07, 0.95, 0.07), Vector3(0, 0.47, 0), Color.WHITE)
	TrackMesh.scatter(self, t.mesh(), items, 260.0, false)


func _name_board(s: Dictionary) -> void:
	var i := int(float(s.start_m) / (_track.length / _track.size()))
	var words := String(s.title)
	var size := Vector2(0.26 * words.length() + 0.7, 0.8)
	var p := _point(i, -1.0, _offset(i, -1.0, "barrier") + 1.1) + Vector3.UP * TOP
	var t := TrackMesh.new()
	t.box(Vector3(size.x, size.y, 0.06), Vector3(0, 1.25, 0), ORANGE, true)
	for x: float in [-0.4 * size.x, 0.4 * size.x]:
		t.box(Vector3(0.08, 1.4, 0.08), Vector3(x, 0.6, -0.07), GREY)
	var f := _track.tangents[i]
	var where := Transform3D(Basis(Vector3.UP, atan2(-f.x, -f.z)), p)
	TrackMesh.scatter(self, t.mesh(), [[where, Color.WHITE]], 300.0, false)
	TrackMesh.text(self, words, where * Transform3D(Basis(), Vector3(0, 1.25, 0.04)), 0.5, WHITE)
	boards += 1
