class_name DriverFigure
extends Node3D
## The driver, drawn and posed: the same person on foot and in the car. Give it a DriverPose with show_pose(); it bends elbows
## and knees to fit. One skinned mesh and one draw for the body, one for the head or helmet. Display only.

const FAR := 70.0                                ## [m] not drawn beyond this

static var _mat: StandardMaterial3D
static var _shiny: StandardMaterial3D

var pose := DriverPose.new()
var helmet := false: set = set_helmet
var belted := false: set = set_belted
## The camera is in the driver's head: the head is not drawn, but still throws a shadow.
var from_inside := false: set = set_from_inside
## False where the caller draws a cheaper shadow of its own (the garage).
var shadows := true: set = set_shadows
var accent := Color(0.70, 0.05, 0.06): set = set_accent

var _bones: Skeleton3D
var _parts: Array[MeshInstance3D] = []           ## body, head, helmet, belts
var _arm := Vector2(DriverMesh.SHOULDER.y - DriverMesh.ELBOW_Y, DriverMesh.ELBOW_Y - DriverMesh.WRIST_Y)
var _leg := Vector2(DriverMesh.HIP.y - DriverMesh.KNEE_Y, DriverMesh.KNEE_Y - DriverMesh.ANKLE_Y)


func _init() -> void:
	name = "Driver"
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.vertex_color_is_srgb = true
		_mat.roughness = 0.85
		_mat.metallic_specular = 0.25
		_shiny = _mat.duplicate()
		_shiny.roughness = 0.22
		_shiny.metallic_specular = 0.6
	_bones = Skeleton3D.new()
	var at := DriverMesh.pivots()
	for i in at.size():                          # no parents: every bone is placed directly
		_bones.add_bone("b%d" % i)
		_bones.set_bone_rest(i, Transform3D(Basis.IDENTITY, at[i]))
	add_child(_bones)
	var skin := _bones.create_skin_from_rest_transforms()
	for i in 4:
		var m := MeshInstance3D.new()
		m.name = ["Body", "Head", "Helmet", "Belts"][i]
		m.material_override = _shiny if i == 2 else _mat
		m.skin = skin
		m.custom_aabb = AABB(Vector3(-1.6, -0.6, -1.6), Vector3(3.2, 3.2, 3.2))
		m.visibility_range_end = FAR
		_bones.add_child(m)
		m.skeleton = NodePath("..")
		_parts.append(m)
	_dress()
	_show_parts()


func set_accent(c: Color) -> void:
	if c != accent:
		accent = c
		_dress()


func set_helmet(on: bool) -> void:
	helmet = on
	_show_parts()


func set_belted(on: bool) -> void:
	belted = on
	_show_parts()


func set_from_inside(on: bool) -> void:
	if on != from_inside:
		from_inside = on
		_show_parts()


func set_shadows(on: bool) -> void:
	shadows = on
	_show_parts()


func _dress() -> void:
	var made := DriverMesh.meshes(accent)
	for i in 4:
		_parts[i].mesh = made[i]


func _show_parts() -> void:
	var head := shadows or not from_inside
	_parts[1].visible = head and not helmet
	_parts[2].visible = head and helmet
	_parts[3].visible = belted
	for i in 4:
		_parts[i].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if not shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if from_inside and i in [1, 2] else GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func triangles() -> int:
	var n := 0
	for m in _parts:
		if m.visible:
			n += (m.mesh as ArrayMesh).surface_get_array_index_len(0) / 3
	return n


## The eyes, in the figure's frame.
func eye() -> Vector3:
	return _neck() + pose.head * (DriverMesh.EYE - Vector3(0, DriverMesh.NECK_Y, 0))


func _neck() -> Vector3:
	return pose.chest * Vector3(0, DriverMesh.NECK_Y - DriverMesh.SHOULDER.y, 0)


func show_pose(p: DriverPose) -> void:
	pose = p
	_bones.set_bone_pose(DriverMesh.PELVIS, p.pelvis)
	_bones.set_bone_pose(DriverMesh.CHEST, p.chest)
	_bones.set_bone_pose(DriverMesh.HEAD, Transform3D(p.head, _neck()))
	for s in 2:
		_place_arm(s)
		_place_leg(s)


