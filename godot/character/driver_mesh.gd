class_name DriverMesh
extends RefCounted
## The driver's meshes: one weighted skin made in code (no model files), about 1.78 m tall. Colours are per corner, so the
## whole body is one draw. Built standing upright, facing -Z, arms and legs straight down; DriverFigure bends it.
## Shapes and sizes are ours, judged by eye. Display only.

enum { PELVIS, CHEST, HEAD, ARM_L, ARM_R, FORE_L, FORE_R, HAND_L, HAND_R, FINGERS_L, FINGERS_R, TIPS_L, TIPS_R, THUMB_L, THUMB_R,
	THIGH_L, THIGH_R, SHIN_L, SHIN_R, FOOT_L, FOOT_R, BONES }

const HIP := Vector3(0.095, 0.945, 0.0)         ## joints, right side
const KNEE_Y := 0.510
const ANKLE_Y := 0.090
const SHOULDER := Vector3(0.185, 1.455, 0.0)
const ELBOW_Y := 1.155
const WRIST_Y := 0.890
const KNUCKLE_Y := 0.805
const FINGER_Y := 0.765                         ## the second finger joint
const NECK_Y := 1.520
const EYE := Vector3(0.0, 1.665, -0.100)

const SUIT := Color(0.085, 0.105, 0.160)
const TRIM := Color(0.86, 0.87, 0.88)
const GLOVE := Color(0.060, 0.062, 0.070)
const BOOT := Color(0.050, 0.050, 0.058)
const SKIN := Color(0.80, 0.58, 0.45)
const HAIR := Color(0.16, 0.10, 0.07)
const BELT := Color(0.62, 0.05, 0.05)

static var _made := {}                          ## accent colour -> [body, head, helmet, belts], shared by every figure

var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _c := PackedColorArray()
var _b := PackedInt32Array()
var _w := PackedFloat32Array()
var _i := PackedInt32Array()


## Where each bone turns, standing upright.
static func pivots() -> PackedVector3Array:
	var out := PackedVector3Array([Vector3(0, HIP.y, 0), Vector3(0, SHOULDER.y, 0), Vector3(0, NECK_Y, 0)])
	for y: float in [SHOULDER.y, ELBOW_Y, WRIST_Y, KNUCKLE_Y, FINGER_Y, 0.862]:
		for sgn: float in [-1.0, 1.0]:
			out.append(Vector3(SHOULDER.x * sgn, y, -0.024 if y == 0.862 else 0.0))
	for y: float in [HIP.y, KNEE_Y, ANKLE_Y]:
		for sgn: float in [-1.0, 1.0]:
			out.append(Vector3(HIP.x * sgn, y, 0.0))
	return out


## [body, head, helmet, belts] with this colour in the suit and helmet.
static func meshes(accent: Color) -> Array:
	var key := accent.to_html()
	if not _made.has(key):
		if _made.size() > 24:
			_made.clear()                       # a player trying many paints: do not keep them all
		var out := []
		for part: StringName in [&"_body", &"_head", &"_helmet", &"_belts"]:
			var m := DriverMesh.new()
			m.call(part, accent)
			out.append(m._commit())
		_made[key] = out
	return _made[key]


func _commit() -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = _v
	a[Mesh.ARRAY_NORMAL] = _n
	a[Mesh.ARRAY_COLOR] = _c
	a[Mesh.ARRAY_BONES] = _b
	a[Mesh.ARRAY_WEIGHTS] = _w
	a[Mesh.ARRAY_INDEX] = _i
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m


# ---------------------------------------------------------------- lofting --

