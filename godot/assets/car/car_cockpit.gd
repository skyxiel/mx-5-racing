extends RefCounted
## Cockpit of the procedural MX-5, in two trims that share the dash's shape: the road car (three dials, leather, screen,
## climate controls, door trims in body colour) and the race car (display, switch panel, carbon, suede wheel). Built by
## Mx5Car, whose frame it uses (X right, Y up, -Z forward). Every size here is ASSUMED (visual only).
##
## Sight lines from the driver's eye (y 1.02, z 0.84) fix the layout. Measured below the horizontal: bonnet and scuttle
## down to 9.5 deg, then the instruments (10 to 17 deg) inside the upper half of the steering wheel, then the hub at
## 20 deg. Only the road car's centre screen stands a little above that, to the right of the road ahead.

const SEAT_X := -0.36
const FLOOR_Y := 0.20
const DASH_HALF_WIDTH := 0.632
const RIM_R := 0.175                          ## 350 mm wheel (free choice)
const SCREEN := Vector2(0.250, 0.085)
const TO_Z := Basis(Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(-1, 0, 0))   ## lathe axis X -> +Z
const TILT := deg_to_rad(-13.0)               ## instruments lean towards the eye
const SWEEP := deg_to_rad(250.0)
const TACH_TOP := 8000.0                      ## end of the scale [rpm]
const TACH_R := 0.0435
const SPEEDO_R := 0.037
const SPEEDO_X := 0.092

static var _kits := {}                        ## name -> CarMeshKit, shared by every car

var rev_limit_rpm := 7500.0                   ## overwritten from the sim
var tri_count := 0
var seat: MeshInstance3D                      ## the standard driver's seat (road car)

var _mats := {}
var _road := false
var _trims: Array[Array] = [[], []]           ## nodes of the race trim, nodes of the road trim
var _wheel: Node3D
var _screen_mat: ShaderMaterial
var _gear: Label3D
var _speed: Label3D
var _unit: Label3D
var _rpm: Label3D
var _road_gear: Label3D
var _tach: Node3D
var _speedo: Node3D
var _scales: Array[MeshInstance3D] = []       ## speedometer figures: km/h, mph


func build(car: Node3D, mats: Dictionary) -> void:
	_mats = mats
	_add(car, "Interior", _common)
	_trims[0].append(_add(car, "RaceTrim", _race_trim))
	_trims[1].append(_add(car, "RoadTrim", _road_trim))
	seat = _add(car, "Seat", func(k: CarMeshKit) -> void: CarSeat.build(k, SEAT_X))
	_display(car)
	_dials(car)
	_steering(car)


## Shows the road or the race trim, or neither while another car is shown (the seat is Mx5Car's choice: a fitted bucket seat replaces it).
func set_trim(road: bool, shown: bool) -> void:
	_road = road
	for t in 2:
		for n: Node3D in _trims[t]:
			n.visible = shown and (t == 1) == road


func apply(s: VehicleState, wheel_angle: float) -> void:
	_wheel.rotation.z = wheel_angle
	var gear := "R" if s.gear < 0 else ("N" if s.gear == 0 else str(s.gear))
	var mph := _wants_mph()
	var shown := s.speed * (1.0 / 0.44704 if mph else 3.6)
	if _road:
		_road_gear.text = gear
		_tach.rotation.z = _angle(s.engine_rpm / TACH_TOP)
		_speedo.rotation.z = _angle(absf(shown) / _top_speed(mph))
		_scales[0].visible = not mph
		_scales[1].visible = mph
		return
	_gear.text = gear
	_speed.text = str(roundi(shown))
	_unit.text = "mph" if mph else "km/h"
	_rpm.text = str(roundi(s.engine_rpm / 10.0) * 10)
	_screen_mat.set_shader_parameter(&"revs", s.engine_rpm / rev_limit_rpm)


## The player's setting (same source as the HUD).
## The node that turns with the steering.
func wheel_node() -> Node3D:
	return _wheel


func _wants_mph() -> bool:
	var game := _wheel.get_node_or_null(^"/root/Game")
	var settings: Variant = game.get(&"settings") if game != null else null
	return settings != null and settings.mph()


static func _top_speed(mph: bool) -> float:
	return 160.0 if mph else 260.0


static func _angle(share: float) -> float:
	return SWEEP * 0.5 - SWEEP * clampf(share, 0.0, 1.02)


## One mesh node; its triangles are made by `make` for the first car only.
func _add(parent: Node3D, node_name: String, make: Callable) -> MeshInstance3D:
	if not _kits.has(node_name):
		var fresh := CarMeshKit.new()
		make.call(fresh)
		_kits[node_name] = fresh
	var k: CarMeshKit = (_kits[node_name] as CarMeshKit).share(_mats)
	var mi := k.node(node_name)
	parent.add_child(mi)
	tri_count += k.triangle_count()
	return mi


# --------------------------------------------------------------------- both cars --

func _common(k: CarMeshKit) -> void:
	_dash(k)
	_binnacle(k)
	_pedals(k)
	# Tunnel, and the carpeted sides of the footwells.
	k.rbox(&"carpet", Vector3(0.26, 0.24, 0.98), 0.035, Transform3D(Basis.IDENTITY, Vector3(0, FLOOR_Y + 0.11, 0.42)), 3)
	k.rbox(&"carpet", Vector3(1.24, 0.012, 1.02), 0.004, Transform3D(Basis.IDENTITY, Vector3(0, FLOOR_Y + 0.004, 0.24)), 1)
	k.grid(&"carpet", [PackedVector3Array([Vector3(-0.62, FLOOR_Y, -0.16), Vector3(0.62, FLOOR_Y, -0.16)]), PackedVector3Array([Vector3(-0.62, 0.56, -0.285), Vector3(0.62, 0.56, -0.285)])])
	# Interior mirror under the header, above the horizon from the driver's eye.
	var m := Transform3D(Basis.from_euler(Vector3(0.05, -0.30, 0)), Vector3(0, 1.082, 0.215))
	var o := CarMeshKit.rounded_rect(0.108, 0.029, 0.024, 4)
	k.grid(&"black", [CarMeshKit.ring_at(o, -0.022, 0.62), CarMeshKit.ring_at(o, -0.014, 0.90), CarMeshKit.ring_at(o, 0.0, 1.0), CarMeshKit.ring_at(o, 0.010, 1.0), CarMeshKit.ring_at(o, 0.010, 0.94)], m, true)
	k.cap(&"black", CarMeshKit.ring_at(o, -0.022, 0.62), Vector3(0, 0, -1), m)
	k.cap(&"mirror", CarMeshKit.ring_at(o, 0.0095, 0.95), Vector3(0, 0, 1), m)
	k.tube(&"black", PackedVector3Array([Vector3(0, 1.13, 0.185), Vector3(0, 1.085, 0.200)]), 0.008, 8)


