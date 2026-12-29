class_name GarageHall
extends CarWorkshop
## The player's garage: a hall for a dozen cars, from the workshop's shapes and colours. Everything of one material is
## joined into one mesh, so the whole room costs about as many draw calls as one car.

const SIZE := Vector3(13.0, 5.0, 9.0)            ## half width, height, half depth [m]
const ROOF := "Roof"

var plan := GaragePlan.new()
var roof: Node3D                                 ## hidden while the camera looks in from above


func _ready() -> void:
	_materials()
	_mat("wall", Color(0.80, 0.79, 0.75), 0.9)
	_mat("wall_low", Color(0.20, 0.30, 0.33), 0.75)
	_mat("ceiling", Color(0.40, 0.42, 0.43), 0.95)
	_mat("line", Color(0.86, 0.86, 0.82), 0.7)
	var floor_mat: StandardMaterial3D = _mats["floor"]
	var tones := (floor_mat.albedo_texture as NoiseTexture2D).color_ramp      # paler and calmer than the workshop's
	tones.set_color(0, Color(0.47, 0.465, 0.45))
	tones.set_color(1, Color(0.56, 0.555, 0.54))
	floor_mat.roughness = 0.42
	plan.room = Vector2(SIZE.x - 0.3, SIZE.z - 0.3)
	_shell()
	_doors()
	_windows()
	_furniture()
	_join(self)
	roof = Node3D.new()
	roof.name = ROOF
	add_child(roof)
	_roof()
	_lights()


func environment() -> Environment:
	var env := super()
	env.background_color = Color(0.10, 0.12, 0.14)
	env.ambient_light_color = Color(0.80, 0.86, 0.95)
	env.ambient_light_energy = 0.55
	return env


# ------------------------------------------------------------------- shapes --

## One mesh per material out of all the single shapes under `parent`.
func _join(parent: Node3D) -> void:
	var by_mat := {}
	for m: MeshInstance3D in parent.get_children().filter(func(n: Node) -> bool: return n is MeshInstance3D):
		var mat := (m.mesh as PrimitiveMesh).material
		if not by_mat.has(mat):
			by_mat[mat] = SurfaceTool.new()
		(by_mat[mat] as SurfaceTool).append_from(m.mesh, 0, m.transform)
		parent.remove_child(m)
		m.free()
	for mat: Material in by_mat:
		var out := MeshInstance3D.new()
		out.mesh = (by_mat[mat] as SurfaceTool).commit()
		out.material_override = mat
		out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(out)


## A wall that is only there from the inside: the camera may stand behind it.
func _side(mat: String, size: Vector2, at: Vector3, yaw: float, out := 0.0) -> void:
	var q := QuadMesh.new()
	q.size = size
	_put(q, mat, at + Basis(Vector3.UP, yaw) * Vector3(0, 0, out), Vector3(0, yaw, 0))


func _shell() -> void:
	var p := PlaneMesh.new()
	p.size = Vector2(SIZE.x, SIZE.z) * 2.0
	_put(p, "floor", Vector3.ZERO)
	for w: Array in [[Vector3(0, 0, -SIZE.z), SIZE.x, 0.0], [Vector3(0, 0, SIZE.z), SIZE.x, PI], [Vector3(-SIZE.x, 0, 0), SIZE.z, PI * 0.5], [Vector3(SIZE.x, 0, 0), SIZE.z, -PI * 0.5]]:
		_side("wall", Vector2(w[1] * 2.0, SIZE.y), w[0] + Vector3(0, SIZE.y * 0.5, 0), w[2])
		_side("wall_low", Vector2(w[1] * 2.0, 1.2), w[0] + Vector3(0, 0.6, 0), w[2], 0.01)
		_side("accent", Vector2(w[1] * 2.0, 0.08), w[0] + Vector3(0, 1.24, 0), w[2], 0.015)
	for i in 5:      # drain down the middle of the floor and a walkway line along the back
		_box("dark", Vector3(4.7, 0.004, 0.07), Vector3(-9.6 + 4.8 * i, 0.0, 0))
	_box("line", Vector3(SIZE.x * 2.0 - 1.0, 0.004, 0.08), Vector3(0, 0.0, 7.2))


## Three roller doors in the front wall.
func _doors() -> void:
	for d: float in [-8.0, 0.0, 8.0]:
		var z := -SIZE.z + 0.06
		for i in 13:
			_box("door", Vector3(5.2, 0.235, 0.05), Vector3(d, 0.13 + i * 0.25, z + (0.012 if i % 2 == 0 else 0.0)))
		for s: float in [-1.0, 1.0]:
			_box("dark", Vector3(0.16, 3.4, 0.16), Vector3(d + s * 2.68, 1.7, z))
			_box("accent", Vector3(0.17, 0.9, 0.17), Vector3(d + s * 2.68, 0.45, z))
		_box("dark", Vector3(5.52, 0.36, 0.30), Vector3(d, 3.52, z + 0.05))
	_sign("1", Vector3(-8.0, 4.25, -SIZE.z + 0.03), 0.0, 170, ACCENT)
	_sign("2", Vector3(0.0, 4.25, -SIZE.z + 0.03), 0.0, 170, ACCENT)
	_sign("3", Vector3(8.0, 4.25, -SIZE.z + 0.03), 0.0, 170, ACCENT)


