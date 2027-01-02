class_name RangeBody
extends Node3D
## Body of one of the cars in RangeShapes, closed or open (cab.open): panels, glass, lamps, arches, bumpers and what the garage bolts on.
## One builder and a table of numbers per car; our own shapes, no maker's files, badges or names on them.
## Shown by Mx5Car in place of the MX-5 body; it owns no wheels and no physics.
##
## Frame as Mx5Car: X right, Y up, -Z forward, origin on the ground midway between the axles. The published length, width,
## height, wheelbase and tracks come from the car's database (RR-300 to RR-308); every other size is judged by eye.
##
## How a body is made: rings along Z (outline()) give everything below the windows, pushed back at both ends by the nose
## and tail profiles; a second set of panels stands on it for the pillars, glass and roof. Windows, lamps, grilles and
## wheel arches are cut out of those panels exactly (CarMeshKit.cut), so they always lie in the surface.

const Cockpit := preload("res://godot/assets/car/range/range_cockpit.gd")
const TO_Z := Basis(Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(-1, 0, 0))    ## lathe axis X -> +Z
const TO_FRONT := Basis(Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0))   ## lathe axis X -> -Z
const SIDE_COLS := 13                      ## columns of outline() from the sill to the shoulder
const ENDS := [0.0, 0.004, 0.012, 0.026, 0.045, 0.07, 0.105, 0.15, 0.21, 0.29]

static var _made := {}                     ## car -> CarMeshKit: the panels, built once and shared by every car of the kind

var key := ""
var s := {}                                ## the car's table (RangeShapes)
var cockpit: RefCounted
var tri_count := 0

var _mats := {}
var _dressed: Node3D
var _under := PackedVector3Array()
var _popups: Array[Node3D] = []            ## the lamps that rise when lit


func setup(car: String) -> RangeBody:
	key = car
	s = RangeShapes.of(car)
	return self


func half_base() -> float: return float(s.wb) * 0.5
func half_track(front: bool) -> float: return float(s.tf if front else s.tr) * 0.5
func eye() -> Vector3: return s.seat.eye
func bonnet_eye() -> Vector3: return Vector3(0, top(float(s.cab.base[0]) - 0.12) + 0.16, float(s.cab.base[0]) - 0.12)
func half_width() -> float: return float(s.half_width)
func is_open() -> bool: return bool((s.get("cab", {}) as Dictionary).get("open", false))
func lamps() -> Array[Vector3]:
	var l: Vector3 = s.lamp_at
	return [Vector3(-l.x, l.y, l.z), l]
## Where a door number sits (livery editor): middle of the right door, on the skin.
func number_at() -> Vector3:
	var p: Vector2 = s.get("number", Vector2(0.05, (float(floor_y(0.0)) + belt(0.0)) * 0.5 + 0.04))
	return Vector3(skin_x(p.y, p.x), p.y, p.x)


func build(mats: Dictionary) -> void:
	_mats = mats
	if not _made.has(key):
		var k := CarMeshKit.new()
		k.materials = mats
		_panels(k)
		for m: Array in [[&"satin", &"black"], [&"seam", &"black"]]:
			_move(k, m[0], m[1])
		_made[key] = k
	_show(self, _made[key], "Body")
	cockpit = Cockpit.new()
	cockpit.build(self, _mats)
	if s.has("popups"):
		_popup_lamps()


## Draws everything the garage can change. parts: the garage's {slot: option id}.
func dress(parts: Dictionary) -> void:
	if _dressed != null:
		_dressed.queue_free()
	_dressed = Node3D.new()
	add_child(_dressed)
	var name_ := key + str([parts.get("front_splitter"), parts.get("rear_wing"), parts.get("side_skirts"), parts.get("light_pod"), parts.get("mud_flaps"), parts.get("roof")])
	if not _made.has(name_):
		var k := CarMeshKit.new()
		k.materials = _mats
		RangeParts.new(self, k).build(parts)
		_made[name_] = k
	if (_made[name_] as CarMeshKit).triangle_count() > 0:
		_show(_dressed, _made[name_], "Dressed")
	if is_race(parts):
		var d: String = key + "/stickers"
		if not _made.has(d):
			var k := CarMeshKit.new()
			k.materials = _mats
			k.coarser = false
			RangeParts.new(self, k).stickers()
			_made[d] = k
		var mi := _show(_dressed, _made[d], "Stickers")
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 60.0
	cockpit.dress(parts, is_race(parts))


## The car's own number and names give way to a design of the player's.
func show_stickers(on: bool) -> void:
	if _dressed != null and _dressed.has_node("Stickers"):
		(_dressed.get_node("Stickers") as Node3D).visible = on


## Racing cars carry a number and stickers.
func is_race(parts: Dictionary) -> bool:
	return bool(s.get("race", false)) or parts.has("roof")


## Wheels of the car, or the design the garage fits, at this car's own size (CarWheelStyles).
func wheel_style(front: bool, parts: Dictionary) -> Dictionary:
	var w: Dictionary = (s.wheel as Dictionary).duplicate()
	var fitted := {
		"wheels.six_spoke": {"spokes": 6, "pair": 0.0, "hub_w": 0.026, "rim_w": 0.034, "dish": 0.022, "color": Color(0.42, 0.27, 0.12), "metal": 0.75, "rough": 0.38},
		"wheels.deep_dish": {"spokes": 5, "pair": 0.0, "hub_w": 0.024, "rim_w": 0.030, "dish": 0.055, "color": Color(0.78, 0.79, 0.80), "metal": 0.3, "rough": 0.25, "lip": true},
		"wheels.mesh": {"spokes": 7, "pair": 0.20, "hub_w": 0.010, "rim_w": 0.010, "dish": 0.024, "color": Color(0.80, 0.80, 0.78), "metal": 0.3, "rough": 0.35}}
	var id := String(parts.get("wheels", ""))
	if fitted.has(id):
		w.erase("lip")
		w.merge(fitted[id], true)
	if String(parts.get("tyre", "")).contains("gravel"):
		w.blocks = true
	if not front and s.has("wheel_rear"):
		w.merge(s.wheel_rear, true)
	return w


