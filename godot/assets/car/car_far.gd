class_name CarFar
extends RefCounted
## The simple version of a car, for rivals: everything merged into one mesh with at most four surfaces, made from the parts
## of the car as it stands, so a new car model gets one without any work. It throws the car's shadow at every distance and
## replaces the car itself beyond SWITCH. Paint keeps the car's own shader (stripes and all), lamps keep their materials
## (brake lights work), everything else becomes one surface with vertex colours. Clear glass is left out.

const SWITCH := 22.0           ## [m] at 65 degrees field of view: further away this version is drawn
const BACK := 0.9              ## and the full car again below this share of it, so that it does not flicker
const ERROR := 0.040           ## [m] how far the simpler shape may be off: about two pixels at SWITCH on a 2560x1440 screen
const SMALLEST := 0.25         ## [m] parts whose box is smaller are left out
const PAINT: Array[StringName] = [&"body", &"tub"]
const LIT: Array[StringName] = [&"tail", &"head", &"lamp"]
const SKIP: Array[StringName] = [&"glass", &"lens", &"lens_red", &"mirror", &"disc", &"stitch", &"dial", &"needle", &"accent_lit", &"seam"]
const WHEEL_SIDES := 14

static var _made := {}         ## what the car looks like -> its mesh, shared by equal cars
static var _dull: StandardMaterial3D

var node: MeshInstance3D
var is_far := false
var _near: Array[GeometryInstance3D] = []


## key: equal cars with equal colours give the same key and share the mesh.
func _init(car: Mx5Car, key: Variant) -> void:
	for g: GeometryInstance3D in car.find_children("*", "GeometryInstance3D", true, false):
		if not _under_deletion(g, car):
			if not _in_driver(g, car):                # the driver stays in sight up to their own distance
				_near.append(g)
			g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node = MeshInstance3D.new()
	node.name = "Far"
	var mesh: ArrayMesh = (_made[key] as WeakRef).get_ref() if _made.has(key) else null
	if mesh == null:
		mesh = _build(car)
		_made[key] = weakref(mesh)
	node.mesh = mesh
	for s in mesh.get_surface_count():
		var name_ := StringName(mesh.surface_get_name(s))
		node.set_surface_override_material(s, _rest() if name_ == &"rest" else car.material(name_))
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	car.add_child(node)


## Every frame: eye = the camera in use.
func choose(eye: Camera3D) -> void:
	if eye == null:
		return
	var d := eye.global_position.distance_to(node.global_position) * tan(deg_to_rad(eye.fov) * 0.5) / tan(deg_to_rad(65.0) * 0.5)
	var to := d > SWITCH * (BACK if is_far else 1.0)
	if to == is_far:
		return
	is_far = to
	for g in _near:
		g.layers = 0 if is_far else 1
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if is_far else GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY


static func _rest() -> StandardMaterial3D:
	if _dull == null:
		_dull = StandardMaterial3D.new()
		_dull.vertex_color_use_as_albedo = true
		_dull.roughness = 0.6
		_dull.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _dull