## Lofted across the car from (z, y) profiles: soft top pad, stitched knee roll and the fascia below it. The rear edge
## curves back to meet the doors.
func _dash(k: CarMeshKit) -> void:
	var strips := {
		&"dash": [Vector2(-0.300, 0.798), Vector2(-0.20, 0.806), Vector2(-0.08, 0.804), Vector2(0.01, 0.796),
			Vector2(0.048, 0.784), Vector2(0.062, 0.770), Vector2(0.060, 0.756), Vector2(0.048, 0.748)],
		&"roll": [Vector2(0.048, 0.748), Vector2(0.064, 0.746), Vector2(0.080, 0.736), Vector2(0.085, 0.720), Vector2(0.078, 0.704), Vector2(0.058, 0.698)],
		&"fascia": [Vector2(0.058, 0.698), Vector2(0.056, 0.66), Vector2(0.045, 0.60), Vector2(0.020, 0.565), Vector2(-0.04, 0.55), Vector2(-0.20, 0.55)],
	}
	for key: StringName in strips:
		var rows := []
		for i in 25:
			var u := lerpf(-1.0, 1.0, i / 24.0)
			var row := PackedVector3Array()
			for p: Vector2 in strips[key]:
				row.append(_on_dash(u, p.x, p.y))
			rows.append(row)
		k.grid(key, rows)
	k.rbox(&"seam", Vector3(0.285, 0.0025, 0.004), 0.001, Transform3D(Basis.IDENTITY, Vector3(0.36, 0.690, 0.0605)), 1)      # glovebox joint
	k.rbox(&"seam", Vector3(0.0025, 0.090, 0.004), 0.001, Transform3D(Basis.IDENTITY, Vector3(0.217, 0.645, 0.0555)), 1)
	k.rbox(&"satin", Vector3(0.055, 0.018, 0.010), 0.004, Transform3D(Basis.IDENTITY, Vector3(0.36, 0.668, 0.062)))


static func _on_dash(u: float, z: float, y: float) -> Vector3:
	var back := smoothstep(-0.30, 0.05, z)       # the scuttle edge stays put
	return Vector3(u * DASH_HALF_WIDTH, y, z + back * 0.045 * pow(absf(u), 4.0))


## Round vent facing the seats: ring, dark well, vanes and a centre knob.
func _vent(k: CarMeshKit, at: Vector3, r: float, ring: StringName) -> void:
	var xf := Transform3D(TO_Z, at)
	k.lathe(ring, PackedVector2Array([Vector2(r + 0.007, -0.02), Vector2(r + 0.007, 0.004), Vector2(r + 0.004, 0.009),
		Vector2(r, 0.009), Vector2(r - 0.004, 0.003), Vector2(r - 0.005, -0.008)]), 32, xf)
	k.lathe(&"black", PackedVector2Array([Vector2(r - 0.004, -0.008), Vector2(0.0, -0.012)]), 24, xf)
	for v: float in [-0.60, -0.30, 0.0, 0.30, 0.60]:
		var half := sqrt(1.0 - v * v) * (r - 0.005)
		k.box(&"satin", Vector3(half * 2.0, 0.0022, 0.012), Transform3D(Basis.from_euler(Vector3(0.35, 0, 0)), at + Vector3(0, v * r, -0.003)))
	k.box(&"satin", Vector3(0.004, r * 1.7, 0.004), Transform3D(Basis.IDENTITY, at + Vector3(0, 0, 0.002)))
	k.cylinder(ring, 0.006, 0.010, 14, Transform3D(TO_Z, at + Vector3(0, 0, 0.004)))


func _vents(k: CarMeshKit, outer: StringName, inner: StringName) -> void:
	_vent(k, Vector3(-0.565, 0.650, 0.092), 0.038, outer)
	_vent(k, Vector3(0.565, 0.650, 0.092), 0.038, outer)
	_vent(k, Vector3(-0.058, 0.652, 0.064), 0.034, inner)
	_vent(k, Vector3(0.058, 0.652, 0.064), 0.034, inner)


## Hooded pod behind the wheel; the instruments sit recessed in its mouth.
func _binnacle(k: CarMeshKit) -> void:
	var outer := []
	for r: Array in [[-0.17, 0.60, 0.800], [-0.13, 0.80, 0.836], [-0.08, 0.92, 0.864], [-0.02, 0.98, 0.880], [0.04, 1.0, 0.886], [0.088, 1.0, 0.885]]:
		outer.append(_arch_ring(0.158 * r[1], r[2], r[0]))
	k.grid(&"dash", outer)
	k.grid(&"fascia", [outer[5], _arch_ring(0.157, 0.8840, 0.094), _arch_ring(0.151, 0.8800, 0.095), _arch_ring(0.146, 0.8765, 0.088), _arch_ring(0.142, 0.875, 0.050)])
	# Lower lip closing the pod under the instruments.
	k.rbox(&"dash", Vector3(0.312, 0.020, 0.050), 0.009, Transform3D(Basis.IDENTITY, Vector3(SEAT_X, 0.774, 0.064)))
	k.rbox(&"gloss", Vector3(0.285, 0.104, 0.012), 0.005, Transform3D(Basis.from_euler(Vector3(TILT, 0, 0)), Vector3(SEAT_X, 0.8300, 0.0520)))


