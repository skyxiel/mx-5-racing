class_name CarDecals
extends RefCounted
## Race stickers of the MX-5: number panels on every race car, and the names and marks of the race livery. All our own
## designs; the sponsors are made up. The stickers are real triangles laid onto the skin of car_shell.gd (no textures), so
## they stay sharp from close by and follow every curve. The large colour areas of the livery are in livery.gdshader.

const NUMBER := "42"
const TITLE := "MX-5 RACING"
const STEP := 0.035                          ## longest triangle edge, so stickers bend with the panel
const SLANT := 0.20

const DARK := &"digit"
const WHITE := &"roundel"
const BORDER := &"sticker_border"
const BLUE := &"sticker_blue"
const ORANGE := &"sticker_orange"
const RED := &"sticker_red"
const INK := &"sticker_ink"                  ## names straight on the paint: dark on light paint, white on dark paint

static var _numbers: CarMeshKit
static var _names: CarMeshKit


static func materials(mats: Dictionary) -> void:
	# Stickers are drawn slightly nearer than they are, the upper layers a little more, so neither the paint nor the sticker
	# below shows through where the panel bends.
	for m: Array in [[BORDER, Color(0.95, 0.95, 0.94), 0.996], [DARK, Color(0.03, 0.03, 0.035), 0.995], [BLUE, Color(0.04, 0.28, 0.52), 0.995],
			[RED, Color(0.75, 0.04, 0.03), 0.995], [ORANGE, Color(0.95, 0.42, 0.04), 0.994], [WHITE, Color(0.95, 0.95, 0.94), 0.993], [INK, Color(0.03, 0.03, 0.035), 0.994]]:
		var s := StandardMaterial3D.new()
		s.albedo_color = m[1]
		s.roughness = 0.5
		s.metallic_specular = 0.2                  # matt vinyl: readable against the sun
		s.use_z_clip_scale = true
		s.z_clip_scale = m[2]
		mats[m[0]] = s


## Names stay readable on whatever paint the player picks.
static func set_paint(mats: Dictionary, paint: Color) -> void:
	(mats[INK] as StandardMaterial3D).albedo_color = Color(0.03, 0.03, 0.035) if paint.get_luminance() > 0.30 else Color(0.95, 0.95, 0.94)


## Number panels on both doors, the bonnet and the tail.
static func numbers(mats: Dictionary) -> CarMeshKit:
	if _numbers == null:
		_numbers = CarMeshKit.new()
		var k := _numbers
		for side: float in [-1.0, 1.0]:
			var door := _flank(side, 0.24, 0.525)
			_panel(k, BORDER, door, Rect2(-0.215, -0.175, 0.430, 0.350), 0.030, 0.0030)
			_panel(k, DARK, door, Rect2(-0.205, -0.165, 0.410, 0.330), 0.022, 0.0045)
			_text(k, WHITE, door, NUMBER, 0.215, Vector2(-0.010, -0.032), 0.0060)
		var bonnet := _bonnet(-1.36)
		_panel(k, BORDER, bonnet, Rect2(-0.190, -0.135, 0.380, 0.270), 0.030, 0.0050)
		_panel(k, DARK, bonnet, Rect2(-0.180, -0.125, 0.360, 0.250), 0.022, 0.0060)
		_text(k, WHITE, bonnet, NUMBER, 0.205, Vector2(-0.008, 0.0), 0.0075)
	return _numbers.share(mats)