static func _build(car: Mx5Car) -> ArrayMesh:
	var into := {}                               # surface name -> [verts, normals, colours, idx]
	var home := car.global_transform.affine_inverse()
	for mi: MeshInstance3D in car.find_children("*", "MeshInstance3D", true, false):
		if not mi.mesh is ArrayMesh or not mi.is_visible_in_tree() or _under_deletion(mi, car) or _in_driver(mi, car) or car.is_wheel_part(mi) \
				or mi.visibility_range_end > 0.0 or mi.get_aabb().size.length() < SMALLEST:
			continue
		var xf := home * mi.global_transform
		var simple := ImporterMesh.from_mesh(mi.mesh)
		if simple.get_surface_count() > 0:
			simple.generate_lods(60.0, -1.0, [])
		for s in simple.get_surface_count():
			var name_ := StringName(mi.mesh.surface_get_name(s))
			var mat := mi.get_active_material(s)
			if name_ in SKIP or mat == null or mat is BaseMaterial3D and (mat as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				continue
			var ar := simple.get_surface_arrays(s)
			var box := _box(ar[Mesh.ARRAY_VERTEX])
			if box < SMALLEST and name_ not in LIT:
				continue
			var idx: PackedInt32Array = ar[Mesh.ARRAY_INDEX]
			for l in simple.get_surface_lod_count(s):
				if simple.get_surface_lod_size(s, l) <= ERROR:
					idx = simple.get_surface_lod_indices(s, l)
			_append(into, name_ if name_ in PAINT or name_ in LIT else &"rest", ar[Mesh.ARRAY_VERTEX], ar[Mesh.ARRAY_NORMAL], idx, xf, _colour(mat))
	for i in 4:
		_wheel(into, home * car.wheel_frame(i), car.wheel_radius if i < 2 else car.rear_wheel_radius, _colour(car.material(&"tyre")), _colour(car.material(&"rim")))
	var made := ImporterMesh.new()
	for name_: StringName in into:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = into[name_][0]
		a[Mesh.ARRAY_NORMAL] = into[name_][1]
		a[Mesh.ARRAY_COLOR] = into[name_][2]
		a[Mesh.ARRAY_INDEX] = into[name_][3]
		made.add_surface(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, null, String(name_))
	made.generate_lods(60.0, -1.0, [])          # still coarser ones for a real distance and for the shadows, picked by Godot
	return made.get_mesh()


static func _in_driver(n: Node, car: Mx5Car) -> bool:
	return car.driver != null and car.driver.is_ancestor_of(n)


static func _under_deletion(n: Node, top: Node) -> bool:
	while n != top:
		if n.is_queued_for_deletion():
			return true
		n = n.get_parent()
	return false


static func _box(v: PackedVector3Array) -> float:
	var b := AABB(v[0], Vector3.ZERO)
	for p in v:
		b = b.expand(p)
	return b.size.length()


static func _colour(m: Material) -> Color:
	if m is BaseMaterial3D:
		return (m as BaseMaterial3D).albedo_color.srgb_to_linear()
	var c: Variant = (m as ShaderMaterial).get_shader_parameter(&"color") if m is ShaderMaterial else null
	return (c as Color).srgb_to_linear() if c is Color else Color(0.004, 0.004, 0.005)


## Only the points that the triangles use are kept.
static func _append(into: Dictionary, name_: StringName, v: PackedVector3Array, n: PackedVector3Array, idx: PackedInt32Array, xf: Transform3D, col: Color) -> void:
	if not into.has(name_):
		into[name_] = [PackedVector3Array(), PackedVector3Array(), PackedColorArray(), PackedInt32Array()]
	var to: Array = into[name_]
	var nb := xf.basis.inverse().transposed()
	var place := {}
	for i in idx:
		if not place.has(i):
			place[i] = to[0].size()
			to[0].append(xf * v[i])
			to[1].append((nb * n[i]).normalized())
			to[2].append(col)
		to[3].append(place[i])


## Tyre and closed rim, standing still: too far away to see the spokes turn.
static func _wheel(into: Dictionary, xf: Transform3D, r: float, tyre: Color, rim: Color) -> void:
	var w := Mx5Car.WHEEL_WIDTH * 0.5
	for ring: Array in [[r, -w, r, w, tyre], [r, w, r * 0.70, w, tyre], [r, -w, r * 0.70, -w, tyre], [r * 0.70, w * 0.9, 0.0, w * 0.6, rim], [r * 0.70, -w * 0.9, 0.0, -w * 0.6, rim]]:
		var v := PackedVector3Array()
		var n := PackedVector3Array()
		var idx := PackedInt32Array()
		for k in WHEEL_SIDES + 1:
			var a := TAU * k / WHEEL_SIDES
			var d := Vector3(0, cos(a), sin(a))
			v.append(d * ring[0] + Vector3(ring[1], 0, 0))
			v.append(d * ring[2] + Vector3(ring[3], 0, 0))
			var out := d if ring[1] != ring[3] and ring[0] == ring[2] else Vector3(signf(ring[1]), 0, 0)
			n.append(out)
			n.append(out)
			if k > 0:
				idx.append_array([2 * k - 2, 2 * k - 1, 2 * k + 1, 2 * k - 2, 2 * k + 1, 2 * k])
		_append(into, &"rest", v, n, idx, xf, ring[4])