## Half outline of the pod: straight sides, rounded shoulders, gently crowned top at y_top.
func _arch_ring(hw: float, y_top: float, z: float) -> PackedVector3Array:
	var o := PackedVector3Array()
	var y0 := 0.775
	var r := minf(0.060, (y_top - y0) * 0.9)
	o.append(Vector3(SEAT_X + hw, y0, z))
	for s in 8:
		var a := PI * 0.5 * s / 7.0
		o.append(Vector3(SEAT_X + hw - r + r * cos(a), y_top - 0.004 - r + r * sin(a), z))
	o.append(Vector3(SEAT_X, y_top, z))
	for s in 8:
		var a := PI * 0.5 * (1.0 + s / 7.0)
		o.append(Vector3(SEAT_X - hw + r + r * cos(a), y_top - 0.004 - r + r * sin(a), z))
	o.append(Vector3(SEAT_X - hw, y0, z))
	return o


## Clutch, brake, throttle and a footrest.
func _pedals(k: CarMeshKit) -> void:
	for p: Array in [[-0.48, 0.0, 0.075], [-0.37, 0.0, 0.075], [-0.27, -0.02, 0.15]]:
		var xf := Transform3D(Basis.from_euler(Vector3(deg_to_rad(-25.0), 0, 0)), Vector3(p[0], 0.30, -0.12 + p[1]))
		k.rbox(&"alu", Vector3(0.062 if p[2] < 0.1 else 0.050, p[2], 0.010), 0.004, xf)
		for i in 4:
			k.rbox(&"black", Vector3(0.044 if p[2] < 0.1 else 0.034, 0.007, 0.005), 0.002, xf * Transform3D(Basis.IDENTITY, Vector3(0, (i - 1.5) * p[2] * 0.21, 0.006)), 1)
		k.tube(&"satin", PackedVector3Array([Vector3(p[0], 0.32, -0.13 + p[1]), Vector3(p[0], 0.42, -0.17), Vector3(p[0], 0.56, -0.16)]), 0.008, 6)
	k.rbox(&"black", Vector3(0.075, 0.18, 0.010), 0.004, Transform3D(Basis.from_euler(Vector3(deg_to_rad(-35.0), 0, 0)), Vector3(-0.565, 0.30, -0.12)))


# ---------------------------------------------------------------------- road car --

func _road_trim(k: CarMeshKit) -> void:
	_vents(k, &"body", &"alu")
	var line := PackedVector3Array()             # stitching along the knee roll
	for i in 49:
		line.append(_on_dash(lerpf(-0.985, 0.985, i / 48.0), 0.0655, 0.7465))
	CarSeat.stitch(k, line)
	_dial_faces(k)
	_centre_screen(k)
	_climate(k)
	_console(k)
	for sgn: float in [-1.0, 1.0]:
		_road_door(k, sgn)


## Printed faces of the three instruments; the needles and speed figures are nodes of their own.
func _dial_faces(k: CarMeshKit) -> void:
	var at := _cluster()
	for d: Array in [[0.0, TACH_R], [SPEEDO_X, SPEEDO_R], [-SPEEDO_X, SPEEDO_R]]:
		var c := at * Transform3D(TO_Z, Vector3(d[0], 0, 0))
		k.cylinder(&"gauge", d[1], 0.002, 40, c)
		k.lathe(&"lip" if d[0] == 0.0 else &"alu", PackedVector2Array([Vector2(d[1] + 0.0035, -0.002), Vector2(d[1] + 0.0030, 0.005), Vector2(d[1] + 0.0010, 0.006), Vector2(d[1] - 0.0010, 0.001)]), 48, c)
	for n in 33:                                 # rev counter: a mark each 250, a figure each 1000
		var share := n / 32.0
		_mark(k, at, 0.0, TACH_R, share, n % 4 == 0, &"red" if n >= 28 else &"dial")
		if n % 4 == 0:
			_figure(k, at, 0.0, TACH_R * 0.70, share, str(n / 4), 0.0135)
	k.text(&"dial", "x1000 r/min", 0.0062, at * Transform3D(Basis.IDENTITY, Vector3(0, -0.020, 0.0016)))
	for n in 27:
		_mark(k, at, SPEEDO_X, SPEEDO_R, n / 26.0, n % 2 == 0, &"dial")
	# Left: the information display, with a fuel bar that stays full (there is a real gauge on the HUD).
	for i in 8:
		k.box(&"dial", Vector3(0.0045, 0.0030, 0.0006), at * Transform3D(Basis.IDENTITY, Vector3(-SPEEDO_X - 0.0195 + i * 0.0056, -0.0205, 0.0016)))
	k.text(&"dial", "GEAR", 0.0060, at * Transform3D(Basis.IDENTITY, Vector3(-SPEEDO_X, 0.0200, 0.0016)))


static func _cluster() -> Transform3D:
	return Transform3D(Basis.from_euler(Vector3(TILT, 0, 0)), Vector3(SEAT_X, 0.8310, 0.0600))


func _mark(k: CarMeshKit, at: Transform3D, x: float, r: float, share: float, major: bool, key: StringName) -> void:
	var l := 0.0075 if major else 0.0040
	k.box(key, Vector3(0.0014 if major else 0.0008, l, 0.0004), at * Transform3D(Basis(Vector3.BACK, _angle(share)), Vector3(x, 0, 0.0014)) * Transform3D(Basis.IDENTITY, Vector3(0, r - 0.003 - l * 0.5, 0)))


func _figure(k: CarMeshKit, at: Transform3D, x: float, r: float, share: float, what: String, height: float) -> void:
	k.text(&"dial", what, height, at * Transform3D(Basis.IDENTITY, Vector3(x, 0, 0.0016) + Basis(Vector3.BACK, _angle(share)) * Vector3(0, r, 0)))


## Free-standing screen on the middle of the dash. Shows a menu of five round icons, nothing that works.
func _centre_screen(k: CarMeshKit) -> void:
	var xf := Transform3D(Basis.from_euler(Vector3(deg_to_rad(-10.0), 0, 0)), Vector3(0, 0.842, -0.012))
	k.rbox(&"gloss", Vector3(0.196, 0.100, 0.011), 0.005, xf, 3)
	k.rbox(&"dash", Vector3(0.12, 0.05, 0.05), 0.015, Transform3D(Basis.IDENTITY, Vector3(0, 0.806, -0.035)))
	k.rbox(&"screen", Vector3(0.176, 0.082, 0.001), 0.0004, xf * Transform3D(Basis.IDENTITY, Vector3(0, 0.002, 0.0056)), 1)
	for i in 5:
		var a := (i - 2) * 0.034
		var big := i == 2
		var c := xf * Transform3D(TO_Z, Vector3(a, -0.004 - 0.00016 * absf(i - 2) * 30.0, 0.0066))
		k.lathe(&"accent_lit" if big else &"dial", PackedVector2Array([Vector2(0.0145 if big else 0.0110, 0.0), Vector2(0.0130 if big else 0.0100, 0.0)]), 24, c)
		k.cylinder(&"dial", 0.0035, 0.0002, 12, c)
	k.text(&"dial", "12:00", 0.0100, xf * Transform3D(Basis.IDENTITY, Vector3(0.068, 0.034, 0.0066)))


