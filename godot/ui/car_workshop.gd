class_name CarWorkshop
extends Node3D
## The workshop the car stands in on the menus: built from simple shapes, no image files.
## Everything stays outside the camera's path (CAMERA_RADIUS), so no view of the car is ever blocked.

const HALF := Vector3(10.6, 4.9, 10.0)          ## half width, ceiling height, half depth [m]
const CAMERA_RADIUS := 9.0
const CAMERA_TOP := 4.3                          ## highest the camera may go: under the lights [m]
const ACCENT := Color(0.86, 0.23, 0.10)

var _mats := {}


func _ready() -> void:
	_materials()
	_shell()
	_door()
	_window_wall()
	_bench(Vector3(-4.2, 0, HALF.z - 0.55), 4.6)
	_cabinet(Vector3(-0.5, 0, HALF.z - 0.42))
	_shelves(Vector3(4.6, 0, HALF.z - 0.5))
	_tyres()
	_lift_posts()
	_odds()
	_lights()


func environment() -> Environment:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.05, 0.055, 0.06)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.80, 0.86, 0.95)
	env.ambient_light_energy = 0.42
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 1.6
	return env


# ------------------------------------------------------------------- shapes --

func _mat(id: String, c: Color, rough: float, metal := 0.0, glow := 0.0) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = glow
	_mats[id] = m


func _materials() -> void:
	_mat("wall", Color(0.42, 0.44, 0.46), 0.92)
	_mat("wall_low", Color(0.135, 0.145, 0.16), 0.75)
	_mat("ceiling", Color(0.17, 0.18, 0.19), 0.95)
	_mat("steel", Color(0.50, 0.52, 0.55), 0.38, 0.75)
	_mat("dark", Color(0.07, 0.075, 0.08), 0.55)
	_mat("accent", ACCENT, 0.42)
	_mat("wood", Color(0.46, 0.31, 0.18), 0.7)
	_mat("rubber", Color(0.030, 0.031, 0.033), 0.85)
	_mat("door", Color(0.56, 0.58, 0.60), 0.6, 0.15)
	_mat("white", Color(0.82, 0.83, 0.84), 0.6)
	_mat("card", Color(0.52, 0.40, 0.26), 0.9)
	_mat("blue", Color(0.12, 0.25, 0.44), 0.5)
	_mat("tube", Color(1.0, 0.985, 0.95), 0.5, 0.0, 3.2)
	_mat("sky", Color(0.70, 0.83, 0.97), 0.5, 0.0, 1.25)
	# Sealed concrete: soft patches, and shinier where it is worn.
	var n := FastNoiseLite.new()
	n.seed = 5
	n.frequency = 0.006
	n.fractal_octaves = 5
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.185, 0.19, 0.20))
	ramp.set_color(1, Color(0.30, 0.305, 0.315))
	var tex := NoiseTexture2D.new()
	tex.noise = n
	tex.seamless = true
	tex.color_ramp = ramp
	var f := StandardMaterial3D.new()
	f.albedo_texture = tex
	f.roughness = 0.34
	f.metallic_specular = 0.45
	f.uv1_triplanar = true
	f.uv1_world_triplanar = true
	f.uv1_scale = Vector3.ONE * 0.13
	_mats["floor"] = f


func _put(mesh: PrimitiveMesh, mat: String, at: Vector3, rot := Vector3.ZERO, shadow := false) -> MeshInstance3D:
	mesh.material = _mats[mat]
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.position = at
	m.rotation = rot
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)
	return m