## Skin over closed rings. Each ring: [centre, half size along u, half size along v, {bone: weight}, optional lean]; lean
## shifts a ring's points along `along` in step with their distance on v. u, v: the ring's axes. Rings run along u x v or against it.
func _loft(rings: Array, sides: int, color: Color, u := Vector3.RIGHT, v := Vector3.BACK, square := 1.0) -> void:
	var base := _v.size()
	var along := u.cross(v)
	for r: Array in rings:
		for k in sides:
			var a := TAU * k / sides
			var cu := signf(cos(a)) * pow(absf(cos(a)), square)
			var cv := signf(sin(a)) * pow(absf(sin(a)), square)
			var lean: float = r[4] if r.size() > 4 else 0.0
			_point((r[0] as Vector3) + u * (cu * float(r[1])) + v * (cv * float(r[2])) + along * (lean * cv * float(r[2])), color, r[3])
	var first := _i.size()
	for r in rings.size() - 1:
		for k in sides:
			var a := base + r * sides + k
			var b := base + r * sides + (k + 1) % sides
			_i.append_array([a, b, b + sides, a, b + sides, a + sides])
	# Outside is where the ring's points are, seen from its middle.
	var out := 0.0
	for t in range(first, _i.size(), 3):
		var p := _v[_i[t]]
		var row := (_i[t] - base) / sides
		out += (_v[_i[t + 2]] - p).cross(_v[_i[t + 1]] - p).dot(p - (rings[row][0] as Vector3))
	if out < 0.0:
		for t in range(first, _i.size(), 3):
			var x := _i[t + 1]
			_i[t + 1] = _i[t + 2]
			_i[t + 2] = x
	_smooth(base, first)


func _point(p: Vector3, color: Color, weights: Dictionary) -> void:
	_v.append(p)
	_n.append(Vector3.UP)
	_c.append(color)
	var n := 0
	for bone: int in weights:
		_b.append(bone)
		_w.append(weights[bone])
		n += 1
	while n < 4:
		_b.append(0)
		_w.append(0.0)
		n += 1


func _smooth(from_vertex: int, from_index: int) -> void:
	var sum := PackedVector3Array()
	sum.resize(_v.size() - from_vertex)
	for t in range(from_index, _i.size(), 3):
		var a := _v[_i[t]]
		var f := (_v[_i[t + 2]] - a).cross(_v[_i[t + 1]] - a)
		for k in 3:
			sum[_i[t + k] - from_vertex] += f
	for k in sum.size():
		_n[from_vertex + k] = sum[k].normalized() if sum[k].length_squared() > 1e-16 else Vector3.UP


## Part of an egg shape, one colour per call. lat and lon ranges [rad]: lat up from the middle, lon 0 = forward, + to the right.
func _shell(c: Vector3, r: Vector3, color: Color, bone: int, lat := Vector2(-PI * 0.5, PI * 0.5), lon := Vector2(-PI, PI), rows := 8, cols := 16) -> void:
	var base := _v.size()
	for j in rows + 1:
		var a := lerpf(lat.x, lat.y, float(j) / rows)
		for k in cols + 1:
			var o := lerpf(lon.x, lon.y, float(k) / cols)
			var d := Vector3(cos(a) * sin(o), sin(a), -cos(a) * cos(o))
			_point(c + d * r, color, {bone: 1.0})
			_n[-1] = (d / r).normalized()
	for j in rows:
		for k in cols:
			var a := base + j * (cols + 1) + k
			var b := a + cols + 1
			_i.append_array([a, b + 1, b, a, a + 1, b + 1])


# ------------------------------------------------------------------- body --