## Three climate dials under the vents, with the hazard switch above them.
func _climate(k: CarMeshKit) -> void:
	var xf := Transform3D(Basis.from_euler(Vector3(deg_to_rad(-14.0), 0, 0)), Vector3(0, 0.506, 0.075))
	k.rbox(&"fascia", Vector3(0.262, 0.185, 0.07), 0.016, xf, 3)
	k.rbox(&"gloss", Vector3(0.232, 0.078, 0.006), 0.003, xf * Transform3D(Basis.IDENTITY, Vector3(0, 0.014, 0.0345)))
	for x: float in [-0.076, 0.0, 0.076]:
		var c := xf * Transform3D(TO_Z, Vector3(x, 0.014, 0.0375))
		k.lathe(&"alu", PackedVector2Array([Vector2(0.0300, 0.0), Vector2(0.0300, 0.004), Vector2(0.0270, 0.006), Vector2(0.0260, 0.002)]), 32, c)
		k.lathe(&"satin", PackedVector2Array([Vector2(0.0225, 0.0), Vector2(0.0215, 0.016), Vector2(0.0195, 0.019), Vector2(0.0, 0.019)]), 28, c)
		k.box(&"dial", Vector3(0.0018, 0.0090, 0.0006), xf * Transform3D(Basis(Vector3.BACK, x * 9.0), Vector3(x, 0.014, 0.0568)) * Transform3D(Basis.IDENTITY, Vector3(0, 0.0125, 0)))
	k.rbox(&"satin", Vector3(0.034, 0.015, 0.008), 0.003, xf * Transform3D(Basis.IDENTITY, Vector3(0, 0.070, 0.036)))
	k.tube(&"red", PackedVector3Array([Vector3(-0.005, 0.0665, 0.0405), Vector3(0.005, 0.0665, 0.0405), Vector3(0.0, 0.0745, 0.0405), Vector3(-0.005, 0.0665, 0.0405)]), 0.0008, 4, xf)
	for i in 4:
		k.rbox(&"satin", Vector3(0.040, 0.013, 0.006), 0.002, xf * Transform3D(Basis.IDENTITY, Vector3(-0.072 + i * 0.048, -0.050, 0.036)))
		k.box(&"dial", Vector3(0.012, 0.0014, 0.0004), xf * Transform3D(Basis.IDENTITY, Vector3(-0.072 + i * 0.048, -0.050, 0.0394)))


## Leather-topped console: gear lever in its gaiter, control knob, handbrake, cup holder and armrest.
func _console(k: CarMeshKit) -> void:
	const Y := FLOOR_Y + 0.230
	var o := CarMeshKit.rounded_rect(0.092, 0.250, 0.050, 4)
	var flat := Transform3D(Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP), Vector3(0, Y, 0.385))
	k.grid(&"leather", [CarMeshKit.ring_at(o, -0.03, 1.10), CarMeshKit.ring_at(o, 0.000, 1.08), CarMeshKit.ring_at(o, 0.010, 1.02), CarMeshKit.ring_at(o, 0.012, 0.96)], flat, true)
	k.cap(&"satin", CarMeshKit.ring_at(o, 0.011, 0.97), Vector3(0, 0, 1), flat)
	# Gaiter: folds that narrow up to the lever; a bright collar and a round knob.
	var folds := []
	for r: Array in [[0.050, 0.010], [0.047, 0.022], [0.038, 0.034], [0.036, 0.042], [0.026, 0.054], [0.025, 0.062], [0.014, 0.078], [0.012, 0.086]]:
		var ring := PackedVector3Array()
		for i in 20:
			var a := TAU * i / 20.0
			var wave := 1.0 + 0.05 * cos(a * 5.0)
			ring.append(Vector3(cos(a) * float(r[0]) * wave, Y + float(r[1]), 0.300 + sin(a) * float(r[0]) * wave * 1.1 + float(r[1]) * 0.10))
		folds.append(ring)
	k.grid(&"leather", folds, Transform3D.IDENTITY, true)
	k.lathe(&"alu", PackedVector2Array([Vector2(0.060, 0.008), Vector2(0.060, 0.013), Vector2(0.054, 0.016), Vector2(0.050, 0.012)]), 32, Transform3D(Basis(Vector3.UP, Vector3.RIGHT, Vector3.FORWARD), Vector3(0, Y, 0.300)))
	k.tube(&"alu", PackedVector3Array([Vector3(0, Y + 0.080, 0.308), Vector3(0, Y + 0.150, 0.316)]), 0.0070, 12)
	var knob := Transform3D(Basis(Vector3.UP, Vector3.RIGHT, Vector3.FORWARD), Vector3(0, Y + 0.166, 0.318))
	k.lathe(&"leather", PackedVector2Array([Vector2(0.010, -0.026), Vector2(0.019, -0.018), Vector2(0.0255, -0.003), Vector2(0.0245, 0.011), Vector2(0.017, 0.020)]), 24, knob)
	k.lathe(&"alu", PackedVector2Array([Vector2(0.017, 0.020), Vector2(0.015, 0.0225), Vector2(0.0, 0.023)]), 24, knob)
	k.text(&"dial", "H", 0.014, Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, Y + 0.1895, 0.318)))
	# Control knob and its two buttons.
	k.lathe(&"satin", PackedVector2Array([Vector2(0.024, 0.0), Vector2(0.024, 0.020), Vector2(0.021, 0.023), Vector2(0.0, 0.023)]), 28, Transform3D(Basis(Vector3.UP, Vector3.RIGHT, Vector3.FORWARD), Vector3(0, Y + 0.010, 0.425)))
	k.lathe(&"alu", PackedVector2Array([Vector2(0.0255, 0.004), Vector2(0.0255, 0.010), Vector2(0.0235, 0.010)]), 28, Transform3D(Basis(Vector3.UP, Vector3.RIGHT, Vector3.FORWARD), Vector3(0, Y + 0.010, 0.425)))
	# Handbrake beside the lever, on the passenger's side.
	k.tube(&"leather", PackedVector3Array([Vector3(0.068, Y + 0.012, 0.545), Vector3(0.068, Y + 0.030, 0.47), Vector3(0.068, Y + 0.058, 0.375), Vector3(0.068, Y + 0.064, 0.345)]), 0.0135, 12)
	k.cylinder(&"alu", 0.0075, 0.014, 12, Transform3D(TO_Z, Vector3(0.068, Y + 0.0645, 0.340)))
	k.rbox(&"leather", Vector3(0.150, 0.045, 0.250), 0.020, Transform3D(Basis.IDENTITY, Vector3(0, Y + 0.018, 0.755)), 3)
	for sgn: float in [-1.0, 1.0]:
		CarSeat.stitch(k, PackedVector3Array([Vector3(0.060 * sgn, Y + 0.0415, 0.645), Vector3(0.060 * sgn, Y + 0.0415, 0.865)]))


