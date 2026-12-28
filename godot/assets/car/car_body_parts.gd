class_name CarBodyParts
extends RefCounted
## Everything on the body that a build can change: cage, hoops, roof, seats, splitter, wing, bonnet, exhaust, plates.
## Positions follow the body skin (Mx5Car.skin_y / _end_z), so parts sit on the panels. Shapes are ours; sizes are
## published where noted, otherwise judged by eye. Display only.

const WING_SPAN := 60.5 * 0.0254       ## APR GTC-200, published
const WING_HEIGHT := 10.0 * 0.0254     ## published, above its mounts

var car: Mx5Car
var k: CarMeshKit


func _init(owner: Mx5Car, kit: CarMeshKit) -> void:
	car = owner
	k = kit


## look: GarageBridge.Look plus colours.
func build(look: Dictionary) -> void:
	var parts: Dictionary = look.get("parts", {})
	var road := bool(look.get("road", false))
	if not road:
		var roofed: bool = parts.get("roof", "") == "chassis.rally_hardtop"
		_cage(1.13 if roofed else 1.22)
		if roofed:
			_fastback()
			_roof_vent()
	else:
		_passenger_seat()
		_plates()
		if parts.get("roof", "") == "rf":
			_fastback()
		else:
			_folded_top()
			if parts.has("roll_bar"):
				_roll_bar()
			else:
				_factory_hoops()
	match String(parts.get("front_splitter", "")):
		"aerodynamics.maxton_lip": _splitter(0.030, 0.128, 0.018, false)
		"aerodynamics.verus_splitter": _splitter(0.085, 0.112, 0.010, true)
	match String(parts.get("rear_wing", "")):
		"aerodynamics.maxton_spoiler": _boot_lip()
		"aerodynamics.apr_gtc200": _wing()
	if parts.has("bonnet"):
		_carbon_bonnet()
	if String(parts.get("engine", "")).contains("turbo"):
		_intercooler()
	_exhaust(String(parts.get("intake_exhaust", "")).contains("roadstersport") or String(parts.get("intake_exhaust", "")).contains("catback"), parts.has("exhaust_tip"))
	CarModParts.new(car, k).build(parts)


# ---------------------------------------------------------------- behind the seats --

## Race cage: main hoop, back stays, diagonal, door bars (tube r 22 mm ASSUMED). top: height of the hoop, lower under a roof.
func _cage(top := 1.22) -> void:
	var hz := 1.02
	var f := Mx5Car.FLOOR_Y
	k.tube(&"cage", _hoop(0.60, top, hz, f), 0.022, 10)
	for sgn: float in [-1.0, 1.0]:
		k.tube(&"cage", PackedVector3Array([Vector3(0.45 * sgn, top - 0.01, hz), Vector3(0.45 * sgn, 0.87, 1.55)]), 0.02, 8)
		k.tube(&"cage", PackedVector3Array([Vector3(0.60 * sgn, 0.52, hz), Vector3(0.62 * sgn, 0.55, 0.35), Vector3(0.63 * sgn, 0.50, -0.25)]), 0.02, 8)
	k.tube(&"cage", PackedVector3Array([Vector3(0.60, 0.30, hz), Vector3(-0.40, top - 0.01, hz)]), 0.02, 8)
	# Harness straps, and the ballast box in the passenger footwell (no passenger seat).
	for sgn: float in [-1.0, 1.0]:
		k.rbox(&"red", Vector3(0.050, 0.56, 0.006), 0.002, Transform3D(Basis.from_euler(Vector3(deg_to_rad(11.0), 0, 0)), Vector3(Mx5Car.SEAT_X + 0.075 * sgn, 0.68, 0.930)), 1)
	k.rbox(&"fascia", Vector3(0.34, 0.16, 0.40), 0.012, Transform3D(Basis.IDENTITY, Vector3(0.36, f + 0.08, 0.55)))