func _body(accent: Color) -> void:
	var torso := func(rows: Array, color: Color) -> void:
		var rings := []
		for r: Array in rows:
			var k := smoothstep(0.98, 1.27, float(r[0]))
			rings.append([Vector3(0, r[0], r[3]), r[1], r[2], {PELVIS: 1.0 - k, CHEST: k}])
		_loft(rings, 18, color, Vector3.RIGHT, Vector3.BACK, 0.86)
	torso.call([[0.845, 0.02, 0.02, 0.0], [0.855, 0.105, 0.085, 0.0], [0.90, 0.166, 0.116, 0.004], [0.96, 0.172, 0.119, 0.006], [1.03, 0.156, 0.106, 0.002], [1.065, 0.150, 0.102, 0.0]], SUIT)
	torso.call([[1.060, 0.153, 0.105, 0.0], [1.064, 0.156, 0.108, 0.0], [1.094, 0.155, 0.107, 0.0], [1.098, 0.151, 0.104, 0.0]], GLOVE)   # waistband
	torso.call([[1.092, 0.149, 0.102, 0.0], [1.18, 0.157, 0.107, 0.0], [1.27, 0.171, 0.114, 0.0]], SUIT)
	torso.call([[1.268, 0.172, 0.115, 0.0], [1.274, 0.174, 0.117, 0.0], [1.325, 0.179, 0.119, 0.001], [1.331, 0.178, 0.117, 0.001]], accent)      # chest band
	torso.call([[1.329, 0.177, 0.116, 0.001], [1.40, 0.182, 0.110, 0.004], [1.450, 0.180, 0.094, 0.009], [1.478, 0.158, 0.080, 0.012], [1.497, 0.104, 0.070, 0.013], [1.510, 0.072, 0.066, 0.012]], SUIT)
	torso.call([[1.496, 0.071, 0.071, 0.010], [1.504, 0.074, 0.074, 0.010], [1.532, 0.068, 0.068, 0.006], [1.534, 0.060, 0.060, 0.006]], TRIM)      # collar
	for s in 2:
		_arm(s, accent)
		_hand(s)
		_leg(s, accent)


func _limb(rows: Array, x: float, upper: int, lower: int, joint: float, color: Color, sides: int, top := -1, top_y := 0.0) -> void:
	var rings := []
	for r: Array in rows:
		var y: float = r[0]
		var k := smoothstep(joint + 0.035, joint - 0.035, y)
		var w := {upper: 1.0 - k, lower: k}
		if top >= 0:
			var t := smoothstep(top_y - 0.05, top_y + 0.05, y)
			w = {upper: (1.0 - k) * (1.0 - t), lower: k, top: t}
		rings.append([Vector3(x + (float(r[4]) if r.size() > 4 else 0.0), y, r[3] if r.size() > 3 else 0.0), r[1], r[2], w])
	_loft(rings, sides, color)


func _arm(s: int, accent: Color) -> void:
	var x := SHOULDER.x * (-1.0 if s == 0 else 1.0)
	var up := ARM_L + s
	var low := FORE_L + s
	_limb([[1.494, 0.001, 0.001], [1.493, 0.014, 0.016], [1.486, 0.034, 0.040], [1.468, 0.049, 0.055], [1.440, 0.057, 0.062], [1.40, 0.058, 0.061], [1.352, 0.054, 0.057]], x, up, low, ELBOW_Y, SUIT, 12)
	_limb([[1.352, 0.054, 0.057], [1.350, 0.0565, 0.0595], [1.318, 0.0545, 0.0575], [1.316, 0.052, 0.055]], x, up, low, ELBOW_Y, accent, 12)
	_limb([[1.318, 0.052, 0.055], [1.28, 0.050, 0.052], [1.20, 0.046, 0.048], [1.175, 0.045, 0.047], [1.155, 0.044, 0.047], [1.135, 0.044, 0.046], [1.08, 0.044, 0.046], [1.00, 0.039, 0.041], [0.94, 0.034, 0.036]], x, up, low, ELBOW_Y, SUIT, 12)


