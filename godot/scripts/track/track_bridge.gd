class_name TrackBridge
extends RefCounted
## The bridges of a track that crosses over itself (ADR-185): deck, parapets and what holds them up. One mesh per bridge and no
## textures. Used in the game and for the model in the track builder. Looks are made up; the clearance is TrackPlan.Clear.

const LOOKS := {"concrete": "Concrete", "steel": "Steel", "stone": "Stone arch"}
const DEEP := 1.1                     ## [m] road to underside (TrackPlan counts on it)
const EDGE := 1.75                    ## [m] deck beside the road; the barrier stands 1 m out
const CONCRETE := Color(0.62, 0.61, 0.58)
const STEEL := Color(0.24, 0.40, 0.44)
const STONE := Color(0.60, 0.54, 0.45)


static func build(parent: Node3D, t: TrackGeometry, bridges: Array, look: String) -> void:
	for b: Dictionary in bridges:
		var mi := MeshInstance3D.new()
		mi.name = "TrackBridge"
		mi.mesh = mesh(t.points, t.half_width_left, b, look)
		mi.material_override = CircuitDressing._paint(Color.WHITE, 0.85)
		mi.visibility_range_end = 1500.0
		parent.add_child(mi, true)


## pts: the closed centre line, any frame with y up. b: from, to (may run past the end), over, under, all samples.
static func mesh(pts: PackedVector3Array, half: PackedFloat32Array, b: Dictionary, look: String) -> ArrayMesh:
	var n := pts.size()
	var st := CircuitDressing._start()
	var col: Color = {"steel": STEEL, "stone": STONE}.get(look, CONCRETE)
	var from := int(b.from)
	var to := int(b.to)
	var low := pts[int(b.under) % n].y
	var away := PackedFloat32Array()                  # metres from the lower road's middle, per sample of the deck
	for i in range(from, to + 1):
		var d := INF
		for k in range(-45, 46):
			var q := pts[posmod(int(b.under) + k, n)]
			d = minf(d, Vector2(q.x - pts[i % n].x, q.z - pts[i % n].z).length())
		away.append(d)
	var span := maxf(minf(away[2], away[away.size() - 3]), 10.0)
	var clear := half[int(b.under) % n] + 4.4         # where the columns stand
	var rows: Array = []
	for i in range(from, to + 1):
		var p := pts[i % n]
		var ahead := pts[(i + 1) % n] - pts[posmod(i - 1, n)]
		ahead.y = 0.0
		var left := Vector3.UP.cross(ahead.normalized())
		var e := half[i % n] + EDGE
		var deep := DEEP
		if look == "stone":                            # one arch from bank to bank
			var x := clampf(away[i - from] / span, 0.0, 1.0)
			deep = lerpf(DEEP, maxf(p.y - low - 0.3, DEEP), 1.0 - sqrt(maxf(1.0 - x * x * x, 0.0)))
		rows.append([p + left * e + Vector3.DOWN * 0.05, p - left * e + Vector3.DOWN * 0.05, left, deep, ahead.normalized()])
	for k in rows.size() - 1:
		var a: Array = rows[k]
		var c: Array = rows[k + 1]
		var left: Vector3 = a[2]
		var da := Vector3.DOWN * float(a[3])
		var dc := Vector3.DOWN * float(c[3])
		CircuitDressing._quad(st, [a[0], c[0], c[1], a[1]], Vector3.UP, CONCRETE.darkened(0.15))
		CircuitDressing._quad(st, [a[0] + da, c[0] + dc, c[1] + dc, a[1] + da], Vector3.DOWN, col.darkened(0.35))
		for s in 2:
			var out := left if s == 0 else -left
			CircuitDressing._quad(st, [a[s] + da, c[s] + dc, c[s], a[s]], out, col)
			if look == "steel":                        # a lattice girder on each side
				CircuitDressing._beam(st, a[s] - out * 0.3, c[s] - out * 0.3, out, -0.1, 0.35, 0.3, col)
				CircuitDressing._beam(st, a[s] - out * 0.28, c[s] - out * 0.28, out, 2.0, 2.3, 0.26, col)
				if k % 2 == 0:
					var ahead: Vector3 = a[4]
					CircuitDressing._beam(st, a[s] - out * 0.25, a[s] - out * 0.25 + ahead * 0.2, out, 0.3, 2.0, 0.2, col)
				var lo := 0.3 if k % 2 == 0 else 2.0
				var hi := 2.3 - lo
				var x0: Vector3 = a[s] - out * 0.15 + Vector3.UP * lo
				var x1: Vector3 = c[s] - out * 0.15 + Vector3.UP * hi
				for face: Vector3 in [out, -out]:
					CircuitDressing._quad(st, [x0, x1, x1 + Vector3.UP * 0.22, x0 + Vector3.UP * 0.22], face, col)
			else:
				CircuitDressing._beam(st, a[s] - out * 0.3, c[s] - out * 0.3, out, -0.1, 0.95, 0.3, col)
				CircuitDressing._beam(st, a[s] - out * 0.36, c[s] - out * 0.36, out, 0.95, 1.07, 0.42, col.lightened(0.12))
	# A wall in the bank at each end.
	for k: int in [1, rows.size() - 2]:
		var r: Array = rows[k]
		var ahead: Vector3 = r[4]
		_block(st, (r[0] + r[1]) * 0.5, r[2], ahead, (r[0] as Vector3).distance_to(r[1]) * 0.5, 0.5, 5.0, col.darkened(0.08))
	if look != "stone":
		for half_way: Array in [range(0, rows.size() / 2), range(rows.size() - 1, rows.size() / 2, -1)]:
			for k: int in half_way:                    # from the bank inwards: the last row before the road below
				if away[k] >= clear + 1.6 or k < 3 or k > rows.size() - 4:
					continue
				var r: Array = rows[k]
				var mid: Vector3 = (r[0] + r[1]) * 0.5
				var wide := (r[0] as Vector3).distance_to(r[1]) * 0.5
				_block(st, mid + Vector3.DOWN * DEEP, r[2], r[4], wide * 0.85, 0.5, 0.7, col.darkened(0.08))
				for s: float in [-0.55, 0.55]:
					_block(st, mid + (r[2] as Vector3) * wide * s + Vector3.DOWN * (DEEP + 0.6), r[2], r[4], 0.45, 0.45, maxf(mid.y - DEEP - low, 1.0) + 0.6, col.darkened(0.04))
				break
	return st.commit()


## An upright block hanging down from `top`: half as long as 2 x `wide` along `side`, 2 x `thick` along `ahead`.
static func _block(st: SurfaceTool, top: Vector3, side: Vector3, ahead: Vector3, wide: float, thick: float, tall: float, col: Color) -> void:
	var down := Vector3.DOWN * tall
	for q: Array in [[side, ahead, wide, thick], [ahead, side, thick, wide]]:
		var out: Vector3 = q[0]
		var along: Vector3 = q[1]
		for s: float in [1.0, -1.0]:
			var a := top + out * s * float(q[2]) - along * float(q[3])
			var b := top + out * s * float(q[2]) + along * float(q[3])
			CircuitDressing._quad(st, [a + down, b + down, b, a], out * s, col)