func _place_arm(s: int) -> void:
	var sgn := -1.0 if s == 0 else 1.0
	var from := pose.chest * Vector3(DriverMesh.SHOULDER.x * sgn, 0, 0)
	var hand := pose.hand[s]
	var way := hand.origin - from
	var far := way.length()
	from += way / maxf(far, 0.001) * clampf(far - 0.90 * (_arm.x + _arm.y), 0.0, 0.11)    # the shoulder goes with a long reach
	var bend := joint(from, hand.origin, _arm.x, _arm.y, pose.elbow[s])
	var elbow: Vector3 = bend[0]
	var wrist: Vector3 = bend[1]
	var back: Vector3 = bend[2]
	_bones.set_bone_pose(DriverMesh.ARM_L + s, Transform3D(_along(from - elbow, back), from))
	var low := (elbow - wrist).normalized()
	var turn := (back - low * back.dot(low)).normalized() + (hand.basis.z - low * hand.basis.z.dot(low)).normalized() * 1.2   # the forearm twists with the hand
	_bones.set_bone_pose(DriverMesh.FORE_L + s, Transform3D(_along(low, turn if turn.length_squared() > 0.01 else back), elbow))
	hand.origin = wrist
	_bones.set_bone_pose(DriverMesh.HAND_L + s, hand)
	var c := pose.curl[s]
	var f1 := hand * Transform3D(Basis(Vector3.BACK, -c.x * sgn), Vector3(0, DriverMesh.KNUCKLE_Y - DriverMesh.WRIST_Y, 0))
	_bones.set_bone_pose(DriverMesh.FINGERS_L + s, f1)
	_bones.set_bone_pose(DriverMesh.TIPS_L + s, f1 * Transform3D(Basis(Vector3.BACK, -c.y * sgn), Vector3(0, DriverMesh.FINGER_Y - DriverMesh.KNUCKLE_Y, 0)))
	_bones.set_bone_pose(DriverMesh.THUMB_L + s, hand * Transform3D(Basis(Vector3.BACK, -c.z * sgn), Vector3(0, 0.862 - DriverMesh.WRIST_Y, -0.024)))


func _place_leg(s: int) -> void:
	var sgn := -1.0 if s == 0 else 1.0
	var from := pose.pelvis * Vector3(DriverMesh.HIP.x * sgn, 0, 0)
	var foot := pose.foot[s]
	var bend := joint(from, foot.origin, _leg.x, _leg.y, pose.knee[s])
	var front: Vector3 = bend[2]
	_bones.set_bone_pose(DriverMesh.THIGH_L + s, Transform3D(_along(from - (bend[0] as Vector3), -front), from))
	_bones.set_bone_pose(DriverMesh.SHIN_L + s, Transform3D(_along((bend[0] as Vector3) - (bend[1] as Vector3), -front), bend[0]))
	foot.origin = bend[1]
	_bones.set_bone_pose(DriverMesh.FOOT_L + s, foot)


## The middle joint of a two-part limb, where its end really gets to, and the way the joint points.
static func joint(from: Vector3, to: Vector3, a: float, b: float, toward: Vector3) -> Array:
	var way := to - from
	var d := clampf(way.length(), absf(a - b) + 0.01, (a + b) * 0.999)
	var u := way.normalized() if way.length_squared() > 1e-8 else Vector3.DOWN
	var side := toward - u * toward.dot(u)
	side = side.normalized() if side.length_squared() > 1e-6 else u.cross(Vector3.RIGHT).normalized()
	var x := (a * a - b * b + d * d) / (2.0 * d)
	return [from + u * x + side * sqrt(maxf(a * a - x * x, 0.0)), from + u * d, side]


## A bone whose +Y runs along `up` and whose +Z is as near as can be to `back`.
static func _along(up: Vector3, back: Vector3) -> Basis:
	var y := up.normalized()
	var z := back - y * back.dot(y)
	z = z.normalized() if z.length_squared() > 1e-8 else y.cross(Vector3.RIGHT).normalized()
	return Basis(y.cross(z), y, z)