## A gloved hand: palm towards the body, thumb forward.
func _hand(s: int) -> void:
	var sgn := -1.0 if s == 0 else 1.0
	var x := SHOULDER.x * sgn
	var hand := HAND_L + s
	var fore := FORE_L + s
	_loft([[Vector3(x, 0.972, 0), 0.037, 0.039, {fore: 1.0}], [Vector3(x, 0.970, 0), 0.041, 0.043, {fore: 1.0}], [Vector3(x, 0.925, 0), 0.037, 0.039, {fore: 1.0}],
		[Vector3(x, 0.900, 0), 0.030, 0.033, {fore: 0.6, hand: 0.4}], [Vector3(x, 0.880, 0), 0.0245, 0.032, {fore: 0.2, hand: 0.8}], [Vector3(x, 0.860, -0.001), 0.0235, 0.037, {hand: 1.0}],
		[Vector3(x, 0.835, -0.001), 0.0215, 0.0425, {hand: 1.0}], [Vector3(x, 0.812, 0.0), 0.0185, 0.0425, {hand: 1.0}], [Vector3(x, 0.800, 0.0), 0.0130, 0.0390, {hand: 1.0}], [Vector3(x, 0.797, 0.0), 0.002, 0.010, {hand: 1.0}]], 12, GLOVE, Vector3.RIGHT, Vector3.BACK, 0.85)
	var f1 := FINGERS_L + s
	var f2 := TIPS_L + s
	for f: Array in [[-0.0325, 0.0098, 0.078], [-0.0110, 0.0102, 0.086], [0.0105, 0.0098, 0.081], [0.0310, 0.0086, 0.064]]:
		var z: float = f[0]
		var r: float = f[1]
		var end := KNUCKLE_Y - float(f[2])
		_loft([[Vector3(x, 0.818, z), r * 0.9, r * 0.9, {hand: 1.0}], [Vector3(x, 0.808, z), r * 1.10, r * 1.05, {hand: 0.6, f1: 0.4}], [Vector3(x, 0.796, z), r * 1.05, r * 1.02, {f1: 1.0}],
			[Vector3(x, 0.776, z), r, r, {f1: 1.0}], [Vector3(x, 0.765, z), r * 1.04, r * 1.02, {f1: 0.5, f2: 0.5}], [Vector3(x, 0.754, z), r * 0.97, r * 0.97, {f2: 1.0}],
			[Vector3(x, end + 0.008, z), r * 0.88, r * 0.88, {f2: 1.0}], [Vector3(x, end + 0.002, z), r * 0.55, r * 0.55, {f2: 1.0}], [Vector3(x, end, z), 0.001, 0.001, {f2: 1.0}]], 7, GLOVE)
	# Thumb: out of the front of the palm, forward and down.
	var th := THUMB_L + s
	var d := Vector3(-0.15 * sgn, -0.74, -0.64).normalized()
	var u := d.cross(Vector3.RIGHT).normalized()
	var v := d.cross(u)
	var from := Vector3(x - 0.004 * sgn, 0.868, -0.020)
	_loft([[from, 0.010, 0.012, {hand: 1.0}], [from + d * 0.012, 0.0145, 0.0155, {hand: 0.6, th: 0.4}], [from + d * 0.030, 0.0130, 0.0135, {th: 1.0}], [from + d * 0.050, 0.0112, 0.0118, {th: 1.0}],
		[from + d * 0.068, 0.0104, 0.0108, {th: 1.0}], [from + d * 0.077, 0.0062, 0.0064, {th: 1.0}], [from + d * 0.079, 0.001, 0.001, {th: 1.0}]], 8, GLOVE, u, v)