## Hoop of half width w and height h at z, with bent shoulders.
static func _hoop(w: float, h: float, z: float, floor_y: float, r := 0.16) -> PackedVector3Array:
	var p := PackedVector3Array([Vector3(-w, floor_y, z), Vector3(-w, h - r, z)])
	for i in range(1, 7):
		var a := PI * 0.5 * i / 6.0
		p.append(Vector3(-w + r - r * cos(a), h - r + r * sin(a), z))
	var n := p.size()
	for i in n:
		p.append(Vector3(-p[n - 1 - i].x, p[n - 1 - i].y, z))
	return p


## Road roll bar: hoop, stays to the wheel arches, a cross bar and a diagonal, padded over the heads.
func _roll_bar() -> void:
	var hz := 1.075
	k.tube(&"satin", _hoop(0.565, 1.165, hz, 0.42, 0.17), 0.0225, 12)
	k.tube(&"satin", PackedVector3Array([Vector3(-0.565, 0.80, hz), Vector3(0.565, 0.80, hz)]), 0.019, 10)
	k.tube(&"satin", PackedVector3Array([Vector3(0.555, 0.80, hz), Vector3(-0.42, 1.155, hz)]), 0.019, 10)
	for sgn: float in [-1.0, 1.0]:
		var foot := Vector3(0.47 * sgn, 0.0, 1.46)
		foot.y = car.skin_y(foot.x, foot.z) - 0.02
		k.tube(&"satin", PackedVector3Array([Vector3(0.43 * sgn, 1.155, hz), foot]), 0.019, 10)
		k.cylinder(&"satin", 0.045, 0.012, 16, Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), foot + Vector3(0, 0.024, 0)))
	k.tube(&"suede", PackedVector3Array([Vector3(-0.38, 1.165, hz), Vector3(0.38, 1.165, hz)]), 0.034, 12)


## The two small hoops behind the seats of the standard car.
func _factory_hoops() -> void:
	for sgn: float in [-1.0, 1.0]:
		var path := _hoop(0.155, 1.035, 1.085, 0.80, 0.11)
		for i in path.size():
			path[i].x += 0.36 * sgn
		k.tube(&"satin", path, 0.021, 10)
		k.rbox(&"interior", Vector3(0.27, 0.15, 0.022), 0.010, Transform3D(Basis.IDENTITY, Vector3(0.36 * sgn, 0.925, 1.085)))
	k.rbox(&"interior", Vector3(1.20, 0.055, 0.08), 0.024, Transform3D(Basis.IDENTITY, Vector3(0, 0.835, 1.09)))


## Soft top folded down behind the seats: two rounded folds of cloth and the header rail.
func _folded_top() -> void:
	for f: Array in [[0.885, 1.20, 0.052, 0.595], [0.868, 1.31, 0.040, 0.560]]:
		var rows := []
		for i in 21:
			var u := lerpf(-1.0, 1.0, i / 20.0)
			var fall := 1.0 - pow(absf(u), 8.0)
			var row := PackedVector3Array()
			for s in 12:
				var a := TAU * s / 12.0
				row.append(Vector3(u * f[3], f[0] - 0.02 * u * u + sin(a) * f[2] * maxf(fall, 0.15), f[1] - 0.05 * u * u + cos(a) * 0.075 * maxf(fall, 0.3)))
			rows.append(row)
		k.grid(&"cloth", rows, Transform3D.IDENTITY, true)
	k.rbox(&"satin", Vector3(1.10, 0.018, 0.035), 0.008, Transform3D(Basis.IDENTITY, Vector3(0, 0.938, 1.17)))