## Everything else on the race livery.
static func names(mats: Dictionary) -> CarMeshKit:
	if _names == null:
		_names = CarMeshKit.new()
		_names.coarser = false
		var k := _names
		for side: float in [-1.0, 1.0]:
			var door := _flank(side, 0.24, 0.525)             # head of the number panel
			_panel(k, ORANGE, door, Rect2(-0.205, 0.103, 0.410, 0.012), 0.0, 0.0060)
			_text(k, WHITE, door, TITLE, 0.036, Vector2(0.0, 0.139), 0.0060)
			# Front wing behind the wheel, rear wing, sill.
			_text(k, INK, _flank(side, -0.525, 0.700), "QUILLMOOR", 0.052, Vector2.ZERO, 0.004)
			_text(k, ORANGE, _flank(side, -0.525, 0.655), "RACING OILS", 0.026, Vector2.ZERO, 0.004)
			_text(k, WHITE, _flank(side, -0.51, 0.330), "TARNBECK", 0.050, Vector2.ZERO, 0.004)
			_text(k, WHITE, _flank(side, 0.24, 0.200), "PIPKIN ROAST  /  RACE COFFEE", 0.042, Vector2.ZERO, 0.004)
			_text(k, WHITE, _flank(side, 1.66, 0.400), "TARNBECK", 0.046, Vector2.ZERO, 0.004)
			_text(k, INK, _flank(side, -1.66, 0.455), "PIPKIN", 0.044, Vector2.ZERO, 0.004)
			# Class plate and the marshals' marks: fire extinguisher (red E) and battery switch (blue triangle).
			var rear := _flank(side, 0.915, 0.775)
			_panel(k, BLUE, rear, Rect2(-0.045, -0.032, 0.090, 0.064), 0.010, 0.004)
			_text(k, WHITE, rear, "CUP", 0.036, Vector2.ZERO, 0.0055)
			var marks := _flank(side, -0.325, 0.565)
			_poly(k, RED, marks, _disc(0.024), 0.004)
			_text(k, WHITE, marks, "E", 0.032, Vector2.ZERO, 0.0055, false)
			_poly(k, BLUE, _flank(side, -0.395, 0.565), PackedVector2Array([Vector2(-0.030, -0.024), Vector2(0.030, -0.024), Vector2(0, 0.028)]), 0.004)
			_poly(k, ORANGE, _flank(side, -0.395, 0.563), PackedVector2Array([Vector2(-0.004, -0.017), Vector2(0.009, 0.003), Vector2(0.001, 0.002),
				Vector2(0.004, 0.017), Vector2(-0.009, -0.003), Vector2(-0.001, -0.002)]), 0.0055)
			# Bonnet, one name each side of the stripes.
			_text(k, INK, _bonnet(-0.80, 0.395 * side), "TARNBECK" if side < 0.0 else "QUILLMOOR", 0.044, Vector2.ZERO, 0.005)
			_text(k, ORANGE, _bonnet(-0.845, 0.395 * side), "RACE TOOLS" if side < 0.0 else "RACING OILS", 0.022, Vector2.ZERO, 0.005)
		_text(k, INK, _end(0.0, 0.452, true), "QUILLMOOR", 0.060, Vector2.ZERO, 0.004)
		# Tow eye, front and rear.
		for front: bool in [true, false]:
			_poly(k, RED, _end(-0.46 if front else 0.40, 0.435 if front else 0.42, front), PackedVector2Array([Vector2(-0.026, 0.030), Vector2(0.026, 0.030), Vector2(0, -0.026)]), 0.004)
		_text(k, INK, _end(0.0, 0.455, false), TITLE, 0.066, Vector2.ZERO, 0.004)
		# Strip along the top of the windscreen, seen from outside only: the driver looks straight through it.
		_panel(k, BLUE, _screen, Rect2(-0.600, -0.040, 1.200, 0.080), 0.0, 0.0050)
		_panel(k, ORANGE, _screen, Rect2(-0.600, -0.046, 1.200, 0.008), 0.0, 0.0056)
		_text(k, WHITE, _screen, TITLE, 0.056, Vector2(0, 0.002), 0.0065)
	return _names.share(mats)


# -------------------------------------------------------------------- places --
# Each takes a point on the flat sticker (x to the reader's right, y up) to the skin.

## Flank, centred on z, y. The skin is read every 2 cm along the car and drawn straight in between.
static func _flank(side: float, z0: float, y0: float) -> Callable:
	return func(p: Vector2) -> Vector3:
		var z := z0 - p.x * side
		var a := floorf(z / 0.02) * 0.02
		var x := lerpf(CarShell.skin_x(y0 + p.y, a), CarShell.skin_x(y0 + p.y, a + 0.02), (z - a) / 0.02)
		return Vector3(x * side, y0 + p.y, z)


## Bonnet, read by someone standing in front of the car.
static func _bonnet(z0: float, x0 := 0.0) -> Callable:
	return func(p: Vector2) -> Vector3:
		var z := z0 + p.y
		var x := x0 - p.x
		var a := floorf(z / 0.02) * 0.02
		return Vector3(x, lerpf(CarShell.skin_y(x, a), CarShell.skin_y(x, a + 0.02), (z - a) / 0.02), z)