func _leg(s: int, accent: Color) -> void:
	var sgn := -1.0 if s == 0 else 1.0
	var x := HIP.x * sgn
	var up := THIGH_L + s
	var low := SHIN_L + s
	var foot := FOOT_L + s
	_limb([[0.985, 0.050, 0.070, 0.004, -0.010 * sgn], [0.945, 0.078, 0.098, 0.006, -0.006 * sgn], [0.90, 0.086, 0.100, 0.005], [0.83, 0.085, 0.094, 0.002], [0.72, 0.075, 0.082, 0.0], [0.60, 0.063, 0.068, 0.0], [0.545, 0.059, 0.064, -0.002],
		[0.510, 0.058, 0.063, -0.004], [0.475, 0.056, 0.060, 0.0], [0.40, 0.055, 0.061, 0.008], [0.32, 0.052, 0.058, 0.010], [0.22, 0.044, 0.048, 0.005], [0.150, 0.046, 0.049, 0.002], [0.146, 0.034, 0.036, 0.002]], x, up, low, KNEE_Y, SUIT, 12, PELVIS, 0.955)
	# Stripe down the outside of the leg.
	var stripe := []
	for r: Array in [[0.88, 0.0855, 0.004], [0.72, 0.075, 0.0], [0.60, 0.063, 0.0], [0.545, 0.059, -0.002], [0.510, 0.058, -0.004], [0.475, 0.056, 0.0], [0.40, 0.055, 0.008], [0.32, 0.052, 0.010], [0.18, 0.045, 0.003]]:
		var k := smoothstep(KNEE_Y + 0.035, KNEE_Y - 0.035, float(r[0]))
		stripe.append([Vector3(x + (float(r[1]) - 0.004) * sgn, r[0], r[2]), 0.0065, 0.017, {up: 1.0 - k, low: k}])
	_loft(stripe, 6, accent)
	# Boot: shaft, foot and a light sole.
	_loft([[Vector3(x, 0.215, 0.005), 0.040, 0.044, {low: 1.0}], [Vector3(x, 0.150, 0.004), 0.041, 0.045, {low: 1.0}], [Vector3(x, 0.105, 0.006), 0.038, 0.046, {low: 0.45, foot: 0.55}], [Vector3(x, 0.060, 0.010), 0.036, 0.048, {foot: 1.0}]], 10, BOOT)
	var rows := [[0.072, 0.016, 0.022, 0.040], [0.060, 0.032, 0.034, 0.045], [0.020, 0.038, 0.044, 0.052], [-0.030, 0.040, 0.042, 0.050], [-0.080, 0.044, 0.030, 0.040], [-0.130, 0.046, 0.022, 0.033], [-0.175, 0.040, 0.017, 0.029], [-0.198, 0.022, 0.011, 0.024], [-0.203, 0.002, 0.002, 0.022]]
	_loft(rows.map(func(r: Array) -> Array: return [Vector3(x, r[3], r[0]), r[1], r[2], {foot: 1.0}]), 10, BOOT, Vector3.RIGHT, Vector3.UP, 0.8)
	_loft([[Vector3(x, 0.018, -0.066), 0.045, 0.138, {foot: 1.0}], [Vector3(x, 0.002, -0.066), 0.045, 0.138, {foot: 1.0}], [Vector3(x, 0.0, -0.066), 0.042, 0.132, {foot: 1.0}], [Vector3(x, 0.0, -0.066), 0.001, 0.001, {foot: 1.0}]], 14, TRIM, Vector3.RIGHT, Vector3.BACK, 0.75)


# ------------------------------------------------------------------- head --