## Lowest points of the right side from nose to tail (contact with the ground).
func underside() -> Array[Vector3]:
	var o: Array[Vector3] = []
	for z: float in [nose() + 0.12, nose() + 0.45, -half_base() + 0.45, half_base() - 0.45, tail() - 0.45, tail() - 0.12]:
		o.append(Vector3(width(z) - 0.12, floor_y(z), z))
	return o


## Half the width over the mirrors, and how far ahead of the middle they are.
func mirrors() -> Vector2:
	return Vector2(half_width() + 0.13, -float((s.mirror as Vector2).x))


func pose(_corners: Array) -> void:
	pass


func driver_fit() -> Dictionary:
	return cockpit.driver_fit()


func _show(parent: Node3D, k: CarMeshKit, node_name: String) -> MeshInstance3D:
	var mi := k.share(_mats).node(node_name)
	parent.add_child(mi)
	tri_count += k.triangle_count()
	return mi


static func mirrored(sgn: float) -> Transform3D:
	return Transform3D(Basis.from_scale(Vector3(sgn, 1, 1)), Vector3.ZERO)


# ------------------------------------------------------------------ the shape --

func nose() -> float: return float(s.nose)
func tail() -> float: return float(s.tail)
func width(z: float) -> float: return CarShell.curve(s.width, z)
func belt(z: float) -> float: return CarShell.curve(s.belt, z)
func top(z: float) -> float: return CarShell.curve(s.top, z)
func floor_y(z: float) -> float: return CarShell.curve(s.floor, z)
func tuck(z: float) -> float: return CarShell.curve(s.tuck, z)       ## how far the side leans in between its widest line and the shoulder


## Half section at z: underside, side, shoulder and crown, always with the same number of points.
func outline(z: float) -> PackedVector2Array:
	var o := PackedVector2Array()
	var w := width(z)
	var y0 := floor_y(z)
	var yb := belt(z)
	var yw := lerpf(y0, yb, float(s.get("wide_at", 0.55)))
	var under := float(s.get("under_tuck", 0.05))
	var xb := w - tuck(z)
	o.append(Vector2(0, y0))
	o.append(Vector2(w - under - 0.05, y0))
	for i in 6:                                # sill to the widest line
		var t := i / 5.0
		o.append(Vector2(w - under * pow(1.0 - t, 2.2) - 0.022 * pow(1.0 - t, 14.0), lerpf(y0 + 0.006, yw, t)))
	var rs := float(s.get("shoulder", 0.05))
	for i in range(1, 6):                      # to the shoulder, with a crease where the car has one
		var t := i / 5.0
		o.append(Vector2(w - (w - xb) * pow(t, float(s.get("lean", 1.7))), lerpf(yw, yb - rs * 0.5, t)))
	var ys := yb + rs * 0.35
	for i in range(1, 5):
		var a := PI * 0.5 * i / 4.0
		o.append(Vector2(xb - rs * (1.0 - cos(a)), lerpf(yb - rs * 0.5, ys, sin(a))))
	var yt := top(z)                            # may lie lower than the wings
	var xs := xb - rs
	for i in range(1, 8):
		var u := 1.0 - i / 7.0
		o.append(Vector2(xs * u, ys + (yt - ys) * (1.0 - pow(u, float(s.get("crown", 2.4))))))
	return o


## How far the skin lies behind the foremost (front) or ahead of the last point (tail) at (x, y).
func setback(x: float, y: float, front: bool) -> float:
	var p: Array = s.nose_profile if front else s.tail_profile
	var b: Vector2 = s.nose_bow if front else s.tail_bow          # depth at the corner, power
	var w := width(nose() + 0.3 if front else tail() - 0.3)
	return CarShell.curve(p, y) + b.x * pow(clampf(absf(x) / w, 0.0, 1.0), b.y)


## z of the nose or tail skin at (x, y).
func end_z(x: float, y: float, front: bool) -> float:
	return nose() + setback(x, y, true) if front else tail() - setback(x, y, false)


## Ring at distance d from an end; beyond the last of ENDS the ends have no say any more.
func ring(z: float) -> PackedVector3Array:
	const REACH := 0.42
	var o := outline(z)
	var row := PackedVector3Array()
	var front := z < 0.0
	var d := z - nose() if front else tail() - z
	var rc := float(s.nose_round if front else s.tail_round)
	var squeeze := 1.0
	if d < rc:
		squeeze = 1.0 - (rc - sqrt(maxf(0.0, rc * rc - (rc - d) * (rc - d)))) / width(z)
	var share := pow(clampf(1.0 - d / REACH, 0.0, 1.0), 1.25)
	for p in o:
		var x := p.x * squeeze
		var back := setback(x, p.y, front) * share
		row.append(Vector3(x, p.y, z + (back if front else -back)))
	return row


## Half width of the side at height y (between sill and shoulder).
func skin_x(y: float, z: float) -> float:
	var o := outline(z)
	for i in range(2, 2 + SIDE_COLS + 1):
		if o[i + 1].y >= y:
			return lerpf(o[i].x, o[i + 1].x, clampf(inverse_lerp(o[i].y, o[i + 1].y, y), 0.0, 1.0))
	return o[2 + SIDE_COLS].x


## Height of the bonnet or boot lid at (x, z).
func skin_y(x: float, z: float) -> float:
	var o := outline(z)
	x = absf(x)
	for i in range(12, o.size() - 1):
		if o[i + 1].x <= x:
			return lerpf(o[i].y, o[i + 1].y, clampf(inverse_lerp(o[i].x, o[i + 1].x, x), 0.0, 1.0))
	return o[o.size() - 1].y


# ----------------------------------------------------------------- the panels --

func _panels(k: CarMeshKit) -> void:
	_shell(k)
	_cabin(k)
	for sgn: float in [-1.0, 1.0]:
		_arches(k, mirrored(sgn))
	_faces(k)
	_lines(k)
	_bits(k)