static func _end(x0: float, y0: float, front: bool) -> Callable:
	return func(p: Vector2) -> Vector3:
		var x := x0 + (-p.x if front else p.x)
		return Vector3(x, y0 + p.y, CarShell.end_z(x, y0 + p.y, front))


## Top of the windscreen glass (Mx5Car._build_screen).
static func _screen(p: Vector2) -> Vector3:
	var t := 0.875 + p.y / 0.565
	var u := -p.x / lerpf(0.70, 0.62, t)
	return Vector3(-p.x, lerpf(0.835, 1.130, t), lerpf(-0.305 + 0.075 * u * u, 0.18 + 0.06 * u * u, t))


# ------------------------------------------------------------------- shapes --

static func _disc(r: float) -> PackedVector2Array:
	var o := PackedVector2Array()
	for i in 24:
		o.append(Vector2.from_angle(TAU * i / 24.0) * r)
	return o


static func _panel(k: CarMeshKit, key: StringName, at: Callable, r: Rect2, corner: float, off: float) -> void:
	var o := PackedVector2Array()
	for p in CarMeshKit.rounded_rect(r.size.x * 0.5, r.size.y * 0.5, maxf(corner, 0.0005), 5 if corner > 0.0 else 1):
		o.append(p + r.get_center())
	_poly(k, key, at, o, off)


static func _poly(k: CarMeshKit, key: StringName, at: Callable, o: PackedVector2Array, off: float) -> void:
	_lay(k, key, at, o, Geometry2D.triangulate_polygon(o), off)


static func _text(k: CarMeshKit, key: StringName, at: Callable, what: String, height: float, centre: Vector2, off: float, slant := true) -> void:
	var a := CarMeshKit.text_arrays(what, height * 1.4)             # font size to height of the capitals
	var pts := PackedVector2Array()
	var box := Rect2()
	for v: Vector3 in a[0]:
		var p := Vector2(v.x + (v.y * SLANT if slant else 0.0), v.y)
		box = Rect2(p, Vector2.ZERO) if pts.is_empty() else box.expand(p)
		pts.append(p)
	for i in pts.size():
		pts[i] += centre - box.get_center()
	for bold: float in ([-0.022, 0.022] if height > 0.04 else [0.0]):                              # two copies side by side make the letters heavier
		var copy := pts.duplicate()
		for i in copy.size():
			copy[i].x += bold * height
		_lay(k, key, at, copy, a[2], off)


## Triangles of a flat sticker, split until they are small, bent onto the skin and lifted `off` metres.
static func _lay(k: CarMeshKit, key: StringName, at: Callable, pts: PackedVector2Array, tris: PackedInt32Array, off: float) -> void:
	var p := pts.duplicate()
	var idx := PackedInt32Array()
	var mids := {}
	var todo: Array[Vector3i] = []
	for t in range(0, tris.size(), 3):
		todo.append(Vector3i(tris[t], tris[t + 1], tris[t + 2]))
	while not todo.is_empty():
		var t: Vector3i = todo.pop_back()
		var la := p[t.x].distance_squared_to(p[t.y])
		var lb := p[t.y].distance_squared_to(p[t.z])
		var lc := p[t.z].distance_squared_to(p[t.x])
		var longest := maxf(la, maxf(lb, lc))
		if longest <= STEP * STEP:
			if (p[t.y] - p[t.x]).cross(p[t.z] - p[t.x]) > 0.0:
				idx.append_array([t.x, t.z, t.y])             # clockwise seen from outside: Godot's front
			else:
				idx.append_array([t.x, t.y, t.z])
			continue
		if longest == lb:
			t = Vector3i(t.y, t.z, t.x)
		elif longest == lc:
			t = Vector3i(t.z, t.x, t.y)
		var edge := Vector2i(mini(t.x, t.y), maxi(t.x, t.y))
		if not mids.has(edge):
			mids[edge] = p.size()
			p.append((p[t.x] + p[t.y]) * 0.5)
		todo.append(Vector3i(t.x, mids[edge], t.z))
		todo.append(Vector3i(mids[edge], t.y, t.z))
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	const E := 0.006
	for q in p:
		var n := ((at.call(q + Vector2(E, 0)) - at.call(q - Vector2(E, 0))) as Vector3).cross(at.call(q + Vector2(0, E)) - at.call(q - Vector2(0, E))).normalized()
		verts.append((at.call(q) as Vector3) + n * off)
		normals.append(n)
	k.add_tris(key, verts, normals, idx)
