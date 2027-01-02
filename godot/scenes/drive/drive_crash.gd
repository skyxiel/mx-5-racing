class_name DriveCrash
extends Node
## What a crash looks like and what it costs (ADR-240): dents, bent wheels, bits, smoke, the jolt of the camera, the damage
## panel and repairs. How hard a crash was and what gave way is worked out in sim/Crash; this only shows it.

const DentsScript := preload("res://godot/scripts/crash/CarDents.cs")
const BitsScript := preload("res://godot/scripts/crash/CrashBits.cs")
const LEVELS := [["off", "Off"], ["looks", "Only looks"], ["normal", "Normal"], ["full", "Full"]]
const NEAR := 120.0                ## [m] further away from the player a crash throws up nothing
const STEAM := Color(0.93, 0.94, 0.96)
const FUME := Color(0.35, 0.35, 0.37)

var drive: DriveScene
var cars: Array[Dictionary] = []   ## {sim, car, near, far, far_car, count, version}; the player's first
var bits: Node3D
var panel: DamagePanel
var _jolt := 0.0
var _shaken: Camera3D = null
var _steam := 0.0
var _told := ""
var _over := 0.0


func _init(scene: DriveScene) -> void:
	drive = scene
	name = "DriveCrash"


## The player's choice. The self-test drives undamaged cars, apart from its own part about crashes.
static func level() -> String:
	if "--selftest" in OS.get_cmdline_user_args() and DriveSelftest.part() != "crash":
		return "off"
	return String(Game.settings.get_value("gameplay", "damage"))


## While loading, after the cars have their final look.
func build() -> void:
	bits = BitsScript.new()
	bits.Sim = drive.sim
	add_child(bits)
	panel = DamagePanel.new()
	drive.hud.add_damage(panel)
	add_car(drive.sim, drive.car_visual as Mx5Car, null)
	if drive.race != null:
		for r: Variant in drive.race._rivals:
			if r != null:
				add_car(r.sim, r.car, r.far)


func add_car(sim: Node, car: Mx5Car, far: CarFar) -> void:
	var c := {"sim": sim, "car": car, "near": DentsScript.new(), "far": far, "far_dents": DentsScript.new() if far != null else null, "count": sim.CrashCount, "version": sim.DamageVersion}
	cars.append(c)
	sim.SetDamage(level())
	_read(c)


func _read(c: Dictionary) -> void:
	if level() == "off":
		return
	var car: Mx5Car = c.car
	var b := car.body_shape()
	c.near.Setup(car, car.dent_parts(), b.front, b.rear, b.half_width, b.height)
	if c.far != null:
		c.far_dents.Setup(car, [(c.far as CarFar).node] as Array[MeshInstance3D], b.front, b.rear, b.half_width, b.height)
	c.version = -1


func _exit_tree() -> void:
	DentsScript.Forget()


## The player's car was rebuilt in the garage.
func refit() -> void:
	if not cars.is_empty():
		cars[0].sim.SetDamage(level())
		_read(cars[0])


func settings_changed() -> void:
	for c in cars:
		var was: bool = c.sim.CanBreak
		c.sim.SetDamage(level())
		if c.sim.CanBreak and not was:
			_read(c)
		elif not c.sim.CanBreak:
			c.version = -1


## The player's car was put somewhere. whole: a fresh start. In a contest marshals only bend it back far enough to drive.
func placed(whole: bool) -> void:
	if drive.sim == null:
		return
	if not whole and (drive.race != null or drive.event != null or drive.rally != null):
		drive.sim.PatchUpDamage()
	else:
		drive.sim.RepairDamage()
	_told = ""
	_over = 0.0


func frame(delta: float) -> void:
	if has_meta(&"held"):   # CrashPerf
		return
	for c in cars:
		if c.sim.CrashCount != c.count:
			c.count = c.sim.CrashCount
			_burst(c)
		if c.sim.DamageVersion != c.version:
			c.version = c.sim.DamageVersion
			var d: PackedFloat32Array = c.sim.Dents()
			(c.car as Mx5Car).bent = c.sim.BentWheels() if c.sim.Damaged else PackedFloat32Array()
			c.near.Show(d)
			if c.far_dents != null:
				c.far_dents.Show(d)
			if c == cars[0]:
				panel.show_damage(d, c.sim.BentWheels())
		if c.far_dents != null:
			c.far_dents.Frame()
		if c.far == null or not (c.far as CarFar).is_far:          # a far car is drawn by its simple mesh alone
			c.near.Frame()
	bits.Step(delta)
	_smoke(delta)
	_shake(delta)
	_tell(delta)