func _box(mat: String, size: Vector3, at: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return _put(b, mat, at, rot)


func _tube(mat: String, r: float, h: float, at: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = h
	c.radial_segments = 20
	c.rings = 1
	return _put(c, mat, at, rot)


# --------------------------------------------------------------------- room --

func _shell() -> void:
	var w := HALF.x * 2.0
	var d := HALF.z * 2.0
	_box("floor", Vector3(w, 0.1, d), Vector3(0, -0.052, 0))
	_box("ceiling", Vector3(w, 0.1, d), Vector3(0, HALF.y + 0.05, 0))
	for s: float in [-1.0, 1.0]:
		_wall(Vector3(s * HALF.x, 0, 0), d, PI * 0.5)
		_wall(Vector3(0, 0, s * HALF.z), w, 0.0)
	for i in 5:      # roof beams
		_box("dark", Vector3(w, 0.26, 0.14), Vector3(0, HALF.y - 0.13, -8.0 + 4.0 * i))
	for s: float in [-1.0, 1.0]:
		_box("dark", Vector3(0.18, 0.18, d), Vector3(s * 6.4, HALF.y - 0.30, 0))
	# Bay marking round the car, and the turntable it stands on.
	for s: float in [-1.0, 1.0]:
		_box("accent", Vector3(0.09, 0.004, 9.0), Vector3(s * 3.9, 0.001, 0))
		_box("accent", Vector3(7.89, 0.004, 0.09), Vector3(0, 0.001, s * 4.5))
	_tube("steel", 3.06, 0.012, Vector3(0, -0.001, 0)).mesh.radial_segments = 96
	_tube("dark", 3.0, 0.014, Vector3(0, -0.001, 0)).mesh.radial_segments = 96


func _wall(at: Vector3, length: float, yaw: float) -> void:
	var r := Vector3(0, yaw, 0)
	_box("wall", Vector3(length, HALF.y, 0.1), at + Vector3(0, HALF.y * 0.5, 0), r)
	_box("wall_low", Vector3(length, 1.25, 0.12), at + Vector3(0, 0.625, 0), r)
	_box("accent", Vector3(length, 0.07, 0.13), at + Vector3(0, 1.285, 0), r)


func _door() -> void:
	var z := -HALF.z + 0.10
	for i in 14:      # roller shutter behind the car's nose
		_box("door", Vector3(5.4, 0.235, 0.05), Vector3(0, 0.13 + i * 0.25, z + (0.012 if i % 2 == 0 else 0.0)))
	_box("dark", Vector3(5.4, 0.018, 0.075), Vector3(0, 0.02, z))
	for s: float in [-1.0, 1.0]:
		_box("dark", Vector3(0.16, 3.7, 0.16), Vector3(s * 2.78, 1.85, z))
		_box("accent", Vector3(0.17, 0.9, 0.17), Vector3(s * 2.78, 0.45, z))
	_box("dark", Vector3(5.72, 0.42, 0.34), Vector3(0, 3.82, z + 0.08))
	_sign("MX-5 RACING", Vector3(-6.7, 3.15, z + 0.02), 0.0, 150, Color(0.93, 0.94, 0.95))
	_sign("BAY 1", Vector3(6.6, 3.15, z + 0.02), 0.0, 130, ACCENT)


func _sign(text: String, at: Vector3, yaw: float, px: int, c: Color) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = px
	l.pixel_size = 0.0038
	l.modulate = c
	l.outline_size = 0
	l.shaded = true
	l.double_sided = false
	l.position = at
	l.rotation.y = yaw
	add_child(l)


## High windows on the left wall, tool board and hose reel on the right.
func _window_wall() -> void:
	for i in 4:
		var z := -6.0 + 4.0 * i
		_box("sky", Vector3(0.05, 1.15, 2.7), Vector3(-HALF.x + 0.07, 3.1, z))
		for k in 4:
			_box("dark", Vector3(0.09, 1.25, 0.06), Vector3(-HALF.x + 0.08, 3.1, z - 1.38 + 0.92 * k))
		for y: float in [2.5, 3.1, 3.7]:
			_box("dark", Vector3(0.09, 0.06, 2.8), Vector3(-HALF.x + 0.08, y, z))
	var x := HALF.x - 0.08
	_box("dark", Vector3(0.05, 1.5, 4.2), Vector3(x, 2.35, -2.0))
	for i in 13:      # spanners, small to large
		_box("steel", Vector3(0.03, 0.26 + 0.035 * i, 0.045), Vector3(x - 0.04, 2.88 - 0.0175 * i, -3.85 + 0.17 * i))
		_tube("steel", 0.036 + 0.002 * i, 0.03, Vector3(x - 0.04, 3.02, -3.85 + 0.17 * i), Vector3(0, 0, PI * 0.5))
	for i in 5:       # screwdrivers
		_tube("accent" if i % 2 == 0 else "blue", 0.02, 0.13, Vector3(x - 0.05, 2.9, -1.35 + 0.16 * i))
		_tube("steel", 0.007, 0.22, Vector3(x - 0.05, 2.73, -1.35 + 0.16 * i))
	_tube("accent", 0.36, 0.16, Vector3(x - 0.10, 2.4, 3.2), Vector3(0, 0, PI * 0.5))
	_tube("dark", 0.24, 0.20, Vector3(x - 0.11, 2.4, 3.2), Vector3(0, 0, PI * 0.5))


# ---------------------------------------------------------------- furniture --

func _bench(at: Vector3, w: float) -> void:
	_box("wood", Vector3(w, 0.07, 0.8), at + Vector3(0, 0.93, 0))
	for s: float in [-1.0, 0.0, 1.0]:
		_box("dark", Vector3(0.08, 0.9, 0.7), at + Vector3(s * (w * 0.5 - 0.08), 0.45, 0))
	_box("dark", Vector3(w - 0.2, 0.04, 0.7), at + Vector3(0, 0.25, 0))
	_box("blue", Vector3(0.20, 0.20, 0.30), at + Vector3(-1.7, 1.07, -0.18))      # vice
	_box("steel", Vector3(0.16, 0.09, 0.12), at + Vector3(-1.7, 1.21, -0.32))
	_box("dark", Vector3(0.62, 0.40, 0.05), at + Vector3(0.9, 1.30, 0.12), Vector3(-0.12, 0, 0))   # screen
	_box("dark", Vector3(0.10, 0.16, 0.10), at + Vector3(0.9, 1.03, 0.16))
	_box("accent", Vector3(0.44, 0.20, 0.24), at + Vector3(-0.5, 1.07, 0.05))      # toolbox
	for i in 3:
		_tube("white" if i != 1 else "blue", 0.055, 0.24, at + Vector3(1.7 + 0.16 * i, 1.09, 0.1))
	for i in 3:
		_box("card", Vector3(0.6, 0.36, 0.5), at + Vector3(-1.6 + 0.75 * i, 0.46, 0.02))


func _cabinet(at: Vector3) -> void:
	_box("accent", Vector3(1.5, 1.05, 0.62), at + Vector3(0, 0.65, 0))
	_box("dark", Vector3(1.54, 0.05, 0.66), at + Vector3(0, 1.20, 0))
	for i in 6:
		_box("steel", Vector3(1.30, 0.022, 0.03), at + Vector3(0, 0.27 + 0.155 * i, -0.325))
		_box("dark", Vector3(1.44, 0.010, 0.01), at + Vector3(0, 0.19 + 0.155 * i, -0.312))
	for s: float in [-1.0, 1.0]:
		_tube("rubber", 0.065, 0.05, at + Vector3(s * 0.6, 0.065, -0.2), Vector3(0, 0, PI * 0.5))


func _shelves(at: Vector3) -> void:
	for s: float in [-1.0, 1.0]:
		for z: float in [-0.25, 0.25]:
			_box("steel", Vector3(0.05, 2.5, 0.05), at + Vector3(s * 1.7, 1.25, z))
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for k in 4:
		var y := 0.35 + 0.68 * k
		_box("steel", Vector3(3.45, 0.04, 0.56), at + Vector3(0, y, 0))
		var x := -1.5
		while x < 1.35:
			var bw := rng.randf_range(0.28, 0.62)
			var bh := rng.randf_range(0.20, 0.46)
			_box(["card", "card", "dark", "blue", "white"][rng.randi() % 5], Vector3(bw, bh, 0.42), at + Vector3(x + bw * 0.5, y + 0.02 + bh * 0.5, 0))
			x += bw + rng.randf_range(0.04, 0.16)


func _tyre(at: Vector3, rot := Vector3.ZERO) -> void:
	var t := TorusMesh.new()
	t.inner_radius = 0.205
	t.outer_radius = 0.312
	t.rings = 28
	t.ring_segments = 10
	var m := _put(t, "rubber", at, rot)
	m.scale = Vector3(1, 1.95, 1)      # a square-ish 205-section tyre
	_tube("steel", 0.20, 0.10, at, rot)


func _tyres() -> void:
	for i in 4:
		_tyre(Vector3(8.9, 0.11 + 0.215 * i, -7.9), Vector3(0, 0.4 * i, 0))
	for i in 3:
		_tyre(Vector3(8.15, 0.11 + 0.215 * i, -8.6), Vector3(0, 0.7 * i, 0))
	for y: float in [1.55, 2.45]:      # wall rack
		_box("steel", Vector3(0.05, 0.05, 3.6), Vector3(HALF.x - 0.55, y - 0.24, 6.6))
		_box("steel", Vector3(0.05, 0.05, 3.6), Vector3(HALF.x - 0.22, y - 0.24, 6.6))
		for i in 6:
			_tyre(Vector3(HALF.x - 0.39, y + 0.08, 5.15 + 0.58 * i * 0.98), Vector3(0, 0, PI * 0.5) if i % 1 == 0 else Vector3.ZERO)


## Two-post lift beyond the bay, arms folded back.
func _lift_posts() -> void:
	for s: float in [-1.0, 1.0]:
		var at := Vector3(-7.7, 0, 1.0 + s * 1.75)
		_box("blue", Vector3(0.36, 3.5, 0.30), at + Vector3(0, 1.75, 0))
		_box("dark", Vector3(0.62, 0.04, 0.56), at + Vector3(0, 0.02, 0))
		_box("accent", Vector3(0.40, 0.34, 0.36), at + Vector3(0, 0.62, 0))
	_box("blue", Vector3(0.30, 0.16, 3.8), Vector3(-7.7, 3.55, 1.0))


func _odds() -> void:
	for i in 3:       # oil drums
		_tube("blue" if i != 1 else "dark", 0.29, 0.88, Vector3(-9.3 + 0.64 * (i % 2), 0.44, -8.2 + 0.62 * i))
		_tube("steel", 0.295, 0.02, Vector3(-9.3 + 0.64 * (i % 2), 0.60, -8.2 + 0.62 * i))
	_tube("accent", 0.085, 0.50, Vector3(-3.55, 0.95, -HALF.z + 0.22))      # extinguisher
	_box("steel", Vector3(0.95, 0.10, 0.34), Vector3(6.4, 0.12, 7.0), Vector3(0, 0.5, 0))   # trolley jack
	_tube("dark", 0.018, 1.0, Vector3(6.85, 0.50, 6.8), Vector3(0, 0.5, -0.75))
	for p: Vector3 in [Vector3(4.6, 0, -8.6), Vector3(5.1, 0, -8.8)]:       # cones
		var c := CylinderMesh.new()
		c.top_radius = 0.02
		c.bottom_radius = 0.13
		c.height = 0.44
		_put(c, "accent", p + Vector3(0, 0.24, 0))
		_box("dark", Vector3(0.32, 0.03, 0.32), p + Vector3(0, 0.015, 0))


# ------------------------------------------------------------------- lights --

func _lights() -> void:
	for x: float in [-4.6, -1.55, 1.55, 4.6]:
		for z: float in [-4.4, 0.0, 4.4]:
			_box("white", Vector3(0.34, 0.06, 2.9), Vector3(x, HALF.y - 0.36, z))
			_box("tube", Vector3(0.20, 0.03, 2.75), Vector3(x, HALF.y - 0.40, z))
	var key := SpotLight3D.new()      # the only shadow: from the lights above the car
	key.position = Vector3(1.6, HALF.y - 0.5, -1.8)
	key.look_at_from_position(key.position, Vector3(0, 0.3, 0), Vector3.FORWARD)
	key.spot_range = 9.0
	key.spot_angle = 62.0
	key.spot_attenuation = 0.7
	key.light_energy = 5.2
	key.light_color = Color(1.0, 0.98, 0.94)
	key.shadow_enabled = true
	key.shadow_blur = 2.4
	key.shadow_bias = 0.03
	add_child(key)
	for l: Array in [[Vector3(-5.5, 3.6, -5.0), 2.4], [Vector3(4.5, 2.4, 6.5), 4.0], [Vector3(-4.5, 2.4, 6.5), 4.0], [Vector3(5.5, 3.6, -5.0), 2.0]]:
		var o := OmniLight3D.new()
		o.position = l[0]
		o.omni_range = 11.0
		o.omni_attenuation = 1.0
		o.light_energy = l[1]
		o.light_color = Color(0.96, 0.98, 1.0)
		add_child(o)
	var probe := ReflectionProbe.new()      # the strip lights show in the paint; drawn once, so it costs nothing after
	probe.size = Vector3(HALF.x * 2.0, HALF.y, HALF.z * 2.0)
	probe.position = Vector3(0, HALF.y * 0.5, 0)
	probe.origin_offset = Vector3(0, -1.0, 0)
	probe.box_projection = true
	probe.interior = true
	probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.cull_mask = 1
	add_child(probe)