## Door trim: upper edge in body colour, padded card, armrest, handle, speaker.
func _road_door(k: CarMeshKit, sgn: float) -> void:
	var m := Transform3D(Basis.from_scale(Vector3(sgn, 1, 1)), Vector3.ZERO)
	var top := []
	var card := []
	for i in 13:
		var z := lerpf(-0.02, 0.80, i / 12.0)
		var y := CarShell.skin_y(0.655, z)
		top.append(PackedVector3Array([Vector3(0.652, y + 0.001, z), Vector3(0.634, y + 0.003, z), Vector3(0.614, y - 0.010, z), Vector3(0.606, y - 0.040, z), Vector3(0.608, y - 0.085, z)]))
		card.append(PackedVector3Array([Vector3(0.604, y - 0.082, z), Vector3(0.596, y - 0.110, z), Vector3(0.598, y - 0.200, z), Vector3(0.604, y - 0.260, z), Vector3(0.606, 0.300, z)]))
	k.grid(&"body", top, m)
	k.grid(&"doorcard", card, m)
	k.tube(&"alu", PackedVector3Array([Vector3(0.603, 0.752, -0.02), Vector3(0.603, 0.758, 0.40), Vector3(0.603, 0.778, 0.80)]), 0.0035, 6, m)
	# Armrest that rises into a pull at its front.
	k.sweep(&"leather", PackedVector3Array([Vector3(0.590, 0.655, 0.03), Vector3(0.578, 0.640, 0.10), Vector3(0.572, 0.600, 0.22), Vector3(0.572, 0.585, 0.36), Vector3(0.574, 0.585, 0.60), Vector3(0.592, 0.590, 0.72)]),
		CarMeshKit.rounded_rect(0.030, 0.021, 0.016, 3), Vector3.UP, m)
	CarSeat.stitch(k, PackedVector3Array([m * Vector3(0.552, 0.6045, 0.26), m * Vector3(0.552, 0.6045, 0.62)]))
	k.rbox(&"satin", Vector3(0.010, 0.040, 0.110), 0.004, m * Transform3D(Basis.IDENTITY, Vector3(0.596, 0.690, 0.115)))
	k.rbox(&"alu", Vector3(0.012, 0.014, 0.080), 0.005, m * Transform3D(Basis.IDENTITY, Vector3(0.588, 0.692, 0.120)))
	k.rbox(&"satin", Vector3(0.034, 0.006, 0.085), 0.002, m * Transform3D(Basis.IDENTITY, Vector3(0.572, 0.607, 0.300)))
	var speaker := m * Transform3D(Basis.IDENTITY, Vector3(0.602, 0.410, 0.105))
	k.lathe(&"satin", PackedVector2Array([Vector2(0.074, 0.004), Vector2(0.074, -0.006), Vector2(0.066, -0.008), Vector2(0.0, -0.003)]), 32, speaker)
	k.rbox(&"interior", Vector3(0.035, 0.10, 0.36), 0.012, m * Transform3D(Basis.IDENTITY, Vector3(0.592, 0.355, 0.40)))


func _dials(car: Node3D) -> void:
	var root := Node3D.new()
	root.name = "Dials"
	root.transform = _cluster()
	car.add_child(root)
	_trims[1].append(root)
	for mph: bool in [false, true]:
		_scales.append(_add(root, "SpeedMph" if mph else "SpeedKmh", func(k: CarMeshKit) -> void:
			var top := _top_speed(mph)
			var step := 20.0 if mph else 40.0
			var v := 0.0
			while v <= top:
				_figure(k, Transform3D.IDENTITY, SPEEDO_X, SPEEDO_R * 0.66, v / top, str(int(v)), 0.0088)
				v += step
			k.text(&"dial", "mph" if mph else "km/h", 0.0062, Transform3D(Basis.IDENTITY, Vector3(SPEEDO_X, -0.017, 0.0016)))))
	_scales[1].visible = false
	var made: Array[Node3D] = []
	for d: Array in [[0.0, TACH_R, "Tach"], [SPEEDO_X, SPEEDO_R, "Speedo"]]:
		var pivot := Node3D.new()
		pivot.position = Vector3(d[0], 0, 0.0030)
		pivot.rotation.z = _angle(0.0)
		root.add_child(pivot)
		var r: float = d[1]
		_add(pivot, String(d[2]), func(k: CarMeshKit) -> void:
			k.box(&"needle", Vector3(0.0018, r * 0.98, 0.0008), Transform3D(Basis.IDENTITY, Vector3(0, r * 0.37, 0)))
			k.cylinder(&"satin", 0.0065, 0.004, 16, Transform3D(TO_Z, Vector3.ZERO)))
		made.append(pivot)
	_tach = made[0]
	_speedo = made[1]
	_road_gear = _label(root, Vector2(-SPEEDO_X, 0.0), 0.034, Color(0.95, 0.97, 1.0))
	_road_gear.text = "N"