## Bits, dust and the jolt of one blow.
func _burst(c: Dictionary) -> void:
	var ms: float = c.sim.CrashMs
	var car: Mx5Car = c.car
	var xf := car.global_transform
	var at: Vector3 = xf * (c.sim.CrashPoint as Vector3)
	if c == cars[0]:
		_jolt = maxf(_jolt, clampf(ms / 14.0, 0.0, 1.0))
	if ms < 3.0 or at.distance_to(drive.current.position) > NEAR:
		return
	var away := (at - xf * Vector3(0, 0.3, 0)).normalized()
	var v: Vector3 = c.sim.Pose_V()
	v -= away * maxf(v.dot(away), 0.0) * 0.85          # what was struck stops the bits as well
	bits.Lift = drive.seat.lift_at(at)           # the point can be beside the road and the bits land on it
	for l in car.road_lift:
		bits.Lift = maxf(bits.Lift, l)
	bits.Burst(at, away, v, car.paint_colour(), clampi(int(ms * 1.8), 3, 34), ms)
	if drive.effects != null:
		drive.effects.Burst(0, at, v, Color(0.62, 0.60, 0.56), clampf(ms / 12.0, 0.3, 1.0), clampi(int(ms * 0.7), 2, 12))


## Steam from a broken radiator, dark smoke from an engine that has had enough.
func _smoke(delta: float) -> void:
	_steam += delta
	if _steam < 0.09 or drive.effects == null:
		return
	_steam = 0.0
	for c in cars:
		if not c.sim.Leaking:
			continue
		var xf: Transform3D = (c.car as Mx5Car).global_transform
		if xf.origin.distance_to(drive.current.position) > NEAR:
			continue
		var left: float = c.sim.CoolantLeft
		var at := xf * Vector3(randf_range(-0.3, 0.3), 0.75, -1.45)
		if left > 0.0:
			drive.effects.Burst(2, at, c.sim.Pose_V(), STEAM, 0.55 + 0.4 * (1.0 - left), 1)
		elif c.sim.EnginePower < 1.0:
			drive.effects.Burst(2, at, c.sim.Pose_V(), FUME, 0.7, 1)


func _shake(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if _shaken != null and is_instance_valid(_shaken) and (_shaken != cam or _jolt <= 0.0):
		_shaken.h_offset = 0.0
		_shaken.v_offset = 0.0
		_shaken = null
	if _jolt <= 0.0 or cam == null:
		return
	_jolt = maxf(_jolt - delta * 2.2, 0.0)
	if bool(Game.settings.get_value("ui", "reduce_motion")):
		return
	var t := Time.get_ticks_msec() * 0.001
	var a := 0.07 * _jolt * _jolt
	_shaken = cam
	cam.h_offset = a * sin(t * 71.0)
	cam.v_offset = a * sin(t * 93.0 + 1.0)


## Short words when the damage starts to matter.
func _tell(delta: float) -> void:
	var s := drive.sim
	_over = _over + delta if s.Upright() < 0.5 and drive.current.speed < 1.5 else 0.0
	if _over > 1.5:
		_over = -6.0
		drive.hud.show_message("Press %s to put the car back on its wheels" % OS.get_keycode_string(Game.settings.key("reset_car")), 4.0)
		return
	panel.show_engine(s.Leaking, s.CoolantLeft, s.EnginePower)
	var now := "" if level() in ["off", "looks"] else "engine" if s.EnginePower < 0.05 else "hot" if s.EnginePower < 0.97 else "leak" if s.Leaking else ""
	if now == _told:
		return
	_told = now
	match now:
		"leak":
			drive.hud.show_message("Radiator damaged: the engine will overheat", 4.0)
		"hot":
			drive.hud.show_message("Engine overheating: losing power", 4.0)
		"engine":
			drive.hud.show_message("Engine broken", 4.0)