## Hard fastback roof (RF): roof panel from the screen header, side buttresses down to the boot, rear glass.
func _fastback() -> void:
	var rows := []
	var lining := []
	var glass := []
	for j in 13:                                  # front (header) to rear edge of the roof panel
		var t := j / 12.0
		var row := PackedVector3Array()
		for i in 15:
			var u := lerpf(-1.0, 1.0, i / 14.0)
			var z := lerpf(0.185 + 0.06 * u * u, 1.02, t)
			var hw := lerpf(0.635, 0.585, t)
			row.append(Vector3(u * hw, 1.142 + 0.062 * sin(PI * lerpf(0.0, 0.72, t)) * (1.0 - 0.55 * u * u) - 0.028 * pow(absf(u), 6.0), z))
		rows.append(row)
		var under := row.duplicate()
		for i in under.size():
			under[i].y -= 0.012
		lining.append(under)
	k.grid(&"body", rows)
	k.grid(&"interior", lining)
	k.tube(&"seam", rows[4], 0.003, 5)
	k.tube(&"black", rows[12], 0.010, 6)
	for sgn: float in [-1.0, 1.0]:
		var outer := []
		for j in 15:
			var t := j / 14.0
			var z := lerpf(0.98, 1.72, t)
			var x := lerpf(0.585, 0.53, t) * sgn
			var y0 := car.skin_y(0.70, z) - 0.01
			var y1 := lerpf(1.165, car.skin_y(x, z) + 0.004, pow(t, 1.35))
			outer.append(PackedVector3Array([Vector3(0.70 * sgn, y0, z), Vector3(0.665 * sgn, lerpf(y0, y1, 0.45), z), Vector3(lerpf(x, 0.665 * sgn, 0.35), lerpf(y0, y1, 0.85), z),
				Vector3(x, y1, z), Vector3(x - 0.055 * sgn, y1 - 0.004, z), Vector3(x - 0.075 * sgn, minf(y0, y1) - 0.03, z)]))
		k.grid(&"body", outer)
		k.tube(&"black", PackedVector3Array([Vector3(0.632 * sgn, 1.136, 0.24), Vector3(0.625 * sgn, 1.165, 0.62), Vector3(0.592 * sgn, 1.166, 0.99)]), 0.009, 6)
	for t: float in [0.0, 1.0]:
		var row := PackedVector3Array()
		for i in 9:
			var u := lerpf(-1.0, 1.0, i / 8.0)
			row.append(Vector3(u * 0.50, lerpf(1.185, 0.885, t) - 0.02 * u * u, lerpf(1.03, 1.10, t)))
		glass.append(row)
	k.grid(&"glass", glass)


## Air scoop on the front of the roof: open to the front, closed towards the rear.
func _roof_vent() -> void:
	var rows := []
	for j in 7:
		var t := j / 6.0
		var row := PackedVector3Array()
		var h := 0.050 * (1.0 - t * t) + 0.002
		var hw := lerpf(0.150, 0.120, t)
		var z := lerpf(0.40, 0.68, t)
		var y := 1.142 + 0.062 * sin(PI * 0.72 * (z - 0.21) / 0.81) - 0.004
		for p: Vector2 in [Vector2(-1.0, 0.0), Vector2(-0.94, 0.75), Vector2(-0.80, 1.0), Vector2(0.0, 1.06), Vector2(0.80, 1.0), Vector2(0.94, 0.75), Vector2(1.0, 0.0)]:
			row.append(Vector3(p.x * hw, y + p.y * h, z))
		rows.append(row)
	k.grid(&"body", rows)
	k.cap(&"black", rows[0], Vector3(0, 0, -1), Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.012)))
	k.tube(&"black", rows[0], 0.005, 6)


## Second seat, the driver's seat without harness, mirrored to the passenger side.
func _passenger_seat() -> void:
	var sx := -Mx5Car.SEAT_X
	var sb := Basis.from_euler(Vector3(deg_to_rad(11.0), 0, 0))
	k.rbox(&"seat", Vector3(0.44, 0.10, 0.46), 0.035, Transform3D(Basis.from_euler(Vector3(deg_to_rad(-8.0), 0, 0)), Vector3(sx, 0.27, 0.62)))
	k.rbox(&"seat", Vector3(0.44, 0.86, 0.07), 0.03, Transform3D(sb, Vector3(sx, 0.70, 0.99)))
	k.rbox(&"grip", Vector3(0.24, 0.60, 0.02), 0.009, Transform3D(sb, Vector3(sx, 0.66, 0.948)))
	for sgn: float in [-1.0, 1.0]:
		k.rbox(&"seat", Vector3(0.06, 0.62, 0.20), 0.025, Transform3D(sb, Vector3(sx + 0.21 * sgn, 0.62, 0.92)))
		k.rbox(&"seat", Vector3(0.06, 0.12, 0.44), 0.025, Transform3D(Basis.IDENTITY, Vector3(sx + 0.21 * sgn, 0.34, 0.64)))
		k.rbox(&"seat", Vector3(0.05, 0.17, 0.16), 0.02, Transform3D(sb, Vector3(sx + 0.17 * sgn, 1.03, 0.97)))