func _shell(k: CarMeshKit) -> void:
	var zs: Array[float] = []
	for d: float in ENDS:
		zs.append(nose() + d)
	var n := 34
	for i in range(1, n):
		zs.append(lerpf(nose() + ENDS[-1], tail() - float(ENDS[-1]), i / float(n)))
	for i in range(ENDS.size() - 1, -1, -1):
		zs.append(tail() - float(ENDS[i]))
	var rows := []
	for z in zs:
		rows.append(ring(z))
	for sgn: float in [-1.0, 1.0]:
		var m := mirrored(sgn)
		var skin := []
		var belly := []
		for r: PackedVector3Array in rows:
			skin.append(r.slice(2))
			belly.append(r.slice(0, 3))
		k.grid(&"body", skin, m)
		k.grid(&"under", belly, m)
		for front: bool in [true, false]:      # the flat of the nose and the tail
			var edge: PackedVector3Array = rows[0] if front else rows[-1]
			var face := []
			for c in 9:
				var f := 1.0 - c / 8.0
				var row := PackedVector3Array()
				for p in edge:
					row.append(Vector3(p.x * f, p.y, end_z(p.x * f, p.y, front)))
				face.append(row)
			k.grid(&"body", face, m)


## Glasshouse: one panel each for the screen, the sides and the back, then the roof on top of them.
## u: -1..1 across for the ends, 0..1 along for the sides; v: 0 at the bottom, 1 at the roof.
func house(which: int, u: float, v: float) -> Vector3:
	var c: Dictionary = s.cab
	var base: Vector2 = c.base               # z of the screen's foot in the middle, and of the rear window's
	var roof: Vector2 = c.roof               # z of the roof's front and back edge
	var bow: Vector4 = c.bow                 # how far the corners lie behind the middle: screen foot, screen top, rear foot, rear top
	var bulge: float = 4.0 * v * (1.0 - v)
	if which == 1:
		var zb := lerpf(base.x + bow.x, base.y - bow.z, u)
		var zr := lerpf(roof.x + bow.y, roof.y - bow.w, u)
		var z := lerpf(zb, zr, v)
		var yb := belt(zb) + float(s.get("shoulder", 0.05)) * 0.30
		var xb := width(zb) - tuck(zb) - 0.012 - _narrow(u) * 0.6
		var xr := float(c.half) - _narrow(u)
		return Vector3(lerpf(xb, xr, v) + float(c.get("side_bulge", 0.018)) * bulge, lerpf(yb, CarShell.curve(c.rail, zr), v), z)
	var front := which == 0
	var corner := house(1, 0.0 if front else 1.0, v)
	var a := absf(u)
	var mid_z := lerpf(base.x if front else base.y, roof.x if front else roof.y, v)
	var x := corner.x * a
	var foot := skin_y(x, base.x if front else base.y)
	var head := float(CarShell.curve(c.rail, roof.x if front else roof.y)) + float(c.crown) * (1.0 - a * a) * 0.55
	var y := lerpf(lerpf(corner.y, lerpf(foot, head, v), 1.0 - a * a), corner.y, a * a * a)
	var z_ := lerpf(mid_z, corner.z, a * a)
	return Vector3(signf(u) * x, y, z_ + (-1.0 if front else 1.0) * float(c.get("end_bulge", 0.02)) * bulge * (1.0 - a * a))


func _narrow(u: float) -> float:
	var c: Dictionary = s.cab
	return float(c.get("narrow_front", 0.02)) * pow(1.0 - u, 3.0) + float(c.get("narrow_rear", 0.03)) * pow(u, 3.0)


func _cabin(k: CarMeshKit) -> void:
	var c: Dictionary = s.cab
	const UP := 7
	# Open the lower body under the glasshouse.
	var hole := PackedVector2Array()
	for i in 13:
		var p := house(0, lerpf(-0.985, 0.985, i / 12.0), 0.0)
		hole.append(Vector2(p.x, p.z + 0.012))
	for i in range(1, 12):
		var p := house(1, i / 12.0, 0.0)
		hole.append(Vector2(p.x - 0.012, p.z))
	for i in 13:
		var p := house(2, lerpf(0.985, -0.985, i / 12.0), 0.0)
		hole.append(Vector2(p.x, p.z - 0.012))
	for i in range(11, 0, -1):
		var p := house(1, i / 12.0, 0.0)
		hole.append(Vector2(-p.x + 0.012, p.z))
	k.cut(&"body", 1, hole, AABB(Vector3(-2, belt(0.0) - 0.16, -4), Vector3(4, 2, 8)))
	# The three kinds of panel, each on its own key while the windows are cut out.
	for which: int in [0] if is_open() else [0, 2]:
		var rows := []
		for j in UP + 1:
			var row := PackedVector3Array()
			for i in 17:
				row.append(house(which, lerpf(-1.0, 1.0, i / 16.0), j / float(UP)))
			rows.append(row)
		k.grid(&"_pane", rows)
		var pane := []
		var inset: Vector4 = c.screen if which == 0 else c.back     # across at the bottom, across at the top, bottom, top
		for q: Vector2 in [Vector2(-inset.x, inset.z), Vector2(-inset.y, inset.w), Vector2(inset.y, inset.w), Vector2(inset.x, inset.z)]:
			pane.append(q)
		_window(k, which, pane, 2)
	for sgn: float in [] if is_open() else [-1.0, 1.0]:
		var rows := []
		var foot := PackedVector3Array()          # runs on down into the shoulder, so no gap shows along it
		for i in 19:
			foot.append(house(1, i / 18.0, 0.0) - Vector3(-0.004, 0.35 * float(s.get("shoulder", 0.05)) + 0.035, 0))
		rows.append(foot)
		for j in UP + 1:
			var row := PackedVector3Array()
			for i in 19:
				row.append(house(1, i / 18.0, j / float(UP)))
			rows.append(row)
		k.grid(&"_pane", rows, mirrored(sgn))
		for w: Array in c.windows:
			_window(k, 1, w, 0)
	_lining(k)
	_move(k, &"_pane", &"body")
	if is_open():
		_open_top(k)
	else:
		_roof(k, &"body", 0.0)
		_roof(k, &"interior", -0.022)
	# Wipers on the cowl.
	for x: float in [-0.42, 0.10]:
		var blade := PackedVector3Array()
		for i in 5:
			var u := (x + 0.02 + i * 0.105) / float(house(0, 1.0, 0.0).x)
			blade.append(house(0, u, 0.055) + Vector3(0, 0.004, -0.012))
		k.tube(&"black", blade, 0.006, 4)
		k.tube(&"black", PackedVector3Array([house(0, x / 0.7, -0.02) + Vector3(0, 0.0, -0.015), blade[2]]), 0.005, 4)