# ---------------------------------------------------------------------- race car --

func _race_trim(k: CarMeshKit) -> void:
	_vents(k, &"satin", &"satin")
	_switches(k)
	for sgn: float in [-1.0, 1.0]:
		_race_door(k, sgn)
	# Fire extinguisher across the passenger's footwell, on its bracket.
	var lie := Transform3D(Basis.IDENTITY, Vector3(0.36, 0.285, 0.180))
	k.lathe(&"red", PackedVector2Array([Vector2(0.0, -0.170), Vector2(0.040, -0.164), Vector2(0.056, -0.146), Vector2(0.056, 0.128), Vector2(0.042, 0.150), Vector2(0.018, 0.158)]), 28, lie)
	k.cylinder(&"alu", 0.018, 0.045, 14, lie * Transform3D(Basis.IDENTITY, Vector3(0.178, 0, 0)))
	for x: float in [-0.09, 0.08]:
		k.lathe(&"satin", PackedVector2Array([Vector2(0.0580, x - 0.010), Vector2(0.0580, x + 0.010)]), 28, lie)
	k.rbox(&"satin", Vector3(0.30, 0.012, 0.09), 0.004, Transform3D(Basis.IDENTITY, Vector3(0.36, 0.222, 0.180)))


## Carbon switch panel in the middle, guarded main switch, and the sequential gear lever.
func _switches(k: CarMeshKit) -> void:
	var xf := Transform3D(Basis.from_euler(Vector3(deg_to_rad(-14.0), 0, 0)), Vector3(0, 0.506, 0.080))
	k.rbox(&"fascia", Vector3(0.27, 0.19, 0.07), 0.012, xf)
	k.rbox(&"carbon", Vector3(0.240, 0.160, 0.006), 0.003, xf * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.0345)))
	for c: Vector2 in [Vector2(-0.112, 0.072), Vector2(0.112, 0.072), Vector2(-0.112, -0.072), Vector2(0.112, -0.072)]:
		k.cylinder(&"alu", 0.0045, 0.004, 6, xf * Transform3D(TO_Z, Vector3(c.x, c.y, 0.038)))
	var names := ["IGN", "PUMP", "RAIN", "FAN", "LIGHT"]
	for i in 5:
		var at := Vector3(-0.084 + 0.042 * i, 0.036, 0.040)
		k.cylinder(&"alu", 0.009, 0.006, 6, xf * Transform3D(TO_Z, at))
		k.tube(&"lip", PackedVector3Array([at, at + Vector3(0, 0.010 if i != 3 else -0.010, 0.020)]), 0.0035, 8, xf)
		k.box([&"green", &"green", &"yellow", &"red", &"blue"][i], Vector3(0.014, 0.0035, 0.001), xf * Transform3D(Basis.IDENTITY, at + Vector3(0, -0.018, -0.002)))
		k.text(&"dial", names[i], 0.0080, xf * Transform3D(Basis.IDENTITY, at + Vector3(0, 0.022, -0.0015)))
	for x: float in [-0.078, -0.026]:
		k.lathe(&"satin", PackedVector2Array([Vector2(0.019, -0.006), Vector2(0.018, 0.008), Vector2(0.016, 0.010), Vector2(0.0, 0.010)]), 24, xf * Transform3D(TO_Z, Vector3(x, -0.034, 0.044)))
		k.box(&"dial", Vector3(0.002, 0.012, 0.001), xf * Transform3D(Basis.IDENTITY, Vector3(x, -0.027, 0.0545)))
	k.rbox(&"red", Vector3(0.030, 0.042, 0.018), 0.005, xf * Transform3D(Basis.IDENTITY, Vector3(0.032, -0.034, 0.046)))
	k.lathe(&"lip", PackedVector2Array([Vector2(0.018, 0.0), Vector2(0.018, 0.004), Vector2(0.014, 0.006)]), 20, xf * Transform3D(TO_Z, Vector3(0.084, -0.034, 0.038)))
	k.cylinder(&"green", 0.013, 0.012, 20, xf * Transform3D(TO_Z, Vector3(0.084, -0.034, 0.043)))
	# Lever in a slotted tower beside the wheel.
	k.rbox(&"carbon", Vector3(0.170, 0.006, 0.42), 0.002, Transform3D(Basis.IDENTITY, Vector3(0, FLOOR_Y + 0.234, 0.40)), 1)
	k.rbox(&"satin", Vector3(0.060, 0.090, 0.120), 0.010, Transform3D(Basis.IDENTITY, Vector3(-0.02, FLOOR_Y + 0.275, 0.340)))
	k.tube(&"alu", PackedVector3Array([Vector3(-0.02, 0.500, 0.340), Vector3(-0.03, 0.610, 0.352), Vector3(-0.035, 0.690, 0.356)]), 0.0085, 10)
	k.lathe(&"suede", PackedVector2Array([Vector2(0.011, -0.040), Vector2(0.019, -0.030), Vector2(0.021, 0.0), Vector2(0.020, 0.026), Vector2(0.012, 0.036), Vector2(0.0, 0.038)]), 20,
		Transform3D(Basis(Vector3.UP, Vector3.RIGHT, Vector3.FORWARD), Vector3(-0.036, 0.712, 0.357)))


## Flat carbon panel with a pull strap in place of the door trim.
func _race_door(k: CarMeshKit, sgn: float) -> void:
	var m := Transform3D(Basis.from_scale(Vector3(sgn, 1, 1)), Vector3.ZERO)
	k.rbox(&"satin", Vector3(0.034, 0.030, 0.84), 0.012, m * Transform3D(Basis.from_euler(Vector3(-0.035, 0, 0)), Vector3(0.632, 0.800, 0.40)), 3)
	k.rbox(&"carbon", Vector3(0.006, 0.44, 0.78), 0.002, m * Transform3D(Basis.IDENTITY, Vector3(0.614, 0.545, 0.40)), 1)
	for z: float in [0.04, 0.40, 0.76]:
		for y: float in [0.35, 0.74]:
			k.cylinder(&"alu", 0.007, 0.004, 8, m * Transform3D(Basis.IDENTITY, Vector3(0.610, y, z)))
	k.sweep(&"red", PackedVector3Array([Vector3(0.608, 0.665, 0.20), Vector3(0.592, 0.668, 0.23), Vector3(0.584, 0.668, 0.30), Vector3(0.592, 0.668, 0.37), Vector3(0.608, 0.665, 0.40)]),
		CarMeshKit.rounded_rect(0.015, 0.002, 0.0015, 1), Vector3.LEFT, m)
	k.rbox(&"alu", Vector3(0.012, 0.030, 0.085), 0.005, m * Transform3D(Basis.IDENTITY, Vector3(0.604, 0.690, 0.10)))