func _windows() -> void:
	for s: float in [-1.0, 1.0]:
		var x := s * (SIZE.x - 0.05)
		for i in 3:
			var z := -5.4 + 5.0 * i
			_box("sky", Vector3(0.05, 1.3, 3.6), Vector3(x, 3.3, z))
			for k in 5:
				_box("dark", Vector3(0.09, 1.4, 0.06), Vector3(x, 3.3, z - 1.8 + 0.9 * k))
			for y: float in [2.62, 3.3, 3.98]:
				_box("dark", Vector3(0.09, 0.06, 3.66), Vector3(x, y, z))


func _furniture() -> void:
	var z := SIZE.z
	_bench(Vector3(-8.6, 0, z - 0.55), 4.6)
	_cabinet(Vector3(-5.2, 0, z - 0.42))
	_shelves(Vector3(5.4, 0, z - 0.45))
	_shelves(Vector3(9.2, 0, z - 0.45))
	_box("dark", Vector3(5.4, 1.5, 0.05), Vector3(-0.6, 2.35, z - 0.05))          # tool board
	for i in 16:
		_box("steel", Vector3(0.045, 0.26 + 0.035 * i, 0.03), Vector3(-3.0 + 0.2 * i, 2.88 - 0.0175 * i, z - 0.09))
	for i in 6:
		_tube("accent" if i % 2 == 0 else "blue", 0.022, 0.14, Vector3(0.6 + 0.2 * i, 2.9, z - 0.1))
		_tube("steel", 0.008, 0.24, Vector3(0.6 + 0.2 * i, 2.71, z - 0.1))
	for k in 3:       # tyre stacks in the corner
		for i in 4 - k:
			_tyre(Vector3(12.2 - 0.72 * k, 0.11 + 0.215 * i, -8.35), Vector3(0, 0.4 * i + k, 0))
	for i in 2:       # oil drums
		_tube("blue" if i == 0 else "accent", 0.29, 0.88, Vector3(-12.5, 0.44, -8.4 + 0.66 * i))
		_tube("steel", 0.295, 0.02, Vector3(-12.5, 0.62, -8.4 + 0.66 * i))
	for r: Array in [[Vector2(-8.6, z - 0.55), Vector2(2.35, 0.45)], [Vector2(-5.2, z - 0.42), Vector2(0.8, 0.38)], [Vector2(5.4, z - 0.45), Vector2(1.8, 0.35)],
			[Vector2(9.2, z - 0.45), Vector2(1.8, 0.35)], [Vector2(11.5, -8.35), Vector2(1.1, 0.36)], [Vector2(-12.5, -8.07), Vector2(0.32, 0.65)]]:
		plan.fixed.append(GaragePlan.print_of(r[0], r[1]))


func _roof() -> void:
	var tmp := Node3D.new()
	var had := get_child_count()
	var q := PlaneMesh.new()
	q.size = Vector2(SIZE.x, SIZE.z) * 2.0
	_put(q, "ceiling", Vector3(0, SIZE.y, 0), Vector3(PI, 0, 0))
	for i in 6:
		_box("dark", Vector3(0.16, 0.28, SIZE.z * 2.0), Vector3(-11.0 + 4.4 * i, SIZE.y - 0.14, 0))
	for x: float in [-8.8, -4.4, 0.0, 4.4, 8.8]:
		for z: float in [-5.0, 0.0, 5.0]:
			_box("white", Vector3(0.36, 0.06, 3.0), Vector3(x, SIZE.y - 0.36, z))
			_box("tube", Vector3(0.22, 0.03, 2.85), Vector3(x, SIZE.y - 0.40, z))
	for n in get_children().slice(had):
		remove_child(n)
		tmp.add_child(n)
	_join(tmp)
	for n in tmp.get_children():
		tmp.remove_child(n)
		roof.add_child(n)
	tmp.free()


## Two lamps with shadows, which are only drawn again when a car moves, and soft ones without.
func _lights() -> void:
	for s: float in [-1.0, 1.0]:
		var key := SpotLight3D.new()
		key.look_at_from_position(Vector3(s * 5.6, SIZE.y - 0.3, -1.6), Vector3(s * 6.2, 0, 0.6), Vector3.FORWARD)
		key.spot_range = 13.0
		key.spot_angle = 68.0
		key.spot_attenuation = 0.6
		key.light_energy = 4.6
		key.light_color = Color(1.0, 0.95, 0.86)
		key.shadow_enabled = true
		key.shadow_blur = 2.4
		key.shadow_bias = 0.03
		add_child(key)
	for l: Array in [[Vector3(-8.5, 3.4, -5.5), 2.2], [Vector3(8.5, 3.4, -5.5), 2.2], [Vector3(0, 3.6, 5.8), 3.0], [Vector3(-9.0, 3.0, 5.8), 2.4], [Vector3(9.0, 3.0, 5.8), 2.4]]:
		var o := OmniLight3D.new()
		o.position = l[0]
		o.omni_range = 11.0
		o.light_energy = l[1]
		o.light_color = Color(0.94, 0.97, 1.0)
		add_child(o)
	var probe := ReflectionProbe.new()
	probe.size = SIZE * Vector3(2, 1, 2)
	probe.position = Vector3(0, SIZE.y * 0.5, 0)
	probe.origin_offset = Vector3(0, -0.6, 0)
	probe.box_projection = true
	probe.interior = true
	probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	add_child(probe)