## Open car: the screen's pillars and header, the trim round the cockpit's edge, and the soft top folded behind the seats.
func _open_top(k: CarMeshKit) -> void:
	var c: Dictionary = s.cab
	var frame := PackedVector3Array()
	for i in 9:
		frame.append(house(0, -0.985, lerpf(-0.06, 0.965, i / 8.0)))
	for i in range(1, 12):
		frame.append(house(0, lerpf(-0.985, 0.985, i / 12.0), 0.985))
	for i in range(8, -1, -1):
		frame.append(house(0, 0.985, lerpf(-0.06, 0.965, i / 8.0)))
	k.tube(&"body", frame, 0.019, 10)
	var inner := PackedVector3Array()
	for p in frame:
		inner.append(Vector3(p.x * 0.985, p.y - 0.006, p.z + 0.018))
	k.tube(&"black", inner, 0.013, 8)
	for sgn: float in [-1.0, 1.0]:
		var edge := PackedVector3Array()
		for i in 21:
			edge.append(house(1, i / 20.0, 0.0) + Vector3(-0.014, 0.0, 0.0))
		k.tube(&"black", edge, 0.011, 6, mirrored(sgn))
	# The folded top lies across the car from side to side, higher in the middle, with the creases of the cloth on it.
	var size: Vector3 = c.top
	var rim := PackedVector3Array()
	var loaf := []
	for i in 25:
		var u := lerpf(-1.0, 1.0, i / 24.0)
		var end := sqrt(maxf(0.0, 1.0 - pow(absf(u), 5.0)))
		var at := house(2, clampf(u * size.x / house(2, 1.0, 0.0).x, -1.0, 1.0), 0.0)
		var row := PackedVector3Array()
		for n in 11:
			var a := PI * n / 10.0
			var wave := 1.0 + 0.10 * sin(a * 7.0) * sin(a)
			row.append(Vector3(u * size.x, at.y - 0.015 + size.z * end * pow(sin(a), 0.7) * wave, at.z - 0.06 - cos(a) * size.y * (0.35 + 0.65 * end)))
		loaf.append(row)
		rim.append(at + Vector3(0, 0.002, -0.004))
	k.grid(&"cloth", loaf)
	k.tube(&"black", rim, 0.010, 6)
	if bool(c.get("hoops", false)):
		for sgn: float in [-1.0, 1.0]:
			var x := absf(float(s.seat.x)) * sgn
			var z := float(s.seat.eye.z) + 0.265
			var y := belt(z) - 0.10
			var loop := PackedVector3Array()
			for q: Vector2 in [Vector2(-0.155, 0.0), Vector2(-0.150, 0.13), Vector2(-0.120, 0.205), Vector2(-0.06, 0.232), Vector2(0.06, 0.232), Vector2(0.120, 0.205), Vector2(0.150, 0.13), Vector2(0.155, 0.0)]:
				loop.append(Vector3(x + q.x, y + q.y, z + 0.02))
			k.tube(&"black", loop, 0.019, 8)


## Lamps under lids in the wings, built lying flush and raised by set_lamps.
func _popup_lamps() -> void:
	var d: Dictionary = s.popups
	var h: Vector2 = d.half
	var id := key + "/popup"
	for sgn: float in [-1.0, 1.0]:
		var at := Vector3((d.at as Vector2).x, 0, (d.at as Vector2).y)
		var side := id + str(sgn)
		if not _made.has(side):
			var k := CarMeshKit.new()
			k.materials = _mats
			var lid := []
			var low := []
			for j in 7:
				var z := at.z + lerpf(-h.y, h.y, j / 6.0)
				var row := PackedVector3Array()
				for i in 7:
					var x := at.x + lerpf(-h.x, h.x, i / 6.0)
					row.append(Vector3(x * sgn, skin_y(x, z), z))
				lid.append(row)
			var skirt := PackedVector3Array()
			for i in 7: skirt.append(lid[0][i])
			for j in range(1, 7): skirt.append(lid[j][6])
			for i in range(5, -1, -1): skirt.append(lid[6][i])
			for j in range(5, 0, -1): skirt.append(lid[j][0])
			for down: float in [0.0, 0.16]:
				var row := PackedVector3Array()
				for p in skirt:
					row.append(p - Vector3(0, down, 0))
				low.append(row)
			var raised := Transform3D(Basis.IDENTITY, Vector3(0, -0.002, 0))
			k.grid(&"body", lid, raised)
			k.grid(&"body", low, raised, true)
			var y := skin_y(at.x, at.z - h.y) - 0.062
			var face := Transform3D(Basis.IDENTITY, Vector3(at.x * sgn, y, at.z - h.y - 0.003))
			k.rbox(&"black", Vector3(h.x * 1.84, 0.100, 0.006), 0.018, face)
			k.rbox(&"lip", Vector3(h.x * 1.66, 0.084, 0.006), 0.014, face * Transform3D(Basis.IDENTITY, Vector3(0, 0, -0.003)))
			k.rbox(&"lamp", Vector3(h.x * 0.95, 0.060, 0.006), 0.012, face * Transform3D(Basis.IDENTITY, Vector3(0, 0, -0.006)))
			k.rbox(&"lens", Vector3(h.x * 1.72, 0.090, 0.006), 0.016, face * Transform3D(Basis.IDENTITY, Vector3(0, 0, -0.012)))
			_made[side] = k
		var n := _show(self, _made[side], "Popup%d" % (1 if sgn > 0.0 else 0))
		_popups.append(n)
	raise_lamps(false)