func _display(car: Node3D) -> void:
	var root := Node3D.new()
	root.name = "DashDisplay"
	root.position = Vector3(SEAT_X, 0.8320, 0.0600)
	root.rotation.x = TILT
	car.add_child(root)
	_trims[0].append(root)
	var quad := QuadMesh.new()
	quad.size = SCREEN
	_screen_mat = ShaderMaterial.new()
	_screen_mat.shader = preload("res://godot/assets/car/dash_display.gdshader")
	_screen_mat.set_shader_parameter(&"aspect", SCREEN.x / SCREEN.y)
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	mi.material_override = _screen_mat
	root.add_child(mi)
	tri_count += 2
	var white := Color(0.95, 0.97, 1.0)
	var dim := Color(0.55, 0.62, 0.70)
	_gear = _label(root, Vector2(0.0, -0.011), 0.074, Color(1.0, 0.72, 0.12))
	_speed = _label(root, Vector2(-0.078, -0.006), 0.044, white)
	_unit = _label(root, Vector2(-0.078, -0.031), 0.015, dim)
	_rpm = _label(root, Vector2(0.078, -0.006), 0.036, white)
	_label(root, Vector2(0.078, -0.031), 0.015, dim).text = "rpm"


## Text of the given em height [m] on an instrument.
func _label(root: Node3D, at: Vector2, em: float, c: Color) -> Label3D:
	var l := Label3D.new()
	l.font_size = 96
	l.pixel_size = em / 96.0
	l.modulate = c
	l.outline_size = 0
	l.render_priority = 1   # after the windscreen, which is also transparent
	l.position = Vector3(at.x, at.y, 0.0020)
	root.add_child(l)
	return l


# ------------------------------------------------------------- steering wheel --

func _steering(car: Node3D) -> void:
	var pivot := Node3D.new()
	pivot.name = "SteeringColumn"
	pivot.position = Vector3(SEAT_X, 0.78, 0.30)
	pivot.rotation.x = deg_to_rad(-22.0)
	car.add_child(pivot)
	_wheel = Node3D.new()
	_wheel.name = "SteeringWheel"
	pivot.add_child(_wheel)
	_trims[0].append(_add(_wheel, "RaceRim", _race_wheel))
	_trims[1].append(_add(_wheel, "RoadRim", _road_wheel))
	_add(pivot, "Column", _column)               # does not turn


func _race_wheel(w: CarMeshKit) -> void:
	w.arc(&"suede", RIM_R, 0.0155, 0.0, TAU, 56, 12)
	w.arc(&"accent", RIM_R, 0.0162, -0.075, 0.075, 4, 12)      # top-centre mark
	var seam := PackedVector3Array()
	for i in 49:
		var a := TAU * i / 48.0
		seam.append(Vector3((RIM_R - 0.0158) * sin(a), (RIM_R - 0.0158) * cos(a), 0.0))
	CarSeat.stitch(w, seam)
	for sgn: float in [-1.0, 1.0]:
		w.arc(&"grip", RIM_R, 0.0178, sgn * deg_to_rad(58.0), sgn * deg_to_rad(112.0), 14, 12)
		_spoke(w, Vector2(0.050 * sgn, 0.004), Vector2(0.166 * sgn, 0.010), 0.021, 0.015)
		# Shift paddle behind the spoke.
		w.rbox(&"carbon", Vector3(0.046, 0.086, 0.004), 0.0018, Transform3D(Basis.from_euler(Vector3(0, 0.15 * sgn, -0.18 * sgn)), Vector3(0.118 * sgn, 0.016, -0.036)))
	_spoke(w, Vector2(0.0, -0.040), Vector2(0.0, -0.166), 0.020, 0.014)
	# Carbon hub plate with buttons and the quick release behind it.
	w.rbox(&"carbon", Vector3(0.162, 0.078, 0.010), 0.004, Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.004)))
	w.lathe(&"accent", PackedVector2Array([Vector2(0.034, -0.045), Vector2(0.036, -0.040), Vector2(0.036, -0.024), Vector2(0.032, -0.020), Vector2(0.026, -0.004)]), 28, Transform3D(TO_Z, Vector3.ZERO))
	for i in 6:
		var a := TAU * i / 6.0
		w.cylinder(&"alu", 0.0040, 0.004, 6, Transform3D(TO_Z, Vector3(cos(a) * 0.026, sin(a) * 0.026, 0.010)))
	w.cylinder(&"satin", 0.018, 0.004, 24, Transform3D(TO_Z, Vector3(0, 0, 0.010)))
	var keys := [&"red", &"blue", &"green", &"yellow"]
	for i in 4:
		var at := Vector3(0.060 * (-1.0 if i % 2 == 0 else 1.0), 0.020 if i < 2 else -0.020, 0.010)
		w.lathe(&"satin", PackedVector2Array([Vector2(0.0120, -0.001), Vector2(0.0120, 0.004), Vector2(0.0095, 0.004)]), 20, Transform3D(TO_Z, at))
		w.cylinder(keys[i], 0.0082, 0.007, 18, Transform3D(TO_Z, at))


## Flat alloy spoke with a slot in it, from a to b in the wheel's plane; half widths at both ends.
func _spoke(w: CarMeshKit, a: Vector2, b: Vector2, wa: float, wb: float) -> void:
	var d := b - a
	var n := d.orthogonal().normalized()
	for part: Array in [[-1.0, -0.42], [0.42, 1.0]]:      # two rails beside the slot
		_plate(w, [a + n * wa * part[0], b + n * wb * part[0], b + n * wb * part[1], a + n * wa * part[1]])
	_plate(w, [a + d * 0.72 - n * wb, b - n * wb, b + n * wb, a + d * 0.72 + n * wb])


