class_name CarSeat
extends RefCounted
## The road car's sports seat with its headrest built in: a padded cushion and back lofted as one skin, stitched centre
## panel, dark back shell. Shapes are ours, judged by eye. Display only.

## Along the middle of the seat, front of the cushion to the top of the headrest: z, y, half width, height of the bolsters [m].
const LINE := [[0.375, 0.255, 0.215, 0.000], [0.385, 0.320, 0.228, 0.004], [0.430, 0.350, 0.238, 0.018], [0.540, 0.345, 0.246, 0.040], [0.680, 0.322, 0.250, 0.052],
	[0.800, 0.308, 0.246, 0.058], [0.872, 0.325, 0.236, 0.066], [0.908, 0.390, 0.230, 0.076], [0.926, 0.490, 0.238, 0.088], [0.945, 0.620, 0.248, 0.092],
	[0.966, 0.750, 0.246, 0.076], [0.984, 0.850, 0.226, 0.048], [0.992, 0.905, 0.176, 0.026], [0.990, 0.945, 0.142, 0.020], [0.984, 1.000, 0.136, 0.018],
	[0.992, 1.055, 0.130, 0.014], [1.012, 1.092, 0.112, 0.004]]
const ACROSS: Array[float] = [-1.0, -0.97, -0.88, -0.74, -0.60, -0.54, -0.30, 0.0, 0.30, 0.54, 0.60, 0.74, 0.88, 0.97, 1.0]


static func build(k: CarMeshKit, sx: float) -> void:
	var rows := []
	var shell := []
	for i in LINE.size():
		var s: Array = LINE[i]
		var a: Array = LINE[maxi(i - 1, 0)]
		var b: Array = LINE[mini(i + 1, LINE.size() - 1)]
		var t := Vector2(b[0] - a[0], b[1] - a[1]).normalized()
		var n := Vector3(0, t.x, -t.y)               # out of the seat's face
		var row := PackedVector3Array()
		var rear := PackedVector3Array()
		for u in ACROSS:
			var au := absf(u)
			var lift: float = s[3] * smoothstep(0.52, 0.84, au) * (1.0 - 0.35 * smoothstep(0.88, 1.0, au))
			lift += 0.010 * (1.0 - pow(minf(au / 0.54, 1.0), 4.0)) - (0.006 if is_equal_approx(au, 0.60) else 0.0)
			var fold := 0.030 * smoothstep(0.90, 1.0, au)
			row.append(Vector3(sx + u * s[2], s[1], s[0]) + n * (lift - fold))
			rear.append(Vector3(sx + u * s[2] * 0.97, s[1], s[0]) - n * lerpf(0.075, 0.030, pow(au, 6.0)))
		rows.append(row)
		shell.append(rear)
	var last := ACROSS.size() - 1
	for c: Array in [[0, 5, &"leather"], [5, 9, &"leather_mid"], [9, last, &"leather"]]:
		var part := []
		for r: PackedVector3Array in rows:
			part.append(r.slice(c[0], c[1] + 1))
		k.grid(c[2], part)
	k.grid(&"interior", shell)
	for e: int in [0, last]:                      # sides between cushion and shell
		var side := [PackedVector3Array(), PackedVector3Array()]
		for i in rows.size():
			side[0].append(rows[i][e])
			side[1].append(shell[i][e])
		k.grid(&"leather", side)
	for e: int in [0, rows.size() - 1]:
		k.grid(&"leather", [rows[e], shell[e]])
	for c: int in [5, 9]:                         # stitching along the centre panel
		var line := PackedVector3Array()
		for i in range(2, 13):
			line.append(rows[i][c] + (rows[i][7] - shell[i][7]).normalized() * 0.002)
		stitch(k, line)
	for r: int in [4, 6, 9, 11]:                  # and across it
		k.tube(&"seam", (rows[r] as PackedVector3Array).slice(5, 10), 0.0022, 4)
	for sgn: float in [-1.0, 1.0]:                # headrest posts' trims, rails and the recliner cover
		k.rbox(&"satin", Vector3(0.028, 0.028, 0.46), 0.006, Transform3D(Basis.IDENTITY, Vector3(sx + 0.17 * sgn, 0.216, 0.64)))
		k.rbox(&"interior", Vector3(0.022, 0.10, 0.20), 0.009, Transform3D(Basis.IDENTITY, Vector3(sx + 0.245 * sgn, 0.300, 0.80)))


## A row of single stitches along a path.
static func stitch(k: CarMeshKit, path: PackedVector3Array, key := &"stitch") -> void:
	for i in path.size() - 1:
		var d := path[i + 1] - path[i]
		var n := maxi(1, roundi(d.length() / 0.011))
		for s in n:
			var a := path[i] + d * ((s + 0.18) / n)
			k.tube(key, PackedVector3Array([a, a + d * (0.62 / n)]), 0.0011, 3)