## Pop-up lamps up or down. Down, only the lid's outline in the wing is seen.
func raise_lamps(on: bool) -> void:
	for n in _popups:
		n.visible = on
		n.position.y = float(s.popups.up) if on else 0.0


## Cuts one window: a rubber round it and the pane. corners in (u, v) of the panel; axis as CarMeshKit.cut.
func _window(k: CarMeshKit, which: int, corners: Array, axis: int) -> void:
	var o := PackedVector2Array()
	for i in corners.size():                   # follow the bent panel between the corners
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i + 1) % corners.size()]
		for n in 6:
			var p: Vector2 = a.lerp(b, n / 6.0)
			var q := house(which, p.x, p.y)
			o.append(Vector2(q.z, q.y) if axis == 0 else Vector2(q.x, q.y))
	var zone := AABB(Vector3(-3, 0, -5), Vector3(6, 3, 10))
	var round_ := rounded(o, float(s.cab.get("corner", 0.035)))
	k.cut(&"_pane", axis, round_, zone, &"black")
	for inner in Geometry2D.offset_polygon(round_, -float(s.cab.get("rubber", 0.014)), Geometry2D.JOIN_ROUND):
		k.cut(&"black", axis, inner, zone, &"glass")


## The outline with its corners cut twice: a soft shape from a few points.
static func smoothed(o: Array) -> Array:
	for _n in 2:
		var next := []
		for i in o.size():
			var a: Vector2 = o[i]
			var b: Vector2 = o[(i + 1) % o.size()]
			next.append_array([a.lerp(b, 0.2), a.lerp(b, 0.8)])
		o = next
	return o


static func rounded(o: PackedVector2Array, r: float) -> PackedVector2Array:
	if Geometry2D.is_polygon_clockwise(o):
		o.reverse()
	var small := Geometry2D.offset_polygon(o, -r, Geometry2D.JOIN_ROUND)
	if small.is_empty():
		return o
	var back := Geometry2D.offset_polygon(small[0], r, Geometry2D.JOIN_ROUND)
	return o if back.is_empty() else back[0]


## Trim on the inside of pillars and frames: the cut panel again, a little further in.
func _lining(k: CarMeshKit) -> void:
	var p: CarMeshKit.Part = k._parts[&"_pane"]
	var v := PackedVector3Array()
	var middle := Vector3(0, 0, (float(s.cab.base.x) + float(s.cab.base.y)) * 0.5)
	for i in p.verts.size():
		var n := p.normals[i]
		if n.dot(p.verts[i] - middle) < 0.0:
			n = -n
		v.append(p.verts[i] - n * 0.024)
	k.add_tris(&"interior", v, p.normals, p.idx)


## Joins one material into another: every material left out saves a draw call per car.
static func _move(k: CarMeshKit, from: StringName, to: StringName) -> void:
	if not k._parts.has(from):
		return
	var p: CarMeshKit.Part = k._parts[from]
	k.add_tris(to, p.verts, p.normals, p.idx)
	k._parts.erase(from)


func _roof(k: CarMeshKit, mat: StringName, down: float) -> void:
	var c: Dictionary = s.cab
	var edge := PackedVector3Array()
	for i in 17:
		edge.append(house(0, lerpf(-1.0, 1.0, i / 16.0), 1.0))
	for i in range(1, 19):
		edge.append(house(1, i / 18.0, 1.0))
	for i in range(1, 17):
		edge.append(house(2, lerpf(1.0, -1.0, i / 16.0), 1.0))
	for i in range(17, 0, -1):
		var p := house(1, i / 18.0, 1.0)
		edge.append(Vector3(-p.x, p.y, p.z))
	var mid := (float(c.roof.x) + float(c.roof.y)) * 0.5
	var rows := []
	for f: float in [1.0, 0.985, 0.955, 0.90, 0.78, 0.6, 0.4, 0.2, 0.0]:
		var row := PackedVector3Array()
		for p in edge:
			var u := p.x / float(c.half)
			var fz := lerpf(f, 1.0, 0.0) if absf(p.z - mid) < 0.001 else f
			var z := mid + (p.z - mid) * (0.30 + 0.70 * fz)
			var arch := float(c.crown) * (1.0 - pow(absf(u * f), 2.0)) - float(c.crown) * 0.55 * (1.0 - u * u) * f * f * f
			var round_ := 0.016 * sqrt(clampf((1.0 - f) / 0.10, 0.0, 1.0))
			row.append(Vector3(p.x * f, lerpf(p.y, CarShell.curve(c.rail, z), 1.0 - f) + arch * (1.0 if f < 1.0 else 0.0) + round_ + down, z))
		rows.append(row)
	k.grid(mat, rows, Transform3D.IDENTITY, true)


# ------------------------------------------------------------------- the arches --