## Blank plates (no text, so no real registration): white in front, yellow behind.
func _plates() -> void:
	for f: bool in [true, false]:
		var y := 0.405 if f else 0.455
		car._patch(k, &"black", [Vector2(-0.268, y - 0.060), Vector2(0.268, y - 0.060), Vector2(0.268, y + 0.060), Vector2(-0.268, y + 0.060)], 12, 2, 0.013, f)
		car._patch(k, &"plate_front" if f else &"plate_rear", [Vector2(-0.258, y - 0.050), Vector2(0.258, y - 0.050), Vector2(0.258, y + 0.050), Vector2(-0.258, y + 0.050)], 12, 2, 0.016, f)


# -------------------------------------------------------------------------- aero --

## Plate under the nose that follows the bumper's outline: reach beyond it, height, thickness; rods on the big one.
func _splitter(reach: float, y: float, thick: float, rods: bool) -> void:
	var rows := []
	var edge := PackedVector3Array()
	var n := 32
	for i in n + 1:
		var u := lerpf(-1.0, 1.0, float(i) / n)
		var x := u * 0.80
		var zf := car._end_z(x, 0.30, true)
		var front := zf - reach * (1.0 - 0.55 * pow(absf(u), 4.0))
		var back := -1.56
		var tip := thick * 0.5
		rows.append(PackedVector3Array([Vector3(x, y + tip, front + tip), Vector3(x, y, front), Vector3(x, y - tip, front + tip), Vector3(x, y - tip, back), Vector3(x, y + tip, back)]))
		edge.append(Vector3(x, y, front))
	k.grid(&"carbon", rows, Transform3D.IDENTITY, true)
	k.cap(&"carbon", rows[0], Vector3.LEFT)
	k.cap(&"carbon", rows[n], Vector3.RIGHT)
	# Upright edge closing the gap to the bumper.
	var wall := [PackedVector3Array(), PackedVector3Array()]
	for i in n + 1:
		var x := lerpf(-0.78, 0.78, float(i) / n)
		wall[0].append(Vector3(x, y + thick * 0.4, car._end_z(x, 0.27, true) + 0.004))
		wall[1].append(Vector3(x, 0.245, car._end_z(x, 0.27, true) - 0.004))
	k.grid(&"black", wall)
	for sgn: float in [-1.0, 1.0]:
		if rods:
			var top := Vector3(0.34 * sgn, 0.365, car._end_z(0.34, 0.365, true) - 0.008)
			var foot := Vector3(0.36 * sgn, y + 0.006, car._end_z(0.36, 0.30, true) - reach * 0.72)
			k.tube(&"alu", PackedVector3Array([top, foot]), 0.0045, 8)
			for p: Vector3 in [top, foot]:
				k.cylinder(&"alu", 0.010, 0.012, 10, Transform3D(Basis.IDENTITY, p))
			k.rbox(&"carbon", Vector3(0.007, 0.085, 0.24), 0.003, Transform3D(Basis.IDENTITY, Vector3(0.797 * sgn, y + 0.045, -1.66)))


## Small kick along the rear edge of the boot, in body colour.
func _boot_lip() -> void:
	var rows := []
	for i in 25:
		var u := lerpf(-1.0, 1.0, i / 24.0)
		var x := u * 0.60
		var h := 0.034 * (1.0 - 0.75 * pow(absf(u), 5.0))
		var z1 := 1.845 - 0.05 * u * u
		var z0 := z1 - 0.10
		rows.append(PackedVector3Array([Vector3(x, car.skin_y(x, z0) - 0.002, z0), Vector3(x, car.skin_y(x, z1 - 0.045) + h * 0.45, z1 - 0.045), Vector3(x, car.skin_y(x, z1) + h, z1),
			Vector3(x, car.skin_y(x, z1) + h - 0.006, z1 + 0.006), Vector3(x, car.skin_y(x, z1) - 0.004, z1 - 0.004)]))
	k.grid(&"body", rows)