func _head(_accent: Color) -> void:
	var on := {HEAD: 1.0}
	_loft([[Vector3(0, 1.485, 0.012), 0.056, 0.058, {CHEST: 1.0}], [Vector3(0, 1.525, 0.008), 0.055, 0.057, {CHEST: 0.4, HEAD: 0.6}], [Vector3(0, 1.585, 0.004), 0.055, 0.060, on]], 12, SKIN)
	_loft([[Vector3(0, 1.548, -0.050), 0.004, 0.004, on], [Vector3(0, 1.551, -0.050), 0.030, 0.034, on], [Vector3(0, 1.568, -0.034), 0.048, 0.060, on], [Vector3(0, 1.600, -0.014), 0.062, 0.084, on],
		[Vector3(0, 1.640, -0.008), 0.069, 0.093, on], [Vector3(0, 1.680, -0.004), 0.072, 0.097, on], [Vector3(0, 1.720, -0.001), 0.071, 0.095, on], [Vector3(0, 1.750, 0.001), 0.059, 0.080, on], [Vector3(0, 1.772, 0.002), 0.030, 0.042, on], [Vector3(0, 1.776, 0.002), 0.001, 0.001, on]], 16, SKIN)
	# Nose, ears, brows and mouth: small, so that the face reads at a distance without staring.
	_loft([[Vector3(0, 1.672, -0.098), 0.006, 0.006, on], [Vector3(0, 1.645, -0.108), 0.010, 0.012, on], [Vector3(0, 1.630, -0.110), 0.013, 0.012, on], [Vector3(0, 1.624, -0.102), 0.008, 0.006, on]], 8, SKIN)
	_loft([[Vector3(0, 1.600, -0.0935), 0.001, 0.001, on], [Vector3(0, 1.598, -0.0930), 0.021, 0.006, on], [Vector3(0, 1.593, -0.0910), 0.018, 0.006, on], [Vector3(0, 1.591, -0.0900), 0.001, 0.001, on]], 10, Color(0.62, 0.36, 0.30))
	for sgn: float in [-1.0, 1.0]:
		_shell(Vector3(0.071 * sgn, 1.655, 0.004), Vector3(0.010, 0.029, 0.017), SKIN, HEAD, Vector2(-PI * 0.5, PI * 0.5), Vector2(-PI, PI), 6, 8)
		# Sunglasses: lens, frame and side arm.
		_shell(Vector3(0.033 * sgn, 1.667, -0.088), Vector3(0.030, 0.0215, 0.022), Color(0.030, 0.034, 0.045), HEAD, Vector2(-PI * 0.5, PI * 0.5), Vector2(-PI * 0.5, PI * 0.5), 6, 10)
		_loft([[Vector3(0.060 * sgn, 1.674, -0.082), 0.004, 0.004, on], [Vector3(0.074 * sgn, 1.674, -0.050), 0.003, 0.005, on], [Vector3(0.076 * sgn, 1.670, 0.006), 0.003, 0.004, on]], 6, GLOVE, Vector3.RIGHT, Vector3.UP)
	_loft([[Vector3(-0.012, 1.672, -0.107), 0.003, 0.003, on], [Vector3(0.012, 1.672, -0.107), 0.003, 0.003, on]], 6, GLOVE, Vector3.UP, Vector3.BACK)
	# Hair: a cap that comes lower at the back.
	_loft([[Vector3(0, 1.668, 0.012), 0.074, 0.093, on, 0.62], [Vector3(0, 1.690, 0.010), 0.082, 0.104, on, 0.52], [Vector3(0, 1.725, 0.007), 0.083, 0.108, on, 0.30], [Vector3(0, 1.760, 0.004), 0.072, 0.096, on, 0.10],
		[Vector3(0, 1.784, 0.002), 0.045, 0.060, on], [Vector3(0, 1.792, 0.002), 0.002, 0.002, on]], 14, HAIR)