func _arches(k: CarMeshKit, m: Transform3D) -> void:
	for front: bool in [true, false]:
		var a: Dictionary = s.arch_front if front else s.arch_rear
		var z0 := -half_base() if front else half_base()
		var r := float(a.r)
		var y0 := float(a.get("y", a.hub))
		var hole := PackedVector2Array()
		var arc := PackedVector2Array()
		var squash := float(a.get("flat", 1.0))          # below 1: a flatter top, as on the back of older cars
		for i in 25:
			var t := PI * i / 24.0
			arc.append(Vector2(z0 - r * cos(t), y0 + r * squash * pow(sin(t), 0.92)))
		hole.append(Vector2(z0 - r, -0.2))
		hole.append_array(arc)
		hole.append(Vector2(z0 + r, -0.2))
		var x_in := width(z0) - 0.42
		k.cut(&"body", 0, hole, AABB(Vector3(x_in if m.basis.x.x > 0.0 else -3.0, -1, -5), Vector3(3.0 - x_in, 4, 10)))
		k.cut(&"under", 0, hole, AABB(Vector3(x_in if m.basis.x.x > 0.0 else -3.0, -1, -5), Vector3(3.0 - x_in, 4, 10)))
		# The lip: out over the tyre and back into the skin.
		var out := float(a.get("flare", 0.0))
		var wide := float(a.get("wide", 0.05))
		var lip := []
		var low := floor_y(z0) + 0.01
		for p in arc:
			var dir := (p - Vector2(z0, y0)).normalized()
			var q := Vector2(p.x, maxf(p.y, low))
			var far := q + dir * wide
			var x0 := skin_x(q.y, q.x)
			var fade := smoothstep(0.0, 0.16, p.y - y0 + 0.16)
			lip.append(PackedVector3Array([Vector3(x0 - 0.05, q.y, q.x), Vector3(x0 + out * fade - 0.006, q.y, q.x), Vector3(x0 + out * fade, q.y + dir.y * 0.006, q.x + dir.x * 0.006),
				Vector3(lerpf(x0 + out * fade, skin_x((q.y + far.y) * 0.5, (q.x + far.x) * 0.5), 0.30), (q.y + far.y) * 0.5, (q.x + far.x) * 0.5), Vector3(skin_x(far.y, far.x) - 0.002, far.y, far.x)]))
		k.grid(StringName(a.get("mat", "body")), lip, m)
		# The housing.
		var well := []
		for p in arc:
			var x0 := skin_x(maxf(p.y, low), p.x)
			well.append(PackedVector3Array([Vector3(x0 - 0.045, p.y, p.x), Vector3(x_in, p.y, p.x)]))
		well.push_front(PackedVector3Array([Vector3(width(z0) - 0.05, floor_y(z0) + 0.01, z0 - r), Vector3(x_in, floor_y(z0) + 0.01, z0 - r)]))
		well.append(PackedVector3Array([Vector3(width(z0) - 0.05, floor_y(z0) + 0.01, z0 + r), Vector3(x_in, floor_y(z0) + 0.01, z0 + r)]))
		k.grid(&"under", well, m)
		var wall := PackedVector3Array()
		for w: PackedVector3Array in well:
			wall.append(w[1])
		k.cap(&"under", wall, Vector3(1, 0, 0), m)


# ----------------------------------------------------------- nose, tail and lines --

## Lamps, grilles, plates: {key: material, at: outline seen from the front (x, y), both: also mirrored, round: corner radius,
## smooth: a soft outline}.
func _faces(k: CarMeshKit) -> void:
	for front: bool in [true, false]:
		var zone := AABB(Vector3(-3, 0, nose() - 0.2 if front else tail() - 0.75), Vector3(6, 3, 0.95))
		for mark: Dictionary in s.front_marks if front else s.rear_marks:
			var f := mark
			if bool(mark.get("smooth", false)):
				f = mark.duplicate()
				f.at = smoothed(mark.at)
			var sides := [1.0, -1.0] if bool(f.get("both", false)) else [1.0]
			for sgn: float in sides:
				var o := PackedVector2Array()
				for p: Vector2 in f.at:
					o.append(Vector2(p.x * sgn, p.y))
				o = rounded(o, float(f.get("round", 0.01)))
				if bool(f.get("back", false)):
					_lamp_bowl(k, f, sgn, front)
				var on := StringName(f.get("on", "body"))
				if f.has("rim"):                   # a dark gap or a chrome strip round it
					for big in Geometry2D.offset_polygon(o, float(f.get("rim_w", 0.008)), Geometry2D.JOIN_ROUND):
						k.cut(&"body", 2, big, zone, StringName(f.rim))
					k.cut(StringName(f.rim), 2, o, zone, StringName(f.key))
				else:
					k.cut(on, 2, o, zone, StringName(f.key))
				if f.has("slats"):
					_slats(k, o, int(f.slats), front, StringName(f.get("slat_key", "satin")), bool(f.get("upright", false)))
		for l: Array in s.get("front_ovals", []) if front else []:      # lamps lying in the wing, square to it
			for sgn: float in [-1.0, 1.0]:
				_wing_lamp(k, l, sgn)
		for l: Array in s.get("front_lamps" if front else "rear_lamps", []):
			for sgn: float in [-1.0, 1.0]:
				_round_lamp(k, Vector2(float(l[0]) * sgn, l[1]), float(l[2]), front, String(l[3]), float(l[4]) if l.size() > 4 else 0.0)


## What is seen through a clear lamp cover: a dark case set back from the skin, with reflectors in it.
func _lamp_bowl(k: CarMeshKit, f: Dictionary, sgn: float, front: bool) -> void:
	var o: Array = f.at
	var c := Vector2.ZERO
	for p: Vector2 in o:
		c += p / o.size()
	var dir := 1.0 if front else -1.0
	var deep := 0.055
	var rows := []
	for back: float in [0.004, deep]:
		var row := PackedVector3Array()
		for i in o.size():
			var steps := 4 if o.size() < 12 else 1
			for n in steps:
				var p: Vector2 = (o[i] as Vector2).lerp(o[(i + 1) % o.size()], n / float(steps))
				row.append(Vector3(p.x * sgn, p.y, end_z(p.x, p.y, front) + back * dir))
		rows.append(row)
	k.grid(&"satin", rows, Transform3D.IDENTITY, true)
	k.cap(&"satin", rows[1], Vector3(0, 0, -dir))
	var box := CarMeshKit._bounds(PackedVector2Array(o))
	var r := minf(box.size.y * 0.40, 0.055)
	var n := maxi(1, roundi(box.size.x / (r * 2.6)))
	for i in n:
		var x := lerpf(box.position.x, box.end.x, (i + 0.5) / n)
		var y := c.y
		for t in 8:                             # keep each one inside the outline
			if Geometry2D.is_point_in_polygon(Vector2(x, y + r * 0.8), PackedVector2Array(o)) and Geometry2D.is_point_in_polygon(Vector2(x, y - r * 0.8), PackedVector2Array(o)):
				break
			y += 0.008 if not Geometry2D.is_point_in_polygon(Vector2(x, y - r * 0.8), PackedVector2Array(o)) else -0.008
		var xf := Transform3D(TO_FRONT if front else TO_Z, Vector3(x * sgn, y, end_z(x, y, front) + 0.030 * dir))
		k.lathe(&"lip" if front else &"tail_dim", PackedVector2Array([Vector2(r, 0.012), Vector2(r * 0.7, -0.008), Vector2(r * 0.4, -0.018)]), 20, xf)
		var glow: StringName = (&"lamp" if i < 2 else &"amber") if front else ([&"tail", &"tail", &"plate_front"][i % 3])
		k.lathe(glow, PackedVector2Array([Vector2(r * (0.45 if front else 0.85), -0.012), Vector2(r * 0.25, 0.004), Vector2(0.0, 0.008)]), 16, xf)