## Rear wing: cambered section with a small gurney, end plates, two uprights on the boot.
func _wing() -> void:
	var half := WING_SPAN * 0.5
	var zc := 1.80
	var base := car.skin_y(0.36, 1.62)
	var y := base + WING_HEIGHT
	var chord := 0.24
	var section := []                            # (z forward to back, y), upside-down aerofoil
	for i in 13:
		var t := 0.5 - 0.5 * cos(PI * i / 12.0)
		section.append(Vector2(t, 0.030 * sin(PI * t) * -1.0 + 0.055 * sqrt(t) * (1.0 - t)))
	for i in range(11, 0, -1):
		var t := 0.5 - 0.5 * cos(PI * i / 12.0)
		section.append(Vector2(t, 0.030 * sin(PI * t) * -1.0 - 0.055 * sqrt(t) * (1.0 - t)))
	var tilt := Basis(Vector3.RIGHT, deg_to_rad(-7.0))
	var rows := []
	for x: float in [-half, -half * 0.5, 0.0, half * 0.5, half]:
		var row := PackedVector3Array()
		for p: Vector2 in section:
			row.append(Vector3(x, y, zc) + tilt * Vector3(0, p.y * chord, (p.x - 0.5) * chord))
		rows.append(row)
	k.grid(&"carbon", rows, Transform3D.IDENTITY, true)
	k.rbox(&"carbon", Vector3(WING_SPAN - 0.01, 0.011, 0.003), 0.001, Transform3D(tilt, Vector3(0, y, zc) + tilt * Vector3(0, 0.006, chord * 0.5)), 1)
	for sgn: float in [-1.0, 1.0]:
		var plate := []
		for o: Array in [[-0.17, -0.055, 0.045], [-0.11, -0.095, 0.062], [0.08, -0.110, 0.066], [0.15, -0.085, 0.066]]:
			plate.append(PackedVector3Array([Vector3(sgn * (half + 0.003), y + o[1], zc + o[0]), Vector3(sgn * (half + 0.003), y + o[2], zc + o[0]),
				Vector3(sgn * (half + 0.008), y + o[2], zc + o[0]), Vector3(sgn * (half + 0.008), y + o[1], zc + o[0])]))
		k.grid(&"carbon", plate, Transform3D.IDENTITY, true)
		k.cap(&"carbon", plate[0], Vector3.FORWARD)
		k.cap(&"carbon", plate[3], Vector3.BACK)
		# Upright: a blade that leans back, wide foot on the boot, narrow at the wing.
		var x := 0.36 * sgn
		var blade := []
		for j in 7:
			var t := j / 6.0
			var z := lerpf(1.61, zc - 0.005, t * t * (3.0 - 2.0 * t))
			var l := lerpf(0.085, 0.052, t)
			var by := lerpf(base - 0.012, y - 0.004, t)
			blade.append(PackedVector3Array([Vector3(x - 0.004, by, z - l), Vector3(x + 0.004, by, z - l), Vector3(x + 0.004, by, z + l), Vector3(x - 0.004, by, z + l)]))
		k.grid(&"satin", blade, Transform3D.IDENTITY, true)
		k.rbox(&"satin", Vector3(0.055, 0.008, 0.20), 0.003, Transform3D(Basis(Vector3.RIGHT, atan2(car.skin_y(0.36, 1.53) - car.skin_y(0.36, 1.71), 0.18)), Vector3(x, base + 0.004, 1.62)))
		for dz: float in [-0.075, 0.075]:
			for dx: float in [-0.018, 0.018]:
				k.cylinder(&"alu", 0.006, 0.006, 6, Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), Vector3(x + dx, car.skin_y(0.36, 1.62 + dz) + 0.010, 1.62 + dz)))