func _plate(w: CarMeshKit, q: Array) -> void:
	var front := PackedVector3Array()
	var back := PackedVector3Array()
	for p: Vector2 in q:
		front.append(Vector3(p.x, p.y, -0.001))
		back.append(Vector3(p.x, p.y, -0.006))
	w.cap(&"alu", front, Vector3.BACK)
	w.cap(&"alu", back, Vector3.FORWARD)
	for i in 4:
		w.grid(&"alu", [PackedVector3Array([front[i], front[(i + 1) % 4]]), PackedVector3Array([back[i], back[(i + 1) % 4]])])


## Leather three-spoke wheel: thumb rests, airbag pad, bright spoke inlays and buttons.
func _road_wheel(w: CarMeshKit) -> void:
	var rim := []
	for i in 65:
		var a := TAU * i / 64.0
		var at := absf(wrapf(a, -PI, PI))                       # 0 at the top
		var fat := 1.0 + 0.16 * exp(-pow((at - deg_to_rad(66.0)) / 0.16, 2.0)) + 0.05 * exp(-pow((at - deg_to_rad(105.0)) / 0.20, 2.0))
		var ring := PackedVector3Array()
		for s in 13:
			var b := TAU * s / 12.0
			var r := RIM_R + 0.0150 * fat * cos(b)
			ring.append(Vector3(r * sin(a), r * cos(a), 0.0168 * fat * sin(b)))
		rim.append(ring)
	w.grid(&"leather", rim)
	var seam := PackedVector3Array()
	for i in 49:
		var a := TAU * i / 48.0
		seam.append(Vector3((RIM_R - 0.0135) * sin(a), (RIM_R - 0.0135) * cos(a), 0.0085))
	CarSeat.stitch(w, seam)
	# Spokes: a broad dark arm with a bright inlay, two to the sides and a split one down.
	for sgn: float in [-1.0, 1.0]:
		var arm := [[0.030, 0.012, 0.034, 0.012], [0.070, 0.010, 0.027, 0.010], [0.115, 0.006, 0.021, 0.004], [0.150, 0.002, 0.021, 0.000], [0.170, 0.000, 0.025, -0.002]]
		var rows := []
		for p: Array in arm:
			var c := Vector3(p[0] * sgn, p[1], p[3])
			rows.append(PackedVector3Array([c + Vector3(0, -p[2], -0.014), c + Vector3(0, -p[2], 0), c + Vector3(0, -p[2] * 0.7, 0.005), c + Vector3(0, p[2] * 0.7, 0.005), c + Vector3(0, p[2], 0), c + Vector3(0, p[2], -0.014)]))
		w.grid(&"satin", rows)
		w.tube(&"alu", PackedVector3Array([Vector3(0.066 * sgn, -0.020, 0.013), Vector3(0.112 * sgn, -0.0165, 0.0075), Vector3(0.156 * sgn, -0.020, 0.0035)]), 0.0032, 8)
		w.rbox(&"gloss", Vector3(0.044, 0.026, 0.008), 0.004, Transform3D(Basis.from_euler(Vector3(0, 0.13 * sgn, 0)), Vector3(0.104 * sgn, 0.010, 0.0115)))
		for q: Vector2 in [Vector2(-0.012, 0.0), Vector2(0.012, 0.0), Vector2(0.0, 0.007), Vector2(0.0, -0.007)]:
			w.box(&"dial", Vector3(0.0045, 0.0010, 0.0004), Transform3D(Basis.from_euler(Vector3(0, 0.13 * sgn, 0)), Vector3(0.104 * sgn + q.x, 0.010 + q.y, 0.0158)))
		w.tube(&"alu", PackedVector3Array([Vector3(0.020 * sgn, -0.045, 0.010), Vector3(0.021 * sgn, -0.110, 0.004), Vector3(0.030 * sgn, -0.166, 0.0)]), 0.0065, 8)
	# Airbag pad with a plain ring in its middle (no maker's badge).
	var o := PackedVector2Array()
	for i in 32:
		var a := TAU * i / 32.0
		o.append(Vector2(0.066 * signf(cos(a)) * pow(absf(cos(a)), 0.80), (0.046 if sin(a) > 0.0 else 0.056) * signf(sin(a)) * pow(absf(sin(a)), 0.80)))
	w.grid(&"leather", [CarMeshKit.ring_at(o, -0.022, 1.0), CarMeshKit.ring_at(o, 0.008, 1.0), CarMeshKit.ring_at(o, 0.019, 0.90), CarMeshKit.ring_at(o, 0.025, 0.60), CarMeshKit.ring_at(o, 0.026, 0.25), CarMeshKit.ring_at(o, 0.026, 0.0)], Transform3D.IDENTITY, true)
	w.lathe(&"lip", PackedVector2Array([Vector2(0.0165, 0.0255), Vector2(0.0155, 0.0285), Vector2(0.0130, 0.0285), Vector2(0.0125, 0.0255)]), 32, Transform3D(TO_Z, Vector3.ZERO))


## Column shroud with the indicator and wiper stalks.
func _column(col: CarMeshKit) -> void:
	var o := CarMeshKit.rounded_rect(0.050, 0.040, 0.022, 4)
	col.grid(&"interior", [CarMeshKit.ring_at(o, -0.052, 0.80), CarMeshKit.ring_at(o, -0.060, 0.98), CarMeshKit.ring_at(o, -0.16, 1.15), CarMeshKit.ring_at(o, -0.30, 1.35)],
		Transform3D.IDENTITY, true)
	col.cap(&"interior", CarMeshKit.ring_at(o, -0.052, 0.80), Vector3(0, 0, 1))
	col.cylinder(&"alu", 0.022, 0.06, 18, Transform3D(TO_Z, Vector3(0, 0, -0.03)))
	for sgn: float in [-1.0, 1.0]:
		col.tube(&"black", PackedVector3Array([Vector3(0.03 * sgn, -0.004, -0.085), Vector3(0.090 * sgn, -0.010, -0.080), Vector3(0.128 * sgn, -0.012, -0.072)]), 0.0060, 8)
		col.tube(&"satin", PackedVector3Array([Vector3(0.122 * sgn, -0.012, -0.0735), Vector3(0.146 * sgn, -0.013, -0.068)]), 0.0085, 10)