func _slats(k: CarMeshKit, o: PackedVector2Array, count: int, front: bool, mat: StringName, upright: bool) -> void:
	var box := CarMeshKit._bounds(o)
	for i in count:
		var t := (i + 0.5) / count
		var a := Vector2(box.position.x, lerpf(box.position.y, box.end.y, t))
		var b := Vector2(box.end.x, a.y)
		if upright:
			a = Vector2(lerpf(box.position.x, box.end.x, t), box.position.y)
			b = Vector2(a.x, box.end.y)
		for line in Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([a, b]), o):
			var path := PackedVector3Array()
			for n in 7:
				var p := (line[0] as Vector2).lerp(line[line.size() - 1], n / 6.0)
				path.append(Vector3(p.x, p.y, end_z(p.x, p.y, front) + (-0.004 if front else 0.004)))
			k.sweep(mat, path, CarMeshKit.rounded_rect(0.003, 0.005, 0.002, 1), Vector3(0, 0, -1 if front else 1))


## Oval lamp in a sloping wing: the cover is the wing's own skin, cut out seen from ahead.
func _wing_lamp(k: CarMeshKit, l: Array, sgn: float) -> void:
	var c := Vector2(float(l[0]), float(l[1]))
	var r := float(l[2])
	var o := PackedVector2Array()
	for i in 24:
		o.append(Vector2((c.x + r * cos(TAU * i / 24.0)) * sgn, c.y + r * 0.98 * sin(TAU * i / 24.0)))
	var zone := AABB(Vector3(-3, 0, nose() - 0.2), Vector3(6, 3, 0.95))
	k.cut(&"body", 2, o, zone, &"black")
	for inner in Geometry2D.offset_polygon(o, -0.006, Geometry2D.JOIN_ROUND):
		k.cut(&"black", 2, inner, zone, &"lens")
	var at := Vector3(c.x * sgn, c.y - 0.010, wing_z(c.x, c.y) + 0.050)
	var xf := Transform3D(Basis(Vector3.RIGHT, 0.12) * TO_FRONT, at)
	k.lathe(&"satin", PackedVector2Array([Vector2(r + 0.02, 0.03), Vector2(r + 0.01, -0.03), Vector2(0.0, -0.05)]), 24, xf)
	for q: Array in [[0.0, 0.0, 0.42]]:
		k.lathe(&"lip", PackedVector2Array([Vector2(r * 0.60, 0.024), Vector2(r * 0.45, -0.010), Vector2(r * 0.2, -0.024)]), 20, xf)
		k.lathe(&"lamp", PackedVector2Array([Vector2(r * 0.42, -0.012), Vector2(r * 0.22, 0.012), Vector2(0.0, 0.020)]), 16, xf)
	for i in 4:
		var a := PI * 0.25 + PI * 0.5 * i
		k.cylinder(&"drl", 0.011, 0.012, 10, xf * Transform3D(Basis.IDENTITY, Vector3(0.026, cos(a) * r * 0.76, sin(a) * r * 0.76)))


## z where the skin is met coming from ahead at (x, y).
func wing_z(x: float, y: float) -> float:
	for i in 60:
		var z := nose() + i * 0.02
		if ring_height(x, z) >= y:
			var row := ring(z)
			for n in range(8, row.size() - 1):
				if row[n + 1].x <= x and row[n].x >= x:
					return lerpf(row[n].z, row[n + 1].z, clampf(inverse_lerp(row[n].x, row[n + 1].x, x), 0.0, 1.0))
	return nose() + 0.5


func ring_height(x: float, z: float) -> float:
	var row := ring(z)
	for i in range(8, row.size() - 1):
		if row[i + 1].x <= x and row[i].x >= x:
			return lerpf(row[i].y, row[i + 1].y, clampf(inverse_lerp(row[i].x, row[i + 1].x, x), 0.0, 1.0))
	return 0.0


## Round lamp standing in the panel: bezel, bowl, bulb and a lightly bowed lens. kind: "head", "fog", "tail", "amber", "white".
func _round_lamp(k: CarMeshKit, at: Vector2, r: float, front: bool, kind: String, proud: float) -> void:
	var z := end_z(at.x, at.y, front) + (-proud if front else proud)
	var xf := Transform3D(TO_FRONT if front else TO_Z, Vector3(at.x, at.y, z))
	var glow: StringName = {"head": &"lamp", "fog": &"lamp", "tail": &"tail", "amber": &"amber", "white": &"head"}[kind]
	k.lathe(StringName(s.get("bezel", "lip")), PackedVector2Array([Vector2(r + 0.002, -0.05 - proud), Vector2(r + 0.010, 0.000), Vector2(r + 0.006, 0.010), Vector2(r - 0.004, 0.008), Vector2(r - 0.006, 0.0)]), 28, xf)
	if front and kind != "amber":
		k.lathe(&"lip", PackedVector2Array([Vector2(r - 0.004, 0.004), Vector2(r * 0.80, -0.022), Vector2(r * 0.4, -0.040), Vector2(0.0, -0.045)]), 24, xf)
		k.lathe(glow, PackedVector2Array([Vector2(r * 0.42, -0.034), Vector2(r * 0.36, -0.014), Vector2(0.0, -0.006)]), 16, xf)
		k.lathe(&"lens", PackedVector2Array([Vector2(r - 0.004, 0.006), Vector2(r * 0.7, 0.014), Vector2(r * 0.35, 0.019), Vector2(0.0, 0.021)]), 24, xf)
	else:
		k.lathe(glow, PackedVector2Array([Vector2(r - 0.004, 0.004), Vector2(r * 0.7, 0.012), Vector2(0.0, 0.016)]), 24, xf)