# ----------------------------------------------------------------------- panels --

## Carbon bonnet laid 3 mm over the painted one, up to its shut lines, with two rows of vents.
func _carbon_bonnet() -> void:
	var rows := []
	for j in 33:
		var t := j / 32.0
		var z := lerpf(-1.735, -0.365, t)
		var hw := lerpf(0.596, 0.656, t)
		var row := PackedVector3Array()
		for i in 21:
			var x := lerpf(-hw, hw, i / 20.0)
			row.append(Vector3(x, car.skin_y(x, z) + 0.0035, z))
		rows.append(row)
	k.grid(&"carbon", rows)
	for sgn: float in [-1.0, 1.0]:
		for i in 5:
			var z := -1.16 + i * 0.075
			var x := (0.30 + i * 0.008) * sgn
			var y := car.skin_y(x, z)
			var slope := atan2(car.skin_y(x, z - 0.04) - car.skin_y(x, z + 0.04), 0.08)
			var b := Basis(Vector3.RIGHT, slope)
			k.rbox(&"under", Vector3(0.20, 0.006, 0.042), 0.002, Transform3D(b, Vector3(x, y + 0.004, z)), 1)
			k.rbox(&"carbon", Vector3(0.21, 0.004, 0.040), 0.0015, Transform3D(b * Basis(Vector3.RIGHT, deg_to_rad(16.0)), Vector3(x, y + 0.013, z - 0.012)), 1)


## Front-mount intercooler behind the mouth: bright core with fins, seen between the slats.
func _intercooler() -> void:
	car._patch(k, &"alu", [Vector2(-0.38, 0.222), Vector2(0.38, 0.222), Vector2(0.35, 0.358), Vector2(-0.35, 0.358)], 18, 4, 0.0085)
	for i in 6:
		var y := 0.232 + i * 0.022
		var hw := 0.375 - (y - 0.222) * 0.22
		car._patch(k, &"under", [Vector2(-hw, y), Vector2(hw, y), Vector2(hw, y + 0.007), Vector2(-hw, y + 0.007)], 18, 1, 0.010)


## Tail pipes: two plain ones, or two larger polished ones for a sports silencer.
func _exhaust(sport: bool, twin_tip := false) -> void:
	for sgn: float in [-1.0, 1.0]:
		if twin_tip and sgn > 0.0:
			_twin_tip()
			continue
		var at := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3((0.24 if sport else 0.22) * sgn, 0.20, Mx5Car.Z_TAIL - 0.03))
		var r := 0.048 if sport else 0.035
		k.lathe(&"lip" if sport else &"alu", PackedVector2Array([Vector2(r - 0.004, 0.06), Vector2(r - 0.004, -0.075), Vector2(r, -0.080), Vector2(r + 0.002, -0.074), Vector2(r, 0.09)]), 24, at)
		k.cylinder(&"under", r - 0.004, 0.01, 20, at)


## Slip-on stainless tip: two staggered outlets from one collar, on the right.
func _twin_tip() -> void:
	var along_z := Basis(Vector3.UP, PI * 0.5)
	for o: Array in [[0.200, 0.012], [0.286, -0.012]]:
		var at := Transform3D(along_z, Vector3(o[0], 0.20, Mx5Car.Z_TAIL - 0.02 + o[1]))
		var r := 0.039
		# The lathe's local x runs towards the car's front: the mouth is at negative x.
		k.lathe(&"lip", PackedVector2Array([Vector2(r - 0.005, 0.04), Vector2(r - 0.005, -0.068), Vector2(r - 0.001, -0.074), Vector2(r + 0.002, -0.068), Vector2(r, 0.07), Vector2(0.024, 0.10)]), 24, at)
		k.cylinder(&"under", r - 0.005, 0.01, 20, at * Transform3D(Basis.IDENTITY, Vector3(-0.01, 0, 0)))
	k.rbox(&"lip", Vector3(0.09, 0.040, 0.05), 0.016, Transform3D(Basis.IDENTITY, Vector3(0.243, 0.20, Mx5Car.Z_TAIL - 0.10)))