## Closed racing helmet with a dark visor, which hides the head.
func _helmet(accent: Color) -> void:
	var c := Vector3(0, 1.672, 0.002)
	var r := Vector3(0.128, 0.142, 0.160)
	var lo := deg_to_rad(-13.0)
	var hi := deg_to_rad(20.0)
	var side := deg_to_rad(78.0)
	_shell(c, r, TRIM, HEAD, Vector2(hi, PI * 0.5), Vector2(-PI, PI), 5, 24)
	_shell(c, r, TRIM, HEAD, Vector2(lo, hi), Vector2(side, TAU - side), 3, 14)
	_shell(c, r, TRIM, HEAD, Vector2(deg_to_rad(-52.0), lo), Vector2(-PI, PI), 4, 24)
	_shell(c, r * 0.985, Color(0.035, 0.042, 0.060), HEAD, Vector2(lo, hi), Vector2(-side, side), 4, 14)
	_shell(c, r * 1.006, accent, HEAD, Vector2(deg_to_rad(24.0), PI * 0.5), Vector2(-0.42, 0.42), 6, 5)                     # stripe over the top
	_shell(c, r * 1.006, accent, HEAD, Vector2(deg_to_rad(-20.0), PI * 0.5), Vector2(PI - 0.42, PI + 0.42), 8, 5)
	_shell(c + Vector3(0, -0.028, -0.016), Vector3(0.106, 0.088, 0.160), TRIM, HEAD, Vector2(deg_to_rad(-55.0), deg_to_rad(-2.0)), Vector2(-1.25, 1.25), 4, 12)   # chin bar
	_shell(c + Vector3(0, -0.028, -0.016), Vector3(0.107, 0.089, 0.1615), GLOVE, HEAD, Vector2(deg_to_rad(-34.0), deg_to_rad(-20.0)), Vector2(-0.30, 0.30), 2, 5)   # vent
	_loft([[Vector3(0, 1.566, -0.008), 0.092, 0.108, {HEAD: 1.0}], [Vector3(0, 1.545, -0.006), 0.084, 0.092, {HEAD: 1.0}], [Vector3(0, 1.540, -0.002), 0.055, 0.060, {HEAD: 1.0}]], 18, GLOVE)


## Shoulder and lap belts, for a race seat.
func _belts(_accent: Color) -> void:
	for sgn: float in [-1.0, 1.0]:
		var line := []
		for p: Array in [[0.082, 1.455, 0.110], [0.080, 1.497, 0.060], [0.080, 1.506, 0.010], [0.080, 1.484, -0.050], [0.078, 1.440, -0.092], [0.072, 1.340, -0.121], [0.058, 1.200, -0.115], [0.026, 1.055, -0.112]]:
			line.append(Vector3(float(p[0]) * sgn, p[1], p[2]))
		_strap(line, 0.024)
		_strap([Vector3(0.176 * sgn, 0.985, 0.030), Vector3(0.172 * sgn, 0.995, -0.040), Vector3(0.120 * sgn, 1.018, -0.103), Vector3(0.030 * sgn, 1.036, -0.117)], 0.022)
	_shell(Vector3(0, 1.040, -0.116), Vector3(0.036, 0.036, 0.013), Color(0.55, 0.56, 0.60), PELVIS, Vector2(-PI * 0.5, PI * 0.5), Vector2(-PI * 0.5, PI * 0.5), 4, 10)


func _strap(line: Array, half: float) -> void:
	var rings := []
	for i in line.size():
		var t: Vector3 = ((line[mini(i + 1, line.size() - 1)] as Vector3) - (line[maxi(i - 1, 0)] as Vector3)).normalized()
		var p: Vector3 = line[i]
		var out := (Vector3(p.x * 0.5, maxf(p.y - 1.40, 0.0) * 3.0, p.z)).normalized()
		var across := t.cross(out).normalized()
		out = across.cross(t).normalized()
		var k := smoothstep(0.98, 1.27, p.y)
		rings.append([p, across, out, {PELVIS: 1.0 - k, CHEST: k}])
	var base := _v.size()
	var first := _i.size()
	for r: Array in rings:
		for e: Vector2 in [Vector2(-1, 0), Vector2(-0.94, 1), Vector2(0.94, 1), Vector2(1, 0)]:
			_point((r[0] as Vector3) + (r[1] as Vector3) * (e.x * half) + (r[2] as Vector3) * (e.y * 0.004), BELT, r[3])
	for r in rings.size() - 1:
		for k in 3:
			var a := base + r * 4 + k
			_i.append_array([a, a + 1, a + 5, a, a + 5, a + 4])
	var n := (_v[_i[first + 2]] - _v[_i[first]]).cross(_v[_i[first + 1]] - _v[_i[first]])
	if n.dot(rings[0][2]) < 0.0:
		for t in range(first, _i.size(), 3):
			var x := _i[t + 1]
			_i[t + 1] = _i[t + 2]
			_i[t + 2] = x
	_smooth(base, first)