## Shut lines of the doors, bonnet and boot, drawn into the skin.
func _lines(k: CarMeshKit) -> void:
	var all := AABB(Vector3(-3, 0, -5), Vector3(6, 3, 10))
	for d: PackedVector2Array in s.doors:                # seen from the side: (z, y)
		for band in CarMeshKit.band(d, 0.006):
			k.cut(&"body", 0, band, all, &"seam")
	for d: PackedVector2Array in s.lids:                 # seen from above: (x, z)
		for band in CarMeshKit.band(d, 0.006):
			k.cut(&"body", 1, band, AABB(Vector3(-3, 0.45, -5), Vector3(6, 2, 10)), &"seam")
	for d: PackedVector2Array in s.get("bumper_lines", []):   # height of the bumper's upper edge along the side: (z, y)
		for band in CarMeshKit.band(d, 0.005):
			k.cut(&"body", 0, band, all, &"seam")


# ----------------------------------------------------------------- small things --

func _bits(k: CarMeshKit) -> void:
	for sgn: float in [-1.0, 1.0]:
		var m := mirrored(sgn)
		for h: Vector2 in s.handles:           # door handles (z, y)
			var x := skin_x(h.y, h.x)
			k.rbox(StringName(s.get("handle_key", "black")), Vector3(0.022, 0.022, 0.13), 0.009, m * Transform3D(Basis.IDENTITY, Vector3(x + 0.004, h.y, h.x)))
		_mirror(k, m)
	if s.has("bumper"):
		for front: bool in [true, false]:
			_bumper(k, front)
	for p: Array in s.exhaust:                # x, y, radius
		var z := end_z(float(p[0]), floor_y(tail()) + 0.05, false)
		k.lathe(&"lip", PackedVector2Array([Vector2(p[2], -0.16), Vector2(p[2], 0.02), Vector2(float(p[2]) - 0.004, 0.02), Vector2(float(p[2]) - 0.005, -0.10)]), 18, Transform3D(TO_Z, Vector3(p[0], p[1], z)))
		k.cylinder(&"black", float(p[2]) - 0.005, 0.01, 14, Transform3D(TO_Z, Vector3(p[0], p[1], z - 0.09)))


func _mirror(k: CarMeshKit, m: Transform3D) -> void:
	var at: Vector2 = s.mirror                 # z and height over the shoulder
	var x := width(at.x) - tuck(at.x) - 0.02
	var y := belt(at.x) + 0.012
	var size: Vector3 = s.get("mirror_size", Vector3(0.19, 0.115, 0.075))
	var c := Vector3(x + 0.055 + size.x * 0.5, y + at.y, at.x)
	k.tube(&"black", PackedVector3Array([Vector3(x - 0.01, y - 0.005, at.x), Vector3(x + 0.03, y + at.y * 0.5, at.x), c + Vector3(-size.x * 0.3, -size.y * 0.25, 0)]), 0.014, 8, m)
	var o := CarMeshKit.rounded_rect(size.x * 0.5, size.y * 0.5, size.y * 0.32, 3)
	var shell := []
	for r: Array in [[-0.62, 0.35], [-0.55, 0.66], [-0.35, 0.88], [0.0, 0.98], [0.42, 1.0]]:
		shell.append(CarMeshKit.ring_at(o, float(r[0]) * size.z, r[1]))
	var hx := m * Transform3D(Basis(Vector3.UP, deg_to_rad(-8.0)), c)
	var mat := StringName(s.get("mirror_key", "body"))
	k.grid(mat, shell, hx, true)
	k.cap(mat, shell[0], Vector3(0, 0, -1), hx)
	k.cap(&"mirror", CarMeshKit.ring_at(o, 0.40 * size.z, 0.93), Vector3(0, 0, 1), hx)


## Separate bumper of an older car: a bar round the end, on overriders if it is chrome.
func _bumper(k: CarMeshKit, front: bool) -> void:
	var b: Dictionary = s.bumper
	var y := float(b.y_front if front else b.y_rear)
	var reach := float(b.get("wrap", 0.30))
	var out := float(b.get("out", 0.03))
	var path := PackedVector3Array()
	var z_side := nose() + reach if front else tail() - reach
	var dir := -1.0 if front else 1.0
	var w := width(nose() + 0.12 if front else tail() - 0.12) - float(b.get("inset", 0.03))
	path.append(Vector3(skin_x(y, z_side) + out * 0.7, y, z_side))
	path.append(Vector3(skin_x(y, lerpf(z_side, end_z(w, y, front), 0.55)) + out * 0.9, y, lerpf(z_side, end_z(w, y, front), 0.55)))
	for i in 13:
		var u := lerpf(1.0, -1.0, i / 12.0)
		var x := w * u
		path.append(Vector3(x, y, end_z(x, y, front) + dir * out * (1.0 - 0.25 * pow(absf(u), 6.0))))
	path.append(Vector3(-path[1].x, y, path[1].z))
	path.append(Vector3(-path[0].x, y, path[0].z))
	var h := float(b.get("h", 0.05))
	k.sweep(StringName(b.key), path, CarMeshKit.rounded_rect(h, 0.014, 0.012, 2), Vector3(0, 0, dir))
	if b.has("strip"):
		var line := PackedVector3Array()
		for p in path:
			line.append(p + Vector3(0, 0.012, dir * 0.009))
		k.sweep(StringName(b.strip), line, CarMeshKit.rounded_rect(0.008, 0.008, 0.003, 1), Vector3(0, 0, dir))
	if front and bool(b.get("plate", false)):
		k.rbox(&"plate_front", Vector3(0.50, 0.105, 0.008), 0.003, Transform3D(Basis.IDENTITY, Vector3(0, y - 0.062, end_z(0.0, y, true) - out - 0.020)), 1)
